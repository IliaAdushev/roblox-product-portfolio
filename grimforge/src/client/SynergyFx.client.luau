--!strict
-- Вид синергий (задача Сн1), только то, что видно. Сервер (SynergyService) решает урон и шлёт события SynFx:
--  Blade: меч-снаряд «Мечного лука» (золотой клинок, след, летит прямо), Wave: жёлтая волна по пути;
--  Cone, ConeBoom: каменный конус «Жезла земли» и взрыв (земляное кольцо и обломки);
--  Wall, WallCollapse: каменная стена растёт из земли и рассыпается;
--  Spikes: шипы «Адского пламени» вылезают в огне и прячутся.
-- Всё детали и частицы на клиенте, без Highlight (правило 6), цвета камня и земли из Config.Palette, светятся только
-- сами эффекты (клинок, волны, кончики шипов). Новых деталей на кадр нет: события редкие (клинок раз в секунду и т.п.).
-- Числа: Config.Synergies.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return -- только на сервере забега
end

local SY = Config.Synergies
local PAL = Config.Palette
local remote = ReplicatedStorage:WaitForChild("WandRemotes"):WaitForChild("SynFx") :: RemoteEvent

local folder = Instance.new("Folder")
folder.Name = "SynergyFx"
folder.Parent = workspace

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function pal(name: string): Color3
	return rgb((PAL :: any)[name])
end

local function mk(name: string, size: Vector3, color: Color3, material: Enum.Material, transparency: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.Parent = folder
	return p
end

-- анимации: step(a) каждый кадр, a от 0 до 1 за life секунд, потом done()
type Anim = { t0: number, life: number, step: (number) -> (), done: (() -> ())? }
local anims: { Anim } = {}

local function anim(life: number, step: (number) -> (), done: (() -> ())?)
	step(0)
	table.insert(anims, { t0 = os.clock(), life = life, step = step, done = done })
end

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for i = #anims, 1, -1 do
		local a = anims[i]
		local t = (now - a.t0) / a.life
		if t >= 1 then
			table.remove(anims, i)
			a.step(1)
			if a.done then
				a.done()
			end
		else
			a.step(t)
		end
	end
end)

-- плоское кольцо на земле: расходится от r0 до r1, тает. Деталь плоская, на верхней грани SurfaceGui с круглым ободком
-- (толщина ободка Width доля размера), так кольцо пустое внутри, а не сплошной диск
local RING_CANVAS = 400
local function ring(pos: Vector3, r0: number, r1: number, life: number, color: Color3, material: Enum.Material, glow: boolean)
	local p = mk("Ring", Vector3.new(r0 * 2, 0.1, r0 * 2), color, material, 1)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Top
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(RING_CANVAS, RING_CANVAS)
	sg.LightInfluence = if glow then 0 else 1
	sg.Brightness = if glow then 2 else 1
	sg.Parent = p
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 1)
	f.Parent = sg
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Thickness = RING_CANVAS * 0.06
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = f
	anim(life, function(a)
		local d = (r0 + (r1 - r0) * a) * 2
		p.Size = Vector3.new(d, 0.1, d)
		p.CFrame = CFrame.new(pos + Vector3.new(0, 0.2, 0))
		st.Transparency = 0.2 + 0.8 * a
	end, function()
		p:Destroy()
	end)
end

-- обломки: маленькие детали разлетаются дугой и падают
local function chunks(pos: Vector3, count: number, color: Color3, spread: number, life: number)
	for _ = 1, count do
		local s = 0.3 + math.random() * 0.5
		local p = mk("Chunk", Vector3.new(s, s, s), color, Enum.Material.Slate)
		local ang = math.random() * math.pi * 2
		local v = Vector3.new(math.cos(ang), 0, math.sin(ang)) * (spread * (0.4 + math.random() * 0.6)) + Vector3.new(0, 6 + math.random() * 5, 0)
		local rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		anim(life, function(a)
			local t = a * life
			p.CFrame = CFrame.new(pos + Vector3.new(0, 0.5, 0) + v * t + Vector3.new(0, -9 * t * t, 0)) * rot
			p.Transparency = math.max(0, (a - 0.7) / 0.3)
		end, function()
			p:Destroy()
		end)
	end
end

-- искры (всплеск частиц из одной невидимой детали)
local function sparks(pos: Vector3, color: Color3, count: number, speed: number)
	local p = mk("Sparks", Vector3.new(0.2, 0.2, 0.2), color, Enum.Material.SmoothPlastic, 1)
	p.CFrame = CFrame.new(pos)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(0.35, 0.05)
	e.Transparency = NumberSequence.new(0, 0.8)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Lifetime = NumberRange.new(0.25, 0.5)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Parent = p
	e:Emit(count)
	Debris:AddItem(p, 1)
