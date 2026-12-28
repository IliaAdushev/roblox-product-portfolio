--!strict
-- Генератор карты "Долина" (maps.md). Рельеф шумом + гора на севере + река поперёк + ОДНА дорога
-- к вершине (полулинейная миссия, как в RV There Yet?): испытания идут по порядку, между ними лагеря.
-- Карта всегда одинаковая (свой сид карты), разнообразие каждого заезда дают варианты по сиду заезда.
-- Порядок на дороге (доля пути): болото 0.10, пропасть 0.20, гребень и крутой спуск 0.30,
-- лагерь 1 0.40, река с мостом ~0.51, лагерь 2, упавшее дерево 0.65, обвал 0.72,
-- скользкий уступ 0.80, лагерь 3 0.87, вершина.
-- Строится при запуске, если в Workspace нет готовой папки Map. Потом её можно "запечь" в плейс
-- и доводить руками: тогда генератор пропускается.

local CollectionService = game:GetService("CollectionService")

local Generator = {}

local SIZE = 2400 -- стадов по стороне
local VOXEL = 4
local N = SIZE // VOXEL -- колонок по стороне
local HALF = SIZE / 2
local WATER = 6 -- уровень воды в реке
local SEED = 1337

local SUMMIT = Vector2.new(0, -820)
local CLIFF_HEIGHT = 12 -- стадов (~3.4 м): скользкий каменный уступ (~35°)
local DROP_HEIGHT = 20 -- стадов (~5.6 м): крутой спуск
local CHASM_WIDTH = 15 -- стадов (~4.2 м): пропасть, доски 8 м её перекрывают
-- где на дороге испытания (доля длины пути)
local AT = {
	bog = 0.10,
	chasm = 0.20,
	drop = 0.30,
	camp1 = 0.40,
	tree = 0.65,
	rockfall = 0.72,
	cliff = 0.80,
	camp3 = 0.87,
}
local cliffIndex = 0
local dropIndex = 0
local chasmIndex = 0
local START = Vector2.new(0, 960)

local function smoothstep(e0: number, e1: number, x: number): number
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function fbm(x: number, z: number, octaves: number): number
	local sum, amp, freq = 0, 1, 1 / 420
	for _ = 1, octaves do
		sum += math.noise(x * freq, z * freq, SEED * 0.01) * amp
		amp *= 0.5
		freq *= 2
	end
	return sum
end

local function riverZ(x: number): number
	return 150 + 80 * math.sin(x / 300) + 25 * math.sin(x / 97)
end

-- Базовая высота без дорог
local function baseHeight(x: number, z: number): number
	local h = 18 + fbm(x, z, 4) * 30
	-- гора: гаусс у вершины + гребни шумом
	local d2 = (x - SUMMIT.X) ^ 2 + (z - SUMMIT.Y) ^ 2
	local mountain = math.exp(-d2 / (2 * 430 ^ 2))
	h += 330 * mountain + mountain * fbm(x * 1.7, z * 1.7, 3) * 70
	-- край карты: невысокие холмы-стенки, чтобы не уезжали
	local edge = math.max(math.abs(x), math.abs(z))
	h += smoothstep(HALF - 160, HALF - 20, edge) * 90
	-- река
	local dr = math.abs(z - riverZ(x))
	local bed = WATER - 11
	h = h + (bed - h) * smoothstep(70, 22, dr)
	return h
end

export type Route = { id: string, points: { Vector2 }, maxGrade: number, ford: number? }

-- Дорога: опорные точки (x, z) от старта к вершине, макс. уклон (тангенс), глубина брода
local ROUTES: { Route } = {
	{
		id = "main",
		points = { START, Vector2.new(-220, 820), Vector2.new(-520, 560), Vector2.new(-560, 300), Vector2.new(-540, riverZ(-540)), Vector2.new(-520, -20), Vector2.new(-460, -300), Vector2.new(-300, -560), Vector2.new(-150, -720), SUMMIT },
		maxGrade = math.tan(math.rad(17)),
		ford = nil, -- глубокая река: мост (варианты)
	},
}
Generator.routes = ROUTES

local function catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: number): Vector2
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

