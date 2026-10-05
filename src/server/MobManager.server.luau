local Shapes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shapes"))
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local CONFIG = {
	ZoneMargin = 14,

	BaseCount = 6,
	RoadClearWidth = 14,
	RoadReach = 95,

	Mobs = {
		{
			Name = "AngryCarrot",
			SpawnChance = 0.8, -- шанс, что на каждое из Count мест в волне придёт этот моб
			Label = "Морковь",
			Builder = "Carrot",
			Zone = "Zone1",
			InnerZone = "Center",
			Count = 10,
			Scale = 1.5,
			Radius = 2.0,
			Height = 2.6,
			WalkSpeed = 11,
			TurnSpeed = 4,
			IdleMin = 3,
			IdleMax = 8,
			MoveMin = 12,
			MoveMax = 35,
			Loot = "Low",
		},
		{
			Name = "AngryTomato",
			SpawnChance = 0.8, -- шанс, что на каждое из Count мест в волне придёт этот моб
			Label = "Помидор",
			Builder = "Tomato",
			Zone = "Zone1",
			InnerZone = "Center",
			Count = 10,
			Scale = 1.5,
			Radius = 2.1,
			Height = 2.6,
			WalkSpeed = 9,
			TurnSpeed = 3.6,
			IdleMin = 3,
			IdleMax = 8,
			MoveMin = 12,
			MoveMax = 35,
			Loot = "Low",
		},
		{
			Name = "Pumpkin",
			SpawnChance = 0.5, -- шанс, что на каждое из Count мест в волне придёт этот моб
			Label = "Тыква",
			Builder = "Pumpkin",
			Zone = "Zone1",
			InnerZone = "Center",
			Count = 10,
			Scale = 1.6,
			Radius = 2.6,
			Height = 2.8,
			WalkSpeed = 7,
			TurnSpeed = 3,
			IdleMin = 4,
			IdleMax = 10,
			MoveMin = 10,
			MoveMax = 28,
			Loot = "Low",
		},
		-- Мобы леса (Zone2). Появляются, когда ForestBuilder достроит лес.
		{
			Name = "AngryMushroom",
			SpawnChance = 0.7, -- шанс, что на каждое из Count мест в волне придёт этот моб
			Label = "Гриб",
			Builder = "Mushroom",
			Zone = "Zone2",
			InnerZone = "Zone1",
			Count = 10,
			Scale = 1.5,
			Radius = 2.2,
			Height = 2.8,
			WalkSpeed = 10,
			TurnSpeed = 3.6,
			IdleMin = 3,
			IdleMax = 8,
			MoveMin = 10,
			MoveMax = 28,
			Loot = "Low",
		},
		{
			Name = "AngryStump",
			SpawnChance = 0.6, -- шанс, что на каждое из Count мест в волне придёт этот моб
			Label = "Пень",
			Builder = "Stump",
			Zone = "Zone2",
			InnerZone = "Zone1",
			Count = 10,
			Scale = 1.5,
			Radius = 2.4,
			Height = 2.8,
			WalkSpeed = 8,
			TurnSpeed = 3,
			IdleMin = 4,
			IdleMax = 10,
			MoveMin = 8,
			MoveMax = 24,
			Loot = "Low",
		},
	},

	-- Новые мобы приходят только волной (скрипт MobWaves, раз в 5 минут).
}

local mapFolder = Workspace:WaitForChild("Map")
local terrain = Workspace.Terrain

local garden = mapFolder:WaitForChild("Garden")
garden:WaitForChild("Grass")
task.wait(0.5)

local mobsFolder = Instance.new("Folder")
mobsFolder.Name = "Mobs"
mobsFolder.Parent = mapFolder

local rng = Random.new()

local function tint(color, amount)
	return Color3.new(
		math.clamp(color.R * (1 + amount), 0, 1),
		math.clamp(color.G * (1 + amount), 0, 1),
		math.clamp(color.B * (1 + amount), 0, 1)
	)
end

local function angleDiff(a, b)
	return (b - a + math.pi) % (math.pi * 2) - math.pi
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = {terrain}

local function groundAt(x, z)
	local res = Workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -500, 0), groundParams)
	if res then
		return res.Position.Y, res.Normal
	end
	return nil, Vector3.yAxis
end

local obstacleParams = RaycastParams.new()
obstacleParams.FilterType = Enum.RaycastFilterType.Include
obstacleParams.FilterDescendantsInstances = {garden}
obstacleParams.RespectCanCollide = true

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include
overlapParams.FilterDescendantsInstances = {garden, mobsFolder}
overlapParams.RespectCanCollide = true

local roadDirs = {}
for i = 1, CONFIG.BaseCount do
	local a = math.rad(360 / CONFIG.BaseCount * (i - 1) + 180 / CONFIG.BaseCount)
	roadDirs[i] = {math.cos(a), math.sin(a)}
end

local function nearRoad(x, z, extra, inner)
	local half = CONFIG.RoadClearWidth + extra
	for _, d in ipairs(roadDirs) do
		local along = x * d[1] + z * d[2]
		local lateral = -x * d[2] + z * d[1]
		if along > inner - 20 and along < inner + CONFIG.RoadReach and math.abs(lateral) < half then
			return true
		end
	end
	return false
end

