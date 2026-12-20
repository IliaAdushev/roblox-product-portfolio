--!strict
-- Меч на клиенте (задача 2.2, Б11): только то, что видно. Меча в руке нет (аватар не трогаем),
-- при каждом ударе светлый полупрозрачный серп по дуге перед игроком на Config.Sword.Time секунд, на высоте пояса.
-- Серп: лента Beam из двух половин дуги (без текстур и Highlight), у варианта C ещё искры по краю.
-- У каждого игрока свой серп, он создаётся один раз и потом только двигается. Вид: Config.Sword.Variant.
-- У4: Config.Sword.ShowBlade = true: вместе с серпом по дуге удара проходит полупрозрачный светлый клинок
-- (Models/Effects/SwordBlade, без Highlight): навершие у игрока, остриё по краю дуги, потом клинок тает.
-- Клинок у каждого игрока свой, создаётся один раз. Вид: Config.Sword.Blade.
-- Клавиша Config.Weapons.Sword.ToggleKey включает и выключает меч, только в Studio.
-- П1: свой удар запускает этот скрипт: когда прошла перезарядка (атрибут игрока Aim.CooldownAttr), шлёт серверу
-- SwordAim с направлением, куда аватар смотрит сейчас на экране, и сразу рисует серп туда же. Удары других игроков
-- и удары, которые сервер сделал сам (auto), приходят через Swing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then -- Р3: в SafeMode тоже молчим
	return -- Р1: меч только на сервере забега
end

local sword = Config.Weapons.Sword
local view = Config.Sword
local look = (view.Variants :: any)[view.Variant] or view.Variants.A
local remotes = ReplicatedStorage:WaitForChild("WandRemotes")

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local PARKED = CFrame.new(0, -500, 0)
local folder = Instance.new("Folder")
folder.Name = "SwordFx"
folder.Parent = workspace

local BL = view.Blade
local bladeTemplate = ReplicatedStorage:WaitForChild("Models"):FindFirstChild(BL.Model, true)

local HALF = math.rad(sword.Arc / 2)
local POINTS = { -HALF, 0, HALF } -- концы дуги и середина: две половины по Arc/2

type Layer = { beams: { Beam }, transparency: number, color: Color3 }
type Blade = {
	model: Model,
	parts: { { part: BasePart, transparency: number } },
	neon: { BasePart }, -- Лг1: детали, у которых меняется цвет (золотистый клинок легендарки)
	length: number, -- длина модели при масштабе 1 (от навершия до острия)
	start: number,
	active: boolean,
}
type Slash = {
	part: Part,
	ends: { Attachment }, -- три точки дуги
	sparks: { { att: Attachment, emitter: ParticleEmitter, theta: number } },
	layers: { Layer },
	start: number,
	look: Vector3,
	radius: number,
	player: Player,
	active: boolean,
	blade: Blade?,
}

local slashes: { [Player]: Slash } = {}

-- клинок для ShowBlade: копия модели, светится (Material), полупрозрачный, ничего не задевает
local function makeBlade(): Blade?
	if not (bladeTemplate and bladeTemplate:IsA("Model")) then
		return nil
	end
	local m = bladeTemplate:Clone()
	local parts = {}
	local neon: { BasePart } = {}
	local lo, hi = math.huge, -math.huge
	local pivot = m:GetPivot()
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			if d.Transparency < 1 then
				if BL.Material == "Neon" and d.Name ~= "Engrave" and d.Name ~= "Grip" then
					d.Material = Enum.Material.Neon
					d.Color = rgb(BL.Color)
					table.insert(neon, d)
				end
				table.insert(parts, { part = d, transparency = math.max(d.Transparency, BL.Transparency) })
				local z = pivot:PointToObjectSpace(d.Position).Z
				lo = math.min(lo, z - d.Size.Z / 2)
				hi = math.max(hi, z + d.Size.Z / 2)
			end
		end
	end
	m:PivotTo(PARKED)
	m.Parent = folder
	return { model = m, parts = parts, neon = neon, length = math.max(0.1, hi - lo), start = 0, active = false }
end

local function bladeAlpha(b: Blade, k: number) -- k: 0 = как в Config, 1 = совсем растаял
	for _, p in b.parts do
		p.part.Transparency = p.transparency + (1 - p.transparency) * k
	end
end

-- точка дуги и её поворот: X по касательной (куда растёт угол), Y наружу по радиусу (лента ложится плашмя)
local function arcFrame(theta: number, r: number): CFrame
	local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
	local tangent = Vector3.new(math.cos(theta), 0, math.sin(theta))
	return CFrame.fromMatrix(radial * r, tangent, radial)
end

