-- Генератор плиток по формуле из дизайн-документа. Чистый модуль: только числа, никаких Part.
-- Координаты: p = сколько stud вперёд от старта дороги, x = сдвиг вбок от оси дороги.
--
-- Порядок для каждой плитки:
--   1. длина L случайно от TileLenMin до TileLenMax
--   2. дыра после неё от GapMin до GapMax по длине плитки (±GapJitter)
--   3. плитка встаёт слева или справа от прошлой, может совсем не перекрываться с ней:
--      тогда между ними дыра вбок, и прыгать надо наискосок. Дыра вперёд и вбок вместе
--      не длиннее JumpReach (растёт со скоростью), так что прыжок всегда возможен
-- На скорости плитка растягивается (scale), дыра растёт вместе с прыжком (GapSpeedShare).

local Config = require(script.Parent.Config)

export type Tile = {
	i: number, -- номер плитки (0 = стартовая)
	p0: number, -- где начинается
	len: number,
	width: number,
	x: number,
	gapAfter: number,
	loc: string, -- локация (School / Hell / Parking / Forest / Cave)
	portal: boolean, -- за стеклянным порталом: длинная ровная плитка
	-- после плитки пропасть со стеной (бег по стене): сторона -1 / 1 и где лицо стены по x
	wallSide: number?,
	wallX: number?,
	-- опасность на плитке (Locker / Fire / Train) и её сторона (-1 / 1)
	hazard: string?,
	hazSide: number?,
	dashGap: boolean?, -- дыра после плитки берётся только прыжком с рывком (Config.DashGap)
}

-- что поменять для локации (пусто = как в Config.Track)
export type Opts = {
	loc: string?,
	portal: boolean?,
	widthMin: number?,
	widthMax: number?,
	dashLen: number?, -- сделать после плитки дыру для рывка такой длины (решает Runs)
}

