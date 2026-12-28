--!strict
-- Миссия (concept.md, решение автора 23.10.2026). Карта задаёт:
--   Map.MissionTitle (атрибут папки Map), например "Метеостанция на вершине";
--   детали с тегом "MissionStage": атрибуты Order (1, 2, ...), Title, Reward?, Radius?
--     одинаковый Order у нескольких деталей = одна веха на разных маршрутах, засчитывается любая;
--   деталь с тегом "MissionGoal": атрибуты Title, Reward?, InstallSeconds? — финал. Установка идёт,
--     пока все игроки рядом. Потом появляется метеостанция и экран итогов;
--   детали с тегом "Obstacle" (незакреплённые бревна, камни на дороге): кто оттащил на 12+ стадов,
--     получает монеты (и все рядом).
-- Монеты за этапы получает каждый, кто сам доехал. Срезал путь: пропущенные этапы засчитываются.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Rewards = require(Shared.Config.Rewards)
local Events = require(Shared.Config.Events)
local Shop = require(Shared.Config.Shop)
local Monetization = require(ServerScriptService:WaitForChild("Common"):WaitForChild("Monetization"))
local PlayerData = require(ServerScriptService:WaitForChild("Common"):WaitForChild("PlayerData"))
local Awards = require(script.Parent:WaitForChild("Awards"))

local completeEvent = Net.event("ExpeditionComplete")
local defeatEvent = Net.event("ExpeditionDefeat")
local notify = Net.event("Notify")
local Teleport = require(ServerScriptService:WaitForChild("Common"):WaitForChild("Teleport"))

-- ждём карту
while workspace:GetAttribute("MapReady") ~= true do
	task.wait(0.5)
end

local map = workspace:FindFirstChild("Map") or workspace:FindFirstChild("TestTrack")
local missionTitle = if map then map:GetAttribute("MissionTitle") else nil
workspace:SetAttribute("MissionTitle", if typeof(missionTitle) == "string" then missionTitle else "Добраться до цели")

-- вехи: упорядоченный список номеров и названий
local orders: { number } = {}
local titles: { [number]: string } = {}
for _, stage in CollectionService:GetTagged("MissionStage") do
	local order = stage:GetAttribute("Order")
	if typeof(order) == "number" and not titles[order] then
		table.insert(orders, order)
		local t = stage:GetAttribute("Title")
		titles[order] = if typeof(t) == "string" then t else ("Этап " .. order)
	end
