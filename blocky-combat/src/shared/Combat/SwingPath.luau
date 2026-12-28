--!strict
-- Траектории оружия. Одна и та же функция используется:
--   * сервером для sweep хитбокса во время release,
--   * клиентом для вида от первого лица (viewmodel),
--   * клиентом для анимации чужих персонажей (вид со стороны).
-- Поэтому что видит противник, то и бьёт.
--
-- Все позы задаются в "пространстве замаха" (aim space): начало координат на уровне шеи,
-- -Z вперёд по взгляду, +X вправо, +Y вверх.
-- Поза это CFrame оружия: начало в основном хвате, +Y вдоль клинка к острию, -Z сторона лезвия.

local Shared = script.Parent.Parent
local CombatConfig = require(Shared.Config.Combat)
local Types = require(script.Parent.Types)
local Weapons = require(Shared.Config.Weapons)
local SwingStyles = require(Shared.Config.SwingStyles)

type Direction = Types.Direction
type WeaponDef = Weapons.WeaponDef

local SwingPath = {}

-- Удары идут на уровне груди (на 0.75 ниже центра замаха): чтобы попасть в голову, надо поднять взгляд примерно на 10°.
local SLASH_PIVOT = Vector3.new(0, -0.75, 0)
local TOP_PIVOT = Vector3.new(0.3, -0.5, 0)

-- Плоскость и углы для каждого рубящего направления.
-- В локальном пространстве дуги клинок смотрит в r = (sin θ, 0, -cos θ).
type Arc = { plane: CFrame, pivot: Vector3, from: number, to: number, radius: number }

-- Готовый стиль: дуги посчитаны один раз. Числа в Config/SwingStyles.
type Built = {
	arcs: { [string]: Arc },
	thrustFrom: number,
	thrustTo: number,
	idle: CFrame,
}

local THRUST_PIVOT = Vector3.new(0.35, -1.1, 0)
local THRUST_AIM_POINT = Vector3.new(0, -0.75, -5) -- остриё на уровне груди, в голову надо целиться

-- Построить CFrame оружия по направлению клинка и стороне лезвия.
local function pose(position: Vector3, bladeDir: Vector3, edgeDir: Vector3): CFrame
	local y = bladeDir.Unit
	local edge = edgeDir - y * edgeDir:Dot(y)
	if edge.Magnitude < 1e-4 then
		edge = Vector3.new(0, 0, 1):Cross(y)
	end
	local z = -edge.Unit
	local x = y:Cross(z)
	return CFrame.fromMatrix(position, x, y, z)
end
SwingPath.pose = pose

local function easeInOut(a: number): number
	return (1 - math.cos(math.pi * math.clamp(a, 0, 1))) / 2
end

local function easeOut(a: number): number
	local c = math.clamp(a, 0, 1)
	return 1 - (1 - c) * (1 - c)
end
SwingPath.easeOut = easeOut
SwingPath.easeInOut = easeInOut

local function arcPose(arc: Arc, theta: number): CFrame
	local sign = if arc.to > arc.from then 1 else -1
	local rLocal = Vector3.new(math.sin(theta), 0, -math.cos(theta))
	local tangentLocal = Vector3.new(math.cos(theta), 0, math.sin(theta)) * sign
	local r = arc.plane:VectorToWorldSpace(rLocal)
	local tangent = arc.plane:VectorToWorldSpace(tangentLocal)
	return pose(arc.pivot + r * arc.radius, r, tangent)
end

local function thrustPose(z: number): CFrame
	local dir = (THRUST_AIM_POINT - THRUST_PIVOT).Unit
	local side = Vector3.new(0, 1, 0):Cross(dir)
	return pose(THRUST_PIVOT + dir * z, dir, side)
end

local built: { [string]: Built } = {}

local function build(style: SwingStyles.Style): Built
	local roll = math.rad(style.slashRoll)
	local r = style.gripRadius
	return {
		arcs = {
			-- справа налево, сверху вниз по диагонали
			Right = {
				plane = CFrame.Angles(0, 0, roll),
				pivot = SLASH_PIVOT,
				from = math.rad(style.slashFrom),
				to = math.rad(style.slashTo),
				radius = r,
			},
			-- слева направо
			Left = {
				plane = CFrame.Angles(0, 0, -roll),
				pivot = SLASH_PIVOT,
				from = -math.rad(style.slashFrom),
				to = -math.rad(style.slashTo),
				radius = r,
			},
			-- сверху вниз: плоскость повёрнута вертикально (r = (0, sin θ, -cos θ))
			Top = {
				plane = CFrame.Angles(0, 0, math.rad(90)),
				pivot = TOP_PIVOT,
				from = math.rad(style.topFrom),
				to = math.rad(style.topTo),
				radius = r,
			},
		},
		thrustFrom = style.thrustFrom,
		thrustTo = style.thrustTo,
		idle = pose(style.idlePosition, style.idleBlade, style.idleEdge),
	}
end

