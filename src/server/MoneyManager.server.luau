local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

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
	return {Money = CONFIG.StartMoney, Beakers = 0, Weapons = {}}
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
			if type(session.Data.Beakers) ~= "number" then
				session.Data.Beakers = 0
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
	player:SetAttribute("Beakers", session.Data.Beakers)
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

local function getBeakers(player)
	local s = sessions[player]
	return s and s.Data and s.Data.Beakers or 0
end

local function addBeakers(player, amount)
	local s = sessions[player]
	if not s or not s.Data then return false end
	s.Data.Beakers = math.max(0, (s.Data.Beakers or 0) + amount)
	s.Dirty = true
	player:SetAttribute("Beakers", s.Data.Beakers)
	return true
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