end
table.sort(orders)
workspace:SetAttribute("MissionStages", #orders)

local runStart = os.clock()

-- испытания: гнёзда на дороге (индексы точек RoadPath в атрибутах карты At_<ключ>);
-- проехал на 6 точек дальше гнезда = испытание пройдено (лёгкое / сложное, зона 3 дороже)
local HttpService = game:GetService("HttpService")
local road: { Vector3 } = {}
do
	local value = map and map:FindFirstChild("RoadPath", true)
	if value and value:IsA("StringValue") then
		local ok, list = pcall(HttpService.JSONDecode, HttpService, value.Value)
		if ok and typeof(list) == "table" then
			for _, v in list do
				table.insert(road, Vector3.new(v[1], v[2], v[3]))
			end
		end
	end
end
type Nest = { k: number, title: string, coins: number }
local nests: { Nest } = {}
do
	local names = {
		tree = { "Challenge_Clay", "Глинистый подъём", "Challenge_Slide", "Оползень", "Challenge_Tree", "Дерево" },
		cave = { "Challenge_Cave", "Пещера" },
		bridge = { "Challenge_Bridge", "Мост" },
		mud = { "Challenge_Waterfall", "Водопад" },
		ice = { "Challenge_IceBridge", "Ледяной мост" },
		snow = { "Challenge_SnowBridge", "Снежный мост" },
	}
	local static = map and map:FindFirstChild("Static")
	for key, info in names do
		local k = map and map:GetAttribute("At_" .. key)
		-- в гнезде одно из нескольких испытаний: пары (модель, название)
		local model, title = nil, info[2]
		for i = 1, #info, 2 do
			local found = static and static:FindFirstChild(info[i])
			if found then
				model, title = found, info[i + 1]
				break
			end
		end
		if typeof(k) == "number" and model then
			local hard = model:GetAttribute("Variant") == "hard"
			local coins = if hard then Rewards.challenge.hard else Rewards.challenge.easy
			if key == "ice" or key == "snow" then
				coins += Rewards.challenge.zone3Bonus
			end
			table.insert(nests, { k = k, title = title .. (if hard then " (сложное)" else ""), coins = coins })
		end
	end
end
local roadIndex: { [Player]: number } = {}
local passed: { [Player]: { [number]: boolean } } = {}
local function nearestIndex(player: Player, pos: Vector3): number
	local n = #road
	if n == 0 then
		return 0
	end
	local from = roadIndex[player]
	local lo, hi = 1, n
	if from then
		lo, hi = math.max(1, from - 30), math.min(n, from + 30)
	end
	local best, bd = lo, math.huge
	for k = lo, hi do
		local q = road[k]
		local d = (q.X - pos.X) ^ 2 + (q.Z - pos.Z) ^ 2 + ((q.Y - pos.Y) * 3) ^ 2
		if d < bd then
			bd = d
			best = k
		end
	end
	roadIndex[player] = best
	return best
end

local furthest: { [Player]: number } = {} -- самая дальняя точка дороги за заезд (для ранга)
local done: { [Player]: number } = {} -- сколько вех пройдено
local completed = false
local install = 0

local function carOf(player: Player): Model?
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	local car = vehicles and typeof(name) == "string" and vehicles:FindFirstChild(name)
	return if car and car:IsA("Model") then car else nil
end

local function setProgress(player: Player)
	local n = done[player] or 0
	player:SetAttribute("MissionDone", n)
	local nextOrder = orders[n + 1]
	player:SetAttribute("MissionNextOrder", nextOrder)
	local goal = CollectionService:GetTagged("MissionGoal")[1]
	local goalTitle = if goal then goal:GetAttribute("Title") else nil
	player:SetAttribute("MissionNextTitle", if nextOrder then titles[nextOrder] elseif typeof(goalTitle) == "string" then goalTitle else "Цель")
end

local function reached(stage: Instance, pos: Vector3): boolean
	if not stage:IsA("BasePart") then
		return false
	end
	local r = stage:GetAttribute("Radius")
	return (stage.Position - pos).Magnitude <= (if typeof(r) == "number" then r else Rewards.stage.radius)
end

local function finish()
	if completed then
		return
	end
	completed = true
	workspace:SetAttribute("MissionComplete", true)
	local goal = CollectionService:GetTagged("MissionGoal")[1]
	local reward = Rewards.goal.coins
	if goal then
		local r = goal:GetAttribute("Reward")
		if typeof(r) == "number" then
			reward = r
		end
		-- метеостанция: мачта, ветряк, ящик с приборами, солнечная панель
		if goal:IsA("BasePart") then
			local station = Instance.new("Model")
			station.Name = "WeatherStation"
			local function p(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?)
				local part = Instance.new("Part")
				part.Name = name
				part.Anchored = true
				part.Size = size
				part.CFrame = cf
				part.Color = color
				part.Material = mat or Enum.Material.Metal
				part.Parent = station
			end
			local base = goal.CFrame * CFrame.new(0, -goal.Size.Y / 2, 0)
			p("Pad", Vector3.new(8, 0.6, 8), base * CFrame.new(0, 0.3, 0), Color3.fromRGB(150, 150, 150), Enum.Material.Concrete)
			p("Mast", Vector3.new(0.5, 14, 0.5), base * CFrame.new(0, 7.6, 0), Color3.fromRGB(220, 220, 220))
			p("Vane", Vector3.new(0.3, 0.3, 3.5), base * CFrame.new(0, 14.8, 0.8), Color3.fromRGB(230, 70, 60))
			p("Cups", Vector3.new(2.6, 0.3, 0.3), base * CFrame.new(0, 14, 0), Color3.fromRGB(60, 60, 64))
			p("Box", Vector3.new(2.2, 2.6, 1.4), base * CFrame.new(0, 4, 0.9), Color3.fromRGB(240, 240, 235), Enum.Material.SmoothPlastic)
			p("Solar", Vector3.new(3, 0.2, 2), base * CFrame.new(0, 9, -1) * CFrame.Angles(math.rad(-35), 0, 0), Color3.fromRGB(40, 60, 110), Enum.Material.Glass)
			station.Parent = workspace
		end
	end
	local minutes = (os.clock() - runStart) / 60
	local tr = Rewards.time
	local timeCoins = math.floor(tr.max * math.clamp((tr.zeroMinutes - minutes) / (tr.zeroMinutes - tr.fastMinutes), 0, 1) + 0.5)
	for _, player in Players:GetPlayers() do
		local st = Awards.stats(player)
		st.goal = true
		Awards.give(player, Rewards.mission + reward, nil, nil, "Миссия выполнена")
		Awards.give(player, Rewards.victory, nil, nil, "Победа: вершина")
		Awards.give(player, timeCoins, nil, nil, string.format("Время %d:%02d", math.floor(minutes), math.floor((minutes % 1) * 60)))
		if not player:GetAttribute("OR_WasOut") then
			Awards.give(player, Rewards.noOuts, nil, nil, "Ни разу не выбыл")
		end
		if player:GetAttribute("OR_Helped") then
			Awards.give(player, Rewards.helper, nil, nil, "Помог другу")
		end
		-- VIP: +15% монет (в странах с запретом платных случайных предметов вместо этого снаряжение)
		if Monetization.hasPass(player, Shop.vip.gamePassId, "OR_TestVIP") and not Monetization.paidRandomRestricted(player) then
			Awards.give(player, math.floor(st.coins * Shop.vip.coinBonus + 0.5), nil, nil, string.format("VIP: +%d%%", math.floor(Shop.vip.coinBonus * 100)))
		end
		-- погодный ивент: +25% ко всему заработанному за заезд
		local event = Events.current()
		if event.coinBonus > 0 then
			Awards.give(player, math.floor(st.coins * event.coinBonus + 0.5), nil, nil, string.format("%s: +%d%%", event.name, math.floor(event.coinBonus * 100)))
		end
		Awards.payout(player)
		PlayerData.addStat(player, "missions", 1) -- вершин (лидерборд)
		PlayerData.recordBestTime(player, minutes * 60)
		completeEvent:FireClient(player, {
			title = workspace:GetAttribute("MissionTitle"),
			coins = st.coins,
			items = st.items,
			minutes = minutes,
			seed = workspace:GetAttribute("Seed"),
		})
		PlayerData.save(player)
	end
end

-- Завалы: где лежали изначально
local obstacleStart: { [BasePart]: Vector3 } = {}
local function trackObstacle(inst: Instance)
	if inst:IsA("BasePart") then
		obstacleStart[inst] = inst.Position
	end
end
for _, o in CollectionService:GetTagged("Obstacle") do
	trackObstacle(o)
end
CollectionService:GetInstanceAddedSignal("Obstacle"):Connect(trackObstacle)

local function tick(dt: number)
	if completed then
		return
	end
	local stages = CollectionService:GetTagged("MissionStage")
	-- выбывшие (OutService) смотрят за друзьями: их не ждём и вехи им не засчитываем
	local players = {}
	for _, p in Players:GetPlayers() do
		if not p:GetAttribute("OR_Out") then
			table.insert(players, p)
		end
	end
	local positions: { [Player]: Vector3 } = {}
	for _, player in players do
		local car = carOf(player)
		local root = car and car.PrimaryPart
		if root then
			positions[player] = root.Position
		end
	end
	-- испытания
	for player, pos in positions do
		local k = nearestIndex(player, pos)
		furthest[player] = math.max(furthest[player] or 0, k)
		local got = passed[player] or {}
		passed[player] = got
		for _, nest in nests do
			if not got[nest.k] and k > nest.k + 6 and k < nest.k + 40 then
				got[nest.k] = true
				-- без уведомления (решение автора): видно только в итогах
				Awards.give(player, nest.coins, nil, "challenges", "Испытание: " .. nest.title)
			end
		end
	end
	-- вехи
	for player, pos in positions do
		local n = done[player] or 0
		local best = n
		for _, stage in stages do
			local order = stage:GetAttribute("Order")
			if typeof(order) == "number" and reached(stage, pos) then
				local index = table.find(orders, order)
				if index and index > best then
					best = index
				end
			end
		end
		if best > n then
			for k = n + 1, best do
				Awards.give(player, 0, "Этап пройден: " .. titles[orders[k]], "stages")
			end
			done[player] = best
			setProgress(player)
		end
	end
	-- завалы
	for part, start in obstacleStart do
		if not part.Parent then
			obstacleStart[part] = nil
		elseif (part.Position - start).Magnitude > 12 then
			obstacleStart[part] = nil
			part:SetAttribute("Cleared", true)
			for player, pos in positions do
				if (pos - part.Position).Magnitude < 80 then
					-- без денег (решение автора): только счётчик для итогов
					Awards.give(player, 0, nil, "obstacles")
				end
			end
		end
	end
	-- финал: все рядом с целью
	local goal = CollectionService:GetTagged("MissionGoal")[1]
	if goal and goal:IsA("BasePart") and #players > 0 then
		local r = goal:GetAttribute("Radius")
		local radius = if typeof(r) == "number" then r else Rewards.goal.radius
		local near = 0
		for _, pos in positions do
			if (pos - goal.Position).Magnitude <= radius then
				near += 1
			end
		end
		local secondsAttr = goal:GetAttribute("InstallSeconds")
		local seconds = if typeof(secondsAttr) == "number" then secondsAttr else Rewards.goal.installSeconds
		if near >= #players then
			install += dt
		elseif near > 0 then
			install = math.max(0, install - dt * 0.5)
		else
			install = 0
		end
		workspace:SetAttribute("InstallProgress", math.clamp(install / seconds, 0, 1))
		workspace:SetAttribute("InstallNear", near)
		workspace:SetAttribute("InstallNeed", #players)
		if install >= seconds then
			finish()
		end
	end
end

---------------------------------------------------------------- поражение
-- (решение автора 29.10.2026) Все выбыли (один игрок = он сам): экран итогов, ранг и
-- голосование "Попробовать снова". Все нажали = группа летит на новый сервер (новый сид = новая
-- карта). В Studio телепорта нет: тогда все возвращаются на старт этой же карты.
local defeated = false
local voters: { [Player]: boolean } = {}

local function rankOf(percent: number, coins: number, minutes: number): string
	local pace = percent / math.max(minutes, 1) -- % пути в минуту
	local score = percent + math.min(coins, 60) / 2 + math.clamp(pace / 4, 0, 1) * 20
	for _, r in Rewards.rank do
		if score >= r.score then
			return r.letter
		end
	end
	return "D"
end

local function updateVotes()
	local n = 0
	for p in voters do
		if p.Parent then
			n += 1
		end
	end
	workspace:SetAttribute("RetryVotes", n)
	workspace:SetAttribute("RetryNeed", #Players:GetPlayers())
	return n
end

local function defeat()
	if defeated or completed then
		return
	end
	defeated = true
	workspace:SetAttribute("RunDefeat", true)
	table.clear(voters)
	updateVotes()
	local minutes = (os.clock() - runStart) / 60
	for _, player in Players:GetPlayers() do
		local st = Awards.stats(player)
		local percent = if #road > 1 then math.floor(math.clamp((furthest[player] or 1) / #road, 0, 1) * 100 + 0.5) else 0
		local consolation = math.floor(Rewards.defeat.maxCoins * percent / 100 + 0.5)
		Awards.give(player, consolation, nil, nil, string.format("Пройдено %d%% пути", percent))
		if player:GetAttribute("OR_Helped") then
			Awards.give(player, Rewards.helper, nil, nil, "Помог другу")
		end
		if Monetization.hasPass(player, Shop.vip.gamePassId, "OR_TestVIP") and not Monetization.paidRandomRestricted(player) then
			Awards.give(player, math.floor(st.coins * Shop.vip.coinBonus + 0.5), nil, nil, string.format("VIP: +%d%%", math.floor(Shop.vip.coinBonus * 100)))
		end
		local event = Events.current()
		if event.coinBonus > 0 then
			Awards.give(player, math.floor(st.coins * event.coinBonus + 0.5), nil, nil, string.format("%s: +%d%%", event.name, math.floor(event.coinBonus * 100)))
		end
		Awards.payout(player)
		defeatEvent:FireClient(player, {
			items = st.items,
			coins = st.coins,
			percent = percent,
			minutes = minutes,
			rank = rankOf(percent, st.coins, minutes),
		})
		PlayerData.save(player)
	end
end
local allOutEvent = game:GetService("ServerStorage"):WaitForChild("OR_AllOut") :: BindableEvent
allOutEvent.Event:Connect(defeat)

local restarting = false
local function restart()
	if restarting then
		return
	end
	restarting = true
	local group = Players:GetPlayers()
	local ids = {}
	for _, p in group do
		table.insert(ids, p.UserId)
	end
	local ok, err = Teleport.toReserved(game.PlaceId, group, {
		players = ids,
		map = tostring(workspace:GetAttribute("MapId") or "mountain"),
		seed = Random.new():NextInteger(1, 999999),
		size = #group,
		createdAt = os.time(),
	})
	if ok then
		return -- летим на новый сервер
	end
	if err ~= "studio" then
		warn("[Mission] retry teleport failed: " .. tostring(err))
	end
	-- тот же сервер: новый заезд по той же карте
	for _, p in group do
		done[p] = 0
		passed[p] = nil
		furthest[p] = nil
		roadIndex[p] = nil
		Awards.forget(p)
		p:SetAttribute("OR_Helped", nil)
		setProgress(p)
		notify:FireClient(p, if err == "studio" then "Тест: в игре группа полетит на новый сервер с новой картой (в Studio телепорта нет)" else "Новый сервер не нашёлся, начинаем заново здесь")
	end
	runStart = os.clock()
	install = 0
	defeated = false
	restarting = false
	table.clear(voters)
	workspace:SetAttribute("RunDefeat", nil)
	updateVotes()
	local restartEvent = game:GetService("ServerStorage"):WaitForChild("OR_RestartRun") :: BindableEvent
	restartEvent:Fire()
end

Net.event("RetryVote").OnServerEvent:Connect(function(player: Player)
	if not defeated or restarting then
		return
	end
	voters[player] = true
	if updateVotes() >= #Players:GetPlayers() then
		task.delay(1, restart)
	end
end)

Players.PlayerAdded:Connect(function(player)
	done[player] = 0
	setProgress(player)
end)
for _, p in Players:GetPlayers() do
	done[p] = done[p] or 0
	setProgress(p)
end
Players.PlayerRemoving:Connect(function(player)
	voters[player] = nil
	furthest[player] = nil
	if defeated then
		-- ушёл тот, кого ждали: может, остальные уже все нажали
		task.defer(function()
			if updateVotes() >= #Players:GetPlayers() and #Players:GetPlayers() > 0 then
				restart()
			end
		end)
	end
	done[player] = nil
	roadIndex[player] = nil
	passed[player] = nil
	Awards.forget(player)
end)

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc >= 0.25 then
		tick(acc)
		acc = 0
	end
end)

if RunService:IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "OR_MissionHook"
	hook.OnInvoke = function(command: string)
		if command == "finish" then
			finish()
			return true
		elseif command == "defeat" then
			defeat()
			return true
		elseif command == "state" then
			local p = Players:GetPlayers()[1]
			return string.format("done=%s/%d install=%s", tostring(done[p]), #orders, tostring(workspace:GetAttribute("InstallProgress")))
		end
		return nil
	end
	hook.Parent = game:GetService("ServerStorage")
end
