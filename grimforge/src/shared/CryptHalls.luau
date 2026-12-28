--!strict
-- Склеп (задача Ск2, этап 1c, Б60-Б62): чистый расчёт карты «9 залов», без Roblox. Тот же код гоняется в Lune на 20 сидах.
-- Сетка залов 3 на 3. Между залами толстые стены (Thick), по краю тонкие (Wall). Каждая из 12 линий между залами:
-- обрушена совсем (лежат обломки), или в ней 2-3 проёма (30-40), или один туннель (ширина 18-20, длина = толщина
-- стены, через каждые ArchStep студов арка без сплошного потолка). Внутри зала 2-3 вида вещей (колонны, саркофаги,
-- надгробия, статуи, кости, завалы, жаровни, решётки и клетки) и в части залов мавзолей. Вещи это серые формы своего
-- силуэта, у каждого вида своё имя (kind = имя модели в ReplicatedStorage/Models/Crypt), этап 2 заменит их моделями.
-- Не больше Fill.MaxShare пола в зале, между вещами и стенами свободно не меньше Fill.Gap, середина стартового зала свободна.
-- Все размеры чётные (для проверки по картинке пола в 2 студа). Координаты местные: от 0 до size по X и Z. Числа: Config.Crypt.

export type Rect = { x0: number, z0: number, x1: number, z1: number, h: number, kind: string, y0: number? }

export type Thing = { Size: { number }, Height: number, Tall: boolean? } -- Size: X и Z при повороте 0

export type Cfg = {
	Hall: number,
	Wall: number,
	Thick: number,
	WallHeight: number,
	Openings: { Min: number, Max: number, Width: { number }, MinPiece: number },
	Tunnels: { Count: { number }, Width: { number }, ArchStep: number, ArchThick: number, ArchHeight: number },
	Collapsed: { Min: number, Max: number },
	Things: { [string]: Thing },
	Fill: {
		Gap: number,
		MaxShare: number,
		StartClear: number,
		ThemesPerHall: { number },
		Themes: { string },
		MausoleumChance: number,
		Columns: { Whole: number, Broken: number, Rows: { number }, Step: number, RingCount: number, RingRadius: number },
		Sarcophagi: { Rows: { number }, PerRow: { number }, OpenShare: number },
		Graves: { Count: { number } },
		Guards: { Count: number, Radius: number },
		Bones: { Count: { number } },
		Rubble: { Count: { number } },
		Braziers: { Offset: number },
		Cages: { Cages: { number }, Grates: { number } },
	},
	Check: { PassWidth: number },
	Joints: { Size: number, Corner: number },
}

export type Opening = { vertical: boolean, k: number, seg: number, a0: number, a1: number, tunnel: boolean }

export type Joint = { k: number, l: number, sx: number, sz: number, size: number } -- стык k,l (толстые стены сходятся), угол (sx, sz): квадрат size на size во внутреннем углу

export type Layout = {
	size: number,
	pitch: number, -- шаг залов: зал + толстая стена
	walls: { Rect }, -- стены
	props: { Rect }, -- вещи и обломки
	arches: { Rect }, -- арки туннелей (над проходом, ходить не мешают, в карту направлений не входят)
	openings: { Opening }, -- проёмы и туннели; a0..a1 вдоль линии
	collapsed: { { vertical: boolean, k: number, seg: number } },
	fills: { string }, -- виды вещей в каждом зале (номер зала j * 3 + i + 1)
	start: { x: number, z: number },
	joints: { Joint }, -- квадраты в 4 внутренних углах каждого стыка стен: сверху стык ровный квадрат, а не плюс
}

local CryptHalls = {}

local function dist(a: Rect, b: Rect): number
	local dx = math.max(a.x0 - b.x1, b.x0 - a.x1, 0)
	local dz = math.max(a.z0 - b.z1, b.z0 - a.z1, 0)
	return math.sqrt(dx * dx + dz * dz)
end

