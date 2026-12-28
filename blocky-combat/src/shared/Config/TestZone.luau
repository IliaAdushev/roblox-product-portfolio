--!strict
-- Манекены тест зоны.

return {
	BlockerSwitchInterval = 5, -- блокер меняет направление блока
	AttackerInterval = 2, -- пауза между ударами атакующего
	AttackerWeapon = "Longsword",
	AttackerAltWeapon = "GreatAxe", -- можно переключить кнопкой у манекена, чтобы проверить гиперброню
	AttackerRange = 11, -- бьёт, только если игрок ближе
	FacingRange = 25, -- поворачивается к ближайшему игроку
	DirectionCycle = { "Right", "Top", "Left", "Center" },
	DummyRespawnTime = 3, -- через сколько секунд убитый манекен появляется снова
	-- Спарринг-манекен: сам дерётся. Шансы ответа на твой замах (остальное: пропустит удар).
	Duel = {
		BlockChance = 0.6, -- поставит блок с нужной стороны (вовремя = парирование)
		ChamberChance = 0.15, -- ответит тем же ударом (перехват)
		ReactionMin = 0.18, -- реакция на твой замах, секунды
		ReactionMax = 0.32,
		FeintChance = 0.2, -- его удар окажется финтом
		AttackGapMin = 1.2, -- пауза между его ударами
		AttackGapMax = 2.4,
		ReactRange = 9, -- реагирует, если ты ближе
		KickAfterBlock = 0.9, -- ты стоишь в блоке дольше стольких секунд и рядом: пинает
		Weapon = "Longsword",
	},
	-- Сложность спарринг-манекена (кнопка G рядом с ним). Числа поверх Duel, второй уровень = Duel как есть.
	DuelLevels = {
		{
			Name = "лёгкий",
			BlockChance = 0.3,
			ChamberChance = 0.05,
			ReactionMin = 0.3,
			ReactionMax = 0.5,
			FeintChance = 0.05,
			AttackGapMin = 2,
			AttackGapMax = 3.5,
			KickAfterBlock = 2,
		},
		{ Name = "средний" },
		{
			Name = "тяжёлый",
			BlockChance = 0.8,
			ChamberChance = 0.2,
			ReactionMin = 0.14,
			ReactionMax = 0.24,
			FeintChance = 0.3,
			AttackGapMin = 0.9,
			AttackGapMax = 1.8,
			KickAfterBlock = 0.7,
		},
	} :: { { [string]: any } },
	DuelStartLevel = 2,
}
