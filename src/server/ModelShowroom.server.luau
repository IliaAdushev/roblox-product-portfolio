-- Витрина моделей для проверки (ТОЛЬКО в Studio, в настоящей игре не работает).
-- При запуске Play игрок стоит на площадке в небе, перед ним по 5 моделей с подписями:
-- мутанты, мобы и боссы, предметы огорода и леса. Страницы меняются каждые PageTime секунд.
-- Все модели приведены к одной высоте, чтобы их было удобно сравнивать.
-- Камеру на витрину наводит ShowroomCamera (клиент). Выключить: ENABLED = false.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ENABLED = false -- включить, чтобы посмотреть все модели (только Studio)
if not ENABLED or not RunService:IsStudio() then
	return
end

local CONFIG = {
	Center = Vector3.new(0, 600, 0),
	PerPage = 5,
	Spacing = 10,
	Distance = 20, -- как далеко модели перед игроком
	ItemSize = 7, -- к какой высоте приводить модели
	PageTime = 7,
}

local MutantModels = require(ReplicatedStorage:WaitForChild("MutantModels"))
local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))

local mapFolder = Workspace:WaitForChild("Map")

local folder = Instance.new("Folder")
folder.Name = "ModelShowroom"
folder.Parent = Workspace

local floor = Instance.new("Part")
floor.Name = "ShowroomFloor"
floor.Anchored = true
floor.Size = Vector3.new(120, 1, 100)
floor.CFrame = CFrame.new(CONFIG.Center - Vector3.new(0, 0.5, 10))
floor.Color = Color3.fromRGB(200, 196, 186)
floor.Material = Enum.Material.Concrete
floor.Parent = folder

-- Найти первый объект с таким именем в папке (и во вложенных папках).
local function findSample(root, name)
	if not root then return nil end
	for _, d in ipairs(root:GetDescendants()) do
		if d.Name == name and (d:IsA("Model") or d:IsA("BasePart")) then
			return d
		end
	end
	return nil
end

local function cloneSample(root, name)
	local sample = findSample(root, name)
	if not sample then return nil end
	local c = sample:Clone()
	if c:IsA("BasePart") then
		local m = Instance.new("Model")
		c.Parent = m
		m.PrimaryPart = c
		c = m
	end
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("BillboardGui") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
		end
	end
	return c
end

