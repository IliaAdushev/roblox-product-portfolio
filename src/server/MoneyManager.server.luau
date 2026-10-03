local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))
local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))

local CONFIG = {
	StartMoney = 5000,
	StoreName = "PlayerData_v1",
	AutoSaveSeconds = 60,
	LoadAttempts = 5,
	SaveAttempts = 3,
	-- Блокировка сессии: пока игрок на одном сервере, другой сервер его данные не грузит.
	-- Если сервер упал и не снял блокировку, через столько секунд она считается протухшей.
	LockStaleSeconds = 180,
	ShutdownWaitSeconds = 25,
}

local store = DataStoreService:GetDataStore(CONFIG.StoreName)
local jobId = game.JobId

local sessions = {}

local function keyFor(player)
	return "Player_" .. player.UserId
end

local function newData()
	-- Beakers это инвентарь мензурок: {[вид_ДНК] = количество}, например {Garden = 3, GardenRare = 1}.
	-- Mutants это список мутантов игрока: {{Id = "...", Type = "Tomato", Placed = true, Level = 2}, ...} (Level нет = ур. 1).
	-- Placed = true у мутанта значит, что он стоит на базе и приносит доход.
	-- Equipment это купленная экипировка: {"Boots", "Gloves"}.
	-- LastOnline это время последнего сохранения, по нему считается доход вне игры.
	-- Equipped это надетое снаряжение (часть купленного). BaseLevel это стадия дома, BaseUpgrades купленные улучшения.
	return {Money = CONFIG.StartMoney, Beakers = {}, Weapons = {}, Mutants = {}, Equipment = {}, Equipped = {}, BaseLevel = 1}
end

-- Чинит и обновляет старые сохранения до текущего формата.
local function migrate(data)
	if type(data.Money) ~= "number" then
		data.Money = CONFIG.StartMoney
	end
	-- Старые сохранения хранили мензурки просто числом. Переносим их в обычную ДНК огорода.
	if type(data.Beakers) == "number" then
		local old = data.Beakers
		data.Beakers = {}
		if old > 0 then
			data.Beakers[BeakerTypes.Default] = old
		end
	elseif type(data.Beakers) ~= "table" then
		data.Beakers = {}
	end
	-- Мензурки старых видов (огород/лес) превращаем в ДНК существ, неизвестные виды убираем.
	for oldId, count in pairs(table.clone(data.Beakers)) do
		if not BeakerTypes.IsValid(oldId) then
			data.Beakers[oldId] = nil
			local newId = BeakerTypes.Legacy[oldId]
			if newId and type(count) == "number" and count > 0 then
				data.Beakers[newId] = (data.Beakers[newId] or 0) + count
			end
		end
	end
	if type(data.Weapons) ~= "table" then
		data.Weapons = {}
	end
	if type(data.Mutants) ~= "table" then
		data.Mutants = {}
	end
	-- Золотых мутантов больше нет: старый золотой становится мутантом на ступень реже.
	-- Мутант неизвестного вида (например, удалённого) становится Помидорчиком.
	for _, m in ipairs(data.Mutants) do
		if m.Golden then
			m.Type = MutantTypes.GoldenUpgrade[m.Type] or m.Type
		end
		m.Golden = nil
		if not MutantTypes.Types[m.Type] then
			m.Type = "Tomato"
		end
	end
	if type(data.Equipment) ~= "table" then
		data.Equipment = {}
	end
	-- Раньше купленное снаряжение было надето всегда: при переходе надеваем всё купленное.
	if type(data.Equipped) ~= "table" then
		data.Equipped = table.clone(data.Equipment)
	end
	if type(data.BaseLevel) ~= "number" then
		data.BaseLevel = 1
	end
	-- Купленные улучшения дома текущей стадии: {[id] = true}.
	if type(data.BaseUpgrades) ~= "table" then
		data.BaseUpgrades = {}
	end
	-- Companion: Id мутанта, которого игрок взял с собой (или нет поля).
	if type(data.Companion) ~= "string" then
		data.Companion = nil
	end
	return data
end

local function lockIsFresh(lock)
	return type(lock) == "table" and lock.JobId ~= jobId and type(lock.Time) == "number"
		and os.time() - lock.Time < CONFIG.LockStaleSeconds
end

