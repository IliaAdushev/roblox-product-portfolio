-- Все числа игры. Автор может крутить их здесь.

local Config = {}

-- Дыра
Config.StartSize = 0.1 -- диаметр на старте, studs (муравей 0.25)
Config.EatFit = 0.9 -- предмет влезает, если его размер <= размер дыры * EatFit
Config.EdgeTip = 0.3 -- крупный предмет падает, когда его центр не дальше края дыры на эту долю его размера
Config.GrowthK = 0.06 -- сколько массы даёт предмет: масса += размер² * GrowthK (масса = размер дыры²)
Config.SmallBonus = 5 -- маленькой дыре еда даёт больше: x(1 + SmallBonus) при 0, плавно до x1 к SmallBonusUntil
Config.SmallBonusUntil = 1.2
Config.MagnetSmall = 0.4 -- "мелочь" для притяжения: меньше этой доли от дыры
Config.MagnetBase = 1.3 -- мелочь подкатывается к дыре с расстояния радиус * Magnet (2026-11-13: было 1.0, автору мало помогало)
Config.EatRate = 60 -- больше предметов в секунду сервер не принимает

-- уровни: размеры на экране (сквозные через все миры), каждый следующий ×LevelStep
Config.LevelStep = 1.6
Config.Levels = {}
for i = 0, 90 do
	Config.Levels[i + 1] = 0.1 * Config.LevelStep ^ i
end

-- Скорость: диаметров дыры в секунду (маленькая быстрая, большая "тяжелее")
Config.SpeedSmall = 4.5
Config.SpeedBig = 2

-- Мир
Config.WorldHalf = 800 -- карта от -800 до 800 по X и Z
Config.GroundY = 0 -- верх земли

-- Сеть
Config.SendRate = 15 -- раз в секунду клиент шлёт позицию
Config.SnapshotRate = 10 -- раз в секунду сервер рассылает позиции всех дыр
Config.MoveTolerance = 1.6 -- допуск сервера на скорость (лаги)

-- Камера
Config.CameraPitch = 55 -- наклон, градусы вниз
Config.CameraDistance = 8 -- дистанция = размер дыры * это число

-- Апгрейды за Материю: step = прибавка за уровень, max = уровней, cost = цена 1-го, растёт ×1.35
Config.Upgrades = {
	growth = { step = 0.05, max = 30, cost = 120, order = 1 },
	speed = { step = 0.04, max = 15, cost = 100, order = 2 },
	magnet = { step = 0.08, max = 10, cost = 150, order = 3 },
	luck = { step = 0.1, max = 10, cost = 200, order = 4 },
}
Config.UpgradeCostGrowth = 1.35

-- Схлопывание (перерождение): Сингулярностей за конец мира и бонус роста за каждую
Config.SingularityGrowth = 0.1
Config.CollapseReward = { Region = 1, Continent = 3, Planet = 6, SolarSystem = 10, Galaxy = 15, Universe = 25 }

-- Звуки и музыка (бесплатные из Creator Store / библиотеки Roblox; автор может заменить)
Config.Sounds = {
	level = "rbxassetid://112485797063762", -- новый уровень
	notify = "rbxassetid://106879573498735", -- баннер
	reward = "rbxassetid://105193542038988", -- трофей / награда
}
-- Поедание в духе ASMR: мягкие полые "попы" (Pro Sound Effects, библиотека Roblox),
-- несколько вариантов, чтобы не надоедало. В серии попы идут мелодией по пентатонике.
Config.EatSounds = {
	small = { "rbxassetid://9119669065", "rbxassetid://9119669225", "rbxassetid://9119669074" }, -- Suction Pop, Thumb Out of Bottle, Hollow
	mid = { "rbxassetid://9113537815", "rbxassetid://9113537810", "rbxassetid://9113537940" }, -- Wet Suction Pop Blip Hollow
	big = { "rbxassetid://9120255470", "rbxassetid://9120255029" }, -- Deep Hollow, dropped on soft blanket
}
Config.EatVolume = 0.32
Config.EatMelody = { 0, 2, 4, 7, 9, 12, 9, 7, 4, 2 } -- полутоны: вверх и обратно, серия звучит как мелодия
Config.EatComboGap = 0.6 -- пауза, после которой мелодия начинается заново
-- первым спокойный трек, эпичный потом (автор 2026-11-13: на входе было слишком громко и пафосно)
Config.Music = { "rbxassetid://9038622919", "rbxassetid://1845423103" }
Config.MusicVolume = 0.05
Config.MusicFadeIn = 8 -- секунд: музыка на входе плавно нарастает от тишины

-- Редкости
Config.GoldenChance = 1 / 300 -- доля золотых предметов в наборе еды (× удача)
Config.GoldenCoins = 10 -- золотой даёт столько раз больше Материи
Config.TrophySlots = 3
Config.LegendaryEvery = { 240, 360 } -- легендарный золотой предмет раз в столько секунд (от и до)
Config.LegendaryCoins = 50

