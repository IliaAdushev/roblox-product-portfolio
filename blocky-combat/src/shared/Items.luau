--!strict
-- Единый каталог всего, что есть в Арсенале: оружие (Config/Weapons) и снаряжение (Config/Gear).

local Weapons = require(script.Parent.Config.Weapons)
local GearConfig = require(script.Parent.Config.Gear)
local Economy = require(script.Parent.Config.Economy)

export type Item = {
	id: string,
	name: string,
	category: string, -- Swords / Axes / Spears / Blunt / Magic / Ranged / Sap
	rarity: string, -- Common / Rare / Epic / Legendary
	isWeapon: boolean, -- true: основное оружие (слот 1); false: снаряжение (слоты 2 и 3)
	price: number?, -- цена за валюту; nil = за валюту не продаётся
}

local Items = {}

Items.Categories = { "Swords", "Axes", "Spears", "Blunt", "Magic", "Ranged", "Sap" }
Items.CategoryNames = {
	Swords = "Мечи",
	Axes = "Топоры",
	Spears = "Копья",
	Blunt = "Тупое",
	Magic = "Магия",
	Ranged = "Дальнее",
	Sap = "Сап",
} :: { [string]: string }
Items.RarityNames = {
	Common = "Обычный",
	Rare = "Редкий",
	Epic = "Эпический",
	Legendary = "Легендарный",
} :: { [string]: string }
Items.RarityColors = {
	Common = Color3.fromRGB(170, 170, 175),
	Rare = Color3.fromRGB(70, 140, 255),
	Epic = Color3.fromRGB(170, 80, 230),
	Legendary = Color3.fromRGB(255, 196, 40),
} :: { [string]: Color3 }
Items.RarityOrder = { "Common", "Rare", "Epic", "Legendary" }

local all: { [string]: Item } = {}
for id, def in Weapons do
	all[id] = {
		id = id,
		name = def.name,
		category = def.category,
		rarity = def.rarity,
		isWeapon = true,
		price = Economy.Prices[def.rarity],
	}
end
for id, def in GearConfig do
	all[id] = {
		id = id,
		name = def.name,
		category = def.category,
		rarity = def.rarity,
		isWeapon = false,
		price = Economy.Prices[def.rarity],
	}
end

function Items.get(id: any): Item?
	return if type(id) == "string" then all[id] else nil
end

-- Предметы категории, отсортированные по редкости и имени.
function Items.byCategory(category: string): { Item }
	local list = {}
	for _, item in all do
		if item.category == category then
			table.insert(list, item)
		end
	end
	table.sort(list, function(a, b)
		local ra, rb = table.find(Items.RarityOrder, a.rarity) or 0, table.find(Items.RarityOrder, b.rarity) or 0
		if ra ~= rb then
			return ra < rb
		end
		return a.name < b.name
	end)
	return list
end

-- Шансы сундука для категории с перераспределением отсутствующих редкостей. Возвращает { rarity = % }.
function Items.chestOdds(category: string): { [string]: number }
	local present: { [string]: boolean } = {}
	for _, item in Items.byCategory(category) do
		present[item.rarity] = true
	end
	local total = 0
	for rarity, chance in Economy.ChestOdds do
		if present[rarity] then
			total += chance
		end
	end
	local odds: { [string]: number } = {}
	for rarity, chance in Economy.ChestOdds do
		if present[rarity] and total > 0 then
			odds[rarity] = chance / total * 100
		end
	end
	return odds
end

-- Сколько вернуть за дубликат из сундука.
function Items.refund(item: Item): number
	local value = item.price or Economy.LegendaryValue
	return math.floor(value * Economy.DuplicateRefund)
end

return Items
