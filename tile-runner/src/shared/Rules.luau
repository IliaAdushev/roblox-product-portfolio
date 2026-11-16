-- Чистые правила игры (без объектов Roblox): туман, множитель, ранг, деньги.
-- Ими пользуются и сервер, и клиент, поэтому числа на экране всегда совпадают с серверными.

local Config = require(script.Parent.Config)

local Rules = {}

-- где туман (в stud от старта дороги) через t секунд забега; delay = сдвиг от остановок тумана
function Rules.fogP(t: number, delay: number?): number
	local f = Config.Fog
	return -f.StartGap + f.Speed0 * t + 0.5 * f.Accel * t * t - (delay or 0)
end

function Rules.fogSpeed(t: number): number
	return Config.Fog.Speed0 + Config.Fog.Accel * t
end

function Rules.mult(actions: number): number
	return 1 + actions * Config.Style.MultPerAction
end

function Rules.rank(mult: number)
	local ranks = Config.Style.Ranks
	local best = ranks[1]
	for _, r in ranks do
		if mult >= r.min then
			best = r
		end
	end
	return best
end

function Rules.meters(studs: number): number
	return math.max(0, math.floor(studs / Config.Economy.StudsPerMeter))
end

function Rules.points(studs: number): number
	return Rules.meters(studs) * Config.Economy.PointsPerMeter
end

function Rules.money(points: number, mult: number): number
	return math.floor(points * mult)
end

-- скорость после n успешных прыжков (+ бонус, например за бег по стене)
function Rules.speed(jumps: number, bonus: number?): number
	return Config.Move.BaseSpeed + jumps * Config.Move.SpeedPerJump + (bonus or 0)
end

function Rules.formatTime(sec: number): string
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

return Rules
