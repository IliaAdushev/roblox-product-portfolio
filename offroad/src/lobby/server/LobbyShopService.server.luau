--!strict
-- Кейсы и донат в лобби (launch-plan.md 3, 3b).
--   Кейс: 500 монет или 49 R$ (Developer Product). Сервер решает, что выпало; клиент только
--   крутит ленту (CaseResult). Повтор = 150 монет. Легендарная = сообщение всем в лобби.
--   Robux-кейс скрыт и запрещён там, где запрещены платные случайные предметы (PolicyService).
--   ProcessReceipt выдаёт покупку строго один раз (номер покупки в сохранении).
--   Стартер-пак и VIP: Game Pass; содержимое стартер-пака выдаётся один раз (флаг в профиле).
--   Набор снаряжения: Developer Product, можно много раз.

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Shop = require(Shared.Config.Shop)
local VehiclesConfig = require(Shared.Config.Vehicles)
local Common = ServerScriptService:WaitForChild("Common")
local PlayerData = require(Common:WaitForChild("PlayerData"))
local Monetization = require(Common:WaitForChild("Monetization"))

local notify = Net.event("Notify")
local resultEvent = Net.event("CaseResult")
local rng = Random.new()

local function roll(): string
	local r = rng:NextNumber()
	for _, o in Shop.case.odds do
		r -= o.chance
		if r <= 0 then
			return o.car
		end
	end
	return Shop.case.odds[1].car
end

-- открыть кейс (оплата уже прошла): выдать машину или 150 монет за повтор
local function openCase(player: Player)
	local car = roll()
	local isNew = PlayerData.grantCar(player, car)
	local coins = 0
	if not isNew then
		coins = Shop.case.duplicateCoins
		PlayerData.addCoins(player, coins)
	end
	PlayerData.addStat(player, "casesOpened", 1)
	resultEvent:FireClient(player, { car = car, duplicate = not isNew, coins = coins })
	if VehiclesConfig.rarity[car] == "legendary" then
		task.delay(5.5, function() -- после анимации ленты
			local cls = VehiclesConfig.classes[car]
			for _, p in Players:GetPlayers() do
				notify:FireClient(p, string.format("%s выбил легендарную %s!", player.DisplayName, if cls then cls.displayName else car))
			end
		end)
	end
end

-- стартер-пак: содержимое один раз
local function grantStarter(player: Player)
	local data = PlayerData.get(player)
	if not data or data.ownedCosmetics.starterPack then
		return
	end
	data.ownedCosmetics.starterPack = true
	PlayerData.grantCar(player, Shop.starterPack.car)
	PlayerData.addTools(player, Shop.starterPack.tools)
	notify:FireClient(player, "Стартер-пак: Ranger и снаряжение в запасе!")
end

local last: { [Player]: number } = {}
Net.event("CaseOpen").OnServerEvent:Connect(function(player: Player, payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local now = os.clock()
	if last[player] and now - last[player] < 6 then
		return -- лента ещё крутится
	end
	if not PlayerData.peek(player) then
		return
	end
	if payload.pay == "coins" then
		if not PlayerData.spendCoins(player, Shop.case.coins) then
			notify:FireClient(player, "Не хватает монет: кейс стоит " .. Shop.case.coins)
			return
		end
		last[player] = now
		openCase(player)
	elseif payload.pay == "robux" then
		if Monetization.paidRandomRestricted(player) then
			notify:FireClient(player, "В твоей стране кейсы за Robux недоступны, открой за монеты")
			return
		end
		if Shop.case.productId == 0 then
			notify:FireClient(player, "Кейсы за Robux появятся после публикации игры")
			return
		end
		MarketplaceService:PromptProductPurchase(player, Shop.case.productId)
	end
end)

Net.event("ShopBuyPass").OnServerEvent:Connect(function(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.item) ~= "string" then
		return
	end
	if payload.item == "starter" or payload.item == "vip" then
		local def = if payload.item == "starter" then Shop.starterPack else Shop.vip
		if def.gamePassId == 0 then
			notify:FireClient(player, "Появится после публикации игры")
			return
		end
		if Monetization.hasPass(player, def.gamePassId) then
			notify:FireClient(player, "Уже куплено")
			return
		end
		MarketplaceService:PromptGamePassPurchase(player, def.gamePassId)
	elseif payload.item == "bundle" then
		if Shop.toolBundle.productId == 0 then
			notify:FireClient(player, "Появится после публикации игры")
			return
		end
		MarketplaceService:PromptProductPurchase(player, Shop.toolBundle.productId)
	end
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
	if not purchased then
		return
	end
	Monetization.markPass(player, passId)
	if passId == Shop.starterPack.gamePassId then
		grantStarter(player)
	elseif passId == Shop.vip.gamePassId then
		player:SetAttribute("VIP", true)
		notify:FireClient(player, "VIP включён: +15% монет за заезды")
	end
end)

-- Покупки за Robux (Developer Products): строго один раз
MarketplaceService.ProcessReceipt = function(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player or not PlayerData.peek(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local id = tostring(receipt.PurchaseId)
	if PlayerData.receiptDone(player, id) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if receipt.ProductId == Shop.case.productId then
		openCase(player)
	elseif receipt.ProductId == Shop.toolBundle.productId then
		PlayerData.addTools(player, Shop.toolBundle.tools)
		notify:FireClient(player, "Набор снаряжения в запасе!")
	else
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	PlayerData.markReceipt(player, id)
	PlayerData.save(player)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- при входе: статус VIP / стартер-пак, можно ли Robux-кейсы (для интерфейса)
local function onJoin(player: Player)
	PlayerData.get(player)
	if not player.Parent then
		return
	end
	player:SetAttribute("RobuxCasesHidden", Monetization.paidRandomRestricted(player) or Shop.case.productId == 0)
	if Monetization.hasPass(player, Shop.vip.gamePassId, "OR_TestVIP") then
		player:SetAttribute("VIP", true)
	end
	if Monetization.hasPass(player, Shop.starterPack.gamePassId, "OR_TestStarter") then
		player:SetAttribute("StarterPack", true)
		grantStarter(player)
	end
end
Players.PlayerAdded:Connect(onJoin)
for _, p in Players:GetPlayers() do
	task.spawn(onJoin, p)
end
Players.PlayerRemoving:Connect(function(player)
	last[player] = nil
end)

-- Studio: game.ServerStorage.OR_LobbyHook:Invoke("coins", 1000) / ("case")
if game:GetService("RunService"):IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "OR_LobbyHook"
	hook.OnInvoke = function(command: string, value: any)
		local player = Players:GetPlayers()[1]
		if not player then
			return "no player"
		end
		if command == "coins" then
			PlayerData.addCoins(player, tonumber(value) or 1000)
			return player:GetAttribute("Coins")
		elseif command == "case" then
			openCase(player)
			return "opened"
		end
		return "unknown"
	end
	hook.Parent = game:GetService("ServerStorage")
end
