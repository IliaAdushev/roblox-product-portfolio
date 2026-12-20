--!strict
-- Очередь в порталы (задача Л4). Всё решает сервер: кто в круге, кто выбирает карту, отсчёт, телепорт.
-- Клиентам состояние каждого круга уходит атрибутами круга (имена в Config.Queue.Attr),
-- индикатор и свечение рисует клиент (QueueUi, QueueCircleFx).
--
-- Правила:
-- * игрок в круге, если он живой и стоит в цилиндре над кругом (радиус круга, высота ZoneHeight);
-- * мест в круге столько, сколько в атрибуте Players (А31); лишний в полном круге просто не считается
--   и попадёт в очередь, когда освободится место;
-- * первый в пустом круге выбирает карту (А36); вышел до выбора, выбирает следующий по порядку входа;
--   выбранная карта остаётся, пока в круге кто-то есть;
-- * отсчёт идёт, когда карта выбрана и круг полный: соло 5 с, группа 15 с (А37); стал неполным, отсчёт сброшен;
-- * по концу отсчёта вся группа телепортируется вместе на свой зарезервированный сервер того же места
--   (Р1, сервер забега). В Studio так нельзя: там только предупреждение. Если RealTeleport выключить,
--   группа переносится на тестовую площадку этого сервера (если она есть).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local BootLog = require(game:GetService("ServerScriptService"):WaitForChild("BootLog"))
local Q = Config.Queue
local A = Q.Attr

type Member = {
	key: Instance, -- Player или манекен (Model) в Studio
	id: number, -- UserId; у манекенов отрицательный
}

type Circle = {
	model: Model,
	max: number,
	members: { Member },
	map: string,
	countdownEnd: number, -- 0: отсчёта нет
}

local QueueService = {}

local remotes: { [string]: RemoteEvent } = {}

function QueueService.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
end

local circles: { [Model]: Circle } = {}
local mapsById: { [string]: any } = {}
for _, m in Q.Maps do
	mapsById[m.Id] = m
end

local dummyIds: { [Instance]: number } = {}
local nextDummyId = -100

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(key: Instance): BasePart?
	local character: Instance? = if key:IsA("Player") then key.Character else key
	if not character then
		return nil
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function idOf(key: Instance): number
	if key:IsA("Player") then
		return key.UserId
	end
	local id = dummyIds[key]
	if not id then
		nextDummyId -= 1
		id = nextDummyId
		dummyIds[key] = id
	end
	return id
end

-- все, кто может стоять в круге: игроки и (только в Studio) манекены с тегом
local function candidates(): { Instance }
	local list: { Instance } = {}
	for _, p in Players:GetPlayers() do
		table.insert(list, p)
	end
	if RunService:IsStudio() and Config.Test.QueueDummies then
		for _, d in CollectionService:GetTagged(Config.Test.QueueDummyTag) do
			if d:IsA("Model") and d:IsDescendantOf(workspace) then
				table.insert(list, d)
			end
		end
	end
	return list
end

local function circleFloor(c: Circle): (Vector3, number)
	local root = c.model.PrimaryPart
	local pos = if root then root.Position else c.model:GetPivot().Position
	return pos, Config.QueueCircle.Diameter / 2 - Q.ZoneInset
end

local function inside(c: Circle, rootPart: BasePart): boolean
	local center, radius = circleFloor(c)
	local d = rootPart.Position - center
	return Vector3.new(d.X, 0, d.Z).Magnitude <= radius and d.Y >= -1 and d.Y <= Q.ZoneHeight
end

local function publish(c: Circle)
	local m = c.model
	local ids = {}
	for _, mem in c.members do
		table.insert(ids, tostring(mem.id))
	end
	m:SetAttribute(A.Count, #c.members)
	m:SetAttribute(A.Members, table.concat(ids, ","))
	m:SetAttribute(A.Map, c.map)
	m:SetAttribute(A.Chooser, if c.map == "" and c.members[1] then c.members[1].id else 0)
	m:SetAttribute(A.CountdownEnd, c.countdownEnd)
	-- свечение (QueueCircleFx): 0 пустой, 1 частично, 2 полный (пульсирует)
	local state = if #c.members == 0 then 0 elseif #c.members >= c.max then 2 else 1
	m:SetAttribute(Config.QueueCircle.StateAttribute, state)
end

local function reset(c: Circle)
	c.members = {}
	c.map = ""
	c.countdownEnd = 0
	publish(c)
end

-- телепорт на тестовую площадку этого сервера: группа встаёт по кругу в середине площадки
local function teleportTest(c: Circle)
	local arena = Config.Test.Arena
	local center = Vector3.new(arena.Center[1], arena.Center[2] + arena.Thickness, arena.Center[3])
	local floorPos = circleFloor(c)
	for i, mem in c.members do
		local root = rootOf(mem.key)
		local character = root and root.Parent
		if root and character and character:IsA("Model") then
			local lift = root.Position.Y - floorPos.Y -- та же высота над полом, что и в круге
			local a = 2 * math.pi * (i - 1) / math.max(1, #c.members)
			local offset = if #c.members > 1 then Vector3.new(math.sin(a), 0, math.cos(a)) * Q.TestSpread else Vector3.zero
			local pos = center + offset + Vector3.new(0, lift, 0)
			character:PivotTo(CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1)))
		end
	end
