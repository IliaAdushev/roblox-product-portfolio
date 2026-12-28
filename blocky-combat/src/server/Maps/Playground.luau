--!strict
-- Карта "Детская площадка" в blocky стиле, примерно 150x150.
-- Симметрична относительно центра (поворот на 180°), чтобы у команд были равные условия.
-- Красные появляются с запада (x < 0), синие с востока (x > 0).

local CollectionService = game:GetService("CollectionService")

local Playground = {}

local SIZE = 150
local HALF = SIZE / 2

local C = {
	grass = Color3.fromRGB(106, 176, 76),
	path = Color3.fromRGB(214, 196, 150),
	sand = Color3.fromRGB(238, 214, 148),
	wood = Color3.fromRGB(176, 120, 64),
	darkWood = Color3.fromRGB(120, 80, 45),
	red = Color3.fromRGB(226, 72, 60),
	blue = Color3.fromRGB(64, 128, 226),
	yellow = Color3.fromRGB(246, 206, 62),
	green = Color3.fromRGB(80, 170, 90),
	orange = Color3.fromRGB(240, 140, 50),
	metal = Color3.fromRGB(180, 184, 190),
	hedge = Color3.fromRGB(70, 140, 70),
	leaves = Color3.fromRGB(90, 170, 80),
	white = Color3.fromRGB(240, 240, 240),
}

local model: Model

