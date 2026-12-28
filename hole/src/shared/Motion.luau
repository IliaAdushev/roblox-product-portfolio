-- Движение живых и едущих предметов. Положение считается по общему времени сервера
-- (workspace:GetServerTimeNow()), поэтому сервер и клиент видят предмет в одном месте
-- и проверка "съел честно" работает без пересылки позиций.
--
-- Типы (kind.move.type):
--   wander: ходит от точки к точке рядом со своим местом (радиус r в размерах предмета), между
--           переходами стоит; всегда смотрит туда, куда идёт
--   hop:    как wander, но на ходу подпрыгивает (лягушки, воробьи, кролики)
--   fly:    порхает плавными петлями над землёй (бабочки, пчёлы), смотрит по движению
--   drive:  ездит туда-обратно вдоль своего направления на r размеров (машины на дороге)
--   wiggle: медленно ползёт от точки к точке и извивается (червяк, гусеница)
-- Модели смотрят вдоль +Z: поворот yaw разворачивает +Z в (sin yaw, cos yaw).

local Motion = {}

-- Машины на дорогах (it.loop = {x0, z0, x1, z1}, it.ph 0..1): едут по кругу вокруг своего
-- квартала по правой полосе, с плавными поворотами. У всех одна скорость и равные промежутки,
-- поэтому машины одного круга не догоняют друг друга, а круги соседних кварталов идут по разным
-- полосам и поворачивают каждый в своём углу перекрёстка: никто ни в кого не въезжает.
-- it.still: машина стоит (парковки, дворы)
Motion.LOOP_SPEED = 20 -- studs мира в секунду
local LOOP_TURN = 10 -- радиус поворота на углах

function Motion.loopLength(x0: number, z0: number, x1: number, z1: number): number
	local rc = math.min(LOOP_TURN, (x1 - x0) / 2, (z1 - z0) / 2)
	return 2 * (x1 - x0 - 2 * rc) + 2 * (z1 - z0 - 2 * rc) + 2 * math.pi * rc
end

-- точка на круге через s studs от начала: x, z и направление движения
local function loopAt(x0: number, z0: number, x1: number, z1: number, s: number): (number, number, number, number)
	local rc = math.min(LOOP_TURN, (x1 - x0) / 2, (z1 - z0) / 2)
	local a, b = x1 - x0 - 2 * rc, z1 - z0 - 2 * rc
	local arc = math.pi * rc / 2
	-- 4 прямых и 4 дуги: низ (+x), угол, право (+z), угол, верх (-x), угол, лево (-z), угол
	local sides = { a, b, a, b }
	local starts = { { x0 + rc, z0, 1, 0 }, { x1, z0 + rc, 0, 1 }, { x1 - rc, z1, -1, 0 }, { x0, z1 - rc, 0, -1 } }
	local centers = { { x1 - rc, z0 + rc }, { x1 - rc, z1 - rc }, { x0 + rc, z1 - rc }, { x0 + rc, z0 + rc } }
	for k = 1, 4 do
		local st = starts[k]
		if s <= sides[k] then
			return st[1] + st[3] * s, st[2] + st[4] * s, st[3], st[4]
		end
		s -= sides[k]
		if s <= arc then
			local th = -math.pi / 2 + (k - 1) * math.pi / 2 + (if rc > 0 then s / rc else 0)
			local c = centers[k]
			return c[1] + rc * math.cos(th), c[2] + rc * math.sin(th), -math.sin(th), math.cos(th)
		end
		s -= arc
	end
	return x0 + rc, z0, 1, 0
end

Motion.MAX_RANGE = 6 -- самый дальний уход от базовой точки, в размерах предмета (для поиска)

-- детерминированное "случайное" 0..1 по номеру предмета, номеру отрезка и соли
local function rnd(id: number, k: number, salt: number): number
	local v = math.sin(id * 12.9898 + k * 78.233 + salt * 37.719) * 43758.5453
	return v - math.floor(v)
end

local function waypoint(id: number, k: number, R: number): (number, number)
	local a = rnd(id, k, 1) * math.pi * 2
	local d = math.sqrt(rnd(id, k, 2)) * R
	return math.cos(a) * d, math.sin(a) * d
end

local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end

local function angleLerp(a: number, b: number, t: number): number
	local d = ((b - a + math.pi) % (math.pi * 2)) - math.pi
	return a + d * t
end

