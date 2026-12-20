-- Лес2: избы, развалины, колодец, забор, камни из частей (Part). Запускается один раз в Studio (Edit):
-- execute_luau с этим текстом создаёт ReplicatedStorage/Models/Forest/Forest<Имя>. Модели живут в месте
-- (Rojo их не трогает), этот файл нужен, чтобы пересоздать их. Правило 5: PrimaryPart "Root" внизу по центру.
-- Цвета из Config.Palette (Св1): Bark, OldWood, GreyStone, Moss, Straw. Все части твёрдые (CanCollide, CanQuery),
-- внутри изб и остовов стоит невидимый твёрдый блок (Filler): внутрь враги не заходят, карманов не будет.
local folder = game.ReplicatedStorage.Models.Forest
local PI = math.pi
local ROCK, WOOD, PLANKS, GRASS = Enum.Material.Slate, Enum.Material.Wood, Enum.Material.WoodPlanks, Enum.Material.Grass

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local bark, oldWood, dark = rgb(78, 58, 42), rgb(104, 82, 60), rgb(66, 52, 40)
local weathered = rgb(92, 80, 64)
local straw, strawDark = rgb(118, 102, 70), rgb(96, 82, 56)
local stone, stoneDark = rgb(176, 178, 170), rgb(138, 140, 134) -- светлее: материал GF_DarkRock умножает цвет
local moss = rgb(66, 96, 52)
local iron = rgb(112, 70, 50)

local function newModel(name)
	local old = folder:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CastShadow = false
	root.CFrame = CFrame.new(0, 0.1, 0)
	root.Parent = m
	m.PrimaryPart = root
	m.WorldPivot = root.CFrame
	m.Parent = folder
	return m
end

-- cf в мире модели (земля y = 0). solid по умолчанию true
local function part(m, shape, size, cf, mat, color, solid, shadow)
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	p.Anchored = true
	local s = solid ~= false
	p.CanCollide = s
	p.CanQuery = s
	p.CanTouch = false
	p.CastShadow = shadow ~= false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if mat == ROCK then
		p.MaterialVariant = "GF_DarkRock"
	end
	p.Parent = m
	return p
end

local function block(m, size, pos, yaw, mat, color, solid, shadow, tiltX, tiltZ)
	return part(
		m,
		Enum.PartType.Block,
		size,
		CFrame.new(pos) * CFrame.Angles(tiltX or 0, yaw or 0, tiltZ or 0),
		mat,
		color,
		solid,
		shadow
	)
end

-- невидимый твёрдый блок внутри постройки (враги не заходят)
local function filler(m, size, pos, yaw)
	local p = part(m, Enum.PartType.Block, size, CFrame.new(pos) * CFrame.Angles(0, yaw or 0, 0), WOOD, dark, true, false)
	p.Name = "Filler"
	p.Transparency = 1
	return p
end

-- стена из досок от a до b (точки на земле), высота h, толщина th, проёмы gaps = { {от, до, низ, верх} } вдоль стены
local function wall(m, a, b, h, th, gaps, mat, color, y0base)
	local d = b - a
	local len = d.Magnitude
	local yaw = math.atan2(-d.Z, d.X)
	local dir = d.Unit
	local function seg(s0, s1, y0, y1, col)
		if s1 - s0 < 0.05 or y1 - y0 < 0.05 then
			return
		end
		local c = a + dir * ((s0 + s1) / 2)
		block(m, Vector3.new(s1 - s0, y1 - y0, th), Vector3.new(c.X, (y0 + y1) / 2 + (y0base or 0), c.Z), yaw, mat, col or color)
	end
	local gs = table.clone(gaps or {})
	table.sort(gs, function(p, q)
		return p[1] < q[1]
	end)
	local cursor = 0
	for _, g in gs do
		seg(cursor, g[1], 0, h)
		seg(g[1], g[2], 0, g[3])
		seg(g[1], g[2], g[4], h)
		cursor = g[2]
	end
	seg(cursor, len, 0, h)
end

