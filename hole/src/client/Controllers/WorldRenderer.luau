-- Рисует мир на клиенте в масштабе вида: землю (плоские прямоугольники) и предметы из пула моделей.
-- Показываем только то, что рядом с дырой (в пределах тумана) и не слишком мелкое для её размера.
-- Съеденные предметы скрыты (hidden[id]); анимацию падения делает SwallowFX, забирая модель через take().

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Items = require(Shared.Items)
local ItemModels = require(Shared.ItemModels)
local WorldGen = require(Shared.WorldGen)
local GroundLevels = require(Shared.GroundLevels)
local Motion = require(Shared.Motion)

local WorldRenderer = {}

local Hole, View, SwallowFX, RigAnimator
local fadeBlockers
local data
local index = {} -- [tier] = {cell = size, cells = {[key] = {itemIdx...}}}
WorldRenderer.hidden = {} :: { [number]: boolean }

local folder = Instance.new("Folder")
folder.Name = "World"
local staticFolder = Instance.new("Folder")
staticFolder.Name = "Ground"
staticFolder.Parent = folder
local itemFolder = Instance.new("Folder")
itemFolder.Name = "Items"
itemFolder.Parent = folder

local active: { [number]: Model } = {} -- id предмета → модель
local rigs: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any -- модели из частей (их анимируем)
local pool: { [string]: { Model } } = {} -- ключ вида+варианта → свободные модели
local staticParts: { [number]: Part } = {}

local BUDGET = 1800 -- больше моделей разом не рисуем
local VIEW_R = 60 -- радиус видимости в размерах дыры (≈ туман)
local MIN_VISIBLE = 0.07 -- мельче этой доли от дыры не рисуем
local LOD_DIST = 14 -- дальше стольких размеров дыры мелочь рисуем одним блоком
local LOD_SIZE = 0.3 -- "мелочь" для LOD: меньше этой доли от дыры
-- шаг высоты слоёв земли в studs вида. Слишком маленький шаг: издалека слои "дерутся"
-- (узор нижней травы просвечивает сквозь дорожки, по траве идут полосы)
-- Высота куска считается не по его слою из WorldGen, а по уровню r[7] из GroundLevels: куски разного
-- цвета внахлёст никогда не лежат вровень (иначе мерцают). Самый верхний уровень стоит на уровне предметов
local LAYER_STEP = 0.025
local LAYER_TOP = 6 -- слои от этого и выше (скатерть, разметка): на них нет фона
local topLevel = 0 -- самый высокий уровень земли в этом мире

local function levelY(level: number): number
	return (level - topLevel) * LAYER_STEP
end

local function loadWorld(worldId: string)
	data = WorldGen.get(worldId)
	topLevel = GroundLevels.compute(data.statics)
end

local function tierOf(size: number): number
	return math.floor(math.log(size, 2))
end

local function buildIndex()
	for i, it in data.items do
		local size = Items.list[it.k].size * it.s
		local t = tierOf(size)
		local tier = index[t]
		if not tier then
			tier = { cell = 2 ^ t * 24, cells = {} }
			index[t] = tier
		end
		-- машина на круге вокруг квартала: кладём во все клетки, по которым она проезжает
		local lp = it.loop
		local ax0, az0, ax1, az1 = it.x, it.z, it.x, it.z
		if lp then
			ax0, az0, ax1, az1 = lp[1] - size, lp[2] - size, lp[3] + size, lp[4] + size
		end
		for cx = math.floor(ax0 / tier.cell), math.floor(ax1 / tier.cell) do
			for cz = math.floor(az0 / tier.cell), math.floor(az1 / tier.cell) do
				local key = cx * 100000 + cz
				local list = tier.cells[key]
				if not list then
					list = {}
					tier.cells[key] = list
				end
				table.insert(list, i)
			end
		end
	end
end

function WorldRenderer.itemSize(it): number
	return Items.list[it.k].size * it.s
end

-- текущая позиция предмета (живые и машины двигаются): x, z, высота над землёй, поворот
local frameT = 0
function WorldRenderer.posOf(it): (number, number, number, number)
	local kind = Items.list[it.k]
	local lift = it.y or 0 -- лежит на подставке (доска, тарелка)
	if not kind.move then
		return it.x, it.z, lift, it.yaw
	end
	local dx, dz, dy, yaw = Motion.offset(it, kind, kind.size * it.s, frameT)
	return it.x + dx, it.z + dz, dy + lift, yaw
end

-- предметы рядом с точкой (для поедания): вызывает fn(it) для всех нескрытых в радиусе r
-- с размером в пределах minSize..maxSize (грубо, по ярусам)
function WorldRenderer.near(x: number, z: number, r: number, maxSize: number, minSize: number, fn)
	for t, tier in index do
		if 2 ^ t > maxSize or 2 ^ (t + 1) < minSize then
			continue
		end
		local c = tier.cell
		-- запас на то, что живые уходят от своей точки
		local rr = r + 2 ^ (t + 1) * Motion.MAX_RANGE
		local seen = {} -- машины на кругах лежат в нескольких клетках
		for cx = math.floor((x - rr) / c), math.floor((x + rr) / c) do
			for cz = math.floor((z - rr) / c), math.floor((z + rr) / c) do
				local list = tier.cells[cx * 100000 + cz]
				if list then
					for _, i in list do
						local it = data.items[i]
						if it.loop then
							if seen[i] then
								continue
							end
							seen[i] = true
						end
						if not WorldRenderer.hidden[it.id] then
							fn(it)
						end
					end
				end
			end
		end
	end
