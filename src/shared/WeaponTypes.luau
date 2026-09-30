-- Оружие сдерживания. Общий справочник для сервера и клиента (задача 7.8).
-- Любое попадание любым оружием вызывает одно и то же Combat.Stun, отличаются только параметры:
--   Range         дальность, стадов
--   Radius        толщина "луча" попадания (чем больше, тем легче попасть)
--   Cooldown      перезарядка, сек (перчатки её уменьшают)
--   StunDuration  сколько цель стоит оглушённой, сек
--   FlightSpeed   скорость полёта снаряда (визуально и для задержки попадания)
--   ReleaseDelay  пауза между кликом и вылетом (замах или вдох)

local WeaponTypes = {}

WeaponTypes.Types = {
	Net = {
		Name = "Сетка",
		Description = "Бросок сетки. Оглушает цель на 2 секунды.",
		Price = 5000,
		Range = 45,
		Radius = 3.5,
		Cooldown = 1.2,
		StunDuration = 2,
		FlightSpeed = 80,
		ReleaseDelay = 0.22,
	},
	NetGun = {
		Name = "Ружьё-сетка",
		Description = "Стреляет сеткой дальше и быстрее. Оглушает на 3 секунды.",
		Price = 25000,
		Range = 75,
		Radius = 4,
		Cooldown = 0.9,
		StunDuration = 3,
		FlightSpeed = 140,
		ReleaseDelay = 0.08,
	},
	Tranq = {
		Name = "Транквилизатор",
		Description = "Духовая трубка с дротиком. Очень далеко и надолго: 4.5 секунды, но нужна меткость.",
		Price = 100000,
		Range = 110,
		Radius = 1.8,
		Cooldown = 1.6,
		StunDuration = 4.5,
		FlightSpeed = 170,
		ReleaseDelay = 0.35,
	},
}

WeaponTypes.Order = { "Net", "NetGun", "Tranq" }

function WeaponTypes.IsWeapon(kind)
	return type(kind) == "string" and WeaponTypes.Types[kind] ~= nil
end

return WeaponTypes