-- стена из брёвен: rows рядов, ряд лежит на высоте 0.5 + i * step; проёмы по высоте: gaps = { {от, до, ряд с, ряд по} }
local function logWall(m, a, b, rows, d, gaps, color, offset)
	local dv = b - a
	local len = dv.Magnitude
	local yaw = math.atan2(-dv.Z, dv.X)
	local dir = dv.Unit
	for i = 0, rows - 1 do
		local y = d / 2 + i * d * 0.92
		local s0 = -(offset or 0) * (i % 2)
		local pieces = { { s0, len + (offset or 0) * ((i + 1) % 2) } }
		for _, g in gaps do
			if i >= g[3] and i <= g[4] then
				local nextP = {}
				for _, p in pieces do
					if g[2] <= p[1] or g[1] >= p[2] then
						table.insert(nextP, p)
					else
						if g[1] > p[1] then
							table.insert(nextP, { p[1], g[1] })
						end
						if g[2] < p[2] then
							table.insert(nextP, { g[2], p[2] })
						end
					end
				end
				pieces = nextP
			end
		end
		for _, p in pieces do
			local c = a + dir * ((p[1] + p[2]) / 2)
			part(
				m,
				Enum.PartType.Cylinder,
				Vector3.new(p[2] - p[1], d, d),
				CFrame.new(c.X, y, c.Z) * CFrame.Angles(0, yaw, 0),
				WOOD,
				if i % 3 == 0 then color else bark
			)
		end
	end
end

-- двускатная крыша: ширина W вдоль X, глубина D вдоль Z, подъём rh, свес ov; skip = "+" или "-" убирает скат
local function gable(m, W, D, y0, rh, ov, mat, color, skip)
	local run = D / 2 + ov
	local slope = math.sqrt(run * run + rh * rh)
	local tilt = math.atan2(rh, run)
	for _, sgn in { 1, -1 } do
		if skip ~= (if sgn == 1 then "+" else "-") then
			block(
				m,
				Vector3.new(W + ov, 0.5, slope),
				Vector3.new(0, y0 + rh / 2, sgn * run / 2),
				0,
				mat,
				color,
				true,
				true,
				sgn * tilt,
				0
			)
		end
	end
end

local function stick(m, pos, len, d, yaw, tilt, color)
	local r = CFrame.Angles(0, yaw, 0) * CFrame.Angles(tilt, 0, 0)
	return part(
		m,
		Enum.PartType.Cylinder,
		Vector3.new(len, d, d),
		CFrame.new(pos) * r * CFrame.new(0, len / 2, 0) * CFrame.Angles(0, 0, PI / 2),
		WOOD,
		color
	)
end

-- ForestHut1: кривая дощатая избушка, крыша съехала, окно без стекла, дверь висит
do
	local m = newModel("ForestHut1")
	local W, D, H = 10, 8, 6.4
	local x, z = W / 2, D / 2
	wall(m, Vector3.new(-x, 0, z), Vector3.new(x, 0, z), H, 0.7, { { 1.6, 3.8, 0, 4.8 }, { 6.8, 8.6, 2.2, 4.4 } }, PLANKS, weathered)
	wall(m, Vector3.new(x, 0, -z), Vector3.new(-x, 0, -z), H, 0.7, { { 3.2, 5.2, 2.4, 4.6 } }, PLANKS, oldWood)
	wall(m, Vector3.new(x, 0, z), Vector3.new(x, 0, -z), H, 0.7, {}, PLANKS, weathered)
	wall(m, Vector3.new(-x, 0, -z), Vector3.new(-x, 0, z), H, 0.7, { { 2.4, 4.4, 2.2, 4.2 } }, PLANKS, oldWood)
	-- дверь висит на одной петле
	block(m, Vector3.new(0.25, 4.6, 2), Vector3.new(-2.6, 2.2, z + 1.2), 0.55, PLANKS, dark, true, true, 0, 0.18)
	gable(m, W, D, H, 2.8, 1.0, PLANKS, bark, nil)
	-- съехавший конёк: кусок крыши сдвинут и просел
	block(m, Vector3.new(4.5, 0.5, 4), Vector3.new(3.2, H + 0.6, -2.4), 0.3, PLANKS, dark, true, true, -0.4, 0.2)
	block(m, Vector3.new(1.1, 3.4, 1.1), Vector3.new(-3.2, H + 1.6, -1.8), 0, ROCK, stoneDark, true, true)
	filler(m, Vector3.new(W - 1.2, 5, D - 1.2), Vector3.new(0, 2.5, 0))
	block(m, Vector3.new(3, 0.3, 2), Vector3.new(0.5, 0.1, z + 2.2), 0.2, GRASS, moss, false, false)
