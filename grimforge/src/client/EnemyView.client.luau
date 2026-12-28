--!strict
-- Враги на клиенте (задача 1.8): рисует модели по имени, плавно двигает их к положениям от сервера,
-- показывает попадание (белая вспышка целиком, без Highlight), цифру урона, смерть и кристалл опыта.
-- HP и места решает сервер (EnemyService); клиент только рисует. Числа в Config.Effects и Config.EnemyMove.
-- Цифры, частицы смерти и кристаллы берутся из пулов, а не создаются каждый раз.
-- 2.2 (Б12): зомби покачиваются с боку на бок и чуть вверх-вниз в ритме шага, в том же цикле отрисовки (Config.EnemySway).
-- У1: кристаллы опыта живут на сервере (XpService): лежат, пока их не подберут, подобранный летит к игроку.
-- На паузе (соло, экран прокачки) враги не качаются.
-- В1: мыши летят на высоте и машут (быстрое покачивание вверх-вниз), у скелета и водяного своё покачивание,
-- водяной ныряет (уходит в землю, видна макушка и круги), элитные крупнее, фиолетовые, с аурой (EnemyLook).
-- Тестовые клавиши Config.Test.EnemyKeys работают только в Studio.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then -- Р3: в SafeMode тоже молчим
	return -- Р1: враги только на сервере забега
end
local EnemyLook = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EnemyLook"))

local remotes = ReplicatedStorage:WaitForChild("EnemyRemotes")
local levelRemotes = ReplicatedStorage:WaitForChild("LevelRemotes")
local pausedAttr = Config.Xp.Attr.Paused
local fx = Config.Effects
local move = Config.EnemyMove
local sw = Config.EnemySway
local GOLDEN = (math.sqrt(5) - 1) / 2 -- сдвиг фазы по номеру врага: соседние номера не качаются в такт

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local viewFolder = Instance.new("Folder")
viewFolder.Name = "EnemyViews"
viewFolder.Parent = workspace

-- запоминаем вид части, чтобы после вспышки вернуть ровно как было
type PartLook = {
	part: BasePart,
	color: Color3,
	material: Enum.Material,
	texture: string?,
	surfaces: { SurfaceAppearance },
}

type View = {
	id: number,
	model: Model,
	current: Vector3,
	target: Vector3,
	height: number,
	baseScale: number,
	looks: { PartLook },
	flashUntil: number,
	flashing: boolean,
	-- 2.2 (Б12): покачивание
	phase: number, -- где в ритме шага (радианы), у каждого свой сдвиг
	stepRate: number, -- радиан в секунду: шагов в секунду * пи (один шаг = наклон в одну сторону)
	sway: number, -- сила сейчас: 1 на ходу, Rest стоя
	heavy: number, -- множитель для тяжёлых (гнилой)
	base: CFrame, -- место и поворот без покачивания (с него начинается смерть)
	tilt: number, -- В1: градусов наклона (Config.EnemySway, своё у вида)
	bob: number, -- В1: подскок
	fly: number, -- В1: высота полёта (мышь), 0 у остальных
	diveLeft: number, -- В1: водяной под землёй ещё столько секунд
	phaseStart: number, -- Ск3: призрак исчез в этот os.clock() (0: не исчезал)
	phaseCfg: any, -- Ск3: Config.Enemies.*.Phase (nil у остальных)
	ghostT: number, -- Ск3: прозрачность призрака сейчас
	diveTime: number,
	ripple: Model?, -- В1: круги на земле над нырнувшим водяным
}

local views: { [number]: View } = {}

-- ---------- пулы ----------
local poolFolder = Instance.new("Folder")
poolFolder.Name = "EffectPool"
poolFolder.Parent = workspace
local PARKED = CFrame.new(0, -500, 0)

local function makePool<T>(create: () -> T, park: (T) -> ()): { take: () -> T, give: (T) -> () }
	local free: { T } = {}
	return {
		take = function(): T
			local item = table.remove(free)
			return item or create()
		end,
		give = function(item: T)
			park(item)
			table.insert(free, item)
		end,
	}
end

