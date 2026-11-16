-- Генератор плиток по формуле из дизайн-документа. Чистый модуль: только числа, никаких Part.
-- Координаты: p = сколько stud вперёд от старта дороги, x = сдвиг вбок от оси дороги.
--
-- Порядок для каждой плитки:
--   1. длина L случайно от TileLenMin до TileLenMax
--   2. дыра после неё = 3.5 + (L - 10) / 14 * 3 (±GapJitter), не больше GapMax
--   3. центр сдвигается вбок не дальше MaxShift от прошлой плитки и не за край дороги
-- На скорости длина плитки растягивается (scale), дыра считается от исходной длины и не растёт.

local Config = require(script.Parent.Config)

export type Tile = {
	i: number, -- номер плитки (0 = стартовая)
	p0: number, -- где начинается
	len: number,
	width: number,
	x: number,
	gapAfter: number,
}

export type Gen = {
	rng: Random,
	index: number,
	nextP: number,
	lastX: number,
}

local TrackGen = {}

function TrackGen.gapFor(len: number, jitter: number): number
	local t = Config.Track
	local gap = t.GapMin
		+ (len - t.TileLenMin) / (t.TileLenMax - t.TileLenMin) * (t.GapMax - t.GapMin)
		+ jitter
	return math.clamp(gap, t.GapMin, t.GapMax)
end

function TrackGen.new(seed: number): Gen
	return { rng = Random.new(seed), index = -1, nextP = 0, lastX = 0 }
end

-- следующая плитка; scale >= 1 растягивает плитку на скорости
function TrackGen.next(gen: Gen, scale: number?): Tile
	local t = Config.Track
	local rng = gen.rng
	gen.index += 1
	local tile: Tile
	if gen.index == 0 then
		tile = {
			i = 0,
			p0 = 0,
			len = t.StartTileLen,
			width = t.StartTileWidth,
			x = 0,
			gapAfter = t.GapMin,
		}
	else
		local baseLen = rng:NextNumber(t.TileLenMin, t.TileLenMax)
		local width = rng:NextNumber(t.TileWidthMin, t.TileWidthMax)
		local jitter = rng:NextNumber(-t.GapJitter, t.GapJitter)
		local room = math.max(0, t.RoadHalfWidth - width / 2)
		local x = math.clamp(gen.lastX + rng:NextNumber(-t.MaxShift, t.MaxShift), -room, room)
		local s = 1
		if t.ScaleWithSpeed and scale then
			s = math.clamp(scale, 1, t.ScaleMax)
		end
		tile = {
			i = gen.index,
			p0 = gen.nextP,
			len = baseLen * s,
			width = width,
			x = x,
			gapAfter = TrackGen.gapFor(baseLen, jitter),
		}
	end
	gen.nextP = tile.p0 + tile.len + tile.gapAfter
	gen.lastX = tile.x
	return tile
end

return TrackGen
