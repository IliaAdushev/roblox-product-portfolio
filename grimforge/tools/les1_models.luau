-- Лес1: простые низкие модели вещей для леса из частей (Part). Запускается один раз в Studio (Edit):
-- execute_luau с этим текстом создаёт ReplicatedStorage/Models/Forest/Forest<Имя>. Модели живут в месте
-- (Rojo их не трогает), этот файл нужен, чтобы пересоздать их. Правило 5: PrimaryPart "Root" внизу по центру.
-- Твёрдое (CanCollide): валуны, пень, ствол, повозка. Остальное без столкновений и без запросов.
local folder = game.ReplicatedStorage.Models.Forest
local PI = math.pi
local ROCK, WOOD, GRASS = Enum.Material.Slate, Enum.Material.Wood, Enum.Material.Grass

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function newModel(name)
	local old = folder:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CastShadow = false
	root.CFrame = CFrame.new(0, 0.1, 0)
	root.Parent = m
	m.PrimaryPart = root
	m.WorldPivot = root.CFrame
	m.Parent = folder
	return m
end

-- общая деталь: cf в мире модели, где земля y = 0
local function part(m, shape, size, cf, mat, color, solid, shadow)
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	p.Anchored = true
	p.CanCollide = solid == true
	p.CanQuery = solid == true
	p.CanTouch = false
	p.CastShadow = shadow ~= false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if mat == ROCK then
		p.MaterialVariant = "GF_DarkRock"
	end
	p.Parent = m
	return p
end

local function block(m, size, pos, yaw, mat, color, solid, shadow, tiltX, tiltZ)
	return part(
		m,
		Enum.PartType.Block,
		size,
		CFrame.new(pos) * CFrame.Angles(tiltX or 0, yaw, tiltZ or 0),
		mat,
		color,
		solid,
		shadow
	)
end

local function ball(m, d, pos, mat, color, solid, shadow)
	return part(m, Enum.PartType.Ball, Vector3.new(d, d, d), CFrame.new(pos), mat, color, solid, shadow)
end

-- вертикальный цилиндр (ось вверх), pos = центр
local function pillar(m, h, d, pos, yaw, mat, color, solid, shadow)
	return part(
		m,
		Enum.PartType.Cylinder,
		Vector3.new(h, d, d),
		CFrame.new(pos) * CFrame.Angles(0, yaw, PI / 2),
		mat,
		color,
		solid,
		shadow
	)
end

-- палка с основанием в pos, длина len, наклон tilt от вертикали в сторону yaw
local function stick(m, pos, len, d, yaw, tilt, mat, color, shadow)
	local r = CFrame.Angles(0, yaw, 0) * CFrame.Angles(tilt, 0, 0)
	return part(
		m,
		Enum.PartType.Cylinder,
		Vector3.new(len, d, d),
		CFrame.new(pos) * r * CFrame.new(0, len / 2, 0) * CFrame.Angles(0, 0, PI / 2),
		mat,
		color,
		false,
		shadow
	)
end

local stone, stoneDark = rgb(176, 178, 170), rgb(138, 140, 134) -- светлее: материал GF_DarkRock умножает цвет, тёмный давал чёрные камни
local moss = rgb(66, 96, 52)
local bark, barkLight = rgb(78, 56, 40), rgb(128, 98, 66)

-- валун с мхом, 1
do
	local m = newModel("ForestBoulder1")
	block(m, Vector3.new(4.6, 2.6, 4), Vector3.new(0, 1.2, 0), 0.35, ROCK, stone, true, true, 0.05, 0.04)
	block(m, Vector3.new(3.2, 2.2, 3), Vector3.new(1.7, 0.95, 0.9), -0.6, ROCK, stoneDark, true, true, -0.06, 0.1)
	block(m, Vector3.new(2.8, 2, 2.6), Vector3.new(-1.8, 0.85, -0.9), 1.05, ROCK, stone, true, true, 0.08, -0.05)
	block(m, Vector3.new(3.4, 0.5, 2.8), Vector3.new(0.1, 2.45, 0), 0.4, GRASS, moss, false, true, 0.05, 0.04)
end

