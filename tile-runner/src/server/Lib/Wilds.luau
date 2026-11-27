-- Лес и Пещера: плитки, декор вокруг них, задник за стартом и стена для бега.
-- Вызывается из Locations (там общие помощники: K.box, K.deco, K.ridge, K.cells, K.segment).
-- Координаты как в Locations: x вбок, y вверх от верха плиток, p вперёд по дорожке.
--
-- Лес: день, светло. Бежишь по пням и поваленным стволам над оврагом с рекой.
--   Срез у пня и ствола светлый (читается издалека), кора тёмная. По берегам ряды деревьев,
--   за ними зелёные холмы, сквозь деревья падают солнечные лучи.
-- Пещера: НЕ тёмная. Плоские верхушки сталагмитов светлые, внизу светится бирюзовая река,
--   на стенах крупные светящиеся кристаллы, сквозь дыры в своде падают лучи.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Wilds = {}

local ROAD = Config.Track.RoadHalfWidth
local T = Config.Track.Thickness

Wilds.RIVER_Y = -24 -- вода под плитками (смерть раньше: FallDeathDepth)
local RIVER_Y = Wilds.RIVER_Y

local rad = math.rad

---------------------------------------------------------------- Лес

local BANK_Y = 4 -- верх берегов оврага
local CUT = Color3.fromRGB(232, 204, 156) -- светлый срез дерева (по нему бежишь)
local CUT2 = Color3.fromRGB(240, 216, 170)
local RING = Color3.fromRGB(196, 160, 112)
local BARK = Color3.fromRGB(104, 72, 46)
local BARK2 = Color3.fromRGB(86, 58, 38)
local MOSS = Color3.fromRGB(112, 176, 68)
local GRASS = Color3.fromRGB(104, 172, 72)
local EARTH = Color3.fromRGB(132, 100, 66)
local ROCK = Color3.fromRGB(134, 136, 124)
local WATER = Color3.fromRGB(70, 160, 210)
local LEAF = {
	Color3.fromRGB(64, 150, 64),
	Color3.fromRGB(86, 170, 70),
	Color3.fromRGB(50, 128, 60),
	Color3.fromRGB(110, 180, 72),
}

-- кора вокруг светлого среза (тонкие пластины по бокам плитки, срез сверху остаётся чистым)
local function barkRim(ctx, K)
	local part = ctx.part
	local w, l = ctx.tile.width, ctx.tile.len
	for _, b in {
		{ Vector3.new(0.3, T - 0.3, l + 0.6), w / 2 + 0.15, 0 },
		{ Vector3.new(0.3, T - 0.3, l + 0.6), -w / 2 - 0.15, 0 },
		{ Vector3.new(w + 0.6, T - 0.3, 0.3), 0, l / 2 + 0.15 },
		{ Vector3.new(w + 0.6, T - 0.3, 0.3), 0, -l / 2 - 0.15 },
	} do
		K.deco(ctx, {
			Name = "Bark",
			Size = b[1],
			CFrame = part.CFrame * CFrame.new(b[2], -0.15, b[3]),
			Color = BARK,
			Material = Enum.Material.Wood,
		})
	end
end

-- квадратное годовое кольцо на срезе (4 тонкие полоски)
local function ring(ctx, K, cf: CFrame, rw: number, rl: number)
	for _, b in {
		{ Vector3.new(rw, 0.04, 0.22), 0, rl / 2 },
		{ Vector3.new(rw, 0.04, 0.22), 0, -rl / 2 },
		{ Vector3.new(0.22, 0.04, rl), rw / 2, 0 },
		{ Vector3.new(0.22, 0.04, rl), -rw / 2, 0 },
	} do
		K.deco(ctx, {
			Name = "Ring",
			Size = b[1],
			CFrame = cf * CFrame.new(b[2], 0, b[3]),
			Color = RING,
			Material = Enum.Material.Wood,
		})
	end
end