local function segmentMinRadius(a, b)
	local dx, dz = b.X - a.X, b.Z - a.Z
	local len2 = dx * dx + dz * dz
	local t = 0
	if len2 > 0 then
		t = math.clamp(-(a.X * dx + a.Z * dz) / len2, 0, 1)
	end
	local px, pz = a.X + dx * t, a.Z + dz * t
	return math.sqrt(px * px + pz * pz)
end

local function onBall(R, x, y)
	return -math.sqrt(math.max(0.05 * R, R * R - x * x - y * y))
end

local function legsAndArms(model, root, legLen, hipGap, shoulderY, armLen, bodyColor, bootColor, K, jointList)
	local Ball = Enum.PartType.Ball

	local function part(name, size, color, material, collide)
		local p = Instance.new("Part")
		p.Name = name
		Shapes.Apply(p, Ball, size)
		p.Color = color
		p.Material = material
		p.CanCollide = collide or false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local function joint(p0, p1, c0, c1)
		c1 = c1 or CFrame.new()
		p1.CFrame = p0.CFrame * c0 * c1:Inverse()
		local m = Instance.new("Motor6D")
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = c0
		m.C1 = c1
		m.Parent = p0
		return m
	end

	local legDia = 0.62 * K
	local footR = 0.55 * K

	local legs = {}
	for i, sx in ipairs({-1, 1}) do
		local leg = part("Leg", Vector3.new(legDia, legLen, legDia), tint(bodyColor, -0.04), Enum.Material.SmoothPlastic)
		local c0 = CFrame.new(sx * hipGap / 2, legLen, 0)
		local c1 = CFrame.new(0, legLen / 2, 0)
		legs[i] = {joint = joint(root, leg, c0, c1), base = c0, sx = sx}

		local foot = part("Foot", Vector3.new(footR * 1.7, footR, footR * 1.9), bootColor, Enum.Material.Leather)
		joint(leg, foot, CFrame.new(0, -legLen / 2, 0.12 * K), CFrame.new(0, 0, -0.1 * K))
	end

	local armDia = 0.5 * K
	local handR = 0.42 * K

	local arms = {}
	for _, sx in ipairs({-1, 1}) do
		local arm = part("Arm", Vector3.new(armDia, armLen, armDia), bodyColor, Enum.Material.SmoothPlastic)
		local c0 = CFrame.new(sx * (hipGap / 2 + 0.15 * K), shoulderY, 0) * CFrame.Angles(0, 0, sx * math.rad(18))
		local c1 = CFrame.new(0, armLen / 2, 0)
		arms[#arms + 1] = {joint = joint(root, arm, c0, c1), base = c0, sx = sx}

		local hand = part("Hand", Vector3.new(handR, handR, handR), bodyColor, Enum.Material.SmoothPlastic)
		joint(arm, hand, CFrame.new(0, -armLen / 2, 0), CFrame.new())

		local shoulder = part("Shoulder", Vector3.new(armDia * 1.2, armDia * 1.2, armDia * 1.2), bodyColor, Enum.Material.SmoothPlastic)
		joint(root, shoulder, c0, CFrame.new())
	end

	jointList.legs = legs
	jointList.arms = arms
end

local function poseSimple(rig, walk, phase, t)
	local sw = math.sin(phase) * walk
	for _, l in ipairs(rig.legs) do
		l.joint.C0 = l.base * CFrame.Angles(sw * l.sx * 0.7, 0, 0)
	end
	for _, a in ipairs(rig.arms) do
		local idle = math.sin(t * 1.3 + a.sx) * 0.1
		a.joint.C0 = a.base * CFrame.Angles(-sw * a.sx * 0.5 + idle, 0, 0)
	end
	return math.abs(math.sin(phase)) * walk
end

local BUILDERS = {}

BUILDERS.Carrot = function(K)
	local model = Instance.new("Model")
	model.Name = "AngryCarrot"

	local ORANGE = Color3.fromRGB(232, 118, 40)
	local LEAF = Color3.fromRGB(70, 142, 56)
	local BOOT = Color3.fromRGB(70, 48, 30)
	local DARK = Color3.fromRGB(35, 25, 15)

	local legLen = 1.5 * K
	local bodyLen = 3.2 * K
	local topR = 0.95 * K
	local tipR = 0.16 * K

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.5, 0.2, 0.5)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.Parent = model
	model.PrimaryPart = root

	local base = legLen

	local function rod(a, b, dTop, dBot, color)
		local d = b - a
		local len = d.Magnitude
		local mid = (a + b) / 2
		local up = (math.abs(d.Unit.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
		local p = Instance.new("Part")
		p.Name = "Body"
		Shapes.Apply(p, Enum.PartType.Cylinder, Vector3.new(len, (dTop + dBot), (dTop + dBot)))
		p.CFrame = CFrame.lookAt(mid, mid + d, up) * CFrame.Angles(0, math.rad(90), 0)
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local N = 6
	for i = 0, N - 1 do
		local t0, t1 = i / N, (i + 1) / N
		local r0 = tipR + (topR - tipR) * (t0 ^ 0.7)
		local r1 = tipR + (topR - tipR) * (t1 ^ 0.7)
		local a = Vector3.new(0, base + bodyLen * t0, 0)
		local b = Vector3.new(0, base + bodyLen * t1 + 0.05 * K, 0)
		rod(a, b, r1, r0, tint(ORANGE, (i % 2 == 0) and 0.04 or -0.04))
	end

	local topY = base + bodyLen
	-- Бороздки поперёк тела: так морковь узнаётся издалека.
	for i = 1, 4 do
		local t = 0.2 + i * 0.16
		local r = tipR + (topR - tipR) * (t ^ 0.7)
		local groove = Instance.new("Part")
		groove.Name = "Groove"
		Shapes.Apply(groove, Enum.PartType.Cylinder, Vector3.new(0.08 * K, r * 2 + 0.06 * K, r * 2 + 0.06 * K))
		groove.CFrame = CFrame.new(0, base + bodyLen * t, 0) * CFrame.Angles(0, 0, math.pi / 2)
		groove.Color = tint(ORANGE, -0.18)
		groove.Material = Enum.Material.SmoothPlastic
		groove.Anchored = true
		groove.CanCollide = false
		groove.Parent = model
	end
	-- Макушка приплюснутая, а не шар: иначе морковь похожа на лампочку.
	local crown = Instance.new("Part")
	crown.Name = "Crown"
	Shapes.Apply(crown, Enum.PartType.Ball, Vector3.new(topR * 2.05, topR * 0.9, topR * 2.05))
	crown.CFrame = CFrame.new(0, topY, 0)
	crown.Color = tint(ORANGE, 0.06)
	crown.Material = Enum.Material.SmoothPlastic
	crown.Anchored = true
	crown.CanCollide = true
	crown.Parent = model

	for i = 1, 8 do
		local ang = i * (math.pi * 2 / 8) + rng:NextNumber(-0.15, 0.15)
		local leaf = Instance.new("Part")
		leaf.Name = "Leaf"
		Shapes.Apply(leaf, Enum.PartType.Ball, Vector3.new(0.4, 0.36, 2.8) * K)
		leaf.Color = LEAF
		leaf.Material = Enum.Material.Grass
		leaf.Anchored = true
		leaf.CanCollide = false
		leaf.CFrame = CFrame.new(math.cos(ang) * 0.25 * K, topY + 0.35 * K, math.sin(ang) * 0.25 * K)
			* CFrame.Angles(math.rad(rng:NextNumber(50, 65)), ang, 0)
		leaf.Parent = model
	end

	local faceY = topY - 0.1 * K
	local R = topR * 1.05
	for _, sx in ipairs({-1, 1}) do
		local ex, ey = sx * 0.4 * K, -0.05 * K
		local eye = Instance.new("Part")
		eye.Name = "Eye"
		Shapes.Apply(eye, Enum.PartType.Ball, Vector3.new(0.34, 0.34, 0.2) * K)
		eye.Color = DARK
		eye.Material = Enum.Material.SmoothPlastic
		eye.Anchored = true
		eye.CanCollide = false
		eye.CFrame = CFrame.new(ex, faceY + ey, onBall(R, ex, ey) - 0.03 * K)
			* CFrame.Angles(0, 0, sx * math.rad(10))
		eye.Parent = model

		local brow = Instance.new("Part")
		brow.Name = "Brow"
		Shapes.Apply(brow, Enum.PartType.Ball, Vector3.new(0.5, 0.14, 0.16) * K)
		brow.Color = DARK
		brow.Material = Enum.Material.SmoothPlastic
		brow.Anchored = true
		brow.CanCollide = false
		brow.CFrame = CFrame.new(ex, faceY + ey + 0.28 * K, onBall(R, ex, ey + 0.2 * K) - 0.02 * K)
			* CFrame.Angles(0, 0, sx * math.rad(28))
		brow.Parent = model
	end

	local mouth = Instance.new("Part")
	mouth.Name = "Mouth"
	Shapes.Apply(mouth, Enum.PartType.Ball, Vector3.new(0.55, 0.16, 0.16) * K)
	mouth.Color = DARK
	mouth.Material = Enum.Material.SmoothPlastic
	mouth.Anchored = true
	mouth.CanCollide = false
	mouth.CFrame = CFrame.new(0, faceY - 0.4 * K, onBall(R, 0, -0.4 * K) - 0.02 * K)
		* CFrame.Angles(0, 0, math.rad(180))
	mouth.Parent = model

	local jointList = {}
	legsAndArms(model, root, legLen, 0.8 * K, base + bodyLen * 0.28, 1.3 * K, ORANGE, BOOT, K, jointList)

	return model, jointList
end

BUILDERS.Tomato = function(K)
	local model = Instance.new("Model")
	model.Name = "AngryTomato"

	local RED = Color3.fromRGB(214, 48, 42)
	local LEAF = Color3.fromRGB(70, 142, 56)
	local BOOT = Color3.fromRGB(60, 40, 30)
	local DARK = Color3.fromRGB(35, 25, 15)

	local legLen = 1.4 * K
	local R = 1.15 * K

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.5, 0.2, 0.5)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.Parent = model
	model.PrimaryPart = root

	local bodyY = legLen + R * 0.9
	local body = Instance.new("Part")
	body.Name = "Body"
	Shapes.Apply(body, Enum.PartType.Ball, Vector3.new(R * 2, R * 1.9, R * 2))
	body.Color = RED
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = true
	body.CFrame = CFrame.new(0, bodyY, 0)
	body.Parent = model

	local shine = Instance.new("Part")
	shine.Name = "Shine"
	Shapes.Apply(shine, Enum.PartType.Ball, Vector3.new(0.45, 0.3, 0.1) * K)
	shine.Color = tint(RED, 0.35)
	shine.Material = Enum.Material.SmoothPlastic
	shine.Anchored = true
	shine.CanCollide = false
	shine.CFrame = CFrame.new(-0.5 * K, bodyY + 0.5 * K, onBall(R, -0.5 * K, 0.5 * K) - 0.04 * K)
	shine.Parent = model

	for i = 1, 5 do
		local ang = i * (math.pi * 2 / 5)
		local leaf = Instance.new("Part")
		leaf.Name = "Leaf"
		Shapes.Apply(leaf, Enum.PartType.Ball, Vector3.new(0.3, 0.24, 1.0) * K)
		leaf.Color = LEAF
		leaf.Material = Enum.Material.Grass
		leaf.Anchored = true
		leaf.CanCollide = false
		leaf.CFrame = CFrame.new(math.cos(ang) * 0.3 * K, bodyY + R * 0.98, math.sin(ang) * 0.3 * K)
			* CFrame.Angles(math.rad(60), ang, 0)
		leaf.Parent = model
	end
	local stem = Instance.new("Part")
	stem.Name = "Stem"
	Shapes.Apply(stem, Enum.PartType.Ball, Vector3.new(0.22, 0.45, 0.22) * K)
	stem.Color = LEAF
	stem.Material = Enum.Material.Grass
	stem.Anchored = true
	stem.CanCollide = false
	stem.CFrame = CFrame.new(0, bodyY + R * 1.05, 0)
	stem.Parent = model

	local faceY = bodyY - 0.15 * K
	for _, sx in ipairs({-1, 1}) do
		local ex, ey = sx * 0.42 * K, 0.1 * K
		local eye = Instance.new("Part")
		eye.Name = "Eye"
		Shapes.Apply(eye, Enum.PartType.Ball, Vector3.new(0.36, 0.36, 0.2) * K)
		eye.Color = DARK
		eye.Material = Enum.Material.SmoothPlastic
		eye.Anchored = true
		eye.CanCollide = false
		eye.CFrame = CFrame.new(ex, faceY + ey, onBall(R, ex, ey - (faceY - bodyY)) - 0.03 * K)
		eye.Parent = model

		local brow = Instance.new("Part")
		brow.Name = "Brow"
		Shapes.Apply(brow, Enum.PartType.Ball, Vector3.new(0.5, 0.14, 0.16) * K)
		brow.Color = DARK
		brow.Material = Enum.Material.SmoothPlastic
		brow.Anchored = true
		brow.CanCollide = false
		brow.CFrame = CFrame.new(ex, faceY + ey + 0.32 * K, onBall(R, ex, ey + 0.32 * K - (faceY - bodyY)) - 0.02 * K)
			* CFrame.Angles(0, 0, sx * math.rad(30))
		brow.Parent = model
	end

	local mouth = Instance.new("Part")
	mouth.Name = "Mouth"
	Shapes.Apply(mouth, Enum.PartType.Ball, Vector3.new(0.6, 0.18, 0.16) * K)
	mouth.Color = DARK
	mouth.Material = Enum.Material.SmoothPlastic
	mouth.Anchored = true
	mouth.CanCollide = false
	local my = -0.35 * K
	mouth.CFrame = CFrame.new(0, faceY + my, onBall(R, 0, my - (faceY - bodyY)) - 0.02 * K)
		* CFrame.Angles(0, 0, math.rad(180))
	mouth.Parent = model

	local jointList = {}
	legsAndArms(model, root, legLen, 0.85 * K, bodyY - R * 0.2, 1.25 * K, RED, BOOT, K, jointList)

	return model, jointList
end

BUILDERS.Pumpkin = function(K)
	local model = Instance.new("Model")
	model.Name = "Pumpkin"

	local ORANGE = Color3.fromRGB(222, 120, 34)
	local STEM = Color3.fromRGB(96, 126, 60)
	local BOOT = Color3.fromRGB(60, 44, 30)
	local GLOW = Color3.fromRGB(255, 200, 60)

	local legLen = 1.4 * K
	local Rx, Ry = 1.55 * K, 1.1 * K

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.5, 0.2, 0.5)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.Parent = model
	model.PrimaryPart = root

	local bodyY = legLen + Ry * 0.95
	local body = Instance.new("Part")
	body.Name = "Body"
	Shapes.Apply(body, Enum.PartType.Ball, Vector3.new(Rx * 2, Ry * 2, Rx * 2))
	body.Color = ORANGE
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = true
	body.CFrame = CFrame.new(0, bodyY, 0)
	body.Parent = model

	-- Глубокие тёмные дольки: главный признак тыквы.
	for i = 1, 10 do
		local ang = i * (math.pi / 5)
		local rib = Instance.new("Part")
		rib.Name = "Rib"
		Shapes.Apply(rib, Enum.PartType.Ball, Vector3.new(Rx * 0.42, Ry * 1.98, Rx * 0.75))
		rib.Color = tint(ORANGE, -0.2)
		rib.Material = Enum.Material.SmoothPlastic
		rib.Anchored = true
		rib.CanCollide = false
		rib.CFrame = CFrame.new(0, bodyY, 0) * CFrame.Angles(0, ang, 0) * CFrame.new(Rx * 0.8, 0, 0)
		rib.Parent = model
	end

	local stemA = Instance.new("Part")
	stemA.Name = "Stem"
	Shapes.Apply(stemA, Enum.PartType.Ball, Vector3.new(0.4, 0.7, 0.4) * K)
	stemA.Color = STEM
	stemA.Material = Enum.Material.Grass
	stemA.Anchored = true
	stemA.CanCollide = false
	stemA.CFrame = CFrame.new(0, bodyY + Ry * 0.95, 0)
	stemA.Parent = model
	local stemB = Instance.new("Part")
	stemB.Name = "Stem"
	Shapes.Apply(stemB, Enum.PartType.Ball, Vector3.new(0.32, 0.5, 0.32) * K)
	stemB.Color = STEM
	stemB.Material = Enum.Material.Grass
	stemB.Anchored = true
	stemB.CanCollide = false
	stemB.CFrame = CFrame.new(0.2 * K, bodyY + Ry * 1.3, 0) * CFrame.Angles(0, 0, math.rad(35))
	stemB.Parent = model

	-- Лицо фонаря-тыквы: вырезанные треугольные глаза и зубастый рот, светятся изнутри.
	local faceZ = -Rx * 0.98
	local function carved(name, size, cf)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = GLOW
		p.Material = Enum.Material.Neon
		p.Anchored = true
		p.CanCollide = false
		p.Parent = model
		return p
	end
	for _, sx in ipairs({-1, 1}) do
		-- Ромб, повёрнутый на 45°, читается как вырезанный треугольник.
		carved("Eye", Vector3.new(0.48, 0.48, 0.15) * K,
			CFrame.new(sx * 0.5 * K, bodyY + 0.22 * K, faceZ) * CFrame.Angles(0, 0, math.rad(45)))
		carved("Brow", Vector3.new(0.5, 0.12, 0.16) * K,
			CFrame.new(sx * 0.5 * K, bodyY + 0.6 * K, faceZ - 0.02 * K) * CFrame.Angles(0, 0, sx * math.rad(25))).Color = tint(ORANGE, -0.35)
	end
	carved("Nose", Vector3.new(0.26, 0.26, 0.15) * K, CFrame.new(0, bodyY - 0.05 * K, faceZ) * CFrame.Angles(0, 0, math.rad(45)))
	carved("Mouth", Vector3.new(1.3, 0.34, 0.15) * K, CFrame.new(0, bodyY - 0.45 * K, faceZ + 0.04 * K))
	for i = -2, 2 do
		local tooth = carved("Tooth", Vector3.new(0.18, 0.18, 0.17) * K,
			CFrame.new(i * 0.26 * K, bodyY - 0.45 * K + ((i % 2 == 0) and 0.13 or -0.13) * K, faceZ - 0.01 * K) * CFrame.Angles(0, 0, math.rad(45)))
		tooth.Color = ORANGE
		tooth.Material = Enum.Material.SmoothPlastic
	end
	local glowLight = Instance.new("PointLight")
	glowLight.Color = GLOW
	glowLight.Range = 9
	glowLight.Brightness = 1.2
	glowLight.Parent = body

	local jointList = {}
	legsAndArms(model, root, legLen, 0.9 * K, bodyY - Ry * 0.15, 1.25 * K, ORANGE, BOOT, K, jointList)

	return model, jointList