-- валун, 2: ниже и шире, рядом мелкие камни
do
	local m = newModel("ForestBoulder2")
	block(m, Vector3.new(5.6, 1.9, 3.8), Vector3.new(0, 0.85, 0), -0.25, ROCK, stoneDark, true, true, 0, 0.06)
	block(m, Vector3.new(3.4, 2.4, 2.8), Vector3.new(-0.8, 1.05, 0.2), 0.7, ROCK, stone, true, true, 0.1, 0)
	block(m, Vector3.new(1.2, 0.8, 1), Vector3.new(3.4, 0.35, 1.6), 0.5, ROCK, stone, false, false)
	block(m, Vector3.new(0.9, 0.6, 0.8), Vector3.new(-3.2, 0.25, -1.6), 1.2, ROCK, stoneDark, false, false)
	block(m, Vector3.new(3.8, 0.45, 2.2), Vector3.new(-0.9, 2.15, 0.2), 0.7, GRASS, moss, false, true, 0.1, 0)
	block(m, Vector3.new(2.4, 0.35, 1.8), Vector3.new(1.4, 1.65, -0.2), -0.25, GRASS, rgb(76, 106, 56), false, true)
end

-- пень с корнями
do
	local m = newModel("ForestStump")
	pillar(m, 2.2, 2.6, Vector3.new(0, 1.1, 0), 0, WOOD, bark, true, true)
	pillar(m, 0.12, 2.35, Vector3.new(0, 2.22, 0), 0, WOOD, barkLight, false, false)
	for i = 0, 2 do
		local a = i * 2.1 + 0.4
		block(
			m,
			Vector3.new(0.7, 0.6, 2.2),
			Vector3.new(math.cos(a) * 1.7, 0.3, math.sin(a) * 1.7),
			-a + PI / 2,
			WOOD,
			bark,
			false,
			false,
			0.25,
			0
		)
	end
	block(m, Vector3.new(1.4, 0.15, 1.1), Vector3.new(0.9, 0.05, -1.7), 0.3, GRASS, moss, false, false)
end

-- поваленный ствол
do
	local m = newModel("ForestLog")
	part(
		m,
		Enum.PartType.Cylinder,
		Vector3.new(7.5, 2.2, 2.2),
		CFrame.new(0, 1.1, 0) * CFrame.Angles(0, 0, 0.03),
		WOOD,
		bark,
		true,
		true
	)
	part(
		m,
		Enum.PartType.Cylinder,
		Vector3.new(0.1, 1.9, 1.9),
		CFrame.new(3.78, 1.14, 0) * CFrame.Angles(0, 0, 0.03),
		WOOD,
		barkLight,
		false,
		false
	)
	block(m, Vector3.new(0.5, 0.5, 1.8), Vector3.new(-1, 2.1, 0.6), 0.6, WOOD, bark, false, false, 0.7, 0)
	block(m, Vector3.new(0.4, 0.4, 1.4), Vector3.new(1.6, 2, -0.5), -0.5, WOOD, bark, false, false, -0.8, 0)
	block(m, Vector3.new(3, 0.3, 1.4), Vector3.new(-1.2, 2.15, 0), 0, GRASS, moss, false, false)
end

-- куст с ягодами
do
	local m = newModel("ForestBerryBush")
	local leaf, leaf2 = rgb(52, 84, 44), rgb(62, 96, 50)
	ball(m, 2.6, Vector3.new(0, 1.1, 0), GRASS, leaf, false, true)
	ball(m, 2, Vector3.new(1.3, 0.8, 0.5), GRASS, leaf2, false, true)
	ball(m, 1.8, Vector3.new(-1.1, 0.75, -0.6), GRASS, leaf, false, true)
	for _, b in { { 0.6, 1.9, 0.9 }, { 1.6, 1.2, 1.1 } } do
		ball(m, 0.34, Vector3.new(b[1], b[2], b[3]), Enum.Material.SmoothPlastic, rgb(150, 28, 40), false, false)
	end
end

-- сухой куст
do
	local m = newModel("ForestDryBush")
	local dry = rgb(104, 82, 56)
	for i = 0, 4 do
		local a = i * 1.25
		stick(m, Vector3.new(math.cos(a) * 0.2, 0, math.sin(a) * 0.2), 2 + (i % 3) * 0.5, 0.13, a, 0.35 + (i % 2) * 0.25, WOOD, dry, false)
	end
end