-- пень: квадратный ствол от плитки вниз до реки, сверху срез с кольцами
local function stump(ctx, K)
	local tile, rng, part = ctx.tile, ctx.rng, ctx.part
	local w, l = tile.width, tile.len
	local top = part.CFrame * CFrame.new(0, T / 2 + 0.02, 0)
	for _, k in { 0.62, 0.3 } do
		ring(ctx, K, top, w * k, l * k)
	end
	local depth = -RIVER_Y + 4
	local trunk = K.deco(ctx, {
		Name = "Trunk",
		Size = Vector3.new(w * 0.97, depth, l * 0.97),
		CFrame = part.CFrame * CFrame.new(0, -T / 2 - depth / 2, 0),
		Color = BARK,
		Material = Enum.Material.Wood,
		CanCollide = true,
	})
	-- тёмные борозды коры и мох у верха
	for _ = 1, 4 do
		local alongX = rng:NextNumber() < 0.5
		local sgn = if rng:NextNumber() < 0.5 then -1 else 1
		local ox = if alongX then rng:NextNumber(-0.4, 0.4) * w else sgn * (w * 0.485 + 0.08)
		local oz = if alongX then sgn * (l * 0.485 + 0.08) else rng:NextNumber(-0.4, 0.4) * l
		local h = rng:NextNumber(8, 18)
		K.deco(ctx, {
			Name = "Groove",
			Size = if alongX then Vector3.new(0.7, h, 0.2) else Vector3.new(0.2, h, 0.7),
			CFrame = trunk.CFrame * CFrame.new(ox, depth / 2 - h / 2 - rng:NextNumber(1, 6), oz),
			Color = BARK2,
			Material = Enum.Material.Wood,
		})
	end
	if rng:NextNumber() < 0.7 then
		local sgn = if rng:NextNumber() < 0.5 then -1 else 1
		K.deco(ctx, {
			Name = "Moss",
			Size = Vector3.new(0.3, rng:NextNumber(2, 4), l * rng:NextNumber(0.3, 0.6)),
			CFrame = trunk.CFrame * CFrame.new(sgn * (w * 0.485 + 0.12), depth / 2 - 2.5, rng:NextNumber(-0.2, 0.2) * l),
			Color = MOSS,
			Material = Enum.Material.Grass,
		})
	end
	-- корни у воды
	for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		K.deco(ctx, {
			Class = "WedgePart",
			Name = "Root",
			Size = Vector3.new(2.5, 6, 5),
			CFrame = part.CFrame
				* CFrame.new(c[1] * w * 0.48, RIVER_Y + 2.5 + T / 2, c[2] * l * 0.48)
				* CFrame.Angles(0, if c[2] > 0 then 0 else math.pi, 0),
			Color = BARK2,
			Material = Enum.Material.Wood,
		})
	end
end

-- поваленный ствол на замшелой скале: сверху стёсан (по нему бежишь), торцы светлые
local function log(ctx, K)
	local tile, rng, part = ctx.tile, ctx.rng, ctx.part
	local w, l = tile.width, tile.len
	local D = math.min(w * 0.6, 7)
	local body = K.deco(ctx, {
		Name = "Log",
		Size = Vector3.new(w * 0.98, D, l),
		CFrame = part.CFrame * CFrame.new(0, -T / 2 - D / 2, 0),
		Color = BARK,
		Material = Enum.Material.Wood,
		CanCollide = true,
	})
	K.deco(ctx, {
		Name = "LogBelly",
		Size = Vector3.new(w * 0.7, 1.6, l - 0.4),
		CFrame = body.CFrame * CFrame.new(0, -D / 2 - 0.8, 0),
		Color = BARK2,
		Material = Enum.Material.Wood,
	})
	-- торцы с кольцами
	for _, sz in { -1, 1 } do
		local cap = K.deco(ctx, {
			Name = "LogEnd",
			Size = Vector3.new(w * 0.98, T + D - 0.3, 0.3),
			CFrame = part.CFrame * CFrame.new(0, -D / 2 - 0.15, sz * (l / 2 + 0.3)),
			Color = CUT,
			Material = Enum.Material.Wood,
		})
		K.deco(ctx, {
			Name = "LogRing",
			Size = Vector3.new(w * 0.5, (T + D) * 0.5, 0.34),
			CFrame = cap.CFrame,
			Color = RING,
			Material = Enum.Material.Wood,
		})
	end
	-- сучки вбок
	for _ = 1, rng:NextInteger(1, 3) do
		local sgn = if rng:NextNumber() < 0.5 then -1 else 1
		K.deco(ctx, {
			Name = "Branch",
			Size = Vector3.new(4, 0.9, 0.9),
			CFrame = body.CFrame
				* CFrame.new(sgn * (w * 0.49 + 1.6), rng:NextNumber(-1, 1), rng:NextNumber(-0.4, 0.4) * l)
				* CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), sgn * rad(rng:NextNumber(-25, 10))),
			Color = BARK,
			Material = Enum.Material.Wood,
		})
	end
	-- скала под стволом от воды
	local topY = -T - D -- низ ствола от верха плитки
	local rh = topY - (RIVER_Y - 4)
	local rl = math.min(l * 0.45, 10)
	local rock = K.deco(ctx, {
		Name = "Rock",
		Size = Vector3.new(w * 0.55, rh, rl),
		CFrame = part.CFrame * CFrame.new(0, topY - rh / 2 + T / 2, 0)
			* CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0),
		Color = ROCK,
		Material = Enum.Material.Slate,
	})
	K.deco(ctx, {
		Name = "RockMoss",
		Size = Vector3.new(w * 0.58, 1.2, rl + 0.4),
		CFrame = rock.CFrame * CFrame.new(0, rh / 2 - 0.5, 0),
		Color = MOSS,
		Material = Enum.Material.Grass,
	})
