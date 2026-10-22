--!strict
-- Геометрия ударов. Одна и та же функция считает положение оружия:
--   * на сервере для трассеров (урон, парирование, клэш),
--   * на клиенте для вида от первого лица и для чужих бойцов.
-- Поэтому что видно на экране, то и бьёт.
--
-- "Пространство взгляда" (aim space): начало на линии плеч, -Z вперёд по взгляду, +X вправо, +Y вверх.
-- Поза оружия это CFrame основного хвата (правая рука): +Y вдоль клинка к острию, -Z сторона лезвия.
--
-- Угол рубящего удара как в Mordhau ("240"): 0 = сверху, 90 = горизонтально справа,
-- 120 = снизу справа. Отрицательные углы = то же слева. Удар идёт ОТ этого направления через центр.

local Shared = script.Parent.Parent
local CombatConfig = require(Shared.Config.Combat)
local Weapons = require(Shared.Config.Weapons)

type WeaponDef = Weapons.WeaponDef

export type Kind = "Strike" | "Stab"

local Swing = {}

Swing.MaxAngle = 120
Swing.AimHeight = 1.15 -- линия плеч над HumanoidRootPart (R15)
Swing.EyeHeight = 1.65 -- глаза над HumanoidRootPart

local PIVOT = Vector3.new(0, -0.25, -0.5) -- центр дуги: перед грудью (руки вытянуты, замах виден у края экрана)
local GRIP_RADIUS = 0.95 -- руки от центра дуги
local PHI_START = math.rad(-30) -- замах: клинок заведён назад за плечо (как в Mordhau)
local PHI_END = math.rad(165) -- конец проводки
local STRIKE_PITCH = 0.75 -- удар следует за наклоном взгляда не полностью (тело не гнётся)
local STAB_PITCH = 0.95

-- Построить CFrame оружия по направлению клинка и стороне лезвия.
local function pose(position: Vector3, bladeDir: Vector3, edgeDir: Vector3): CFrame
	local y = bladeDir.Unit
	local edge = edgeDir - y * edgeDir:Dot(y)
	if edge.Magnitude < 1e-4 then
		edge = Vector3.new(0, 0, -1):Cross(y)
		if edge.Magnitude < 1e-4 then
			edge = Vector3.new(1, 0, 0)
		end
	end
	local z = -edge.Unit
	local x = y:Cross(z)
	return CFrame.fromMatrix(position, x, y, z)
end
Swing.pose = pose

function Swing.easeInOut(a: number): number
	return (1 - math.cos(math.pi * math.clamp(a, 0, 1))) / 2
end

function Swing.easeOut(a: number): number
	local c = math.clamp(a, 0, 1)
	return 1 - (1 - c) * (1 - c)
end

function Swing.studs(cm: number): number
	return cm / CombatConfig.CmPerStud
end

-- Мировой CFrame пространства взгляда.
function Swing.aimFrame(rootPosition: Vector3, yaw: number, pitch: number, kind: Kind?): CFrame
	local factor = if kind == "Stab" then STAB_PITCH else STRIKE_PITCH
	local p = math.clamp(pitch, -math.rad(80), math.rad(80)) * factor
	return CFrame.new(rootPosition + Vector3.new(0, Swing.AimHeight, 0)) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(p, 0, 0)
end

