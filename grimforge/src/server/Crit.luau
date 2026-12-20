--!strict
-- Общий крит игрока (задача М1b, дизайн-док: «Шанс крита (общий) 1%»). Одна функция для всего оружия:
-- с шансом Config.Player.CritChance урон умножается на Config.Player.CritMultiplier.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Crit = {}

-- Лг1: chance: свой шанс оружия (легендарные ножи 20%), берётся больший из него и общего
function Crit.Roll(amount: number, chance: number?): number
	if math.random() < math.max(Config.Player.CritChance, chance or 0) then
		return amount * Config.Player.CritMultiplier
	end
	return amount
end

return Crit
