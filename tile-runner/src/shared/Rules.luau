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
	local st = Config.Style
	local raw = 1 + actions * st.MultPerAction
	if raw <= st.SoftCap then
		return raw
	end
	return st.SoftCap + (raw - st.SoftCap) * st.SoftSlope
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

-- прибавка за cleanSecs секунд чистого бега (без стана)
function Rules.ramp(cleanSecs: number): number
	local m = Config.Move
	return m.Ramp * (1 - math.exp(-math.max(0, cleanSecs) / m.RampTime))
end

-- скорость после n успешных прыжков (+ бонус, например за бег по стене, + разгон за чистый бег)
function Rules.speed(jumps: number, bonus: number?, cleanSecs: number?): number
	return Config.Move.BaseSpeed
		+ jumps * Config.Move.SpeedPerJump
		+ (bonus or 0)
		+ (if cleanSecs then Rules.ramp(cleanSecs) else 0)
end

-- сколько секунд в воздухе после прыжка с места на ту же высоту (dj = с двойным прыжком в верхней точке)
function Rules.jumpAir(dj: boolean?): number
	local g = Config.DashGap.Gravity
	local vy = Config.Move.JumpPower
	if not dj then
		return 2 * vy / g
	end
	local v2 = Config.Shop.DoubleJumpPower
	local top = vy * vy / (2 * g) + v2 * v2 / (2 * g)
	return vy / g + v2 / g + math.sqrt(2 * top / g)
end

-- длина дыры, которую берёт только прыжок с рывком (на скорости speed). nil = окна нет
function Rules.dashGapLen(speed: number, dj: boolean?): number?
	local d = Config.DashGap
	local sh = Config.Shop
	local noDash = speed * Rules.jumpAir(dj)
	-- рывок в воздухе: DashTime секунд летишь со скоростью speed + DashSpeed и не падаешь
	local extra = (speed + sh.DashSpeed) * sh.DashTime
	local window = extra - d.Margin - d.Comfort
	if window < 2 then
		return nil
	end
	return noDash + d.Margin + window * 0.35
end

function Rules.formatTime(sec: number): string
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

return Rules
