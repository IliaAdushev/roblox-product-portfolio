-- Все настраиваемые числа Tile Runner в одном месте. Крути здесь, код трогать не нужно.
-- 1 stud ≈ 0,28 м, значит 1 м ≈ 3,5 stud. Стартовые числа из дизайн-документа, подгоняются на плейтестах.

local Config = {}

-- Дорожка (плитки и дыры). Длины в stud.
Config.Track = {
	Y = 200, -- высота дорожки над миром (под ней бездна)
	FirstLaneX = 400, -- где начинается дорожка первого игрока (лобби в нуле)
	LaneSpacing = 400, -- у каждого игрока своя дорожка, сдвинутая вбок

	TileLenMin = 10,
	TileLenMax = 24,
	TileWidthMin = 15, -- ширина в 2,5 раза больше, чем в документе (6..12), по просьбе автора
	TileWidthMax = 30,
	Thickness = 4,

	-- дыра после плитки: 3.5 + (L - 10) / 14 * 3, плюс случайно ±GapJitter, но не больше GapMax
	GapMin = 3.5,
	GapMax = 6.5, -- главное правило: короче прыжка с базовой скоростью (~8 stud)
	GapJitter = 0.5,

	RoadHalfWidth = 22, -- центр плитки гуляет в этих пределах от оси дороги
	MaxShift = 8, -- насколько соседние плитки могут сдвигаться вбок друг от друга

	StartTileLen = 40,
	StartTileWidth = 35,

	-- на скорости плитки растягиваются, чтобы ритм прыжков не ломался (дыры не растут никогда)
	ScaleWithSpeed = true,
	ScaleMax = 2.5,

	AheadDistance = 280, -- сколько дорожки держать построенной впереди игрока
	BehindFog = 30, -- плитки, ушедшие за туман дальше этого, удаляются
	EdgeStrips = true, -- светящиеся полоски на краях плиток (дыры читаются издалека)
}

-- Движение
Config.Move = {
	BaseSpeed = 16, -- WalkSpeed на старте
	JumpPower = 50,
	SpeedPerJump = 0.4, -- прибавка WalkSpeed за каждый успешный прыжок, потолка нет
	FallDeathDepth = 14, -- ниже верха плиток на столько stud = упал в бездну
}

-- Туман: догоняет игрока, ускоряется со временем, не останавливается никогда
Config.Fog = {
	StartGap = 45, -- на сколько stud туман позади при старте
	Speed0 = 11, -- скорость тумана в начале (у игрока 16)
	Accel = 0.12, -- прибавка скорости тумана каждую секунду
	WarnDistance = 40, -- ближе этого экран краснеет
}

-- Стиль и комбо (как в Tony Hawk: «очки × множитель», цепочка через «+»)
Config.Style = {
	MultPerAction = 0.1, -- каждое действие в цепочке поднимает множитель
	ChainShown = 6, -- сколько последних действий показывать в строке
	-- ранг как в Devil May Cry: от серой D до золотой SSS
	Ranks = {
		{ name = "D", min = 1, color = Color3.fromRGB(170, 170, 170), title = "Dull" },
		{ name = "C", min = 1.5, color = Color3.fromRGB(120, 200, 255), title = "Cool" },
		{ name = "B", min = 2, color = Color3.fromRGB(110, 230, 140), title = "Bravo" },
		{ name = "A", min = 3, color = Color3.fromRGB(255, 220, 90), title = "Awesome" },
		{ name = "S", min = 4, color = Color3.fromRGB(255, 160, 60), title = "Stylish" },
		{ name = "SS", min = 5.5, color = Color3.fromRGB(255, 90, 90), title = "Sensational" },
		{ name = "SSS", min = 7, color = Color3.fromRGB(255, 200, 40), title = "Smokin' Style" },
	},
}

-- Локации: сменяются через стеклянный портал, одна и та же дважды подряд не выпадает.
-- Портал считается по времени в локации, а не по метрам.
Config.Locations = {
	Order = { "School", "Hell", "Parking" }, -- старт в случайной из них
	PortalSeconds = 40, -- сколько секунд бежишь в одной локации до портала
	PortalTileLen = 34, -- длинная ровная плитка за порталом: тут идёт замедление, прыгать не надо
	SlowMoSeconds = 0.7, -- сколько длится замедление после стекла
	SlowMoFactor = 0.35, -- во сколько раз всё медленнее (1 = без замедления)

	-- у каждой локации свои плитки. Чего нет, берётся из Config.Track.
	School = {
		Title = "SCHOOL",
		TileWidthMin = 15,
		TileWidthMax = 30,
		MaxShift = 8,
		FallDeathDepth = 14, -- бездна
	},
	Hell = {
		Title = "HELL",
		TileWidthMin = 12, -- каменные столбы уже, зато гуляют по ширине дороги сильнее
		TileWidthMax = 20,
		MaxShift = 10, -- не дальше, чем успеешь сдвинуться за прыжок (соседние столбы всегда перекрываются)
		FallDeathDepth = 14, -- лава
	},
	Parking = {
		Title = "PARKING",
		TileWidthMin = 13, -- крыши машин и автобусов
		TileWidthMax = 20,
		MaxShift = 8,
		FallDeathDepth = 8, -- асфальт ближе бездны: коснулся = смерть
	},
}

-- Бег по стене: иногда вместо дыры пропасть, которую не перепрыгнуть. Сбоку стена, бежишь по ней.
-- Прилипаешь сам, если в прыжке оказался рядом со стеной. Пробел на стене = прыжок от неё.
Config.WallRun = {
	Chance = 0.12, -- вероятность, что после плитки будет пропасть со стеной
	FirstTile = 5, -- не раньше этой плитки
	MinTilesBetween = 6, -- и не чаще, чем раз в столько плиток
	ChasmLen = 28, -- длина пропасти (на скорости растягивается как плитки)
	Reach = 7, -- с какого расстояния до стены прилипаешь
	DropSpeed = 1.5, -- как быстро сползаешь вниз на стене (stud/с)
	ExitUp = 16, -- подскок в конце стены, чтобы приземлиться на плитку
	JumpOffUp = 38, -- прыжок от стены: вверх
	JumpOffSide = 16, -- и вбок от стены
	SpeedBoost = 1.5, -- ускорение после стены (как ~4 прыжка)
	CameraRoll = 12, -- наклон камеры на стене, градусы
}

-- Экономика: деньги = очки за дистанцию × множитель стиля
Config.Economy = {
	StudsPerMeter = 3.5,
	PointsPerMeter = 1,
}

Config.CountdownSeconds = 3
Config.LobbySpawn = Vector3.new(0, 3, 30)
Config.DataStoreName = "TileRunner_v1"
Config.AutosaveSeconds = 60

return Config