-- грибы (три, разной высоты)
do
	local m = newModel("ForestMushrooms")
	local stem, cap = rgb(206, 196, 170), rgb(152, 56, 42)
	for _, s in { { 0, 0, 1 }, { 0.9, 0.5, 0.65 } } do
		local x, z, k = s[1], s[2], s[3]
		pillar(m, 0.9 * k, 0.36 * k, Vector3.new(x, 0.45 * k, z), 0, Enum.Material.SmoothPlastic, stem, false, false)
		pillar(m, 0.3 * k, 1.3 * k, Vector3.new(x, 0.95 * k, z), 0, Enum.Material.SmoothPlastic, i == 3 and rgb(120, 90, 60) or cap, false, false)
	end
end

-- кости
do
	local m = newModel("ForestBones")
	local bone = rgb(206, 200, 182)
	pillar(m, 3.2, 0.2, Vector3.new(0, 0.1, 0), 0.2, Enum.Material.Concrete, bone, false, false).CFrame =
		CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0.2, 0)
	for i = -1, 1 do
		stick(m, Vector3.new(i * 0.7, 0.1, 0), 1.5, 0.15, 0.2 + PI / 2 * (i % 2 == 0 and 1 or -1), 1.1, Enum.Material.Concrete, bone, false)
	end
	ball(m, 0.85, Vector3.new(-2.2, 0.4, 0.5), Enum.Material.Concrete, bone, false, false)
end

-- разбитая повозка
do
	local m = newModel("ForestCart")
	local plank, iron = rgb(92, 66, 44), rgb(54, 50, 46)
	block(m, Vector3.new(5.2, 0.35, 3), Vector3.new(0, 1.0, 0), 0.4, WOOD, plank, true, true, 0, 0.18)
	block(m, Vector3.new(5, 0.9, 0.25), Vector3.new(-0.2, 1.5, 1.3), 0.4, WOOD, plank, true, true, 0.1, 0.18)
	block(m, Vector3.new(2.6, 0.9, 0.25), Vector3.new(-1.2, 1.2, -1.4), 0.4, WOOD, plank, true, true, 0, 0.3)
	block(m, Vector3.new(1.6, 0.2, 0.5), Vector3.new(2.2, 0.3, -1.8), 1.1, WOOD, plank, false, false, 0, 0.1)
	block(m, Vector3.new(4.5, 0.3, 0.3), Vector3.new(-3.6, 0.5, 0.2), 0.25, WOOD, plank, false, true, 0, 0.12)
	part(
		m,
		Enum.PartType.Cylinder,
		Vector3.new(0.3, 2.6, 2.6),
		CFrame.new(1.2, 1.3, 2.1) * CFrame.Angles(0.1, 0.4, 0),
		WOOD,
		rgb(80, 58, 40),
		true,
		true
	)
	block(m, Vector3.new(2.4, 0.2, 0.2), Vector3.new(1.2, 1.3, 2.1), 0.4, WOOD, iron, false, false, 0.1, 0.8)
	block(m, Vector3.new(2.4, 0.2, 0.2), Vector3.new(1.2, 1.3, 2.1), 0.4, WOOD, iron, false, false, 0.1, -0.8)
end

-- болото: рогоз, осока, кочка
do
	local m = newModel("ForestCattail")
	local green, head = rgb(90, 112, 58), rgb(98, 64, 40)
	for i = 0, 1 do
		local a = i * 2.6
		local tilt = 0.08 + i * 0.05
		stick(m, Vector3.new(math.cos(a) * 0.3, 0, math.sin(a) * 0.3), 3.4, 0.13, a, tilt, GRASS, green, false)
		local top = Vector3.new(math.cos(a) * 0.3, 0, math.sin(a) * 0.3)
			+ (CFrame.Angles(0, a, 0) * CFrame.Angles(tilt, 0, 0)):VectorToWorldSpace(Vector3.new(0, 3.1, 0))
		pillar(m, 0.85, 0.3, top, 0, Enum.Material.SmoothPlastic, head, false, false)
	end
end

do
	local m = newModel("ForestSedge")
	local g = rgb(98, 128, 64)
	for i = 0, 2 do
		local a = i * 2.1
		block(
			m,
			Vector3.new(0.3, 1.9 - (i % 2) * 0.5, 0.08),
			Vector3.new(math.cos(a) * 0.3, 0.9, math.sin(a) * 0.3),
			a,
			GRASS,
			g,
			false,
			false,
			0,
			0.3 + (i % 2) * 0.15
		)
	end
end

do
	local m = newModel("ForestTussock")
	ball(m, 1.8, Vector3.new(0, 0.3, 0), GRASS, rgb(76, 100, 54), false, false)
end

return "models ok"
