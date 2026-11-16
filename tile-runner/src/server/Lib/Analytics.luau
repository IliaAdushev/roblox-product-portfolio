--!nonstrict
-- Аналитика Roblox (AnalyticsService) одним переносимым модулем. Данные видны в Creator Hub:
-- игра > Analytics > Funnels (воронки), Economy (валюта), Progression (миры/уровни), Custom.
-- В Studio Roblox события не засчитывает; там модуль печатает их в Output ("[An] ..."), чтобы проверить.
--
-- КАК ПОДКЛЮЧИТЬ В НОВОМ РЕЖИМЕ (копируешь этот файл в src/server/Lib/ и в одном сервисе пишешь):
--   local An = require(<путь>.Lib.Analytics)
--   An.setup({
--       onboarding = { "Loaded", "Moved", "FirstWin", ... }, -- шаги первого захода по порядку (до 100)
--       funnels = { Shop = { "Open", "RobuxTab", "Prompt", "Bought" } }, -- повторяемые воронки (до 10)
--       currencies = { Coins = "Coins" }, -- атрибут игрока -> имя валюты (до 5)
--       clientSteps = { Loaded = true, ... }, -- какие шаги может прислать клиент (через RemoteEvent)
--       store = function(player) return <таблица в сохранении игрока или nil> end, -- где помнить шаги
--   })
--   An.step(player, "FirstWin")            -- шаг первого захода (каждый засчитывается 1 раз за жизнь)
--   An.funnel(player, "Shop", "Open")      -- шаг воронки (шаг 1 начинает новую попытку)
--   An.add(player, "Coins", -50, "Shop", "Upgrade_speed") -- вместо SetAttribute: меняет валюту и пишет причину
--   An.progress(player, "Worlds", "Start" | "Complete" | "Fail", 2, "Region")
--   An.event(player, "Died", 1)
-- Валюта: меняй её через An.add (с причиной). Изменения мимо An.add модуль тоже ловит сам (причина
-- "Other"). Игровые доходы копятся и уходят раз в минуту одной записью на причину (иначе тысячи событий).

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local An = {}

local STUDIO = RunService:IsStudio()
local FLUSH_EVERY = 60

local cfg = {
	onboarding = {},
	funnels = {},
	currencies = {},
	clientSteps = {},
	store = function(_p)
		return nil
	end,
}
local onboardIndex: { [string]: number } = {}
local funnelIndex: { [string]: { [string]: number } } = {}
local sessions: { [Player]: { [string]: string } } = {} -- игрок -> воронка -> id попытки
local last: { [Player]: { [string]: number } } = {} -- последнее значение валюты
local pending: { [Player]: { [string]: any } } = {} -- накопленные доходы

local function log(...)
	if STUDIO then
		print("[An]", ...)
	end
end

-- вызов Roblox, который никогда не роняет игру
-- (в Studio тоже зовём: Roblox их не засчитывает, но так видно ошибки в аргументах)
local function safe(fn, ...)
	local ok, err = pcall(fn, AnalyticsService, ...)
	if not ok then
		warn("[An] " .. tostring(err))
	end
end

function An.setup(c)
	for k, v in c do
		cfg[k] = v
	end
	table.clear(onboardIndex)
	for i, name in cfg.onboarding do
		onboardIndex[name] = i
	end
	table.clear(funnelIndex)
	for f, steps in cfg.funnels do
		funnelIndex[f] = {}
		for i, name in steps do
			funnelIndex[f][name] = i
		end
	end
end

-- шаг первого захода: засчитывается один раз за всю жизнь игрока; store(p) = nil значит не следим
-- (например, игрок старый и воронку новичка уже прошёл до того, как появилась аналитика)
function An.step(p: Player, name: string)
	local i = onboardIndex[name]
	local done = cfg.store(p)
	if not i or not done or done[name] then
		return
	end
	done[name] = true
	log("onboarding", i, name, p.Name)
	safe(AnalyticsService.LogOnboardingFunnelStepEvent, p, i, name)
end

