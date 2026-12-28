--!strict
-- Переводит словесные статы оружия ("Medium", "Large") в числа по шкалам из Config/Combat.

local Shared = script.Parent.Parent
local Weapons = require(Shared.Config.Weapons)
local CombatConfig = require(Shared.Config.Combat)
local Types = require(script.Parent.Types)

export type WeaponDef = Weapons.WeaponDef

local WeaponStats = {}

WeaponStats.DefaultWeapon = "Longsword"

function WeaponStats.get(id: string?): WeaponDef
	local def = if id then Weapons[id] else nil
	return def or Weapons[WeaponStats.DefaultWeapon]
end

function WeaponStats.exists(id: any): boolean
	return type(id) == "string" and Weapons[id] ~= nil
end

function WeaponStats.windup(def: WeaponDef): number
	return CombatConfig.Windup[def.speed]
end

-- Замах с учётом усталости: stamina = сколько останется после оплаты удара.
function WeaponStats.windupTired(def: WeaponDef, stamina: number, maxStamina: number): number
	local base = CombatConfig.Windup[def.speed]
	local tired = CombatConfig.Exhausted
	if maxStamina > 0 and stamina / maxStamina < tired.Below then
		return base * tired.WindupFactor
	end
	return base
end

function WeaponStats.release(def: WeaponDef): number
	return CombatConfig.Release[def.speed]
end

function WeaponStats.recovery(def: WeaponDef): number
	return CombatConfig.Recovery[def.speed]
end

function WeaponStats.attackCost(def: WeaponDef): number
	return CombatConfig.AttackCost[def.attackCost]
end

-- Сколько стамины теряет defender, когда блокирует удар attacker (обычный блок, не парирование).
function WeaponStats.blockDrain(defender: WeaponDef, attacker: WeaponDef): number
	return CombatConfig.BlockCost[defender.blockCost] + CombatConfig.Pressure[attacker.pressure]
end

function WeaponStats.feintCost(def: WeaponDef): number
	return def.feintCost or CombatConfig.FeintCost
end

function WeaponStats.baseDamage(def: WeaponDef, dir: Types.Direction): number
	return if dir == "Center" then def.thrust else def.slash
end

-- Есть ли гиперброня на этой доле замаха (0..1). В release гиперброня тоже есть, если она вообще есть у оружия.
function WeaponStats.hasHyperArmor(def: WeaponDef, windupFraction: number): boolean
	local from = def.hyperArmorFrom
	return from ~= nil and windupFraction >= from
end

return WeaponStats