local function samplePath(points: { Vector2 }, step: number): { Vector2 }
	local out = {}
	for i = 1, #points - 1 do
		local p0 = points[math.max(1, i - 1)]
		local p1, p2 = points[i], points[i + 1]
		local p3 = points[math.min(#points, i + 2)]
		local n = math.max(2, math.ceil((p2 - p1).Magnitude / step))
		for k = 0, n - 1 do
			table.insert(out, catmull(p0, p1, p2, p3, k / n))
		end
	end
	table.insert(out, points[#points])
	return out
end

local function idx(i: number, j: number): number
	return j * N + i + 1
end

local function colX(i: number): number
	return -HALF + (i + 0.5) * VOXEL
end

export type Built = {
	cliffIndex: number,
	dropIndex: number,
	chasmIndex: number,
	height: { number },
	road: { number }, -- 0..1 вес дороги
	roadOf: { string? },
	slick: { [number]: boolean }, -- колонки мокрого базальта (уступ): крутые места скользкие
	bog: Vector2, -- центр болота на дороге
	paths: { [string]: { Vector3 } }, -- точки дорог с высотой
	heightAt: (x: number, z: number) -> number,
}

function Generator.computeHeights(): Built
	local height = table.create(N * N, 0)
	local road = table.create(N * N, 0)
	local target = table.create(N * N, 0)
	local roadDist = table.create(N * N, math.huge)
	local slick: { [number]: boolean } = {}
	local roadOf: { string? } = {}
	for j = 0, N - 1 do
		local z = colX(j)
		for i = 0, N - 1 do
			height[idx(i, j)] = baseHeight(colX(i), z)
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
	local paths: { [string]: { Vector3 } } = {}
	for _, route in ROUTES do
		local pts = samplePath(route.points, 8)
		-- профиль высоты дороги: берём рельеф, сглаживаем, ограничиваем уклон
		local prof = {}
		for k, p in pts do
			local h = hAt(p.X, p.Y)
			local dr = math.abs(p.Y - riverZ(p.X))
			if dr < 70 then
				if route.ford then
					-- брод на заданной глубине
					h = h + ((WATER - route.ford) - h) * smoothstep(70, 24, dr)
				else
					-- мост или паром: пологий съезд к самой воде (пристани), глубоко только посередине
					h = h + ((WATER + 0.8) - h) * smoothstep(80, 34, dr)
					if dr < 26 then
						h = WATER - 11
					end
				end
			end
			prof[k] = h
		end
		for _ = 1, 3 do
			for k = 2, #prof - 1 do
				prof[k] = (prof[k - 1] + prof[k] * 2 + prof[k + 1]) / 4
			end
		end
		for k = 2, #prof do
			local ds = (pts[k] - pts[k - 1]).Magnitude
			prof[k] = math.clamp(prof[k], prof[k - 1] - route.maxGrade * ds, prof[k - 1] + route.maxGrade * ds)
		end
		for k = #prof - 1, 1, -1 do
			local ds = (pts[k] - pts[k + 1]).Magnitude
			prof[k] = math.clamp(prof[k], prof[k + 1] - route.maxGrade * ds, prof[k + 1] + route.maxGrade * ds)
		end
		-- уступ: склон ~35° за 4 отрезка (вместе с уклоном дороги), покрыт мокрым базальтом.
		-- Своим ходом колёса скользят, лебёдкой затащить можно (отвесную стенку нельзя и в жизни)
		local slickFrom, slickTo = math.huge, -math.huge
		if route.id == "main" then
			local stepAt = math.floor(#prof * AT.cliff)
			slickFrom, slickTo = stepAt, stepAt + 4
			for k = stepAt + 1, #prof do
				prof[k] += CLIFF_HEIGHT * math.min(1, (k - stepAt) / 4)
			end
			cliffIndex = stepAt
		end
		-- пологий подъём на гребень и крутой спуск (~40°): пониженная или страховка тросом
		if route.id == "main" then
			local dropAt = math.floor(#prof * AT.drop)
			local climb = 10
			for k = dropAt - climb, dropAt + 1 do
				if k >= 1 then
					-- подъём, ровная площадка наверху (чтобы не сесть брюхом на гребень), спуск за 2 точки (~45°)
					prof[k] += if k <= dropAt
						then DROP_HEIGHT * math.min(1, (k - (dropAt - climb)) / (climb - 3))
						else DROP_HEIGHT * 0.5
				end
			end
			dropIndex = dropAt
			chasmIndex = math.floor(#prof * AT.chasm)
		end
		local list = {}
		-- точки для раскатки: между соседними добавляем промежуточные, чтобы дорога шла плавно,
		-- а не ступеньками (на крутых местах чаще)
		local raster: { { p: Vector2, h: number, slick: boolean } } = {}
		for k, p in pts do
			table.insert(list, Vector3.new(p.X, prof[k], p.Y))
			table.insert(raster, { p = p, h = prof[k], slick = k > slickFrom and k < slickTo })
			local nextP = pts[k + 1]
			if nextP then
				local dh = math.abs(prof[k + 1] - prof[k])
				local subs = if dh <= 3 then 1 else 3
				for m = 1, subs do
					local a = m / (subs + 1)
					table.insert(raster, {
						p = p:Lerp(nextP, a),
						h = prof[k] + (prof[k + 1] - prof[k]) * a,
						slick = k >= slickFrom and k < slickTo,
					})
				end
			end
		end
		for n, rp in raster do
			if n % 80 == 0 then
				task.wait()
			end
			local p = rp.p
			-- раскатать дорогу по колонкам вокруг точки
			local ci = math.floor((p.X + HALF) / VOXEL)
			local cj = math.floor((p.Y + HALF) / VOXEL)
			-- у переправы без брода (мост/паром) дорога шире: пологие пристани, без скальных стен
			local wide = route.ford == nil and math.abs(p.Y - riverZ(p.X)) < 90
			local r = if wide then 18 else 9
			local inner = if wide then 40 else 12
			local outer = if wide then 70 else 34
			for dj = -r, r do
				for di = -r, r do
					local i, j = ci + di, cj + dj
					if i >= 0 and i < N and j >= 0 and j < N then
						local d = math.sqrt(di * di + dj * dj) * VOXEL
						local w = smoothstep(outer, inner, d)
						local id = idx(i, j)
						if rp.slick and d < 26 then
							slick[id] = true
						end
						-- при равном весе берём ближнюю точку: края уступов ровные поперёк дороги, а не дугой
						if w > road[id] or (w == road[id] and d < roadDist[id]) then
							road[id] = w
							roadDist[id] = d
							target[id] = rp.h
							if w > 0.6 then
								roadOf[id] = route.id
							end
						end
					end
				end
			end
		end
		paths[route.id] = list
		task.wait()
	end
	for k = 1, N * N do
		local w = road[k]
		if w > 0 then
			height[k] = height[k] + (target[k] - height[k]) * w
		end
	end
	-- пропасть поперёк дороги: 4 м шириной, глубокая. Перекрыть досками (8 м) или объехать
	local westPath = paths.main
	if westPath and chasmIndex > 1 then
		local c = westPath[chasmIndex]
		local nextP = westPath[chasmIndex + 1]
		local along = Vector3.new(nextP.X - c.X, 0, nextP.Z - c.Z).Unit
		local across = Vector3.new(-along.Z, 0, along.X)
		local ci = math.floor((c.X + HALF) / VOXEL)
		local cj = math.floor((c.Z + HALF) / VOXEL)
		for dj = -12, 12 do
			for di = -12, 12 do
				local i, j = ci + di, cj + dj
				if i >= 0 and i < N and j >= 0 and j < N then
					local off = Vector3.new(colX(i) - c.X, 0, colX(j) - c.Z)
					if math.abs(off:Dot(along)) < CHASM_WIDTH / 2 and math.abs(off:Dot(across)) < 34 then
						local id = idx(i, j)
						height[id] = math.min(height[id], c.Y - 26)
						road[id] = 0
					end
				end
			end
		end
	end
	return {
		cliffIndex = cliffIndex,
		dropIndex = dropIndex,
		chasmIndex = chasmIndex,
		height = height,
		road = road,
		roadOf = roadOf,
		slick = slick,
		bog = Vector2.new(paths.main[math.floor(#paths.main * AT.bog)].X, paths.main[math.floor(#paths.main * AT.bog)].Z),
		paths = paths,
		heightAt = function(x: number, z: number): number
			return hAt(x, z)
		end,
	}
end

-- Материал поверхности колонки
local function surfaceMaterial(built: Built, i: number, j: number): Enum.Material
	local id = idx(i, j)
	local h = built.height[id]
	local x, z = colX(i), colX(j)
	local hx = built.height[idx(math.min(i + 1, N - 1), j)] - built.height[idx(math.max(i - 1, 0), j)]
	local hz = built.height[idx(i, math.min(j + 1, N - 1))] - built.height[idx(i, math.max(j - 1, 0))]
	local slope = math.deg(math.atan(math.sqrt(hx * hx + hz * hz) / (2 * VOXEL)))
	local dr = math.abs(z - riverZ(x))
	local isRoad = built.road[id] > 0.6
	if h > 250 + fbm(x, z, 2) * 25 then
		return if slope > 40 then Enum.Material.Rock else Enum.Material.Snow
	end
	if built.slick[id] and slope > 24 then
		return Enum.Material.Basalt -- мокрый базальт на уступе: скользко (Surfaces)
	end
	if slope > 38 then
		return Enum.Material.Rock
	end
	if dr < 60 and h < WATER + 4 then
		return if isRoad then Enum.Material.Slate else Enum.Material.Sand
	end
	-- болото на дороге (первое испытание)
	if (Vector2.new(x, z) - built.bog).Magnitude < 60 + fbm(x, z, 2) * 25 then
		return Enum.Material.Mud
	end
	if isRoad then
		return if h > 180 then Enum.Material.Rock else Enum.Material.Ground
	end
	-- песок на востоке, лес (лиственная трава) на западе
	if x > 380 and z > 200 and z < 700 then
		return Enum.Material.Sand
	end
	if x < -300 and z > -500 and z < 600 then
		return Enum.Material.LeafyGrass
	end
	if slope > 26 then
		return Enum.Material.Ground
	end
	return Enum.Material.Grass
end

-- Записать рельеф в Terrain кусками по 64x64 колонки
function Generator.writeTerrain(built: Built)
	local terrain = workspace.Terrain
	local CH = 64
	local BOTTOM = -40
	for cj = 0, N - 1, CH do
		for ci = 0, N - 1, CH do
			local maxH = BOTTOM
			for j = cj, math.min(cj + CH, N) - 1 do
				for i = ci, math.min(ci + CH, N) - 1 do
					maxH = math.max(maxH, built.height[idx(i, j)])
				end
			end
			local top = math.max(maxH, WATER) + 8
			local ny = math.ceil((top - BOTTOM) / VOXEL)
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
					local h = built.height[idx(i, j)]
					local surface = surfaceMaterial(built, i, j)
					local x, z = colX(i), colX(j)
					local inRiver = math.abs(z - riverZ(x)) < 75
					for b = 1, ny do
						local yc = BOTTOM + (b - 0.5) * VOXEL
						local occ = math.clamp((h - yc) / VOXEL + 0.5, 0, 1)
						if occ > 0 then
							mcol[b][c] = if h - yc < 6 then surface else Enum.Material.Ground
							ocol[b][c] = occ
						elseif inRiver and yc < WATER then
							mcol[b][c] = Enum.Material.Water
							ocol[b][c] = 1
						end
					end
				end
				mats[a] = mcol
				occs[a] = ocol
			end
			local region = Region3.new(
				Vector3.new(-HALF + ci * VOXEL, BOTTOM, -HALF + cj * VOXEL),
				Vector3.new(-HALF + (ci + nx) * VOXEL, BOTTOM + ny * VOXEL, -HALF + (cj + nz) * VOXEL)
			)
			terrain:WriteVoxels(region, VOXEL, mats, occs)
			task.wait()
		end
	end
end

---------------------------------------------------------------- объекты карты

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Ёлка в blocky-стиле: ствол (точка лебёдки) + 3 ступени кроны
local function tree(parent: Instance, pos: Vector3, scale: number, rng: Random)
	local m = Instance.new("Model")
	m.Name = "Tree"
	local trunk = part(m, "Trunk", Vector3.new(1.6, 14, 1.6) * scale, CFrame.new(pos + Vector3.new(0, 6 * scale, 0)), Color3.fromRGB(92, 64, 44), Enum.Material.Wood)
	CollectionService:AddTag(trunk, "WinchPoint")
	local green = Color3.fromRGB(40 + rng:NextInteger(0, 20), 92 + rng:NextInteger(0, 30), 50)
	for k = 1, 3 do
		local w = (10 - k * 2.4) * scale
		local crown = part(m, "Crown", Vector3.new(w, 4 * scale, w), CFrame.new(pos + Vector3.new(0, (6 + k * 3.6) * scale, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0), green)
		crown.CanCollide = false
		crown.CastShadow = true
	end
	m.PrimaryPart = trunk
	m.Parent = parent
end

local function cabin(parent: Instance, id: string, pos: Vector3, facing: Vector3)
	local m = Instance.new("Model")
	m.Name = "Cabin_" .. id
	local cf = CFrame.lookAt(pos, pos + Vector3.new(facing.X, 0, facing.Z))
	local floor = part(m, "Floor", Vector3.new(18, 2, 16), cf * CFrame.new(0, 0, 0), Color3.fromRGB(110, 84, 58), Enum.Material.WoodPlanks)
	part(m, "Walls", Vector3.new(15, 9, 13), cf * CFrame.new(0, 5.5, 0), Color3.fromRGB(150, 108, 70), Enum.Material.WoodPlanks)
	part(m, "RoofL", Vector3.new(9.5, 1.2, 17), cf * CFrame.new(-4, 11, 0) * CFrame.Angles(0, 0, math.rad(28)), Color3.fromRGB(150, 60, 50))
	part(m, "RoofR", Vector3.new(9.5, 1.2, 17), cf * CFrame.new(4, 11, 0) * CFrame.Angles(0, 0, math.rad(-28)), Color3.fromRGB(150, 60, 50))
	part(m, "Door", Vector3.new(3.4, 6.5, 0.4), cf * CFrame.new(0, 4.2, -6.6), Color3.fromRGB(80, 56, 36), Enum.Material.Wood)
	part(m, "Chimney", Vector3.new(2, 5, 2), cf * CFrame.new(4, 13, 3), Color3.fromRGB(120, 110, 100), Enum.Material.Cobblestone)
	local spawnPart = part(m, "Spawn", Vector3.new(8, 1, 14), cf * CFrame.new(0, 0.5, -26), Color3.new())
	spawnPart.Transparency = 1
	spawnPart.CanCollide = false
	spawnPart.CanQuery = false
	m.PrimaryPart = floor
	m:SetAttribute("PoiId", id)
	m.Parent = parent
	CollectionService:AddTag(m, "Cabin")
end

-- Табличка-подсказка у головоломки (размер в стадах, видно издалека)
local function sign(parent: Instance, text: string, pos: Vector3)
	local post = part(parent, "Sign", Vector3.new(0.6, 8, 0.6), CFrame.new(pos + Vector3.new(0, 4, 0)), Color3.fromRGB(110, 80, 50), Enum.Material.Wood)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(16, 3.2)
	gui.StudsOffset = Vector3.new(0, 6, 0)
	gui.MaxDistance = 220
	gui.Parent = post
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(245, 235, 210)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.fromRGB(50, 40, 30)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = text
	label.Parent = gui
	local c = Instance.new("UICorner")
	c.Parent = label
end

-- Построить папку Map со всеми объектами. Возвращает её.
function Generator.buildObjects(built: Built): Folder
	local rng = Random.new(SEED)
	local map = Instance.new("Folder")
	map.Name = "Map"
	map:SetAttribute("Routes", "main")
	local static = Instance.new("Folder")
	static.Name = "Static"
	static.Parent = map
	local variants = Instance.new("Folder")
	variants.Name = "Variants"
	variants.Parent = map
	local points = Instance.new("Folder")
	points.Name = "Points"
	points.Parent = map
	local h = built.heightAt
	local function ground(x: number, z: number): Vector3
		return Vector3.new(x, h(x, z), z)
	end

	-- старты (3 точки, RunBuilder выберет одну): по 4 места для машин
	for s, base in { Vector2.new(0, 960), Vector2.new(-140, 930), Vector2.new(150, 930) } do
		local area = Instance.new("Folder")
		area.Name = "Start" .. s
		area.Parent = points
		CollectionService:AddTag(area, "StartArea")
		for k = 1, 4 do
			local p = ground(base.X - 30 + k * 12, base.Y)
			local pad = part(area, "CarSpawn" .. k, Vector3.new(10, 1, 16), CFrame.lookAt(p + Vector3.new(0, 0.5, 0), p + Vector3.new(0, 0.5, -20)), Color3.new())
			pad.Transparency = 1
			pad.CanCollide = false
			pad.CanQuery = false
		end
	end

	-- финал миссии: площадка под метеостанцию на вершине
	map:SetAttribute("MissionTitle", "Метеостанция на вершине")
	local top = ground(SUMMIT.X, SUMMIT.Y)
	local goal = part(points, "StationSite", Vector3.new(8, 1, 8), CFrame.new(top + Vector3.new(0, 0.5, 0)), Color3.fromRGB(255, 205, 90), Enum.Material.Neon)
	goal.Transparency = 0.4
	goal.CanCollide = false
	goal:SetAttribute("Title", "Установить метеостанцию")
	goal:SetAttribute("Reward", 100)
	goal:SetAttribute("InstallSeconds", 10)
	CollectionService:AddTag(goal, "MissionGoal")
	local flag = part(points, "SiteFlag", Vector3.new(0.4, 10, 0.4), CFrame.new(top + Vector3.new(5, 5, 5)), Color3.fromRGB(240, 240, 240))
	part(flag, "Cloth", Vector3.new(0.2, 2.5, 4), flag.CFrame * CFrame.new(0, 3.5, 2.1), Color3.fromRGB(230, 120, 40), Enum.Material.Fabric).CanCollide = false

	-- этапы миссии = лагеря на дороге (как заправки-чекпоинты в RV There Yet?):
	-- ремонт, снаряжение, возрождение, монеты за этап
	local mainPath = built.paths.main
	local riverK = 1
	do
		local best = math.huge
		for i, p in mainPath do
			local d = math.abs(p.Z - riverZ(p.X))
			if d < best then
				best, riverK = d, i
			end
		end
	end
	local stageDefs = {
		{ order = 1, title = "Лесной лагерь", k = math.floor(#mainPath * AT.camp1) },
		{ order = 2, title = "Переправа через реку", k = math.min(#mainPath, riverK + 16) },
		{ order = 3, title = "Перевал", k = math.floor(#mainPath * AT.camp3) },
	}
	for _, def in stageDefs do
		local k = def.k
		local p = mainPath[k]
		local marker = part(points, "Stage" .. def.order, Vector3.new(1, 1, 1), CFrame.new(p + Vector3.new(0, 2, 0)), Color3.new())
		marker.Transparency = 1
		marker.CanCollide = false
		marker.CanQuery = false
		marker:SetAttribute("Order", def.order)
		marker:SetAttribute("Title", def.title)
		marker:SetAttribute("Reward", 25)
		CollectionService:AddTag(marker, "MissionStage")
		local nextP = mainPath[math.min(#mainPath, k + 1)]
		local dir = Vector3.new(nextP.X - p.X, 0, nextP.Z - p.Z)
		if dir.Magnitude < 0.1 then
			dir = Vector3.new(0, 0, -1)
		end
		local side = Vector3.new(-dir.Z, 0, dir.X).Unit
		local campPos = p + side * 34
		cabin(static, "s" .. def.order, Vector3.new(campPos.X, h(campPos.X, campPos.Z) + 1, campPos.Z), -side)
	end

	-- лагерь на старте (остальные лагеря стоят на этапах миссии, см. выше)
	do
		local p = ground(70, 900)
		cabin(static, "start", p + Vector3.new(0, 1, 0), Vector3.new(0, 0, -1))
	end

	-- лес и одиночные деревья
	local trees = Instance.new("Folder")
	trees.Name = "Trees"
	trees.Parent = static
	local placed = 0
	for _ = 1, 9000 do
		if placed >= 700 then
			break
		end
		local x = rng:NextNumber(-HALF + 120, HALF - 120)
		local z = rng:NextNumber(-HALF + 120, HALF - 120)
		local i = math.floor((x + HALF) / VOXEL)
		local j = math.floor((z + HALF) / VOXEL)
		local id = idx(i, j)
		local hh = built.height[id]
		local forest = x < -300 and z > -500 and z < 600
		local density = if forest then 0.55 else 0.08
		if
			rng:NextNumber() < density
			and built.road[id] < 0.15
			and hh > WATER + 2
			and hh < 240
			and math.abs(z - riverZ(x)) > 70
			and (Vector2.new(x, z) - built.bog).Magnitude > 75
		then
			tree(trees, Vector3.new(x, hh - 1, z), rng:NextNumber(0.9, 1.5), rng)
			placed += 1
			if placed % 100 == 0 then
				task.wait()
			end
		end
	end

	-- обрыв: деревья и столб наверху уступа (зацепиться лебёдкой)
	do
		local path = built.paths.main
		local ledge = path[math.min(#path, built.cliffIndex + 4)]
		local nextP = path[math.min(#path, built.cliffIndex + 5)]
		local dir = Vector3.new(nextP.X - ledge.X, 0, nextP.Z - ledge.Z).Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		tree(static, ledge + dir * 8 + side * 16 - Vector3.new(0, 1, 0), 1.3, rng)
		tree(static, ledge + dir * 8 - side * 16 - Vector3.new(0, 1, 0), 1.3, rng)
		-- столб наверху, сбоку от колеи: лебёдка дотягивает машину целиком на ровное
		-- (от подножия ~13 м, трос 15 м)
		local postXZ = ledge + dir * 16 + side * 7
		local post = part(static, "CliffPost", Vector3.new(1.2, 10, 1.2), CFrame.new(postXZ.X, built.heightAt(postXZ.X, postXZ.Z) + 3, postXZ.Z), Color3.fromRGB(230, 170, 40), Enum.Material.Metal)
		CollectionService:AddTag(post, "WinchPoint")
	end

	-- болото: деревья по краям, чтобы вытаскивать себя лебёдкой
	do
		local k = math.floor(#mainPath * AT.bog)
		local p = mainPath[k]
		local nextP = mainPath[k + 1]
		local along = Vector3.new(nextP.X - p.X, 0, nextP.Z - p.Z).Unit
		local across = Vector3.new(-along.Z, 0, along.X)
		-- деревья вдоль всего болота через ~30 стадов, по обе стороны: трос (15 м) всегда достаёт
		for _, off in {
			Vector2.new(-90, 20),
			Vector2.new(-70, -22),
			Vector2.new(-40, 22),
			Vector2.new(-10, -24),
			Vector2.new(20, 20),
			Vector2.new(50, -22),
			Vector2.new(80, 22),
			Vector2.new(100, -20),
		} do
			local q = p + along * off.X + across * off.Y
			tree(static, Vector3.new(q.X, h(q.X, q.Z) - 1, q.Z), 1.2, rng)
		end
		sign(static, "Грязь! Пониженная (Q) и блокировка (B), не буксуй. Застрял: трос (E) или друг вытянет", p - along * 80 + across * 16)
		-- в середине трясина: глубже клиренса, без троса не выехать
		local deep = part(static, "DeepMud", Vector3.new(70, 30, 80), CFrame.lookAt(p, p + along), Color3.new())
		deep.Transparency = 1
		deep.CanCollide = false
		deep.CanQuery = false
		deep.CanTouch = false
		CollectionService:AddTag(deep, "DeepMud")
	end

	-- пропасть (доски) и крутой спуск (пониженная, страховка тросом)
	do
		local path = built.paths.main
		local function sideOf(k: number): (Vector3, Vector3)
			local a = path[k]
			local b = path[math.min(#path, k + 1)]
			local along = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
			return along, Vector3.new(-along.Z, 0, along.X)
		end
		local chasm = path[built.chasmIndex]
		local along, across = sideOf(built.chasmIndex)
		sign(static, "Пропасть! Положи доски (1) или ищи объезд", chasm - along * 30 + across * 18)
		-- деревья на той стороне: можно перетянуть машину тросом по доскам
		tree(static, chasm + along * 30 + across * 22 - Vector3.new(0, 1, 0), 1.2, rng)
		tree(static, chasm + along * 30 - across * 22 - Vector3.new(0, 1, 0), 1.2, rng)
		local drop = path[built.dropIndex]
		local dAlong, dAcross = sideOf(built.dropIndex)
		-- столб позади площадки, у края дороги: трос держит машину сзади, а не сбоку
		local dpXZ = path[math.max(1, built.dropIndex - 2)] + dAcross * 4
		local post = part(static, "DescentPost", Vector3.new(1.2, 10, 1.2), CFrame.new(dpXZ.X, built.heightAt(dpXZ.X, dpXZ.Z) + 3, dpXZ.Z), Color3.fromRGB(230, 170, 40), Enum.Material.Metal)
		CollectionService:AddTag(post, "WinchPoint")
		sign(static, "Крутой спуск! Пониженная (Q) и медленно. Страховка: трос за столб (E), отпускать (F)", drop - dAlong * 20 - dAcross * 16)
	end
	do
		local path = built.paths.main
		local ledge = path[math.min(#path, built.cliffIndex)]
		local a = path[math.max(1, built.cliffIndex - 4)]
		local along = Vector3.new(ledge.X - a.X, 0, ledge.Z - a.Z).Unit
		sign(static, "Скользкий уступ! Лебёдкой за столб наверху (E, держать). Первый потом тянет друзей", ledge - along * 26 + Vector3.new(-along.Z, 0, along.X) * 16)
	end

	---------------------------------------------------------------- варианты (maps.md)
	local function group(name: string): Folder
		local g = Instance.new("Folder")
		g.Name = name
		g.Parent = variants
		return g
	end
	local function option(g: Folder, name: string, weight: number, blocks: string?): Folder
		local o = Instance.new("Folder")
		o.Name = name
		o:SetAttribute("Weight", weight)
		if blocks then
			o:SetAttribute("Blocks", blocks)
		end
		o.Parent = g
		return o
	end
	-- 1. Мост через реку: целый (хлипкий, по одному) или рухнул (провал под доски)
	local westPath = built.paths.main
	local crossK = 1
	local best = math.huge
	for k, p in westPath do
		local d = math.abs(p.Z - riverZ(p.X))
		if d < best then
			best, crossK = d, k
		end
	end
	-- концы моста: пристани, где дорога выходит к воде (над водой с обеих сторон)
	local sIdx, nIdx = math.max(1, crossK - 12), math.min(#westPath, crossK + 12)
	for k = crossK, 1, -1 do
		if westPath[k].Y > WATER + 0.5 then
			sIdx = k
			break
		end
	end
	for k = crossK, #westPath do
		if westPath[k].Y > WATER + 0.5 then
			nIdx = k
			break
		end
	end
	local a = westPath[sIdx]
	local b = westPath[nIdx]
	local g1 = group("WestBridge")
	local intact = option(g1, "Intact", 2)
	local bridgeModel = Instance.new("Model")
	bridgeModel.Name = "FragileBridge"
	bridgeModel:SetAttribute("MaxCars", 1)
	bridgeModel:SetAttribute("HeavyBreaks", true)
	bridgeModel.Parent = intact
	CollectionService:AddTag(bridgeModel, "FragileBridge")
	local deckY = WATER + 3
	-- тянем мост в обе стороны, пока земля не поднимется до настила (мост от берега до берега)
	local spanDir = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
	local function bankEnd(from: Vector3, outward: Vector3): Vector3
		local p = Vector3.new(from.X, deckY, from.Z)
		for _ = 1, 40 do
			if h(p.X, p.Z) >= deckY - 0.2 then
				break
			end
			p += outward * 2
		end
		return p + outward * 3
	end
	local flatA = bankEnd(a, -spanDir)
	local flatB = bankEnd(b, spanDir)
	local mid = (flatA + flatB) / 2
	local deck = part(bridgeModel, "Deck", Vector3.new(16, 1.4, (flatB - flatA).Magnitude), CFrame.lookAt(Vector3.new(mid.X, deckY, mid.Z), flatB), Color3.fromRGB(150, 110, 70), Enum.Material.WoodPlanks)
	for _, side in { -1, 1 } do
		part(bridgeModel, "Rail", Vector3.new(0.6, 2.5, deck.Size.Z), deck.CFrame * CFrame.new(side * 7.6, 1.9, 0), Color3.fromRGB(110, 80, 50), Enum.Material.Wood)
	end
	-- рухнувший мост: середина пролёта (~5 м) обвалилась, перекрыть досками (8 м)
	local broken = option(g1, "Broken", 1)
	local gapHalf = 9
	local spanHalf = deck.Size.Z / 2
	for _, sideSign in { -1, 1 } do
		local len = spanHalf - gapHalf
		local piece = part(broken, "DeckPiece", Vector3.new(16, 1.4, len), deck.CFrame * CFrame.new(0, 0, sideSign * (gapHalf + len / 2)), Color3.fromRGB(150, 110, 70), Enum.Material.WoodPlanks)
		for _, railSide in { -1, 1 } do
			part(broken, "Rail", Vector3.new(0.6, 2.5, len), piece.CFrame * CFrame.new(railSide * 7.6, 1.9, 0), Color3.fromRGB(110, 80, 50), Enum.Material.Wood)
		end
		-- обломанные доски свисают в провал
		local broke = part(broken, "BrokenBoards", Vector3.new(14, 0.6, 4), piece.CFrame * CFrame.new(0, -1.6, -sideSign * (len / 2 + 1.2)) * CFrame.Angles(math.rad(sideSign * 35), 0, 0), Color3.fromRGB(120, 90, 60), Enum.Material.WoodPlanks)
		broke.CanCollide = false
	end
	sign(broken, "Мост провалился! Положи доски (1) через провал", Vector3.new(a.X, a.Y, a.Z) - (b - a).Unit * 12 + Vector3.new(0, 0, 0))

	-- 2. Обвал на серпантине: камни оттаскиваются лебёдкой
	local rockAt = mainPath[math.floor(#mainPath * AT.rockfall)]
	local g2 = group("Rockfall")
	option(g2, "Clear", 1)
	local fall = option(g2, "Rockfall", 2)
	for k = 1, 7 do
		local boulder = part(fall, "Boulder", Vector3.new(1, 1, 1) * rng:NextNumber(5, 9), CFrame.new(rockAt + Vector3.new(rng:NextNumber(-12, 12), 2, rng:NextNumber(-10, 10))) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0), Color3.fromRGB(110, 108, 104), Enum.Material.Rock)
		boulder.Name = "Boulder" .. k
		-- камень можно оттащить лебёдкой (тяжёлый, но не закреплён)
		boulder.Anchored = false
		boulder.CustomPhysicalProperties = PhysicalProperties.new(0.35, 0.5, 0, 1, 1)
		CollectionService:AddTag(boulder, "WinchPoint")
		CollectionService:AddTag(boulder, "Obstacle")
	end
	do
		local nextP = mainPath[math.floor(#mainPath * AT.rockfall) + 1]
		local along = Vector3.new(nextP.X - rockAt.X, 0, nextP.Z - rockAt.Z).Unit
		sign(fall, "Обвал! Оттащи камни лебёдкой (E за камень)", rockAt - along * 40 + Vector3.new(-along.Z, 0, along.X) * 16)
	end
	-- 3. Упавшее дерево поперёк дороги: оттащить лебёдкой
	local treeK = math.floor(#mainPath * AT.tree)
	local logAt = mainPath[treeK]
	local logDir = mainPath[treeK + 1] - logAt
	local g3 = group("FallenTree")
	option(g3, "Clear", 1)
	local fallen = option(g3, "Fallen", 2)
	local across = Vector3.new(-logDir.Z, 0, logDir.X).Unit
	local log = part(fallen, "Log", Vector3.new(4, 4, 40), CFrame.lookAt(logAt + Vector3.new(0, 2.2, 0), logAt + Vector3.new(0, 2.2, 0) + across), Color3.fromRGB(92, 64, 44), Enum.Material.Wood)
	-- бревно оттаскивается лебёдкой
	log.Anchored = false
	log.CustomPhysicalProperties = PhysicalProperties.new(0.28, 0.45, 0, 1, 1) -- легче машины: оттаскивается
	CollectionService:AddTag(log, "WinchPoint")
	CollectionService:AddTag(log, "Obstacle")
	do
		local along = Vector3.new(logDir.X, 0, logDir.Z).Unit
		sign(fallen, "Дерево упало! Зацепи тросом (E) и оттащи", logAt - along * 40 + across * 16)
	end
	-- 4. Разлив болота: больше грязи (TerrainOp)
	local g4 = group("BogFlood")
	option(g4, "Normal", 2)
	local wet = option(g4, "Wet", 1)
	local bog = ground(built.bog.X, built.bog.Y)
	local op = part(wet, "MudOp", Vector3.new(170, 6, 170), CFrame.new(bog.X, bog.Y - 1, bog.Z), Color3.new())
	op.Transparency = 1
	op.CanCollide = false
	op.CanQuery = false
	op:SetAttribute("TerrainOp", "Mud")

	return map
end

function Generator.bounds(): (Vector3, number)
	return Vector3.zero, SIZE
end

return Generator