end

-- Общие детали для лесных мобов: закреплённая часть без столкновений.
local function mobPart(model, name, shape, size, cf, color, material, collide)
	local p = Instance.new("Part")
	p.Name = name
	Shapes.Apply(p, shape, size)
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = collide or false
	p.CFrame = cf
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function mobRoot(model)
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.5, 0.2, 0.5)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.Parent = model
	model.PrimaryPart = root
	return root
end

-- Злое лицо: тёмные глаза-угольки, сдвинутые брови, рот скобкой вниз.
local function angryFace(model, center, K, glow)
	local DARK = Color3.fromRGB(30, 20, 15)
	for _, sx in ipairs({-1, 1}) do
		local eyePos = center + Vector3.new(sx * 0.38 * K, 0.12 * K, 0)
		mobPart(model, "Eye", Enum.PartType.Ball, Vector3.new(0.34, 0.3, 0.18) * K, CFrame.new(eyePos),
			glow or DARK, glow and Enum.Material.Neon or Enum.Material.SmoothPlastic)
		mobPart(model, "Brow", Enum.PartType.Block, Vector3.new(0.5, 0.12, 0.12) * K,
			CFrame.new(eyePos + Vector3.new(0, 0.28 * K, -0.02 * K)) * CFrame.Angles(0, 0, sx * math.rad(28)), DARK)
	end
	for i = -2, 2 do
		local y = -0.3 * K - (i * i) * 0.03 * K
		mobPart(model, "Mouth", Enum.PartType.Ball, Vector3.new(0.12, 0.12, 0.08) * K,
			CFrame.new(center + Vector3.new(i * 0.11 * K, y + 0.12 * K, 0)), DARK)
	end
