-- Раскладка мира "Регион" (внутренние размеры, на экране ×100).
-- В центре старт и твой бывший город крошечной моделькой, вокруг фермы и деревни,
-- дальше леса, озёра, городки, по краю горы и большие города. Поля лоскутами, дороги, реки.

local Items = require(script.Parent.Parent.Items)

local Region = {}

local HALF = 800
Region.spawn = Vector2.new(0, 0)

local C = {
	grass = Color3.fromRGB(120, 210, 90),
	field1 = Color3.fromRGB(230, 205, 100),
	field2 = Color3.fromRGB(150, 220, 90),
	field3 = Color3.fromRGB(200, 160, 100),
	road = Color3.fromRGB(110, 110, 125),
	river = Color3.fromRGB(80, 175, 240),
	water = Color3.fromRGB(70, 165, 235),
	sand = Color3.fromRGB(245, 225, 160),
}

function Region.generate(seed: number)
	local items, statics, blockers = {}, {}, {}
	local rng = Random.new(seed + 2)

	local function rect(x0, z0, x1, z1, color, layer)
		table.insert(statics, { math.min(x0, x1), math.min(z0, z1), math.max(x0, x1), math.max(z0, z1), color, layer })
	end
	local function blocked(x, z, r)
		for _, b in blockers do
			local rr = r + b[3]
			if (x - b[1]) ^ 2 + (z - b[2]) ^ 2 < rr * rr then
				return true
			end
		end
		return false
	end
	local function put(id, x, z, block)
		local k = Items.byId[id]
		local s = 0.88 + rng:NextNumber() * 0.24
		table.insert(items, { id = #items + 1, k = k.index, x = x, z = z, yaw = rng:NextNumber() * math.pi * 2, s = s })
		if block then
			table.insert(blockers, { x, z, k.size * s * 0.5 })
		end
	end
	-- count штук из pool в кольце r0..r1, крупные (>= blockAt) не пересекаются
	local function ring(pool, count, r0, r1, blockAt)
		for _ = 1, count do
			local id = pool[rng:NextInteger(1, #pool)]
			local size = Items.byId[id].size
			for _try = 1, 8 do
				local a = rng:NextNumber() * math.pi * 2
				local d = r0 + math.sqrt(rng:NextNumber()) * (r1 - r0)
				local x, z = math.cos(a) * d, math.sin(a) * d
				if math.abs(x) < HALF - size and math.abs(z) < HALF - size and not blocked(x, z, size * 0.5) then
					put(id, x, z, size >= blockAt)
					break
				end
			end
		end
	end

	-- земля
	rect(-HALF - 60000, -HALF - 60000, HALF + 60000, HALF + 60000, C.water, -1)
	rect(-HALF, -HALF, HALF, HALF, C.sand, 0)
	rect(-HALF + 25, -HALF + 25, HALF - 25, HALF - 25, C.grass, 1)
	-- лоскуты полей
	local cols = { C.field1, C.field2, C.field3 }
	for gx = -7, 6 do
		for gz = -7, 6 do
			if rng:NextNumber() < 0.45 then
				local x0, z0 = gx * 110 + rng:NextNumber() * 20, gz * 110 + rng:NextNumber() * 20
				rect(x0, z0, x0 + 60 + rng:NextNumber() * 30, z0 + 60 + rng:NextNumber() * 30, cols[rng:NextInteger(1, 3)], 2)
			end
		end
	end
	-- реки и дороги
	rect(-HALF + 25, 210, HALF - 25, 222, C.river, 3)
	rect(-330, -HALF + 25, -318, HALF - 25, C.river, 3)
	for _, p in { -520, -160, 120, 470 } do
		rect(p - 1.5, -HALF + 25, p + 1.5, HALF - 25, C.road, 4)
		rect(-HALF + 25, p - 1.5, HALF - 25, p + 1.5, C.road, 4)
	end


	-- старт: твой бывший город и мелочь вокруг
	put("rtinycity", 5, 5, true)
	local SMALL = { "rhay", "rhay", "rcow", "rcottage", "rcottage", "rbarn", "rwindmill", "rpond", "rgrove", "rchurch" }
	local MID = { "rgrove", "rchurch", "rfarm", "rfarm", "rlighthouse", "rbridge", "rtrain", "rcastle", "rvillage", "rvillage", "rlake", "rforest" }
	local BIG = { "rvillage", "rlake", "rforest", "rhill", "rwindfarm", "rharbor", "rtown", "rairport", "rdam" }
	local HUGE = { "rmountain", "rmountain", "rcity", "rvalley", "rtown", "rairport", "rdam" }

	ring(SMALL, 750, 8, 100, 3)
	ring(SMALL, 900, 60, 780, 3)
	-- середина карты была пустой: ещё мелочи и средних предметов по всему полю
	ring(SMALL, 700, 150, 780, 3)
	ring(MID, 200, 150, 780, 5)
	ring(MID, 380, 70, 380, 5)
	ring(MID, 300, 300, 780, 5)
	ring(BIG, 170, 280, 620, 20)
	ring(BIG, 90, 520, 780, 20)
	ring(HUGE, 34, 480, 790, 60)

	return { items = items, statics = statics }
end

return Region
