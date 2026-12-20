--!strict
-- Карточки уровня и оружие игрока (задача 2.3, У1, Б13, Б14, Б15, Б19).
-- Новый общий уровень (XpService): у каждого игрока в забеге +1 непоказанный уровень. Живому игроку сразу своя
-- тройка карточек; «павший» получает свои, когда встанет. Несколько уровней подряд: после выбора сразу следующая.
-- Соло: пока экран открыт, весь забег на паузе (RunPause). Кооп: пауза нет, игрок неуязвим (атрибут Choosing,
-- PlayerHealth), на выбор Config.Levels.ChooseTime секунд, потом сервер берёт случайную карточку.
-- Карточки (Б14): улучшение своего оружия (ниже WeaponCap), новое оружие из пула, если есть свободный слот;
-- все варианты с равным шансом, без повторов. Не хватило до трёх: «Лечение» и «Монеты».
-- Уровни оружия хранит сервер; клиенту атрибут Attr.Weapons на игроке: "Sword=3;FireWand=1" (порядок слотов).
-- Выбор приходит через RemoteEvent Choose (номер тройки, id карточки); чужое и старое сервер не принимает.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local RunPause = require(ServerScriptService:WaitForChild("RunPause"))
local PlayerHealth = require(ServerScriptService:WaitForChild("PlayerHealth"))
local SwordService = require(ServerScriptService:WaitForChild("SwordService"))
local WandService = require(ServerScriptService:WaitForChild("WandService"))
local BowService = require(ServerScriptService:WaitForChild("BowService"))
local KnifeService = require(ServerScriptService:WaitForChild("KnifeService"))
local WaterWandService = require(ServerScriptService:WaitForChild("WaterWandService"))
local MolotovService = require(ServerScriptService:WaitForChild("MolotovService"))
local PlayerData = require(ServerScriptService:WaitForChild("PlayerData"))
local SynergyService = require(ServerScriptService:WaitForChild("SynergyService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))

local L = Config.Levels
local A = L.Attr

-- оружие, которое уже есть в коде. Водяная палочка и Молотов добавятся сюда в У3
type WeaponImpl = {
	SetLevel: (Player, number) -> (),
	Lines: (number) -> { { any } },
}
local IMPL: { [string]: WeaponImpl } = {
	Sword = SwordService :: any,
	FireWand = WandService :: any,
	Bow = BowService :: any, -- У2
	Knives = KnifeService :: any, -- У2
	WaterWand = WaterWandService :: any, -- У3
	Molotov = MolotovService :: any, -- У3
}

export type Card = {
	id: string, -- "up:Sword", "new:FireWand", "heal", "coins"
	kind: string, -- "upgrade", "new", "heal", "coins", "synergy", "item" (Пр1: карточка предмета из сундука)
	item: string?, -- Пр1: id предмета (Config.Items.Kinds)
	stat: string?, -- Пр1: какая строка панели «Статы» меняется
	weapon: string?,
	from: number, -- уровень оружия до (0 для нового)
	to: number,
	rarity: string, -- ключ Config.LevelUi.Rarity
	lines: { { any } }, -- { ключ подписи, было, стало }; у нового оружия { ключ, стало }
}

type Offer = { id: number, kind: string, cards: { Card }, deadline: number? } -- kind: "level" или "chest" (Пр1)
type State = {
	weapons: { { id: string, level: number } }, -- по порядку слотов
	merged: { [string]: boolean }, -- Сн1: оружие, слитое в синергию (в карточки больше не выпадает)
	synergies: { [string]: boolean }, -- Сн1: какие синергии уже взяты
	queue: { string }, -- Пр1: непоказанные экраны по порядку: "level" (новый уровень) и "chest" (сундук); ничего не теряется
	offer: Offer?,
}

local LevelService = {}

local states: { [Player]: State } = {}
local nextOffer = 0
local remotes: { [string]: RemoteEvent } = {}

function LevelService.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
end

local function publish(player: Player, s: State)
	local parts = {}
	for _, w in s.weapons do
		table.insert(parts, w.id .. "=" .. w.level)
	end
	player:SetAttribute(A.Weapons, table.concat(parts, ";"))
end

local function setWeapon(player: Player, s: State, id: string, level: number)
	local found = false
	for _, w in s.weapons do
		if w.id == id then
			w.level = level
			found = true
		end
	end
	if not found then
		table.insert(s.weapons, { id = id, level = level })
	end
	local impl = IMPL[id]
	if impl then
		impl.SetLevel(player, level)
	end
	publish(player, s)
end

-- оружие в пуле карточек: открытое плюс купленное этим игроком в магазине (Мг1; в коопе у каждого свой пул),
-- или всё при тестовом флаге, и только то, что уже есть в коде
local function pool(player: Player): { string }
	local list = if Config.Test.AllWeaponsInPool then L.AllWeapons else L.OpenWeapons
	local out = {}
	for _, id in list do
		if IMPL[id] then
			table.insert(out, id)
		end
	end
	for _, id in PlayerData.Bought(player) do
		if IMPL[id] and not table.find(out, id) then
			table.insert(out, id)
		end
	end
	return out
end

local function weaponCard(kind: string, id: string, from: number): Card
	local impl = IMPL[id]
	local cfg = (Config.Weapons :: any)[id]
	local new = impl.Lines(from + 1)
	local lines = {}
	if from == 0 then
		for _, l in new do
			table.insert(lines, { l[1], l[2] }) -- у нового оружия только «стало»
		end
	else
		local old = impl.Lines(from)
		for i, l in new do
			if math.abs(l[2] - old[i][2]) > 1e-6 then
				table.insert(lines, { l[1], old[i][2], l[2] })
			end
		end
	end
	-- Лг1: карточка 9 → 10 золотая, в конце строка легендарного свойства (Config.Weapons.<оружие>.Legend.Card)
	local legend = kind == "upgrade" and from + 1 >= L.WeaponCap
	if legend then
		local spec = cfg.Legend
		for _, c in (if spec then spec.Card else nil) or {} do
			table.insert(lines, c)
		end
		if id == "Knives" then
			local k = cfg.Legend
			table.insert(lines, { "KnifeCrit", Config.Player.CritChance, k.Crit })
			table.insert(lines, { "Bleed", 0, k.BleedShare })
		end
	end
	return {
		id = (if kind == "new" then "new:" else "up:") .. id,
		kind = kind,
		weapon = id,
		from = from,
		to = from + 1,
		rarity = if kind == "new" then "New" elseif legend then "Legend" else "Upgrade",
		lines = lines,
	}
end

-- Сн1: готовые к слиянию пары (оба оружия на 10-м уровне, синергия ещё не взята), в порядке Config.Synergies.Order
local function readyPairs(s: State): { string }
	local out = {}
	for _, id in Config.Synergies.Order do
		if not s.synergies[id] then
			local ok = true
			for _, need in (Config.Synergies :: any)[id].Needs do
				local have = false
				for _, w in s.weapons do
					if w.id == need and w.level >= L.WeaponCap then
						have = true
					end
				end
				ok = ok and have
			end
			if ok then
				table.insert(out, id)
			end
		end
	end
	return out
end

local function synergyCard(id: string): Card
	local cfg = (Config.Synergies :: any)[id]
	local names = {}
	for _, need in cfg.Needs do
		table.insert(names, (Config.Weapons :: any)[need].Title)
	end
	return {
		id = "syn:" .. id,
		kind = "synergy",
		weapon = id, -- название и иконка берутся как у оружия
		from = L.WeaponCap,
		to = L.WeaponCap,
		rarity = "Synergy",
		lines = { { "Merge", names[1] }, { "Merge", "+ " .. names[2] } }, -- какие два оружия сливаются
	}
end

local function makeCards(player: Player, s: State): { Card }
	local options: { Card } = {}
	local owned: { [string]: boolean } = {}
	for _, w in s.weapons do
		owned[w.id] = true
		if w.level < L.WeaponCap and IMPL[w.id] then
			table.insert(options, weaponCard("upgrade", w.id, w.level))
		end
	end
	if #s.weapons < Config.Player.WeaponSlots then
		for _, id in pool(player) do
			if not owned[id] and not s.merged[id] then
				table.insert(options, weaponCard("new", id, 0))
			end
		end
	end
	-- равный шанс, три разные: перемешать и взять первые
	for i = #options, 2, -1 do
		local j = math.random(i)
		options[i], options[j] = options[j], options[i]
	end
	local cards = {}
	for i = 1, math.min(L.Cards, #options) do
		table.insert(cards, options[i])
	end
	-- Б14: не хватило вариантов
	if #cards < L.Cards then
		local hp, max = player:GetAttribute("HP"), player:GetAttribute("MaxHP")
		local h = if typeof(hp) == "number" then hp else 0
		local m = if typeof(max) == "number" then max else Config.Player.HP
		table.insert(cards, {
			id = "heal",
			kind = "heal",
			from = 0,
			to = 0,
			rarity = "Upgrade",
			lines = { { "HP", h, math.min(m, h + m * L.HealShare) } },
		})
	end
	if #cards < L.Cards then
		local coins = player:GetAttribute(A.Coins)
		local c = if typeof(coins) == "number" then coins else 0
		table.insert(cards, {
			id = "coins",
			kind = "coins",
			from = 0,
			to = 0,
			rarity = "Upgrade",
			lines = { { "Coins", c, c + L.Coins } },
		})
	end
	-- Сн1: если есть готовая пара, одна из трёх карточек (случайная) становится фиолетовой «соединить»
	local ready = readyPairs(s)
	if #ready > 0 then
		cards[math.random(#cards)] = synergyCard(ready[math.random(#ready)])
	end
	return cards
end

-- Пр1: три карточки предметов из сундука. Каждая редкая с шансом Config.Items.RareChance (× удача игрока), без повторов
local function makeItemCards(player: Player): { Card }
	local common, rare = {}, {}
	for _, id in Config.Items.Order do
		table.insert(if (Config.Items.Kinds :: any)[id].Rare then rare else common, id)
	end
	local chance = ItemService.RareChance(player)
	local cards: { Card } = {}
	for _ = 1, L.Cards do
		local from = if math.random() < chance and #rare > 0 then rare else common
		if #from == 0 then
			from = if #common > 0 then common else rare
		end
		local id = table.remove(from, math.random(#from)) :: string
		table.insert(cards, ItemService.Card(player, id) :: any)
		if #common == 0 and #rare == 0 then
			break
		end
	end
	return cards
end

local function solo(): boolean
	return RunPause.PlayerCount() <= 1
end

-- соло: пауза, пока у игрока открыт экран; в коопе пауза не бывает, но у всех открытых экранов есть таймер
local function updatePause()
	local anyOpen = false
	local isSolo = solo()
	for _, s in states do
		local o = s.offer
		if o then
			anyOpen = true
			if not isSolo and not o.deadline then
				o.deadline = workspace:GetServerTimeNow() + L.ChooseTime
			end
		end
	end
	RunPause.Set(anyOpen and isSolo)
end

-- Лг1: «вау»: вспышку видят все, надпись только тот, кто взял (клиент сам решает по игроку)
function LevelService.Wow(player: Player, weaponId: string)
	local ev = remotes.Legend
	if ev then
		ev:FireAllClients(player, weaponId, (Config.Synergies :: any)[weaponId] ~= nil) -- Сн1: третий аргумент: фиолетовое «вау»
	end
end

-- Сн1: слияние. Два оружия пары уходят, на месте первого встаёт синергия (10-й уровень, улучшений нет), второй слот свободен.
-- «Клинострел» и «Жезл земли»: оба сервиса оружия выключаются. «Адское пламя»: ножи и Молотов остаются включёнными на
-- 10-м уровне (их кольцо и ножи работают дальше), в слотах и в карточках их уже нет
local function merge(player: Player, s: State, id: string)
	local cfg = (Config.Synergies :: any)[id]
	local slot = math.huge
	for _, need in cfg.Needs do
		for i, w in s.weapons do
			if w.id == need then
				slot = math.min(slot, i)
			end
		end
	end
	for _, need in cfg.Needs do
		for i = #s.weapons, 1, -1 do
			if s.weapons[i].id == need then
				table.remove(s.weapons, i)
			end
		end
		s.merged[need] = true
		if id ~= "Hellfire" then
			local impl = IMPL[need]
			if impl then
				impl.SetLevel(player, 0)
			end
		end
	end
	table.insert(s.weapons, math.min(slot, #s.weapons + 1), { id = id, level = L.WeaponCap })
	s.synergies[id] = true
	SynergyService.Enable(player, id)
	publish(player, s)
end

local function apply(player: Player, s: State, card: Card)
	if card.kind == "heal" then
		local max = player:GetAttribute("MaxHP")
		PlayerHealth.Heal(player, (if typeof(max) == "number" then max else Config.Player.HP) * L.HealShare)
	elseif card.kind == "coins" then
		local coins = player:GetAttribute(A.Coins)
		player:SetAttribute(A.Coins, (if typeof(coins) == "number" then coins else 0) + ItemService.Coins(player, L.Coins))
	elseif card.kind == "item" and card.item then
		ItemService.Add(player, card.item)
	elseif card.kind == "synergy" and card.weapon then
		merge(player, s, card.weapon)
		LevelService.Wow(player, card.weapon)
	elseif card.weapon then
		setWeapon(player, s, card.weapon, card.to)
		if card.rarity == "Legend" then
			LevelService.Wow(player, card.weapon)
		end
	end
end

local suppressOffers = false -- Сн1: только замеры в Studio: экран прокачки не открывается (иначе соло-пауза)

local function open(player: Player, s: State)
	if suppressOffers then
		table.clear(s.queue)
		return
	end
	if s.offer or #s.queue == 0 or not player.Parent then
		return
	end
	-- К1 (Б42): лежащий игрок экран не открывает, карточку за него берёт сервер (случайную, как по таймеру Б13)
	if (Config.Test.AutoPick == true and RunService:IsStudio()) or player:GetAttribute("Fallen") then
		-- В2: бот-замер темпа уровней: случайная карточка сразу, без экрана и без паузы
		while #s.queue > 0 do
			local kind = table.remove(s.queue, 1)
			if kind == "chest" then
				ItemService.OnChestOpened(player)
			end
			local cards = if kind == "chest" then makeItemCards(player) else makeCards(player, s)
			apply(player, s, cards[math.random(#cards)])
		end
		return
	end
	nextOffer += 1
	local kind = s.queue[1]
	if kind == "chest" then
		ItemService.OnChestOpened(player) -- Сундучный: бонус за этот сундук, предметы считаются те, что уже есть
	end
	local o: Offer = {
		id = nextOffer,
		kind = kind,
		cards = if kind == "chest" then makeItemCards(player) else makeCards(player, s),
		deadline = if solo() then nil else workspace:GetServerTimeNow() + L.ChooseTime,
	}
	s.offer = o
	player:SetAttribute(A.Choosing, true)
	updatePause()
	remotes.Offer:FireClient(player, o.id, o.cards, o.deadline or 0, kind)
end

local function take(player: Player, s: State, card: Card)
	apply(player, s, card)
	s.offer = nil
	table.remove(s.queue, 1)
	player:SetAttribute(A.Choosing, false)
	remotes.Closed:FireClient(player, card.id)
	if #s.queue > 0 then
		open(player, s) -- несколько экранов (уровни и сундуки) идут по очереди
	end
	updatePause()
end

-- выбор игрока: принимается, только если такая карточка есть в его открытой тройке с этим номером
function LevelService.Choose(player: Player, offerId: any, cardId: any): boolean
	local s = states[player]
	local o = s and s.offer
	if not (s and o) or offerId ~= o.id or typeof(cardId) ~= "string" then
		return false
	end
	for _, c in o.cards do
		if c.id == cardId then
			take(player, s, c)
			return true
		end
	end
	return false
end

-- новый общий уровень: всем игрокам в забеге
function LevelService.OnLevelUp()
	for player, s in states do
		table.insert(s.queue, "level")
		open(player, s)
	end
end

-- Пр1 (Б35): сундук общий. Кто-то подобрал, и у каждого игрока забега свой экран сундука со своими карточками.
-- Павший получает свой, когда встанет. Если открыт другой экран, этот ждёт очереди
function LevelService.OnChest()
	for player, s in states do
		table.insert(s.queue, "chest")
		open(player, s)
	end
end

-- кооп: время вышло, сервер берёт случайную из трёх
function LevelService.Step()
	local now = workspace:GetServerTimeNow()
	for player, s in states do
		local o = s.offer
		if o and o.deadline and now >= o.deadline then
			take(player, s, o.cards[math.random(#o.cards)])
		end
	end
end

-- для проверок в Studio
function LevelService.State(player: Player): any
	return states[player]
end

function LevelService.SetWeaponLevel(player: Player, id: string, level: number)
	local s = states[player]
	if s and IMPL[id] then
		setWeapon(player, s, id, level)
	end
end

-- Сн1: только для замеров и тестов в Studio: оружие игрока ровно такое: ids на 10-м уровне, потом (если задано) слияние
function LevelService.TestSuppressOffers(on: boolean)
	suppressOffers = on
	if on then
		for player, s in states do
			local o = s.offer
			if o then
				take(player, s, o.cards[1]) -- закрыть уже открытый экран
			end
			table.clear(s.queue)
		end
	end
end

function LevelService.TestLoadout(player: Player, ids: { string }, synergy: string?)
	local s = states[player]
	if not s then
		return
	end
	for _, impl in IMPL do
		impl.SetLevel(player, 0)
	end
	SynergyService.DisableAll(player)
	s.weapons, s.merged, s.synergies = {}, {}, {}
	for _, id in ids do
		setWeapon(player, s, id, L.WeaponCap)
	end
	if synergy then
		merge(player, s, synergy)
	end
	publish(player, s)
end

local function join(player: Player)
	local s: State = { weapons = {}, merged = {}, synergies = {}, queue = {}, offer = nil }
	states[player] = s
	player:SetAttribute(A.Coins, 0)
	player:SetAttribute(A.Choosing, false)
	publish(player, s)
	-- Мг1: старт со стартовым оружием игрока из магазина (по умолчанию меч), уровень StartLevel. Данные сервер забега
	-- читает сам (PlayerData), ждёт их не дольше Config.Shop.Data.StartWait, потом старт с Config.Shop.StartWeapon
	task.spawn(function()
		PlayerData.WaitReady(player, Config.Shop.Data.StartWait)
		if states[player] ~= s then
			return -- ушёл
		end
		ItemService.ApplyUpgrades(player) -- Мт1: «Макс. HP» из магазина (данные уже загружены или время ожидания вышло)
		local id = PlayerData.StartWeapon(player)
		if not IMPL[id] then
			id = Config.Shop.StartWeapon
		end
		local cfg = (Config.Weapons :: any)[id]
		if #s.weapons == 0 then
			setWeapon(player, s, id, cfg and cfg.StartLevel or 1)
		end
	end)
	player:GetAttributeChangedSignal("Fallen"):Connect(function()
		local o = s.offer
		if player:GetAttribute("Fallen") and o then
			take(player, s, o.cards[math.random(#o.cards)]) -- К1: упал с открытым экраном: карточку берёт сервер
		end
	end)
	updatePause()
end

function LevelService.Start()
	PlayerData.Start() -- данные игрока нужны для пула и стартового оружия (повторный вызов ничего не делает)
	for _, p in Players:GetPlayers() do
		join(p)
	end
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(function(p)
		states[p] = nil
		task.defer(updatePause)
	end)
end

return LevelService
