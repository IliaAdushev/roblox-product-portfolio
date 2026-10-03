local Shapes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shapes"))
local Workspace = game:GetService("Workspace")

local CONFIG = {
	BaseCount = 6,
	BaseRingRadius = 200,
	BaseSize = 70,

	CityGroundRadius = 288,
	CityGroundColor = Color3.fromRGB(176, 160, 132),
	CityGroundMaterial = Enum.Material.Cobblestone,

	PlazaRadius = 80,
	PlazaBorder = 6,
	PlazaColor = Color3.fromRGB(168, 106, 80),
	PlazaMaterial = Enum.Material.Brick,
	PlazaBorderColor = Color3.fromRGB(122, 108, 92),
	PlazaAccentRadius = 58,
	PlazaAccentWidth = 4,
	PlazaAccentColor = Color3.fromRGB(208, 190, 150),
	MedallionRadius = 26,
	MedallionColor = Color3.fromRGB(110, 104, 94),

	BoulevardRadius = 122,
	BoulevardWidth = 8,
	BoulevardColor = Color3.fromRGB(140, 124, 104),

	RoadWidth = 24,
	RoadEnd = 300,
	RoadSliceLength = 4,
	RoadFlareLength = 35,
	RoadFlareExtra = 14,
	RoadTaperLength = 60,
	RoadEndWidth = 8,
	RoadShoulder = 5,
	RoadColor = Color3.fromRGB(112, 102, 92),
	RoadMaterial = Enum.Material.Cobblestone,
	RoadTailColor = Color3.fromRGB(130, 100, 60),
	SidewalkColor = Color3.fromRGB(168, 142, 104),
	SidewalkMaterial = Enum.Material.Ground,
	CurbColor = Color3.fromRGB(150, 142, 128),
	LaneMarks = false,
	LaneColor = Color3.fromRGB(236, 230, 196),

	RoadOvergrowLength = 70,
	RoadOvergrowGaps = 0.55,
	RoadWander = 6,
	TrailFadeColor = Color3.fromRGB(92, 64, 42),
	OvergrowGrassColor = Color3.fromRGB(98, 170, 72),

	PathWidth = 10,
	PathColor = Color3.fromRGB(132, 104, 74),
	PathMaterial = Enum.Material.Ground,

	Lamps = true,
	LampHeight = 11,
	LampRadii = {140, 175, 210, 245},
	PlazaLamps = 8,
	LampLights = false,
	LampWood = Color3.fromRGB(74, 52, 36),
	LampMetal = Color3.fromRGB(44, 42, 46),
	LampGlow = Color3.fromRGB(255, 214, 130),

	StationRadius = 45,
	StallWidth = 16,
	StallDepth = 10,
	StallFrontHeight = 8.4,
	StallBackHeight = 10.4,
	CanopyStripes = 8,
	CanopyCream = Color3.fromRGB(236, 224, 196),
	StallWheels = true,

	SignWidth = 5,
	SignLength = 5,
	SignTilt = 18,
	SignSide = 1,
	SignOffset = 7,

	Zones = {
		{Name = "Center", Inner = 0,   Outer = 300, Color = Color3.fromRGB(120, 104, 86), Material = Enum.Material.Cobblestone},
		{Name = "Zone1",  Inner = 300, Outer = 552, Color = Color3.fromRGB(92, 64, 42),  Material = Enum.Material.Ground},
		-- Густой лес (задача 7.10): третье кольцо сразу за огородом. Рельеф и деревья строит ForestBuilder.
		{Name = "Zone2",  Inner = 552, Outer = 820, Color = Color3.fromRGB(52, 78, 44),  Material = Enum.Material.Grass},
	},

	Stations = {
		{Name = "WeaponTrader",    Label = "Торговец оружия",       Color = Color3.fromRGB(200, 70, 60),
			Goods = {Color3.fromRGB(150, 150, 158), Color3.fromRGB(120, 80, 50), Color3.fromRGB(190, 60, 50)}},
		{Name = "EquipmentTrader", Label = "Продавец экипировки",   Color = Color3.fromRGB(80, 160, 80),
			Goods = {Color3.fromRGB(140, 100, 60), Color3.fromRGB(90, 130, 70), Color3.fromRGB(200, 170, 100)}},
		{Name = "MutantTrader",    Label = "Торговец мутантов",     Color = Color3.fromRGB(140, 84, 200),
			Goods = {Color3.fromRGB(150, 90, 220), Color3.fromRGB(110, 200, 90), Color3.fromRGB(230, 120, 170)}},
		{Name = "FusionMachine",   Label = "Соединительная машина", Color = Color3.fromRGB(60, 170, 170),
			Goods = {Color3.fromRGB(70, 200, 200), Color3.fromRGB(240, 240, 250), Color3.fromRGB(120, 170, 230)}},
		{Name = "DonateShop",      Label = "Донат магазин",         Color = Color3.fromRGB(226, 180, 50),
			Goods = {Color3.fromRGB(240, 200, 60), Color3.fromRGB(250, 235, 150), Color3.fromRGB(220, 130, 40)}},
	},
}

