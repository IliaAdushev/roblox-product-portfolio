--!strict
-- Покупки за Robux (задача Мт2, Б44, Б45). Товары Developer Products (Config.Donate.Products).
-- ОДИН MarketplaceService.ProcessReceipt на всю игру (лобби и забег одинаково). Каждая покупка выдаётся ровно один раз:
-- id чека запоминается на аккаунте (PlayerData.GrantReceipt) раньше выдачи, повтор того же чека ничего не выдаёт.
-- PurchaseGranted возвращается только после записи на аккаунт.
-- Что именно покупают, сервер запоминает в момент нажатия: «ожидающая покупка» на игроке (Donate.Request). Клиент только
-- просит (канал DonateRemotes.Request: вид, что), сервер проверяет и сам открывает окно покупки.
--   виды: "Upgrade" (id улучшения: +1 уровень), "WeaponPool" (id оружия в пул), "WeaponStart" (id оружия: купить и сделать
--   стартовым), "Revive" (возрождение; выдаёт PlayerHealth через SetReviveHandler, только на сервере забега).
-- Если ожидание потерялось (игрок вышел, перезашёл, прошло PendingLife секунд), а оплата пришла: выдать нечего, оплата
-- записывается в аккаунт в список lost (вид, что, когда) и в Output (warn); чек считается обработанным, повтора не будет.
-- Окно покупки: MarketplaceService.PromptProductPurchaseFinished снимает ожидание. Пока окно возрождения открыто,
-- PlayerHealth не показывает экран смерти (Donate.HasPendingRevive).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local PlayerData = require(ServerScriptService:WaitForChild("PlayerData"))

local DN = Config.Donate
local UP = Config.Upgrades

type Pending = { kind: string, what: string, productId: number, t: number }

local Donate = {}

local pending: { [Player]: Pending } = {}
local lastAsk: { [Player]: number } = {}
local reviveHandler: ((Player) -> boolean)? = nil
local resultRemote: RemoteEvent? = nil
local started = false

-- кто выдаёт возрождение (PlayerHealth, только в забеге)
function Donate.SetReviveHandler(fn: (Player) -> boolean)
	reviveHandler = fn
end

-- id товара по виду; tier только для улучшений (1..5)
local function productFor(kind: string, tier: number?): number
	local P = DN.Products
	if kind == "Upgrade" then
		return P.Upgrade[tier or 0] or 0
	elseif kind == "Revive" then
		return P.Revive
	elseif kind == "WeaponPool" then
		return P.WeaponPool
	elseif kind == "WeaponStart" then
		return P.WeaponStart
	end
	return 0
end

-- обратно: что за товар (вид, ступень цены). Читается каждый раз из Config (id можно поменять на ходу)
local function identify(productId: number): (string?, number?)
	if productId == 0 then
		return nil, nil
	end
	local P = DN.Products
	if productId == P.Revive then
		return "Revive", nil
	elseif productId == P.WeaponPool then
		return "WeaponPool", nil
	elseif productId == P.WeaponStart then
		return "WeaponStart", nil
	end
	for t, id in P.Upgrade do
		if id == productId then
			return "Upgrade", t
		end
	end
	return nil, nil
end

local function reply(player: Player, kind: string, what: string, ok: boolean, code: string)
	if resultRemote then
		resultRemote:FireClient(player, kind, what, ok, code)
	end
end

local function setPendingAttr(player: Player)
	local p = pending[player]
	player:SetAttribute(DN.Attr.Pending, p ~= nil and p.kind == "Revive")
end

-- есть ли у кого-то открытое окно покупки возрождения (экран смерти ждёт)
function Donate.HasPendingRevive(): boolean
	for _, p in pending do
		if p.kind == "Revive" and os.clock() - p.t < DN.PendingTimeout then
			return true
		end
	end
	return false
end

function Donate.PendingOf(player: Player): Pending?
	return pending[player]
end

