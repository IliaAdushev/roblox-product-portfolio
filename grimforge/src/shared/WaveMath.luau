--!strict
-- Формулы волн (задача В2, Б17, Б22-волны, Б23, Б25). Только расчёт, без Instance: спавн в RunDirector.
-- Таблица и коэффициенты: Config.Waves. Growth нужна и боссам (В3): статы × множители в момент появления.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local W = Config.Waves

local WaveMath = {}

export type Growth = { HP: number, Damage: number, Speed: number }

-- целые минуты забега
function WaveMath.Minute(seconds: number): number
	return math.floor(math.max(0, seconds) / 60)
end

-- Б25: множители силы врага, появившегося на минуте m (целые минуты забега)
function WaveMath.Growth(m: number): Growth
	local g = W.Growth
	local hp = if m <= g.LateFrom
		then 1 + g.HPPerMinute * m
		else 1 + g.HPPerMinute * g.LateFrom + g.HPPerMinuteLate * (m - g.LateFrom)
	return {
		HP = hp,
		Damage = 1 + g.DamagePerMinute * m,
		Speed = math.min(1 + g.SpeedPerMinute * m, g.SpeedMax),
	}
end

-- строка таблицы для минуты m (последняя строка на все минуты после)
function WaveMath.Row(table_: { any }, m: number): any
	return table_[math.min(m + 1, #table_)]
end

-- Б17: множитель по числу игроков (1..4, больше: как у 4)
function WaveMath.Coop(players: number): number
	local list = W.CoopMultiplier
	return list[math.clamp(players, 1, #list)]
end

-- минимум врагов на карте на минуте m, с коопом, не больше maxAlive
function WaveMath.Min(row: any, m: number, players: number, maxAlive: number): number
	local base = row.Min
	if row.MinPerMinute then
		local from = #W.Forest - 1 -- последняя строка начинается с этой минуты (10)
		base = math.min(base + row.MinPerMinute * math.max(0, m - from), row.MinCap or maxAlive)
	end
	return math.min(math.floor(base * WaveMath.Coop(players) + 0.5), maxAlive)
end

-- вид по процентам строки; без видов, у которых лимит уже набран, и без тех, кто не влезает (size(kind) > room).
-- r: случайное число 0..1. Ничего не подходит: nil
function WaveMath.Pick(row: any, alive: { [string]: number }, room: number, size: (string) -> number, r: number): string?
	local total = 0
	local allowed: { { kind: string, w: number } } = {}
	for kind, w in row.Mix do
		local lim = row.Limits[kind]
		if w > 0 and (not lim or (alive[kind] or 0) < lim) and size(kind) <= room then
			table.insert(allowed, { kind = kind, w = w })
			total += w
		end
	end
	if total <= 0 then
		return nil
	end
	table.sort(allowed, function(a, b)
		return a.kind < b.kind -- порядок не зависит от обхода таблицы
	end)
	local x = r * total
	for _, a in allowed do
		x -= a.w
		if x < 0 then
			return a.kind
		end
	end
	return allowed[#allowed].kind
end

return WaveMath
