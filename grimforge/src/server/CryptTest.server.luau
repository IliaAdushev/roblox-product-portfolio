--!strict
-- Проверки склепа (задача Ск2), только Studio. Запуск: Workspace:SetAttribute("CryptTest", "команда"), ответ строкой в
-- Workspace.CryptTestResult и в Output. Команды:
--   spawns [число]    сколько раз найти точку появления (по умолчанию 200) и проверить: на полу, не в стене, есть путь
--   measure [секунд]  200 зомби (HP огромный, игрока не бьют), игрок идёт в другое место (каждые 25 с новая цель; по лабиринту своим путём):
--                     время кадра сервера, пересчёты карты направлений, застрявшие. Работает и на лесу (для сравнения)
--   tp x z            игрок в точку (мир)
--   wallshot x z      замороженный зомби (HP 1000) в точке x z, обычно за стеной от игрока; через 6 с пишет, потерял ли HP
--   loadout id ...    только эти оружия у игрока (Sword Bow Knives WaterWand FireWand Molotov)
--   count             сколько врагов живо и сколько из них внутри стен

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Stats = game:GetService("Stats")

if not RunService:IsStudio() then
	return
end
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if not ServerMode.IsRun() or ServerMode.IsSafe() then
	return
end

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local SpawnPlace = require(ServerScriptService:WaitForChild("SpawnPlace"))
local PlayerHealth = require(ServerScriptService:WaitForChild("PlayerHealth"))
local LevelService = require(ServerScriptService:WaitForChild("LevelService"))
local FlowGrid = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FlowGrid"))

local function out(text: string)
	print("[CryptTest] " .. text)
	workspace:SetAttribute("CryptTestResult", text)
end

local function playerRoot(): BasePart?
	local p = Players:GetPlayers()[1]
	local r = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function crypt()
	local ok, mod = pcall(function()
		return require(ServerScriptService:WaitForChild("CryptBuilder"))
	end)
	return if ok then mod.Last() else nil
end

-- внутри стены (мировые координаты), с запасом grow
local function inWall(c: any, x: number, z: number, grow: number): boolean
	for _, r in c.rects do
		if x > r.x0 - grow and x < r.x1 + grow and z > r.z0 - grow and z < r.z1 + grow then
			return true
		end
	end
	return false
end

-- случайное место на полу, где игрок может стоять (склеп: проходная клетка карты направлений; лес: свободная точка)
local function randomSpot(): Vector3
	local c = crypt()
	if c then
		local half = c.layout.size / 2
		for _ = 1, 500 do
			local x = c.center.X + (math.random() * 2 - 1) * (half - 20)
			local z = c.center.Z + (math.random() * 2 - 1) * (half - 20)
			if c.flow.Walkable(x, z) then
				return Vector3.new(x, c.center.Y, z)
			end
		end
		return c.center
	end
	local lim = Config.Forest.Size / 2 - 60
	for _ = 1, 200 do
		local p = Vector3.new(math.random(-lim, lim), Config.Forest.FloorThickness, math.random(-lim, lim))
		if EnemyService.IsFree(p, 4) then
			return p
		end
	end
	return Vector3.new(0, Config.Forest.FloorThickness, 0)
end

local function teleport(root: BasePart, spot: Vector3)
	root.CFrame = CFrame.new(spot + Vector3.new(0, Config.Run.PlayerLift, 0))
end

local running = false