local GROUND_Y = 0.72

local mapFolder = Instance.new("Folder")
mapFolder.Name = "Map"
mapFolder.Parent = Workspace

local function smoothstep(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function tint(color, amount)
	return Color3.new(
		math.clamp(color.R * (1 + amount), 0, 1),
		math.clamp(color.G * (1 + amount), 0, 1),
		math.clamp(color.B * (1 + amount), 0, 1)
	)
end

local function makeDisc(name, radius, y, color, material)
	local disc = Instance.new("Part")
	disc.Name = name
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.Size = Vector3.new(1, radius * 2, radius * 2)
	disc.CFrame = CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90))
	disc.Color = color
	disc.Material = material
	disc.TopSurface = Enum.SurfaceType.Smooth
	disc.Parent = mapFolder
	return disc
end

local function makeRing(name, radius, width, top, color, material)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = mapFolder

	local n = math.ceil(2 * math.pi * radius / 8)
	local dTheta = 2 * math.pi / n
	local chord = 2 * radius * math.sin(dTheta / 2)
	for i = 0, n - 1 do
		local th = (i + 0.5) * dTheta
		local pos = Vector3.new(math.cos(th) * radius, top - 0.1, math.sin(th) * radius)
		local tangent = Vector3.new(-math.sin(th), 0, math.cos(th))

		local part = Instance.new("Part")
		part.Name = "Tile"
		part.Anchored = true
		part.Size = Vector3.new(width, 0.2, chord + 0.8)
		part.CFrame = CFrame.lookAt(pos, pos + tangent)
		part.Color = color
		part.Material = material
		part.TopSurface = Enum.SurfaceType.Smooth
		part.Parent = folder
	end
end

local function makeStrip(name, angle, fromRadius, toRadius, width, y, color, material)
	local length = toRadius - fromRadius
	local mid = (fromRadius + toRadius) / 2
	local pos = Vector3.new(math.cos(angle) * mid, y, math.sin(angle) * mid)

	local strip = Instance.new("Part")
	strip.Name = name
	strip.Anchored = true
	strip.Size = Vector3.new(width, 0.2, length)
	strip.CFrame = CFrame.lookAt(pos, Vector3.new(0, y, 0))
	strip.Color = color
	strip.Material = material
	strip.TopSurface = Enum.SurfaceType.Smooth
	strip.Parent = mapFolder
	return strip
end

