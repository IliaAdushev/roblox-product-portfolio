-- Снаряжение (одежда игрока). Общий справочник для сервера и клиента.
-- Бонус действует, только пока вещь надета (надеть и снять можно в инвентаре).

local EquipmentTypes = {}

EquipmentTypes.Types = {
	Boots = {
		Name = "Ботинки скорохода",
		Price = 50000,
		Description = "+5% к скорости бега",
		SpeedMultiplier = 1.05,
		Color = Color3.fromRGB(140, 100, 60),
	},
	Gloves = {
		Name = "Перчатки ловца",
		Price = 50000,
		Description = "Перезарядка оружия на 5% быстрее",
		CooldownMultiplier = 0.95,
		Color = Color3.fromRGB(90, 150, 90),
	},
}

EquipmentTypes.Order = { "Boots", "Gloves" }

function EquipmentTypes.IsValid(id)
	return type(id) == "string" and EquipmentTypes.Types[id] ~= nil
end

return EquipmentTypes
