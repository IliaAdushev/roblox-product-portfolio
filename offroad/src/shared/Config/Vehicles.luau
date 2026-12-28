--!strict
-- Машины. Все цифры в реальных единицах (метры, кг, Н·м, км/ч), перевод в Config/Units.
-- Классы взяты из датамайна over the hill (research.md, 2.1). Правьте смело: машина
-- пересобирается при каждом спавне.

export type GearConfig = {
	ratios: { number }, -- передаточные числа передач (1-я самая "сильная")
	reverse: number,
	lowRange: number, -- во сколько раз пониженная (L) сильнее и медленнее повышенной (H)
	topSpeedKmh: number, -- скорость на высшей передаче в H при максимальных оборотах
	efficiency: number,
}

export type VehicleClass = {
	id: string,
	displayName: string,
	-- кузов
	massKg: number,
	length: number, -- м
	width: number,
	height: number,
	wheelbase: number, -- расстояние между осями
	track: number, -- расстояние между левым и правым колесом
	groundClearance: number, -- от земли до низа рамы
	centerOfMassHeight: number, -- от земли
	-- колёса
	tireRadius: number,
	tireWidth: number,
	wheelMassKg: number,
	-- подвеска
	suspensionTravel: number, -- полный ход, м
	suspensionFrequency: number, -- Гц, жёсткость
	suspensionDamping: number, -- доля от критического
	-- руль
	maxSteerDeg: number,
	steerSpeedDeg: number, -- скорость поворота руля, град/с
	-- двигатель
	peakTorqueNm: number,
	powerKw: number,
	idleRpm: number,
	maxRpm: number,
	brakeTorqueNm: number, -- на всю машину
	engineBrakeNm: number, -- торможение двигателем при отпущенном газе
	gears: GearConfig,
	-- лебёдка
	winchPullKn: number,
	-- вода: высота воздухозаборника от земли, м; секунд до затопления
	intakeHeight: number,
	floodSeconds: number,
	-- цвет заглушки
	color: Color3,
}

local classes: { [string]: VehicleClass } = {}

local defaultGears: GearConfig = {
	ratios = { 3.6, 2.2, 1.45, 1.0 },
	reverse = 3.4,
	lowRange = 2.6,
	topSpeedKmh = 65,
	efficiency = 0.85,
}

classes.trail = {
	id = "trail",
	displayName = "Trail",
	massKg = 1600,
	length = 3.9,
	width = 1.7,
	height = 1.85,
	wheelbase = 2.3,
	track = 1.45,
	groundClearance = 0.32,
	centerOfMassHeight = 0.62,
	tireRadius = 0.38,
	tireWidth = 0.26,
	wheelMassKg = 55,
	suspensionTravel = 0.32,
	suspensionFrequency = 1.5,
	suspensionDamping = 0.45,
	maxSteerDeg = 38,
	steerSpeedDeg = 140,
	peakTorqueNm = 100,
	powerKw = 50,
	idleRpm = 800,
	maxRpm = 5000,
	brakeTorqueNm = 6000,
	engineBrakeNm = 25,
	gears = defaultGears,
	winchPullKn = 25,
	intakeHeight = 0.85,
	floodSeconds = 8,
	color = Color3.fromRGB(196, 72, 52),
}

-- Решение автора (27.10.2026): все машины одинаковые по физике, отличаются только видом
-- (скины из кейсов). Машина на 25% крупнее настоящей, чтобы персонаж Roblox помещался в кабину:
-- размеры и колёса x1.25, масса настоящая, момент и тормоз x1.25 (колесо больше, тяга та же).
local SCALE = 1.25
do
	local t = classes.trail
	for _, key in { "length", "width", "height", "wheelbase", "track", "groundClearance", "centerOfMassHeight", "tireRadius", "tireWidth", "suspensionTravel", "intakeHeight" } do
		(t :: any)[key] *= SCALE
	end
	t.peakTorqueNm *= SCALE
	t.brakeTorqueNm *= SCALE
	t.engineBrakeNm *= SCALE
	t.displayName = "Trail"
end

-- Скин: та же физика, своё имя и цвет
local function skin(id: string, displayName: string, color: Color3): VehicleClass
	local c = table.clone(classes.trail)
	c.id = id
	c.displayName = displayName
	c.color = color
	return c
end
-- машины из кейсов (launch-plan.md 3): вид другой, физика одна. Модели Forge в конце.
classes.ranger = skin("ranger", "Ranger", Color3.fromRGB(70, 120, 82))
classes.expedition = skin("expedition", "Expedition", Color3.fromRGB(205, 182, 130))
classes.ironhorse = skin("ironhorse", "Ironhorse", Color3.fromRGB(92, 98, 62))
-- старые тестовые (остаются, чтобы не сломать старые сохранения)
classes.wagon = skin("wagon", "Wagon", Color3.fromRGB(68, 104, 140))
classes.workhorse = skin("workhorse", "Workhorse", Color3.fromRGB(214, 190, 120))

-- редкость: обычная, редкая, эпическая, легендарная (цвет рамки в интерфейсе)
local rarity: { [string]: string } = {
	trail = "common",
	ranger = "rare",
	expedition = "epic",
	ironhorse = "legendary",
	wagon = "common",
	workhorse = "common",
}

return {
	classes = classes,
	order = { "trail", "ranger", "expedition", "ironhorse" },
	default = "trail",
	rarity = rarity,
	rarityColor = {
		common = Color3.fromRGB(150, 150, 155),
		rare = Color3.fromRGB(80, 140, 235),
		epic = Color3.fromRGB(160, 90, 230),
		legendary = Color3.fromRGB(240, 185, 50),
	} :: { [string]: Color3 },
	rarityName = { common = "обычная", rare = "редкая", epic = "эпическая", legendary = "легендарная" } :: { [string]: string },
}