function CryptHalls.Generate(rand: () -> number, cfg: Cfg): Layout
	local H, W, T = cfg.Hall, cfg.Wall, cfg.Thick
	local P = H + T
	local size = 3 * H + 2 * T + 2 * W
	local function randInt(lo: number, hi: number): number
		return lo + math.floor(rand() * (hi - lo + 1))
	end
	local function even(lo: number, hi: number): number
		return 2 * randInt(math.ceil(lo / 2), math.floor(hi / 2))
	end
	local function hallAt(i: number): number -- начало зала i (0..2) по оси
		return W + i * P
	end
	local function lineAt(k: number): number -- начало толстой стены k (1..2)
		return W + k * P - T
	end
	local layout: Layout = {
		size = size,
		pitch = P,
		walls = {},
		props = {},
		arches = {},
		openings = {},
		collapsed = {},
		fills = {},
		start = { x = size / 2, z = size / 2 },
		joints = {},
	}
	local walls, props = layout.walls, layout.props
	local WH = cfg.WallHeight
	local function wall(x0: number, z0: number, x1: number, z1: number)
		if x1 - x0 < 0.01 or z1 - z0 < 0.01 then
			return
		end
		table.insert(walls, { x0 = x0, z0 = z0, x1 = x1, z1 = z1, h = WH, kind = "Wall" })
	end

	-- край карты и узлы, где толстые линии пересекаются (всегда стоят)
	wall(0, 0, size, W)
	wall(0, size - W, size, size)
	wall(0, W, W, size - W)
	wall(size - W, W, size, size - W)
	for k = 1, 2 do
		for l = 1, 2 do
			wall(lineAt(k), lineAt(l), lineAt(k) + T, lineAt(l) + T)
		end
	end
	-- 12 линий между залами. Часть обрушена, часть туннели, остальные с проёмами
	local segs = {}
	for k = 1, 2 do
		for s = 0, 2 do
			table.insert(segs, { vertical = true, k = k, seg = s })
			table.insert(segs, { vertical = false, k = k, seg = s })
		end
	end
	for i = #segs, 2, -1 do
		local r = randInt(1, i)
		segs[i], segs[r] = segs[r], segs[i]
	end
	local nCollapsed = randInt(cfg.Collapsed.Min, cfg.Collapsed.Max)
	local nTunnels = randInt(cfg.Tunnels.Count[1], cfg.Tunnels.Count[2])
	local O, TU = cfg.Openings, cfg.Tunnels
	-- Ск2 2b: на каждом стыке 4 линий одна линия (а с шансом Joints.Corner ещё соседняя) начинается сразу с проёма или
	-- туннеля вплотную к стыку, тогда стык это Т или Г, а не крест. Обрушенная линия у стыка тоже считается свободной рукой.
	local function segKey(vertical: boolean, k: number, seg: number): string
		return (if vertical then "v" else "h") .. k .. "_" .. seg
	end
	local kindOf: { [string]: string } = {}
	for idx, sg in segs do
		kindOf[segKey(sg.vertical, sg.k, sg.seg)] = if idx <= nCollapsed then "collapsed" elseif idx <= nCollapsed + nTunnels then "tunnel" else "open"
	end
	local flush: { [string]: { low: boolean, high: boolean } } = {}
	for key in kindOf do
		flush[key] = { low = false, high = false }
	end
	-- руки стыка (k, l) по кругу: вверх, вправо, вниз, влево. Рука это конец линии у стыка
	local function arms(k: number, l: number): { { key: string, high: boolean } }
		return {
			{ key = segKey(true, k, l - 1), high = true },
			{ key = segKey(false, l, k), high = false },
			{ key = segKey(true, k, l), high = false },
			{ key = segKey(false, l, k - 1), high = true },
		}
	end
	local function armOpen(a: { key: string, high: boolean }): boolean
		return kindOf[a.key] == "collapsed" or flush[a.key][if a.high then "high" else "low"]
	end
	local function canFlush(a: { key: string, high: boolean }): boolean
		if kindOf[a.key] == "collapsed" or armOpen(a) then
			return false
		end
		-- туннель не может начинаться вплотную к обоим концам сразу
		if kindOf[a.key] == "tunnel" and flush[a.key][if a.high then "low" else "high"] then
			return false
		end
		return true
	end
	for k = 1, 2 do
		for l = 1, 2 do
			local ar = arms(k, l)
			local solid = 0
			for _, a in ar do
				if not armOpen(a) then
					solid += 1
				end
			end
			if solid == 4 then
				local pick = {}
				for n, a in ar do
					if canFlush(a) then
						table.insert(pick, n)
					end
				end
				if #pick > 0 then
					local n = pick[randInt(1, #pick)]
					flush[ar[n].key][if ar[n].high then "high" else "low"] = true
					if rand() < cfg.Joints.Corner then -- Г: ещё и соседняя рука
						local nb = { (n % 4) + 1, ((n + 2) % 4) + 1 }
						local m = nb[randInt(1, 2)]
						if canFlush(ar[m]) then
							flush[ar[m].key][if ar[m].high then "high" else "low"] = true
						end
					end
				end
			end
		end
	end
	local function lineRect(vertical: boolean, k: number, a: number, b: number): (number, number, number, number)
		if vertical then
			return lineAt(k), a, lineAt(k) + T, b
		end
		return a, lineAt(k), b, lineAt(k) + T
	end
	for idx, sg in segs do
		local a0 = hallAt(sg.seg) -- вдоль линии зал занимает [a0, a0 + H]
		if idx <= nCollapsed then
			table.insert(layout.collapsed, sg)
		elseif idx <= nCollapsed + nTunnels then
			local w = even(TU.Width[1], TU.Width[2])
			local fl = flush[segKey(sg.vertical, sg.k, sg.seg)]
			local left = even(O.MinPiece, H - w - O.MinPiece)
			if fl.low then
				left = 0
			elseif fl.high then
				left = H - w
			end
			local t0, t1 = a0 + left, a0 + left + w
			local x0, z0, x1, z1 = lineRect(sg.vertical, sg.k, a0, t0)
			wall(x0, z0, x1, z1)
			x0, z0, x1, z1 = lineRect(sg.vertical, sg.k, t1, a0 + H)
			wall(x0, z0, x1, z1)
			table.insert(layout.openings, { vertical = sg.vertical, k = sg.k, seg = sg.seg, a0 = t0, a1 = t1, tunnel = true })
			-- арки через каждые ArchStep студов вдоль туннеля
			local n = T // TU.ArchStep
			for a = 0, n - 1 do
				local c = lineAt(sg.k) + a * TU.ArchStep + TU.ArchStep / 2
				local lo, hi = c - TU.ArchThick / 2, c + TU.ArchThick / 2
				local arch: Rect = if sg.vertical
					then { x0 = lo, z0 = t0, x1 = hi, z1 = t1, h = WH - TU.ArchHeight, y0 = TU.ArchHeight, kind = "Arch" }
					else { x0 = t0, z0 = lo, x1 = t1, z1 = hi, h = WH - TU.ArchHeight, y0 = TU.ArchHeight, kind = "Arch" }
				table.insert(layout.arches, arch)
			end
		else
			local n = randInt(O.Min, O.Max)
			local widths = {}
			local sum = 0
			for i = 1, n do
				widths[i] = even(O.Width[1], O.Width[2])
				sum += widths[i]
			end
			local fl = flush[segKey(sg.vertical, sg.k, sg.seg)]
			local function reserved(count: number): number
				local r = 0
				for i = 1, count + 1 do
					r += if (i == 1 and fl.low) or (i == count + 1 and fl.high) then 0 else O.MinPiece
				end
				return r
			end
			local free = H - sum - reserved(n)
			if free < 0 then
				n = O.Min
				widths = { O.Width[1], O.Width[1] }
				sum = widths[1] + widths[2]
				free = H - sum - reserved(n)
			end
			local cuts = {}
			for i = 1, n + 1 do
				cuts[i] = if (i == 1 and fl.low) or (i == n + 1 and fl.high) then 0 else O.MinPiece
			end
			for _ = 1, free // 2 do
				local pick = randInt(1, n + 1)
				if not ((pick == 1 and fl.low) or (pick == n + 1 and fl.high)) then
					cuts[pick] += 2
				else
					cuts[randInt(2, n)] += 2 -- вплотную к стыку кусок стены остаётся нулевым
				end
			end
			local at = a0
			for i = 1, n + 1 do
				local piece = cuts[i]
				local x0, z0, x1, z1 = lineRect(sg.vertical, sg.k, at, at + piece)
				wall(x0, z0, x1, z1)
				at += piece
				if i <= n then
					table.insert(layout.openings, { vertical = sg.vertical, k = sg.k, seg = sg.seg, a0 = at, a1 = at + widths[i], tunnel = false })
					at += widths[i]
				end
			end
		end
	end

	-- Ск2 2b: во внутренних углах каждого стыка квадраты Joints.Size, чтобы стык сверху был ровным блоком. В угол, рядом с
	-- которым одна из двух рук у стыка свободна (обрушена или с проёмом вплотную), квадрат не ставим
	local JS = cfg.Joints.Size
	for k = 1, 2 do
		for l = 1, 2 do
			local nx0, nz0 = lineAt(k), lineAt(l)
			for _, sx in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local i = if sx > 0 then k else k - 1 -- зал по X рядом с углом
					local j = if sz > 0 then l else l - 1 -- зал по Z рядом с углом
					local hKey, vKey = segKey(false, l, i), segKey(true, k, j)
					local hOpen = kindOf[hKey] == "collapsed" or flush[hKey][if sx > 0 then "low" else "high"]
					local vOpen = kindOf[vKey] == "collapsed" or flush[vKey][if sz > 0 then "low" else "high"]
					if not hOpen and not vOpen then
						local cx = if sx > 0 then nx0 + T else nx0
						local cz = if sz > 0 then nz0 + T else nz0
						wall(math.min(cx, cx + sx * JS), math.min(cz, cz + sz * JS), math.max(cx, cx + sx * JS), math.max(cz, cz + sz * JS))
						table.insert(layout.joints, { k = k, l = l, sx = sx, sz = sz, size = JS })
					end
				end
			end
		end
	end

	-- вещи
	local F = cfg.Fill
	local TH = cfg.Things
	local cx0, cz0 = size / 2, size / 2
	local function make(kind: string, cx: number, cz: number, swap: boolean): Rect
		local t = TH[kind]
		local sx, sz = t.Size[1], t.Size[2]
		if swap then
			sx, sz = sz, sx
		end
		local x0, z0 = 2 * math.floor((cx - sx / 2) / 2), 2 * math.floor((cz - sz / 2) / 2)
		return { x0 = x0, z0 = z0, x1 = x0 + sx, z1 = z0 + sz, h = t.Height, kind = kind }
	end
	for j = 0, 2 do
		for i = 0, 2 do
			local hx0, hz0 = hallAt(i), hallAt(j)
			local isStart = i == 1 and j == 1
			local used = 0
			local cap = H * H * F.MaxShare
			local function ok(r: Rect): boolean
				if r.x0 < hx0 + F.Gap or r.z0 < hz0 + F.Gap or r.x1 > hx0 + H - F.Gap or r.z1 > hz0 + H - F.Gap then
					return false
				end
				if used + (r.x1 - r.x0) * (r.z1 - r.z0) > cap then
					return false
				end
				if isStart then
					local nx = math.clamp(cx0, r.x0, r.x1)
					local nz = math.clamp(cz0, r.z0, r.z1)
					if (nx - cx0) ^ 2 + (nz - cz0) ^ 2 < F.StartClear ^ 2 then
						return false
					end
				end
				for _, q in props do
					if dist(r, q) < F.Gap then
						return false
					end
				end
				for _, wl in walls do
					if dist(r, wl) < F.Gap then
						return false
					end
				end
				return true
			end
			local function add(r: Rect): boolean
				if ok(r) then
					table.insert(props, r)
					used += (r.x1 - r.x0) * (r.z1 - r.z0)
					return true
				end
				return false
			end
			local function place(kind: string, cx: number, cz: number, swap: boolean?): boolean
				return add(make(kind, cx, cz, swap == true))
			end
			local function scatter(kind: string, count: number)
				for _ = 1, count * 6 do
					if count <= 0 then
						break
					end
					local cx = even(hx0 + F.Gap + 4, hx0 + H - F.Gap - 4)
					local cz = even(hz0 + F.Gap + 4, hz0 + H - F.Gap - 4)
					if place(kind, cx, cz, rand() < 0.5) then
						count -= 1
					end
				end
			end
			local mx, mz = hx0 + H / 2, hz0 + H / 2
			local themes: { string } = {}
			local pool = table.clone(F.Themes)
			local nThemes = randInt(F.ThemesPerHall[1], F.ThemesPerHall[2])
			local hasMaus = not isStart and rand() < F.MausoleumChance
			if hasMaus then
				place("Mausoleum", mx, mz, rand() < 0.5)
				nThemes -= 1
				table.insert(themes, "Mausoleum")
			end
			for _ = 1, nThemes do
				local pick = table.remove(pool, randInt(1, #pool)) :: string
				table.insert(themes, pick)
			end
			for _, th in themes do
				if th == "Columns" then
					local C = F.Columns
					local function column(x: number, z: number)
						local u = rand()
						if u < C.Whole then
							place("Column", x, z)
						elseif u < C.Whole + C.Broken then
							place("ColumnBroken", x, z)
						else
							place("ColumnFallen", x, z, rand() < 0.5)
						end
					end
					if rand() < 0.5 then
						local rows = randInt(C.Rows[1], C.Rows[2])
						local alongX = rand() < 0.5
						local span = H - 2 * (F.Gap + 8)
						for r = 1, rows do
							local o = 2 * math.floor((-span / 2 + span * (r - 0.5) / rows) / 2)
							for c = 0, span // C.Step do
								local t = 2 * math.floor((-span / 2 + c * C.Step) / 2)
								if alongX then
									column(mx + t, mz + o)
								else
									column(mx + o, mz + t)
								end
							end
						end
					else
						for c = 0, C.RingCount - 1 do
							local a = 2 * math.pi * c / C.RingCount
							column(mx + 2 * math.floor(math.cos(a) * C.RingRadius / 2), mz + 2 * math.floor(math.sin(a) * C.RingRadius / 2))
						end
					end
				elseif th == "Sarcophagi" then
					local S = F.Sarcophagi
					local sw, sl = TH.Sarcophagus.Size[1], TH.Sarcophagus.Size[2]
					for _ = 1, randInt(S.Rows[1], S.Rows[2]) do
						local n = randInt(S.PerRow[1], S.PerRow[2])
						local rw = n * sw + (n - 1) * F.Gap
						for _ = 1, 20 do
							local x = even(hx0 + F.Gap, hx0 + H - F.Gap - rw)
							local z = even(hz0 + F.Gap, hz0 + H - F.Gap - sl)
							local before, usedBefore = #props, used
							local all = true
							for t = 0, n - 1 do
								local kind = if rand() < S.OpenShare then "SarcophagusOpen" else "Sarcophagus"
								all = place(kind, x + t * (sw + F.Gap) + sw / 2, z + sl / 2) and all
							end
							if all then
								break
							end
							while #props > before do
								table.remove(props)
							end
							used = usedBefore
						end
					end
				elseif th == "Graves" then
					for _ = 1, randInt(F.Graves.Count[1], F.Graves.Count[2]) do
						scatter(if rand() < 0.5 then "GraveSlab" else "Gravestone", 1)
					end
				elseif th == "Guards" then
					for c = 0, F.Guards.Count - 1 do
						local a = 2 * math.pi * (c + 0.5) / F.Guards.Count
						place("Guardian", mx + 2 * math.floor(math.cos(a) * F.Guards.Radius / 2), mz + 2 * math.floor(math.sin(a) * F.Guards.Radius / 2))
					end
				elseif th == "Bones" then
					scatter("SkullPile", randInt(F.Bones.Count[1], F.Bones.Count[2]))
				elseif th == "Rubble" then
					scatter("RubblePile", randInt(F.Rubble.Count[1], F.Rubble.Count[2]))
				elseif th == "Braziers" then
					local o = F.Braziers.Offset
					for _, c in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
						place("Brazier", mx + c[1] * (H / 2 - o), mz + c[2] * (H / 2 - o))
					end
				elseif th == "Cages" then
					for _ = 1, randInt(F.Cages.Cages[1], F.Cages.Cages[2]) + randInt(F.Cages.Grates[1], F.Cages.Grates[2]) do
						local kind = if rand() < 0.5 then "Cage" else "Grate"
						local t = TH[kind]
						local side = randInt(1, 4)
						local along = even(F.Gap + 10, H - F.Gap - 10)
						local sx, sz = t.Size[1], t.Size[2]
						if side <= 2 then -- у стены вдоль X: длинная сторона вдоль стены
							local cz = if side == 1 then hz0 + F.Gap + sz / 2 else hz0 + H - F.Gap - sz / 2
							place(kind, hx0 + along, cz)
						else
							local cx = if side == 3 then hx0 + F.Gap + sz / 2 else hx0 + H - F.Gap - sz / 2
							place(kind, cx, hz0 + along, true)
						end
						_ = sx
					end
				end
			end
			table.insert(layout.fills, table.concat(themes, ","))
		end
	end

	-- обрушенные стены: обломки на линии, не ближе Gap друг к другу и к стенам
	local rs = TH.RubblePile.Size[1]
	for _, sg in layout.collapsed do
		local a0 = hallAt(sg.seg)
		for _ = 1, 40 do
			local along = even(a0 + F.Gap, a0 + H - F.Gap - rs)
			local across = even(lineAt(sg.k) + 4, lineAt(sg.k) + T - 4 - rs)
			local cxx, czz
			if sg.vertical then
				cxx, czz = across + rs / 2, along + rs / 2
			else
				cxx, czz = along + rs / 2, across + rs / 2
			end
			local r = make("RubblePile", cxx, czz, false)
			local good = true
			for _, q in props do
				if dist(r, q) < F.Gap then
					good = false
					break
				end
			end
			if good then
				for _, wl in walls do
					if dist(r, wl) < F.Gap then
						good = false
						break
					end
				end
			end
			if good then
				table.insert(props, r)
			end
		end
	end
	return layout
end

-- все твёрдые бруски (стены и вещи); арки не входят, под ними ходят
function CryptHalls.All(layout: Layout): { Rect }
	local all = {}
	for _, r in layout.walls do
		table.insert(all, r)
	end
	for _, r in layout.props do
		table.insert(all, r)
	end
	return all
end

export type Report = {
	size: number,
	openingsOk: boolean, -- у каждой линии 2-3 проёма шириной в пределах, обрушенных 2-4
	collapsed: number,
	minGap: number, -- наименьший просвет между препятствием и чем угодно (студов)
	maxShare: number, -- наибольшая доля пола под препятствиями в зале
	startClear: boolean, -- середина стартового зала свободна
	thin: number, -- свободных точек, куда не влезает квадрат Fill.Gap-2 на такой же (узкие щели)
	fitConnected: boolean, -- квадрат 10 на 10 проезжает из середины в любое место
	twoPaths: boolean, -- без любого одного проёма, туннеля или целой линии всё остаётся связным
	tunnels: number,
	tunnelsOk: boolean, -- туннелей в пределах, ширина, арки через ArchStep, в линии с туннелем он один
	minExits: number, -- наименьшее число выходов у зала
	halls: number,
}

-- проверка кодом. Картинка пола по 2 студа
function CryptHalls.Check(layout: Layout, cfg: Cfg, passWidth: number): Report
	local size, P, W, H, T = layout.size, layout.pitch, cfg.Wall, cfg.Hall, cfg.Thick
	local O, TU = cfg.Openings, cfg.Tunnels
	local function lineAt(k: number): number
		return W + k * P - T
	end
	local openingsOk = true
	local tunnelsOk = true
	local nTunnels = 0
	local perSeg: { [string]: number } = {}
	local tunnelSeg: { [string]: boolean } = {}
	for _, o in layout.openings do
		local w = o.a1 - o.a0
		local key = (if o.vertical then "v" else "h") .. o.k .. "_" .. o.seg
		perSeg[key] = (perSeg[key] or 0) + 1
		if o.tunnel then
			nTunnels += 1
			tunnelSeg[key] = true
			if w < TU.Width[1] or w > TU.Width[2] then
				tunnelsOk = false
			end
		elseif w < O.Width[1] or w > O.Width[2] then
			openingsOk = false
		end
	end
	for key, n in perSeg do
		if tunnelSeg[key] then
			if n ~= 1 then
				tunnelsOk = false
			end
		elseif n < O.Min or n > O.Max then
			openingsOk = false
		end
	end
	if nTunnels < TU.Count[1] or nTunnels > TU.Count[2] then
		tunnelsOk = false
	end
	if #layout.arches ~= nTunnels * (T // TU.ArchStep) then
		tunnelsOk = false
	end
	if #layout.collapsed < cfg.Collapsed.Min or #layout.collapsed > cfg.Collapsed.Max then
		openingsOk = false
	end
	if #layout.openings == 0 then
		openingsOk = false
	end
	-- у каждого зала не меньше двух выходов (линий с проёмом, туннелем или обрушенных)
	local passable: { [string]: boolean } = {}
	for key in perSeg do
		passable[key] = true
	end
	for _, c in layout.collapsed do
		passable[(if c.vertical then "v" else "h") .. c.k .. "_" .. c.seg] = true
	end
	local minExits = 4
	for j = 0, 2 do
		for i = 0, 2 do
			local n = 0
			-- вертикальные линии k = i и i + 1 (между залами по X), в ряду j; горизонтальные k = j и j + 1, в колонке i
			for _, k in { i, i + 1 } do
				if k >= 1 and k <= 2 and passable["v" .. k .. "_" .. j] then
					n += 1
				end
			end
			for _, k in { j, j + 1 } do
				if k >= 1 and k <= 2 and passable["h" .. k .. "_" .. i] then
					n += 1
				end
			end
			minExits = math.min(minExits, n)
		end
	end
	-- зазоры между препятствиями и всем остальным
	local minGap = math.huge
	local all = CryptHalls.All(layout)
	for _, p in layout.props do
		for _, q in all do
			if p ~= q then
				minGap = math.min(minGap, dist(p, q))
			end
		end
	end
	-- доля пола под препятствиями (по залам) и свободная середина
	local maxShare = 0
	for j = 0, 2 do
		for i = 0, 2 do
			local hx0, hz0 = W + i * P, W + j * P
			local used = 0
			for _, p in layout.props do
				if p.x0 >= hx0 and p.x1 <= hx0 + H and p.z0 >= hz0 and p.z1 <= hz0 + H then
					used += (p.x1 - p.x0) * (p.z1 - p.z0)
				end
			end
			maxShare = math.max(maxShare, used / (H * H))
		end
	end
	local startClear = true
	for _, p in layout.props do
		local nx = math.clamp(layout.start.x, p.x0, p.x1)
		local nz = math.clamp(layout.start.z, p.z0, p.z1)
		if (nx - layout.start.x) ^ 2 + (nz - layout.start.z) ^ 2 < cfg.Fill.StartClear ^ 2 - 1e-6 then
			startClear = false
		end
	end

	-- картинка пола: клетка 2 на 2, занята, если в ней стена или препятствие
	local cell = 2
	local n = size // cell
	local function rasterize(extra: { Rect }?): { number }
		local free = table.create(n * n, 1)
		local function block(r: Rect)
			for z = r.z0 // cell, r.z1 // cell - 1 do
				for x = r.x0 // cell, r.x1 // cell - 1 do
					free[z * n + x + 1] = 0
				end
			end
		end
		for _, r in all do
			block(r)
		end
		if extra then
			for _, r in extra do
				block(r)
			end
		end
		return free
	end
	local fitSize = passWidth // cell
	local function analyse(free: { number }): (number, number, number)
		-- возвращает: сколько положений квадрата влезает, сколько из них достижимо из середины, сколько свободных клеток не покрыто
		local W1 = n + 1
		local pre = table.create(W1 * W1, 0)
		for z = 1, n do
			local row = 0
			for x = 1, n do
				row += free[(z - 1) * n + x]
				pre[z * W1 + x + 1] = pre[(z - 1) * W1 + x + 1] + row
			end
		end
		local fn = n - fitSize + 1
		local fit = table.create(fn * fn, 0)
		local fitCount = 0
		for z = 0, fn - 1 do
			for x = 0, fn - 1 do
				local s = pre[(z + fitSize) * W1 + x + fitSize + 1] - pre[z * W1 + x + fitSize + 1] - pre[(z + fitSize) * W1 + x + 1] + pre[z * W1 + x + 1]
				if s == fitSize * fitSize then
					fit[z * fn + x + 1] = 1
					fitCount += 1
				end
			end
		end
		-- заливка положений от середины карты
		local sx = (size // 2) // cell - fitSize // 2
		local seen = {}
		local stack = { sx * fn + sx + 1 }
		seen[stack[1]] = true
		local reached = 0
		while #stack > 0 do
			local k = table.remove(stack) :: number
			reached += 1
			local x, z = (k - 1) % fn, (k - 1) // fn
			for d = 1, 4 do
				local nx2 = x + (if d == 1 then 1 elseif d == 3 then -1 else 0)
				local nz2 = z + (if d == 2 then 1 elseif d == 4 then -1 else 0)
				if nx2 >= 0 and nx2 < fn and nz2 >= 0 and nz2 < fn then
					local nk = nz2 * fn + nx2 + 1
					if fit[nk] == 1 and not seen[nk] then
						seen[nk] = true
						table.insert(stack, nk)
					end
				end
			end
		end
		-- свободные клетки, не лежащие ни в одном влезающем квадрате (узкие щели)
		local pf = table.create((fn + 1) * (fn + 1), 0)
		local F1 = fn + 1
		for z = 1, fn do
			local row = 0
			for x = 1, fn do
				row += fit[(z - 1) * fn + x]
				pf[z * F1 + x + 1] = pf[(z - 1) * F1 + x + 1] + row
			end
		end
		local thin = 0
		for z = 0, n - 1 do
			for x = 0, n - 1 do
				if free[z * n + x + 1] == 1 then
					local x0, x1 = math.max(0, x - fitSize + 1), math.min(fn - 1, x)
					local z0, z1 = math.max(0, z - fitSize + 1), math.min(fn - 1, z)
					local has = false
					if x0 <= x1 and z0 <= z1 then
						has = pf[(z1 + 1) * F1 + x1 + 2] - pf[z0 * F1 + x1 + 2] - pf[(z1 + 1) * F1 + x0 + 1] + pf[z0 * F1 + x0 + 1] > 0
					end
					if not has then
						thin += 1
					end
				end
			end
		end
		return fitCount, reached, thin
	end
	local fitCount, reached, thin = analyse(rasterize(nil))
	local fitConnected = fitCount == reached
	-- два пути: закрываем по очереди каждый проём и туннель, потом каждую из 12 линий целиком: всё остаётся связным
	local twoPaths = true
	local function plugCheck(plug: Rect): boolean
		local fc, rc = analyse(rasterize({ plug }))
		return fc == rc
	end
	for _, o in layout.openings do
		local plug: Rect = if o.vertical
			then { x0 = lineAt(o.k), z0 = o.a0, x1 = lineAt(o.k) + T, z1 = o.a1, h = 0, kind = "Plug" }
			else { x0 = o.a0, z0 = lineAt(o.k), x1 = o.a1, z1 = lineAt(o.k) + T, h = 0, kind = "Plug" }
		if not plugCheck(plug) then
			twoPaths = false
			break
		end
	end
	if twoPaths then
		for k = 1, 2 do
			for s = 0, 2 do
				local a0 = W + s * P
				for _, vertical in { true, false } do
					local plug: Rect = if vertical
						then { x0 = lineAt(k), z0 = a0, x1 = lineAt(k) + T, z1 = a0 + H, h = 0, kind = "Plug" }
						else { x0 = a0, z0 = lineAt(k), x1 = a0 + H, z1 = lineAt(k) + T, h = 0, kind = "Plug" }
					if not plugCheck(plug) then
						twoPaths = false
					end
				end
			end
		end
	end
	return {
		size = size,
		openingsOk = openingsOk,
		collapsed = #layout.collapsed,
		minGap = minGap,
		maxShare = maxShare,
		startClear = startClear,
		thin = thin,
		fitConnected = fitConnected,
		twoPaths = twoPaths,
		tunnels = nTunnels,
		tunnelsOk = tunnelsOk,
		minExits = minExits,
		halls = 9,
	}
end

return CryptHalls
