-- Общий генератор для миров 3-7: земля из прямоугольников + предметы кольцами вокруг старта.
-- def = {
--   ground = { {x0,z0,x1,z1,color,layer}, ... }   статичные плиты
--   patches = { count, minSize, maxSize, colors, layer }  случайные лоскуты (поля, моря, туманности):
--     мягкие пятна с округлым краем, друг на друга не налезают (иначе разные цвета на одном слое мерцают)
--   rivers = { count, width, color, layer }  извилистые реки от края до края (Континент)
--   rings = { {pool = {ids}, count, r0, r1, blockAt}, ... }
--   gap = во сколько раз расстояние между предметами больше их радиусов (1.25 по умолчанию)
--   look = { fog, clock, ambient, outdoor, space }
-- }

local Items = require(script.Parent.Parent.Items)

local Rings = {}

local HALF = 800

function Rings.build(def, seed: number)
	local items, statics, blockers = {}, {}, {}
	local rng = Random.new(seed + (def.seedOffset or 0))

	for _, g in def.ground do
		table.insert(statics, g)
	end
	if def.patches then
		local p = def.patches
		local placed = {} -- {x0, z0, x1, z1}
		for _ = 1, p.count do
			for _try = 1, 6 do
				local rx = (p.minSize + rng:NextNumber() * (p.maxSize - p.minSize)) / 2
				local rz = (p.minSize + rng:NextNumber() * (p.maxSize - p.minSize)) / 2
				local cx = -HALF + rx + rng:NextNumber() * (2 * HALF - 2 * rx)
				local cz = -HALF + rz + rng:NextNumber() * (2 * HALF - 2 * rz)
				local free = true
				for _, b in placed do
					if cx + rx > b[1] and cx - rx < b[3] and cz + rz > b[2] and cz - rz < b[4] then
						free = false
						break
					end
				end
				if free then
					table.insert(placed, { cx - rx, cz - rz, cx + rx, cz + rz })
					local col = p.colors[rng:NextInteger(1, #p.colors)]
					-- крест из трёх прямоугольников одного цвета: край выглядит округлым
					for _, d in { { 1, 0.55 }, { 0.8, 0.8 }, { 0.55, 1 } } do
						table.insert(statics, { cx - rx * d[1], cz - rz * d[2], cx + rx * d[1], cz + rz * d[2], col, p.layer })
					end
					break
				end
			end
		end
	end
	if def.rivers then
		local rv = def.rivers
		for i = 1, rv.count do
			-- река идёт с одного края на другой, плавно виляя; кусками-прямоугольниками внахлёст
			local vertical = i % 2 == 0
			local off = -HALF * 0.7 + rng:NextNumber() * HALF * 1.4
			local phase, amp = rng:NextNumber() * 6, 40 + rng:NextNumber() * 60
			local step = rv.width * 1.2
			for t = -HALF, HALF - step, step do
				local c = off + math.sin(t / 130 + phase) * amp
				local w = rv.width / 2
				if vertical then
					table.insert(statics, { c - w, t, c + w, t + step * 1.4, rv.color, rv.layer })
				else
					table.insert(statics, { t, c - w, t + step * 1.4, c + w, rv.color, rv.layer })
				end
			end
		end
	end

	-- мелочь раскладываем по сетке ячеек: предметы не налезают друг на друга и между ними есть
	-- зазор (GAP), иначе сверху получается каша. Крупные (blockAt) проверяются отдельным списком.
	local GAP = def.gap or 1.25
	local CELL = 16
	local grid = {}
	local function key(cx, cz)
		return cx * 100000 + cz
	end
	local function blocked(x, z, r)
		for _, b in blockers do
			local rr = r + b[3]
			if (x - b[1]) ^ 2 + (z - b[2]) ^ 2 < rr * rr then
				return true
			end
		end
		local reach = r * GAP + 8
		for cx = math.floor((x - reach) / CELL), math.floor((x + reach) / CELL) do
			for cz = math.floor((z - reach) / CELL), math.floor((z + reach) / CELL) do
				local list = grid[key(cx, cz)]
				if list then
					for _, b in list do
						local rr = (r + b[3]) * GAP
						if (x - b[1]) ^ 2 + (z - b[2]) ^ 2 < rr * rr then
							return true
						end
					end
				end
			end
		end
		return false
	end
	local function remember(x, z, r)
		local k = key(math.floor(x / CELL), math.floor(z / CELL))
		grid[k] = grid[k] or {}
		table.insert(grid[k], { x, z, r })
	end
	for _, ring in def.rings do
		for _ = 1, ring.count do
			local id = ring.pool[rng:NextInteger(1, #ring.pool)]
			local kind = Items.byId[id]
			assert(kind, "unknown item " .. id)
			for _try = 1, 8 do
				local a = rng:NextNumber() * math.pi * 2
				local d = ring.r0 + math.sqrt(rng:NextNumber()) * (ring.r1 - ring.r0)
				local x, z = math.cos(a) * d, math.sin(a) * d
				local s = 0.88 + rng:NextNumber() * 0.24
				local r = kind.size * s * 0.5
				if math.abs(x) < HALF - r and math.abs(z) < HALF - r and not blocked(x, z, r) then
					table.insert(items, { id = #items + 1, k = kind.index, x = x, z = z, yaw = rng:NextNumber() * math.pi * 2, s = s })
					if kind.size >= (ring.blockAt or 1e9) then
						table.insert(blockers, { x, z, r })
					else
						remember(x, z, r)
					end
					break
				end
			end
		end
	end
	return { items = items, statics = statics, look = def.look }
end

return Rings
