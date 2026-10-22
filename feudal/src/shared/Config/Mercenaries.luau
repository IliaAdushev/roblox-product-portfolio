--!strict
-- Наёмники (готовые сборки) и бюджет очков, как в Mordhau.
-- Своя сборка: оружие + броня по зонам, сумма не больше Budget.

local Armor = require(script.Parent.Armor)
local Weapons = require(script.Parent.Weapons)

export type Loadout = {
	primary: string,
	armor: Armor.Tiers,
}

export type Preset = {
	id: string,
	name: string,
	description: string,
	loadout: Loadout,
}

local Mercenaries = {
	Budget = 16,
	Default = "Footman",
	Presets = {
		{
			id = "Footman",
			name = "Пехотинец",
			description = "Длинный меч, почти без брони. Универсал.",
			loadout = { primary = "Longsword", armor = { Head = 0, Torso = 0, Legs = 1 } },
		},
		{
			id = "Knight",
			name = "Рыцарь",
			description = "Одноручный меч и тяжёлый доспех. Медленный, держит удар.",
			loadout = { primary = "ArmingSword", armor = { Head = 1, Torso = 2, Legs = 0 } },
		},
		{
			id = "Brute",
			name = "Громила",
			description = "Боевой топор, лёгкая броня. Огромный урон.",
			loadout = { primary = "WarAxe", armor = { Head = 0, Torso = 0, Legs = 1 } },
		},
		{
			id = "Crusher",
			name = "Дробитель",
			description = "Булава против латников и средний доспех.",
			loadout = { primary = "Mace", armor = { Head = 0, Torso = 1, Legs = 1 } },
		},
		{
			id = "Swordsman",
			name = "Мечник",
			description = "Мессер. Быстрый и злой.",
			loadout = { primary = "Messer", armor = { Head = 0, Torso = 0, Legs = 1 } },
		},
	} :: { Preset },
}

function Mercenaries.cost(l: Loadout): number
	local w = Weapons[l.primary]
	return (if w then w.points else 0) + Armor.cost(l.armor)
end

function Mercenaries.find(id: string): Preset?
	for _, p in Mercenaries.Presets do
		if p.id == id then
			return p
		end
	end
	return nil
end

-- Проверка сборки от клиента. Тестовая зона разрешает выходить за бюджет (allowOverBudget).
function Mercenaries.validate(l: any, allowOverBudget: boolean): Loadout?
	if type(l) ~= "table" or type(l.primary) ~= "string" or type(l.armor) ~= "table" then
		return nil
	end
	if not Weapons[l.primary] then
		return nil
	end
	local tiers = {}
	for _, zone in Armor.Zones do
		local v = l.armor[zone]
		if type(v) ~= "number" or v ~= math.floor(v) or v < 0 or v > 3 then
			return nil
		end
		tiers[zone] = v
	end
	local loadout: Loadout = { primary = l.primary, armor = tiers :: any }
	if not allowOverBudget and Mercenaries.cost(loadout) > Mercenaries.Budget then
		return nil
	end
	return loadout
end

return Mercenaries
