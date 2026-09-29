local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))

local CONFIG = {
	StartMoney = 100,
	StoreName = "PlayerData_v1",
	AutoSaveSeconds = 60,
	LoadAttempts = 3,
}

local store = DataStoreService:GetDataStore(CONFIG.StoreName)

local sessions = {}

local function keyFor(player)
	return "Player_" .. player.UserId
end

local function newData()
	-- Beakers это инвентарь мензурок: {[вид_ДНК] = количество}, например {Garden = 3, GardenRare = 1}.
	return {Money = CONFIG.StartMoney, Beakers = {}, Weapons = {}}
end

local function saveData(player)
	local s = sessions[player]
	if not s or not s.Loaded then
		return true
	end
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(player), function()
			return s.Data
		end)
	end)
	if ok then
		s.Dirty = false
	else
		warn("Не удалось сохранить данные игрока " .. player.Name .. ": " .. tostring(err))
	end
	return ok
end

-- Выставляет игроку атрибуты: "Beakers" (всего) и "Beakers_<вид>" по каждому виду.
-- Их читает интерфейс на клиенте.
local function updateBeakerAttributes(player, inventory)
	local total = 0
	for _, typeId in ipairs(BeakerTypes.Order) do
		local n = inventory[typeId] or 0
		total += n
		player:SetAttribute(BeakerTypes.AttributeName(typeId), n)
	end
	player:SetAttribute("Beakers", total)
end

local function onPlayerAdded(player)
	local session = {Data = nil, Loaded = false, Dirty = false}
	sessions[player] = session

	local ok, result
	for attempt = 1, CONFIG.LoadAttempts do
		ok, result = pcall(function()
			return store:GetAsync(keyFor(player))
		end)
		if ok then break end
		warn("Загрузка данных, попытка " .. attempt .. " не удалась: " .. tostring(result))
		task.wait(1)
	end

	if not player.Parent then
		sessions[player] = nil
		return
	end

	if ok then
		if result == nil then
			session.Data = newData()
			session.Loaded = true
			saveData(player)
		else
			session.Data = result
			session.Loaded = true
			if type(session.Data.Money) ~= "number" then
				session.Data.Money = CONFIG.StartMoney
			end
			-- Старые сохранения хранили мензурки просто числом. Переносим их в обычную ДНК огорода.
			if type(session.Data.Beakers) == "number" then
				local old = session.Data.Beakers
				session.Data.Beakers = {}
				if old > 0 then
					session.Data.Beakers[BeakerTypes.Default] = old
				end
				session.Dirty = true
			elseif type(session.Data.Beakers) ~= "table" then
				session.Data.Beakers = {}
			end
			if type(session.Data.Weapons) ~= "table" then
				session.Data.Weapons = {}
			end
		end
	else
		session.Data = newData()
		warn("DataStore недоступен. Прогресс этого игрока в этой сессии сохранён не будет. "
			.. "Проверь: игра сохранена в Roblox и включён Studio Access to API Services (Game Settings, Security).")
	end

	player:SetAttribute("Money", session.Data.Money)
	updateBeakerAttributes(player, session.Data.Beakers)
end

local function onPlayerRemoving(player)
	saveData(player)
	sessions[player] = nil
end

local function getMoney(player)
	local s = sessions[player]
	return s and s.Data and s.Data.Money or 0
end

local function setMoney(player, amount)
	local s = sessions[player]
	if not s or not s.Data then return false end
	amount = math.max(0, math.floor(amount))
	s.Data.Money = amount
	s.Dirty = true
	player:SetAttribute("Money", amount)
	return true
end

local function validAmount(amount)
	return type(amount) == "number" and amount == amount and amount >= 0
end

-- Сколько мензурок вида typeId у игрока. Без typeId возвращает общее количество.
local function getBeakers(player, typeId)
	local s = sessions[player]
	if not s or not s.Data then return 0 end
	local inventory = s.Data.Beakers
	if typeId then
		return inventory[typeId] or 0
	end
	local total = 0
	for _, n in pairs(inventory) do
		total += n
	end
	return total
end

-- Добавляет (или при отрицательном amount забирает) мензурки вида typeId.
-- Если typeId не указан, считается обычной ДНК огорода.
local function addBeakers(player, amount, typeId)
	typeId = typeId or BeakerTypes.Default
	if not BeakerTypes.IsValid(typeId) then return false end
	if type(amount) ~= "number" or amount ~= amount then return false end
	local s = sessions[player]
	if not s or not s.Data then return false end
	local inventory = s.Data.Beakers
	local newCount = math.max(0, (inventory[typeId] or 0) + math.floor(amount))
	inventory[typeId] = newCount > 0 and newCount or nil
	s.Dirty = true
	updateBeakerAttributes(player, inventory)
	return true
end

-- Копия всего инвентаря мензурок {[вид] = количество}.
local function getBeakerInventory(player)
	local s = sessions[player]
	if not s or not s.Data then return {} end
	return table.clone(s.Data.Beakers)
end

local function getOwnedWeapons(player)
	local s = sessions[player]
	if not s or not s.Data or not s.Data.Weapons then return {} end
	return s.Data.Weapons
end

local function addOwnedWeapon(player, weaponId)
	local s = sessions[player]
	if not s or not s.Data then return false end
	s.Data.Weapons = s.Data.Weapons or {}
	for _, id in ipairs(s.Data.Weapons) do
		if id == weaponId then return true end
	end
	table.insert(s.Data.Weapons, weaponId)
	s.Dirty = true
	return true
end

_G.Money = {
	Get = getMoney,
	Set = setMoney,
	Add = function(player, amount)
		if not validAmount(amount) then return false end
		return setMoney(player, getMoney(player) + amount)
	end,
	Spend = function(player, amount)
		if not validAmount(amount) then return false end
		if getMoney(player) < amount then return false end
		return setMoney(player, getMoney(player) - amount)
	end,
	GetBeakers = getBeakers,
	AddBeakers = addBeakers,
	GetBeakerInventory = getBeakerInventory,
	GetOwnedWeapons = getOwnedWeapons,
	AddOwnedWeapon = addOwnedWeapon,
}

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

task.spawn(function()
	while true do
		task.wait(CONFIG.AutoSaveSeconds)
		for player, s in pairs(sessions) do
			if s.Dirty then
				saveData(player)
			end
		end
	end
end)

game:BindToClose(function()
	for player, s in pairs(sessions) do
		if s.Dirty then
			saveData(player)
		end
	end
end)
