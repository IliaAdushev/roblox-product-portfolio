-- 3D-модели дружелюбных мутантов (собраны из простых деталей).
-- Отличия от злых мобов огорода и леса, чтобы издалека читалось "это мой":
--   большие добрые глаза с бликом, улыбка, румянец, светлые цвета,
--   мягкое свечение и у каждого свой аксессуар (цветок, бантик, листик).
-- Чем реже мутант, тем ярче он светится цветом своей редкости (мифические и легендарные ещё искрятся).
--
-- MutantModels.Build(typeId) возвращает Model:
--   PrimaryPart "Root" стоит на земле (y = 0 у ног), лицо смотрит вперёд (-Z).
--   Все детали закреплены (Anchored), не мешают ходить и не ловят сетку.

local Shapes = require(script.Parent:WaitForChild("Shapes"))
local MutantTypes = require(script.Parent:WaitForChild("MutantTypes"))
local Rarity = require(script.Parent:WaitForChild("Rarity"))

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
	Shapes.Apply(p, shape, size)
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

-- Доброе лицо: глаза с бликами, улыбка дугой, румянец.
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

-- Морковка-конус: от широкой макушки (topY, topR) к острому кончику внизу (tipY).
-- Возвращает функцию радиуса на высоте y, чтобы ставить лицо на поверхность.
local function carrotBody(model, color, groove, tipY, topY, topR, tipR)
	local N = 8
	local h = (topY - tipY) / N
	local function radiusAt(y)
		local t = math.clamp((y - tipY) / (topY - tipY), 0, 1)
		return tipR + (topR - tipR) * (t ^ 0.6)
	end
	for i = 0, N - 1 do
		local y = tipY + h * (i + 0.5)
		local r = radiusAt(y)
		part(model, i == N - 1 and "Body" or ("Body" .. (i + 1)), Cyl, Vector3.new(h + 0.06, r * 2, r * 2), CFrame.new(0, y, 0) * UPRIGHT, color)
	end
	part(model, "Top", Ball, Vector3.new(topR * 2, 0.7, topR * 2), CFrame.new(0, topY, 0), color)
	part(model, "Tip", Ball, Vector3.new(tipR * 2.4, 0.5, tipR * 2.4), CFrame.new(0, tipY, 0), color)
	-- Бороздки поперёк, как у настоящей моркови.
	for i = 1, 4 do
		local y = tipY + (topY - tipY) * (0.18 + i * 0.17)
		local r = radiusAt(y)
		part(model, "Groove", Cyl, Vector3.new(0.07, r * 2 + 0.05, r * 2 + 0.05), CFrame.new(0, y, 0) * UPRIGHT, groove)
	end
	return radiusAt
end

-- Пышная морковная ботва: длинные листья веером вверх.
local function carrotLeaves(model, top, count, length)
	for i = 1, count do
		local a = i * math.pi * 2 / count
		local tilt = 0.45 + (i % 2) * 0.2
		part(model, "Leaf", Ball, Vector3.new(0.32, length, 0.55),
			CFrame.new(top + Vector3.new(math.cos(a) * 0.25, length * 0.42, math.sin(a) * 0.25))
				* CFrame.Angles(math.sin(a) * tilt, 0, -math.cos(a) * tilt), LEAF, Mat.Grass)
	end
	part(model, "LeafBase", Cyl, Vector3.new(0.35, 0.45, 0.45), CFrame.new(top + Vector3.new(0, 0.15, 0)) * UPRIGHT,
		Color3.fromRGB(80, 150, 60), Mat.Grass)
end

-- Тыква с глубокими дольками: тело, выпуклые дольки потемнее, толстый хвостик.
local function pumpkinBody(model, c, w, h, color, ribColor)
	part(model, "Body", Ball, Vector3.new(w, h, w), CFrame.new(c), color)
	for i = 0, 7 do
		local a = i * math.pi / 4
		part(model, "Rib", Ball, Vector3.new(w * 0.2, h * 1.0, w * 0.42),
			CFrame.new(c) * CFrame.Angles(0, a, 0) * CFrame.new(w * 0.4, 0, 0), ribColor)
	end
end

