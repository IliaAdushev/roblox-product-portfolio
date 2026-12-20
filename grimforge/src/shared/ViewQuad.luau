--!strict
-- П3: какой кусок пола видит боевая камера (Config.Camera.Combat, та же, что в CombatCamera.client).
-- Камера смотрит на target сверху под углом Pitch с расстояния Distance, вертикальный угол обзора FieldOfView,
-- ширина экрана = высота × aspect. Лучи через 4 угла экрана до пола (floorY) дают четырёхугольник (трапецию).
-- Всё, что на полу за его краем, не видно, и высокая модель там тоже не видна: камера выше врагов, а выше пола
-- видимая часть только уже. Только расчёт, без Instance: нужен серверу (точка появления) и проверкам.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ViewQuad = {}

-- край четырёхугольника: внутри nx * x + nz * z <= c, (nx, nz) единичный и смотрит наружу
export type Plane = { nx: number, nz: number, c: number }

-- 4 угла видимой части пола: низ-лево, низ-право, верх-право, верх-лево экрана
function ViewQuad.Corners(target: Vector3, floorY: number, aspect: number): { Vector3 }
	local cam = Config.Camera.Combat
	local pitch = math.rad(cam.Pitch)
	local eye = target + Vector3.new(0, cam.Distance * math.sin(pitch), -cam.Distance * math.cos(pitch))
	local cf = CFrame.lookAt(eye, target)
	local ty = math.tan(math.rad(cam.FieldOfView) / 2)
	local tx = ty * aspect
	local out = {}
	for _, s in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		local dir = cf.LookVector + cf.RightVector * (tx * s[1]) + cf.UpVector * (ty * s[2])
		-- верхний край экрана при наклоне 60° и угле 70° смотрит вниз под 25°, до горизонта далеко; на всякий случай
		local dy = math.min(dir.Y, -1e-3)
		local t = (floorY - eye.Y) / dy
		table.insert(out, Vector3.new(eye.X + dir.X * t, floorY, eye.Z + dir.Z * t))
	end
	return out
end

function ViewQuad.Planes(corners: { Vector3 }): { Plane }
	local n = #corners
	local area = 0
	for i = 1, n do
		local a, b = corners[i], corners[i % n + 1]
		area += a.X * b.Z - b.X * a.Z
	end
	local sign = if area > 0 then 1 else -1
	local planes = {}
	for i = 1, n do
		local a, b = corners[i], corners[i % n + 1]
		local ex, ez = b.X - a.X, b.Z - a.Z
		local len = math.sqrt(ex * ex + ez * ez)
		local nx, nz = sign * ez / len, -sign * ex / len
		table.insert(planes, { nx = nx, nz = nz, c = nx * a.X + nz * a.Z })
	end
	return planes
end

-- насколько точка за краем (больше 0: вне видимой части). Настоящее расстояние до четырёхугольника не меньше этого
function ViewQuad.Dist(planes: { Plane }, p: Vector3): number
	local d = -math.huge
	for _, pl in planes do
		d = math.max(d, pl.nx * p.X + pl.nz * p.Z - pl.c)
	end
	return d
end

-- от точки o внутри идём по полу в сторону u (единичный, по полу): через сколько студов окажемся на m за краем
function ViewQuad.Exit(planes: { Plane }, o: Vector3, u: Vector3, m: number): number
	local t = math.huge
	for _, pl in planes do
		local b = pl.nx * u.X + pl.nz * u.Z
		if b > 1e-6 then
			t = math.min(t, (m - (pl.nx * o.X + pl.nz * o.Z - pl.c)) / b)
		end
	end
	return math.max(t, 0)
end

return ViewQuad