end

-- ForestHut2: сруб из брёвен, часть крыши провалилась
do
	local m = newModel("ForestHut2")
	local W, D = 11, 9
	local x, z = W / 2, D / 2
	local rows = 7
	local d = 1
	logWall(m, Vector3.new(-x, 0, z), Vector3.new(x, 0, z), rows, d, { { 4.2, 6.6, 0, 4 } }, oldWood, 0.5)
	logWall(m, Vector3.new(x, 0, -z), Vector3.new(-x, 0, -z), rows, d, {}, oldWood, 0.5)
	logWall(m, Vector3.new(x, 0, z), Vector3.new(x, 0, -z), rows, d, { { 3.4, 5.0, 2, 4 } }, oldWood, 0.5)
	logWall(m, Vector3.new(-x, 0, -z), Vector3.new(-x, 0, z), rows, d, {}, oldWood, 0.5)
	local H = rows * d * 0.92 + 0.3
	-- торцы под крышей
	block(m, Vector3.new(0.8, 2.2, D - 1), Vector3.new(x - 0.4, H + 1, 0), 0, WOOD, bark)
	block(m, Vector3.new(0.8, 2.2, D - 1), Vector3.new(-x + 0.4, H + 1, 0), 0, WOOD, bark)
	gable(m, W, D, H, 2.6, 0.9, PLANKS, bark, "-")
	-- провалившийся скат: доски лежат внутри наискось
	block(m, Vector3.new(W - 1, 0.5, 4.6), Vector3.new(0, H - 0.4, -2.2), 0, PLANKS, dark, true, true, 0.75, 0.06)
	block(m, Vector3.new(2.2, 0.4, 3.6), Vector3.new(-3, H + 0.9, -3.2), 0.6, PLANKS, bark, true, true, -0.5, 0.3)
	filler(m, Vector3.new(W - 1.4, 5.4, D - 1.4), Vector3.new(0, 2.7, 0))
	block(m, Vector3.new(3.2, 0.3, 2.4), Vector3.new(-3.4, 0.1, z + 1.8), 0.3, GRASS, moss, false, false)
end

-- ForestHut3: избушка на сваях с рваной соломенной крышей (жутковатая)
do
	local m = newModel("ForestHut3")
	local W, D = 7, 7
	local ph = 3.4 -- высота свай
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			stick(m, Vector3.new(sx * (W / 2 - 0.5), 0, sz * (D / 2 - 0.5)), ph + 0.2, 0.9, 0, (sx * sz) * 0.04, bark)
		end
	end
	block(m, Vector3.new(W + 0.8, 0.5, D + 0.8), Vector3.new(0, ph + 0.1, 0), 0, PLANKS, dark)
	local y = ph + 0.35
	local h = 4.2
	wall(m, Vector3.new(-W / 2, 0, D / 2), Vector3.new(W / 2, 0, D / 2), h, 0.6, { { 2.4, 4.6, 0, 3.4 } }, PLANKS, weathered, y)
	wall(m, Vector3.new(W / 2, 0, -D / 2), Vector3.new(-W / 2, 0, -D / 2), h, 0.6, { { 2.4, 4.4, 2, 3.4 } }, PLANKS, oldWood, y)
	wall(m, Vector3.new(W / 2, 0, D / 2), Vector3.new(W / 2, 0, -D / 2), h, 0.6, {}, PLANKS, weathered, y)
	wall(m, Vector3.new(-W / 2, 0, -D / 2), Vector3.new(-W / 2, 0, D / 2), h, 0.6, {}, PLANKS, oldWood, y)
	-- соломенная крыша: четыре ската, два разорваны
	local top = y + h
	local rh = 3.2
	local run = W / 2 + 0.9
	local slope = math.sqrt(run * run + rh * rh)
	local tilt = math.atan2(rh, run)
	for k = 0, 3 do
		local yaw = k * PI / 2
		local cf = CFrame.Angles(0, yaw, 0) * CFrame.new(0, top + rh / 2, run / 2) * CFrame.Angles(tilt, 0, 0)
		local p = part(m, Enum.PartType.Block, Vector3.new(W + 1.6 - (k % 2) * 0.4, 0.6, slope), cf, GRASS, if k % 2 == 0 then straw else strawDark, true, true)
		if k == 1 then
			p.Size = Vector3.new(p.Size.X * 0.55, 0.6, slope)
			p.CFrame = p.CFrame * CFrame.new(-1.6, 0, 0)
		end
		if k == 3 then
			p.Size = Vector3.new(p.Size.X * 0.7, 0.6, slope * 0.7)
			p.CFrame = p.CFrame * CFrame.new(1.2, -0.2, 0.4)
		end
	end
	filler(m, Vector3.new(W - 1, ph + h + 2, D - 1), Vector3.new(0, (ph + h + 2) / 2, 0))
	-- лесенка к двери и мешок соломы
	block(m, Vector3.new(1.4, 0.3, 3.6), Vector3.new(0.2, 1.7, D / 2 + 1.6), 0, PLANKS, dark, true, true, 0.85, 0)
	block(m, Vector3.new(2.2, 0.5, 2), Vector3.new(-3, 0.25, D / 2 + 2), 0.4, GRASS, strawDark, false, false)
