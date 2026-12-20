--!strict
-- Лидерборд лучшего времени в лесу (задача К3, Б40). Числа и тексты: Config.Leaderboard.
-- Record: в конце забега (RunResults.Begin) пишет время игроку, только если лучше прошлого (OrderedDataStore.UpdateAsync).
-- StartLobby: на сервере лобби вешает таблицу на доску LeaderBoard в нише и обновляет её раз в RefreshEvery секунд.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local C = Config.Leaderboard
local L = Config.LevelUi

local Leaderboard = {}

local store: OrderedDataStore? = nil

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function fake(): boolean
	return RunService:IsStudio() and Config.Test.LeaderboardFake == true
end

local function getStore(): OrderedDataStore?
	if store then
		return store
	end
	local name = if RunService:IsStudio() then C.StudioStore else C.Store
	local ok, res = pcall(function()
		return DataStoreService:GetOrderedDataStore(name)
	end)
	if ok then
		store = res
	else
		warn("[Лидерборд] хранилище недоступно: " .. tostring(res))
	end
	return store
end

-- вызов с повторами (ожидание растёт вдвое), без лишних запросов
local function retry(what: string, fn: () -> any): (boolean, any)
	local wait = C.RetryWait
	local ok, res = false, nil
	for attempt = 1, C.Retries + 1 do
		ok, res = pcall(fn)
		if ok then
			return true, res
		end
		warn(("[Лидерборд] %s, попытка %d: %s"):format(what, attempt, tostring(res)))
		if attempt <= C.Retries then
			task.wait(wait)
			wait *= 2
		end
	end
	return false, res
end

local function fmt(sec: number): string
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

-- записать время игрокам забега; пишется только лучшее. Возвращает, сколько записей сделано
function Leaderboard.Record(players: { Player }, seconds: number): number
	local map = ReplicatedStorage:GetAttribute("RunMap")
	if typeof(map) ~= "string" then
		map = Config.Run.DefaultMap
	end
	if map ~= C.Map then
		return 0
	end
	local value = math.floor(seconds)
	if value <= 0 then
		return 0
	end
	if fake() then
		for _, p in players do
			print(("[Лидерборд] (тест) %s: %s"):format(p.Name, fmt(value)))
		end
		return 0
	end
	local ds = getStore()
	if not ds then
		return 0
	end
	local written = 0
	for _, p in players do
		task.spawn(function()
			local ok, res = retry("запись " .. p.Name, function()
				return (ds :: OrderedDataStore):UpdateAsync(tostring(p.UserId), function(old: any)
					if typeof(old) == "number" and old >= value then
						return nil -- не лучше прошлого: не пишем
					end
					return value
				end)
			end)
			if ok then
				written += 1
				if typeof(res) == "number" then
					print(("[Лидерборд] %s: новое лучшее время %s"):format(p.Name, fmt(res)))
				else
					print(("[Лидерборд] %s: время %s не лучше прошлого, не пишу"):format(p.Name, fmt(value)))
				end
			end
		end)
	end
	return #players
end

-- ---------- доска ----------

type Entry = { name: string, userId: number, seconds: number }

local names: { [number]: string } = {}
local function nameOf(userId: number): string
	local n = names[userId]
	if n then
		return n
	end
	local ok, res = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	n = if ok then res else "?"
	names[userId] = n
	return n
end

local function fetch(): { Entry }?
	if fake() then
		local out: { Entry } = {}
		for _, f in C.Fake do
			table.insert(out, { name = f[1], userId = f[2], seconds = f[3] })
		end
		return out
	end
	local ds = getStore()
	if not ds then
		return nil
	end
	local ok, page = retry("чтение топа", function()
		return (ds :: OrderedDataStore):GetSortedAsync(false, C.Rows)
	end)
	if not ok then
		return nil
	end
	local out: { Entry } = {}
	for _, item in (page :: DataStorePages):GetCurrentPage() do
		local id = tonumber(item.key)
		if id and typeof(item.value) == "number" then
			table.insert(out, { name = nameOf(id), userId = id, seconds = item.value })
		end
	end
	return out
end

