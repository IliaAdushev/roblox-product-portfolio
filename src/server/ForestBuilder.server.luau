-- Строит зону Zone2 "Густой лес" (задача 7.10): третье кольцо сразу за огородом.
-- Рельеф из Terrain (пологие холмы, лиственная трава, грязь в низинах), сотни деревьев
-- (дубы, ели, берёзы), кусты, поваленные брёвна, камни, грибы. Тесно, в отличие от открытого огорода.
-- По шести направлениям дорог от центра через лес идут тропы, чтобы было где бежать с мензуркой.
-- По внешнему краю невидимая стена, чтобы не упасть с карты.
-- В конце создаётся папка Forest/Ready: по ней мобы и босс леса понимают, что можно появляться.

local Shapes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shapes"))
local Workspace = game:GetService("Workspace")

local CONFIG = {
	Seed = 3003,
	ZoneName = "Zone2",
	Inner = 552,
	Outer = 820,

	BaseCount = 6, -- по числу баз: столько же троп, как дорог в центре
	TrailHalfWidth = 9,

	HillHeight = 9,
	HillWavelength = 95,
	InnerRamp = 45,
	EdgeFlat = 30,

	Trees = 430,
	TreeWeights = { Oak = 45, Pine = 40, Birch = 15 },
	Bushes = 160,
	Logs = 26,
	Rocks = 40,
	MushroomPatches = 45,

	WallHeight = 80,
	WallSegments = 96,
}

local VOX = 4
local PI2 = math.pi * 2

local mapFolder = Workspace:WaitForChild("Map")
local zoneDisc = mapFolder:WaitForChild(CONFIG.ZoneName)
local terrain = Workspace.Terrain

-- Ждём, пока огород допишет свой рельеф: иначе его запись по квадратам затрёт наш край.
local garden = mapFolder:WaitForChild("Garden")
garden:WaitForChild("Grass")

-- Высота земли берётся от огорода, чтобы на стыке не было ступеньки.
local gardenDisc = mapFolder:WaitForChild("Zone1")
local GROUND = gardenDisc.Position.Y + gardenDisc.Size.X / 2

zoneDisc.Transparency = 1
zoneDisc.CanCollide = false

local rng = Random.new(CONFIG.Seed)

local forest = Instance.new("Folder")
forest.Name = "Forest"
forest.Parent = mapFolder

local treesFolder = Instance.new("Folder")
treesFolder.Name = "Trees"
treesFolder.Parent = forest

local decor = Instance.new("Folder")
decor.Name = "Decor"
decor.Parent = forest

terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(58, 104, 50))

local COL = {
	Bark = Color3.fromRGB(92, 64, 44),
	DarkBark = Color3.fromRGB(70, 50, 36),
	Birch = Color3.fromRGB(232, 228, 214),
	BirchMark = Color3.fromRGB(50, 46, 44),
	Oak = { Color3.fromRGB(60, 118, 50), Color3.fromRGB(72, 132, 58), Color3.fromRGB(50, 100, 44) },
	Pine = { Color3.fromRGB(34, 82, 52), Color3.fromRGB(42, 94, 58) },
	BirchLeaf = Color3.fromRGB(120, 170, 70),
	Bush = Color3.fromRGB(56, 112, 48),
	Rock = Color3.fromRGB(118, 118, 112),
	Moss = Color3.fromRGB(90, 140, 60),
	MushCap = Color3.fromRGB(190, 60, 50),
	MushStem = Color3.fromRGB(236, 226, 206),
}

