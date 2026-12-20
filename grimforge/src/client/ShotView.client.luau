--!strict
-- Стрелы лука, метательные ножи (задача 2.3, У2) и шары водяной палочки (У3) на клиенте: только то, что видно. Полёт тем же расчётом,
-- что на сервере (ShotMath): вылет (ShotLaunch), новая цель стрелы (ShotRetarget), попадание с исчезновением
-- (ShotEnd). Долетел до дальности: убирается сам. Модели Models/Effects/Arrow и Knife берутся из запаса
-- и возвращаются туда, новых Instance каждый кадр нет. Светлый след (Trail), без Highlight.
-- Нож летит плашмя и вращается. На паузе (соло, экран прокачки) всё висит.
-- У3: водяной шар (Models/Effects/WaterBall) с каплями за собой и всплеском брызг при попадании, без PointLight.
-- Клавиши ToggleKey лука, ножей и водяной палочки глушат и включают оружие, только в Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return -- только на сервере забега
end
local ShotMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShotMath"))

local S = Config.Shots
local wandRemotes = ReplicatedStorage:WaitForChild("WandRemotes")
local enemyRemotes = ReplicatedStorage:WaitForChild("EnemyRemotes")
local models = ReplicatedStorage:WaitForChild("Models")

local PARKED = CFrame.new(0, -500, 0)
local folder = Instance.new("Folder")
folder.Name = "ShotFx"
folder.Parent = workspace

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

-- ---------------------------------------------------------------- запас моделей

type Look = { model: Model, trail: Trail, drops: ParticleEmitter? }

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function makePool(kind: string): { take: () -> Look, give: (Look) -> () }
	local spec = (S :: any)[kind]
	local template = models:FindFirstChild(spec.Model, true)
	local free: { Look } = {}
	local function make(): Look
		local m: Model
		if template and template:IsA("Model") then
			m = template:Clone()
		else
			-- модели нет в Models: простой брусок, чтобы было видно, что снаряд летит
			m = Instance.new("Model")
			local p = Instance.new("Part")
			p.Name = "Root"
			p.Size = Vector3.new(0.2, 0.2, 1.5)
			p.Parent = m
			m.PrimaryPart = p
		end
		-- Лг1: легендарный вид: больше (Scale), золотистый неон (Tint), полупрозрачный (Transparency)
		if spec.Scale then
			m:ScaleTo(m:GetScale() * spec.Scale)
		end
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = false
				if spec.Tint and d.Transparency < 1 then
					d.Color = rgb(spec.Tint)
					d.Material = Enum.Material.Neon
				end
				if spec.Transparency and d.Transparency < 1 then
					d.Transparency = math.max(d.Transparency, spec.Transparency)
				end
			end
		end
		local root = m.PrimaryPart :: BasePart
		local t = spec.Trail
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, t.Width / 2, 0)
		a0.Parent = root
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -t.Width / 2, 0)
		a1.Parent = root
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(rgb(t.Color))
		trail.Transparency = NumberSequence.new(t.Transparency, 1)
		trail.Lifetime = t.Time
		trail.LightEmission = t.Emission or 0.5
		trail.LightInfluence = 0
		trail.FaceCamera = true
		trail.Enabled = false
		trail.Parent = root
		-- У3: капли за водяным шаром
		local drops: ParticleEmitter? = nil
		if spec.Drops then
			local dr = spec.Drops
			local e = Instance.new("ParticleEmitter")
			e.Name = "Drops"
			e.Color = ColorSequence.new(rgb(dr.Color))
			e.Size = NumberSequence.new(dr.Size, 0)
			e.Transparency = NumberSequence.new(0.1, 0.6)
			e.LightEmission = 0.6
			e.LightInfluence = 0
			e.Lifetime = NumberRange.new(dr.Lifetime * 0.7, dr.Lifetime)
			e.Speed = NumberRange.new(0, dr.Speed)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Acceleration = Vector3.new(0, -dr.Fall, 0)
			e.Rate = dr.Rate
			e.Enabled = false
			e.Parent = root
			drops = e
		end
		m:PivotTo(PARKED)
		m.Parent = folder
		return { model = m, trail = trail, drops = drops }
	end
	return {
		take = function(): Look
			return table.remove(free) or make()
		end,
		give = function(l: Look)
			l.trail.Enabled = false
			if l.drops then
				l.drops.Enabled = false
			end
			l.model:PivotTo(PARKED)
			table.insert(free, l)
		end,
	}
end

local pools = {
	Arrow = makePool("Arrow"),
	Knife = makePool("Knife"),
	Water = makePool("Water"),
	ArrowL = makePool("ArrowL"), -- Лг1: легендарные
	KnifeL = makePool("KnifeL"),
	Bubble = makePool("Bubble"),
}

