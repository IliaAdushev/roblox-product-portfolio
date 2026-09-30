-- Мутанты и как они получаются в ДНК-машине. Общий справочник для сервера и клиента.
--
-- У каждой ДНК свой набор мутантов (Pools) с весами: чем больше вес, тем чаще выпадает.
-- В машину кладут 1-3 мензурки. Наборы всех мензурок складываются:
--   разные ДНК дают больше вариантов, одинаковые или похожие повышают шансы общих мутантов.
-- Каждая лишняя мензурка сверх первой ещё и немного повышает шанс всех редкостей выше обычной.
-- Какой мутант выпал, решает сервер по тем же шансам, которые окно показывает игроку.

local Rarity = require(script.Parent:WaitForChild("Rarity"))

local MutantTypes = {}

-- Name, Collection (Garden/Forest), Rarity, IncomePerSecond, SellPrice, Color (для иконок и точек)
MutantTypes.Types = {
	-- Огород
	Tomato = { Name = "Помидорчик", Collection = "Garden", Rarity = "Common", IncomePerSecond = 1, SellPrice = 120,
		Color = Color3.fromRGB(235, 70, 60) },
	Carrot = { Name = "Морковка", Collection = "Garden", Rarity = "Common", IncomePerSecond = 1, SellPrice = 120,
		Color = Color3.fromRGB(255, 140, 40) },
	Pumpkin = { Name = "Тыковка", Collection = "Garden", Rarity = "Common", IncomePerSecond = 2, SellPrice = 200,
		Color = Color3.fromRGB(255, 175, 50) },
	TomatoCarrot = { Name = "Помидоро-морковь", Collection = "Garden", Rarity = "Rare", IncomePerSecond = 4, SellPrice = 480,
		Color = Color3.fromRGB(245, 100, 50) },
	PumpkinTomato = { Name = "Тыквомидор", Collection = "Garden", Rarity = "Rare", IncomePerSecond = 4, SellPrice = 480,
		Color = Color3.fromRGB(240, 120, 70) },
	CarrotPumpkin = { Name = "Морко-тыква", Collection = "Garden", Rarity = "Epic", IncomePerSecond = 8, SellPrice = 1000,
		Color = Color3.fromRGB(255, 160, 30) },
	MiniScarecrow = { Name = "Мини-пугало", Collection = "Garden", Rarity = "Epic", IncomePerSecond = 9, SellPrice = 1100,
		Color = Color3.fromRGB(215, 185, 110) },
	ScarecrowGuard = { Name = "Пугало-страж", Collection = "Garden", Rarity = "Mythic", IncomePerSecond = 16, SellPrice = 2200,
		Color = Color3.fromRGB(180, 150, 90) },
	GoldenHarvest = { Name = "Золотой урожай", Collection = "Garden", Rarity = "Legendary", IncomePerSecond = 30, SellPrice = 4500,
		Color = Color3.fromRGB(255, 205, 50) },
	-- Лес
	Mushroom = { Name = "Грибочек", Collection = "Forest", Rarity = "Common", IncomePerSecond = 2, SellPrice = 250,
		Color = Color3.fromRGB(200, 90, 220) },
	Stump = { Name = "Пенёчек", Collection = "Forest", Rarity = "Common", IncomePerSecond = 2, SellPrice = 250,
		Color = Color3.fromRGB(160, 110, 70) },
	MushroomStump = { Name = "Грибопень", Collection = "Forest", Rarity = "Rare", IncomePerSecond = 5, SellPrice = 650,
		Color = Color3.fromRGB(170, 100, 150) },
	MiniLeshy = { Name = "Мини-леший", Collection = "Forest", Rarity = "Epic", IncomePerSecond = 10, SellPrice = 1300,
		Color = Color3.fromRGB(90, 180, 90) },
	ForestSpirit = { Name = "Лесной дух", Collection = "Forest", Rarity = "Mythic", IncomePerSecond = 18, SellPrice = 2600,
		Color = Color3.fromRGB(120, 255, 190) },
	Ancient = { Name = "Древень", Collection = "Forest", Rarity = "Legendary", IncomePerSecond = 35, SellPrice = 5500,
		Color = Color3.fromRGB(110, 150, 70) },
}