local function spawns(count: number)
	local root = playerRoot()
	if not root then
		return out("нет игрока")
	end
	local c = crypt()
	local bad = { inWall = 0, noPath = 0, notFree = 0, notFound = 0, tooFar = 0, onScreen = 0 }
	local costs: { number } = {}
	local radius = SpawnPlace.BodyRadius("Zombie", false)
	for i = 1, count do
		if (i - 1) % 10 == 0 then
			teleport(root, randomSpot())
			task.wait(0.4) -- карта направлений успевает пересчитаться
		end
		local p, found = SpawnPlace.Point({ root }, root, radius)
		if not found then
			bad.notFound += 1
		end
		if c and inWall(c, p.X, p.Z, 0) then
			bad.inWall += 1
		end
		if not EnemyService.IsFree(p, Config.Run.EdgeInset) then
			bad.notFree += 1
		end
		local len = EnemyService.PathLength(p)
		if c then
			if not len then
				bad.noPath += 1
			else
				table.insert(costs, len)
				if len > Config.Crypt.Flow.SpawnMaxPath then
					bad.tooFar += 1
				end
			end
		end
	end
	table.sort(costs)
	local med = costs[math.max(1, #costs // 2)] or 0
	out(
		string.format(
			"появления %d: не нашлось места вне экрана %d, в стене %d, не свободно %d, нет пути до игрока %d, путь длиннее %d: %d, путь медиана %.0f, максимум %.0f",
			count, bad.notFound, bad.inWall, bad.notFree, bad.noPath, Config.Crypt.Flow.SpawnMaxPath, bad.tooFar, med, costs[#costs] or 0
		)
	)
end

local function measure(seconds: number)
	if running then
		return out("уже идёт замер")
	end
	running = true
	local root = playerRoot()
	if not root then
		running = false
		return out("нет игрока")
	end
	local c = crypt()
	EnemyService.SetToucher(function()
		return false -- замер движения: игрока не бьют
	end)
	EnemyService.Clear()
	teleport(root, randomSpot())
	task.wait(0.5)
	local radius = SpawnPlace.BodyRadius("Zombie", false)
	for _ = 1, 200 do
		local p = SpawnPlace.Point({ root }, root, radius)
		EnemyService.Spawn("Zombie", p)
	end
	for _, e in EnemyService.All() do
		e.hp = 1e9
		e.maxHp = 1e9
	end
	-- застрявшие: пишем, где и почему (клетка закрыта? направление есть? рядом ли другие), и переносим как обычно
	local stuckLog: { string } = {}
	local stuckN = 0
	local loneN = 0 -- застряли в одиночку (рядом не больше 1 врага): это уже ошибка обхода, не давка
	EnemyService.SetRespawner(function(e)
		stuckN += 1
		local nearN = 0
		for _, o in EnemyService.All() do
			if o ~= e and (o.pos - e.pos).Magnitude < 4 then
				nearN += 1
			end
		end
		if nearN <= 1 then
			loneN += 1
		end
		if nearN <= 1 and #stuckLog < 12 then
			local dx, dz
			local walk, cost = nil, nil
			if c then
				dx, dz = c.flow.Dir(e.pos.X, e.pos.Z)
				walk, cost = c.flow.Walkable(e.pos.X, e.pos.Z), c.flow.Cost(e.pos.X, e.pos.Z)
			end
			local near = 0
			for _, o in EnemyService.All() do
				if o ~= e and (o.pos - e.pos).Magnitude < 4 then
					near += 1
				end
			end
			table.insert(
				stuckLog,
				string.format(
					"(%.0f,%.0f) клетка проходная %s, путь %s, направление %s, рядом врагов %d, от игрока %.0f",
					e.pos.X, e.pos.Z, tostring(walk), tostring(cost and math.floor(cost)), if dx then string.format("%.2f,%.2f", dx, dz) else "нет", near,
					(e.pos - root.Position).Magnitude
				)
			)
		end
		if workspace:GetAttribute("CryptTestNoRecycle") == true then
			return nil -- не переносим: смотрим, сколько на самом деле стоят
		end
		local roots = { root }
		return (SpawnPlace.Point(roots, root, SpawnPlace.BodyRadius(e.kind, e.elite)))
	end)
	EnemyService.MaxStuck(true)
	EnemyService.Recycled(true)
	EnemyService.FlowStats(true)
	local t0 = os.clock()
	local hbSum, hbMax, hbN = 0, 0, 0
	local nextJump = 0
	local goal = root.Position
	local inWalls, minAlive = 0, 1e9
	-- игрок идёт сам: в склепе по своей карте пути к цели, в лесу прямо к цели (деревья его обходят физикой)
	local routeGrid: FlowGrid.Grid? = nil
	if c then
		local F = Config.Crypt.Flow
		local half = c.layout.size / 2
		local ox, oz = c.center.X - half, c.center.Z - half
		routeGrid = FlowGrid.new(ox, oz, ox + c.layout.size, oz + c.layout.size, F.Cell, F.Margin, c.rects, ox + F.Cell / 2, oz + F.Cell / 2)
	end
	local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	local conn = RunService.Heartbeat:Connect(function()
		local ms = Stats.HeartbeatTimeMs
		hbSum += ms
		hbN += 1
		hbMax = math.max(hbMax, ms)
		if hum then
			if routeGrid and routeGrid.Ready() then
				local dx, dz = routeGrid.Dir(root.Position.X, root.Position.Z)
				local cost = routeGrid.Cost(root.Position.X, root.Position.Z)
				if dx and dz and cost and cost > 3 then
					hum:Move(Vector3.new(dx, 0, dz), false)
				else
					hum:Move(Vector3.zero, false)
				end
			elseif not routeGrid then
				hum:MoveTo(goal)
			end
		end
	end)
	while os.clock() - t0 < seconds do
		task.wait(1)
		local el = os.clock() - t0
		if el >= nextJump then
			nextJump += 25
			goal = randomSpot()
			if routeGrid then
				routeGrid.Update({ { goal.X, goal.Z } })
			end
		end
		local near = 0
		for _, e in EnemyService.All() do
			if c and inWall(c, e.pos.X, e.pos.Z, 0) then
				inWalls += 1
			end
			if (e.pos - root.Position).Magnitude < 12 then
				near += 1
			end
		end
		minAlive = math.min(minAlive, EnemyService.Count())
		workspace:SetAttribute("CryptTestProgress", string.format("%.0f с, живых %d, рядом (до 12) %d, застревание макс %.1f", el, EnemyService.Count(), near, EnemyService.MaxStuck()))
	end
	conn:Disconnect()
	local runs, ms = EnemyService.FlowStats(true)
	local far, total = 0, 0
	for _, e in EnemyService.All() do
		total += 1
		if (e.pos - root.Position).Magnitude > Config.EnemyMove.StuckFar then
			far += 1
		end
	end
	EnemyService.SetToucher(PlayerHealth.Damage)
	workspace:SetAttribute("CryptTestStuck", table.concat(stuckLog, "\n"))
	out(
		string.format(
			"%s, замер %.0f с, живых мин %d: время кадра сервера среднее %.2f мс, максимум %.2f мс (%d кадров), карта направлений %d пересчётов, %.2f мс на пересчёт, застревание макс %.1f с (событий %d, из них в одиночку %d), перенесено %d, в стенах за замер %d, дальше %d студов от игрока в конце: %d из %d",
			if c then "склеп" else "лес", os.clock() - t0, minAlive, hbSum / math.max(1, hbN), hbMax, hbN, runs, if runs > 0 then ms / runs else 0,
			EnemyService.MaxStuck(), stuckN, loneN, EnemyService.Recycled(), inWalls, Config.EnemyMove.StuckFar, far, total
		)
	)
	running = false
end

local function handle(cmd: string)
	local words = string.split(cmd, " ")
	local name = words[1]
	if name == "spawns" then
		task.spawn(spawns, tonumber(words[2]) or 200)
	elseif name == "measure" then
		task.spawn(measure, tonumber(words[2]) or 120)
	elseif name == "tp" then
		local root = playerRoot()
		if root then
			teleport(root, Vector3.new(tonumber(words[2]) or 0, (crypt() and crypt().center.Y) or 1, tonumber(words[3]) or 0))
		end
	elseif name == "wallshot" then
		task.spawn(function()
			local pos = Vector3.new(tonumber(words[2]) or 0, (crypt() and crypt().center.Y) or 1, tonumber(words[3]) or 0)
			EnemyService.Clear()
			local id = EnemyService.Spawn("Zombie", pos)
			local e = id and EnemyService.Get(id)
			if not e then
				return out("не появился")
			end
			e.hp, e.maxHp = 1000, 1000
			EnemyService.SetFrozen(true)
			task.wait(6)
			local after = EnemyService.Get(id)
			EnemyService.SetFrozen(false)
			out(string.format("за стеной в (%.0f, %.0f): HP было 1000, стало %s", pos.X, pos.Z, if after then tostring(math.floor(after.hp)) else "убит"))
		end)
	elseif name == "loadout" then
		-- loadout Knives WaterWand ...: у игрока только эти оружия (для проверки снарядов у стены)
		local ids: { string } = {}
		for i = 2, #words do
			table.insert(ids, words[i])
		end
		local pl = Players:GetPlayers()[1]
		if pl then
			LevelService.TestLoadout(pl, ids, nil)
		end
		out("оружие: " .. table.concat(ids, ", "))
	elseif name == "god" then
		-- проверка вида: врагов нет, игрока не бьют (god 1 = врагов оставить, но не бьют)
		EnemyService.SetToucher(function()
			return false
		end)
		if words[2] ~= "1" then
			EnemyService.Clear()
		end
		out("игрока не бьют")
	elseif name == "count" then
		local c = crypt()
		local inW = 0
		for _, e in EnemyService.All() do
			if c and inWall(c, e.pos.X, e.pos.Z, 0) then
				inW += 1
			end
		end
		out(string.format("врагов %d, внутри стен %d", EnemyService.Count(), inW))
	end
end

workspace:GetAttributeChangedSignal("CryptTest"):Connect(function()
	local cmd = workspace:GetAttribute("CryptTest")
	if typeof(cmd) == "string" and cmd ~= "" then
		workspace:SetAttribute("CryptTest", nil)
		handle(cmd)
	end
end)
