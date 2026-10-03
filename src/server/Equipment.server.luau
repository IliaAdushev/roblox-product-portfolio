-- Снаряжение (задача 7.9 + инвентарь).
-- Покупка у прилавка "EquipmentTrader" (там же окно магазина), надеть и снять в инвентаре.
-- Купленная вещь надевается сразу. Бонус действует только пока вещь надета:
--   Ботинки   +5% к скорости бега
--   Перчатки  перезарядка любого оружия на 5% быстрее
-- Здесь же выставляется итоговая скорость бега: базовая (32) x бонус ботинок.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EquipmentTypes = require(ReplicatedStorage:WaitForChild("EquipmentTypes"))
local MutantAbilities = require(ReplicatedStorage:WaitForChild("MutantAbilities"))

local CONFIG = {
	DefaultWalkSpeed = 32, -- обычная скорость бега (30.09.2026 автор взял свою тестовую скорость за норму)
	Reach = 25, -- покупать можно только у прилавка
	RequestCooldown = 0.25,
}

local mapFolder = Workspace:WaitForChild("Map")
local counter = mapFolder:WaitForChild("Stations"):WaitForChild("EquipmentTrader"):WaitForChild("Counter")

local remote = ReplicatedStorage:FindFirstChild("EquipmentRemote")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "EquipmentRemote"
	remote.Parent = ReplicatedStorage
end

-- Пересчитывает бонусы игрока по НАДЕТОМУ снаряжению и ставит скорость персонажу.
local function applyEffects(player)
	local speedMult, cooldownMult = 1, 1
	if _G.Money then
		for _, id in ipairs(_G.Money.GetEquipped(player)) do
			local item = EquipmentTypes.Types[id]
			if item then
				speedMult *= item.SpeedMultiplier or 1
				cooldownMult *= item.CooldownMultiplier or 1
			end
		end
	end
	-- Спутник: пассивные бонусы к скорости и перезарядке, плюс короткое ускорение
	-- в начале погони (атрибут TempSpeedMult ставит CombatManager).
	local passive = MutantAbilities.Passive(player)
	speedMult *= 1 + (passive.Speed or 0)
	speedMult *= player:GetAttribute("TempSpeedMult") or 1
	cooldownMult *= 1 - (passive.Cooldown or 0)
	player:SetAttribute("SpeedMultiplier", speedMult)
	player:SetAttribute("CooldownMultiplier", cooldownMult)

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		local base = player:GetAttribute("BaseWalkSpeed") or CONFIG.DefaultWalkSpeed
		hum.WalkSpeed = base * speedMult
	end
end

-- Список для окон: что есть, что куплено, что надето.
local function sendCatalog(player)
	local owned = _G.Money and _G.Money.GetOwnedEquipment(player) or {}
	local equipped = _G.Money and _G.Money.GetEquipped(player) or {}
	local list = {}
	for _, id in ipairs(EquipmentTypes.Order) do
		local item = EquipmentTypes.Types[id]
		table.insert(list, {
			Id = id,
			Name = item.Name,
			Price = item.Price,
			Description = item.Description,
			Owned = table.find(owned, id) ~= nil,
			Equipped = table.find(equipped, id) ~= nil,
		})
	end
	remote:FireClient(player, "Catalog", list)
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
	for _, attr in ipairs({ "BaseWalkSpeed", "CompanionType", "TempSpeedMult" }) do
		player:GetAttributeChangedSignal(attr):Connect(function()
			applyEffects(player)
		end)
	end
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

remote.OnServerEvent:Connect(function(player, action, itemId)
	if not _G.Money then return end
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < CONFIG.RequestCooldown then return end
	lastRequest[player] = now

	if action == "RequestCatalog" then
		sendCatalog(player)
		return
	end
	if not EquipmentTypes.IsValid(itemId) then return end
	local item = EquipmentTypes.Types[itemId]

	if action == "Buy" then
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root or (root.Position - counter.Position).Magnitude > CONFIG.Reach then
			remote:FireClient(player, "BuyResult", false, "Подойди к прилавку")
			return
		end
		if table.find(_G.Money.GetOwnedEquipment(player), itemId) then
			remote:FireClient(player, "BuyResult", false, "Уже куплено")
			return
		end
		if not _G.Money.Spend(player, item.Price) then
			remote:FireClient(player, "BuyResult", false, "Недостаточно денег")
			return
		end
		_G.Money.AddOwnedEquipment(player, itemId)
		_G.Money.SetEquipped(player, itemId, true) -- купил и сразу надел
		applyEffects(player)
		remote:FireClient(player, "BuyResult", true, "Куплено и надето: " .. item.Name)
		sendCatalog(player)
	elseif action == "Equip" or action == "Unequip" then
		-- Надеть и снять можно где угодно (из инвентаря), но только купленное.
		if _G.Money.SetEquipped(player, itemId, action == "Equip") then
			applyEffects(player)
		end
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