end

WorldRenderer.golden = {} :: { [number]: boolean }
WorldRenderer.legendary = nil :: number?

local function goldOf(it): string
	if it.id == WorldRenderer.legendary then
		return "Leg"
	elseif WorldRenderer.golden[it.id] then
		return "G"
	end
	return ""
end

local GOLD = Color3.fromRGB(255, 205, 60)
local function makeGold(m: Model, legendary: boolean)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			d.Color = d.Color:Lerp(GOLD, 0.8)
			d.Reflectance = 0.25
		end
	end
	if legendary then
		local sp = Instance.new("Sparkles")
		sp.SparkleColor = GOLD
		sp.Parent = m.PrimaryPart
		local light = Instance.new("PointLight")
		light.Color = GOLD
		light.Range = 12
		light.Brightness = 3
		light.Parent = m.PrimaryPart
	end
end

local function poolKey(it, lod: boolean): string
	return Items.list[it.k].id .. "#" .. ((it.id % 4) + 1) .. (if lod then "L" else "") .. goldOf(it)
end

local function acquire(it, lod: boolean): Model
	local key = poolKey(it, lod)
	local list = pool[key]
	if list and #list > 0 then
		return table.remove(list)
	end
	local kind = Items.list[it.k]
	local t = if lod then ItemModels.lod(kind.id, (it.id % 4) + 1) else ItemModels.template(kind.id, (it.id % 4) + 1)
	local m = t:Clone()
	m:SetAttribute("PoolKey", key)
	m:SetAttribute("Lod", lod)
	local g = goldOf(it)
	if g ~= "" then
		makeGold(m, g == "Leg")
	end
	return m
end

local function release(m: Model)
	m.Parent = nil
	local key = m:GetAttribute("PoolKey")
	local list = pool[key]
	if not list then
		list = {}
		pool[key] = list
	end
	table.insert(list, m)
end

-- наклон над краем дыры: id -> {hx, hz (точка опоры на ободе), ax, az (ось), angle}
WorldRenderer.lean = {} :: { [number]: { hx: number, hz: number, ax: number, az: number, angle: number } }

local function poseOf(it): CFrame
	local x, z, dy, yaw = WorldRenderer.posOf(it)
	local cf = CFrame.new(View.toRender(x, Config.GroundY + dy, z)) * CFrame.Angles(0, yaw, 0)
	local kind = Items.list[it.k]
	if kind.move then
		-- походка: тело качается поверх движения (поворот вокруг точки на земле под предметом)
		local gy, roll, pitch = Motion.gait(it, kind, kind.size * it.s, frameT)
		cf = cf * CFrame.new(0, View.len(gy), 0) * CFrame.Angles(pitch, 0, roll)
	end
	local l = WorldRenderer.lean[it.id]
	if l and l.angle ~= 0 then
		local H = View.toRender(l.hx, Config.GroundY, l.hz)
		cf = CFrame.new(H) * CFrame.fromAxisAngle(Vector3.new(l.ax, 0, l.az), l.angle) * CFrame.new(-H) * cf
	end
	return cf
end

function WorldRenderer.place(m: Model, it)
	local scale = View.len(WorldRenderer.itemSize(it))
	if math.abs(m:GetScale() - scale) > scale * 1e-4 then
		m:ScaleTo(scale)
	end
	m:PivotTo(poseOf(it))
end

-- забрать модель предмета для анимации (рендер про неё забывает)
function WorldRenderer.take(it): Model?
	WorldRenderer.hidden[it.id] = true
	local m = active[it.id]
	active[it.id] = nil
	return m
end

-- вернуть модель в пул после анимации
function WorldRenderer.give(m: Model)
	release(m)
end

local popIn: { [number]: boolean } = {}
-- снова показать предмет (pop = с анимацией появления)
function WorldRenderer.show(id: number, pop: boolean?)
	WorldRenderer.hidden[id] = nil
	if pop then
		popIn[id] = true
	end
end

-- крупные предметы между камерой и дырой становятся полупрозрачными, чтобы не закрывать экран
local faded: { [Model]: boolean } = {}
local function setFade(m: Model, on: boolean)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if on then 0.7 else 0
		end
	end
