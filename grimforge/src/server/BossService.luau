--!strict
-- Боссы леса (задача В3, Б25-Б28; дизайн-док «Боссы (лес, порядок случайный)»).
-- Расписание: на Times (3:00, 6:00, 9:00) три разных босса в случайном порядке, после After.From каждые
-- After.Every случайный. За Warn секунд точка выбрана и клиенты рисуют стрелку (BossWarn). Время забега
-- даёт RunDirector (в соло на паузе стоит, значит и боссы). Босс это враг EnemyService (Config.Bosses.Kinds
-- лежат и в Config.Enemies), статы × WaveMath.Growth на минуту появления.
-- Паук: яйца за каждые потерянные 10% HP, через 3 с паучок. Волк: замер и рывок (EnemyService.StartDash).
-- Леший: удар по земле (урон игрокам, мобы отлетают: EnemyService.Shove).
-- Смерть босса: монеты всем (кристалл 100 кладёт XpService по Tier = "Boss"). На 10:00 «Лес пройден» и монеты.
-- Числа: Config.Bosses. Звуков пока нет.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local WaveMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WaveMath"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))

local B = Config.Bosses
local coinsAttr = Config.Levels.Attr.Coins

local BossService = {}

type Boss = { id: number, kind: string, born: number, eggs: number, cd: number }
type Egg = { pos: Vector3, left: number, hp: number }
type Event = { at: number, kind: string, warned: boolean, pos: Vector3? }

local bosses: { [number]: Boss } = {}
local eggs: { [number]: Egg } = {}
local nextEgg = 0
local plan: { Event } = {}
local nextAfter = B.After.From
local cleared = false
local now = 0 -- время забега, которое последним дал RunDirector

local remotes: { [string]: RemoteEvent } = {}
local hurt: ((Player, number) -> boolean)? = nil
local pointFor: ((BasePart, string, boolean?, Vector3?) -> Vector3)? = nil
local logOn = Config.Test.WaveLog == true and RunService:IsStudio()

