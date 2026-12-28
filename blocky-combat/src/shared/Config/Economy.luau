--!strict
-- Валюта, награды, цены, сундуки (ТЗ раздел 9).
-- Награда за раунд = (убийства * KillReward + бонус за результат) * множитель.
-- Пример: 3 убийства + победа = (15 + 30) * 2 = 90.

return {
	CurrencyName = "$",
	KillReward = 5,
	WinBonus = 30,
	LossBonus = 15,
	WinMultiplier = 2,
	LossMultiplier = 1,

	-- Цены за валюту по редкости. Легендарное за валюту не продаётся (только сундук).
	Prices = { Common = 300, Rare = 800, Epic = 2000 } :: { [string]: number },
	-- Сколько "стоит" легендарка для возврата за дубликат.
	LegendaryValue = 5000,
	DuplicateRefund = 0.5, -- дубликат из сундука: возврат 50% цены

	-- Оружие, которое есть у всех с самого начала (оружие классов).
	StarterOwned = { "Katana", "Longsword", "GreatAxe", "MageStaff" },

	ChestPrice = 250,
	-- Шансы редкостей в сундуке, %. Если в категории нет предметов какой-то редкости, её шанс делится между остальными.
	ChestOdds = { Common = 60, Rare = 28, Epic = 10, Legendary = 2 } :: { [string]: number },
	ChestCategories = { "Swords", "Axes", "Spears", "Blunt", "Magic", "Ranged" },

	-- Покупки за Robux: id Developer Product -> что выдать.
	-- Создать продукты: Creator Hub › игра › Monetization › Developer Products, вписать сюда их id.
	-- Пока id = 0, кнопки Robux в Арсенале не показываются.
	RobuxProducts = {
		-- [123456789] = { kind = "Item", id = "Halberd" },
		-- [123456790] = { kind = "Chest", category = "Swords" },
		-- [123456791] = { kind = "Currency", amount = 1000 },
	} :: { [number]: { kind: string, id: string?, category: string?, amount: number? } },
}