end

-- ForestHouseFrame: остов дома без крыши: стойки, куски стен из досок
do
	local m = newModel("ForestHouseFrame")
	local W, D, H = 12, 9, 7
	for xi = 0, 3 do
		for _, sz in { -1, 1 } do
			local h = H - (if (xi + (sz + 1)) % 3 == 0 then 2.4 else 0)
			block(m, Vector3.new(0.7, h, 0.7), Vector3.new(-W / 2 + xi * W / 3, h / 2, sz * D / 2), 0, WOOD, if xi % 2 == 0 then bark else oldWood)
		end
	end
	for _, sx in { -1, 1 } do
		block(m, Vector3.new(0.7, H - 1.2, 0.7), Vector3.new(sx * W / 2, (H - 1.2) / 2, 0), 0, WOOD, bark)
	end
	-- перекладины и куски стен
	block(m, Vector3.new(W, 0.5, 0.5), Vector3.new(0, H - 0.4, D / 2), 0, WOOD, oldWood, true, true, 0, 0.03)
	block(m, Vector3.new(W / 2, 0.5, 0.5), Vector3.new(-W / 4, H - 0.4, -D / 2), 0, WOOD, oldWood)
	block(m, Vector3.new(0.5, 0.5, D), Vector3.new(-W / 2, H - 1.5, 0), 0, WOOD, oldWood)
	wall(m, Vector3.new(-W / 2, 0, D / 2), Vector3.new(-W / 6, 0, D / 2), 3.4, 0.5, {}, PLANKS, weathered)
	wall(m, Vector3.new(W / 6, 0, -D / 2), Vector3.new(W / 2, 0, -D / 2), 4.6, 0.5, { { 1.2, 2.6, 1.8, 3.2 } }, PLANKS, oldWood)
	wall(m, Vector3.new(W / 2, 0, D / 2), Vector3.new(W / 2, 0, 1), 2.6, 0.5, {}, PLANKS, weathered)
	-- упавшие балки и доски
	block(m, Vector3.new(7, 0.5, 0.5), Vector3.new(1, 0.5, 1), 0.5, WOOD, dark, true, true, 0, 0.1)
	block(m, Vector3.new(3, 0.4, 0.8), Vector3.new(-3, 0.3, -2), 1.2, PLANKS, dark, true, true)
	filler(m, Vector3.new(W - 1.2, 3.4, D - 1.2), Vector3.new(0, 1.7, 0))
end