local function log(text: string)
	if logOn then
		print(("[Боссы] %02d:%02d %s"):format(math.floor(now) // 60, math.floor(now) % 60, text))
	end
end

local function fireAll(name: string, ...: any)
	local r = remotes[name]
	if r then
		r:FireAllClients(...)
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function giveCoins(n: number)
	for _, p in Players:GetPlayers() do
		local c = p:GetAttribute(coinsAttr)
		p:SetAttribute(coinsAttr, (if typeof(c) == "number" then c else 0) + ItemService.Coins(p, n)) -- Пр1: «Сложность» +2% монет
	end
end

local function nearestRoot(pos: Vector3): (BasePart?, number)
	local best, bestD = nil, math.huge
	for _, p in Players:GetPlayers() do
		local c = p.Character
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		local root = c and c:FindFirstChild("HumanoidRootPart")
		if hum and hum.Health > 0 and root and root:IsA("BasePart") and not p:GetAttribute("Fallen") then
			local d = (flat(root.Position) - flat(pos)).Magnitude
			if d < bestD then
				best, bestD = root, d
			end
		end
	end
	return best, bestD
end

function BossService.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
end

-- урон игроку (PlayerHealth.Damage: на экране прокачки неуязвим)
function BossService.SetHurt(fn: (Player, number) -> boolean)
	hurt = fn
end

-- П3: точка за краем экрана игрока (RunDirector): игрок, вид, элитный, «в сторону этой точки»
function BossService.SetPointFor(fn: (BasePart, string, boolean?, Vector3?) -> Vector3)
	pointFor = fn
end

-- новый забег: порядок трёх боссов случайный, без повторов (Б26); плюс Test.BossAt в Studio
function BossService.Start()
	plan = {}
	local order = table.clone(B.Order)
	for i = #order, 2, -1 do
		local j = math.random(i)
		order[i], order[j] = order[j], order[i]
	end
	local forced = Config.Test.BossOrder -- В4: только Studio, порядок для замера
	if typeof(forced) == "table" and RunService:IsStudio() then
		order = table.clone(forced :: any)
	end
	for i, at in B.Times do
		table.insert(plan, { at = at, kind = order[(i - 1) % #order + 1], warned = false })
	end
	local test = Config.Test.BossAt
	if typeof(test) == "table" and RunService:IsStudio() then
		for kind, at in test :: any do
			table.insert(plan, { at = at, kind = kind, warned = false })
		end
	end
	nextAfter = B.After.From
	cleared = false
	log("порядок: " .. table.concat(order, ", "))
end

-- босс появился (по расписанию или тестовой клавишей). Статы × рост на минуту забега
function BossService.Spawn(kind: string, pos: Vector3): number?
	local id = EnemyService.Spawn(kind, pos, false, WaveMath.Growth(WaveMath.Minute(now)))
	local e = id and EnemyService.Get(id)
	if not (id and e) then
		return nil
	end
	bosses[id] = { id = id, kind = kind, born = os.clock(), eggs = 0, cd = 0 }
	fireAll("BossSpawned", id, kind, e.maxHp, e.hp)
	log(("%s вышел: HP %.0f, касание %.1f, скорость %.2f"):format(kind, e.hp, e.touchDamage, e.speed))
	return id
end

-- кто зашёл позже, получает полосы живых боссов
function BossService.SendTo(player: Player)
	local r = remotes.BossSpawned
	for id, b in bosses do
		local e = EnemyService.Get(id)
		if e and r then
			r:FireClient(player, id, b.kind, e.maxHp, e.hp)
		end
	end
end

function BossService.Count(): number
	local n = 0
	for _ in bosses do
		n += 1
	end
	return n
end

-- тестовая очистка (вместе с EnemyService.Clear)
function BossService.Clear()
	bosses = {}
	eggs = {}
	fireAll("SpiderEggsCleared")
end

-- расписание: стрелка за Warn до выхода, потом выход; после 10-й минуты новые события; 10:00 «Лес пройден».
-- scale: во сколько раз время забега идёт быстрее настоящего (Test.TimeScale), для длины стрелки
function BossService.Schedule(runTime: number, scale: number)
	now = runTime
	if runTime >= nextAfter - B.Warn then
		table.insert(plan, { at = nextAfter, kind = B.Order[math.random(#B.Order)], warned = false })
		nextAfter += B.After.Every
	end
	for i = #plan, 1, -1 do
		local ev = plan[i]
		if runTime >= ev.at - B.Warn and not ev.warned then
			local players = Players:GetPlayers()
			local alive = {}
			for _, p in players do
				local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
				if r and r:IsA("BasePart") and hum and hum.Health > 0 and not p:GetAttribute("Fallen") then
					table.insert(alive, r)
				end
			end
			if #alive > 0 and pointFor then
				-- Б26: точка у случайного живого игрока выбрана заранее, стрелка у каждого своя (считает клиент)
				ev.pos = pointFor(alive[math.random(#alive)], ev.kind)
				ev.warned = true
				fireAll("BossWarn", ev.pos, math.max(0, ev.at - runTime) / scale)
				log(ev.kind .. ": предупреждение")
			end
		end
		if runTime >= ev.at and ev.warned and ev.pos then
			table.remove(plan, i)
			-- П3: за Warn секунд игрок ушёл; босс встаёт сразу за краем экрана ближнего к точке стрелки игрока,
			-- в сторону, куда показывала стрелка
			local pos = ev.pos :: Vector3
			local near, nearD = nil, math.huge
			for _, p in Players:GetPlayers() do
				local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
				if r and r:IsA("BasePart") and hum and hum.Health > 0 and not p:GetAttribute("Fallen") and (r.Position - pos).Magnitude < nearD then
					near, nearD = r, (r.Position - pos).Magnitude
				end
			end
			if near and pointFor then
				pos = pointFor(near, ev.kind, false, pos)
			end
			BossService.Spawn(ev.kind, pos)
		end
	end
	local C = B.Cleared
	if not cleared and runTime >= C.At then
		cleared = true
		giveCoins(C.Coins)
		fireAll("ForestCleared")
		log("лес пройден")
	end
end

local function layEgg(boss: Boss, e: EnemyService.Enemy, eg: any)
	local a = math.random() * 2 * math.pi
	local pos = e.pos + Vector3.new(math.cos(a), 0, math.sin(a)) * (eg.Spread[1] + math.random() * (eg.Spread[2] - eg.Spread[1]))
	nextEgg += 1
	eggs[nextEgg] = { pos = pos, left = eg.HatchTime, hp = e.maxHp * eg.ChildHPShare }
	boss.eggs += 1
	fireAll("SpiderEgg", nextEgg, pos)
	log(("яйцо %d (HP паука %.0f / %.0f)"):format(boss.eggs, e.hp, e.maxHp))
end

-- поведение боссов и яйца; только когда забег не на паузе (вызывает RunDirector)
function BossService.Step(dt: number)
	if EnemyService.IsFrozen() then
		return
	end
	for id, b in bosses do
		local e = EnemyService.Get(id)
		if not e then
			continue
		end
		local cfg = (B.Kinds :: any)[b.kind]
		if cfg.Eggs then
			-- паук: за каждые потерянные Step HP одно яйцо (один сильный удар: сразу несколько)
			local eg = cfg.Eggs
			local lost = math.min(math.floor((e.maxHp - e.hp) / (e.maxHp * eg.Step) + 1e-6), eg.Max)
			while b.eggs < lost do
				layEgg(b, e, eg)
			end
		end
		if cfg.Dash then
			b.cd -= dt
			local d = cfg.Dash
			if b.cd <= 0 and not e.dash then
				local root, dist = nearestRoot(e.pos)
				if root and dist < d.Range and dist > 1e-3 then
					local dir = (flat(root.Position) - flat(e.pos)).Unit
					EnemyService.StartDash(id, {
						dir = dir,
						hold = d.Hold,
						left = d.Length,
						speed = d.Speed,
						damage = d.Damage * e.damageMul,
						hitRadius = e.radius + Config.PlayerHurt.BodyRadius, -- П1: тело волка касается тела аватара
						pushSide = d.PushSide,
						hit = false,
					})
					b.cd = d.Cooldown
					fireAll("WolfAim", id, e.pos, dir, d.Hold)
					log(("Wolf: рывок, игрок в %.1f"):format(dist))
					-- ЗВУК: здесь будет рык волка перед рывком (звуков пока нет)
				end
			end
		end
		if cfg.Slam then
			b.cd -= dt
			local s = cfg.Slam
			local _, dist = nearestRoot(e.pos)
			if b.cd <= 0 and dist < s.Trigger then
				b.cd = s.Cooldown
				local hitN = 0
				for _, p in Players:GetPlayers() do
					local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
					-- В4 (3б): задет, если тело игрока касается круга урона (нарисован на Radius)
					local reach = s.Radius + Config.PlayerHurt.BodyRadius
					if r and r:IsA("BasePart") and (flat(r.Position) - flat(e.pos)).Magnitude <= reach and hurt then
						hurt(p, s.Damage * e.damageMul)
						hitN += 1
					end
				end
				EnemyService.Shove(e.pos, s.PushRadius, s.Push)
				log(("Leshy: удар, игрок в %.2f, задето игроков %d"):format(dist, hitN))
				fireAll("LeshySlam", id, e.pos)
				-- ЗВУК: здесь будет удар лешего по земле
			end
		end
	end
	for eid, egg in eggs do
		egg.left -= dt
		if egg.left <= 0 then
			eggs[eid] = nil
			fireAll("SpiderEggHatched", eid)
			-- паучок: обычный враг, лимит 200 не останавливает (их мало); HP = доля HP паука
			local cid = EnemyService.Spawn("Spiderling", egg.pos)
			local c = cid and EnemyService.Get(cid)
			if c then
				c.hp = egg.hp
				c.maxHp = egg.hp
			end
		end
	end
end

EnemyService.SetOnDeath(function(e)
	local b = bosses[e.id]
	if not b then
		return
	end
	bosses[e.id] = nil
	giveCoins(B.KillCoins)
	log(("%s убит, жил %.0f с"):format(b.kind, os.clock() - b.born))
end)

return BossService
