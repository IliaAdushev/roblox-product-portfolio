-- Забег: от кнопки Begin до экрана итогов.
--
-- У каждого игрока своя дорожка (своя полоса мира по X), бежим в сторону -Z.
-- Сервер строит плитки впереди и удаляет те, что ушли за туман, проверяет смерть (бездна или туман),
-- засчитывает прыжки (клиент говорит «приземлился на плитку n», сервер проверяет, что это правда),
-- поднимает скорость и множитель стиля, а в конце считает деньги и рекорды.
--
-- Что видит клиент (атрибуты игрока):
--   TR_State  "lobby" | "countdown" | "run"
--   TR_OriginX, TR_OriginZ  где начало дорожки; TR_T0 время старта (workspace:GetServerTimeNow())
--   TR_FogDelay сдвиг тумана (остановки при возрождении), TR_Speed, TR_Jumps
--   TR_Actions, TR_Mult, TR_Chain  комбо-строка («Jump + Jump + ...»)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local TrackGen = require(Shared.TrackGen)
local Net = require(Shared.Net)

local Runs = {}

local PlayerData, Lobby

type Run = {
	player: Player,
	slot: number,
	origin: Vector3, -- верх стартовой плитки, центр её начала
	gen: TrackGen.Gen,
	folder: Folder,
	tiles: { [number]: { tile: TrackGen.Tile, part: BasePart } },
	firstAlive: number,
	landed: number, -- номер последней засчитанной плитки
	jumps: number,
	actions: number,
	chain: { string },
	speed: number,
	t0: number?,
	fogDelay: number,
	maxP: number,
	ended: boolean,
}

local runs: { [Player]: Run } = {}
local usedSlots: { [number]: boolean } = {}

local endedEvent = Instance.new("BindableEvent")
Runs.ended = endedEvent.Event -- (player, result)
local landedEvent = Instance.new("BindableEvent")
Runs.landed = landedEvent.Event -- (player, jumps)
local startedEvent = Instance.new("BindableEvent")
Runs.started = startedEvent.Event -- (player)

local TILE_COLORS = {
	Color3.fromRGB(150, 154, 162),
	Color3.fromRGB(128, 132, 142),
}

local function hrpOf(p: Player): BasePart?
	local c = p.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function humanoidOf(p: Player): Humanoid?
	local c = p.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function freeSlot(): number
	local i = 1
	while usedSlots[i] do
		i += 1
	end
	usedSlots[i] = true
	return i
end

-- мировая точка по координатам дорожки
local function world(run: Run, x: number, y: number, p: number): Vector3
	return run.origin + Vector3.new(x, y, -p)
end

local function progressOf(run: Run, pos: Vector3): number
	return run.origin.Z - pos.Z
end

local function buildTile(run: Run, tile: TrackGen.Tile)
	local t = Config.Track
	local part = Instance.new("Part")
	part.Name = "Tile" .. tile.i
	part.Anchored = true
	part.Size = Vector3.new(tile.width, t.Thickness, tile.len)
	part.CFrame = CFrame.new(world(run, tile.x, -t.Thickness / 2, tile.p0 + tile.len / 2))
	part.Color = TILE_COLORS[tile.i % 2 + 1]
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part:SetAttribute("I", tile.i)
	if t.EdgeStrips and tile.i > 0 then
		-- светящиеся полоски по переднему и заднему краю: дыру видно издалека
		for _, sign in { -1, 1 } do
			local s = Instance.new("Part")
			s.Name = "Edge"
			s.Anchored = true
			s.CanCollide = false
			s.CanQuery = false
			s.Size = Vector3.new(tile.width, 0.12, 0.5)
			s.CFrame = part.CFrame
				* CFrame.new(0, t.Thickness / 2 + 0.05, sign * (tile.len / 2 - 0.25))
			s.Color = Color3.fromRGB(255, 205, 40)
			s.Material = Enum.Material.Neon
			s.Parent = part
		end
	end
	part.Parent = run.folder
	run.tiles[tile.i] = { tile = tile, part = part }
end

-- достроить дорожку вперёд и убрать то, что далеко за туманом
local function maintain(run: Run, playerP: number, fogP: number)
	local t = Config.Track
	while run.gen.nextP < playerP + t.AheadDistance do
		local scale = run.speed / Config.Move.BaseSpeed
		buildTile(run, TrackGen.next(run.gen, scale))
	end
	while true do
		local e = run.tiles[run.firstAlive]
		if not e or e.tile.p0 + e.tile.len > fogP - t.BehindFog then
			break
		end
		e.part:Destroy()
		run.tiles[run.firstAlive] = nil
		run.firstAlive += 1
	end
end

local function publishStyle(run: Run)
	local p = run.player
	p:SetAttribute("TR_Jumps", run.jumps)
	p:SetAttribute("TR_Speed", run.speed)
	p:SetAttribute("TR_Actions", run.actions)
	p:SetAttribute("TR_Mult", Rules.mult(run.actions))
	p:SetAttribute("TR_Chain", table.concat(run.chain, " + "))
