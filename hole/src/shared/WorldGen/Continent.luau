-- Мир "Континент": суша с полями, озёрами, пустынями; вокруг старта городки, к краю горы и гигаполисы.

local Rings = require(script.Parent.Rings)

local Continent = {}
Continent.spawn = Vector2.new(0, 0)

local rgb = Color3.fromRGB

function Continent.generate(seed: number)
	return Rings.build({
		seedOffset = 3,
		ground = {
			{ -60800, -60800, 60800, 60800, rgb(50, 140, 220), -1 },
			{ -800, -800, 800, 800, rgb(245, 225, 160), 0 },
			{ -770, -770, 770, 770, rgb(130, 205, 95), 1 },
		},
		patches = { count = 60, minSize = 60, maxSize = 220, colors = { rgb(225, 205, 120), rgb(110, 185, 85), rgb(235, 210, 150), rgb(160, 215, 110) }, layer = 2 },
		rivers = { count = 3, width = 10, color = rgb(80, 170, 235), layer = 3 },
		rings = {
			{ pool = { "ctown", "ctown", "cfields", "cport", "cforest", "clake", "chills" }, count = 450, r0 = 6, r1 = 120, blockAt = 6 },
			{ pool = { "ctown", "cfields", "cforest", "clake", "chills", "ccity" }, count = 650, r0 = 80, r1 = 790, blockAt = 6 },
			-- середина карты была пустой: ещё предметов подальше от старта
			{ pool = { "ctown", "cfields", "cforest", "clake", "chills", "ccity" }, count = 700, r0 = 160, r1 = 790, blockAt = 6 },
			{ pool = { "ccity", "criver", "cdesert", "cvolcano", "cmetro", "cswamp", "cjungle" }, count = 240, r0 = 100, r1 = 600, blockAt = 10 },
			{ pool = { "cmetro", "cswamp", "cjungle", "cglacier", "ccanyon", "cmountains" }, count = 160, r0 = 300, r1 = 790, blockAt = 25 },
			{ pool = { "cmountains", "cmegacity", "csea", "cplateau", "ccountry" }, count = 40, r0 = 450, r1 = 790, blockAt = 60 },
		},
		look = { fog = rgb(190, 225, 245), clock = 14, space = false },
	}, seed)
end

return Continent
