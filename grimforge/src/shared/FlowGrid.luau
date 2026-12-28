--!strict
-- Обход стен для врагов (задача Ск2, Б58): сетка пола и ОДНА общая карта «сколько идти до ближайшего живого игрока».
-- Карта пересчитывается несколько раз в секунду (Update), враг просто смотрит направление в своей клетке (Dir):
-- поиска пути у каждого врага нет. Чистый расчёт без Roblox, гоняется и в Lune.
-- Клетка проходная, если её центр дальше margin от любой стены. Цена шага: 10 прямо, 14 по диагонали
-- (по диагонали только если обе соседние клетки проходные, углы не срезаем). Алгоритм Дейкстры с кольцом вёдер.

export type Rect = { x0: number, z0: number, x1: number, z1: number }

export type Grid = {
	Update: (sources: { { number } }) -> (),
	Dir: (x: number, z: number) -> (number?, number?),
	Cost: (x: number, z: number) -> number?, -- путь до ближайшего игрока в студах (nil: сюда не дойти или карта ещё не считалась)
	Walkable: (x: number, z: number) -> boolean,
	Clear: (x0: number, z0: number, x1: number, z1: number) -> boolean, -- прямой отрезок идёт только по проходным клеткам
	Ready: () -> boolean,
	Stats: () -> { cells: number, free: number, lastCells: number }, -- сколько клеток, проходных, достигнутых в последнем пересчёте
}

local FlowGrid = {}

local INF = math.huge
local STRAIGHT, DIAG = 10, 14
local RING = DIAG + 1