local function makeLamp(parent, pos, armDir)
	local h = CONFIG.LampHeight
	local model = Instance.new("Model")
	model.Name = "Lamp"
	model.Parent = parent

	local function piece(name, shape, size, cf, color, material, collide)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = collide
		Shapes.Apply(p, shape, size)
		p.CFrame = cf
		p.Color = color
		p.Material = material
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local upright = CFrame.Angles(0, 0, math.rad(90))
	local Block, Cyl = Enum.PartType.Block, Enum.PartType.Cylinder

	piece("Foot", Cyl, Vector3.new(1.6, 2.8, 2.8), CFrame.new(pos + Vector3.new(0, 0.8, 0)) * upright,
		Color3.fromRGB(120, 112, 100), Enum.Material.Cobblestone, false)
	piece("Pole", Cyl, Vector3.new(h, 0.9, 0.9), CFrame.new(pos + Vector3.new(0, h / 2, 0)) * upright,
		CONFIG.LampWood, Enum.Material.Wood, true)

	local armY = h - 0.6
	local armStart = pos + Vector3.new(0, armY, 0)
	piece("Arm", Block, Vector3.new(0.45, 0.45, 3.6), CFrame.lookAt(armStart + armDir * 1.6, armStart + armDir * 3.6),
		CONFIG.LampMetal, Enum.Material.Metal, false)

	local tip = armStart + armDir * 3.2
	piece("Chain", Block, Vector3.new(0.15, 1.2, 0.15), CFrame.new(tip + Vector3.new(0, -0.6, 0)),
		CONFIG.LampMetal, Enum.Material.Metal, false)
	piece("LanternCap", Block, Vector3.new(2.1, 0.35, 2.1), CFrame.new(tip + Vector3.new(0, -1.35, 0)),
		CONFIG.LampMetal, Enum.Material.Metal, false)
	local glass = piece("LanternGlass", Block, Vector3.new(1.5, 2.0, 1.5), CFrame.new(tip + Vector3.new(0, -2.5, 0)),
		CONFIG.LampGlow, Enum.Material.Neon, false)
	piece("LanternBase", Block, Vector3.new(1.9, 0.3, 1.9), CFrame.new(tip + Vector3.new(0, -3.65, 0)),
		CONFIG.LampMetal, Enum.Material.Metal, false)

	if CONFIG.LampLights then
		local light = Instance.new("PointLight")
		light.Range = 40
		light.Brightness = 1.5
		light.Color = CONFIG.LampGlow
		light.Parent = glass
	end
end