MutantTypes.Order = {
	"Tomato", "Carrot", "Pumpkin", "TomatoCarrot", "PumpkinTomato", "CarrotPumpkin", "MiniScarecrow", "ScarecrowGuard", "GoldenHarvest",
	"Mushroom", "Stump", "MushroomStump", "MiniLeshy", "ForestSpirit", "Ancient",
}

MutantTypes.CollectionNames = { Garden = "Огород", Forest = "Лес" }

-- Набор мутантов каждой ДНК: {[мутант] = вес}.
MutantTypes.Pools = {
	Carrot = { Carrot = 70, TomatoCarrot = 12, CarrotPumpkin = 10, MiniScarecrow = 5, ScarecrowGuard = 2, GoldenHarvest = 1 },
	Tomato = { Tomato = 70, TomatoCarrot = 12, PumpkinTomato = 12, MiniScarecrow = 4, ScarecrowGuard = 1.5, GoldenHarvest = 0.5 },
	Pumpkin = { Pumpkin = 70, PumpkinTomato = 12, CarrotPumpkin = 12, MiniScarecrow = 4, ScarecrowGuard = 1.5, GoldenHarvest = 0.5 },
	Scarecrow = { MiniScarecrow = 60, ScarecrowGuard = 25, Pumpkin = 10, GoldenHarvest = 5 },
	TomatoCarrot = { TomatoCarrot = 65, Tomato = 10, Carrot = 10, MiniScarecrow = 10, ScarecrowGuard = 4, GoldenHarvest = 1 },
	CarrotPumpkin = { CarrotPumpkin = 65, Carrot = 10, Pumpkin = 10, MiniScarecrow = 10, ScarecrowGuard = 4, GoldenHarvest = 1 },
	PumpkinTomato = { PumpkinTomato = 65, Pumpkin = 10, Tomato = 10, MiniScarecrow = 10, ScarecrowGuard = 4, GoldenHarvest = 1 },
	ScarecrowPumpkin = { ScarecrowGuard = 45, MiniScarecrow = 30, CarrotPumpkin = 15, GoldenHarvest = 10 },
	Mushroom = { Mushroom = 72, MushroomStump = 15, MiniLeshy = 9, ForestSpirit = 3, Ancient = 1 },
	Stump = { Stump = 72, MushroomStump = 15, MiniLeshy = 9, ForestSpirit = 3, Ancient = 1 },
	Leshy = { MiniLeshy = 60, ForestSpirit = 28, Stump = 6, Ancient = 6 },
	MushroomStump = { MushroomStump = 65, Mushroom = 10, Stump = 10, MiniLeshy = 11, ForestSpirit = 3, Ancient = 1 },
	LeshyMushroom = { ForestSpirit = 45, MiniLeshy = 35, MushroomStump = 10, Ancient = 10 },
}

-- Сколько мензурок можно положить в смеситель за раз.
MutantTypes.MinBeakers = 1
MutantTypes.MaxBeakers = 3

-- Каждая мензурка сверх первой умножает вес всех не-обычных мутантов на столько (1 + это число).
MutantTypes.ExtraBeakerBonus = 0.4

-- Сколько мутантов может стоять на базе первого уровня (дальше решает уровень базы).
MutantTypes.BaseSlots = 3

-- Старые золотые мутанты (до системы редкостей) при переносе становятся на ступень реже.
MutantTypes.GoldenUpgrade = {
	Tomato = "TomatoCarrot", Carrot = "TomatoCarrot", Pumpkin = "PumpkinTomato", MiniScarecrow = "ScarecrowGuard",
	Mushroom = "MushroomStump", Stump = "MushroomStump", MiniLeshy = "ForestSpirit",
}

