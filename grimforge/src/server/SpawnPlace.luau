--!strict
-- П3: где появляется враг. Дизайн-док «Спавн врагов»: «Враги появляются сразу за краем экрана».
-- У каждого живого игрока своя видимая часть пола (ViewQuad, по его соотношению сторон экрана). Враг встаёт
-- на Config.Run.SpawnBeyondEdge студов за краем экрана своего игрока (считая от края тела врага), направление случайное.
-- Точка должна быть на карте, не в препятствии и вне экрана у всех живых игроков; не вышло: другое направление
-- (до SpawnTries). Совсем нет (игрок в углу карты): точка, которая дальше всех от экранов игроков, и счётчик Fallbacks.
-- Соотношение сторон присылает клиент (ScreenAspect.client); сервер берёт только Screen.MinAspect..MaxAspect
-- и не чаще раза в Screen.MinInterval секунд.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ViewQuad = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ViewQuad"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))

local run = Config.Run
local S = run.Screen

local SpawnPlace = {}

local aspects: { [Player]: number } = {}
local lastSet: { [Player]: number } = {}
local center = Vector3.zero
local limit = 0
local fallbacks = 0
local extend: { number } = {} -- Ск2: на сколько студов дальше по лучу пробовать, если у края экрана стена (пусто = как в лесу)

function SpawnPlace.SetExtend(list: { number })
	extend = list
end

-- середина карты на уровне пола и сколько от неё можно отойти по X и Z (RunDirector)
function SpawnPlace.SetMap(c: Vector3, l: number)
	center = c
	limit = l
end

function SpawnPlace.Listen(ev: RemoteEvent)
	ev.OnServerEvent:Connect(function(player: Player, aspect: any)
		if typeof(aspect) ~= "number" or aspect ~= aspect or aspect < S.MinAspect or aspect > S.MaxAspect then
			return
		end
		local now = os.clock()
		if now - (lastSet[player] or -math.huge) < S.MinInterval then
			return
		end
		lastSet[player] = now
		aspects[player] = aspect
		player:SetAttribute("ScreenAspect", aspect) -- видно в Studio, что сервер взял
	end)
	Players.PlayerRemoving:Connect(function(p)
		aspects[p] = nil
		lastSet[p] = nil
	end)
end

function SpawnPlace.Aspect(player: Player?): number
	return player and aspects[player] or S.DefaultAspect
end

-- сколько раз точки вне экрана не нашлось (для журнала волн)
function SpawnPlace.Fallbacks(): number
	return fallbacks
end

-- половина модели врага по диагонали (враг поворачивается), не меньше его Radius; у стаи ещё разброс стаи
local halfSize: { [string]: number } = {}
function SpawnPlace.BodyRadius(kind: string, elite: boolean?): number
	local cfg = (Config.Enemies :: any)[kind]
	if not cfg then
		return 0
	end
	local r = halfSize[kind]
	if not r then
		local half = cfg.Radius
		local models = ReplicatedStorage:FindFirstChild("Models")
		local m = models and models:FindFirstChild(cfg.Model or kind, true)
		if m and m:IsA("Model") then
			local s = m:GetExtentsSize()
			half = math.max(half, math.sqrt(s.X * s.X + s.Z * s.Z) / 2 * (cfg.Scale or 1))
		end
		halfSize[kind] = half
		r = half
	end
	local scale = if elite and cfg.CanBeElite then Config.Elite.Scale else 1
	return (r :: number) * scale + (if cfg.Flock then cfg.FlockSpread else 0)
end

-- П4: где на самом деле смотрит камера игрока. Клиентская камера плавно догоняет игрока (CombatCamera,
-- FollowSpeed), а сервер видит только игрока. Считаем ту же догоняющую точку на сервере: при рывке игрока
-- (откат, телепорт, быстрый бег) экран ещё на старом месте, и враг у края «нового» экрана попал бы на «старый»
local camAt: { [Player]: Vector3 } = {}
RunService.Heartbeat:Connect(function(dt)
	local k = 1 - math.exp(-Config.Camera.Combat.FollowSpeed * dt)
	for _, p in Players:GetPlayers() do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local cur = camAt[p]
			if not cur then
				camAt[p] = root.Position
			else
				camAt[p] = cur:Lerp(root.Position, k)
			end
		else
			camAt[p] = nil
		end
	end
end)
Players.PlayerRemoving:Connect(function(p)
	camAt[p] = nil
end)

local function planesOf(root: BasePart): { ViewQuad.Plane }
	local player = Players:GetPlayerFromCharacter(root.Parent)
	return ViewQuad.Planes(ViewQuad.Corners(root.Position, center.Y, SpawnPlace.Aspect(player)))