-- У3: всплеск брызг (водяной шар). Лг1: и у легендарных снарядов (пузырь, золотая стрела, нож с красными искрами).
-- Один источник частиц на вид: ставим в точку попадания и выпускаем разом
local splashes: { [string]: { part: Part, emitter: ParticleEmitter, count: number } } = {}
for _, kind in { "Water", "Bubble", "ArrowL", "KnifeL" } do
	local sp = (S :: any)[kind].Splash
	local part = Instance.new("Part")
	part.Name = "Splash" .. kind
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.CFrame = PARKED
	part.Parent = folder
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(rgb(sp.Color))
	e.Size = NumberSequence.new(sp.Size, 0.05)
	e.Transparency = NumberSequence.new(0, 0.7)
	e.LightEmission = 0.6
	e.LightInfluence = 0
	e.Lifetime = NumberRange.new(sp.Lifetime * 0.7, sp.Lifetime)
	e.Speed = NumberRange.new(sp.Speed[1], sp.Speed[2])
	e.SpreadAngle = Vector2.new(70, 70)
	e.Acceleration = Vector3.new(0, -sp.Fall, 0)
	e.Drag = 2
	e.Rate = 0
	e.Parent = part
	splashes[kind] = { part = part, emitter = e, count = sp.Count }
end

-- ---------------------------------------------------------------- полёт

type Shot = {
	kind: string,
	flight: ShotMath.Flight,
	targetId: number?,
	look: Look,
	spin: number, -- нож: текущий угол вращения, градусов
	hideAt: number?, -- попал: убрать в это время
	fresh: boolean, -- первый кадр: след включаем после того, как модель встала на место
}
local shots: { [number]: Shot } = {}

local function free(id: number)
	local s = shots[id]
	if s then
		shots[id] = nil
		pools[s.kind].give(s.look)
	end
end

local function place(s: Shot)
	local f = s.flight
	local cf = CFrame.lookAt(f.pos, f.pos + f.dir)
	if (S :: any)[s.kind].Spin then
		cf *= CFrame.Angles(0, math.rad(s.spin), 0)
	end
	s.look.model:PivotTo(cf)
end

wandRemotes:WaitForChild("ShotLaunch").OnClientEvent:Connect(
	function(
		id: number,
		kind: string,
		start: Vector3,
		dir: Vector3,
		speed: number,
		range: number,
		turn: number,
		targetId: number,
		grow: number?
	)
		local pool = pools[kind]
		if not pool then
			return
		end
		local s: Shot = {
			kind = kind,
			flight = ShotMath.New(start, dir, speed, range, turn, grow),
			targetId = if targetId ~= 0 then targetId else nil,
			look = pool.take(),
			spin = 0,
			hideAt = nil,
			fresh = true,
		}
		shots[id] = s
		place(s)
	end
)

wandRemotes:WaitForChild("ShotRetarget").OnClientEvent:Connect(function(id: number, targetId: number)
	local s = shots[id]
	if s then
		s.targetId = if targetId ~= 0 then targetId else nil
	end
end)

wandRemotes:WaitForChild("ShotEnd").OnClientEvent:Connect(function(id: number, point: Vector3)
	local s = shots[id]
	if s and not s.hideAt then
		s.hideAt = os.clock() + S.Hide
		local sp = splashes[s.kind]
		if sp then
			-- шар долго кружит, и на клиенте он мог разойтись с сервером: брызги там, где он попал на сервере
			sp.part.CFrame = CFrame.new(point)
			sp.emitter:Emit(sp.count)
			if s.kind == "Water" or s.kind == "Bubble" then
				s.hideAt = os.clock()
			end
		end
	end
end)

local pausedAttr = Config.Xp.Attr.Paused
RunService.RenderStepped:Connect(function(dt)
	if ReplicatedStorage:GetAttribute(pausedAttr) == true then
		return -- У1: соло, экран прокачки: снаряды висят
	end
	local now = os.clock()
	for id, s in shots do
		if s.hideAt and now >= s.hideAt then
			free(id)
			continue
		end
		local target = s.targetId and enemyPos[s.targetId]
		local _, done = ShotMath.Step(s.flight, target, dt)
		local spinSpeed = (S :: any)[s.kind].Spin
		if spinSpeed then
			s.spin = (s.spin + spinSpeed * dt) % 360
		end
		place(s)
		if s.fresh then
			s.fresh = false
			s.look.trail:Clear()
			s.look.trail.Enabled = true
			if s.look.drops then
				s.look.drops.Enabled = true
			end
		end
		if done then
			free(id)
		end
	end
end)

-- включить и выключить лук и ножи: только в Studio, без надписей
if RunService:IsStudio() then
	local keys = {
		[(Enum.KeyCode :: any)[Config.Weapons.Bow.ToggleKey]] = wandRemotes:WaitForChild("BowTest") :: RemoteEvent,
		[(Enum.KeyCode :: any)[Config.Weapons.Knives.ToggleKey]] = wandRemotes:WaitForChild("KnivesTest") :: RemoteEvent,
		[(Enum.KeyCode :: any)[Config.Weapons.WaterWand.ToggleKey]] = wandRemotes:WaitForChild("WaterTest") :: RemoteEvent,
		[(Enum.KeyCode :: any)[Config.Weapons.Molotov.ToggleKey]] = wandRemotes:WaitForChild("MolotovTest") :: RemoteEvent,
	}
	UserInputService.InputBegan:Connect(function(input, processed)
		local ev = keys[input.KeyCode]
		if ev and not processed then
			ev:FireServer("Toggle")
		end
	end)
end