local function invisiblePart(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = PARKED
	p.Parent = poolFolder
	return p
end

local dn = fx.DamageNumber
local numberPool = makePool(function()
	local holder = invisiblePart("DamageNumber")
	local gui = Instance.new("BillboardGui")
	gui.Name = "Gui"
	gui.Size = UDim2.fromScale(dn.Width, dn.Height) -- в студах
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Enabled = false
	gui.Parent = holder
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = rgb(dn.Color)
	label.TextStrokeTransparency = 0.4
	label.Parent = gui
	return holder
end, function(holder: Part)
	holder.CFrame = PARKED
	local gui = holder:FindFirstChild("Gui") :: BillboardGui
	gui.Enabled = false
end)

local death = fx.Death
local burstPool = makePool(function()
	local holder = invisiblePart("DeathBurst")
	local e = Instance.new("ParticleEmitter")
	e.Name = "Burst"
	e.Texture = death.ParticleTexture
	e.Color = ColorSequence.new(Color3.new(1, 1, 1))
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Size = NumberSequence.new(death.ParticleSize, 0)
	e.Transparency = NumberSequence.new(0, 1)
	e.Lifetime = NumberRange.new(death.ParticleLifetimeMin, death.ParticleLifetimeMax)
	e.Speed = NumberRange.new(death.ParticleSpeedMin, death.ParticleSpeedMax)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Enabled = false
	e.Parent = holder
	return holder
end, function(holder: Part)
	holder.CFrame = PARKED
end)

local xc = fx.XpCrystal
local crystalTemplate = ReplicatedStorage:WaitForChild("Models"):FindFirstChild(xc.Model, true) :: Model
local crystalScale = 1 -- масштаб модели под высоту xc.Height (считается на первом клоне)
local crystalPool = makePool(function()
	local m = crystalTemplate:Clone()
	local _, size = m:GetBoundingBox()
	if crystalScale == 1 then
		crystalScale = m:GetScale() * xc.Height / size.Y
	end
	m:ScaleTo(crystalScale)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			d.Color = rgb(xc.Color)
		end
	end
	m:PivotTo(PARKED)
	m.Parent = poolFolder
	return m
end, function(m: Model)
	m:PivotTo(PARKED)
	if m:GetScale() ~= crystalScale then
		m:ScaleTo(crystalScale)
	end
end)

type Floating = { holder: Part, start: number, from: Vector3 }
local numbers: { Floating } = {}
type Crystal = { model: Model, base: Vector3, start: number, flyTo: Player?, flyStart: number, flyFrom: Vector3 }
local crystals: { [number]: Crystal } = {}
type Dying = { model: Model, start: number, from: CFrame, baseScale: number, parts: { BasePart }, t0: number }
local dying: { Dying } = {}

-- ---------- враги ----------
local function nearestPlayerPos(from: Vector3): Vector3?
	local best, bestD = nil, math.huge
	for _, p in Players:GetPlayers() do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local d = (root.Position - from).Magnitude
			if d < bestD then
				best, bestD = root.Position, d
			end
		end
	end
	return best
end

local function spawnView(id: number, kind: string, pos: Vector3, elite: boolean?)
	if views[id] then
		return
	end
	local model = EnemyLook.Make(kind, elite)
	model.Name = kind .. "_" .. id
	local looks: { PartLook } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			if d.Name ~= "Root" and d.Transparency < 1 then
				local surfaces = {}
				for _, s in d:GetChildren() do
					if s:IsA("SurfaceAppearance") then
						table.insert(surfaces, s)
					end
				end
				table.insert(looks, {
					part = d,
					color = d.Color,
					material = d.Material,
					texture = d:IsA("MeshPart") and d.TextureID or nil,
					surfaces = surfaces,
				})
			end
		end
	end
	local _, size = model:GetBoundingBox()
	model:PivotTo(CFrame.new(pos))
	model.Parent = viewFolder
	views[id] = {
		id = id,
		model = model,
		current = pos,
		target = pos,
		height = size.Y,
		baseScale = model:GetScale(),
		looks = looks,
		flashUntil = 0,
		flashing = false,
		phase = ((id * GOLDEN) % 1) * 2 * math.pi,
		stepRate = sw.StepsPerStud
			* ((Config.Enemies :: any)[kind].Speed or 0)
			* math.pi
			* (((sw.Kinds :: any)[kind] or {}).Steps or 1), -- В3: паук шагает чаще, леший реже
		sway = sw.Rest,
		heavy = (sw.Heavy :: any)[kind] or 1,
		base = CFrame.new(pos),
		tilt = math.rad(((sw.Kinds :: any)[kind] or {}).Tilt or sw.Tilt),
		bob = ((sw.Kinds :: any)[kind] or {}).Bob or sw.Bob,
		fly = (Config.Enemies :: any)[kind].FlyHeight or 0,
		diveLeft = 0,
		phaseStart = 0,
		ghostT = 0,
		phaseCfg = (Config.Enemies :: any)[kind].Phase,
		diveTime = 0,
		ripple = nil,
	}
end

-- В1: круги на земле над нырнувшим водяным: два плоских кольца расходятся по очереди
local dv = (Config.Enemies :: any).Vodyanoy.Dive
local function makeRipple(): Model
	local m = Instance.new("Model")
	m.Name = "Ripple"
	for i = 1, 2 do
		local r = Instance.new("Part")
		r.Name = "Ring" .. i
		r.Shape = Enum.PartType.Cylinder
		r.Anchored = true
		r.CanCollide = false
		r.CanQuery = false
		r.CanTouch = false
		r.CastShadow = false
		r.Material = Enum.Material.SmoothPlastic
		r.Color = rgb(dv.Ripple.Color)
		r.Transparency = 1
		r.Size = Vector3.new(0.05, 2, 2)
		r.Parent = m
	end
	m.Parent = viewFolder
	return m
end

local function placeRipple(m: Model, at: Vector3, t: number)
	for i = 1, 2 do
		local r = m:FindFirstChild("Ring" .. i) :: Part
		local rp = dv.Ripple
		local f = (t / rp.Period + (i - 1) * 0.5) % 1
		local d = rp.From + (rp.To - rp.From) * f
		r.Size = Vector3.new(0.05, d, d)
		r.Transparency = rp.Transparency + (1 - rp.Transparency) * f
		r.CFrame = CFrame.new(at + Vector3.new(0, 0.05 + 0.01 * i, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	end
end

-- белая вспышка целиком: цвет белый, Neon, текстуры и SurfaceAppearance снимаем, потом возвращаем
local white = rgb(fx.HitFlash.Color)
local function whiten(v: View)
	for _, l in v.looks do
		l.part.Color = white
		l.part.Material = if fx.HitFlash.Neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		if l.texture then
			local mp = l.part :: MeshPart
			mp.TextureID = ""
		end
		for _, s in l.surfaces do
			s.Parent = nil
		end
	end
end

local function restore(v: View)
	for _, l in v.looks do
		l.part.Color = l.color
		l.part.Material = l.material
		if l.texture then
			local mp = l.part :: MeshPart
			mp.TextureID = l.texture
		end
		for _, s in l.surfaces do
			s.Parent = l.part
		end
	end
	v.flashing = false
end

local function showNumber(v: View, amount: number)
	local holder = numberPool.take()
	local gui = holder:FindFirstChild("Gui") :: BillboardGui
	local label = gui:FindFirstChild("Text") :: TextLabel
	label.Text = tostring(amount)
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.4
	gui.Enabled = true
	local from = v.current + Vector3.new(0, v.fly + v.height + dn.AboveEnemy, 0)
	holder.CFrame = CFrame.new(from)
	table.insert(numbers, { holder = holder, start = os.clock(), from = from })
end

remotes:WaitForChild("EnemySpawned").OnClientEvent:Connect(spawnView)

remotes:WaitForChild("EnemyPhase").OnClientEvent:Connect(function(id: number)
	local v = views[id]
	if v then
		v.phaseStart = os.clock()
	end
end)

remotes:WaitForChild("EnemyDive").OnClientEvent:Connect(function(id: number, time: number)
	local v = views[id]
	if v then
		v.diveLeft = time
		v.diveTime = time
	end
end)

remotes:WaitForChild("EnemyHit").OnClientEvent:Connect(function(id: number, amount: number)
	local v = views[id]
	if not v then
		return
	end
	if not v.flashing then
		v.flashing = true
		whiten(v)
	end
	v.flashUntil = os.clock() + fx.HitFlash.Time -- новый удар продлевает вспышку, вид вернётся тот же
	showNumber(v, amount)
end)

remotes:WaitForChild("EnemyDied").OnClientEvent:Connect(function(id: number, _pos: Vector3, amount: number?)
	local v = views[id]
	views[id] = nil -- сразу не цель и не двигается
	if v and v.ripple then
		v.ripple:Destroy()
		v.ripple = nil
	end
	if v then
		if amount then
			showNumber(v, amount) -- цифра и на добивающем ударе
		end
		if not v.flashing then
			whiten(v)
		end
		local parts = {}
		for _, l in v.looks do
			table.insert(parts, l.part)
		end
		table.insert(dying, { model = v.model, start = os.clock(), from = v.base, baseScale = v.baseScale, parts = parts, t0 = v.ghostT }) -- без покачивания
		local burst = burstPool.take()
		burst.CFrame = CFrame.new(v.base.Position + Vector3.new(0, v.height / 2, 0))
		local e = burst:FindFirstChild("Burst") :: ParticleEmitter
		e:Emit(death.Particles)
		task.delay(death.ParticleLifetimeMax + 0.1, function()
			burstPool.give(burst)
		end)
	end
end)

-- ---------- кристаллы опыта (У1) ----------
local X = Config.Xp
local function sizeFor(value: number): number
	return crystalScale * math.min(X.MaxScale, 1 + X.GrowPerDouble * math.log(math.max(value, 1), 2))
end

local function dropCrystal(id: number, pos: Vector3, value: number)
	if crystals[id] then
		return
	end
	local m = crystalPool.take()
	local scale = sizeFor(value)
	if m:GetScale() ~= scale then
		m:ScaleTo(scale)
	end
	local base = Vector3.new(pos.X, pos.Y + xc.Lift, pos.Z)
	m:PivotTo(CFrame.new(base))
	crystals[id] = { model = m, base = base, start = os.clock(), flyTo = nil, flyStart = 0, flyFrom = base }
end

levelRemotes:WaitForChild("CrystalSpawned").OnClientEvent:Connect(dropCrystal)

levelRemotes:WaitForChild("CrystalChanged").OnClientEvent:Connect(function(id: number, value: number)
	local c = crystals[id]
	if c then
		c.model:ScaleTo(sizeFor(value))
	end
end)

levelRemotes:WaitForChild("CrystalPicked").OnClientEvent:Connect(function(id: number, by: Player)
	local c = crystals[id]
	if c and not c.flyTo then
		c.flyTo = by
		c.flyStart = os.clock()
		c.flyFrom = c.model:GetPivot().Position
	end
end)

levelRemotes:WaitForChild("CrystalsCleared").OnClientEvent:Connect(function()
	for _, c in crystals do
		crystalPool.give(c.model)
	end
	table.clear(crystals)
end)

remotes:WaitForChild("EnemiesCleared").OnClientEvent:Connect(function()
	for id, v in views do
		v.model:Destroy()
		if v.ripple then
			v.ripple:Destroy()
		end
		views[id] = nil
	end
end)

remotes:WaitForChild("EnemySnapshot").OnClientEvent:Connect(function(flatList: { number })
	for i = 1, #flatList, 3 do
		local v = views[flatList[i]]
		if v then
			v.target = Vector3.new(flatList[i + 1], v.target.Y, flatList[i + 2])
			if (v.target - v.current).Magnitude > move.SnapDistance then
				v.current = v.target -- П3: перенос застрявшего за край экрана: сразу, не пролетая через экран
			end
		end
	end
end)

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local k = 1 - math.exp(-move.Smooth * dt)
	local blend = math.min(1, sw.Blend * dt)
	local fly = sw.Fly
	local flyTilt = math.rad(fly.Tilt)
	local paused = ReplicatedStorage:GetAttribute(pausedAttr) == true
	for _, v in views do
		if paused then
			if v.flashing and now >= v.flashUntil then
				restore(v)
			end
			continue -- У1: соло, экран прокачки: враги замерли целиком
		end
		local pc = v.phaseCfg
		if pc and v.phaseStart > 0 then
			-- Ск3: плавно исчезает за FadeOut, невидим до ReturnAt, плавно появляется за FadeIn
			local t = now - v.phaseStart
			local f = if t < pc.FadeOut
				then t / pc.FadeOut
				elseif t < pc.ReturnAt then 1
				else 1 - (t - pc.ReturnAt) / pc.FadeIn
			f = math.clamp(f, 0, 1)
			local tr = f * pc.MaxTransparency
			if tr ~= v.ghostT then
				v.ghostT = tr
				for _, l in v.looks do
					l.part.Transparency = tr
				end
			end
			if t >= pc.ReturnAt + pc.FadeIn then
				v.phaseStart = 0
			end
		end
		local prev = v.current
		v.current = v.current:Lerp(v.target, k)
		local look = nearestPlayerPos(v.current)
		local cf = CFrame.new(v.current)
		if look then
			local flatLook = Vector3.new(look.X, v.current.Y, look.Z)
			if (flatLook - v.current).Magnitude > 0.1 then
				cf = CFrame.lookAt(v.current, flatLook)
			end
		end
		if v.fly > 0 then
			-- В1: мышь висит на высоте и машет: качается вверх-вниз быстрее зомби, чуть кренится
			v.phase += 2 * math.pi * fly.PerSecond * dt
			local s = math.sin(v.phase)
			v.base = cf * CFrame.new(0, v.fly, 0)
			v.model:PivotTo(v.base * CFrame.new(0, fly.Bob * s, 0) * CFrame.Angles(0, 0, flyTilt * math.cos(v.phase * 0.5)))
		else
			-- В1: водяной под землёй: опускается на Depth роста за SinkTime, в конце поднимается
			local sink = 0
			if v.diveLeft > 0 then
				v.diveLeft -= dt
				local gone = v.diveTime - v.diveLeft
				sink = dv.Depth * v.height * math.clamp(math.min(gone, v.diveLeft) / dv.SinkTime, 0, 1)
				local rp = v.ripple or makeRipple()
				v.ripple = rp
				placeRipple(rp, v.current, gone)
			elseif v.ripple then
				v.ripple:Destroy()
				v.ripple = nil
			end
			v.base = cf * CFrame.new(0, -sink, 0)
			-- 2.2 (Б12): идёт = полное покачивание, стоит = Rest. Ритм от скорости типа врага, наклон по оси вперёд
			local speed = if dt > 0 then (v.current - prev).Magnitude / dt else 0
			local walking = if v.stepRate > 0 then math.clamp(speed * math.pi * sw.StepsPerStud / v.stepRate, 0, 1) else 0
			v.sway += (math.max(walking, sw.Rest) - v.sway) * blend
			v.phase += v.stepRate * dt * math.max(walking, sw.Rest)
			local s = math.sin(v.phase)
			local amp = v.sway * v.heavy
			v.model:PivotTo(v.base * CFrame.new(0, v.bob * amp * math.abs(s), 0) * CFrame.Angles(0, 0, v.tilt * amp * s))
		end
		if v.flashing and now >= v.flashUntil then
			restore(v)
		end
	end
	-- цифры урона: всплывают и исчезают
	for i = #numbers, 1, -1 do
		local n = numbers[i]
		local t = (now - n.start) / dn.Time
		if t >= 1 then
			numberPool.give(n.holder)
			table.remove(numbers, i)
		else
			n.holder.CFrame = CFrame.new(n.from + Vector3.new(0, dn.Rise * t, 0))
			local label = (n.holder:FindFirstChild("Gui") :: BillboardGui):FindFirstChild("Text") :: TextLabel
			label.TextTransparency = t
			label.TextStrokeTransparency = 0.4 + 0.6 * t
		end
	end
	-- смерть: прозрачнее, меньше, чуть выше, потом удалить
	for i = #dying, 1, -1 do
		local d = dying[i]
		local t = (now - d.start) / death.Time
		if t >= 1 then
			d.model:Destroy()
			table.remove(dying, i)
		else
			for _, p in d.parts do
				p.Transparency = d.t0 + (1 - d.t0) * t
			end
			d.model:ScaleTo(d.baseScale * (1 + (death.ShrinkTo - 1) * t))
			d.model:PivotTo(d.from + Vector3.new(0, death.Rise * t, 0))
		end
	end
	-- кристаллы: крутятся и покачиваются; подобранный за FlyTime летит к игроку и исчезает
	for id, c in crystals do
		local t = now - c.start
		local spin = CFrame.Angles(0, 2 * math.pi * t / xc.SpinTime, 0)
		local by = c.flyTo
		if by then
			local f = (now - c.flyStart) / X.FlyTime
			local root = by.Character and by.Character:FindFirstChild("HumanoidRootPart")
			if f >= 1 or not (root and root:IsA("BasePart")) then
				crystalPool.give(c.model)
				crystals[id] = nil
			else
				local to = root.Position + Vector3.new(0, X.FlyHeight, 0)
				c.model:PivotTo(CFrame.new(c.flyFrom:Lerp(to, f * f)) * spin)
			end
		else
			local bob = xc.Bob * math.sin(2 * math.pi * t / xc.BobTime)
			c.model:PivotTo(CFrame.new(c.base + Vector3.new(0, bob, 0)) * spin)
		end
	end
end)

-- тестовые клавиши: только в Studio, без надписей на экране
if RunService:IsStudio() then
	local keys = Config.Test.EnemyKeys
	local actions = {}
	for _, action in {
		"SpawnZombie",
		"SpawnFive",
		"SpawnRotten",
		"Damage",
		"Clear",
		"Freeze",
		"SpawnThin",
		"SpawnBats",
		"SpawnSkeleton",
		"SpawnVodyanoy",
		"SpawnEliteZombie",
		"SpawnSpider", -- В3
		"SpawnWolf",
		"SpawnLeshy",
	} do
		actions[(Enum.KeyCode :: any)[(keys :: any)[action]]] = action
	end
	local test = remotes:WaitForChild("EnemyTest") :: RemoteEvent
	UserInputService.InputBegan:Connect(function(input, processed)
		local action = actions[input.KeyCode]
		if action and not processed then
			test:FireServer(action)
		end
	end)
end