local function block(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent or model
	return p
end

local function wedge(name: string, size: Vector3, cf: CFrame, color: Color3): BasePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = model
	return p
end

local function cylinder(name: string, height: number, diameter: number, cf: CFrame, color: Color3): BasePart
	local p = block(name, Vector3.new(height, diameter, diameter), cf * CFrame.Angles(0, 0, math.rad(90)), color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function noBounce(p: BasePart)
	CollectionService:AddTag(p, "NoBounce")
end

-- Ставит объект дважды: как есть и повёрнутым на 180° вокруг центра карты.
local function symmetric(build: (CFrame) -> ())
	build(CFrame.identity)
	build(CFrame.Angles(0, math.pi, 0))
end

------------------------------------------------------------------------
-- Объекты площадки (cf: где стоит объект, ноги на y = 0)
------------------------------------------------------------------------

-- Песочница в центре: деревянный бортик, песок, куличики.
local function sandbox()
	block("Sand", Vector3.new(22, 0.4, 22), CFrame.new(0, 0.2, 0), C.sand, Enum.Material.Sand)
	for _, side in { { 0, 11.5, 24, 1 }, { 0, -11.5, 24, 1 }, { 11.5, 0, 1, 22 }, { -11.5, 0, 1, 22 } } do
		block("SandboxBorder", Vector3.new(side[3], 1.2, side[4]), CFrame.new(side[1], 0.6, side[2]), C.wood, Enum.Material.WoodPlanks)
	end
	block("SandCastle", Vector3.new(3, 2, 3), CFrame.new(-4, 1.2, 3), C.sand, Enum.Material.Sand)
	block("SandCastleTop", Vector3.new(1.5, 1.2, 1.5), CFrame.new(-4, 2.8, 3), C.sand, Enum.Material.Sand)
	block("Bucket", Vector3.new(1, 1.2, 1), CFrame.new(4, 1, -3), C.red)
	-- грибок-зонтик над песочницей: укрытие сверху
	cylinder("UmbrellaPole", 9, 0.8, CFrame.new(0, 4.9, 0), C.white)
	block("UmbrellaTop", Vector3.new(12, 1, 12), CFrame.new(0, 9.6, 0), C.red)
	block("UmbrellaTop2", Vector3.new(8, 1, 8), CFrame.new(0, 10.6, 0), C.yellow)
end

-- Горка: башенка с лестницей и скат.
local function slide(base: CFrame)
	local tower = base * CFrame.new(0, 0, 0)
	for _, x in { -2.5, 2.5 } do
		for _, z in { -2.5, 2.5 } do
			block("SlidePost", Vector3.new(1, 8, 1), tower * CFrame.new(x, 4, z), C.blue)
		end
	end
	block("SlideDeck", Vector3.new(6, 1, 6), tower * CFrame.new(0, 7.5, 0), C.yellow)
	block("SlideRoof", Vector3.new(7, 1, 7), tower * CFrame.new(0, 12.5, 0), C.red)
	for _, x in { -2.5, 2.5 } do
		for _, z in { -2.5, 2.5 } do
			block("SlideRoofPost", Vector3.new(0.6, 4, 0.6), tower * CFrame.new(x, 10, z), C.blue)
		end
	end
	-- ступеньки с задней стороны
	for i = 0, 6 do
		block("SlideStep", Vector3.new(4, 1, 1.5), tower * CFrame.new(0, 0.5 + i, 3.75 + (6 - i) * 1.5), C.orange)
	end
	-- скат вперёд
	local slope = wedge("SlideSlope", Vector3.new(4, 7.5, 12), tower * CFrame.new(0, 3.75, -9) * CFrame.Angles(0, math.pi, 0), C.yellow)
	slope.Material = Enum.Material.SmoothPlastic
	for _, x in { -2.2, 2.2 } do
		wedge("SlideRail", Vector3.new(0.4, 8.5, 12), tower * CFrame.new(x, 4.25, -9) * CFrame.Angles(0, math.pi, 0), C.red)
	end
end

-- Качели: П-образная рама и две сидушки на тонких верёвках (верёвки NoBounce).
local function swings(base: CFrame)
	for _, x in { -6, 6 } do
		block("SwingLegA", Vector3.new(0.8, 9, 0.8), base * CFrame.new(x, 4.3, 2) * CFrame.Angles(math.rad(-12), 0, 0), C.red)
		block("SwingLegB", Vector3.new(0.8, 9, 0.8), base * CFrame.new(x, 4.3, -2) * CFrame.Angles(math.rad(12), 0, 0), C.red)
	end
	block("SwingBar", Vector3.new(13, 0.8, 0.8), base * CFrame.new(0, 8.8, 0), C.metal, Enum.Material.Metal)
	for _, x in { -3, 3 } do
		for _, dx in { -0.9, 0.9 } do
			local rope = block("SwingRope", Vector3.new(0.15, 6, 0.15), base * CFrame.new(x + dx, 5.6, 0), C.metal, Enum.Material.Metal)
			rope.CanCollide = false
			noBounce(rope)
		end
		block("SwingSeat", Vector3.new(2.2, 0.3, 1), base * CFrame.new(x, 2.5, 0), C.yellow)
	end
end

-- Карусель: круглая платформа с поручнями.
local function carousel(base: CFrame)
	cylinder("CarouselBase", 1, 12, base * CFrame.new(0, 0.5, 0), C.orange)
	cylinder("CarouselHub", 4, 1.2, base * CFrame.new(0, 3, 0), C.metal)
	for i = 0, 3 do
		local angle = i * math.pi / 2
		local rail = block("CarouselRail", Vector3.new(0.4, 0.4, 9), base * CFrame.Angles(0, angle, 0) * CFrame.new(0, 3.6, 0), C.red, Enum.Material.Metal)
		noBounce(rail)
		block("CarouselPost", Vector3.new(0.4, 3, 0.4), base * CFrame.Angles(0, angle, 0) * CFrame.new(0, 2.5, 4.3), C.metal, Enum.Material.Metal)
	end
end

-- Лазалка: решётка из тонких перекладин (клинок их пролетает) и площадки на двух высотах.
local function climbingFrame(base: CFrame)
	local cell = 4
	local w, d, h = 3, 3, 3
	for ix = 0, w do
		for iz = 0, d do
			local x = (ix - w / 2) * cell
			local z = (iz - d / 2) * cell
			block("FramePole", Vector3.new(0.5, h * cell, 0.5), base * CFrame.new(x, h * cell / 2, z), C.green, Enum.Material.Metal)
		end
	end
	for iy = 1, h do
		for ix = 0, w do
			local bar = block("FrameBarZ", Vector3.new(0.3, 0.3, d * cell), base * CFrame.new((ix - w / 2) * cell, iy * cell, 0), C.yellow, Enum.Material.Metal)
			noBounce(bar)
		end
		for iz = 0, d do
			local bar = block("FrameBarX", Vector3.new(w * cell, 0.3, 0.3), base * CFrame.new(0, iy * cell, (iz - d / 2) * cell), C.yellow, Enum.Material.Metal)
			noBounce(bar)
		end
	end
	-- площадки, на которых можно стоять и драться
	block("FrameDeckLow", Vector3.new(cell * 2, 0.6, cell * 3), base * CFrame.new(-cell / 2, cell + 0.3, 0), C.wood, Enum.Material.WoodPlanks)
	block("FrameDeckHigh", Vector3.new(cell, 0.6, cell * 3), base * CFrame.new(cell, cell * 2 + 0.3, 0), C.wood, Enum.Material.WoodPlanks)
	-- ступеньки на нижнюю площадку
	for i = 0, 3 do
		block("FrameStep", Vector3.new(3, 1, 2), base * CFrame.new(-w * cell / 2 - 1.5 - (3 - i) * 0, 0.5 + i, -d * cell / 2 - 1 - (3 - i) * 2), C.orange)
	end
end

local function bench(cf: CFrame)
	block("BenchSeat", Vector3.new(6, 0.5, 1.6), cf * CFrame.new(0, 1.6, 0), C.wood, Enum.Material.WoodPlanks)
	block("BenchBack", Vector3.new(6, 1.6, 0.4), cf * CFrame.new(0, 2.8, 0.7), C.wood, Enum.Material.WoodPlanks)
	for _, x in { -2.4, 2.4 } do
		block("BenchLeg", Vector3.new(0.5, 1.4, 1.4), cf * CFrame.new(x, 0.7, 0), C.darkWood)
	end
end

local function tree(cf: CFrame)
	block("Trunk", Vector3.new(1.6, 8, 1.6), cf * CFrame.new(0, 4, 0), C.darkWood, Enum.Material.Wood)
	local leaves = block("Leaves", Vector3.new(8, 5, 8), cf * CFrame.new(0, 10, 0), C.leaves, Enum.Material.Grass)
	noBounce(leaves)
	local top = block("LeavesTop", Vector3.new(5, 3, 5), cf * CFrame.new(0, 13.5, 0), C.leaves, Enum.Material.Grass)
	noBounce(top)
end

local function hedge(cf: CFrame, length: number)
	block("Hedge", Vector3.new(length, 4, 2), cf * CFrame.new(0, 2, 0), C.hedge, Enum.Material.Grass)
end

------------------------------------------------------------------------

export type MapInfo = {
	model: Model,
	spawns: { [string]: { CFrame } }, -- по id команды (Red / Blue)
	ffa: { CFrame }, -- точки для "Король горы"
}

function Playground.build(): MapInfo
	model = Instance.new("Model")
	model.Name = "Map_Playground"

	block("Ground", Vector3.new(SIZE + 20, 2, SIZE + 20), CFrame.new(0, -1, 0), C.grass, Enum.Material.Grass)
	block("PathEW", Vector3.new(SIZE, 0.1, 6), CFrame.new(0, 0.05, 0), C.path)
	block("PathNS", Vector3.new(6, 0.1, SIZE), CFrame.new(0, 0.05, 0), C.path)

	-- ограда по краю и невидимая стена повыше, чтобы не убегали
	for _, side in { { 0, HALF, SIZE, 1 }, { 0, -HALF, SIZE, 1 }, { HALF, 0, 1, SIZE }, { -HALF, 0, 1, SIZE } } do
		block("Fence", Vector3.new(side[3], 3, side[4]), CFrame.new(side[1], 1.5, side[2]), C.white)
		local wall = block("Boundary", Vector3.new(side[3], 40, side[4]), CFrame.new(side[1], 20, side[2]), C.white)
		wall.Transparency = 1
	end

	sandbox()
	symmetric(function(r)
		slide(r * CFrame.new(-28, 0, -38) * CFrame.Angles(0, math.rad(-90), 0))
		swings(r * CFrame.new(14, 0, -50))
		carousel(r * CFrame.new(40, 0, -40))
		climbingFrame(r * CFrame.new(-26, 0, 6))
		bench(r * CFrame.new(-10, 0, -20))
		bench(r * CFrame.new(10, 0, -20) * CFrame.Angles(0, math.pi, 0))
		hedge(r * CFrame.new(-48, 0, 18), 14)
		hedge(r * CFrame.new(-48, 0, -18), 14)
		tree(r * CFrame.new(-62, 0, 62))
		tree(r * CFrame.new(-60, 0, -40))
		tree(r * CFrame.new(-40, 0, 55))
	end)

	-- спавны по краям: западный край красным, восточный синим
	local spawns: { [string]: { CFrame } } = { Red = {}, Blue = {} }
	for _, z in { -24, -8, 8, 24 } do
		local west = CFrame.new(-67, 0, z) * CFrame.Angles(0, math.rad(-90), 0)
		local east = CFrame.new(67, 0, -z) * CFrame.Angles(0, math.rad(90), 0)
		block("SpawnPadRed", Vector3.new(5, 0.3, 5), west * CFrame.new(0, 0.15, 0), C.red)
		block("SpawnPadBlue", Vector3.new(5, 0.3, 5), east * CFrame.new(0, 0.15, 0), C.blue)
		table.insert(spawns.Red, west)
		table.insert(spawns.Blue, east)
	end
	-- точки для всех против всех: по кругу, лицом к центру
	local ffa = {}
	for i = 0, 11 do
		local angle = (i + 0.5) / 12 * math.pi * 2
		local position = Vector3.new(math.cos(angle) * 63, 0, math.sin(angle) * 63)
		table.insert(ffa, CFrame.lookAt(position, Vector3.zero))
	end

	model.Parent = workspace
	return { model = model, spawns = spawns, ffa = ffa }
end

return Playground