local function pumpkinStem(model, top)
	local STEM = Color3.fromRGB(105, 120, 50)
	part(model, "Stem", Cyl, Vector3.new(0.7, 0.42, 0.42), CFrame.new(top + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2 - 0.2),
		STEM, Mat.Wood)
	-- Завиток лозы и листик.
	for i = 1, 4 do
		local a = i * 1.3
		part(model, "Vine", Ball, Vector3.new(0.18, 0.18, 0.18), CFrame.new(top + Vector3.new(0.35 + math.cos(a) * 0.25, 0.25 + i * 0.08, math.sin(a) * 0.25)),
			Color3.fromRGB(110, 170, 70), Mat.Grass)
	end
	part(model, "PumpkinLeaf", Ball, Vector3.new(1.0, 0.12, 0.75), CFrame.new(top + Vector3.new(-0.45, 0.15, 0.2)) * CFrame.Angles(0, 0.5, 0.25),
		LEAF, Mat.Grass)
end

-- Рёбра коры вокруг ствола (кроме лицевой стороны -Z).
local function barkRidges(model, centerY, height, radius, color)
	for i = 1, 7 do
		local a = math.pi * 0.35 + i * (math.pi * 1.3 / 7)
		part(model, "BarkRidge", Block, Vector3.new(0.22, height, 0.2),
			CFrame.new(0, centerY, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -radius), color, Mat.Wood)
	end
end

-- Корни, расходящиеся у основания.
local function roots(model, count, radius, color, size)
	for i = 1, count do
		local a = i * math.pi * 2 / count + 0.3
		part(model, "Root", Ball, Vector3.new(size * 0.5, size * 0.35, size * 1.3),
			CFrame.new(math.cos(a) * radius, size * 0.15, math.sin(a) * radius) * CFrame.Angles(0, -a + math.pi / 2, 0), color, Mat.Wood)
	end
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
	part(model, "Stem", Cyl, Vector3.new(0.45, 0.2, 0.2), CFrame.new(c + Vector3.new(0, R * 0.98, 0)) * UPRIGHT, Color3.fromRGB(90, 140, 60), Mat.Wood)
	flower(model, c + Vector3.new(0.35, R * 0.95, 0.1), 1.2, Color3.fromRGB(255, 255, 255))
	face(model, c + Vector3.new(0, -0.1, -R * 0.93), 1.1)
	feet(model, Color3.fromRGB(230, 70, 60), 0.6, 1)
end

BUILDERS.Carrot = function(model)
	-- Морковка стоит на остром кончике между ножками: широкая макушка с ботвой сверху.
	local radiusAt = carrotBody(model, Color3.fromRGB(255, 135, 35), Color3.fromRGB(215, 100, 25), 0.5, 3.4, 1.05, 0.14)
	carrotLeaves(model, Vector3.new(0, 3.55, 0), 7, 1.9)
	face(model, Vector3.new(0, 2.65, -radiusAt(2.65) - 0.02), 0.95)
	feet(model, Color3.fromRGB(230, 120, 30), 0.6, 1)
end