local function text(parent: Instance, str: string, size: number, color: Color3, bold: boolean?, align: Enum.TextXAlignment?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = UiKit.RunFont(bold)
	t.Text = str
	t.TextSize = size
	t.TextColor3 = color
	t.TextXAlignment = align or Enum.TextXAlignment.Left
	t.Parent = parent
	return t
end

-- таблица: заголовок и Rows строк. Строки создаются один раз, обновляются только тексты и аватарки
local function buildGui(board: BasePart): { place: TextLabel, avatar: ImageLabel, name: TextLabel, time: TextLabel }
	local gui = Instance.new("SurfaceGui")
	gui.Name = "LeaderboardGui"
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 1 -- доска освещается лампами и факелами ниши
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = C.PixelsPerStud
	gui.Parent = board
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = rgb(C.Background)
	back.BorderSizePixel = 0
	back.Parent = gui
	local title = text(back, C.Texts.Title, C.TitleSize, rgb(L.Accent), true, Enum.TextXAlignment.Center)
	title.Size = UDim2.new(1, 0, 0, C.TitleSize + C.Padding)
	local list = Instance.new("Frame")
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(C.Padding, C.TitleSize + C.Padding)
	list.Size = UDim2.new(1, -2 * C.Padding, 1, -(C.TitleSize + 2 * C.Padding))
	list.Parent = back
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local rows: any = {}
	local placeW = C.TextSize * 2
	local timeW = C.TextSize * 4
	for i = 1, C.Rows do
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.Size = UDim2.new(1, 0, 0, C.RowHeight)
		row.LayoutOrder = i
		row.Parent = list
		local place = text(row, tostring(i), C.TextSize, rgb(L.TextDim), true, Enum.TextXAlignment.Center)
		place.Size = UDim2.fromOffset(placeW, C.RowHeight)
		local avatar = Instance.new("ImageLabel")
		avatar.BackgroundTransparency = 1
		avatar.Size = UDim2.fromOffset(C.Avatar, C.Avatar)
		avatar.Position = UDim2.fromOffset(placeW + 10, (C.RowHeight - C.Avatar) / 2)
		avatar.Parent = row
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = avatar
		local name = text(row, C.Empty, C.TextSize, rgb(C.NameColor))
		name.Position = UDim2.fromOffset(placeW + 10 + C.Avatar + 16, 0)
		name.Size = UDim2.new(1, -(placeW + 10 + C.Avatar + 16 + timeW), 0, C.RowHeight)
		local time = text(row, C.Empty, C.TextSize, rgb(L.Accent), true, Enum.TextXAlignment.Right)
		time.Size = UDim2.new(1, 0, 0, C.RowHeight)
		rows[i] = { place = place, avatar = avatar, name = name, time = time }
	end
	return rows
end

local function show(rows: any, entries: { Entry })
	for i = 1, C.Rows do
		local r = rows[i]
		local e = entries[i]
		if e then
			r.name.Text = e.name
			r.time.Text = fmt(e.seconds)
			local ok, img = pcall(function()
				return Players:GetUserThumbnailAsync(e.userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			end)
			r.avatar.Image = if ok then img else ""
			r.avatar.Visible = true
		else
			r.name.Text = C.Empty
			r.time.Text = C.Empty
			r.avatar.Visible = false
		end
	end
end

-- на сервере лобби: доска из зала (workspace.LobbyTest.LeaderBoard), обновление при старте и раз в RefreshEvery
function Leaderboard.StartLobby()
	task.spawn(function()
		local hall = workspace:WaitForChild("LobbyTest", 30)
		local board = hall and hall:WaitForChild("LeaderBoard", 30)
		if not (board and board:IsA("BasePart")) then
			warn("[Лидерборд] доска LeaderBoard не найдена")
			return
		end
		local old = board:FindFirstChild("LeaderboardGui")
		if old then
			old:Destroy()
		end
		-- зал может быть сохранён в месте со старой доской: размер и высоту берём из Config.LeaderBoard
		local B = Config.Test.LobbyTest.LeaderBoard
		board.Size = Vector3.new(B.Size[1], B.Size[2], B.Size[3])
		board.Position = Vector3.new(board.Position.X, B.BaseY + B.Height, board.Position.Z)
		-- тёплый свет: две свечи-лампы перед доской (без видимого источника) и ярче факелы ниши
		local look = board.CFrame.LookVector
		local right = board.CFrame.RightVector
		for _, sgn in { -1, 1 } do
			local lp = Instance.new("Part")
			lp.Name = "BoardLight"
			lp.Anchored = true
			lp.CanCollide = false
			lp.CanQuery = false
			lp.Transparency = 1
			lp.Size = Vector3.one
			lp.Position = board.Position + look * B.Light.Out + right * sgn * B.Light.Side + Vector3.new(0, B.Light.Up, 0)
			lp.Parent = board.Parent
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(B.Light.Color[1], B.Light.Color[2], B.Light.Color[3])
			l.Brightness = B.Light.Brightness
			l.Range = B.Light.Range
			l.Parent = lp
		end
		local rows = buildGui(board)
		while true do
			local entries = fetch()
			if entries then
				show(rows, entries)
				print(("[Лидерборд] доска обновлена: записей %d"):format(#entries))
			end
			task.wait(C.RefreshEvery)
		end
	end)
end

return Leaderboard
