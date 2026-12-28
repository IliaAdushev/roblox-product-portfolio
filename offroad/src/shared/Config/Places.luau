--!strict
-- Id плейс опыта. Заполняются после публикации (этап 0.2). Пока 0: телепорт выключен,
-- кружки в лобби работают в тестовом режиме, экспедиция пускает любого игрока.

export type MapInfo = {
	id: string,
	name: string,
	placeId: number,
	unlockedByDefault: boolean,
}

local Places = {
	lobby = 0,
	maps = {
		mountain = { id = "mountain", name = "Гора", placeId = 0, unlockedByDefault = true } :: MapInfo,
	},
	mapOrder = { "mountain" },
	defaultMap = "mountain",
	-- Кружки в лобби (как лифт в DOORS): ждём друзей 20 с, полный круг или "Поехали" = 5 с
	queueCountdown = 20,
	queueCountdownFull = 5,
	-- MemoryStore: данные группы для сервера экспедиции живут 15 минут
	partyTtl = 900,
}

return Places
