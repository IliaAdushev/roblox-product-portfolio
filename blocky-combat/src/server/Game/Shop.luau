--!strict
-- Арсенал на сервере: покупка за валюту, сундуки, набор Custom, покупки за Robux.
-- Клиент только просит; цены, шансы, владение и списание считает сервер.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local GearConfig = require(Shared.Config.Gear)
local Items = require(Shared.Items)
local WeaponStats = require(Shared.Combat.WeaponStats)
local Net = require(Shared.Net)

local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

export type Result = { [string]: any }

local Shop = {}

local limiter = RateLimiter.new(3, 6)
local random = Random.new()

local function fail(message: string): Result
	return { ok = false, message = message }
end

function Shop.buy(player: Player, id: any): Result
	local item = Items.get(id)
	if not item then
		return fail("Нет такого предмета")
	end
	if not PlayerData.isLoaded(player) then
		return fail("Данные ещё загружаются")
	end
	if PlayerData.owns(player, item.id) then
		return fail("Уже куплено")
	end
	local price = item.price
	if not price then
		return fail("Только из сундука")
	end
	if not PlayerData.spend(player, price) then
		return fail("Не хватает валюты")
	end
	PlayerData.grant(player, item.id)
	return { ok = true, item = item.id }
end

-- Выбрать предмет сундука: сначала редкость по шансам, потом случайный предмет этой редкости.
local function roll(category: string): Items.Item?
	local odds = Items.chestOdds(category)
	local pick = random:NextNumber(0, 100)
	local chosenRarity: string? = nil
	local acc = 0
	for _, rarity in Items.RarityOrder do
		local chance = odds[rarity]
		if chance then
			acc += chance
			chosenRarity = rarity
			if pick <= acc then
				break
			end
		end
	end
	local pool = {}
	for _, item in Items.byCategory(category) do
		if item.rarity == chosenRarity then
			table.insert(pool, item)
		end
	end
	if #pool == 0 then
		return nil
	end
	return pool[random:NextInteger(1, #pool)]
end

-- Выдать содержимое сундука (после оплаты валютой или Robux).
local function grantChest(player: Player, category: string): Result
	local item = roll(category)
	if not item then
		return fail("Сундук пуст")
	end
	local duplicate = PlayerData.owns(player, item.id)
	local refund = 0
	if duplicate then
		refund = Items.refund(item)
		PlayerData.addCurrency(player, refund)
	else
		PlayerData.grant(player, item.id)
	end
	return { ok = true, item = item.id, rarity = item.rarity, duplicate = duplicate, refund = refund }
end

function Shop.openChest(player: Player, category: any): Result
	if type(category) ~= "string" or not table.find(Economy.ChestCategories, category) then
		return fail("Нет такого сундука")
	end
	if not PlayerData.isLoaded(player) then
		return fail("Данные ещё загружаются")
	end
	if not PlayerData.spend(player, Economy.ChestPrice) then
		return fail("Не хватает валюты")
	end
	return grantChest(player, category)
end

-- Набор Custom: основное (оружие или посох), дальнее (необязательно), сап (необязательно).
-- Всё должно быть куплено; щит только с одноручным оружием.
function Shop.setLoadout(player: Player, loadout: any): Result
	if type(loadout) ~= "table" then
		return fail("Неверный набор")
	end
	local primary, ranged, sap = loadout.primary, loadout.ranged, loadout.sap
	if not WeaponStats.exists(primary) or not PlayerData.owns(player, primary) then
		return fail("Основное оружие не куплено")
	end
	local clean: { [string]: string } = { primary = primary }
	if ranged ~= nil then
		local def = if type(ranged) == "string" then GearConfig[ranged] else nil
		if not def or def.category ~= "Ranged" or not PlayerData.owns(player, ranged) then
			return fail("Дальнее оружие не куплено")
		end
		clean.ranged = ranged
	end
	if sap ~= nil then
		local def = if type(sap) == "string" then GearConfig[sap] else nil
		if not def or def.category ~= "Sap" or not PlayerData.owns(player, sap) then
			return fail("Сап не куплен")
		end
		if def.kind == "Shield" and WeaponStats.get(primary).twoHanded then
			return fail("Щит только с одноручным оружием")
		end
		clean.sap = sap
	end
	PlayerData.setLoadout(player, clean)
	return { ok = true }
end

local function onRequest(player: Player, action: any, arg: any): Result
	if not limiter:allow(player) then
		return fail("Слишком часто")
	end
	if action == "Buy" then
		return Shop.buy(player, arg)
	elseif action == "OpenChest" then
		return Shop.openChest(player, arg)
	elseif action == "SetLoadout" then
		return Shop.setLoadout(player, arg)
	end
	return fail("Неизвестное действие")
end

-- Robux: выдаём, только если данные загружены, и запоминаем PurchaseId, чтобы не выдать дважды.
local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local product = Economy.RobuxProducts[receipt.ProductId]
	if not player or not product or not PlayerData.isLoaded(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(receipt.PurchaseId)
	if PlayerData.hasReceipt(player, purchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if product.kind == "Item" and product.id then
		PlayerData.grant(player, product.id)
	elseif product.kind == "Chest" and product.category then
		local result = grantChest(player, product.category)
		Net.shopResult():FireClient(player, result)
	elseif product.kind == "Currency" and product.amount then
		PlayerData.addCurrency(player, product.amount)
	end
	PlayerData.addReceipt(player, purchaseId)
	if not PlayerData.saveNow(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function Shop.start()
	Net.shop().OnServerInvoke = onRequest
	MarketplaceService.ProcessReceipt = processReceipt
end

return Shop
