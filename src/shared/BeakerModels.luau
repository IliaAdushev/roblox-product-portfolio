-- 3D-модели мензурок с ДНК. Общий модуль: мензурки на земле и в руках, позже иконки в окнах.
-- По мензурке видно, чья ДНК:
--   жидкость цвета существа (у смешанной ДНК два слоя двух цветов),
--   на пробке фигурка существа (ботва моркови, помидорчик, тыковка, шляпа пугала,
--   шляпка гриба, срез пенька, рожки лешего); у смешанной рядом вторая маленькая фигурка,
--   аура цвета редкости и подпись над мензуркой.
--
-- BeakerModels.Build(typeId, scale, options) возвращает Model:
--   PrimaryPart "Mensurka" (стекло). Мензурка лежит вдоль локальной оси X:
--   чтобы поставить её стоя, поворачивай на 90 градусов вокруг Z (так делает CombatManager).
--   options.Aura = false  без ауры; options.Label = false  без подписи.

local Shapes = require(script.Parent:WaitForChild("Shapes"))
local BeakerTypes = require(script.Parent:WaitForChild("BeakerTypes"))
local Rarity = require(script.Parent:WaitForChild("Rarity"))

local BeakerModels = {}

local Ball, Block, Cyl = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder
local Mat = Enum.Material

local LEAF = Color3.fromRGB(70, 170, 60)
-- Жидкость матовая: светящийся материал выжигает цвета (оранжевая морковь выглядела жёлтой).
-- Светится мензурка аурой цвета редкости.
local LIQUID = Mat.SmoothPlastic
local CORK = Color3.fromRGB(150, 110, 70)

