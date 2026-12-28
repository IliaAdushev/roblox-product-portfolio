--!strict
-- Сохранения игрока в DataStore: валюта, купленное оружие, набор Custom, настройки.
--
-- Защита от потери и дюпа:
--   * блокировка сессии: пока игрок на одном сервере, другой сервер его данные не перезапишет;
--   * повторы с нарастающей паузой при сбоях DataStore;
--   * автосейв раз в минуту, сохранение при выходе и при закрытии сервера (BindToClose);
--   * версия схемы и миграция старых данных.
-- Если в Studio не включён доступ к API (Game Settings › Security), данные живут только в памяти.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SettingsConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Settings)
local EconomyConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Economy)

export type Settings = {
	sensitivity: number,
	fov: number,
	volume: number,
	damageNumbers: boolean,
}

export type Data = {
	version: number,
	currency: number,
	owned: { [string]: boolean },
	loadout: { [string]: string }?, -- набор Custom: primary / ranged / sap
	settings: Settings,
	receipts: { string }, -- последние обработанные покупки за Robux (защита от двойной выдачи)
	lock: { job: string, time: number }?,
}

local SCHEMA_VERSION = 1
local STORE_NAME = "BlockyCombat_Players_v1"
local AUTOSAVE_INTERVAL = 60
local LOCK_TIMEOUT = 30 * 60 -- чужая блокировка старше 30 минут считается брошенной (сервер упал)
local MAX_ATTEMPTS = 5

local PlayerData = {}

local store: DataStore? = nil
local profiles: { [Player]: Data } = {}
local loadedEvent = Instance.new("BindableEvent")
local jobId = if RunService:IsStudio() then "studio-" .. HttpService:GenerateGUID(false) else game.JobId

PlayerData.Loaded = loadedEvent.Event -- (player, data)

local function defaultData(): Data
	-- оружие классов есть у всех с самого начала
	local owned: { [string]: boolean } = {}
	for _, id in EconomyConfig.StarterOwned do
		owned[id] = true
	end
	return {
		version = SCHEMA_VERSION,
		currency = 0,
		owned = owned,
		loadout = nil,
		receipts = {},
		settings = {
			sensitivity = SettingsConfig.Sensitivity.Default,
			fov = SettingsConfig.FieldOfView.Default,
			volume = SettingsConfig.Volume.Default,
			damageNumbers = SettingsConfig.DamageNumbers.Default,
		},
		lock = nil,
	}
end

-- Старые версии данных приводим к текущей (сейчас версия одна, но место под миграции есть).
local function migrate(raw: any): Data
	local data = defaultData()
	if type(raw) ~= "table" then
		return data
	end
	if type(raw.currency) == "number" and raw.currency == raw.currency then
		data.currency = math.max(0, math.floor(raw.currency))
	end
	if type(raw.owned) == "table" then
		for id, value in raw.owned do
			if type(id) == "string" and value == true then
				data.owned[id] = true
			end
		end
	end
	if type(raw.loadout) == "table" then
		data.loadout = raw.loadout
	end
	if type(raw.settings) == "table" then
		for key, value in raw.settings do
			if (data.settings :: any)[key] ~= nil and type(value) == type((data.settings :: any)[key]) then
				(data.settings :: any)[key] = value
			end
		end
	end
	if type(raw.receipts) == "table" then
		for _, id in raw.receipts do
			if type(id) == "string" then
				table.insert(data.receipts, id)
			end
		end
	end
	data.lock = raw.lock
	data.version = SCHEMA_VERSION
	return data
end

local function keyOf(player: Player): string
	return "u_" .. player.UserId
end

-- Повтор с нарастающей паузой: 1, 2, 4, 8 секунд.
local function retry<T>(label: string, fn: () -> T): (boolean, T?)
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn(`[PlayerData] {label}: попытка {attempt} не удалась: {result}`)
		if attempt < MAX_ATTEMPTS then
			task.wait(2 ^ (attempt - 1))
		end
	end
	return false, nil
end

-- Клиент читает валюту и настройки из атрибутов игрока.
local function syncAttributes(player: Player, data: Data)
	player:SetAttribute("Currency", data.currency)
	player:SetAttribute("Set_Sensitivity", data.settings.sensitivity)
	player:SetAttribute("Set_FOV", data.settings.fov)
	player:SetAttribute("Set_Volume", data.settings.volume)
	player:SetAttribute("Set_DamageNumbers", data.settings.damageNumbers)
	local owned = {}
	for id in data.owned do
		table.insert(owned, id)
	end
	player:SetAttribute("Owned", HttpService:JSONEncode(owned))
	player:SetAttribute("Loadout", HttpService:JSONEncode(data.loadout or {}))
	player:SetAttribute("DataLoaded", true)
end

local function load(player: Player)
	local s = store
	if not s then
		local data = defaultData()
		profiles[player] = data
		syncAttributes(player, data)
		loadedEvent:Fire(player, data)
		return
	end

	local key = keyOf(player)
	local result: Data? = nil
	for _ = 1, 6 do
		local lockedByOther = false
		local ok = retry("загрузка " .. key, function()
			s:UpdateAsync(key, function(raw: any): any
				local data = migrate(raw)
				local lock = data.lock
				if lock and lock.job ~= jobId and os.time() - lock.time < LOCK_TIMEOUT then
					lockedByOther = true
					return nil -- не трогаем: данные ещё у другого сервера
				end
				data.lock = { job = jobId, time = os.time() }
				result = data
				return data
			end)
			return true
		end)
		if not ok then
			break
		end
		if not lockedByOther then
			break
		end
		result = nil
		task.wait(5) -- другой сервер вот-вот сохранит и отпустит
	end

	if player.Parent == nil then
		return
	end
	if not result then
		player:Kick("Не удалось загрузить сохранение. Перезайди через минуту.")
		return
	end
	local data = result :: Data
	profiles[player] = data
	syncAttributes(player, data)
	loadedEvent:Fire(player, data)
