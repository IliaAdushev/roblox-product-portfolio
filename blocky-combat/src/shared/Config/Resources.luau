--!strict
-- HP, стамина и мана. Delay: сколько секунд подождать перед восстановлением.

local Resources = {
	Health = { Max = 100, Regen = 5, Delay = 6 }, -- ждём 6 с без нанесённого и полученного урона
	Stamina = { Max = 100, Regen = 15, Delay = 1 }, -- ждём 1 с после последней траты
	Mana = { Max = 100, Regen = 8, Delay = 6, Enabled = true },
}

return Resources
