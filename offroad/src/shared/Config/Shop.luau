--!strict
-- Кейсы и донат (launch-plan.md 3, 3b). Id товаров Roblox заполняются после публикации
-- (автор создаёт Developer Products и Game Passes в Creator Hub); пока 0 = кнопка Robux скрыта.
-- Правило: монеты за Robux не продаём (иначе кейсы за монеты станут платными случайными предметами).

return {
	case = {
		coins = 500,
		robux = 49,
		productId = 0, -- Developer Product "Кейс"
		duplicateCoins = 150, -- выпала машина, которая уже есть
		-- шансы видны до открытия (правило Roblox)
		odds = {
			{ car = "ranger", chance = 0.80 },
			{ car = "expedition", chance = 0.17 },
			{ car = "ironhorse", chance = 0.03 },
		},
	},
	starterPack = {
		robux = 149,
		gamePassId = 0,
		car = "ranger",
		tools = { planks = 5, anchor = 5, repair = 3 },
	},
	vip = {
		robux = 299,
		gamePassId = 0,
		coinBonus = 0.15, -- +15% монет за заезд
		-- для стран с запретом платных случайных предметов вместо бонуса монет: +1 бесплатно каждого вида на заезд
		restrictedFreeTools = 1,
	},
	toolBundle = {
		robux = 19,
		productId = 0, -- Developer Product, можно много раз
		tools = { planks = 5, anchor = 3, repair = 2 },
	},
}
