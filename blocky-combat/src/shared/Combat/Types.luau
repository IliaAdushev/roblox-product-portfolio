--!strict
-- Общие типы и справочники боевой системы.

export type Direction = "Top" | "Right" | "Left" | "Center"
export type CombatState =
	"Idle"
	| "Windup"
	| "Release"
	| "Recovery"
	| "Block"
	| "Stagger"
	| "Stun"
	| "Slide"
	| "Knockdown"
	| "Draw" -- натягивает лук
	| "Reload" -- перезаряжает арбалет
	| "Cast" -- лечится аптечкой
	| "Dead"
export type Zone = "Head" | "Body" | "Legs"
export type DamageType = "Physical" | "Magic"

-- Любой урон в игре описывается так (магия и стрелы появятся в P3, поле type уже есть).
export type DamageInfo = {
	amount: number,
	type: DamageType,
	zone: Zone,
	source: string, -- "Melee" / "Riposte" / "Slide" / "Projectile" ...
	position: Vector3,
}

local Types = {}

Types.Directions = { "Right", "Top", "Left", "Center" } :: { Direction }

local directionSet: { [string]: boolean } = { Top = true, Right = true, Left = true, Center = true }

function Types.isDirection(value: any): boolean
	return type(value) == "string" and directionSet[value] == true
end

-- С какой стороны удар приходит к тому, кого бьют (они смотрят друг на друга).
-- Удар атакующего "справа" идёт справа налево от него, то есть защитник видит его слева.
-- Поэтому такой удар блокируется блоком "слева". Сверху и укол не зеркалятся.
function Types.incomingSide(attackDir: Direction): Direction
	if attackDir == "Right" then
		return "Left"
	elseif attackDir == "Left" then
		return "Right"
	end
	return attackDir
end

-- Названия для интерфейса.
Types.DirectionNames = {
	Top = "сверху",
	Right = "справа",
	Left = "слева",
	Center = "укол",
} :: { [string]: string }

return Types
