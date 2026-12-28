--!strict
-- Карта "Пляж" в blocky стиле, примерно 150x150.
-- Песок, пальмы, гамаки, лежаки с зонтами, спасательная вышка, скалы, волейбольная сетка.
-- Вода по краям это граница карты (за ней невидимая стена). Симметрична относительно центра.

local CollectionService = game:GetService("CollectionService")

local Beach = {}

local SIZE = 150
local HALF = SIZE / 2

local C = {
	sand = Color3.fromRGB(240, 220, 160),
	wetSand = Color3.fromRGB(214, 190, 130),
	water = Color3.fromRGB(60, 150, 220),
	palmTrunk = Color3.fromRGB(150, 110, 70),
	palmLeaves = Color3.fromRGB(70, 170, 70),
	wood = Color3.fromRGB(190, 140, 80),
	white = Color3.fromRGB(245, 245, 245),
	red = Color3.fromRGB(226, 72, 60),
	blue = Color3.fromRGB(64, 128, 226),
	yellow = Color3.fromRGB(246, 206, 62),
	rock = Color3.fromRGB(130, 130, 135),
	cloth = Color3.fromRGB(240, 120, 90),
}

local model: Model

local function block(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function noBounce(p: BasePart)
	CollectionService:AddTag(p, "NoBounce")
end

local function symmetric(build: (CFrame) -> ())
	build(CFrame.identity)
	build(CFrame.Angles(0, math.pi, 0))
end

-- Пальма: наклонный ствол из сегментов и шапка листьев (листья клинок пролетает).
local function palm(base: CFrame, lean: number)
	local cf = base
	for i = 1, 5 do
		local segment = block("PalmTrunk", Vector3.new(1.4, 2.4, 1.4), cf * CFrame.new(0, 1.2, 0), C.palmTrunk, Enum.Material.Wood)
		cf = segment.CFrame * CFrame.new(0, 1.2, 0) * CFrame.Angles(0, 0, math.rad(lean))
		if i == 5 then
			for k = 0, 3 do
				local leaf = block(
					"PalmLeaf",
					Vector3.new(7, 0.4, 2),
					cf * CFrame.Angles(0, k * math.pi / 2, 0) * CFrame.new(3, 0, 0) * CFrame.Angles(0, 0, math.rad(-20)),
					C.palmLeaves,
					Enum.Material.Grass
				)
				leaf.CanCollide = false
				noBounce(leaf)
			end
		end
	end
end

-- Гамак между двумя столбами: ткань без коллизии, клинок проходит.
local function hammock(base: CFrame)
	for _, x in { -4, 4 } do
		block("HammockPost", Vector3.new(0.8, 6, 0.8), base * CFrame.new(x, 3, 0), C.wood, Enum.Material.Wood)
	end
	local cloth = block("Hammock", Vector3.new(7, 0.3, 2.2), base * CFrame.new(0, 2.6, 0), C.cloth, Enum.Material.Fabric)
	cloth.CanCollide = false
	noBounce(cloth)
end

-- Лежак и пляжный зонт.
local function lounger(base: CFrame, color: Color3)
	block("Lounger", Vector3.new(2.4, 0.5, 6), base * CFrame.new(0, 1, 0), C.white)
	block("LoungerBack", Vector3.new(2.4, 0.5, 2.5), base * CFrame.new(0, 1.8, 2.6) * CFrame.Angles(math.rad(-40), 0, 0), C.white)
	local pole = block("UmbrellaPole", Vector3.new(0.3, 6, 0.3), base * CFrame.new(2.2, 3, 0), C.white)
	noBounce(pole)
	local top = block("UmbrellaTop", Vector3.new(6, 0.5, 6), base * CFrame.new(2.2, 6, 0), color, Enum.Material.Fabric)
	noBounce(top)
end

-- Спасательная вышка: площадка на высоте с лестницей.
local function tower(base: CFrame)
	for _, x in { -2.5, 2.5 } do
		for _, z in { -2.5, 2.5 } do
			block("TowerLeg", Vector3.new(0.8, 7, 0.8), base * CFrame.new(x, 3.5, z), C.white)
		end
	end
	block("TowerDeck", Vector3.new(7, 0.8, 7), base * CFrame.new(0, 7.4, 0), C.wood, Enum.Material.WoodPlanks)
	block("TowerRailBack", Vector3.new(7, 2, 0.4), base * CFrame.new(0, 8.8, 3.3), C.red)
	block("TowerRoof", Vector3.new(8, 0.6, 8), base * CFrame.new(0, 12, 0), C.red)
	for _, x in { -3.3, 3.3 } do
		block("TowerRoofPost", Vector3.new(0.4, 4, 0.4), base * CFrame.new(x, 9.8, 3.3), C.white)
	end
	for i = 0, 6 do
		block("TowerStep", Vector3.new(3, 0.6, 1.4), base * CFrame.new(0, 0.5 + i, -4.2 - (6 - i) * 1.3), C.wood, Enum.Material.WoodPlanks)
	end
end

local function rocks(base: CFrame)
	block("Rock", Vector3.new(6, 4, 5), base * CFrame.new(0, 2, 0) * CFrame.Angles(0, math.rad(20), 0), C.rock, Enum.Material.Slate)
	block("Rock", Vector3.new(4, 3, 4), base * CFrame.new(4, 1.5, 2) * CFrame.Angles(0, math.rad(-15), 0), C.rock, Enum.Material.Slate)
	block("Rock", Vector3.new(3, 5, 3), base * CFrame.new(-3, 2.5, -2), C.rock, Enum.Material.Slate)
end

local function hut(base: CFrame)
	block("HutFloor", Vector3.new(10, 1, 8), base * CFrame.new(0, 0.5, 0), C.wood, Enum.Material.WoodPlanks)
	block("HutWallBack", Vector3.new(10, 6, 0.6), base * CFrame.new(0, 4, 3.7), C.wood, Enum.Material.WoodPlanks)
	block("HutWallL", Vector3.new(0.6, 6, 8), base * CFrame.new(-4.7, 4, 0), C.wood, Enum.Material.WoodPlanks)
	block("HutCounter", Vector3.new(6, 3, 1), base * CFrame.new(1.5, 2.5, -3.5), C.yellow)
	block("HutRoof", Vector3.new(12, 0.8, 10), base * CFrame.new(0, 7.4, 0), C.palmLeaves, Enum.Material.Grass)
	for _, x in { -4.7, 4.7 } do
		block("HutPost", Vector3.new(0.6, 6, 0.6), base * CFrame.new(x, 4, -3.7), C.wood, Enum.Material.Wood)
	end
end

export type MapInfo = {
	model: Model,
	spawns: { [string]: { CFrame } }, -- по id команды (Red / Blue)
	ffa: { CFrame }, -- точки для "Король горы"
}

function Beach.build(): MapInfo
	model = Instance.new("Model")
	model.Name = "Map_Beach"

	block("Sand", Vector3.new(SIZE, 2, SIZE), CFrame.new(0, -1, 0), C.sand, Enum.Material.Sand)
	-- открытое море до горизонта (под песком его не видно)
	local sea = block("Sea", Vector3.new(SIZE + 600, 1, SIZE + 600), CFrame.new(0, -1.2, 0), C.water, Enum.Material.Glass)
	sea.Transparency = 0.2
	sea.CanCollide = false
	sea.CastShadow = false
	-- вода по краям и невидимая стена
	for _, side in { { 0, HALF + 10, SIZE + 40, 20 }, { 0, -HALF - 10, SIZE + 40, 20 }, { HALF + 10, 0, 20, SIZE }, { -HALF - 10, 0, 20, SIZE } } do
		local water = block("Water", Vector3.new(side[3], 1, side[4]), CFrame.new(side[1], -0.6, side[2]), C.water, Enum.Material.Glass)
		water.Transparency = 0.25
		water.CanCollide = false
		-- полосы вдоль осей разной толщины: в углах, где они пересекаются, нет мерцания
		local alongX = side[3] > side[4]
		local thickness = if alongX then 0.1 else 0.14
		block(
			"WetSand",
			Vector3.new(if alongX then SIZE else 3, thickness, if alongX then 3 else SIZE),
			CFrame.new(side[1] * (HALF - 1.5) / (HALF + 10), thickness / 2, side[2] * (HALF - 1.5) / (HALF + 10)),
			C.wetSand,
			Enum.Material.Sand
		)
		local wall = block("Boundary", Vector3.new(if side[3] > side[4] then SIZE else 1, 40, if side[3] > side[4] then 1 else SIZE), CFrame.new(side[1] * HALF / (HALF + 10), 20, side[2] * HALF / (HALF + 10)), C.white)
		wall.Transparency = 1
	end

	-- центр: волейбольная площадка с сеткой (сетку клинок пролетает)
	for _, x in { -6, 6 } do
		block("NetPost", Vector3.new(0.6, 7, 0.6), CFrame.new(0, 3.5, x), C.white)
	end
	local net = block("VolleyNet", Vector3.new(0.2, 2.5, 12), CFrame.new(0, 5.5, 0), C.white, Enum.Material.Fabric)
	net.Transparency = 0.4
	net.CanCollide = false
	noBounce(net)
	block("Ball", Vector3.new(1.5, 1.5, 1.5), CFrame.new(3, 0.75, -4), C.yellow).Shape = Enum.PartType.Ball

	symmetric(function(r)
		tower(r * CFrame.new(-30, 0, -32))
		hut(r * CFrame.new(30, 0, -48))
		rocks(r * CFrame.new(-45, 0, 20))
		rocks(r * CFrame.new(-18, 0, 30))
		hammock(r * CFrame.new(-50, 0, -20) * CFrame.Angles(0, math.rad(90), 0))
		palm(r * CFrame.new(-50, 0, -25), 6)
		palm(r * CFrame.new(-50, 0, -15), -6)
		palm(r * CFrame.new(-25, 0, 55), 8)
		palm(r * CFrame.new(10, 0, -60), -7)
		palm(r * CFrame.new(-62, 0, 50), 5)
		lounger(r * CFrame.new(-10, 0, -25), C.red)
		lounger(r * CFrame.new(-4, 0, -25), C.blue)
		lounger(r * CFrame.new(2, 0, -25), C.yellow)
		block("SandCastle", Vector3.new(3, 2.5, 3), r * CFrame.new(18, 1.25, 12), C.sand, Enum.Material.Sand)
		block("SandWall", Vector3.new(10, 3, 2), r * CFrame.new(-35, 1.5, 0), C.wetSand, Enum.Material.Sand)
	end)

	local spawns: { [string]: { CFrame } } = { Red = {}, Blue = {} }
	for _, z in { -24, -8, 8, 24 } do
		local west = CFrame.new(-66, 0, z) * CFrame.Angles(0, math.rad(-90), 0)
		local east = CFrame.new(66, 0, -z) * CFrame.Angles(0, math.rad(90), 0)
		block("SpawnPadRed", Vector3.new(5, 0.3, 5), west * CFrame.new(0, 0.15, 0), C.red)
		block("SpawnPadBlue", Vector3.new(5, 0.3, 5), east * CFrame.new(0, 0.15, 0), C.blue)
		table.insert(spawns.Red, west)
		table.insert(spawns.Blue, east)
	end
	-- точки для всех против всех: по кругу, лицом к центру
	local ffa = {}
	for i = 0, 11 do
		local angle = i / 12 * math.pi * 2
		local position = Vector3.new(math.cos(angle) * 66, 0, math.sin(angle) * 66)
		table.insert(ffa, CFrame.lookAt(position, Vector3.zero))
	end

	model.Parent = workspace
	return { model = model, spawns = spawns, ffa = ffa }
end

return Beach
