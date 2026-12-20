--!strict
-- Полёт фаербола огненной палочки (задача 1.9, А14): дугой от персонажа, сверху на цель.
-- Один и тот же расчёт на сервере (когда взрыв) и на клиенте (что видно), чтобы они совпадали.
-- По горизонтали шар летит к текущей точке цели со скоростью Speed; высота по доле пути:
-- от высоты старта к высоте цели плюс дуга 4 * Arc * f * (1 - f), к концу дуга уходит в ноль.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

export type Flight = {
	pos: Vector3,
	flat: Vector3, -- положение по полу (Y = 0)
	y0: number,
	traveled: number,
	arc: number,
}

local WandMath = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function WandMath.New(start: Vector3, target: Vector3): Flight
	local fb = Config.Fireball
	local d = (flat(target) - flat(start)).Magnitude
	return {
		pos = start,
		flat = flat(start),
		y0 = start.Y,
		traveled = 0,
		arc = math.clamp(d * fb.ArcPerStud, fb.ArcMin, fb.ArcMax),
	}
end

-- шаг полёта к точке target; true, когда долетел (pos = точка взрыва)
function WandMath.Step(f: Flight, target: Vector3, dt: number): boolean
	local toTarget = flat(target) - f.flat
	local remaining = toTarget.Magnitude
	local step = Config.Weapons.FireWand.Speed * dt
	if remaining <= step + Config.Fireball.HitDistance then
		f.traveled += remaining
		f.flat = flat(target)
		f.pos = target
		return true
	end
	f.flat += toTarget.Unit * step
	f.traveled += step
	remaining -= step
	local k = f.traveled / (f.traveled + remaining)
	local y = f.y0 + (target.Y - f.y0) * k + f.arc * 4 * k * (1 - k)
	f.pos = Vector3.new(f.flat.X, y, f.flat.Z)
	return false
end

return WandMath
