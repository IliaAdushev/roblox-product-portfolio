-- Виды мензурок (ДНК). Общий справочник для сервера и клиента.
-- Чтобы добавить новый вид (например, ДНК следующей зоны), допиши строку в Types
-- и добавь её id в Order, чтобы она показалась в интерфейсе.
--   Line      линия ДНК (от неё зависит, каких мутантов даёт смеситель)
--   Rare      редкая версия (если все мензурки в смеси редкие, мутант золотой)
--   SellPrice сколько платит торговец мутантов за одну мензурку

local BeakerTypes = {}

BeakerTypes.Default = "Garden"

BeakerTypes.Types = {
	Garden = {
		Name = "ДНК огорода",
		Rarity = "Огород",
		Line = "Garden",
		Rare = false,
		SellPrice = 20,
		LiquidColor = Color3.fromRGB(90, 230, 120),
		Sparkles = false,
	},
	GardenRare = {
		Name = "Редкая ДНК огорода",
		Rarity = "Огород, редкая",
		Line = "Garden",
		Rare = true,
		SellPrice = 60,
		LiquidColor = Color3.fromRGB(255, 200, 40),
		Sparkles = true,
	},
	Forest = {
		Name = "ДНК леса",
		Rarity = "Лес",
		Line = "Forest",
		Rare = false,
		SellPrice = 45,
		LiquidColor = Color3.fromRGB(70, 150, 255),
		Sparkles = false,
	},
	ForestRare = {
		Name = "Редкая ДНК леса",
		Rarity = "Лес, редкая",
		Line = "Forest",
		Rare = true,
		SellPrice = 130,
		LiquidColor = Color3.fromRGB(200, 90, 255),
		Sparkles = true,
	},
}

-- Порядок показа в интерфейсе.
BeakerTypes.Order = { "Garden", "GardenRare", "Forest", "ForestRare" }

-- Какие мензурки падают в какой зоне: обычная и редкая.
BeakerTypes.ByZone = {
	Zone1 = { Common = "Garden", Rare = "GardenRare" },
	Zone2 = { Common = "Forest", Rare = "ForestRare" },
}

function BeakerTypes.IsValid(typeId)
	return type(typeId) == "string" and BeakerTypes.Types[typeId] ~= nil
end

-- Имя атрибута игрока, в котором лежит количество мензурок этого вида.
function BeakerTypes.AttributeName(typeId)
	return "Beakers_" .. typeId
end

-- Какую мензурку уронить в этой зоне (с учётом шанса редкой).
function BeakerTypes.RollForZone(zoneName, rareChance)
	local pair = BeakerTypes.ByZone[zoneName] or BeakerTypes.ByZone.Zone1
	return math.random() < rareChance and pair.Rare or pair.Common
end

return BeakerTypes
