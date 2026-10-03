local Shapes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shapes"))
local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local WeaponTypes = require(ReplicatedStorage:WaitForChild("WeaponTypes"))

-- Каталог собирается из справочника WeaponTypes (цены и описания там же).
local CONFIG = {
	Weapons = {},
}
for _, id in ipairs(WeaponTypes.Order) do
	local w = WeaponTypes.Types[id]
	table.insert(CONFIG.Weapons, {Id = id, Name = w.Name, Price = w.Price, Description = w.Description})
end

local mapFolder = Workspace:WaitForChild("Map")
local stations = mapFolder:WaitForChild("Stations")
local stall = stations:WaitForChild("WeaponTrader")
local counter = stall:WaitForChild("Counter")

local remote = ReplicatedStorage:FindFirstChild("WeaponShopRemote")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "WeaponShopRemote"
	remote.Parent = ReplicatedStorage
end

-- Инструмент без Handle: сетку и позу рисует клиентский скрипт NetAnimation
local function buildNetTool()
	local tool = Instance.new("Tool")
	tool.Name = "Net"
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.ToolTip = "Сетка"
	tool:SetAttribute("Kind", "Net")
	return tool
end

-- Деталь модели оружия: приваривается к рукояти, ничего не задевает.
local function gunPart(tool, handle, name, shape, size, offset, color, material)
	local p = Instance.new("Part")
	p.Name = name
	Shapes.Apply(p, shape, size)
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CFrame = handle.CFrame * offset
	p.Parent = tool
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = p
	weld.Parent = p
	return p
end

local function newHandleTool(id, tip)
	local tool = Instance.new("Tool")
	tool.Name = id
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.ToolTip = tip
	tool:SetAttribute("Kind", id)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.Massless = true
	handle.Parent = tool
	return tool, handle
end

-- Ружьё-сетка: короткий ствол, деревянный приклад и свёрнутая сетка у дула.
local function buildNetGun()
	local tool, handle = newHandleTool("NetGun", "Ружьё-сетка")
	handle.Size = Vector3.new(0.35, 0.6, 0.9)
	handle.Color = Color3.fromRGB(110, 76, 48)
	handle.Material = Enum.Material.Wood
	local Block, Cyl, Ball = Enum.PartType.Block, Enum.PartType.Cylinder, Enum.PartType.Ball
	local along = CFrame.Angles(0, math.rad(90), 0) -- цилиндр вдоль оси Z
	gunPart(tool, handle, "Barrel", Cyl, Vector3.new(2.4, 0.45, 0.45), CFrame.new(0, 0.35, -1.2) * along,
		Color3.fromRGB(80, 84, 92), Enum.Material.Metal)
	gunPart(tool, handle, "Stock", Block, Vector3.new(0.3, 0.45, 1.1), CFrame.new(0, 0.2, 0.9), Color3.fromRGB(130, 90, 55), Enum.Material.Wood)
	gunPart(tool, handle, "NetBundle", Ball, Vector3.new(0.75, 0.75, 0.75), CFrame.new(0, 0.35, -2.5),
		Color3.fromRGB(226, 210, 168), Enum.Material.Fabric)
	gunPart(tool, handle, "Band", Cyl, Vector3.new(0.12, 0.55, 0.55), CFrame.new(0, 0.35, -0.6) * along,
		Color3.fromRGB(200, 160, 70), Enum.Material.Metal)
	tool.GripPos = Vector3.new(0, -0.1, 0.2)
	return tool
end

-- Транквилизатор: бамбуковая духовая трубка с кольцами и мундштуком.
local function buildTranq()
	local tool, handle = newHandleTool("Tranq", "Транквилизатор")
	handle.Size = Vector3.new(0.3, 0.3, 0.8)
	handle.Color = Color3.fromRGB(190, 170, 100)
	handle.Material = Enum.Material.Wood
	local Cyl = Enum.PartType.Cylinder
	local along = CFrame.Angles(0, math.rad(90), 0)
	gunPart(tool, handle, "Tube", Cyl, Vector3.new(3.4, 0.28, 0.28), CFrame.new(0, 0, -1.2) * along,
		Color3.fromRGB(196, 178, 104), Enum.Material.Wood)
	gunPart(tool, handle, "Mouthpiece", Cyl, Vector3.new(0.3, 0.36, 0.36), CFrame.new(0, 0, 0.55) * along,
		Color3.fromRGB(90, 60, 40), Enum.Material.Wood)
	for i, z in ipairs({ -0.4, -1.4, -2.4 }) do
		gunPart(tool, handle, "Ring" .. i, Cyl, Vector3.new(0.1, 0.34, 0.34), CFrame.new(0, 0, z) * along,
			Color3.fromRGB(120, 150, 70), Enum.Material.Wood)
	end
	gunPart(tool, handle, "Feather", Enum.PartType.Block, Vector3.new(0.05, 0.5, 0.3), CFrame.new(0, 0.3, 0.3),
		Color3.fromRGB(230, 80, 90), Enum.Material.Fabric)
	tool.GripPos = Vector3.new(0, 0, 0.3)
	return tool
