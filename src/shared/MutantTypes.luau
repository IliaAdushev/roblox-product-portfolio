-- Виды мутантов, которые получаются в смесителе. Общий справочник для сервера и клиента.
-- Пока результат зависит только от количества мензурок в смеси (1, 2 или 3).

local MutantTypes = {}

MutantTypes.Types = {
	Tomato = {
		Name = "Помидорчик",
		Rarity = "Обычный",
		BeakerCount = 1,
		IncomePerSecond = 1,
		Color = Color3.fromRGB(235, 70, 60),
	},
	Carrot = {
		Name = "Морковка",
		Rarity = "Необычный",
		BeakerCount = 2,
		IncomePerSecond = 3,
		Color = Color3.fromRGB(255, 150, 40),
	},
	MiniScarecrow = {
		Name = "Мини-пугало",
		Rarity = "Редкий",
		BeakerCount = 3,
		IncomePerSecond = 5,
		Color = Color3.fromRGB(215, 185, 110),
	},
}

MutantTypes.Order = { "Tomato", "Carrot", "MiniScarecrow" }

-- Сколько мензурок можно положить в смеситель за раз.
MutantTypes.MinBeakers = 1
MutantTypes.MaxBeakers = 3

-- Золотой мутант получается, если ВСЕ мензурки в смеси редкие. Приносит больше дохода.
MutantTypes.GoldenIncomeMultiplier = 2
MutantTypes.GoldenColor = Color3.fromRGB(255, 205, 50)

-- Какой мутант получится из стольких мензурок.
function MutantTypes.ForBeakerCount(count)
	for _, id in ipairs(MutantTypes.Order) do
		if MutantTypes.Types[id].BeakerCount == count then
			return id
		end
	end
	return nil
end

-- Название мутанта для интерфейса, с пометкой золотого.
function MutantTypes.DisplayName(typeId, golden)
	local info = MutantTypes.Types[typeId]
	if not info then
		return "???"
	end
	return golden and ("Золотой " .. info.Name) or info.Name
end

return MutantTypes
