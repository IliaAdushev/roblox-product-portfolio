--!strict
-- Карта MVP: тренировочный лагерь. Земля из Terrain, постройки из простых деталей.
-- Раскладка (студы):
--   лагерь и точка появления: z = +40
--   ряд 1 (z = 0): манекены с броней 0..3
--   ряд 2 (z = -22): парирующий, атакующий, чамбер-манекен, бегающий
--   стена для проверки отскока: x = 34
--   стойка с оружием: x = -30, z = 24
--   арена с дуэлянтами: центр (0, 0, -78), радиус 26

local Map = {}

Map.Spawn = CFrame.new(0, 4, 44)
Map.ArenaCenter = Vector3.new(0, 0, -78)
Map.ArenaRadius = 26
Map.Rows = {
	Armor = { z = 0, xs = { -18, -6, 6, 18 } },
	Special = { z = -22, xs = { -21, -7, 7, 21 } },
}
Map.WeaponRack = CFrame.new(-34, 0, 22) * CFrame.Angles(0, math.rad(90), 0)
Map.Wall = CFrame.new(36, 0, -8) * CFrame.Angles(0, math.rad(90), 0)

local WOOD = Color3.fromRGB(110, 78, 50)
local WOOD_DARK = Color3.fromRGB(78, 54, 36)
local PLASTER = Color3.fromRGB(214, 202, 176)
local THATCH = Color3.fromRGB(186, 158, 96)
local STONE = Color3.fromRGB(128, 126, 120)
local PINE = Color3.fromRGB(46, 74, 44)
local PINE_DARK = Color3.fromRGB(34, 58, 36)

local root: Folder

local function part(props: { [string]: any }, parent: Instance?): BasePart
	local className = props.ClassName or "Part"
	local p = Instance.new(className) :: BasePart
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		if k ~= "ClassName" then
			(p :: any)[k] = v
		end
	end
	p.Parent = parent or root
	return p
end

local function cylinder(cf: CFrame, length: number, diameter: number, color: Color3, material: Enum.Material, parent: Instance?): BasePart
	return part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(length, diameter, diameter),
		CFrame = cf * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material,
	}, parent)
end

-- Ель: ствол и три яруса "пирамид" из клиньев.
local function pine(pos: Vector3, scale: number, parent: Instance)
	local m = Instance.new("Model")
	m.Name = "Pine"
	local h = 22 * scale
	cylinder(CFrame.new(pos + Vector3.new(0, h * 0.3, 0)), h * 0.6, 1.3 * scale, WOOD_DARK, Enum.Material.Wood, m)
	for tier = 0, 3 do
		local w = (12 - tier * 2.6) * scale
		local th = 7 * scale
		local y = pos.Y + h * 0.18 + tier * 4.6 * scale
		local color = if tier % 2 == 0 then PINE else PINE_DARK
		for k = 0, 3 do
			part({
				ClassName = "WedgePart",
				Size = Vector3.new(w, th, w / 2),
				CFrame = CFrame.new(pos.X, y + th / 2, pos.Z) * CFrame.Angles(0, math.rad(k * 90 + tier * 20), 0) * CFrame.new(0, 0, -w / 4),
				Color = color,
				Material = Enum.Material.Grass,
				CastShadow = true,
			}, m)
		end
	end
	m.Parent = parent
end

-- Дом с соломенной крышей.
local function house(cf: CFrame, w: number, d: number, parent: Instance)
	local m = Instance.new("Model")
	m.Name = "House"
	local wallH = 9
	-- каменный цоколь
	part({ Size = Vector3.new(w + 0.6, 1.6, d + 0.6), CFrame = cf * CFrame.new(0, 0.8, 0), Color = STONE, Material = Enum.Material.Cobblestone }, m)
	-- стены (мазанка) и брёвна каркаса
	part({ Size = Vector3.new(w, wallH, d), CFrame = cf * CFrame.new(0, 1.6 + wallH / 2, 0), Color = PLASTER, Material = Enum.Material.Plaster }, m)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part({ Size = Vector3.new(0.9, wallH, 0.9), CFrame = cf * CFrame.new(sx * (w / 2), 1.6 + wallH / 2, sz * (d / 2)), Color = WOOD_DARK, Material = Enum.Material.Wood }, m)
		end
	end
	for _, sz in { -1, 1 } do
		part({ Size = Vector3.new(w + 0.4, 0.8, 0.5), CFrame = cf * CFrame.new(0, 1.6 + wallH, sz * (d / 2 + 0.1)), Color = WOOD_DARK, Material = Enum.Material.Wood }, m)
		part({ Size = Vector3.new(w + 0.4, 0.6, 0.5), CFrame = cf * CFrame.new(0, 1.6 + wallH * 0.5, sz * (d / 2 + 0.1)), Color = WOOD_DARK, Material = Enum.Material.Wood }, m)
	end
	-- дверь
	part({ Size = Vector3.new(3.2, 6, 0.4), CFrame = cf * CFrame.new(0, 1.6 + 3, -d / 2 - 0.15), Color = WOOD, Material = Enum.Material.WoodPlanks }, m)
	-- крыша: два ската
	local roofH = 7
	local over = 1.5
	for _, s in { -1, 1 } do
		part({
			ClassName = "WedgePart",
			Size = Vector3.new(w + over * 2, roofH, d / 2 + over),
			CFrame = cf * CFrame.new(0, 1.6 + wallH + roofH / 2, s * (d / 4 + over / 2)) * CFrame.Angles(0, if s > 0 then 0 else math.rad(180), 0),
			Color = THATCH,
			Material = Enum.Material.Grass,
		}, m)
	end
	m.Parent = parent