-- ForestHouseWall: одна стена с пустыми окнами, обломки у основания
do
	local m = newModel("ForestHouseWall")
	local L, H = 14, 7.2
	-- каменное основание
	block(m, Vector3.new(L, 2.4, 1.2), Vector3.new(0, 1.2, 0), 0, ROCK, stone, true, true)
	block(m, Vector3.new(3, 0.5, 1.4), Vector3.new(-4.5, 2.6, 0), 0.1, GRASS, moss, false, true)
	-- дощатая часть с тремя окнами, верх рваный
	wall(m, Vector3.new(-L / 2, 0, 0), Vector3.new(L / 2, 0, 0), H - 2.4, 0.8, { { 2, 4.2, 0.8, 3.2 }, { 5.8, 8.2, 0.8, 3.4 }, { 10.2, 12.2, 0.8, 3.0 } }, PLANKS, weathered, 2.4)
	for _, c in m:GetChildren() do
		if c.Name == "Part" and c.Material == PLANKS and c.Position.X > 3 and c.Position.Y + c.Size.Y / 2 > 6.5 then
			c.Size = Vector3.new(c.Size.X, math.max(0.5, c.Size.Y - 2.2), c.Size.Z)
			c.Position -= Vector3.new(0, 1.1, 0)
		end
	end
	-- обломки
	block(m, Vector3.new(2.2, 1.1, 1.8), Vector3.new(-5.4, 0.55, 2.2), 0.7, ROCK, stoneDark, true, true)
	block(m, Vector3.new(1.6, 0.9, 1.4), Vector3.new(3, 0.45, -2), 1.2, ROCK, stone, true, true)
	block(m, Vector3.new(3.2, 0.4, 0.8), Vector3.new(0, 0.3, 2.4), 0.3, PLANKS, dark, true, true, 0, 0.1)
	block(m, Vector3.new(1.5, 0.7, 1.2), Vector3.new(6.4, 0.35, 1.5), 0.9, ROCK, stoneDark, true, true)
end

-- ForestHouseCollapsed: дом с провалившейся крышей, дыры в стенах
do
	local m = newModel("ForestHouseCollapsed")
	local W, D, H = 11, 9, 5.4
	local x, z = W / 2, D / 2
	wall(m, Vector3.new(-x, 0, z), Vector3.new(x, 0, z), H, 0.7, { { 1.2, 3, 0, 4.4 }, { 6, 9.4, 1.5, H + 1 } }, PLANKS, weathered)
	wall(m, Vector3.new(x, 0, -z), Vector3.new(-x, 0, -z), H - 1.4, 0.7, { { 3, 6, 0.6, 5 } }, PLANKS, oldWood)
	wall(m, Vector3.new(x, 0, z), Vector3.new(x, 0, -z), H - 2.2, 0.7, {}, PLANKS, weathered)
	wall(m, Vector3.new(-x, 0, -z), Vector3.new(-x, 0, z), H, 0.7, { { 3, 7, 2, H + 1 } }, PLANKS, oldWood)
	-- крыша: один скат упал внутрь, второй висит
	block(m, Vector3.new(W + 0.6, 0.5, 5.8), Vector3.new(0, 3.2, -1.2), 0, PLANKS, dark, true, true, 0.62, 0.05)
	block(m, Vector3.new(W - 3, 0.5, 4.2), Vector3.new(2, H + 0.7, 2.6), 0, PLANKS, bark, true, true, -0.6, 0.08)
	block(m, Vector3.new(0.7, 4.8, 0.7), Vector3.new(-x + 0.4, 2.4, z - 0.4), 0, WOOD, bark, true, true, 0, 0.12)
	filler(m, Vector3.new(W - 1.4, 3.6, D - 1.4), Vector3.new(0, 1.8, 0))
	block(m, Vector3.new(2.4, 1, 2), Vector3.new(-4.4, 0.5, z + 2), 0.8, ROCK, stoneDark, true, true)
	block(m, Vector3.new(3, 0.3, 2.2), Vector3.new(4, 0.1, z + 1.6), 0.2, GRASS, moss, false, false)
end

