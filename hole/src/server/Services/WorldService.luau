-- Состояние еды. У каждого игрока свой набор: что съел другой, у тебя остаётся.
-- В пати набор общий (группа = PartyId). Съеденное возвращается по таймеру вида.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Items = require(Shared.Items)
local Motion = require(Shared.Motion)
local Net = require(Shared.Net)
local WorldGen = require(Shared.WorldGen)

local WorldService = {}

type Group = { eaten: { [number]: number } } -- id → когда вернуть (os.clock)
local groups: { [string]: Group } = {}

local HoleService

function WorldService.data()
	return WorldGen.get(workspace:GetAttribute("H_World") or "City")
end

function WorldService.groupKey(player: Player): string
	local party = player:GetAttribute("PartyId")
	if party then
		return "p" .. party
	end
	return "u" .. player.UserId
end

function WorldService.group(player: Player): Group
	local key = WorldService.groupKey(player)
	local g = groups[key]
	if not g then
		g = { eaten = {} }
		groups[key] = g
	end
	return g
end

function WorldService.members(key: string): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if WorldService.groupKey(p) == key then
			table.insert(out, p)
		end
	end
	return out
end

function WorldService.isEaten(player: Player, id: number): boolean
	return WorldService.group(player).eaten[id] ~= nil
end

-- отметить съеденным в группе игрока; разослать группе и (только эффект) остальным
function WorldService.markEaten(player: Player, ids: { number })
	if #ids == 0 then
		return
	end
	local key = WorldService.groupKey(player)
	local g = WorldService.group(player)
	local data = WorldService.data()
	local now = os.clock()
	for _, id in ids do
		local it = data.items[id]
		g.eaten[id] = now + Items.list[it.k].respawn
	end
	local members = WorldService.members(key)
	for _, p in members do
		Net.event("Eaten"):FireClient(p, ids, player.UserId)
	end
	-- остальным игрокам ничего не шлём (автор 2026-11-13): у них еда не пропадает и не "дублируется"
	-- падающей копией, чужая дыра у них просто ездит
end

-- объединить съеденное двух групп (при входе в пати)
function WorldService.merge(fromKey: string, toKey: string)
	local from, to = groups[fromKey], groups[toKey]
	if not from then
		return
	end
	if not to then
		groups[toKey] = from
		groups[fromKey] = nil
		return
	end
	for id, t in from.eaten do
		to.eaten[id] = math.max(to.eaten[id] or 0, t)
	end
	groups[fromKey] = nil
end

-- копия группы (при выходе из пати игрок уносит текущее состояние)
function WorldService.copy(fromKey: string, toKey: string)
	local from = groups[fromKey]
	local g = { eaten = {} }
	if from then
		for id, t in from.eaten do
			g.eaten[id] = t
		end
	end
	groups[toKey] = g
end

-- всё съеденное группы (для клиента при входе / смене группы)
function WorldService.snapshot(player: Player): { number }
	local out = {}
	for id in WorldService.group(player).eaten do
		table.insert(out, id)
	end
	return out
end

-- смена мира на сервере: всё съеденное относится к старому миру
function WorldService.reset()
	table.clear(groups)
end

function WorldService.init(_, services)
	HoleService = services.HoleService
	services.DevHook.register("eatenCount", function(name: string?)
		local p = if name then Players:FindFirstChild(name) else Players:GetPlayers()[1]
		if not p then
			return 0
		end
		local n = 0
		for _ in WorldService.group(p :: Player).eaten do
			n += 1
		end
		return n
	end)
end

function WorldService.start()
	-- возврат предметов: раз в секунду
	while true do
		task.wait(1)
		local data = WorldService.data()
		local now = os.clock()
		for key, g in groups do
			local back = {}
			local members = WorldService.members(key)
			if #members == 0 then
				groups[key] = nil
				continue
			end
			for id, t in g.eaten do
				if now >= t then
					-- не возвращаем прямо под дырой участника
					local it = data.items[id]
					local busy = false
					for _, p in members do
						local h = HoleService.get(p)
						if h then
							local r = HoleService.size(p) * 1.5 + Items.list[it.k].size
							local kind = Items.list[it.k]
							local ix, iz = it.x, it.z
							if kind.move then
								local dx, dz = Motion.offset(it, kind, kind.size * it.s, Motion.now())
								ix, iz = ix + dx, iz + dz
							end
							if (h.x - ix) ^ 2 + (h.z - iz) ^ 2 < r * r then
								busy = true
							end
						end
					end
					if busy then
						g.eaten[id] = now + 5
					else
						g.eaten[id] = nil
						table.insert(back, id)
					end
				end
			end
			if #back > 0 then
				for _, p in members do
					Net.event("ItemBack"):FireClient(p, back)
				end
			end
		end
	end
end

return WorldService
