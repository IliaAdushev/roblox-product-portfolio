--!strict
-- Доски в лобби-кемпе:
--   * Рекорды (launch-plan.md 2): вершин всего, лучшее время восхождения, монет за всё время.
--     OrderedDataStore: пишем только своё значение (при входе, раз в 2 мин, при выходе),
--     читаем топ-10 раз в минуту. Без DataStore (Studio) показываем игроков этого сервера.
--   * Прогноз на горе (next-plan.md 8): ивент сейчас и следующий необычный (общий календарь).

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Events = require(Shared.Config.Events)
local PlayerData = require(ServerScriptService:WaitForChild("Common"):WaitForChild("PlayerData"))

while workspace:GetAttribute("LobbyReady") ~= true do
	task.wait(0.5)
end

type Board = { key: string, title: string, stat: string, ascending: boolean, format: (number) -> string }
local BOARDS: { Board } = {
	{ key = "MCC_Summits", title = "Вершин", stat = "missions", ascending = false, format = function(v)
		return tostring(math.floor(v))
	end },
	{ key = "MCC_BestTime", title = "Лучшее время", stat = "bestTime", ascending = true, format = function(v)
		return string.format("%d:%02d", math.floor(v / 60), math.floor(v % 60))
	end },
	{ key = "MCC_Coins", title = "Монет всего", stat = "coinsEarned", ascending = false, format = function(v)
		return tostring(math.floor(v))
	end },
}

-- DataStore нельзя трогать в неопубликованной плейс: пробуем один раз
local stores: { [string]: OrderedDataStore } = {}
local storesOk = pcall(function()
	for _, b in BOARDS do
		stores[b.key] = DataStoreService:GetOrderedDataStore(b.key)
	end
end)

local names: { [number]: string } = {}
local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local ok, n = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	names[userId] = if ok and typeof(n) == "string" then n else "?"
	return names[userId]
end

local written: { [string]: number } = {}
local function writeOwn(player: Player)
	if not storesOk then
		return
	end
	for _, b in BOARDS do
		local v = PlayerData.stat(player, b.stat)
		local key = b.key .. player.UserId
		if typeof(v) == "number" and written[key] ~= v then
			local store = stores[b.key]
			local ok = pcall(store.SetAsync, store, tostring(player.UserId), math.floor(v))
			if ok then
				written[key] = v
			end
		end
	end
end

type Row = { name: string, value: number }
local function top(b: Board): { Row }
	local rows: { Row } = {}
	if storesOk then
		local store = stores[b.key]
		local ok, pages = pcall(store.GetSortedAsync, store, b.ascending, 10)
		if ok and pages then
			for _, entry in pages:GetCurrentPage() do
				table.insert(rows, { name = nameOf(tonumber(entry.key) or 0), value = entry.value })
			end
			return rows
		end
	end
	-- запасной вариант: игроки этого сервера
	for _, p in Players:GetPlayers() do
		local v = PlayerData.stat(p, b.stat)
		if typeof(v) == "number" then
			table.insert(rows, { name = p.DisplayName, value = v })
		end
	end
	table.sort(rows, function(x, y)
		return if b.ascending then x.value < y.value else x.value > y.value
	end)
	return rows
end

local function draw()
	for _, panel in CollectionService:GetTagged("Leaderboard") do
		local gui = panel:FindFirstChild("Screen")
		if not gui then
			continue
		end
		gui:ClearAllChildren()
		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Size = UDim2.fromScale(1, 0.14)
		title.Font = Enum.Font.GothamBold
		title.TextScaled = true
		title.TextColor3 = Color3.fromRGB(255, 220, 140)
		title.Text = "Рекорды горы"
		title.Parent = gui
		for i, b in BOARDS do
			local col = Instance.new("Frame")
			col.BackgroundTransparency = 1
			col.Position = UDim2.new((i - 1) / 3, 6, 0.15, 0)
			col.Size = UDim2.new(1 / 3, -12, 0.85, 0)
			col.Parent = gui
			local head = title:Clone()
			head.Size = UDim2.fromScale(1, 0.11)
			head.TextColor3 = Color3.fromRGB(240, 236, 226)
			head.Text = b.title
			head.Parent = col
			for r, row in top(b) do
				if r > 10 then
					break
				end
				local line = Instance.new("TextLabel")
				line.BackgroundTransparency = 1
				line.Position = UDim2.fromScale(0, 0.12 + (r - 1) * 0.085)
				line.Size = UDim2.fromScale(1, 0.08)
				line.Font = Enum.Font.Gotham
				line.TextScaled = true
				line.TextXAlignment = Enum.TextXAlignment.Left
				line.TextColor3 = if r == 1 then Color3.fromRGB(255, 210, 90) else Color3.fromRGB(225, 222, 214)
				line.Text = string.format("%d. %s  %s", r, row.name, b.format(row.value))
				line.Parent = col
			end
		end
	end
end

local function drawForecast()
	local now = os.time()
	local id, ends = Events.at(now)
	local cur = Events.list[id]
	local nextId, startsAt = Events.nextSpecial(now)
	local lines = {}
	if id == "normal" then
		table.insert(lines, "Сейчас на горе: обычная погода")
	else
		table.insert(lines, string.format("Сейчас на горе: %s! (ещё %d мин, +25%% монет)", cur.name, math.ceil((ends - now) / 60)))
	end
	if nextId and startsAt then
		local mins = math.ceil((startsAt - now) / 60)
		table.insert(lines, string.format("Дальше: %s через %s", Events.list[nextId].name, if mins >= 60 then string.format("%d ч %d мин", mins // 60, mins % 60) else mins .. " мин"))
	end
	for _, panel in CollectionService:GetTagged("ForecastBoard") do
		local gui = panel:FindFirstChild("Screen")
		if not gui then
			continue
		end
		gui:ClearAllChildren()
		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Size = UDim2.fromScale(1, 0.3)
		title.Font = Enum.Font.GothamBold
		title.TextScaled = true
		title.TextColor3 = Color3.fromRGB(140, 200, 255)
		title.Text = "Прогноз на горе"
		title.Parent = gui
		for i, t in lines do
			local l = title:Clone()
			l.Position = UDim2.fromScale(0.03, 0.32 + (i - 1) * 0.32)
			l.Size = UDim2.fromScale(0.94, 0.28)
			l.Font = Enum.Font.Gotham
			l.TextColor3 = Color3.fromRGB(235, 232, 224)
			l.Text = t
			l.Parent = gui
		end
	end
end

Players.PlayerAdded:Connect(function(player)
	PlayerData.get(player)
	writeOwn(player)
end)
PlayerData.beforeLeave(writeOwn)

task.spawn(function()
	while true do
		draw()
		drawForecast()
		task.wait(60)
	end
end)
task.spawn(function()
	while true do
		task.wait(120)
		for _, p in Players:GetPlayers() do
			writeOwn(p)
		end
	end
end)
task.spawn(function()
	while true do
		task.wait(10)
		drawForecast()
	end
end)