end
fadeBlockers = function()
	local cam = workspace.CurrentCamera
	if not cam or not Hole then
		return
	end
	local C = cam.CFrame.Position
	local Hp = View.toRender(Hole.pos.X, Config.GroundY, Hole.pos.Y)
	local seg = Vector3.new(Hp.X - C.X, 0, Hp.Z - C.Z)
	local L2 = seg.X * seg.X + seg.Z * seg.Z
	local holeSize = Hole.size()
	local now = {}
	if L2 > 1e-8 then
		for id, m in active do
			local it = data.items[id]
			local size = WorldRenderer.itemSize(it)
			if size < holeSize * 1.5 then
				continue
			end
			local p = m:GetPivot().Position
			local t = ((p.X - C.X) * seg.X + (p.Z - C.Z) * seg.Z) / L2
			if t <= 0 or t >= 1.05 then
				continue
			end
			local qx, qz = C.X + seg.X * t - p.X, C.Z + seg.Z * t - p.Z
			local rad = View.len(size) * 0.6
			if qx * qx + qz * qz > rad * rad then
				continue
			end
			-- высота луча камеры над этим местом ниже верха предмета?
			local rayY = C.Y + (Hp.Y - C.Y) * t
			if rayY < p.Y + View.len(size) * 1.2 then
				now[m] = true
			end
		end
	end
	for m in faded do
		if not now[m] then
			setFade(m, false)
		end
	end
	for m in now do
		if not faded[m] then
			setFade(m, true)
		end
	end
	faded = now
end

-- вернуть предмет в обычное положение (после наклона)
function WorldRenderer.repose(id: number)
	local m = active[id]
	if m then
		m:PivotTo(poseOf(data.items[id]))
	end
end

function WorldRenderer.activeModel(id: number): Model?
	return active[id]
end

function WorldRenderer.item(id: number)
	return data.items[id]
end

---------------------------------------------------------------------
-- земля

local lastWindow: Vector3? = nil -- (x, z, k)

-- "лего"-пупырки картинкой: у всех кусков земли узор привязан к одной сетке (сдвиг от угла куска),
-- поэтому на стыках он не ломается, даже когда землю режет яма
local STUD_IMAGE = "rbxassetid://96130697816864"
local STUD = 1 -- шаг пупырок в studs вида
-- пупырки на траве: выключены (автору рябили в глаза), земля ровного цвета. true вернёт их
local GROUND_STUDS = false
local function setStuds(part: BasePart, on: boolean)
	local t = part:FindFirstChild("Studs") :: Texture?
	if not on then
		if t then
			t:Destroy()
		end
		return
	end
	if not t then
		local nt = Instance.new("Texture")
		nt.Name = "Studs"
		nt.Face = Enum.NormalId.Top
		nt.Texture = STUD_IMAGE
		nt.StudsPerTileU = STUD
		nt.StudsPerTileV = STUD
		nt.Parent = part
		t = nt
	end
	local tex = t :: Texture
	local x0 = part.Position.X - part.Size.X / 2
	local z0 = part.Position.Z - part.Size.Z / 2
	tex.OffsetStudsU = (-x0) % STUD
	tex.OffsetStudsV = (-z0) % STUD
end
local studded: { [Part]: boolean } = {}
local shownStatics = {} -- прямоугольники земли, которые сейчас видны (для фона)

local function updateStatics(force: boolean?)
	local size = Hole.size()
	local w = size * VIEW_R * 1.3
	local p = Hole.pos
	if not force and lastWindow then
		local moved = Vector2.new(p.X - lastWindow.X, p.Y - lastWindow.Y).Magnitude
		if moved < w * 0.25 and lastWindow.Z == View.k then
			return
		end
	end
	lastWindow = Vector3.new(p.X, p.Y, View.k)
	local wx0, wz0, wx1, wz1 = p.X - w, p.Y - w, p.X + w, p.Y + w
	table.clear(shownStatics)
	for i, r in data.statics do
		local x0, z0 = math.max(r[1], wx0), math.max(r[2], wz0)
		local x1, z1 = math.min(r[3], wx1), math.min(r[4], wz1)
		local part = staticParts[i]
		-- мелкий фон (цветочки, звёздочки) при большой дыре уже не виден: не держим лишние детали
		local tiny = math.max(r[3] - r[1], r[4] - r[2]) < size * 0.12
		if x1 - x0 <= 0 or z1 - z0 <= 0 or tiny then
			if part then
				part.Parent = nil
			end
			continue
		end
		if not part then
			part = Instance.new("Part")
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			-- "лего"-пупырки на земле, как в Roblox-симуляторах (у воды и дорог гладко)
			local c = r[5]
			local water = c.B > c.G and c.B > c.R + 0.15
			local dark = c.R + c.G + c.B < 0.9 -- дороги, космос
			-- пупырки только на траве (зелёное), не на асфальте/тротуарах/песке
			local green = c.G > c.R + 0.15 and c.G > c.B + 0.1
			local studs = GROUND_STUDS and green and r[6] >= 0 and r[6] < 3 and not water and not dark
			part.Material = if studs then Enum.Material.Plastic else Enum.Material.SmoothPlastic
			part.TopSurface = Enum.SurfaceType.Smooth
			part.BottomSurface = Enum.SurfaceType.Smooth
			studded[part] = studs or nil
			part.Color = r[5]
			staticParts[i] = part
		end
		local thick = 0.05
		local top = levelY(r[7])
		local sx, sz = math.min(View.len(x1 - x0), 2048), math.min(View.len(z1 - z0), 2048)
		part.Size = Vector3.new(math.max(sx, 0.001), thick, math.max(sz, 0.001))
		local c = View.toRender((x0 + x1) / 2, 0, (z0 + z1) / 2)
		part.CFrame = CFrame.new(c.X, top - thick / 2, c.Z)
		setStuds(part, studded[part] == true)
		part.Parent = staticFolder
		table.insert(shownStatics, r)
	end