end

local function forestTile(ctx, K)
	local tile, rng, part = ctx.tile, ctx.rng, ctx.part
	part.Color = CUT:Lerp(CUT2, rng:NextNumber())
	part.Material = Enum.Material.Wood
	barkRim(ctx, K)
	if not tile.portal and tile.i ~= 0 and tile.len < 21 then
		stump(ctx, K)
	else
		log(ctx, K)
	end
end

-- дерево: ель (ярусы-ромбы) или лиственное (шары). Низ ствола в (x, y, p)
function Wilds.tree(ctx, K, x: number, y: number, p: number, k: number, kind: number?)
	local rng = ctx.rng
	local pine = (kind or rng:NextInteger(1, 2)) == 1
	local h = (if pine then 9 else 7) * k
	K.box(ctx, Vector3.new(h, 1.3 * k, 1.3 * k), x, y + h / 2, p, {
		Name = "TreeTrunk",
		Shape = Enum.PartType.Cylinder,
		Rot = CFrame.Angles(0, 0, rad(90)),
		Color = BARK,
		Material = Enum.Material.Wood,
	})
	local leaf = LEAF[rng:NextInteger(1, #LEAF)]
	if pine then
		for i, s in { 7, 5.2, 3.4 } do
			K.box(ctx, Vector3.new(s * k, 3.2 * k, s * k), x, y + h * 0.42 + (i - 1) * 2.6 * k, p, {
				Name = "Needles",
				Color = leaf:Lerp(Color3.new(0, 0.1, 0), (i - 1) * 0.08),
				Material = Enum.Material.Grass,
				Rot = CFrame.Angles(0, rad(45 + i * 9), 0),
			})
		end
	else
		for i, o in { Vector3.new(0, 0, 0), Vector3.new(1.6, -0.8, 0.6), Vector3.new(-1.4, -0.6, -0.8) } do
			local d = (if i == 1 then 6.4 else 4.6) * k
			K.box(ctx, Vector3.new(d, d, d), x + o.X * k, y + h + 1.2 * k + o.Y * k, p + o.Z * k, {
				Name = "Leaves",
				Shape = Enum.PartType.Ball,
				Color = leaf:Lerp(Color3.fromRGB(150, 200, 80), (i - 1) * 0.1),
				Material = Enum.Material.Grass,
			})
		end
	end
end

-- позади старта: замшелая скала поперёк оврага, с неё падает водопад, наверху лес
local function forestBack(ctx, K, p0: number)
	local rng = ctx.rng
	local wallP = p0 - 25
	K.box(ctx, Vector3.new(ROAD * 2 + 520, 120, 40), 0, RIVER_Y - 10 + 60, wallP, {
		Color = ROCK:Lerp(Color3.fromRGB(96, 110, 84), 0.4),
		Material = Enum.Material.Slate,
	})
	K.box(ctx, Vector3.new(ROAD * 2 + 520, 3, 44), 0, RIVER_Y + 110, wallP, {
		Color = GRASS,
		Material = Enum.Material.Grass,
	})
	-- водопад
	K.box(ctx, Vector3.new(26, 132, 1), rng:NextNumber(-12, 12), RIVER_Y + 46, wallP + 20.6, {
		Name = "Waterfall",
		Color = Color3.fromRGB(215, 240, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.25,
	})
	for _ = 1, 8 do
		K.box(ctx, Vector3.new(6, 6, 6) * rng:NextNumber(0.8, 1.6), rng:NextNumber(-16, 16), RIVER_Y + 1, wallP + rng:NextNumber(20, 26), {
			Shape = Enum.PartType.Ball,
			Color = Color3.fromRGB(245, 250, 255),
			Transparency = 0.15,
		})
	end
	for _ = 1, 10 do
		Wilds.tree(ctx, K, rng:NextNumber(-ROAD - 160, ROAD + 160), RIVER_Y + 111.5, wallP + rng:NextNumber(-12, 12), rng:NextNumber(1.6, 2.6))
	end
end

function Wilds.forestScene(ctx, K)
	local tile, rng = ctx.tile, ctx.rng
	local p0, len, pc = K.segment(ctx)
	if tile.i < 0 then
		forestBack(ctx, K, p0)
	end
	-- река и пена
	K.box(ctx, Vector3.new(ROAD * 2 + 100, 1, len + 0.2), 0, RIVER_Y, pc, {
		Name = "River",
		Color = WATER,
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.12,
	})
	for _ = 1, rng:NextInteger(1, 3) do
		K.box(ctx, Vector3.new(rng:NextNumber(0.4, 0.8), 0.1, rng:NextNumber(4, 9)), rng:NextNumber(-ROAD - 20, ROAD + 20), RIVER_Y + 0.55, p0 + rng:NextNumber(0, len), {
			Name = "Foam",
			Color = Color3.fromRGB(240, 250, 255),
			Transparency = 0.25,
		})
	end
	for _, s in { -1, 1 } do
		-- склон оврага от реки до берега, сам берег и холмы вдали
		K.ridge(ctx, s * (ROAD + 21), RIVER_Y - 1, pc, Vector3.new(len + 0.4, BANK_Y - RIVER_Y + 1, 26), s, {
			Name = "Slope",
			Color = EARTH,
			Material = Enum.Material.Ground,
		})
		K.box(ctx, Vector3.new(240, 2, len + 0.4), s * (ROAD + 34 + 120), BANK_Y - 1, pc, {
			Name = "Bank",
			Color = GRASS,
			Material = Enum.Material.Grass,
		})
		for _, hp in K.cells(p0, len, 90, if s > 0 then 0 else 45) do
			local hh = rng:NextNumber(50, 110)
			K.ridge(ctx, s * (ROAD + 250), BANK_Y - 2, hp, Vector3.new(120, hh, 90), s, {
				Name = "Hill",
				Color = Color3.fromRGB(88, 150, 76):Lerp(Color3.fromRGB(120, 170, 110), rng:NextNumber()),
				Material = Enum.Material.Grass,
			})
		end
		-- деревья: три ряда, дальше крупнее; плотно, чтобы пустоты не было видно
		for _, row in {
			{ step = 10, off = 3, x0 = ROAD + 38, dx = 14, k0 = 0.9, k1 = 1.4 },
			{ step = 15, off = 8, x0 = ROAD + 60, dx = 22, k0 = 1.3, k1 = 1.9 },
			{ step = 22, off = 1, x0 = ROAD + 96, dx = 50, k0 = 1.8, k1 = 2.7 },
		} do
			for _, tp in K.cells(p0, len, row.step, row.off + (if s > 0 then 0 else row.step / 2)) do
				Wilds.tree(ctx, K, s * (row.x0 + rng:NextNumber(0, row.dx)), BANK_Y, tp + rng:NextNumber(-2, 2), rng:NextNumber(row.k0, row.k1))
			end
		end
		-- кусты у края оврага и деревце на склоне
		if rng:NextNumber() < 0.6 then
			local d = rng:NextNumber(3, 5)
			K.box(ctx, Vector3.new(d, d * 0.8, d), s * (ROAD + 35 + rng:NextNumber(0, 4)), BANK_Y + d * 0.3, p0 + rng:NextNumber(0, len), {
				Name = "Bush",
				Shape = Enum.PartType.Ball,
				Color = LEAF[rng:NextInteger(1, #LEAF)],
				Material = Enum.Material.Grass,
			})
		end
		if rng:NextNumber() < 0.25 then
			local x = ROAD + rng:NextNumber(14, 22)
			local y = RIVER_Y + (x - (ROAD + 8)) / 26 * (BANK_Y - RIVER_Y)
			Wilds.tree(ctx, K, s * x, y - 1, p0 + rng:NextNumber(0, len), rng:NextNumber(0.8, 1.1))
		end
		if rng:NextNumber() < 0.3 then
			local d = rng:NextNumber(3, 6)
			K.box(ctx, Vector3.new(d, d * 0.7, d * 1.2), s * (ROAD + rng:NextNumber(10, 20)), RIVER_Y + d * 0.3, p0 + rng:NextNumber(0, len), {
				Name = "Boulder",
				Color = ROCK,
				Material = Enum.Material.Slate,
				Rot = CFrame.Angles(0, rng:NextNumber(0, 3), rad(rng:NextNumber(-10, 10))),
			})
		end
	end
	-- солнечные лучи сквозь деревья (у краёв дороги, не над плитками)
	if tile.i >= 0 and tile.i % 2 == 0 then
		local s = if rng:NextNumber() < 0.5 then -1 else 1
		-- верх луча прячется в кронах (до ~30), иначе в небе видны белые столбы
		K.box(ctx, Vector3.new(5, 48, 10), s * (ROAD + rng:NextNumber(10, 30)), 4, pc, {
			Name = "SunShaft",
			Color = Color3.fromRGB(255, 240, 180),
			Material = Enum.Material.Neon,
			Transparency = 0.9,
			Rot = CFrame.Angles(rad(18), 0, s * rad(14)),
		})
	end
end

function Wilds.forest(ctx, K)
	forestTile(ctx, K)
	Wilds.forestScene(ctx, K)
end

---------------------------------------------------------------- Пещера

local CEIL_Y = 64 -- свод
local WALL_X = ROAD + 58 -- стены пещеры
-- верх плиток тёплый песочный с бирюзовой кромкой: не сливается с сиреневыми стенами и
-- сталагмитами (возврат ПМ 26.11: белые плитки терялись среди белого декора)
local LIME = Color3.fromRGB(248, 210, 128)
local LIME2 = Color3.fromRGB(240, 196, 112)
local CAVE_RIM = Color3.fromRGB(80, 230, 255)
local STONE = Color3.fromRGB(128, 110, 140) -- тело плитки и декор темнее верха
local STONE2 = Color3.fromRGB(92, 80, 108)
local CAVE_ROCK = Color3.fromRGB(100, 90, 116)
local CRYSTAL = {
	Color3.fromRGB(180, 120, 255),
	Color3.fromRGB(100, 230, 255),
	Color3.fromRGB(255, 130, 220),
}
Wilds.CRYSTAL = CRYSTAL

-- кристаллы из точки (x, y, p): 3-4 вытянутых светящихся бруска веером
local function crystals(ctx, K, x: number, y: number, p: number, k: number, tilt: number, light: boolean?)
	local rng = ctx.rng
	local color = CRYSTAL[rng:NextInteger(1, #CRYSTAL)]
	local first: BasePart? = nil
	for i = 1, rng:NextInteger(3, 4) do
		local h = rng:NextNumber(5, 12) * k
		local d = rng:NextNumber(1.2, 2.4) * k
		local rot = CFrame.Angles(rad(rng:NextNumber(-30, 30)), rng:NextNumber(0, 3), tilt + rad(rng:NextNumber(-30, 30)))
		local base = CFrame.new(ctx.origin + Vector3.new(x, y, -p)) * rot
		local c = K.deco(ctx, {
			Name = "Crystal",
			Size = Vector3.new(d, h, d),
			CFrame = base * CFrame.new(0, h / 2, 0),
			Color = color:Lerp(Color3.new(1, 1, 1), if i == 1 then 0.15 else 0),
			Material = Enum.Material.Neon,
		})
		first = first or c
	end
	if light and first then
		local l = Instance.new("PointLight")
		l.Color = color
		l.Range = 40
		l.Brightness = 1.6
		l.Parent = first
	end
end

local function caveTile(ctx, K)
	local tile, rng, part = ctx.tile, ctx.rng, ctx.part
	local w, l = tile.width, tile.len
	part.Color = LIME:Lerp(LIME2, rng:NextNumber())
	part.Material = Enum.Material.Limestone
	-- яркая кромка по краю верха
	for _, e in { { 0, l / 2 - 0.2, w, 0.4 }, { 0, -l / 2 + 0.2, w, 0.4 }, { w / 2 - 0.2, 0, 0.4, l }, { -w / 2 + 0.2, 0, 0.4, l } } do
		K.deco(ctx, {
			Name = "TopRim",
			Size = Vector3.new(e[3], 0.26, e[4]),
			CFrame = part.CFrame * CFrame.new(e[1], T / 2 + 0.03, e[2]),
			Color = CAVE_RIM,
			Material = Enum.Material.Neon,
		})
	end
	-- тело сталагмита: книзу шире и темнее, уходит в реку
	local y = -T / 2
	for k, b in {
		{ 0.97, 9, STONE, true },
		{ 1.06, 11, STONE:Lerp(STONE2, 0.5), false },
		{ 1.2, -RIVER_Y + 8 - 20, STONE2, false },
	} do
		local h = b[2]
		K.deco(ctx, {
			Name = "Stalagmite" .. k,
			Size = Vector3.new(w * b[1], h, l * b[1]),
			CFrame = part.CFrame * CFrame.new(0, y - h / 2, 0),
			Color = b[3],
			Material = Enum.Material.Limestone,
			CanCollide = b[4],
		})
		y -= h
	end
	-- потёки по бокам
	for _ = 1, rng:NextInteger(2, 4) do
		local alongX = rng:NextNumber() < 0.5
		local sgn = if rng:NextNumber() < 0.5 then -1 else 1
		local ox = if alongX then rng:NextNumber(-0.4, 0.4) * w else sgn * (w * 0.485 + 0.1)
		local oz = if alongX then sgn * (l * 0.485 + 0.1) else rng:NextNumber(-0.4, 0.4) * l
		local h = rng:NextNumber(4, 9)
		K.deco(ctx, {
			Name = "Drip",
			Size = if alongX then Vector3.new(1.4, h, 0.4) else Vector3.new(0.4, h, 1.4),
			CFrame = part.CFrame * CFrame.new(ox, -T / 2 - h / 2 - 0.3, oz),
			Color = LIME2,
			Material = Enum.Material.Limestone,
		})
	end
	-- иногда кристаллы растут из бока (ниже верха, не мешают)
	if rng:NextNumber() < 0.45 then
		local sgn = if rng:NextNumber() < 0.5 then -1 else 1
		local x = tile.x + sgn * (w * 0.5 + 0.2)
		crystals(ctx, K, x, -T - 3, tile.p0 + rng:NextNumber(0.2, 0.8) * l, 0.6, -sgn * rad(35))
	end
end

-- сталактит с потолка: три бруска, книзу тоньше
local function stalactite(ctx, K, x: number, p: number, len: number)
	local y = CEIL_Y
	for _, b in { { 4.6, 0.42 }, { 3, 0.33 }, { 1.5, 0.25 } } do
		local h = len * b[2]
		K.box(ctx, Vector3.new(b[1], h, b[1]), x, y - h / 2, p, {
			Name = "Stalactite",
			Color = STONE:Lerp(STONE2, 0.3),
			Material = Enum.Material.Limestone,
			Rot = CFrame.Angles(0, rad(45), 0),
		})
		y -= h
	end
end

local function caveBack(ctx, K, p0: number)
	local wallP = p0 - 25
	K.box(ctx, Vector3.new(WALL_X * 2 + 60, CEIL_Y - RIVER_Y + 30, 30), 0, (CEIL_Y + RIVER_Y) / 2, wallP, {
		Color = CAVE_ROCK,
		Material = Enum.Material.Slate,
	})
	-- арка из кристаллов там, откуда ты пришёл
	for k = 0, 8 do
		local a = math.pi * k / 8
		crystals(ctx, K, math.cos(a) * 30, RIVER_Y + 10 + math.sin(a) * 34, wallP + 16, 1.4, rad(90) - a, k % 4 == 0)
	end
end

function Wilds.caveScene(ctx, K)
	local tile, rng = ctx.tile, ctx.rng
	local p0, len, pc = K.segment(ctx)
	if tile.i < 0 then
		caveBack(ctx, K, p0)
	end
	-- подземная река светится бирюзой
	K.box(ctx, Vector3.new(WALL_X * 2, 1, len + 0.2), 0, RIVER_Y, pc, {
		Name = "River",
		Color = Color3.fromRGB(64, 150, 172),
		Material = Enum.Material.Glass,
		Transparency = 0.2,
	})
	K.box(ctx, Vector3.new(WALL_X * 2, 1, len + 0.2), 0, RIVER_Y - 0.9, pc, {
		Name = "RiverGlow",
		Color = Color3.fromRGB(16, 120, 136),
		Material = Enum.Material.Neon,
	})
	for _, s in { -1, 1 } do
		-- стена пещеры и глыбы перед ней
		K.box(ctx, Vector3.new(24, CEIL_Y - RIVER_Y + 12, len + 0.4), s * (WALL_X + 12), (CEIL_Y + RIVER_Y) / 2, pc, {
			Name = "CaveWall",
			Color = CAVE_ROCK,
			Material = Enum.Material.Slate,
		})
		for _ = 1, rng:NextInteger(1, 3) do
			local d = rng:NextNumber(8, 18)
			K.box(ctx, Vector3.new(d, d * rng:NextNumber(0.8, 1.6), d), s * (WALL_X - rng:NextNumber(0, 6)), rng:NextNumber(RIVER_Y, CEIL_Y - 12), p0 + rng:NextNumber(0, len), {
				Name = "Boulder",
				Color = CAVE_ROCK:Lerp(Color3.fromRGB(160, 150, 165), rng:NextNumber()),
				Material = Enum.Material.Slate,
				Rot = CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 3), rng:NextNumber(0, 1)),
			})
		end
		-- уступ у воды вдоль стены, на нём крупные светящиеся кристаллы
		K.box(ctx, Vector3.new(16, 6, len + 0.4), s * (WALL_X - 7), RIVER_Y + 2, pc, {
			Name = "Ledge",
			Color = Color3.fromRGB(150, 140, 152),
			Material = Enum.Material.Slate,
		})
		if rng:NextNumber() < 0.8 then
			crystals(ctx, K, s * (WALL_X - 7 + rng:NextNumber(-4, 4)), RIVER_Y + 5, p0 + rng:NextNumber(0, len), rng:NextNumber(1.3, 2.1), s * rad(18), tile.i % 3 == 0)
		end
		-- кристаллы и сталагмиты из воды вне дороги
		if rng:NextNumber() < 0.35 then
			crystals(ctx, K, s * rng:NextNumber(ROAD + 12, WALL_X - 10), RIVER_Y, p0 + rng:NextNumber(0, len), rng:NextNumber(1, 1.6), 0)
		end
		if rng:NextNumber() < 0.4 then
			local h = rng:NextNumber(12, 34)
			local x = s * rng:NextNumber(ROAD + 14, WALL_X - 8)
			local pp = p0 + rng:NextNumber(0, len)
			for i, k in { 1, 0.65, 0.35 } do
				K.box(ctx, Vector3.new(6 * k, h / 3, 6 * k), x, RIVER_Y + (i - 0.5) * h / 3, pp, {
					Name = "Stalagmite",
					Color = STONE:Lerp(STONE2, 0.5 - i * 0.1),
					Material = Enum.Material.Limestone,
					Rot = CFrame.Angles(0, rad(45), 0),
				})
			end
		end
	end
	-- свод: на каждой 4-й плитке дыра и луч света сквозь неё
	local full = WALL_X * 2 + 48
	if tile.i >= 0 and tile.i % 4 == 2 then
		local hx = rng:NextNumber(-ROAD + 8, ROAD - 8)
		local hw = 26
		local lw = hx - hw / 2 + full / 2
		local rw = full / 2 - (hx + hw / 2)
		K.box(ctx, Vector3.new(lw, 8, len + 0.4), -full / 2 + lw / 2, CEIL_Y + 4, pc, { Name = "Ceiling", Color = CAVE_ROCK:Lerp(Color3.new(0, 0, 0), 0.15), Material = Enum.Material.Slate })
		K.box(ctx, Vector3.new(rw, 8, len + 0.4), full / 2 - rw / 2, CEIL_Y + 4, pc, { Name = "Ceiling", Color = CAVE_ROCK:Lerp(Color3.new(0, 0, 0), 0.15), Material = Enum.Material.Slate })
		-- края дыры с травой, луч вниз до реки
		for _, sx in { -1, 1 } do
			K.box(ctx, Vector3.new(2, 1, len * 0.8), hx + sx * (hw / 2 - 1), CEIL_Y + 8.4, pc, { Name = "HoleGrass", Color = GRASS, Material = Enum.Material.Grass })
		end
		K.box(ctx, Vector3.new(hw * 0.7, CEIL_Y - RIVER_Y, math.min(len * 0.6, 22)), hx, (CEIL_Y + RIVER_Y) / 2, pc, {
			Name = "LightShaft",
			Color = Color3.fromRGB(255, 246, 214),
			Material = Enum.Material.Neon,
			Transparency = 0.9,
			Rot = CFrame.Angles(rad(10), 0, rad(rng:NextNumber(-6, 6))),
		})
	else
		K.box(ctx, Vector3.new(full, 8, len + 0.4), 0, CEIL_Y + 4, pc, {
			Name = "Ceiling",
			Color = CAVE_ROCK:Lerp(Color3.new(0, 0, 0), 0.15),
			Material = Enum.Material.Slate,
		})
	end
	-- сталактиты под сводом только над водой: над дорогой висят лишь опасные (их легко заметить)
	for _ = 1, rng:NextInteger(1, 3) do
		local sx = if rng:NextNumber() < 0.5 then -1 else 1
		stalactite(ctx, K, sx * rng:NextNumber(ROAD + 12, WALL_X - 8), p0 + rng:NextNumber(0, len), rng:NextNumber(10, CEIL_Y - 30))
	end
end

function Wilds.cave(ctx, K)
	caveTile(ctx, K)
	Wilds.caveScene(ctx, K)
end

---------------------------------------------------------------- стена для бега

-- Лес: скала со мхом. Пещера: кристаллическая стена. main = сама стена (её лицо на fx)
function Wilds.runWall(ctx, K, main: BasePart, side: number, fx: number, wp0: number, wp1: number, top: number)
	local loc = ctx.tile.loc
	local rng = ctx.rng
	local len, pc = wp1 - wp0, (wp0 + wp1) / 2
	local inner = fx - side * 0.06
	if loc == "Forest" then
		main.Color = ROCK
		main.Material = Enum.Material.Slate
		for _ = 1, math.floor(len / 5) do
			K.box(ctx, Vector3.new(0.12, rng:NextNumber(2, 5), rng:NextNumber(3, 8)), inner, rng:NextNumber(-6, 13), wp0 + rng:NextNumber(2, len - 2), {
				Name = "Moss",
				Color = MOSS:Lerp(GRASS, rng:NextNumber()),
				Material = Enum.Material.Grass,
			})
		end
		for _ = 1, math.floor(len / 9) do
			local h = rng:NextNumber(5, 12)
			K.box(ctx, Vector3.new(0.14, h, 0.35), inner - side * 0.02, top - h / 2, wp0 + rng:NextNumber(2, len - 2), {
				Name = "Vine",
				Color = Color3.fromRGB(60, 130, 50),
				Material = Enum.Material.Grass,
			})
		end
		-- трава и кусты наверху
		K.box(ctx, Vector3.new(4, 1.2, len + 1), fx + side * 1.6, top + 0.5, pc, { Name = "WallGrass", Color = GRASS, Material = Enum.Material.Grass })
		for _, bp in K.cells(wp0, len, 9, 2) do
			local d = rng:NextNumber(3, 5)
			K.box(ctx, Vector3.new(d, d * 0.8, d), fx + side * 2, top + d * 0.35, bp, { Name = "Bush", Shape = Enum.PartType.Ball, Color = LEAF[rng:NextInteger(1, #LEAF)], Material = Enum.Material.Grass })
		end
	else
		main.Color = Color3.fromRGB(150, 138, 176)
		main.Material = Enum.Material.Slate
		-- грани кристаллов на лице стены (тонкие, по ним бежишь)
		for _ = 1, math.floor(len / 3.5) do
			local d = rng:NextNumber(2.5, 5)
			K.box(ctx, Vector3.new(0.12, d, d), inner, rng:NextNumber(-8, 13), wp0 + rng:NextNumber(2, len - 2), {
				Name = "Facet",
				Color = CRYSTAL[rng:NextInteger(1, #CRYSTAL)],
				Material = Enum.Material.Neon,
				Transparency = 0.35,
				Rot = CFrame.Angles(rad(45), 0, 0),
			})
		end
		-- кристаллы торчат сверху
		for _, cp in K.cells(wp0, len, 10, 3) do
			crystals(ctx, K, fx + side * 1.2, top, cp, 1.1, side * rad(20))
		end
	end
end

return Wilds
