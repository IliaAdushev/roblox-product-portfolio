--!strict
-- Карта 1 "Гора" (launch-plan.md, раздел 5). Одна большая гора, дорога серпантином обвивает её
-- (2.5 витка от деревни у подножия до вершины). Три зоны по высоте: лес → ущелье → высокогорье.
-- Гора, дорога, деревня, лагеря постоянные; по сиду заезда меняются только испытания в гнёздах
-- (порядок внутри зоны и вариант лёгкий/сложный 50/50) и мелкий декор.
--
-- Устройство:
--   * дорога задана формулой (спираль), высота дороги по длине пути с ровными участками у гнёзд;
--   * гора = конус: на радиусе r высота равна высоте дороги на этом радиусе (+шум);
--   * дорога "врезается" в склон полкой (раскатка по колонкам), у гнёзд и лагерей карманы шире;
--   * ущелья (мосты зоны 2 и 3) прорезаются только там, где их пересекает дорога;
--   * трещина снежного моста + узкая ледяная полка-объезд со стороны горы.
-- Для тестов в Studio: атрибут Workspace OR_ForceChallenges = "z1=clay,tree=hard,cave=easy,bridge=hard,
--   mud=easy,ice=hard,snow=easy,order1=swap,mudAt=early,snowAt=late".

local CollectionService = game:GetService("CollectionService")

local Challenges = require(script.Parent:WaitForChild("Challenges"))
local MapKit = require(script.Parent:WaitForChild("MapKit"))

local Generator = {}

local SIZE = 2400
local VOXEL = 4
local N = SIZE // VOXEL
local HALF = SIZE / 2
local NOISE_SEED = 1337

-- Гора (решение автора 29.10.2026): сначала натуральная гора, потом на неё дорога.
-- Треугольник: крутая к вершине, пологая у подножия, 4 гребня и бугры.
local HPEAK, RFOOT, PROFILE = 860, 1180, 1.7 -- высота пика, радиус подножия, крутизна к вершине
local RIDGES = 4
-- Дорога: поднимается по склону с ровным уклоном, в зоне 2 зигзаги по склону (фото автора)
local THETA0 = math.pi / 2 -- начало на юге (+Z)
local H0 = 30 -- высота дороги у деревни
local REND = 140 -- дорога кончается у площадки под вершиной
local GRADE = 0.075 -- уклон дороги
-- зигзаги: высота начала (доля подъёма), число плеч, ширина зигзага, радиус шпильки, уклон
local SWITCH = { startFrac = 0.46, legs = 3, legLen = 380, turnR = 22, grade = 0.11, half = 17 }
local ROAD_INNER, ROAD_OUTER = 12, 34 -- полка дороги внизу: полностью ровно в 12 стадах от оси (ширина 24)
local ROAD_INNER_TOP = 8.5 -- у вершины (ширина 17: машина ~8)
local POCKET_INNER = 22 -- карман у гнёзд и лагерей
local LEDGE_INNER, LEDGE_OUTER = 4.3, 7 -- узкая ледяная полка (только под колёса)

-- Где что на дороге (доля длины пути). Зоны: 1 [0, 0.33), 2 [0.33, 0.66), 3 [0.66, 1].
-- доли высоты подъёма (0 = деревня, 1 = вершина); зоны по высоте
local AT = {
	z1a = 0.10, -- зона 1: испытание на дороге
	z1b = 0.20, -- зона 1: пещера (всегда здесь)
	camp1 = 0.30,
	zone2 = 0.33,
	mudEarly = 0.36, -- водопад (ключ mud остался от грязи)
	bridge = 0.40, -- пересечение с ущельем A
	mudLate = 0.44,
	-- 0.46..0.66 зигзаги (SWITCH.startFrac)
	camp2 = 0.67, -- лагерь над зигзагами
	zone3 = 0.69,
	snowEarly = 0.74,
	ice = 0.80, -- пересечение с ущельем B
	snowLate = 0.87,
	camp3 = 0.95,
}

-- пропасти глубокие (решение автора: без тумана на дне, просто глубже)
local RAVINE_A = { halfWidth = 30, depth = 170, span = 110 } -- ущелье с рекой (мост зоны 2)
local RAVINE_B = { halfWidth = 20, depth = 210, span = 90 } -- пропасть (ледяной мост зоны 3)
local CREVASSE = { halfAlong = 10, uphill = 17, downhill = 60, depth = 45 } -- трещина снежного моста

local function smoothstep(e0: number, e1: number, x: number): number
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

-- сдвиг шума по сиду: склоны и холмы каждый заезд немного другие (дорога и испытания на местах)
local noiseShift = 0

local function fbm(x: number, z: number, octaves: number): number
	local sum, amp, freq = 0, 1, 1 / 300
	for _ = 1, octaves do
		sum += math.noise(x * freq, z * freq, NOISE_SEED * 0.01 + noiseShift) * amp
		amp *= 0.5
		freq *= 2
	end
	return sum
end

local function idx(i: number, j: number): number
	return j * N + i + 1
end

local function colX(i: number): number
	return -HALF + (i + 0.5) * VOXEL
end

export type Layout = {
	order1: boolean, -- устарело (старая долина)
	z1: string, -- испытание первого гнезда зоны 1: "clay" (глинистый подъём) или "slide" (оползень)
	mudLate: boolean,
	snowLate: boolean,
	diff: { [string]: string }, -- tree/rocks/bridge/mud/ice/snow -> "easy" | "hard"
}

export type Built = {
	height: { number },
	road: { number },
	water: { [number]: number }, -- уровень воды в колонке (дно ущелья с рекой)
	ice: { [number]: boolean }, -- колонки льда (ледяная полка, стенки трещины)
	path: { Vector3 }, -- точки дороги от деревни к вершине (с высотой)
	half: { number }, -- половина ровной ширины дороги в каждой точке
	us: { number }, -- доля пути для каждой точки
	at: { [string]: number }, -- индекс точки дороги для каждой особой точки
	layout: Layout,
	zone2H: number,
	zone3H: number,
	village: Vector3,
	summit: Vector3,
	ravineA: { center: Vector3, dir: Vector3, halfWidth: number },
	ravineB: { center: Vector3, dir: Vector3, halfWidth: number },
	crevasse: { center: Vector3, along: Vector3, inward: Vector3, ledge: { Vector3 } },
	heightAt: (x: number, z: number) -> number,
}