-- Просьба клиента купить. Проверки здесь, окно покупки открывает сервер. Возвращает (ok, код отказа)
function Donate.Request(player: Player, kind: any, what: any): (boolean, string)
	if typeof(kind) ~= "string" then
		return false, "bad"
	end
	local now = os.clock()
	if lastAsk[player] and now - lastAsk[player] < DN.RequestCooldown then
		return false, "fast"
	end
	lastAsk[player] = now
	if not PlayerData.Ready(player) then
		return false, "notready"
	end
	local tier: number? = nil
	local target = ""
	if kind == "Upgrade" then
		if typeof(what) ~= "string" or not table.find(UP.Order, what) then
			return false, "bad"
		end
		local level = PlayerData.UpgradeLevel(player, what)
		if level >= UP.MaxLevel then
			return false, "max"
		end
		tier = level + 1
		target = what
	elseif kind == "WeaponPool" or kind == "WeaponStart" then
		if typeof(what) ~= "string" or not table.find(Config.Levels.AllWeapons, what) then
			return false, "bad"
		end
		if PlayerData.Owns(player, what) then
			return false, "owned"
		end
		target = what
	elseif kind == "Revive" then
		if not reviveHandler then
			return false, "norun"
		end
		if player:GetAttribute("Fallen") ~= true then
			return false, "notfallen"
		end
		if (ReplicatedStorage:GetAttribute(DN.Attr.Used) or 0) >= DN.ReviveMax then
			return false, "limit"
		end
		target = "revive"
	else
		return false, "bad"
	end
	local productId = productFor(kind, tier)
	if productId == 0 then
		return false, "noproduct" -- товар ещё не создан
	end
	pending[player] = { kind = kind, what = target, productId = productId, t = now }
	setPendingAttr(player)
	local ok, err = pcall(function()
		MarketplaceService:PromptProductPurchase(player, productId)
	end)
	if not ok then
		warn("[Grimforge] донат: окно покупки не открылось: " .. tostring(err))
		pending[player] = nil
		setPendingAttr(player)
		return false, "prompt"
	end
	return true, "ok"
end

-- Обработчик чеков. Вызывается Roblox; в проверках его можно вызвать напрямую с тестовым чеком.
function Donate.Process(info: { [string]: any }): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- игрок вышел: Roblox повторит, когда он зайдёт
	end
	local kind, tier = identify(info.ProductId)
	if not kind then
		warn("[Grimforge] донат: неизвестный товар " .. tostring(info.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if kind == "Revive" and not reviveHandler then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- возрождение выдаёт только сервер забега
	end
	local receiptId = tostring(info.PurchaseId)
	local want = pending[player]
	local what = if want and want.kind == kind then want.what else ""
	local status = PlayerData.GrantReceipt(player, receiptId, kind, what ~= "" and what or ("tier" .. tostring(tier)), function(): boolean
		if kind == "Revive" then
			return (reviveHandler :: (Player) -> boolean)(player)
		elseif what == "" then
			return false -- ожидание потеряно: выдать нечего (запишется в lost)
		elseif kind == "Upgrade" then
			return PlayerData.GrantUpgrade(player, what)
		elseif kind == "WeaponPool" then
			return PlayerData.GrantWeapon(player, what, false)
		else
			return PlayerData.GrantWeapon(player, what, true)
		end
	end)
	if status == "ok" or status == "dup" then
		if want and want.kind == kind then
			pending[player] = nil
			setPendingAttr(player)
		end
		reply(player, kind, what, true, status)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- только Studio (замеры без настоящего окна покупки): поставить ожидающую покупку так, будто игрок нажал кнопку
function Donate.TestPending(player: Player, kind: string, what: string, productId: number)
	if game:GetService("RunService"):IsStudio() then
		pending[player] = { kind = kind, what = what, productId = productId, t = os.clock() }
		setPendingAttr(player)
	end
end

function Donate.Start()
	if started then
		return
	end
	started = true
	local folder = Instance.new("Folder")
	folder.Name = DN.Remotes
	for _, name in { "Request", "Result" } do
		local ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = folder
		if name == "Result" then
			resultRemote = ev
		else
			ev.OnServerEvent:Connect(function(player, kind, what)
				local ok, code = Donate.Request(player, kind, what)
				if not ok then
					reply(player, if typeof(kind) == "string" then kind else "", if typeof(what) == "string" then what else "", false, code)
				end
			end)
		end
	end
	folder.Parent = ReplicatedStorage
	MarketplaceService.ProcessReceipt = Donate.Process
	-- окно закрыто без покупки (или после неё): ожидание снимается; оплата сама придёт через ProcessReceipt
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number, isPurchased: boolean)
		local player = Players:GetPlayerByUserId(userId)
		local p = player and pending[player]
		if player and p and p.productId == productId and not isPurchased then
			pending[player] = nil
			setPendingAttr(player)
			reply(player, p.kind, p.what, false, "cancel")
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
		lastAsk[player] = nil
	end)
	-- ожидание старше PendingLife секунд забывается (оплата без ожидания пойдёт в lost)
	task.spawn(function()
		while true do
			task.wait(5)
			for pl, p in pending do
				if os.clock() - p.t > DN.PendingLife then
					pending[pl] = nil
					setPendingAttr(pl)
				end
			end
		end
	end)
end

return Donate
