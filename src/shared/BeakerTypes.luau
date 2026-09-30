-- Виды ДНК (мензурок). Общий справочник для сервера и клиента.
-- Каждая ДНК принадлежит существу: по цвету жидкости и фигурке на крышке видно, чья она.
-- Чистая ДНК (своя у моба) всегда обычная. Смешанная (двухцветная) выше: редкая или эпическая.
--   Collection  коллекция: огород или лес (от неё зависит линия мутантов в смесителе)
--   Rarity      редкость из справочника Rarity
--   LiquidColor цвет жидкости; у смешанной есть LiquidColor2 (второй слой)
--   Topper      фигурка на крышке (строит BeakerModels); у смешанной ещё Topper2
--   SellPrice   сколько платит торговец мутантов за одну мензурку

local BeakerTypes = {}

BeakerTypes.Default = "Carrot"

local ORANGE = Color3.fromRGB(245, 115, 20)
local RED = Color3.fromRGB(230, 40, 40)
local AMBER = Color3.fromRGB(255, 205, 50)
local STRAW = Color3.fromRGB(190, 145, 70)
local PURPLE = Color3.fromRGB(170, 70, 235)
local BROWN = Color3.fromRGB(110, 70, 35)
local GREEN = Color3.fromRGB(60, 205, 90)

BeakerTypes.Types = {
	-- Огород: чистая ДНК
	Carrot = { Name = "ДНК моркови", Collection = "Garden", Rarity = "Common", SellPrice = 200,
		LiquidColor = ORANGE, Topper = "Carrot" },
	Tomato = { Name = "ДНК помидора", Collection = "Garden", Rarity = "Common", SellPrice = 200,
		LiquidColor = RED, Topper = "Tomato" },
	Pumpkin = { Name = "ДНК тыквы", Collection = "Garden", Rarity = "Common", SellPrice = 250,
		LiquidColor = AMBER, Topper = "Pumpkin" },
	Scarecrow = { Name = "ДНК пугала", Collection = "Garden", Rarity = "Common", SellPrice = 600,
		LiquidColor = STRAW, Topper = "Scarecrow" },
	-- Огород: смешанная ДНК
	TomatoCarrot = { Name = "ДНК помидоро-моркови", Collection = "Garden", Rarity = "Rare", SellPrice = 800,
		LiquidColor = RED, LiquidColor2 = ORANGE, Topper = "Tomato", Topper2 = "Carrot" },
	CarrotPumpkin = { Name = "ДНК морко-тыквы", Collection = "Garden", Rarity = "Rare", SellPrice = 800,
		LiquidColor = ORANGE, LiquidColor2 = AMBER, Topper = "Carrot", Topper2 = "Pumpkin" },
	PumpkinTomato = { Name = "ДНК тыквомидора", Collection = "Garden", Rarity = "Rare", SellPrice = 800,
		LiquidColor = AMBER, LiquidColor2 = RED, Topper = "Pumpkin", Topper2 = "Tomato" },
	ScarecrowPumpkin = { Name = "ДНК пугала-тыквы", Collection = "Garden", Rarity = "Epic", SellPrice = 2500,
		LiquidColor = STRAW, LiquidColor2 = AMBER, Topper = "Scarecrow", Topper2 = "Pumpkin" },
	-- Лес: чистая ДНК
	Mushroom = { Name = "ДНК гриба", Collection = "Forest", Rarity = "Common", SellPrice = 450,
		LiquidColor = PURPLE, Topper = "Mushroom" },
	Stump = { Name = "ДНК пня", Collection = "Forest", Rarity = "Common", SellPrice = 450,
		LiquidColor = BROWN, Topper = "Stump" },
	Leshy = { Name = "ДНК лешего", Collection = "Forest", Rarity = "Common", SellPrice = 1200,
		LiquidColor = GREEN, Topper = "Leshy" },
	-- Лес: смешанная ДНК
	MushroomStump = { Name = "ДНК грибопня", Collection = "Forest", Rarity = "Rare", SellPrice = 1600,
		LiquidColor = PURPLE, LiquidColor2 = BROWN, Topper = "Mushroom", Topper2 = "Stump" },
	LeshyMushroom = { Name = "ДНК леше-гриба", Collection = "Forest", Rarity = "Epic", SellPrice = 4500,
		LiquidColor = GREEN, LiquidColor2 = PURPLE, Topper = "Leshy", Topper2 = "Mushroom" },
}

