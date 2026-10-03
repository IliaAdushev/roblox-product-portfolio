-- Дом игрока: стадии и улучшения (справочник BaseLevels). Покупка в окне "База", вкладка "Улучшения".
--
-- На каждой стадии 5 улучшений, у каждого свой маленький бонус и своя деталь на базе.
-- Когда куплены все 5, можно перейти на следующую стадию: новое главное здание и больше мест.
-- Места для мутантов пишутся в атрибут игрока BaseSlots (его читает MutantBase),
-- бонус к доходу и часам вне игры MutantBase считает сам через BaseLevels.Bonuses.
--
-- Разваленный загон строит BasePen одинаковым для всех баз и помечает детали:
--   PenTag = "Junk"   мусор на полу (доски, гвозди, грязь), его убирает улучшение "Прибраться"
--   PenTag = "Fence"  старый кривой забор, его заменяет новый при "Починить забор"
-- База выдаётся заново при каждом заходе, поэтому всё строится на ту базу, что игрок получил сейчас,
-- а при выходе загон возвращается в разваленный вид для следующего хозяина.
--
-- Всё открытое: навесы на столбах, стена только сзади, низкие перила. Закрытых комнат нет,
-- чтобы по базе было удобно ходить и убегать от мобов.

local Shapes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shapes"))
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BaseLevels = require(ReplicatedStorage:WaitForChild("BaseLevels"))

local CONFIG = {
	RequestCooldown = 0.4,
	FenceHalf = 33, -- где стоит забор (половина базы минус отступ)
	FenceSegments = 8,
	WindmillSpeed = 0.6, -- скорость крыльев мельницы (радиан в секунду)
}

local mapFolder = Workspace:WaitForChild("Map")

local decorFolder = Instance.new("Folder")
decorFolder.Name = "BaseDecor"
decorFolder.Parent = mapFolder

local remote = ReplicatedStorage:FindFirstChild("BaseUpgradeRemote")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "BaseUpgradeRemote"
	remote.Parent = ReplicatedStorage
end

local Block, Ball, Cyl = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local Mat = Enum.Material
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local WOOD = Color3.fromRGB(176, 132, 88)
local OLD_WOOD = Color3.fromRGB(128, 104, 80)
local DARK_WOOD = Color3.fromRGB(96, 66, 42)
local WHITE = Color3.fromRGB(240, 238, 230)
local HAY = Color3.fromRGB(230, 196, 104)
local STONE = Color3.fromRGB(150, 146, 138)
local GOLD = Color3.fromRGB(255, 200, 60)
local GLASS = Color3.fromRGB(200, 235, 230)
local WATER = Color3.fromRGB(80, 160, 230)
local LEAF = Color3.fromRGB(90, 180, 80)
local RED_ROOF = Color3.fromRGB(170, 60, 50)
local BARN_RED = Color3.fromRGB(165, 48, 40)
local DNA_GREEN = Color3.fromRGB(90, 240, 130)
local DNA_PINK = Color3.fromRGB(255, 100, 180)

-- Строитель деталей в координатах базы: (0,0,0) это центр верхней грани базы,
-- -Z смотрит к центру карты (там вход и точка возрождения), забор на ±33.
local function makeBuilder(basePart, model)
	local origin = basePart.CFrame * CFrame.new(0, basePart.Size.Y / 2, 0)
	return function(name, shape, size, localCF, color, material, collide)
		local p = Instance.new("Part")
		p.Name = name
		Shapes.Apply(p, shape, size)
		p.CFrame = origin * localCF
		p.Color = color
		p.Material = material or Mat.SmoothPlastic
		p.Anchored = true
		p.CanCollide = collide or false
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end, origin
end