end

-- Злой гриб леса: тёмно-фиолетовая шляпка с ядовитыми пятнами.
BUILDERS.Mushroom = function(K)
	local model = Instance.new("Model")
	model.Name = "AngryMushroom"
	local STEM = Color3.fromRGB(196, 180, 160)
	local CAP = Color3.fromRGB(96, 40, 110)
	local SPOT = Color3.fromRGB(150, 230, 90)
	local BOOT = Color3.fromRGB(50, 36, 30)

	local root = mobRoot(model)
	local legLen = 1.2 * K
	local stemH = 1.6 * K
	local stemY = legLen + stemH / 2
	mobPart(model, "Body", Enum.PartType.Cylinder, Vector3.new(stemH, 1.5 * K, 1.5 * K),
		CFrame.new(0, stemY, 0) * CFrame.Angles(0, 0, math.pi / 2), STEM, Enum.Material.SmoothPlastic, true)
	local capY = legLen + stemH + 0.35 * K
	-- Большая шляпка-купол, под ней светлые пластинки, на ножке юбочка.
	mobPart(model, "Cap", Enum.PartType.Ball, Vector3.new(3.6, 2.0, 3.6) * K, CFrame.new(0, capY + 0.2 * K, 0), CAP)
	mobPart(model, "Gills", Enum.PartType.Cylinder, Vector3.new(0.15 * K, 3.2 * K, 3.2 * K),
		CFrame.new(0, capY - 0.55 * K, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(205, 175, 190))
	mobPart(model, "Ring", Enum.PartType.Cylinder, Vector3.new(0.25 * K, 1.75 * K, 1.75 * K),
		CFrame.new(0, capY - 0.95 * K, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(225, 210, 190))
	for i = 1, 9 do
		local a = i * math.pi * 2 / 9 + (i % 2) * 0.3
		local r = (i % 3 == 0) and 0.45 or 1.15
		mobPart(model, "Spot", Enum.PartType.Ball, Vector3.new(0.55, 0.22, 0.55) * K,
			CFrame.new(math.cos(a) * r * K, capY + (r < 1 and 1.15 or 0.85) * K, math.sin(a) * r * K), SPOT, Enum.Material.Neon)
	end
	angryFace(model, Vector3.new(0, stemY, -0.76 * K), K)

	local jointList = {}
	legsAndArms(model, root, legLen, 0.8 * K, stemY + 0.2 * K, 1.1 * K, STEM, BOOT, K, jointList)
	return model, jointList
end

-- Злой пень леса: кора, торчащие сучья, светящиеся жёлтые глаза.
BUILDERS.Stump = function(K)
	local model = Instance.new("Model")
	model.Name = "AngryStump"
	local BARK = Color3.fromRGB(84, 58, 40)
	local TOP = Color3.fromRGB(150, 116, 80)
	local BOOT = Color3.fromRGB(40, 30, 24)

	local root = mobRoot(model)
	local legLen = 1.1 * K
	local h = 2.2 * K
	local bodyY = legLen + h / 2
	mobPart(model, "Body", Enum.PartType.Cylinder, Vector3.new(h, 2.3 * K, 2.3 * K),
		CFrame.new(0, bodyY, 0) * CFrame.Angles(0, 0, math.pi / 2), BARK, Enum.Material.Wood, true)
	mobPart(model, "Top", Enum.PartType.Cylinder, Vector3.new(0.1, 2.1 * K, 2.1 * K),
		CFrame.new(0, legLen + h + 0.02, 0) * CFrame.Angles(0, 0, math.pi / 2), TOP, Enum.Material.Wood)
	for _, sx in ipairs({-1, 1}) do
		mobPart(model, "Branch", Enum.PartType.Cylinder, Vector3.new(1.2 * K, 0.3 * K, 0.3 * K),
			CFrame.new(sx * 0.9 * K, legLen + h + 0.4 * K, 0.3 * K) * CFrame.Angles(0, 0, math.pi / 2 - sx * 0.6), BARK, Enum.Material.Wood)
	end
	-- Годовые кольца на срезе, рёбра коры по кругу, рваный край сверху, гриб-трутовик сбоку.
	for i, r in ipairs({ 1.5, 0.9, 0.4 }) do
		mobPart(model, "TreeRing", Enum.PartType.Cylinder, Vector3.new(0.12, r * K, r * K),
			CFrame.new(0, legLen + h + 0.04 + i * 0.01, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(120, 88, 58), Enum.Material.Wood)
	end
	for i = 2, 8 do -- спереди (i = 0, 1, 9) рёбер нет: там лицо
		local a = i * math.pi / 5
		mobPart(model, "BarkRidge", Enum.PartType.Block, Vector3.new(0.35 * K, h * 0.95, 0.3 * K),
			CFrame.new(0, bodyY, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -1.12 * K), Color3.fromRGB(64, 44, 30), Enum.Material.Wood)
	end
	for i = 0, 5 do
		local a = i * math.pi / 3 + 0.2
		mobPart(model, "Splinter", Enum.PartType.Block, Vector3.new(0.4 * K, (0.4 + (i % 3) * 0.25) * K, 0.3 * K),
			CFrame.new(0, legLen + h + 0.15 * K, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -1.0 * K), BARK, Enum.Material.Wood)
	end
	mobPart(model, "Fungus", Enum.PartType.Ball, Vector3.new(1.0, 0.3, 0.7) * K,
		CFrame.new(1.15 * K, bodyY + 0.3 * K, 0.3 * K), Color3.fromRGB(200, 150, 80))
	angryFace(model, Vector3.new(0, bodyY + 0.1 * K, -1.16 * K), K, Color3.fromRGB(255, 210, 60))

	local jointList = {}
	legsAndArms(model, root, legLen, 1.0 * K, bodyY, 1.2 * K, BARK, BOOT, K, jointList)
	return model, jointList
end

local POSERS = {Carrot = poseSimple, Tomato = poseSimple, Pumpkin = poseSimple, Mushroom = poseSimple, Stump = poseSimple}

local function spawnMob(def)
	local build = BUILDERS[def.Builder]
	local pose = POSERS[def.Builder]

	local inner = mapFolder:WaitForChild(def.InnerZone).Size.Y / 2
	local outer = mapFolder:WaitForChild(def.Zone).Size.Y / 2
	local minR = inner + CONFIG.ZoneMargin
	local maxR = outer - CONFIG.ZoneMargin

	local K = def.Scale
	local bodyR = def.Radius
	local bodyH = def.Height

	local function freeSpot(x, z)
		local r = math.sqrt(x * x + z * z)
		if r < minR or r > maxR then return nil end
		if nearRoad(x, z, bodyR, inner) then return nil end
		local gy, n = groundAt(x, z)
		if not gy or n.Y < 0.75 then return nil end
		if #Workspace:GetPartBoundsInRadius(Vector3.new(x, gy + bodyH, z), bodyR, overlapParams) > 0 then
			return nil
		end
		return gy
	end

	local function pathClear(fromX, fromZ, fromY, to)
		local a = Vector3.new(fromX, fromY + bodyH, fromZ)
		local b = Vector3.new(to.X, to.Y + bodyH, to.Z)
		return Workspace:Spherecast(a, bodyR, b - a, obstacleParams) == nil
	end

	local function pickTarget(pos, y)
		for _ = 1, 20 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local dist = rng:NextNumber(def.MoveMin, def.MoveMax)
			local x, z = pos.X + math.cos(ang) * dist, pos.Z + math.sin(ang) * dist
			local gy = freeSpot(x, z)
			if gy then
				local to = Vector3.new(x, gy, z)
				if segmentMinRadius(pos, to) >= minR and pathClear(pos.X, pos.Z, y, to) then
					return to
				end
			end
		end
		return nil
	end

	local start
	for _ = 1, 200 do
		local r = rng:NextNumber(minR + 4, maxR - 4)
		local th = rng:NextNumber(0, math.pi * 2)
		local x, z = math.cos(th) * r, math.sin(th) * r
		local gy = freeSpot(x, z)
		if gy then
			start = Vector3.new(x, gy, z)
			break
		end
	end
	if not start then
		local x = (minR + maxR) / 2
		start = Vector3.new(x, groundAt(x, 0) or 0.5, 0)
	end

	local model, rig = build(K)
	model.Name = def.Name
	model:SetAttribute("MobType", def.Name)
	model:SetAttribute("Label", def.Label)
	model:SetAttribute("Zone", def.Zone)
	model:SetAttribute("Loot", def.Loot)
	model:SetAttribute("State", "Idle")
	model:SetAttribute("Stunned", false)
	model:SetAttribute("Angry", false)
	model:SetAttribute("Enraged", false)

	local pos = Vector3.new(start.X, 0, start.Z)
	local y = start.Y
	local yaw = rng:NextNumber(0, math.pi * 2)

	local state = "Idle"
	local idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax) * 0.5
	local target = nil
	local walkTime, maxWalk = 0, 0
	local walk, phase, t = 0, 0, 0
	local sleep = 0
	local teleportSeen = model:GetAttribute("TeleportRequest") or 0

	model:PivotTo(CFrame.new(pos.X, y, pos.Z) * CFrame.Angles(0, yaw, 0))
	model.Parent = mobsFolder

	local conn
	conn = RunService.Heartbeat:Connect(function(dt)
		-- Моба доставили в безопасную зону или его заменила волна: перестаём его двигать.
		if not model.Parent then
			conn:Disconnect()
			return
		end
		dt = math.min(dt, 0.1)
		t += dt
		local moving, turning = false, false

		local reqId = model:GetAttribute("TeleportRequest")
		if reqId and reqId ~= teleportSeen then
			teleportSeen = reqId
			local tx, ty, tz = model:GetAttribute("TeleportX"), model:GetAttribute("TeleportY"), model:GetAttribute("TeleportZ")
			if tx then
				pos = Vector3.new(tx, 0, tz)
				y = ty or y
				state = "Idle"
				idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax)
				model:SetAttribute("State", "Idle")
			end
		end

		if not model:GetAttribute("Stunned") then
			if model:GetAttribute("Angry") and _G.Combat then
				local targetPlayer = _G.Combat.GetChaseTarget(model)
				local hrp = targetPlayer and targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart")
				if hrp then
					-- Золотая приманка спутника: моб бежит к тыкве, а не к игроку.
					-- Болото спутника: моб в луже медленнее.
					local nowTime = Workspace:GetServerTimeNow()
					local lured = (model:GetAttribute("LureUntil") or 0) > nowTime
					local tx, tz = hrp.Position.X, hrp.Position.Z
					if lured then
						tx, tz = model:GetAttribute("LureX") or tx, model:GetAttribute("LureZ") or tz
					end
					local dx, dz = tx - pos.X, tz - pos.Z
					local dist = math.sqrt(dx * dx + dz * dz)

					if model:GetAttribute("Enraged") then
						local snap = model:GetAttribute("EnrageSnap") or 12
						if dist <= snap then
							model:SetAttribute("Enraged", false)
						end
					end

					local desired = math.atan2(-dx, -dz)
					local diff = angleDiff(yaw, desired)
					local stepTurn = def.TurnSpeed * 1.6 * dt
					yaw += math.clamp(diff, -stepTurn, stepTurn)
					local speed = model:GetAttribute("Enraged") and (model:GetAttribute("EnrageSpeed") or def.WalkSpeed)
						or (model:GetAttribute("ChaseSpeed") or def.WalkSpeed)
					if (model:GetAttribute("SlowUntil") or 0) > nowTime then
						speed *= model:GetAttribute("SlowMult") or 1
					end
					if math.abs(diff) < 0.7 then
						local move = math.min(speed * dt, dist)
						pos += Vector3.new(dx, 0, dz) / math.max(dist, 0.001) * move
						phase += move / (2.4 * K) * math.pi * 2
						moving = true
					else
						turning = true
						phase += dt * 4
					end
					if not lured and dist < _G.Combat.CatchRadius then
						_G.Combat.Caught(model, targetPlayer)
					end
				end
			elseif state == "Idle" then
				idleLeft -= dt
				if idleLeft <= 0 then
					local to = pickTarget(pos, y)
					if to then
						target = to
						state = "Walk"
						walkTime = 0
						maxWalk = (to - Vector3.new(pos.X, to.Y, pos.Z)).Magnitude / def.WalkSpeed * 3 + 3
						model:SetAttribute("State", "Walk")
					else
						idleLeft = rng:NextNumber(1.5, 3)
					end
				end
			else
				walkTime += dt
				local dx, dz = target.X - pos.X, target.Z - pos.Z
				local dist = math.sqrt(dx * dx + dz * dz)
				if dist < 1.2 or walkTime > maxWalk then
					state = "Idle"
					idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax)
					model:SetAttribute("State", "Idle")
				else
					local desired = math.atan2(-dx, -dz)
					local diff = angleDiff(yaw, desired)
					local stepTurn = def.TurnSpeed * dt
					yaw += math.clamp(diff, -stepTurn, stepTurn)
					if math.abs(diff) < 0.6 then
						local move = math.min(def.WalkSpeed * dt, dist)
						pos += Vector3.new(dx, 0, dz) / dist * move
						phase += move / (2.2 * K) * math.pi * 2
						moving = true
					else
						turning = true
						phase += dt * 4
					end
				end
			end
		end

		local r = math.sqrt(pos.X * pos.X + pos.Z * pos.Z)
		local isChasing = model:GetAttribute("Angry")
		if isChasing then
			if r > 0 and r < minR then
				pos = Vector3.new(pos.X / r * minR, 0, pos.Z / r * minR)
			end
		else
			if r > 0 and (r < minR or r > maxR) then
				local c = math.clamp(r, minR, maxR)
				pos = Vector3.new(pos.X / r * c, 0, pos.Z / r * c)
			end
		end

		local gy = groundAt(pos.X, pos.Z)
		if gy then
			y += (gy - y) * math.min(1, dt * 12)
		end

		local walkTarget = moving and 1 or (turning and 0.4 or 0)
		walk += (walkTarget - walk) * math.min(1, dt * 7)

		-- Сон от транквилизатора: моб плавно заваливается на бок и лежит, пока не проснётся.
		local sleepTarget = (model:GetAttribute("Stunned") and model:GetAttribute("StunKind") == "Tranq") and 1 or 0
		sleep += (sleepTarget - sleep) * math.min(1, dt * 3)
		if sleep > 0.02 then
			walk = 0
		end
		local bob = pose(rig, walk, phase, t)
		model:PivotTo(CFrame.new(pos.X, y + bob * 0.2 * K + sleep * bodyR * 0.8, pos.Z) * CFrame.Angles(0, yaw, 0)
			* CFrame.Angles(0, 0, sleep * math.rad(80)))
	end)
