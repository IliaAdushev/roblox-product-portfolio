-- Как выглядят локации. Строит одну плитку (то, на чём стоишь) и декор вокруг неё
-- на отрезке от начала плитки до начала следующей. Всё лежит внутри плитки,
-- поэтому удаляется вместе с ней, когда уходит за туман.
--
-- Правила:
--   * плитка: Part с именем "Tile<i>" и атрибутом I, по ней клиент понимает, куда приземлился
--   * декор не мешает: CanCollide/CanQuery выключены (кроме того, во что честно можно упасть)
--   * дорога всегда одна прямая полоса шириной ±Config.Track.RoadHalfWidth, всё дальше только декор
--
-- Координаты как в Runs: x вбок, y вверх от верха плиток, p вперёд по дорожке.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local TrackGen = require(Shared.TrackGen)
local Models = require(Shared.Models)

local Locations = {}

local ROAD = Config.Track.RoadHalfWidth -- плитки не дальше этого от оси, декор дальше

type Ctx = {
	origin: Vector3,
	tile: TrackGen.Tile,
	part: BasePart, -- сама плитка
	rng: Random,
	p1: number, -- где кончается отрезок (начало следующей плитки)
	folder: Instance, -- папка дорожки: там уже лежат прошлые плитки
}

local function at(ctx: Ctx, x: number, y: number, p: number): CFrame
	return CFrame.new(ctx.origin + Vector3.new(x, y, -p))
end

-- деталь декора: по умолчанию сквозь неё проходишь и луч её не видит
local function deco(ctx: Ctx, props: { [string]: any }): BasePart
	local cls = props.Class or "Part"
	local part = Instance.new(cls) :: BasePart
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		if k ~= "Class" then
			(part :: any)[k] = v
		end
	end
	part.Parent = ctx.part
	return part
end

-- модель из Blender: низ по центру в (x, y, p), перед смотрит вдоль dir
local function model(
	ctx: Ctx,
	name: string,
	x: number,
	y: number,
	p: number,
	dir: Vector3,
	opts
): Model?
	local pos = ctx.origin + Vector3.new(x, y, -p)
	return Models.place(name, Models.facing(pos, dir), ctx.part, opts)
end

local function box(ctx: Ctx, size: Vector3, x: number, y: number, p: number, props)
	props = props or {}
	props.Size = size
	props.CFrame = at(ctx, x, y, p) * (props.Rot or CFrame.identity)
	props.Rot = nil
	return deco(ctx, props)
end

-- светящиеся полоски по краям плитки (как в Ghostrunner): дыру видно издалека
local function edgeStrips(ctx: Ctx, color: Color3, sides: boolean)
	local tile, t = ctx.tile, Config.Track
	if not t.EdgeStrips or tile.i == 0 then
		return
	end
	local part = ctx.part
	for _, sign in { -1, 1 } do
		deco(ctx, {
			Name = "Edge",
			Size = Vector3.new(tile.width, 0.12, 0.5),
			CFrame = part.CFrame
				* CFrame.new(0, t.Thickness / 2 + 0.05, sign * (tile.len / 2 - 0.25)),
			Color = color,
			Material = Enum.Material.Neon,
		})
		if sides then
			deco(ctx, {
				Name = "Edge",
				Size = Vector3.new(0.35, 0.12, tile.len),
				CFrame = part.CFrame
					* CFrame.new(sign * (tile.width / 2 - 0.18), t.Thickness / 2 + 0.05, 0),
				Color = color,
				Material = Enum.Material.Neon,
				Transparency = 0.3,
			})
		end
	end
end

-- склон горы вдоль дороги: клин, высокий край дальше от дороги (side = сторона)
local function ridge(ctx: Ctx, x: number, y: number, p: number, size: Vector3, side: number, props)
	props = props or {}
	props.Class = "WedgePart"
	props.Size = size -- (вдоль дорожки, высота, вглубь)
	props.CFrame = at(ctx, x, y + size.Y / 2, p) * CFrame.Angles(0, side * math.rad(90), 0)
	return deco(ctx, props)
end

-- точки сетки с шагом step (со сдвигом offset), попавшие в отрезок [p0, p0 + len).
-- Отрезки идут встык, поэтому каждая точка достаётся ровно одной плитке: горы и дома
-- стоят ровным рядом, без дыр и без двойных
local function cells(p0: number, len: number, step: number, offset: number): { number }
	local out = {}
	local k = math.ceil((p0 - offset) / step)
	while offset + k * step < p0 + len do
		table.insert(out, offset + k * step)
		k += 1
	end
	return out
end

local function segment(ctx: Ctx): (number, number, number)
	local p0 = ctx.tile.p0
	local len = ctx.p1 - p0
	return p0, len, p0 + len / 2
end

---------------------------------------------------------------- Школа
-- Холл американской школы, провалившийся посередине: вдоль стен узкий пол со шкафчиками,
-- а под дорогой пропасть. Плитки = куски пола, обломанные снизу, с торчащей арматурой.
-- Пропасть темнеет с глубиной: бетонные края, потом чернота и слои тьмы (дна не видно).

local LOCKER_COLORS = {
	Color3.fromRGB(52, 88, 160),
	Color3.fromRGB(46, 78, 145),
}
local WALL_X = ROAD + 18 -- стены коридора: за самой дальней плиткой ещё есть место
local PIT_X = WALL_X - 8 -- край пропасти (дальше к стене целый пол)
local POSTER_COLORS = {
	Color3.fromRGB(230, 70, 60),
	Color3.fromRGB(60, 150, 230),
	Color3.fromRGB(250, 200, 50),
	Color3.fromRGB(90, 190, 110),
	Color3.fromRGB(240, 240, 235),
	Color3.fromRGB(170, 90, 200),
}

-- обломанный низ куска пола и арматура из краёв: видно, что пол провалился
local function brokenSlab(ctx: Ctx)
	local tile, rng, part = ctx.tile, ctx.rng, ctx.part
	local t = Config.Track
	if tile.i == 0 then
		return
	end
	local concrete = Color3.fromRGB(128, 124, 116)
	-- 2-3 ступеньки бетона вниз, каждая уже прошлой
	local y = -t.Thickness / 2
	local w, l = tile.width, tile.len
	for k = 1, 3 do
		w *= rng:NextNumber(0.6, 0.85)
		l *= rng:NextNumber(0.6, 0.85)
		local hgt = rng:NextNumber(1.2, 2.4)
		deco(ctx, {
			Name = "Slab",
			Size = Vector3.new(w, hgt, l),
			CFrame = part.CFrame
				* CFrame.new(
					rng:NextNumber(-1, 1) * (tile.width - w) / 2,
					y - hgt / 2,
					rng:NextNumber(-1, 1) * (tile.len - l) / 2
				)
				* CFrame.Angles(math.rad(rng:NextNumber(-4, 4)), 0, math.rad(rng:NextNumber(-4, 4))),
			Color = concrete:Lerp(Color3.new(0, 0, 0), k * 0.18),
			Material = Enum.Material.Concrete,
		})
		y -= hgt * 0.8
	end
	-- арматура торчит из переднего и заднего края
	for _, e in { -1, 1 } do
		for _ = 1, rng:NextInteger(1, 3) do
			local rl = rng:NextNumber(1.2, 2.8)
			deco(ctx, {
				Name = "Rebar",
				Size = Vector3.new(0.18, 0.18, rl),
				CFrame = part.CFrame * CFrame.new(
					rng:NextNumber(-0.45, 0.45) * tile.width,
					-rng:NextNumber(0.8, 3),
					e * (tile.len / 2 + rl / 2 - 0.3)
				) * CFrame.Angles(
					math.rad(rng:NextNumber(-25, 25)),
					math.rad(rng:NextNumber(-20, 20)),
					0
				),
				Color = Color3.fromRGB(96, 60, 40),
				Material = Enum.Material.CorrodedMetal,
			})
		end
	end
