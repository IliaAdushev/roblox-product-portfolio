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

-- Опасности: не убивают. Задел = стан: откидывает назад, скорость и комбо сбрасываются.
-- Убить может только туман, если догонит во время стана. Перед каждой опасностью предупреждение.
--   Школа: шкафчик падает поперёк дороги (мигает красным, «!»), потом лежит: перепрыгни
--   Ад: столб огня из дыры между столбами (красная рамка с «!»): обойди сбоку
--   Парковка: низкий поезд проезжает поперёк (светофор красный): перепрыгни
Config.Hazards = {
	Chance = 0.1, -- вероятность опасности на плитке
	FirstTile = 6, -- не раньше этой плитки
	MinTilesBetween = 5, -- и не чаще
	MinTileLen = 22, -- плитка с опасностью не короче (есть где среагировать)
	Warn = 1.1, -- сколько секунд предупреждение до срабатывания
	Lead = 0.35, -- игрок добегает до опасности примерно через столько секунд после срабатывания
	StunSeconds = 0.9, -- сколько стоишь оглушённый
	KnockUp = 24, -- подброс при стане (вверх), назад откидывает на безопасное место
	Kinds = { School = "Locker", Hell = "Fire", Parking = "Train" },
	LockerHeight = 3, -- лежащий шкафчик (перепрыгивается)
	FireRadius = 3.5,
	FireSeconds = 1.6,
	TrainHeight = 3.4, -- низкий поезд-платформа (перепрыгивается)
	TrainSpeed = 70,
	TrainLength = 64,
}

-- Магазин в лобби: всё за деньги из забегов. Три типа:
--   ability    способность навсегда, работает кнопкой
--   passive    работает сама всегда, есть уровни (prices = цена каждого уровня)
--   consumable тратится: ускорение (одно за забег) и возрождение
Config.Shop = {
	Items = {
		{
			id = "DoubleJump",
			kind = "ability",
			title = "Double Jump",
			desc = "Jump again in the air (Space)",
			price = 600,
		},
		{
			id = "Dash",
			kind = "ability",
			title = "Dash",
			desc = "Burst forward (Q or Shift)",
			price = 900,
		},
		{
			id = "StartSpeed",
			kind = "passive",
			title = "Fast Start",
			desc = "+2 speed at the start of a run",
			prices = { 300, 800, 1800 },
			per = 2,
		},
		{
			id = "MoneyBoost",
			kind = "passive",
			title = "Money Boost",
			desc = "+10% money for every run",
			prices = { 400, 1000, 2200 },
			per = 0.1,
		},
		{
			id = "Boost",
			kind = "consumable",
			title = "Speed Boost",
			desc = "+6 speed right now (F), one per run",
			price = 150,
		},
		{
			id = "Revive",
			kind = "consumable",
			title = "Revive",
			desc = "Get back up after dying, the fog waits",
			price = 500,
		},
	},
	DoubleJumpPower = 46, -- скорость вверх второго прыжка
	DashSpeed = 45, -- прибавка к скорости во время рывка
	DashTime = 0.22,
	DashCooldown = 2.5,
	BoostSpeed = 6,
	ReviveSeconds = 7, -- сколько секунд думать над возрождением после смерти
	ReviveFogSeconds = 4, -- туман после возрождения «стоит» примерно столько секунд
	MaxRevivesPerRun = 2,
	-- возрождение за Robux: ID developer product (создать после публикации, ~15 Robux). 0 = кнопки нет
	ReviveProductId = 0,
	ReviveRobux = 15,
}

-- Экономика: деньги = очки за дистанцию × множитель стиля
Config.Economy = {
	StudsPerMeter = 3.5,
	PointsPerMeter = 1,
}

-- Таблицы лидеров: по времени забега (рекорд), глобальная и среди друзей
Config.Leaderboard = {
	StoreName = "TR_BestTime_v1", -- OrderedDataStore
	ReadTop = 500, -- сколько лучших читаем (друзья ищутся среди них)
	Shown = 50, -- сколько строк показывать
	RefreshSeconds = 120,
}

-- Звуки (бесплатные из Creator Store, проверены в Studio: грузятся). id, громкость
Config.Sounds = {
	Wind = { id = 93035214379043, volume = 0.6 }, -- ветер на скорости (петля)
	Shatter = { id = 132535085898211, volume = 0.8 }, -- стекло портала
	Whoosh = { id = 137081214744553, volume = 0.6 }, -- рывок, стена, портал
	Hit = { id = 126976659766267, volume = 0.8 }, -- стан
	Metal = { id = 103651465532438, volume = 0.7 }, -- шкафчик упал
	Fire = { id = 118906143474575, volume = 0.8 }, -- столб огня
	Horn = { id = 119816544231765, volume = 0.6 }, -- гудок поезда перед переездом
	RankUp = { id = 112485797063762, volume = 0.5 }, -- новый ранг стиля
	Coin = { id = 105416725635496, volume = 0.6 }, -- деньги на экране итогов
	Click = { id = 15675059323, volume = 0.5 }, -- кнопки
}

Config.CountdownSeconds = 3
Config.LobbySpawn = Vector3.new(0, 3, 30)
Config.DataStoreName = "TileRunner_v1"
Config.AutosaveSeconds = 60

return Config