-- Что показывать: { заголовок страницы, { {название, функция-строитель} ... } }.
local function buildPages()
	local garden = mapFolder:FindFirstChild("Garden")
	local forest = mapFolder:FindFirstChild("Forest")
	local mobs = mapFolder:FindFirstChild("Mobs")
	local bosses = mapFolder:FindFirstChild("Bosses")

	local items = {}
	for _, id in ipairs(MutantTypes.Order) do
		table.insert(items, { "Мутанты", MutantTypes.DisplayName(id), function()
			return MutantModels.Build(id)
		end })
	end
	for _, pair in ipairs({ { "AngryCarrot", "Злая морковь" }, { "AngryTomato", "Злой помидор" }, { "Pumpkin", "Тыква" },
		{ "AngryMushroom", "Злой гриб" }, { "AngryStump", "Злой пень" } }) do
		table.insert(items, { "Мобы", pair[2], function()
			return cloneSample(mobs, pair[1])
		end })
	end
	for _, pair in ipairs({ { "Scarecrow", "Босс: пугало" }, { "Leshy", "Босс: леший" } }) do
		table.insert(items, { "Боссы", pair[2], function()
			return cloneSample(bosses, pair[1])
		end })
	end
	for _, pair in ipairs({ { "Carrot", "Морковь" }, { "Corn", "Кукуруза" }, { "Cabbage", "Капуста" }, { "Beet", "Свёкла" },
		{ "HayHill", "Стог сена" }, { "RoundBale", "Тюк сена" }, { "Barrel", "Бочка" }, { "Scarecrow", "Пугало (декор)" } }) do
		table.insert(items, { "Огород", pair[2], function()
			return cloneSample(garden, pair[1])
		end })
	end
	for _, pair in ipairs({ { "Oak", "Дуб" }, { "Pine", "Ель" }, { "Birch", "Берёза" }, { "Bush", "Куст" },
		{ "FallenLog", "Бревно" }, { "Rock", "Камень" }, { "Mushrooms", "Грибы" } }) do
		table.insert(items, { "Лес", pair[2], function()
			return cloneSample(forest, pair[1])
		end })
	end
	local pages = {}
	for i = 1, #items, CONFIG.PerPage do
		local page = {}
		for k = i, math.min(i + CONFIG.PerPage - 1, #items) do
			table.insert(page, items[k])
		end
		table.insert(pages, page)
	end
	return pages
end

local function label(parent, text, height, size)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(size or 120, 30)
	gui.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	gui.AlwaysOnTop = true
	gui.Parent = parent
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0
	t.Parent = gui
end

local shown = Instance.new("Folder")
shown.Name = "Shown"
shown.Parent = folder

local function showPage(pages, index)
	shown:ClearAllChildren()
	local page = pages[index]
	local n = #page
	for i, item in ipairs(page) do
		local ok, model = pcall(item[3])
		local x = (i - (n + 1) / 2) * CONFIG.Spacing
		local spot = CONFIG.Center + Vector3.new(x, 0, -CONFIG.Distance)
		local anchor = Instance.new("Part")
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(1, 1, 1)
		anchor.Position = spot
		anchor.Parent = shown
		if ok and model then
			model.Parent = shown
			local _, size = model:GetBoundingBox()
			local biggest = math.max(size.X, size.Y, size.Z)
			if biggest > 0 then
				model:ScaleTo(model:GetScale() * CONFIG.ItemSize / biggest)
			end
			-- Лицом к игроку: существа смотрят по своей -Z, игрок стоит со стороны +Z.
			-- Предметы зон (деревья и т.п.) не поворачиваем: у них свой наклон деталей.
			if item[1] == "Мутанты" or item[1] == "Мобы" or item[1] == "Боссы" then
				model:PivotTo(CFrame.new(model:GetPivot().Position) * CFrame.Angles(0, math.pi, 0))
			end
			-- Низ модели на пол, центр над своим местом.
			local cf2, sz2 = model:GetBoundingBox()
			model:PivotTo(model:GetPivot() + Vector3.new(spot.X - cf2.Position.X, spot.Y - (cf2.Position.Y - sz2.Y / 2), spot.Z - cf2.Position.Z))
			label(anchor, item[2], CONFIG.ItemSize + 1.5)
		else
			label(anchor, item[2] .. " (нет на карте)", 2)
		end
	end
	local head = Instance.new("Part")
	head.Anchored = true
	head.CanCollide = false
	head.Transparency = 1
	head.Position = CONFIG.Center + Vector3.new(0, CONFIG.ItemSize + 4, -CONFIG.Distance)
	head.Parent = shown
	label(head, "Витрина " .. index .. "/" .. #pages .. ": " .. page[1][1], 0, 360)
	print("[Showroom] страница", index, page[1][1])
end

local function placePlayer(player)
	local char = player.Character or player.CharacterAdded:Wait()
	local hrp = char:WaitForChild("HumanoidRootPart")
	task.wait(1)
	hrp.CFrame = CFrame.lookAt(CONFIG.Center + Vector3.new(0, 3, 28), CONFIG.Center + Vector3.new(0, 3, -CONFIG.Distance))
	hrp.Anchored = true
end

-- Ждём, пока карта, мобы и лес построятся.
task.spawn(function()
	local forest = mapFolder:WaitForChild("Forest")
	forest:WaitForChild("Ready", 120)
	task.wait(3)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(placePlayer, p)
	end
	Players.PlayerAdded:Connect(placePlayer)
	local pages = buildPages()
	local index = 1
	while true do
		showPage(pages, index)
		task.wait(CONFIG.PageTime)
		index = index % #pages + 1
	end
end)