local function makeStall(parent, info, index, dir)
	local rng = Random.new(700 + index)
	local W, D = CONFIG.StallWidth, CONFIG.StallDepth
	local Hf, Hb = CONFIG.StallFrontHeight, CONFIG.StallBackHeight

	local groundPos = dir * CONFIG.StationRadius + Vector3.new(0, GROUND_Y, 0)
	local base = CFrame.lookAt(groundPos, groundPos - dir)

	local model = Instance.new("Model")
	model.Name = info.Name
	model.Parent = parent

	local Block, Cyl, Ball = Enum.PartType.Block, Enum.PartType.Cylinder, Enum.PartType.Ball
	local upright = CFrame.Angles(0, 0, math.pi / 2)

	local function part(name, shape, size, localCF, color, material, collide)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = collide
		Shapes.Apply(p, shape, size)
		p.CFrame = base * localCF
		p.Color = color
		p.Material = material
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local WOOD = Color3.fromRGB(112, 78, 48)
	local WICKER = Color3.fromRGB(196, 156, 88)

	local counterZ = -D / 2 + 2.6
	local counter = part("Counter", Block, Vector3.new(W - 1, 3.2, 4.4), CFrame.new(0, 1.6, counterZ),
		tint(WOOD, -0.05), Enum.Material.Wood, true)
	model.PrimaryPart = counter
	part("CounterTop", Block, Vector3.new(W - 0.4, 0.3, 4.8), CFrame.new(0, 3.35, counterZ),
		tint(WOOD, 0.12), Enum.Material.Wood, false)
	part("Cloth", Block, Vector3.new(W - 0.6, 2.4, 0.25), CFrame.new(0, 2.0, counterZ - 2.3),
		info.Color, Enum.Material.Fabric, false)

	if CONFIG.StallWheels then
		for _, sx in ipairs({-1, 1}) do
			part("Wheel", Cyl, Vector3.new(0.5, 4, 4), CFrame.new(sx * (W / 2 + 0.1), 2, counterZ),
				tint(WOOD, -0.15), Enum.Material.Wood, false)
			part("Hub", Cyl, Vector3.new(0.8, 1.2, 1.2), CFrame.new(sx * (W / 2 + 0.4), 2, counterZ),
				CONFIG.LampMetal, Enum.Material.Metal, false)
		end
	end

	for _, sx in ipairs({-1, 1}) do
		part("PostFront", Block, Vector3.new(0.7, Hf, 0.7), CFrame.new(sx * (W / 2 - 0.5), Hf / 2, -D / 2 + 0.5),
			tint(WOOD, -0.1), Enum.Material.Wood, true)
		part("PostBack", Block, Vector3.new(0.7, Hb, 0.7), CFrame.new(sx * (W / 2 - 0.5), Hb / 2, D / 2 - 0.5),
			tint(WOOD, -0.1), Enum.Material.Wood, true)
	end

	part("Backdrop", Block, Vector3.new(W - 1.4, Hb - 3.2, 0.2), CFrame.new(0, 3 + (Hb - 3.2) / 2, D / 2 - 0.4),
		tint(info.Color, -0.35), Enum.Material.Fabric, false)

	local slope = math.atan2(Hb - Hf, D - 1)
	local len = math.sqrt((D - 1) ^ 2 + (Hb - Hf) ^ 2) + 3
	local canopyLocal = CFrame.new(0, (Hf + Hb) / 2 + 0.25, 0) * CFrame.Angles(-slope, 0, 0)
	local n = CONFIG.CanopyStripes
	local totalW = W + 3
	local sw = totalW / n
	for i = 1, n do
		local cx = -totalW / 2 + (i - 0.5) * sw
		local col = (i % 2 == 1) and info.Color or CONFIG.CanopyCream
		part("Canopy", Block, Vector3.new(sw + 0.02, 0.35, len), canopyLocal * CFrame.new(cx, 0, 0),
			col, Enum.Material.Fabric, false)
		local front = canopyLocal:PointToWorldSpace(Vector3.new(cx, 0, -len / 2))
		part("Fringe", Block, Vector3.new(sw + 0.02, 1.3, 0.2), CFrame.new(front + Vector3.new(0, -0.8, 0)),
			col, Enum.Material.Fabric, false)
	end

	local tableTop = 3.5
	for _, bx in ipairs({-4.6, 0, 4.6}) do
		part("Basket", Cyl, Vector3.new(1.6, 3.2, 3.2), CFrame.new(bx, tableTop + 0.8, counterZ) * upright,
			WICKER, Enum.Material.Wood, false)
		part("BasketRim", Cyl, Vector3.new(0.25, 3.5, 3.5), CFrame.new(bx, tableTop + 1.6, counterZ) * upright,
			tint(WICKER, -0.25), Enum.Material.Wood, false)
		for _ = 1, 5 do
			local d = rng:NextNumber(1.0, 1.5)
			local goods = info.Goods[rng:NextInteger(1, #info.Goods)]
			part("Goods", Ball, Vector3.new(d, d, d),
				CFrame.new(bx + rng:NextNumber(-0.8, 0.8), tableTop + 1.6 + d * 0.35, counterZ + rng:NextNumber(-0.8, 0.8)),
				tint(goods, rng:NextNumber(-0.1, 0.1)), Enum.Material.SmoothPlastic, false)
		end
	end

	for _, sx in ipairs({-1, 1}) do
		local cx = sx * (W / 2 + 2.8)
		part("Crate", Block, Vector3.new(3.4, 3, 3.4),
			CFrame.new(cx, 1.5, 1.5) * CFrame.Angles(0, math.rad(rng:NextNumber(-20, 20)), 0),
			tint(WOOD, rng:NextNumber(-0.1, 0.1)), Enum.Material.Wood, true)
	end
	part("Crate", Block, Vector3.new(2.4, 2.2, 2.4),
		CFrame.new(W / 2 + 2.8, 4.1, 1.5) * CFrame.Angles(0, math.rad(rng:NextNumber(-25, 25)), 0),
		tint(WOOD, 0.08), Enum.Material.Wood, true)

	part("Rug", Block, Vector3.new(W - 2, 0.12, 4.6), CFrame.new(0, 0.06, -D / 2 - 3.3),
		tint(info.Color, -0.25), Enum.Material.Fabric, false)
	part("RugInner", Block, Vector3.new(W - 3.6, 0.14, 3.2), CFrame.new(0, 0.07, -D / 2 - 3.3),
		CONFIG.CanopyCream, Enum.Material.Fabric, false)

	return model
end

local function makeRoad(name, angle)
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local perp = Vector3.new(-dir.Z, 0, dir.X)
	local rng = Random.new(math.floor(angle * 1000) + 7)
	local phase = rng:NextNumber(0, math.pi * 2)

	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = mapFolder

	local border = CONFIG.RoadEnd
	local startR = CONFIG.PlazaRadius - 6
	local endR = border + CONFIG.RoadOvergrowLength
	local taperStart = border - CONFIG.RoadTaperLength
	local dirtDone = border + 15
	local n = 0

	local function topAt(r)
		if r <= border then
			return 0.68
		end
		return 0.68 - 0.15 * smoothstep((r - border) / 30)
	end

	local function slice(sliceName, mid, lateral, len, width, top, color, material)
		local y = top - 0.1
		local pos = dir * mid + perp * lateral + Vector3.new(0, y, 0)
		local part = Instance.new("Part")
		part.Name = sliceName
		part.Anchored = true
		part.Size = Vector3.new(width, 0.2, len)
		part.CFrame = CFrame.lookAt(pos, pos - dir)
		part.Color = color
		part.Material = material
		part.TopSurface = Enum.SurfaceType.Smooth
		part.Parent = folder
	end

	local function tuft(mid, lateral, top)
		n += 1
		local size = rng:NextNumber(1.2, 3.4)
		local pos = dir * (mid + rng:NextNumber(-2, 2)) + perp * lateral
		local y = top + 0.03 + (n % 5) * 0.004
		local part = Instance.new("Part")
		part.Name = "Overgrowth"
		part.Shape = Enum.PartType.Cylinder
		part.Anchored = true
		part.CanCollide = false
		part.Size = Vector3.new(0.1, size, size)
		part.CFrame = CFrame.new(pos.X, y, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
		part.Color = CONFIG.OvergrowGrassColor:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.18))
		part.Material = Enum.Material.Grass
		part.TopSurface = Enum.SurfaceType.Smooth
		part.Parent = folder
	end

	local r = startR
	while r < endR do
		local nextR = math.min(r + CONFIG.RoadSliceLength, endR)
		local mid = (r + nextR) / 2
		local len = (nextR - r) + 0.1

		local flare = 1 - smoothstep((mid - CONFIG.PlazaRadius) / CONFIG.RoadFlareLength)
		local width = CONFIG.RoadWidth + CONFIG.RoadFlareExtra * flare
		local tailT = smoothstep((mid - taperStart) / (dirtDone - taperStart))
		width = width + (CONFIG.RoadEndWidth - width) * tailT

		local fadeT = smoothstep((mid - (border - 10)) / (endR - border + 10))
		local rag = smoothstep((mid - border) / 20)
		width = width * (1 - 0.55 * fadeT)
		width = width * (1 + rag * rng:NextNumber(-0.25, 0.25))

		local lateral = math.sin(mid * 0.07 + phase) * CONFIG.RoadWander * fadeT
			+ rng:NextNumber(-0.5, 0.5) * rag

		local top = topAt(mid)

		local roadColor = CONFIG.RoadColor:Lerp(CONFIG.RoadTailColor, tailT):Lerp(CONFIG.TrailFadeColor, fadeT)
		local shoulderColor = CONFIG.SidewalkColor:Lerp(CONFIG.RoadTailColor, tailT):Lerp(CONFIG.TrailFadeColor, fadeT)
		local material = CONFIG.RoadMaterial
		if tailT > 0.5 then material = Enum.Material.Ground end
		if fadeT > 0.6 then material = Enum.Material.Ground end
		local shoulderMaterial = (tailT < 0.35) and CONFIG.SidewalkMaterial or Enum.Material.Ground

		local gap = (mid > border + 10) and (rng:NextNumber() < fadeT * fadeT * CONFIG.RoadOvergrowGaps)

		if not gap then
			local shoulder = CONFIG.RoadShoulder * (1 - fadeT)
			slice("Shoulder", mid, lateral, len, width + shoulder * 2, top - 0.04, shoulderColor, shoulderMaterial)
			slice("Road", mid, lateral, len, width, top, roadColor, material)

			if tailT < 0.03 and mid > CONFIG.PlazaRadius + 10 then
				for _, side in ipairs({-1, 1}) do
					slice("Curb", mid, lateral + side * (width / 2 + 0.3), len, 0.6, top + 0.05,
						CONFIG.CurbColor, Enum.Material.Cobblestone)
				end
			end
		end

		if fadeT > 0.05 then
			local count = math.floor(fadeT * 3 + rng:NextNumber())
			for _ = 1, count do
				tuft(mid, lateral + rng:NextNumber(-0.5, 0.5) * (width + 2), top)
			end
		end

		r = nextR
	end

	if CONFIG.LaneMarks then
		local d = CONFIG.PlazaRadius + CONFIG.RoadFlareLength + 10
		while d < taperStart - 5 do
			slice("LaneMark", d, 0, 7, 0.8, 0.71, CONFIG.LaneColor, Enum.Material.SmoothPlastic)
			d += 14
		end
	end

	if CONFIG.Lamps then
		local off = CONFIG.RoadWidth / 2 + CONFIG.RoadShoulder * 0.6
		for _, lr in ipairs(CONFIG.LampRadii) do
			for _, side in ipairs({-1, 1}) do
				local p = dir * lr + perp * (side * off)
				makeLamp(folder, Vector3.new(p.X, 0.64, p.Z), -perp * side)
			end
		end
	end
end

for i = #CONFIG.Zones, 1, -1 do
	local zone = CONFIG.Zones[i]
	makeDisc(zone.Name, zone.Outer, 0.2 - 0.1 * i, zone.Color, zone.Material)
end

makeDisc("CityGround", CONFIG.CityGroundRadius, 0.13, CONFIG.CityGroundColor, CONFIG.CityGroundMaterial)

if CONFIG.BoulevardRadius > 0 then
	makeRing("Boulevard", CONFIG.BoulevardRadius, CONFIG.BoulevardWidth, 0.66,
		CONFIG.BoulevardColor, Enum.Material.Cobblestone)
end

makeDisc("PlazaBorder", CONFIG.PlazaRadius + CONFIG.PlazaBorder, 0.16,
	CONFIG.PlazaBorderColor, Enum.Material.Cobblestone)
makeDisc("Plaza", CONFIG.PlazaRadius, 0.22, CONFIG.PlazaColor, CONFIG.PlazaMaterial)
makeRing("PlazaAccent", CONFIG.PlazaAccentRadius, CONFIG.PlazaAccentWidth, 0.75,
	CONFIG.PlazaAccentColor, Enum.Material.Cobblestone)
makeDisc("PlazaMedallion", CONFIG.MedallionRadius, 0.25, CONFIG.MedallionColor, Enum.Material.Slate)

local step = 360 / CONFIG.BaseCount
for i = 1, CONFIG.BaseCount do
	local angle = math.rad(step * (i - 1) + step / 2)
	makeRoad("Road" .. i, angle)
end

local baseInnerEdge = CONFIG.BaseRingRadius - CONFIG.BaseSize / 2
for i = 1, CONFIG.BaseCount do
	local angle = math.rad(step * (i - 1))
	makeStrip("BasePath" .. i, angle, CONFIG.PlazaRadius, baseInnerEdge, CONFIG.PathWidth,
		0.6, CONFIG.PathColor, CONFIG.PathMaterial)
end

local spawn = Instance.new("SpawnLocation")
spawn.Name = "MainSpawn"
spawn.Anchored = true
spawn.Size = Vector3.new(16, 1, 16)
spawn.Position = Vector3.new(0, 1.25, 0)
spawn.Neutral = true
spawn.Parent = mapFolder

if CONFIG.Lamps and CONFIG.PlazaLamps > 0 then
	local lampsFolder = Instance.new("Folder")
	lampsFolder.Name = "PlazaLamps"
	lampsFolder.Parent = mapFolder

	local lampStep = 360 / CONFIG.PlazaLamps
	for i = 1, CONFIG.PlazaLamps do
		local a = math.rad(lampStep * (i - 1) + lampStep / 2)
		local r = CONFIG.PlazaRadius - 6
		makeLamp(lampsFolder, Vector3.new(math.cos(a) * r, 0.72, math.sin(a) * r),
			Vector3.new(-math.cos(a), 0, -math.sin(a)))
	end
end

local function makeAFrame(parent, info, cf)
	local model = Instance.new("Model")
	model.Name = info.Name .. "Sign"
	model.Parent = parent

	local W, L = CONFIG.SignWidth, CONFIG.SignLength
	local a = math.rad(CONFIG.SignTilt)
	local H = L * math.cos(a)
	local spread = L * math.sin(a)

	local function panel(side)
		local center = cf * CFrame.new(0, H / 2, side * spread / 2) * CFrame.Angles(-side * a, 0, 0)

		local frame = Instance.new("Part")
		frame.Name = "Frame"
		frame.Anchored = true
		frame.Size = Vector3.new(W, L, 0.3)
		frame.CFrame = center
		frame.Color = Color3.fromRGB(112, 78, 48)
		frame.Material = Enum.Material.Wood
		frame.Parent = model

		local board = Instance.new("Part")
		board.Name = "Board"
		board.Anchored = true
		board.Size = Vector3.new(W - 0.6, L - 0.6, 0.36)
		board.CFrame = center
		board.Color = Color3.fromRGB(42, 44, 42)
		board.Material = Enum.Material.SmoothPlastic
		board.Parent = model

		local gui = Instance.new("SurfaceGui")
		gui.Face = (side < 0) and Enum.NormalId.Front or Enum.NormalId.Back
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 60
		gui.Parent = board

		local text = Instance.new("TextLabel")
		text.Size = UDim2.new(1, 0, 1, 0)
		text.BackgroundTransparency = 1
		text.Text = info.Label
		text.TextScaled = true
		text.TextWrapped = true
		text.Font = Enum.Font.SourceSansBold
		text.TextColor3 = tint(info.Color, 0.35)
		text.Parent = gui

		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 14)
		padding.PaddingRight = UDim.new(0, 14)
		padding.PaddingTop = UDim.new(0, 14)
		padding.PaddingBottom = UDim.new(0, 14)
		padding.Parent = text
	end

	panel(-1)
	panel(1)

	local hinge = Instance.new("Part")
	hinge.Name = "Hinge"
	hinge.Shape = Enum.PartType.Cylinder
	hinge.Anchored = true
	hinge.CanCollide = false
	hinge.Size = Vector3.new(W + 0.4, 0.5, 0.5)
	hinge.CFrame = cf * CFrame.new(0, H + 0.05, 0)
	hinge.Color = CONFIG.LampMetal
	hinge.Material = Enum.Material.Metal
	hinge.Parent = model