end

-- действие в комбо-цепочке (прыжок, позже: бег по стене, портал, рывок)
function Runs.addAction(p: Player, name: string)
	local run = runs[p]
	if not run or run.ended then
		return
	end
	run.actions += 1
	table.insert(run.chain, name)
	while #run.chain > Config.Style.ChainShown do
		table.remove(run.chain, 1)
	end
	publishStyle(run)
end

-- сброс комбо и скорости (стан). Смерть заканчивает забег целиком.
function Runs.resetCombo(p: Player)
	local run = runs[p]
	if not run then
		return
	end
	run.actions = 0
	run.jumps = 0
	table.clear(run.chain)
	run.speed = Config.Move.BaseSpeed
	local h = humanoidOf(p)
	if h then
		h.WalkSpeed = run.speed
	end
	publishStyle(run)
end

local function setState(p: Player, s: string)
	p:SetAttribute("TR_State", s)
end

local function endRun(run: Run, reason: string)
	if run.ended then
		return
	end
	run.ended = true
	local p = run.player
	runs[p] = nil
	usedSlots[run.slot] = nil

	local now = workspace:GetServerTimeNow()
	local time = if run.t0 then math.max(0, now - run.t0) else 0
	-- дистанция: самая дальняя точка, но не дальше засчитанной плитки (+ запас на её длину)
	local landedTile = run.tiles[run.landed]
	local cap = if landedTile then landedTile.tile.p0 + landedTile.tile.len + 10 else 0
	local studs = math.min(run.maxP, cap)
	local meters = Rules.meters(studs)
	local points = Rules.points(studs)
	local mult = Rules.mult(run.actions)
	local money = Rules.money(points, mult)

	local result = {
		reason = reason,
		time = time,
		meters = meters,
		points = points,
		mult = mult,
		money = money,
		jumps = run.jumps,
		newBestTime = false,
		newBestDist = false,
	}

	if p.Parent then
		local d = PlayerData.get(p)
		if d then
			result.newBestTime = time > d.BestTime
			result.newBestDist = meters > d.BestDist
			PlayerData.update(p, function(data)
				data.Runs += 1
				data.BestTime = math.max(data.BestTime, math.floor(time))
				data.BestDist = math.max(data.BestDist, meters)
			end)
			Runs.addMoney(p, money)
		end
		setState(p, "lobby")
		p:SetAttribute("TR_T0", nil)
		local h = humanoidOf(p)
		if h then
			h.WalkSpeed = Config.Move.BaseSpeed
		end
		if reason ~= "left" and reason ~= "reset" then
			Lobby.teleport(p)
		end
		Net.event("Result"):FireClient(p, result)
	end
	endedEvent:Fire(p, result)
	task.delay(1, function()
		run.folder:Destroy()
	end)
end

-- деньги меняет Metrics (через аналитику), если он подключён; иначе прямо
function Runs.addMoney(p: Player, amount: number)
	if Runs.moneyHook then
		Runs.moneyHook(p, amount)
	else
		p:SetAttribute("TR_Money", (p:GetAttribute("TR_Money") or 0) + amount)
	end
	PlayerData.update(p, function(d)
		d.Money = p:GetAttribute("TR_Money") or d.Money
	end)
end
Runs.moneyHook = nil :: ((Player, number) -> ())?

local function begin(p: Player)
	if runs[p] or p:GetAttribute("TR_State") ~= "lobby" then
		return
	end
	local h = humanoidOf(p)
	local hrp = hrpOf(p)
	if not h or not hrp or h.Health <= 0 then
		return
	end
	local slot = freeSlot()
	local t = Config.Track
	local folder = Instance.new("Folder")
	folder.Name = "Track_" .. p.Name
	folder.Parent = workspace:FindFirstChild("Tracks")
		or (function()
			local f = Instance.new("Folder")
			f.Name = "Tracks"
			f.Parent = workspace
			return f
		end)()

	local run: Run = {
		player = p,
		slot = slot,
		origin = Vector3.new(t.FirstLaneX + (slot - 1) * t.LaneSpacing, t.Y, 0),
		gen = TrackGen.new(math.random(1, 2 ^ 30)),
		folder = folder,
		tiles = {},
		firstAlive = 0,
		landed = 0,
		jumps = 0,
		actions = 0,
		chain = {},
		speed = Config.Move.BaseSpeed,
		t0 = nil,
		fogDelay = 0,
		maxP = 0,
		ended = false,
	}
	runs[p] = run
	maintain(run, 0, -1e9)

	p:SetAttribute("TR_OriginX", run.origin.X)
	p:SetAttribute("TR_OriginY", run.origin.Y)
	p:SetAttribute("TR_OriginZ", run.origin.Z)
	p:SetAttribute("TR_FogDelay", 0)
	publishStyle(run)
	setState(p, "countdown")

	-- ставим на стартовую плитку лицом вперёд и держим до конца отсчёта
	h.WalkSpeed = 0
	h.UseJumpPower = true
	h.JumpPower = 0
	hrp.AssemblyLinearVelocity = Vector3.zero
	p.Character:PivotTo(CFrame.new(world(run, 0, 3, 8)))
	startedEvent:Fire(p)

	task.delay(Config.CountdownSeconds, function()
		if run.ended then
			return
		end
		run.t0 = workspace:GetServerTimeNow()
		p:SetAttribute("TR_T0", run.t0)
		setState(p, "run")
		local hum = humanoidOf(p)
		if hum then
			hum.WalkSpeed = run.speed
			hum.JumpPower = Config.Move.JumpPower
		end
	end)