end

-- настоящий телепорт: свой зарезервированный сервер места «забег» на каждую группу, туда же выбранная карта
-- настоящий телепорт (Р1): свой зарезервированный сервер того же места на каждую группу, туда же выбранная карта.
-- Зарезервированный сервер сам становится сервером забега (ServerMode). Вызывается в отдельном потоке:
-- TeleportAsync ждёт ответа Roblox. Ошибка: предупреждение в Output, игроки остаются в лобби в круге
-- (круг уже сброшен и снова светится, отсчёт можно начать заново), никто не теряется.
-- строки про телепорт (Р1): в консоль сервера и тем же игрокам в консоль клиента (F9, вкладка Client),
-- чтобы по одной строке было понятно, на каком шаге остановилось
-- Р3: каждая попытка телепорта пишется ещё и в DataStore (Config.BootLog.TeleportStore), чтобы видеть,
-- что ответил Roblox, даже если игрок уже отключился. Игрок -> журнал его последней попытки
local attemptLog: { [Player]: BootLog.Logger } = {}
local attempts = 0

local function tell(players: { Player }, isError: boolean, text: string, log: BootLog.Logger?)
	if log then
		log:Step((if isError then "ОШИБКА " else "") .. text)
	end
	local line = "[Grimforge] очередь: " .. text
	if isError then
		warn(line)
	else
		print(line)
	end
	local ev = remotes.Status
	if ev then
		for _, p in players do
			if p.Parent then
				ev:FireClient(p, isError, line)
			end
		end
	end
end

