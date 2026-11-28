-- Забег: от кнопки Begin до экрана итогов.
--
-- У каждого игрока своя дорожка (своя полоса мира по X), бежим в сторону -Z.
-- Сервер строит плитки впереди и удаляет те, что ушли за туман, проверяет смерть (бездна или туман),
-- засчитывает прыжки (клиент говорит «приземлился на плитку n», сервер проверяет, что это правда),
-- поднимает скорость и множитель стиля, а в конце считает деньги и рекорды.
--
-- Что видит клиент (атрибуты игрока):
--   TR_State  "lobby" | "countdown" | "run" | "revive" (умер, думает над возрождением)
--   TR_OriginX, TR_OriginZ  где начало дорожки; TR_T0 время старта (workspace:GetServerTimeNow())
--   TR_FogDelay сдвиг тумана (остановки при возрождении), TR_Speed, TR_Jumps
--   TR_Actions, TR_Mult, TR_Chain  комбо-строка («Jump + Jump + ...»)
--   TR_Loc     локация, в которой сейчас игрок (School / Hell / Parking / Forest / Cave)
--   TR_Dist    сколько метров пробежал (для полоски игроков справа сверху, раз в 0,25 с)
--
-- Локации: через Config.Locations.PortalSeconds секунд в локации впереди строится стеклянный портал,
-- за ним плитки уже новой локации. Пролетел стекло: +Portal в комбо, клиенту ремоут Portal (замедление).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local TrackGen = require(Shared.TrackGen)
local Net = require(Shared.Net)
local Locations = require(script.Parent.Parent.Lib.Locations)

local Runs = {}

local PlayerData, Lobby

-- Откуда берутся плитки. У одиночного забега свой источник, у пати общий: все бегут по
-- одинаковым плиткам (каждый по своей копии на своей полосе), поэтому видят друг друга
-- на той же дорожке, но друг другу не мешают.
type Source = {
	gen: TrackGen.Gen,
	tiles: { [number]: TrackGen.Tile },
	seed: number,
	buildLoc: string, -- в какой локации строятся новые плитки
	locT: number?, -- когда первый из игроков попал в текущую локацию
	portalP: number?, -- построенный, но ещё никем не пройденный портал
	members: number,
	dashAll: boolean?, -- у всех бегущих куплен Dash: можно ставить дыры для рывка
	djAll: boolean?, -- у всех куплен двойной прыжок (дыра для рывка тогда длиннее)
}

type Run = {
	player: Player,
	slot: number,
	origin: Vector3, -- верх стартовой плитки, центр её начала
	src: Source,
	built: number, -- номер последней построенной у себя плитки
	folder: Folder,
	tiles: { [number]: { tile: TrackGen.Tile, part: BasePart } },
	firstAlive: number,
	landed: number, -- номер последней засчитанной плитки
	jumps: number,
	actions: number,
	chain: { string },
	banked: number, -- деньги, зафиксированные при сбросе множителя (стан, стекло без удара)
	bankedStuds: number, -- до какого места дороги они уже посчитаны
	speed: number,
	t0: number?,
	fogDelay: number,
	cleanFrom: number?, -- с какого момента бег чистый (старт или последний стан), для разгона
	maxP: number,
	ended: boolean,
	seed: number,
	loc: string, -- где сейчас игрок
	portalQ: { { p: number, to: string } }, -- построенные, но ещё не пройденные порталы
	punchedP: number?, -- по какому порталу уже ударил (стекло разбито кулаком)
	lastPunch: number,
	surges: number, -- сколько рывков накоплено (по одному за портал, до Config.Surge.Max)
	surgeUntil: number?,
	slid: { [number]: boolean }, -- под какими лампами уже проскользил
	portals: number,
	bonus: number, -- прибавка скорости сверх прыжков (бег по стене), сбрасывается станом
	walls: { [number]: boolean }, -- за какие стены уже дали Wall Run
	hazards: { [number]: { p: number, kind: string, t0: number?, hit: boolean?, smashed: boolean? } },
	passive: number, -- прибавка скорости от пассивки Fast Start (остаётся и после стана)
	moneyBoost: number, -- пассивка Money Boost: +доля денег
	djTile: number, -- на какой плитке уже был двойной прыжок
	lastDash: number,
	lastSlideJump: number,
	boostUsed: boolean,
	revives: number,
	pending: { reason: string, at: number, deadline: number, bought: boolean? }?, -- ждём ответа о возрождении -- опасности по номеру плитки
	stuns: number,
	distAt: number, -- когда последний раз публиковали TR_Dist
}

