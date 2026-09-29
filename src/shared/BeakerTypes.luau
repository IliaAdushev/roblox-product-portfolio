-- Виды мензурок (ДНК). Общий справочник для сервера и клиента.
-- Чтобы добавить новый вид (например, лесную ДНК), допиши строку в Types
-- и добавь её id в Order, чтобы она показалась в интерфейсе.

local BeakerTypes = {}

BeakerTypes.Default = "Garden"

BeakerTypes.Types = {
	Garden = {
		Name = "ДНК огорода",
		Rarity = "Обычная",
		LiquidColor = Color3.fromRGB(90, 230, 120),
		Sparkles = false,
	},
	GardenRare = {
		Name = "Редкая ДНК огорода",
		Rarity = "Редкая",
		LiquidColor = Color3.fromRGB(255, 200, 40),
		Sparkles = true,
	},
}

-- Порядок показа в интерфейсе.
BeakerTypes.Order = { "Garden", "GardenRare" }

function BeakerTypes.IsValid(typeId)
	return type(typeId) == "string" and BeakerTypes.Types[typeId] ~= nil
end

-- Имя атрибута игрока, в котором лежит количество мензурок этого вида.
function BeakerTypes.AttributeName(typeId)
	return "Beakers_" .. typeId
end

return BeakerTypes
