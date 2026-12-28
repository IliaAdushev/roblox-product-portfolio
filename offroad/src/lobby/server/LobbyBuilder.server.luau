--!strict
-- Лобби-кемп (launch-plan.md 2): лесная поляна, палатки, столики для пикника, пледы, костёр,
-- гирлянды, пара машин у края. Навес-гараж, прицеп с кейсами, доска рекордов, табличка прогноза
-- погоды на горе, 4 кружка-очереди у выезда. Всё из простых деталей (модели Forge в конце).
-- Строится при запуске, если в Workspace нет папки "Lobby".

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

if workspace:FindFirstChild("Lobby") then
	workspace:SetAttribute("LobbyReady", true)
	return
end

local Builder = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Vehicle"):WaitForChild("Builder"))
local VehiclesConfig = require(ReplicatedStorage.Shared.Config.Vehicles)

local terrain = workspace.Terrain
-- общие текстуры земли и камня (shared/Assets, материалы из src/materials)
require(ReplicatedStorage.Shared.Assets).applyTerrain()
local base = workspace:FindFirstChild("Baseplate")
if base then
	base:Destroy()
end

local folder = Instance.new("Folder")
folder.Name = "Lobby"
folder.Parent = workspace

local rng = Random.new(2026)
local CLEARING = 130 -- радиус поляны

-- земля: поляна, вокруг лес, выезд (грунтовка) на север
terrain:FillBlock(CFrame.new(0, -10, 0), Vector3.new(900, 20, 900), Enum.Material.Ground)
terrain:FillBlock(CFrame.new(0, -1, 0), Vector3.new(900, 2, 900), Enum.Material.LeafyGrass)
terrain:FillCylinder(CFrame.new(0, -1, 0), 2, CLEARING, Enum.Material.Grass)
terrain:FillBlock(CFrame.new(0, -1, -CLEARING - 60), Vector3.new(26, 2, 160), Enum.Material.Ground)
task.wait(0.1)

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent or folder
	return p
end

local function ground(x: number, z: number): number
	local hit = workspace:Raycast(Vector3.new(x, 60, z), Vector3.new(0, -120, 0))
	return if hit then hit.Position.Y else 0
end

local function billboard(parent: BasePart, name: string, offset: number, size: Vector2): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = UDim2.fromScale(size.X / 16, size.Y / 16)
	gui.StudsOffset = Vector3.new(0, offset, 0)
	gui.MaxDistance = 160
	gui.Parent = parent
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(28, 30, 34)
	label.BackgroundTransparency = 0.2
	label.TextColor3 = Color3.fromRGB(245, 240, 228)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = ""
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = label
	return label
end

local function prompt(parent: BasePart, action: string, object: string, key: Enum.KeyCode?): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0
	p.MaxActivationDistance = 14
	p.RequiresLineOfSight = false
	if key then
		p.KeyboardKeyCode = key
	end
	p.Parent = parent
	return p
end

---------------------------------------------------------------- лес вокруг поляны
local trees = Instance.new("Folder")
trees.Name = "Trees"
trees.Parent = folder
-- общая ель (shared/Assets): та же, что на горе
local Assets = require(ReplicatedStorage.Shared.Assets)
local function tree(pos: Vector3, scale: number)
	Assets.pine(trees, pos, scale, rng)
end
for _ = 1, 260 do
	local a = rng:NextNumber(0, math.pi * 2)
	local r = rng:NextNumber(CLEARING + 8, 420)
	local x, z = math.cos(a) * r, math.sin(a) * r
	-- не на выезде
	if math.abs(x) < 22 and z < -CLEARING + 10 then
		continue
	end
	tree(Vector3.new(x, ground(x, z), z), rng:NextNumber(1.1, 1.9))
end

