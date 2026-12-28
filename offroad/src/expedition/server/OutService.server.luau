--!strict
-- Выбывание (launch-plan.md 5.9, решение автора):
--   * здоровье машины 0 или машина упала с дороги в пропасть = игрок выбыл: машина дымится и не едет,
--     игрок смотрит за друзьями (OutClient);
--   * вернётся, когда кто-то из группы доедет до СЛЕДУЮЩЕГО лагеря (дальше того, где он был);
--   * выбыли все = поражение: экран итогов с рангом и голосование "Попробовать снова"
--     (MissionService). Все нажали = новый сервер с новой картой.
-- Атрибуты: игрок OR_Out = причина (строка) или nil; машина Broken = true.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local notify = Net.event("Notify")
local spawnHook = ServerStorage:WaitForChild("OR_SpawnCarAt") :: BindableFunction
local refillEvent = ServerStorage:WaitForChild("OR_RefillTools") :: BindableEvent
local reachedEvent = ServerStorage:WaitForChild("OR_CabinReached") :: BindableEvent

local FALL_BELOW = 22 -- стад ниже дороги рядом = упал в пропасть, с серпантина, с оползня
local FALL_SECONDS = 2.5 -- столько секунд ниже, чтобы засчитать (не срабатывает на прыжке)
local ALL_OUT_DELAY = 4

-- все выбыли: экран поражения и голосование "Попробовать снова" (MissionService)
local allOutEvent = Instance.new("BindableEvent")
allOutEvent.Name = "OR_AllOut"
allOutEvent.Parent = ServerStorage
-- начать заново на этом же сервере (Studio или телепорт не вышел): все на старт
local restartEvent = Instance.new("BindableEvent")
restartEvent.Name = "OR_RestartRun"
restartEvent.Parent = ServerStorage

-- номер лагеря по PoiId: деревня 0, лагеря s1..s3
local function campIndex(id: string): number
	if id == "village" then
		return 0
	end
	local n = tonumber(string.match(id, "^s(%d+)$") or "")
	return n or 0
end

type OutState = { reason: string, camp: number }
local outs: { [Player]: OutState } = {}
local playerCamp: { [Player]: number } = {} -- последний лагерь, где был игрок
local groupBest = { index = -1, cf = nil :: CFrame? } -- самый дальний лагерь группы
local below: { [Player]: number } = {}

local function carOf(player: Player): Model?
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	local car = vehicles and typeof(name) == "string" and vehicles:FindFirstChild(name)
	return if car and car:IsA("Model") then car else nil
end

-- cf = nil: на старт в деревне
local function bringBack(player: Player, cf: CFrame?, text: string)
	outs[player] = nil
	below[player] = nil
	player:SetAttribute("OR_Out", nil)
	spawnHook:Invoke(player, cf)
	refillEvent:Fire(player)
	notify:FireClient(player, text)
end

local function allOut(): boolean
	local list = Players:GetPlayers()
	if #list == 0 then
		return false
	end
	for _, p in list do
		if not outs[p] then
			return false
		end
	end
	return true
end

local function setOut(player: Player, reason: string)
	if outs[player] then
		return
	end
	outs[player] = { reason = reason, camp = playerCamp[player] or 0 }
	player:SetAttribute("OR_Out", reason)
	player:SetAttribute("OR_WasOut", true) -- для итогов: "без выбываний" не дадут
	local car = carOf(player)
	if car then
		car:SetAttribute("Broken", true)
		car:SetAttribute("Health", 0)
	end
	for _, p in Players:GetPlayers() do
		if p ~= player then
			notify:FireClient(p, player.DisplayName .. " выбыл (" .. reason .. "). Доедьте до лагеря, чтобы его вернуть")
		end
	end
	if allOut() then
		task.delay(ALL_OUT_DELAY, function()
			if not allOut() then
				return
			end
			-- все выбыли (решение автора 29.10.2026): поражение, итоги и голосование за новый заезд
			allOutEvent:Fire()
		end)
	end
end

reachedEvent.Event:Connect(function(player: Player, id: string, cf: CFrame)
	local idx = campIndex(id)
	if outs[player] then
		return
	end
	playerCamp[player] = math.max(playerCamp[player] or 0, idx)
	if idx > groupBest.index then
		groupBest.index = idx
		groupBest.cf = cf
	end
	-- выбывшие, у которых этот лагерь следующий (дальше их последнего), возвращаются сюда
	for p, st in outs do
		if idx > st.camp then
			playerCamp[p] = idx
			bringBack(p, cf, player.DisplayName .. " доехал до лагеря: ты снова в игре!")
		end
	end
end)

-- точки дороги для проверки "упал с дороги"
local road: { Vector3 } = {}
local function loadRoad()
	local map = workspace:FindFirstChild("Map")
	local value = map and map:FindFirstChild("RoadPath", true)
	if value and value:IsA("StringValue") then
		local ok, list = pcall(HttpService.JSONDecode, HttpService, value.Value)
		if ok and typeof(list) == "table" then
			road = {}
			for _, v in list do
				table.insert(road, Vector3.new(v[1], v[2], v[3]))
			end
		end
	end
end

-- высота дороги в ближайшей (по горизонтали) точке
local function roadHeightNear(p: Vector3): number?
	local best, bestD = nil :: number?, math.huge
	for _, q in road do
		-- высота с весом: на зигзагах ближайшим считается своё плечо, а не то, что над тобой
		local dx, dz, dy = q.X - p.X, q.Z - p.Z, (q.Y - p.Y) * 1.5
		local d = dx * dx + dz * dz + dy * dy
		if d < bestD then
			bestD = d
			best = q.Y
		end
	end
	return best
end

task.spawn(function()
	while workspace:GetAttribute("MapReady") ~= true do
		task.wait(0.5)
	end
	loadRoad()
	while true do
		task.wait(0.5)
		for _, player in Players:GetPlayers() do
			if outs[player] then
				continue
			end
			local car = carOf(player)
			local root = car and car.PrimaryPart
			if not car or not root then
				continue
			end
			local health = car:GetAttribute("Health")
			if typeof(health) == "number" and health <= 0 then
				setOut(player, "машина разбита")
				continue
			end
			local h = roadHeightNear(root.Position)
			if h and root.Position.Y < h - FALL_BELOW then
				below[player] = (below[player] or 0) + 0.5
				if (below[player] :: number) >= FALL_SECONDS then
					setOut(player, "упал с дороги")
				end
			else
				below[player] = nil
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	outs[player] = nil
	playerCamp[player] = nil
	below[player] = nil
	-- ушёл последний не выбывший: остальных вернуть
	task.defer(function()
		if allOut() then
			allOutEvent:Fire()
		end
	end)
end)

restartEvent.Event:Connect(function()
	groupBest.index = -1
	groupBest.cf = nil
	table.clear(playerCamp)
	for _, p in Players:GetPlayers() do
		p:SetAttribute("OR_WasOut", nil)
		bringBack(p, nil, "Новый заезд!")
	end
end)
