-- Раскладка мира "Город". Детерминированно из seed: сервер и клиент получают одно и то же.
--   центр (|x|,|z| < 120): парк, в нём пикник со стартом
--   кольцо 1 (до 300): жилые кварталы
--   кольцо 2 (до 480): магазины, многоэтажки, школа, заправка
--   кольцо 3 (до 800): окраины с большими зданиями, лес по краю, пляж
-- Возвращает items {id, k (индекс вида), x, z, yaw, s} и statics (плоские прямоугольники земли).

local Items = require(script.Parent.Parent.Items)
local Motion = require(script.Parent.Parent.Motion)

local City = {}

local HALF = 800
local ROADS = { -480, -300, -120, 120, 300, 480 }
local ROAD_W = 24
local WALK_W = 6

City.spawn = Vector2.new(30, 30)

local C = {
	grass = Color3.fromRGB(95, 215, 118),
	park = Color3.fromRGB(104, 222, 124),
	road = Color3.fromRGB(62, 68, 88),
	walk = Color3.fromRGB(212, 217, 226),
	line = Color3.fromRGB(250, 210, 60),
	white = Color3.fromRGB(245, 245, 245),
	path = Color3.fromRGB(235, 215, 165),
	water = Color3.fromRGB(80, 180, 240),
	sand = Color3.fromRGB(245, 225, 160),
	clothA = Color3.fromRGB(230, 60, 60),
	clothB = Color3.fromRGB(250, 250, 250),
	yard = Color3.fromRGB(100, 218, 121),
	lot = Color3.fromRGB(168, 173, 186),
	field = Color3.fromRGB(200, 185, 110),
	-- пятна на траве: чуть темнее и чуть светлее основной травы, чтобы газон не был "куском пластика"
	patchDark = Color3.fromRGB(84, 200, 108),
	patchLight = Color3.fromRGB(128, 228, 120),
	bed = Color3.fromRGB(150, 105, 70), -- земля клумбы
}

-- слои: чем больше, тем выше (renderer поднимает на layer * шаг)
local L = { ground = 0, yard = 1, path = 2, walk = 3, road = 4, line = 5, cloth = 6, water = 2 }