end

local function school(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	local part = ctx.part
	part.Color = if tile.i % 2 == 0
		then Color3.fromRGB(226, 218, 198)
		else Color3.fromRGB(206, 197, 178)
	part.Material = Enum.Material.SmoothPlastic
	brokenSlab(ctx)

	local p0, len, pc = segment(ctx)
	-- пропасть: стенки темнеют вниз, дно чёрное, сверху несколько слоёв тьмы
	box(ctx, Vector3.new(PIT_X * 2, 1, len), 0, -95, pc, { Color = Color3.fromRGB(0, 0, 0) })
	for k, a in { 0.55, 0.35, 0.15 } do
		box(ctx, Vector3.new(PIT_X * 2, 0.2, len), 0, -10 - k * 11, pc, {
			Name = "Dark",
			Color = Color3.fromRGB(0, 0, 0),
			Transparency = a,
		})
	end
	box(
		ctx,
		Vector3.new(WALL_X * 2 + 4, 1, len),
		0,
		26,
		pc,
		{ Color = Color3.fromRGB(232, 230, 222) }
	)
	for _, side in { -1, 1 } do
		local wx = side * WALL_X
		box(
			ctx,
			Vector3.new(2, 28, len),
			wx + side,
			12,
			pc,
			{ Color = Color3.fromRGB(214, 202, 172) }
		)
		-- пол вдоль стены, на нём стоят шкафчики
		box(ctx, Vector3.new(8, 1, len), wx - side * 4, -0.5, pc, {
			Color = Color3.fromRGB(150, 140, 120),
		})
		-- край пропасти: обломанный бетон, ниже темнее, внизу чернота
		local bands = {
			{ -1, -6, Color3.fromRGB(120, 114, 104), Enum.Material.Concrete },
			{ -6, -18, Color3.fromRGB(62, 58, 54), Enum.Material.Concrete },
			{ -18, -95, Color3.fromRGB(14, 14, 16), Enum.Material.SmoothPlastic },
		}
		for _, b in bands do
			local top, bot = b[1], b[2]
			box(ctx, Vector3.new(2, top - bot, len), side * (PIT_X + 1), (top + bot) / 2, pc, {
				Color = b[3],
				Material = b[4],
			})
		end
		-- зубцы обломанного края пола
		for _ = 1, math.floor(len / 5) do
			local cw = rng:NextNumber(1, 2.6)
			box(
				ctx,
				Vector3.new(cw, rng:NextNumber(1, 2.5), rng:NextNumber(1.5, 4)),
				side * (PIT_X - cw / 2 + 0.3),
				-rng:NextNumber(0.8, 1.6),
				p0 + rng:NextNumber(0, len),
				{
					Color = Color3.fromRGB(135, 128, 116),
					Material = Enum.Material.Concrete,
					Rot = CFrame.Angles(
						math.rad(rng:NextNumber(-20, 20)),
						0,
						math.rad(rng:NextNumber(-25, 25))
					),
				}
			)
		end
		-- торчащая труба или кабель из стенки пропасти
		if rng:NextNumber() < 0.35 then
			box(
				ctx,
				Vector3.new(rng:NextNumber(3, 7), 0.8, 0.8),
				side * (PIT_X - 1),
				-rng:NextNumber(4, 14),
				p0 + rng:NextNumber(0, len),
				{
					Color = Color3.fromRGB(90, 92, 96),
					Material = Enum.Material.Metal,
					Rot = CFrame.Angles(0, 0, math.rad(side * rng:NextNumber(-30, 10))),
				}
			)
		end
		-- полоса над шкафчиками
		box(
			ctx,
			Vector3.new(0.4, 0.8, len),
			wx - side * 1.2,
			9.6,
			pc,
			{ Color = Color3.fromRGB(120, 32, 40) }
		)
		if Models.has("LockerBank") then
			-- блоки по 4 шкафчика (12 stud), растянутые ровно по длине отрезка
			local nb = math.max(1, math.floor(len / 12 + 0.5))
			local bw = len / nb
			for k = 0, nb - 1 do
				model(
					ctx,
					"LockerBank",
					wx - side * 0.7,
					0,
					p0 + bw * (k + 0.5),
					Vector3.new(-side, 0, 0),
					{
						size = Vector3.new(bw - 0.1, 9, 1.4),
						color = LOCKER_COLORS[(k + tile.i) % 2 + 1],
					}
				)
			end
		else
			local n = math.max(1, math.floor(len / 3))
			local w = len / n
			for k = 0, n - 1 do
				box(ctx, Vector3.new(1.4, 9, w - 0.25), wx - side * 0.7, 4.5, p0 + w * (k + 0.5), {
					Color = LOCKER_COLORS[(k + tile.i) % 2 + 1],
					Material = Enum.Material.Metal,
				})
			end
		end
		-- плакаты и доска объявлений над шкафчиками
		local fx = wx - side * 0.12
		for _ = 1, rng:NextInteger(1, 2) do
			local pw, ph = rng:NextNumber(3, 6), rng:NextNumber(4, 6)
			local pp = p0 + rng:NextNumber(pw / 2, math.max(pw / 2, len - pw / 2))
			local py = rng:NextNumber(13, 18)
			box(ctx, Vector3.new(0.1, ph, pw), fx, py, pp, {
				Color = POSTER_COLORS[rng:NextInteger(1, #POSTER_COLORS)],
			})
			box(
				ctx,
				Vector3.new(0.12, ph * 0.25, pw * 0.75),
				fx - side * 0.02,
				py + ph * 0.18,
				pp,
				{
					Color = Color3.fromRGB(250, 250, 245),
				}
			)
		end
		if tile.i % 5 == 2 and len > 14 then
			-- пробковая доска в рамке
			local bp = p0 + len / 2
			box(
				ctx,
				Vector3.new(0.15, 6.6, 12.6),
				fx,
				15.5,
				bp,
				{ Color = Color3.fromRGB(110, 70, 40), Material = Enum.Material.Wood }
			)
			box(
				ctx,
				Vector3.new(0.18, 5.8, 11.8),
				fx - side * 0.02,
				15.5,
				bp,
				{ Color = Color3.fromRGB(196, 150, 100), Material = Enum.Material.Fabric }
			)
			for _ = 1, 5 do
				box(
					ctx,
					Vector3.new(0.2, rng:NextNumber(1.2, 2), rng:NextNumber(1.2, 2.2)),
					fx - side * 0.05,
					15.5 + rng:NextNumber(-2, 2),
					bp + rng:NextNumber(-4.5, 4.5),
					{
						Color = POSTER_COLORS[rng:NextInteger(1, #POSTER_COLORS)],
					}
				)
			end
		end
		-- урна или фонтанчик для воды на полу у стены
		if rng:NextNumber() < 0.3 then
			local bp = p0 + rng:NextNumber(2, math.max(2, len - 2))
			if rng:NextNumber() < 0.5 then
				box(ctx, Vector3.new(2, 3.2, 2), wx - side * 3.2, 1.6, bp, {
					Shape = Enum.PartType.Cylinder,
					Rot = CFrame.Angles(0, 0, math.rad(90)),
					Color = Color3.fromRGB(60, 110, 70),
					Material = Enum.Material.Metal,
				})
			else
				box(ctx, Vector3.new(1.6, 1.4, 2.4), wx - side * 2.3, 4.6, bp, {
					Color = Color3.fromRGB(200, 204, 210),
					Material = Enum.Material.Metal,
				})
			end
		end
	end
	-- дверь в класс через раз, на случайной стороне
	if tile.i % 2 == 1 and len > 12 then
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local dp = p0 + rng:NextNumber(4, len - 4)
		local dx = side * (WALL_X - 1.6)
		-- дверь стоит перед шкафчиками (они 1,4 stud от стены)
		if not model(ctx, "ClassDoor", side * (WALL_X - 1.8), 0, dp, Vector3.new(-side, 0, 0)) then
			box(
				ctx,
				Vector3.new(0.6, 12, 6.5),
				dx,
				6,
				dp,
				{ Color = Color3.fromRGB(120, 78, 44), Material = Enum.Material.Wood }
			)
			box(ctx, Vector3.new(0.7, 3, 2.2), dx - side * 0.05, 8.5, dp + 1.2, {
				Color = Color3.fromRGB(170, 210, 230),
				Material = Enum.Material.Glass,
				Transparency = 0.3,
			})
			box(
				ctx,
				Vector3.new(0.5, 1.6, 4),
				dx,
				13.4,
				dp,
				{ Color = Color3.fromRGB(30, 110, 60) }
			)
		end
	end
	-- лампы на потолке и балки поперёк
	local lamps = math.max(1, math.floor(len / 12))
	for k = 0, lamps - 1 do
		local lp = p0 + len / lamps * (k + 0.5)
		for _, lx in { -ROAD * 0.7, 0, ROAD * 0.7 } do
			box(ctx, Vector3.new(8, 0.3, 3), lx, 25.4, lp, {
				Color = Color3.fromRGB(255, 252, 235),
				Material = Enum.Material.Neon,
			})
		end
	end
	box(
		ctx,
		Vector3.new(WALL_X * 2, 1.4, 1.2),
		0,
		24.8,
		p0,
		{ Color = Color3.fromRGB(200, 198, 190) }
	)
	-- флажки-вымпелы и табличка EXIT под потолком
	if tile.i % 3 == 1 then
		local fp = p0 + len * 0.5
		box(
			ctx,
			Vector3.new(ROAD * 1.6, 0.1, 0.1),
			0,
			22.5,
			fp,
			{ Color = Color3.fromRGB(60, 60, 60) }
		)
		for k = 0, 9 do
			box(ctx, Vector3.new(2.4, 2.6, 0.1), -ROAD * 0.8 + (k + 0.5) * ROAD * 0.16, 21.1, fp, {
				Color = POSTER_COLORS[(k + tile.i) % #POSTER_COLORS + 1],
				Rot = CFrame.Angles(0, 0, math.rad(45)),
			})
		end
	elseif tile.i % 6 == 4 then
		local ex = (if rng:NextNumber() < 0.5 then -1 else 1) * ROAD * 0.6
		box(
			ctx,
			Vector3.new(0.2, 1.8, 0.2),
			ex,
			24.4,
			p0 + 2,
			{ Color = Color3.fromRGB(60, 60, 60) }
		)
		box(
			ctx,
			Vector3.new(4.4, 1.6, 0.4),
			ex,
			22.8,
			p0 + 2,
			{ Color = Color3.fromRGB(30, 30, 30) }
		)
		box(ctx, Vector3.new(4, 1.2, 0.45), ex, 22.8, p0 + 2, {
			Color = Color3.fromRGB(255, 60, 50),
			Material = Enum.Material.Neon,
		})
	end
end

---------------------------------------------------------------- Ад
-- Каменные столбы с плоским верхом растут из лавы. По бокам вулканы, над лавой пламя.

local LAVA_Y = -20

local function volcanoFire(top: BasePart)
	local fire = Instance.new("Fire")
	fire.Size = 24
	fire.Heat = 25
	fire.Color = Color3.fromRGB(255, 120, 30)
	fire.SecondaryColor = Color3.fromRGB(255, 40, 10)
	fire.Parent = top
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(60, 40, 40)
	smoke.Size = 30
	smoke.RiseVelocity = 12
	smoke.Opacity = 0.15
	smoke.Parent = top
end

local function volcano(ctx: Ctx, x: number, p: number)
	local base = LAVA_Y
	if
		model(
			ctx,
			"Volcano",
			x,
			base,
			p,
			Vector3.new(ctx.rng:NextNumber(-1, 1), 0, ctx.rng:NextNumber(-1, 1))
		)
	then
		-- огонь и дым над лавовым озером в кратере
		volcanoFire(box(ctx, Vector3.new(14, 1, 14), x, base + 70, p, { Transparency = 1 }))
		return
	end
	local up = CFrame.Angles(0, 0, math.rad(90))
	local sizes = { 90, 66, 44, 26 }
	for k, d in sizes do
		box(ctx, Vector3.new(22, d, d), x, base + 11 + (k - 1) * 20, p, {
			Class = "Part",
			Shape = Enum.PartType.Cylinder,
			Rot = up,
			Color = Color3.fromRGB(48 - k * 4, 36 - k * 3, 34 - k * 3),
			Material = Enum.Material.Basalt,
		})
	end
	local top = box(ctx, Vector3.new(1, 22, 22), x, base + 11 + 3 * 20 + 11, p, {
		Shape = Enum.PartType.Cylinder,
		Rot = up,
		Color = Color3.fromRGB(255, 110, 20),
		Material = Enum.Material.Neon,
	})
	volcanoFire(top)
end

-- горы из блоков, если моделей нет: клин к дороге и стена за ним, два ряда
local function blockRidges(ctx: Ctx, s: number, p0: number, len: number, pc: number)
	local rng = ctx.rng
	local rockA, rockB = Color3.fromRGB(46, 34, 32), Color3.fromRGB(30, 22, 22)
	local h1 = rng:NextNumber(45, 85)
	ridge(ctx, s * (ROAD + 150), LAVA_Y - 2, pc, Vector3.new(len + 14, h1, 60), s, {
		Color = rockA,
		Material = Enum.Material.Basalt,
	})
	box(ctx, Vector3.new(50, h1, len + 14), s * (ROAD + 205), LAVA_Y - 2 + h1 / 2, pc, {
		Color = rockA,
		Material = Enum.Material.Basalt,
	})
	local h2 = rng:NextNumber(90, 170)
	ridge(ctx, s * (ROAD + 250), LAVA_Y - 2, pc, Vector3.new(len + 20, h2, 80), s, {
		Color = rockB,
		Material = Enum.Material.Basalt,
	})
	box(ctx, Vector3.new(80, h2, len + 20), s * (ROAD + 330), LAVA_Y - 2 + h2 / 2, pc, {
		Color = rockB,
		Material = Enum.Material.Basalt,
	})
	if rng:NextNumber() < 0.3 then
		local ang = math.atan(h1 / 60)
		box(
			ctx,
			Vector3.new(math.sqrt(h1 * h1 + 3600), 0.6, rng:NextNumber(3, 6)),
			s * (ROAD + 150),
			LAVA_Y - 2 + h1 / 2 + 0.6,
			p0 + len / 2,
			{
				Color = Color3.fromRGB(255, 120, 20),
				Material = Enum.Material.Neon,
				Rot = CFrame.Angles(0, 0, s * ang),
			}
		)
	end
end

local function hell(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	local part = ctx.part
	local t = Config.Track
	part.Color = Color3.fromRGB(70, 56, 52)
	part.Material = Enum.Material.Basalt
	edgeStrips(ctx, Color3.fromRGB(255, 110, 30), false)

	-- тело столба уходит в лаву
	local depth = -LAVA_Y + 6
	deco(ctx, {
		Name = "Pillar",
		Size = Vector3.new(tile.width * 0.92, depth, tile.len * 0.92),
		CFrame = part.CFrame * CFrame.new(0, -t.Thickness / 2 - depth / 2, 0),
		Color = Color3.fromRGB(52, 42, 40),
		Material = Enum.Material.Basalt,
		CanCollide = true,
	})

	local p0, len, pc = segment(ctx)
	box(ctx, Vector3.new(ROAD * 2 + 260, 1, len), 0, LAVA_Y, pc, {
		Color = Color3.fromRGB(255, 120, 40),
		Material = Enum.Material.CrackedLava,
	})
	box(ctx, Vector3.new(ROAD * 2 + 260, 1, len), 0, LAVA_Y - 0.6, pc, {
		Color = Color3.fromRGB(255, 70, 0),
		Material = Enum.Material.Neon,
	})
	-- языки пламени из лавы по бокам дороги
	local side = if rng:NextNumber() < 0.5 then -1 else 1
	local flame = box(
		ctx,
		Vector3.new(2, 1, 2),
		side * rng:NextNumber(ROAD + 6, ROAD + 40),
		LAVA_Y + 1,
		p0 + len / 2,
		{
			Transparency = 1,
		}
	)
	local fire = Instance.new("Fire")
	fire.Size = rng:NextNumber(10, 18)
	fire.Heat = 20
	fire.Color = Color3.fromRGB(255, 130, 30)
	fire.SecondaryColor = Color3.fromRGB(200, 30, 10)
	fire.Parent = flame
	-- острые скалы из лавы по сторонам
	for _, rs in { -1, 1 } do
		if rng:NextNumber() < 0.55 then
			local k = rng:NextNumber(0.7, 1.5)
			model(
				ctx,
				"LavaRock",
				rs * rng:NextNumber(ROAD + 14, ROAD + 55),
				LAVA_Y - 1,
				p0 + rng:NextNumber(0, len),
				Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)),
				{ scale = k }
			)
		end
	end
	if tile.i % 3 == 0 then
		volcano(ctx, side * -1 * rng:NextNumber(ROAD + 75, ROAD + 110), pc)
	end

	-- горы по краям (модели из Blender, без них блоки) и чёрные шипы у дороги
	for _, s in { -1, 1 } do
		-- лава под горами, чтобы край лавы не был виден
		box(ctx, Vector3.new(300, 1, len), s * (ROAD + 270), LAVA_Y - 0.6, pc, {
			Color = Color3.fromRGB(255, 70, 0),
			Material = Enum.Material.Neon,
		})
		if Models.has("Mountain1") then
			-- ближний ряд: шаг 70, гора 120 длиной, так что соседние заходят друг на друга
			for _, mp in cells(p0, len, 70, 0) do
				local k = rng:NextNumber(0.8, 1.25)
				local name = if rng:NextNumber() < 0.5 then "Mountain1" else "Mountain2"
				model(
					ctx,
					name,
					s * (ROAD + 125 + 35 * k),
					LAVA_Y - 1,
					mp,
					Vector3.new(-s, 0, 0),
					{ scale = k }
				)
			end
			-- дальний ряд выше, в дымке
			for _, mp in cells(p0, len, 110, 55) do
				local k = rng:NextNumber(1.6, 2.2)
				local name = if rng:NextNumber() < 0.5 then "Mountain2" else "Mountain1"
				model(
					ctx,
					name,
					s * (ROAD + 225 + 35 * k),
					LAVA_Y - 1,
					mp,
					Vector3.new(-s, 0, 0),
					{ scale = k }
				)
			end
		else
			blockRidges(ctx, s, p0, len, pc)
		end
		if rng:NextNumber() < 0.45 then
			local sx = s * rng:NextNumber(ROAD + 8, ROAD + 30)
			local sp = p0 + rng:NextNumber(0, len)
			local dir = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
			if
				not model(ctx, "Spikes", sx, LAVA_Y, sp, dir, { scale = rng:NextNumber(0.8, 1.4) })
			then
				for _ = 1, rng:NextInteger(2, 4) do
					local sh = rng:NextNumber(8, 22)
					box(
						ctx,
						Vector3.new(1.6, sh, 1.6),
						sx + rng:NextNumber(-3, 3),
						LAVA_Y + sh / 2 - 1,
						sp + rng:NextNumber(-3, 3),
						{
							Color = Color3.fromRGB(24, 18, 20),
							Material = Enum.Material.Slate,
							Rot = CFrame.Angles(
								math.rad(rng:NextNumber(-18, 18)),
								rng:NextNumber(0, 3),
								math.rad(rng:NextNumber(-18, 18))
							),
						}
					)
				end
			end
		end
	end
	-- искры над лавой
	if tile.i % 2 == 0 then
		local ember =
			box(ctx, Vector3.new(ROAD * 2 + 40, 1, len), 0, LAVA_Y + 1, pc, { Transparency = 1 })
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 150, 40), Color3.fromRGB(255, 60, 10))
		e.LightEmission = 1
		e.Rate = 14
		e.Lifetime = NumberRange.new(3, 6)
		e.Speed = NumberRange.new(4, 10)
		e.SpreadAngle = Vector2.new(25, 25)
		e.EmissionDirection = Enum.NormalId.Top
		e.Size = NumberSequence.new(0.5, 0.1)
		e.Parent = ember
	end
end

---------------------------------------------------------------- Парковка
-- Бежишь по крышам машин и автобусов. Между ними асфальт: коснулся = смерть.
-- По бокам ряды припаркованных машин, фонари, светофоры, ж/д переезд.

local CAR_COLORS = {
	Color3.fromRGB(196, 40, 40),
	Color3.fromRGB(40, 90, 190),
	Color3.fromRGB(235, 235, 235),
	Color3.fromRGB(35, 35, 40),
	Color3.fromRGB(245, 190, 30),
	Color3.fromRGB(60, 140, 80),
	Color3.fromRGB(150, 150, 158),
}
local ASPHALT_Y = Config.Locations.Parking.GroundY

-- машина-декор у обочины: простая, без колёс
local function sideCar(ctx: Ctx, x: number, p: number, color: Color3)
	local dir = if ctx.rng:NextNumber() < 0.5 then Vector3.zAxis else -Vector3.zAxis
	if model(ctx, "Sedan", x, ASPHALT_Y + 0.5, p, dir, { color = color }) then
		return
	end
	box(
		ctx,
		Vector3.new(7, 3, 14),
		x,
		ASPHALT_Y + 2.5,
		p,
		{ Color = color, Material = Enum.Material.Metal }
	)
	box(ctx, Vector3.new(6.4, 2.6, 7), x, ASPHALT_Y + 5.3, p + 0.5, {
		Color = Color3.fromRGB(25, 30, 36),
		Material = Enum.Material.Glass,
	})
	box(
		ctx,
		Vector3.new(6.6, 0.4, 7.2),
		x,
		ASPHALT_Y + 6.7,
		p + 0.5,
		{ Color = color, Material = Enum.Material.Metal }
	)
end

local function lamp(ctx: Ctx, x: number, p: number)
	local side = math.sign(x)
	-- столб у обочины, плафон над дорогой
	local m = model(ctx, "StreetLamp", x, ASPHALT_Y + 0.5, p, Vector3.new(-side, 0, 0))
	if m then
		for _, d in m:GetChildren() do
			if string.sub(d.Name, 1, 6) == "Light_" then
				local light = Instance.new("PointLight")
				light.Range = 30
				light.Brightness = 1.2
				light.Color = Color3.fromRGB(255, 200, 140)
				light.Parent = d
			end
		end
		return
	end
	box(
		ctx,
		Vector3.new(0.8, 34, 0.8),
		x,
		ASPHALT_Y + 17,
		p,
		{ Color = Color3.fromRGB(70, 72, 78), Material = Enum.Material.Metal }
	)
	box(
		ctx,
		Vector3.new(6, 0.6, 0.6),
		x - side * 3,
		ASPHALT_Y + 34,
		p,
		{ Color = Color3.fromRGB(70, 72, 78) }
	)
	local bulb = box(ctx, Vector3.new(2.6, 0.5, 1.4), x - side * 5.6, ASPHALT_Y + 33.6, p, {
		Color = Color3.fromRGB(255, 220, 150),
		Material = Enum.Material.Neon,
	})
	local light = Instance.new("PointLight")
	light.Range = 30
	light.Brightness = 1.2
	light.Color = Color3.fromRGB(255, 200, 140)
	light.Parent = bulb
end

local function trafficLight(ctx: Ctx, x: number, p: number)
	-- огни смотрят на бегущего (он бежит в -Z)
	local m = model(ctx, "TrafficLight", x, ASPHALT_Y + 0.5, p, Vector3.zAxis)
	if m then
		for _, d in m:GetChildren() do
			local n = string.sub(d.Name, 1, 4)
			if (n == "Red_" or string.sub(d.Name, 1, 7) == "Yellow_") and d:IsA("BasePart") then
				d.Transparency = 0.6 -- горит только зелёный
			end
		end
		return
	end
	box(
		ctx,
		Vector3.new(0.7, 20, 0.7),
		x,
		ASPHALT_Y + 10,
		p,
		{ Color = Color3.fromRGB(40, 40, 44) }
	)
	box(ctx, Vector3.new(1.6, 5, 1.6), x, ASPHALT_Y + 22, p, { Color = Color3.fromRGB(25, 25, 28) })
	local colors =
		{ Color3.fromRGB(255, 40, 30), Color3.fromRGB(255, 190, 30), Color3.fromRGB(40, 230, 90) }
	for k, c in colors do
		box(ctx, Vector3.new(1, 1, 0.3), x, ASPHALT_Y + 23.6 - (k - 1) * 1.5, p + 0.85, {
			Color = c,
			Material = Enum.Material.Neon,
			Transparency = if k == 3 then 0 else 0.6,
		})
	end
end

local function railCrossing(ctx: Ctx, x: number, p: number)
	if model(ctx, "RailCrossing", x, ASPHALT_Y + 0.5, p, Vector3.zAxis) then
		return
	end
	box(
		ctx,
		Vector3.new(0.6, 14, 0.6),
		x,
		ASPHALT_Y + 7,
		p,
		{ Color = Color3.fromRGB(230, 230, 230) }
	)
	for _, a in { 35, -35 } do
		box(ctx, Vector3.new(7, 0.9, 0.3), x, ASPHALT_Y + 13, p, {
			Color = Color3.fromRGB(230, 230, 230),
			Rot = CFrame.Angles(0, 0, math.rad(a)),
		})
	end
	for _, dx in { -1.3, 1.3 } do
		box(ctx, Vector3.new(1, 1, 0.3), x + dx, ASPHALT_Y + 10.2, p + 0.3, {
			Color = Color3.fromRGB(255, 40, 30),
			Material = Enum.Material.Neon,
		})
	end
end

-- край парковки: тротуар с деревьями, дальше дома с окнами, за ними высотки
local BUILDING_COLORS = {
	Color3.fromRGB(150, 118, 100),
	Color3.fromRGB(120, 124, 134),
	Color3.fromRGB(176, 160, 136),
	Color3.fromRGB(96, 92, 104),
	Color3.fromRGB(140, 86, 70),
}
local SIDEWALK_X = ROAD + 34 -- где начинается тротуар
local HOUSE_X = ROAD + 52 -- фасады домов

local function building(
	ctx: Ctx,
	side: number,
	x0: number,
	depth: number,
	h: number,
	p: number,
	len: number,
	lit: number
)
	local rng = ctx.rng
	local y0 = ASPHALT_Y + 0.5
	box(ctx, Vector3.new(depth, h, len), side * (x0 + depth / 2), y0 + h / 2, p, {
		Color = BUILDING_COLORS[rng:NextInteger(1, #BUILDING_COLORS)],
		Material = Enum.Material.Concrete,
	})
	-- окна полосами по этажам: часть горит тёплым светом
	local fx = side * (x0 - 0.05)
	for y = y0 + 6, y0 + h - 4, 7 do
		local on = rng:NextNumber() < lit
		box(ctx, Vector3.new(0.2, 3, math.max(0.5, len - 3)), fx, y, p, {
			Color = if on then Color3.fromRGB(255, 214, 140) else Color3.fromRGB(40, 50, 66),
			Material = if on then Enum.Material.Neon else Enum.Material.Glass,
			Transparency = if on then 0.15 else 0,
		})
	end
	-- простенки между окнами
	for k = 1, math.floor(len / 8) do
		box(
			ctx,
			Vector3.new(0.3, h - 6, 1),
			fx,
			y0 + h / 2,
			p - len / 2 + k * len / (math.floor(len / 8) + 1),
			{
				Color = Color3.fromRGB(80, 78, 84),
			}
		)
	end
end

local function blockCity(ctx: Ctx, p0: number, seg: number, pc: number)
	local rng, tile = ctx.rng, ctx.tile
	for _, side in { -1, 1 } do
		-- бордюр и тротуар
		box(ctx, Vector3.new(0.8, 1.2, seg), side * SIDEWALK_X, ASPHALT_Y + 0.6, pc, {
			Color = Color3.fromRGB(170, 168, 160),
			Material = Enum.Material.Concrete,
		})
		box(
			ctx,
			Vector3.new(HOUSE_X - SIDEWALK_X, 1, seg),
			side * (SIDEWALK_X + HOUSE_X) / 2,
			ASPHALT_Y + 0.7,
			pc,
			{
				Color = Color3.fromRGB(140, 138, 132),
				Material = Enum.Material.Concrete,
			}
		)
		-- дерево в кадке или пожарный гидрант
		local r = rng:NextNumber()
		local tp = p0 + rng:NextNumber(0, seg)
		if r < 0.55 then
			local tx = side * (SIDEWALK_X + 6)
			box(ctx, Vector3.new(0.9, 9, 0.9), tx, ASPHALT_Y + 5.5, tp, {
				Color = Color3.fromRGB(90, 62, 40),
				Material = Enum.Material.Wood,
			})
			for _ = 1, 3 do
				local d = rng:NextNumber(5, 8)
				box(
					ctx,
					Vector3.new(d, d, d),
					tx + rng:NextNumber(-1.5, 1.5),
					ASPHALT_Y + 10 + rng:NextNumber(0, 3),
					tp + rng:NextNumber(-1.5, 1.5),
					{
						Shape = Enum.PartType.Ball,
						Color = Color3.fromRGB(70, 120 + rng:NextInteger(0, 30), 60),
						Material = Enum.Material.Grass,
					}
				)
			end
		elseif r < 0.75 then
			box(ctx, Vector3.new(1, 2, 1), side * (SIDEWALK_X + 2), ASPHALT_Y + 2.2, tp, {
				Color = Color3.fromRGB(210, 40, 40),
				Material = Enum.Material.Metal,
			})
		end
		-- дома: стоят сплошной стеной, отрезок за отрезком. Где едет поезд, между домами проезд
		local h = rng:NextNumber(30, 75)
		local h2 = rng:NextNumber(80, 170)
		local pieces = { { p0 - 0.1, p0 + seg + 0.1 } }
		if tile.hazard == "Train" then
			local rp = tile.p0 + tile.len + tile.gapAfter / 2
			local half = Config.Hazards.TrainWidth / 2 + 3
			pieces = { { p0 - 0.1, rp - half }, { rp + half, p0 + seg + 0.1 } }
		end
		for _, pc2 in pieces do
			local a, b = pc2[1], pc2[2]
			if b - a > 1 then
				building(ctx, side, HOUSE_X, 36, h, (a + b) / 2, b - a, 0.35)
				-- высотки дальше, выше крыш домов
				building(ctx, side, HOUSE_X + 50, 40, h2, (a + b) / 2, b - a, 0.25)
			end
		end
		-- рекламный щит на крыше дома
		if (tile.i + (if side > 0 then 1 else 0)) % 5 == 0 then
			local by = ASPHALT_Y + 0.5 + h
			box(
				ctx,
				Vector3.new(0.6, 6, 1),
				side * (HOUSE_X + 8),
				by + 3,
				pc,
				{ Color = Color3.fromRGB(50, 50, 54) }
			)
			box(ctx, Vector3.new(0.8, 9, math.min(seg, 22)), side * (HOUSE_X + 8), by + 9, pc, {
				Color = CAR_COLORS[rng:NextInteger(1, #CAR_COLORS)],
				Material = Enum.Material.Neon,
				Transparency = 0.1,
			})
		end
	end
end

-- где по дорожке едут поезда рядом: своя дыра с поездом и такие же у прошлых плиток
local function railsNear(ctx: Ctx): { number }
	local tile = ctx.tile
	local list = {}
	if tile.hazard == "Train" then
		table.insert(list, tile.p0 + tile.len + tile.gapAfter / 2)
	end
	for _, t in ctx.folder:GetChildren() do
		if t:GetAttribute("HazKind") == "Train" then
			table.insert(list, t:GetAttribute("HazP") :: number)
		end
	end
	return list
end

local function nearRail(rails: { number }, p: number, half: number): boolean
	for _, rp in rails do
		if math.abs(rp - p) < half + Config.Hazards.TrainWidth / 2 + 3 then
			return true
		end
	end
	return false
end

local BRICK_COLORS = {
	Color3.fromRGB(142, 90, 70),
	Color3.fromRGB(120, 70, 58),
	Color3.fromRGB(168, 120, 92),
	Color3.fromRGB(110, 96, 90),
}
local CONCRETE_COLORS = {
	Color3.fromRGB(180, 164, 140),
	Color3.fromRGB(150, 156, 160),
	Color3.fromRGB(200, 190, 170),
	Color3.fromRGB(140, 120, 110),
}
local TOWER_COLORS = {
	Color3.fromRGB(154, 160, 168),
	Color3.fromRGB(120, 100, 80),
	Color3.fromRGB(70, 74, 82),
}

-- дом из модели: перед к дороге, клетка запоминается, чтобы поезд мог её убрать
local function cityModel(
	ctx: Ctx,
	name: string,
	x: number,
	p: number,
	side: number,
	opts,
	half: number
): Model?
	local m = model(ctx, name, x, ASPHALT_Y + 0.5, p, Vector3.new(-side, 0, 0), opts)
	if m then
		m:SetAttribute("CellP", p)
		m:SetAttribute("CellHalf", half)
	end
	return m
end

local function cityEdge(ctx: Ctx, p0: number, seg: number, pc: number)
	if not Models.has("BuildingA") then
		blockCity(ctx, p0, seg, pc)
		return
	end
	local rng, tile = ctx.rng, ctx.tile
	local rails = railsNear(ctx)
	-- поезд этой плитки: убрать дома прошлых плиток, которые стоят на рельсах
	if tile.hazard == "Train" then
		local mine = { tile.p0 + tile.len + tile.gapAfter / 2 }
		for _, t in ctx.folder:GetChildren() do
			for _, m in t:GetChildren() do
				local cp = m:GetAttribute("CellP")
				if cp and nearRail(mine, cp, m:GetAttribute("CellHalf") :: number) then
					m:Destroy()
				end
			end
		end
	end
	for _, side in { -1, 1 } do
		-- бордюр и тротуар
		box(ctx, Vector3.new(0.8, 1.2, seg), side * SIDEWALK_X, ASPHALT_Y + 0.6, pc, {
			Color = Color3.fromRGB(170, 168, 160),
			Material = Enum.Material.Concrete,
		})
		box(
			ctx,
			Vector3.new(HOUSE_X - SIDEWALK_X, 1, seg),
			side * (SIDEWALK_X + HOUSE_X) / 2,
			ASPHALT_Y + 0.7,
			pc,
			{
				Color = Color3.fromRGB(140, 138, 132),
				Material = Enum.Material.Concrete,
			}
		)
		-- деревья ровным рядом вдоль тротуара, между ними иногда гидрант
		for _, tp in cells(p0, seg, 20, side * 5) do
			if not nearRail(rails, tp, 4) then
				cityModel(
					ctx,
					"Tree",
					side * (SIDEWALK_X + 7),
					tp,
					side,
					{ scale = rng:NextNumber(0.9, 1.25) },
					4
				)
				if rng:NextNumber() < 0.3 then
					cityModel(ctx, "Hydrant", side * (SIDEWALK_X + 2.5), tp + 9, side, nil, 1)
				end
			end
		end
		-- дома сплошной стеной (шаг 30 = ширина дома), на крыше иногда щит
		for _, hp in cells(p0, seg, 30, 0) do
			if not nearRail(rails, hp, 15) then
				local brick = rng:NextNumber() < 0.55
				local name = if brick then "BuildingA" else "BuildingB"
				local native = (Models.get(name) :: Model):GetAttribute("Size") :: Vector3
				local k = rng:NextNumber(0.85, 1.35)
				local m = cityModel(ctx, name, side * (HOUSE_X + native.Z / 2), hp, side, {
					size = Vector3.new(30.4, native.Y * k, native.Z),
					color = if brick
						then BRICK_COLORS[rng:NextInteger(1, #BRICK_COLORS)]
						else CONCRETE_COLORS[rng:NextInteger(1, #CONCRETE_COLORS)],
				}, 15)
				if m and rng:NextNumber() < 0.22 then
					local roof = (if brick then 37.6 else 30.2) * k
					local bb = cityModel(ctx, "Billboard", side * (HOUSE_X + 16), hp, side, {
						color = CAR_COLORS[rng:NextInteger(1, #CAR_COLORS)],
					}, 12)
					if bb then
						bb:PivotTo(bb:GetPivot() + Vector3.new(0, roof, 0))
					end
				end
			end
		end
		-- высотки за домами
		for _, tp in cells(p0, seg, 44, 22) do
			if not nearRail(rails, tp, 19) then
				local k = rng:NextNumber(0.55, 1.05)
				cityModel(ctx, "Tower", side * (HOUSE_X + 60), tp, side, {
					size = Vector3.new(37, 169 * k, 37),
					color = TOWER_COLORS[rng:NextInteger(1, #TOWER_COLORS)],
				}, 19)
			end
		end
	end
end

local function parking(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	local part = ctx.part
	local t = Config.Track
	local color = if tile.portal or tile.i == 0
		then Color3.fromRGB(150, 155, 165)
		else CAR_COLORS[rng:NextInteger(1, #CAR_COLORS)]
	part.Color = color
	part.Material = Enum.Material.Metal
	part.Reflectance = 0.05

	-- кузов под крышей: окна, низ, фары, колёса
	local w, len = tile.width, tile.len
	local top = -t.Thickness -- низ крыши
	deco(ctx, {
		Name = "Windows",
		Size = Vector3.new(w - 0.6, 2.5, len - 1.2),
		CFrame = part.CFrame * CFrame.new(0, -t.Thickness / 2 - 1.25, 0),
		Color = Color3.fromRGB(22, 26, 32),
		Material = Enum.Material.Glass,
	})
	local bodyH = 3.5
	deco(ctx, {
		Name = "Body",
		Size = Vector3.new(w, bodyH, len),
		CFrame = part.CFrame * CFrame.new(0, -t.Thickness / 2 - 2.5 - bodyH / 2, 0),
		Color = color,
		Material = Enum.Material.Metal,
		CanCollide = true,
	})
	local bodyY = top - 2.5 - bodyH / 2
	for _, dx in { -1, 1 } do
		local lx = tile.x + dx * (w / 2 - 1.6)
		box(ctx, Vector3.new(2, 0.9, 0.3), lx, bodyY + 0.6, tile.p0 - 0.1, {
			Color = Color3.fromRGB(255, 50, 40),
			Material = Enum.Material.Neon,
		})
		box(ctx, Vector3.new(2, 0.9, 0.3), lx, bodyY + 0.6, tile.p0 + len + 0.1, {
			Color = Color3.fromRGB(255, 250, 220),
			Material = Enum.Material.Neon,
		})
		for _, wp in { tile.p0 + 2.6, tile.p0 + len - 2.6 } do
			box(ctx, Vector3.new(1.4, 3.4, 3.4), tile.x + dx * (w / 2 - 1.2), ASPHALT_Y + 2.2, wp, {
				Shape = Enum.PartType.Cylinder,
				Color = Color3.fromRGB(20, 20, 22),
			})
		end
	end

	local p0, seg, pc = segment(ctx)
	box(ctx, Vector3.new(ROAD * 2 + 120, 1, seg), 0, ASPHALT_Y, pc, {
		Color = Color3.fromRGB(52, 52, 56),
		Material = Enum.Material.Asphalt,
		CanCollide = true,
	})
	-- разметка: пунктир по краям дороги
	for _, side in { -1, 1 } do
		box(
			ctx,
			Vector3.new(0.6, 0.1, math.min(6, seg * 0.5)),
			side * (ROAD + 6),
			ASPHALT_Y + 0.55,
			pc,
			{
				Color = Color3.fromRGB(240, 240, 240),
			}
		)
	end
	-- ряды машин у обочины
	for _, side in { -1, 1 } do
		if rng:NextNumber() < 0.8 then
			sideCar(
				ctx,
				side * rng:NextNumber(ROAD + 22, ROAD + 28),
				p0 + seg / 2,
				CAR_COLORS[rng:NextInteger(1, #CAR_COLORS)]
			)
		end
	end
	cityEdge(ctx, p0, seg, pc)
	local side = if tile.i % 2 == 0 then -1 else 1
	if tile.i % 7 == 3 then
		railCrossing(ctx, side * (ROAD + 12), p0 + 1)
	elseif tile.i % 4 == 0 then
		trafficLight(ctx, side * (ROAD + 12), p0 + 1)
	elseif tile.i % 2 == 0 then
		lamp(ctx, side * (ROAD + 14), p0 + 1)
	end
end

---------------------------------------------------------------- портал

local LOC_COLORS = {
	School = Color3.fromRGB(120, 200, 255),
	Hell = Color3.fromRGB(255, 110, 40),
	Parking = Color3.fromRGB(255, 220, 90),
}

-- стеклянная стена поперёк дороги у начала плитки за порталом
local function portalGlass(ctx: Ctx)
	local tile = ctx.tile
	local p = tile.p0 + 2
	local color = LOC_COLORS[tile.loc] or Color3.new(1, 1, 1)
	local gx = tile.x
	local glass = box(ctx, Vector3.new(60, 28, 0.5), gx, 14, p, {
		Name = "PortalGlass",
		Color = Color3.fromRGB(190, 230, 255),
		Material = Enum.Material.Glass,
		Transparency = 0.45,
		Reflectance = 0.25,
	})
	glass:SetAttribute("P", p)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- смотрит на игрока (он прибегает со стороны +Z)
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	gui.Parent = glass
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 0.4)
	label.Position = UDim2.fromScale(0, 0.2)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.TextTransparency = 0.15
	label.Text = (Config.Locations[tile.loc] and Config.Locations[tile.loc].Title) or tile.loc
	label.Parent = gui
	for _, side in { -1, 1 } do
		box(
			ctx,
			Vector3.new(1.4, 29, 1.4),
			gx + side * 30.7,
			14,
			p,
			{ Color = color, Material = Enum.Material.Neon }
		)
	end
	box(
		ctx,
		Vector3.new(62.8, 1.4, 1.4),
		gx,
		28.5,
		p,
		{ Color = color, Material = Enum.Material.Neon }
	)
end

---------------------------------------------------------------- стена для бега у пропасти

-- лицо стены (сторона, по которой бежишь) стоит ровно на tile.wallX.
-- Стена начинается у края плитки и заходит на следующую плитку, чтобы с неё было куда сойти.
local WALL_BOTTOM, WALL_TOP = -14, 16

local function wallRunWall(ctx: Ctx)
	local tile = ctx.tile
	local side, fx = tile.wallSide :: number, tile.wallX :: number
	local wp0 = tile.p0 + tile.len - 1
	local wp1 = ctx.p1 + 3
	local len, pc = wp1 - wp0, (wp0 + wp1) / 2
	local h = WALL_TOP - WALL_BOTTOM
	local yc = (WALL_TOP + WALL_BOTTOM) / 2
	ctx.part:SetAttribute("WallSide", side)
	ctx.part:SetAttribute("WallX", fx)
	ctx.part:SetAttribute("WallP0", wp0)
	ctx.part:SetAttribute("WallP1", wp1)

	local loc = tile.loc
	local main = box(ctx, Vector3.new(2, h, len), fx + side, yc, pc, {
		Name = "RunWall",
		CanCollide = true,
		Color = if loc == "Hell"
			then Color3.fromRGB(58, 46, 44)
			elseif loc == "Parking" then Color3.fromRGB(236, 236, 240)
			else Color3.fromRGB(214, 202, 172),
		Material = if loc == "Hell"
			then Enum.Material.Basalt
			elseif loc == "Parking" then Enum.Material.Metal
			else Enum.Material.SmoothPlastic,
	})
	local inner = fx - side * 0.06 -- чуть перед лицом стены
	if loc == "School" then
		-- ряд шкафчиков на стене
		local n = math.max(1, math.floor(len / 3))
		local w = len / n
		for k = 0, n - 1 do
			box(ctx, Vector3.new(0.1, 9, w - 0.25), inner, 4.5, wp0 + w * (k + 0.5), {
				Color = LOCKER_COLORS[k % 2 + 1],
				Material = Enum.Material.Metal,
			})
		end
		box(
			ctx,
			Vector3.new(0.1, 0.8, len),
			inner,
			9.6,
			pc,
			{ Color = Color3.fromRGB(120, 32, 40) }
		)
	elseif loc == "Hell" then
		-- светящиеся трещины в камне
		local rng = ctx.rng
		for _ = 1, math.floor(len / 6) do
			box(
				ctx,
				Vector3.new(0.1, rng:NextNumber(3, 8), 0.4),
				inner,
				rng:NextNumber(-8, 12),
				wp0 + rng:NextNumber(1, len - 1),
				{
					Color = Color3.fromRGB(255, 100, 20),
					Material = Enum.Material.Neon,
					Rot = CFrame.Angles(math.rad(rng:NextNumber(-40, 40)), 0, 0),
				}
			)
		end
	else
		-- борт фургона: полоса, колёса внизу на асфальте
		box(ctx, Vector3.new(0.1, 2, len), inner, 6, pc, { Color = Color3.fromRGB(40, 90, 190) })
		box(
			ctx,
			Vector3.new(0.1, 0.6, len),
			inner,
			3.6,
			pc,
			{ Color = Color3.fromRGB(245, 190, 30) }
		)
		main.Size = Vector3.new(2, WALL_TOP - (ASPHALT_Y + 4), len)
		main.CFrame = at(ctx, fx + side, (WALL_TOP + ASPHALT_Y + 4) / 2, pc)
		for _, wp in { wp0 + 3, wp0 + 7, wp1 - 7, wp1 - 3 } do
			box(ctx, Vector3.new(1.4, 3.6, 3.6), fx + side * 0.4, ASPHALT_Y + 2.3, wp, {
				Shape = Enum.PartType.Cylinder,
				Color = Color3.fromRGB(20, 20, 22),
			})
		end
	end
	-- подсказка: светящиеся стрелки «беги здесь» на высоте бега
	local color = Color3.fromRGB(80, 255, 200)
	for k = 0, math.floor(len / 8) - 1 do
		local cp = wp0 + 4 + k * 8
		for _, a in { 35, -35 } do
			box(
				ctx,
				Vector3.new(0.12, 0.5, 2.6),
				inner - side * 0.02,
				3 + (if a > 0 then -0.75 else 0.75),
				cp,
				{
					Color = color,
					Material = Enum.Material.Neon,
					Rot = CFrame.Angles(math.rad(a), 0, 0),
				}
			)
		end
	end
end

---------------------------------------------------------------- опасности
-- Здесь только место опасности (атрибуты плитки) и неподвижный декор.
-- Саму опасность (падение, огонь, поезд) рисует и проверяет клиент: контроллер Hazards.
--   HazKind, HazP (где по дорожке), HazX (центр по ширине), HazW (ширина зоны),
--   HazSide (сторона/направление), HazSafeP (куда откидывает при стане)

local function hazardSpot(ctx: Ctx)
	local tile = ctx.tile
	local part = ctx.part
	local kind = tile.hazard :: string
	local side = tile.hazSide or 1
	local p, x, w, safeP
	if kind == "Fire" then
		-- столб огня из дыры после плитки, сбоку от центра: обходится с другой стороны
		p = tile.p0 + tile.len + tile.gapAfter / 2
		x = tile.x + side * tile.width / 4
		w = Config.Hazards.FireRadius * 2
		safeP = tile.p0 + tile.len - 3
	elseif kind == "Train" then
		-- поезд едет по рельсам на асфальте в дыре после плитки и встаёт у её центра,
		-- закрыв сторону -side. Обход: перепрыгнуть дыру со стороны side
		p = tile.p0 + tile.len + tile.gapAfter / 2
		x = tile.x
		w = tile.width
		safeP = tile.p0 + tile.len - 4
	else
		p = tile.p0 + tile.len * 0.55
		x = if kind == "Train" then 0 else tile.x
		w = tile.width + 6
		safeP = math.max(tile.p0 + 3, p - 8)
	end
	part:SetAttribute("HazKind", kind)
	part:SetAttribute("HazP", p)
	part:SetAttribute("HazX", x)
	part:SetAttribute("HazW", w)
	part:SetAttribute("HazSide", side)
	part:SetAttribute("HazSafeP", safeP)

	if kind == "Train" then
		-- железная дорога на асфальте поперёк всей дороги: щебень, шпалы, два рельса
		local hz = Config.Hazards
		local span = ROAD * 2 + 120
		local g = ASPHALT_Y + 0.5 -- верх асфальта
		box(ctx, Vector3.new(span, 0.6, hz.TrainWidth + 2.4), 0, g + 0.3, p, {
			Name = "Ballast",
			Color = Color3.fromRGB(96, 90, 84),
			Material = Enum.Material.Pebble,
		})
		local step = 3
		for k = 0, math.floor(span / step) - 1 do
			box(
				ctx,
				Vector3.new(1.1, 0.35, hz.TrainWidth + 1.2),
				-span / 2 + step * (k + 0.5),
				g + 0.75,
				p,
				{
					Name = "Sleeper",
					Color = Color3.fromRGB(78, 56, 40),
					Material = Enum.Material.Wood,
				}
			)
		end
		for _, dp in { -1, 1 } do
			box(
				ctx,
				Vector3.new(span, 0.5, 0.4),
				0,
				g + 1.15,
				p + dp * (hz.TrainWidth / 2 - 0.35),
				{
					Name = "Rail",
					Color = Color3.fromRGB(165, 165, 172),
					Material = Enum.Material.Metal,
				}
			)
		end
	elseif kind == "Fire" then
		-- лава под этим местом светится ярче
		box(ctx, Vector3.new(1, 10, 10), x, LAVA_Y + 0.6, p, {
			Shape = Enum.PartType.Cylinder,
			Rot = CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(255, 200, 60),
			Material = Enum.Material.Neon,
		})
	end
end

local BUILDERS = {
	School = school,
	Hell = hell,
	Parking = parking,
}

-- построить плитку с декором. nextP = где начнётся следующая плитка.
function Locations.build(
	origin: Vector3,
	tile: TrackGen.Tile,
	folder: Instance,
	seed: number
): BasePart
	local t = Config.Track
	local part = Instance.new("Part")
	part.Name = "Tile" .. tile.i
	part.Anchored = true
	part.Size = Vector3.new(tile.width, t.Thickness, tile.len)
	part.CFrame =
		CFrame.new(origin + Vector3.new(tile.x, -t.Thickness / 2, -(tile.p0 + tile.len / 2)))
	part.Color = Color3.fromRGB(150, 154, 162)
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part:SetAttribute("I", tile.i)
	part:SetAttribute("Loc", tile.loc)

	local ctx: Ctx = {
		origin = origin,
		tile = tile,
		part = part,
		rng = Random.new(seed + tile.i * 7919),
		p1 = tile.p0 + tile.len + tile.gapAfter,
		folder = folder,
	}
	local build = BUILDERS[tile.loc] or school
	build(ctx)
	if tile.portal then
		portalGlass(ctx)
	end
	if tile.wallSide then
		wallRunWall(ctx)
	end
	if tile.hazard then
		hazardSpot(ctx)
	end
	part.Parent = folder
	return part
end

return Locations
