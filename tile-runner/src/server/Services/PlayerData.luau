-- Сохранения игрока в DataStore: деньги, рекорды, настройки.
-- Грузим при входе (с повторами), сохраняем при выходе, раз в минуту и при выключении сервера.
-- Если DataStore недоступен (в Studio выключен доступ к API), игра работает, но не сохраняет.
-- Место ещё не опубликовано (PlaceId 0): DataStore в Studio не работает вообще, тогда сохраняем
-- в локальный сервер tools/devsave.py (запустить: python3 tools/devsave.py). После публикации
-- он не нужен.
-- То, что видит клиент, лежит в атрибутах игрока: TR_Money, TR_BestTime, TR_BestDist, TR_AutoRun,
-- магазин: TR_S_<id> (уровень или сколько штук), настройки TR_Set_<имя>,
-- показанные подсказки обучения TR_Hints (",Jump,Fog,").

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local PlayerData = {}

local TEMPLATE = {
	Money = 0,
	BestTime = 0, -- рекорд: сколько секунд продержался (по нему таблица лидеров)
	BestDist = 0, -- рекорд дистанции в метрах
	Runs = 0,
	Settings = { AutoRun = false, SpeedFov = true, WallTilt = true, Shake = true, Music = true, Hints = false },
	Tutorial = {}, -- какие подсказки обучения уже показаны (id = true)
	-- магазин: способности 0/1, пассивки = уровень, расходники = сколько штук
	Shop = { DoubleJump = 0, Dash = 0, StartSpeed = 0, MoneyBoost = 0, Boost = 0, Revive = 0 },
	Receipts = {}, -- последние покупки за Robux (чтобы не выдать дважды)
	Onboard = nil, -- шаги аналитики новичка (таблица) или false для старых игроков
}

-- настоящий DataStore или локальный devsave (у обоих GetAsync / SetAsync)
local store: any = nil
local profiles: { [Player]: any } = {}
local canSave: { [Player]: boolean } = {}

local loadedEvent = Instance.new("BindableEvent")
PlayerData.loaded = loadedEvent.Event -- (player) сохранение загружено

local function key(p: Player): string
	return "u_" .. p.UserId
end

local function fill(data: any)
	for k, v in TEMPLATE do
		if data[k] == nil then
			data[k] = if typeof(v) == "table" then table.clone(v) else v
		end
	end
	for _, sub in { "Settings", "Shop" } do
		for k, v in TEMPLATE[sub] do
			if data[sub][k] == nil then
				data[sub][k] = v
			end
		end
	end
	return data
end

local function retry(fn: () -> any): (boolean, any)
	local ok, res
	for attempt = 1, 3 do
		ok, res = pcall(fn)
		if ok then
			return true, res
		end
		task.wait(attempt)
	end
	return false, res
end

local function publish(p: Player, d: any)
	p:SetAttribute("TR_Money", d.Money)
	p:SetAttribute("TR_BestTime", d.BestTime)
	p:SetAttribute("TR_BestDist", d.BestDist)
	p:SetAttribute("TR_Runs", d.Runs)
	p:SetAttribute("TR_AutoRun", d.Settings.AutoRun)
	for k, v in d.Settings do
		p:SetAttribute("TR_Set_" .. k, v)
	end
	local hints = {}
	for id in d.Tutorial do
		table.insert(hints, id)
	end
	p:SetAttribute("TR_Hints", "," .. table.concat(hints, ",") .. ",")
	for k, v in d.Shop do
		p:SetAttribute("TR_S_" .. k, v)
	end

	local ls = p:FindFirstChild("leaderstats")
	if not ls then
		ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		local money = Instance.new("IntValue")
		money.Name = "Money"
		money.Parent = ls
		local best = Instance.new("StringValue")
		best.Name = "Best"
		best.Parent = ls
		ls.Parent = p
	end
	ls.Money.Value = d.Money
	ls.Best.Value = string.format("%d:%02d", d.BestTime // 60, d.BestTime % 60)
end

function PlayerData.get(p: Player): any
	return profiles[p]
end

-- поменять сохранение и обновить атрибуты/таблицу
function PlayerData.update(p: Player, fn: (any) -> ())
	local d = profiles[p]
	if not d then
		return
	end
	fn(d)
	publish(p, d)
end

function PlayerData.save(p: Player)
	local d = profiles[p]
	if not d or not store or not canSave[p] then
		return
	end
	-- деньги кладём из атрибута: их меняет аналитика (An.add)
	d.Money = p:GetAttribute("TR_Money") or d.Money
	local s = store
	local ok, err = retry(function()
		return s:SetAsync(key(p), d, { p.UserId })
	end)
	if not ok then
		warn("[TR] save failed for " .. p.Name .. ": " .. tostring(err))
	end
end

local function load(p: Player)
	local data = nil
	if store then
		local s = store
		local ok, res = retry(function()
			return s:GetAsync(key(p))
		end)
		if ok then
			data = res
			canSave[p] = true
		else
			warn(
				"[TR] load failed for "
					.. p.Name
					.. ", progress will not be saved: "
					.. tostring(res)
			)
		end
	end
	if not p.Parent then
		return
	end
	local d = fill(if typeof(data) == "table" then data else {})
	profiles[p] = d
	publish(p, d)
	loadedEvent:Fire(p)
end

-- сохранения в tools/devsave.py (для неопубликованного места в Studio)
local DEV_URL = "http://127.0.0.1:34884"
local function devStore(): any
	return {
		GetAsync = function(_, k: string)
			local body = HttpService:GetAsync(DEV_URL .. "/load?key=" .. k .. "&t=" .. os.clock(), true)
			if body == "" or body == "null" then
				return nil
			end
			return HttpService:JSONDecode(body)
		end,
		SetAsync = function(_, k: string, d: any)
			return HttpService:PostAsync(DEV_URL .. "/save?key=" .. k, HttpService:JSONEncode(d))
		end,
	}
end

function PlayerData.init()
	if RunService:IsStudio() and game.PlaceId == 0 then
		local ok = pcall(function()
			return HttpService:GetAsync(DEV_URL .. "/ping", true)
		end)
		if ok then
			store = devStore()
			print("[TR] place not published: saves go to tools/devsave.py")
		else
			warn(
				"[TR] place not published, DataStore off. Purchases will NOT be saved. "
					.. "Run `python3 tools/devsave.py` (or publish the place) to keep them."
			)
		end
		return
	end
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = res
	else
		warn(
			"[TR] DataStore unavailable (Studio API access off?), saves disabled: " .. tostring(res)
		)
	end
end

function PlayerData.start()
	for _, p in Players:GetPlayers() do
		task.spawn(load, p)
	end
	Players.PlayerAdded:Connect(load)
	Players.PlayerRemoving:Connect(function(p)
		PlayerData.save(p)
		profiles[p] = nil
		canSave[p] = nil
	end)
	game:BindToClose(function()
		local list = Players:GetPlayers()
		local left = #list
		for _, p in list do
			task.spawn(function()
				PlayerData.save(p)
				left -= 1
			end)
		end
		local t = os.clock()
		while left > 0 and os.clock() - t < 20 do
			task.wait(0.1)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.AutosaveSeconds)
			for _, p in Players:GetPlayers() do
				task.spawn(PlayerData.save, p)
			end
		end
	end)
end

return PlayerData
