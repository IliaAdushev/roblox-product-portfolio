-- Математика роста: скорость, уровни, формат размера. Общая для сервера и клиента.

local Config = require(script.Parent.Config)

local Growth = {}

-- 0 на старте мира, 1 на максимуме (по логарифму, потому что размер растёт в сотни раз)
function Growth.progress(size: number, world): number
	local lo, hi = world.startSize, math.min(world.maxSize, 1e6)
	local t = math.log(size / lo) / math.log(hi / lo)
	return math.clamp(t, 0, 1)
end

-- скорость дыры в studs/с
function Growth.speed(size: number, world): number
	local t = Growth.progress(size, world)
	return size * (Config.SpeedSmall + (Config.SpeedBig - Config.SpeedSmall) * t)
end

-- можно ли съесть: влезает по размеру и лежит внутри дыры (мелочь засасывает чуть дальше)
function Growth.canEat(holeSize: number, itemSize: number, dist: number, magnet: number?): boolean
	if itemSize > holeSize * Config.EatFit then
		return false
	end
	local r = holeSize / 2
	if itemSize < holeSize * Config.MagnetSmall then
		r *= magnet or Config.MagnetBase
		return dist <= r
	end
	-- центр тяжести над дырой или почти у края: опора пропала, предмет опрокидывается внутрь
	-- (EdgeTip: чуть раньше центра, иначе он долго висит, наполовину свесившись в яму)
	return dist <= r + itemSize * Config.EdgeTip
end

-- новый размер после еды
function Growth.grow(size: number, itemSize: number, mult: number): number
	local bonus = 1 + Config.SmallBonus * math.max(0, 1 - size / Config.SmallBonusUntil)
	return math.sqrt(size * size + itemSize * itemSize * Config.GrowthK * mult * bonus)
end

-- номер уровня (1..) по размеру на экране (внутренний размер × масштаб текущего мира),
-- и границы уровня во внутренних единицах
function Growth.level(size: number): (number, number, number)
	local scale = Growth.world(workspace:GetAttribute("H_World")).scale
	local d = size * scale
	local L = Config.Levels
	local lv = 1
	for i = 1, #L do
		if d >= L[i] * 0.999 then
			lv = i
		end
	end
	return lv, L[lv] / scale, L[math.min(lv + 1, #L)] / scale
end

-- Настоящий размер дыры. "Экранный" размер (внутренний × масштаб мира) идёт сквозь все миры
-- без разрывов; опорные точки ниже переводят его в метры, между ними плавно (по логарифму).
local REAL = {
	{ 0.1, 0.002 }, -- старт: 2 мм
	{ 250, 300 }, -- конец Города: 300 м
	{ 25000, 3e5 }, -- конец Региона: 300 км
	{ 2.5e6, 6e6 }, -- Континент: 6000 км
	{ 2.5e8, 5e7 }, -- Планета: 50 000 км
	{ 2.5e10, 1.5e13 }, -- Солнечная система: 100 а.е.
	{ 2.5e12, 9.5e20 }, -- Галактика: 100 000 св. лет
	{ 5e14, 8.8e26 }, -- Вселенная: 93 млрд св. лет
}

function Growth.realMeters(display: number): number
	if display <= REAL[1][1] then
		return REAL[1][2] * display / REAL[1][1]
	end
	for i = 1, #REAL - 1 do
		local a, b = REAL[i], REAL[i + 1]
		if display <= b[1] or i == #REAL - 1 then
			local t = math.log(display / a[1]) / math.log(b[1] / a[1])
			return a[2] * (b[2] / a[2]) ^ t
		end
	end
	return REAL[#REAL][2]
end

local function num(v: number): string
	if v < 10 then
		return (string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", ""))
	elseif v < 100 then
		return (string.format("%.1f", v):gsub("%.0$", ""))
	elseif v < 1e4 then
		return string.format("%d", math.floor(v + 0.5))
	end
	local suf = { "K", "M", "B", "T" }
	local i = 0
	while v >= 1000 and i < #suf do
		v /= 1000
		i += 1
	end
	return string.format("%.1f%s", v, suf[i]):gsub("%.0([KMBT])", "%1")
end

-- число и единица отдельно (для кольца): метры -> мм / см / м / км / а.е. / св. лет
function Growth.realParts(meters: number): (string, string)
	local Lang = require(script.Parent.Lang)
	local AU, LY = 1.496e11, 9.461e15
	if meters < 0.01 then
		return num(meters * 1000), Lang.t("mm")
	elseif meters < 1 then
		return num(meters * 100), Lang.t("cm")
	elseif meters < 1000 then
		return num(meters), Lang.t("m")
	elseif meters < AU then
		return num(meters / 1000), Lang.t("km")
	elseif meters < LY * 0.1 then
		return num(meters / AU), Lang.t("AU")
	end
	return num(meters / LY), Lang.t("ly")
end

-- "12 см": из экранного размера
function Growth.formatReal(display: number): string
	local n, u = Growth.realParts(Growth.realMeters(display))
	return n .. " " .. u
end

function Growth.world(id: string?)
	for _, w in Config.Worlds do
		if w.id == id then
			return w
		end
	end
	return Config.Worlds[1]
end

-- размер на экран: 0.12 / 3.4 / 64.9 / 1.2K / 25M
local SUFFIX = { "", "K", "M", "B", "T", "Qa", "Qi" }
function Growth.format(size: number): string
	if size < 0.01 then
		return string.format("%.3f", size)
	end
	if size < 10 then
		return string.format("%.2f", size)
	end
	local i = 1
	while size >= 1000 and i < #SUFFIX do
		size /= 1000
		i += 1
	end
	if size < 100 then
		return string.format("%.1f%s", size, SUFFIX[i])
	end
	return string.format("%d%s", math.floor(size), SUFFIX[i])
end

return Growth