end

-- ---------------------------------------------------------------- Клинострел

local B = SY.SwordBow.Blade
local blade: Instance? = (function()
	local models = ReplicatedStorage:FindFirstChild("Models")
	return models and models:FindFirstChild(B.Model, true)
end)()

local function makeBlade(): (Model?, Part)
	-- ядро: невидимая деталь со следом; клинок: модель меча, окрашенная в золото
	local core = mk("BladeCore", Vector3.new(0.4, 0.4, 0.4), rgb(B.Color), Enum.Material.Neon, 1)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position = Vector3.new(0, B.Trail.Width / 2, 0)
	a1.Position = Vector3.new(0, -B.Trail.Width / 2, 0)
	a0.Parent, a1.Parent = core, core
	local tr = Instance.new("Trail")
	tr.Attachment0, tr.Attachment1 = a0, a1
	tr.Color = ColorSequence.new(rgb(B.Color))
	tr.Lifetime = B.Trail.Time
	tr.Transparency = NumberSequence.new(B.Trail.Transparency, 1)
	tr.LightEmission = 1
	tr.LightInfluence = 0
	tr.Parent = core
	local m: Model? = nil
	if blade and blade:IsA("Model") then
		m = blade:Clone()
		for _, x in (m :: Model):GetDescendants() do
			if x:IsA("BasePart") then
				x.Anchored = true
				x.CanCollide = false
				x.CanQuery = false
				x.CanTouch = false
				x.CastShadow = false
				x.Color = rgb(B.Color)
				x.Material = Enum.Material.Neon
			elseif x:IsA("Script") or x:IsA("LocalScript") or x:IsA("ModuleScript") then
				x:Destroy()
			end
		end
		;(m :: Model):ScaleTo(B.Scale)
		;(m :: Model).Parent = folder
	end
	return m, core
end

local function onBlade(_id: number, start: Vector3, dir: Vector3, speed: number, range: number)
	local m, core = makeBlade()
	local life = range / speed
	anim(life, function(a)
		local pos = start + dir * (range * a)
		local cf = CFrame.lookAt(pos, pos + dir)
		core.CFrame = cf
		if m then
			m:PivotTo(cf)
		end
	end, function()
		core:Destroy()
		if m then
			m:Destroy()
		end
	end)
end

local function onWave(pos: Vector3, radius: number)
	local W = SY.SwordBow.WaveFx
	local ground = Vector3.new(pos.X, pos.Y - 2.8, pos.Z)
	ring(ground, radius * 0.2, radius, W.Time, rgb(W.Color), Enum.Material.Neon, true)
	sparks(pos, rgb(W.Color), W.Sparks, 14)
end

-- ---------------------------------------------------------------- Жезл земли

local C = SY.EarthWand.Cone

