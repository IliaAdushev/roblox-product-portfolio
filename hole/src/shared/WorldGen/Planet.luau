-- Мир "Планета": плоская карта планеты. Океан, острова, облака и ураганы, к краю материки.

local Rings = require(script.Parent.Rings)

local Planet = {}
Planet.spawn = Vector2.new(0, 0)

local rgb = Color3.fromRGB

function Planet.generate(seed: number)
	return Rings.build({
		seedOffset = 4,
		ground = {
			{ -60800, -60800, 60800, 60800, rgb(15, 20, 45), -1 },
			{ -800, -800, 800, 800, rgb(40, 120, 210), 0 },
			{ -800, -800, 800, -700, rgb(235, 245, 255), 4 },
			{ -800, 700, 800, 800, rgb(235, 245, 255), 4 },
		},
		patches = { count = 40, minSize = 40, maxSize = 160, colors = { rgb(50, 135, 220), rgb(35, 110, 200), rgb(60, 150, 225) }, layer = 1 },
		rings = {
			{ pool = { "pcloud", "pisland", "pisland", "piceberg", "pstorm" }, count = 420, r0 = 6, r1 = 130, blockAt = 6 },
			{ pool = { "pcloud", "pisland", "piceberg", "pstorm", "patoll", "ppeninsula" }, count = 560, r0 = 80, r1 = 790, blockAt = 6 },
			-- середина карты была пустой: ещё предметов подальше от старта
			{ pool = { "pcloud", "pisland", "piceberg", "pstorm", "patoll", "ppeninsula" }, count = 700, r0 = 160, r1 = 790, blockAt = 6 },
			{ pool = { "ppeninsula", "pbigisland", "phurricane", "parchipelago", "pdesert", "prainforest" }, count = 200, r0 = 100, r1 = 620, blockAt = 10 },
			{ pool = { "pdesert", "prainforest", "pice", "prange", "psmallcont" }, count = 130, r0 = 300, r1 = 790, blockAt = 25 },
			{ pool = { "psmallcont", "pcontinent", "pocean", "psupercont" }, count = 36, r0 = 450, r1 = 790, blockAt = 60 },
		},
		look = { fog = rgb(160, 200, 240), clock = 14, space = false },
	}, seed)
end

return Planet
