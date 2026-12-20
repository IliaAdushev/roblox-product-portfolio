--!strict
-- Данные игрока на аккаунте (задача Мг1): монеты, купленное оружие, стартовое оружие.
-- Свой код на UpdateAsync, без пакетов: данных мало (три поля), ProfileStore пришлось бы тянуть через Wally ради этого.
-- Надёжность:
--  * блокировка сессии: в записи поле lock = { job, t }. Сервер берёт данные, только если блокировки нет, она его,
--    или она старше LockTimeout. Чужая свежая блокировка (лобби ещё не отпустило при телепорте): ждём LockWaitTries
--    раз по LockWaitGap секунд, потом забираем. Сервер, у которого забрали, видит чужой lock и больше не пишет;
--  * повторы при ошибке DataStore (Retries, ожидание растёт вдвое);
--  * автосохранение раз в AutosaveEvery секунд (оно же продлевает блокировку), сохранение при выходе игрока и
--    при закрытии сервера (BindToClose), с этим снимается блокировка;
--  * в запись идёт итоговое число монет, а не прибавка: два сохранения подряд (выход и закрытие сервера) не
--    начисляют дважды.
-- Мт1: версия записи 2. Новые поля: up (уровни постоянных улучшений, Config.Upgrades) и сессия для наград за время
-- (sessStart: когда началась сессия, seen: когда запись сохраняли в последний раз, claimed: получены пороги, минуты).
-- Старая запись (версия 1, без этих полей) читается без ошибок: улучшения на нуле, сессия начинается заново.
-- Сессия: вышел из игры больше чем на Config.Session.AwayReset секунд, значит с нуля. Переход лобби и забег (секунды) её
-- не сбрасывает. Награды за порог времени начисляются здесь, на любом сервере (лобби или забег), без кнопки.
-- На сервере забега каждая прибавка атрибута RunCoins (Config.Levels.Attr.Coins) сразу идёт в монеты аккаунта.
-- Клиенту: атрибуты игрока Config.Shop.Attr (Coins, OwnedWeapons «Sword,Bow,...», StartWeapon, DataReady).

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local S = Config.Shop
local D = S.Data
local A = S.Attr
local UP = Config.Upgrades
local SE = Config.Session

type Data = {
	v: number,
	coins: number,
	bought: { string },
	start: string,
	up: { [string]: number },
	sessStart: number,
	seen: number,
	claimed: { number },
	receipts: { [string]: number }, -- Мт2: id чеков Robux, уже выданные (id → когда)
	lost: { { kind: string, id: string, t: number } }, -- Мт2: оплачено, но выдать не удалось (разбирать вручную)
}
type Profile = {
	data: Data,
	loaded: boolean,
	lost: boolean, -- блокировку забрал другой сервер: больше не пишем
	released: boolean, -- финальное сохранение сделано
	saving: boolean,
	dirty: boolean,
	closing: boolean, -- идёт финальное сохранение: обычные больше не начинаются
	pending: number, -- монеты забега, пришедшие до загрузки
}

local PlayerData = {}

-- метка этого сервера в блокировке: JobId в Studio пустой, поэтому свой GUID
local JOB = HttpService:GenerateGUID(false)
local profiles: { [Player]: Profile } = {}
local store: DataStore? = nil
local started = false
local rewardRemote: RemoteEvent? = nil

local function isOpen(id: string): boolean
	return table.find(Config.Levels.OpenWeapons, id) ~= nil
end

local function isWeapon(id: any): boolean
	return typeof(id) == "string" and table.find(Config.Levels.AllWeapons, id) ~= nil
end

local function key(player: Player): string
	return D.KeyPrefix .. player.UserId
end

