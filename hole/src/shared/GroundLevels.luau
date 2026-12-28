-- Высоты кусков земли без мерцания (общее решение для всех миров).
-- Куски земли из WorldGen ({x0, z0, x1, z1, цвет, слой}) раньше ставились на высоту своего слоя.
-- Если генератор клал два куска разного цвета с одинаковым слоем внахлёст (дорога и разметка,
-- зебра и линия, пятна в парке), они оказывались на одной высоте и "дрались" (мерцание).
-- Здесь каждому куску считается свой уровень: куски рисуются по порядку (слой, потом порядок в
-- списке), и каждый встаёт строго выше всех уже положенных кусков другого цвета, которые он
-- перекрывает. Куски одного цвета могут лежать вровень: их стык не виден.
-- Результат: r[7] = уровень (0, 1, 2, ...), возвращает самый большой уровень.
local GroundLevels = {}

local GRID = 128 -- клеток сетки по большей стороне карты
local BIG = 64 -- кусок шире стольких клеток проверяем всегда, без сетки

function GroundLevels.compute(statics: { any }): number
	local n = #statics
	if n == 0 then
		return 0
	end
	local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
	for _, r in statics do
		minX, minZ = math.min(minX, r[1]), math.min(minZ, r[2])
		maxX, maxZ = math.max(maxX, r[3]), math.max(maxZ, r[4])
	end
	local cell = math.max(maxX - minX, maxZ - minZ, 1e-6) / GRID

	local order = table.create(n)
	for i = 1, n do
		order[i] = i
	end
	table.sort(order, function(a, b)
		local la, lb = statics[a][6], statics[b][6]
		if la ~= lb then
			return la < lb
		end
		return a < b
	end)

	local cells: { [number]: { any } } = {}
	local big: { any } = {}
	local top = 0
	for _, i in order do
		local r = statics[i]
		local x0, z0, x1, z1 = r[1], r[2], r[3], r[4]
		local cx0, cx1 = math.floor((x0 - minX) / cell), math.floor((x1 - minX) / cell)
		local cz0, cz1 = math.floor((z0 - minZ) / cell), math.floor((z1 - minZ) / cell)
		local lvl = 0
		local function check(q)
			if q[1] < x1 and q[3] > x0 and q[2] < z1 and q[4] > z0 then
				local need = if q[5] == r[5] then q[7] else q[7] + 1
				if need > lvl then
					lvl = need
				end
			end
		end
		for _, q in big do
			check(q)
		end
		local isBig = (cx1 - cx0 + 1) * (cz1 - cz0 + 1) > BIG * BIG
		-- большой кусок: перебираем все уже положенные мелкие (их мало таких случаев)
		if isBig then
			for _, list in cells do
				for _, q in list do
					check(q)
				end
			end
		else
			for cx = cx0, cx1 do
				for cz = cz0, cz1 do
					local list = cells[cx * 100003 + cz]
					if list then
						for _, q in list do
							check(q)
						end
					end
				end
			end
		end
		r[7] = lvl
		top = math.max(top, lvl)
		if isBig then
			table.insert(big, r)
		else
			for cx = cx0, cx1 do
				for cz = cz0, cz1 do
					local k = cx * 100003 + cz
					local list = cells[k]
					if not list then
						list = {}
						cells[k] = list
					end
					table.insert(list, r)
				end
			end
		end
	end
	return top
end

return GroundLevels