local runs: { [Player]: Run } = {}

local Shop

-- текущая скорость: прыжки + бонусы (стена, ускорение) + пассивка
local function speedOf(run: Run): number
	local surge = if run.surgeUntil then Config.Surge.Speed else 0
	local clean = if run.cleanFrom then workspace:GetServerTimeNow() - run.cleanFrom else 0
	return Rules.speed(run.jumps, run.bonus + run.passive + surge, clean)
end
local usedSlots: { [number]: boolean } = {}

local endedEvent = Instance.new("BindableEvent")
Runs.ended = endedEvent.Event -- (player, result)
local landedEvent = Instance.new("BindableEvent")
Runs.landed = landedEvent.Event -- (player, jumps)
local startedEvent = Instance.new("BindableEvent")
Runs.started = startedEvent.Event -- (player)
local reviveEvent = Instance.new("BindableEvent")
Runs.revived = reviveEvent.Event -- (player, revivesThisRun)
local stunEvent = Instance.new("BindableEvent")
Runs.stunned = stunEvent.Event -- (player, hazardKind)
local wallRunEvent = Instance.new("BindableEvent")
Runs.wallRun = wallRunEvent.Event -- (player)
local portalEvent = Instance.new("BindableEvent")
Runs.portal = portalEvent.Event -- (player, newLoc, portalsThisRun)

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
	local part = Locations.build(run.origin, tile, run.folder, run.seed)
	run.tiles[tile.i] = { tile = tile, part = part }
	if tile.portal then
		table.insert(run.portalQ, { p = tile.p0 + 2, to = tile.loc })
	end
	if tile.hazard then
		run.hazards[tile.i] = { p = part:GetAttribute("HazP"), kind = tile.hazard }
	end
end

