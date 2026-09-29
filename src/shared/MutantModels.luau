-- 3D-модели дружелюбных мутантов (собраны из простых деталей).
-- Отличия от злых мобов огорода и леса, чтобы издалека читалось "это мой":
--   большие добрые глаза с бликом, улыбка, румянец, светлые цвета,
--   мягкое свечение и у каждого свой аксессуар (цветок, бантик, листик).
-- Золотой вариант весь золотой, искрится и светится ярче.
--
-- MutantModels.Build(typeId, golden) возвращает Model:
--   PrimaryPart "Root" стоит на земле (y = 0 у ног), лицо смотрит вперёд (-Z).
--   Все детали закреплены (Anchored), не мешают ходить и не ловят сетку.

local MutantTypes = require(script.Parent:WaitForChild("MutantTypes"))

local MutantModels = {}

local Ball, Block, Cyl = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder
local Mat = Enum.Material

local WHITE = Color3.fromRGB(255, 255, 255)
local PUPIL = Color3.fromRGB(40, 30, 30)
local BLUSH = Color3.fromRGB(255, 150, 170)
local SMILE = Color3.fromRGB(90, 40, 40)
local LEAF = Color3.fromRGB(110, 200, 90)
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- цилиндр Roblox лежит вдоль X, так ставим его стоя

