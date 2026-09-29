-- Продавец экипировки (задача 7.9). Прилавок "EquipmentTrader" на площади.
-- Экипировка покупается один раз навсегда, сохраняется и действует сразу и при каждом заходе:
--   Ботинки   +5% к скорости бега
--   Перчатки  перезарядка любого оружия на 5% быстрее
-- Здесь же выставляется итоговая скорость бега: базовая (16 или из TestSpeed) x бонус ботинок.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CONFIG = {
	DefaultWalkSpeed = 16,
	Reach = 25,
	RequestCooldown = 0.3,
	Items = {
		{ Id = "Boots", Name = "Ботинки скорохода", Price = 300, Description = "+5% к скорости бега", SpeedMultiplier = 1.05 },
		{ Id = "Gloves", Name = "Перчатки ловца", Price = 300, Description = "Перезарядка оружия на 5% быстрее", CooldownMultiplier = 0.95 },
	},
}

local mapFolder = Workspace:WaitForChild("Map")
local counter = mapFolder:WaitForChild("Stations"):WaitForChild("EquipmentTrader"):WaitForChild("Counter")

local remote = ReplicatedStorage:FindFirstChild("EquipmentRemote")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "EquipmentRemote"
	remote.Parent = ReplicatedStorage
end

local itemsById = {}
for _, item in ipairs(CONFIG.Items) do
	itemsById[item.Id] = item
end

-- Пересчитывает бонусы игрока по купленной экипировке и ставит скорость персонажу.
local function applyEffects(player)
	local speedMult, cooldownMult = 1, 1
	if _G.Money then
		for _, id in ipairs(_G.Money.GetOwnedEquipment(player)) do
			local item = itemsById[id]
			if item then
				speedMult *= item.SpeedMultiplier or 1
				cooldownMult *= item.CooldownMultiplier or 1
			end
		end
	end
	player:SetAttribute("SpeedMultiplier", speedMult)
	player:SetAttribute("CooldownMultiplier", cooldownMult)

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		local base = player:GetAttribute("BaseWalkSpeed") or CONFIG.DefaultWalkSpeed
		hum.WalkSpeed = base * speedMult
	end
end

local function onCharacter(player, char)
	char:WaitForChild("Humanoid", 10)
	applyEffects(player)
end

local function onPlayer(player)
	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	player:GetAttributeChangedSignal("DataLoaded"):Connect(function()
		applyEffects(player)
	end)
	player:GetAttributeChangedSignal("BaseWalkSpeed"):Connect(function()
		applyEffects(player)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayer(p)
end

local lastRequest = {}
Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)

local function sendCatalog(player)
	local owned = _G.Money and _G.Money.GetOwnedEquipment(player) or {}
	local list = {}
	for _, item in ipairs(CONFIG.Items) do
		table.insert(list, { Id = item.Id, Name = item.Name, Price = item.Price, Description = item.Description,
			Owned = table.find(owned, item.Id) ~= nil })
	end
	remote:FireClient(player, "Catalog", list)
end

remote.OnServerEvent:Connect(function(player, action, itemId)
	if not _G.Money then return end
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < CONFIG.RequestCooldown then return end
	lastRequest[player] = now

	if action == "RequestCatalog" then
		sendCatalog(player)
	elseif action == "Buy" then
		if type(itemId) ~= "string" then return end
		local item = itemsById[itemId]
		if not item then return end
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root or (root.Position - counter.Position).Magnitude > CONFIG.Reach then
			remote:FireClient(player, "BuyResult", false, "Подойди к прилавку")
			return
		end
		if table.find(_G.Money.GetOwnedEquipment(player), item.Id) then
			remote:FireClient(player, "BuyResult", false, "Уже куплено")
			return
		end
		if not _G.Money.Spend(player, item.Price) then
			remote:FireClient(player, "BuyResult", false, "Недостаточно денег")
			return
		end
		_G.Money.AddOwnedEquipment(player, item.Id)
		applyEffects(player)
		remote:FireClient(player, "BuyResult", true, "Куплено: " .. item.Name)
		sendCatalog(player)
	end
end)

local prompt = Instance.new("ProximityPrompt")
prompt.ActionText = "Открыть прилавок"
prompt.ObjectText = "Продавец экипировки"
prompt.HoldDuration = 0.2
prompt.MaxActivationDistance = 12
prompt.RequiresLineOfSight = false
prompt.Parent = counter

prompt.Triggered:Connect(function(player)
	remote:FireClient(player, "Open")
end)