local function smoothstep(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function newPart(parent, name, shape, size, cf, color, material, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide
	p.CanTouch = false
	Shapes.Apply(p, shape, size)
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

-- Направления троп: между базами, как дороги в центре.
local trailDirs = {}
for i = 1, CONFIG.BaseCount do
	local a = math.rad(360 / CONFIG.BaseCount * (i - 1) + 180 / CONFIG.BaseCount)
	trailDirs[i] = { math.cos(a), math.sin(a) }
end

-- Насколько точка близко к тропе: 1 на тропе, 0 далеко.
local function trailInfluence(x, z, extra)
	local best = 0
	for _, d in ipairs(trailDirs) do
		local along = x * d[1] + z * d[2]
		if along > CONFIG.Inner - 30 then
			local lateral = math.abs(-x * d[2] + z * d[1])
			local infl = 1 - smoothstep((lateral - CONFIG.TrailHalfWidth - (extra or 0)) / 10)
			if infl > best then best = infl end
		end
	end
	return best
end

local OFF = CONFIG.Seed * 0.0917 + 0.3
local FREQ = 1 / CONFIG.HillWavelength

local function heightAt(x, z)
	local r = math.sqrt(x * x + z * z)
	local fade = smoothstep((r - CONFIG.Inner) / CONFIG.InnerRamp)
		* (1 - smoothstep((r - (CONFIG.Outer - CONFIG.EdgeFlat)) / CONFIG.EdgeFlat))
	local n1 = math.noise(x * FREQ + OFF, z * FREQ + OFF * 1.3, 2.1)
	local n2 = math.noise(x * FREQ * 2.7 + OFF, z * FREQ * 2.7 + OFF * 1.3, 5.9)
	local h = (n1 + 0.4 * n2) * 1.5 * CONFIG.HillHeight
	local trail = trailInfluence(x, z, 0)
	return h * fade * (1 - trail * 0.8), n2, trail
end

-- Рельеф: читаем уже записанные воксели и меняем только клетки внутри кольца леса.
local bottomY = math.floor((GROUND - CONFIG.HillHeight * 2 - 12) / VOX) * VOX
local topY = math.ceil((GROUND + CONFIG.HillHeight * 2 + 4) / VOX) * VOX
local CH = 32

do
	local half = math.ceil(CONFIG.Outer / (VOX * CH))
	for cx = -half, half - 1 do
		for cz = -half, half - 1 do
			local minX, minZ = cx * CH * VOX, cz * CH * VOX
			local mx, mz = minX + CH * VOX / 2, minZ + CH * VOX / 2
			local d = math.sqrt(mx * mx + mz * mz)
			if d + 91 >= CONFIG.Inner - 4 and d - 91 <= CONFIG.Outer + 4 then
				local region = Region3.new(Vector3.new(minX, bottomY, minZ), Vector3.new(minX + CH * VOX, topY, minZ + CH * VOX))
				local materials, occupancy = terrain:ReadVoxels(region, VOX)
				local size = materials.Size
				for ix = 1, size.X do
					local wx = minX + (ix - 0.5) * VOX
					for iz = 1, size.Z do
						local wz = minZ + (iz - 0.5) * VOX
						local r = math.sqrt(wx * wx + wz * wz)
						if r >= CONFIG.Inner and r <= CONFIG.Outer + 4 then
							local h, n2, trail = heightAt(wx, wz)
							local mat = Enum.Material.LeafyGrass
							if trail > 0.6 then
								mat = Enum.Material.Ground
							elseif h < -CONFIG.HillHeight * 0.4 then
								mat = Enum.Material.Mud
							elseif n2 > 0.25 then
								mat = Enum.Material.Grass
							end
							for iy = 1, size.Y do
								local yc = bottomY + (iy - 0.5) * VOX
								local occ = math.clamp((GROUND + h - (yc - VOX / 2)) / VOX, 0, 1)
								occupancy[ix][iy][iz] = occ
								materials[ix][iy][iz] = (occ > 0) and mat or Enum.Material.Air
							end
						end
					end
				end
				terrain:WriteVoxels(region, VOX, materials, occupancy)
			end
			task.wait()
		end
	end
end

task.wait(0.2)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { terrain }

local function groundAt(x, z)
	local res = Workspace:Raycast(Vector3.new(x, GROUND + 200, z), Vector3.new(0, -400, 0), rayParams)
	if res then
		return res.Position.Y, res.Normal
	end
	return GROUND, Vector3.yAxis
end

-- Сетка занятых мест, чтобы деревья не росли друг в друге (быстрая проверка по клеткам).
local CELL = 16
local grid = {}
local function cellKey(cx, cz)
	return cx * 100000 + cz
end
local function isFree(x, z, r)
	local cx, cz = math.floor(x / CELL), math.floor(z / CELL)
	for ox = -1, 1 do
		for oz = -1, 1 do
			local list = grid[cellKey(cx + ox, cz + oz)]
			if list then
				for _, o in ipairs(list) do
					local dx, dz = o.x - x, o.z - z
					if dx * dx + dz * dz < (o.r + r) ^ 2 then
						return false
					end
				end
			end
		end
	end
	return true
end
local function occupy(x, z, r)
	local key = cellKey(math.floor(x / CELL), math.floor(z / CELL))
	grid[key] = grid[key] or {}
	table.insert(grid[key], { x = x, z = z, r = r })
end

-- Случайная точка в кольце леса, не на тропе и не занятая.
local function findSpot(radius, trailExtra, margin)
	for _ = 1, 40 do
		local r = rng:NextNumber(CONFIG.Inner + (margin or 6), CONFIG.Outer - 6)
		local th = rng:NextNumber(0, PI2)
		local x, z = math.cos(th) * r, math.sin(th) * r
		if trailInfluence(x, z, trailExtra or radius) < 0.05 and isFree(x, z, radius) then
			return x, z
		end
	end
	return nil
end

-- Дуб: короткий толстый ствол, две ветки и пышная крона-купол из нескольких шаров.
local function buildOak(x, z)
	local y = groundAt(x, z)
	local model = Instance.new("Model")
	model.Name = "Oak"
	local h = rng:NextNumber(10, 15)
	local w = rng:NextNumber(2.4, 3.4)
	newPart(model, "Trunk", Enum.PartType.Cylinder, Vector3.new(h + 2, w, w), CFrame.new(x, y + h / 2, z) * UPRIGHT, COL.Bark, Enum.Material.Wood, true)
	for _, sx in ipairs({ -1, 1 }) do
		newPart(model, "Branch", Enum.PartType.Cylinder, Vector3.new(6, w * 0.45, w * 0.45),
			CFrame.new(x + sx * 2.2, y + h * 0.8, z) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), sx * 0.6), COL.Bark, Enum.Material.Wood, false)
	end
	local crown = rng:NextNumber(13, 17)
	local cy = y + h + crown * 0.25
	newPart(model, "Leaves", Enum.PartType.Ball, Vector3.new(crown, crown * 0.75, crown), CFrame.new(x, cy, z), COL.Oak[1], Enum.Material.Grass, false)
	for i = 1, 4 do
		local a = i * math.pi / 2 + rng:NextNumber(-0.3, 0.3)
		local s = crown * rng:NextNumber(0.55, 0.7)
		newPart(model, "Leaves", Enum.PartType.Ball, Vector3.new(s, s * 0.8, s),
			CFrame.new(x + math.cos(a) * crown * 0.38, cy - crown * 0.12, z + math.sin(a) * crown * 0.38), COL.Oak[rng:NextInteger(1, #COL.Oak)],
			Enum.Material.Grass, false)
	end
	newPart(model, "Leaves", Enum.PartType.Ball, Vector3.new(crown * 0.6, crown * 0.5, crown * 0.6), CFrame.new(x, cy + crown * 0.3, z), COL.Oak[2],
		Enum.Material.Grass, false)
	model.Parent = treesFolder
end

-- Ель: ярусы хвои внахлёст от широкого низа к узкой макушке, без просветов.
local function buildPine(x, z)
	local y = groundAt(x, z)
	local model = Instance.new("Model")
	model.Name = "Pine"
	local h = rng:NextNumber(24, 34)
	newPart(model, "Trunk", Enum.PartType.Cylinder, Vector3.new(h * 0.35, 1.8, 1.8), CFrame.new(x, y + h * 0.17, z) * UPRIGHT,
		COL.DarkBark, Enum.Material.Wood, true)
	local layers = 7
	local base = y + h * 0.2
	local span = h * 0.75
	local step = span / layers
	for i = 1, layers do
		local t = (i - 1) / (layers - 1)
		local rad = 9 * (1 - t) ^ 1.1 + 1.6
		local color = COL.Pine[(i % 2) + 1]
		newPart(model, "Needles", Enum.PartType.Cylinder, Vector3.new(step * 1.7, rad * 2, rad * 2), CFrame.new(x, base + step * (i - 0.5), z) * UPRIGHT,
			color, Enum.Material.Grass, false)
	end
	newPart(model, "Top", Enum.PartType.Ball, Vector3.new(2.6, 4.5, 2.6), CFrame.new(x, base + span + 1.2, z), COL.Pine[2], Enum.Material.Grass, false)
	model.Parent = treesFolder
end

-- Берёза: тонкий белый ствол в чёрных чёрточках, высокая светлая крона из нескольких ярусов.
local function buildBirch(x, z)
	local y = groundAt(x, z)
	local model = Instance.new("Model")
	model.Name = "Birch"
	local h = rng:NextNumber(18, 24)
	newPart(model, "Trunk", Enum.PartType.Cylinder, Vector3.new(h, 1.3, 1.3), CFrame.new(x, y + h / 2 - 0.5, z) * UPRIGHT,
		COL.Birch, Enum.Material.SmoothPlastic, true)
	for i = 1, 7 do
		newPart(model, "Mark", Enum.PartType.Block, Vector3.new(0.7, 0.2, 1.35),
			CFrame.new(x, y + i * h / 9, z) * CFrame.Angles(0, rng:NextNumber(0, PI2), 0), COL.BirchMark, Enum.Material.SmoothPlastic, false)
	end
	-- Крона: вытянутые светлые облачка, нижние шире и разнесены в стороны.
	for i = 1, 5 do
		local s = 10.5 - i * 1.1
		local a = i * 2.1
		local spread = (5 - i) * 0.6
		newPart(model, "Leaves", Enum.PartType.Ball, Vector3.new(s, s * 1.25, s),
			CFrame.new(x + math.cos(a) * spread, y + h * 0.55 + i * 2.8, z + math.sin(a) * spread), COL.BirchLeaf, Enum.Material.Grass, false)
	end
	model.Parent = treesFolder
end

local TREE_RADIUS = { Oak = 7, Pine = 6, Birch = 4 }
local BUILD = { Oak = buildOak, Pine = buildPine, Birch = buildBirch }

local function pickTree()
	local total = 0
	for _, w in pairs(CONFIG.TreeWeights) do
		total += w
	end
	local roll = rng:NextNumber(0, total)
	for _, kind in ipairs({ "Oak", "Pine", "Birch" }) do
		roll -= CONFIG.TreeWeights[kind]
		if roll <= 0 then return kind end
	end
	return "Oak"
end

local placed = 0
for i = 1, CONFIG.Trees do
	local kind = pickTree()
	local x, z = findSpot(TREE_RADIUS[kind], 3, 10)
	if x then
		occupy(x, z, TREE_RADIUS[kind])
		BUILD[kind](x, z)
		placed += 1
	end
	if i % 25 == 0 then task.wait() end
end

for i = 1, CONFIG.Bushes do
	local x, z = findSpot(3, 1)
	if x then
		occupy(x, z, 3)
		local y = groundAt(x, z)
		local model = Instance.new("Model")
		model.Name = "Bush"
		for _ = 1, 3 do
			local s = rng:NextNumber(3, 5.5)
			newPart(model, "Leaves", Enum.PartType.Ball, Vector3.new(s, s * 0.8, s),
				CFrame.new(x + rng:NextNumber(-1.5, 1.5), y + s * 0.3, z + rng:NextNumber(-1.5, 1.5)), COL.Bush, Enum.Material.Grass, false)
		end
		model.Parent = decor
	end
	if i % 40 == 0 then task.wait() end
end

for _ = 1, CONFIG.Logs do
	local x, z = findSpot(6, 2)
	if x then
		occupy(x, z, 6)
		local y = groundAt(x, z)
		local model = Instance.new("Model")
		model.Name = "FallenLog"
		local len = rng:NextNumber(9, 14)
		local yaw = rng:NextNumber(0, PI2)
		local cf = CFrame.new(x, y + 1, z) * CFrame.Angles(0, yaw, 0)
		newPart(model, "Log", Enum.PartType.Cylinder, Vector3.new(len, 2.2, 2.2), cf, COL.Bark, Enum.Material.Wood, true)
		newPart(model, "Moss", Enum.PartType.Ball, Vector3.new(len * 0.5, 0.6, 1.6), cf * CFrame.new(0, 1, 0), COL.Moss, Enum.Material.Grass, false)
		model.Parent = decor
	end
end

for _ = 1, CONFIG.Rocks do
	local x, z = findSpot(3, 1)
	if x then
		occupy(x, z, 3)
		local y = groundAt(x, z)
		local s = rng:NextNumber(2.5, 5)
		local rock = newPart(decor, "Rock", Enum.PartType.Ball, Vector3.new(s * 1.3, s * 0.8, s),
			CFrame.new(x, y + s * 0.2, z) * CFrame.Angles(0, rng:NextNumber(0, PI2), 0), COL.Rock, Enum.Material.Slate, true)
		rock.Name = "Rock"
	end
end

for _ = 1, CONFIG.MushroomPatches do
	local x, z = findSpot(2, 0)
	if x then
		local model = Instance.new("Model")
		model.Name = "Mushrooms"
		for _ = 1, rng:NextInteger(2, 4) do
			local mx, mz = x + rng:NextNumber(-1.5, 1.5), z + rng:NextNumber(-1.5, 1.5)
			local my = groundAt(mx, mz)
			local h = rng:NextNumber(0.6, 1.3)
			newPart(model, "Stem", Enum.PartType.Cylinder, Vector3.new(h, 0.4, 0.4), CFrame.new(mx, my + h / 2, mz) * UPRIGHT,
				COL.MushStem, Enum.Material.SmoothPlastic, false)
			newPart(model, "Cap", Enum.PartType.Ball, Vector3.new(1.2, 0.6, 1.2), CFrame.new(mx, my + h, mz), COL.MushCap,
				Enum.Material.SmoothPlastic, false)
		end
		model.Parent = decor
	end
end

-- Невидимая стена по внешнему краю леса.
local wall = Instance.new("Folder")
wall.Name = "EdgeWall"
wall.Parent = forest
local segLen = PI2 * CONFIG.Outer / CONFIG.WallSegments + 2
for i = 1, CONFIG.WallSegments do
	local a = PI2 * (i - 0.5) / CONFIG.WallSegments
	local pos = Vector3.new(math.cos(a) * CONFIG.Outer, GROUND + CONFIG.WallHeight / 2 - 10, math.sin(a) * CONFIG.Outer)
	local seg = newPart(wall, "Wall", Enum.PartType.Block, Vector3.new(segLen, CONFIG.WallHeight, 4),
		CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, true)
	seg.Transparency = 1
	seg.CastShadow = false
	seg.CanQuery = false
end

-- Ничего не должно висеть в воздухе: опускаем деревья, кусты, брёвна, камни и грибы на землю.
local GroundSnap = require(game:GetService("ReplicatedStorage"):WaitForChild("GroundSnap"))
local snapped = GroundSnap.SnapChildren(treesFolder) + GroundSnap.SnapChildren(decor)
print("[ForestBuilder] Опущено на землю предметов:", snapped)

local ready = Instance.new("Folder")
ready.Name = "Ready"
ready.Parent = forest

print("[ForestBuilder] Лес готов: деревьев " .. placed)
