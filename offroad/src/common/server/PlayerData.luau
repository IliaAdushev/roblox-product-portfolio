--!strict
-- Данные игрока (одни на лобби и все карты). ProfileStore с блокировкой сессии: игрок постоянно
-- телепортируется между серверами, и блокировка не даёт данным задвоиться или потеряться.
-- Без доступа к DataStore (неопубликованная плейс в Studio) ProfileStore сам работает "понарошку".
-- Ключевые значения дублируются атрибутами игрока для интерфейса: Coins, SelectedCar, OwnedCars, ToolStock.
-- Одна валюта: монеты (за прогресс миссии, тратятся на кейсы и снаряжение).

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileStore = require(ServerScriptService:WaitForChild("ServerPackages"):WaitForChild("ProfileStore"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local VehiclesConfig = require(Shared.Config.Vehicles)
local Tools = require(Shared.Config.Tools)

export type CarData = {
	distanceKm: number,
}

export type Data = {
	version: number,
	coins: number,
	tools: { [string]: number }, -- купленное снаряжение (сверх бесплатного)
	selectedCar: string,
	cars: { [string]: CarData },
	ownedCosmetics: { [string]: boolean },
	discovered: { [string]: { [string]: boolean } },
	stats: { [string]: number },
	processedReceipts: { [string]: boolean },
}

local function newCar(): CarData
	return { distanceKm = 0 }
end

local TEMPLATE: Data = {
	version = 2,
	coins = 0,
	tools = {},
	selectedCar = VehiclesConfig.default,
	cars = { [VehiclesConfig.default] = newCar() },
	ownedCosmetics = {},
	discovered = { cabins = {}, viewpoints = {}, crates = {}, trails = {}, animals = {} },
	stats = {},
	processedReceipts = {},
}

local store = ProfileStore.New("OffroadPlayer_v2", TEMPLATE)
local profiles: { [Player]: any } = {}
local waiting: { [Player]: { thread } } = {}

local PlayerData = {}

local HttpService = game:GetService("HttpService")

local function mirror(player: Player, data: Data)
	player:SetAttribute("Coins", data.coins)
	player:SetAttribute("SelectedCar", data.selectedCar)
	local owned = {}
	for id in data.cars do
		table.insert(owned, id)
	end
	table.sort(owned)
	player:SetAttribute("OwnedCars", table.concat(owned, ","))
	player:SetAttribute("ToolStock", HttpService:JSONEncode(data.tools))
end

local function onPlayer(player: Player)
	local profile = store:StartSessionAsync("Player_" .. player.UserId, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if not profile then
		player:Kick("Не удалось загрузить сохранение, зайди ещё раз")
		return
	end
	profile:AddUserId(player.UserId)
	profile:Reconcile()
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick("Сохранение открыто на другом сервере, зайди ещё раз")
	end)
	if player.Parent ~= Players then
		profile:EndSession()
		return
	end
	profiles[player] = profile
	mirror(player, profile.Data)
	player:SetAttribute("DataLoaded", true)
	for _, thread in waiting[player] or {} do
		task.spawn(thread)
	end
	waiting[player] = nil
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayer, p)
end
-- Кто хочет записать что-то в профиль при выходе игрока (например, монеты заезда)
local leaveHooks: { (Player) -> () } = {}
function PlayerData.beforeLeave(fn: (Player) -> ())
	table.insert(leaveHooks, fn)
end

Players.PlayerRemoving:Connect(function(player)
	for _, fn in leaveHooks do
		pcall(fn, player)
	end
	local profile = profiles[player]
	profiles[player] = nil
	waiting[player] = nil
	if profile then
		profile:EndSession()
	end
end)

-- Данные игрока (ждёт загрузки, максимум 20 с). nil, если игрок ушёл.
function PlayerData.get(player: Player): Data?
	local profile = profiles[player]
	if profile then
		return profile.Data
	end
	if player.Parent ~= Players then
		return nil
	end
	local list = waiting[player] or {}
	waiting[player] = list
	local thread = coroutine.running()
	table.insert(list, thread)
	task.delay(20, function()
		if coroutine.status(thread) == "suspended" then
			task.spawn(thread)
		end
	end)
	coroutine.yield()
	local p = profiles[player]
	return if p then p.Data else nil
end

-- Данные, если уже загружены (без ожидания)
function PlayerData.peek(player: Player): Data?
	local profile = profiles[player]
	return if profile then profile.Data else nil
end

function PlayerData.addCoins(player: Player, amount: number): boolean
	local data = PlayerData.peek(player)
	if not data or amount ~= amount then
		return false
	end
	data.coins = math.max(0, data.coins + math.floor(amount))
	mirror(player, data)
	return true
end

-- Купить снаряжение за монеты (одна штука)
function PlayerData.buyTool(player: Player, toolId: string): (boolean, string?)
	local data = PlayerData.peek(player)
	local def = Tools.list[toolId]
	if not data or not def then
		return false, "нет такого снаряжения"
	end
	if data.coins < def.price then
		return false, "не хватает монет"
	end
	data.coins -= def.price
	data.tools[toolId] = (data.tools[toolId] or 0) + 1
	mirror(player, data)
	return true, nil
end

-- Потратить купленное снаряжение (когда бесплатное кончилось)
function PlayerData.useStock(player: Player, toolId: string): boolean
	local data = PlayerData.peek(player)
	if not data or (data.tools[toolId] or 0) <= 0 then
		return false
	end
	data.tools[toolId] -= 1
	mirror(player, data)
	return true
end

function PlayerData.stock(player: Player, toolId: string): number
	local data = PlayerData.peek(player)
	return if data then data.tools[toolId] or 0 else 0
end

function PlayerData.addStat(player: Player, name: string, amount: number)
	local data = PlayerData.peek(player)
	if data then
		data.stats[name] = (data.stats[name] or 0) + amount
	end
end

-- Отметить находку (хижина, видовая точка, ящик...). true, если впервые.
function PlayerData.discover(player: Player, kind: string, id: string): boolean
	local data = PlayerData.peek(player)
	if not data then
		return false
	end
	local list = data.discovered[kind]
	if not list then
		list = {}
		data.discovered[kind] = list
	end
	if list[id] then
		return false
	end
	list[id] = true
	return true
end

function PlayerData.ownsCar(player: Player, classId: string): boolean
	local data = PlayerData.peek(player)
	return data ~= nil and data.cars[classId] ~= nil
end

function PlayerData.unlockCar(player: Player, classId: string): boolean
	local data = PlayerData.peek(player)
	if not data or data.cars[classId] or not VehiclesConfig.classes[classId] then
		return false
	end
	data.cars[classId] = newCar()
	mirror(player, data)
	return true
end

function PlayerData.selectCar(player: Player, classId: string): boolean
	local data = PlayerData.peek(player)
	if not data or not data.cars[classId] then
		return false
	end
	data.selectedCar = classId
	mirror(player, data)
	return true
end

-- Выдать машину из кейса: true = новая, false = уже была (повтор)
function PlayerData.grantCar(player: Player, classId: string): boolean
	local data = PlayerData.peek(player)
	if not data or not VehiclesConfig.classes[classId] then
		return false
	end
	if data.cars[classId] then
		return false
	end
	data.cars[classId] = newCar()
	mirror(player, data)
	return true
end

-- Положить снаряжение в запас: { planks = 5, ... }
function PlayerData.addTools(player: Player, tools: { [string]: number })
	local data = PlayerData.peek(player)
	if not data then
		return
	end
	for id, n in tools do
		if Tools.list[id] then
			data.tools[id] = (data.tools[id] or 0) + n
		end
	end
	mirror(player, data)
end

-- Списать монеты (кейс, лавка). false, если не хватает.
function PlayerData.spendCoins(player: Player, amount: number): boolean
	local data = PlayerData.peek(player)
	if not data or data.coins < amount then
		return false
	end
	data.coins -= amount
	mirror(player, data)
	return true
end

-- Покупка за Robux выдаётся строго один раз (ProcessReceipt может прийти повторно)
function PlayerData.receiptDone(player: Player, purchaseId: string): boolean
	local data = PlayerData.peek(player)
	return data ~= nil and data.processedReceipts[purchaseId] == true
end
function PlayerData.markReceipt(player: Player, purchaseId: string)
	local data = PlayerData.peek(player)
	if data then
		data.processedReceipts[purchaseId] = true
	end
end

-- Лучшее время восхождения (секунды, меньше = лучше)
function PlayerData.recordBestTime(player: Player, seconds: number)
	local data = PlayerData.peek(player)
	if data then
		local cur = data.stats.bestTime
		if not cur or seconds < cur then
			data.stats.bestTime = seconds
		end
	end
end

function PlayerData.stat(player: Player, name: string): number?
	local data = PlayerData.peek(player)
	return if data then data.stats[name] else nil
end

-- Сохранить сейчас (перед телепортом ProfileStore и так сохраняет при выходе)
function PlayerData.save(player: Player)
	local profile = profiles[player]
	if profile then
		profile:Save()
	end
end

return PlayerData