-- запись из хранилища в порядок: неизвестное выбрасывается, стартовое только своё
local function clean(raw: any): Data
	local d: Data = { v = 2, coins = 0, bought = {}, start = S.StartWeapon, up = {}, sessStart = 0, seen = 0, claimed = {}, receipts = {}, lost = {} }
	for _, id in UP.Order do
		d.up[id] = 0
	end
	if typeof(raw) ~= "table" then
		return d
	end
	if typeof(raw.coins) == "number" and raw.coins == raw.coins then
		d.coins = math.max(0, math.floor(raw.coins))
	end
	if typeof(raw.bought) == "table" then
		for _, id in raw.bought do
			if isWeapon(id) and not isOpen(id) and not table.find(d.bought, id) then
				table.insert(d.bought, id)
			end
		end
	end
	if typeof(raw.up) == "table" then
		for _, id in UP.Order do
			local n = raw.up[id]
			if typeof(n) == "number" and n == n then
				d.up[id] = math.clamp(math.floor(n), 0, UP.MaxLevel)
			end
		end
	end
	if typeof(raw.sessStart) == "number" and raw.sessStart == raw.sessStart then
		d.sessStart = raw.sessStart
	end
	if typeof(raw.seen) == "number" and raw.seen == raw.seen then
		d.seen = raw.seen
	end
	if typeof(raw.claimed) == "table" then
		for _, m in raw.claimed do
			if typeof(m) == "number" and not table.find(d.claimed, m) then
				table.insert(d.claimed, m)
			end
		end
	end
	if typeof(raw.receipts) == "table" then
		for id, t in raw.receipts do
			if typeof(id) == "string" and typeof(t) == "number" then
				d.receipts[id] = t
			end
		end
	end
	if typeof(raw.lost) == "table" then
		for _, e in raw.lost do
			if typeof(e) == "table" and typeof(e.kind) == "string" and typeof(e.id) == "string" and typeof(e.t) == "number" then
				table.insert(d.lost, { kind = e.kind, id = e.id, t = e.t })
			end
		end
	end
	if isWeapon(raw.start) and (isOpen(raw.start) or table.find(d.bought, raw.start)) then
		d.start = raw.start
	end
	return d
end

-- вызов DataStore с повторами
local function retry(what: string, fn: () -> any): (boolean, any)
	local wait = D.RetryWait
	local ok, res = false, nil
	for attempt = 1, D.Retries + 1 do
		ok, res = pcall(fn)
		if ok then
			return true, res
		end
		warn(("[Grimforge] данные: %s, попытка %d: %s"):format(what, attempt, tostring(res)))
		if attempt <= D.Retries then
			task.wait(wait)
			wait *= 2
		end
	end
	return false, res
end

local function publish(player: Player, p: Profile)
	local owned = {}
	for _, id in S.Order do
		if isOpen(id) or table.find(p.data.bought, id) then
			table.insert(owned, id)
		end
	end
	local ups = {}
	for _, id in UP.Order do
		table.insert(ups, id .. "=" .. (p.data.up[id] or 0))
	end
	player:SetAttribute(UP.Attr, table.concat(ups, ","))
	player:SetAttribute(A.Coins, p.data.coins)
	player:SetAttribute(A.Owned, table.concat(owned, ","))
	player:SetAttribute(A.Start, p.data.start)
	player:SetAttribute(A.Ready, p.loaded)
end

-- записать данные; release = снять блокировку (игрок ушёл или сервер закрывается)
local function write(player: Player, p: Profile, release: boolean): boolean
	if not (p.loaded and store) or p.lost or p.released then
		return false
	end
	local snapshot = table.clone(p.data)
	snapshot.bought = table.clone(p.data.bought)
	snapshot.up = table.clone(p.data.up)
	snapshot.claimed = table.clone(p.data.claimed)
	snapshot.receipts = table.clone(p.data.receipts)
	snapshot.lost = table.clone(p.data.lost)
	snapshot.seen = os.time() -- Мт1: когда игрок был в игре в последний раз (для сброса сессии)
	local stolen = false
	local ok = retry("сохранение " .. player.UserId, function()
		return (store :: DataStore):UpdateAsync(key(player), function(old: any)
			local lock = typeof(old) == "table" and old.lock
			if typeof(lock) == "table" and lock.job ~= JOB then
				stolen = true
				return nil -- блокировку забрал другой сервер: не трогаем
			end
			stolen = false
			local out: any = table.clone(snapshot)
			out.lock = if release then nil else { job = JOB, t = os.time() }
			return out
		end)
	end)
	if stolen then
		p.lost = true
		warn("[Grimforge] данные: блокировку " .. player.UserId .. " забрал другой сервер, здесь больше не сохраняю")
		return false
	end
	if ok and release then
		p.released = true
	end
	return ok
end

-- сохранить сейчас; если уже идёт сохранение, после него будет ещё одно (последние данные не теряются)
local function save(player: Player, p: Profile)
	p.dirty = true
	if p.saving or p.closing then
		return
	end
	p.saving = true
	while p.dirty and not p.released do
		p.dirty = false
		write(player, p, false)
	end
	p.saving = false
end