-- rects: стены в мировых координатах; minX..maxZ: границы карты
function FlowGrid.new(
	minX: number,
	minZ: number,
	maxX: number,
	maxZ: number,
	cell: number,
	margin: number,
	rects: { Rect },
	phaseX: number, -- мировая X, где стоит центр какой-нибудь клетки (середина коридора): сетка подгоняется под неё
	phaseZ: number
): Grid
	-- одна лишняя клетка вокруг: край всегда занят, проверки границ не нужны. phase: где по оси стоит центр клетки (mod cell)
	local tx0, tz0 = phaseX - cell / 2, phaseZ - cell / 2
	local ox = minX - cell - ((minX - tx0) % cell)
	local oz = minZ - cell - ((minZ - tz0) % cell)
	local nx = math.ceil((maxX - ox) / cell) + 2
	local nz = math.ceil((maxZ - oz) / cell) + 2
	local total = nx * nz
	local free = table.create(total, true)
	local cost = table.create(total, INF)
	local ready = false
	local lastCells = 0
	for ix = 0, nx - 1 do
		free[ix + 1] = false
		free[(nz - 1) * nx + ix + 1] = false
	end
	for iz = 0, nz - 1 do
		free[iz * nx + 1] = false
		free[iz * nx + nx] = false
	end
	-- вне карты и в стенах (с запасом margin) клетки закрыты
	for iz = 0, nz - 1 do
		for ix = 0, nx - 1 do
			local cx, cz = ox + (ix + 0.5) * cell, oz + (iz + 0.5) * cell
			if cx < minX or cx > maxX or cz < minZ or cz > maxZ then
				free[iz * nx + ix + 1] = false
			end
		end
	end
	for _, r in rects do
		local ix0 = math.max(0, math.floor((r.x0 - margin - ox) / cell))
		local ix1 = math.min(nx - 1, math.floor((r.x1 + margin - ox) / cell))
		local iz0 = math.max(0, math.floor((r.z0 - margin - oz) / cell))
		local iz1 = math.min(nz - 1, math.floor((r.z1 + margin - oz) / cell))
		for iz = iz0, iz1 do
			local cz = oz + (iz + 0.5) * cell
			for ix = ix0, ix1 do
				local cx = ox + (ix + 0.5) * cell
				if cx > r.x0 - margin and cx < r.x1 + margin and cz > r.z0 - margin and cz < r.z1 + margin then
					free[iz * nx + ix + 1] = false
				end
			end
		end
	end
	local freeCount = 0
	for i = 1, total do
		if free[i] then
			freeCount += 1
		end
	end

	-- соседи: смещение индекса, шаг по X и Z, цена
	local OFF = { 1, nx + 1, nx, nx - 1, -1, -nx - 1, -nx, -nx + 1 }
	local DX = { 1, 1, 0, -1, -1, -1, 0, 1 }
	local DZ = { 0, 1, 1, 1, 0, -1, -1, -1 }
	local COST = { STRAIGHT, DIAG, STRAIGHT, DIAG, STRAIGHT, DIAG, STRAIGHT, DIAG }

	local function cellOf(x: number, z: number): number
		local ix = math.clamp(math.floor((x - ox) / cell), 0, nx - 1)
		local iz = math.clamp(math.floor((z - oz) / cell), 0, nz - 1)
		return iz * nx + ix + 1
	end

	-- ближайшая проходная клетка к точке (сама клетка или рядом в пределах 2 клеток)
	local function nearestFree(x: number, z: number): number?
		local c = cellOf(x, z)
		if free[c] then
			return c
		end
		local ix, iz = (c - 1) % nx, (c - 1) // nx
		local best, bestD = nil, INF
		for dz = -2, 2 do
			for dx = -2, 2 do
				local jx, jz = ix + dx, iz + dz
				if jx >= 0 and jx < nx and jz >= 0 and jz < nz then
					local j = jz * nx + jx + 1
					if free[j] then
						local cx, cz = ox + (jx + 0.5) * cell, oz + (jz + 0.5) * cell
						local d = (cx - x) ^ 2 + (cz - z) ^ 2
						if d < bestD then
							best, bestD = j, d
						end
					end
				end
			end
		end
		return best
	end

	-- ведра по цене; в каждом стек индексов
	local buckets: { { number } } = {}
	local sizes = table.create(RING, 0)
	for k = 1, RING do
		buckets[k] = {}
	end

	local grid = {} :: Grid
	function grid.Update(sources)
		for i = 1, total do
			cost[i] = INF
		end
		for k = 1, RING do
			sizes[k] = 0
		end
		local pending = 0
		for _, s in sources do
			local c = nearestFree(s[1], s[2])
			if c and cost[c] ~= 0 then
				cost[c] = 0
				local b = buckets[1]
				sizes[1] += 1
				b[sizes[1]] = c
				pending += 1
			end
		end
		local reached = 0
		local cur = 0
		while pending > 0 do
			local bi = cur % RING + 1
			local b = buckets[bi]
			while sizes[bi] > 0 do
				local idx = b[sizes[bi]]
				sizes[bi] -= 1
				pending -= 1
				if cost[idx] == cur then
					reached += 1
					for k = 1, 8 do
						local j = idx + OFF[k]
						if free[j] then
							local step = COST[k]
							local ok = true
							if step == DIAG then
								-- по диагонали только если обе стороны проходные: соседи по X и по Z
								ok = free[idx + DX[k]] and free[idx + DZ[k] * nx]
							end
							if ok then
								local nc = cur + step
								if nc < cost[j] then
									cost[j] = nc
									local nb = nc % RING + 1
									sizes[nb] += 1
									buckets[nb][sizes[nb]] = j
									pending += 1
								end
							end
						end
					end
				end
			end
			cur += 1
		end
		lastCells = reached
		ready = reached > 0
	end

	function grid.Ready()
		return ready
	end

	function grid.Cost(x, z)
		if not ready then
			return nil
		end
		local c = cost[cellOf(x, z)]
		if c == INF then
			return nil
		end
		return c / STRAIGHT * cell
	end

	function grid.Walkable(x, z)
		return free[cellOf(x, z)]
	end

	function grid.Dir(x, z)
		if not ready then
			return nil, nil
		end
		local idx = cellOf(x, z)
		local c = cost[idx]
		if c == INF then
			-- клетка закрыта (врага прижало к стене): идём к ближайшей проходной с самой малой ценой
			local ix, iz = (idx - 1) % nx, (idx - 1) // nx
			local best, bestC = nil, INF
			for dz = -2, 2 do
				for dx = -2, 2 do
					local jx, jz = ix + dx, iz + dz
					if jx >= 0 and jx < nx and jz >= 0 and jz < nz then
						local jc = cost[jz * nx + jx + 1]
						if jc < bestC then
							best, bestC = { jx, jz }, jc
						end
					end
				end
			end
			if not best then
				return nil, nil
			end
			local tx, tz = ox + (best[1] + 0.5) * cell - x, oz + (best[2] + 0.5) * cell - z
			local len = math.sqrt(tx * tx + tz * tz)
			if len < 1e-3 then
				return nil, nil
			end
			return tx / len, tz / len
		end
		-- к центру соседней клетки с самой малой ценой (по диагонали только мимо проходных углов): цена всегда падает, кругов нет
		local bestK, bestC = 0, c
		for k = 1, 8 do
			local jc = cost[idx + OFF[k]]
			if jc < bestC then
				local okDiag = true
				if COST[k] == DIAG then
					okDiag = free[idx + DX[k]] and free[idx + DZ[k] * nx]
				end
				if okDiag then
					bestK, bestC = k, jc
				end
			end
		end
		if bestK == 0 then
			return nil, nil
		end
		local j = idx + OFF[bestK]
		local jx, jz = (j - 1) % nx, (j - 1) // nx
		local tx, tz = ox + (jx + 0.5) * cell - x, oz + (jz + 0.5) * cell - z
		local len = math.sqrt(tx * tx + tz * tz)
		if len < 1e-3 then
			return nil, nil
		end
		return tx / len, tz / len
	end

	function grid.Clear(x0, z0, x1, z1)
		local dx, dz = x1 - x0, z1 - z0
		local len = math.sqrt(dx * dx + dz * dz)
		local steps = math.max(1, math.ceil(len / (cell * 0.5)))
		for s = 0, steps do
			local t = s / steps
			if not free[cellOf(x0 + dx * t, z0 + dz * t)] then
				return false
			end
		end
		return true
	end

	function grid.Stats()
		return { cells = total, free = freeCount, lastCells = lastCells }
	end

	return grid
end

return FlowGrid