-- прозрачность по длине половины дуги: у внешнего конца (edgeAt) уходит в 1
local function halfFade(t: number, edgeAtStart: boolean): NumberSequence
	local f = math.clamp(look.EndFade * 2, 0.01, 0.98)
	local tr = math.clamp(t, 0, 0.99)
	if edgeAtStart then
		return NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(f, tr),
			NumberSequenceKeypoint.new(1, tr),
		})
	end
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, tr),
		NumberSequenceKeypoint.new(1 - f, tr),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local function makeSlash(player: Player): Slash
	local part = Instance.new("Part")
	part.Name = "Slash_" .. player.UserId
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.one
	part.CFrame = PARKED
	local ends = {}
	for _ in POINTS do
		local a = Instance.new("Attachment")
		a.Parent = part
		table.insert(ends, a)
	end
	local layers = {}
	for _, l in look.Layers do
		local beams = {}
		for i = 1, 2 do
			local b = Instance.new("Beam")
			b.Attachment0 = ends[i]
			b.Attachment1 = ends[i + 1]
			b.FaceCamera = false
			b.Segments = view.Segments
			b.Color = ColorSequence.new(rgb(l.Color))
			b.LightEmission = l.Emission
			b.LightInfluence = 0
			if look.Crescent then
				-- серп: у концов дуги ширина 0, в середине полная
				b.Width0 = if i == 1 then 0 else l.Width
				b.Width1 = if i == 1 then l.Width else 0
			else
				b.Width0 = l.Width
				b.Width1 = l.Width
			end
			b.Enabled = false
			b.Parent = part
			table.insert(beams, b)
		end
		table.insert(layers, { beams = beams, transparency = l.Transparency, color = rgb(l.Color) })
	end
	local sparks = {}
	local sp = look.Sparks
	if sp then
		for i = 1, sp.Points do
			local theta = -HALF + 2 * HALF * (i - 0.5) / sp.Points
			local a = Instance.new("Attachment")
			a.Parent = part
			local e = Instance.new("ParticleEmitter")
			e.Enabled = false
			e.Texture = sp.Texture
			e.Color = ColorSequence.new(rgb(sp.Color))
			e.LightEmission = 1
			e.LightInfluence = 0
			e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, sp.Size), NumberSequenceKeypoint.new(1, 0) })
			e.Lifetime = NumberRange.new(sp.Lifetime[1], sp.Lifetime[2])
			e.Speed = NumberRange.new(sp.Speed[1], sp.Speed[2])
			e.EmissionDirection = Enum.NormalId.Top -- ось Y точки дуги смотрит наружу
			e.SpreadAngle = Vector2.new(sp.Spread, sp.Spread)
			e.Parent = a
			table.insert(sparks, { att = a, emitter = e, theta = theta })
		end
	end
	part.Parent = folder
	return {
		part = part,
		ends = ends,
		sparks = sparks,
		layers = layers,
		start = 0,
		look = Vector3.new(0, 0, -1),
		radius = 1,
		player = player,
		active = false,
	}
end

-- расставить точки дуги на радиусе r (меняется со временем: серп раздаётся наружу)
local function shape(s: Slash, r: number)
	for i, theta in POINTS do
		s.ends[i].CFrame = arcFrame(theta, r)
	end
	-- кривизна половины дуги (кубическая кривая): 4/3 * tan(угол / 4) * r
	local k = 4 / 3 * math.tan(HALF / 4) * r
	for _, l in s.layers do
		for _, b in l.beams do
			b.CurveSize0 = k
			b.CurveSize1 = k
		end
	end
	for _, sp in s.sparks do
		sp.att.CFrame = arcFrame(sp.theta, r)
	end
end

local function place(s: Slash): boolean
	local character = s.player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	local at = root.Position + Vector3.new(0, view.Height, 0)
	s.part.CFrame = CFrame.lookAt(at, at + s.look)
	return true
end

local function hideBlade(s: Slash)
	local b = s.blade
	if b and b.active then
		b.active = false
		b.model:PivotTo(PARKED)
	end
end

-- клинок на угле theta дуги: навершие на Start студов от игрока, остриё к краю дуги, плашмя (виден сверху)
local function placeBlade(s: Slash, theta: number)
	local b = s.blade :: Blade
	local radial = Vector3.new(math.sin(theta), 0, -math.cos(theta))
	local dir = s.part.CFrame:VectorToWorldSpace(radial)
	local base = s.part.Position + dir * BL.Start
	b.model:PivotTo(CFrame.lookAt(base, base + dir))
end

local function hide(s: Slash)
	s.active = false
	for _, l in s.layers do
		for _, b in l.beams do
			b.Enabled = false
		end
	end
	s.part.CFrame = PARKED
end

local GOLD = rgb(Config.LegendFx.Gold)
local TINT = Config.LegendFx.Sword.Tint