local function load(player: Player, p: Profile)
	if not store then
		return
	end
	local tries = 0
	while player.Parent and not p.loaded do
		local busy = false
		local ok, res = retry("загрузка " .. player.UserId, function()
			return (store :: DataStore):UpdateAsync(key(player), function(old: any)
				local lock = typeof(old) == "table" and old.lock
				local fresh = typeof(lock) == "table"
					and lock.job ~= JOB
					and typeof(lock.t) == "number"
					and os.time() - lock.t < D.LockTimeout
				if fresh and tries < D.LockWaitTries then
					busy = true
					return nil -- другой сервер ещё держит: ничего не пишем, подождём
				end
				busy = false
				local out: any = clean(old)
				out.lock = { job = JOB, t = os.time() }
				return out
			end)
		end)
		if not ok then
			warn("[Grimforge] данные: не загрузились у " .. player.UserId .. ", сохранять не буду (чтобы не затереть)")
			return
		end
		if busy then
			tries += 1
			task.wait(D.LockWaitGap)
		else
			p.data = clean(res)
			p.loaded = true
		end
	end
	if not p.loaded then
		return
	end
	-- Мт1: новая сессия, если записи нет или игрок не был в игре дольше AwayReset секунд
	local now = os.time()
	local newSession = p.data.sessStart <= 0 or p.data.seen <= 0 or now - p.data.seen > SE.AwayReset or now < p.data.sessStart
	if newSession then
		p.data.sessStart = now
		p.data.claimed = {}
	end
	p.data.seen = now
	-- монеты забега, пришедшие до загрузки, и тестовые монеты Studio
	local gift = if RunService:IsStudio() and typeof(Config.Test.GiveCoins) == "number" then Config.Test.GiveCoins else 0
	p.data.coins += p.pending + math.max(0, math.floor(gift))
	p.pending = 0
	publish(player, p)
	if not player.Parent then
		task.spawn(write, player, p, true) -- ушёл, пока грузилось: отпустить блокировку
	elseif gift > 0 or newSession then
		task.spawn(save, player, p)
	end
end

-- монеты забега: каждая прибавка атрибута RunCoins идёт в монеты аккаунта (сбросы и уменьшения не считаются)
local function trackRunCoins(player: Player, p: Profile)
	local attr = Config.Levels.Attr.Coins
	local last = player:GetAttribute(attr)
	local lastN = if typeof(last) == "number" then last else 0
	player:GetAttributeChangedSignal(attr):Connect(function()
		local v = player:GetAttribute(attr)
		local n = if typeof(v) == "number" then v else 0
		local delta = n - lastN
		lastN = n
		if delta <= 0 or p.lost or p.released then
			return
		end
		if p.loaded then
			p.data.coins += delta
			publish(player, p)
		else
			p.pending += delta
		end
	end)
end

-- Мт1: секунд в сессии (с учётом тестового сдвига Config.Test.SessionMinutes, только в Studio)
local function sessionSeconds(p: Profile): number
	local shift = 0
	if RunService:IsStudio() and typeof(Config.Test.SessionMinutes) == "number" then
		shift = Config.Test.SessionMinutes * 60
	end
	return os.time() - p.data.sessStart + shift
end

-- Мт1: раз в Tick секунд: пороги времени (награда один раз за сессию) и сколько осталось до следующей
local function rewardStep()
	for pl, p in profiles do
		if p.loaded and not p.lost and not p.released and not p.closing then
			local secs = sessionSeconds(p)
			local nextLeft, nextCoins = -1, 0
			for _, r in SE.Rewards do
				if not table.find(p.data.claimed, r.Minutes) then
					if secs >= r.Minutes * 60 then
						table.insert(p.data.claimed, r.Minutes)
						p.data.coins += r.Coins
						publish(pl, p)
						task.spawn(save, pl, p)
						if rewardRemote then
							rewardRemote:FireClient(pl, r.Coins, r.Minutes)
						end
					elseif nextLeft < 0 then
						nextLeft, nextCoins = r.Minutes * 60 - secs, r.Coins
					end
				end
			end
			pl:SetAttribute(SE.Attr.Left, nextLeft)
			pl:SetAttribute(SE.Attr.Next, nextCoins)
		end
	end
end

local function join(player: Player)
	local p: Profile = {
		data = clean(nil),
		loaded = false,
		lost = false,
		released = false,
		saving = false,
		dirty = false,
		closing = false,
		pending = 0,
	}
	profiles[player] = p
	publish(player, p)
	trackRunCoins(player, p)
	task.spawn(load, player, p)