end

local function reject(p: Player, why: string)
	if RunService:IsStudio() then
		warn("[TR] landing rejected for " .. p.Name .. ": " .. why)
	end
end

local function onLanded(p: Player, index: any)
	local run = runs[p]
	if not run or run.ended or not run.t0 or typeof(index) ~= "number" then
		return
	end
	index = math.floor(index)
	if index <= run.landed then
		return
	end
	local e = run.tiles[index]
	local hrp = hrpOf(p)
	if not e or not hrp then
		return reject(p, "no tile " .. index)
	end
	-- главная проверка: игрок правда стоит на этой плитке (с запасом на пинг)
	local tile = e.tile
	local pos = hrp.Position
	local pp = progressOf(run, pos)
	local lx = pos.X - run.origin.X
	local margin = 4 + run.speed * 0.15
	if not (pp > tile.p0 - margin and pp < tile.p0 + tile.len + margin) then
		return reject(
			p,
			string.format("tile %d p=%.1f tile=%.1f..%.1f", index, pp, tile.p0, tile.p0 + tile.len)
		)
	end
	if math.abs(lx - tile.x) > tile.width / 2 + margin then
		return reject(
			p,
			string.format("tile %d x=%.1f tile=%.1f w=%.1f", index, lx, tile.x, tile.width)
		)
	end
	-- сервер видит игрока с задержкой, часто ещё в верхней точке прыжка (~+10 stud)
	if pos.Y < run.origin.Y - 2 or pos.Y > run.origin.Y + 14 then
		return reject(p, string.format("tile %d y=%.1f", index, pos.Y))
	end
	-- перескочил больше плиток, чем можно за прыжок: засчитываем, но как один прыжок
	run.landed = index
	run.jumps += 1
	run.speed = Rules.speed(run.jumps)
	local h = humanoidOf(p)
	if h then
		h.WalkSpeed = run.speed
	end
	Runs.addAction(p, "Jump")
	landedEvent:Fire(p, run.jumps)
end

local function tick()
	local now = workspace:GetServerTimeNow()
	for p, run in runs do
		local hrp = hrpOf(p)
		local h = humanoidOf(p)
		if not hrp or not h or h.Health <= 0 then
			endRun(run, "reset")
			continue
		end
		local pos = hrp.Position
		local pp = progressOf(run, pos)
		if run.t0 then
			run.maxP = math.max(run.maxP, pp)
			local fog = Rules.fogP(now - run.t0, run.fogDelay)
			maintain(run, pp, fog)
			if pos.Y < run.origin.Y - Config.Move.FallDeathDepth then
				endRun(run, "fall")
			elseif fog >= pp then
				endRun(run, "fog")
			end
		end
	end
end

function Runs.isRunning(p: Player): boolean
	return runs[p] ~= nil
end

-- для тестов: плитка с номером i (её центр сверху в мировых координатах)
function Runs.tileTop(p: Player, i: number): Vector3?
	local run = runs[p]
	local e = run and run.tiles[i]
	if not e then
		return nil
	end
	return world(run, e.tile.x, 0, e.tile.p0 + e.tile.len / 2)
end

function Runs.stop(p: Player, reason: string)
	local run = runs[p]
	if run then
		endRun(run, reason)
	end
end

function Runs.init(_, services)
	PlayerData = services.PlayerData
	Lobby = services.Lobby
end

function Runs.start()
	Net.event("Begin").OnServerEvent:Connect(begin)
	Net.event("Landed").OnServerEvent:Connect(onLanded)
	Net.event("Setting").OnServerEvent:Connect(function(p, name, value)
		if name == "AutoRun" and typeof(value) == "boolean" then
			PlayerData.update(p, function(d)
				d.Settings.AutoRun = value
			end)
		end
	end)

	local function onPlayer(p: Player)
		setState(p, "lobby")
		p.CharacterAdded:Connect(function(char)
			local run = runs[p]
			if run then
				endRun(run, "reset")
			end
			setState(p, "lobby")
			local h = char:WaitForChild("Humanoid") :: Humanoid
			h.WalkSpeed = Config.Move.BaseSpeed
			h.UseJumpPower = true
			h.JumpPower = Config.Move.JumpPower
		end)
	end
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(p)
		local run = runs[p]
		if run then
			endRun(run, "left")
		end
	end)
	RunService.Heartbeat:Connect(tick)
	Runs.begin = begin
end

return Runs