end

-- Частокол вдоль отрезка.
local function palisade(a: Vector3, b: Vector3, parent: Instance)
	local dir = (b - a)
	local n = math.floor(dir.Magnitude / 1.5)
	for i = 0, n do
		local p = a + dir * (i / math.max(n, 1))
		local h = 8 + (i % 3) * 0.6
		cylinder(CFrame.new(p + Vector3.new(0, h / 2 - 0.5, 0)), h, 1.4, WOOD, Enum.Material.Wood, parent)
		part({
			ClassName = "WedgePart",
			Size = Vector3.new(1.3, 1.2, 0.7),
			CFrame = CFrame.new(p + Vector3.new(0, h - 0.5 + 0.6, 0)) * CFrame.Angles(0, math.rad(i * 37), 0),
			Color = WOOD,
			Material = Enum.Material.Wood,
		}, parent)
	end
	-- поперечина
	local mid = (a + b) / 2 + Vector3.new(0, 4, 0)
	part({
		Size = Vector3.new(0.6, 0.6, dir.Magnitude),
		CFrame = CFrame.lookAt(mid, mid + dir) * CFrame.new(0, 0, 0),
		Color = WOOD_DARK,
		Material = Enum.Material.Wood,
	}, parent)
end

-- Знамя на шесте.
local function banner(pos: Vector3, color: Color3, parent: Instance)
	cylinder(CFrame.new(pos + Vector3.new(0, 9, 0)), 18, 0.4, WOOD_DARK, Enum.Material.Wood, parent)
	part({ Size = Vector3.new(3.4, 0.25, 0.25), CFrame = CFrame.new(pos + Vector3.new(0, 17.4, 0)), Color = WOOD_DARK, Material = Enum.Material.Wood }, parent)
	part({ Size = Vector3.new(3.2, 6, 0.1), CFrame = CFrame.new(pos + Vector3.new(0, 14.2, 0)), Color = color, Material = Enum.Material.Fabric }, parent)
end

-- Табличка над чем-либо.
function Map.sign(pos: Vector3, text: string, parent: Instance?)
	local post = part({ Size = Vector3.new(0.5, 5, 0.5), CFrame = CFrame.new(pos + Vector3.new(0, 2.5, 0)), Color = WOOD_DARK, Material = Enum.Material.Wood }, parent)
	local board = part({ Size = Vector3.new(7, 2.2, 0.35), CFrame = CFrame.new(pos + Vector3.new(0, 5.4, 0)), Color = WOOD, Material = Enum.Material.WoodPlanks }, parent)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.PixelsPerStud = 40
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = text
		label.TextScaled = true
		label.Font = Enum.Font.Fantasy
		label.TextColor3 = Color3.fromRGB(40, 26, 14)
		label.Parent = gui
		gui.Parent = board
	end
	post:SetAttribute("NoBounce", true)
	board:SetAttribute("NoBounce", true)
end

local function terrain()
	local t = workspace.Terrain
	t:Clear()
	t:FillBlock(CFrame.new(0, -6, -20), Vector3.new(640, 12, 640), Enum.Material.Grass)
	-- внутри лагеря трава без высоких стеблей (у Grass их не выключить из скрипта), иначе не видно ног
	t:FillBlock(CFrame.new(0, -2, -20), Vector3.new(120, 4, 210), Enum.Material.LeafyGrass)
	-- утоптанная земля в лагере и на площадке
	t:FillBlock(CFrame.new(0, -2, 8), Vector3.new(76, 4, 84), Enum.Material.Ground)
	t:FillBlock(CFrame.new(0, -2, 50), Vector3.new(30, 4, 26), Enum.Material.Ground)
	-- песок арены
	t:FillCylinder(CFrame.new(Map.ArenaCenter + Vector3.new(0, -2, 0)), 4, Map.ArenaRadius, Enum.Material.Sand)
	-- холмы по краям
	for i = 1, 14 do
		local a = i / 14 * math.pi * 2
		local r = 170 + (i % 3) * 30
		local c = Vector3.new(math.cos(a) * r, -8, math.sin(a) * r - 20)
		t:FillBall(c, 40 + (i % 4) * 10, Enum.Material.Grass)
	end
	t:FillBlock(CFrame.new(0, -12, -20), Vector3.new(640, 2, 640), Enum.Material.Rock)