end

-- финальное сохранение со снятием блокировки: сначала дождаться обычного, чтобы оно не вернуло блокировку обратно
local function final(player: Player, p: Profile)
	p.closing = true
	while p.saving do
		task.wait()
	end
	if p.loaded then
		write(player, p, true)
	end
end

local function leave(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	final(player, p)
	profiles[player] = nil
end

function PlayerData.Start()
	if started then
		return
	end
	started = true
	local name = if RunService:IsStudio() then D.StudioStore else D.Store
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore(name)
	end)
	if ok then
		store = res
	else
		warn("[Grimforge] данные: DataStore недоступен: " .. tostring(res))
	end
	local folder = Instance.new("Folder")
	folder.Name = SE.Remotes
	local ev = Instance.new("RemoteEvent")
	ev.Name = "Reward"
	ev.Parent = folder
	folder.Parent = ReplicatedStorage
	rewardRemote = ev
	task.spawn(function()
		while true do
			task.wait(SE.Tick)
			rewardStep()
		end
	end)
	for _, pl in Players:GetPlayers() do
		join(pl)
	end
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(leave)
	game:BindToClose(function()
		local left = 0
		for pl, p in profiles do
			left += 1
			task.spawn(function()
				final(pl, p)
				left -= 1
			end)
		end
		local t0 = os.clock()
		while left > 0 and os.clock() - t0 < 25 do
			task.wait(0.1)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(D.AutosaveEvery)
			for pl, p in profiles do
				if p.loaded then
					task.spawn(save, pl, p)
				end
			end
		end
	end)
end

-- данные загружены
function PlayerData.Ready(player: Player): boolean
	local p = profiles[player]
	return p ~= nil and p.loaded
end

-- ждать загрузку не дольше timeout секунд
function PlayerData.WaitReady(player: Player, timeout: number): boolean
	local t0 = os.clock()
	while player.Parent and not PlayerData.Ready(player) and os.clock() - t0 < timeout do
		task.wait(0.1)
	end
	return PlayerData.Ready(player)
end

-- своё оружие: открытое сразу (Config.Levels.OpenWeapons) и купленное
function PlayerData.Owns(player: Player, id: string): boolean
	if isOpen(id) then
		return true
	end
	local p = profiles[player]
	return p ~= nil and table.find(p.data.bought, id) ~= nil
end

function PlayerData.Bought(player: Player): { string }
	local p = profiles[player]
	return if p then table.clone(p.data.bought) else {}
end

function PlayerData.StartWeapon(player: Player): string
	local p = profiles[player]
	return if p and p.loaded then p.data.start else S.StartWeapon
end

-- покупка: проверки на сервере, без ожиданий между проверкой и списанием (двойной клик не спишет дважды)
function PlayerData.Buy(player: Player, id: any): (boolean, string)
	local p = profiles[player]
	if not (p and p.loaded) or p.lost then
		return false, "notready"
	end
	if not isWeapon(id) then
		return false, "bad"
	end
	if PlayerData.Owns(player, id) then
		return false, "owned"
	end
	if p.data.coins < S.Price then
		return false, "coins"
	end
	p.data.coins -= S.Price
	table.insert(p.data.bought, id)
	publish(player, p)
	task.spawn(save, player, p)
	return true, "ok"
end

function PlayerData.SetStart(player: Player, id: any): (boolean, string)
	local p = profiles[player]
	if not (p and p.loaded) or p.lost then
		return false, "notready"
	end
	if not isWeapon(id) or not PlayerData.Owns(player, id) then
		return false, "notowned"
	end
	if p.data.start == id then
		return true, "ok"
	end
	p.data.start = id
	publish(player, p)
	task.spawn(save, player, p)
	return true, "ok"
end

-- Мт1: уровень улучшения игрока (0..MaxLevel); пока данные не загрузились, 0
function PlayerData.UpgradeLevel(player: Player, id: string): number
	local p = profiles[player]
	return if p and p.loaded then p.data.up[id] or 0 else 0
end

