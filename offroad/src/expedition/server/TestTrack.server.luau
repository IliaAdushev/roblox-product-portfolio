--!strict
-- Тестовый полигон этапа 1. Строится при запуске, если в Workspace нет папки "Map"
-- (на настоящих картах его не будет). Зоны: грязь, камни, подъёмы 15/25/35°, брод, песок,
-- снег, лес с точками для лебёдки. Всё в стадах, 1 м = 3.57 стада.

local CollectionService = game:GetService("CollectionService")

-- Полигон только по выбору (в Studio: атрибут Workspace OR_Map = "testtrack")
if workspace:GetAttribute("OR_Map") ~= "testtrack" or workspace:FindFirstChild("Map") then
	return
end

local terrain = workspace.Terrain
local base = workspace:FindFirstChild("Baseplate")
if base then
	base:Destroy()
end

local folder = Instance.new("Folder")
folder.Name = "TestTrack"
folder.Parent = workspace

local rng = Random.new(7)

local function block(cf: CFrame, size: Vector3, material: Enum.Material)
	terrain:FillBlock(cf, size, material)
end

local function sign(text: string, position: Vector3)
	local post = Instance.new("Part")
	post.Name = "Sign"
	post.Anchored = true
	post.Size = Vector3.new(0.6, 9, 0.6)
	post.Position = position + Vector3.new(0, 4.5, 0)
	post.Color = Color3.fromRGB(110, 80, 50)
	post.Material = Enum.Material.Wood
	post.Parent = folder
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(150, 34)
	gui.StudsOffset = Vector3.new(0, 6, 0)
	gui.MaxDistance = 160
	gui.AlwaysOnTop = false
	gui.Parent = post
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(245, 235, 210)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.fromRGB(50, 40, 30)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = text
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.Parent = label
end

-- Дерево-заглушка в blocky-стиле: ствол + 3 "шапки". Ствол помечен WinchPoint.
local function tree(position: Vector3, scale: number)
	local model = Instance.new("Model")
	model.Name = "Tree"
	local trunk = Instance.new("Part")
	trunk.Name = "Trunk"
	trunk.Anchored = true
	trunk.Size = Vector3.new(1.6, 14, 1.6) * scale
	trunk.Position = position + Vector3.new(0, trunk.Size.Y / 2 - 1, 0)
	trunk.Color = Color3.fromRGB(92, 64, 44)
	trunk.Material = Enum.Material.Wood
	trunk.Parent = model
	CollectionService:AddTag(trunk, "WinchPoint")
	for i = 1, 3 do
		local crown = Instance.new("Part")
		crown.Name = "Crown"
		crown.Anchored = true
		crown.CanCollide = false
		local w = (10 - i * 2.3) * scale
		crown.Size = Vector3.new(w, 4 * scale, w)
		crown.CFrame = CFrame.new(position + Vector3.new(0, (6 + i * 3.6) * scale, 0)) * CFrame.Angles(0, math.rad(i * 25), 0)
		crown.Color = Color3.fromRGB(46 + i * 6, 96 + i * 8, 52)
		crown.Material = Enum.Material.SmoothPlastic
		crown.Parent = model
	end
	model.PrimaryPart = trunk
	model.Parent = folder
end

-- 1. Основа: травяное поле 900x900 и слой земли под ним
block(CFrame.new(0, -10, 0), Vector3.new(900, 20, 900), Enum.Material.Ground)
block(CFrame.new(0, -2, 0), Vector3.new(900, 4, 900), Enum.Material.Grass)
task.wait()

-- 2. Спавны: 4 точки рядом
for i = 1, 4 do
	local pad = Instance.new("Part")
	pad.Name = "CarSpawn" .. i
	pad.Anchored = true
	pad.CanCollide = false
	pad.Transparency = 1
	pad.Size = Vector3.new(10, 1, 16)
	pad.CFrame = CFrame.new(-36 + i * 14, 0.5, 120)
	pad.Parent = folder
	CollectionService:AddTag(pad, "CarSpawn")
