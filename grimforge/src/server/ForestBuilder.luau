--!strict
-- Карта «Лес» (задача Ф2). Собирает Workspace/Forest каждый забег заново, расстановка случайная.
-- Правила карт (документ «Карты: общие правила»): ровный пол, объекты по сетке слотов (в слоте не больше
-- одного, большие занимают 2 на 2), случайный поворот и размер, пусто вокруг точки появления,
-- никаких закрытых карманов (проверяется заливкой из центра), по краю чаща, невидимая стена и туман.
-- Числа: Config.Forest. Модели: ReplicatedStorage/Models/Forest.
-- Пересобрать в Studio: require(game.ServerScriptService.ForestBuilder).Build()

local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local SceneKit = require(script.Parent:WaitForChild("SceneKit"))

type Obstacle = { c: Vector3, u: Vector3, v: Vector3, hu: number, hv: number }

export type Result = {
	model: Model,
	obstacles: { Obstacle },
	floorTop: number,
	center: Vector3,
	wallAt: number,
	objects: number, -- объектов внутри карты (без чащи и декора)
	trees: number, -- деревьев всего (вместе с группами и чащей)
	pockets: number, -- свободных клеток, куда не дойти из центра (должно быть 0)
	removed: number, -- сколько объектов убрано, чтобы открыть карманы
	yards: { { c: Vector3, r: number, s: number, gates: { { dir: Vector3, half: number } } } }, -- П2: дворы руин (входы для врагов)
}

local ForestBuilder = {}

local F = Config.Forest

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- След модели у земли: что твёрдое в полосе высот Footprint.Low..High над полом. Считается пробами по сетке
-- один раз на модель (по настоящей форме столкновений, не по рамке: у сосен ствол наклонный, рамка 27 на 29,
-- а у земли ствол 3-4 студа). Прямоугольники в осях модели (a вдоль RightVector, b вдоль LookVector), масштаб 1.
type Rect = { a0: number, a1: number, b0: number, b1: number }
local footprints: { [string]: { Rect } } = {}

local function footprintOf(name: string): { Rect }
	local cached = footprints[name]
	if cached then
		return cached
	end
	local FP = F.Footprint
	local template = SceneKit.findModel(name)
	local m = template:Clone()
	m:ScaleTo(1)
	local root = m.PrimaryPart :: BasePart
	local base = FP.ProbeAt
	m:PivotTo(CFrame.new(0, base + root.Size.Y / 2, 0))
	local parts = {}
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.CanCollide and p.Name ~= "Root" then
			table.insert(parts, p)
		end
	end
	local rects: { Rect } = {}
	if #parts > 0 then
		m.Parent = workspace
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Include
		op.FilterDescendantsInstances = parts
		local probe = Instance.new("Part")
		probe.Anchored = true
		probe.Size = Vector3.new(FP.Cell, FP.High - FP.Low, FP.Cell)
		local _, size = m:GetBoundingBox()
		local na = math.ceil((size.X / 2 + FP.Cell) / FP.Cell)
		local nb = math.ceil((size.Z / 2 + FP.Cell) / FP.Cell)
		-- занятые клетки по рядам b, в ряду отрезки подряд по a; одинаковые отрезки соседних рядов сливаются
		local open: { [string]: Rect } = {}
		for ib = -nb, nb do
			local runs: { { number } } = {}
			local start: number? = nil
			for ia = -na, na + 1 do
				local hit = false
				if ia <= na then
					-- a = X, b = LookVector = -Z (поворота у пробной модели нет)
					probe.CFrame =
						CFrame.new(ia * FP.Cell, base + (FP.Low + FP.High) / 2, -ib * FP.Cell)
					hit = #workspace:GetPartsInPart(probe, op) > 0
				end
				if hit and not start then
					start = ia
				elseif not hit and start then
					table.insert(runs, { start, ia - 1 })
					start = nil
				end
			end
			local nextOpen: { [string]: Rect } = {}
			for _, r in runs do
				local k = r[1] .. ":" .. r[2]
				local rect = open[k]
				if rect then
					rect.b1 = (ib + 0.5) * FP.Cell
				else
					rect = {
						a0 = (r[1] - 0.5) * FP.Cell,
						a1 = (r[2] + 0.5) * FP.Cell,
						b0 = (ib - 0.5) * FP.Cell,
						b1 = (ib + 0.5) * FP.Cell,
					}
					table.insert(rects, rect)
				end
				nextOpen[k] = rect
			end
			open = nextOpen
		end
		probe:Destroy()
	end
	m:Destroy()
	footprints[name] = rects
	return rects
end

-- твёрдые части модели у земли (по ним враги скользят и считаются карманы) в виде прямоугольников сверху
local function obstaclesOf(m: Model): { Obstacle }
	local pivot = m:GetPivot()
	local u = flat(pivot.RightVector).Unit
	local v = flat(pivot.LookVector).Unit
	local origin = flat(pivot.Position)
	local s = m:GetScale() / SceneKit.findModel(m.Name):GetScale()
	local list = {}
	for _, r in footprintOf(m.Name) do
		table.insert(list, {
			c = origin + u * (s * (r.a0 + r.a1) / 2) + v * (s * (r.b0 + r.b1) / 2),
			u = u,
			v = v,
			hu = s * (r.a1 - r.a0) / 2,
			hv = s * (r.b1 - r.b0) / 2,
		})
	end
	return list
end

-- П2: главная ось следа модели (у стен и арки камень в модели стоит наискось). В осях модели, масштаб 1:
-- phi угол оси от a к b, p0..p1 протяжённость вдоль оси, q0..q1 поперёк
type Shape = { phi: number, p0: number, p1: number, q0: number, q1: number }
local shapes: { [string]: Shape } = {}

local function shapeOf(name: string): Shape
	local cached = shapes[name]
	if cached then
		return cached
	end
	local cell = F.Footprint.Cell
	local pts: { Vector2 } = {}
	for _, r in footprintOf(name) do
		for a = r.a0 + cell / 2, r.a1, cell do
			for b = r.b0 + cell / 2, r.b1, cell do
				table.insert(pts, Vector2.new(a, b))
			end
		end
	end
	local sh: Shape = { phi = 0, p0 = 0, p1 = 0, q0 = 0, q1 = 0 }
	if #pts > 0 then
		local mean = Vector2.zero
		for _, q in pts do
			mean += q
		end
		mean /= #pts
		local saa, sbb, sab = 0, 0, 0
		for _, q in pts do
			local d = q - mean
			saa += d.X * d.X
			sbb += d.Y * d.Y
			sab += d.X * d.Y
		end
		sh.phi = 0.5 * math.atan2(2 * sab, saa - sbb)
		local pd = Vector2.new(math.cos(sh.phi), math.sin(sh.phi))
		local qd = Vector2.new(-pd.Y, pd.X)
		sh.p0, sh.p1, sh.q0, sh.q1 = math.huge, -math.huge, math.huge, -math.huge
		for _, q in pts do
			local pp, qq = q:Dot(pd), q:Dot(qd)
			sh.p0, sh.p1 = math.min(sh.p0, pp - cell / 2), math.max(sh.p1, pp + cell / 2)
			sh.q0, sh.q1 = math.min(sh.q0, qq - cell / 2), math.max(sh.q1, qq + cell / 2)
		end
	end
	shapes[name] = sh
	return sh
end

-- сколько прямоугольник выступает от своего центра по X и по Z (описанный квадрат)
local function extent(o: Obstacle): (number, number)
	return math.abs(o.u.X) * o.hu + math.abs(o.v.X) * o.hv,
		math.abs(o.u.Z) * o.hu + math.abs(o.v.Z) * o.hv
end

local function inside(o: Obstacle, p: Vector3, grow: number): boolean
	local d = flat(p - o.c)
	return math.abs(d:Dot(o.u)) <= o.hu + grow and math.abs(d:Dot(o.v)) <= o.hv + grow
end

