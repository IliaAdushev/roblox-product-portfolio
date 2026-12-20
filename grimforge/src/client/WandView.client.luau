--!strict
-- Огненная палочка на клиенте (задача 1.9): только то, что видно. Полёт фаербола тем же расчётом,
-- что на сервере (WandMath), к последнему присланному сервером месту цели; взрыв и пятно с угольками
-- в точке, которую прислал сервер, в тот же момент, что и урон (EnemyHit приходит в том же кадре).
-- Шары, взрывы и пятна берутся из запаса и возвращаются туда. Вид: Config.Fireball (вариант A или B).
-- Клавиша Config.Weapons.FireWand.ToggleKey включает и выключает палочку, только в Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then -- Р3: в SafeMode тоже молчим
	return -- Р1: палочка только на сервере забега
end
local FxKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FxKit"))
local WandMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WandMath"))

local fb = Config.Fireball
local look = fb.Variants[fb.Variant] or fb.Variants.A
local wandRemotes = ReplicatedStorage:WaitForChild("WandRemotes")
local enemyRemotes = ReplicatedStorage:WaitForChild("EnemyRemotes")

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local PARKED = CFrame.new(0, -500, 0)
local folder = Instance.new("Folder")
folder.Name = "WandFx"
folder.Parent = workspace

local function ghost(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size
	p.CFrame = PARKED
	p.Parent = folder
	return p
end

-- ---------------------------------------------------------------- последнее место врагов от сервера

local enemyPos: { [number]: Vector3 } = {}
enemyRemotes:WaitForChild("EnemySpawned").OnClientEvent:Connect(function(id: number, _kind: string, pos: Vector3)
	enemyPos[id] = pos
end)
enemyRemotes:WaitForChild("EnemySnapshot").OnClientEvent:Connect(function(list: { number })
	for i = 1, #list, 3 do
		local old = enemyPos[list[i]]
		enemyPos[list[i]] = Vector3.new(list[i + 1], old and old.Y or 0, list[i + 2])
	end
end)
enemyRemotes:WaitForChild("EnemyDied").OnClientEvent:Connect(function(id: number)
	enemyPos[id] = nil
end)
enemyRemotes:WaitForChild("EnemiesCleared").OnClientEvent:Connect(function()
	table.clear(enemyPos)
end)

-- ---------------------------------------------------------------- запасы

type Ball = { part: Part, emitters: { ParticleEmitter }, tail: { ParticleEmitter }, light: PointLight } -- tail: Лг1, хвост метеорита
type Blast = { part: Part, point: Attachment, emitters: { [string]: { e: ParticleEmitter, n: number } }, light: PointLight }
type Scorch = { part: Part, embers: ParticleEmitter }

local function pool<T>(make: () -> T): { take: () -> T, give: (T) -> () }
	local free: { T } = {}
	return {
		take = function(): T
			return table.remove(free) or make()
		end,
		give = function(x: T)
			table.insert(free, x)
		end,
	}
end

local balls = pool(function(): Ball
	local part = ghost("Fireball", Vector3.new(0.2, 0.2, 0.2))
	local att = Instance.new("Attachment")
	att.Parent = part
	local list = {}
	for _, spec in look.Ball do
		local e = FxKit.Emitter(spec, att)
		e.Enabled = false
		table.insert(list, e)
	end
	local tail = {}
	for _, spec in Config.LegendFx.Meteor.Tail do
		local e = FxKit.Emitter(spec, att)
		e.Enabled = false
		table.insert(tail, e)
	end
	local light = Instance.new("PointLight")
	light.Color = rgb(fb.Light.Color)
	light.Brightness = fb.Light.Brightness
	light.Range = fb.Light.Range
	light.Shadows = false
	light.Enabled = false
	light.Parent = att
	return { part = part, emitters = list, tail = tail, light = light }
end)

local radius = Config.Weapons.FireWand.ExplosionRadius
local blasts = pool(function(): Blast
	-- плоская деталь размером с круг взрыва: по её краю рождается кольцо (Shape = "Ring")
	local part = ghost("Blast", Vector3.new(radius * 2, 0.2, radius * 2))
	local att = Instance.new("Attachment")
	att.Parent = part
	local list = {}
	for _, spec in look.Burst do
		local e = FxKit.Emitter(spec, if spec.Shape == "Ring" then part else att)
		e.Rate = 0
		list[spec.Name] = { e = e, n = spec.Burst or 1 }
	end
	local light = Instance.new("PointLight")
	light.Color = rgb(fb.Explosion.LightColor)
	light.Range = fb.Explosion.LightRange
	light.Brightness = 0
	light.Shadows = false
	light.Parent = att
	return { part = part, point = att, emitters = list, light = light }
end)

local sc = fb.Scorch
local scorches = pool(function(): Scorch
	local part = ghost("Scorch", Vector3.new(0.05, sc.Radius * 2, sc.Radius * 2))
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.SmoothPlastic
	part.Color = rgb(sc.Color)
	local embers = FxKit.Emitter(fb.Embers, part)
	embers.Enabled = false
	embers.EmissionDirection = Enum.NormalId.Right -- у лежачего цилиндра «вверх» это его ось X
	return { part = part, embers = embers }
end)

-- ---------------------------------------------------------------- полёт, взрыв, пятно

type Shot = { flight: WandMath.Flight, targetId: number?, lastPoint: Vector3, ball: Ball, born: number }
local shots: { [number]: Shot } = {}
local liveBlasts: { { b: Blast, t: number } } = {}
local liveScorches: { { s: Scorch, t: number } } = {}

local function freeBall(ball: Ball)
	for _, e in ball.emitters do
		e.Enabled = false
		e:Clear()
	end
	for _, e in ball.tail do
		e.Enabled = false
		e:Clear()
	end
	ball.light.Enabled = false
	ball.part.CFrame = PARKED
	balls.give(ball)
end

local function aim(id: number?): Vector3?
	local p = id and enemyPos[id]
	return p and p + Vector3.new(0, fb.TargetHeight, 0)
end

wandRemotes:WaitForChild("Launch").OnClientEvent:Connect(function(id: number, start: Vector3, targetId: number, arc: number, legend: boolean?)
	local point = aim(targetId) or start
	local flight = WandMath.New(start, point)
	flight.arc = arc -- дуга как на сервере
	local ball = balls.take()
	ball.part.CFrame = CFrame.new(start)
	for _, e in ball.emitters do
		e.Enabled = true
	end
	ball.light.Enabled = true
	for _, e in ball.tail do
		e.Enabled = legend == true -- Лг1: метеорит с огненным хвостом
	end
	shots[id] = { flight = flight, targetId = targetId, lastPoint = point, ball = ball, born = os.clock() }
end)

wandRemotes:WaitForChild("Retarget").OnClientEvent:Connect(function(id: number, targetId: number, lastPoint: Vector3)
	local s = shots[id]
	if s then
		s.targetId = if targetId ~= 0 then targetId else nil
		s.lastPoint = lastPoint
	end
end)

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude

wandRemotes:WaitForChild("Explode").OnClientEvent:Connect(function(id: number, pos: Vector3, _: number?, r: number?)
	local s = shots[id]
	if s then
		shots[id] = nil
		freeBall(s.ball)
	end
	-- взрыв: все вспышки разом
	local b = blasts.take()
	local size = 2 * (r or radius) -- У1: радиус взрыва растёт с уровнем палочки
	b.part.Size = Vector3.new(size, 0.2, size)
	b.part.CFrame = CFrame.new(pos)
	for _, item in b.emitters do
		item.e:Emit(item.n)
	end
	b.light.Brightness = fb.Explosion.LightBrightness
	table.insert(liveBlasts, { b = b, t = os.clock() })
	-- пятно с угольками на полу под взрывом
	floorParams.FilterDescendantsInstances = { folder, workspace:FindFirstChild("EnemyViews") :: Instance }
	local hit = workspace:Raycast(pos, Vector3.new(0, -10, 0), floorParams)
	local floorPos = hit and hit.Position or pos - Vector3.new(0, fb.TargetHeight, 0)
	local sp = scorches.take()
	sp.part.CFrame = CFrame.new(floorPos + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, 0, math.rad(90))
	sp.part.Transparency = sc.Transparency
	sp.embers.Enabled = true
	table.insert(liveScorches, { s = sp, t = os.clock() })
end)

local maxBurstLife = 0
for _, spec in look.Burst do
	maxBurstLife = math.max(maxBurstLife, spec.Lifetime and spec.Lifetime[2] or 1)
end

local pausedAttr = Config.Xp.Attr.Paused
RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local paused = ReplicatedStorage:GetAttribute(pausedAttr) == true
	local held = dt
	if paused then
		dt = 0 -- У1: соло, экран прокачки: фаерболы висят на месте
	end
	for id, s in shots do
		if paused then
			s.born += held -- пауза не считается во время полёта
		end
		local point = aim(s.targetId)
		if point then
			s.lastPoint = point
		end
		WandMath.Step(s.flight, s.lastPoint, dt) -- долетел раньше сервера: ждёт на месте команды «взрыв»
		s.ball.part.CFrame = CFrame.new(s.flight.pos)
		if now - s.born > 10 then -- сервер так и не прислал взрыв (например вышли из игры)
			shots[id] = nil
			freeBall(s.ball)
		end
	end
	local ex = fb.Explosion
	for i = #liveBlasts, 1, -1 do
		local item = liveBlasts[i]
		local age = now - item.t
		item.b.light.Brightness = ex.LightBrightness * math.max(0, 1 - age / ex.Time)
		if age > maxBurstLife then
			item.b.light.Brightness = 0
			item.b.part.CFrame = PARKED
			blasts.give(item.b)
			table.remove(liveBlasts, i)
		end
	end
	for i = #liveScorches, 1, -1 do
		local item = liveScorches[i]
		local age = now - item.t
		item.s.part.Transparency = sc.Transparency + (1 - sc.Transparency) * math.clamp(age / sc.Time, 0, 1)
		item.s.embers.Enabled = age < sc.EmberTime
		if age > sc.Time then
			item.s.embers:Clear()
			item.s.part.CFrame = PARKED
			scorches.give(item.s)
			table.remove(liveScorches, i)
		end
	end
end)

-- включить и выключить палочку: только в Studio, без надписей
if RunService:IsStudio() then
	local key = (Enum.KeyCode :: any)[Config.Weapons.FireWand.ToggleKey]
	local test = wandRemotes:WaitForChild("WandTest") :: RemoteEvent
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == key and not processed then
			test:FireServer("Toggle")
		end
	end)
end