end
sign("Старт. W/S газ/тормоз, A/D руль, Q: H/L, E: трос, 1-4: инструменты, 7/8/9: класс машины", Vector3.new(-50, 0, 110))

-- 3. Грязевая яма (север): впадина 70x50, глубина 4, внутри Mud
do
	local c = Vector3.new(0, 0, -60)
	block(CFrame.new(c + Vector3.new(0, -2, 0)), Vector3.new(70, 4, 50), Enum.Material.Air)
	block(CFrame.new(c + Vector3.new(0, -4.5, 0)), Vector3.new(70, 1, 50), Enum.Material.Mud)
	block(CFrame.new(c + Vector3.new(0, -2.5, 0)), Vector3.new(60, 3, 40), Enum.Material.Mud)
	-- пологие края
	for _, dz in { -27, 27 } do
		block(CFrame.new(c + Vector3.new(0, -1.5, dz)) * CFrame.Angles(math.rad(dz > 0 and 12 or -12), 0, 0), Vector3.new(70, 3, 10), Enum.Material.Mud)
	end
	sign("Грязь", c + Vector3.new(-40, 0, 20))
	for i = 1, 5 do
		tree(c + Vector3.new(-45 + i * 18, 0, -40 - rng:NextNumber(0, 8)), rng:NextNumber(0.9, 1.2))
	end
end
task.wait()

-- 4. Камни (северо-восток): валуны разного размера
do
	local c = Vector3.new(130, 0, -70)
	for _ = 1, 45 do
		local p = c + Vector3.new(rng:NextNumber(-45, 45), 0, rng:NextNumber(-35, 35))
		terrain:FillBall(p + Vector3.new(0, rng:NextNumber(-1, 0.5), 0), rng:NextNumber(1.5, 4.5), Enum.Material.Rock)
	end
	sign("Камни", c + Vector3.new(-50, 0, 40))
end
task.wait()

-- 5. Подъёмы 15, 25, 35 градусов (восток): рампа вверх, площадка, спуск
do
	local x0 = 230
	for i, deg in { 15, 25, 35 } do
		local z = 100 - i * 70
		local height = 18
		local run = height / math.tan(math.rad(deg))
		local rampLen = math.sqrt(run * run + height * height)
		local mat = if deg >= 35 then Enum.Material.Rock else Enum.Material.Ground
		-- рампа
		local mid = Vector3.new(x0 + run / 2, height / 2 - 2, z)
		block(CFrame.new(mid) * CFrame.Angles(0, 0, math.rad(deg)), Vector3.new(rampLen, 4, 26), mat)
		-- заливка под рампой
		for k = 1, 8 do
			local t = k / 8
			local h = height * t
			block(CFrame.new(x0 + run * t - run / 16, h / 2 - 2, z), Vector3.new(run / 8 + 1, h, 26), Enum.Material.Ground)
		end
		-- площадка сверху и спуск 12°
		block(CFrame.new(x0 + run + 15, height / 2 - 2, z), Vector3.new(30, height, 26), Enum.Material.Ground)
		block(CFrame.new(x0 + run + 30, height - 2.5, z), Vector3.new(1, 1, 26), Enum.Material.Grass)
		local down = height / math.tan(math.rad(12))
		for k = 1, 10 do
			local t = k / 10
			local h = height * (1 - t)
			block(CFrame.new(x0 + run + 30 + down * t - down / 20, h / 2 - 2, z), Vector3.new(down / 10 + 1, h + 0.1, 26), Enum.Material.Ground)
		end
		sign(string.format("Подъём %d°", deg), Vector3.new(x0 - 12, 0, z + 16))
	end
end
task.wait()

