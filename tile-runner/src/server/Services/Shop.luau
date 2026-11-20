-- Магазин: покупки за деньги из забегов (ремоут Buy) и возрождение за Robux (developer product).
-- Что куплено, лежит в сохранении (d.Shop) и в атрибутах игрока TR_S_<id>.
-- Цены и предметы: Config.Shop.Items.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local An = require(script.Parent.Parent.Lib.Analytics)

local Shop = {}

local PlayerData, Runs

local byId = {}
for _, item in Config.Shop.Items do
	byId[item.id] = item
end

-- сколько стоит следующая покупка (nil = больше нельзя)
function Shop.priceOf(item, have: number): number?
	if item.kind == "ability" then
		return if have >= 1 then nil else item.price
	elseif item.kind == "passive" then
		return item.prices[have + 1]
	else
		return if have >= 99 then nil else item.price
	end
end

function Shop.count(p: Player, id: string): number
	local d = PlayerData.get(p)
	return if d then d.Shop[id] or 0 else 0
end

function Shop.has(p: Player, id: string): boolean
	return Shop.count(p, id) > 0
end

-- бонус пассивки: уровень × per
function Shop.passive(p: Player, id: string): number
	local item = byId[id]
	return Shop.count(p, id) * (item and item.per or 0)
end

-- потратить один расходник; true если был
function Shop.take(p: Player, id: string): boolean
	if Shop.count(p, id) <= 0 then
		return false
	end
	PlayerData.update(p, function(d)
		d.Shop[id] -= 1
	end)
	return true
end

local function buy(p: Player, id: any)
	if typeof(id) ~= "string" or p:GetAttribute("TR_State") ~= "lobby" then
		return
	end
	local item = byId[id]
	local d = PlayerData.get(p)
	if not item or not d then
		return
	end
	local price = Shop.priceOf(item, d.Shop[id] or 0)
	local money = p:GetAttribute("TR_Money") or 0
	if not price or money < price then
		return
	end
	An.add(p, "TR_Money", -price, "Shop", id)
	PlayerData.update(p, function(data)
		data.Money = p:GetAttribute("TR_Money") or data.Money
		data.Shop[id] = (data.Shop[id] or 0) + 1
	end)
	-- покупку сохраняем сразу, а не через минуту: вышел из игры = не пропадёт
	task.spawn(PlayerData.save, p)
end

-- покупка за Robux: сейчас только возрождение. Повторную выдачу отсекаем по PurchaseId.
local function processReceipt(info)
	local p = Players:GetPlayerByUserId(info.PlayerId)
	local d = p and PlayerData.get(p)
	if not p or not d then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if table.find(d.Receipts, info.PurchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if info.ProductId == Config.Shop.ReviveProductId then
		PlayerData.update(p, function(data)
			table.insert(data.Receipts, info.PurchaseId)
			while #data.Receipts > 20 do
				table.remove(data.Receipts, 1)
			end
			data.Shop.Revive += 1
		end)
		An.event(p, "Robux_Revive", info.CurrencySpent)
		PlayerData.save(p)
		-- если игрок сейчас ждёт возрождения, возрождаем сразу
		Runs.reviveIfPending(p)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function Shop.promptRevive(p: Player): boolean
	local id = Config.Shop.ReviveProductId
	if id == 0 then
		return false
	end
	MarketplaceService:PromptProductPurchase(p, id)
	return true
end

function Shop.init(_, services)
	PlayerData = services.PlayerData
	Runs = services.Runs
end

function Shop.start()
	Net.event("Buy").OnServerEvent:Connect(buy)
	MarketplaceService.ProcessReceipt = processReceipt
end

return Shop
