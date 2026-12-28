-- Золотые предметы, трофеи и легендарное событие.
-- У каждой группы (игрок или пати) свой набор золотых id (≈ GoldenChance от всех предметов мира × удача).
-- Съел золотой: ×GoldenCoins Материи и трофей (бонус к росту или скорости, носить до TrophySlots).
-- Легендарный: раз в несколько минут один предмет становится золотым для всех, баннер на сервер,
-- кто первый съел, тот получил большой трофей.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local An = require(script.Parent.Parent.Lib.Analytics)

local RareService = {}

local WorldService, PlayerData, StatsService, HoleService
local golden: { [string]: { [number]: boolean } } = {} -- группа → золотые id
local legendary: number? = nil -- id легендарного предмета (для всех)

local function data()
	return WorldService.data()
end

local function sendGolden(p: Player)
	local set = golden[WorldService.groupKey(p)] or {}
	local ids = {}
	for id in set do
		table.insert(ids, id)
	end
	Net.event("Fx"):FireClient(p, "golden", ids, legendary)
end

local function sendGroup(key: string)
	for _, p in WorldService.members(key) do
		sendGolden(p)
	end
end

local function rollOne(set, luck: number)
	local items = data().items
	for _ = 1, 20 do
		local it = items[math.random(1, #items)]
		if not set[it.id] then
			set[it.id] = true
			return
		end
	end
	local _ = luck
end

-- набор золотых для группы игрока (создаётся при первом обращении)
local function ensure(p: Player)
	local key = WorldService.groupKey(p)
	local set = golden[key]
	if set then
		return set
	end
	set = {}
	golden[key] = set
	local count = math.max(3, math.floor(#data().items * Config.GoldenChance * StatsService.luck(p)))
	for _ = 1, count do
		rollOne(set, 1)
	end
	return set
end

-- описание места для баннера
local function placeName(it): string
	local d = math.max(math.abs(it.x), math.abs(it.z))
	if workspace:GetAttribute("H_World") == "City" then
		if d < 120 then
			return "the park"
		elseif d < 300 then
			return "the houses"
		elseif d < 480 then
			return "the shops"
		end
		return "the outskirts"
	end
	if d < 200 then
		return "the start"
	elseif d < 500 then
		return "the middle"
	end
	return "the edge"
end

local STATS = { "TrophyGrowth", "TrophySpeed" }

local function recalcTrophies(p: Player)
	local d = PlayerData.get(p)
	if not d then
		return
	end
	local sum = { TrophyGrowth = 0, TrophySpeed = 0 }
	for _, t in d.Trophies do
		if t.equipped then
			sum[t.stat] += t.bonus
		end
	end
	for _, k in STATS do
		p:SetAttribute(k, sum[k])
	end
end

local function giveTrophy(p: Player, kind, legendaryOne: boolean)
	local d = PlayerData.get(p)
	if not d then
		return
	end
	d.TrophyUid += 1
	-- чем крупнее предмет (по месту в мире), тем больше бонус
	local w = Growth.world(workspace:GetAttribute("H_World"))
	local t = math.clamp(math.log(kind.size / w.startSize) / math.log(w.maxSize / w.startSize), 0, 1)
	local bonus = 0.02 + 0.08 * t + math.random() * 0.02
	if legendaryOne then
		bonus = 0.15 + math.random() * 0.1
	end
	local trophy = {
		uid = d.TrophyUid,
		kind = kind.id,
		stat = STATS[math.random(1, 2)],
		bonus = math.floor(bonus * 1000) / 1000,
		equipped = false,
		locked = false,
		legendary = legendaryOne,
	}
	table.insert(d.Trophies, trophy)
	-- автоматически надеть, если есть свободный слот
	local worn = 0
	for _, x in d.Trophies do
		if x.equipped then
			worn += 1
		end
	end
	if worn < Config.TrophySlots then
		trophy.equipped = true
	end
	recalcTrophies(p)
	PlayerData.push(p, "Trophies")
	Net.event("Fx"):FireClient(p, "trophy", kind.id, trophy.stat, trophy.bonus)
end

function RareService.init(_, services)
	WorldService = services.WorldService
	PlayerData = services.PlayerData
	StatsService = services.StatsService
	HoleService = services.HoleService

	services.EatService.onEat(function(p: Player, it)
		local key = WorldService.groupKey(p)
		local set = golden[key]
		local kind = Items.list[it.k]
		if it.id == legendary then
			legendary = nil
			An.add(p, "Matter", kind.coins * Config.LegendaryCoins, "Gameplay", "Rare")
			giveTrophy(p, kind, true)
			for _, other in Players:GetPlayers() do
				Net.event("Notify"):FireClient(other, "%s ate the golden %s!", { p.DisplayName, "item:" .. kind.id }, Color3.fromRGB(255, 200, 60))
				sendGolden(other)
			end
		elseif set and set[it.id] then
			set[it.id] = nil
			An.add(p, "Matter", kind.coins * (Config.GoldenCoins - 1), "Gameplay", "Rare")
			giveTrophy(p, kind, false)
			-- на смену съеденному через минуту появится новый золотой
			task.delay(60, function()
				if golden[key] == set then
					rollOne(set, 1)
					sendGroup(key)
				end
			end)
			sendGroup(key)
		end
	end)

	services.ActionService.on("trophy", function(p: Player, uid: any, op: any)
		local d = PlayerData.get(p)
		if not d or typeof(uid) ~= "number" then
			return
		end
		for i, t in d.Trophies do
			if t.uid == uid then
				if op == "equip" then
					local worn = 0
					for _, x in d.Trophies do
						if x.equipped then
							worn += 1
						end
					end
					if not t.equipped and worn < Config.TrophySlots then
						t.equipped = true
					end
				elseif op == "unequip" then
					t.equipped = false
				elseif op == "lock" then
					t.locked = not t.locked
				elseif op == "sell" and not t.locked and not t.equipped then
					local kind = Items.byId[t.kind]
					An.add(p, "Matter", (if kind then kind.coins * 20 else 100), "Gameplay", "TrophySell")
					table.remove(d.Trophies, i)
				end
				break
			end
		end
		recalcTrophies(p)
		PlayerData.push(p, "Trophies")
	end)

	services.DevHook.register("goldenHere", function()
		-- сделать золотым ближайший съедобный предмет (для теста)
		local p = Players:GetPlayers()[1]
		local h = HoleService.get(p)
		local set = ensure(p)
		local best, bd = nil, math.huge
		for _, it in data().items do
			local s = Items.list[it.k].size * it.s
			local dd = (it.x - h.x) ^ 2 + (it.z - h.z) ^ 2
			if s < HoleService.size(p) * 0.8 and dd < bd and not WorldService.isEaten(p, it.id) then
				best, bd = it, dd
			end
		end
		set[best.id] = true
		sendGolden(p)
		return best.id
	end)
	services.DevHook.register("legendary", function()
		RareService.spawnLegendary()
		return legendary
	end)
end

function RareService.spawnLegendary()
	local list = Players:GetPlayers()
	if #list == 0 then
		return
	end
	-- размер под средний размер игроков: чтобы кто-то мог съесть
	local sizes = {}
	for _, p in list do
		table.insert(sizes, HoleService.size(p))
	end
	table.sort(sizes)
	local target = sizes[math.ceil(#sizes / 2)] * 0.7
	local best, bd = nil, math.huge
	local items = data().items
	for _ = 1, 400 do
		local it = items[math.random(1, #items)]
		local s = Items.list[it.k].size * it.s
		local diff = math.abs(math.log(s / target))
		if diff < bd then
			best, bd = it, diff
		end
	end
	if not best then
		return
	end
	legendary = best.id
	local kind = Items.list[best.k]
	local w = Growth.world(workspace:GetAttribute("H_World"))
	for _, p in list do
		Net.event("Notify"):FireClient(p, "A golden %s appeared near %s! Need size %s", {
			"item:" .. kind.id,
			placeName(best),
			"size:" .. tostring(kind.size * best.s / Config.EatFit * w.scale),
		}, Color3.fromRGB(255, 200, 60))
		sendGolden(p)
	end
end

function RareService.start()
	PlayerData.loaded:Connect(function(p)
		recalcTrophies(p)
		ensure(p)
		sendGolden(p)
	end)
	-- смена группы (пати) или мира: пересоздать/переслать набор
	local function hook(p: Player)
		p:GetAttributeChangedSignal("PartyId"):Connect(function()
			ensure(p)
			sendGroup(WorldService.groupKey(p))
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in Players:GetPlayers() do
		hook(p)
	end
	workspace:GetAttributeChangedSignal("H_World"):Connect(function()
		table.clear(golden)
		legendary = nil
		for _, p in Players:GetPlayers() do
			ensure(p)
			sendGolden(p)
		end
	end)
	while true do
		task.wait(math.random(Config.LegendaryEvery[1], Config.LegendaryEvery[2]))
		RareService.spawnLegendary()
	end
end

return RareService
