--!strict
-- Перевод реальных единиц в единицы Roblox.
-- 1 стад = 0.28 м (масштаб аватара Roblox). Гравитация экспедиции 35 стад/с² = 9.8 м/с².
-- Масса: 1 кг = 0.1 единицы массы Roblox (RMU). Тогда сила 1 Н = 0.357 RMU·стад/с²,
-- момент 1 Н·м = 1.276 RMU·стад²/с². Все цифры в Config пишем в реальных единицах.

local Units = {}

Units.METER = 1 / 0.28 -- стадов в метре
Units.KG = 0.1 -- RMU в килограмме
Units.GRAVITY = 9.81 * Units.METER -- 35 стад/с²

function Units.meters(m: number): number
	return m * Units.METER
end

function Units.toMeters(studs: number): number
	return studs / Units.METER
end

function Units.mass(kg: number): number
	return kg * Units.KG
end

function Units.force(newtons: number): number
	return newtons * Units.KG * Units.METER
end

function Units.torque(newtonMeters: number): number
	return newtonMeters * Units.KG * Units.METER * Units.METER
end

-- км/ч -> стад/с
function Units.kmh(kmh: number): number
	return kmh / 3.6 * Units.METER
end

-- стад/с -> км/ч
function Units.toKmh(studsPerSecond: number): number
	return studsPerSecond / Units.METER * 3.6
end

return Units