end

-- release = true: игрок уходит, снимаем блокировку.
local function save(player: Player, release: boolean)
	local data = profiles[player]
	local s = store
	if not data or not s then
		return
	end
	local key = keyOf(player)
	retry("сохранение " .. key, function()
		s:UpdateAsync(key, function(raw: any): any
			local current = migrate(raw)
			local lock = current.lock
			if lock and lock.job ~= jobId then
				warn(`[PlayerData] {key}: блокировка у другого сервера, сохранение пропущено`)
				return nil
			end
			data.lock = if release then nil else { job = jobId, time = os.time() }
			return data
		end)
		return true
	end)
end

function PlayerData.get(player: Player): Data?
	return profiles[player]
end

function PlayerData.owns(player: Player, id: string): boolean
	local data = profiles[player]
	return data ~= nil and data.owned[id] == true
end

function PlayerData.grant(player: Player, id: string)
	local data = profiles[player]
	if data then
		data.owned[id] = true
		syncAttributes(player, data)
	end
end

-- Списать валюту. false = не хватает.
function PlayerData.spend(player: Player, amount: number): boolean
	local data = profiles[player]
	if not data or amount ~= amount or amount < 0 or data.currency < amount then
		return false
	end
	data.currency -= math.floor(amount)
	syncAttributes(player, data)
	return true
end

function PlayerData.setLoadout(player: Player, loadout: { [string]: string })
	local data = profiles[player]
	if data then
		data.loadout = loadout
		syncAttributes(player, data)
	end
end

function PlayerData.getLoadout(player: Player): { [string]: string }?
	local data = profiles[player]
	return if data then data.loadout else nil
end

-- Покупки за Robux: была ли уже выдача по этому PurchaseId.
function PlayerData.hasReceipt(player: Player, purchaseId: string): boolean
	local data = profiles[player]
	return data ~= nil and table.find(data.receipts, purchaseId) ~= nil
end

function PlayerData.addReceipt(player: Player, purchaseId: string)
	local data = profiles[player]
	if data then
		table.insert(data.receipts, purchaseId)
		while #data.receipts > 100 do
			table.remove(data.receipts, 1)
		end
	end
end

function PlayerData.isLoaded(player: Player): boolean
	return profiles[player] ~= nil
end

-- Сохранить сейчас (после покупки за Robux, чтобы выдача не потерялась).
function PlayerData.saveNow(player: Player): boolean
	local data = profiles[player]
	local s = store
	if not data then
		return false
	end
	if not s then
		return true -- в Studio без DataStore считаем сохранённым
	end
	local key = keyOf(player)
	local ok = retry("сохранение покупки " .. key, function()
		s:UpdateAsync(key, function(raw: any): any
			local current = migrate(raw)
			local lock = current.lock
			if lock and lock.job ~= jobId then
				error("блокировка у другого сервера")
			end
			data.lock = { job = jobId, time = os.time() }
			return data
		end)
		return true
	end)
	return ok
end

function PlayerData.addCurrency(player: Player, amount: number)
	local data = profiles[player]
	if not data or amount ~= amount or amount <= 0 then
		return
	end
	data.currency += math.floor(amount)
	syncAttributes(player, data)
end

-- Принимает настройки от клиента: только известные поля, только числа в допустимых пределах.
function PlayerData.setSettings(player: Player, incoming: any)
	local data = profiles[player]
	if not data or type(incoming) ~= "table" then
		return
	end
	local function number(value: any, cfg: { Min: number, Max: number }): number?
		if type(value) ~= "number" or value ~= value then
			return nil
		end
		return math.clamp(value, cfg.Min, cfg.Max)
	end
	local s = data.settings
	s.sensitivity = number(incoming.sensitivity, SettingsConfig.Sensitivity) or s.sensitivity
	s.fov = number(incoming.fov, SettingsConfig.FieldOfView) or s.fov
	s.volume = number(incoming.volume, SettingsConfig.Volume) or s.volume
	if type(incoming.damageNumbers) == "boolean" then
		s.damageNumbers = incoming.damageNumbers
	end
	syncAttributes(player, data)
end

function PlayerData.start()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and RunService:IsStudio() then
		-- В Studio без "Enable Studio Access to API Services" запросы падают: тогда работаем в памяти.
		local probeOk, probeError = pcall(function()
			return result:GetAsync("probe")
		end)
		if not probeOk then
			warn("[PlayerData] В Studio нет доступа к DataStore, данные не сохраняются: " .. tostring(probeError))
			ok = false
		end
	end
	if ok then
		store = result
	else
		warn("[PlayerData] DataStore недоступен, данные не сохраняются: " .. tostring(result))
	end

	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		save(player, true)
		profiles[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for player in profiles do
				task.spawn(save, player, false)
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				save(player, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerData
