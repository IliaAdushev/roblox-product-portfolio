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
	loc: string, -- локация (School / Hell / Parking)
	portal: boolean, -- за стеклянным порталом: длинная ровная плитка
}

-- что поменять для локации (пусто = как в Config.Track)
export type Opts = {
	loc: string?,
	portal: boolean?,
	widthMin: number?,
	widthMax: number?,
	maxShift: number?,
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

-- настройки плиток для локации из Config.Locations
function TrackGen.optsFor(loc: string, portal: boolean?): Opts
	local l = Config.Locations[loc] or {}
	return {
		loc = loc,
		portal = portal,
		widthMin = l.TileWidthMin,
		widthMax = l.TileWidthMax,
		maxShift = l.MaxShift,
	}
end

-- следующая плитка; scale >= 1 растягивает плитку на скорости
function TrackGen.next(gen: Gen, scale: number?, opts: Opts?): Tile
	local t = Config.Track
	local o: Opts = opts or {}
	local rng = gen.rng
	gen.index += 1
	local loc = o.loc or "School"
	local tile: Tile
	if gen.index == 0 then
		tile = {
			i = 0,
			p0 = 0,
			len = t.StartTileLen,
			width = t.StartTileWidth,
			x = 0,
			gapAfter = t.GapMin,
			loc = loc,
			portal = false,
		}
	elseif o.portal then
		-- за порталом широкая длинная плитка по центру: замедление проходит без прыжков
		local width = t.StartTileWidth
		tile = {
			i = gen.index,
			p0 = gen.nextP,
			len = Config.Locations.PortalTileLen,
			width = width,
			x = 0,
			gapAfter = t.GapMin,
			loc = loc,
			portal = true,
		}
	else
		local baseLen = rng:NextNumber(t.TileLenMin, t.TileLenMax)
		local width = rng:NextNumber(o.widthMin or t.TileWidthMin, o.widthMax or t.TileWidthMax)
		local maxShift = o.maxShift or t.MaxShift
		local jitter = rng:NextNumber(-t.GapJitter, t.GapJitter)
		local room = math.max(0, t.RoadHalfWidth - width / 2)
		local x = math.clamp(gen.lastX + rng:NextNumber(-maxShift, maxShift), -room, room)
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
			loc = loc,
			portal = false,
		}
	end
	gen.nextP = tile.p0 + tile.len + tile.gapAfter
	gen.lastX = tile.x
	return tile
end

return TrackGen
