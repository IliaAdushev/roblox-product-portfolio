--!strict
-- Классы. Класс влияет только на оружие. Custom берёт набор игрока из Арсенала (3 слота).

export type ClassDef = {
	id: string,
	name: string,
	weapon: string, -- основное оружие (слот 1)
	enabled: boolean, -- false = кнопка "скоро"
	description: string,
}

local order = { "Viking", "Samurai", "Knight", "Mage", "Custom" }

local Classes: { [string]: ClassDef } = {
	Viking = {
		id = "Viking",
		name = "Викинг",
		weapon = "GreatAxe",
		enabled = true,
		description = "Двуручный топор. Медленно, больно, гиперброня.",
	},
	Samurai = {
		id = "Samurai",
		name = "Самурай",
		weapon = "Katana",
		enabled = true,
		description = "Катана. Быстрая, лёгкая, дешёвая по стамине.",
	},
	Knight = {
		id = "Knight",
		name = "Рыцарь",
		weapon = "Longsword",
		enabled = true,
		description = "Двуручный меч. Универсал и лучший блокер.",
	},
	Mage = {
		id = "Mage",
		name = "Маг",
		weapon = "MageStaff",
		enabled = true,
		description = "Посох мага. Синяя стрела на ПКМ (магия, оружием не блокируется).",
	},
	Custom = {
		id = "Custom",
		name = "Custom",
		weapon = "Longsword", -- если набор ещё не собран
		enabled = true,
		description = "Свой набор из купленного: основное, дальнее и сап. Собирается в Арсенале.",
	},
}

return {
	Order = order,
	List = Classes,
	Default = "Knight",
}