end

-- Сначала мобы огорода, потом, когда лес достроен, мобы леса.
local forestReady = false
local function waitForest()
	if forestReady then return end
	local forest = mapFolder:WaitForChild("Forest")
	forest:WaitForChild("Ready")
	obstacleParams.FilterDescendantsInstances = {garden, forest}
	overlapParams.FilterDescendantsInstances = {garden, forest, mobsFolder}
	forestReady = true
end

-- Моб занят игроком (оглушён, гонится, в ярости): волна его не трогает, пусть погоня закончится.
local function engaged(model)
	return model:GetAttribute("Stunned") or model:GetAttribute("Angry") or model:GetAttribute("Enraged")
end

-- Волна: спокойные мобы исчезают, на каждое свободное место новый моб приходит с шансом SpawnChance.
local function wave()
	for _, def in ipairs(CONFIG.Mobs) do
		if def.Zone ~= "Zone1" then
			waitForest()
		end
		local kept = 0
		for _, model in ipairs(mobsFolder:GetChildren()) do
			if model.Name == def.Name then
				if engaged(model) then
					kept += 1
				else
					model:Destroy()
				end
			end
		end
		for _ = 1, def.Count - kept do
			if rng:NextNumber() < def.SpawnChance then
				spawnMob(def)
				task.wait()
			end
		end
	end
end

wave()
game:GetService("ServerStorage"):WaitForChild("MobWave").Event:Connect(wave)