---------------------------------------------------------------- костёр в центре
do
	local c = Vector3.new(0, ground(0, 10), 10)
	for k = 0, 9 do
		local a = k / 10 * math.pi * 2
		part("Stone", Vector3.new(1.6, 1.1, 1.6), CFrame.new(c + Vector3.new(math.cos(a) * 3.2, 0.5, math.sin(a) * 3.2)), Color3.fromRGB(120, 118, 112), Enum.Material.Slate)
	end
	for k = 0, 2 do
		part("Log", Vector3.new(0.9, 0.9, 4.5), CFrame.new(c + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, k * math.pi / 3, math.rad(10)), Color3.fromRGB(80, 56, 38), Enum.Material.Wood)
	end
	local core = part("FireCore", Vector3.new(1, 1, 1), CFrame.new(c + Vector3.new(0, 1, 0)), Color3.new(1, 0.5, 0.1), Enum.Material.Neon)
	core.Transparency = 1
	core.CanCollide = false
	local fire = Instance.new("Fire")
	fire.Size = 6
	fire.Heat = 9
	fire.Parent = core
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = 26
	light.Brightness = 2
	light.Parent = core
	-- брёвна-скамейки вокруг
	for k = 0, 3 do
		local a = k / 4 * math.pi * 2 + 0.4
		local p = c + Vector3.new(math.cos(a) * 9, 0.7, math.sin(a) * 9)
		part("Bench", Vector3.new(1.6, 1.4, 7), CFrame.lookAt(p, c) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(110, 78, 50), Enum.Material.Wood)
	end
end

---------------------------------------------------------------- палатки, пледы, столики
local TENT_COLORS = { Color3.fromRGB(220, 120, 60), Color3.fromRGB(70, 140, 200), Color3.fromRGB(120, 170, 80), Color3.fromRGB(200, 70, 80) }
local function tent(pos: Vector3, facing: number, color: Color3)
	-- два клина спинами друг к другу: конёк вдоль X, скаты в стороны
	local cf = CFrame.new(pos) * CFrame.Angles(0, facing, 0)
	for side = -1, 1, 2 do
		local w = Instance.new("WedgePart")
		w.Name = "Tent"
		w.Anchored = true
		w.Size = Vector3.new(9, 6, 4.5)
		w.CFrame = cf * CFrame.new(0, 3, side * 2.25) * CFrame.Angles(0, if side > 0 then math.pi else 0, 0)
		w.Color = color
		w.Material = Enum.Material.Fabric
		w.Parent = folder
	end
end
local function blanket(pos: Vector3, rot: number, color: Color3)
	part("Blanket", Vector3.new(7, 0.2, 5), CFrame.new(pos + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, rot, 0), color, Enum.Material.Fabric)
end
local function picnicTable(pos: Vector3, rot: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, rot, 0)
	local wood = Color3.fromRGB(150, 108, 70)
	part("TableTop", Vector3.new(8, 0.5, 3.2), cf * CFrame.new(0, 3, 0), wood, Enum.Material.WoodPlanks)
	for _, sz in { -3, 3 } do
		part("Leg", Vector3.new(0.5, 3, 3), cf * CFrame.new(sz, 1.5, 0), wood, Enum.Material.Wood)
		part("Seat", Vector3.new(8, 0.4, 1.2), cf * CFrame.new(0, 1.7, sz * 0.9), wood, Enum.Material.WoodPlanks)
	end
