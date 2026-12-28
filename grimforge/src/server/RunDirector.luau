--!strict
-- Сервер забега (задача Р1, Ф2): карта из данных телепорта, игроки в центре карты, враги вокруг игроков.
-- Карта «Лес» (ForestBuilder): враги появляются сразу за краем экрана живых игроков по очереди
-- (П3, SpawnPlace; поровну у каждого, Б8), не в деревьях и не за стеной, общий лимит Config.Run.MaxAlive.
-- В2: таймер забега (атрибут Config.Waves.TimeAttr, в соло на паузе стоит) и спавн по таблице волн
-- Config.Waves.Forest (склеп: Config.Waves.Crypt): раз в Interval один выбор по процентам, меньше минимума: досыпаем RefillPerSecond в секунду,
-- не больше одного выбора за кадр. Рост силы врагов по минуте (WaveMath.Growth). Кооп: Б17.
-- В Studio можно вместо леса старую площадку 1.7 (Config.Test.RunMap = "Arena").
-- Запускается только в режиме «Run» (ServerMode). Числа: Config.Run, Config.Forest, Config.Test.Arena.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local BootLog = require(ServerScriptService:WaitForChild("BootLog"))
local RunPause = require(ServerScriptService:WaitForChild("RunPause"))
local XpService = require(ServerScriptService:WaitForChild("XpService"))
local WaveMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WaveMath"))
local BossService = require(ServerScriptService:WaitForChild("BossService"))
local SpawnPlace = require(ServerScriptService:WaitForChild("SpawnPlace"))

local RunDirector = {}

local run = Config.Run
local W = Config.Waves
local runTime = 0 -- В2: секунд забега (в соло на паузе не идёт)
local stopped = false -- К2: забег кончился (зал итогов), спавна и боссов больше нет
local clockOn = false -- таймер пошёл: первый игрок появился на карте
local arena = Config.Test.Arena
local waveTable = W.Forest -- Ск3: на склепе Config.Waves.Crypt (выбирает Start)
local bossesOn = true -- Ск3: на склепе боссов пока нет (Ск4)
-- середина карты на уровне пола и сколько от неё можно отойти по X и Z (для площадки 1.7 по умолчанию)
local center = Vector3.new(arena.Center[1], arena.Center[2] + arena.Thickness, arena.Center[3])
local limit = arena.Size / 2 - run.EdgeInset

local openMaps: { [string]: boolean } = {}
for _, m in Config.Queue.Maps do
	openMaps[m.Id] = not m.Locked
end

-- карта из данных телепорта первого игрока; нет данных или карта закрыта: карта по умолчанию
local function readMap(player: Player): string
	local ok, data = pcall(function()
		return player:GetJoinData()
	end)
	local td = ok and data and (data :: any).TeleportData
	local map = typeof(td) == "table" and td.Map
	if typeof(map) == "string" and openMaps[map] then
		return map
	end
	return run.DefaultMap
end

-- П1: в забеге прыжка нет. StarterPlayer: для новых персонажей, Humanoid: для уже появившегося
local function noJump(character: Model?)
	StarterPlayer.CharacterJumpHeight = run.Jump
	StarterPlayer.CharacterJumpPower = run.Jump
	if not character then
		return
	end
	task.spawn(function()
		local hum = character:FindFirstChildOfClass("Humanoid")
			or character:WaitForChild("Humanoid", 10)
		if hum and hum:IsA("Humanoid") then
			hum.JumpHeight = run.Jump
			hum.JumpPower = run.Jump
		end
	end)
end

local joined = 0
local function placeCharacter(character: Model)
	joined += 1
	noJump(character)
	local a = 2 * math.pi * (joined % 8) / 8
	local pos = center
		+ Vector3.new(math.sin(a), 0, math.cos(a)) * run.PlayerSpread
		+ Vector3.new(0, run.PlayerLift, 0)
	BootLog.Step(
		"персонаж "
			.. character.Name
			.. " появился, ставлю на площадку"
	)
	task.defer(function()
		character:PivotTo(CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1)))
		BootLog.Step("персонаж " .. character.Name .. " на площадке")
		if not clockOn then
			clockOn = true -- В2: время забега идёт с момента, когда игроки появились на карте
			BootLog.Step("таймер забега пошёл")
		end
	end)
end

local function aliveRoots(): { BasePart }
	local list = {}
	for _, p in Players:GetPlayers() do
		local c = p.Character
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		local root = c and c:FindFirstChild("HumanoidRootPart")
		if hum and hum.Health > 0 and root and root:IsA("BasePart") and not p:GetAttribute("Fallen") then
			table.insert(list, root)
		end
	end
	return list
end

-- П3: точка сразу за краем экрана игрока root (вне экрана у всех живых), SpawnPlace
local function spawnPoint(root: BasePart, kind: string, elite: boolean?, toward: Vector3?): Vector3
	local roots = aliveRoots()
	return (SpawnPlace.Point(roots, root, SpawnPlace.BodyRadius(kind, elite), toward))
end

-- К2: забег кончился: спавн, волны и боссы останавливаются
function RunDirector.Stop()
	stopped = true