local function light(part, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness or 1
	l.Parent = part
end

local function flowers(P, cx, cz, count, spread)
	local colors = { Color3.fromRGB(255, 120, 170), Color3.fromRGB(255, 220, 80), Color3.fromRGB(170, 120, 255), WHITE }
	for i = 1, count do
		local x = cx + math.sin(i * 2.4) * spread
		local z = cz + math.cos(i * 1.7) * spread * 0.4
		P("Stem", Block, Vector3.new(0.15, 0.9, 0.15), CFrame.new(x, 1.1, z), LEAF)
		P("Flower", Ball, Vector3.new(0.7, 0.4, 0.7), CFrame.new(x, 1.6, z), colors[i % #colors + 1])
	end
end

---------------------------------------------------------------- Главное здание стадии

local MAIN = {}

-- Сарай: навес на четырёх столбах и стена сзади. Покрашенный, если куплено "Покрасить сарай".
MAIN[2] = function(P, has)
	local painted = has("Paint")
	local wallColor = painted and Color3.fromRGB(235, 220, 190) or OLD_WOOD
	for _, x in ipairs({ -9, 9 }) do
		for _, z in ipairs({ 21, 31 }) do
			P("ShedPost", Block, Vector3.new(0.9, 8.6, 0.9), CFrame.new(x, 4.3, z), DARK_WOOD, Mat.Wood, true)
		end
	end
	P("ShedWall", Block, Vector3.new(18.6, 8, 0.5), CFrame.new(0, 4, 31.6), wallColor, Mat.WoodPlanks, true)
	P("ShedRoof", Block, Vector3.new(21, 0.5, 13), CFrame.new(0, 8.6, 26) * CFrame.Angles(math.rad(-8), 0, 0),
		painted and RED_ROOF or Color3.fromRGB(110, 92, 72), Mat.WoodPlanks, true)
	for i, x in ipairs({ -5, 0, 5 }) do
		P("HayInside" .. i, Block, Vector3.new(3.4, 2, 2.4), CFrame.new(x, 1, 29.5) * CFrame.Angles(0, i * 0.3, 0), HAY, Mat.Fabric, true)
	end
end

-- Домик: стена с дверью и окнами, крыша-веранда на столбах (под ней можно ходить), труба.
MAIN[3] = function(P)
	P("HouseWall", Block, Vector3.new(22, 10, 0.6), CFrame.new(0, 5, 31.6), Color3.fromRGB(232, 214, 178), Mat.WoodPlanks, true)
	P("Door", Block, Vector3.new(4, 7, 0.3), CFrame.new(0, 3.5, 31.2), DARK_WOOD, Mat.Wood)
	P("DoorKnob", Ball, Vector3.new(0.4, 0.4, 0.4), CFrame.new(1.4, 3.4, 31), GOLD, Mat.Metal)
	for _, x in ipairs({ -6.5, 6.5 }) do
		P("WindowFrame", Block, Vector3.new(3.6, 3.2, 0.3), CFrame.new(x, 5.8, 31.2), WHITE)
		P("WindowGlass", Block, Vector3.new(3, 2.6, 0.3), CFrame.new(x, 5.8, 31.1), Color3.fromRGB(150, 200, 235), Mat.Glass)
		P("Shutter", Block, Vector3.new(1, 3.2, 0.2), CFrame.new(x - 2.4, 5.8, 31.1), Color3.fromRGB(70, 120, 90))
		P("Shutter", Block, Vector3.new(1, 3.2, 0.2), CFrame.new(x + 2.4, 5.8, 31.1), Color3.fromRGB(70, 120, 90))
	end
	for _, x in ipairs({ -10.5, 10.5 }) do
		P("PorchPost", Block, Vector3.new(0.9, 9, 0.9), CFrame.new(x, 4.5, 20), WHITE, Mat.Wood, true)
	end
	P("HouseRoof", Block, Vector3.new(25, 0.6, 14), CFrame.new(0, 9.6, 25.6) * CFrame.Angles(math.rad(-10), 0, 0), RED_ROOF, Mat.Slate, true)
	P("Chimney", Block, Vector3.new(2, 4, 2), CFrame.new(7, 12.5, 30), Color3.fromRGB(150, 80, 60), Mat.Brick, true)
end

-- Ферма: большая стена амбара с белой X-дверью и треугольной крышей.
MAIN[4] = function(P)
	P("BarnWall", Block, Vector3.new(26, 13, 0.8), CFrame.new(0, 6.5, 31.8), BARN_RED, Mat.WoodPlanks, true)
	for _, x in ipairs({ -13, 13 }) do
		P("BarnTrim", Block, Vector3.new(0.8, 13, 1), CFrame.new(x, 6.5, 31.6), WHITE)
	end
	P("BarnDoor", Block, Vector3.new(8, 9, 0.3), CFrame.new(0, 4.5, 31.3), Color3.fromRGB(140, 40, 34), Mat.Wood)
	P("DoorFrame", Block, Vector3.new(8.6, 0.6, 0.4), CFrame.new(0, 9.1, 31.2), WHITE)
	for _, a in ipairs({ 42, -42 }) do
		P("DoorX", Block, Vector3.new(0.5, 11.5, 0.2), CFrame.new(0, 4.5, 31.1) * CFrame.Angles(0, 0, math.rad(a)), WHITE)
	end
	for _, sx in ipairs({ -1, 1 }) do
		P("BarnRoof", Block, Vector3.new(16, 1, 1.4), CFrame.new(sx * 7, 16.3, 31.8) * CFrame.Angles(0, 0, -sx * math.rad(30)),
			Color3.fromRGB(80, 70, 70), Mat.Slate, true)
		P("Gable", Block, Vector3.new(12, 6, 0.7), CFrame.new(sx * 3.2, 14.4, 31.9) * CFrame.Angles(0, 0, -sx * math.rad(30)), BARN_RED,
			Mat.WoodPlanks, true)
	end
	P("LoftWindow", Block, Vector3.new(3, 3, 0.3), CFrame.new(0, 15.2, 31.3), WHITE)
	P("LoftHay", Block, Vector3.new(2.4, 2.4, 0.3), CFrame.new(0, 15.2, 31.2), HAY, Mat.Fabric)
end

-- Ранчо: большой белый дом с верандой на столбах и золотым флюгером.
MAIN[5] = function(P)
	P("RanchWall", Block, Vector3.new(28, 12, 0.8), CFrame.new(0, 6, 31.8), WHITE, Mat.WoodPlanks, true)
	P("RanchTrim", Block, Vector3.new(28.6, 0.8, 1), CFrame.new(0, 12.2, 31.6), GOLD, Mat.Metal)
	P("RanchDoor", Block, Vector3.new(6, 8, 0.3), CFrame.new(0, 4, 31.3), DARK_WOOD, Mat.Wood)
	for _, x in ipairs({ -1.4, 1.4 }) do
		P("Handle", Block, Vector3.new(0.3, 1.2, 0.3), CFrame.new(x, 4, 31.1), GOLD, Mat.Metal)
	end
	for _, x in ipairs({ -9, 9 }) do
		P("RanchWindow", Block, Vector3.new(4.4, 3.6, 0.3), CFrame.new(x, 6.5, 31.3), GOLD, Mat.Metal)
		P("RanchGlass", Block, Vector3.new(3.8, 3, 0.3), CFrame.new(x, 6.5, 31.2), Color3.fromRGB(150, 200, 235), Mat.Glass)
	end
	for _, x in ipairs({ -13, -4.5, 4.5, 13 }) do
		P("VerandaPost", Cyl, Vector3.new(9.5, 1, 1), CFrame.new(x, 4.75, 20.5) * UPRIGHT, WHITE, Mat.Marble, true)
	end
	P("VerandaRoof", Block, Vector3.new(30, 0.7, 13), CFrame.new(0, 10, 26) * CFrame.Angles(math.rad(-8), 0, 0),
		Color3.fromRGB(70, 90, 120), Mat.Slate, true)
	P("VanePole", Cyl, Vector3.new(4, 0.3, 0.3), CFrame.new(0, 14.2, 31.8) * UPRIGHT, GOLD, Mat.Metal)
	P("VaneArrow", Block, Vector3.new(3, 0.3, 0.3), CFrame.new(0, 16, 31.8), GOLD, Mat.Metal)
	local star = P("VaneStar", Ball, Vector3.new(0.8, 0.8, 0.8), CFrame.new(0, 16.6, 31.8), GOLD, Mat.Neon)
	light(star, GOLD, 12)
end

---------------------------------------------------------------- Детали улучшений

local DECOR = {}
local windmills = {} -- крылья мельниц, их крутит цикл внизу

-- Новый ровный забор (старый прячется). Белый, если куплен "Белый забор".
local function buildFence(P, white)
	local half = CONFIG.FenceHalf
	local seg = half * 2 / CONFIG.FenceSegments
	local color = white and WHITE or WOOD
	for side = 0, 3 do
		local frame = CFrame.Angles(0, math.rad(90 * side), 0)
		local postX = {}
		for i = 0, CONFIG.FenceSegments - 1 do
			local x = -half + i * seg
			if not (side == 0 and math.abs(x) < 1) then
				postX[i] = x
				P("FencePost", Block, Vector3.new(1, 5, 1), frame * CFrame.new(x, 2.5, -half), color, Mat.Wood, true)
				P("PostCap", Block, Vector3.new(1.2, 0.3, 1.2), frame * CFrame.new(x, 5.1, -half), color, Mat.Wood)
			end
		end
		for i = 0, CONFIG.FenceSegments - 1 do
			-- Жердь только между двумя стоящими столбами (последняя идёт до угла).
			-- Там, где столба нет (вход), жерди нет, иначе вход закрыт.
			local xa = postX[i]
			local xb
			if i + 1 < CONFIG.FenceSegments then
				xb = postX[i + 1]
			else
				xb = half
			end
			if xa and xb then
				for _, y in ipairs({ 1.8, 3.8 }) do
					P("FenceRail", Block, Vector3.new(xb - xa, 0.8, 0.35), frame * CFrame.new((xa + xb) / 2, y, -half + 0.6), color, Mat.Wood, true)
				end
			end
		end
	end
end

DECOR.Fence = function(P, has)
	buildFence(P, has("WhiteFence"))
end

DECOR.Hay = function(P)
	for i, pos in ipairs({ Vector3.new(24, 1.1, 25), Vector3.new(19.5, 1.1, 27), Vector3.new(24, 3.2, 26) }) do
		P("HayBale" .. i, Block, Vector3.new(4, 2.2, 2.8), CFrame.new(pos) * CFrame.Angles(0, i * 0.4, 0), HAY, Mat.Fabric, true)
	end
	P("Straw", Block, Vector3.new(9, 0.15, 6), CFrame.new(22, 0.08, 25), Color3.fromRGB(215, 185, 110), Mat.Fabric)
end

DECOR.Trough = function(P)
	P("Trough", Block, Vector3.new(7, 1.6, 2.6), CFrame.new(-25, 0.8, 18), DARK_WOOD, Mat.Wood, true)
	P("Water", Block, Vector3.new(6.4, 0.2, 2), CFrame.new(-25, 1.55, 18), WATER, Mat.Glass)
end

DECOR.Lamps = function(P)
	for i, pos in ipairs({ Vector3.new(-29, 0, -29), Vector3.new(29, 0, -29), Vector3.new(-29, 0, 29), Vector3.new(29, 0, 29) }) do
		P("LampPost" .. i, Cyl, Vector3.new(7, 0.5, 0.5), CFrame.new(pos + Vector3.new(0, 3.5, 0)) * UPRIGHT, DARK_WOOD, Mat.Wood, true)
		local lamp = P("Lamp" .. i, Ball, Vector3.new(1.2, 1.2, 1.2), CFrame.new(pos + Vector3.new(0, 7.3, 0)), Color3.fromRGB(255, 220, 140), Mat.Neon)
		light(lamp, Color3.fromRGB(255, 210, 140), 16, 1.2)
	end
end

DECOR.Bed = function(P)
	P("GardenBed", Block, Vector3.new(3, 0.6, 16), CFrame.new(-28, 0.3, 0), Color3.fromRGB(100, 70, 45), Mat.Ground)
	for z = -7, 7, 2 do
		P("Sprout", Ball, Vector3.new(0.8, 0.6, 0.8), CFrame.new(-28.5, 0.9, z), LEAF, Mat.Grass)
		P("Sprout", Ball, Vector3.new(0.6, 0.5, 0.6), CFrame.new(-27.4, 0.85, z + 1), LEAF, Mat.Grass)
	end
end

DECOR.Barrow = function(P)
	P("BarrowTub", Block, Vector3.new(3, 1.3, 2), CFrame.new(20, 1.3, -12) * CFrame.Angles(0, 0, math.rad(-8)), Color3.fromRGB(80, 110, 150), Mat.Metal, true)
	P("BarrowHay", Ball, Vector3.new(2.6, 1.2, 1.8), CFrame.new(20, 2.1, -12), HAY, Mat.Fabric)
	P("BarrowWheel", Cyl, Vector3.new(0.4, 1.3, 1.3), CFrame.new(21.8, 0.65, -12), Color3.fromRGB(40, 40, 40))
	for _, dz in ipairs({ -0.8, 0.8 }) do
		P("BarrowHandle", Block, Vector3.new(3, 0.2, 0.2), CFrame.new(17.6, 1.1, -12 + dz) * CFrame.Angles(0, 0, math.rad(15)), DARK_WOOD, Mat.Wood)
	end
end

DECOR.Bell = function(P)
	P("BellPost", Block, Vector3.new(0.8, 7, 0.8), CFrame.new(12, 3.5, -29.5), DARK_WOOD, Mat.Wood, true)
	P("BellArm", Block, Vector3.new(2.6, 0.5, 0.5), CFrame.new(11, 6.8, -29.5), DARK_WOOD, Mat.Wood)
	P("Bell", Ball, Vector3.new(1.3, 1.5, 1.3), CFrame.new(10.2, 5.9, -29.5), Color3.fromRGB(200, 130, 60), Mat.Metal)
end

DECOR.Bench = function(P)
	P("BenchSeat", Block, Vector3.new(5, 0.4, 1.5), CFrame.new(-18, 1.4, -20), WOOD, Mat.Wood, true)
	P("BenchBack", Block, Vector3.new(5, 1.4, 0.3), CFrame.new(-18, 2.4, -19.3), WOOD, Mat.Wood)
	for _, dx in ipairs({ -2.1, 2.1 }) do
		P("BenchLeg", Block, Vector3.new(0.4, 1.2, 1.3), CFrame.new(-18 + dx, 0.6, -20), DARK_WOOD, Mat.Wood)
	end
end

DECOR.Porch = function(P, _, stage)
	if stage ~= 3 then return end
	P("PorchDeck", Block, Vector3.new(21, 0.5, 11), CFrame.new(0, 0.25, 26), Color3.fromRGB(160, 120, 80), Mat.WoodPlanks, true)
	for _, x in ipairs({ -6.5, 6.5 }) do
		P("PorchRail", Block, Vector3.new(7, 0.4, 0.3), CFrame.new(x, 2.4, 20.6), WHITE, Mat.Wood, true)
		for dx = -3, 3, 1.5 do
			P("Baluster", Block, Vector3.new(0.25, 2, 0.25), CFrame.new(x + dx, 1.4, 20.6), WHITE)
		end
	end
end

DECOR.Flowers = function(P)
	for _, x in ipairs({ -16, 16 }) do
		P("FlowerBed", Block, Vector3.new(6, 0.8, 3), CFrame.new(x, 0.4, 15), Color3.fromRGB(110, 75, 50), Mat.Ground)
		P("BedBorder", Block, Vector3.new(6.4, 0.5, 3.4), CFrame.new(x, 0.25, 15), STONE, Mat.Slate)
		flowers(P, x, 15, 8, 2.4)
	end
end

DECOR.Mailbox = function(P)
	P("MailPost", Block, Vector3.new(0.5, 3.5, 0.5), CFrame.new(-12, 1.75, -29.5), DARK_WOOD, Mat.Wood, true)
	P("Mailbox", Block, Vector3.new(1.4, 1.2, 2), CFrame.new(-12, 3.9, -29.5), Color3.fromRGB(60, 100, 190), Mat.Metal)
	P("MailFlag", Block, Vector3.new(0.15, 1, 0.4), CFrame.new(-11.2, 4.4, -29), Color3.fromRGB(220, 50, 50))
end

DECOR.GardenLights = function(P)
	-- Начинаются дальше точки возрождения (она у входа, z около -25), чтобы не сливаться с ней.
	for _, x in ipairs({ -4.5, 4.5 }) do
		for z = -10, 14, 8 do
			P("GardenLightPost", Block, Vector3.new(0.3, 2.2, 0.3), CFrame.new(x, 1.1, z), DARK_WOOD)
			local bulb = P("GardenBulb", Ball, Vector3.new(0.7, 0.7, 0.7), CFrame.new(x, 2.4, z), Color3.fromRGB(255, 230, 160), Mat.Neon)
			light(bulb, Color3.fromRGB(255, 220, 150), 8, 0.8)
		end
	end
end

DECOR.DnaTank = function(P)
	local tx, tz = 26, 0
	P("TankBase", Cyl, Vector3.new(1, 5, 5), CFrame.new(tx, 0.5, tz) * UPRIGHT, Color3.fromRGB(70, 74, 82), Mat.Metal, true)
	local glass = P("TankGlass", Cyl, Vector3.new(8, 4, 4), CFrame.new(tx, 5, tz) * UPRIGHT, GLASS, Mat.Glass, true)
	glass.Transparency = 0.5
	local liquid = P("TankLiquid", Cyl, Vector3.new(6, 3.4, 3.4), CFrame.new(tx, 4, tz) * UPRIGHT, DNA_GREEN, Mat.Neon)
	P("TankLid", Cyl, Vector3.new(0.8, 4.6, 4.6), CFrame.new(tx, 9.3, tz) * UPRIGHT, Color3.fromRGB(70, 74, 82), Mat.Metal)
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Color = ColorSequence.new(Color3.fromRGB(200, 255, 210))
	bubbles.Size = NumberSequence.new(0.3)
	bubbles.Rate = 6
	bubbles.Lifetime = NumberRange.new(1.5)
	bubbles.Speed = NumberRange.new(2)
	bubbles.EmissionDirection = Enum.NormalId.Right
	bubbles.Parent = liquid
	light(liquid, DNA_GREEN, 14)
end

DECOR.Paths = function(P)
	for i = 0, 7 do
		P("PathStone", Block, Vector3.new(4.5, 0.2, 4), CFrame.new((i % 2) * 0.6 - 0.3, 0.1, -22 + i * 5.3), STONE, Mat.Slate)
	end
end

DECOR.Windmill = function(P, _, _, origin)
	local wx, wz = -24, 27
	P("MillTower", Block, Vector3.new(4.4, 12, 4.4), CFrame.new(wx, 6, wz), Color3.fromRGB(220, 210, 190), Mat.WoodPlanks, true)
	P("MillCap", Block, Vector3.new(5.2, 1.6, 5.2), CFrame.new(wx, 12.8, wz), RED_ROOF, Mat.WoodPlanks, true)
	local hubCF = CFrame.new(wx, 10.5, wz - 2.6)
	P("MillHub", Cyl, Vector3.new(0.8, 1.2, 1.2), hubCF * CFrame.Angles(0, math.pi / 2, 0), DARK_WOOD, Mat.Wood)
	local blades = {}
	for i = 0, 3 do
		local b = P("MillBlade", Block, Vector3.new(1.3, 6.5, 0.2), hubCF, WHITE, Mat.Fabric)
		table.insert(blades, { part = b, angle = i * math.pi / 2 })
	end
	table.insert(windmills, { hub = origin * hubCF, blades = blades, t = 0 })
end

DECOR.Pond = function(P)
	P("PondEdge", Cyl, Vector3.new(0.3, 11, 11), CFrame.new(16, 0.12, 10) * UPRIGHT, STONE, Mat.Slate)
	P("PondWater", Cyl, Vector3.new(0.3, 10, 10), CFrame.new(16, 0.18, 10) * UPRIGHT, WATER, Mat.Glass)
	for i, pos in ipairs({ Vector3.new(14, 0.36, 8), Vector3.new(18, 0.36, 12), Vector3.new(17, 0.36, 7.5) }) do
		P("LilyPad" .. i, Cyl, Vector3.new(0.1, 1.6, 1.6), CFrame.new(pos) * UPRIGHT, LEAF, Mat.Grass)
	end
	P("Lily", Ball, Vector3.new(0.6, 0.4, 0.6), CFrame.new(18, 0.55, 12), Color3.fromRGB(255, 170, 210))
end

DECOR.Silo = function(P)
	P("Silo", Cyl, Vector3.new(15, 7, 7), CFrame.new(22, 7.5, -22) * UPRIGHT, Color3.fromRGB(190, 195, 200), Mat.Metal, true)
	P("SiloDome", Ball, Vector3.new(7, 5, 7), CFrame.new(22, 15, -22), Color3.fromRGB(150, 60, 50), Mat.Metal, true)
	for y = 3, 13, 5 do
		P("SiloBand", Cyl, Vector3.new(0.4, 7.2, 7.2), CFrame.new(22, y, -22) * UPRIGHT, Color3.fromRGB(120, 125, 130), Mat.Metal)
	end
end

DECOR.Arch = function(P)
	for _, sx in ipairs({ -1, 1 }) do
		P("ArchPillar", Block, Vector3.new(1.4, 12, 1.4), CFrame.new(sx * 7, 6, -31), GOLD, Mat.Metal, true)
	end
	P("ArchTop", Block, Vector3.new(16, 1.6, 1.6), CFrame.new(0, 12.4, -31), GOLD, Mat.Metal, true)
	local gem = P("ArchGem", Ball, Vector3.new(2.2, 2.2, 2.2), CFrame.new(0, 14, -31), DNA_PINK, Mat.Neon)
	light(gem, DNA_PINK, 14)
end

DECOR.Fountain = function(P)
	local fx, fz = -12, 2
	P("FountainBasin", Cyl, Vector3.new(1.2, 7, 7), CFrame.new(fx, 0.6, fz) * UPRIGHT, STONE, Mat.Marble, true)
	P("FountainWater", Cyl, Vector3.new(0.2, 6.2, 6.2), CFrame.new(fx, 1.15, fz) * UPRIGHT, WATER, Mat.Glass)
	P("FountainColumn", Cyl, Vector3.new(3, 1, 1), CFrame.new(fx, 2.2, fz) * UPRIGHT, STONE, Mat.Marble)
	local bowl = P("FountainBowl", Cyl, Vector3.new(0.5, 2.6, 2.6), CFrame.new(fx, 3.8, fz) * UPRIGHT, STONE, Mat.Marble)
	local spray = Instance.new("ParticleEmitter")
	spray.Color = ColorSequence.new(Color3.fromRGB(190, 225, 255))
	spray.Size = NumberSequence.new(0.35, 0.1)
	spray.Transparency = NumberSequence.new(0.2, 1)
	spray.Rate = 30
	spray.Lifetime = NumberRange.new(0.8)
	spray.Speed = NumberRange.new(5)
	spray.SpreadAngle = Vector2.new(20, 20)
	spray.Acceleration = Vector3.new(0, -18, 0)
	spray.EmissionDirection = Enum.NormalId.Right
	spray.Parent = bowl
end

DECOR.Flags = function(P)
	local colors = { GOLD, DNA_GREEN, DNA_PINK, Color3.fromRGB(80, 140, 230) }
	for i, x in ipairs({ -24, -16, 16, 24 }) do
		P("FlagPole", Cyl, Vector3.new(11, 0.3, 0.3), CFrame.new(x, 5.5, 31.5) * UPRIGHT, WHITE, Mat.Metal, true)
		P("Flag", Block, Vector3.new(3, 1.8, 0.1), CFrame.new(x + 1.6, 9.9, 31.5), colors[i], Mat.Fabric)
	end
end

DECOR.Garland = function(P)
	local colors = { GOLD, DNA_GREEN, DNA_PINK, Color3.fromRGB(120, 180, 255) }
	for i = 0, 28 do
		local x = -28 + i * 2
		local sag = math.cos((x / 28) * math.pi / 2) * 1.5
		local bulb = P("GarlandBulb", Ball, Vector3.new(0.6, 0.6, 0.6), CFrame.new(x, 6.8 - sag, -30.5), colors[i % #colors + 1], Mat.Neon)
		if i % 4 == 0 then
			light(bulb, bulb.Color, 6, 0.6)
		end
	end
end

DECOR.Helix = function(P)
	local hx, hz = 12, -4
	P("HelixBase", Cyl, Vector3.new(1, 5, 5), CFrame.new(hx, 0.5, hz) * UPRIGHT, GOLD, Mat.Metal, true)
	for i = 0, 15 do
		local t = i / 15
		local a = t * math.pi * 4
		local y = 1.5 + t * 10
		P("HelixA", Ball, Vector3.new(0.9, 0.9, 0.9), CFrame.new(hx + math.cos(a) * 1.6, y, hz + math.sin(a) * 1.6), DNA_GREEN, Mat.Neon)
		P("HelixB", Ball, Vector3.new(0.9, 0.9, 0.9), CFrame.new(hx - math.cos(a) * 1.6, y, hz - math.sin(a) * 1.6), GOLD, Mat.Neon)
		if i % 2 == 0 then
			P("HelixRung", Cyl, Vector3.new(3.2, 0.25, 0.25), CFrame.new(hx, y, hz) * CFrame.Angles(0, -a, 0), WHITE)
		end
	end
	local top = P("HelixStar", Ball, Vector3.new(1.4, 1.4, 1.4), CFrame.new(hx, 12.5, hz), GOLD, Mat.Neon)
	light(top, GOLD, 18)
end

-- Крутим крылья мельниц.
RunService.Heartbeat:Connect(function(dt)
	for i = #windmills, 1, -1 do
		local w = windmills[i]
		if not w.blades[1].part.Parent then
			table.remove(windmills, i)
		else
			w.t += dt * CONFIG.WindmillSpeed
			for _, b in ipairs(w.blades) do
				b.part.CFrame = w.hub * CFrame.Angles(0, 0, w.t + b.angle) * CFrame.new(0, 3.4, 0)
			end
		end
	end
end)

---------------------------------------------------------------- Применение к базе

local decorByPlayer = {}
local baseByPlayer = {}

local function getBasePart(player)
	local baseName = player:GetAttribute("BaseName")
	return baseName and mapFolder:FindFirstChild(baseName)
end

-- Прячет мусор и старый забор разваленного загона (или возвращает их, если hideJunk/hideFence = false).
local function applyPen(basePart, hideJunk, hideFence)
	local pen = basePart and basePart:FindFirstChild("Pen")
	if not pen then return end
	for _, part in ipairs(pen:GetDescendants()) do
		if part:IsA("BasePart") then
			local tag = part:GetAttribute("PenTag")
			local hidden = (tag == "Junk" and hideJunk) or (tag == "Fence" and hideFence)
			part.Transparency = hidden and 1 or 0
			part.CanCollide = (not hidden) and part:GetAttribute("Collide") == true
		end
	end
end

-- Табличка над базой: имя игрока и стадия дома.
local function updateSign(player, level)
	local basePart = getBasePart(player)
	local label = basePart and basePart:FindFirstChild("SignAnchor")
	label = label and label:FindFirstChildWhichIsA("BillboardGui")
	label = label and label:FindFirstChild("NameLabel")
	if label then
		label.Text = player.DisplayName .. " · " .. BaseLevels.Get(level).Name
	end
end

local function rebuildDecor(player)
	if decorByPlayer[player] then
		decorByPlayer[player]:Destroy()
		decorByPlayer[player] = nil
	end
	local basePart = getBasePart(player)
	if not basePart then return end
	local level = _G.Money.GetBaseLevel(player)
	local owned = _G.Money.GetBaseUpgrades(player)
	local function has(id)
		return BaseLevels.Has(level, owned, id)
	end

	baseByPlayer[player] = basePart
	applyPen(basePart, has("Clean"), has("Fence"))

	local model = Instance.new("Model")
	model.Name = "Decor_" .. player.UserId
	local P, origin = makeBuilder(basePart, model)
	if MAIN[level] then
		MAIN[level](P, has)
	end
	for stage = 1, level do
		for _, up in ipairs(BaseLevels.Levels[stage].Upgrades) do
			if DECOR[up.Id] and has(up.Id) then
				DECOR[up.Id](P, has, level, origin)
			end
		end
	end
	model.Parent = decorFolder
	decorByPlayer[player] = model
end

local function applyLevel(player)
	local level = _G.Money.GetBaseLevel(player)
	local bonus = BaseLevels.Bonuses(level, _G.Money.GetBaseUpgrades(player))
	player:SetAttribute("BaseLevel", level)
	player:SetAttribute("BaseSlots", bonus.Slots)
	player:SetAttribute("BaseIncomeBonus", bonus.Income)
	updateSign(player, level)
	rebuildDecor(player)
end

local function sendInfo(player)
	local list = {}
	for id in pairs(_G.Money.GetBaseUpgrades(player)) do
		table.insert(list, id)
	end
	remote:FireClient(player, "Info", _G.Money.GetBaseLevel(player), list)
end

local function watchPlayer(player)
	local function ready()
		-- База выдаётся BaseManager при заходе; ждём её имя, если ещё не выдана.
		local waited = 0
		while not player:GetAttribute("BaseName") and waited < 10 and player.Parent do
			waited += task.wait(0.2)
		end
		if player.Parent then
			applyLevel(player)
		end
	end
	if player:GetAttribute("DataLoaded") then
		task.spawn(ready)
	else
		local conn
		conn = player:GetAttributeChangedSignal("DataLoaded"):Connect(function()
			if player:GetAttribute("DataLoaded") then
				conn:Disconnect()
				ready()
			end
		end)
	end
end

Players.PlayerAdded:Connect(watchPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	watchPlayer(p)
end

local lastRequest = {}
Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
	if decorByPlayer[player] then
		decorByPlayer[player]:Destroy()
		decorByPlayer[player] = nil
	end
	-- Загон снова разваленный для следующего хозяина базы.
	applyPen(baseByPlayer[player], false, false)
	baseByPlayer[player] = nil
end)

remote.OnServerEvent:Connect(function(player, action, id)
	if not _G.Money or not player:GetAttribute("DataLoaded") then return end
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < CONFIG.RequestCooldown then
		remote:FireClient(player, "Result", false, "Секунду...")
		return
	end
	lastRequest[player] = now

	local level = _G.Money.GetBaseLevel(player)
	local owned = _G.Money.GetBaseUpgrades(player)

	if action == "RequestInfo" then
		sendInfo(player)
	elseif action == "Buy" then
		if type(id) ~= "string" then return end
		local stage, up = BaseLevels.FindUpgrade(id)
		if not stage or stage ~= level then
			remote:FireClient(player, "Result", false, "Это улучшение не для этой стадии")
			return
		end
		if owned[id] then
			remote:FireClient(player, "Result", false, "Уже куплено")
			return
		end
		if not _G.Money.Spend(player, up.Price) then
			remote:FireClient(player, "Result", false, "Нужно $" .. up.Price)
			return
		end
		_G.Money.AddBaseUpgrade(player, id)
		applyLevel(player)
		remote:FireClient(player, "Result", true, up.Name .. ": готово! " .. BaseLevels.BonusText(up.Bonus))
		sendInfo(player)
	elseif action == "Upgrade" then
		if level >= BaseLevels.Max then
			remote:FireClient(player, "Result", false, "Дом уже на последней стадии")
			return
		end
		if BaseLevels.OwnedCount(level, owned) < #BaseLevels.Get(level).Upgrades then
			remote:FireClient(player, "Result", false, "Сначала купи все улучшения этой стадии")
			return
		end
		local nextInfo = BaseLevels.Get(level + 1)
		if not _G.Money.Spend(player, nextInfo.Price) then
			remote:FireClient(player, "Result", false, "Нужно $" .. nextInfo.Price)
			return
		end
		_G.Money.SetBaseLevel(player, level + 1)
		applyLevel(player)
		remote:FireClient(player, "Result", true, "Новая стадия: " .. nextInfo.Name .. "!")
		sendInfo(player)
	end
end)
