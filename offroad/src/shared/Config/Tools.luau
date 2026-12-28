--!strict
-- Инструменты (research.md 2.5). Расстояния в метрах.
-- free: сколько штук каждый получает бесплатно в каждой миссии (пополняется в хижинах).
-- price: цена одной штуки в лобби (монеты). Купленные лежат в профиле и тратятся,
-- когда бесплатные кончились.

return {
	order = { "planks", "anchor", "jack", "repair" },
	list = {
		-- доска "клик начало, клик конец", одна за раз (под одну колею): длина minLength..maxLength м,
		-- оба конца на опоре, уклон до maxSlope градусов; range от машины. Бесплатно 2 на заезд.
		planks = { name = "Доски", free = 2, price = 20, range = 15, minLength = 2, maxLength = 12, maxSlope = 35 },
		anchor = { name = "Якорь", free = 1, price = 15 }, -- дальность = дальность лебёдки
		-- домкрат: поднять машину на месте на lift м за liftSeconds с и держать hold с (подложить доски)
		jack = { name = "Домкрат", free = 1, price = 25, lift = 0.7, liftSeconds = 1.2, hold = 8 },
		repair = { name = "Ремонт", free = 1, price = 20, range = 20, heal = 100 },
	},
	winch = {
		baseRange = 15, -- м (у настоящих лебёдок трос 25-30 м)
		verticalReach = 20,
		speed = 1.2, -- м/с скорость намотки
	},
	damage = {
		minImpact = 5, -- м/с: медленнее удар не ранит
		base = 4.5,
		perMps = 1, -- +урон за каждый м/с сверх минимума
		max = 28.5,
		weakFrom = 70, -- после 70% урона машина слабеет
		fullDamageSpeed = 0.5,
		fullDamageTorque = 0.8,
	},
}
