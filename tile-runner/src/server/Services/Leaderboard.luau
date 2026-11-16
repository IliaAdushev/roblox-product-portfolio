-- Таблицы лидеров по времени забега (рекорд BestTime): глобальная и среди друзей.
--  * рекорды лежат в OrderedDataStore (Config.Leaderboard.StoreName), пишем при новом рекорде
--  * раз в RefreshSeconds читаем лучших ReadTop; глобальная = первые Shown
--  * друзья = друзья игрока (и он сам) среди прочитанных + игроки на сервере
--  * каждому игроку шлём ремоут Board: { global, friends, me, offline }
-- В неопубликованном месте Studio DataStore нет: таблицы собираются из игроков на сервере (offline = true).

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local UserService = game:GetService("UserService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local Leaderboard = {}

local LB = Config.Leaderboard
local PlayerData, Runs

local store: OrderedDataStore? = nil
local top: { { id: number, time: number } } = {} -- из хранилища, по убыванию
local names: { [number]: string } = {}
local friends: { [Player]: { [number]: boolean } } = {}

local function key(id: number): string
	return "u_" .. id
end

-- имена для списка id (пачкой, с кэшем)
local function fetchNames(ids: { number })
	local need = {}
	for _, id in ids do
		if not names[id] then
			local p = Players:GetPlayerByUserId(id)
			if p then
				names[id] = p.DisplayName
			else
				table.insert(need, id)
			end
		end
	end
	for i = 1, #need, 100 do
		local batch = table.move(need, i, math.min(i + 99, #need), 1, {})
		local ok, infos = pcall(function()
			return UserService:GetUserInfosByUserIdsAsync(batch)
		end)
		if ok then
			for _, info in infos do
				names[info.Id] = info.DisplayName
			end
		end
	end
end

-- общий список: хранилище + свежие рекорды игроков на сервере (хранилище обновляется не сразу)
local function merged(): { { id: number, time: number } }
	local best: { [number]: number } = {}
	for _, e in top do
		best[e.id] = e.time
	end
	for _, p in Players:GetPlayers() do
		local d = PlayerData.get(p)
		if d and d.BestTime > 0 then
			best[p.UserId] = math.max(best[p.UserId] or 0, d.BestTime)
		end
	end
	local list = {}
	for id, time in best do
		table.insert(list, { id = id, time = time })
	end
	table.sort(list, function(a, b)
		if a.time == b.time then
			return a.id < b.id
		end
		return a.time > b.time
	end)
	return list
end

local function row(rank: number, e)
	return { rank = rank, name = names[e.id] or ("Player " .. e.id), time = e.time, id = e.id }
end

local function sendTo(p: Player, list)
	if not p.Parent then
		return
	end
	local global, friendRows, me = {}, {}, nil
	local fr = friends[p] or {}
	local fRank = 0
	for i, e in list do
		if i <= LB.Shown then
			table.insert(global, row(i, e))
		end
		if e.id == p.UserId then
			me = row(i, e)
		end
		if (fr[e.id] or e.id == p.UserId) and fRank < LB.Shown then
			fRank += 1
			table.insert(friendRows, row(fRank, e))
		end
	end
	Net.event("Board"):FireClient(p, {
		global = global,
		friends = friendRows,
		me = me,
		offline = store == nil,
	})
end

local function sendAll()
	local list = merged()
	local ids = {}
	for i, e in list do
		if i > LB.ReadTop then
			break
		end
		table.insert(ids, e.id)
	end
	fetchNames(ids)
	for _, p in Players:GetPlayers() do
		task.spawn(sendTo, p, list)
	end
end

local function refresh()
	if store then
		local s = store :: OrderedDataStore
		local ok, pages = pcall(function()
			return s:GetSortedAsync(false, 100, 1)
		end)
		if ok then
			local fresh = {}
			while true do
				for _, item in pages:GetCurrentPage() do
					local id = tonumber(string.match(item.key, "%d+"))
					if id then
						table.insert(fresh, { id = id, time = item.value })
					end
				end
				if pages.IsFinished or #fresh >= LB.ReadTop then
					break
				end
				local okNext = pcall(function()
					pages:AdvanceToNextPageAsync()
				end)
				if not okNext then
					break
				end
			end
			top = fresh
		else
			warn("[TR] leaderboard read failed: " .. tostring(pages))
		end
	end
	sendAll()
end

-- новый рекорд: записать в хранилище и сразу показать
local function submit(p: Player)
	local d = PlayerData.get(p)
	if not d or d.BestTime <= 0 then
		return
	end
	if store then
		local s = store :: OrderedDataStore
		local id = p.UserId
		local value = d.BestTime
		task.spawn(function()
			local ok, err = pcall(function()
				s:SetAsync(key(id), value)
			end)
			if not ok then
				warn("[TR] leaderboard write failed: " .. tostring(err))
			end
		end)
	end
	sendAll()
end

local function loadFriends(p: Player)
	local set = {}
	local ok, pages = pcall(function()
		return Players:GetFriendsAsync(p.UserId)
	end)
	if ok then
		local count = 0
		while count < 200 do
			for _, f in pages:GetCurrentPage() do
				set[f.Id] = true
				names[f.Id] = names[f.Id] or f.DisplayName
				count += 1
			end
			if pages.IsFinished then
				break
			end
			local okNext = pcall(function()
				pages:AdvanceToNextPageAsync()
			end)
			if not okNext then
				break
			end
		end
	end
	friends[p] = set
end

function Leaderboard.init(_, services)
	PlayerData = services.PlayerData
	Runs = services.Runs
	local ok, res = pcall(function()
		return DataStoreService:GetOrderedDataStore(LB.StoreName)
	end)
	if ok then
		store = res
	end
end

function Leaderboard.start()
	-- проверим, что хранилище правда работает (в неопубликованном месте падает)
	if store then
		local s = store :: OrderedDataStore
		local ok = pcall(function()
			s:GetSortedAsync(false, 1)
		end)
		if not ok then
			store = nil
		end
	end
	local function onLoaded(p: Player)
		loadFriends(p)
		names[p.UserId] = p.DisplayName
		sendAll()
	end
	PlayerData.loaded:Connect(onLoaded)
	for _, p in Players:GetPlayers() do
		if PlayerData.get(p) then
			task.spawn(onLoaded, p)
		end
	end
	Players.PlayerRemoving:Connect(function(p)
		friends[p] = nil
	end)
	Runs.ended:Connect(function(p: Player, result)
		if result.newBestTime then
			submit(p)
		end
	end)
	task.spawn(function()
		while true do
			refresh()
			task.wait(LB.RefreshSeconds)
		end
	end)
end

-- для тестов
Leaderboard.refresh = refresh

return Leaderboard
