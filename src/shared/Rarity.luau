-- Редкости: общие для ДНК и мутантов. Порядок от простой к самой ценной.
-- Цвет редкости используется для ауры мензурки, подписей и рамок в интерфейсе.

local Rarity = {}

Rarity.Order = { "Common", "Rare", "Epic", "Mythic", "Legendary" }

Rarity.Info = {
	Common = { Name = "Обычная", Color = Color3.fromRGB(175, 180, 190), Rank = 1 },
	Rare = { Name = "Редкая", Color = Color3.fromRGB(70, 150, 255), Rank = 2 },
	Epic = { Name = "Эпическая", Color = Color3.fromRGB(175, 90, 255), Rank = 3 },
	Mythic = { Name = "Мифическая", Color = Color3.fromRGB(255, 70, 70), Rank = 4 },
	Legendary = { Name = "Легендарная", Color = Color3.fromRGB(255, 200, 50), Rank = 5 },
}

function Rarity.Get(id)
	return Rarity.Info[id] or Rarity.Info.Common
end

function Rarity.Color(id)
	return Rarity.Get(id).Color
end

function Rarity.Rank(id)
	return Rarity.Get(id).Rank
end

return Rarity