-- Лг1: на 10-м уровне серп и клинок золотистые
local function tint(s: Slash, legend: boolean)
	for _, l in s.layers do
		local c = if legend then l.color:Lerp(GOLD, TINT) else l.color
		for _, b in l.beams do
			b.Color = ColorSequence.new(c)
		end
	end
	local bl = s.blade
	if bl then
		for _, d in bl.neon do
			d.Color = if legend then rgb(BL.Color):Lerp(GOLD, TINT) else rgb(BL.Color)
		end
	end
end

local function show(player: Player, dir: Vector3, size: number, legend: boolean?)
	if not player or not player.Parent then
		return
	end
	local s = slashes[player]
	if not s then
		s = makeSlash(player)
		slashes[player] = s
	end
	s.look = dir
	s.radius = sword.Range * size * view.RadiusShare
	s.start = os.clock()
	s.active = true
	shape(s, s.radius)
	if not place(s) then
		hide(s)
		return
	end
	for _, l in s.layers do
		for i, b in l.beams do
			b.Transparency = halfFade(l.transparency, i == 1)
			b.Enabled = true
		end
	end
	if not view.ShowBlade then
		tint(s, legend == true)
	end
	local sp = look.Sparks
	if sp then
		for _, spark in s.sparks do
			spark.emitter:Emit(sp.PerPoint)
		end
	end
	if view.ShowBlade then
		s.blade = s.blade or makeBlade()
		tint(s, legend == true)
		local b = s.blade
		if b then
			-- длина клинка: от Start до края дуги (доля LengthShare радиуса серпа)
			local length = math.max(0.5, s.radius * BL.LengthShare - BL.Start)
			b.model:ScaleTo(math.max(0.05, length / b.length * b.model:GetScale()))
			b.length = length
			b.start = s.start
			b.active = true
			bladeAlpha(b, 0)
			placeBlade(s, -HALF)
		end
	end
end

local me = Players.LocalPlayer
local aim = sword.Aim
local pausedAttr = Config.Xp.Attr.Paused
local lastOwn = -math.huge -- когда этот клиент последний раз ударил (свой отсчёт перезарядки)

remotes:WaitForChild("Swing").OnClientEvent:Connect(function(player: Player, dir: Vector3, size: number, auto: boolean?, legend: boolean?)
	if player == me then
		if not auto then
			return -- свой удар уже нарисован в момент удара
		end
		lastOwn = os.clock() -- сервер ударил сам: отсчёт заново от его удара
	end
	show(player, dir, size, legend)
end)

local aimRemote = remotes:WaitForChild("SwordAim") :: RemoteEvent
RunService.RenderStepped:Connect(function()
	local cooldown = me:GetAttribute(aim.CooldownAttr)
	if typeof(cooldown) ~= "number" or ReplicatedStorage:GetAttribute(pausedAttr) or me:GetAttribute("Fallen") then
		return
	end
	local now = os.clock()
	if now - lastOwn < cooldown then
		return
	end
	local character = me.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local facing = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if facing.Magnitude < 1e-3 then
		return
	end
	facing = facing.Unit
	lastOwn = now
	aimRemote:FireServer(facing)
	local size = me:GetAttribute(aim.SizeAttr)
	show(me, facing, if typeof(size) == "number" then size else 1, me:GetAttribute(aim.LegendAttr) == true)
end)

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for player, s in slashes do
		if not player.Parent then
			s.part:Destroy()
			if s.blade then
				s.blade.model:Destroy()
			end
			slashes[player] = nil
			continue
		end
		local bl = s.blade
		if bl and bl.active then
			-- клинок проходит дугу за Time, потом тает за Fade на конце дуги
			local bt = (now - bl.start) / view.Time
			if bt >= 1 + BL.Fade / view.Time or not place(s) then
				hideBlade(s)
			else
				placeBlade(s, -HALF + 2 * HALF * math.min(bt, 1))
				bladeAlpha(bl, if bt > 1 then (bt - 1) * view.Time / BL.Fade else 0)
			end
		end
		if not s.active then
			continue
		end
		local t = (now - s.start) / view.Time
		if t >= 1 or not place(s) then
			hide(s)
			continue
		end
		shape(s, s.radius * (1 + view.Grow * t))
		for _, l in s.layers do
			for i, b in l.beams do
				b.Transparency = halfFade(l.transparency + (1 - l.transparency) * t, i == 1)
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	local s = slashes[p]
	if s then
		s.part:Destroy()
		if s.blade then
			s.blade.model:Destroy()
		end
		slashes[p] = nil
	end
end)

-- тестовая клавиша: только в Studio, без надписей на экране
if RunService:IsStudio() then
	local key = (Enum.KeyCode :: any)[sword.ToggleKey]
	local test = remotes:WaitForChild("SwordTest") :: RemoteEvent
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == key and not processed then
			test:FireServer("Toggle")
		end
	end)
end