end

-- П4: четырёхугольник по догоняющей камере (если она заметно не там, где игрок)
local function lagPlanesOf(root: BasePart): { ViewQuad.Plane }?
	local player = Players:GetPlayerFromCharacter(root.Parent)
	local at = player and camAt[player]
	if at and (at - root.Position).Magnitude > run.Screen.LagMin then
		return ViewQuad.Planes(ViewQuad.Corners(at, center.Y, SpawnPlace.Aspect(player)))
	end
	return nil
end

local function inMap(p: Vector3): boolean
	return math.abs(p.X - center.X) <= limit and math.abs(p.Z - center.Z) <= limit
end

local function clampMap(p: Vector3): Vector3
	return Vector3.new(math.clamp(p.X, center.X - limit, center.X + limit), center.Y, math.clamp(p.Z, center.Z - limit, center.Z + limit))
end

-- насколько точка за краем ближайшего из экранов (меньше 0: на чьём-то экране)
local function offAll(views: { { ViewQuad.Plane } }, p: Vector3): number
	local d = math.huge
	for _, planes in views do
		d = math.min(d, ViewQuad.Dist(planes, p))
	end
	return d
end

-- roots: все живые игроки; root: у кого спавним; radius: BodyRadius врага.
-- toward (босс): сначала в сторону этой точки, потом соседние направления. Второй ответ: нашлась ли точка вне экранов
function SpawnPlace.Point(roots: { BasePart }, root: BasePart, radius: number, toward: Vector3?): (Vector3, boolean)
	local views = {}
	local own: { ViewQuad.Plane }? = nil
	for _, r in roots do
		local planes = planesOf(r)
		table.insert(views, planes)
		local lag = lagPlanesOf(r)
		if lag then
			table.insert(views, lag)
		end
		if r == root then
			own = planes
		end
	end
	if not own then
		own = planesOf(root)
		table.insert(views, own :: { ViewQuad.Plane })
		local lag = lagPlanesOf(root)
		if lag then
			table.insert(views, lag)
		end
	end
	local m = run.SpawnBeyondEdge + radius
	local o = root.Position
	local base = if toward then math.atan2(toward.Z - o.Z, toward.X - o.X) else nil
	local best, bestD = nil, -math.huge
	local function consider(p: Vector3)
		if EnemyService.IsFree(p, run.EdgeInset) then
			local d = offAll(views, p)
			if d > bestD then
				best, bestD = p, d
			end
		end
	end
	local function try(a: number): Vector3?
		local u = Vector3.new(math.cos(a), 0, math.sin(a))
		local t = ViewQuad.Exit(own :: { ViewQuad.Plane }, o, u, m)
		local p = Vector3.new(o.X + u.X * t, center.Y, o.Z + u.Z * t)
		if inMap(p) and EnemyService.IsFree(p, run.EdgeInset) and offAll(views, p) >= m - 1e-3 then
			return p
		end
		consider(clampMap(p))
		-- склеп: на этом луче точка попала в стену или слишком далеко по пути: пробуем дальше по тому же лучу
		for _, extra in extend do
			local q = Vector3.new(o.X + u.X * (t + extra), center.Y, o.Z + u.Z * (t + extra))
			if inMap(q) and EnemyService.IsFree(q, run.EdgeInset) and offAll(views, q) >= m - 1e-3 then
				return q
			end
		end
		return nil
	end
	for i = 1, run.SpawnTries do
		local a
		if base then
			local k = i // 2 -- 0, +1, -1, +2, -2 ... шага
			a = base + (if i % 2 == 0 then 1 else -1) * k * math.rad(S.TurnStep)
		else
			a = math.random() * 2 * math.pi
		end
		local p = try(a)
		if p then
			return p, true
		end
	end
	-- случайные не подошли (игрок у края карты: в большую часть сторон за экраном карты нет): весь круг по порядку
	local start = math.random() * 2 * math.pi
	for j = 0, S.Sweep - 1 do
		local p = try(start + j * 2 * math.pi / S.Sweep)
		if p then
			return p, true
		end
	end
	-- подходящих точек нет: углы и середины краёв карты тоже в выборе, берём самую дальнюю от экранов
	for sx = -1, 1 do
		for sz = -1, 1 do
			if sx ~= 0 or sz ~= 0 then
				consider(Vector3.new(center.X + sx * limit, center.Y, center.Z + sz * limit))
			end
		end
	end
	fallbacks += 1
	return best or clampMap(o), false
end

return SpawnPlace