-- 6. Река с бродом (запад): русло 40 шириной, глубина воды до 5 стадов (1.4 м)
do
	local c = Vector3.new(-170, 0, 0)
	block(CFrame.new(c + Vector3.new(0, -4, 0)), Vector3.new(40, 8, 500), Enum.Material.Air)
	block(CFrame.new(c + Vector3.new(0, -8.5, 0)), Vector3.new(40, 1, 500), Enum.Material.Sand)
	-- мелкий брод посередине (по колено машине)
	block(CFrame.new(c + Vector3.new(0, -6, 0)), Vector3.new(40, 4, 40), Enum.Material.Slate)
	-- пологие берега
	for _, dx in { -22, 22 } do
		block(CFrame.new(c + Vector3.new(dx, -3, 0)) * CFrame.Angles(0, 0, math.rad(dx > 0 and -20 or 20)), Vector3.new(12, 4, 500), Enum.Material.Ground)
	end
	terrain:FillBlock(CFrame.new(c + Vector3.new(0, -4.5, 0)), Vector3.new(40, 7, 500), Enum.Material.Water)
	-- заново "дно" брода поверх воды
	block(CFrame.new(c + Vector3.new(0, -6.5, 0)), Vector3.new(40, 3, 40), Enum.Material.Slate)
	sign("Брод (глубоко по краям)", c + Vector3.new(30, 0, 30))
	-- Омут для проверки затопления: глубина 4 м (14 стадов), вылезать лебёдкой
	local pool = c + Vector3.new(0, 0, 140)
	block(CFrame.new(pool + Vector3.new(0, -9, 0)), Vector3.new(36, 18, 40), Enum.Material.Air)
	block(CFrame.new(pool + Vector3.new(0, -19, 0)), Vector3.new(36, 2, 40), Enum.Material.Mud)
	terrain:FillBlock(CFrame.new(pool + Vector3.new(0, -9.5, 0)), Vector3.new(36, 17, 40), Enum.Material.Water)
	sign("Омут: глубоко!", pool + Vector3.new(30, 0, 24))
end
task.wait()

-- 7. Песок с дюнами (юго-запад) и снег (юго-восток)
do
	local sand = Vector3.new(-120, 0, 230)
	block(CFrame.new(sand + Vector3.new(0, -1, 0)), Vector3.new(160, 2, 120), Enum.Material.Sand)
	for _ = 1, 14 do
		terrain:FillBall(sand + Vector3.new(rng:NextNumber(-70, 70), -6, rng:NextNumber(-50, 50)), rng:NextNumber(8, 14), Enum.Material.Sand)
	end
	sign("Песок", sand + Vector3.new(-80, 0, -60))

	local snow = Vector3.new(130, 0, 230)
	block(CFrame.new(snow + Vector3.new(0, -1, 0)), Vector3.new(160, 2, 120), Enum.Material.Snow)
	for _ = 1, 10 do
		terrain:FillBall(snow + Vector3.new(rng:NextNumber(-70, 70), -5, rng:NextNumber(-50, 50)), rng:NextNumber(6, 10), Enum.Material.Snow)
	end
	block(CFrame.new(snow + Vector3.new(0, -0.8, 40)), Vector3.new(60, 1.6, 20), Enum.Material.Ice)
	sign("Снег и лёд", snow + Vector3.new(-80, 0, -60))
end
task.wait()

-- 8. Лес вокруг (для лебёдки на этапе 2)
for _ = 1, 40 do
	local p = Vector3.new(rng:NextNumber(-420, 420), 0, rng:NextNumber(-420, 420))
	if p.Magnitude > 330 then
		tree(p, rng:NextNumber(0.9, 1.4))
	end
end

-- 9. Точки интереса для этапа 6 (хижины, ящики, вершина, трасса, метеориты)
task.wait(0.1) -- террейн, залитый в этом кадре, лучи ещё не видят
local function groundY(x: number, z: number): number
	local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0))
	return if hit then hit.Position.Y else 0
end

local function blockPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.WoodPlanks
	p.Parent = parent
	return p
end