end

---------------------------------------------------------------------
-- Фон на земле вокруг дыры (автор 2026-11-11: "чтоб не чувствовать пустоту"). Плоские пятна, цветочки,
-- волны, звёзды; их нельзя съесть. Узор строится по сетке вокруг дыры и подстраивается под её размер,
-- поэтому его всегда видно примерно одинаково густо. Цвет и вид берутся от земли под рисунком:
-- на траве пятна и цветы, на воде барашки волн, на песке и полях борозды, в космосе звёзды.
-- На асфальте, камне, скатерти и снегу фона нет.
local DECOR_R = 16 -- радиус узора в размерах дыры
local DECOR_CELL = 1.5 -- шаг сетки в размерах дыры (по одному рисунку на клетку)
local decorFolder = Instance.new("Folder")
decorFolder.Name = "Decor"
decorFolder.Parent = staticFolder
local decorPool: { Part } = {}
local decorUsed = 0
local decorKey: Vector3? = nil
local decorOn = true

local decorNear: { any } = {} -- куски земли рядом с дырой (ищем по ним, а не по всей карте)
local decorGround: any = nil -- кусок земли, на котором сейчас рисуем
-- уже нарисованные рисунки по клеткам (x0, z0, x1, z1, цвет): рисунки разного цвета на одной высоте
-- мерцают там, где накладываются, поэтому такой рисунок просто пропускаем
local decorPlaced: { [number]: { { any } } } = {}
local decorHashCell = 1

local function groundAt(x: number, z: number)
	local best
	for _, r in decorNear do
		if x >= r[1] and x <= r[3] and z >= r[2] and z <= r[4] and (not best or r[7] > best[7]) then
			best = r
		end
	end
	return best
end

local function shade(c: Color3, k: number): Color3
	local h, sat, v = c:ToHSV()
	return Color3.fromHSV(h, sat, math.clamp(v * k, 0, 1))
end

local function decorRect(x0: number, z0: number, x1: number, z1: number, col: Color3, layer: number)
	-- рисунок не вылезает за свой кусок земли и не ложится на то, что выше (дорожки, пруд, тротуары):
	-- иначе на одной высоте с ними он мерцает
	local g = decorGround
	if g then
		x0, z0, x1, z1 = math.max(x0, g[1]), math.max(z0, g[2]), math.min(x1, g[3]), math.min(z1, g[4])
		if x1 <= x0 or z1 <= z0 then
			return
		end
		for _, r in decorNear do
			if r[7] > g[7] and r[1] < x1 and r[3] > x0 and r[2] < z1 and r[4] > z0 then
				return
			end
		end
	end
	local hx0, hx1 = math.floor(x0 / decorHashCell), math.floor(x1 / decorHashCell)
	local hz0, hz1 = math.floor(z0 / decorHashCell), math.floor(z1 / decorHashCell)
	for hx = hx0, hx1 do
		for hz = hz0, hz1 do
			local list = decorPlaced[hx * 100003 + hz]
			if list then
				for _, q in list do
					if q[5] ~= col and q[1] < x1 and q[3] > x0 and q[2] < z1 and q[4] > z0 then
						return
					end
				end
			end
		end
	end
	local entry = { x0, z0, x1, z1, col }
	for hx = hx0, hx1 do
		for hz = hz0, hz1 do
			local k = hx * 100003 + hz
			local list = decorPlaced[k]
			if not list then
				list = {}
				decorPlaced[k] = list
			end
			table.insert(list, entry)
		end
	end
	decorUsed += 1
	local p = decorPool[decorUsed]
	if not p then
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		decorPool[decorUsed] = p
	end
	p.Color = col
	p.Transparency = 0
	local thick = 0.05
	local top = levelY(layer)
	p.Size = Vector3.new(math.max(View.len(x1 - x0), 0.001), thick, math.max(View.len(z1 - z0), 0.001))
	local c = View.toRender((x0 + x1) / 2, 0, (z0 + z1) / 2)
	p.CFrame = CFrame.new(c.X, top - thick / 2, c.Z)
	p:SetAttribute("W", Vector3.new(x0, z0, 0))
	p:SetAttribute("W1", Vector3.new(x1, z1, 0))
	p.Parent = decorFolder
end

local FLOWERS = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 235, 110), Color3.fromRGB(250, 150, 195) }
local STARS = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 240, 180), Color3.fromRGB(180, 210, 255), Color3.fromRGB(225, 190, 255) }