end

local stationsFolder = Instance.new("Folder")
stationsFolder.Name = "Stations"
stationsFolder.Parent = mapFolder

local stationStep = 360 / #CONFIG.Stations
for i, info in ipairs(CONFIG.Stations) do
	local angle = math.rad(90 + stationStep * (i - 1))
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))

	makeStall(stationsFolder, info, i, dir)

	local groundPos = dir * CONFIG.StationRadius + Vector3.new(0, GROUND_Y, 0)
	local base = CFrame.lookAt(groundPos, groundPos - dir)
	local signCF = base
		* CFrame.new(CONFIG.SignSide * (CONFIG.StallWidth / 2 + CONFIG.SignOffset), 0, -CONFIG.StallDepth / 2 - 1)
		* CFrame.Angles(0, math.rad(8 * CONFIG.SignSide), 0)
	makeAFrame(stationsFolder, info, signCF)
end

for i = 1, CONFIG.BaseCount do
	local angle = math.rad(step * (i - 1))
	local pos = Vector3.new(math.cos(angle) * CONFIG.BaseRingRadius, 1, math.sin(angle) * CONFIG.BaseRingRadius)

	local base = Instance.new("Part")
	base.Name = "Base" .. i
	base.Anchored = true
	base.Size = Vector3.new(CONFIG.BaseSize, 1, CONFIG.BaseSize)
	base.CFrame = CFrame.lookAt(pos, Vector3.new(0, 1, 0))
	base.Color = Color3.fromRGB(70, 130, 220)
	base.Material = Enum.Material.SmoothPlastic
	base.Parent = mapFolder
end

_G.GetZoneAt = function(position)
	local dist = Vector3.new(position.X, 0, position.Z).Magnitude
	for _, zone in ipairs(CONFIG.Zones) do
		if dist >= zone.Inner and dist < zone.Outer then
			return zone.Name
		end
	end
	return nil
end