export type Gen = {
	rng: Random,
	index: number,
	nextP: number,
	lastX: number,
	lastChasm: number, -- номер плитки с последней пропастью
	lastHazard: number,
	forceWallX: number?, -- следующая плитка встаёт вплотную к стене (туда прибегаешь со стены)
	forceSide: number?,
	biasSide: number?, -- следующая плитка сдвигается в эту сторону (обход поезда)
	lastWidth: number,
	lastGap: number, -- дыра перед следующей плиткой (вперёд)
	lastDash: number, -- номер плитки с последней дырой для рывка
	straight: boolean?, -- следующая плитка встаёт прямо напротив прошлой (за дырой для рывка)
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
	return {
		rng = Random.new(seed),
		index = -1,
		nextP = 0,
		lastX = 0,
		lastChasm = -100,
		lastHazard = -100,
		lastDash = -100,
		lastWidth = Config.Track.StartTileWidth,
		lastGap = Config.Track.GapMin,
	}
end

-- настройки плиток для локации из Config.Locations
function TrackGen.optsFor(loc: string, portal: boolean?): Opts
	local l = Config.Locations[loc] or {}
	return {
		loc = loc,
		portal = portal,
		widthMin = l.TileWidthMin,
		widthMax = l.TileWidthMax,
	}
end

-- следующая плитка; scale >= 1 растягивает плитку на скорости
function TrackGen.next(gen: Gen, scale: number?, opts: Opts?): Tile
	local t = Config.Track
	local o: Opts = opts or {}
	local rng = gen.rng
	gen.index += 1
	local loc = o.loc or "School"
	local s = 1
	if t.ScaleWithSpeed and scale then
		s = math.clamp(scale, 1, t.ScaleMax)
	end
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
		-- по центру, но не дальше MaxShift от прошлой плитки (дорога широкая)
		local px = math.clamp(0, gen.lastX - t.MaxShift, gen.lastX + t.MaxShift)
		tile = {
			i = gen.index,
			p0 = gen.nextP,
			len = Config.Locations.PortalTileLen,
			width = width,
			x = px,
			gapAfter = t.GapMin,
			loc = loc,
			portal = true,
		}
	else
		local baseLen = rng:NextNumber(t.TileLenMin, t.TileLenMax)
		local width = rng:NextNumber(o.widthMin or t.TileWidthMin, o.widthMax or t.TileWidthMax)
		local jitter = rng:NextNumber(-t.GapJitter, t.GapJitter)
		local room = math.max(0, t.RoadHalfWidth - width / 2)
		-- сколько можно пролететь вбок: прыжок наискосок, вперёд уже занято дырой lastGap
		local reach = t.JumpReach * s
		local sideMax = math.sqrt(math.max(0, reach * reach - gen.lastGap * gen.lastGap))
		-- край до края вбок: меньше нуля = плитки перекрываются, больше = дыра вбок
		local edge = rng:NextNumber(-t.SideOverlapMax, sideMax)
		local shift = (gen.lastWidth + width) / 2 + edge
		-- куда: чаще на другую сторону дороги, чтобы плитки шли то слева, то справа
		local dir = if rng:NextNumber() < 0.5 then -1 else 1
		if math.abs(gen.lastX) > 6 and rng:NextNumber() < t.SwitchSide then
			dir = -math.sign(gen.lastX)
		end
		if gen.biasSide then
			dir = gen.biasSide -- за поездом плитка уходит на свободную сторону
			gen.biasSide = nil
		end
		local x = math.clamp(gen.lastX + dir * shift, -room, room)
		if gen.straight then
			-- за дырой для рывка: широкая плитка прямо напротив, прыжок по прямой
			gen.straight = nil
			width = math.max(width, Config.DashGap.LandWidth)
			room = math.max(0, t.RoadHalfWidth - width / 2)
			x = math.clamp(gen.lastX, -room, room)
		end
		local gapScale = 1 + (s - 1) * (t.GapSpeedShare or 0)
		tile = {
			i = gen.index,
			p0 = gen.nextP,
			len = baseLen * s,
			width = width,
			x = x,
			gapAfter = TrackGen.gapFor(baseLen, jitter) * gapScale,
			loc = loc,
			portal = false,
		}
	end
	-- дыра для рывка после этой плитки (Runs решил, что сейчас можно): длинный разбег,
	-- ни стены, ни опасности
	if o.dashLen and tile.i > 0 and not tile.portal and not gen.forceWallX then
		tile.dashGap = true
		tile.len = math.max(tile.len, Config.DashGap.RunwayLen * s)
		tile.gapAfter = o.dashLen
		gen.lastDash = tile.i
		gen.straight = true
	end
	-- прибежал со стены: плитка встаёт вплотную к ней
	if gen.forceWallX and gen.forceSide then
		tile.x = gen.forceWallX - gen.forceSide * (tile.width / 2 + 0.5)
		gen.forceWallX = nil
		gen.forceSide = nil
	elseif tile.i > 0 and not tile.portal and not tile.dashGap then
		-- иногда вместо дыры пропасть со стеной сбоку; стена вплотную к краю плитки,
		-- так что её начало всегда в зоне обычного прыжка
		local w = Config.WallRun
		if
			tile.i >= w.FirstTile
			and tile.i - gen.lastChasm >= w.MinTilesBetween
			and rng:NextNumber() < w.Chance
		then
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			tile.wallSide = side
			tile.wallX = tile.x + side * (tile.width / 2 + 0.5)
			tile.gapAfter = w.ChasmLen * s
			gen.lastChasm = tile.i
			gen.forceWallX = tile.wallX
			gen.forceSide = side
		end
	end
	-- опасность: не на стартовой, не у портала, не у стены
	local hz = Config.Hazards
	if
		tile.i >= hz.FirstTile
		and not tile.portal
		and not tile.wallSide
		and not tile.dashGap
		and tile.i - gen.lastChasm > 1
		and tile.i - gen.lastHazard >= hz.MinTilesBetween
		and rng:NextNumber() < hz.Chance
	then
		local kinds = hz.Kinds[loc] or { "Locker" }
		tile.hazard = kinds[rng:NextInteger(1, #kinds)]
		tile.hazSide = if rng:NextNumber() < 0.5 then -1 else 1
		tile.len = math.max(tile.len, hz.MinTileLen * s)
		gen.lastHazard = tile.i
		local minW = (hz.MinWidth or {})[tile.hazard :: string]
		if minW and tile.width < minW then
			tile.width = minW
			local room = math.max(0, t.RoadHalfWidth - tile.width / 2)
			tile.x = math.clamp(tile.x, -room, room)
		end
		if tile.hazard == "Train" then
			-- поезд встаёт в дыре после плитки и закрывает сторону -hazSide: дыра шире поезда,
			-- плитка шире, а следующая уходит на свободную сторону
			tile.gapAfter = math.max(tile.gapAfter, hz.TrainWidth + 1.8)
			if tile.width < hz.TrainHazWidthMin then
				tile.width = hz.TrainHazWidthMin
				local room = math.max(0, t.RoadHalfWidth - tile.width / 2)
				tile.x = math.clamp(tile.x, -room, room)
			end
			gen.biasSide = -(tile.hazSide :: number) -- поезд закроет эту сторону последней
		end
	end
	gen.nextP = tile.p0 + tile.len + tile.gapAfter
	gen.lastX = tile.x
	gen.lastWidth = tile.width
	gen.lastGap = tile.gapAfter
	return tile
end

return TrackGen