-- Выбор порядка и вариантов по сиду (+ принудительные из Studio)
local function makeLayout(rng: Random): Layout
	local layout: Layout = {
		order1 = rng:NextNumber() < 0.5,
		z1 = if rng:NextNumber() < 0.5 then "clay" else "slide",
		mudLate = rng:NextNumber() < 0.5,
		snowLate = rng:NextNumber() < 0.5,
		diff = {},
	}
	for _, k in { "tree", "cave", "bridge", "mud", "ice", "snow" } do
		layout.diff[k] = if rng:NextNumber() < 0.5 then "hard" else "easy"
	end
	local forced = workspace:GetAttribute("OR_ForceChallenges")
	if typeof(forced) == "string" then
		for key, value in string.gmatch(forced, "(%w+)=(%w+)") do
			if layout.diff[key] ~= nil then
				layout.diff[key] = value
			elseif key == "z1" then
				layout.z1 = value
			elseif key == "order1" then
				layout.order1 = value == "swap"
			elseif key == "mudAt" then
				layout.mudLate = value == "late"
			elseif key == "snowAt" then
				layout.snowLate = value == "late"
			end
		end
	end
	return layout
end

function Generator.computeHeights(seed: number): Built
	local rng = Random.new(seed)
	local layout = makeLayout(rng)
	noiseShift = rng:NextNumber(0, 500)

	---------------------------------------------------------------- гора
	-- конус: крутой к вершине, пологий к подножию
	local FOOT = H0 - 22
	local function baseCone(r: number): number
		if r >= RFOOT then
			return FOOT - (r - RFOOT) * 0.05
		end
		return FOOT + (HPEAK - FOOT) * (1 - r / RFOOT) ^ PROFILE
	end
	local function coneInverse(h: number): number
		local t = math.clamp((h - FOOT) / (HPEAK - FOOT), 0, 1)
		return RFOOT * (1 - t ^ (1 / PROFILE))
	end
	-- гребни (свой поворот у каждого сида) и большие бугры
	local ridgeAngles = {}
	for k = 1, RIDGES do
		table.insert(ridgeAngles, (k - 1) / RIDGES * 2 * math.pi + rng:NextNumber(-0.35, 0.35))
	end
	local function mountainAt(x: number, z: number): number
		local r = math.sqrt(x * x + z * z)
		local h = baseCone(r)
		if r < RFOOT then
			local ang = math.atan2(z, x)
			local ridge = 0
			for _, ra in ridgeAngles do
				local d = math.cos(ang - ra)
				if d > 0 then
					ridge += d ^ 12
				end
			end
			-- гребни сильнее на середине склона, у вершины и подножия сходят на нет
			local band = math.sin(math.pi * math.clamp(r / RFOOT, 0, 1))
			h += ridge * 70 * band
			-- бугры: крупные и мелкие
			h += fbm(x * 0.6, z * 0.6, 3) * 34 * band + fbm(x * 2.2, z * 2.2, 2) * 7
		end
		return h
	end

	---------------------------------------------------------------- дорога по склону
	-- Дорога лежит на склоне: высота точки = высота горы на её радиусе. По спирали она
	-- поднимается с уклоном GRADE (у гнёзд и лагерей положе). В зоне 2 зигзаги: плечи идут по
	-- склону наискосок буквой Z, каждое начинается там, где кончилось прошлое (шпилька).
	local pts: { Vector2 } = {}
	local hs: { number } = {}
	local us: { number } = {}
	local hEnd = baseCone(REND)
	local switchFrom, switchTo = 0, 0
	local function generate(flatAt: { number }?)
		pts = {}
		hs = {}
		local h = H0
		local theta = THETA0
		local switchStart = H0 + (hEnd - H0) * SWITCH.startFrac
		local switched = false
		local function add(p: Vector2, hh: number)
			table.insert(pts, p)
			table.insert(hs, hh)
		end
		add(Vector2.new(math.cos(theta), math.sin(theta)) * coneInverse(h), h)
		local guard = 0
		while h < hEnd and guard < 5000 do
			guard += 1
			if not switched and h >= switchStart then
				switched = true
				switchFrom = #pts
				local r0 = coneInverse(h)
				local W, R, g = SWITCH.legLen, SWITCH.turnR, SWITCH.grade
				-- крутизна склона здесь и сдвиг каждого плеча вглубь, чтобы дорога шла по склону
				local slope = (baseCone(r0 - 10) - baseCone(r0 + 10)) / 20
				local D = math.max(8, (g * (W + math.pi * R) - 2 * R * slope) / slope)
				-- локальные оси: u вдоль склона (против часовой), v вглубь горы
				local thetaC = theta + (W / 2) / r0
				local function world(u: number, v: number): Vector2
					local r = r0 - v
					local ang = thetaC + u / r
					return Vector2.new(math.cos(ang), math.sin(ang)) * r
				end
				local v = 0
				local prev = pts[#pts]
				local function step(p: Vector2)
					h += g * (p - prev).Magnitude
					prev = p
					add(p, h)
				end
				for leg = 0, SWITCH.legs - 1 do
					local u0 = if leg % 2 == 0 then -W / 2 else W / 2
					local u1 = -u0
					local steps = math.max(2, math.floor(W / 8))
					for i = 1, steps do
						local t = i / steps
						step(world(u0 + (u1 - u0) * t, v + D * t))
					end
					v += D
					if leg < SWITCH.legs - 1 then
						-- шпилька: полукруг наружу за конец плеча, вглубь склона на 2R
						local sign = if u1 > 0 then 1 else -1
						local turns = math.max(4, math.floor(math.pi * R / 7))
						for i = 1, turns do
							local a = -math.pi / 2 + math.pi * i / turns
							step(world(u1 + sign * math.cos(a) * R, v + R + math.sin(a) * R))
						end
						v += 2 * R
					end
				end
				switchTo = #pts
				local last = pts[#pts]
				theta = math.atan2(last.Y, last.X)
				h = hs[#hs]
			else
				local k = #pts + 1
				local slow = false
				if flatAt then
					for _, f in flatAt do
						if k - f > -12 and k - f < 6 then
							slow = true
						end
					end
				end
				if k < 14 then
					slow = true
				end
				local r = coneInverse(h)
				theta += 8 / r
				h += GRADE * 8 * (if slow then 0.25 else 1.12)
				add(Vector2.new(math.cos(theta), math.sin(theta)) * coneInverse(h), h)
			end
		end
	end
	local at: { [string]: number } = {}
	local function place()
		-- гнёзда только на обычной (спиральной) части дороги: на зигзагах их нет
		local spiral = {}
		for k = 1, #pts do
			if k <= switchFrom or k >= switchTo then
				table.insert(spiral, k)
			end
		end
		-- по высоте: первая точка спирали, где дорога выше доли u подъёма
		for key, u in AT do
			local target = H0 + u * (hEnd - H0)
			local found = spiral[#spiral]
			for _, k in spiral do
				if hs[k] >= target then
					found = k
					break
				end
			end
			at[key] = found
		end
		at.mud = if layout.mudLate then at.mudLate else at.mudEarly
		at.snow = if layout.snowLate then at.snowLate else at.snowEarly
		at.tree = at.z1a
		at.cave = at.z1b
		at.rocks = at.z1a -- (камней больше нет; ключ для старого кода)
	end
	-- два прохода: сначала без ровных участков (узнать, где гнёзда), потом с ними
	generate(nil)
	place()
	generate({ at.tree, at.cave, at.bridge, at.mud, at.ice, at.snow, at.camp1, at.camp2, at.camp3 })
	place()
	at.switchFrom = switchFrom
	at.switchTo = switchTo
	local n = #pts
	for k = 1, n do
		us[k] = (k - 1) / math.max(1, n - 1)
	end
	-- высота дороги = высота, с которой её строили (на склоне), монотонно вверх
	local prof = table.create(n, H0)
	for k = 1, n do
		prof[k] = if k > 1 then math.max(hs[k], prof[k - 1]) else hs[k]
	end
	local flats = { at.tree, at.cave, at.bridge, at.mud, at.ice, at.snow, at.camp1, at.camp2, at.camp3 }
	local path: { Vector3 } = {}
	for k = 1, n do
		path[k] = Vector3.new(pts[k].X, prof[k], pts[k].Y)
	end

	---------------------------------------------------------------- рельеф
	local height = table.create(N * N, 0)
	local road = table.create(N * N, 0)
	local target = table.create(N * N, 0)
	local roadDist = table.create(N * N, math.huge)
	local water: { [number]: number } = {}
	local ice: { [number]: boolean } = {}
	for j = 0, N - 1 do
		local z = colX(j)
		for i = 0, N - 1 do
			local x = colX(i)
			local h = mountainAt(x, z)
			-- край карты: холмы, чтобы не уезжали (и всё равно в облаках)
			local edge = math.max(math.abs(x), math.abs(z))
			h += smoothstep(HALF - 150, HALF - 20, edge) * 60
			height[idx(i, j)] = h
		end
		if j % 40 == 0 then
			task.wait()
		end
	end
	local function hAt(x: number, z: number): number
		local i = math.clamp(math.floor((x + HALF) / VOXEL), 0, N - 1)
		local j = math.clamp(math.floor((z + HALF) / VOXEL), 0, N - 1)
		return height[idx(i, j)]
	end

	-- раскатка: точка с высотой и шириной ровной части
	local function raster(p: Vector2, h: number, inner: number, outer: number)
		local ci = math.floor((p.X + HALF) / VOXEL)
		local cj = math.floor((p.Y + HALF) / VOXEL)
		local rr = math.ceil(outer / VOXEL)
		for dj = -rr, rr do
			for di = -rr, rr do
				local i, j = ci + di, cj + dj
				if i >= 0 and i < N and j >= 0 and j < N then
					local d = math.sqrt((colX(i) - p.X) ^ 2 + (colX(j) - p.Y) ^ 2)
					if d < outer then
						local w = smoothstep(outer, inner, d)
						local id = idx(i, j)
						if w > road[id] or (w == road[id] and d < roadDist[id]) then
							road[id] = w
							roadDist[id] = d
							target[id] = h
						end
					end
				end
			end
		end
	end

	-- ширина дороги: карманы у гнёзд и лагерей
	local function innerAt(k: number): number
		-- на зигзагах дорога шире: на шпильках есть место развернуться
		if k >= switchFrom and k <= switchTo then
			return SWITCH.half
		end
		for _, f in flats do
			local d = k - f
			if d > -10 and d < 8 then -- и после гнезда: съезд с объездов обратно на дорогу
				return POCKET_INNER
			end
		end
		-- (решение автора 29.10.2026) чем выше, тем уже: внизу 2 машины с запасом, у вершины впритык на 2
		local frac = math.clamp((prof[k] - H0) / math.max(prof[n] - H0, 1), 0, 1)
		return ROAD_INNER + (ROAD_INNER_TOP - ROAD_INNER) * frac
	end
	local halfList = table.create(n, ROAD_INNER)
	for k = 1, n do
		local inner = innerAt(k)
		halfList[k] = inner
		raster(pts[k], prof[k], inner, inner + (ROAD_OUTER - ROAD_INNER))
		if k < n then
			local mid = (pts[k] + pts[k + 1]) / 2
			raster(mid, (prof[k] + prof[k + 1]) / 2, inner, inner + (ROAD_OUTER - ROAD_INNER))
		end
		if k % 60 == 0 then
			task.wait()
		end
	end

	-- деревня: площадка у начала дороги (наружу от горы)
	local startDir = Vector3.new(pts[1].X, 0, pts[1].Y).Unit
	local village = Vector3.new(pts[1].X, H0, pts[1].Y) + startDir * 95
	raster(Vector2.new(village.X, village.Z), H0, 95, 140)
	-- съезд из деревни к началу дороги
	for t = 0, 1, 0.1 do
		local p = Vector3.new(pts[1].X, 0, pts[1].Y):Lerp(village, t)
		raster(Vector2.new(p.X, p.Z), H0, ROAD_INNER, ROAD_OUTER)
	end

	-- лагеря: площадка под хижину со стороны горы
	local function inwardAt(k: number): Vector3
		return -Vector3.new(pts[k].X, 0, pts[k].Y).Unit
	end
	for _, key in { "camp1", "camp2", "camp3" } do
		local k = at[key]
		local pad = Vector3.new(pts[k].X, 0, pts[k].Y) + inwardAt(k) * 30
		raster(Vector2.new(pad.X, pad.Z), prof[k], 16, 30)
	end
	-- вершина: площадка
	local summit = Vector3.new(pts[n].X, prof[n], pts[n].Y)
	raster(pts[n], prof[n], 45, 70)

	-- ледяная полка-объезд вокруг трещины (со стороны горы, только под колёса)
	local ks = at.snow
	local sAlong = Vector3.new(pts[ks + 1].X - pts[ks].X, 0, pts[ks + 1].Y - pts[ks].Y).Unit
	local sIn = inwardAt(ks)
	local sCenter = Vector3.new(pts[ks].X, prof[ks], pts[ks].Y)
	local ledge: { Vector3 } = {}
	do
		-- полудуга: от дороги (за 26 стадов до трещины) вглубь склона и обратно на дорогу за трещиной
		local steps = 24
		for s = 0, steps do
			local t = s / steps
			local a = math.pi * t
			local alongOff = -26 * math.cos(a) -- -26 .. +26
			local inOff = 10 + 18 * math.sin(a) -- 10 .. 28 .. 10
			local p = sCenter + sAlong * alongOff + sIn * inOff
			table.insert(ledge, Vector3.new(p.X, prof[ks], p.Z))
			raster(Vector2.new(p.X, p.Z), prof[ks], LEDGE_INNER, LEDGE_OUTER)
		end
	end

	for k = 1, N * N do
		local w = road[k]
		if w > 0 then
			height[k] = height[k] + (target[k] - height[k]) * w
		end
	end
	-- пещера (зона 1): над дорогой скальный бугор, дорогу потом прорубаем внутри (buildObjects).
	-- Бугор только над участком пещеры: на входе и выходе отвесная скала (вход как в скалу).
	do
		local CAVE_ROOF = 34 -- высота бугра над полотном
		local reach = 70
		for k = at.cave - 9, at.cave + 9 do
			local p = pts[k]
			local q = pts[math.min(k + 1, n)]
			local along = (q - p).Unit
			local top = prof[k] + CAVE_ROOF
			local ci = math.floor((p.X + HALF) / VOXEL)
			local cj = math.floor((p.Y + HALF) / VOXEL)
			local rr = math.ceil(reach / VOXEL)
			for dj = -rr, rr do
				for di = -rr, rr do
					local i, j = ci + di, cj + dj
					if i >= 0 and i < N and j >= 0 and j < N then
						local off = Vector2.new(colX(i) - p.X, colX(j) - p.Y)
						local a = off:Dot(along)
						local lat = math.abs(off.X * along.Y - off.Y * along.X)
						if math.abs(a) <= 5 and lat < reach then
							local hill = top - (lat / reach) ^ 2 * (CAVE_ROOF + 10) + fbm(colX(i) * 3, colX(j) * 3, 2) * 4
							local id = idx(i, j)
							if hill > height[id] then
								height[id] = hill
								road[id] = 0
							end
						end
					end
				end
			end
		end
	end
	-- полка: лёд
	for _, p in ledge do
		local ci = math.floor((p.X + HALF) / VOXEL)
		local cj = math.floor((p.Z + HALF) / VOXEL)
		for dj = -2, 2 do
			for di = -2, 2 do
				local i, j = ci + di, cj + dj
				if i >= 0 and i < N and j >= 0 and j < N then
					local d = math.sqrt((colX(i) - p.X) ^ 2 + (colX(j) - p.Z) ^ 2)
					if d < LEDGE_INNER + 1 then
						ice[idx(i, j)] = true
					end
				end
			end
		end
	end

	---------------------------------------------------------------- ущелья и трещина
	local function ravine(k: number, spec: { halfWidth: number, depth: number, span: number }, withWater: boolean)
		local c = Vector3.new(pts[k].X, 0, pts[k].Y)
		local dir = c.Unit -- ущелье идёт вниз по склону (по радиусу)
		local rc = c.Magnitude
		for j = 0, N - 1 do
			local z = colX(j)
			for i = 0, N - 1 do
				local x = colX(i)
				local along = x * dir.X + z * dir.Z
				local dAlong = along - rc
				-- (автор 29.10.2026: ущелье уходило в гору узкой щелью, как пещера) Вверх по склону
				-- ущелье кончается сразу за дорогой округлым краем (чаша), вниз по склону открыто
				-- и расширяется. Ширина у самой дороги прежняя (под мосты).
				local HEAD_IN, HEAD_LEN = POCKET_INNER + 4, 50
				if dAlong < spec.span and dAlong > -(HEAD_IN + HEAD_LEN) then
					local perp = math.abs(x * dir.Z - z * dir.X)
					local head = smoothstep(-(HEAD_IN + HEAD_LEN), -HEAD_IN, dAlong) -- 1 у дороги, 0 в конце чаши
					local hw = spec.halfWidth * (1 + 0.5 * (1 - head) + 0.5 * math.clamp(dAlong / spec.span, 0, 1))
					if perp < hw and along > 0 then
						local id = idx(i, j)
						local endFade = smoothstep(spec.span, spec.span - 40, dAlong) * head
						local v = (1 - perp / hw) ^ 0.5
						local cut = spec.depth * v * endFade
						height[id] -= cut
						road[id] = 0
						if withWater and v > 0.6 and endFade > 0.8 then
							-- паводок: вода в ущелье выше
							local rise = if workspace:GetAttribute("Event") == "flood" then 14 else 0
							water[id] = height[id] + 5 + rise
						end
					end
				end
			end
		end
		return { center = Vector3.new(c.X, prof[k], c.Z), dir = dir, halfWidth = spec.halfWidth }
	end
	local ravineA = ravine(at.bridge, RAVINE_A, true)
	task.wait()
	local ravineB = ravine(at.ice, RAVINE_B, false)
	task.wait()
	-- трещина поперёк дороги у снежного моста: со стороны обрыва открыта, со стороны горы кончается
	-- перед полкой-объездом
	do
		for j = 0, N - 1 do
			local z = colX(j)
			for i = 0, N - 1 do
				local x = colX(i)
				local off = Vector3.new(x - sCenter.X, 0, z - sCenter.Z)
				local a = off:Dot(sAlong)
				if math.abs(a) < CREVASSE.halfAlong then
					local inw = off:Dot(sIn)
					if inw < CREVASSE.uphill and inw > -CREVASSE.downhill then
						local id = idx(i, j)
						local endFade = smoothstep(CREVASSE.uphill, CREVASSE.uphill - 5, inw)
						local v = (1 - math.abs(a) / CREVASSE.halfAlong) ^ 0.4
						height[id] -= CREVASSE.depth * v * endFade
						road[id] = 0
						ice[id] = true
					end
				end
			end
		end
	end

	return {
		height = height,
		road = road,
		water = water,
		ice = ice,
		path = path,
		half = halfList,
		us = us,
		at = at,
		layout = layout,
		zone2H = prof[at.zone2],
		zone3H = prof[at.zone3],
		village = village,
		summit = summit,
		ravineA = ravineA,
		ravineB = ravineB,
		crevasse = { center = sCenter, along = sAlong, inward = sIn, ledge = ledge },
		heightAt = function(x: number, z: number): number
			return hAt(x, z)
		end,
	}
end

-- Автопроверка сида: дорога ровная по всей ширине, без резких уклонов и ступенек.
-- Возвращает список проблем (пустой = сид годится). Места пропастей и трещины пропускаем.
function Generator.validate(built: Built): { string }
	local problems = {}
	local path = built.path
	local n = #path
	local skip = {}
	for _, key in { "bridge", "ice", "snow" } do
		local k0 = built.at[key]
		for k = k0 - 8, k0 + 8 do
			skip[k] = true
		end
	end
	-- пещера: над дорогой бугор (так задумано)
	for k = built.at.cave - 18, built.at.cave + 18 do
		skip[k] = true
	end
	local steps, bumps = 0, 0
	for k = 2, n do
		local a, b = path[k - 1], path[k]
		local run = Vector2.new(b.X - a.X, b.Z - a.Z).Magnitude
		if run > 0.1 and math.abs(b.Y - a.Y) / run > 0.14 then
			steps += 1
		end
		if not skip[k] then
			local along = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
			local side = Vector3.new(-along.Z, 0, along.X)
			for _, off in { -9, 0, 9 } do
				local q = b + side * off
				if math.abs(built.heightAt(q.X, q.Z) - b.Y) > 3 then
					bumps += 1
					break
				end
			end
		end
	end
	if steps > 0 then
		table.insert(problems, string.format("крутых участков дороги: %d", steps))
	end
	if bumps > 3 then
		table.insert(problems, string.format("кочек/ям на полотне дороги: %d", bumps))
	end
	-- вершина и лагеря на ровном
	for _, key in { "camp1", "camp2", "camp3" } do
		local p = path[built.at[key]]
		if math.abs(built.heightAt(p.X, p.Z) - p.Y) > 2 then
			table.insert(problems, "лагерь не на ровном: " .. key)
		end
	end
	return problems
end

---------------------------------------------------------------- материалы и запись рельефа

local function surfaceMaterial(built: Built, i: number, j: number): Enum.Material
	local id = idx(i, j)
	if built.ice[id] then
		return Enum.Material.Glacier
	end
	-- ивент "Зима": вся гора в снегу, дорога укатанная (Salt = укатанный снег), скалы голые
	if workspace:GetAttribute("Event") == "winter" then
		local hx = built.height[idx(math.min(i + 1, N - 1), j)] - built.height[idx(math.max(i - 1, 0), j)]
		local hz = built.height[idx(i, math.min(j + 1, N - 1))] - built.height[idx(i, math.max(j - 1, 0))]
		local slope = math.deg(math.atan(math.sqrt(hx * hx + hz * hz) / (2 * VOXEL)))
		if built.road[id] > 0.6 then
			return Enum.Material.Salt
		end
		return if slope > 50 then Enum.Material.Rock else Enum.Material.Snow
	end
	local h = built.height[id]
	local x, z = colX(i), colX(j)
	local hx = built.height[idx(math.min(i + 1, N - 1), j)] - built.height[idx(math.max(i - 1, 0), j)]
	local hz = built.height[idx(i, math.min(j + 1, N - 1))] - built.height[idx(i, math.max(j - 1, 0))]
	local slope = math.deg(math.atan(math.sqrt(hx * hx + hz * hz) / (2 * VOXEL)))
	local isRoad = built.road[id] > 0.6
	local n = fbm(x, z, 2)
	if h >= built.zone3H + 5 + n * 15 then
		if isRoad then
			return Enum.Material.Snow
		end
		-- выше дороги (пик) снег держится и на крутом, голая скала только на отвесе
		local snowSlope = if h > built.summit.Y + 40 then 62 else 42
		return if slope > snowSlope then Enum.Material.Rock else Enum.Material.Snow
	end
	-- как на фото автора: трава держится на крутых склонах, камень только на кручах и выше
	if slope > 54 then
		return Enum.Material.Rock
	end
	if h >= built.zone2H - 10 + n * 15 then
		if isRoad then
			return Enum.Material.Ground
		end
		if slope > 48 then
			return if n > 0.1 then Enum.Material.Rock else Enum.Material.Ground
		end
		return if n > -0.25 then Enum.Material.Grass else Enum.Material.Ground
	end
	if isRoad then
		return Enum.Material.Ground
	end
	if slope > 50 then
		return Enum.Material.Ground
	end
	return if n > 0.15 then Enum.Material.LeafyGrass else Enum.Material.Grass
end

-- Записать рельеф кусками по 64x64 колонки
function Generator.writeTerrain(built: Built)
	local terrain = workspace.Terrain
	local CH = 64
	local BOTTOM = -60
	for cj = 0, N - 1, CH do
		for ci = 0, N - 1, CH do
			local maxH = BOTTOM
			local minH = math.huge
			for j = cj, math.min(cj + CH, N) - 1 do
				for i = ci, math.min(ci + CH, N) - 1 do
					local hh = built.height[idx(i, j)]
					maxH = math.max(maxH, hh, built.water[idx(i, j)] or BOTTOM)
					minH = math.min(minH, hh)
				end
			end
			local bottom = math.max(BOTTOM, math.floor((minH - 12) / VOXEL) * VOXEL)
			local top = maxH + 8
			local ny = math.ceil((top - bottom) / VOXEL)
			local nx = math.min(CH, N - ci)
			local nz = math.min(CH, N - cj)
			local mats = table.create(nx)
			local occs = table.create(nx)
			for a = 1, nx do
				local i = ci + a - 1
				local mcol = table.create(ny)
				local ocol = table.create(ny)
				for b = 1, ny do
					mcol[b] = table.create(nz, Enum.Material.Air)
					ocol[b] = table.create(nz, 0)
				end
				for c = 1, nz do
					local j = cj + c - 1
					local id = idx(i, j)
					local h = built.height[id]
					local surface = surfaceMaterial(built, i, j)
					local wl = built.water[id]
					for b = 1, ny do
						local yc = bottom + (b - 0.5) * VOXEL
						local occ = math.clamp((h - yc) / VOXEL + 0.5, 0, 1)
						if occ > 0 then
							mcol[b][c] = if h - yc < 6 then surface else (if surface == Enum.Material.Glacier then Enum.Material.Glacier else Enum.Material.Rock)
							ocol[b][c] = occ
						elseif wl and yc < wl then
							mcol[b][c] = Enum.Material.Water
							ocol[b][c] = 1
						end
					end
				end
				mats[a] = mcol
				occs[a] = ocol
			end
			local region = Region3.new(
				Vector3.new(-HALF + ci * VOXEL, bottom, -HALF + cj * VOXEL),
				Vector3.new(-HALF + (ci + nx) * VOXEL, bottom + ny * VOXEL, -HALF + (cj + nz) * VOXEL)
			)
			terrain:WriteVoxels(region, VOXEL, mats, occs)
			task.wait()
		end
	end
end

---------------------------------------------------------------- объекты карты

function Generator.buildObjects(built: Built, seed: number): Folder
	local rng = Random.new(seed + 101)
	local part = MapKit.part
	local map = Instance.new("Folder")
	map.Name = "Map"
	map:SetAttribute("Routes", "main")
	map:SetAttribute("MissionTitle", "Метеостанция на вершине")
	map:SetAttribute("Zone2Height", built.zone2H)
	map:SetAttribute("Zone3Height", built.zone3H)
	map:SetAttribute("VillageHeight", H0)
	local static = Instance.new("Folder")
	static.Name = "Static"
	static.Parent = map
	local variants = Instance.new("Folder")
	variants.Name = "Variants"
	variants.Parent = map
	local points = Instance.new("Folder")
	points.Name = "Points"
	points.Parent = map
	local path = built.path
	local n = #path
	-- высота настоящей поверхности (рельеф уже записан): расчётная ниже на ~2 стада из-за вокселей
	local surfaceParams = RaycastParams.new()
	surfaceParams.FilterType = Enum.RaycastFilterType.Include
	surfaceParams.FilterDescendantsInstances = { workspace.Terrain }
	local function h(x: number, z: number): number
		local guess = built.heightAt(x, z)
		local hit = workspace:Raycast(Vector3.new(x, guess + 80, z), Vector3.new(0, -200, 0), surfaceParams)
		return if hit then hit.Position.Y else guess
	end

	local function frameAt(k: number): (Vector3, Vector3, Vector3)
		local a = path[math.clamp(k, 1, n - 1)]
		local b = path[math.clamp(k, 1, n - 1) + 1]
		local along = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
		local inward = -Vector3.new(path[k].X, 0, path[k].Z).Unit
		return path[k], along, inward
	end

	---------------------------------------------------------------- пещера: прорубить проезд
	-- (бугор над дорогой поднял computeHeights). Внутри темно: зона CaveZone для клиента.
	do
		local terrain = workspace.Terrain
		local k0, k1 = built.at.cave - 9, built.at.cave + 9
		-- на точку шире бугра с обеих сторон, чтобы на входе не осталось каменного порога
		for k = k0 - 2, k1 + 1 do
			local a, b = path[k], path[k + 1]
			local along = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local len = along.Magnitude + 2
			along = along.Unit
			local mid = (a + b) / 2
			-- проход с запасом вниз (воксели 4 стада), потом ровный пол точно на уровне дороги
			local airCenter = Vector3.new(mid.X, mid.Y + 6.5, mid.Z)
			terrain:FillBlock(CFrame.lookAt(airCenter, airCenter + along), Vector3.new(2 * built.half[k] - 2, 19, len), Enum.Material.Air)
			-- арочный свод: чуть шире у пола и уже наверху
			local topCenter = Vector3.new(mid.X, mid.Y + 17, mid.Z)
			terrain:FillBlock(CFrame.lookAt(topCenter, topCenter + along), Vector3.new(2 * built.half[k] - 10, 3, len), Enum.Material.Air)
			-- пол пещеры каменный
			local floorCenter = Vector3.new(mid.X, mid.Y - 2.85, mid.Z)
			terrain:FillBlock(CFrame.lookAt(floorCenter, floorCenter + along), Vector3.new(2 * built.half[k] - 2, 6.3, len), Enum.Material.Slate)
		end
		local pa, pb = path[k0], path[k1]
		local center = (pa + pb) / 2
		local span = (pb - pa).Magnitude
		local zone = MapKit.marker(static, "CaveZone", Vector3.new(80, 30, span + 10), CFrame.lookAt(center + Vector3.new(0, 8, 0), Vector3.new(pb.X, center.Y + 8, pb.Z)))
		CollectionService:AddTag(zone, "CaveZone")
	end

	-- ограждений нет (решение автора 29.10.2026: "поребрики убрать")

	---------------------------------------------------------------- деревня и старт
	local village = built.village
	local toRoad = (Vector3.new(path[1].X, 0, path[1].Z) - Vector3.new(village.X, 0, village.Z)).Unit
	do
		local area = Instance.new("Folder")
		area.Name = "Start1"
		area.Parent = points
		CollectionService:AddTag(area, "StartArea")
		local side = Vector3.new(-toRoad.Z, 0, toRoad.X)
		for k = 1, 4 do
			local p = village + side * (-27 + k * 11) + toRoad * 20
			local pad = MapKit.marker(area, "CarSpawn" .. k, Vector3.new(10, 1, 16), CFrame.lookAt(p + Vector3.new(0, 0.5, 0), p + Vector3.new(0, 0.5, 0) + toRoad))
			pad.Name = "CarSpawn" .. k
		end
		-- домики вокруг площади (не со стороны дороги)
		for k = 1, 6 do
			local ang = math.atan2(toRoad.Z, toRoad.X) + math.rad(70 + (k - 1) * 44)
			local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
			local p = village + dir * 62
			MapKit.house(static, Vector3.new(p.X, h(p.X, p.Z) + 1, p.Z), -dir, rng:NextNumber(1, 1.3), rng)
		end
		-- лавка у дороги: хижина деревни (ремонт, снаряжение, точка возрождения)
		local shopPos = village - side * 40 + toRoad * 5
		MapKit.cabin(static, "village", Vector3.new(shopPos.X, h(shopPos.X, shopPos.Z) + 1, shopPos.Z), side)
		-- указатель на выезде
		local signPos = Vector3.new(path[1].X, H0, path[1].Z) - toRoad * 22 + side * 16
		local _, along1 = frameAt(1)
		MapKit.arrowSign(static, "К вершине", signPos, along1)
	end

	---------------------------------------------------------------- лагеря = этапы миссии
	local campDefs = {
		{ key = "camp1", order = 1, title = "Лагерь у леса" },
		{ key = "camp2", order = 2, title = "Лагерь над ущельем" },
		{ key = "camp3", order = 3, title = "Последний лагерь" },
	}
	for _, def in campDefs do
		local p, _, inward = frameAt(built.at[def.key])
		local marker = MapKit.marker(points, "Stage" .. def.order, Vector3.new(1, 1, 1), CFrame.new(p + Vector3.new(0, 2, 0)))
		marker:SetAttribute("Order", def.order)
		marker:SetAttribute("Title", def.title)
		CollectionService:AddTag(marker, "MissionStage")
		local pad = p + inward * 30
		MapKit.cabin(static, "s" .. def.order, Vector3.new(pad.X, p.Y + 1, pad.Z), -inward)
	end

	---------------------------------------------------------------- вершина
	do
		local top = built.summit
		local goal = part(points, "StationSite", Vector3.new(8, 1, 8), CFrame.new(top + Vector3.new(0, 0.5, 0)), Color3.fromRGB(255, 205, 90), Enum.Material.Neon)
		goal.Transparency = 0.4
		goal.CanCollide = false
		goal:SetAttribute("Title", "Установить метеостанцию")
		goal:SetAttribute("InstallSeconds", 10)
		CollectionService:AddTag(goal, "MissionGoal")
		local flag = part(points, "SiteFlag", Vector3.new(0.4, 10, 0.4), CFrame.new(top + Vector3.new(5, 5, 5)), Color3.fromRGB(240, 240, 240))
		part(flag, "Cloth", Vector3.new(0.2, 2.5, 4), flag.CFrame * CFrame.new(0, 3.5, 2.1), Color3.fromRGB(230, 120, 40), Enum.Material.Fabric).CanCollide = false
	end

	---------------------------------------------------------------- лес
	do
		local trees = Instance.new("Folder")
		trees.Name = "Trees"
		trees.Parent = static
		local placed = 0
		for _ = 1, 12000 do
			if placed >= 900 then
				break
			end
			local x = rng:NextNumber(-HALF + 100, HALF - 100)
			local z = rng:NextNumber(-HALF + 100, HALF - 100)
			local i = math.floor((x + HALF) / VOXEL)
			local j = math.floor((z + HALF) / VOXEL)
			local id = idx(i, j)
			local hh = built.height[id]
			local density = if hh < built.zone2H then 0.5 elseif hh < built.zone3H - 30 then 0.08 else 0
			local nearVillage = (Vector3.new(x, 0, z) - Vector3.new(village.X, 0, village.Z)).Magnitude < 120
			if rng:NextNumber() < density and built.road[id] < 0.1 and not built.water[id] and not built.ice[id] and not nearVillage then
				local winter = workspace:GetAttribute("Event") == "winter"
				MapKit.tree(trees, Vector3.new(x, hh - 1, z), rng:NextNumber(0.9, 1.5), rng, winter or hh > built.zone3H - 80)
				placed += 1
				if placed % 100 == 0 then
					task.wait()
				end
			end
		end
	end

	---------------------------------------------------------------- испытания в гнёздах
	local function ctx(key: string, kind: string)
		local k0 = built.at[key]
		local p, along, inward = frameAt(k0)
		-- точка по изгибу дороги: на off стадов вдоль от гнезда (минус = назад)
		local function follow(off: number): (Vector3, Vector3, Vector3)
			local k, left = k0, math.abs(off)
			local step = if off < 0 then -1 else 1
			while left > 0 and k + step >= 1 and k + step <= n do
				local d = (path[k + step] - path[k]).Magnitude
				if d >= left then
					local q, al, inw = frameAt(k)
					local pt = q:Lerp(path[k + step], left / d)
					return pt, al, inw
				end
				left -= d
				k += step
			end
			return frameAt(k)
		end
		return {
			follow = follow,
			parent = static,
			rng = rng,
			pos = p,
			along = along,
			inward = inward,
			variant = built.layout.diff[kind],
			roadHalf = POCKET_INNER,
			heightAt = h,
		}
	end
	-- первое гнездо зоны 1 (ключ "tree" исторический): глинистый подъём или оползень
	if built.layout.z1 == "slide" then
		Challenges.slide(ctx("tree", "tree"))
	else
		Challenges.clay(ctx("tree", "tree"))
	end
	Challenges.cave(ctx("cave", "cave"))
	local b = ctx("bridge", "bridge")
	b.gapHalf = built.ravineA.halfWidth
	Challenges.bridge(b)
	-- зона 2: водопад вместо грязи (решение автора 28.10.2026), гнездо прежнее
	Challenges.waterfall(ctx("mud", "mud"))
	local ib = ctx("ice", "ice")
	ib.gapHalf = built.ravineB.halfWidth
	Challenges.iceBridge(ib)
	local sb = ctx("snow", "snow")
	sb.gapHalf = CREVASSE.halfAlong
	sb.ledge = built.crevasse.ledge
	Challenges.snowBridge(sb)

	-- каменистый участок (решение автора 29.10.2026): не испытание, а чтобы показать подвеску.
	-- Между пещерой и первым лагерем ~100 стад дороги усыпаны вросшими камешками, машину трясёт.
	do
		local rubble = Instance.new("Folder")
		rubble.Name = "Rubble"
		rubble.Parent = static
		local kMid = (built.at.cave + built.at.camp1) // 2
		local colors = { Color3.fromRGB(190, 180, 166), Color3.fromRGB(165, 156, 144), Color3.fromRGB(210, 198, 180) }
		local placed = 0
		for k = kMid - 6, kMid + 6 do
			local p, along, inward = frameAt(k)
			local nextP = path[math.min(k + 1, n)]
			local segLen = (Vector3.new(nextP.X, 0, nextP.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude
			local half = built.half[k] - 1
			-- края участка реже: камни появляются и исчезают постепенно
			local dens = math.clamp(1 - (math.abs(k - kMid) - 4) / 3, 0.3, 1)
			for _ = 1, math.floor(segLen * half * 2 / 5 * dens) do
				local q = p + along * rng:NextNumber(0, segLen) + inward * rng:NextNumber(-half, half)
				local y = h(q.X, q.Z)
				-- круглый камень, вросший в землю: торчит только макушка ~0.35-0.55
				local d = rng:NextNumber(1.2, 2.4)
				local stick = rng:NextNumber(0.35, 0.55)
				local stone = MapKit.part(rubble, "Pebble", Vector3.new(d, d, d), CFrame.new(q.X, y - d / 2 + stick, q.Z), colors[rng:NextInteger(1, #colors)], Enum.Material.Rock)
				stone.Shape = Enum.PartType.Ball
				stone.CastShadow = false
				placed += 1
			end
		end
		rubble:SetAttribute("Count", placed)
	end

	-- ивент "Буря": ветер повалил деревья на дорогу (лёгкие, оттащить тросом или спихнуть)
	if workspace:GetAttribute("Event") == "storm" then
		local spots = {}
		local avoid = { built.at.tree, built.at.cave, built.at.bridge, built.at.mud, built.at.ice, built.at.snow, built.at.camp1, built.at.camp2, built.at.camp3 }
		local tries = 0
		while #spots < 3 and tries < 50 do
			tries += 1
			local k = rng:NextInteger(40, n - 40)
			local ok = true
			for _, f in avoid do
				if math.abs(k - f) < 25 then
					ok = false
				end
			end
			for _, other in spots do
				if math.abs(k - other) < 60 then
					ok = false
				end
			end
			if ok then
				table.insert(spots, k)
				local fc = ctx("tree", "tree")
				local p, along, inward = frameAt(k)
				fc.pos = p
				fc.along = along
				fc.inward = inward
				fc.variant = "easy"
				-- настоящее испытание "Дерево" временно переименовать, чтобы найти новое
				local real = static:FindFirstChild("Challenge_Tree")
				if real then
					real.Name = "Challenge_Tree_Real"
				end
				Challenges.tree(fc)
				local made = static:FindFirstChild("Challenge_Tree")
				if made then
					made.Name = "StormTree" -- не путать с испытанием "Дерево"
				end
				if real then
					real.Name = "Challenge_Tree"
				end
			end
		end
	end

	-- точки дороги (для карты на экране и тестового автопилота) и номера гнёзд
	do
		local HttpService = game:GetService("HttpService")
		local list = table.create(n)
		for k = 1, n do
			local p = path[k]
			list[k] = { math.floor(p.X * 10) / 10, math.floor(p.Y * 10) / 10, math.floor(p.Z * 10) / 10 }
		end
		local v = Instance.new("StringValue")
		v.Name = "RoadPath"
		v.Value = HttpService:JSONEncode(list)
		v.Parent = map
		for key, k in built.at do
			map:SetAttribute("At_" .. key, k)
		end
		local ledgeList = {}
		for _, p in built.crevasse.ledge do
			table.insert(ledgeList, { math.floor(p.X * 10) / 10, math.floor(p.Y * 10) / 10, math.floor(p.Z * 10) / 10 })
		end
		local lv = Instance.new("StringValue")
		lv.Name = "LedgePath"
		lv.Value = HttpService:JSONEncode(ledgeList)
		lv.Parent = map
	end
	-- для тестов и экрана итогов
	for kind, v in built.layout.diff do
		map:SetAttribute("Challenge_" .. kind, v)
	end
	return map
end

function Generator.bounds(): (Vector3, number)
	return Vector3.zero, SIZE
end

return Generator
