--!strict
-- Полёт стрел лука и метательных ножей (задача 2.3, У2). Один и тот же расчёт на сервере (попадания)
-- и на клиенте (что видно), как WandMath у фаербола. Снаряд летит по полу на постоянной высоте старта
-- со скоростью speed, пока не пролетит range. Если задана цель и turn > 0, направление каждый шаг
-- поворачивает к цели не быстрее turn градусов в секунду (стрела «слегка подводится к врагу»).
-- У3: grow: на сколько градусов в секунду доворот растёт за каждую секунду полёта (водяной шар: при промахе
-- круг всё уже, и шар попадает, а не ходит по орбите вокруг врага). У стрел и ножей 0.

local ShotMath = {}

export type Flight = {
	pos: Vector3,
	dir: Vector3, -- по полу, длина 1
	speed: number,
	range: number,
	traveled: number,
	turn: number, -- радиан в секунду (0: летит прямо)
	grow: number, -- радиан в секунду за секунду полёта
	age: number, -- секунд в полёте
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- повернуть направление по полу на deg градусов (против часовой, если смотреть сверху)
function ShotMath.Rotate(dir: Vector3, deg: number): Vector3
	return CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(dir)
end

function ShotMath.New(start: Vector3, dir: Vector3, speed: number, range: number, turnDeg: number, growDeg: number?): Flight
	local d = flat(dir)
	return {
		pos = start,
		dir = if d.Magnitude > 1e-4 then d.Unit else Vector3.new(0, 0, -1),
		speed = speed,
		range = range,
		traveled = 0,
		turn = math.rad(turnDeg),
		grow = math.rad(growDeg or 0),
		age = 0,
	}
end

-- шаг полёта; target: куда доворачивать (nil: прямо). Возвращает, откуда летел в этом шаге, и true, когда
-- пролетел всю дальность
function ShotMath.Step(f: Flight, target: Vector3?, dt: number): (Vector3, boolean)
	local from = f.pos
	if target and f.turn > 0 and dt > 0 then
		local want = flat(target - f.pos)
		if want.Magnitude > 1e-3 then
			want = want.Unit
			local angle = math.acos(math.clamp(f.dir:Dot(want), -1, 1))
			local maxAngle = (f.turn + f.grow * f.age) * dt
			if angle <= maxAngle then
				f.dir = want
			else
				-- поворот в ту сторону, где цель (из двух вариантов берём тот, что ближе к ней)
				local a = ShotMath.Rotate(f.dir, math.deg(maxAngle))
				local b = ShotMath.Rotate(f.dir, -math.deg(maxAngle))
				f.dir = if a:Dot(want) >= b:Dot(want) then a else b
			end
		end
	end
	local step = f.speed * dt
	local done = false
	if f.traveled + step >= f.range then
		step = f.range - f.traveled
		done = true
	end
	f.traveled += step
	f.pos += f.dir * step
	f.age += dt
	return from, done
end

return ShotMath
