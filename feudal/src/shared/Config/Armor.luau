--!strict
-- Броня как в Mordhau: на каждую зону (голова, торс, ноги) свой тир 0..3.
-- Урон по броне берётся из таблиц оружия, здесь только цена и замедление.

export type Zone = "Head" | "Torso" | "Legs"
export type Tiers = { Head: number, Torso: number, Legs: number }

local Armor = {
	Zones = { "Head", "Torso", "Legs" } :: { Zone },

	-- Цена в очках по тирам 0..3 (индексы 1..4).
	Cost = {
		Head = { 0, 3, 6, 9 },
		Torso = { 0, 3, 6, 9 },
		Legs = { 0, 1, 3, 6 },
	} :: { Head: { number }, Torso: { number }, Legs: { number } },

	-- Замедление от брони: доля скорости за каждый тир по зоне. Полный тяжёлый доспех около -20%.
	SpeedPenalty = {
		Head = 0.015,
		Torso = 0.035,
		Legs = 0.02,
	} :: { Head: number, Torso: number, Legs: number },

	TierNames = { "Без брони", "Лёгкая", "Средняя", "Тяжёлая" },
}

function Armor.speedFactor(t: Tiers): number
	local p = t.Head * Armor.SpeedPenalty.Head + t.Torso * Armor.SpeedPenalty.Torso + t.Legs * Armor.SpeedPenalty.Legs
	return 1 - p
end

function Armor.cost(t: Tiers): number
	return Armor.Cost.Head[t.Head + 1] + Armor.Cost.Torso[t.Torso + 1] + Armor.Cost.Legs[t.Legs + 1]
end

return Armor