end

-- ---------- В2: таймер и волны ----------

-- В2: секунд забега (для В3: боссы по времени)
function RunDirector.Time(): number
	return runTime
end

local function packSize(kind: string): number
	return (Config.Enemies :: any)[kind].Flock or 1
end

-- журнал волн (только Studio, Config.Test.WaveLog): копится за минуту, печатается на смене минуты
type Log = {
	minute: number,
	spawned: number,
	regular: number, -- выборов по Interval (без досыпания)
	eligible: number, -- сколько раз бросали шанс элитного (стая мышей: один бросок)
	elites: number,
	maxAlive: number,
	maxFrame: number, -- больше всего врагов, появившихся за один кадр
	maxKind: { [string]: number },
	killed0: number,
	xp0: number,
	hbSum: number,
	hbN: number,
	fallen: number,
	min: number,
	fb0: number, -- П3: SpawnPlace.Fallbacks() в начале минуты
}
local logOn = Config.Test.WaveLog == true and RunService:IsStudio()
local log: Log? = nil
local wasFallen: { [Player]: boolean } = {}
local Stats = game:GetService("Stats")

local function newLog(m: number): Log
	return {
		minute = m,
		spawned = 0,
		regular = 0,
		eligible = 0,
		elites = 0,
		maxAlive = 0,
		maxFrame = 0,
		maxKind = {},
		killed0 = EnemyService.Killed(),
		xp0 = XpService.Total(),
		hbSum = 0,
		hbN = 0,
		fallen = 0,
		min = 0,
		fb0 = SpawnPlace.Fallbacks(),
	}
end

local function printLog(l: Log)
	local kinds = {}
	for k, v in l.maxKind do
		table.insert(kinds, k .. " " .. v)
	end
	table.sort(kinds)
	local g = WaveMath.Growth(l.minute)
	print(
		("[Волны] минута %d-%d | уровень %d | живых %d (пик %d, минимум %d) | появилось %d (обычных выборов %d), за кадр макс %d | элитных %d из %d бросков (%.1f%%) | убито %d | опыт %d | HP зомби %.0f, урон x%.2f, скорость x%.2f | сервер %.2f мс | пал %d | вне экрана не нашлось %d | пик по видам: %s"):format(
			l.minute,
			l.minute + 1,
			ReplicatedStorage:GetAttribute(Config.Xp.Attr.Level) or 0,
			EnemyService.Count(),
			l.maxAlive,
			l.min,
			l.spawned,
			l.regular,
			l.maxFrame,
			l.elites,
			l.eligible,
			if l.eligible > 0 then l.elites / l.eligible * 100 else 0,
			EnemyService.Killed() - l.killed0,
			XpService.Total() - l.xp0,
			Config.Enemies.Zombie.HP * g.HP,
			g.Damage,
			g.Speed,
			if l.hbN > 0 then l.hbSum / l.hbN else 0,
			l.fallen,
			SpawnPlace.Fallbacks() - l.fb0,
			table.concat(kinds, ", ")
		)
	)
end