-- ходьба по точкам: dx, dz, yaw, насколько сейчас "на ходу" (0..1 по отрезку движения, -1 стоит)
local function walk(it, R: number, speed: number, t: number, idleFrac: number): (number, number, number, number)
	local id = it.id
	local moveT = math.max(R * 0.8 / math.max(speed, 1e-3), 0.3)
	local T = moveT / (1 - idleFrac)
	local tt = t / T + rnd(id, 0, 9) * 10
	local k = math.floor(tt)
	local f = tt - k
	local idle = idleFrac * (0.6 + rnd(id, k, 3) * 0.8) -- у каждого отрезка своя пауза
	idle = math.min(idle, 0.85)
	local ax, az = waypoint(id, k, R)
	local bx, bz = waypoint(id, k + 1, R)
	local px, pz = waypoint(id, k - 1, R)
	local prevYaw = math.atan2(ax - px, az - pz)
	local nextYaw = math.atan2(bx - ax, bz - az)
	if f < idle then
		-- стоит на месте; под конец паузы поворачивается в сторону следующей точки
		local turn = math.clamp((f - idle * 0.7) / (idle * 0.3), 0, 1)
		return ax, az, angleLerp(prevYaw, nextYaw, smooth(turn)), -1
	end
	local m = (f - idle) / (1 - idle)
	local s = smooth(m)
	return ax + (bx - ax) * s, az + (bz - az) * s, nextYaw, m
end

-- смещение от базовой точки: dx, dz (studs мира), dy (над землёй), yaw (поворот)
function Motion.offset(it, kind, size: number, t: number): (number, number, number, number)
	local m = kind.move
	if not m then
		return 0, 0, 0, it.yaw
	end
	if it.still then
		return 0, 0, 0, it.yaw
	end
	local lp = it.loop
	if lp then
		local len = Motion.loopLength(lp[1], lp[2], lp[3], lp[4])
		local s = ((it.ph or 0) + t * Motion.LOOP_SPEED / len) % 1 * len
		local x, z, fx, fz = loopAt(lp[1], lp[2], lp[3], lp[4], s)
		return x - it.x, z - it.z, 0, math.atan2(fx, fz)
	end
	local speed = (m.speed or 1) * size
	if m.type == "drive" then
		local L = (m.r or 4) * size
		local ph = rnd(it.id, 0, 5)
		local period = 2 * L / math.max(speed, 1e-3)
		local u = ((t / period + ph) % 1)
		local d = if u < 0.5 then u * 2 else 2 - u * 2 -- 0..1..0
		local s = (smooth(d) - 0.5) * L
		local dirX, dirZ = math.sin(it.yaw), math.cos(it.yaw)
		local yaw = if u < 0.5 then it.yaw else it.yaw + math.pi
		return dirX * s, dirZ * s, 0, yaw
	end
	if m.type == "fly" then
		local R = (m.r or 2) * size
		local w = speed / math.max(R, 1e-3) * 0.5
		local p1, p2 = rnd(it.id, 0, 6) * 6.28, rnd(it.id, 0, 7) * 6.28
		local function pos(tt)
			return R * (math.sin(tt * w + p1) * 0.7 + math.sin(tt * w * 1.7 + p2) * 0.3),
				R * (math.cos(tt * w * 0.8 + p2) * 0.7 + math.sin(tt * w * 2.3 + p1) * 0.3)
		end
		local x, z = pos(t)
		local x2, z2 = pos(t + 0.05)
		local dy = size * (0.9 + 0.35 * math.sin(t * 3.1 + p1))
		return x, z, dy, math.atan2(x2 - x, z2 - z)
	end
	local R = (m.r or 2) * size
	if m.type == "wiggle" then
		local x, z, yaw = walk(it, R, speed, t, 0.35)
		return x, z, 0, yaw + math.sin(t * 4 + it.id) * 0.35
	end
	local idleFrac = if m.type == "hop" then 0.45 else 0.4
	local x, z, yaw, moving = walk(it, R, speed, t, idleFrac)
	local dy = 0
	if m.type == "hop" and moving >= 0 then
		-- 3 прыжка за переход
		dy = math.abs(math.sin(moving * math.pi * 3)) * size * 0.45
	end
	return x, z, dy, yaw
end

-- Походка (только для вида, на клиенте): как качается тело поверх движения.
-- Модель целиком один меш, поэтому лапы не двигаются, но тело "шагает": переваливается с боку
-- на бок, подпрыгивает на каждом шаге, наклоняется вперёд на ходу, на месте дышит.
-- Возвращает dy (studs мира), roll (крен вбок), pitch (+ = нос вниз).
local STEP = 0.45 -- длина шага в размерах предмета
local function gaitAmp(m: number): number
	-- скорость по отрезку (производная smooth): 0 у остановок, 1 посередине
	return math.clamp(6 * m * (1 - m), 0, 1)