BUILDERS.MiniScarecrow = function(model)
	-- Мини-пугало: шляпа, мешковина с вышитой улыбкой, клетчатая рубашка с заплатками, солома из рукавов.
	local BURLAP = Color3.fromRGB(235, 210, 150)
	local SHIRT = Color3.fromRGB(110, 170, 230)
	local PLAID = Color3.fromRGB(80, 130, 200)
	local STRAW = Color3.fromRGB(250, 220, 120)
	local HAT = Color3.fromRGB(245, 215, 110)
	local WOODC = Color3.fromRGB(150, 110, 70)
	part(model, "Pole", Cyl, Vector3.new(1.2, 0.25, 0.25), CFrame.new(0, 0.6, 0) * UPRIGHT, WOODC, Mat.Wood)
	part(model, "Shirt", Block, Vector3.new(1.5, 1.2, 0.8), CFrame.new(0, 1.7, 0), SHIRT, Mat.Fabric)
	for _, x in ipairs({ -0.4, 0.3 }) do
		part(model, "Plaid", Block, Vector3.new(0.12, 1.21, 0.81), CFrame.new(x, 1.7, 0), PLAID, Mat.Fabric)
	end
	part(model, "Plaid", Block, Vector3.new(1.51, 0.12, 0.81), CFrame.new(0, 1.9, 0), PLAID, Mat.Fabric)
	part(model, "Patch", Block, Vector3.new(0.38, 0.38, 0.05), CFrame.new(0.35, 1.5, -0.42), Color3.fromRGB(240, 140, 160), Mat.Fabric)
	part(model, "Belt", Block, Vector3.new(1.55, 0.18, 0.85), CFrame.new(0, 1.2, 0), Color3.fromRGB(170, 120, 70), Mat.Fabric)
	part(model, "Arms", Cyl, Vector3.new(2.6, 0.22, 0.22), CFrame.new(0, 2.0, 0), WOODC, Mat.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		part(model, "Sleeve", Cyl, Vector3.new(0.7, 0.45, 0.45), CFrame.new(sx * 0.95, 2.0, 0), SHIRT, Mat.Fabric)
		for k = -1, 1 do
			part(model, "Straw", Block, Vector3.new(0.5, 0.08, 0.08), CFrame.new(sx * 1.45, 2.0 + k * 0.1, k * 0.08) * CFrame.Angles(0, k * 0.4, k * 0.3),
				STRAW, Mat.Fabric)
		end
	end
	local head = Vector3.new(0, 2.95, 0)
	part(model, "Head", Ball, Vector3.new(1.5, 1.4, 1.4), CFrame.new(head), BURLAP, Mat.Fabric)
	-- Солома из-под шляпы.
	for i = 1, 8 do
		local a = i * math.pi * 2 / 8
		part(model, "Straw", Block, Vector3.new(0.08, 0.45, 0.08), CFrame.new(head + Vector3.new(math.cos(a) * 0.75, 0.25, math.sin(a) * 0.7))
			* CFrame.Angles(math.sin(a) * 0.5, 0, -math.cos(a) * 0.5), STRAW, Mat.Fabric)
	end
	part(model, "HatBrim", Cyl, Vector3.new(0.12, 2.2, 2.2), CFrame.new(head + Vector3.new(0, 0.55, 0)) * UPRIGHT, HAT, Mat.Fabric)
	part(model, "HatTop", Cyl, Vector3.new(0.6, 1.1, 1.1), CFrame.new(head + Vector3.new(0, 0.85, 0)) * UPRIGHT, HAT, Mat.Fabric)
	part(model, "HatBand", Cyl, Vector3.new(0.15, 1.13, 1.13), CFrame.new(head + Vector3.new(0, 0.62, 0)) * UPRIGHT, Color3.fromRGB(220, 90, 80), Mat.Fabric)
	flower(model, head + Vector3.new(0.45, 0.7, -0.4), 1.4, Color3.fromRGB(255, 140, 190))
	face(model, head + Vector3.new(0, -0.05, -0.66), 0.95)
end

BUILDERS.Mushroom = function(model)
	-- Грибочек: фиолетовая шляпка в белых пятнах, светлые пластинки снизу, юбочка на ножке.
	local STEM = Color3.fromRGB(250, 240, 220)
	local CAP = Color3.fromRGB(200, 90, 225)
	part(model, "Stem", Cyl, Vector3.new(1.4, 1.3, 1.3), CFrame.new(0, 1.0, 0) * UPRIGHT, STEM)
	part(model, "Skirt", Cyl, Vector3.new(0.18, 1.5, 1.5), CFrame.new(0, 1.55, 0) * UPRIGHT, Color3.fromRGB(240, 225, 200))
	part(model, "Gills", Cyl, Vector3.new(0.12, 2.5, 2.5), CFrame.new(0, 1.72, 0) * UPRIGHT, Color3.fromRGB(235, 200, 225))
	part(model, "Cap", Ball, Vector3.new(2.9, 1.6, 2.9), CFrame.new(0, 2.05, 0), CAP)
	for i = 1, 8 do
		local a = i * math.pi * 2 / 8
		local r = (i % 2 == 0) and 0.95 or 0.55
		part(model, "Dot", Ball, Vector3.new(0.38, 0.18, 0.38), CFrame.new(math.cos(a) * r, 2.45 + (r < 0.8 and 0.25 or 0), math.sin(a) * r), WHITE)
	end
	part(model, "Leaf", Ball, Vector3.new(0.3, 0.12, 0.7), CFrame.new(0.4, 2.85, 0) * CFrame.Angles(0, 0.6, 0.3), LEAF, Mat.Grass)
	face(model, Vector3.new(0, 1.0, -0.66), 0.9)
	feet(model, STEM, 0.45, 0.9)
end

BUILDERS.Stump = function(model)
	-- Пенёчек: кора в рёбрах, годовые кольца, корни, мох и росток сверху.
	local BARK = Color3.fromRGB(175, 125, 80)
	local RINGS = Color3.fromRGB(230, 200, 150)
	part(model, "Trunk", Cyl, Vector3.new(1.8, 2.0, 2.0), CFrame.new(0, 1.2, 0) * UPRIGHT, BARK, Mat.Wood)
	barkRidges(model, 1.2, 1.7, 1.02, Color3.fromRGB(140, 95, 60))
	part(model, "Top", Cyl, Vector3.new(0.1, 1.85, 1.85), CFrame.new(0, 2.12, 0) * UPRIGHT, RINGS, Mat.Wood)
	for _, d in ipairs({ 1.35, 0.85, 0.4 }) do
		part(model, "Ring", Cyl, Vector3.new(0.11, d, d), CFrame.new(0, 2.13, 0) * UPRIGHT, Color3.fromRGB(200, 160, 110), Mat.Wood)
	end
	roots(model, 5, 1.0, BARK, 0.9)
	part(model, "Moss", Ball, Vector3.new(1.2, 0.4, 0.9), CFrame.new(-0.5, 2.15, 0.3), Color3.fromRGB(120, 200, 100), Mat.Grass)
	part(model, "Sprout", Ball, Vector3.new(0.2, 0.7, 0.2), CFrame.new(0.4, 2.5, 0.1), LEAF, Mat.Grass)
	part(model, "SproutLeaf", Ball, Vector3.new(0.5, 0.12, 0.3), CFrame.new(0.55, 2.85, 0.1) * CFrame.Angles(0, 0, 0.4), LEAF, Mat.Grass)
	face(model, Vector3.new(0, 1.35, -1.0), 1.05)
	feet(model, BARK, 0.6, 1)
end

BUILDERS.MiniLeshy = function(model)
	-- Мини-леший: моховой комок с рожками-ветками, юбка из листьев, ручки-веточки и грибок на голове.
	local MOSS = Color3.fromRGB(120, 200, 110)
	local TWIG = Color3.fromRGB(150, 105, 70)
	local c = Vector3.new(0, 1.7, 0)
	part(model, "Body", Ball, Vector3.new(2.3, 2.6, 2.1), CFrame.new(c), MOSS, Mat.Grass)
	part(model, "Belly", Ball, Vector3.new(1.4, 1.4, 0.4), CFrame.new(c + Vector3.new(0, -0.45, -0.9)), Color3.fromRGB(190, 240, 170))
	for i = 0, 9 do
		local a = i * math.pi / 5
		local col = (i % 2 == 0) and Color3.fromRGB(240, 170, 70) or Color3.fromRGB(90, 170, 70)
		part(model, "SkirtLeaf", Ball, Vector3.new(0.7, 0.15, 0.5), CFrame.new(c + Vector3.new(math.cos(a) * 1.05, -1.0, math.sin(a) * 0.95))
			* CFrame.Angles(0, -a, math.rad(-25)), col, Mat.Grass)
	end
	for _, sx in ipairs({ -1, 1 }) do
		part(model, "Antler", Cyl, Vector3.new(1.1, 0.18, 0.18), CFrame.new(c + Vector3.new(sx * 0.55, 1.55, 0))
			* CFrame.Angles(0, 0, math.pi / 2 - sx * 0.45), TWIG, Mat.Wood)
		part(model, "AntlerTip", Cyl, Vector3.new(0.5, 0.14, 0.14), CFrame.new(c + Vector3.new(sx * 0.85, 1.95, 0))
			* CFrame.Angles(0, 0, sx * 0.3), TWIG, Mat.Wood)
		part(model, "AntlerTip", Cyl, Vector3.new(0.4, 0.12, 0.12), CFrame.new(c + Vector3.new(sx * 0.45, 2.0, 0))
			* CFrame.Angles(0, 0, math.pi / 2 + sx * 0.6), TWIG, Mat.Wood)
		-- Ручка-веточка с тремя пальчиками.
		part(model, "Arm", Cyl, Vector3.new(1.0, 0.18, 0.18), CFrame.new(c + Vector3.new(sx * 1.4, -0.1, 0)) * CFrame.Angles(0, 0, -sx * 0.5), TWIG, Mat.Wood)
		for f = -1, 1 do
			part(model, "Finger", Cyl, Vector3.new(0.3, 0.09, 0.09), CFrame.new(c + Vector3.new(sx * 1.85, -0.35 + f * 0.08, f * 0.1))
				* CFrame.Angles(0, f * 0.4, -sx * 0.9), TWIG, Mat.Wood)
		end
	end
	part(model, "HatStem", Cyl, Vector3.new(0.3, 0.2, 0.2), CFrame.new(c + Vector3.new(-0.4, 1.35, 0.2)) * UPRIGHT, Color3.fromRGB(245, 235, 215))
	part(model, "HatCap", Ball, Vector3.new(0.6, 0.3, 0.6), CFrame.new(c + Vector3.new(-0.4, 1.55, 0.2)), Color3.fromRGB(220, 70, 60))
	face(model, c + Vector3.new(0, 0.35, -1.0), 1.05)
	feet(model, TWIG, 0.55, 1)
end

-- Тыковка: приплюснутая тыква с дольками, хвостик и завиток листа.
BUILDERS.Pumpkin = function(model)
	local c = Vector3.new(0, 1.3, 0)
	pumpkinBody(model, c, 3.3, 2.1, Color3.fromRGB(255, 150, 35), Color3.fromRGB(220, 110, 20))
	pumpkinStem(model, c + Vector3.new(0, 1.0, 0))
	face(model, c + Vector3.new(0, 0, -1.62), 1.1)
	feet(model, Color3.fromRGB(220, 115, 30), 0.75, 1)
end

-- Помидоро-морковь: помидорное тело с полоской, на голове ботва моркови.
BUILDERS.TomatoCarrot = function(model)
	-- Помидор с морковным носом и морковной ботвой.
	local R = 1.25
	local c = Vector3.new(0, 0.35 + R, 0)
	part(model, "Body", Ball, Vector3.new(R * 2, R * 1.85, R * 2), CFrame.new(c), Color3.fromRGB(240, 70, 55))
	part(model, "Shine", Ball, Vector3.new(0.5, 0.35, 0.12), CFrame.new(c + Vector3.new(-0.55, 0.6, -R + 0.25)), Color3.fromRGB(255, 180, 170))
	carrotLeaves(model, c + Vector3.new(0, R * 0.85, 0), 6, 1.5)
	-- Нос-морковка торчит вперёд.
	for i, k in ipairs({ 0.42, 0.32, 0.22, 0.12 }) do
		part(model, "CarrotNose", Cyl, Vector3.new(0.22, k * 2, k * 2),
			CFrame.new(c + Vector3.new(0, -0.05, -R * 0.9 - (i - 1) * 0.2)) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(255, 140, 35))
	end
	face(model, c + Vector3.new(0, 0.05, -R * 0.93), 1.1)
	feet(model, Color3.fromRGB(220, 70, 50), 0.6, 1)
end

-- Тыквомидор: красная тыква с дольками и звёздочкой помидора сверху.
BUILDERS.PumpkinTomato = function(model)
	-- Тыквомидор: красная тыква с глубокими дольками и звёздочкой листьев помидора сверху.
	local c = Vector3.new(0, 1.3, 0)
	pumpkinBody(model, c, 3.1, 2.1, Color3.fromRGB(235, 70, 50), Color3.fromRGB(195, 45, 35))
	for i = 1, 5 do
		local a = i * math.pi * 2 / 5
		part(model, "Sepal", Ball, Vector3.new(0.3, 0.15, 1.0), CFrame.new(c + Vector3.new(math.cos(a) * 0.35, 1.0, math.sin(a) * 0.35))
			* CFrame.Angles(0, -a + math.pi / 2, 0) * CFrame.Angles(math.rad(-15), 0, 0), LEAF, Mat.Grass)
	end
	part(model, "Stem", Cyl, Vector3.new(0.5, 0.25, 0.25), CFrame.new(c + Vector3.new(0, 1.2, 0)) * UPRIGHT, Color3.fromRGB(90, 140, 60), Mat.Wood)
	face(model, c + Vector3.new(0, 0, -1.52), 1.1)
	feet(model, Color3.fromRGB(200, 60, 45), 0.7, 1)
end

-- Морко-тыква: тело-морковка тыквенного цвета с дольками, хвостик тыквы и ботва.
BUILDERS.CarrotPumpkin = function(model)
	-- Тыква морковного цвета с морковными бороздками и пышной морковной ботвой вместо хвостика.
	local c = Vector3.new(0, 1.4, 0)
	pumpkinBody(model, c, 3.1, 2.4, Color3.fromRGB(255, 145, 40), Color3.fromRGB(225, 110, 25))
	for _, dy in ipairs({ -0.5, 0.4 }) do
		part(model, "Groove", Cyl, Vector3.new(0.08, 2.95, 2.95), CFrame.new(c + Vector3.new(0, dy, 0)) * UPRIGHT, Color3.fromRGB(200, 95, 20))
	end
	carrotLeaves(model, c + Vector3.new(0, 1.15, 0), 7, 1.7)
	face(model, c + Vector3.new(0, 0.05, -1.52), 1.1)
	feet(model, Color3.fromRGB(220, 115, 30), 0.7, 1)
end

-- Пугало-страж: мини-пугало с щитом, красным плащом и латунным обручем на шляпе.
BUILDERS.ScarecrowGuard = function(model)
	BUILDERS.MiniScarecrow(model)
	local BRASS = Color3.fromRGB(215, 170, 70)
	part(model, "Cape", Block, Vector3.new(1.6, 1.8, 0.12), CFrame.new(0, 1.6, 0.48) * CFrame.Angles(math.rad(-8), 0, 0),
		Color3.fromRGB(190, 40, 40), Mat.Fabric)
	part(model, "Shield", Cyl, Vector3.new(0.15, 1.3, 1.3), CFrame.new(-1.45, 1.75, -0.25) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(120, 85, 50), Mat.Wood)
	part(model, "ShieldRim", Cyl, Vector3.new(0.16, 0.5, 0.5), CFrame.new(-1.46, 1.75, -0.32) * CFrame.Angles(0, math.rad(90), 0), BRASS, Mat.Metal)
	part(model, "HatBand", Cyl, Vector3.new(0.18, 1.14, 1.14), CFrame.new(0, 3.72, 0) * UPRIGHT, BRASS, Mat.Metal)
	part(model, "Spear", Cyl, Vector3.new(3.2, 0.12, 0.12), CFrame.new(1.45, 2.1, -0.1) * UPRIGHT, Color3.fromRGB(140, 100, 60), Mat.Wood)
	part(model, "SpearTip", Ball, Vector3.new(0.3, 0.55, 0.3), CFrame.new(1.45, 3.75, -0.1), BRASS, Mat.Metal)
end

-- Золотой урожай: плетёная корзинка с лицом, из неё торчат морковь, помидор, тыковка и кукуруза.
BUILDERS.GoldenHarvest = function(model)
	-- Плетёная корзинка с лицом, из неё торчат морковь, помидор, тыковка и кукуруза. Золотые ручка и ободок.
	local WICKER = Color3.fromRGB(195, 145, 75)
	local WEAVE = Color3.fromRGB(150, 105, 50)
	local GOLDEN = Color3.fromRGB(255, 205, 50)
	part(model, "Body", Cyl, Vector3.new(1.7, 2.9, 2.9), CFrame.new(0, 1.15, 0) * UPRIGHT, WICKER, Mat.Fabric)
	for _, y in ipairs({ 0.6, 1.05, 1.5 }) do
		part(model, "Weave", Cyl, Vector3.new(0.12, 2.96, 2.96), CFrame.new(0, y, 0) * UPRIGHT, WEAVE, Mat.Fabric)
	end
	part(model, "Rim", Cyl, Vector3.new(0.28, 3.1, 3.1), CFrame.new(0, 2.02, 0) * UPRIGHT, GOLDEN, Mat.Metal)
	-- Ручка дугой из золотых бусин.
	for i = 0, 10 do
		local a = math.pi * i / 10
		part(model, "Handle", Ball, Vector3.new(0.32, 0.32, 0.32), CFrame.new(math.cos(a) * 1.35, 2.1 + math.sin(a) * 1.6, 0.25), GOLDEN, Mat.Metal)
	end
	-- Урожай торчит над ободком.
	for i, k in ipairs({ 0.3, 0.24, 0.17, 0.1 }) do
		part(model, "Carrot", Cyl, Vector3.new(0.3, k * 2, k * 2), CFrame.new(-0.75, 2.2 + i * 0.28, 0.25) * CFrame.Angles(0, 0, math.pi / 2 + 0.35),
			Color3.fromRGB(255, 135, 35))
	end
	part(model, "CarrotLeaf", Ball, Vector3.new(0.25, 0.9, 0.35), CFrame.new(-0.9, 1.95, 0.35), LEAF, Mat.Grass)
	part(model, "Tomato", Ball, Vector3.new(1.0, 0.92, 1.0), CFrame.new(0.65, 2.35, 0.1), Color3.fromRGB(230, 50, 45))
	part(model, "TomatoTop", Ball, Vector3.new(0.5, 0.12, 0.5), CFrame.new(0.65, 2.82, 0.1), LEAF, Mat.Grass)
	part(model, "Pumpkin", Ball, Vector3.new(1.2, 0.85, 1.2), CFrame.new(0, 2.3, 0.75), Color3.fromRGB(255, 160, 40))
	part(model, "PumpkinStem", Cyl, Vector3.new(0.3, 0.18, 0.18), CFrame.new(0, 2.8, 0.75) * UPRIGHT, Color3.fromRGB(105, 120, 50), Mat.Wood)
	part(model, "Corn", Ball, Vector3.new(0.5, 1.6, 0.5), CFrame.new(0.2, 2.75, 1.0) * CFrame.Angles(-0.25, 0, -0.2), GOLDEN)
	part(model, "Husk", Ball, Vector3.new(0.6, 1.0, 0.25), CFrame.new(0.35, 2.4, 1.05) * CFrame.Angles(-0.25, 0, -0.5), Color3.fromRGB(150, 200, 90),
		Mat.Grass)
	face(model, Vector3.new(0, 1.15, -1.47), 1.15)
	feet(model, WICKER, 0.75, 1)
end

-- Грибопень: пенёк с фиолетовой шляпкой гриба вместо макушки.
BUILDERS.MushroomStump = function(model)
	-- Грибопень: пенёк в коре с корнями, сверху фиолетовая шляпка, сбоку маленький гриб.
	local BARK = Color3.fromRGB(165, 115, 75)
	part(model, "Trunk", Cyl, Vector3.new(1.6, 2.0, 2.0), CFrame.new(0, 1.1, 0) * UPRIGHT, BARK, Mat.Wood)
	barkRidges(model, 1.1, 1.5, 1.02, Color3.fromRGB(130, 88, 55))
	roots(model, 5, 1.0, BARK, 0.85)
	part(model, "Gills", Cyl, Vector3.new(0.1, 2.5, 2.5), CFrame.new(0, 1.92, 0) * UPRIGHT, Color3.fromRGB(230, 195, 225))
	part(model, "Cap", Ball, Vector3.new(2.8, 1.3, 2.8), CFrame.new(0, 2.15, 0), Color3.fromRGB(190, 80, 220))
	for i = 1, 6 do
		local a = i * math.pi * 2 / 6
		part(model, "Dot", Ball, Vector3.new(0.3, 0.18, 0.3), CFrame.new(math.cos(a) * 0.85, 2.55, math.sin(a) * 0.85), WHITE)
	end
	part(model, "SideStem", Cyl, Vector3.new(0.5, 0.25, 0.25), CFrame.new(1.05, 0.9, 0.2) * UPRIGHT, Color3.fromRGB(245, 235, 215))
	part(model, "SideCap", Ball, Vector3.new(0.7, 0.35, 0.7), CFrame.new(1.05, 1.2, 0.2), Color3.fromRGB(200, 80, 60))
	part(model, "Moss", Ball, Vector3.new(0.9, 0.35, 0.7), CFrame.new(0.6, 0.6, -0.75), Color3.fromRGB(120, 200, 100), Mat.Grass)
	face(model, Vector3.new(0, 1.2, -1.0), 1.0)
	feet(model, BARK, 0.6, 1)
end

-- Лесной дух: полупрозрачный светящийся огонёк с листовой короной, парит и тает книзу.
BUILDERS.ForestSpirit = function(model)
	local GLOW = Color3.fromRGB(130, 255, 200)
	local c = Vector3.new(0, 2.2, 0)
	local body = part(model, "Body", Ball, Vector3.new(2.2, 2.2, 2.2), CFrame.new(c), GLOW, Mat.Neon)
	body.Transparency = 0.35
	for i, k in ipairs({ 0.75, 0.5, 0.3 }) do
		local tail = part(model, "Tail", Ball, Vector3.new(k * 1.8, k * 1.8, k * 1.8), CFrame.new(c + Vector3.new(0, -0.9 - i * 0.45, 0.1 * i)),
			GLOW, Mat.Neon)
		tail.Transparency = 0.4 + i * 0.1
	end
	for i = 1, 6 do
		local a = i * math.pi * 2 / 6
		part(model, "Leaf", Ball, Vector3.new(0.55, 0.14, 0.3), CFrame.new(c + Vector3.new(math.cos(a) * 0.55, 1.05, math.sin(a) * 0.55))
			* CFrame.Angles(0, -a, 0.35), Color3.fromRGB(80, 200, 90), Mat.Grass)
	end
	-- Светлячки вокруг.
	for i = 1, 5 do
		local a = i * math.pi * 2 / 5
		part(model, "Firefly", Ball, Vector3.new(0.22, 0.22, 0.22), CFrame.new(c + Vector3.new(math.cos(a) * 1.6, math.sin(i * 1.7) * 0.6, math.sin(a) * 1.6)),
			Color3.fromRGB(255, 250, 150), Mat.Neon)
	end
	face(model, c + Vector3.new(0, 0, -1.05), 1.0)
end

-- Древень: доброе дерево-великан, ствол с лицом, пышная крона с золотыми листьями.
BUILDERS.Ancient = function(model)
	-- Древень: доброе дерево-великан, ствол в коре с корнями, ветки-руки, пышная многоярусная крона с золотыми листьями.
	local BARK = Color3.fromRGB(120, 85, 55)
	part(model, "Trunk", Cyl, Vector3.new(3.2, 2.2, 2.2), CFrame.new(0, 1.9, 0) * UPRIGHT, BARK, Mat.Wood)
	barkRidges(model, 1.9, 3.0, 1.12, Color3.fromRGB(90, 62, 40))
	roots(model, 6, 1.2, BARK, 1.1)
	part(model, "Moss", Ball, Vector3.new(1.0, 0.5, 0.6), CFrame.new(-0.7, 1.0, -0.85), Color3.fromRGB(110, 180, 80), Mat.Grass)
	local crowns = {
		{ Vector3.new(0, 4.4, 0), 2.8 }, { Vector3.new(-1.25, 4.0, 0.2), 2.2 }, { Vector3.new(1.25, 4.0, 0.2), 2.2 },
		{ Vector3.new(0, 4.1, 1.0), 2.2 }, { Vector3.new(0, 5.3, 0.2), 1.9 }, { Vector3.new(0.7, 4.9, -0.6), 1.5 },
	}
	for i, cinfo in ipairs(crowns) do
		local col = (i % 2 == 0) and Color3.fromRGB(100, 170, 75) or Color3.fromRGB(85, 150, 65)
		part(model, "Crown" .. i, Ball, Vector3.new(cinfo[2], cinfo[2] * 0.85, cinfo[2]), CFrame.new(cinfo[1]), col, Mat.Grass)
	end
	for i = 1, 8 do
		local a = i * math.pi * 2 / 8
		part(model, "GoldLeaf", Ball, Vector3.new(0.5, 0.2, 0.4), CFrame.new(math.cos(a) * 1.4, 4.6 + (i % 3) * 0.35, math.sin(a) * 1.4)
			* CFrame.Angles(0, -a, 0.3), Color3.fromRGB(255, 205, 60), Mat.Neon)
	end
	for _, sx in ipairs({ -1, 1 }) do
		part(model, "Branch", Cyl, Vector3.new(1.5, 0.32, 0.32), CFrame.new(sx * 1.45, 2.5, 0) * CFrame.Angles(0, 0, sx * 0.5), BARK, Mat.Wood)
		part(model, "BranchLeaf", Ball, Vector3.new(0.7, 0.45, 0.6), CFrame.new(sx * 2.1, 2.95, 0), Color3.fromRGB(100, 170, 75), Mat.Grass)
	end
	face(model, Vector3.new(0, 2.2, -1.1), 1.15)
end

function MutantModels.Build(typeId)
	local builder = BUILDERS[typeId] or BUILDERS.Tomato
	local info = MutantTypes.Types[typeId]
	local rarityId = info and info.Rarity or "Common"
	local rarityColor = Rarity.Color(rarityId)

	local model = Instance.new("Model")
	model.Name = MutantTypes.DisplayName(typeId)

	local root = part(model, "Root", Block, Vector3.new(1, 0.2, 1), CFrame.new(0, 0.1, 0), WHITE)
	root.Transparency = 1
	model.PrimaryPart = root

	builder(model)

	-- Свечение: у обычных мягкий тёплый свет (союзник "светится", злые мобы нет),
	-- у редких и выше свет цвета редкости, у мифических и легендарных ещё искры.
	local body
	for _, name in ipairs({ "Body", "Head", "Trunk", "Cap", "Body1" }) do
		body = body or model:FindFirstChild(name)
	end
	if body then
		local rank = Rarity.Rank(rarityId)
		local light = Instance.new("PointLight")
		light.Color = rank > 1 and rarityColor or Color3.fromRGB(255, 240, 200)
		light.Range = 8 + rank * 2
		light.Brightness = 0.8 + rank * 0.4
		light.Parent = body
		if rank >= 4 then
			local sparkles = Instance.new("Sparkles")
			sparkles.SparkleColor = rarityColor
			sparkles.Parent = body
		end
	end

	return model
end

return MutantModels