end
for k = 1, 6 do
	local a = (k / 6) * math.pi * 2 + 0.2
	local r = rng:NextNumber(70, 105)
	local x, z = math.cos(a) * r, math.sin(a) * r
	if z < -60 and math.abs(x) < 60 then
		continue -- сторона кружков
	end
	tent(Vector3.new(x, ground(x, z), z), -a + math.pi / 2, TENT_COLORS[(k - 1) % #TENT_COLORS + 1])
end
for k = 1, 5 do
	local a = rng:NextNumber(0, math.pi * 2)
	local r = rng:NextNumber(25, 55)
	local x, z = math.cos(a) * r, math.sin(a) * r + 10
	blanket(Vector3.new(x, ground(x, z), z), rng:NextNumber(0, 3), TENT_COLORS[(k - 1) % #TENT_COLORS + 1])
end
for k = 1, 3 do
	local x, z = -50 + k * 25, 45
	picnicTable(Vector3.new(x, ground(x, z), z), rng:NextNumber(-0.3, 0.3))
end

---------------------------------------------------------------- гирлянды над поляной
do
	local poles: { Vector3 } = {}
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		local x, z = math.cos(a) * 32, math.sin(a) * 32 + 10
		local p = part("Pole", Vector3.new(0.6, 12, 0.6), CFrame.new(x, ground(x, z) + 6, z), Color3.fromRGB(90, 66, 44), Enum.Material.Wood)
		table.insert(poles, p.Position + Vector3.new(0, 5.5, 0))
	end
	local colors = { Color3.fromRGB(255, 220, 140), Color3.fromRGB(255, 160, 120), Color3.fromRGB(180, 220, 255) }
	for k = 1, #poles do
		local a, b = poles[k], poles[k % #poles + 1]
		for t = 0.08, 0.92, 0.12 do
			local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * 2.2, 0)
			local bulb = part("Bulb", Vector3.new(0.6, 0.6, 0.6), CFrame.new(p), colors[(math.floor(t * 10) % #colors) + 1], Enum.Material.Neon)
			bulb.Shape = Enum.PartType.Ball
			bulb.CanCollide = false
		end
	end
end

---------------------------------------------------------------- пара машин у края (стоят для вида)
for k, id in { "ranger", "expedition" } do
	local cls = VehiclesConfig.classes[id]
	if cls then
		local x, z = 70 + k * 14, -40 + k * 6
		local car = Builder.build(cls, CFrame.new(x, ground(x, z), z) * CFrame.Angles(0, math.rad(200 + k * 15), 0))
		car.Name = "ParkedCar"
		for _, d in car:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
			elseif d:IsA("Script") or d:IsA("LocalScript") then
				d:Destroy()
			end
		end
		car.Parent = folder
	end
end

---------------------------------------------------------------- навес-гараж
do
	local c = Vector3.new(-80, ground(-80, 20), 20)
	local wood = Color3.fromRGB(120, 86, 56)
	for _, off in { Vector3.new(-12, 0, -9), Vector3.new(12, 0, -9), Vector3.new(-12, 0, 9), Vector3.new(12, 0, 9) } do
		part("Post", Vector3.new(1, 11, 1), CFrame.new(c + off + Vector3.new(0, 5.5, 0)), wood, Enum.Material.Wood)
	end
	part("Roof", Vector3.new(28, 0.8, 22), CFrame.new(c + Vector3.new(0, 11.4, 0)) * CFrame.Angles(math.rad(6), 0, 0), Color3.fromRGB(150, 60, 50), Enum.Material.DiamondPlate)
	local floor = part("GarageZone", Vector3.new(26, 0.4, 20), CFrame.new(c + Vector3.new(0, 0.2, 0)), Color3.fromRGB(140, 136, 128), Enum.Material.Concrete)
	local sign = part("Sign", Vector3.new(1, 1, 1), CFrame.new(c + Vector3.new(0, 14, 0)), Color3.new())
	sign.Transparency = 1
	sign.CanCollide = false
	billboard(sign, "Title", 0, Vector2.new(220, 44)).Text = "Гараж: твои машины"
	CollectionService:AddTag(floor, "GarageStand") -- подсказку "Открыть гараж" ставит GarageService
end

---------------------------------------------------------------- прицеп с кейсами
do
	local c = Vector3.new(80, ground(80, 30), 30)
	local trailer = part("CaseTrailer", Vector3.new(14, 4, 8), CFrame.new(c + Vector3.new(0, 3, 0)), Color3.fromRGB(70, 70, 76), Enum.Material.Metal)
	for k = 0, 2 do
		local crate = part("Crate", Vector3.new(3.2, 3.2, 3.2), CFrame.new(c + Vector3.new(-4 + k * 4, 6.6, 0)) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0), Color3.fromRGB(176, 130, 70), Enum.Material.WoodPlanks)
		local glow = Instance.new("PointLight")
		glow.Color = VehiclesConfig.rarityColor[if k == 0 then "rare" elseif k == 1 then "epic" else "legendary"]
		glow.Range = 8
		glow.Brightness = 1.5
		glow.Parent = crate
	end
	for _, sx in { -5, 5 } do
		local w = part("Wheel", Vector3.new(1.4, 3, 3), CFrame.new(c + Vector3.new(sx, 1.5, 4.2)), Color3.fromRGB(25, 25, 28), Enum.Material.SmoothPlastic)
		w.Shape = Enum.PartType.Cylinder
	end
	CollectionService:AddTag(trailer, "CaseStand")
	prompt(trailer, "Открыть кейсы", "Кейсы с машинами", Enum.KeyCode.E).Name = "CasePrompt"
	local sign = part("Sign", Vector3.new(1, 1, 1), CFrame.new(c + Vector3.new(0, 12, 0)), Color3.new())
	sign.Transparency = 1
	sign.CanCollide = false
	billboard(sign, "Title", 0, Vector2.new(220, 44)).Text = "Кейсы: 500 монет"
end

---------------------------------------------------------------- доска рекордов и прогноз погоды
local function board(name: string, pos: Vector3, facing: Vector3, size: Vector2): SurfaceGui
	local cf = CFrame.lookAt(pos, pos + facing)
	local wood = Color3.fromRGB(100, 72, 48)
	for _, sx in { -size.X / 2 + 0.6, size.X / 2 - 0.6 } do
		part(name .. "Post", Vector3.new(0.8, size.Y + 5, 0.8), cf * CFrame.new(sx, -(size.Y + 5) / 2 + size.Y / 2 + 1, 0.5), wood, Enum.Material.Wood)
	end
	local panel = part(name, Vector3.new(size.X, size.Y, 0.6), cf * CFrame.new(0, 3, 0), Color3.fromRGB(40, 44, 40), Enum.Material.Wood)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Screen"
	gui.Face = Enum.NormalId.Front
	gui.PixelsPerStud = 40
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.LightInfluence = 0.3
	gui.Parent = panel
	return gui
end
do
	local y = ground(0, -40)
	local lb = board("Leaderboard", Vector3.new(-40, y + 6, -40), Vector3.new(0.4, 0, 1), Vector2.new(26, 12))
	CollectionService:AddTag(lb.Parent :: Instance, "Leaderboard")
	local fc = board("Forecast", Vector3.new(40, y + 4, -40), Vector3.new(-0.4, 0, 1), Vector2.new(14, 6))
	CollectionService:AddTag(fc.Parent :: Instance, "ForecastBoard")
end

---------------------------------------------------------------- спавн
if not workspace:FindFirstChildWhichIsA("SpawnLocation") then
	local s = Instance.new("SpawnLocation")
	s.Anchored = true
	s.Size = Vector3.new(12, 1, 12)
	s.Position = Vector3.new(0, ground(0, 40) + 0.5, 40)
	s.Material = Enum.Material.WoodPlanks
	s.Color = Color3.fromRGB(150, 110, 70)
	s.Transparency = 0.6
	s.Parent = folder
end

---------------------------------------------------------------- кружки у выезда (как лифт в DOORS)
local CIRCLE_COLORS = {
	Color3.fromRGB(110, 200, 140),
	Color3.fromRGB(110, 170, 230),
	Color3.fromRGB(230, 190, 90),
	Color3.fromRGB(230, 120, 100),
}
for k = 1, 4 do
	local radius = 9
	local x = -51 + (k - 1) * 34
	local z = -CLEARING + 30
	local center = Vector3.new(x, ground(x, z) + 0.15, z)
	local pad = Instance.new("Part")
	pad.Name = "QueuePad" .. k
	pad.Shape = Enum.PartType.Cylinder
	pad.Anchored = true
	pad.CanCollide = false
	pad.Size = Vector3.new(0.4, radius * 2, radius * 2)
	pad.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	pad.Color = CIRCLE_COLORS[k]
	pad.Material = Enum.Material.SmoothPlastic
	pad.Transparency = 0.35
	pad:SetAttribute("Radius", radius)
	pad.Parent = folder
	CollectionService:AddTag(pad, "QueuePad")
	local ring = Instance.new("Part")
	ring.Name = "Ring"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.Size = Vector3.new(0.5, radius * 2 + 1.2, radius * 2 + 1.2)
	ring.CFrame = pad.CFrame * CFrame.new(-0.05, 0, 0)
	ring.Color = CIRCLE_COLORS[k]
	ring.Material = Enum.Material.Neon
	ring.Parent = pad
	local post = Instance.new("Part")
	post.Name = "Post"
	post.Anchored = true
	post.CanCollide = false
	post.Transparency = 1
	post.Size = Vector3.new(1, 1, 1)
	post.Position = center + Vector3.new(0, 14, 0)
	post.Parent = pad
	billboard(post, "Title", 3.5, Vector2.new(260, 46)).Text = "Группа 0/4"
	billboard(post, "Status", 0, Vector2.new(260, 40)).Text = "Встань в круг"
	billboard(post, "Members", -3, Vector2.new(260, 30)).Text = ""
end

workspace:SetAttribute("LobbyReady", true)
