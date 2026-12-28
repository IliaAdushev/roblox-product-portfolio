-- Проверка карты направлений склепа в Lune: lune run tools/flow_check.luau
local Config = require("../src/shared/Config")
local CryptHalls = require("../src/shared/CryptHalls")
local FlowGrid = require("../src/shared/FlowGrid")
local cfg = Config.Crypt
local state = 12345
local function rand(): number
	state = (state * 1103515245 + 12345) % 2147483648
	return state / 2147483648
end
local maze = CryptHalls.Generate(rand, cfg)
local rects = CryptHalls.All(maze)
local F = cfg.Flow
local grid = FlowGrid.new(0, 0, maze.size, maze.size, F.Cell, F.Margin, rects, F.Cell / 2, F.Cell / 2)
print("ячеек", grid.Stats().cells, "проходных", grid.Stats().free)
local mid = maze.size / 2
local t = os.clock()
for _ = 1, 20 do
	grid.Update({ { mid, mid } })
end
print("пересчёт мс", (os.clock() - t) / 20 * 1000, "достигнуто", grid.Stats().lastCells)
-- каждая проходная клетка достижима, и идя по направлениям, доходим до источника
local fail, maxLen, n = 0, 0, 0
local x0, z0 = 0, 0
for z = 3, maze.size - 3, 5 do
	for x = 3, maze.size - 3, 5 do
		if grid.Walkable(x, z) then
			n += 1
			local px, pz = x + 0.0, z + 0.0
			local steps = 0
			while steps < 4000 do
				local d = grid.Cost(px, pz)
				if not d then
					break
				end
				if d < 3 then
					break
				end
				local dx, dz = grid.Dir(px, pz)
				if not dx then
					break
				end
				px += dx * 1
				pz += dz * 1
				steps += 1
			end
			maxLen = math.max(maxLen, steps)
			local d = grid.Cost(px, pz)
			if not d or d >= 3 then
				fail += 1
				if fail <= 6 then
					print("  не дошёл: старт", x, z, "конец", math.floor(px), math.floor(pz), "ходов", steps, "цена", d, "проходная", grid.Walkable(px, pz))
				end
			end
		end
	end
end
print("проверено точек", n, "не дошли", fail, "самый длинный путь, шагов по 1 студу", maxLen)