-- ForestWell: колодец с навесом
do
	local m = newModel("ForestWell")
	part(m, Enum.PartType.Cylinder, Vector3.new(2, 4.6, 4.6), CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, PI / 2), ROCK, stone, true, true)
	part(m, Enum.PartType.Cylinder, Vector3.new(0.2, 3.2, 3.2), CFrame.new(0, 1.95, 0) * CFrame.Angles(0, 0, PI / 2), Enum.Material.Slate, rgb(24, 30, 28), false, false)
	for _, sx in { -1, 1 } do
		block(m, Vector3.new(0.5, 5.4, 0.5), Vector3.new(sx * 2.2, 2.7, 0), 0, WOOD, bark, true, true, 0, sx * 0.02)
	end
	block(m, Vector3.new(0.4, 0.4, 5), Vector3.new(0, 5.2, 0), PI / 2, WOOD, oldWood)
	gable(m, 5.4, 4, 5.4, 1.5, 0.5, PLANKS, bark, nil)
	-- ворот с верёвкой и ведро
	part(m, Enum.PartType.Cylinder, Vector3.new(4.2, 0.5, 0.5), CFrame.new(0, 3.9, 0), WOOD, dark, false, false)
	block(m, Vector3.new(0.12, 1.6, 0.12), Vector3.new(0, 3.1, 0), 0, WOOD, straw, false, false)
	part(m, Enum.PartType.Cylinder, Vector3.new(0.7, 0.9, 0.9), CFrame.new(0, 2.2, 0) * CFrame.Angles(0, 0, PI / 2), WOOD, iron, false, false)
	block(m, Vector3.new(1.2, 0.5, 1), Vector3.new(2.8, 0.25, 2.2), 0.6, ROCK, stoneDark, false, false)
end

-- ForestFence1 / 2: куски сломанного забора
do
	local function fence(name, posts, broken)
		local m = newModel(name)
		local gap = 2.4
		local n = posts
		local x0 = -(n - 1) * gap / 2
		for i = 0, n - 1 do
			local h = 3.4 - (if i == broken then 1.8 else 0)
			block(m, Vector3.new(0.6, h, 0.6), Vector3.new(x0 + i * gap, h / 2, 0), 0, WOOD, if i % 2 == 0 then bark else oldWood, true, true, 0, (i - 1) * 0.035)
		end
		for _, ry in { 1.1, 2.4 } do
			for i = 0, n - 2 do
				if i ~= broken and i ~= broken - 1 or ry == 1.1 then
					block(m, Vector3.new(gap + 0.2, 0.35, 0.3), Vector3.new(x0 + (i + 0.5) * gap, ry, 0.15), 0, PLANKS, weathered, true, true, 0, (if i == broken then 0.4 else 0.02))
				end
			end
		end
		block(m, Vector3.new(2.8, 0.35, 0.3), Vector3.new(x0 + (broken + 1.3) * gap, 0.25, 1.4), 0.5, PLANKS, dark, true, false, 0, 0.1)
	end
	fence("ForestFence1", 5, 2)
	fence("ForestFence2", 4, 0)
end

-- ForestRocks1..3: плоские валуны и камни
do
	local function rocks(name, list)
		local m = newModel(name)
		for _, r in list do
			block(m, Vector3.new(r[1], r[2], r[3]), Vector3.new(r[4], r[2] / 2 - 0.1, r[5]), r[6], ROCK, if r[7] then stoneDark else stone, true, true, r[8] or 0, r[9] or 0)
		end
		block(m, Vector3.new(list[1][1] * 0.7, 0.35, list[1][3] * 0.7), Vector3.new(list[1][4], list[1][2] - 0.05, list[1][5]), list[1][6], GRASS, moss, false, true)
	end
	rocks("ForestRocks1", { { 6.4, 1.8, 4.6, 0, 0, 0.3, false, 0.03, 0.05 }, { 3.2, 1.2, 2.6, 3.8, 2.4, -0.5, true }, { 1.6, 0.8, 1.4, -3.4, 2.6, 0.9, false } })
	rocks("ForestRocks2", { { 4.6, 2.6, 3.6, 0, 0, -0.4, true, 0.05, -0.04 }, { 3.4, 1.4, 3, -3, -2.2, 0.6, false }, { 2.2, 1, 1.8, 2.6, -2.6, 1.1, true }, { 1.2, 0.7, 1, 3.4, 2, 0.2, false } })
	rocks("ForestRocks3", { { 7.4, 1.3, 5.2, 0, 0, 0.8, false, 0, 0.04 }, { 2.4, 1.6, 2.2, -2.4, 3.6, 0.3, true }, { 1.8, 0.9, 1.6, 4, -3, -0.6, false } })
end

return "les2 models ok"
