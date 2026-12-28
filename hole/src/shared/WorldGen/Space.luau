-- Космические миры: Солнечная система, Галактика, Вселенная.
-- Тёмная плоскость с "пылью", ночное небо со звёздами, дыра выглядит как чёрная дыра.

local Rings = require(script.Parent.Rings)

local Space = {}

local rgb = Color3.fromRGB

local function base(dust: { Color3 })
	return {
		ground = {
			{ -60800, -60800, 60800, 60800, rgb(6, 6, 16), -1 },
			{ -800, -800, 800, 800, rgb(14, 12, 32), 0 },
		},
		patches = { count = 70, minSize = 40, maxSize = 260, colors = dust, layer = 1 },
	}
end

local function make(seedOffset: number, dust, _glow, rings, fog: Color3)
	return function(seed: number)
		local def = base(dust)
		def.seedOffset = seedOffset
		def.rings = rings
		def.look = { fog = fog, clock = 0, space = true }
		return Rings.build(def, seed)
	end
end

Space.SolarSystem = {
	spawn = Vector2.new(0, 0),
	generate = make(5, { rgb(20, 18, 45), rgb(25, 15, 40), rgb(18, 22, 50) }, { rgb(35, 30, 75), rgb(30, 45, 80) }, {
		{ pool = { "sdebris", "sasteroid", "sasteroid", "ssatellite", "scomet", "sstation" }, count = 520, r0 = 6, r1 = 160, blockAt = 6 },
		{ pool = { "sdebris", "sasteroid", "ssatellite", "scomet", "smoonlet", "sbigrock" }, count = 560, r0 = 100, r1 = 790, blockAt = 6 },
		-- середина карты была пустой: ещё предметов подальше от старта
		{ pool = { "sdebris", "sasteroid", "ssatellite", "scomet", "smoonlet", "sbigrock" }, count = 700, r0 = 160, r1 = 790, blockAt = 6 },
		{ pool = { "smoonlet", "sbigrock", "smoon", "smercury", "smars", "svenus", "searth" }, count = 170, r0 = 120, r1 = 650, blockAt = 10 },
		{ pool = { "smars", "svenus", "searth", "sneptune", "suranus" }, count = 90, r0 = 300, r1 = 790, blockAt = 25 },
		{ pool = { "ssaturn", "sjupiter", "ssun", "sneptune" }, count = 24, r0 = 450, r1 = 790, blockAt = 60 },
	}, rgb(10, 10, 30)),
}

Space.Galaxy = {
	spawn = Vector2.new(0, 0),
	generate = make(6, { rgb(30, 15, 50), rgb(15, 25, 55), rgb(40, 18, 45) }, { rgb(60, 30, 85), rgb(30, 45, 90), rgb(75, 30, 70) }, {
		{ pool = { "grock", "gdwarf", "gdwarf", "gstar", "gbluestar", "gpulsar" }, count = 520, r0 = 6, r1 = 160, blockAt = 6 },
		{ pool = { "grock", "gdwarf", "gstar", "gbluestar", "gpulsar", "gsystem" }, count = 560, r0 = 100, r1 = 790, blockAt = 6 },
		-- середина карты была пустой: ещё предметов подальше от старта
		{ pool = { "grock", "gdwarf", "gstar", "gbluestar", "gpulsar", "gsystem" }, count = 700, r0 = 160, r1 = 790, blockAt = 6 },
		{ pool = { "gsystem", "gredgiant", "gnebula", "gcluster", "gblackhole" }, count = 170, r0 = 120, r1 = 650, blockAt = 10 },
		{ pool = { "gblackhole", "gpinknebula", "gglobular", "gsupernova" }, count = 90, r0 = 300, r1 = 790, blockAt = 25 },
		{ pool = { "gsupernova", "garm", "gcore" }, count = 22, r0 = 450, r1 = 790, blockAt = 60 },
	}, rgb(18, 10, 35)),
}

Space.Universe = {
	spawn = Vector2.new(0, 0),
	generate = make(7, { rgb(25, 12, 45), rgb(12, 20, 50), rgb(35, 12, 35), rgb(12, 30, 40) }, { rgb(50, 25, 80), rgb(25, 40, 85), rgb(60, 25, 65) }, {
		{ pool = { "udwarfgal", "udwarfgal", "uspiral", "uspiral", "uelliptical" }, count = 520, r0 = 6, r1 = 160, blockAt = 6 },
		{ pool = { "udwarfgal", "uspiral", "uelliptical", "uelliptical", "uquasar", "uring" }, count = 560, r0 = 100, r1 = 790, blockAt = 6 },
		-- середина карты была пустой: ещё предметов подальше от старта
		{ pool = { "udwarfgal", "uspiral", "uelliptical", "uelliptical", "uquasar", "uring" }, count = 700, r0 = 160, r1 = 790, blockAt = 6 },
		{ pool = { "uring", "ugroup", "ucluster", "ufilament" }, count = 160, r0 = 120, r1 = 650, blockAt = 10 },
		{ pool = { "ufilament", "usuper", "uwall" }, count = 80, r0 = 300, r1 = 790, blockAt = 30 },
		{ pool = { "uweb", "uvoid", "ubigbang" }, count = 12, r0 = 420, r1 = 790, blockAt = 80 },
	}, rgb(12, 8, 28)),
}

return Space