-- Стиль оружия (по id, потом по категории, иначе меч).
local function styleOf(def: WeaponDef): Built
	local name = SwingStyles.ById[def.id] or SwingStyles.ByCategory[def.category] or SwingStyles.Default
	local b = built[name]
	if not b then
		b = build(SwingStyles.Styles[name] or SwingStyles.Styles[SwingStyles.Default])
		built[name] = b
	end
	return b
end

-- Пространство замаха в мире. pitch: наклон взгляда (радианы, вверх положительный).
function SwingPath.aimFrame(rootPosition: Vector3, yaw: number, aimHeight: number, pitch: number, dir: Direction?): CFrame
	local factor = if dir == "Center" then CombatConfig.ThrustPitchFactor else CombatConfig.SlashPitchFactor
	local p = math.clamp(pitch, -CombatConfig.MaxPitch, CombatConfig.MaxPitch) * factor
	return CFrame.new(rootPosition + Vector3.new(0, aimHeight, 0)) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(p, 0, 0)
end

-- Поворот по горизонтали из CFrame (смотрит по LookVector).
function SwingPath.yawOf(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

function SwingPath.idlePose(def: WeaponDef): CFrame
	return styleOf(def).idle
end

local carryCache: { [string]: CFrame } = {}

-- Как оружие несут вне боя (одной рукой): на плече, в опущенной руке или стоймя.
function SwingPath.carryPose(def: WeaponDef): CFrame
	local cached = carryCache[def.id]
	if cached then
		return cached
	end
	local name = SwingStyles.ById[def.id] or SwingStyles.ByCategory[def.category] or SwingStyles.Default
	local carry = SwingStyles.CarryById[def.id] or SwingStyles.Carry[name] or SwingStyles.Carry[SwingStyles.Default]
	local cf = pose(carry.position, carry.blade, carry.edge)
	carryCache[def.id] = cf
	return cf
end

-- Поза в конце замаха (= начало release).
function SwingPath.windupPose(def: WeaponDef, dir: Direction): CFrame
	if dir == "Center" then
		return thrustPose(styleOf(def).thrustFrom)
	end
	return SwingPath.releasePose(def, dir, 0)
end

-- Поза во время release, alpha от 0 до 1.
function SwingPath.releasePose(def: WeaponDef, dir: Direction, alpha: number): CFrame
	local style = styleOf(def)
	if dir == "Center" then
		return thrustPose(style.thrustFrom + (style.thrustTo - style.thrustFrom) * easeOut(alpha))
	end
	local arc = style.arcs[dir]
	local theta = arc.from + (arc.to - arc.from) * easeInOut(alpha)
	return arcPose(arc, theta)
end

-- Поза отскока: клинок откатывается назад по дуге от точки, где упёрся.
function SwingPath.bounceOffset(dir: Direction): CFrame
	if dir == "Center" then
		return CFrame.new(0, 0, 0.8)
	elseif dir == "Top" then
		return CFrame.Angles(math.rad(35), 0, 0)
	elseif dir == "Right" then
		return CFrame.Angles(0, math.rad(-35), 0)
	else
		return CFrame.Angles(0, math.rad(35), 0)
	end
end

local BLOCK_POSES: { [string]: CFrame } = {
	-- оружие вертикально справа, лезвие смотрит вправо
	Right = pose(Vector3.new(0.95, -0.25, -1.15), Vector3.new(0.1, 1, -0.1), Vector3.new(1, 0, 0)),
	-- вертикально слева
	Left = pose(Vector3.new(-0.7, -0.25, -1.15), Vector3.new(-0.1, 1, -0.1), Vector3.new(-1, 0, 0)),
	-- горизонтально над головой, вторая рука на клинке
	Top = pose(Vector3.new(0.85, 0.75, -1.0), Vector3.new(-1, 0.08, 0), Vector3.new(0, 1, 0)),
	-- горизонтально внизу, вторая рука на клинке
	Center = pose(Vector3.new(0.85, -0.95, -1.2), Vector3.new(-1, 0.1, 0), Vector3.new(0, 0, -1)),
}

function SwingPath.blockPose(_def: WeaponDef, dir: Direction): CFrame
	return BLOCK_POSES[dir]
end

-- Оглушение после пробития блока: оружие опущено.
function SwingPath.stunPose(_def: WeaponDef): CFrame
	return pose(Vector3.new(0.5, -1.25, -0.7), Vector3.new(0.2, -0.35, -1), Vector3.new(0, -1, 0))
end

-- Где вторая рука (координата вдоль оружия) или nil, если оружие одноручное.
function SwingPath.offHandY(def: WeaponDef, blockingDir: Direction?): number?
	if blockingDir == "Top" or blockingDir == "Center" then
		return (def.bladeStart + def.bladeEnd) * 0.45
	end
	return def.offGrip
end

-- Точки вдоль клинка в мире для sweep.
function SwingPath.bladePoints(def: WeaponDef, weaponCFrame: CFrame, count: number, out: { Vector3 }?): { Vector3 }
	local points = out or table.create(count)
	for i = 1, count do
		local y = def.bladeStart + (def.bladeEnd - def.bladeStart) * (i - 1) / (count - 1)
		points[i] = weaponCFrame:PointToWorldSpace(Vector3.new(0, y, 0))
	end
	return points
end

return SwingPath
