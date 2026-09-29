local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local CONFIG = {
	Weapons = {
		{Id = "Net", Name = "Сетка", Price = 25, Description = "Оглушает цель на короткое время"},
	},
}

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

local templates = {
	Net = buildNetTool(),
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
	if lastRequest[player] and now - lastRequest[player] < 0.5 then return end
	lastRequest[player] = now

	if action == "RequestCatalog" then
		remote:FireClient(player, "Catalog", CONFIG.Weapons)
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

		remote:FireClient(player, "BuyResult", true, info.Name)
	end
end)

local function onPlayerAdded(player)
	player.CharacterAdded:Connect(function()
		task.wait(1)
		if _G.Money and _G.Money.GetOwnedWeapons then
			for _, id in ipairs(_G.Money.GetOwnedWeapons(player)) do
				giveTool(player, id)
			end
		end
	end)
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