local function newPart(model, name, shape, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	Shapes.Apply(p, shape, size)
	p.CFrame = cf
	p.Color = color
	p.Material = material or Mat.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

-- Фигурки на пробке. base: точка на пробке (в локальных координатах мензурки, X вверх),
-- k: масштаб фигурки (у второй фигурки смешанной ДНК он меньше).
local TOPPERS = {}

TOPPERS.Carrot = function(P, base, k)
	-- Ботва моркови: три зелёных пера веером
	for i = 0, 2 do
		local a = i * math.rad(60)
		P("Leaf", Block, Vector3.new(0.75, 0.1, 0.24) * k, base * CFrame.new(0.35 * k, 0, 0) * CFrame.Angles(a, 0, 0)
			* CFrame.Angles(0, 0, math.rad(12 * (i - 1))), LEAF, Mat.Grass)
	end
	P("Root", Ball, Vector3.new(0.3, 0.3, 0.3) * k, base, Color3.fromRGB(255, 140, 30))
end

TOPPERS.Tomato = function(P, base, k)
	P("Tomato", Ball, Vector3.new(0.5, 0.58, 0.58) * k, base * CFrame.new(0.22 * k, 0, 0), Color3.fromRGB(230, 40, 40))
	for i = 0, 4 do
		local a = i * math.pi * 2 / 5
		P("Sepal", Block, Vector3.new(0.06, 0.3, 0.1) * k,
			base * CFrame.new(0.47 * k, 0, 0) * CFrame.Angles(a, 0, 0) * CFrame.new(0, 0.12 * k, 0), LEAF, Mat.Grass)
	end
end

TOPPERS.Pumpkin = function(P, base, k)
	local orange = Color3.fromRGB(255, 160, 40)
	P("Pumpkin", Ball, Vector3.new(0.42, 0.68, 0.68) * k, base * CFrame.new(0.2 * k, 0, 0), orange)
	for i = 0, 3 do
		local a = i * math.pi / 4
		P("Rib", Block, Vector3.new(0.4, 0.06, 0.7) * k, base * CFrame.new(0.2 * k, 0, 0) * CFrame.Angles(a, 0, 0),
			Color3.fromRGB(215, 120, 30))
	end
	P("Stem", Cyl, Vector3.new(0.22, 0.1, 0.1) * k, base * CFrame.new(0.48 * k, 0, 0), Color3.fromRGB(90, 130, 50), Mat.Wood)
end

TOPPERS.Scarecrow = function(P, base, k)
	local hat = Color3.fromRGB(150, 110, 60)
	P("HatBrim", Cyl, Vector3.new(0.06, 1.0, 1.0) * k, base * CFrame.new(0.04 * k, 0, 0), hat, Mat.Fabric)
	P("HatCrown", Cyl, Vector3.new(0.34, 0.55, 0.55) * k, base * CFrame.new(0.24 * k, 0, 0), hat, Mat.Fabric)
	P("HatBand", Cyl, Vector3.new(0.08, 0.57, 0.57) * k, base * CFrame.new(0.12 * k, 0, 0), Color3.fromRGB(170, 50, 45), Mat.Fabric)
	P("Straw", Block, Vector3.new(0.08, 0.5, 0.06) * k, base * CFrame.new(0.02 * k, 0.5 * k, 0) * CFrame.Angles(0, 0, 0.4),
		Color3.fromRGB(240, 210, 120), Mat.Fabric)
end

TOPPERS.Mushroom = function(P, base, k)
	P("Stem", Cyl, Vector3.new(0.25, 0.25, 0.25) * k, base * CFrame.new(0.12 * k, 0, 0), Color3.fromRGB(240, 230, 210))
	P("Cap", Ball, Vector3.new(0.36, 0.95, 0.95) * k, base * CFrame.new(0.32 * k, 0, 0), Color3.fromRGB(150, 60, 210))
	for i = 0, 3 do
		local a = i * math.pi / 2 + 0.4
		P("Dot", Ball, Vector3.new(0.1, 0.16, 0.16) * k,
			base * CFrame.new(0.44 * k, math.cos(a) * 0.25 * k, math.sin(a) * 0.25 * k), Color3.fromRGB(255, 255, 255))
	end
end

TOPPERS.Stump = function(P, base, k)
	P("Stump", Cyl, Vector3.new(0.34, 0.66, 0.66) * k, base * CFrame.new(0.17 * k, 0, 0), Color3.fromRGB(130, 85, 45), Mat.Wood)
	P("Rings", Cyl, Vector3.new(0.04, 0.56, 0.56) * k, base * CFrame.new(0.35 * k, 0, 0), Color3.fromRGB(225, 190, 140), Mat.Wood)
	P("Sprout", Ball, Vector3.new(0.3, 0.1, 0.18) * k, base * CFrame.new(0.42 * k, 0.12 * k, 0), LEAF, Mat.Grass)
end

TOPPERS.Leshy = function(P, base, k)
	local twig = Color3.fromRGB(120, 85, 55)
	for _, s in ipairs({ -1, 1 }) do
		P("Antler", Cyl, Vector3.new(0.6, 0.09, 0.09) * k, base * CFrame.new(0.28 * k, s * 0.14 * k, 0) * CFrame.Angles(0, 0, s * 0.55),
			twig, Mat.Wood)
		P("Tine", Cyl, Vector3.new(0.25, 0.07, 0.07) * k, base * CFrame.new(0.45 * k, s * 0.33 * k, 0) * CFrame.Angles(0, 0, -s * 0.5),
			twig, Mat.Wood)
	end
	P("Moss", Ball, Vector3.new(0.2, 0.45, 0.45) * k, base * CFrame.new(0.08 * k, 0, 0), Color3.fromRGB(80, 170, 70), Mat.Grass)
end

function BeakerModels.Build(typeId, scale, options)
	options = options or {}
	local S = scale or 2
	local info = BeakerTypes.Types[typeId] or BeakerTypes.Types[BeakerTypes.Default]
	local rarityColor = Rarity.Color(info.Rarity)

	local model = Instance.new("Model")
	model.Name = "Beaker"

	local function P(name, shape, size, cf, color, material)
		return newPart(model, name, shape, size, cf, color, material)
	end

	-- Стекло почти прозрачное, чтобы цвет ДНК внутри было видно издалека.
	local glass = P("Mensurka", Cyl, Vector3.new(1.5, 1.0, 1.0) * S, CFrame.new(), Color3.fromRGB(225, 240, 245), Mat.SmoothPlastic)
	glass.Transparency = 0.9
	glass:SetAttribute("BeakerType", typeId)
	model.PrimaryPart = glass

	if info.LiquidColor2 then
		-- Смешанная ДНК: два слоя жидкости.
		P("Liquid", Cyl, Vector3.new(0.46, 0.64, 0.64) * S, CFrame.new(-0.4 * S, 0, 0), info.LiquidColor, LIQUID)
		P("Liquid2", Cyl, Vector3.new(0.46, 0.64, 0.64) * S, CFrame.new(0.08 * S, 0, 0), info.LiquidColor2, LIQUID)
	else
		P("Liquid", Cyl, Vector3.new(0.95, 0.64, 0.64) * S, CFrame.new(-0.16 * S, 0, 0), info.LiquidColor, LIQUID)
	end

	P("Cork", Cyl, Vector3.new(0.28, 0.6, 0.6) * S, CFrame.new(0.82 * S, 0, 0), CORK, Mat.Wood)

	local base = CFrame.new(0.96 * S, 0, 0)
	local topper = TOPPERS[info.Topper]
	if topper then
		topper(P, info.Topper2 and (base * CFrame.new(0, -0.18 * S, 0)) or base, S)
	end
	local topper2 = info.Topper2 and TOPPERS[info.Topper2]
	if topper2 then
		topper2(P, base * CFrame.new(0, 0.42 * S, 0), S * 0.6)
	end

	if options.Aura ~= false then
		-- Аура цвета редкости: искры вокруг и мягкий свет.
		local common = info.Rarity == "Common"
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "Aura"
		sparks.Color = ColorSequence.new(rarityColor)
		sparks.LightEmission = 1
		sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, common and 0.5 or 0.1), NumberSequenceKeypoint.new(1, 1) })
		sparks.Rate = common and 6 or 16
		sparks.Lifetime = NumberRange.new(0.8, 1.4)
		sparks.Speed = NumberRange.new(1, 2.5)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Parent = glass
		-- Светящееся кольцо под мензуркой: чем реже, тем ярче и больше.
		local rank = Rarity.Rank(info.Rarity)
		local ring = P("AuraRing", Cyl, Vector3.new(0.04, (1.8 + rank * 0.25) * S, (1.8 + rank * 0.25) * S), CFrame.new(-0.78 * S, 0, 0),
			rarityColor, Mat.Neon)
		ring.Transparency = common and 0.65 or 0.35
		ring.CastShadow = false
		local light = Instance.new("PointLight")
		light.Name = "AuraLight"
		light.Color = rarityColor
		light.Range = common and 6 or 11
		light.Brightness = common and 0.8 or 2
		light.Parent = glass
	end

	-- Подпись только "ДНК": какая именно, игрок узнает, когда подберёт. Редкость видна по ауре.
	if options.Label ~= false then
		local gui = Instance.new("BillboardGui")
		gui.Name = "Label"
		gui.Size = UDim2.fromOffset(90, 26)
		gui.StudsOffsetWorldSpace = Vector3.new(0, 2.2 * S, 0)
		gui.MaxDistance = 70
		gui.Parent = glass
		local name = Instance.new("TextLabel")
		name.Size = UDim2.fromScale(1, 1)
		name.BackgroundTransparency = 1
		name.Font = Enum.Font.FredokaOne
		name.TextScaled = true
		name.Text = "ДНК"
		name.TextColor3 = Color3.new(1, 1, 1)
		name.TextStrokeTransparency = 0.2
		name.Parent = gui
	end

	return model
end

return BeakerModels
