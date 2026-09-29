-- Виды мутантов, которые получаются в смесителе. Общий справочник для сервера и клиента.
-- Результат смешивания:
--   линия (огород или лес) = какой ДНК в смеси больше (при равенстве лес);
--   вид внутри линии       = сколько мензурок положили (1, 2 или 3);
--   золотой                = все мензурки в смеси редкие.

local BeakerTypes = require(script.Parent:WaitForChild("BeakerTypes"))

local MutantTypes = {}

MutantTypes.Types = {
	-- Линия огорода
	Tomato = {
		Name = "Помидорчик",
		GoldenName = "Золотой Помидорчик",
		Rarity = "Обычный",
		Line = "Garden",
		BeakerCount = 1,
		IncomePerSecond = 1,
		SellPrice = 120,
		Color = Color3.fromRGB(235, 70, 60),
	},
	Carrot = {
		Name = "Морковка",
		GoldenName = "Золотая Морковка",
		Rarity = "Необычный",
		Line = "Garden",
		BeakerCount = 2,
		IncomePerSecond = 3,
		SellPrice = 350,
		Color = Color3.fromRGB(255, 150, 40),
	},
	MiniScarecrow = {
		Name = "Мини-пугало",
		GoldenName = "Золотое Мини-пугало",
		Rarity = "Редкий",
		Line = "Garden",
		BeakerCount = 3,
		IncomePerSecond = 5,
		SellPrice = 800,
		Color = Color3.fromRGB(215, 185, 110),
	},
	-- Линия леса
	Mushroom = {
		Name = "Грибочек",
		GoldenName = "Золотой Грибочек",
		Rarity = "Обычный",
		Line = "Forest",
		BeakerCount = 1,
		IncomePerSecond = 2,
		SellPrice = 250,
		Color = Color3.fromRGB(230, 80, 80),
	},
	Stump = {
		Name = "Пенёчек",
		GoldenName = "Золотой Пенёчек",
		Rarity = "Необычный",
		Line = "Forest",
		BeakerCount = 2,
		IncomePerSecond = 6,
		SellPrice = 700,
		Color = Color3.fromRGB(160, 110, 70),
	},
	MiniLeshy = {
		Name = "Мини-леший",
		GoldenName = "Золотой Мини-леший",
		Rarity = "Редкий",
		Line = "Forest",
		BeakerCount = 3,
		IncomePerSecond = 10,
		SellPrice = 1600,
		Color = Color3.fromRGB(90, 170, 90),
	},
}

MutantTypes.Order = { "Tomato", "Carrot", "MiniScarecrow", "Mushroom", "Stump", "MiniLeshy" }

-- Сколько мензурок можно положить в смеситель за раз.
MutantTypes.MinBeakers = 1
MutantTypes.MaxBeakers = 3

-- Золотой мутант: больше дохода и дороже при продаже.
MutantTypes.GoldenIncomeMultiplier = 2
MutantTypes.GoldenSellMultiplier = 2.5
MutantTypes.GoldenColor = Color3.fromRGB(255, 205, 50)

-- Сколько мутантов может стоять на базе первого уровня.
MutantTypes.BaseSlots = 3

-- Какой мутант получится из смеси {[вид_мензурки] = количество}.
-- Возвращает id мутанта, золотой ли он, и общее число мензурок.
function MutantTypes.ResultOf(selection)
	local total, rare = 0, 0
	local perLine = {}
	for typeId, count in pairs(selection) do
		local info = BeakerTypes.Types[typeId]
		if info and count > 0 then
			total += count
			if info.Rare then
				rare += count
			end
			perLine[info.Line] = (perLine[info.Line] or 0) + count
		end
	end
	if total < MutantTypes.MinBeakers or total > MutantTypes.MaxBeakers then
		return nil, false, total
	end
	local line = ((perLine.Forest or 0) >= (perLine.Garden or 0)) and "Forest" or "Garden"
	for _, id in ipairs(MutantTypes.Order) do
		local info = MutantTypes.Types[id]
		if info.Line == line and info.BeakerCount == total then
			return id, rare == total, total
		end
	end
	return nil, false, total
end

function MutantTypes.Income(typeId, golden)
	local info = MutantTypes.Types[typeId]
	if not info then return 0 end
	return info.IncomePerSecond * (golden and MutantTypes.GoldenIncomeMultiplier or 1)
end

function MutantTypes.SellPrice(typeId, golden)
	local info = MutantTypes.Types[typeId]
	if not info then return 0 end
	return math.floor(info.SellPrice * (golden and MutantTypes.GoldenSellMultiplier or 1))
end

-- Название мутанта для интерфейса, с пометкой золотого.
function MutantTypes.DisplayName(typeId, golden)
	local info = MutantTypes.Types[typeId]
	if not info then
		return "???"
	end
	return golden and (info.GoldenName or ("Золотой " .. info.Name)) or info.Name
end

return MutantTypes