-- Порядок показа в интерфейсе.
BeakerTypes.Order = {
	"Carrot", "Tomato", "Pumpkin", "Scarecrow", "TomatoCarrot", "CarrotPumpkin", "PumpkinTomato", "ScarecrowPumpkin",
	"Mushroom", "Stump", "Leshy", "MushroomStump", "LeshyMushroom",
}

BeakerTypes.CollectionNames = { Garden = "Огород", Forest = "Лес" }

-- Совместимость со старым кодом смесителя: линия = коллекция, "редкая" = не обычная.
for _, info in pairs(BeakerTypes.Types) do
	info.Line = info.Collection
	info.Rare = info.Rarity ~= "Common"
end

-- Шанс, что вместо своей ДНК выпадет смешанная.
BeakerTypes.HybridChance = { Mob = 0.15, Boss = 0.40 }

-- Что роняет каждый моб: своя ДНК и список смешанных с весами (чем больше вес, тем чаще).
BeakerTypes.Drops = {
	AngryCarrot = { Own = "Carrot", Hybrids = { TomatoCarrot = 1, CarrotPumpkin = 1 } },
	AngryTomato = { Own = "Tomato", Hybrids = { TomatoCarrot = 1, PumpkinTomato = 1 } },
	Pumpkin = { Own = "Pumpkin", Hybrids = { CarrotPumpkin = 1, PumpkinTomato = 1 } },
	Scarecrow = { Own = "Scarecrow", Hybrids = { ScarecrowPumpkin = 3, TomatoCarrot = 2, CarrotPumpkin = 2, PumpkinTomato = 2 } },
	AngryMushroom = { Own = "Mushroom", Hybrids = { MushroomStump = 1 } },
	AngryStump = { Own = "Stump", Hybrids = { MushroomStump = 1 } },
	Leshy = { Own = "Leshy", Hybrids = { LeshyMushroom = 3, MushroomStump = 2 } },
}

-- Старые виды мензурок (до ДНК существ) и во что они превращаются при загрузке сохранения.
BeakerTypes.Legacy = { Garden = "Carrot", GardenRare = "TomatoCarrot", Forest = "Mushroom", ForestRare = "MushroomStump" }

function BeakerTypes.IsValid(typeId)
	return type(typeId) == "string" and BeakerTypes.Types[typeId] ~= nil
end

function BeakerTypes.IsHybrid(typeId)
	local info = BeakerTypes.Types[typeId]
	return info ~= nil and info.LiquidColor2 ~= nil
end

-- Имя атрибута игрока, в котором лежит количество мензурок этого вида.
function BeakerTypes.AttributeName(typeId)
	return "Beakers_" .. typeId
end

-- Какую ДНК уронит этот моб (mobName = MobType или BossType модели).
function BeakerTypes.RollForMob(mobName, isBoss)
	local drop = BeakerTypes.Drops[mobName] or BeakerTypes.Drops.AngryCarrot
	local chance = isBoss and BeakerTypes.HybridChance.Boss or BeakerTypes.HybridChance.Mob
	if math.random() >= chance then
		return drop.Own
	end
	local total = 0
	for _, w in pairs(drop.Hybrids) do
		total += w
	end
	local roll = math.random() * total
	for id, w in pairs(drop.Hybrids) do
		roll -= w
		if roll <= 0 then
			return id
		end
	end
	return drop.Own
end

return BeakerTypes