-- Сохраняет данные игрока. release = true снимает блокировку (игрок ушёл или сервер закрывается).
local function saveData(player, release)
	local s = sessions[player]
	if not s or not s.Loaded then
		return true
	end
	local delaySeconds = 1
	for attempt = 1, CONFIG.SaveAttempts do
		local ok, err = pcall(function()
			store:UpdateAsync(keyFor(player), function(old)
				-- Данные уже захватил другой сервер: не затираем их своей старой копией.
				if old and lockIsFresh(old.Lock) then
					return nil
				end
				-- Если игрок уже уходит, любое сохранение (даже запоздавшее автосохранение) снимает блокировку.
				local unlock = release or s.Leaving
				s.Data.Lock = (not unlock) and {JobId = jobId, Time = os.time()} or nil
				s.Data.LastOnline = os.time()
				return s.Data
			end)
		end)
		if ok then
			s.Dirty = false
			return true
		end
		warn("Сохранение " .. player.Name .. ", попытка " .. attempt .. " не удалась: " .. tostring(err))
		if attempt < CONFIG.SaveAttempts then
			task.wait(delaySeconds)
			delaySeconds *= 2
		end
	end
	return false
end

-- Загружает данные и сразу ставит блокировку. Возвращает "ok", "locked" или "failed".
local function loadData(player)
	local result = nil
	local status = "failed"
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(player), function(old)
			if old and lockIsFresh(old.Lock) then
				status = "locked"
				return nil
			end
			local data = migrate(old or newData())
			data.Lock = {JobId = jobId, Time = os.time()}
			result = data
			status = "ok"
			return data
		end)
	end)
	if not ok then
		warn("Загрузка данных " .. player.Name .. " не удалась: " .. tostring(err))
		return "failed", nil
	end
	return status, result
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

	local status, data = "failed", nil
	local delaySeconds = 1
	for attempt = 1, CONFIG.LoadAttempts do
		status, data = loadData(player)
		if status == "ok" then break end
		-- "locked": прошлый сервер ещё сохраняет игрока, ждём и пробуем снова.
		if attempt < CONFIG.LoadAttempts then
			task.wait(delaySeconds)
			delaySeconds = math.min(delaySeconds * 2, 8)
		end
		if not player.Parent then break end
	end

	if not player.Parent then
		sessions[player] = nil
		return
	end

	if status == "ok" then
		session.Data = data
		session.Loaded = true
		-- Сколько секунд игрок был вне игры (для дохода мутантов офлайн).
		if type(data.LastOnline) == "number" then
			session.OfflineSeconds = math.max(0, os.time() - data.LastOnline)
		end
	elseif RunService:IsStudio() then
		-- В Studio без доступа к API просто играем без сохранения, чтобы тестировать было удобно.
		session.Data = newData()
		warn("DataStore недоступен. Прогресс этого игрока в этой сессии сохранён не будет. "
			.. "Проверь: игра сохранена в Roblox и включён Studio Access to API Services (Game Settings, Security).")
	else
		-- На живом сервере нельзя пускать игрока с пустым профилем: следующее сохранение
		-- затёрло бы его настоящий прогресс.
		sessions[player] = nil
		player:Kick("Не удалось загрузить твой прогресс. Зайди, пожалуйста, ещё раз через минуту.")
		return
	end

	player:SetAttribute("Money", session.Data.Money)
	updateBeakerAttributes(player, session.Data.Beakers)
	player:SetAttribute("Mutants", #session.Data.Mutants)
	-- Сигнал остальным системам (база, магазины): данные игрока готовы.
	player:SetAttribute("DataLoaded", true)
end

local function onPlayerRemoving(player)
	local s = sessions[player]
	if s then
		s.Leaving = true
	end
	saveData(player, true)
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

-- Список мутантов игрока (копия, менять его не нужно).
local function getMutants(player)
	local s = sessions[player]
	if not s or not s.Data then return {} end
	local copy = {}
	for i, m in ipairs(s.Data.Mutants) do
		copy[i] = table.clone(m)
	end
	return copy
end

-- Кладёт нового мутанта в инвентарь. Возвращает его запись или nil.
local function addMutant(player, typeId)
	local s = sessions[player]
	if not s or not s.Data then return nil end
	local mutant = {
		Id = HttpService:GenerateGUID(false),
		Type = typeId,
	}
	table.insert(s.Data.Mutants, mutant)
	s.Dirty = true
	player:SetAttribute("Mutants", #s.Data.Mutants)
	return table.clone(mutant)
end

-- Ставит мутанта на базу (placed = true) или снимает с неё. Лимит проверяет вызывающий.
local function setMutantPlaced(player, mutantId, placed)
	local s = sessions[player]
	if not s or not s.Data then return false end
	for _, m in ipairs(s.Data.Mutants) do
		if m.Id == mutantId then
			m.Placed = placed and true or nil
			s.Dirty = true
			return true
		end
	end
	return false
end

-- Меняет уровень мутанта (эволюция). Деньги списывает вызывающий.
local function setMutantLevel(player, mutantId, level)
	local s = sessions[player]
	if not s or not s.Data then return false end
	for _, m in ipairs(s.Data.Mutants) do
		if m.Id == mutantId then
			m.Level = MutantTypes.Level(level)
			s.Dirty = true
			return true
		end
	end
	return false
end

-- Секунды вне игры с прошлого захода. Отдаёт один раз, потом 0 (чтобы не выплатить дважды).
local function takeOfflineSeconds(player)
	local s = sessions[player]
	if not s then return 0 end
	local secs = s.OfflineSeconds or 0
	s.OfflineSeconds = 0
	return secs
end

local function getOwnedEquipment(player)
	local s = sessions[player]
	if not s or not s.Data then return {} end
	return table.clone(s.Data.Equipment)
end

local function addOwnedEquipment(player, itemId)
	local s = sessions[player]
	if not s or not s.Data then return false end
	if table.find(s.Data.Equipment, itemId) then return true end
	table.insert(s.Data.Equipment, itemId)
	s.Dirty = true
	return true
end

-- Надетое снаряжение: список id.
local function getEquipped(player)
	local s = sessions[player]
	if not s or not s.Data then return {} end
	return table.clone(s.Data.Equipped)
end

-- Надеть (on = true) или снять купленную вещь. Возвращает true, если получилось.
local function setEquipped(player, itemId, on)
	local s = sessions[player]
	if not s or not s.Data then return false end
	if not table.find(s.Data.Equipment, itemId) then return false end
	local idx = table.find(s.Data.Equipped, itemId)
	if on and not idx then
		table.insert(s.Data.Equipped, itemId)
	elseif not on and idx then
		table.remove(s.Data.Equipped, idx)
	end
	s.Dirty = true
	return true
end

local function getBaseLevel(player)
	local s = sessions[player]
	return s and s.Data and s.Data.BaseLevel or 1
end

local function setBaseLevel(player, level)
	local s = sessions[player]
	if not s or not s.Data then return false end
	s.Data.BaseLevel = level
	s.Dirty = true
	return true
end

-- Мутант-спутник (Id из списка мутантов) или nil.
local function getCompanion(player)
	local s = sessions[player]
	return s and s.Data and s.Data.Companion or nil
end

local function setCompanion(player, mutantId)
	local s = sessions[player]
	if not s or not s.Data then return false end
	s.Data.Companion = mutantId
	s.Dirty = true
	return true
end

-- Купленные улучшения дома текущей стадии (копия {[id] = true}).
local function getBaseUpgrades(player)
	local s = sessions[player]
	return s and s.Data and table.clone(s.Data.BaseUpgrades or {}) or {}
end

local function addBaseUpgrade(player, id)
	local s = sessions[player]
	if not s or not s.Data then return false end
	s.Data.BaseUpgrades[id] = true
	s.Dirty = true
	return true
end

-- Убирает мутанта по его Id (например, при продаже). Возвращает true, если нашёлся.
local function removeMutant(player, mutantId)
	local s = sessions[player]
	if not s or not s.Data then return false end
	for i, m in ipairs(s.Data.Mutants) do
		if m.Id == mutantId then
			table.remove(s.Data.Mutants, i)
			-- Продали спутника: он больше не ходит за игроком.
			if s.Data.Companion == mutantId then
				s.Data.Companion = nil
			end
			s.Dirty = true
			player:SetAttribute("Mutants", #s.Data.Mutants)
			return true
		end
	end
	return false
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
	GetMutants = getMutants,
	AddMutant = addMutant,
	RemoveMutant = removeMutant,
	SetMutantPlaced = setMutantPlaced,
	SetMutantLevel = setMutantLevel,
	TakeOfflineSeconds = takeOfflineSeconds,
	GetOwnedEquipment = getOwnedEquipment,
	GetEquipped = getEquipped,
	SetEquipped = setEquipped,
	GetBaseLevel = getBaseLevel,
	SetBaseLevel = setBaseLevel,
	GetBaseUpgrades = getBaseUpgrades,
	GetCompanion = getCompanion,
	SetCompanion = setCompanion,
	AddBaseUpgrade = addBaseUpgrade,
	AddOwnedEquipment = addOwnedEquipment,
	GetOwnedWeapons = getOwnedWeapons,
	AddOwnedWeapon = addOwnedWeapon,
}

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

-- Автосохранение. Сохраняем всех загруженных (а не только изменившихся),
-- чтобы обновлять время блокировки и она не протухла.
task.spawn(function()
	while true do
		task.wait(CONFIG.AutoSaveSeconds)
		for player in pairs(sessions) do
			task.spawn(saveData, player)
		end
	end
end)

-- Сервер закрывается: сохраняем всех параллельно и снимаем блокировки.
game:BindToClose(function()
	local pending = 0
	for player in pairs(sessions) do
		pending += 1
		task.spawn(function()
			saveData(player, true)
			pending -= 1
		end)
	end
	local started = os.clock()
	while pending > 0 and os.clock() - started < CONFIG.ShutdownWaitSeconds do
		task.wait(0.1)
	end
end)