local function updateDecor(force: boolean?)
	local size = Hole.size()
	-- размер узора меняется ступеньками (x2), чтобы он не "плыл" при каждом съеденном предмете
	local unit = 2 ^ math.floor(math.log(size, 2))
	local cell = unit * DECOR_CELL
	local p = Hole.pos
	local key = Vector3.new(math.floor(p.X / cell), math.floor(p.Y / cell), unit * 1000 + View.k)
	if not force and key == decorKey then
		return
	end
	decorKey = key
	decorUsed = 0
	if decorOn then
		local n = math.ceil(DECOR_R * unit / cell)
		local ext = (n + 2) * cell
		table.clear(decorNear)
		table.clear(decorPlaced)
		decorHashCell = cell
		for _, r in shownStatics do
			if r[1] < p.X + ext and r[3] > p.X - ext and r[2] < p.Y + ext and r[4] > p.Y - ext then
				table.insert(decorNear, r)
			end
		end
		local seed = (data.hash and #tostring(data.hash) or 0) + 17
		for cx = key.X - n, key.X + n do
			for cz = key.Y - n, key.Y + n do
				local rng = Random.new((cx * 73856093 + cz * 19349663 + math.floor(math.log(unit, 2) + 40) * 83492791 + seed) % 2147483647)
				if rng:NextNumber() < 0.25 then
					continue
				end
				local x = (cx + 0.15 + rng:NextNumber() * 0.7) * cell
				local z = (cz + 0.15 + rng:NextNumber() * 0.7) * cell
				local g = groundAt(x, z)
				if not g then
					continue
				end
				decorGround = g
				local c: Color3 = g[5]
				local layer = g[7] + 0.5
				if g[6] > LAYER_TOP - 1 then
					continue -- верхние слои (скатерть, разметка): над ними фону места нет
				end
				local h, sat, v = c:ToHSV()
				local roll = rng:NextNumber()
				local u = unit * (0.5 + rng:NextNumber() * 0.7)
				if v < 0.25 then
					-- космос: звёздочки и редкие цветные облачка пыли
					if roll < 0.9 then
						for _ = 1, rng:NextInteger(1, 3) do
							local sx = x + (rng:NextNumber() - 0.5) * cell * 0.8
							local sz = z + (rng:NextNumber() - 0.5) * cell * 0.8
							local d = u * (0.04 + rng:NextNumber() * 0.06)
							decorRect(sx - d, sz - d, sx + d, sz + d, STARS[rng:NextInteger(1, #STARS)], layer)
						end
					else
						local col = Color3.fromHSV(0.6 + rng:NextNumber() * 0.3, 0.45, math.max(v, 0.1) * 1.5)
						decorRect(x - u * 1.3, z - u * 0.7, x + u * 1.3, z + u * 0.7, col, layer)
						decorRect(x - u * 0.8, z - u * 1.1, x + u * 0.8, z + u * 1.1, col, layer)
					end
				elseif sat < 0.18 and v < 0.85 then
					continue -- асфальт, камень: без фона
				elseif h > 0.5 and h < 0.7 and c.B > c.R + 0.15 then
					-- вода: белые барашки и светлые пятна-отмели
					if roll < 0.7 then
						local w = u * 0.09
						local col = if v > 0.8 then shade(c, 0.88) else Color3.new(1, 1, 1):Lerp(c, 0.25)
						decorRect(x - u * 0.7, z - w, x + u * 0.7, z + w, col, layer)
						if rng:NextNumber() < 0.5 then
							decorRect(x - u * 0.2, z + w * 3, x + u * 0.9, z + w * 5, col, layer)
						end
					else
						local col = shade(c, 1.1)
						decorRect(x - u * 1.2, z - u * 0.6, x + u * 1.2, z + u * 0.6, col, layer)
						decorRect(x - u * 0.7, z - u * 1, x + u * 0.7, z + u * 1, col, layer)
					end
				elseif h > 0.2 and h < 0.45 then
					-- трава: пятна другого оттенка, цветочки, тёмные кустики-точки
					if roll < 0.45 then
						local col = shade(c, if rng:NextNumber() < 0.5 then 0.9 else 1.08)
						decorRect(x - u * 1.2, z - u * 0.6, x + u * 1.2, z + u * 0.6, col, layer)
						decorRect(x - u * 0.7, z - u * 1, x + u * 0.7, z + u * 1, col, layer)
					elseif roll < 0.8 then
						local col = FLOWERS[rng:NextInteger(1, #FLOWERS)]
						for _ = 1, rng:NextInteger(3, 5) do
							local sx = x + (rng:NextNumber() - 0.5) * u * 1.6
							local sz = z + (rng:NextNumber() - 0.5) * u * 1.6
							local d = u * 0.09
							decorRect(sx - d, sz - d, sx + d, sz + d, col, layer)
						end
					else
						local col = shade(c, 0.68)
						for _ = 1, rng:NextInteger(2, 3) do
							local sx = x + (rng:NextNumber() - 0.5) * u * 1.4
							local sz = z + (rng:NextNumber() - 0.5) * u * 1.4
							local d = u * 0.22
							decorRect(sx - d, sz - d, sx + d, sz + d, col, layer)
						end
					end
				elseif h > 0.04 and h < 0.18 and sat > 0.2 then
					-- песок, поля: борозды и пятнышки чуть темнее
					local col = shade(c, 0.85)
					if roll < 0.6 then
						local w = u * 0.08
						for k = -1, 1 do
							decorRect(x - u, z + k * u * 0.4 - w, x + u, z + k * u * 0.4 + w, col, layer)
						end
					else
						decorRect(x - u * 0.9, z - u * 0.5, x + u * 0.9, z + u * 0.5, col, layer)
						decorRect(x - u * 0.5, z - u * 0.8, x + u * 0.5, z + u * 0.8, col, layer)
					end
				end
				-- остальное (скатерть, снег, крыши, плитка) без фона
			end
		end
	end
	for i = decorUsed + 1, #decorPool do
		decorPool[i].Parent = nil
	end
end

-- Вырез под яму: куски земли, которые задевают квадрат вокруг дыры, прячем и вместо них ставим
-- полосы вокруг квадрата и мелкую плитку внутри квадрата, кроме круга дыры. Края плиток закрывает обод.
local CUT_TILES = 28 -- плиток по стороне квадрата
local CUT_THICK = 0.35 -- толщина кусков вокруг выреза (studs вида), глубже верха стенок ямы
local CUT_OVERLAP = 0.02 -- нахлёст соседних кусков (studs вида), чтобы не было щелей
-- соседние куски стоят на волосок выше друг друга (меньше пикселя): боковая стенка нижнего
-- уходит под верх верхнего. Если верх ровно вровень, по стыку видна светлая линия.
-- Держать много меньше шага слоёв (LAYER_STEP / 2), иначе слои снова начнут "драться"
local CUT_LIFT = 0.0015
local cutPool: { Part } = {}
local cutHidden: { [Part]: boolean } = {}

local function setHidden(part: Part, on: boolean)
	part.Transparency = if on then 1 else 0
	local t = part:FindFirstChild("Studs") :: Texture?
	if t then
		t.Transparency = if on then 1 else 0
	end
end

function WorldRenderer.cutGround(c: Vector3?, r: number)
	local used = 0
	local function piece(src: Part, x0: number, x1: number, z0: number, z1: number, top: number, thick: number, lift: number)
		if x1 - x0 < 1e-4 or z1 - z0 < 1e-4 then
			return
		end
		used += 1
		local p = cutPool[used]
		if not p then
			p = Instance.new("Part")
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			cutPool[used] = p
		end
		-- края выреза толстые: со стороны ямы видно "срез земли", а не щель под тонкой плитой
		thick = math.max(thick, CUT_THICK)
		-- куски чуть заходят друг на друга: иначе на стыках видеокарта оставляет щель в пиксель
		-- (светлые полосы через всю траву). Узор привязан к общей сетке, поэтому нахлёст не виден
		x0 -= CUT_OVERLAP
		x1 += CUT_OVERLAP
		z0 -= CUT_OVERLAP
		z1 += CUT_OVERLAP
		p.Color = src.Color
		p.Material = src.Material
		p.Size = Vector3.new(x1 - x0, thick, z1 - z0)
		top += lift * CUT_LIFT
		p.CFrame = CFrame.new((x0 + x1) / 2, top - thick / 2, (z0 + z1) / 2)
		setStuds(p, studded[src] == true)
		p.Parent = staticFolder
	end

	local now: { [Part]: boolean } = {}
	if c then
		-- края квадрата ставим на сетку пупырок: стык кусков приходится между пупырками и не виден
		-- (иначе через всю траву тянутся полосы, где пупырки разрезаны)
		local sx0, sx1 = math.floor((c.X - r) / STUD) * STUD, math.ceil((c.X + r) / STUD) * STUD
		local sz0, sz1 = math.floor((c.Z - r) / STUD) * STUD, math.ceil((c.Z + r) / STUD) * STUD
		local hit = {}
		for _, part in staticParts do
			if part.Parent ~= staticFolder then
				continue
			end
			local pos, size = part.Position, part.Size
			local x0, x1 = pos.X - size.X / 2, pos.X + size.X / 2
			local z0, z1 = pos.Z - size.Z / 2, pos.Z + size.Z / 2
			if x1 <= sx0 or x0 >= sx1 or z1 <= sz0 or z0 >= sz1 then
				continue
			end
			now[part] = true
			local top = pos.Y + size.Y / 2
			table.insert(hit, { part, x0, x1, z0, z1, top, size.Y })
			-- полосы вокруг квадрата
			piece(part, x0, math.min(x1, sx0), z0, z1, top, size.Y, 0)
			piece(part, math.max(x0, sx1), x1, z0, z1, top, size.Y, 0)
			local mx0, mx1 = math.max(x0, sx0), math.min(x1, sx1)
			piece(part, mx0, mx1, z0, math.min(z1, sz0), top, size.Y, 1)
			piece(part, mx0, mx1, math.max(z0, sz1), z1, top, size.Y, 1)
		end
		-- плитка внутри квадрата: по рядам, соседние одного куска сливаем в одну
		-- плитка тоже по сетке: в одной пупырке целое число плиток
		local per = math.max(1, math.ceil(CUT_TILES * STUD / (2 * r)))
		local ts = STUD / per
		local nx = math.round((sx1 - sx0) / ts)
		local nz = math.round((sz1 - sz0) / ts)
		for iz = 0, nz - 1 do
			local tz = sz0 + (iz + 0.5) * ts
			local runSrc, runX0, runTop, runThick = nil, 0, 0, 0
			for ix = 0, nx do
				local src, top, thick = nil, -math.huge, 0
				if ix < nx then
					local tx = sx0 + (ix + 0.5) * ts
					-- плитка нужна, если хоть угол снаружи круга: тогда щелей нет, а то, что залезло
					-- внутрь (меньше плитки), закрывает обод
					local fx, fz = math.abs(tx - c.X) + ts / 2, math.abs(tz - c.Z) + ts / 2
					if fx * fx + fz * fz > r * r then
						for _, h in hit do
							if tx >= h[2] and tx <= h[3] and tz >= h[4] and tz <= h[5] and h[6] > top then
								src, top, thick = h[1], h[6], h[7]
							end
						end
					end
				end
				if src ~= runSrc then
					if runSrc then
						piece(runSrc, runX0, sx0 + ix * ts, tz - ts / 2, tz + ts / 2, runTop, runThick, 2 + iz % 2)
					end
					runSrc, runX0, runTop, runThick = src, sx0 + ix * ts, top, thick
				end
			end
		end
	end
	if c then
		-- фон рядом с ямой прячем целиком (он мелкий, по краю ямы его не видно)
		local sx0, sx1 = c.X - r * 1.15, c.X + r * 1.15
		local sz0, sz1 = c.Z - r * 1.15, c.Z + r * 1.15
		for i = 1, decorUsed do
			local part = decorPool[i]
			local pos, size = part.Position, part.Size
			if pos.X + size.X / 2 > sx0 and pos.X - size.X / 2 < sx1 and pos.Z + size.Z / 2 > sz0 and pos.Z - size.Z / 2 < sz1 then
				now[part] = true
			end
		end
	end
	for part in now do
		if not cutHidden[part] then
			setHidden(part, true)
		end
	end
	for part in cutHidden do
		if not now[part] then
			setHidden(part, false)
		end
	end
	cutHidden = now
	for i = used + 1, #cutPool do
		cutPool[i].Parent = nil
	end
end

---------------------------------------------------------------------
-- предметы

local Settings
local function updateItems()
	local perf = Settings and Settings.get("perf")
	local budget = if perf then 900 else BUDGET
	local minVisible = if perf then 0.11 else MIN_VISIBLE
	local size = Hole.size()
	local p = Hole.pos
	local R = size * VIEW_R
	local minSize = size * minVisible
	local want = {}
	local count = 0
	local seen = {}
	for t, tier in index do
		if 2 ^ (t + 1) < minSize then
			continue
		end
		local c = tier.cell
		for cx = math.floor((p.X - R) / c), math.floor((p.X + R) / c) do
			for cz = math.floor((p.Y - R) / c), math.floor((p.Y + R) / c) do
				local list = tier.cells[cx * 100000 + cz]
				if list then
					for _, i in list do
						local it = data.items[i]
						if WorldRenderer.hidden[it.id] then
							continue
						end
						local s = WorldRenderer.itemSize(it)
						if s < minSize then
							continue
						end
						local ix, iz = it.x, it.z
						if it.loop then
							if seen[i] then
								continue
							end
							seen[i] = true
							ix, iz = WorldRenderer.posOf(it)
						end
						local dx, dz = ix - p.X, iz - p.Y
						local d2 = dx * dx + dz * dz
						local rr = R + s
						if d2 < rr * rr then
							count += 1
							local lod = s < size * LOD_SIZE and d2 > (size * LOD_DIST) ^ 2
							want[count] = { it, s * s / (d2 + size * size), lod }
						end
					end
				end
			end
		end
	end
	if count > budget then
		table.sort(want, function(a, b)
			return a[2] > b[2]
		end)
		for i = budget + 1, count do
			want[i] = nil
		end
	end
	local keep = {}
	for _, w in want do
		local it = w[1]
		keep[it.id] = true
		local cur = active[it.id]
		if cur and (cur:GetAttribute("Lod") ~= w[3] or cur:GetAttribute("PoolKey") ~= poolKey(it, w[3])) then
			release(cur)
			active[it.id] = nil
			cur = nil
		end
		if not cur then
			local m = acquire(it, w[3])
			WorldRenderer.place(m, it)
			m.Parent = itemFolder
			active[it.id] = m
			rigs[m] = RigAnimator.isRig(m) or nil
			if popIn[it.id] then
				popIn[it.id] = nil
				SwallowFX.grow(m, it)
			end
		end
	end
	for id, m in active do
		if not keep[id] then
			release(m)
			active[id] = nil
		end
	end
end

local function rescaleAll()
	for id, m in active do
		WorldRenderer.place(m, data.items[id])
	end
	updateStatics(true)
end

---------------------------------------------------------------------

WorldRenderer.fogColor = Color3.fromRGB(205, 228, 245)

local function setupLook()
	local look = data.look or {}
	WorldRenderer.fogColor = look.fog or Color3.fromRGB(205, 228, 245)
	if look.space then
		Lighting.ClockTime = 0
		-- ночью от луны мало света и цвета становятся грязными: светлая заливка, чтобы планеты и галактики были яркими
		Lighting.Brightness = 2
		Lighting.Ambient = Color3.fromRGB(205, 205, 225)
		Lighting.OutdoorAmbient = Color3.fromRGB(195, 195, 220)
	else
		Lighting.ClockTime = look.clock or 14.5
		Lighting.Brightness = 2.2
		Lighting.Ambient = Color3.fromRGB(115, 120, 140)
		Lighting.OutdoorAmbient = Color3.fromRGB(150, 155, 175)
	end
	-- без бликов: никакого зеркального отражения, мягкая заливка от неба
	Lighting.EnvironmentDiffuseScale = 0.35
	Lighting.EnvironmentSpecularScale = 0
	Lighting.ExposureCompensation = 0
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.5
	Lighting.GeographicLatitude = 30
	-- эффекты из шаблона места (лучи, размытие вдали, свечение) дают "отсвет" и муть: выключаем
	for _, e in Lighting:GetChildren() do
		if e:IsA("SunRaysEffect") or e:IsA("DepthOfFieldEffect") or e:IsA("BloomEffect") or e:IsA("BlurEffect") then
			e.Enabled = false
		end
		if e:IsA("Atmosphere") then
			e:Destroy()
		end
	end
	local cc = Lighting:FindFirstChild("HoleColor") or Instance.new("ColorCorrectionEffect")
	cc.Name = "HoleColor"
	cc.Saturation = 0.1
	cc.Contrast = 0.06
	cc.Brightness = 0
	cc.TintColor = Color3.new(1, 1, 1)
	cc.Parent = Lighting
end

function WorldRenderer.init(_, controllers)
	ItemModels.preload()
	Hole = controllers.HoleController
	View = controllers.View
	SwallowFX = controllers.SwallowFX
	RigAnimator = controllers.RigAnimator
	Settings = controllers.SettingsPanel
	loadWorld(workspace:GetAttribute("H_World") or "City")
	buildIndex()
end

function WorldRenderer.data()
	return data
end

-- другой мир: выбросить всё нарисованное и построить заново
function WorldRenderer.reload(worldId: string)
	for _, m in active do
		m:Destroy()
	end
	table.clear(active)
	for _, list in pool do
		for _, m in list do
			m:Destroy()
		end
	end
	table.clear(pool)
	for _, part in staticParts do
		part:Destroy()
	end
	table.clear(staticParts)
	table.clear(cutHidden)
	table.clear(studded)
	table.clear(index)
	table.clear(WorldRenderer.hidden)
	table.clear(popIn)
	lastWindow = nil
	loadWorld(worldId)
	buildIndex()
	setupLook()
	updateStatics(true)
	updateDecor(true)
	updateItems()
end

function WorldRenderer.start()
	setupLook()
	folder.Parent = workspace
	local serverHash = workspace:GetAttribute("H_WorldHash")
	if serverHash and serverHash ~= data.hash then
		warn("[Hole] world hash mismatch: client " .. data.hash .. " server " .. tostring(serverHash))
	end
	print(string.format("[Hole] world: %d items, %d ground rects", #data.items, #data.statics))

	View.changed.Event:Connect(rescaleAll)
	View.changed.Event:Connect(function()
		updateStatics(true)
		updateDecor(true)
	end)
	-- живые и машины: каждый кадр двигаем видимые
	frameT = Motion.now()
	RunService.RenderStepped:Connect(function()
		frameT = Motion.now()
		for id, m in active do
			local it = data.items[id]
			local kind = Items.list[it.k]
			if kind.move or WorldRenderer.lean[id] then
				m:PivotTo(poseOf(it))
			end
			if kind.move or rigs[m] then
				RigAnimator.pose(m, it, kind, kind.size * it.s, frameT)
			end
		end
		RigAnimator.flush()
		fadeBlockers()
	end)
	updateStatics(true)
	updateItems()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.15 then
			return
		end
		acc = 0
		updateStatics()
		updateDecor()
		updateItems()
	end)
	Players.LocalPlayer:GetAttributeChangedSignal("HoleSize"):Connect(function()
		lastWindow = nil
	end)
end

return WorldRenderer