-- Мт1: купить следующий уровень улучшения. Все проверки здесь, на сервере; без ожиданий между проверкой и списанием
function PlayerData.BuyUpgrade(player: Player, id: any): (boolean, string)
	local p = profiles[player]
	if not (p and p.loaded) or p.lost then
		return false, "notready"
	end
	if typeof(id) ~= "string" or not table.find(UP.Order, id) then
		return false, "bad"
	end
	local level = p.data.up[id] or 0
	if level >= UP.MaxLevel then
		return false, "max"
	end
	local price = UP.Prices[level + 1]
	if p.data.coins < price then
		return false, "coins"
	end
	p.data.coins -= price
	p.data.up[id] = level + 1
	publish(player, p)
	task.spawn(save, player, p)
	return true, "ok"
end

-- ---------- Мт2: покупки за Robux ----------

-- записать сейчас (до ответа PurchaseGranted); true, если запись прошла
function PlayerData.Commit(player: Player): boolean
	local p = profiles[player]
	if not (p and p.loaded) or p.lost then
		return false
	end
	return write(player, p, false)
end

-- Выдать покупку ровно один раз. Чек запоминается раньше выдачи; повтор того же чека ничего не выдаёт, только убеждается,
-- что запись на диске есть. apply() выдаёт и возвращает false, если выдать не получилось (оплачено: уходит в lost).
-- Результат: "ok" (выдано и записано), "dup" (чек уже был, записано), "notready", "savefail" (выдано в памяти, запись не прошла:
-- Roblox повторит чек, и он пройдёт как dup).
function PlayerData.GrantReceipt(player: Player, receiptId: string, kind: string, what: string, apply: () -> boolean): string
	local p = profiles[player]
	if not (p and p.loaded) or p.lost or p.released then
		return "notready"
	end
	local first = p.data.receipts[receiptId] == nil
	if first then
		p.data.receipts[receiptId] = os.time()
		-- старые чеки забываются: помним ReceiptKeep последних
		local n = 0
		for _ in p.data.receipts do
			n += 1
		end
		while n > Config.Donate.ReceiptKeep do
			local oldest, oldestT = nil, math.huge
			for id, t in p.data.receipts do
				if t < oldestT and id ~= receiptId then
					oldest, oldestT = id, t
				end
			end
			if not oldest then
				break
			end
			p.data.receipts[oldest] = nil
			n -= 1
		end
		if not apply() then
			table.insert(p.data.lost, { kind = kind, id = what, t = os.time() })
			warn(("[Grimforge] донат: оплачено, но не выдано (%s %s), игрок %d: записано в lost"):format(kind, what, player.UserId))
		end
		publish(player, p)
	end
	if not write(player, p, false) then
		return "savefail"
	end
	return if first then "ok" else "dup"
end

-- улучшение: +1 уровень (не выше максимума); false, если уже максимум
function PlayerData.GrantUpgrade(player: Player, id: string): boolean
	local p = profiles[player]
	if not (p and p.loaded) or not table.find(UP.Order, id) then
		return false
	end
	local level = p.data.up[id] or 0
	if level >= UP.MaxLevel then
		return false
	end
	p.data.up[id] = level + 1
	publish(player, p)
	return true
end

-- оружие: в пул (купленное) и, если start, сразу стартовое; false, если оружие уже было и менять нечего
function PlayerData.GrantWeapon(player: Player, id: string, start: boolean): boolean
	local p = profiles[player]
	if not (p and p.loaded) or not isWeapon(id) then
		return false
	end
	local changed = false
	if not isOpen(id) and not table.find(p.data.bought, id) then
		table.insert(p.data.bought, id)
		changed = true
	end
	if start and p.data.start ~= id then
		p.data.start = id
		changed = true
	end
	publish(player, p)
	return changed
end

-- Мт1: для проверок
function PlayerData.SessionSeconds(player: Player): number
	local p = profiles[player]
	return if p and p.loaded then sessionSeconds(p) else 0
end

-- Мт2: только Studio: сколько чеков и «потерянных» оплат записано (замеры)
function PlayerData.ReceiptStats(player: Player): (number, number)
	local p = profiles[player]
	if not p then
		return 0, 0
	end
	local n = 0
	for _ in p.data.receipts do
		n += 1
	end
	return n, #p.data.lost
end

-- Мт1: только Studio: поставить уровень улучшения без покупки (замеры)
function PlayerData.TestSetUpgrade(player: Player, id: string, level: number)
	local p = profiles[player]
	if RunService:IsStudio() and p and p.loaded and table.find(UP.Order, id) then
		p.data.up[id] = math.clamp(math.floor(level), 0, UP.MaxLevel)
		publish(player, p)
	end
end

-- для проверок в Studio
function PlayerData.Debug(player: Player): any
	return profiles[player]
end

return PlayerData
