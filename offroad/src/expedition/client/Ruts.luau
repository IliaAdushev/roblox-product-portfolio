--!strict
-- Колея: где по мягкому грунту уже проехали, ехать легче (как в over the hill).
-- Сетка 4x4 стада, у каждой клетки счётчик проездов. Только на этом клиенте.

local Ruts = {}

local CELL = 4
local cells: { [Vector2]: number } = {}

local function key(p: Vector3): Vector2
	return Vector2.new(math.floor(p.X / CELL), math.floor(p.Z / CELL))
end

function Ruts.mark(p: Vector3)
	local k = key(p)
	cells[k] = math.min((cells[k] or 0) + 1, 40)
end

-- Множитель сопротивления грунта: 1 на нетронутом, до 0.45 в накатанной колее
function Ruts.factor(p: Vector3): number
	local n = cells[key(p)] or 0
	return math.max(0.45, 1 / (1 + n * 0.08))
end

return Ruts