end

local templates = {
	Net = buildNetTool(),
	NetGun = buildNetGun(),
	Tranq = buildTranq(),
}
for _, t in pairs(templates) do
	t.Parent = ServerStorage
end

local function giveTool(player, id)
	local backpack = player:FindFirstChild("Backpack")
	local char = player.Character
	if not backpack then return end
	if backpack:FindFirstChild(id) or (char and char:FindFirstChild(id)) then return end
	local template = templates[id]
	if not template then return end
	local tool = template:Clone()
	tool.Parent = backpack
end

-- Покупать можно только стоя у прилавка, и не чаще раза в полсекунды.
local SHOP_REACH = 25
local lastRequest = {}

local function isNearCounter(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return false end
	return (root.Position - counter.Position).Magnitude <= SHOP_REACH
end

Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)

remote.OnServerEvent:Connect(function(player, action, weaponId)
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < 0.25 then return end
	lastRequest[player] = now

	if action == "RequestCatalog" then
		local owned = _G.Money and _G.Money.GetOwnedWeapons(player) or {}
		remote:FireClient(player, "Catalog", CONFIG.Weapons, owned)
	elseif action == "Buy" then
		if type(weaponId) ~= "string" then return end
		if not isNearCounter(player) then
			remote:FireClient(player, "BuyResult", false, "Подойди к прилавку")
			return
		end
		local info
		for _, w in ipairs(CONFIG.Weapons) do
			if w.Id == weaponId then info = w break end
		end
		if not info then return end

		local backpack = player:FindFirstChild("Backpack")
		local char = player.Character
		if not backpack then return end

		local already = backpack:FindFirstChild(info.Id) or (char and char:FindFirstChild(info.Id))
			or table.find(_G.Money.GetOwnedWeapons(player), info.Id)
		if already then
			remote:FireClient(player, "BuyResult", false, "Уже куплено")
			return
		end

		if not _G.Money or not _G.Money.Spend(player, info.Price) then
			remote:FireClient(player, "BuyResult", false, "Недостаточно денег")
			return
		end

		giveTool(player, info.Id)

		if _G.Money.AddOwnedWeapon then
			_G.Money.AddOwnedWeapon(player, info.Id)
		end

		remote:FireClient(player, "BuyResult", true, "Куплено: " .. info.Name)
		remote:FireClient(player, "Catalog", CONFIG.Weapons, _G.Money.GetOwnedWeapons(player))
	end
end)

local function giveOwned(player)
	-- Ждём, пока загрузится сохранение, иначе купленное оружие не выдастся.
	local waited = 0
	while not player:GetAttribute("DataLoaded") and waited < 30 and player.Parent do
		waited += task.wait(0.25)
	end
	task.wait(0.5)
	if _G.Money and _G.Money.GetOwnedWeapons then
		for _, id in ipairs(_G.Money.GetOwnedWeapons(player)) do
			giveTool(player, id)
		end
	end
end

local function onPlayerAdded(player)
	player.CharacterAdded:Connect(function()
		giveOwned(player)
	end)
	if player.Character then
		task.spawn(giveOwned, player)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

local prompt = Instance.new("ProximityPrompt")
prompt.ActionText = "Открыть прилавок"
prompt.ObjectText = "Торговец оружия"
prompt.HoldDuration = 0.2
prompt.MaxActivationDistance = 12
prompt.RequiresLineOfSight = false
prompt.Parent = counter

prompt.Triggered:Connect(function(player)
	remote:FireClient(player, "Open")
end)