end

function Motion.gait(it, kind, size: number, t: number): (number, number, number)
	local m = kind.move
	if not m then
		return 0, 0, 0
	end
	local id = it.id
	local ph = rnd(id, 0, 11) * 6.28
	if m.type == "drive" then
		-- подвеска: мелкая тряска
		return math.sin(t * 11 + ph) * size * 0.004, math.sin(t * 7 + ph) * 0.012, 0
	end
	if m.type == "fly" then
		-- трепыхание крыльями (частые подскоки) и крен в поворот
		local R = (m.r or 2) * size
		local speed = (m.speed or 1) * size
		local w = speed / math.max(R, 1e-3) * 0.5
		local p1, p2 = rnd(id, 0, 6) * 6.28, rnd(id, 0, 7) * 6.28
		local function yawAt(tt)
			local x1 = R * (math.sin(tt * w + p1) * 0.7 + math.sin(tt * w * 1.7 + p2) * 0.3)
			local z1 = R * (math.cos(tt * w * 0.8 + p2) * 0.7 + math.sin(tt * w * 2.3 + p1) * 0.3)
			local x2 = R * (math.sin((tt + 0.05) * w + p1) * 0.7 + math.sin((tt + 0.05) * w * 1.7 + p2) * 0.3)
			local z2 = R * (math.cos((tt + 0.05) * w * 0.8 + p2) * 0.7 + math.sin((tt + 0.05) * w * 2.3 + p1) * 0.3)
			return math.atan2(x2 - x1, z2 - z1)
		end
		local turn = ((yawAt(t + 0.1) - yawAt(t) + math.pi) % (math.pi * 2)) - math.pi
		local flap = math.sin(t * 22 + ph)
		return flap * size * 0.06, math.clamp(-turn * 2.5, -0.6, 0.6) + flap * 0.05, 0.1 + flap * 0.06
	end
	local R = (m.r or 2) * size
	local speed = (m.speed or 1) * size
	if m.type == "wiggle" then
		-- ползёт волной: тело то вытягивается вперёд носом, то поднимает хвост
		local w = math.sin(t * 5 + ph)
		return math.max(w, 0) * size * 0.03, 0, w * 0.06
	end
	local idleFrac = if m.type == "hop" then 0.45 else 0.4
	local _, _, _, moving = walk(it, R, speed, t, idleFrac)
	if moving < 0 then
		-- стоит: дышит (чуть поднимается) и иногда покачивает головой
		local b = math.sin(t * 2.4 + ph)
		return (b + 1) * size * 0.008, math.sin(t * 0.9 + ph) * 0.03, b * 0.015
	end
	if m.type == "hop" then
		-- 3 прыжка за переход: на взлёте нос вверх, на посадке нос вниз
		local u = (moving * 3) % 1
		return 0, 0, -0.3 * math.cos(u * math.pi)
	end
	local amp = gaitAmp(moving)
	-- шаги по времени: чем быстрее идёт, тем чаще
	local stepHz = (m.speed or 1) / STEP
	local s = t * stepHz * math.pi + ph
	return math.abs(math.sin(s)) * size * 0.07 * amp, math.sin(s) * 0.13 * amp, 0.1 * amp
end

-- Для моделей из частей (лапы, крылья): фаза шага в радианах, насколько сейчас идёт (0..1),
-- фаза текущего прыжка 0..1 (-1 = не в прыжке) и летает ли он
function Motion.cycle(it, kind, size: number, t: number): (number, number, number, boolean)
	local m = kind.move
	if not m then
		return 0, 0, -1, false
	end
	local ph = rnd(it.id, 0, 11) * 6.28
	if m.type == "fly" then
		return t * 6 + ph, 1, -1, true
	end
	if m.type == "drive" then
		return t * 4 + ph, 1, -1, false
	end
	if m.type == "wiggle" then
		return t * 5 + ph, 1, -1, false
	end
	local R = (m.r or 2) * size
	local speed = (m.speed or 1) * size
	local idleFrac = if m.type == "hop" then 0.45 else 0.4
	local _, _, _, moving = walk(it, R, speed, t, idleFrac)
	if moving < 0 then
		return t * 2 + ph, 0, -1, false
	end
	local hop = if m.type == "hop" then (moving * 3) % 1 else -1
	return t * (m.speed or 1) / STEP * math.pi + ph, gaitAmp(moving), hop, false
end

function Motion.now(): number
	return workspace:GetServerTimeNow()
end

return Motion