-- Магазин. Скины обода и следы за Материю. Robux: id = 0, пока игра не опубликована (автор вписывает).
Config.Skins = {
	{ id = "default", name = "Classic", color = Color3.fromRGB(80, 200, 255), price = 0 },
	{ id = "lime", name = "Lime", color = Color3.fromRGB(140, 240, 90), price = 2000 },
	{ id = "sun", name = "Sunny", color = Color3.fromRGB(255, 210, 60), price = 5000 },
	{ id = "candy", name = "Candy", color = Color3.fromRGB(255, 130, 200), price = 15000 },
	{ id = "violet", name = "Violet", color = Color3.fromRGB(170, 100, 255), price = 40000 },
	{ id = "lava", name = "Lava", color = Color3.fromRGB(255, 100, 40), price = 120000 },
	{ id = "ice", name = "Ice", color = Color3.fromRGB(190, 240, 255), price = 400000 },
	{ id = "gold", name = "Golden", color = Color3.fromRGB(255, 200, 40), price = 2000000 },
	{ id = "collector", name = "Collector", color = Color3.fromRGB(60, 255, 200), price = -1 }, -- за 100% коллекции
	{ id = "vip", name = "VIP Rainbow", color = Color3.fromRGB(255, 255, 255), price = -2 }, -- для VIP
}
Config.Trails = {
	{ id = "", name = "None", color = Color3.new(1, 1, 1), price = 0 },
	{ id = "sparks", name = "Sparks", color = Color3.fromRGB(255, 220, 90), price = 8000 },
	{ id = "bubbles", name = "Bubbles", color = Color3.fromRGB(120, 210, 255), price = 30000 },
	{ id = "hearts", name = "Hearts", color = Color3.fromRGB(255, 110, 160), price = 100000 },
	{ id = "stars", name = "Stars", color = Color3.fromRGB(200, 150, 255), price = 500000 },
}
-- Геймпассы (покупаются один раз). 0 = ещё не создан, кнопка показывает "скоро".
Config.GamePasses = { x2Matter = 2080004484, VIP = 2081768252, Starter = 2079326481, Magnet = 2081924254 }
-- Продукты (можно покупать много раз). Должны быть Developer Products, не геймпассами.
Config.Products = {
	boost15 = 3730621898,
	boost60 = 3730621978,
	instantGrow = 3730622403,
	matterS = 3730622121,
	matterM = 3730622215,
	matterL = 3730622249,
}
Config.StarterPack = { matter = 5000, trail = "sparks", boost = 900 } -- выдаётся один раз
Config.MagnetPass = 1.5 -- множитель притяжения мелочи у владельца пропуска Magnet
Config.InstantGrow = 1.3 -- "мгновенный рост": размер × столько (не больше максимума мира)
Config.MatterPacks = { matterS = 2000, matterM = 10000, matterL = 40000 }
Config.Codes = {
	HUNGRY = { matter = 500 },
	BIGHOLE = { matter = 2000 },
	RELEASE = { boost = 900 },
}
-- подарки за время в игре подряд (автор 2026-11-13): минуты с захода, Материя, буст роста (секунды).
-- Перезаход начинает отсчёт заново
Config.PlayGifts = {
	{ min = 5, matter = 500 },
	{ min = 10, matter = 1000 },
	{ min = 15, matter = 1500 },
	{ min = 20, matter = 2500, boost = 300 },
	{ min = 30, matter = 4000 },
	{ min = 40, matter = 6000 },
	{ min = 50, matter = 9000 },
	{ min = 60, matter = 15000, boost = 900 },
}
Config.DailyBase = 300 -- подарок дня × день серии (до 7), на 7-й день ещё буст роста

-- Места (places) миров после публикации: автор вписывает PlaceId каждого мира.
-- 0 = не опубликовано: переход делается перезагрузкой карты на этом же сервере (как в Studio).
Config.PlaceIds = { City = 0, Region = 0, Continent = 0, Planet = 0, SolarSystem = 0, Galaxy = 0, Universe = 0 }
Config.WorldDoneAt = 0.98 -- мир считается съеденным на такой доле от максимума

-- Пати
Config.PartyMax = 4
Config.PartyGrowth = 2 -- множитель роста в пати

-- PvP (включается кнопкой, есть друг друга могут только те, у кого включено)
Config.PvpRatio = 1.2 -- съесть можно дыру, которая меньше хотя бы в столько раз
Config.PvpGain = 0.5 -- съевший получает такую долю массы жертвы
Config.PvpLoss = 0.3 -- жертва теряет такую долю размера
Config.PvpOffDelay = 10 -- выключение PvP через столько секунд
Config.PvpRespawn = 3 -- секунд до возрождения
Config.PvpProtect = 5 -- секунд защиты после возрождения

-- Миры (внутренний размер примерно 1..2500, на экран идёт size * scale)
Config.Worlds = {
	{ id = "City", name = "City", scale = 1, startSize = 0.1, maxSize = 250 },
	{ id = "Region", name = "Region", scale = 100, startSize = 2.5, maxSize = 250 },
	{ id = "Continent", name = "Continent", scale = 10000, startSize = 2.5, maxSize = 250 },
	{ id = "Planet", name = "Planet", scale = 1e6, startSize = 2.5, maxSize = 250 },
	{ id = "SolarSystem", name = "Solar System", scale = 1e8, startSize = 2.5, maxSize = 250, space = true },
	{ id = "Galaxy", name = "Galaxy", scale = 1e10, startSize = 2.5, maxSize = 250, space = true },
	{ id = "Universe", name = "Universe", scale = 1e12, startSize = 2.5, maxSize = 500, space = true },
}

return Config