function An.funnel(p: Player, funnel: string, name: string)
	local steps = funnelIndex[funnel]
	local i = steps and steps[name]
	if not i then
		return
	end
	local s = sessions[p]
	if not s then
		s = {}
		sessions[p] = s
	end
	if i == 1 then
		s[funnel] = HttpService:GenerateGUID(false)
	end
	local id = s[funnel]
	if not id then
		return -- воронку не начинали (например, купил не из нашего магазина)
	end
	log("funnel", funnel, i, name, p.Name)
	safe(AnalyticsService.LogFunnelStepEvent, p, funnel, id, i, name)
end

function An.progress(p: Player, path: string, status: string, level: number, levelName: string)
	log("progress", path, status, level, levelName, p.Name)
	safe(
		AnalyticsService.LogProgressionEvent,
		p,
		path,
		(Enum.AnalyticsProgressionType :: any)[status],
		level,
		levelName
	)
end

function An.event(p: Player, name: string, value: number?)
	log("event", name, value, p.Name)
	safe(AnalyticsService.LogCustomEvent, p, name, value or 1)
end

local function flush(p: Player)
	local list = pending[p]
	if not list then
		return
	end
	pending[p] = nil
	for _, e in list do
		log("economy Source", e.currency, e.amount, e.tx, e.sku, "balance", e.balance, p.Name)
		safe(
			AnalyticsService.LogEconomyEvent,
			p,
			Enum.AnalyticsEconomyFlowType.Source,
			e.currency,
			e.amount,
			e.balance,
			e.tx,
			e.sku
		)
	end
end

-- записать изменение валюты (доход или трату) с причиной
local function record(
	p: Player,
	currency: string,
	delta: number,
	balance: number,
	tx: string,
	sku: string
)
	if delta < 0 then
		log("economy Sink", currency, -delta, tx, sku, "balance", balance, p.Name)
		safe(
			AnalyticsService.LogEconomyEvent,
			p,
			Enum.AnalyticsEconomyFlowType.Sink,
			currency,
			-delta,
			balance,
			tx,
			sku
		)
		return
	end
	local list = pending[p]
	if not list then
		list = {}
		pending[p] = list
	end
	local key = currency .. "|" .. tx .. "|" .. sku
	local e = list[key]
	if not e then
		e = { currency = currency, tx = tx, sku = sku, amount = 0, balance = balance }
		list[key] = e
	end
	e.amount += delta
	e.balance = balance
	-- покупки за Robux и награды пишем сразу (их мало), игровые доходы раз в минуту одной записью
	if tx ~= "Gameplay" then
		flush(p)
	end
end

-- изменить валюту (атрибут игрока) и записать причину. amount < 0 это трата.
-- tx: тип из Enum.AnalyticsEconomyTransactionType (IAP, Shop, Gameplay, TimedReward, Onboarding,
-- ContextualPurchase), sku: что именно (до 100 разных на игру)
function An.add(p: Player, attr: string, amount: number, tx: string, sku: string?)
	local now = (p:GetAttribute(attr) or 0) + amount
	if last[p] then
		last[p][attr] = now -- это изменение уже учтено, сторож атрибута его пропустит
	end
	p:SetAttribute(attr, now)
	local currency = cfg.currencies[attr]
	if currency and amount ~= 0 then
		record(p, currency, amount, now, tx, sku or "")
	end
end

-- сторож: изменения валюты мимо An.add (забыли пометить) тоже попадают в отчёт, с причиной "Other"
local function watch(p: Player)
	last[p] = {}
	for attr, currency in cfg.currencies do
		last[p][attr] = p:GetAttribute(attr) -- nil до загрузки сохранения: первая запись это не доход
		p:GetAttributeChangedSignal(attr):Connect(function()
			local now = p:GetAttribute(attr)
			local before = last[p] and last[p][attr]
			if last[p] then
				last[p][attr] = now
			end
			if typeof(now) ~= "number" or typeof(before) ~= "number" or now == before then
				return
			end
			record(
				p,
				currency,
				now - before,
				now,
				if now > before then "Gameplay" else "Shop",
				"Other"
			)
		end)
	end
end

function An.isClientStep(name: any): boolean
	return typeof(name) == "string" and cfg.clientSteps[name] == true
end

function An.start()
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(p)
		flush(p)
		sessions[p], last[p] = nil, nil
	end)
	game:BindToClose(function()
		for _, p in Players:GetPlayers() do
			flush(p)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(FLUSH_EVERY)
			for _, p in Players:GetPlayers() do
				flush(p)
			end
		end
	end)
end

return An