-- случайная локация, но не та же, что сейчас
local function otherLoc(rng: Random, cur: string?): string
	local list = {}
	for _, name in Config.Locations.Order do
		if name ~= cur then
			table.insert(list, name)
		end
	end
	return list[rng:NextInteger(1, #list)]
end

-- можно ли сейчас поставить дыру для рывка (Config.DashGap): у всех есть Dash, игрок давно
-- без стана (прыжки копятся, скорость растёт), позади чисто (опасности и стены далеко),
-- портал не скоро. Шанс растёт со скоростью. Возвращает длину дыры или nil
local function dashGapFor(src: Source, run: Run?, speed: number, inLoc: number?, ahead: number): number?
	local d = Config.DashGap
	local g = src.gen
	local i = g.index + 1
	if not src.dashAll or not run or run.jumps < d.SteadyJumps then
		return nil
	end
	if i < d.FirstTile or i - g.lastDash < d.MinTilesBetween or i - g.lastHazard < d.CleanTiles then
		return nil
	end
	if i - g.lastChasm < 3 or g.forceWallX then
		return nil
	end
	-- портал вот-вот (плитка за ним может уйти вбок)
	if src.portalP or (inLoc and inLoc + ahead >= Config.Locations.PortalSeconds - 5) then
		return nil
	end
	local chance = d.Chance * math.clamp(speed / Config.Move.BaseSpeed, 1, 2.5)
	if g.rng:NextNumber() >= chance then
		return nil
	end
	return Rules.dashGapLen(speed, src.djAll)
end

-- плитка номер i из источника (если её ещё нет, генерируем): обычная в текущей локации
-- или портал в новую. Портал ставим так, чтобы игрок добежал до него примерно через
-- PortalSeconds в локации. run = чей забег достраивает (для дыры с рывком)
local function sourceTile(src: Source, i: number, playerP: number, speed: number, now: number, run: Run?): TrackGen.Tile
	while src.gen.index < i do
		local scale = speed / Config.Move.BaseSpeed
		local tile: TrackGen.Tile? = nil
		local inLoc = if src.locT then now - src.locT else nil
		local ahead = (src.gen.nextP - playerP) / math.max(speed, 1)
		if inLoc and not src.portalP then
			if inLoc + ahead >= Config.Locations.PortalSeconds then
				local to = otherLoc(src.gen.rng, src.buildLoc)
				src.buildLoc = to
				tile = TrackGen.next(src.gen, scale, TrackGen.optsFor(to, true))
				src.portalP = (tile :: TrackGen.Tile).p0 + 2
			end
		end
		if not tile then
			local opts = TrackGen.optsFor(src.buildLoc)
			opts.dashLen = dashGapFor(src, run, speed, inLoc, ahead)
			tile = TrackGen.next(src.gen, scale, opts)
		end
		local t = tile :: TrackGen.Tile
		src.tiles[t.i] = t
	end
	return src.tiles[i]
end

-- достроить дорожку вперёд и убрать то, что далеко за туманом
local function maintain(run: Run, playerP: number, fogP: number, now: number)
	local t = Config.Track
	while true do
		local tile = sourceTile(run.src, run.built + 1, playerP, run.speed, now, run)
		if tile.p0 >= playerP + t.AheadDistance then
			break
		end
		buildTile(run, tile)
		run.built = tile.i
	end
	while true do
		local e = run.tiles[run.firstAlive]
		if not e or e.tile.p0 + e.tile.len > fogP - t.BehindFog then
			break
		end
		e.part:Destroy()
		run.tiles[run.firstAlive] = nil
		run.hazards[run.firstAlive] = nil
		run.firstAlive += 1
	end
end

local function publishStyle(run: Run)
	local p = run.player
	p:SetAttribute("TR_Jumps", run.jumps)
	p:SetAttribute("TR_Speed", run.speed)
	p:SetAttribute("TR_Surge", run.surges)
	p:SetAttribute("TR_SurgeUntil", run.surgeUntil)
	p:SetAttribute("TR_Actions", run.actions)
	p:SetAttribute("TR_Mult", Rules.mult(run.actions))
	p:SetAttribute("TR_Chain", table.concat(run.chain, " + "))
	p:SetAttribute("TR_Banked", run.banked)
	p:SetAttribute("TR_BankedStuds", run.bankedStuds)
end

-- засчитанная дистанция: самая дальняя точка, но не дальше засчитанной плитки (+ запас на её длину)
local function countedStuds(run: Run): number
	local landedTile = run.tiles[run.landed]
	local cap = if landedTile then landedTile.tile.p0 + landedTile.tile.len + 10 else 0
	return math.min(run.maxP, cap)
end

-- перед сбросом множителя: уже набранное "метры × множитель" фиксируется и не сгорает,
-- дальше очки копятся заново с новым множителем
local function bank(run: Run)
	local studs = math.max(run.bankedStuds, countedStuds(run))
	local points = Rules.points(studs) - Rules.points(run.bankedStuds)
	run.banked += Rules.money(points, Rules.mult(run.actions))
	run.bankedStuds = studs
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

-- сброс комбо и части скорости (стан). Смерть заканчивает забег целиком.
function Runs.resetCombo(p: Player)
	local run = runs[p]
	if not run then
		return
	end
	local surge = if run.surgeUntil then Config.Surge.Speed else 0
	local gained = math.max(0, run.speed - surge - run.passive - Config.Move.BaseSpeed)
	bank(run)
	run.actions = 0
	run.jumps = 0
	run.bonus = gained * Config.Move.StunKeep
	if run.cleanFrom then
		run.cleanFrom = workspace:GetServerTimeNow()
	end
	table.clear(run.chain)
	run.speed = speedOf(run)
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
	-- время на раздумья о возрождении в забег не входит
	local paused = if run.pending then now - run.pending.at else 0
	local time = if run.t0 then math.max(0, now - run.t0 - paused) else 0
	local studs = math.max(run.bankedStuds, countedStuds(run))
	local meters = Rules.meters(studs)
	-- очки после последнего сброса × текущий множитель + то, что зафиксировано раньше
	local points = Rules.points(studs) - Rules.points(run.bankedStuds)
	local mult = Rules.mult(run.actions)
	local money = math.floor((run.banked + Rules.money(points, mult)) * (1 + run.moneyBoost))

	local result = {
		reason = reason,
		time = time,
		meters = meters,
		points = points,
		mult = mult,
		banked = run.banked,
		money = money,
		jumps = run.jumps,
		portals = run.portals,
		moneyBoost = run.moneyBoost,
		revives = run.revives,
		stuns = run.stuns,
		newBestTime = false,
		newBestDist = false,
	}

	run.src.members -= 1
	if p.Parent then
		p:SetAttribute("TR_Surge", nil)
		p:SetAttribute("TR_SurgeUntil", nil)
		p:SetAttribute("TR_Dist", nil)
		p:SetAttribute("TR_Banked", nil)
		p:SetAttribute("TR_BankedStuds", nil)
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
		p:SetAttribute("TR_ReviveUntil", nil)
		local root = hrpOf(p)
		if root then
			root.Anchored = false
		end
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

local function newSource(startLoc: string?): Source
	local seed = math.random(1, 2 ^ 30)
	local rng = Random.new(seed)
	local loc = if startLoc and Config.Locations[startLoc] then startLoc else otherLoc(rng, nil)
	return {
		gen = TrackGen.new(seed),
		tiles = {},
		seed = seed,
		buildLoc = loc,
		locT = nil,
		portalP = nil,
		members = 0,
	}
end

local function begin(p: Player, startLoc: string?, shared: Source?)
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

	local src = shared or newSource(startLoc)
	src.members += 1
	-- дыры для рывка только если Dash есть у всех, кто бежит по этим плиткам
	src.dashAll = src.dashAll ~= false and Shop.has(p, "Dash")
	src.djAll = src.djAll ~= false and Shop.has(p, "DoubleJump")
	local seed = src.seed
	local loc = src.buildLoc
	local run: Run = {
		player = p,
		slot = slot,
		origin = Vector3.new(t.FirstLaneX + (slot - 1) * t.LaneSpacing, t.Y, 0),
		src = src,
		built = -1,
		folder = folder,
		tiles = {},
		firstAlive = 0,
		landed = 0,
		jumps = 0,
		actions = 0,
		chain = {},
		banked = 0,
		bankedStuds = 0,
		speed = Config.Move.BaseSpeed + Shop.passive(p, "StartSpeed"),
		t0 = nil,
		fogDelay = 0,
		maxP = 0,
		ended = false,
		seed = seed,
		loc = loc,
		portalQ = {},
		punchedP = nil,
		lastPunch = -1e9,
		surges = 0,
		surgeUntil = nil,
		slid = {},
		portals = 0,
		bonus = 0,
		walls = {},
		hazards = {},
		stuns = 0,
		passive = Shop.passive(p, "StartSpeed"),
		moneyBoost = Shop.passive(p, "MoneyBoost"),
		djTile = -1,
		lastDash = -1e9,
		lastSlideJump = -1e9,
		boostUsed = false,
		revives = 0,
		pending = nil,
		distAt = 0,
	}
	runs[p] = run
	maintain(run, 0, -1e9, 0)

	p:SetAttribute("TR_OriginX", run.origin.X)
	p:SetAttribute("TR_OriginY", run.origin.Y)
	p:SetAttribute("TR_OriginZ", run.origin.Z)
	p:SetAttribute("TR_FogDelay", 0)
	p:SetAttribute("TR_Loc", loc)
	p:SetAttribute("TR_StunUntil", nil)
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
		run.cleanFrom = run.t0
		if not run.src.locT then
			run.src.locT = run.t0
		end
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
	local margin = 4 + run.speed * 0.3 -- ~0,3 с запаздывания: на высокой скорости это 15+ stud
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
	run.speed = speedOf(run)
	local h = humanoidOf(p)
	if h then
		h.WalkSpeed = run.speed
	end
	Runs.addAction(p, "Jump")
	landedEvent:Fire(p, run.jumps)
end

-- клиент: «пробежал по стене после плитки index». Проверяем, что стена есть
-- и игрок правда в её конце у стены, а не в пропасти.
local function onWallRun(p: Player, index: any)
	local run = runs[p]
	if not run or run.ended or not run.t0 or typeof(index) ~= "number" then
		return
	end
	index = math.floor(index)
	local e = run.tiles[index]
	local hrp = hrpOf(p)
	if run.walls[index] or not e or not e.tile.wallSide or not hrp then
		return
	end
	local tile = e.tile
	local pos = hrp.Position
	local pp = progressOf(run, pos)
	local wallEnd = tile.p0 + tile.len + tile.gapAfter
	local margin = 6 + run.speed * 0.15
	if pp < wallEnd - margin - 6 or pp > wallEnd + margin + 10 then
		return reject(p, string.format("wall %d p=%.1f end=%.1f", index, pp, wallEnd))
	end
	if math.abs(pos.X - run.origin.X - (tile.wallX :: number)) > 12 then
		return reject(p, string.format("wall %d far from wall", index))
	end
	if pos.Y < run.origin.Y - 3 then
		return reject(p, string.format("wall %d y=%.1f", index, pos.Y))
	end
	run.walls[index] = true
	run.bonus += Config.WallRun.SpeedBoost
	run.speed = speedOf(run)
	local h = humanoidOf(p)
	if h then
		h.WalkSpeed = run.speed
	end
	Runs.addAction(p, "Wall Run")
	wallRunEvent:Fire(p)
end

-- опасность срабатывает, когда игрок за (Warn + Lead) секунд до неё по своей скорости.
-- Время старта пишем в атрибут плитки HazT0: клиент по нему рисует предупреждение и саму опасность.
local function triggerHazards(run: Run, pp: number, now: number)
	local hz = Config.Hazards
	for i, h in run.hazards do
		if not h.t0 and pp >= h.p - run.speed * (hz.Warn + hz.Lead) then
			h.t0 = now
			local e = run.tiles[i]
			if e then
				e.part:SetAttribute("HazT0", now)
			end
		end
	end
end

-- клиент: «задел опасность на плитке index». Проверяем, что она уже сработала и игрок рядом.
local function onHit(p: Player, index: any)
	local run = runs[p]
	if not run or run.ended or not run.t0 or typeof(index) ~= "number" then
		return
	end
	local h = run.hazards[math.floor(index)]
	local hrp = hrpOf(p)
	if not h or not h.t0 or h.hit or h.smashed or not hrp then
		return
	end
	local now = workspace:GetServerTimeNow()
	local hz = Config.Hazards
	if now < h.t0 + 0.4 then
		return reject(p, "hazard too early")
	end
	local pp = progressOf(run, hrp.Position)
	-- демон летит за игроком, поэтому от своего места может быть дальше
	local far = if h.kind == "Demon" then 30 + run.speed * 0.5 else 14 + run.speed * 0.25
	if math.abs(pp - h.p) > far then
		return reject(p, string.format("hazard far p=%.1f haz=%.1f", pp, h.p))
	end
	h.hit = true
	run.stuns += 1
	Runs.resetCombo(p)
	p:SetAttribute("TR_StunUntil", now + hz.StunSeconds)
	stunEvent:Fire(p, h.kind)
end

-- пролетел стекло портала: новая локация, клиенту замедление и осколки.
-- Разбил кулаком (Punch незадолго до стекла): +Portal Punch в комбо.
-- Влетел без удара: стекло бьёт тебя, комбо-цепочка сгорает (скорость остаётся).
-- Каждый портал даёт один рывок (Surge), они копятся до Config.Surge.Max.
local function crossPortal(run: Run, now: number)
	local portal = table.remove(run.portalQ, 1)
	if not portal then
		return
	end
	local p = run.player
	local src = run.src
	if src.portalP == portal.p then
		-- первый из пати, кто прошёл: дальше считаем время в новой локации
		src.portalP = nil
		src.locT = now
	end
	run.loc = portal.to
	run.portals += 1
	local punched = run.punchedP == portal.p
	run.punchedP = nil
	run.surges = math.min(run.surges + 1, Config.Surge.Max)
	p:SetAttribute("TR_Loc", portal.to)
	if punched then
		Runs.addAction(p, "Portal Punch")
	else
		bank(run)
		run.actions = 0
		table.clear(run.chain)
		publishStyle(run)
	end
	Net.event("Portal"):FireClient(p, portal.to, punched)
	portalEvent:Fire(p, portal.to, run.portals)
	-- стекло разбивает клиент у себя, сервер просто убирает его чуть позже
	for _, e in run.tiles do
		if e.tile.portal then
			local glass = e.part:FindFirstChild("PortalGlass")
			if glass and glass:GetAttribute("P") == portal.p then
				task.delay(1.5, function()
					glass:Destroy()
				end)
			end
		end
	end
end

---------------------------------------------------------------- возрождение
-- Умер, но есть Revive (или можно купить за Robux): забег на паузе, игрок стоит на последней плитке,
-- клиент показывает вопрос. Возродился: таймер забега сдвигается на паузу, туман отодвигается назад
-- так, будто он стоял ReviveFogSeconds секунд.

local function safeSpot(run: Run): Vector3
	local e = run.tiles[run.landed] or run.tiles[run.firstAlive]
	if not e then
		return world(run, 0, 3, run.maxP)
	end
	return world(run, e.tile.x, 3, e.tile.p0 + math.min(e.tile.len / 2, 6))
end

local function die(run: Run, reason: string)
	local p = run.player
	local sh = Config.Shop
	local canItem = Shop.has(p, "Revive")
	local canBuy = sh.ReviveProductId ~= 0
	if run.revives >= sh.MaxRevivesPerRun or not (canItem or canBuy) then
		return endRun(run, reason)
	end
	local now = workspace:GetServerTimeNow()
	run.pending = { reason = reason, at = now, deadline = now + sh.ReviveSeconds }
	local hrp = hrpOf(p)
	if hrp then
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.Anchored = true
		p.Character:PivotTo(CFrame.new(safeSpot(run)))
	end
	p:SetAttribute("TR_ReviveUntil", run.pending.deadline)
	p:SetAttribute("TR_ReviveReason", reason)
	setState(p, "revive")
end

local function revive(run: Run)
	local pending = run.pending
	if not pending or run.ended then
		return
	end
	local p = run.player
	local now = workspace:GetServerTimeNow()
	run.pending = nil
	-- пауза не считается во время забега
	local pause = now - pending.at
	run.t0 = (run.t0 :: number) + pause
	if run.cleanFrom then
		run.cleanFrom += pause
	end
	if run.src.locT and run.src.members <= 1 then
		run.src.locT += pause
	end
	p:SetAttribute("TR_T0", run.t0)
	local hrp = hrpOf(p)
	local spot = safeSpot(run)
	if hrp then
		p.Character:PivotTo(CFrame.new(spot))
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.Anchored = false
	end
	-- туман встаёт на время: ставим его так далеко, сколько он прошёл бы за ReviveFogSeconds
	local t = now - (run.t0 :: number)
	local gap = Rules.fogSpeed(t) * Config.Shop.ReviveFogSeconds + 10
	local want = progressOf(run, spot) - gap
	run.fogDelay = math.max(run.fogDelay, Rules.fogP(t, 0) - want)
	p:SetAttribute("TR_FogDelay", run.fogDelay)
	run.revives += 1
	p:SetAttribute("TR_ReviveUntil", nil)
	local h = humanoidOf(p)
	if h then
		h.WalkSpeed = run.speed
	end
	setState(p, "run")
	reviveEvent:Fire(p, run.revives)
end

-- ответ клиента: "use" (потратить Revive), "buy" (купить за Robux), "no"
local function onRevive(p: Player, choice: any)
	local run = runs[p]
	local pending = run and run.pending
	if not run or not pending then
		return
	end
	if choice == "use" then
		if Shop.take(p, "Revive") then
			revive(run)
		end
	elseif choice == "buy" then
		if not pending.bought and Shop.promptRevive(p) then
			pending.bought = true
			pending.deadline += 20 -- время на окно покупки
			p:SetAttribute("TR_ReviveUntil", pending.deadline)
		end
	elseif choice == "no" then
		endRun(run, pending.reason)
	end
end

-- купил Revive за Robux, пока ждал: возрождаем сразу
function Runs.reviveIfPending(p: Player)
	local run = runs[p]
	if run and run.pending and Shop.take(p, "Revive") then
		revive(run)
	end
end

---------------------------------------------------------------- способности из магазина
-- Двигает персонажа клиент, сервер проверяет, что способность куплена и не чаще, чем можно,
-- и записывает трюк в комбо.

local function onAbility(p: Player, name: any, arg: any)
	local run = runs[p]
	if not run or run.ended or not run.t0 or run.pending then
		return
	end
	local now = workspace:GetServerTimeNow()
	local sh = Config.Shop
	if name == "DoubleJump" then
		if Shop.has(p, "DoubleJump") and run.djTile ~= run.landed then
			run.djTile = run.landed
			Runs.addAction(p, "Double Jump")
		end
	elseif name == "Dash" then
		if Shop.has(p, "Dash") and now - run.lastDash >= sh.DashCooldown - 0.3 then
			run.lastDash = now
			Runs.addAction(p, "Dash")
		end
	elseif name == "Boost" then
		if not run.boostUsed and Shop.take(p, "Boost") then
			run.boostUsed = true
			run.bonus += sh.BoostSpeed
			run.speed = speedOf(run)
			local h = humanoidOf(p)
			if h then
				h.WalkSpeed = run.speed
			end
			Runs.addAction(p, "Boost")
		end
	elseif name == "Punch" then
		if now - run.lastPunch < Config.Punch.Cooldown - 0.15 then
			return
		end
		run.lastPunch = now
		-- попал по стене или демону (клиент говорит, по какой опасности): трюк в комбо
		if typeof(arg) == "number" then
			local h = run.hazards[math.floor(arg)]
			local hrp = hrpOf(p)
			if h and h.t0 and not h.hit and not h.smashed and hrp then
				local d = math.abs(progressOf(run, hrp.Position) - h.p)
				if h.kind == "Smash" and d < Config.Punch.Reach + 8 + run.speed * 0.3 then
					h.smashed = true
					Runs.addAction(p, "Smash")
				elseif h.kind == "Demon" and now >= h.t0 + 0.6 and d < 30 + run.speed * 0.5 then
					h.smashed = true
					Runs.addAction(p, "Demon Punch")
				end
			end
		end
		-- рядом стекло портала: удар его разбивает
		local portal = run.portalQ[1]
		local hrp = hrpOf(p)
		if portal and hrp then
			local pp = progressOf(run, hrp.Position)
			local d = portal.p - pp
			if d > -4 and d < Config.Punch.PortalReach + 8 + run.speed * 0.3 then
				run.punchedP = portal.p
			end
		end
	elseif name == "SlideJump" then
		-- прыжок из скольжения: +10% скорости, не чаще раза в JumpCooldown секунд
		local sl = Config.Slide
		if now - run.lastSlideJump >= sl.JumpCooldown - 0.2 then
			run.lastSlideJump = now
			local surge = if run.surgeUntil then Config.Surge.Speed else 0
			run.bonus += (run.speed - surge) * sl.JumpBoost
			run.speed = speedOf(run)
			local h = humanoidOf(p)
			if h then
				h.WalkSpeed = run.speed
			end
			Runs.addAction(p, "Slide Jump")
		end
	elseif name == "Surge" then
		if run.surges > 0 then
			run.surges -= 1
			-- рывок во время рывка продлевает его
			run.surgeUntil = math.max(run.surgeUntil or now, now) + Config.Surge.Seconds
			run.speed = speedOf(run)
			local h = humanoidOf(p)
			if h then
				h.WalkSpeed = run.speed
			end
			Runs.addAction(p, "Surge")
		end
	elseif name == "Slide" and typeof(arg) == "number" then
		-- проскользил под лампой: трюк в комбо (одна лампа = один раз)
		local i = math.floor(arg)
		local h = run.hazards[i]
		local hrp = hrpOf(p)
		if h and (h.kind == "Lamp" or h.kind == "Bats") and h.t0 and not h.hit and not run.slid[i] and hrp then
			local pp = progressOf(run, hrp.Position)
			if math.abs(pp - h.p) < 10 + run.speed * 0.3 then
				run.slid[i] = true
				Runs.addAction(p, "Slide")
			end
		end
	end
end

-- чем кончился забег при падении, по локации (текст на экране итогов)
local DEATH_REASON = { School = "fall", Hell = "lava", Parking = "asphalt", Forest = "river", Cave = "river" }

local function tick()
	local now = workspace:GetServerTimeNow()
	for p, run in runs do
		local hrp = hrpOf(p)
		local h = humanoidOf(p)
		if not hrp or not h or h.Health <= 0 then
			endRun(run, "reset")
			continue
		end
		if run.pending then
			-- ждём ответа о возрождении; время вышло = смерть
			if now > run.pending.deadline then
				endRun(run, run.pending.reason)
			end
			continue
		end
		local pos = hrp.Position
		local pp = progressOf(run, pos)
		if run.t0 then
			run.maxP = math.max(run.maxP, pp)
			if now - run.distAt >= 0.25 then
				run.distAt = now
				p:SetAttribute("TR_Dist", Rules.meters(run.maxP))
			end
			-- цунами не отстаёт дальше MaxBehind: подтягиваем его за игроком
			local lagged = run.maxP - Config.Fog.MaxBehind
			if Rules.fogP(now - run.t0, run.fogDelay) < lagged then
				run.fogDelay = Rules.fogP(now - run.t0, 0) - lagged
				if math.abs(run.fogDelay - (p:GetAttribute("TR_FogDelay") or 0)) > 2 then
					p:SetAttribute("TR_FogDelay", run.fogDelay)
				end
			end
			local fog = Rules.fogP(now - run.t0, run.fogDelay)
			maintain(run, pp, fog, now)
			triggerHazards(run, pp, now)
			local nextPortal = run.portalQ[1]
			if nextPortal and pp >= nextPortal.p then
				crossPortal(run, now)
			end
			if run.surgeUntil and now >= run.surgeUntil then
				run.surgeUntil = nil
			end
			-- скорость растёт и сама (разгон за чистый бег): обновляем 4 раза в секунду
			local want = speedOf(run)
			if math.abs(want - run.speed) > 0.25 then
				run.speed = want
				h.WalkSpeed = run.speed
				publishStyle(run)
			end
			local locCfg = Config.Locations[run.loc]
			local depth = (locCfg and locCfg.FallDeathDepth) or Config.Move.FallDeathDepth
			if pos.Y < run.origin.Y - depth then
				die(run, DEATH_REASON[run.loc] or "fall")
			elseif fog >= pp then
				die(run, "fog")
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
	Shop = services.Shop
end

function Runs.start()
	local function onBegin(p: Player)
		-- в пати старт жмёт только лидер, и бегут все (Party.onBegin решает)
		if Runs.partyHook and Runs.partyHook(p) then
			return
		end
		begin(p) -- стартовую локацию клиент не выбирает
	end
	Net.event("Begin").OnServerEvent:Connect(onBegin)
	-- вошёл в портал в лобби = то же, что кнопка BEGIN
	Lobby.onEnter = onBegin
	Net.event("Landed").OnServerEvent:Connect(onLanded)
	Net.event("WallRun").OnServerEvent:Connect(onWallRun)
	Net.event("Hit").OnServerEvent:Connect(onHit)
	Net.event("Ability").OnServerEvent:Connect(onAbility)
	Net.event("Revive").OnServerEvent:Connect(onRevive)
	-- настройки (вкл/выкл) и подсказки обучения: ("Hint", id) показана, ("ResetHints") показать заново
	local BOOL_SETTINGS = { AutoRun = true, SpeedFov = true, WallTilt = true, Shake = true, Music = true, Hints = true }
	Net.event("Setting").OnServerEvent:Connect(function(p, name, value)
		if BOOL_SETTINGS[name] and typeof(value) == "boolean" then
			PlayerData.update(p, function(d)
				d.Settings[name] = value
			end)
		elseif name == "Hint" and typeof(value) == "string" and #value <= 24 then
			PlayerData.update(p, function(d)
				local n = 0
				for _ in d.Tutorial do
					n += 1
				end
				if n < 40 then
					d.Tutorial[value] = true
				end
			end)
		elseif name == "ResetHints" then
			PlayerData.update(p, function(d)
				table.clear(d.Tutorial)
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

Runs.partyHook = nil :: ((Player) -> boolean)?

-- забег для пати: все игроки стартуют одновременно на одинаковых плитках (общий источник)
function Runs.beginGroup(players: { Player }, startLoc: string?)
	local src = newSource(startLoc)
	for _, p in players do
		begin(p, startLoc, src)
	end
end

return Runs
