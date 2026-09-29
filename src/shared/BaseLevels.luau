-- Уровни базы игрока (прокачка базы). Общий справочник для сервера и клиента.
--   Slots  сколько мутантов можно поставить на базу
--   Price  сколько стоит перейти на этот уровень (у первого 0: он у всех с начала)
--   Name   как называется база на этом уровне
-- Что появляется на базе с каждым уровнем, строит BaseUpgrade (украшения копятся).

local BaseLevels = {}

BaseLevels.Levels = {
	{ Name = "Заброшенный загон", Slots = 3, Price = 0, Perk = "Кривой забор и грязь" },
	{ Name = "Починенный загон", Slots = 4, Price = 2500, Perk = "Корыто, тюки сена, цветы" },
	{ Name = "Уютная ферма", Slots = 5, Price = 8000, Perk = "Сарай и фонари" },
	{ Name = "Ферма-лаборатория", Slots = 6, Price = 20000, Perk = "Каменные дорожки и колба с ДНК" },
	{ Name = "ДНК-ранчо", Slots = 8, Price = 50000, Perk = "Золотая арка и светящаяся спираль ДНК" },
}

BaseLevels.Max = #BaseLevels.Levels

function BaseLevels.Get(level)
	return BaseLevels.Levels[math.clamp(level or 1, 1, BaseLevels.Max)]
end

function BaseLevels.Slots(level)
	return BaseLevels.Get(level).Slots
end

return BaseLevels