-- Угол поворота по горизонтали из направления взгляда.
function Swing.yawOf(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

function Swing.pitchOf(look: Vector3): number
	return math.asin(math.clamp(look.Unit.Y, -1, 1))
end

-- Откуда идёт удар (единичный вектор в плоскости экрана).
function Swing.strikeFrom(angleDeg: number): Vector3
	local a = math.rad(angleDeg)
	return Vector3.new(math.sin(a), math.cos(a), 0)
end

local FORWARD = Vector3.new(0, 0, -1)

-- Поза рубящего удара по фазе дуги phi (радианы, 0 = клинок смотрит туда, откуда удар, 90° = вперёд).
local function strikeArc(def: WeaponDef, angleDeg: number, phi: number): CFrame
	local d = Swing.strikeFrom(angleDeg)
	local b = d * math.cos(phi) + FORWARD * math.sin(phi)
	local tangent = -d * math.sin(phi) + FORWARD * math.cos(phi)
	-- в середине удара руки вытягиваются вперёд
	local reach = GRIP_RADIUS + 0.25 * math.max(0, math.sin(phi))
	local oneHand = def.hands == "One"
	local pivot = PIVOT + (if oneHand then Vector3.new(0.25, 0, 0) else Vector3.zero)
	return pose(pivot + b * reach, b, tangent)
end

-- Только для своего вида от первого лица: на замахе клинок за плечом не виден, поэтому
-- доворачиваем позу вперёд вокруг центра дуги на angle (рад). На хитбоксы не влияет:
-- к середине удара поправка уже ноль.
function Swing.firstPersonBias(kind: Kind, angleDeg: number, pose: CFrame, angle: number): CFrame
	if kind == "Stab" or angle == 0 then
		return pose
	end
	local d = Swing.strikeFrom(angleDeg)
	local axis = Vector3.new(-d.Y, d.X, 0)
	if axis.Magnitude < 1e-3 then
		return pose
	end
	return CFrame.new(PIVOT) * CFrame.fromAxisAngle(axis.Unit, angle) * CFrame.new(-PIVOT) * pose
end

-- Замах закончен: оружие отведено, сейчас начнётся release.
function Swing.cocked(def: WeaponDef, kind: Kind, angleDeg: number): CFrame
	if kind == "Stab" then
		return Swing.stab(def, 0)
	end
	return strikeArc(def, angleDeg, PHI_START)
end

-- Поза в release, alpha 0..1.
function Swing.release(def: WeaponDef, kind: Kind, angleDeg: number, alpha: number): CFrame
	if kind == "Stab" then
		return Swing.stab(def, Swing.easeOut(alpha))
	end
	-- быстрее в середине, как настоящий взмах
	local a = Swing.easeInOut(alpha) * 0.7 + alpha * 0.3
	return strikeArc(def, angleDeg, PHI_START + (PHI_END - PHI_START) * a)
end

-- Укол: z 0 = отведено назад, 1 = рука вытянута.
function Swing.stab(def: WeaponDef, z: number): CFrame
	local oneHand = def.hands == "One"
	local back = if oneHand then Vector3.new(0.7, -0.4, -0.3) else Vector3.new(0.45, -0.45, -0.35)
	local front = Vector3.new(0.15, -0.25, -1.65)
	local p = back:Lerp(front, z)
	local aimPoint = Vector3.new(0, -0.05, -9)
	local dir = (aimPoint - p).Unit
	return pose(p, dir, Vector3.new(1, 0, 0))
end

-- Стойка (оружие поднято перед собой).
function Swing.idle(def: WeaponDef): CFrame
	if def.category == "Fists" then
		return pose(Vector3.new(0.5, -0.15, -1.3), Vector3.new(0, 1, 0), FORWARD)
	elseif def.category == "Polearm" then
		return pose(Vector3.new(0.45, -0.45, -0.9), Vector3.new(-0.15, 0.35, -1), Vector3.new(1, 0, 0))
	elseif def.hands == "One" then
		return pose(Vector3.new(0.6, -0.3, -1.3), Vector3.new(-0.25, 0.85, -0.35), Vector3.new(-1, 0, -0.4))
	end
	return pose(Vector3.new(0.35, -0.3, -1.35), Vector3.new(-0.3, 0.85, -0.4), Vector3.new(-1, 0, -0.3))
end

-- Парирование: клинок поперёк линии удара, сдвинут в ту сторону, откуда удар идёт.
-- incomingAngle: откуда летит удар с точки зрения защитника (0 сверху, + справа, - слева, ±120 снизу).
function Swing.parry(def: WeaponDef, incomingAngle: number?): CFrame
	if def.category == "Fists" then
		return pose(Vector3.new(0.3, 0.05, -0.9), Vector3.new(0, 1, 0), FORWARD)
	end
	local a = math.rad(math.clamp(incomingAngle or 25, -Swing.MaxAngle, Swing.MaxAngle))
	local s = Vector3.new(math.sin(a), math.cos(a), 0) -- откуда удар
	-- клинок перпендикулярно удару, остриё вверх/вбок
	local perp = if a >= 0 then Vector3.new(-math.cos(a), math.sin(a), 0) else Vector3.new(math.cos(a), -math.sin(a), 0)
	local len = math.min(Swing.studs(def.length), 3.2)
	local grip = Vector3.new(0.2, -0.15, -1.15) + s * 0.45 - perp * (len * 0.35)
	return pose(grip, perp + FORWARD * 0.25, s + FORWARD * 0.3)
end

-- Поворот корпуса (рад, + = влево) и наклон для красоты: на замахе тело заводится в сторону удара,
-- на ударе проворачивается через центр. Только картинка, на хитбоксы не влияет.
function Swing.torsoTwist(kind: Kind, angleDeg: number, phase: string, alpha: number): number
	if kind == "Stab" then
		if phase == "Windup" then
			return -0.25 * alpha
		elseif phase == "Release" then
			return -0.25 + 0.45 * alpha
		end
		return 0
	end
	local side = math.sin(math.rad(angleDeg)) -- 1 справа, -1 слева, 0 сверху
	local amount = 0.55 * side + 0.08
	if phase == "Windup" then
		return -amount * alpha
	elseif phase == "Release" then
		return -amount + 2 * amount * Swing.easeInOut(alpha)
	end
	return 0
end

-- Точки трассеров вдоль клинка в мире. Какая часть оружия ранит, зависит от типа.
function Swing.tracerRange(def: WeaponDef, kind: Kind): (number, number)
	local len = Swing.studs(def.length)
	if kind == "Stab" then
		return len * 0.8, len
	end
	if def.category == "Axe" or def.category == "Blunt" then
		return len * 0.6, len
	elseif def.category == "Polearm" then
		return len * 0.35, len
	elseif def.category == "Fists" then
		return 0, len
	end
	return len * 0.2, len
end

function Swing.tracers(def: WeaponDef, kind: Kind, grip: CFrame, out: { Vector3 }?): { Vector3 }
	local points = out or {}
	local a, b = Swing.tracerRange(def, kind)
	local n = CombatConfig.TracerPoints
	for i = 1, n do
		local t = (i - 1) / (n - 1)
		points[i] = (grip * CFrame.new(0, a + (b - a) * t, 0)).Position
	end
	return points
end

-- Насколько два удара "зеркальны" для чамбера: тот же тип, угол с той же стороны и близко.
function Swing.isMirror(kindA: Kind, angleA: number, kindB: Kind, angleB: number, tolerance: number): boolean
	if kindA ~= kindB then
		return false
	end
	if kindA == "Stab" then
		return true
	end
	return math.abs(angleA - angleB) <= tolerance
end

-- Угол удара по движению мыши (dx вправо, dy вверх), как в Mordhau: мышь показывает,
-- куда пойдёт клинок. Вниз = удар сверху, влево = удар справа налево, вверх = удар снизу.
-- Если мышь почти не двигалась, остаётся прежний угол.
function Swing.angleFromMouse(dx: number, dy: number, lastAngle: number): number
	local mag = math.sqrt(dx * dx + dy * dy)
	if mag < 3 then
		return lastAngle
	end
	-- откуда идёт удар = противоположно движению мыши; угол от "вверх" по часовой стрелке
	local a = math.deg(math.atan2(-dx, -dy))
	if math.abs(a) > Swing.MaxAngle then
		-- мышь вверх: удар снизу с той стороны, куда она чуть ушла (или с прежней стороны)
		local side = if math.abs(dx) > mag * 0.15 then -math.sign(dx) elseif lastAngle < 0 then -1 else 1
		a = Swing.MaxAngle * side
	end
	return a
end

return Swing