-- Шансы для смеси {[вид_ДНК] = количество}.
-- Возвращает список { {Id, Chance}, ... } по убыванию шанса (сумма шансов = 1) и число мензурок.
function MutantTypes.PoolFor(selection)
	local weights = {}
	local total = 0
	for dnaId, count in pairs(selection) do
		local pool = MutantTypes.Pools[dnaId]
		if pool and type(count) == "number" and count > 0 then
			total += count
			for mutantId, w in pairs(pool) do
				weights[mutantId] = (weights[mutantId] or 0) + w * count
			end
		end
	end
	if total < MutantTypes.MinBeakers then
		return {}, total
	end
	local bonus = 1 + MutantTypes.ExtraBeakerBonus * (total - 1)
	local sum = 0
	for mutantId, w in pairs(weights) do
		local info = MutantTypes.Types[mutantId]
		if info and info.Rarity ~= "Common" then
			w *= bonus
			weights[mutantId] = w
		end
		sum += w
	end
	local list = {}
	for mutantId, w in pairs(weights) do
		table.insert(list, { Id = mutantId, Chance = w / sum })
	end
	table.sort(list, function(a, b)
		if a.Chance ~= b.Chance then
			return a.Chance > b.Chance
		end
		return a.Id < b.Id
	end)
	return list, total
end

-- Шансы по редкостям для колеса: { {Rarity, Chance}, ... } от обычной к легендарной.
function MutantTypes.RarityChances(poolList)
	local byRarity = {}
	for _, entry in ipairs(poolList) do
		local r = MutantTypes.Types[entry.Id].Rarity
		byRarity[r] = (byRarity[r] or 0) + entry.Chance
	end
	local out = {}
	for _, r in ipairs(Rarity.Order) do
		if byRarity[r] and byRarity[r] > 0 then
			table.insert(out, { Rarity = r, Chance = byRarity[r] })
		end
	end
	return out
end

-- Случайный мутант из списка шансов. roll (0..1) можно передать для тестов.
function MutantTypes.Roll(poolList, roll)
	roll = roll or math.random()
	for _, entry in ipairs(poolList) do
		roll -= entry.Chance
		if roll <= 0 then
			return entry.Id
		end
	end
	return poolList[#poolList] and poolList[#poolList].Id
end

-- Эволюция: мутанта можно улучшать за деньги до MaxLevel.
-- Каждый уровень добавляет LevelBonus к доходу и цене продажи (ур. 5 = x3).
-- Цена перехода на следующий уровень = SellPrice * UpgradeCostFactor * текущий уровень.
MutantTypes.MaxLevel = 5
MutantTypes.LevelBonus = 0.5
MutantTypes.UpgradeCostFactor = 1.5

local function levelOf(level)
	return math.clamp(math.floor(tonumber(level) or 1), 1, MutantTypes.MaxLevel)
end

local function levelMultiplier(level)
	return 1 + MutantTypes.LevelBonus * (levelOf(level) - 1)
end

-- Доход в секунду с учётом уровня (level можно не передавать: тогда ур. 1).
function MutantTypes.Income(typeId, level)
	local info = MutantTypes.Types[typeId]
	return info and math.floor(info.IncomePerSecond * levelMultiplier(level) + 0.5) or 0
end

function MutantTypes.SellPrice(typeId, level)
	local info = MutantTypes.Types[typeId]
	return info and math.floor(info.SellPrice * levelMultiplier(level)) or 0
end

-- Сколько стоит улучшить мутанта с уровня level; nil, если уровень уже максимальный.
function MutantTypes.UpgradePrice(typeId, level)
	local info = MutantTypes.Types[typeId]
	local lvl = levelOf(level)
	if not info or lvl >= MutantTypes.MaxLevel then
		return nil
	end
	return math.floor(info.SellPrice * MutantTypes.UpgradeCostFactor * lvl)
end

MutantTypes.Level = levelOf

function MutantTypes.DisplayName(typeId)
	local info = MutantTypes.Types[typeId]
	return info and info.Name or "???"
end

function MutantTypes.RarityColor(typeId)
	local info = MutantTypes.Types[typeId]
	return Rarity.Color(info and info.Rarity or "Common")
end

function MutantTypes.RarityName(typeId)
	local info = MutantTypes.Types[typeId]
	return Rarity.Get(info and info.Rarity or "Common").Name
end

return MutantTypes