local function onCone(from: Vector3, to: Vector3, time: number)
	local parts: { Part } = {}
	local segLen = C.Length / C.Segments
	for i = 1, C.Segments do
		local diam = C.Radius * 2 * (1 - (i - 1) / C.Segments)
		table.insert(parts, mk("Cone" .. i, Vector3.new(segLen, diam, diam), pal(C.Color), Enum.Material.Slate))
	end
	-- след за остриём
	local tip = parts[#parts]
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position = Vector3.new(0, C.Trail.Width / 2, 0)
	a1.Position = Vector3.new(0, -C.Trail.Width / 2, 0)
	a0.Parent, a1.Parent = tip, tip
	local tr = Instance.new("Trail")
	tr.Attachment0, tr.Attachment1 = a0, a1
	tr.Color = ColorSequence.new(pal("Mud"))
	tr.Lifetime = C.Trail.Time
	tr.Transparency = NumberSequence.new(C.Trail.Transparency, 1)
	tr.LightInfluence = 1
	tr.Parent = tip
	local dir = to - from
	local forward = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.new(0, 0, -1)
	anim(time, function(a)
		local center = from:Lerp(to, a)
		local base = CFrame.lookAt(center, center + forward) * CFrame.Angles(0, math.pi / 2, 0)
		for i, p in parts do
			p.CFrame = base * CFrame.new((i - (#parts + 1) / 2) * segLen, 0, 0)
		end
	end, function()
		for _, p in parts do
			p:Destroy()
		end
	end)
end

local function onConeBoom(center: Vector3, radius: number)
	local F = SY.EarthWand.BoomFx
	local ground = Vector3.new(center.X, center.Y - 2.8, center.Z)
	ring(ground, radius * 0.3, radius, F.Time, pal(F.Color), Enum.Material.Slate, false)
	chunks(ground, F.Chunks, pal("GreyStone"), radius * 1.4, 0.7)
	sparks(center, pal(F.Dust), 14, 10)
end

type WallFx = { center: Vector3, parts: { Part } }
local wallFx: { WallFx } = {}

local function onWall(center: Vector3, side: Vector3, dir: Vector3, length: number, thickness: number, height: number, life: number, rise: number)
	local WALL_COLS = 5
	local parts: { Part } = {}
	local colW = length / WALL_COLS
	local ground = center + Vector3.new(0, -2.8, 0)
	for i = 1, WALL_COLS do
		local h = height * (0.75 + math.random() * 0.25)
		local p = mk("Wall" .. i, Vector3.new(colW * 1.02, h, thickness), pal(if i % 2 == 0 then "GreyStone" else "Bone"), Enum.Material.Slate)
		local offset = side * ((i - (WALL_COLS + 1) / 2) * colW)
		local base = CFrame.lookAt(ground + offset, ground + offset + dir)
		table.insert(parts, p)
		anim(rise, function(a)
			p.Size = Vector3.new(colW * 1.02, math.max(0.1, h * a), thickness)
			p.CFrame = base * CFrame.new(0, h * a / 2, 0)
		end)
	end
	ring(ground, 1, 4, rise + 0.2, pal("DarkEarth"), Enum.Material.Slate, false)
	chunks(ground, 6, pal("GreyStone"), 5, 0.6)
	table.insert(wallFx, { center = center, parts = parts })
	task.delay(life + 1.5, function() -- запас: стена не висит вечно, если событие рассыпания потерялось
		for _, p in parts do
			p:Destroy()
		end
	end)
end

local function onWallCollapse(center: Vector3, radius: number)
	for i = #wallFx, 1, -1 do
		local w = wallFx[i]
		if (w.center - center).Magnitude < 1 then
			for _, p in w.parts do
				p:Destroy()
			end
			table.remove(wallFx, i)
		end
	end
	local ground = center + Vector3.new(0, -2.8, 0)
	ring(ground, radius * 0.25, radius, 0.5, pal("DarkEarth"), Enum.Material.Slate, false)
	chunks(ground, 18, pal("GreyStone"), radius * 1.2, 0.8)
	sparks(center, pal("Mud"), 20, 12)
end

-- ---------------------------------------------------------------- Адское пламя

local SP = SY.Hellfire.Spikes

local function onSpikes(points: { Vector3 })
	for _, pos in points do
		local ground = Vector3.new(pos.X, pos.Y - 2.8, pos.Z)
		local base = mk("SpikeBase", Vector3.new(SP.Height * 0.55, SP.Width * 2, SP.Width * 2), pal(SP.Color), Enum.Material.Metal)
		local tip = mk("SpikeTip", Vector3.new(SP.Height * 0.45, SP.Width, SP.Width), pal(SP.Tip), Enum.Material.Metal)
		base.Shape, tip.Shape = Enum.PartType.Cylinder, Enum.PartType.Cylinder
		local total = SP.Grow + SP.Hold + SP.Retract
		local spin = math.random() * 6
		anim(total, function(a)
			local t = a * total
			local k = if t < SP.Grow then t / SP.Grow elseif t < SP.Grow + SP.Hold then 1 else 1 - (t - SP.Grow - SP.Hold) / SP.Retract
			local h = SP.Height * math.max(k, 0.02)
			local rot = CFrame.Angles(0, spin, math.pi / 2) -- цилиндр стоймя
			base.Size = Vector3.new(h * 0.55, SP.Width * 2, SP.Width * 2)
			tip.Size = Vector3.new(h * 0.45, SP.Width, SP.Width)
			base.CFrame = CFrame.new(ground + Vector3.new(0, h * 0.275, 0)) * rot
			tip.CFrame = CFrame.new(ground + Vector3.new(0, h * 0.55 + h * 0.225, 0)) * rot
		end, function()
			base:Destroy()
			tip:Destroy()
		end)
	end
end

remote.OnClientEvent:Connect(function(kind: string, ...: any)
	if kind == "Clear" then
		for _, w in wallFx do
			for _, p in w.parts do
				p:Destroy()
			end
		end
		table.clear(wallFx)
	elseif kind == "Blade" then
		(onBlade :: any)(...)
	elseif kind == "Wave" then
		(onWave :: any)(...)
	elseif kind == "Cone" then
		(onCone :: any)(...)
	elseif kind == "ConeBoom" then
		(onConeBoom :: any)(...)
	elseif kind == "Wall" then
		(onWall :: any)(...)
	elseif kind == "WallCollapse" then
		(onWallCollapse :: any)(...)
	elseif kind == "Spikes" then
		(onSpikes :: any)(...)
	end
end)