end

function Map.build(): Folder
	local existing = workspace:FindFirstChild("Map")
	if existing then
		existing:Destroy()
	end
	root = Instance.new("Folder")
	root.Name = "Map"
	root.Parent = workspace

	terrain()

	local decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = root

	-- частокол вокруг площадки (с воротами к арене)
	local x0, x1, z0, z1 = -44, 44, -50, 64
	palisade(Vector3.new(x0, 0, z1), Vector3.new(x1, 0, z1), decor)
	palisade(Vector3.new(x0, 0, z0), Vector3.new(x0, 0, z1), decor)
	palisade(Vector3.new(x1, 0, z0), Vector3.new(x1, 0, z1), decor)
	palisade(Vector3.new(x0, 0, z0), Vector3.new(-8, 0, z0), decor)
	palisade(Vector3.new(8, 0, z0), Vector3.new(x1, 0, z0), decor)

	-- арена: кольцо из кольев
	local arena = Instance.new("Folder")
	arena.Name = "Arena"
	arena.Parent = root
	for i = 0, 35 do
		local a = i / 36 * math.pi * 2
		if math.abs(math.sin(a / 2)) > 0.09 then -- проход со стороны лагеря
			local p = Map.ArenaCenter + Vector3.new(math.sin(a) * Map.ArenaRadius, 0, math.cos(a) * Map.ArenaRadius)
			cylinder(CFrame.new(p + Vector3.new(0, 2, 0)), 4, 0.9, WOOD, Enum.Material.Wood, arena)
		end
	end
	for _, side in { -1, 1 } do
		banner(Map.ArenaCenter + Vector3.new(side * 8, 0, Map.ArenaRadius + 3), if side < 0 then Color3.fromRGB(150, 30, 30) else Color3.fromRGB(30, 50, 140), arena)
	end

	-- стена для проверки отскока клинка
	local wall = part({
		Size = Vector3.new(16, 10, 2.5),
		CFrame = Map.Wall * CFrame.new(0, 5, 0),
		Color = STONE,
		Material = Enum.Material.Cobblestone,
	})
	wall.Name = "BounceWall"
	Map.sign(Map.Wall.Position + Map.Wall.LookVector * -4 + Vector3.new(0, 0, 6), "Стена: удар в неё отскакивает")

	-- дома и знамёна в лагере
	house(CFrame.new(-24, 0, 50) * CFrame.Angles(0, math.rad(90), 0), 14, 10, decor)
	house(CFrame.new(26, 0, 52) * CFrame.Angles(0, math.rad(-90), 0), 12, 10, decor)
	banner(Vector3.new(-10, 0, 58), Color3.fromRGB(150, 30, 30), decor)
	banner(Vector3.new(10, 0, 58), Color3.fromRGB(30, 50, 140), decor)

	-- стойка для оружия
	local rack = part({ Size = Vector3.new(22, 0.6, 1), CFrame = Map.WeaponRack * CFrame.new(0, 3.5, 0), Color = WOOD, Material = Enum.Material.Wood })
	rack.Name = "WeaponRack"
	for _, sx in { -11, 11 } do
		part({ Size = Vector3.new(0.8, 4, 0.8), CFrame = Map.WeaponRack * CFrame.new(sx, 2, 0), Color = WOOD_DARK, Material = Enum.Material.Wood })
	end
	Map.sign((Map.WeaponRack * CFrame.new(0, 0, -4)).Position + Vector3.new(0, 0.5, 0), "Оружейная (E: взять)")

	-- лес вокруг
	local rng = Random.new(7)
	for _ = 1, 70 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(80, 160)
		local p = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r - 20)
		pine(p, rng:NextNumber(0.8, 1.35), decor)
	end
	-- пара деревьев внутри лагеря для красоты
	pine(Vector3.new(-38, 0, 34), 0.9, decor)
	pine(Vector3.new(38, 0, 30), 1.0, decor)

	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 0.4, 8)
	spawn.CFrame = Map.Spawn * CFrame.new(0, -3.8, 0)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Enabled = false
	spawn.Parent = root
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end

	return root
end

return Map
