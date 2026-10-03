-- Способности мутантов-спутников. Общий справочник для сервера и клиента.
--
-- Игрок берёт одного мутанта с собой (окно "База", вкладка "Мутанты", кнопка "С собой").
-- Мутант уходит с базы (не приносит доход) и ходит за игроком.
-- Правило автора: у всех, кроме легендарных, только пассивная способность.
-- У легендарных есть ещё активная (кнопка Q или кнопка на экране телефона).
--
-- Passive (всё, что не указано, не действует):
--   Income          +доля к доходу базы (0.05 = +5%)
--   Speed           +доля к скорости бега
--   Cooldown        перезарядка оружия быстрее на эту долю
--   StunBonus       оглушение дольше на столько секунд
--   StunMult        оглушение дольше на эту долю
--   IrritationExtra моб терпит на столько попаданий больше, прежде чем разозлиться
--   ChaseSlow       мобы, которые гонятся за тобой, медленнее на эту долю
--   ChaseBoost      { Mult, Time }: когда начинается погоня, ускорение на Time секунд
--   DoubleDna       шанс, что доставленная мензурка даст сразу 2 ДНК
--   Guard           раз в столько секунд спасает, если моб догнал тебя с мензуркой
-- Active:
--   Id              "Lure" (приманка) или "Swamp" (болото)
--   Cooldown        перезарядка в секундах
--   Range           как далеко можно бросить
--   Radius, Time    размер зоны и сколько она держится
--   Slow            (болото) во сколько раз медленнее мобы в луже

local MutantAbilities = {}

MutantAbilities.Types = {
	-- Огород
	Tomato = { Text = "+5% к доходу базы", Passive = { Income = 0.05 } },
	Carrot = { Text = "+4% к скорости бега", Passive = { Speed = 0.04 } },
	Pumpkin = { Text = "Перезарядка оружия на 5% быстрее", Passive = { Cooldown = 0.05 } },
	TomatoCarrot = { Text = "Начало погони: +25% к скорости на 1.5 с", Passive = { ChaseBoost = { Mult = 1.25, Time = 1.5 } } },
	PumpkinTomato = { Text = "10% шанс, что мензурка даст сразу 2 ДНК", Passive = { DoubleDna = 0.1 } },
	CarrotPumpkin = { Text = "+8% к скорости бега", Passive = { Speed = 0.08 } },
	MiniScarecrow = { Text = "Начало погони: +35% к скорости на 2 с", Passive = { ChaseBoost = { Mult = 1.35, Time = 2 } } },
	ScarecrowGuard = { Text = "Раз в минуту отпугивает моба, который тебя догнал", Passive = { Guard = 60 } },
	GoldenHarvest = {
		Text = "+15% к доходу. Активная: золотая приманка",
		Passive = { Income = 0.15 },
		Active = {
			Id = "Lure",
			Name = "Золотая приманка",
			Text = "Бросает золотую тыкву: мобы рядом 4 с бегут к ней, а не за тобой",
			Cooldown = 40,
			Range = 70,
			Radius = 45,
			Time = 4,
		},
	},
	-- Лес
	Mushroom = { Text = "Оглушение на 0.3 с дольше", Passive = { StunBonus = 0.3 } },
	Stump = { Text = "Мобы терпят на 1 попадание больше", Passive = { IrritationExtra = 1 } },
	MushroomStump = { Text = "Мобы в погоне за тобой на 8% медленнее", Passive = { ChaseSlow = 0.08 } },
	MiniLeshy = { Text = "Оглушение на 25% дольше", Passive = { StunMult = 0.25 } },
	ForestSpirit = { Text = "+12% к скорости и перезарядка на 10% быстрее", Passive = { Speed = 0.12, Cooldown = 0.1 } },
	Ancient = {
		Text = "+10% к скорости. Активная: болото",
		Passive = { Speed = 0.1 },
		Active = {
			Id = "Swamp",
			Name = "Болото",
			Text = "Стреляет болотом: 6 с лужа замедляет мобов в 2 раза",
			Cooldown = 30,
			Range = 70,
			Radius = 12,
			Time = 6,
			Slow = 0.5,
		},
	},
}

local EMPTY = {}

function MutantAbilities.Get(typeId)
	return MutantAbilities.Types[typeId]
end

-- Пассивные бонусы спутника игрока (пустая таблица, если спутника нет).
-- Спутника выставляет сервер в атрибут игрока CompanionType.
function MutantAbilities.Passive(player)
	local info = player and MutantAbilities.Types[player:GetAttribute("CompanionType") or ""]
	return info and info.Passive or EMPTY
end

function MutantAbilities.Active(player)
	local info = player and MutantAbilities.Types[player:GetAttribute("CompanionType") or ""]
	return info and info.Active
end

return MutantAbilities