function City.generate(seed: number)
	local items = {}
	local statics = {}
	local blockers = {} -- {x, z, r}: крупные предметы, под ними мелочь не кладём

	local function rect(x0, z0, x1, z1, color, layer)
		table.insert(statics, { math.min(x0, x1), math.min(z0, z1), math.max(x0, x1), math.max(z0, z1), color, layer })
	end

	local function kind(id: string)
		local k = Items.byId[id]
		assert(k, "unknown item " .. id)
		return k
	end

	local function blocked(x, z, r)
		for _, b in blockers do
			local dx, dz = x - b[1], z - b[2]
			local rr = r + b[3]
			if dx * dx + dz * dz < rr * rr then
				return true
			end
		end
		return false
	end

	local function put(id: string, x: number, z: number, rng: Random, scale: number?, yaw: number?, block: boolean?)
		local k = kind(id)
		local s = scale or (0.88 + rng:NextNumber() * 0.24)
		local entry = { id = #items + 1, k = k.index, x = x, z = z, yaw = yaw or rng:NextNumber() * math.pi * 2, s = s }
		table.insert(items, entry)
		if block then
			table.insert(blockers, { x, z, k.size * s * 0.5 })
		end
		return entry
	end

	-- живые не толпятся: у каждого своя зона прогулки, чужие в неё не ставим
	local movers = {} -- {x, z, r}
	local function free(id: string, x: number, z: number, still: boolean?): boolean
		local k = kind(id)
		if blocked(x, z, k.size * 0.5) then
			return false
		end
		if not k.move or still then
			return true
		end
		local r = k.size * ((k.move.r or 1) + 0.8)
		for _, b in movers do
			local dx, dz = x - b[1], z - b[2]
			local rr = r + b[3]
			if dx * dx + dz * dz < rr * rr then
				return false
			end
		end
		table.insert(movers, { x, z, r })
		return true
	end

	-- случайно рассыпать count штук из pool в прямоугольнике, обходя крупные предметы
	-- still: поставить неподвижно (машины на парковках и во дворах стоят, а не катаются сквозь дома)
	local function scatter(pool, count, x0, z0, x1, z1, rng: Random, still: boolean?)
		for _ = 1, count do
			local id = pool[rng:NextInteger(1, #pool)]
			for _try = 1, 6 do
				local x = x0 + rng:NextNumber() * (x1 - x0)
				local z = z0 + rng:NextNumber() * (z1 - z0)
				if free(id, x, z, still) then
					local e = put(id, x, z, rng, nil, nil, still)
					if still then
						e.still = true
					end
					break
				end
			end
		end
	end

	-- мягкое пятно на траве: несколько прямоугольников крестом дают округлый край, все одного цвета
	-- (стыки одинакового цвета не видны). Слой как у дорожек парка, поэтому на дорожки не кладём.
	local function avoidPath(x0, z0, x1, z1): boolean
		for _, r in statics do
			if r[6] == L.path and x1 > r[1] and x0 < r[3] and z1 > r[2] and z0 < r[4] then
				return false
			end
		end
		return true
	end
	local function patch(cx, cz, rx, rz, color)
		local parts = {
			{ rx, rz * 0.55 },
			{ rx * 0.8, rz * 0.8 },
			{ rx * 0.55, rz },
		}
		if not avoidPath(cx - rx, cz - rz, cx + rx, cz + rz) then
			return false
		end
		for _, d in parts do
			rect(cx - d[1], cz - d[2], cx + d[1], cz + d[2], color, L.path)
		end
		return true
	end
	local function patches(count, x0, z0, x1, z1, rng: Random, minR, maxR)
		for _ = 1, count do
			local rx = minR + rng:NextNumber() * (maxR - minR)
			local rz = rx * (0.6 + rng:NextNumber() * 0.6)
			local cx = x0 + rx + rng:NextNumber() * math.max(0, x1 - x0 - 2 * rx)
			local cz = z0 + rz + rng:NextNumber() * math.max(0, z1 - z0 - 2 * rz)
			patch(cx, cz, rx, rz, if rng:NextNumber() < 0.6 then C.patchDark else C.patchLight)
		end
	end
	-- клумба: пятно земли, цветы плотно, по краю пучки травы
	local function flowerbed(cx, cz, r, rng: Random)
		if not patch(cx, cz, r, r * 0.7, C.bed) then
			return
		end
		for _ = 1, math.floor(r * r * 0.9) do
			local a, d = rng:NextNumber() * math.pi * 2, math.sqrt(rng:NextNumber()) * r * 0.75
			put("flower", cx + math.cos(a) * d, cz + math.sin(a) * d * 0.7, rng, 0.8 + rng:NextNumber() * 0.3)
		end
		for i = 1, 10 do
			local a = i / 10 * math.pi * 2
			put("tuft", cx + math.cos(a) * r * 1.05, cz + math.sin(a) * r * 0.75, rng)
		end
	end

	local function scatterDisc(pool, count, cx, cz, r0, r1, rng: Random)
		for _ = 1, count do
			local id = pool[rng:NextInteger(1, #pool)]
			for _try = 1, 6 do
				local a = rng:NextNumber() * math.pi * 2
				local d = r0 + math.sqrt(rng:NextNumber()) * (r1 - r0)
				local x, z = cx + math.cos(a) * d, cz + math.sin(a) * d
				if free(id, x, z) then
					put(id, x, z, rng)
					break
				end
			end
		end
	end

	-- мелочь во дворах и на газонах: природа, а не еда
	local MICRO = { "seed", "ant", "ant", "clover", "berry", "pebble" }
	local GRASS = {
		"pebble", "ladybug", "coin", "clover", "cap", "candy", "leaf", "beetle", "strawberry", "snail", "mushroom",
		"pebble", "leaf", "clover", "marble", "worm", "worm", "bee", "spider", "legobrick", "crayon", "caterpillar",
		"key", "donut", "butterfly", "butterfly", "lollipop", "sodacan", "pizza", "sunglasses", "ladybug", "ant",
	}
	local PARK = {
		"cup", "flower", "duck", "ball", "sandwich", "book", "toycar", "shoe", "bucket", "teddy", "flower", "flower",
		"mouse", "icecream", "burger", "frog", "frog", "banana", "phone", "hedgehog", "sparrow", "sparrow", "watermelon",
		"squirrel", "gnome", "beachball", "rabbit", "guitar", "skateboard",
	}
	local YARD = { "chicken", "rabbit", "flamingo", "gnome", "cat", "dog", "squirrel", "sparrow", "frog", "hedgehog" }
	local STREET = { "cone", "hydrant", "trash", "mailbox", "person", "person", "noob", "dog", "bike", "scooter", "cart", "vending", "phonebooth", "skateboard" }
	local CARS = { "car", "car", "car", "taxi", "van", "truck", "bus", "police", "icetruck", "firetruck" }

	--------------------------------------------------------------------
	-- земля, вода, пляж
	rect(-HALF - 60000, -HALF - 60000, HALF + 60000, HALF + 60000, C.water, -1)
	rect(-HALF, -HALF, HALF, HALF, C.sand, L.ground)
	rect(-HALF + 30, -HALF + 30, HALF - 30, HALF - 30, C.grass, L.yard)

	-- дороги, тротуары, разметка
	for _, p in ROADS do
		local w = ROAD_W / 2
		local lim = HALF - 30
		rect(p - w - WALK_W, -lim, p + w + WALK_W, lim, C.walk, L.walk)
		rect(-lim, p - w - WALK_W, lim, p + w + WALK_W, C.walk, L.walk)
		rect(p - w, -lim, p + w, lim, C.road, L.road)
		rect(-lim, p - w, lim, p + w, C.road, L.road)
	end
	-- жёлтая разметка между перекрёстками (чтобы не рисовать её поверх перекрёстка)
	local cuts = { -HALF + 30 }
	for _, p in ROADS do
		table.insert(cuts, p)
	end
	table.insert(cuts, HALF - 30)
	for _, p in ROADS do
		for i = 1, #cuts - 1 do
			local a, b = cuts[i] + ROAD_W / 2 + 4, cuts[i + 1] - ROAD_W / 2 - 4
			if b > a then
				rect(p - 0.4, a, p + 0.4, b, C.line, L.line)
				rect(a, p - 0.4, b, p + 0.4, C.line, L.line)
			end
		end
	end
	-- зебры у перекрёстков внутренней части
	for _, px in ROADS do
		for _, pz in ROADS do
			if math.abs(px) <= 300 and math.abs(pz) <= 300 then
				for side = -1, 1, 2 do
					local cz = pz + side * (ROAD_W / 2 + 4)
					local cx = px + side * (ROAD_W / 2 + 4)
					for i = -4, 4 do
						local o = i * 2.4
						-- зебра чуть выше жёлтой осевой: на одной высоте они мерцали
						rect(px + o - 0.7, cz - 3, px + o + 0.7, cz + 3, C.white, L.line + 0.5)
						rect(cx - 3, pz + o - 0.7, cx + 3, pz + o + 0.7, C.white, L.line + 0.5)
					end
				end
			end
		end
	end

	--------------------------------------------------------------------
	-- центральный парк
	local rng = Random.new(seed)
	local P0, P1 = -120 + ROAD_W / 2 + WALK_W, 120 - ROAD_W / 2 - WALK_W
	rect(P0, P0, P1, P1, C.park, L.ground + 1.5)
	rect(-3, P0, 3, P1, C.path, L.path)
	rect(P0, -3, P1, 3, C.path, L.path)
	rect(-80, -85, -35, -50, C.water, L.path + 0.5) -- пруд
	table.insert(blockers, { -57.5, -67.5, 25 })

	put("fountain", 0, 0, rng, 1, 0, true)
	put("playground", 60, -62, rng, 1, 0.3, true)
	for _, t in { { -70, 60 }, { -90, 20 }, { 70, 80 }, { 90, 30 }, { -30, 90 }, { 20, -95 }, { -95, -20 }, { 95, -95 }, { -20, -40 }, { 80, 10 } } do
		put("tree", t[1], t[2], rng, nil, nil, true)
	end
	for i = -3, 3 do
		if i ~= 0 then
			put("bench", 8, i * 26, rng, 1, math.pi / 2, true)
			put("bench", i * 26, -8, rng, 1, 0, true)
			put("lamp", -8, i * 26 + 6, rng, 1, 0, true)
			put("lamp", i * 26 + 6, 8, rng, 1, 0, true)
		end
	end
	put("kiosk", 20, -14, rng, 1, 0, true)
	put("carousel", -62, 62, rng, 1, 0, true)
	put("statue", -25, 25, rng, 1, math.pi * 0.75, true)
	put("ferris", 70, 55, rng, 0.95, math.pi * 0.5, true)

	-- пикник (этап 1): большое покрывало и накрытый "стол" по смыслу, как на настоящем пикнике.
	-- Дыра (0.1) стартует в центре, вокруг густо крошки; крупное (корзина, шляпа, плед) это ориентиры,
	-- которые съедаются уже на следующем этапе.
	local sx, sz = City.spawn.X, City.spawn.Y
	local BW, BD, CELL = 12, 9, 1.5
	for ix = -BW / CELL, BW / CELL - 1 do
		for iz = -BD / CELL, BD / CELL - 1 do
			local c = if (ix + iz) % 2 == 0 then C.clothA else C.clothB
			rect(sx + ix * CELL, sz + iz * CELL, sx + (ix + 1) * CELL, sz + (iz + 1) * CELL, c, L.cloth)
		end
	end
	local function at(id, dx, dz, yaw, scale, lift, block)
		local e = put(id, sx + dx, sz + dz, rng, scale, yaw, block)
		if lift then
			e.y = lift
		end
		return e
	end
	local function onTop(id, cx, cz, n, spread, lift)
		for _ = 1, n do
			local a = rng:NextNumber() * math.pi * 2
			local d = math.sqrt(rng:NextNumber()) * spread
			at(id, cx + math.cos(a) * d, cz + math.sin(a) * d, nil, nil, lift)
		end
	end
	-- крупные вещи
	at("basket", -7.5, -5.5, 0.3, 1, nil, true)
	at("baguette", -3.6, -7.4, 1.25, 1, nil, true)
	at("rolledblanket", 8.6, -6.6, 0.12, 1, nil, true)
	at("strawhat", -8.6, 5.6, 0, 1, nil, true)
	at("pitcher", 4.2, -5.4, 0.4, 1, nil, true)
	at("bottle", 6.0, -7.0, 0, 1, nil, true)
	at("bottle", 6.9, -5.4, 1.1, 1, nil, true)
	at("cupstack", 2.5, -7.3, 0, 1, nil, true)
	at("cup", 3.0, -3.8, 0.5, 0.9, nil, true)
	at("cup", 5.6, -3.4, 2.1, 0.9, nil, true)
	at("speaker", 10.6, 1.0, -0.5, 1, nil, true)
	at("book", 9.2, 6.2, 0.55, 1, nil, true)
	at("bouquet", -4.2, 7.4, 2.0, 1, nil, true)
	at("napkin", 1.6, 6.6, 0.3, 1, nil, true)
	for _, j in { { -10.6, -1.4 }, { -10.0, 0.3 }, { -10.9, 1.8 } } do
		at("jar", j[1], j[2], nil, 1, nil, true)
	end
	-- доска с сыром, колбасой и виноградом
	at("board", -3.2, 3.4, 0.15, 1, nil, true)
	at("camembert", -4.0, 3.0, 0.4, 1, 0.15)
	onTop("cheesecube", -2.2, 3.9, 5, 0.6, 0.15)
	onTop("salami", -4.3, 4.2, 5, 0.5, 0.15)
	onTop("grape", -1.9, 2.8, 8, 0.45, 0.15)
	at("knife", -0.6, 5.4, 1.4, 1, nil, true)
	-- доска с курицей и яблоком
	at("board", 3.6, 3.8, -0.2, 1, nil, true)
	onTop("chickenleg", 3.0, 3.6, 3, 0.7, 0.15)
	onTop("applesl", 4.6, 4.2, 4, 0.5, 0.15)
	-- тарелки с выпечкой: круассаны прямо возле старта (дыре сразу есть что есть)
	at("plate", 1.5, 1.0, 0, 1, nil, true)
	onTop("croissant", 1.5, 1.0, 3, 0.35, 0.09)
	at("plate", -6.6, 0.6, 0, 1, nil, true)
	onTop("muffin", -6.9, 0.9, 2, 0.3, 0.09)
	onTop("tartlet", -6.2, 0.2, 2, 0.3, 0.09)
	-- миски с ягодами, пара ягод выкатилась
	at("bowl_straw", 0.6, -4.6, 0, 1, nil, true)
	at("bowl_blue", -2.0, -4.9, 0, 1, nil, true)
	onTop("berry", -1.4, -3.9, 5, 0.5, nil)
	at("strawberry", 1.7, -3.6, 0.4)
	-- фрукты, бутерброды, печенье
	at("pear", 2.4, -2.4, nil, 1, nil, true)
	at("pear", 9.8, -2.6, nil, 1, nil, true)
	at("apple", -5.4, -2.2, nil, 1, nil, true)
	at("sandwich", 7.0, 2.6, 0.6, 1, nil, true)
	at("sandwich", 8.1, 3.6, 2.3, 1, nil, true)
	at("cookie", -0.5, -0.8, 0.3)

	-- крошки только там, где едят: кольцом возле еды, не на ней
	local function spill(id, cx, cz, n, r0, r1)
		for _ = 1, n do
			local a = rng:NextNumber() * math.pi * 2
			local d = r0 + math.sqrt(rng:NextNumber()) * (r1 - r0)
			at(id, cx + math.cos(a) * d, cz + math.sin(a) * d)
		end
	end
	spill("crumb", 1.5, 1.0, 70, 0.85, 2.4) -- от круассанов (у старта)
	spill("crumb", -0.5, -0.8, 30, 0.3, 1.2) -- от печенья
	spill("sugar", 0.3, 0.3, 40, 0.2, 1.6) -- кто-то просыпал сахар прямо у старта
	spill("crumb", -3.6, -7.4, 40, 0.6, 2.2) -- от багета
	spill("cheese", -3.2, 3.4, 16, 1.5, 2.3) -- сыр с доски
	spill("grape", -3.2, 3.4, 3, 1.6, 2.3)
	spill("crumb", -6.6, 0.6, 18, 0.85, 1.8) -- от кексов
	spill("seed", 7.5, 3.1, 24, 0.9, 1.9) -- кунжут с бутербродов
	spill("crumb", 7.5, 3.1, 14, 0.9, 1.9)
	spill("sugar", 4.4, -4.6, 26, 0.9, 2.0) -- у стаканчиков и графина
	spill("sugarcube", 4.4, -4.6, 3, 1.0, 1.8)
	-- муравьиные дорожки между едой: цепочки крошек и муравьёв, ведут игрока от блюда к блюду
	local function trail(ax, az, bx, bz, stepLen, food)
		local dx, dz = bx - ax, bz - az
		local len = math.sqrt(dx * dx + dz * dz)
		local n = math.floor(len / stepLen)
		for i = 1, n - 1 do
			local t = i / n
			local wob = math.sin(i * 1.3) * 0.25
			local x, z = ax + dx * t - dz / len * wob, az + dz * t + dx / len * wob
			if i % 3 == 0 then
				at("ant", x, z, math.atan2(-dx, -dz))
			else
				at(food[(i % #food) + 1], x, z)
			end
		end
	end
	trail(1.5, 1.0, -7.5, -5.5, 0.35, { "crumb", "crumb", "sugar" }) -- круассаны -> корзина
	trail(-3.2, 3.4, 1.5, 1.0, 0.35, { "cheese", "crumb", "seed" }) -- сырная доска -> круассаны
	trail(1.5, 1.0, 4.4, -4.6, 0.35, { "sugar", "crumb", "sugar" }) -- круассаны -> стаканчики
	trail(3.6, 3.8, 7.5, 3.1, 0.4, { "seed", "crumb" }) -- курица -> бутерброды
	trail(-6.6, 0.6, -3.2, 3.4, 0.4, { "crumb", "crumb", "grape" }) -- кексы -> сыр
	trail(-2.0, -4.9, -6.6, 0.6, 0.45, { "berry", "crumb" }) -- черника -> кексы
	-- муравьи пришли с травы к миске клубники
	for i = 0, 22 do
		local t = i / 22
		put("ant", sx + 15 - t * 14 + math.sin(i * 0.9) * 0.4, sz - 13 + t * 8.5, rng, nil, math.rad(-35))
	end
	-- лужайка вокруг пикника (этап 2): природа и пара потерянных вещей, без россыпи еды
	local LAWN = {
		"clover", "clover", "leaf", "leaf", "pebble", "pebble", "ladybug", "beetle", "snail", "mushroom",
		"worm", "bee", "butterfly", "butterfly", "spider", "caterpillar", "flower", "ant", "ant", "marble", "coin", "cap",
	}
	scatterDisc(LAWN, 300, sx, sz, 13, 34, rng)
	scatterDisc({ "napkin", "cup", "apple", "ball", "book" }, 8, sx, sz, 14, 26, rng)

	-- остальной парк: пятна на газоне, клумбы, пучки травы, больше деревьев и кустов
	patches(70, P0, P0, P1, P1, rng, 4, 11)
	for _, f in { { -40, 20 }, { 40, -30 }, { 30, 40 }, { -45, -25 }, { 15, 75 }, { -75, -10 } } do
		flowerbed(f[1], f[2], 4.5, rng)
	end
	scatter({ "tree", "tree", "bush" }, 26, P0, P0, P1, P1, rng)
	scatter({ "tuft", "tuft", "tuft", "flower" }, 420, P0, P0, P1, P1, rng)
	scatter({ "seed", "ant", "ant", "clover", "berry" }, 220, P0, P0, P1, P1, rng)
	scatter(GRASS, 520, P0, P0, P1, P1, rng)
	scatter(PARK, 170, P0, P0, P1, P1, rng)
	scatter({ "bush", "bush", "flower", "cat", "basket" }, 60, P0, P0, P1, P1, rng)
	scatter({ "person", "dog", "person", "bike" }, 24, P0, P0, P1, P1, rng)

	--------------------------------------------------------------------
	-- кварталы
	local lines = { -HALF + 30 }
	for _, p in ROADS do
		table.insert(lines, p)
	end
	table.insert(lines, HALF - 30)

	local function block(bx0, bz0, bx1, bz1)
		local cx, cz = (bx0 + bx1) / 2, (bz0 + bz1) / 2
		local d = math.max(math.abs(cx), math.abs(cz))
		if d < 120 then
			return -- парк
		end
		local brng = Random.new(seed + math.floor(cx) * 7919 + math.floor(cz) * 104729)
		-- внутренняя часть квартала (без дорог и тротуаров)
		local x0 = bx0 + (if bx0 > -HALF + 30 then ROAD_W / 2 + WALK_W else 0)
		local x1 = bx1 - (if bx1 < HALF - 30 then ROAD_W / 2 + WALK_W else 0)
		local z0 = bz0 + (if bz0 > -HALF + 30 then ROAD_W / 2 + WALK_W else 0)
		local z1 = bz1 - (if bz1 < HALF - 30 then ROAD_W / 2 + WALK_W else 0)
		local w, h = x1 - x0, z1 - z0

		if d < 300 then
			-- жилой: 2×2 дома с дворами
			rect(x0, z0, x1, z1, C.yard, L.ground + 1.5)
			patches(10, x0, z0, x1, z1, brng, 4, 9)
			flowerbed(x0 + w * (0.3 + brng:NextNumber() * 0.4), z0 + h * 0.5, 3.5, brng)
			for ix = 0, 1 do
				for iz = 0, 1 do
					local hx = x0 + w * (0.27 + ix * 0.46)
					local hz = z0 + h * (0.27 + iz * 0.46)
					put("house", hx, hz, brng, nil, (brng:NextInteger(0, 3)) * math.pi / 2, true)
				end
			end
			scatter({ "tree" }, 9, x0, z0, x1, z1, brng)
			scatter({ "bush", "bush", "bush", "flower", "cat", "dog", "playground" }, 22, x0, z0, x1, z1, brng)
			scatter({ "tuft", "tuft", "flower" }, 90, x0, z0, x1, z1, brng)
			scatter(YARD, 18, x0, z0, x1, z1, brng)
			scatter(PARK, 60, x0, z0, x1, z1, brng)
			scatter(GRASS, 110, x0, z0, x1, z1, brng)
			scatter(MICRO, 60, x0, z0, x1, z1, brng)
			scatter({ "car", "van" }, 3, x0, z0, x1, z1, brng, true)
		elseif d < 480 then
			-- торговый: асфальт, магазины и многоэтажки
			rect(x0, z0, x1, z1, C.lot, L.ground + 1.5)
			local big = brng:NextNumber()
			if big < 0.2 then
				put("school", cx, cz, brng, 1, 0, true)
			elseif big < 0.4 then
				put("gas", cx, cz, brng, 1, brng:NextInteger(0, 3) * math.pi / 2, true)
			else
				for ix = 0, 1 do
					for iz = 0, 1 do
						local id = if brng:NextNumber() < 0.5 then "shop" else "apartment"
						put(id, x0 + w * (0.27 + ix * 0.46), z0 + h * (0.27 + iz * 0.46), brng, 0.92, brng:NextInteger(0, 3) * math.pi / 2, true)
					end
				end
			end
			scatter(CARS, 10, x0, z0, x1, z1, brng, true)
			scatter({ "tree", "kiosk", "bench", "busstop", "vending", "statue" }, 8, x0, z0, x1, z1, brng)
			scatter(STREET, 30, x0, z0, x1, z1, brng)
			scatter(PARK, 25, x0, z0, x1, z1, brng)
			scatter(GRASS, 40, x0, z0, x1, z1, brng)
			scatter(MICRO, 30, x0, z0, x1, z1, brng)
		else
			-- окраины: одно большое здание или лес
			local edge = math.max(math.abs(bx0), math.abs(bx1), math.abs(bz0), math.abs(bz1)) >= HALF - 30
			local r = brng:NextNumber()
			local big
			if r < 0.08 then
				big = "stadium"
			elseif r < 0.2 then
				big = "mall"
			elseif r < 0.36 then
				big = "factory"
			elseif r < 0.44 then
				big = "watertower"
			elseif r < 0.72 then
				big = "tower"
			end
			if big then
				rect(x0, z0, x1, z1, C.lot, L.ground + 1.5)
				put(big, cx, cz, brng, 0.95, brng:NextInteger(0, 3) * math.pi / 2, true)
				if big == "tower" then
					put("tower", x0 + w * 0.2, z0 + h * 0.2, brng, 0.85, 0, true)
					put("apartment", x1 - w * 0.18, z1 - h * 0.18, brng, 1, 0, true)
				end
				scatter(CARS, 16, x0, z0, x1, z1, brng, true)
				scatter(STREET, 30, x0, z0, x1, z1, brng)
			else
				-- лес
				patches(14, x0, z0, x1, z1, brng, 6, 14)
				scatter({ "tree", "tree", "tree", "bush" }, 60, x0, z0, x1, z1, brng)
				scatter({ "mushroom", "flower", "snail", "leaf", "tuft", "tuft" }, 120, x0, z0, x1, z1, brng)
			end
			if edge then
				scatter({ "tree", "bush" }, 10, x0, z0, x1, z1, brng)
			end
			scatter(GRASS, 60, x0, z0, x1, z1, brng)
			scatter(PARK, 30, x0, z0, x1, z1, brng)
		end
	end

	for i = 1, #lines - 1 do
		for j = 1, #lines - 1 do
			block(lines[i], lines[j], lines[i + 1], lines[j + 1])
		end
	end

	--------------------------------------------------------------------
	-- пляж по краю карты: зонты, мячи, ведёрки, крабы-ракушки
	local bRng = Random.new(seed + 31)
	local BEACH = { "umbrella", "beachball", "bucket", "duck", "sunglasses", "sodacan", "icecream", "watermelon" }
	for _ = 1, 260 do
		local side = bRng:NextInteger(1, 4)
		local t = -HALF + 40 + bRng:NextNumber() * (2 * HALF - 80)
		local d = HALF - 3 - bRng:NextNumber() * 24
		local x, z
		if side == 1 then
			x, z = t, d
		elseif side == 2 then
			x, z = t, -d
		elseif side == 3 then
			x, z = d, t
		else
			x, z = -d, t
		end
		put(BEACH[bRng:NextInteger(1, #BEACH)], x, z, bRng)
	end

	--------------------------------------------------------------------
	-- улицы: фонари, урны, люди на тротуарах, машины на обочине
	local srng = Random.new(seed + 17)
	for _, p in ROADS do
		local walk = ROAD_W / 2 + WALK_W / 2
		for t = -HALF + 50, HALF - 50, 34 do
			local near = false
			for _, q in ROADS do
				if math.abs(t - q) < 22 then
					near = true
				end
			end
			if not near then
				for side = -1, 1, 2 do
					put("lamp", p + side * walk, t, srng, 1, 0, true)
					put("lamp", t, p + side * walk, srng, 1, 0, true)
					local extra = STREET[srng:NextInteger(1, #STREET)]
					put(extra, p + side * walk, t + 12, srng)
					extra = STREET[srng:NextInteger(1, #STREET)]
					put(extra, t + 12, p + side * walk, srng)
				end
			end
		end
	end

	--------------------------------------------------------------------
	-- движение на дорогах: машины едут кругом вокруг каждого квартала по правой полосе (Motion: loop).
	-- За последними перекрёстками дорога идёт до края города: там круг вдоль дороги с разворотом в конце
	local LANE = 6 -- полоса от середины дороги
	local GAP = 110 -- примерно столько studs между машинами одного круга
	local crng = Random.new(seed + 23)
	local function loop(x0: number, z0: number, x1: number, z1: number)
		local len = Motion.loopLength(x0, z0, x1, z1)
		local n = math.max(1, math.floor(len / GAP))
		local ph0 = crng:NextNumber()
		for i = 1, n do
			local e = put(CARS[crng:NextInteger(1, #CARS)], (x0 + x1) / 2, (z0 + z1) / 2, crng, nil, 0)
			e.loop = { x0, z0, x1, z1 }
			e.ph = (ph0 + (i - 1) / n + crng:NextNumber() * 0.25 / n) % 1
		end
	end
	for i = 1, #ROADS - 1 do
		for j = 1, #ROADS - 1 do
			loop(ROADS[i] + LANE, ROADS[j] + LANE, ROADS[i + 1] - LANE, ROADS[j + 1] - LANE)
		end
	end
	local far = HALF - 40
	local last = ROADS[#ROADS]
	for _, p in ROADS do
		-- кончики дорог: от последнего перекрёстка (с запасом, чтобы не задеть его полосы) до края
		local a = last + ROAD_W / 2 + 8
		loop(p - LANE, a, p + LANE, far)
		loop(p - LANE, -far, p + LANE, -a)
		loop(a, p - LANE, far, p + LANE)
		loop(-far, p - LANE, -a, p + LANE)
	end

	return { items = items, statics = statics }
end

return City