local function part(model, name, shape, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Mat.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

-- Доброе лицо: глаза с бликами, улыбка дугой, румянец. Детали помечены "Face",
-- чтобы золотая покраска их не трогала.
-- center это центр лица на поверхности, size это масштаб лица.
local function face(model, center, size)
	local function facePart(name, shape, sz, cf, color, material)
		local p = part(model, name, shape, sz, cf, color, material)
		p:SetAttribute("Face", true)
		return p
	end
	for _, sx in ipairs({ -1, 1 }) do
		local eyePos = center + Vector3.new(sx * 0.32 * size, 0.12 * size, 0)
		facePart("EyeWhite", Ball, Vector3.new(0.42, 0.5, 0.2) * size, CFrame.new(eyePos), WHITE)
		facePart("Pupil", Ball, Vector3.new(0.26, 0.32, 0.12) * size, CFrame.new(eyePos + Vector3.new(0, -0.03 * size, -0.07 * size)), PUPIL)
		facePart("Sparkle", Ball, Vector3.new(0.1, 0.1, 0.06) * size,
			CFrame.new(eyePos + Vector3.new(0.05 * size, 0.07 * size, -0.12 * size)), WHITE, Mat.Neon)
		facePart("Blush", Ball, Vector3.new(0.3, 0.16, 0.08) * size,
			CFrame.new(center + Vector3.new(sx * 0.55 * size, -0.18 * size, -0.02 * size)), BLUSH)
	end
	-- Улыбка: дуга из пяти маленьких шариков, уголки вверх.
	for i = -2, 2 do
		local x = i * 0.1 * size
		local y = -0.22 * size + (i * i) * 0.025 * size
		facePart("Smile", Ball, Vector3.new(0.1, 0.1, 0.06) * size, CFrame.new(center + Vector3.new(x, y, -0.03 * size)), SMILE)
	end
end

-- Маленькие ножки-булочки, чтобы мутант "топал" по базе.
local function feet(model, color, spread, size)
	for _, sx in ipairs({ -1, 1 }) do
		part(model, "Foot", Ball, Vector3.new(0.55, 0.35, 0.7) * size, CFrame.new(sx * spread, 0.17 * size, -0.05 * size), color)
	end
end

local function flower(model, pos, size, petalColor)
	for i = 1, 5 do
		local a = i * math.pi * 2 / 5
		part(model, "Petal", Ball, Vector3.new(0.22, 0.08, 0.22) * size,
			CFrame.new(pos + Vector3.new(math.cos(a) * 0.14 * size, 0, math.sin(a) * 0.14 * size)), petalColor)
	end
	part(model, "FlowerCenter", Ball, Vector3.new(0.14, 0.1, 0.14) * size, CFrame.new(pos + Vector3.new(0, 0.03 * size, 0)),
		Color3.fromRGB(255, 220, 80))
end

local BUILDERS = {}

BUILDERS.Tomato = function(model)
	local R = 1.25
	local c = Vector3.new(0, 0.35 + R, 0)
	part(model, "Body", Ball, Vector3.new(R * 2, R * 1.85, R * 2), CFrame.new(c), Color3.fromRGB(255, 95, 80))
	part(model, "Shine", Ball, Vector3.new(0.5, 0.35, 0.12), CFrame.new(c + Vector3.new(-0.55, 0.6, -R + 0.25)), Color3.fromRGB(255, 190, 180))
	for i = 1, 5 do
		local a = i * math.pi * 2 / 5
		part(model, "Leaf", Ball, Vector3.new(0.3, 0.2, 0.9), CFrame.new(c + Vector3.new(math.cos(a) * 0.3, R * 0.9, math.sin(a) * 0.3))
			* CFrame.Angles(math.rad(70), a, 0), LEAF, Mat.Grass)
	end
	flower(model, c + Vector3.new(0.35, R * 0.95, 0.1), 1.2, Color3.fromRGB(255, 255, 255))
	face(model, c + Vector3.new(0, -0.1, -R * 0.93), 1.1)
	feet(model, Color3.fromRGB(230, 70, 60), 0.6, 1)
end

BUILDERS.Carrot = function(model)
	local ORANGE = Color3.fromRGB(255, 160, 60)
	local base = 0.35
	local rings = { { 1.0, 0.7 }, { 0.95, 0.75 }, { 0.8, 0.7 }, { 0.6, 0.6 }, { 0.38, 0.5 } }
	local y = base
	for i, r in ipairs(rings) do
		local rad, h = r[1], r[2]
		part(model, "Body" .. i, Cyl, Vector3.new(h, rad * 2, rad * 2), CFrame.new(0, y + h / 2, 0) * UPRIGHT, ORANGE)
		y += h
	end
	-- Вершина-хвостик внизу нет: морковка стоит "вверх ногами", ботва сверху, как весёлый человечек.
	for i = 1, 4 do
		local a = i * math.pi * 2 / 4
		part(model, "Leaf", Ball, Vector3.new(0.3, 1.2, 0.3), CFrame.new(math.cos(a) * 0.15, y + 0.5, math.sin(a) * 0.15)
			* CFrame.Angles(math.cos(a) * 0.4, 0, math.sin(a) * 0.4), LEAF, Mat.Grass)
	end
	-- Бантик на ботве.
	for _, sx in ipairs({ -1, 1 }) do
		part(model, "Bow", Ball, Vector3.new(0.4, 0.28, 0.15), CFrame.new(sx * 0.2, y + 0.1, -0.2), Color3.fromRGB(120, 180, 255))
	end
	face(model, Vector3.new(0, base + 1.25, -0.98), 1.05)
	feet(model, Color3.fromRGB(230, 130, 40), 0.55, 1)
end

BUILDERS.MiniScarecrow = function(model)
	local BURLAP = Color3.fromRGB(235, 210, 150)
	local SHIRT = Color3.fromRGB(110, 170, 230)
	local HAT = Color3.fromRGB(245, 215, 110)
	part(model, "Pole", Cyl, Vector3.new(1.2, 0.25, 0.25), CFrame.new(0, 0.6, 0) * UPRIGHT, Color3.fromRGB(150, 110, 70), Mat.Wood)
	part(model, "Shirt", Block, Vector3.new(1.5, 1.2, 0.8), CFrame.new(0, 1.7, 0), SHIRT, Mat.Fabric)
	part(model, "Arms", Cyl, Vector3.new(2.6, 0.22, 0.22), CFrame.new(0, 2.0, 0), Color3.fromRGB(150, 110, 70), Mat.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		part(model, "Straw", Ball, Vector3.new(0.4, 0.25, 0.4), CFrame.new(sx * 1.35, 2.0, 0), Color3.fromRGB(250, 220, 120), Mat.Fabric)
	end
	local head = Vector3.new(0, 2.95, 0)
	part(model, "Head", Ball, Vector3.new(1.5, 1.4, 1.4), CFrame.new(head), BURLAP, Mat.Fabric)
	part(model, "HatBrim", Cyl, Vector3.new(0.12, 2.2, 2.2), CFrame.new(head + Vector3.new(0, 0.55, 0)) * UPRIGHT, HAT, Mat.Fabric)
	part(model, "HatTop", Cyl, Vector3.new(0.6, 1.1, 1.1), CFrame.new(head + Vector3.new(0, 0.85, 0)) * UPRIGHT, HAT, Mat.Fabric)
	flower(model, head + Vector3.new(0.45, 0.7, -0.4), 1.4, Color3.fromRGB(255, 140, 190))
	face(model, head + Vector3.new(0, -0.05, -0.66), 0.95)
end

BUILDERS.Mushroom = function(model)
	local STEM = Color3.fromRGB(250, 240, 220)
	local CAP = Color3.fromRGB(240, 90, 90)
	part(model, "Stem", Cyl, Vector3.new(1.4, 1.3, 1.3), CFrame.new(0, 1.0, 0) * UPRIGHT, STEM)
	part(model, "Cap", Ball, Vector3.new(2.8, 1.5, 2.8), CFrame.new(0, 2.05, 0), CAP)
	for i = 1, 7 do
		local a = i * math.pi * 2 / 7
		part(model, "Dot", Ball, Vector3.new(0.35, 0.2, 0.35), CFrame.new(math.cos(a) * 0.9, 2.45, math.sin(a) * 0.9), WHITE)
	end
	part(model, "Leaf", Ball, Vector3.new(0.3, 0.12, 0.7), CFrame.new(0.4, 2.85, 0) * CFrame.Angles(0, 0.6, 0.3), LEAF, Mat.Grass)
	face(model, Vector3.new(0, 1.0, -0.66), 0.9)
	feet(model, STEM, 0.45, 0.9)
end

BUILDERS.Stump = function(model)
	local BARK = Color3.fromRGB(175, 125, 80)
	local RINGS = Color3.fromRGB(230, 200, 150)
	part(model, "Trunk", Cyl, Vector3.new(1.8, 2.0, 2.0), CFrame.new(0, 1.2, 0) * UPRIGHT, BARK, Mat.Wood)
	part(model, "Top", Cyl, Vector3.new(0.1, 1.85, 1.85), CFrame.new(0, 2.12, 0) * UPRIGHT, RINGS, Mat.Wood)
	part(model, "Ring", Cyl, Vector3.new(0.11, 1.1, 1.1), CFrame.new(0, 2.13, 0) * UPRIGHT, Color3.fromRGB(200, 160, 110), Mat.Wood)
	part(model, "Moss", Ball, Vector3.new(1.2, 0.4, 0.9), CFrame.new(-0.5, 2.15, 0.3), Color3.fromRGB(120, 200, 100), Mat.Grass)
	part(model, "Sprout", Ball, Vector3.new(0.2, 0.7, 0.2), CFrame.new(0.4, 2.5, 0.1), LEAF, Mat.Grass)
	part(model, "SproutLeaf", Ball, Vector3.new(0.5, 0.12, 0.3), CFrame.new(0.55, 2.85, 0.1) * CFrame.Angles(0, 0, 0.4), LEAF, Mat.Grass)
	face(model, Vector3.new(0, 1.35, -1.0), 1.05)
	feet(model, BARK, 0.6, 1)
end

BUILDERS.MiniLeshy = function(model)
	local MOSS = Color3.fromRGB(120, 200, 110)
	local TWIG = Color3.fromRGB(150, 105, 70)
	local c = Vector3.new(0, 1.7, 0)
	part(model, "Body", Ball, Vector3.new(2.3, 2.6, 2.1), CFrame.new(c), MOSS, Mat.Grass)
	part(model, "Belly", Ball, Vector3.new(1.4, 1.4, 0.4), CFrame.new(c + Vector3.new(0, -0.45, -0.9)), Color3.fromRGB(190, 240, 170))
	for _, sx in ipairs({ -1, 1 }) do
		-- Веточки-рожки
		part(model, "Antler", Cyl, Vector3.new(1.1, 0.18, 0.18), CFrame.new(c + Vector3.new(sx * 0.55, 1.55, 0))
			* CFrame.Angles(0, 0, math.pi / 2 - sx * 0.45), TWIG, Mat.Wood)
		part(model, "AntlerTip", Cyl, Vector3.new(0.5, 0.14, 0.14), CFrame.new(c + Vector3.new(sx * 0.85, 1.95, 0))
			* CFrame.Angles(0, 0, sx * 0.3), TWIG, Mat.Wood)
		part(model, "Arm", Ball, Vector3.new(0.45, 1.1, 0.45), CFrame.new(c + Vector3.new(sx * 1.2, -0.2, 0)) * CFrame.Angles(0, 0, sx * 0.4), MOSS, Mat.Grass)
	end
	for i = 1, 5 do
		local a = i * math.pi * 2 / 5
		part(model, "Crown", Ball, Vector3.new(0.5, 0.15, 0.3), CFrame.new(c + Vector3.new(math.cos(a) * 0.5, 1.25, math.sin(a) * 0.5))
			* CFrame.Angles(0, a, 0.3), Color3.fromRGB(255, 190, 90), Mat.Grass)
	end
	face(model, c + Vector3.new(0, 0.35, -1.0), 1.05)
	feet(model, TWIG, 0.55, 1)
end

local GOLD = Color3.fromRGB(255, 205, 50)

local function makeGolden(model)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.Name ~= "Root" and not p:GetAttribute("Face") then
			local _, _, v = p.Color:ToHSV()
			-- Сохраняем светлоту деталей, чтобы форма читалась, но всё в золоте.
			p.Color = Color3.fromHSV(0.13, 0.75, math.clamp(v * 0.9 + 0.15, 0.55, 1))
			p.Material = Mat.Metal
		end
	end
end

function MutantModels.Build(typeId, golden)
	local builder = BUILDERS[typeId]
	if not builder then
		builder = BUILDERS.Tomato
	end

	local model = Instance.new("Model")
	model.Name = MutantTypes.DisplayName(typeId, golden)

	local root = part(model, "Root", Block, Vector3.new(1, 0.2, 1), CFrame.new(0, 0.1, 0), WHITE)
	root.Transparency = 1
	model.PrimaryPart = root

	builder(model)

	if golden then
		makeGolden(model)
	end

	-- Мягкое свечение: союзник "светится", злые мобы нет.
	local body = model:FindFirstChild("Body") or model:FindFirstChild("Head") or model:FindFirstChild("Trunk")
		or model:FindFirstChild("Cap") or model:FindFirstChild("Body1")
	if body then
		local light = Instance.new("PointLight")
		light.Color = golden and GOLD or Color3.fromRGB(255, 240, 200)
		light.Range = golden and 14 or 9
		light.Brightness = golden and 2 or 1
		light.Parent = body
		if golden then
			local sparkles = Instance.new("Sparkles")
			sparkles.SparkleColor = GOLD
			sparkles.Parent = body
		end
	end

	return model
end

return MutantModels