-- look (П2): вид под свет забега (Config.Lighting.Forest.<пресет>.Look); nil = как в Config.Forest (ночь)
function ForestBuilder.Build(seed: number?, look: { [string]: any }?): Result
	local rng = if seed then Random.new(seed) else Random.new()
	local L: { [string]: any } = look or {}
	local old = workspace:FindFirstChild("Forest")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Forest"
	model.Parent = workspace

	local center = Vector3.new(F.Center[1], F.Center[2], F.Center[3])
	local floorTop = center.Y + F.FloorThickness
	local half = F.Size / 2

	-- пол: одна деталь, без швов
	local g = F.Ground
	local variant = MaterialService:FindFirstChild(g.Variant)
	if variant and variant:IsA("MaterialVariant") then
		pcall(function()
			variant.StudsPerTile = g.StudsPerTile
			variant.RoughnessMap = g.RoughnessMap -- Лес1: белая карта = матово, без блика
		end)
	end
	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Anchored = true
	floor.Size = Vector3.new(F.Size + 2 * F.FloorExtra, F.FloorThickness, F.Size + 2 * F.FloorExtra)
	floor.CFrame = CFrame.new(center.X, center.Y + F.FloorThickness / 2, center.Z)
	floor.Material = Enum.Material.Grass
	floor.MaterialVariant = g.Variant
	floor.Color = SceneKit.rgb(g.Color)
	floor.TopSurface = Enum.SurfaceType.Smooth
	floor.BottomSurface = Enum.SurfaceType.Smooth
	floor.Parent = model
	model.PrimaryPart = floor
	-- Ф3: за полом до горизонта тёмная земля
	local outer = Instance.new("Part")
	outer.Name = "OuterGround"
	outer.Anchored = true
	outer.CanCollide = false
	outer.CanQuery = false
	outer.CanTouch = false
	outer.CastShadow = false
	outer.Material = Enum.Material.SmoothPlastic
	outer.Color = SceneKit.rgb(L.OuterColor or F.Outer.Color)
	outer.Size = Vector3.new(F.Outer.Size, 1, F.Outer.Size)
	outer.CFrame = CFrame.new(center.X, floorTop - F.Outer.Below - 0.5, center.Z)
	outer.Parent = model

	local function folder(name: string): Folder
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = model
		return f
	end
	local objectsF, borderF, decorF, wallsF, fogF =
		folder("Objects"), folder("Border"), folder("Decor"), folder("Walls"), folder("Fog")
	local moodF = folder("Mood") -- Ф3: пятна земли (Лес1: Decal), дымка, светлячки, лунные поляны

	local obstacles: { Obstacle } = {}
	local owners: { Instance } = {} -- чья это твёрдая часть (чтобы убрать объект, если он закрыл карман)
	local trees = 0
	local placed = 0

	local function put(name: string, pos: Vector3, parent: Instance, scale: number?): Model
		local m = SceneKit.findModel(name):Clone()
		local s = scale or (1 + rng:NextNumber(-F.ScaleJitter, F.ScaleJitter))
		m:ScaleTo(s)
		local root = m.PrimaryPart :: BasePart
		m:PivotTo(
			CFrame.new(pos.X, floorTop + root.Size.Y / 2, pos.Z)
				* CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0)
		)
		m.Parent = parent
		placed += 1
		if placed % 80 == 0 then
			task.wait() -- большая карта: не замораживать сервер
		end
		return m
	end

	local function addObstacles(m: Model, owner: Instance)
		for _, o in obstaclesOf(m) do
			table.insert(obstacles, o)
			table.insert(owners, owner)
		end
	end

	-- сдвинуть модель на случайное место в своей области так, чтобы твёрдые части не вышли за неё
	local function jitter(m: Model, areaHalf: number)
		local ex, ez = 0, 0
		local at = flat(m:GetPivot().Position)
		for _, o in obstaclesOf(m) do
			local x, z = extent(o)
			ex = math.max(ex, math.abs(o.c.X - at.X) + x)
			ez = math.max(ez, math.abs(o.c.Z - at.Z) + z)
		end
		local free = areaHalf - F.SlotGap / 2
		local dx = math.max(0, free - ex)
		local dz = math.max(0, free - ez)
		m:PivotTo(m:GetPivot() + Vector3.new(rng:NextNumber(-dx, dx), 0, rng:NextNumber(-dz, dz)))
	end

	-- деревья в круге: стволы не ближе gap друг к другу
	local function scatterTrees(
		list: { string },
		at: Vector3,
		radius: number,
		gap: number,
		parent: Instance,
		square: boolean?
	)
		local spots: { Vector3 } = {}
		for _, name in list do
			for _ = 1, 30 do
				local p
				if square then
					p = at
						+ Vector3.new(
							rng:NextNumber(-radius, radius),
							0,
							rng:NextNumber(-radius, radius)
						)
				else
					local a, r =
						rng:NextNumber(0, 2 * math.pi), radius * math.sqrt(rng:NextNumber())
					p = at + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
				end
				local ok = true
				for _, q in spots do
					if (q - p).Magnitude < gap then
						ok = false
						break
					end
				end
				if ok then
					table.insert(spots, p)
					local t = put(name, p, parent)
					trees += 1
					addObstacles(t, t)
					break
				end
			end
		end
	end

	-- сетка слотов
	local S = F.SlotSize
	local N = math.floor(F.Size / S)
	local function slotCenter(i: number, j: number): Vector3
		return Vector3.new(center.X - half + (i + 0.5) * S, 0, center.Z - half + (j + 0.5) * S)
	end
	local used: { [number]: boolean } = {}
	local function key(i: number, j: number): number
		return (i + 10) * 1000 + j + 10
	end
	local function inner(i: number, j: number): boolean
		return i >= 1 and j >= 1 and i <= N - 2 and j <= N - 2
	end
	local clearR = F.SpawnClear + S * math.sqrt(0.5)
	local function slotOk(i: number, j: number): boolean
		return inner(i, j)
			and not used[key(i, j)]
			and (slotCenter(i, j) - flat(center)).Magnitude >= clearR
	end

	local totalW = 0
	for _, k in F.Kinds do
		totalW += k.Weight
	end
	local function pickKind(): any
		local r = rng:NextNumber(0, totalW)
		for _, k in F.Kinds do
			r -= k.Weight
			if r <= 0 then
				return k
			end
		end
		return F.Kinds[1]
	end

	-- все внутренние слоты в случайном порядке
	local order: { { number } } = {}
	for i = 1, N - 2 do
		for j = 1, N - 2 do
			table.insert(order, { i, j })
		end
	end
	for n = #order, 2, -1 do
		local r = rng:NextInteger(1, n)
		order[n], order[r] = order[r], order[n]
	end

	local treeTurn = rng:NextInteger(0, #F.Trees - 1)
	local objects = 0

	-- Ф3: свободные 2 на 2 слота для полян и ориентиров (раньше обычных объектов)
	local function take2x2(): Vector3?
		for _, ij in order do
			local i, j = ij[1], ij[2]
			if slotOk(i, j) and slotOk(i + 1, j) and slotOk(i, j + 1) and slotOk(i + 1, j + 1) then
				used[key(i, j)], used[key(i + 1, j)], used[key(i, j + 1)], used[key(i + 1, j + 1)] =
					true, true, true, true
				return slotCenter(i, j) + Vector3.new(S / 2, 0, S / 2)
			end
		end
		return nil
	end
	local clearings: { Vector3 } = {}
	for _ = 1, F.Clearings.Count do
		local at = take2x2()
		if at then
			table.insert(clearings, at)
		end
	end
	local landmarks = 0
	for n = 1, F.Landmarks.Count do
		local at = take2x2()
		if at then
			local k = F.Landmarks.Kinds[(n - 1) % #F.Landmarks.Kinds + 1]
			local m = put(k.Model, at, objectsF, rng:NextNumber(k.Scale[1], k.Scale[2]))
			m:SetAttribute("Landmark", true)
			jitter(m, S)
			addObstacles(m, m)
			landmarks += 1
			objects += 1
			if string.find(k.Model, "Spruce") or string.find(k.Model, "Pine") then
				trees += 1
			end
		end
	end
	-- П2: двор руин в области 2 на 2 слота с центром at
	local CY = F.Courtyard
	type Gate = { dir: Vector3, half: number }
	type Yard = { at: Vector3, radius: number, inner: number, statueR: number, gates: { Gate } }
	local yards: { Yard } = {}
	local function pickWeighted(list: { any }, fits: ((any) -> boolean)?): any?
		local total = 0
		for _, e in list do
			if not fits or fits(e) then
				total += e.Weight
			end
		end
		if total <= 0 then
			return nil
		end
		local r = rng:NextNumber(0, total)
		for _, e in list do
			if not fits or fits(e) then
				r -= e.Weight
				if r <= 0 then
					return e
				end
			end
		end
		return nil
	end
	-- поставить кусок кольца: длинная ось вдоль касательной T, середина следа в точке target
	local function placeAlong(
		name: string,
		scale: number,
		target: Vector3,
		tan: Vector3,
		nrm: Vector3,
		parent: Instance
	): Model
		local sh = shapeOf(name)
		local pa, pb = math.cos(sh.phi), math.sin(sh.phi)
		local qa, qb = -pb, pa
		if rng:NextNumber() < 0.5 then
			tan = -tan -- кусок развёрнут другим концом
		end
		local u, v = tan * pa + nrm * qa, tan * pb + nrm * qb
		if (Vector3.new(0, 1, 0):Cross(u) - v).Magnitude > 0.01 then
			u, v = tan * pa - nrm * qa, tan * pb - nrm * qb
		end
		local midP, midQ = scale * (sh.p0 + sh.p1) / 2, scale * (sh.q0 + sh.q1) / 2
		local ma, mb = pa * midP + qa * midQ, pb * midP + qb * midQ
		local m = SceneKit.findModel(name):Clone()
		m:ScaleTo(scale)
		local root = m.PrimaryPart :: BasePart
		local pos = flat(target) - u * ma - v * mb
		m:PivotTo(
			CFrame.fromMatrix(
				Vector3.new(pos.X, floorTop + root.Size.Y / 2, pos.Z),
				u,
				Vector3.yAxis
			)
		)
		m.Parent = parent
		placed += 1
		addObstacles(m, m)
		return m
	end
	local function buildCourtyard(at: Vector3)
		local yard = Instance.new("Model") -- без PrimaryPart: ForestFade гасит каждый кусок отдельно
		yard.Name = "Courtyard"
		yard.Parent = objectsF
		local r = CY.Radius
		-- поворот всего двора случайный, но арка не смотрит в край карты (перед ней должно быть место)
		local base = rng:NextNumber(0, 2 * math.pi)
		local edge = F.Border.WallAt - CY.ArchRoom
		for _ = 1, 16 do
			local front = at + Vector3.new(math.cos(base), 0, math.sin(base)) * r - center
			if math.abs(front.X) <= edge and math.abs(front.Z) <= edge then
				break
			end
			base = rng:NextNumber(0, 2 * math.pi)
		end
		local function dirAt(angle: number): (Vector3, Vector3)
			local nrm = Vector3.new(math.cos(base + angle), 0, math.sin(base + angle))
			return nrm, Vector3.new(-nrm.Z, 0, nrm.X)
		end
		-- угловая полуширина куска: по внутреннему углу следа, чтобы проходы не сужались
		local function halfAngle(name: string, scale: number): number
			local sh = shapeOf(name)
			local depth = scale * (sh.q1 - sh.q0)
			return math.atan2(scale * (sh.p1 - sh.p0) / 2, r - depth / 2)
		end
		-- статуя на постаменте
		local statueName = CY.Statues[rng:NextInteger(1, #CY.Statues)]
		local statue = SceneKit.findModel(statueName):Clone()
		local sScale = CY.StatueScale
		statue:ScaleTo(sScale)
		local sRoot = statue.PrimaryPart :: BasePart
		local lift = 0
		local ssh = shapeOf(statueName)
		local statueR = sScale * math.max(ssh.p1, -ssh.p0, ssh.q1, -ssh.q0)
		if not table.find(CY.Plinth.Skip, statueName) then
			local P = CY.Plinth
			lift = P.Height
			local fp = footprintOf(statueName)
			local a0, a1, b0, b1 = math.huge, -math.huge, math.huge, -math.huge
			for _, rr in fp do
				a0, a1, b0, b1 =
					math.min(a0, rr.a0),
					math.max(a1, rr.a1),
					math.min(b0, rr.b0),
					math.max(b1, rr.b1)
			end
			local side = sScale * math.max(a1 - a0, b1 - b0) + 2 * P.Margin
			statueR = side / 2 * math.sqrt(2)
			local plinth = Instance.new("Part")
			plinth.Name = "Plinth"
			plinth.Anchored = true
			plinth.Material = (Enum.Material :: any)[P.Material]
			plinth.Color = SceneKit.rgb(P.Color)
			plinth.Size = Vector3.new(side, P.Height, side)
			plinth.CFrame = CFrame.new(at.X, floorTop + P.Height / 2, at.Z)
				* CFrame.Angles(0, rng:NextNumber(0, math.pi / 2), 0)
			plinth.TopSurface = Enum.SurfaceType.Smooth
			plinth.Parent = yard
			table.insert(obstacles, {
				c = flat(plinth.Position),
				u = flat(plinth.CFrame.RightVector).Unit,
				v = flat(plinth.CFrame.LookVector).Unit,
				hu = side / 2,
				hv = side / 2,
			})
			table.insert(owners, plinth)
		end
		statue:PivotTo(
			CFrame.new(at.X, floorTop + lift + sRoot.Size.Y / 2, at.Z)
				* CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0)
		)
		statue.Parent = yard
		addObstacles(statue, statue)

		-- кольцо: арка на угле 0, проходы, остальное заполняется кусками с узкими щелями
		local A = CY.Arch
		local archHalf = halfAngle(A.Model, A.Scale)
		do
			local nrm, tan = dirAt(0)
			placeAlong(A.Model, A.Scale, at + nrm * r, tan, nrm, yard)
		end
		local free0, free1 = archHalf, 2 * math.pi - archHalf
		local nPass = rng:NextInteger(CY.Passages[1], CY.Passages[2])
		local cuts: { { number } } = {}
		local YM = Config.EnemyMove.Yard
		local gates: { Gate } = { { dir = (dirAt(0)), half = YM.ArchHalf } } -- входы двора для врагов
		for k = 1, nPass do
			local mid = free0 + (free1 - free0) * k / (nPass + 1)
			mid += rng:NextNumber(-0.08, 0.08) * (free1 - free0) / (nPass + 1)
			local w2 = math.asin(
				math.min(1, rng:NextNumber(CY.PassageWidth[1], CY.PassageWidth[2]) / 2 / (r - 3)) -- по внутреннему краю стен
			)
			table.insert(cuts, { mid - w2, mid + w2 })
			table.insert(
				gates,
				{ dir = (dirAt(mid)), half = math.max(1, (r - 3) * math.sin(w2) - YM.PassMargin) }
			)
		end
		-- куски дуги между аркой и проходами; у каждого хотя бы один край у прохода (проходов от 1)
		local segments: { { a0: number, a1: number, archStart: boolean, archEnd: boolean } } = {}
		local cursor = free0
		for n, c in cuts do
			table.insert(segments, { a0 = cursor, a1 = c[1], archStart = n == 1, archEnd = false })
			cursor = c[2]
		end
		table.insert(segments, { a0 = cursor, a1 = free1, archStart = #cuts == 0, archEnd = true })
		local gapA = CY.PieceGap[1] / r
		local gapSpread = (CY.PieceGap[2] - CY.PieceGap[1]) / r
		for _, seg in segments do
			if seg.archEnd then
				seg.a1 -= gapA -- последний кусок тоже заходит на арку, как первый (иначе у арки щель)
			end
			local list: { { name: string, half: number, lead: number } } = {}
			local pos = seg.a0
			while true do
				local lead = if #list > 0 or seg.archStart then gapA else 0
				local room = seg.a1 - pos - lead
				local e = pickWeighted(CY.Pieces, function(pc): boolean
					return 2 * halfAngle(pc.Model, 1) <= room
				end)
				if not e then
					break
				end
				local h = halfAngle(e.Model, 1)
				table.insert(list, { name = e.Model, half = h, lead = lead })
				pos += lead + 2 * h
			end
			-- остаток дуги: немного в зазоры между кусками (не больше PieceGap[2]), остальное в край у прохода,
			-- чтобы у арки и между кусками не оставалось лишних щелей
			local leftover = seg.a1 - pos
			local extra = if #list > 1 then math.min(leftover / (#list - 1), gapSpread) else 0
			local rest = leftover - extra * math.max(#list - 1, 0)
			local a = seg.a0 + (if seg.archStart then 0 elseif seg.archEnd then rest else rest / 2)
			for n, piece in list do
				a += piece.lead + (if n > 1 then extra else 0)
				local nrm, tan = dirAt(a + piece.half)
				placeAlong(piece.name, 1, at + nrm * r, tan, nrm, yard)
				a += 2 * piece.half
			end
		end
		local innerR = r - 3
		table.insert(
			yards,
			{ at = at, radius = r, inner = innerR, statueR = statueR, gates = gates }
		)
	end

	-- Лес2: хутора и одиночные постройки (Config.Forest.Hamlets)
	local HM = F.Hamlets
	local hamletCenters: { Vector3 } = {}
	local hutAnchors: { Vector3 } = {}
	do
		local radii: { [string]: number } = {}
		local function radiusOf(name: string): number
			local cached = radii[name]
			if cached then
				return cached
			end
			local r = 0
			for _, rc in footprintOf(name) do
				local cx, cz = (rc.a0 + rc.a1) / 2, (rc.b0 + rc.b1) / 2
				local hx, hz = (rc.a1 - rc.a0) / 2, (rc.b1 - rc.b0) / 2
				r = math.max(r, math.sqrt(cx * cx + cz * cz) + math.sqrt(hx * hx + hz * hz))
			end
			radii[name] = r
			return r
		end
		local counts: { [string]: number } = {}
		local function pickBuilding(list: { any }): string?
			local e = pickWeighted(list, function(c: any): boolean
				return c.Max == nil or (counts[c.Model] or 0) < c.Max
			end)
			return if e then e.Model else nil
		end
		-- свободный квадрат n на n слотов подальше от других хуторов и от середины карты
		local function takeBlock(n: number): Vector3?
			for _, ij in order do
				local i, j = ij[1], ij[2]
				local free = true
				for di = 0, n - 1 do
					for dj = 0, n - 1 do
						if not slotOk(i + di, j + dj) then
							free = false
							break
						end
					end
					if not free then
						break
					end
				end
				if free then
					local c = slotCenter(i, j) + Vector3.new(S * (n - 1) / 2, 0, S * (n - 1) / 2)
					if (flat(c) - flat(center)).Magnitude < HM.CenterFree then
						free = false
					end
					for _, o in hamletCenters do
						if (o - flat(c)).Magnitude < HM.Spacing then
							free = false
							break
						end
					end
					if free then
						for di = 0, n - 1 do
							for dj = 0, n - 1 do
								used[key(i + di, j + dj)] = true
							end
						end
						return c
					end
				end
			end
			return nil
		end
		type Spot = { p: Vector3, r: number }
		local function placeIn(c: Vector3, areaR: number, name: string, gap: number, list: { Spot }): Model?
			local r = radiusOf(name)
			local lim = areaR - r
			if lim <= 0 then
				return nil
			end
			for _ = 1, 30 do
				local p = c + Vector3.new(rng:NextNumber(-lim, lim), 0, rng:NextNumber(-lim, lim))
				local ok = true
				for _, q in list do
					if (q.p - p).Magnitude < q.r + r + gap then
						ok = false
						break
					end
				end
				if ok then
					local m = put(name, p, objectsF, 1)
					addObstacles(m, m)
					table.insert(list, { p = p, r = r })
					return m
				end
			end
			return nil
		end
		for _ = 1, HM.Count do
			local c = takeBlock(HM.Block)
			if not c then
				break
			end
			table.insert(hamletCenters, flat(c))
			local list: { Spot } = {}
			for _ = 1, rng:NextInteger(HM.Buildings[1], HM.Buildings[2]) do
				local name = pickBuilding(HM.Main)
				if name then
					local m = placeIn(c, HM.AreaRadius, name, HM.Gap, list)
					if m then
						counts[name] = (counts[name] or 0) + 1
						table.insert(hutAnchors, flat(m:GetPivot().Position))
					end
				end
			end
			if rng:NextNumber() < HM.WellChance then
				placeIn(c, HM.AreaRadius, "ForestWell", HM.ExtraGap, list)
			end
			for _ = 1, rng:NextInteger(HM.Fences[1], HM.Fences[2]) do
				placeIn(c, HM.AreaRadius, HM.FenceModels[rng:NextInteger(1, #HM.FenceModels)], HM.ExtraGap, list)
			end
			for _ = 1, rng:NextInteger(HM.Rocks[1], HM.Rocks[2]) do
				placeIn(c, HM.AreaRadius, HM.RockModels[rng:NextInteger(1, #HM.RockModels)], HM.ExtraGap, list)
			end
			objects += 1
		end
		-- одиночные постройки в свободных слотах
		local singles = 0
		for _, ij in order do
			if singles >= HM.Singles.Count then
				break
			end
			local i, j = ij[1], ij[2]
			if slotOk(i, j) and (slotCenter(i, j) - flat(center)).Magnitude >= HM.CenterFree then
				local name = pickBuilding(HM.Singles.Models)
				if name then
					used[key(i, j)] = true
					local m = put(name, slotCenter(i, j), objectsF, 1)
					jitter(m, S / 2)
					addObstacles(m, m)
					counts[name] = (counts[name] or 0) + 1
					table.insert(hutAnchors, flat(m:GetPivot().Position))
					singles += 1
					objects += 1
				end
			end
		end
		model:SetAttribute("Hamlets", #hamletCenters)
		model:SetAttribute("Singles", singles)
	end

	for _, ij in order do
		local i, j = ij[1], ij[2]
		if not slotOk(i, j) or rng:NextNumber() > F.Fill then
			continue
		end
		local k = pickKind()
		local big = k.Slots == 2
		if big and not (slotOk(i + 1, j) and slotOk(i, j + 1) and slotOk(i + 1, j + 1)) then
			k = F.Kinds[1] -- для большого объекта нет места: ставим одно дерево
			big = false
		end
		local at = slotCenter(i, j)
		local areaHalf = S / 2
		if big then
			at += Vector3.new(S / 2, 0, S / 2)
			areaHalf = S
			used[key(i + 1, j)], used[key(i, j + 1)], used[key(i + 1, j + 1)] = true, true, true
		end
		used[key(i, j)] = true
		objects += 1
		if k.Kind == "Tree" then
			treeTurn += 1
			local t = put(F.Trees[treeTurn % #F.Trees + 1], at, objectsF)
			jitter(t, areaHalf)
			trees += 1
			addObstacles(t, t)
		elseif k.Kind == "Courtyard" then
			buildCourtyard(at)
		elseif k.Kind == "Group" then
			local grp = F.Groups[rng:NextInteger(1, #F.Groups)]
			local gm = Instance.new("Model")
			gm.Name = "Group" .. grp.Name
			gm.Parent = objectsF
			scatterTrees(grp.Trees, at, F.GroupRadius, F.GroupTrunkGap, gm)
		else
			local m = put(k.Model, at, objectsF)
			jitter(m, areaHalf)
			addObstacles(m, m)
		end
	end

	-- граница: крайний ряд слотов внутри карты и ещё ряд за краем, густо
	local B = F.Border
	for i = -1, N do
		for j = -1, N do
			local ring = if i == -1
					or j == -1
					or i == N
					or j == N
				then "outer"
				elseif inner(i, j) then nil
				else "inner"
			if ring then
				local list = {}
				for _ = 1, (if ring == "inner" then B.TreesInner else B.TreesOuter) do
					treeTurn += 1
					table.insert(list, F.Trees[treeTurn % #F.Trees + 1])
				end
				scatterTrees(list, slotCenter(i, j), S / 2 - 2, B.TrunkGap, borderF, true)
			end
		end
	end

	-- невидимая стена
	local w = B.WallAt
	for _, side in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local wall = Instance.new("Part")
		wall.Name = "Wall"
		wall.Anchored = true
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CanTouch = false
		wall.CastShadow = false
		wall.Size = if side[1] ~= 0
			then Vector3.new(2, B.WallHeight, 2 * w + 4)
			else Vector3.new(2 * w + 4, B.WallHeight, 2)
		wall.CFrame = CFrame.new(
			center.X + side[1] * (w + 1),
			floorTop + B.WallHeight / 2,
			center.Z + side[2] * (w + 1)
		)
		wall.Parent = wallsF
	end

	-- густой туман по краю
	local fog = F.EdgeFog
	for _, ringAt in fog.Rings do
		local fogAt = w + (half - w) * ringAt
		local steps = math.floor(2 * fogAt / fog.Every)
		for s = 0, steps - 1 do
			local t = -fogAt + (s + 0.5) * fog.Every
			for _, p in { { t, -fogAt }, { t, fogAt }, { -fogAt, t }, { fogAt, t } } do
				local holder = Instance.new("Part")
				holder.Name = "FogSource"
				holder.Anchored = true
				holder.CanCollide = false
				holder.CanQuery = false
				holder.CanTouch = false
				holder.Transparency = 1
				holder.Size = Vector3.new(fog.Spread, 1, fog.Spread)
				holder.CFrame = CFrame.new(center.X + p[1], floorTop + fog.Height, center.Z + p[2])
				holder.Parent = fogF
				local e = Instance.new("ParticleEmitter")
				e.Texture = fog.Texture
				e.Color = ColorSequence.new(SceneKit.rgb(L.EdgeFogColor or fog.Color))
				e.Size = NumberSequence.new(fog.Size[1], fog.Size[2])
				e.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.3, fog.Transparency[1]),
					NumberSequenceKeypoint.new(1, fog.Transparency[2]),
				})
				e.Lifetime = NumberRange.new(fog.Lifetime[1], fog.Lifetime[2])
				e.Rate = fog.Rate
				e.Speed = NumberRange.new(fog.Speed[1], fog.Speed[2])
				e.SpreadAngle = Vector2.new(180, 180)
				e.Rotation = NumberRange.new(0, 360)
				e.RotSpeed = NumberRange.new(-10, 10)
				e.LightInfluence = 1
				e.Shape = Enum.ParticleEmitterShape.Box
				e.Parent = holder
			end
		end
	end

	-- Лес1: болотца (дыры в полу с водой ниже земли) и вещи кучками. один вариант (середина А и Б)
	local SC = F.Scenery
	local V = SC.Place
	local sceneryF = folder("Scenery")
	type Lobe = { c: Vector3, r: number, k: number, yaw: number }
	type Swamp = { c: Vector3, e: number, lobes: { Lobe } }
	local swamps: { Swamp } = {}
	local function nearSwamp(p: Vector3, margin: number): boolean
		for _, sw in swamps do
			if (flat(p) - sw.c).Magnitude <= sw.e / 2 + margin + 1 then
				for _, l in sw.lobes do
					if (flat(p) - l.c).Magnitude <= l.r + margin then
						return true
					end
				end
			end
		end
		return false
	end
	local function blockedAt(p: Vector3, grow: number): boolean
		for _, o in obstacles do
			if inside(o, p, grow) then
				return true
			end
		end
		return false
	end
	local function putScenery(name: string, p: Vector3, scale: number): Model
		local m = SceneKit.findModel(name):Clone()
		m:ScaleTo(scale)
		local root = m.PrimaryPart :: BasePart
		m:PivotTo(
			CFrame.new(p.X, floorTop + root.Size.Y / 2, p.Z) * CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0)
		)
		m.Parent = sceneryF
		placed += 1
		if placed % 80 == 0 then
			task.wait()
		end
		return m
	end
	local SW = SC.Swamp
	local holes: { BasePart } = {}
	for _ = 1, V.Swamps do
		for _ = 1, 40 do
			local e = rng:NextNumber(SW.Size[1], SW.Size[2])
			local lim = B.WallAt - SW.EdgeMargin - e / 2
			local c = Vector3.new(center.X + rng:NextNumber(-lim, lim), 0, center.Z + rng:NextNumber(-lim, lim))
			local ok = (c - flat(center)).Magnitude >= F.SpawnClear + e / 2 + SW.SpawnMargin
				and (c - flat(center)).Magnitude >= V.CenterFree
				and not blockedAt(c, e / 2 + SW.ObstacleMargin)
			if ok then
				for _, o in swamps do
					if (o.c - c).Magnitude < (o.e + e) / 2 + SW.Gap then
						ok = false
						break
					end
				end
			end
			if ok then
				for _, y in yards do
					if (flat(y.at) - c).Magnitude < y.radius + e / 2 + SW.ObstacleMargin then
						ok = false
						break
					end
				end
			end
			if ok then
				local lobes: { Lobe } = {}
				local n = rng:NextInteger(SW.Lobes[1], SW.Lobes[2])
				local a0 = rng:NextNumber(0, 2 * math.pi)
				for i = 1, n do
					local a = a0 + 2 * math.pi * i / n + rng:NextNumber(-0.4, 0.4)
					local off = if i == 1 then 0 else e * rng:NextNumber(0.18, 0.28)
					table.insert(lobes, {
						c = c + Vector3.new(math.cos(a), 0, math.sin(a)) * off,
						r = e * (if i == 1 then rng:NextNumber(0.3, 0.36) else rng:NextNumber(0.2, 0.28)),
						k = rng:NextNumber(SW.Squash, 1),
						yaw = rng:NextNumber(0, math.pi),
					})
				end
				table.insert(swamps, { c = c, e = e, lobes = lobes })
				break
			end
		end
	end
	-- пол с дырами: настоящий пол остаётся целым, но невидимым (по нему ходят и враги, и игрок),
	-- а видимый пол это его копия с вырезанными болотцами; под дырами тёмное дно, на нём вода ниже земли
	for _, sw in swamps do
		for _, l in sw.lobes do
			local cut = Instance.new("Part")
			cut.Shape = Enum.PartType.Cylinder
			cut.Size = Vector3.new(F.FloorThickness + 2, l.r * 2, l.r * 2 * l.k)
			cut.CFrame = CFrame.new(l.c.X, floorTop - F.FloorThickness / 2, l.c.Z)
				* CFrame.Angles(0, l.yaw, math.pi / 2)
			cut.Anchored = true
			cut.Parent = model
			table.insert(holes, cut)
		end
	end
	if #holes > 0 then
		local okCut, visual = pcall(function()
			return floor:SubtractAsync(holes, Enum.CollisionFidelity.Box, Enum.RenderFidelity.Automatic)
		end)
		if okCut and visual then
			visual.Name = "FloorVisual"
			visual.Anchored = true
			visual.CanCollide = false
			visual.CanQuery = false
			visual.CanTouch = false
			visual.UsePartColor = true
			visual.Material = Enum.Material.Grass
			visual.MaterialVariant = g.Variant
			visual.Color = SceneKit.rgb(g.Color)
			visual.Parent = model
			floor.Transparency = 1
			floor.CastShadow = false
		else
			warn("[Лес] болотца: не вышло вырезать дыры в полу", visual)
			swamps = {}
		end
	end
	for _, h in holes do
		h:Destroy()
	end
	for _, sw in swamps do
		local sf = Instance.new("Model")
		sf.Name = "Swamp"
		sf.Parent = sceneryF
		-- дно из грязи: одна плита под всем болотцем (сверху закрыта полом, видна только через дыры)
		local bed = Instance.new("Part")
		bed.Name = "Bed"
		bed.Anchored = true
		bed.CanCollide = false
		bed.CanQuery = false
		bed.CanTouch = false
		bed.CastShadow = false
		bed.Material = (Enum.Material :: any)[SW.BedMaterial]
		bed.Color = SceneKit.rgb(SW.BedColor)
		bed.Size = Vector3.new(sw.e * 1.5, 0.5, sw.e * 1.5)
		bed.Position = Vector3.new(sw.c.X, floorTop - SW.BedDepth - 0.25, sw.c.Z)
		bed.Parent = sf
		for _, l in sw.lobes do
			local water = Instance.new("Part")
			water.Name = "Water"
			water.Shape = Enum.PartType.Cylinder
			water.Anchored = true
			water.CanCollide = false
			water.CanQuery = false
			water.CanTouch = false
			water.CastShadow = false
			water.Material = (Enum.Material :: any)[SW.WaterMaterial]
			water.Color = SceneKit.rgb(SW.WaterColor)
			water.Reflectance = SW.WaterReflectance
			water.Transparency = SW.WaterTransparency
			water.Size = Vector3.new(0.2, l.r * 2 * SW.WaterShare, l.r * 2 * l.k * SW.WaterShare)
			water.CFrame = CFrame.new(l.c.X, floorTop - SW.WaterDepth - 0.1, l.c.Z)
				* CFrame.Angles(0, l.yaw, math.pi / 2)
			water.Parent = sf
		end
		-- глубина точки в доле: меньше 1 = внутри дыры (эллипс доли: оси r и r * k, повёрнут на yaw)
		local function depth(l: Lobe, p: Vector3): number
			local d = CFrame.Angles(0, -l.yaw, 0):VectorToWorldSpace(p - l.c)
			return math.sqrt((d.X / l.r) ^ 2 + (d.Z / (l.r * l.k)) ^ 2)
		end
		-- точка у края дыры: на out студов наружу от края случайной доли, не внутри других долей
		local function rimPoint(out: number): Vector3?
			for _ = 1, 12 do
				local l = sw.lobes[rng:NextInteger(1, #sw.lobes)]
				local a = rng:NextNumber(0, 2 * math.pi)
				local d = Vector3.new(math.cos(a), 0, math.sin(a))
				local edge = l.c + d / depth(l, l.c + d)
				local p = edge + d * out
				local covered = false
				for _, o in sw.lobes do
					if depth(o, p) < 0.97 then
						covered = true
						break
					end
				end
				if not covered and not blockedAt(p, 1) then
					return p
				end
			end
			return nil
		end
		for _ = 1, rng:NextInteger(SW.Lumps[1], SW.Lumps[2]) do
			local p = rimPoint(-0.2)
			if p then
				local lump = Instance.new("Part")
				lump.Name = "MudLump"
				lump.Anchored = true
				lump.CanCollide = false
				lump.CanQuery = false
				lump.CanTouch = false
				lump.CastShadow = false
				lump.Material = Enum.Material.Mud
				lump.Color = SceneKit.rgb(SW.MudColor)
				lump.Size = Vector3.new(rng:NextNumber(2, 3.6), 0.3, rng:NextNumber(1.4, 2.4))
				lump.CFrame = CFrame.new(p.X, floorTop + 0.08, p.Z)
					* CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
				lump.Parent = sf
			end
		end
		local grow = math.clamp(sw.e / SW.PlantRefSize, SW.PlantScale[1], SW.PlantScale[2])
		for _, plant in SW.Plants do
			for _ = 1, math.round(rng:NextInteger(plant.Count[1], plant.Count[2]) * grow) do
				local p = rimPoint(rng:NextNumber(plant.Out[1], plant.Out[2]))
				if p then
					putScenery(plant.Model, p, rng:NextNumber(plant.Scale[1], plant.Scale[2])).Parent = sf
				end
			end
		end
	end

	-- вещи кучками у деревьев, руин и болотц; середина карты и проходы между кучками свободны
	local anchors: { [string]: { Vector3 } } = { Tree = {}, Ruin = {}, Swamp = {}, Hut = hutAnchors }
	for _, d in objectsF:GetDescendants() do
		if d:IsA("Model") and d.PrimaryPart then
			local kind = if string.find(d.Name, "Spruce") or string.find(d.Name, "Pine")
				then "Tree"
				elseif string.find(d.Name, "Wall") or string.find(d.Name, "Arch") or string.find(d.Name, "Column") or string.find(d.Name, "Temple")
				then "Ruin"
				else nil
			if kind then
				table.insert(anchors[kind], flat(d:GetPivot().Position))
			end
		end
	end
	for _, y in yards do
		-- вокруг двора снаружи кольца стен
		for a = 0, 5 do
			local ang = a * math.pi / 3 + rng:NextNumber(-0.3, 0.3)
			table.insert(anchors.Ruin, flat(y.at) + Vector3.new(math.cos(ang), 0, math.sin(ang)) * (y.radius + 3))
		end
	end
	for _, sw in swamps do
		table.insert(anchors.Swamp, sw.c)
	end
	local anchorW = 0
	for _, wgt in V.Anchors do
		anchorW += wgt
	end
	local groupCenters: { Vector3 } = {}
	local groupsPlaced = 0
	local itemsPlaced = 0
	for _ = 1, V.Groups do
		-- какого вида кучка
		local r = rng:NextNumber(0, anchorW)
		local kind = "Tree"
		for k, wgt in V.Anchors do
			r -= wgt
			if r <= 0 then
				kind = k
				break
			end
		end
		local list = anchors[kind]
		if #list == 0 then
			continue
		end
		local recipe = SC.Recipes[kind]
		local recipeW = 0
		for _, e in recipe do
			recipeW += e.Weight
		end
		for _ = 1, 14 do
			local a = list[rng:NextInteger(1, #list)]
			local ang = rng:NextNumber(0, 2 * math.pi)
			local c = a + Vector3.new(math.cos(ang), 0, math.sin(ang)) * rng:NextNumber(V.AnchorDist[1], V.AnchorDist[2])
			local lim = B.WallAt - SC.EdgeMargin
			local ok = math.abs(c.X - center.X) <= lim
				and math.abs(c.Z - center.Z) <= lim
				and (c - flat(center)).Magnitude >= V.CenterFree
			if ok then
				for _, o in groupCenters do
					if (o - c).Magnitude < V.GroupGap then
						ok = false
						break
					end
				end
			end
			if not ok then
				continue
			end
			table.insert(groupCenters, c)
			groupsPlaced += 1
			local placedHere: { Vector3 } = {}
			local want = rng:NextInteger(V.Items[1], V.Items[2])
			for _ = 1, want * 4 do
				if #placedHere >= want then
					break
				end
				local pick = recipe[1]
				local rr = rng:NextNumber(0, recipeW)
				for _, e in recipe do
					rr -= e.Weight
					if rr <= 0 then
						pick = e
						break
					end
				end
				local sa = rng:NextNumber(0, 2 * math.pi)
				local p = c + Vector3.new(math.cos(sa), 0, math.sin(sa)) * (V.Radius * math.sqrt(rng:NextNumber()))
				local fits = (p - flat(center)).Magnitude >= V.CenterFree
					and math.abs(p.X - center.X) <= B.WallAt - 6
					and math.abs(p.Z - center.Z) <= B.WallAt - 6
					and not nearSwamp(p, if pick.Solid then 3 else 1)
					and not blockedAt(p, if pick.Solid then 3.5 else 1)
				if fits then
					for _, q in placedHere do
						if (q - p).Magnitude < (if pick.Solid then 4.5 else 2.2) then
							fits = false
							break
						end
					end
				end
				if fits then
					local m = putScenery(pick.Model, p, rng:NextNumber(V.Scale[1], V.Scale[2]))
					local fp = obstaclesOf(m)
					local clash = false
					for _, o in fp do
						if blockedAt(o.c, math.max(o.hu, o.hv) + 1.5) then
							clash = true
							break
						end
					end
					if clash then
						m:Destroy()
					else
						table.insert(placedHere, p)
						itemsPlaced += 1
						for _, o in fp do
							table.insert(obstacles, o)
							table.insert(owners, m)
						end
					end
				end
			end
			break
		end
	end
	model:SetAttribute("Swamps", #swamps)
	model:SetAttribute("SceneryGroups", groupsPlaced)
	model:SetAttribute("SceneryItems", itemsPlaced)
	
	-- проверка карманов: клетки внутри стены; занятые = твёрдые части плюс радиус игрока
	local R = F.Reach
	local cells = math.floor(2 * w / R.Cell)
	local function cellPos(ci: number, cj: number): Vector3
		return Vector3.new(
			center.X - w + (ci + 0.5) * R.Cell,
			0,
			center.Z - w + (cj + 0.5) * R.Cell
		)
	end
	local removed = 0
	local removedWhere: { string } = {}
	local pockets = 0
	for _ = 1, 6 do
		local blocked: { [number]: boolean } = {}
		for _, o in obstacles do
			local ex, ez = extent(o)
			ex += R.PlayerRadius
			ez += R.PlayerRadius
			local i0 = math.max(0, math.floor((o.c.X - ex - (center.X - w)) / R.Cell))
			local i1 = math.min(cells - 1, math.floor((o.c.X + ex - (center.X - w)) / R.Cell))
			local j0 = math.max(0, math.floor((o.c.Z - ez - (center.Z - w)) / R.Cell))
			local j1 = math.min(cells - 1, math.floor((o.c.Z + ez - (center.Z - w)) / R.Cell))
			for ci = i0, i1 do
				for cj = j0, j1 do
					if inside(o, cellPos(ci, cj), R.PlayerRadius) then
						blocked[ci * cells + cj] = true
					end
				end
			end
		end
		-- заливка из центра
		local seen: { [number]: boolean } = {}
		local c0 = math.floor(cells / 2) * cells + math.floor(cells / 2)
		local queue = { c0 }
		seen[c0] = true
		local head = 1
		while head <= #queue do
			local id = queue[head]
			head += 1
			local ci, cj = id // cells, id % cells
			for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local ni, nj = ci + d[1], cj + d[2]
				if ni >= 0 and nj >= 0 and ni < cells and nj < cells then
					local nid = ni * cells + nj
					if not seen[nid] and not blocked[nid] then
						seen[nid] = true
						table.insert(queue, nid)
					end
				end
			end
		end
		local lost: { Vector3 } = {}
		local lostSet: { [number]: boolean } = {}
		for id = 0, cells * cells - 1 do
			if not blocked[id] and not seen[id] then
				lostSet[id] = true
			end
		end
		-- П2: крошечные пустоты внутри двора (стыки кусков кольца, углы статуи у постамента) не карманы:
		-- туда не войти и там ничего не появится. Остальные карманы как раньше
		local done: { [number]: boolean } = {}
		for id in lostSet do
			if done[id] then
				continue
			end
			local group = { id }
			done[id] = true
			local h = 1
			while h <= #group do
				local gi, gj = group[h] // cells, group[h] % cells
				h += 1
				for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					local ni, nj = gi + d[1], gj + d[2]
					local nid = ni * cells + nj
					if
						ni >= 0
						and nj >= 0
						and ni < cells
						and nj < cells
						and lostSet[nid]
						and not done[nid]
					then
						done[nid] = true
						table.insert(group, nid)
					end
				end
			end
			local tiny = false
			if #group <= CY.TinyPocket then
				local p0 = cellPos(group[1] // cells, group[1] % cells)
				for _, y in yards do
					local dist = (p0 - flat(y.at)).Magnitude
					if dist <= y.radius + CY.RingBand then
						tiny = true
						break
					end
				end
			end
			if not tiny then
				for _, gid in group do
					table.insert(lost, cellPos(gid // cells, gid % cells))
				end
			end
		end
		pockets = #lost
		if pockets == 0 then
			break
		end
		-- карман есть: убрать объекты, которые его окружают, и проверить заново
		local kill: { [Instance]: boolean } = {}
		for n, o in obstacles do
			for _, p in lost do
				if inside(o, p, R.PlayerRadius + R.Cell * 2) then
					kill[owners[n]] = true
					break
				end
			end
		end
		local keepO, keepW = {}, {}
		for n, o in obstacles do
			if not kill[owners[n]] then
				table.insert(keepO, o)
				table.insert(keepW, owners[n])
			end
		end
		obstacles, owners = keepO, keepW
		for inst in kill do
			table.insert(
				removedWhere,
				string.format(
					"%s@%d,%d",
					inst.Name,
					inst:GetPivot().Position.X,
					inst:GetPivot().Position.Z
				)
			)
			inst:Destroy()
			removed += 1
		end
	end

	-- мелкий декор без столкновений, не внутри твёрдых частей
	for _, d in F.Decor do
		for _ = 1, d.Count do
			local p =
				Vector3.new(center.X + rng:NextNumber(-w, w), 0, center.Z + rng:NextNumber(-w, w))
			local free = not nearSwamp(p, 0.5)
			for _, o in obstacles do
				if inside(o, p, 1) then
					free = false
					break
				end
			end
			if free then
				local m = SceneKit.findModel(d.Model):Clone()
				m:ScaleTo(rng:NextNumber(d.Scale[1], d.Scale[2]))
				local root = m.PrimaryPart :: BasePart
				m:PivotTo(
					CFrame.new(p.X, floorTop + root.Size.Y / 2, p.Z)
						* CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0)
				)
				m.Parent = decorF
				placed += 1
				if placed % 80 == 0 then
					task.wait()
				end
			end
		end
	end

	-- Ф3: настроение. Точка на полу не внутри твёрдых частей и не в болотце
	local function freeSpot(margin: number): Vector3
		local p = Vector3.zero
		for _ = 1, 20 do
			p = Vector3.new(center.X + rng:NextNumber(-w, w), 0, center.Z + rng:NextNumber(-w, w))
			local ok = true
			for _, o in obstacles do
				if inside(o, p, margin) then
					ok = false
					break
				end
			end
			if ok and not nearSwamp(p, margin) then
				break
			end
		end
		return p
	end
	-- Лес1: неровный цвет земли: мягкие пятна и тропинки (картинка Decal на прозрачной плоской детали).
	-- Над болотцами не кладём: картинка закрыла бы воду
	local TN = F.Tint
	local tintN = 0
	local function decalPart(
		name: string,
		size: Vector3,
		at: Vector3,
		yaw: number,
		image: string,
		color: { number },
		transparency: number
	)
		tintN += 1
		local d = Instance.new("Part")
		d.Name = name
		d.Anchored = true
		d.CanCollide = false
		d.CanQuery = false
		d.CanTouch = false
		d.CastShadow = false
		d.Transparency = 1
		d.Size = size
		d.CFrame = CFrame.new(at.X, floorTop + TN.Lift + tintN * TN.LiftStep, at.Z)
			* CFrame.Angles(0, yaw, 0)
		local dec = Instance.new("Decal")
		dec.Face = Enum.NormalId.Top
		dec.Texture = image
		dec.Color3 = SceneKit.rgb(color)
		dec.Transparency = transparency
		dec.Parent = d
		d.Parent = moodF
	end
	local blobTotal = 0
	for _, b in TN.Blobs do
		blobTotal += b.Weight
	end
	for _ = 1, TN.Count do
		local r = rng:NextNumber(0, blobTotal)
		local b = TN.Blobs[1]
		for _, cand in TN.Blobs do
			r -= cand.Weight
			if r <= 0 then
				b = cand
				break
			end
		end
		local w1 = rng:NextNumber(TN.Size[1], TN.Size[2])
		local w2 = w1 * rng:NextNumber(0.65, 1)
		for _ = 1, 8 do
			local p = Vector3.new(center.X + rng:NextNumber(-w, w), 0, center.Z + rng:NextNumber(-w, w))
			if not nearSwamp(p, w1 * 0.6) then
				decalPart("Tint", Vector3.new(w1, 0.05, w2), p, rng:NextNumber(0, 2 * math.pi), b.Image, b.Color, b.Transparency)
				break
			end
		end
	end
	local TR = TN.Trails
	for _ = 1, TR.Count do
		local len = rng:NextNumber(TR.Length[1], TR.Length[2])
		for _ = 1, 10 do
			local p = Vector3.new(center.X + rng:NextNumber(-w, w), 0, center.Z + rng:NextNumber(-w, w))
			local yaw = rng:NextNumber(0, math.pi)
			local dir = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
			local ok = true
			for t = -0.5, 0.5, 0.25 do
				if nearSwamp(p + dir * (len * t), len / 8 + 2) then
					ok = false
					break
				end
			end
			if ok then
				-- деталь: длина вдоль X, картинка 4 к 1
				decalPart("Trail", Vector3.new(len, 0.05, len / 4), p, yaw, TR.Image, TR.Color, TR.Transparency)
				break
			end
		end
	end

	-- Лес2: тропинки от середины карты к хуторам по цепочке (ближайший следующий)
	if #hamletCenters > 0 then
		local TL = HM.Trails
		local at = flat(center)
		local left = table.clone(hamletCenters)
		while #left > 0 do
			local bi, bd = 1, math.huge
			for n, h in left do
				local d = (h - at).Magnitude
				if d < bd then
					bi, bd = n, d
				end
			end
			local to = table.remove(left, bi) :: Vector3
			local dir = to - at
			local unit = dir.Unit
			local side = Vector3.new(-unit.Z, 0, unit.X)
			local pieces = math.max(1, math.ceil(dir.Magnitude / TL.Piece))
			local phase = rng:NextNumber(0, 2 * math.pi)
			local function pointAt(t: number): Vector3
				return at + dir * t + side * (math.sin(t * TL.Waves * math.pi + phase) * TL.Wobble * math.sin(t * math.pi))
			end
			for k = 0, pieces - 1 do
				local a, b2 = pointAt(k / pieces), pointAt((k + 1) / pieces)
				local mid, d2 = (a + b2) / 2, b2 - a
				if not nearSwamp(mid, 6) then
					local l = d2.Magnitude * 1.1
					decalPart("Trail", Vector3.new(l, 0.05, l / 4), mid, math.atan2(-d2.Z, d2.X), TR.Image, TR.Color, TR.Transparency)
				end
			end
			at = to
		end
	end

	local function emitter(name: string, at: Vector3, box: { number }, cfg: any): ParticleEmitter
		local holder = Instance.new("Part")
		holder.Name = name
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CanTouch = false
		holder.Transparency = 1
		holder.Size = Vector3.new(box[1], box[2], box[3])
		holder.CFrame = CFrame.new(at.X, floorTop + cfg.Height, at.Z)
		holder.Parent = moodF
		local e = Instance.new("ParticleEmitter")
		e.Texture = cfg.Texture
		e.Color = ColorSequence.new(SceneKit.rgb(cfg.Color))
		e.Lifetime = NumberRange.new(cfg.Lifetime[1], cfg.Lifetime[2])
		e.Rate = cfg.Rate
		e.Speed = NumberRange.new(0, cfg.Speed)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Shape = Enum.ParticleEmitterShape.Box
		e.LightInfluence = 1
		e.Parent = holder
		return e
	end

	-- П2: внутри дворов немного травы и каменной крошки (без столкновений)
	for _, y in yards do
		local function spot(margin: number): Vector3?
			for _ = 1, 15 do
				local ang, rr =
					rng:NextNumber(0, 2 * math.pi), rng:NextNumber(y.statueR + 1, y.inner)
				local p = y.at + Vector3.new(math.cos(ang) * rr, 0, math.sin(ang) * rr)
				local ok = true
				for _, o in obstacles do
					if inside(o, p, margin) then
						ok = false
						break
					end
				end
				if ok then
					return p
				end
			end
			return nil
		end
		local G = CY.Grass
		for _ = 1, rng:NextInteger(G.Count[1], G.Count[2]) do
			local p = spot(1)
			if p then
				local m = SceneKit.findModel(G.Models[rng:NextInteger(1, #G.Models)]):Clone()
				m:ScaleTo(rng:NextNumber(G.Scale[1], G.Scale[2]))
				local root = m.PrimaryPart :: BasePart
				m:PivotTo(
					CFrame.new(p.X, floorTop + root.Size.Y / 2, p.Z)
						* CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0)
				)
				m.Parent = decorF
			end
		end
		local D = CY.Debris
		for _ = 1, rng:NextInteger(D.Count[1], D.Count[2]) do
			local p = spot(0.2)
			if p then
				local rock = Instance.new("Part")
				rock.Name = "Debris"
				rock.Anchored = true
				rock.CanCollide = false
				rock.CanQuery = false
				rock.CanTouch = false
				rock.Material = (Enum.Material :: any)[D.Material]
				rock.Color = SceneKit.rgb(D.Color)
				local sz = rng:NextNumber(D.Size[1], D.Size[2])
				rock.Size =
					Vector3.new(sz, sz * rng:NextNumber(0.4, 0.8), sz * rng:NextNumber(0.6, 1))
				rock.CFrame = CFrame.new(p.X, floorTop + rock.Size.Y * 0.3, p.Z)
					* CFrame.Angles(
						rng:NextNumber(-0.3, 0.3),
						rng:NextNumber(0, 2 * math.pi),
						rng:NextNumber(-0.3, 0.3)
					)
				rock.Parent = decorF
			end
		end
	end

	-- дымка у земли
	local H = F.GroundHaze
	for _ = 1, H.Count do
		local e = emitter("GroundHaze", freeSpot(0), H.Box, H)
		if L.HazeColor then
			e.Color = ColorSequence.new(SceneKit.rgb(L.HazeColor))
		end
		e.Size = NumberSequence.new(H.Size[1], H.Size[2])
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, H.Transparency),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-5, 5)
	end

	-- светлячки
	local FF = F.Fireflies
	for _ = 1, (if L.Fireflies == false then 0 else FF.Count) do
		local e = emitter("Fireflies", freeSpot(2), FF.Box, FF)
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.2, FF.Size),
			NumberSequenceKeypoint.new(0.8, FF.Size),
			NumberSequenceKeypoint.new(1, 0),
		})
		e.LightEmission = FF.LightEmission
		e.LightInfluence = 0
		e.Acceleration = Vector3.new(0, 0.1, 0)
	end

	-- лунные поляны: мягкий луч сверху и пылинки в нём
	local C = F.Clearings
	for _, at in (if L.ClearingBeams == false then {} else clearings) do
		local holder = Instance.new("Part")
		holder.Name = "MoonBeam"
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CanTouch = false
		holder.Transparency = 1
		holder.Size = Vector3.new(1, 1, 1)
		holder.CFrame = CFrame.lookAt(
			Vector3.new(at.X, floorTop + C.Height, at.Z),
			Vector3.new(at.X, floorTop, at.Z)
		)
		holder.Parent = moodF
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Angle = C.Angle
		light.Range = C.Range
		light.Brightness = C.Brightness
		light.Color = SceneKit.rgb(C.Color)
		light.Shadows = false
		light.Parent = holder
		local motes = emitter("MoonMotes", at, C.Motes.Box, {
			Height = C.Motes.Box[2] / 2,
			Texture = F.Fireflies.Texture,
			Color = C.Motes.Color,
			Lifetime = C.Motes.Lifetime,
			Rate = C.Motes.Rate,
			Speed = 0.2,
		})
		motes.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, C.Motes.Size),
			NumberSequenceKeypoint.new(1, 0),
		})
		motes.LightEmission = 1
		motes.LightInfluence = 0
	end

	model:SetAttribute("Landmarks", landmarks)
	model:SetAttribute("Clearings", #clearings)
	model:SetAttribute("Pockets", pockets)
	model:SetAttribute("Removed", table.concat(removedWhere, " "))
	model:SetAttribute("Objects", objects)
	model:SetAttribute("Courtyards", #yards)
	local yardList = {}
	for _, y in yards do
		table.insert(yardList, { c = flat(y.at), r = y.radius, s = y.statueR, gates = y.gates })
	end
	return {
		model = model,
		obstacles = obstacles,
		floorTop = floorTop,
		center = Vector3.new(center.X, floorTop, center.Z),
		wallAt = w,
		objects = objects,
		trees = trees,
		pockets = pockets,
		removed = removed,
		yards = yardList,
	}
end

return ForestBuilder
