-- Приём съеденного от клиента. Клиент показывает падение сразу, сервер проверяет:
-- предмет есть, не съеден в группе, влезает по размеру, был рядом с дырой (за последние 10 с),
-- не больше EatRate штук в секунду. Принято: рост, Материя, рассылка. Отказ: Restore клиенту.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local Motion = require(Shared.Motion)
local An = require(script.Parent.Parent.Lib.Analytics)

local EatService = {}

local HoleService, WorldService, StatsService
local listeners: { (Player, any, number) -> () } = {}
local budget: { [Player]: number } = {}
-- где была дыра последние секунды: клиент шлёт предмет, только когда тот провалился
-- (это бывает через несколько секунд), поэтому проверяем по прошлым позициям дыры
local HIST_TIME = 10
local HIST_STEP = 0.2
local history: { [Player]: { { t: number, x: number, z: number } } } = {}

-- подписка: fn(player, item, itemSize) после каждого принятого предмета
function EatService.onEat(fn)
	table.insert(listeners, fn)
end

local function world()
	return Growth.world(workspace:GetAttribute("H_World"))
end

function EatService.init(_, services)
	HoleService = services.HoleService
	WorldService = services.WorldService
	StatsService = services.StatsService
end

-- съесть пачку (для сервера и тестов): возвращает принятые id
function EatService.eat(player: Player, ids: { number }): { number }
	local h = HoleService.get(player)
	if not h then
		return {}
	end
	local data = WorldService.data()
	local g = WorldService.group(player)
	local w = world()
	local size = HoleService.size(player)
	-- допуск на пинг: дыра могла уехать за 0.3 с
	-- живые за 0.3 с тоже могли уйти: добавляем немного запаса
	local slack = Growth.speed(size, w) * 0.3 + size * 0.25
	local magnet = StatsService.magnet(player)
	local mult = StatsService.growthMult(player)
	local coinMult = StatsService.coinMult(player)
	local accepted, rejected = {}, {}
	local matter = 0
	for _, id in ids do
		local it = data.items[id]
		if typeof(id) ~= "number" or not it or g.eaten[id] or (budget[player] or 0) <= 0 then
			table.insert(rejected, id)
			continue
		end
		local kind = Items.list[it.k]
		local itemSize = kind.size * it.s
		-- ближе всего дыра была к предмету когда-то за последние HIST_TIME секунд
		local dist = math.huge
		local function near(t, hx, hz)
			local ix, iz = it.x, it.z
			if kind.move then
				local dx, dz = Motion.offset(it, kind, itemSize, t)
				ix, iz = ix + dx, iz + dz
			end
			dist = math.min(dist, math.sqrt((ix - hx) ^ 2 + (iz - hz) ^ 2))
		end
		near(Motion.now(), h.x, h.z)
		for _, sample in history[player] or {} do
			near(sample.t, sample.x, sample.z)
		end
		if not Growth.canEat(size, itemSize, math.max(0, dist - slack), magnet) then
			table.insert(rejected, id)
			continue
		end
		budget[player] -= 1
		size = math.min(Growth.grow(size, itemSize, mult), w.maxSize)
		matter += math.floor(kind.coins * coinMult + 0.5)
		table.insert(accepted, id)
		for _, fn in listeners do
			task.spawn(fn, player, it, itemSize)
		end
	end
	if #accepted > 0 then
		HoleService.setSize(player, size)
		An.add(player, "Matter", matter, "Gameplay", "Food")
		player:SetAttribute("Eaten", (player:GetAttribute("Eaten") or 0) + #accepted)
		WorldService.markEaten(player, accepted)
	end
	if #rejected > 0 then
		Net.event("Restore"):FireClient(player, rejected)
	end
	return accepted
end

function EatService.start()
	Net.event("Eat").OnServerEvent:Connect(function(player, ids)
		if typeof(ids) ~= "table" or #ids > 80 then
			return
		end
		EatService.eat(player, ids)
	end)
	Players.PlayerRemoving:Connect(function(p)
		budget[p] = nil
		history[p] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(HIST_STEP)
			local now = Motion.now()
			for _, p in Players:GetPlayers() do
				local h = HoleService.get(p)
				if h then
					local list = history[p] or {}
					history[p] = list
					table.insert(list, { t = now, x = h.x, z = h.z })
					if #list > HIST_TIME / HIST_STEP then
						table.remove(list, 1)
					end
				end
			end
		end
	end)
	-- пополнение лимита: EatRate штук в секунду, запас на 2 секунды
	while true do
		task.wait(0.25)
		for _, p in Players:GetPlayers() do
			budget[p] = math.min((budget[p] or 0) + Config.EatRate * 0.25, Config.EatRate * 2)
		end
	end
end

return EatService