-- один выбор из строки таблицы: вид по процентам (без набравших лимит и без не влезающих), у игрока по очереди
local turn = 0
local function spawnOne(roots: { BasePart }, row: any, m: number): number
	local room = run.MaxAlive - EnemyService.Count()
	if room <= 0 then
		return 0
	end
	local alive: { [string]: number } = {}
	for _, e in EnemyService.All() do
		alive[e.kind] = (alive[e.kind] or 0) + 1
	end
	local kind = WaveMath.Pick(row, alive, room, packSize, math.random())
	if not kind then
		return 0
	end
	turn += 1
	local cfg = (Config.Enemies :: any)[kind]
	local canElite = cfg.CanBeElite == true
	local elite = canElite and row.Elite > 0 and math.random() < row.Elite -- Б23
	local pos = spawnPoint(roots[(turn - 1) % #roots + 1], kind, elite) -- Б8: игроки по очереди
	local g = WaveMath.Growth(m)
	local n = if cfg.Flock
		then #EnemyService.SpawnPack(kind, pos, elite, g)
		else (if EnemyService.Spawn(kind, pos, elite, g) then 1 else 0)
	if turn == 1 then
		BootLog.Step("первый враг появился")
	end
	if log then
		log.spawned += n
		if canElite and n > 0 then
			log.eligible += 1 -- один бросок на выбор (в стае мышей элитной бывает только первая)
			log.elites += if elite then 1 else 0
		end
	end
	return n
end

local spawnAcc = 0
local refillAcc = 0
local lastSec = -1

-- В3: Test.TimeScale (только Studio): часы забега идут быстрее
local timeScale = if typeof(Config.Test.TimeScale) == "number" and RunService:IsStudio()
	then Config.Test.TimeScale
	else 1

local function step(dt: number)
	if not clockOn or stopped or RunPause.Is() then
		return -- У1: в соло на паузе время, спавн, рост и боссы стоят
	end
	runTime += dt * timeScale
	if bossesOn then
		BossService.Schedule(runTime, timeScale) -- В3: расписание боссов и «Лес пройден»
	end
	BossService.Step(dt)
	local sec = math.floor(runTime)
	if sec ~= lastSec then
		lastSec = sec
		ReplicatedStorage:SetAttribute(W.TimeAttr, sec)
	end
	local m = WaveMath.Minute(runTime)
	if logOn then
		if log and log.minute ~= m then
			printLog(log)
			log = nil
		end
		if not log then
			log = newLog(m)
		end
	end
	local roots = aliveRoots()
	if #roots == 0 then
		return
	end
	local row = WaveMath.Row(waveTable, m)
	local players = RunPause.PlayerCount()
	local min = WaveMath.Min(row, m, players, run.MaxAlive)
	-- не больше одного выбора за кадр (мыши: стая за один выбор)
	local frame = 0
	-- запас до 2: доли кадра не теряются, но выбор всё равно один за кадр
	spawnAcc = math.min(spawnAcc + dt * WaveMath.Coop(players) / W.Interval, 2)
	if spawnAcc >= 1 then
		spawnAcc -= 1
		frame += spawnOne(roots, row, m)
		if log then
			log.regular += 1
		end
	end
	if EnemyService.Count() < min then
		refillAcc = math.min(refillAcc + dt * W.RefillPerSecond, 2)
		if frame == 0 and refillAcc >= 1 then
			refillAcc -= 1
			frame += spawnOne(roots, row, m)
		end
	else
		refillAcc = 0
	end
	local l = log
	if l then
		l.min = min
		l.maxFrame = math.max(l.maxFrame, frame)
		l.maxAlive = math.max(l.maxAlive, EnemyService.Count())
		local alive: { [string]: number } = {}
		for _, e in EnemyService.All() do
			alive[e.kind] = (alive[e.kind] or 0) + 1
		end
		for k, v in alive do
			l.maxKind[k] = math.max(l.maxKind[k] or 0, v)
		end
		l.hbSum += Stats.HeartbeatTimeMs
		l.hbN += 1
		for _, p in Players:GetPlayers() do
			local f = p:GetAttribute("Fallen") == true
			if f and not wasFallen[p] then
				l.fallen += 1
			end
			wasFallen[p] = f
		end
	end
end

function RunDirector.Start(forest: any?)
	if forest then
		center = forest.center
		limit = forest.wallAt - run.EdgeInset
		local w = forest.wallAt
		EnemyService.SetObstacles(forest.obstacles, 3)
		EnemyService.SetYards(forest.yards) -- П2: входы дворов руин
		if forest.flow then -- Ск2: склеп, враги обходят стены по карте направлений
			waveTable = W.Crypt -- Ск3: волны склепа, боссов склепа пока нет (Ск4)
			bossesOn = false
			local F = Config.Crypt.Flow
			EnemyService.SetFlow(forest.flow, F.Interval, F.DirectRange, F.SpawnMaxPath)
			SpawnPlace.SetExtend(F.SpawnExtend)
		end
		EnemyService.SetBounds(center.X - w, center.X + w, center.Z - w, center.Z + w)
	end
	local mapSet = false
	local function onPlayer(player: Player)
		BootLog.Step("игрок " .. player.Name .. " зашёл на сервер")
		if not mapSet then
			mapSet = true
			local map = readMap(player)
			ReplicatedStorage:SetAttribute("RunMap", map)
			BootLog.Step("карта: " .. map)
		end
		-- персонаж не появился за StuckWarn секунд: отдельная строка в журнале
		task.delay(Config.BootLog.StuckWarn, function()
			if player.Parent and not player.Character then
				BootLog.Step(
					"ВНИМАНИЕ: у игрока "
						.. player.Name
						.. " нет персонажа через "
						.. Config.BootLog.StuckWarn
						.. " с"
				)
			end
		end)
		player.CharacterAdded:Connect(placeCharacter)
		if player.Character then
			placeCharacter(player.Character)
		end
	end
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerAdded:Connect(onPlayer)

	SpawnPlace.SetMap(center, limit)
	BossService.SetPointFor(spawnPoint) -- В3, П3: боссы тоже за краем экрана
	BossService.Start()

	-- Ф2, П3: застрявший враг (вдали от игрока) встаёт на новую точку за краем экрана ближнего игрока
	EnemyService.SetRespawner(function(e: EnemyService.Enemy): Vector3?
		local best, bestD = nil, math.huge
		for _, r in aliveRoots() do
			local d = (r.Position - e.pos).Magnitude
			if d < bestD then
				best, bestD = r, d
			end
		end
		return if best then spawnPoint(best, e.kind, e.elite) else nil
	end)

	if forest and RunService:IsStudio() then
		task.spawn(function()
			while true do
				task.wait(1)
				-- для проверок в Studio: самое долгое застревание и сколько раз переносили
				forest.model:SetAttribute("EnemyMaxStuck", EnemyService.MaxStuck())
				forest.model:SetAttribute("EnemyRecycled", EnemyService.Recycled())
			end
		end)
	end

	RunService.Heartbeat:Connect(step)
end

return RunDirector