local function teleportReal(group: { Player }, map: string, size: number)
	local placeId = if Q.RunPlaceId ~= 0 then Q.RunPlaceId else game.PlaceId
	attempts += 1
	local log = BootLog.New(Config.BootLog.TeleportStore, "t" .. attempts, "телепорт", Config.BootLog.TeleportFastSeconds)
	local names = {}
	for _, p in group do
		attemptLog[p] = log
		table.insert(names, p.Name)
	end
	log:Step(string.format("лобби: место %d, версия места %d, JobId %s, игроки %s", game.PlaceId, game.PlaceVersion, game.JobId, table.concat(names, ", ")))
	tell(group, false, string.format("шаг 1: резервирую сервер забега (место %d, карта %s, игроков %d)", placeId, map, #group), log)
	local okCode, code, privateId = pcall(function()
		return TeleportService:ReserveServer(placeId)
	end)
	if not okCode or typeof(code) ~= "string" or code == "" then
		tell(group, true, "ОШИБКА на шаге 1, ReserveServer: " .. tostring(code), log)
		return
	end
	-- PrivateServerId тот же, что сервер забега пишет в первой строке своего журнала: так их можно сопоставить
	tell(group, false, "шаг 2: сервер зарезервирован (PrivateServerId " .. tostring(privateId) .. "), запускаю TeleportAsync", log)
	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = code
	options:SetTeleportData({ Map = map, Size = size })
	local ok, res = pcall(function()
		return TeleportService:TeleportAsync(placeId, group, options)
	end)
	if not ok then
		tell(group, true, "ОШИБКА на шаге 2, TeleportAsync: " .. tostring(res), log)
		return
	end
	local info = ""
	if typeof(res) == "Instance" and res:IsA("TeleportAsyncResult") then
		info = string.format(" (сервер %s, PrivateServerId %s)", res.ReservedServerAccessCode ~= "" and "зарезервирован" or "?", res.PrivateServerId)
	end
	tell(group, false, "шаг 3: Roblox принял телепорт, идёт загрузка сервера забега" .. info, log)
end

TeleportService.TeleportInitFailed:Connect(function(player, result, message, placeId)
	tell(
		{ player },
		true,
		string.format("ОШИБКА на шаге 3, Roblox не смог перенести игрока %s (%s, место %s): %s", player.Name, tostring(result), tostring(placeId), tostring(message)),
		attemptLog[player]
	)
end)

-- Р3: игрок ушёл с лобби-сервера во время телепорта (обычно это и есть успешный перенос)
Players.PlayerRemoving:Connect(function(player)
	local log = attemptLog[player]
	if log then
		log:Step("игрок " .. player.Name .. " ушёл с лобби-сервера")
		attemptLog[player] = nil
	end
end)

local function launch(c: Circle)
	local group: { Player } = {}
	for _, mem in c.members do
		if mem.key:IsA("Player") then
			table.insert(group, mem.key)
		end
	end
	local map, size = c.map, c.max
	tell(group, false, string.format("отсчёт закончился, круг на %d, карта %s, RealTeleport=%s, Studio=%s", size, map, tostring(Q.RealTeleport), tostring(RunService:IsStudio())))
	if Q.RealTeleport and not RunService:IsStudio() then
		if #group > 0 then
			task.spawn(teleportReal, group, map, size)
		else
			tell(group, true, "в круге нет настоящих игроков, телепортировать некого")
		end
	elseif Q.RealTeleport then
		tell(group, true, "в Studio телепорт на сервер забега не работает (нужна опубликованная игра). Круг сброшен, игроки остаются в лобби.")
	else
		if workspace:FindFirstChild("ArenaTest") then
			teleportTest(c) -- старый перенос на площадку того же сервера (только если RealTeleport выключен)
		else
			tell(group, true, "RealTeleport выключен, а площадки на этом сервере нет")
		end
	end
	reset(c)
end

local function step(taken: { [Instance]: Circle })
	local t = now()
	for _, c in circles do
		local changed = false
		-- кто вышел, умер или ушёл с сервера, больше не в очереди
		for i = #c.members, 1, -1 do
			local mem = c.members[i]
			local root = rootOf(mem.key)
			if not (root and mem.key.Parent and inside(c, root)) then
				table.remove(c.members, i)
				changed = true
			else
				taken[mem.key] = c
			end
		end
		-- кто вошёл: в конец очереди, если есть место; лишний в полном круге не считается
		for _, key in candidates() do
			if #c.members >= c.max then
				break
			end
			if not taken[key] then
				local root = rootOf(key)
				if root and inside(c, root) then
					table.insert(c.members, { key = key, id = idOf(key) })
					taken[key] = c
					changed = true
				end
			end
		end
		if #c.members == 0 and c.map ~= "" then
			c.map = ""
			changed = true
		end
		-- отсчёт: только когда карта выбрана и круг полный; иначе сброс
		local ready = c.map ~= "" and #c.members >= c.max
		if ready and c.countdownEnd == 0 then
			c.countdownEnd = t + (if c.max == 1 then Q.CountdownSolo else Q.CountdownGroup)
			changed = true
		elseif not ready and c.countdownEnd ~= 0 then
			c.countdownEnd = 0
			changed = true
		end
		if c.countdownEnd ~= 0 and t >= c.countdownEnd then
			launch(c)
		elseif changed then
			publish(c)
		end
	end
end

-- выбор карты: только тот, кто сейчас выбирает в своём круге, и только открытая карта
function QueueService.ChooseMap(player: Player, mapId: any)
	if typeof(mapId) ~= "string" then
		return
	end
	local map = mapsById[mapId]
	if not map or map.Locked then
		return
	end
	for _, c in circles do
		if c.map == "" and c.members[1] and c.members[1].key == player then
			c.map = mapId
			publish(c)
			return
		end
	end
end

local function track(model: Instance)
	if not (model:IsA("Model") and model:IsDescendantOf(workspace)) or circles[model] then
		return
	end
	local max = model:GetAttribute(A.Max)
	if typeof(max) ~= "number" then
		return -- круг без числа игроков (например шаблон) в очереди не участвует
	end
	local c: Circle = { model = model, max = max, members = {}, map = "", countdownEnd = 0 }
	circles[model] = c
	publish(c)
end

function QueueService.Start()
	local tag = Config.QueueCircle.Tag
	for _, m in CollectionService:GetTagged(tag) do
		track(m)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(track)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(m)
		circles[m :: Model] = nil
	end)
	task.spawn(function()
		while true do
			step({})
			task.wait(Q.CheckRate)
		end
	end)
end

return QueueService