local function cabin(id: string, x: number, z: number)
	local y = groundY(x, z)
	local model = Instance.new("Model")
	model.Name = "Cabin_" .. id
	local origin = CFrame.new(x, y, z)
	local floor = blockPart(model, "Floor", Vector3.new(16, 1, 14), origin * CFrame.new(0, 0.5, 0), Color3.fromRGB(120, 90, 60))
	blockPart(model, "Walls", Vector3.new(14, 8, 12), origin * CFrame.new(0, 5, 0), Color3.fromRGB(150, 108, 70))
	blockPart(model, "Roof", Vector3.new(17, 2, 15), origin * CFrame.new(0, 10, 0), Color3.fromRGB(150, 60, 50), Enum.Material.SmoothPlastic)
	blockPart(model, "Door", Vector3.new(3, 6, 0.4), origin * CFrame.new(0, 4, 6.1), Color3.fromRGB(80, 56, 36))
	local spawnPart = blockPart(model, "Spawn", Vector3.new(8, 1, 14), CFrame.lookAt(Vector3.new(x + 20, y + 0.5, z), Vector3.new(x + 20, y + 0.5, z - 10)), Color3.new(), Enum.Material.SmoothPlastic)
	spawnPart.Transparency = 1
	spawnPart.CanCollide = false
	model.PrimaryPart = floor
	model:SetAttribute("PoiId", id)
	model.Parent = folder
	CollectionService:AddTag(model, "Cabin")
	sign("Хижина", Vector3.new(x - 10, y, z + 10))
end
cabin("start", -60, 150)
cabin("forest", 330, -300)

-- миссия на полигоне: 2 этапа и цель на площадке подъёма 25°
folder:SetAttribute("MissionTitle", "Тест: флажок на холме")
for order, c in { { 0, -60, "Грязевая яма" }, { 130, -70, "Камни" } } do
	local marker = blockPart(folder, "Stage" .. order, Vector3.new(1, 1, 1), CFrame.new(c[1], groundY(c[1], c[2]) + 2, c[2]), Color3.new(), Enum.Material.SmoothPlastic)
	marker.Transparency = 1
	marker.CanCollide = false
	marker:SetAttribute("Order", order)
	marker:SetAttribute("Title", c[3])
	CollectionService:AddTag(marker, "MissionStage")
end
local gX, gZ = 230 + 18 / math.tan(math.rad(25)) + 15, -40
local goal = blockPart(folder, "Goal", Vector3.new(8, 1, 8), CFrame.new(gX, groundY(gX, gZ) + 0.5, gZ), Color3.fromRGB(255, 205, 90), Enum.Material.Neon)
goal.Transparency = 0.4
goal.CanCollide = false
goal:SetAttribute("Title", "Поставить флажок")
goal:SetAttribute("InstallSeconds", 5)
CollectionService:AddTag(goal, "MissionGoal")

-- хлипкий мост через брод и бревно-завал у старта
local bridge = Instance.new("Model")
bridge.Name = "FragileBridge"
bridge:SetAttribute("MaxCars", 1)
blockPart(bridge, "Deck", Vector3.new(16, 1.2, 50), CFrame.new(-170, 0.6, 60), Color3.fromRGB(150, 110, 70))
bridge.Parent = folder
CollectionService:AddTag(bridge, "FragileBridge")
local log = blockPart(folder, "Log", Vector3.new(4, 4, 30), CFrame.new(0, groundY(0, 40) + 2.2, 40) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(92, 64, 44), Enum.Material.Wood)
log.Anchored = false
log.CustomPhysicalProperties = PhysicalProperties.new(0.28, 0.45, 0, 1, 1) -- легче машины: оттаскивается
CollectionService:AddTag(log, "WinchPoint")
CollectionService:AddTag(log, "Obstacle")

workspace:SetAttribute("MapCenter", Vector3.zero)
workspace:SetAttribute("MapSize", 900)
workspace:SetAttribute("MapId", "testtrack")
workspace:SetAttribute("TestTrackReady", true)
workspace:SetAttribute("MapReady", true)
