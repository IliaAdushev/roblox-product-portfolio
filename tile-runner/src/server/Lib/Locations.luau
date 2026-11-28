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

-- жёлтый в забеге значит «здесь действие» (рывок, стена для бега, удар, портал), поэтому
-- кромки плиток и декор не жёлтые (28.11)
local ACTION_YELLOW = Color3.fromRGB(255, 214, 40)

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

-- помощники для локаций в отдельных модулях (Лес и Пещера в Wilds)
local Wilds = require(script.Parent.Wilds)
local KIT = { at = at, deco = deco, box = box, ridge = ridge, cells = cells, segment = segment, model = model }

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

-- стальная балка-двутавр вдоль своей оси Z: стенка и две полки
local function ibeam(ctx: Ctx, cf: CFrame, len: number, color: Color3)
	deco(ctx, {
		Name = "Beam",
		Size = Vector3.new(0.35, 2, len),
		CFrame = cf,
		Color = color,
		Material = Enum.Material.CorrodedMetal,
	})
	for _, dy in { -1, 1 } do
		deco(ctx, {
			Name = "Beam",
			Size = Vector3.new(1.6, 0.3, len),
			CFrame = cf * CFrame.new(0, dy * 1.05, 0),
			Color = color,
			Material = Enum.Material.CorrodedMetal,
		})
	end
end

-- кусок провалившегося перекрытия под плиткой: бетонная плита, стальные балки (концы торчат
-- из обломанных краёв, одна погнута вниз), под ними висит подвесной потолок нижнего этажа
-- с оборванной лампой, воздуховод, бетонные зубцы по краям, арматура и сыплющаяся пыль
local function brokenSlab(ctx: Ctx)
	local tile, rng, part = ctx.tile, ctx.rng, ctx.part
	local t = Config.Track
	if tile.i < 0 then
		return
	end
	local w, l = tile.width, tile.len
	local function rel(x: number, y: number, z: number): CFrame
		return part.CFrame * CFrame.new(x, y, z)
	end
	local bottom = -t.Thickness / 2 -- низ плитки (в её осях)
	local concrete = Color3.fromRGB(128, 124, 116)
	local dark = Color3.fromRGB(70, 66, 62)
	local steel = Color3.fromRGB(92, 72, 62)

	-- бетонная плита перекрытия под полом
	local slab = deco(ctx, {
		Name = "Slab",
		Size = Vector3.new(w - 0.4, 1.4, l - 0.5),
		CFrame = rel(0, bottom - 0.7, 0),
		Color = concrete:Lerp(dark, 0.4),
		Material = Enum.Material.Concrete,
	})
	-- пыль и крошка сыплются вниз
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.EmissionDirection = Enum.NormalId.Bottom
	dust.Rate = 2
	dust.Lifetime = NumberRange.new(2, 3)
	dust.Speed = NumberRange.new(1, 3)
	dust.Acceleration = Vector3.new(0, -6, 0)
	dust.Size = NumberSequence.new(0.6, 1.6)
	dust.Transparency = NumberSequence.new(0.6, 1)
	dust.Color = ColorSequence.new(Color3.fromRGB(170, 165, 155))
	dust.Parent = slab

	-- две балки вдоль плитки: торчат из одного края, у другого погнуты вниз
	local beamY = bottom - 1.4 - 1.2
	for k, bx in { -w * 0.27, w * 0.27 } do
		local e = if (k + tile.i) % 2 == 0 then 1 else -1
		local over = rng:NextNumber(0.6, 2.4)
		ibeam(ctx, rel(bx, beamY, e * over / 2), l - 1 + over, steel)
		-- погнутый кусок у другого края
		local a = math.rad(rng:NextNumber(25, 55))
		local seg = rng:NextNumber(2, 3.5)
		local dirW = part.CFrame:VectorToWorldSpace(Vector3.new(0, -math.sin(a), -e * math.cos(a)))
		local endW = (rel(bx, beamY, -e * (l / 2 - 0.5))).Position
		local c = endW + dirW * seg / 2
		ibeam(ctx, CFrame.lookAt(c, c + dirW), seg, steel)
	end

	-- подвесной потолок нижнего этажа: часть плиток висит, часть уже отвалилась
	local ceilY = beamY - 1.5
	for _, gx in { -w * 0.3, 0, w * 0.3 } do
		deco(ctx, {
			Name = "TBar",
			Size = Vector3.new(0.15, 0.15, l * rng:NextNumber(0.5, 0.85)),
			CFrame = rel(gx, ceilY, rng:NextNumber(-1, 1) * l * 0.08),
			Color = Color3.fromRGB(190, 190, 186),
			Material = Enum.Material.Metal,
		})
	end
	for _ = 1, rng:NextInteger(3, 6) do
		local tilt = rng:NextNumber() < 0.5
		deco(ctx, {
			Name = "CeilingTile",
			Size = Vector3.new(3.6, 0.2, 3.6),
			CFrame = rel(
				rng:NextNumber(-0.4, 0.4) * w,
				ceilY - 0.2 - (if tilt then rng:NextNumber(0.6, 1.6) else 0),
				rng:NextNumber(-0.4, 0.4) * l
			) * CFrame.Angles(
				math.rad(if tilt then rng:NextNumber(-55, 55) else 0),
				math.rad(rng:NextNumber(-8, 8)),
				math.rad(if tilt then rng:NextNumber(-40, 40) else 0)
			),
			Color = Color3.fromRGB(226, 222, 210),
			Material = Enum.Material.Fabric,
		})
	end
	-- оборванная лампа на проводе
	if rng:NextNumber() < 0.6 then
		local lx, lz = rng:NextNumber(-0.3, 0.3) * w, rng:NextNumber(-0.3, 0.3) * l
		local drop = rng:NextNumber(2, 3.5)
		deco(ctx, {
			Name = "Cable",
			Size = Vector3.new(0.08, drop, 0.08),
			CFrame = rel(lx, ceilY - drop / 2, lz),
			Color = Color3.fromRGB(30, 30, 30),
		})
		local tilt = CFrame.Angles(math.rad(rng:NextNumber(-35, 35)), 0, math.rad(rng:NextNumber(20, 60)))
		local fixture = rel(lx, ceilY - drop, lz) * tilt * CFrame.new(1.2, 0, 0)
		deco(ctx, {
			Name = "Fixture",
			Size = Vector3.new(3, 0.35, 1),
			CFrame = fixture,
			Color = Color3.fromRGB(210, 210, 205),
			Material = Enum.Material.Metal,
		})
		deco(ctx, {
			Name = "Tube",
			Size = Vector3.new(2.6, 0.08, 0.6),
			CFrame = fixture * CFrame.new(0, -0.2, 0),
			Color = Color3.fromRGB(235, 245, 255),
			Material = Enum.Material.Neon,
			Transparency = 0.35,
		})
	end
	-- воздуховод вдоль плитки, конец оторван
	if rng:NextNumber() < 0.5 then
		local dl = l * rng:NextNumber(0.6, 1.05)
		deco(ctx, {
			Name = "Duct",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(dl, 1.3, 1.3),
			CFrame = rel(rng:NextNumber(-0.15, 0.15) * w, beamY + 0.3, (l - dl) / 2 * rng:NextNumber(-1, 1))
				* CFrame.Angles(0, math.rad(90), 0),
			Color = Color3.fromRGB(150, 156, 162),
			Material = Enum.Material.DiamondPlate,
		})
	end
	-- обломанные бетонные зубцы по переднему и заднему краю
	for _, e in { -1, 1 } do
		for _ = 1, math.max(2, math.floor(w / 3.5)) do
			local cw, ch = rng:NextNumber(1.2, 3.2), rng:NextNumber(1, 2.6)
			deco(ctx, {
				Class = "WedgePart",
				Name = "Chunk",
				Size = Vector3.new(cw, ch, rng:NextNumber(0.8, 1.8)),
				CFrame = rel(rng:NextNumber(-0.45, 0.45) * w, bottom - ch / 2 + 0.2, e * (l / 2 - 0.6))
					* CFrame.Angles(
						math.rad(180 + rng:NextNumber(-15, 15)),
						math.rad(if e > 0 then 0 else 180) + math.rad(rng:NextNumber(-25, 25)),
						math.rad(rng:NextNumber(-12, 12))
					),
				Color = concrete:Lerp(dark, rng:NextNumber(0.1, 0.5)),
				Material = Enum.Material.Concrete,
			})
		end
	end
	-- арматура из краёв: прямая или загнутая вниз
	for _, e in { -1, 1 } do
		for _ = 1, rng:NextInteger(2, 4) do
			local rl = rng:NextNumber(1.2, 2.8)
			local rx = rng:NextNumber(-0.45, 0.45) * w
			local ry = -rng:NextNumber(0.3, 1.6)
			local a = math.rad(rng:NextNumber(-15, 40))
			local dirW = part.CFrame:VectorToWorldSpace(Vector3.new(0, -math.sin(a), e * math.cos(a)))
			local startW = rel(rx, ry, e * (l / 2 - 0.3)).Position
			local c = startW + dirW * rl / 2
			deco(ctx, {
				Name = "Rebar",
				Size = Vector3.new(0.16, 0.16, rl),
				CFrame = CFrame.lookAt(c, c + dirW),
				Color = Color3.fromRGB(96, 60, 40),
				Material = Enum.Material.CorrodedMetal,
			})
			if rng:NextNumber() < 0.5 then
				-- загиб: второй кусок вниз
				local tip = startW + dirW * rl
				local d2 = part.CFrame:VectorToWorldSpace(Vector3.new(rng:NextNumber(-0.3, 0.3), -1, e * 0.3)).Unit
				local l2 = rng:NextNumber(0.8, 1.6)
				local c2 = tip + d2 * l2 / 2
				deco(ctx, {
					Name = "Rebar",
					Size = Vector3.new(0.16, 0.16, l2),
					CFrame = CFrame.lookAt(c2, c2 + d2),
					Color = Color3.fromRGB(96, 60, 40),
					Material = Enum.Material.CorrodedMetal,
				})
			end
		end
	end
end

-- позади старта (сюда смотришь, когда обернулся): целый пол холла, торцевая стена с дверями
-- и табличкой EXIT, а у старта обломанный край пола над пропастью
local function schoolBack(ctx: Ctx, p0: number, len: number, pc: number)
	local rng = ctx.rng
	box(ctx, Vector3.new(PIT_X * 2 + 0.4, 1, len), 0, -0.5, pc, {
		Color = Color3.fromRGB(206, 197, 178),
	})
	-- швы плитки пола поперёк
	for k = 1, math.floor(len / 6) do
		box(ctx, Vector3.new(PIT_X * 2, 0.04, 0.12), 0, 0.01, p0 + k * 6, {
			Color = Color3.fromRGB(170, 160, 140),
		})
	end
	-- обломанный край у старта: стенка пропасти уходит вниз, темнея
	local edge = ctx.p1
	for k, c in { Color3.fromRGB(120, 114, 104), Color3.fromRGB(62, 58, 54), Color3.fromRGB(14, 14, 16) } do
		local top, bot = ({ -1, -6, -18 })[k], ({ -6, -18, -95 })[k]
		box(ctx, Vector3.new(PIT_X * 2, top - bot, 1), 0, (top + bot) / 2, edge - 0.5, {
			Color = c,
			Material = Enum.Material.Concrete,
		})
	end
	for _ = 1, math.floor(PIT_X / 2.2) do
		local cw = rng:NextNumber(1.5, 3.5)
		box(ctx, Vector3.new(cw, rng:NextNumber(1, 2.5), rng:NextNumber(1, 2.5)), rng:NextNumber(-PIT_X, PIT_X), -rng:NextNumber(0.8, 1.6), edge + rng:NextNumber(-0.5, 0.6), {
			Color = Color3.fromRGB(135, 128, 116),
			Material = Enum.Material.Concrete,
			Rot = CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), math.rad(rng:NextNumber(-30, 30)), math.rad(rng:NextNumber(-20, 20))),
		})
	end
	-- торцевая стена: двойные двери в спортзал, над ними EXIT и надпись
	box(ctx, Vector3.new(WALL_X * 2 + 4, 28, 2), 0, 12, p0 - 1, { Color = Color3.fromRGB(214, 202, 172) })
	box(ctx, Vector3.new(WALL_X * 2, 1.2, 0.3), 0, 9.6, p0 + 0.1, { Color = Color3.fromRGB(120, 32, 40) })
	for _, dx in { -3.4, 3.4 } do
		if not model(ctx, "ClassDoor", dx, 0, p0 + 0.6, Vector3.new(0, 0, -1)) then
			box(ctx, Vector3.new(6.5, 12, 0.6), dx, 6, p0 + 0.3, {
				Color = Color3.fromRGB(120, 78, 44),
				Material = Enum.Material.Wood,
			})
		end
	end
	box(ctx, Vector3.new(4.4, 1.6, 0.4), 0, 15, p0 + 0.3, { Color = Color3.fromRGB(30, 30, 30) })
	box(ctx, Vector3.new(4, 1.2, 0.45), 0, 15, p0 + 0.35, {
		Color = Color3.fromRGB(255, 60, 50),
		Material = Enum.Material.Neon,
	})
	local banner = box(ctx, Vector3.new(34, 5, 0.2), 0, 20, p0 + 0.2, { Color = Color3.fromRGB(30, 60, 140) })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.PixelsPerStud = 20
	gui.Parent = banner
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 210, 60)
	text.Text = "GO TIGERS!"
	text.Parent = gui
	-- витрина с кубками у стены
	for _, side in { -1, 1 } do
		local cx = side * (WALL_X - 9)
		box(ctx, Vector3.new(8, 7, 2), cx, 4.5, p0 + 1, { Color = Color3.fromRGB(110, 70, 40), Material = Enum.Material.Wood })
		box(ctx, Vector3.new(7.4, 5.6, 0.2), cx, 5, p0 + 2.05, {
			Color = Color3.fromRGB(190, 225, 240),
			Material = Enum.Material.Glass,
			Transparency = 0.5,
		})
		for k = -1, 1 do
			box(ctx, Vector3.new(0.9, 1.6 + (k + 1) * 0.3, 0.9), cx + k * 2.2, 4 + (k + 1) * 0.15, p0 + 1, {
				Color = Color3.fromRGB(240, 190, 50),
				Material = Enum.Material.Foil,
			})
		end
	end
end

local function schoolScene(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	local back = tile.i < 0 -- декор позади старта
	local p0, len, pc = segment(ctx)
	if back then
		schoolBack(ctx, p0, len, pc)
	else
		-- пропасть: стенки темнеют вниз, дно чёрное, сверху несколько слоёв тьмы
		box(ctx, Vector3.new(PIT_X * 2, 1, len), 0, -95, pc, { Color = Color3.fromRGB(0, 0, 0) })
		for k, a in { 0.55, 0.35, 0.15 } do
			box(ctx, Vector3.new(PIT_X * 2, 0.2, len), 0, -10 - k * 11, pc, {
				Name = "Dark",
				Color = Color3.fromRGB(0, 0, 0),
				Transparency = a,
			})
		end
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
		-- край пропасти: обломанный бетон, ниже темнее, внизу чернота (позади старта пол целый)
		local bands = if back then {} else {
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
		for _ = 1, if back then 0 else math.floor(len / 5) do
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
		if not back and rng:NextNumber() < 0.35 then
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

local schoolFloor, hellFloor, roofFloor, portalGlass

local function school(ctx: Ctx)
	local part = ctx.part
	part.Color = if ctx.tile.i % 2 == 0
		then Color3.fromRGB(226, 218, 198)
		else Color3.fromRGB(206, 197, 178)
	part.Material = Enum.Material.SmoothPlastic
	brokenSlab(ctx)
	schoolFloor(ctx)
	schoolScene(ctx)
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
	smoke.Size = 18
	smoke.RiseVelocity = 12
	smoke.Opacity = 0.12
	smoke.Parent = top
end

-- блочный стиль (28.11): горы и вулкан ада из крупных блоков со студами, тёплые цвета
-- (тёмно-красный, коричневый, оранжевый), лава плоским неоном. Раньше это были меши из Blender
-- с реалистичным камнем, на светлом небе они выглядели чёрными дырами.
local HELL_ROCK = {
	Color3.fromRGB(122, 46, 36),
	Color3.fromRGB(140, 62, 42),
	Color3.fromRGB(104, 40, 34),
	Color3.fromRGB(156, 80, 48),
}
local HELL_LAVA = Color3.fromRGB(255, 120, 20)
local BIG_STUDS = "rbxassetid://6348166067"

-- студы на верхней (и, если надо, передней) грани крупного блока: per = stud на одну плитку текстуры
local function bigStuds(part: BasePart, per: number, faces: { Enum.NormalId }?)
	for _, face in faces or { Enum.NormalId.Top } do
		local tex = Instance.new("Texture")
		tex.Texture = BIG_STUDS
		tex.Face = face
		tex.StudsPerTileU = per
		tex.StudsPerTileV = per
		tex.Color3 = part.Color:Lerp(Color3.new(0, 0, 0), 0.45)
		tex.Transparency = 0.3
		tex.Parent = part
	end
end

-- ступенчатая гора: tiers блоков, каждый уже предыдущего, со сдвигом; s = сторона дороги
-- (лава течёт по склону, который смотрит на дорогу)
local function blockMountain(ctx: Ctx, x: number, y: number, p: number, k: number, s: number)
	local rng = ctx.rng
	local tiers = 4
	local h, l, d = 72 * k, 110 * k, 90 * k
	local cy = y
	for i = 1, tiers do
		local f = 1 - (i - 1) / tiers
		local th = h / tiers * rng:NextNumber(0.85, 1.15)
		local w = d * f * rng:NextNumber(0.85, 1.05)
		local ln = l * f * rng:NextNumber(0.85, 1.05)
		local cx = x + rng:NextNumber(-0.08, 0.08) * d
		local cp = p + rng:NextNumber(-0.08, 0.08) * l
		local block = box(ctx, Vector3.new(w, th, ln), cx, cy + th / 2, cp, {
			Color = HELL_ROCK[rng:NextInteger(1, #HELL_ROCK)],
		})
		bigStuds(block, 6 * k)
		-- уступ сбоку, чтобы силуэт не был ровной пирамидой
		if i <= 2 then
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			local bump = box(ctx, Vector3.new(w * 0.55, th * 0.8, ln * 0.3), cx, cy + th * 0.4, cp + side * ln * 0.55, {
				Color = HELL_ROCK[rng:NextInteger(1, #HELL_ROCK)],
			})
			bigStuds(bump, 6 * k)
		end
		-- лава плоской неоновой полосой по склону к дороге
		if i <= 2 and rng:NextNumber() < 0.6 then
			box(ctx, Vector3.new(0.6, th, rng:NextNumber(3, 6) * k), cx - s * (w / 2 + 0.2), cy + th / 2, cp + rng:NextNumber(-0.25, 0.25) * ln, {
				Color = HELL_LAVA,
				Material = Enum.Material.Neon,
			})
		end
		cy += th
	end
end

-- вулкан: ступенчатый конус из блоков, в кратере светится лава, по склону к дороге течёт лава
local function volcano(ctx: Ctx, x: number, p: number)
	local rng = ctx.rng
	local s = if x > 0 then 1 else -1
	local sizes = { 84, 66, 50, 36, 26 }
	local th = 15
	local y = LAVA_Y
	for i, d in sizes do
		local block = box(ctx, Vector3.new(d, th, d), x + rng:NextNumber(-2, 2), y + th / 2, p + rng:NextNumber(-2, 2), {
			Color = Color3.fromRGB(110 - i * 6, 44 - i * 2, 34 - i),
		})
		bigStuds(block, 6)
		-- поток лавы на грани к дороге
		if i <= 4 then
			box(ctx, Vector3.new(0.6, th, 5 - i * 0.6), x - s * (d / 2 + 0.2), y + th / 2, p + (i % 2) * 3 - 1.5, {
				Color = HELL_LAVA,
				Material = Enum.Material.Neon,
			})
		end
		y += th
	end
	-- кратер: кольцо из 4 блоков вокруг лавового озера
	local rim = 26
	for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local size = if o[1] ~= 0 then Vector3.new(5, 5, rim) else Vector3.new(rim, 5, 5)
		bigStuds(box(ctx, size, x + o[1] * (rim / 2 - 2.5), y + 2.5, p + o[2] * (rim / 2 - 2.5), {
			Color = Color3.fromRGB(74, 32, 30),
		}), 4)
	end
	local top = box(ctx, Vector3.new(rim - 10, 1, rim - 10), x, y + 1, p, {
		Color = HELL_LAVA,
		Material = Enum.Material.Neon,
	})
	volcanoFire(top)
end

-- светящаяся трещина из 2-4 изломанных кусков: на верху плитки (face = "top")
-- или на боковой грани столба (face = "x"/"z", то по вертикали)
-- трещина ломаной линией по верху плитки. Каждый кусок проверяем: если конец вышел бы
-- за край (half = полуширина и полудлина верха минус запас), поворачиваем, а не выходим в воздух
local function crack(ctx: Ctx, start: CFrame, n: number, segLen: number, width: number)
	local rng = ctx.rng
	local base = ctx.part.CFrame
	local hx = ctx.part.Size.X / 2 - 0.6
	local hz = ctx.part.Size.Z / 2 - 0.6
	local function inside(cf: CFrame): boolean
		local v = base:PointToObjectSpace(cf.Position)
		return math.abs(v.X) <= hx and math.abs(v.Z) <= hz
	end
	local cf = start
	if not inside(cf) then
		return
	end
	for _ = 1, n do
		local l = segLen * rng:NextNumber(0.6, 1.3)
		local turned: CFrame? = nil
		for _ = 1, 6 do
			local try = cf * CFrame.Angles(0, math.rad(rng:NextNumber(-50, 50)), 0)
			if inside(try * CFrame.new(0, 0, -l)) then
				turned = try
				break
			end
			cf = cf * CFrame.Angles(0, math.rad(rng:NextNumber(60, 180)), 0)
		end
		if not turned then
			return
		end
		cf = turned :: CFrame
		deco(ctx, {
			Name = "Crack",
			Size = Vector3.new(width, 0.06, l),
			CFrame = cf * CFrame.new(0, 0, -l / 2),
			Color = Color3.fromRGB(255, 90, 20),
			Material = Enum.Material.Neon,
		})
		cf = cf * CFrame.new(0, 0, -l)
	end
end

-- адский камень: тёмно-багровая порода с раскалёнными трещинами (не застывшая лава)
-- ад светлый (26.11): столбы тёплого красного камня, верх плиток светлый с яркой кромкой
local HELLSTONE = Color3.fromRGB(150, 62, 46)
local HELLSTONE_DARK = Color3.fromRGB(92, 34, 28)
local HELL_TOP = Color3.fromRGB(236, 206, 172) -- светлый камень верха плитки
-- раскалённая кромка вокруг верха: красная, не жёлтая (жёлтый = действие, 28.11)
local HELL_RIM = Color3.fromRGB(255, 80, 40)

local function hellTile(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	local part = ctx.part
	local t = Config.Track
	local w, l = tile.width, tile.len
	part.Color = HELLSTONE:Lerp(HELLSTONE_DARK, rng:NextNumber(0, 0.25))
	part.Material = Enum.Material.Rock
	-- светлый верх: читается за несколько плиток (столп «светло и читаемо»)
	deco(ctx, {
		Name = "TopCap",
		Size = Vector3.new(w - 0.4, 0.2, l - 0.4),
		CFrame = part.CFrame * CFrame.new(0, t.Thickness / 2 + 0.02, 0),
		Color = HELL_TOP:Lerp(Color3.fromRGB(214, 176, 140), rng:NextNumber(0, 0.4)),
		Material = Enum.Material.Slate,
	})
	-- яркая кромка по краю верха
	for _, e in { { 0, l / 2 - 0.2, w, 0.4 }, { 0, -l / 2 + 0.2, w, 0.4 }, { w / 2 - 0.2, 0, 0.4, l }, { -w / 2 + 0.2, 0, 0.4, l } } do
		deco(ctx, {
			Name = "TopRim",
			Size = Vector3.new(e[3], 0.26, e[4]),
			CFrame = part.CFrame * CFrame.new(e[1], t.Thickness / 2 + 0.03, e[2]),
			Color = HELL_RIM,
			Material = Enum.Material.Neon,
		})
	end
	hellFloor(ctx)
	local top = t.Thickness / 2 + 0.15
	-- трещины по верху: светятся сквозь камень (немного, верх должен оставаться светлым)
	for _ = 1, math.clamp(math.floor(w * l / 200), 1, 3) do
		crack(
			ctx,
			part.CFrame
				* CFrame.new(rng:NextNumber(-0.35, 0.35) * w, top, rng:NextNumber(-0.35, 0.35) * l)
				* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
			rng:NextInteger(2, 4),
			rng:NextNumber(1.5, 3),
			rng:NextNumber(0.15, 0.3)
		)
	end
	-- тело столба уходит в лаву: сверху багровое, к лаве почти чёрное
	local depth = -LAVA_Y + 6
	local bands = { { 0, 0.35, HELLSTONE }, { 0.35, 1, HELLSTONE_DARK } }
	for k, b in bands do
		local h = depth * (b[2] - b[1])
		deco(ctx, {
			Name = "Pillar",
			Size = Vector3.new(w * (0.94 - k * 0.04), h, l * (0.94 - k * 0.04)),
			CFrame = part.CFrame * CFrame.new(0, -t.Thickness / 2 - depth * b[1] - h / 2, 0),
			Color = b[3],
			Material = Enum.Material.Rock,
			CanCollide = true,
		})
	end
	-- рваный край под верхом: торчащие острые куски камня
	for _ = 1, math.floor((w + l) / 5) do
		local alongX = rng:NextNumber() < w / (w + l)
		local ex = if alongX then rng:NextNumber(-0.45, 0.45) * w else (if rng:NextNumber() < 0.5 then -1 else 1) * w * 0.47
		local ez = if alongX then (if rng:NextNumber() < 0.5 then -1 else 1) * l * 0.47 else rng:NextNumber(-0.45, 0.45) * l
		local sz = rng:NextNumber(1.2, 2.6)
		deco(ctx, {
			Class = "WedgePart",
			Name = "Shard",
			Size = Vector3.new(sz, rng:NextNumber(1.5, 3.5), sz),
			CFrame = part.CFrame
				* CFrame.new(ex, -t.Thickness / 2 - 1, ez)
				* CFrame.Angles(math.pi, rng:NextNumber(0, math.pi * 2), 0),
			Color = HELLSTONE_DARK,
			Material = Enum.Material.Rock,
		})
	end
	-- раскалённые жилы по граням столба (видны, когда подбегаешь и в прыжке). Немного:
	-- ярче всего должен быть путь, а не декор
	for _ = 1, rng:NextInteger(1, 2) do
		local face = rng:NextInteger(1, 4)
		-- только на верхнем поясе столба (он шире нижнего): ниже жила висела бы в воздухе
		local fx = if face == 1 then w * 0.47 + 0.05 elseif face == 2 then -w * 0.47 - 0.05 else rng:NextNumber(-0.4, 0.4) * w
		local fz = if face == 3 then l * 0.47 + 0.05 elseif face == 4 then -l * 0.47 - 0.05 else rng:NextNumber(-0.4, 0.4) * l
		local band = depth * 0.35
		local vh = rng:NextNumber(3, math.min(8, band - 1))
		local top0 = rng:NextNumber(0.4, math.max(0.5, band - vh - 0.4))
		deco(ctx, {
			Name = "Vein",
			Size = Vector3.new(0.25, vh, 0.25),
			CFrame = part.CFrame
				* CFrame.new(fx, -t.Thickness / 2 - top0 - vh / 2, fz)
				* CFrame.Angles(0, 0, math.rad(rng:NextNumber(-15, 15))),
			Color = Color3.fromRGB(200, 70, 25),
			Material = Enum.Material.CrackedLava,
		})
	end
	-- у лавы столб раскалён: светящийся пояс
	deco(ctx, {
		Name = "HotBase",
		Size = Vector3.new(w * 0.92, 2, l * 0.92),
		CFrame = part.CFrame * CFrame.new(0, LAVA_Y + 1 + t.Thickness / 2, 0),
		Color = Color3.fromRGB(120, 40, 20),
		Material = Enum.Material.CrackedLava, -- раскалённый камень, а не светящаяся рамка
	})
end

-- позади старта: тропа из осыпающихся столбов уходит назад к скале с огненными воротами
local function hellBack(ctx: Ctx, p0: number, len: number)
	local rng = ctx.rng
	for k = 1, 5 do
		local pp = ctx.p1 - k * len / 6
		local w = rng:NextNumber(12, 20)
		local sink = k * 2.5
		box(ctx, Vector3.new(w, -LAVA_Y + 4 - sink, w), rng:NextNumber(-20, 20), (-sink + LAVA_Y) / 2, pp, {
			Color = HELLSTONE:Lerp(HELLSTONE_DARK, 0.3),
			Material = Enum.Material.Rock,
			Rot = CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), rng:NextNumber(0, 1), math.rad(rng:NextNumber(-6, 6))),
		})
	end
	-- отвесная скала поперёк, в ней ворота, откуда ты пришёл
	local wallP = p0 - 25
	box(ctx, Vector3.new(ROAD * 2 + 700, 220, 50), 0, LAVA_Y + 110, wallP, {
		Color = HELLSTONE_DARK,
		Material = Enum.Material.Rock,
	})
	for _ = 1, 10 do
		box(ctx, Vector3.new(rng:NextNumber(30, 80), rng:NextNumber(40, 120), 30), rng:NextNumber(-300, 300), LAVA_Y + rng:NextNumber(10, 60), wallP + 30, {
			Color = HELLSTONE_DARK:Lerp(HELLSTONE, rng:NextNumber(0, 0.3)),
			Material = Enum.Material.Rock,
			Rot = CFrame.Angles(0, 0, math.rad(rng:NextNumber(-20, 20))),
		})
	end
	local gate = { w = 40, h = 46 }
	box(ctx, Vector3.new(gate.w, gate.h, 2), 0, LAVA_Y + gate.h / 2, wallP + 26, {
		Color = Color3.fromRGB(20, 4, 4),
	})
	for _, sx in { -1, 1 } do
		box(ctx, Vector3.new(4, gate.h + 4, 4), sx * (gate.w / 2 + 2), LAVA_Y + gate.h / 2 + 2, wallP + 27, {
			Color = Color3.fromRGB(255, 80, 20),
			Material = Enum.Material.Neon,
		})
	end
	local lintel = box(ctx, Vector3.new(gate.w + 8, 4, 4), 0, LAVA_Y + gate.h + 4, wallP + 27, {
		Color = Color3.fromRGB(255, 80, 20),
		Material = Enum.Material.Neon,
	})
	local fire = Instance.new("Fire")
	fire.Size = 20
	fire.Heat = 15
	fire.Color = Color3.fromRGB(255, 120, 30)
	fire.SecondaryColor = Color3.fromRGB(200, 30, 10)
	fire.Parent = lintel
end

-- рельеф между дорогой и горами (side = сторона): чтобы лава не была плоской равниной.
-- Скальные плато разной высоты (иногда ступенькой), с огненным водопадом с края,
-- группы базальтовых столбов, застывшие корки на лаве и висящие в воздухе скалы.
-- Ближе ROAD + 16 ничего высокого нет: плиткам и стенам для бега не мешает
local function hellTerrain(ctx: Ctx, s: number, p0: number, len: number)
	local rng = ctx.rng
	local function rock(k: number): Color3
		return Color3.fromRGB(96, 44, 36):Lerp(Color3.fromRGB(140, 70, 52), k)
	end
	-- плато: 0-2 на отрезок
	for _ = 1, rng:NextInteger(0, 2) do
		local w = rng:NextNumber(16, 42)
		local x = s * (ROAD + 18 + w / 2 + rng:NextNumber(0, 70))
		local pp = p0 + rng:NextNumber(0, len)
		local h = rng:NextNumber(6, 34)
		local l = rng:NextNumber(14, 34)
		local yaw = rng:NextNumber(-0.4, 0.4)
		local mesa = box(ctx, Vector3.new(w, h + 6, l), x, LAVA_Y - 6 + (h + 6) / 2, pp, {
			Name = "Mesa",
			Color = rock(rng:NextNumber(0, 0.5)),
			Material = Enum.Material.Basalt,
			Rot = CFrame.Angles(math.rad(rng:NextNumber(-4, 4)), yaw, math.rad(rng:NextNumber(-4, 4))),
		})
		-- всё остальное строим от самого плато (его наклон и поворот), иначе висит в воздухе
		local topCf = mesa.CFrame * CFrame.new(0, (h + 6) / 2, 0)
		-- раскалённая трещина по верху: не длиннее самого верха
		local cw = math.min(w * 0.6, l * 1.2)
		deco(ctx, {
			Name = "MesaCrack",
			Size = Vector3.new(cw, 0.2, 0.6),
			CFrame = topCf * CFrame.new(0, 0.08, 0) * CFrame.Angles(0, rng:NextNumber(-0.25, 0.25), 0),
			Color = Color3.fromRGB(190, 70, 30),
			Material = Enum.Material.CrackedLava, -- не светится: светится только путь и лава
		})
		-- ступенька сверху
		if rng:NextNumber() < 0.45 then
			local h2 = rng:NextNumber(5, 16)
			deco(ctx, {
				Name = "MesaStep",
				Size = Vector3.new(w * 0.55, h2 + 1, l * 0.6),
				CFrame = topCf
					* CFrame.new(rng:NextNumber(-0.15, 0.15) * w, (h2 - 1) / 2, 0)
					* CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0),
				Color = rock(rng:NextNumber(0.2, 0.7)),
				Material = Enum.Material.Basalt,
			})
		end
		-- огненный водопад с края, обращённого к дороге (прижат к грани плато)
		if rng:NextNumber() < 0.4 then
			deco(ctx, {
				Name = "LavaFall",
				Size = Vector3.new(0.4, h + 0.2, rng:NextNumber(2, 5)),
				CFrame = topCf * CFrame.new(-s * (w / 2 + 0.12), -h / 2 - 0.1, rng:NextNumber(-0.3, 0.3) * l),
				Color = Color3.fromRGB(255, 120, 30),
				Material = Enum.Material.Neon,
			})
		end
	end
	-- базальтовые столбы: группа разной высоты
	if rng:NextNumber() < 0.5 then
		local bx = s * rng:NextNumber(ROAD + 20, ROAD + 100)
		local bp = p0 + rng:NextNumber(0, len)
		for _ = 1, rng:NextInteger(3, 7) do
			local ch = rng:NextNumber(6, 30)
			local cw = rng:NextNumber(2.5, 5)
			box(ctx, Vector3.new(cw, ch + 4, cw), bx + rng:NextNumber(-6, 6), LAVA_Y - 4 + (ch + 4) / 2, bp + rng:NextNumber(-6, 6), {
				Name = "Column",
				Color = rock(rng:NextNumber(0, 0.4)),
				Material = Enum.Material.Basalt,
				Rot = CFrame.Angles(0, rng:NextNumber(0, 1.6), math.rad(rng:NextNumber(-5, 5))),
			})
		end
	end
	-- застывшие корки на лаве: тёмные плиты чуть над ней
	for _ = 1, rng:NextInteger(1, 3) do
		local cs = rng:NextNumber(8, 26)
		box(ctx, Vector3.new(cs, 0.6, cs * rng:NextNumber(0.5, 1)), s * rng:NextNumber(ROAD + 14, ROAD + 120), LAVA_Y + 0.4, p0 + rng:NextNumber(0, len), {
			Name = "Crust",
			Color = Color3.fromRGB(34, 16, 14),
			Material = Enum.Material.Slate,
			Rot = CFrame.Angles(0, rng:NextNumber(0, 3.14), 0),
		})
	end
	-- висящая в воздухе скала: камень, снизу острый конец и свечение
	if rng:NextNumber() < 0.2 then
		local fx = s * rng:NextNumber(ROAD + 45, ROAD + 140)
		local fy = rng:NextNumber(18, 55)
		local fp = p0 + rng:NextNumber(0, len)
		local fw = rng:NextNumber(8, 18)
		local spin = rng:NextNumber(0, 3.14)
		box(ctx, Vector3.new(fw, fw * 0.45, fw * 0.8), fx, fy, fp, {
			Name = "FloatRock",
			Color = rock(0.3),
			Material = Enum.Material.Basalt,
			Rot = CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), spin, math.rad(rng:NextNumber(-8, 8))),
		})
		for _, k in { -1, 1 } do
			box(ctx, Vector3.new(fw * 0.4, fw * 0.7, fw * 0.4), fx + k * fw * 0.12, fy - fw * 0.55, fp, {
				Class = "WedgePart",
				Color = rock(0.1),
				Material = Enum.Material.Basalt,
				Rot = CFrame.Angles(math.pi, spin + k * 0.7, 0),
			})
		end
		box(ctx, Vector3.new(fw * 0.5, 0.3, fw * 0.4), fx, fy - fw * 0.23, fp, {
			Color = Color3.fromRGB(190, 70, 30),
			Material = Enum.Material.CrackedLava,
			Rot = CFrame.Angles(0, spin, 0),
		})
	end
end

local function hellScene(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	local p0, len, pc = segment(ctx)
	if tile.i < 0 then
		hellBack(ctx, p0, len)
	end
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
	-- огонь (Fire) дорогой для видеокарты: только на каждой второй плитке
	if tile.i % 2 == 1 then
		local fire = Instance.new("Fire")
		fire.Size = rng:NextNumber(10, 16)
		fire.Heat = 20
		fire.Color = Color3.fromRGB(255, 130, 30)
		fire.SecondaryColor = Color3.fromRGB(200, 30, 10)
		fire.Parent = flame
	end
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

	-- горы по краям (блочные) и чёрные шипы у дороги
	for _, s in { -1, 1 } do
		-- лава под горами, чтобы край лавы не был виден
		box(ctx, Vector3.new(300, 1, len), s * (ROAD + 270), LAVA_Y - 0.6, pc, {
			Color = Color3.fromRGB(255, 70, 0),
			Material = Enum.Material.Neon,
		})
		-- ближний ряд: шаг 70, гора ~110 длиной, так что соседние заходят друг на друга
		for _, mp in cells(p0, len, 70, 0) do
			local k = rng:NextNumber(0.8, 1.25)
			blockMountain(ctx, s * (ROAD + 125 + 35 * k), LAVA_Y - 1, mp, k, s)
		end
		-- дальний ряд выше
		for _, mp in cells(p0, len, 110, 55) do
			local k = rng:NextNumber(1.6, 2.2)
			blockMountain(ctx, s * (ROAD + 225 + 35 * k), LAVA_Y - 1, mp, k, s)
		end
		if tile.i >= 0 then
			hellTerrain(ctx, s, p0, len)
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
		e.LightEmission = 0.4 -- искр мало и они тусклее пути
		e.Rate = 4
		e.Lifetime = NumberRange.new(3, 6)
		e.Speed = NumberRange.new(4, 10)
		e.SpreadAngle = Vector2.new(25, 25)
		e.EmissionDirection = Enum.NormalId.Top
		e.Size = NumberSequence.new(0.5, 0.1)
		e.Parent = ember
	end
end

local function hell(ctx: Ctx)
	hellTile(ctx)
	hellScene(ctx)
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
-- днём дома яркие и сочные
local BUILDING_COLORS = {
	Color3.fromRGB(236, 150, 110),
	Color3.fromRGB(120, 178, 230),
	Color3.fromRGB(246, 214, 140),
	Color3.fromRGB(150, 210, 160),
	Color3.fromRGB(214, 110, 96),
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
			Color = if on then Color3.fromRGB(255, 236, 190) else Color3.fromRGB(120, 170, 214),
			Material = Enum.Material.Glass, -- день: окна отражают небо, не светятся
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
				building(ctx, side, HOUSE_X, 36, h, (a + b) / 2, b - a, 0.1)
				-- высотки дальше, выше крыш домов
				building(ctx, side, HOUSE_X + 50, 40, h2, (a + b) / 2, b - a, 0.1)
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

local TOWER_COLORS = {
	Color3.fromRGB(154, 160, 168),
	Color3.fromRGB(120, 100, 80),
	Color3.fromRGB(70, 74, 82),
}

-- блочный стиль (28.11): дома и щиты на крышах из блоков вместо мешей с кирпичом и бетоном.
-- Плоские яркие цвета (как у фур и машин), студы на фасаде и крыше, окна полосами по этажам.
local HOUSE_COLORS = {
	Color3.fromRGB(240, 112, 92),
	Color3.fromRGB(255, 196, 80),
	Color3.fromRGB(110, 190, 240),
	Color3.fromRGB(130, 206, 120),
	Color3.fromRGB(242, 150, 196),
	Color3.fromRGB(244, 240, 230),
	Color3.fromRGB(176, 140, 236),
}
local WINDOW_COLOR = Color3.fromRGB(160, 216, 252)
local WHITE = Color3.new(1, 1, 1)

-- дом: низ фасада по центру в (x, y, p), фасад смотрит вдоль dir; len вдоль фасада, depth вглубь.
-- Возвращает Model (с атрибутами клетки, чтобы поезд мог его убрать) и высоту крыши
local function blockHouse(ctx: Ctx, x: number, y: number, p: number, dir: Vector3, len: number, depth: number, h: number, color: Color3): (Model, number)
	local rng = ctx.rng
	local m = Instance.new("Model")
	m.Name = "BlockHouse"
	local base = CFrame.lookAt(ctx.origin + Vector3.new(x, y, -p), ctx.origin + Vector3.new(x, y, -p) + dir)
	local function put(size: Vector3, off: Vector3, props): BasePart
		props.Size = size
		props.CFrame = base * CFrame.new(off)
		local part = deco(ctx, props)
		part.Parent = m
		return part
	end
	-- тело (фасад = грань Front, смотрит в -Z локально = вдоль dir)
	local body = put(Vector3.new(len, h, depth), Vector3.new(0, h / 2, depth / 2), { Color = color })
	bigStuds(body, 2, { Enum.NormalId.Front, Enum.NormalId.Top })
	-- карниз светлее
	bigStuds(put(Vector3.new(len + 0.6, 1.4, depth + 0.6), Vector3.new(0, h + 0.7, depth / 2), {
		Color = color:Lerp(WHITE, 0.45),
	}), 2)
	-- окна: полоса на каждом этаже (через 8), простенки поверх делят её на окна
	local floors = math.max(1, math.floor((h - 9) / 8))
	for f = 1, floors do
		put(Vector3.new(len - 3, 3.6, 0.5), Vector3.new(0, f * 8 + 1.6, -0.2), { Color = WINDOW_COLOR })
	end
	for k = -1, 1 do
		put(Vector3.new(1.1, floors * 8, 0.9), Vector3.new(k * len / 4, 5 + floors * 4, -0.4), {
			Color = color:Lerp(Color3.new(0, 0, 0), 0.12),
		})
	end
	-- дверь с яркой рамкой
	local dx = rng:NextNumber(-len / 4, len / 4)
	put(Vector3.new(4.6, 6.6, 0.6), Vector3.new(dx, 3.3, -0.25), { Color = color:Lerp(WHITE, 0.6) })
	put(Vector3.new(3.4, 5.8, 0.7), Vector3.new(dx, 2.9, -0.35), { Color = Color3.fromRGB(70, 60, 90) })
	m.Parent = ctx.part
	return m, h + 1.4
end

-- щит на крыше: светлые ножки и рамка, яркая панель с полосой (как реклама)
local function blockBillboard(ctx: Ctx, x: number, y: number, p: number, dir: Vector3, color: Color3, parent: Instance)
	local base = CFrame.lookAt(ctx.origin + Vector3.new(x, y, -p), ctx.origin + Vector3.new(x, y, -p) + dir)
	local function put(size: Vector3, off: Vector3, props)
		props.Size = size
		props.CFrame = base * CFrame.new(off)
		local part = deco(ctx, props)
		part.Parent = parent
		return part
	end
	for _, sx in { -1, 1 } do
		put(Vector3.new(0.8, 5, 0.8), Vector3.new(sx * 4.5, 2.5, 0.6), { Color = Color3.fromRGB(220, 222, 228) })
	end
	put(Vector3.new(14.4, 7.6, 0.8), Vector3.new(0, 8.6, 0.6), { Color = Color3.fromRGB(250, 250, 245) })
	bigStuds(put(Vector3.new(13, 6.2, 0.9), Vector3.new(0, 8.6, 0.5), { Color = color }), 2, { Enum.NormalId.Front })
	put(Vector3.new(9, 1.3, 1), Vector3.new(-1, 8.2, 0.45), { Color = if color == WHITE then Color3.fromRGB(255, 196, 40) else WHITE })
	put(Vector3.new(2.2, 2.2, 1), Vector3.new(4.6, 9.4, 0.45), { Color = Color3.fromRGB(255, 196, 40) })
end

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
	if not Models.has("Tower") then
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
				local depth = 26
				local h = rng:NextNumber(32, 60)
				local m, roof = blockHouse(
					ctx,
					side * HOUSE_X,
					ASPHALT_Y + 0.5,
					hp,
					Vector3.new(-side, 0, 0),
					30.4,
					depth,
					h,
					HOUSE_COLORS[rng:NextInteger(1, #HOUSE_COLORS)]
				)
				m:SetAttribute("CellP", hp)
				m:SetAttribute("CellHalf", 15)
				if rng:NextNumber() < 0.22 then
					blockBillboard(
						ctx,
						side * (HOUSE_X + depth / 2),
						ASPHALT_Y + 0.5 + roof,
						hp,
						Vector3.new(-side, 0, 0),
						CAR_COLORS[rng:NextInteger(1, #CAR_COLORS)],
						m
					)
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

-- автобусы и фургоны: крыша = сама плитка (на неё прыгаешь), под ней окна по бокам,
-- лобовое или заднее стекло на торцах, кузов с полосой, колёса на асфальте, фары/фонари
-- надпись на грани детали (только у плиток: у декора не видно и лишняя нагрузка)
local function sign(part: BasePart?, face: Enum.NormalId, text: string, color: Color3, font: Enum.Font?)
	if not part then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0.4
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = font or Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
end

---------------------------------------------------------------- фуры
-- Плитки парковки = фуры, по крышам которых бежишь. Длинная плитка: тягач с полуприцепом,
-- короткая: грузовик с будкой. Верх фуры ровный (это сама плитка): кабина «под крышей»
-- у переднего края, с высоким обтекателем вровень с прицепом. Сзади двери с фонарями,
-- по бокам полоса с названием компании. Те же фуры стоят у обочины (lite: меньше деталей).

local SEMI_LIVERY = {
	{ Color3.fromRGB(236, 236, 240), Color3.fromRGB(196, 40, 40) },
	{ Color3.fromRGB(190, 194, 200), Color3.fromRGB(30, 60, 140) },
	{ Color3.fromRGB(176, 40, 36), Color3.fromRGB(245, 240, 230) },
	{ Color3.fromRGB(40, 80, 160), Color3.fromRGB(250, 200, 40) },
	{ Color3.fromRGB(44, 110, 72), Color3.fromRGB(245, 240, 230) },
	{ Color3.fromRGB(240, 190, 40), Color3.fromRGB(40, 40, 44) },
	{ Color3.fromRGB(235, 120, 30), Color3.fromRGB(236, 236, 240) },
}
local SEMI_BRANDS = {
	"ROADKING FREIGHT",
	"BLUE LINE CARGO",
	"FAST HAUL",
	"MEGA MOVERS",
	"CITY EXPRESS",
	"IRONWAY LOGISTICS",
	"FRESH FOODS",
	"PIZZA RUSH",
}

-- фура под крышей шириной w и длиной l (центр x, pc; верх крыши на высоте плиток).
-- dir = 1: кабина впереди по ходу бега (дальний конец), -1: наоборот (декор).
-- solid: кузов и кабина твёрдые (у плиток: недопрыгнул = ударился о двери)
local function semiTruck(ctx: Ctx, x: number, pc: number, w: number, l: number, dir: number, livery, lite: boolean)
	local rng = ctx.rng
	local base, accent = livery[1], livery[2]
	local steel = Color3.fromRGB(70, 72, 78)
	local tyre = Color3.fromRGB(22, 22, 24)
	local chrome = Color3.fromRGB(200, 204, 210)
	local glass = Color3.fromRGB(26, 34, 46)
	local T = Config.Track.Thickness
	local ground = ASPHALT_Y + 0.5
	local floor = -T - 5.2 -- низ кузова
	local back, front = pc - dir * l / 2, pc + dir * l / 2
	local semi = l >= 18
	local CL = if semi then math.min(8, l * 0.32) else math.min(7, l * 0.42)
	local cab0 = front - dir * CL -- где начинается кабина
	local bodyEnd = cab0 - dir * (if semi then 1.2 else 0.3)
	local bodyL = math.abs(bodyEnd - back)
	local bodyC = (bodyEnd + back) / 2
	local solid = not lite
	local function d(name: string, size: Vector3, bx: number, by: number, bp: number, props)
		if lite and (name == "Rib" or name == "Mirror" or name == "Guard" or name == "Leg" or name == "Lock" or name == "Lamp") then
			return nil
		end
		props = props or {}
		props.Name = name
		return box(ctx, size, bx, by, bp, props)
	end
	-- кузов прицепа под крышей (крыша = плитка, она того же цвета)
	d("Body", Vector3.new(w, -T - floor, bodyL), x, (floor - T) / 2, bodyC, { Color = base, CanCollide = solid })
	-- кабина: от низа бампера до крыши; сверху её цвет закрывает край плитки
	local cabBottom = ground + 1.4
	d("Cab", Vector3.new(w - 0.4, -cabBottom, CL), x, cabBottom / 2, front - dir * CL / 2, {
		Color = accent,
		CanCollide = solid,
	})
	d("CabCap", Vector3.new(w + 0.08, T + 0.04, CL + 0.04), x, -T / 2 + 0.01, front - dir * CL / 2, { Color = accent })
	d("CabGap", Vector3.new(w + 0.1, T + 0.06, 0.35), x, -T / 2 + 0.02, cab0, {
		Color = accent:Lerp(Color3.new(0, 0, 0), 0.5),
	})
	-- лобовое стекло, дворники, козырёк с огнями, решётка, фары, бампер
	local fz = front + dir * 0.06
	d("Windshield", Vector3.new(w - 1.4, 3.4, 0.15), x, -T - 0.9, fz, {
		Color = glass,
		Material = Enum.Material.Glass,
		Reflectance = 0.3,
	})
	d("Visor", Vector3.new(w - 0.8, 0.5, 0.6), x, -T + 1, fz + dir * 0.2, { Color = accent:Lerp(Color3.new(0, 0, 0), 0.3) })
	for k = -2, 2 do
		d("Lamp", Vector3.new(0.6, 0.3, 0.2), x + k * 1.3, -T + 1.45, fz + dir * 0.3, {
			Color = Color3.fromRGB(255, 170, 40),
			Material = Enum.Material.Neon,
		})
	end
	d("Grille", Vector3.new(w * 0.5, 2.6, 0.15), x, -T - 4.4, fz, { Color = chrome, Material = Enum.Material.DiamondPlate })
	for _, sx in { -1, 1 } do
		d("Headlight", Vector3.new(1.6, 0.9, 0.15), x + sx * (w / 2 - 1.4), -T - 4.6, fz, {
			Color = Color3.fromRGB(255, 250, 220),
			Material = Enum.Material.Neon,
		})
	end
	d("Bumper", Vector3.new(w + 0.3, 1, 0.8), x, cabBottom + 0.5, fz + dir * 0.3, { Color = steel, Material = Enum.Material.Metal })
	-- двери кабины с окнами и зеркала по бокам
	for _, sx in { -1, 1 } do
		local sxp = x + sx * (w / 2 - 0.13)
		d("CabWindow", Vector3.new(0.12, 2.6, CL * 0.42), sxp, -T - 1, front - dir * CL * 0.3, {
			Color = glass,
			Material = Enum.Material.Glass,
		})
		d("Door", Vector3.new(0.08, 5.6, CL * 0.5), x + sx * (w / 2 - 0.16), -T - 2.6, front - dir * CL * 0.32, {
			Color = accent:Lerp(Color3.new(0, 0, 0), 0.18),
		})
		d("Mirror", Vector3.new(0.4, 2, 0.5), x + sx * (w / 2 + 0.7), -T - 1.4, front - dir * 0.6, { Color = Color3.fromRGB(30, 30, 34) })
		d("MirrorArm", Vector3.new(1, 0.2, 0.2), x + sx * (w / 2 + 0.25), -T - 0.8, front - dir * 0.6, { Color = steel })
	end
	-- рама под кузовом
	d("Chassis", Vector3.new(w - 2.4, 1.1, l - 1), x, floor - 0.55, pc, { Color = Color3.fromRGB(26, 26, 28) })
	-- рёбра по бортам и полоса с названием компании
	for _, sx in { -1, 1 } do
		local fxs = x + sx * (w / 2 + 0.02)
		local p = back + dir * 1.6
		while (bodyEnd - p) * dir > 0.8 do
			d("Rib", Vector3.new(0.06, -floor - 0.6, 0.3), fxs, floor / 2, p, { Color = base:Lerp(Color3.new(0, 0, 0), 0.12) })
			p += dir * 3.2
		end
		local bandL = math.min(bodyL * 0.75, 30)
		local band = d("Band", Vector3.new(0.05, 3.4, bandL), x + sx * (w / 2 + 0.04), -T - 1.2, bodyC, { Color = accent })
		if not lite then
			sign(band, if sx > 0 then Enum.NormalId.Right else Enum.NormalId.Left, SEMI_BRANDS[rng:NextInteger(1, #SEMI_BRANDS)], base)
		end
		-- боковая защита между осями
		d("Guard", Vector3.new(0.15, 0.6, math.max(1, bodyL - 12)), x + sx * (w / 2 - 0.3), floor - 1, bodyC + dir * 2, {
			Color = chrome,
			Material = Enum.Material.Metal,
		})
	end
	-- задние двери, запоры, фонари, отбойник
	local bz = back - dir * 0.06
	d("Doors", Vector3.new(w - 0.6, -floor - 0.8, 0.15), x, floor / 2, bz, { Color = base:Lerp(Color3.new(0, 0, 0), 0.1) })
	d("DoorSplit", Vector3.new(0.15, -floor - 0.8, 0.2), x, floor / 2, bz - dir * 0.05, { Color = steel })
	for k = -2, 2 do
		if k ~= 0 then
			d("Lock", Vector3.new(0.22, -floor - 1.6, 0.25), x + k * w / 6, floor / 2, bz - dir * 0.1, {
				Color = chrome,
				Material = Enum.Material.Metal,
			})
		end
	end
	for _, sx in { -1, 1 } do
		d("TailLight", Vector3.new(1, 1.4, 0.2), x + sx * (w / 2 - 0.9), floor + 1.2, bz - dir * 0.12, {
			Color = Color3.fromRGB(255, 40, 30),
			Material = Enum.Material.Neon,
		})
	end
	d("RearBar", Vector3.new(w - 1, 0.5, 0.5), x, floor - 1.6, back + dir * 0.4, { Color = steel, Material = Enum.Material.Metal })
	-- колёса: у прицепа две оси сзади (сдвоенные), у кабины передняя и ведущая
	local r = 1.6
	local axles = {}
	if semi then
		table.insert(axles, back + dir * 3)
		table.insert(axles, back + dir * 6.4)
		table.insert(axles, cab0 + dir * 1.8)
	else
		table.insert(axles, back + dir * 2.8)
	end
	table.insert(axles, front - dir * 2)
	for _, ap in axles do
		for _, sx in { -1, 1 } do
			d("Wheel", Vector3.new(1.3, r * 2, r * 2), x + sx * (w / 2 - 0.55), ground + r, ap, {
				Shape = Enum.PartType.Cylinder,
				Color = tyre,
			})
			d("Hub", Vector3.new(1.34, r * 0.9, r * 0.9), x + sx * (w / 2 - 0.55), ground + r, ap, {
				Shape = Enum.PartType.Cylinder,
				Color = chrome,
				Material = Enum.Material.Metal,
			})
		end
	end
	-- опоры прицепа перед задними осями (стоянка)
	if semi then
		for _, sx in { -1, 1 } do
			d("Leg", Vector3.new(0.5, floor - 1 - ground, 0.5), x + sx * (w / 2 - 1.6), (floor - 1 + ground) / 2, cab0 - dir * 3.5, {
				Color = steel,
				Material = Enum.Material.Metal,
			})
		end
	end
end

-- плитка парковки: крыша фуры = сама плитка
local function vehicle(ctx: Ctx)
	local tile, rng, part = ctx.tile, ctx.rng, ctx.part
	local livery = SEMI_LIVERY[rng:NextInteger(1, #SEMI_LIVERY)]
	part.Color = livery[1]
	part.Material = Enum.Material.SmoothPlastic
	part.Reflectance = 0.05
	-- крыша светлая при любом цвете фуры (читается издалека), по краю полоса цвета фуры
	deco(ctx, {
		Name = "RoofCap",
		Size = Vector3.new(tile.width - 1.2, 0.02, tile.len - 0.6),
		CFrame = ctx.part.CFrame * CFrame.new(0, Config.Track.Thickness / 2 + 0.01, 0),
		Color = Color3.fromRGB(238, 240, 244),
		Material = Enum.Material.SmoothPlastic,
	})
	roofFloor(ctx, true)
	semiTruck(ctx, tile.x, tile.p0 + tile.len / 2, tile.width, tile.len, 1, livery, false)
end

-- такая же фура, только декор: у обочины и в пробке позади старта.
-- Возвращает длину, чтобы ставить машины встык
local function sideVehicle(ctx: Ctx, x: number, p: number, l: number?): number
	local rng = ctx.rng
	local len = l or (if rng:NextNumber() < 0.6 then rng:NextNumber(20, 28) else rng:NextNumber(12, 16))
	local w = rng:NextNumber(10, 12.5)
	local t = Config.Track
	local livery = SEMI_LIVERY[rng:NextInteger(1, #SEMI_LIVERY)]
	deco(ctx, {
		Name = "SideRoof",
		Size = Vector3.new(w, t.Thickness, len),
		CFrame = at(ctx, x, -t.Thickness / 2, p),
		Color = livery[1],
		Reflectance = 0.05,
	})
	semiTruck(ctx, x, p, w, len, if rng:NextNumber() < 0.5 then 1 else -1, livery, true)
	return len
end

-- позади старта: пробка из машин и поперёк дороги стена домов, на асфальте шлагбаум
local function parkingBack(ctx: Ctx, p0: number)
	local rng = ctx.rng
	-- пробка: машины стоят в рядах
	-- такие же автобусы и фургоны, как плитки
	for lane = -2, 2 do
		local x = lane * 15 + rng:NextNumber(-1, 1)
		local pp = p0 + 6
		while pp < ctx.p1 - 30 do
			local l = if rng:NextNumber() < 0.4 then rng:NextNumber(20, 26) else rng:NextNumber(11, 15)
			if rng:NextNumber() < 0.8 then
				sideVehicle(ctx, x, pp + l / 2, l)
			end
			pp += l + rng:NextNumber(3, 6)
		end
	end
	-- шлагбаум с полосками у старта
	local bp = ctx.p1 - 14
	for k = 0, 15 do
		box(ctx, Vector3.new(5, 1.2, 0.6), -ROAD - 2 + k * 5 + 2.5, ASPHALT_Y + 4.5, bp, {
			Color = if k % 2 == 0 then Color3.fromRGB(230, 40, 30) else Color3.fromRGB(240, 240, 240),
		})
	end
	for _, sx in { -1, 1 } do
		box(ctx, Vector3.new(0.8, 4, 0.8), sx * (ROAD + 2), ASPHALT_Y + 2.5, bp, { Color = Color3.fromRGB(60, 60, 64) })
		local light = box(ctx, Vector3.new(1, 1, 1), sx * (ROAD + 2), ASPHALT_Y + 5.2, bp, {
			Color = Color3.fromRGB(255, 160, 30),
			Material = Enum.Material.Neon,
		})
		local pl = Instance.new("PointLight")
		pl.Range = 16
		pl.Color = Color3.fromRGB(255, 160, 40)
		pl.Parent = light
	end
	-- дома поперёк дороги, фасадом к старту
	if Models.has("Tower") then
		for x = -(HOUSE_X + 75), HOUSE_X + 75, 30 do
			local h = rng:NextNumber(36, 66)
			blockHouse(ctx, x, ASPHALT_Y + 0.5, p0 + 26, Vector3.new(0, 0, -1), 30.4, 26, h, HOUSE_COLORS[rng:NextInteger(1, #HOUSE_COLORS)])
		end
		for x = -(HOUSE_X + 66), HOUSE_X + 66, 44 do
			local k = rng:NextNumber(0.6, 1.05)
			model(ctx, "Tower", x, ASPHALT_Y + 0.5, p0 - 40, Vector3.new(0, 0, -1), {
				size = Vector3.new(37, 169 * k, 37),
				color = TOWER_COLORS[rng:NextInteger(1, #TOWER_COLORS)],
			})
		end
	else
		box(ctx, Vector3.new((HOUSE_X + 90) * 2, 70, 30), 0, ASPHALT_Y + 35, p0 - 15, {
			Color = BUILDING_COLORS[rng:NextInteger(1, #BUILDING_COLORS)],
			Material = Enum.Material.Concrete,
		})
	end
end

local function parkingScene(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	local p0, seg, pc = segment(ctx)
	if tile.i < 0 then
		parkingBack(ctx, p0)
	end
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
	-- ряды машин у обочины: такие же автобусы и фургоны, как те, по которым бежишь.
	-- Встык по отрезку плитки, не на рельсах и не там, где стоит фура для бега
	local rails = railsNear(ctx)
	for _, side in { -1, 1 } do
		if tile.i >= 0 and tile.wallSide ~= side then
			local pp = p0 + rng:NextNumber(0, 3)
			while pp < p0 + seg - 11 do
				local l = math.min(p0 + seg - pp - 1, if rng:NextNumber() < 0.45 then rng:NextNumber(20, 28) else rng:NextNumber(11, 16))
				if l >= 10 and rng:NextNumber() < 0.75 and not nearRail(rails, pp + l / 2, l / 2 + 3) then
					sideVehicle(ctx, side * (ROAD + 24), pp + l / 2, l)
				end
				pp += l + rng:NextNumber(2, 5)
			end
		end
	end
	cityEdge(ctx, p0, seg, pc)
	local side = if tile.i % 2 == 0 then -1 else 1
	if tile.i < 0 then
		return
	elseif tile.i % 7 == 3 then
		railCrossing(ctx, side * (ROAD + 12), p0 + 1)
	elseif tile.i % 4 == 0 then
		trafficLight(ctx, side * (ROAD + 12), p0 + 1)
	elseif tile.i % 2 == 0 then
		lamp(ctx, side * (ROAD + 14), p0 + 1)
	end
end

local function parking(ctx: Ctx)
	vehicle(ctx)
	parkingScene(ctx)
end


---------------------------------------------------------------- детали пола на плитках
-- Всё тонкое и сквозное (CanCollide/CanQuery выключены): бегаешь как по ровной плитке,
-- а глазу есть за что зацепиться. top = верх плитки в её осях.

local function topCF(ctx: Ctx, x: number, z: number, h: number, yaw: number?): CFrame
	return ctx.part.CFrame
		* CFrame.new(x, Config.Track.Thickness / 2 + h / 2 + 0.01, z)
		* CFrame.Angles(0, yaw or 0, 0)
end

-- сколы по переднему и заднему краю: видно, что это обломок пола, и где кончается плитка
local function chippedEdges(ctx: Ctx, color: Color3, mat: Enum.Material)
	local tile, rng = ctx.tile, ctx.rng
	local w, l = tile.width, tile.len
	for _, e in { -1, 1 } do
		local x = -w / 2
		while x < w / 2 - 0.5 do
			local cw = rng:NextNumber(1.2, 3.6)
			local depth = rng:NextNumber(0.35, 1.3)
			local cx = math.min(x + cw / 2, w / 2 - cw / 2)
			deco(ctx, {
				Name = "Chip",
				Size = Vector3.new(cw, 0.06, depth),
				CFrame = topCF(ctx, cx, e * (l / 2 - depth / 2), 0.06),
				Color = color,
				Material = mat,
			})
			x += cw + rng:NextNumber(0.4, 2.5)
		end
	end
end

-- школа: линолеум квадратами, полоса коридора, потёртости, бумажки, книги, банки
function schoolFloor(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	if tile.i < 0 then
		return
	end
	local w, l = tile.width, tile.len
	local grout = Color3.fromRGB(150, 140, 122)
	local step = 4
	-- швы плитки
	local nx = math.floor(w / step)
	for k = 1, nx - 1 do
		deco(ctx, {
			Name = "Seam",
			Size = Vector3.new(0.1, 0.03, l - 0.6),
			CFrame = topCF(ctx, -w / 2 + k * (w / nx), 0, 0.03),
			Color = grout,
		})
	end
	local nz = math.floor(l / step)
	for k = 1, nz - 1 do
		deco(ctx, {
			Name = "Seam",
			Size = Vector3.new(w - 0.6, 0.03, 0.1),
			CFrame = topCF(ctx, 0, -l / 2 + k * (l / nz), 0.03),
			Color = grout,
		})
	end
	-- цветные квадраты, как в школьном коридоре (шахматкой по краю полосы)
	local cw, cl = w / nx, l / nz
	local accent = if rng:NextNumber() < 0.5
		then Color3.fromRGB(120, 32, 40)
		else Color3.fromRGB(40, 70, 130)
	for _ = 1, rng:NextInteger(2, 5) do
		local ix, iz = rng:NextInteger(0, nx - 1), rng:NextInteger(0, nz - 1)
		deco(ctx, {
			Name = "AccentTile",
			Size = Vector3.new(cw - 0.25, 0.025, cl - 0.25),
			CFrame = topCF(ctx, -w / 2 + (ix + 0.5) * cw, -l / 2 + (iz + 0.5) * cl, 0.025),
			Color = accent:Lerp(Color3.fromRGB(200, 190, 170), 0.15),
		})
	end
	-- полоса коридора вдоль плитки
	if rng:NextNumber() < 0.6 then
		local sx = rng:NextNumber(-0.3, 0.3) * w
		deco(ctx, {
			Name = "HallStripe",
			Size = Vector3.new(0.9, 0.035, l - 0.4),
			CFrame = topCF(ctx, sx, 0, 0.035),
			Color = accent,
		})
		deco(ctx, {
			Name = "HallStripe",
			Size = Vector3.new(0.3, 0.035, l - 0.4),
			CFrame = topCF(ctx, sx + 1.1, 0, 0.035),
			Color = Color3.fromRGB(235, 190, 60),
		})
	end
	-- потёртости от кроссовок
	for _ = 1, rng:NextInteger(2, 5) do
		deco(ctx, {
			Name = "Scuff",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.02, rng:NextNumber(0.8, 2), rng:NextNumber(0.4, 1)),
			CFrame = topCF(ctx, rng:NextNumber(-0.4, 0.4) * w, rng:NextNumber(-0.4, 0.4) * l, 0.02)
				* CFrame.Angles(0, rng:NextNumber(0, 3.14), math.rad(90)),
			Color = Color3.fromRGB(95, 88, 80),
			Transparency = 0.5,
		})
	end
	-- мусор после обвала: листы бумаги, тетради, банка, карандаш
	for _ = 1, rng:NextInteger(2, 6) do
		local x, z = rng:NextNumber(-0.42, 0.42) * w, rng:NextNumber(-0.42, 0.42) * l
		local kind = rng:NextInteger(1, 6)
		if kind <= 3 then
			deco(ctx, {
				Name = "Paper",
				Size = Vector3.new(0.85, 0.02, 1.1),
				CFrame = topCF(ctx, x, z, 0.02, rng:NextNumber(0, 6.28)),
				Color = if kind == 3 then Color3.fromRGB(250, 236, 140) else Color3.fromRGB(245, 245, 240),
			})
		elseif kind == 4 then
			deco(ctx, {
				Name = "Book",
				Size = Vector3.new(1.1, 0.22, 0.8),
				CFrame = topCF(ctx, x, z, 0.22, rng:NextNumber(0, 6.28)),
				Color = POSTER_COLORS[rng:NextInteger(1, #POSTER_COLORS)],
			})
		elseif kind == 5 then
			deco(ctx, {
				Name = "Can",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.7, 0.32, 0.32),
				CFrame = topCF(ctx, x, z, 0.32, rng:NextNumber(0, 6.28)) * CFrame.new(0, 0, 0),
				Color = Color3.fromRGB(200, 40, 40),
				Material = Enum.Material.Metal,
			})
		else
			deco(ctx, {
				Name = "Pencil",
				Size = Vector3.new(0.08, 0.08, 1),
				CFrame = topCF(ctx, x, z, 0.08, rng:NextNumber(0, 6.28)),
				Color = Color3.fromRGB(250, 200, 40),
			})
		end
	end
	-- решётка вентиляции в полу
	if rng:NextNumber() < 0.35 then
		deco(ctx, {
			Name = "FloorGrate",
			Size = Vector3.new(2.2, 0.04, 2.2),
			CFrame = topCF(ctx, rng:NextNumber(-0.3, 0.3) * w, rng:NextNumber(-0.3, 0.3) * l, 0.04),
			Color = Color3.fromRGB(90, 92, 96),
			Material = Enum.Material.DiamondPlate,
		})
	end
	-- трещины от удара по краям (тёмные ломаные линии)
	for _ = 1, rng:NextInteger(1, 3) do
		local e = if rng:NextNumber() < 0.5 then -1 else 1
		local cf = topCF(ctx, rng:NextNumber(-0.4, 0.4) * w, e * (l / 2 - 0.4), 0.02)
			* CFrame.Angles(0, rng:NextNumber(-0.6, 0.6) + (if e > 0 then math.pi else 0), 0)
		for _ = 1, rng:NextInteger(2, 3) do
			local seg = rng:NextNumber(1, 2.2)
			cf = cf * CFrame.new(0, 0, -seg / 2)
			deco(ctx, {
				Name = "FloorCrack",
				Size = Vector3.new(0.12, 0.02, seg),
				CFrame = cf,
				Color = Color3.fromRGB(70, 64, 58),
			})
			cf = cf * CFrame.new(0, 0, -seg / 2) * CFrame.Angles(0, rng:NextNumber(-0.7, 0.7), 0)
		end
	end
	chippedEdges(ctx, Color3.fromRGB(128, 124, 116), Enum.Material.Concrete)
end

-- ад: плиты камня разного оттенка, пепел, мелкие камни, серные кристаллы
function hellFloor(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	if tile.i < 0 then
		return
	end
	local w, l = tile.width, tile.len
	for _ = 1, math.clamp(math.floor(w * l / 70), 3, 9) do
		local sw, sl = rng:NextNumber(2.5, 6), rng:NextNumber(2.5, 6)
		deco(ctx, {
			Name = "StoneSlab",
			Size = Vector3.new(sw, 0.08, sl),
			CFrame = topCF(ctx, rng:NextNumber(-0.5, 0.5) * (w - sw), rng:NextNumber(-0.5, 0.5) * (l - sl), 0.3, rng:NextNumber(-0.4, 0.4)),
			Color = HELL_TOP:Lerp(Color3.fromRGB(190, 140, 110), rng:NextNumber(0.2, 0.7)),
			Material = Enum.Material.Rock,
		})
	end
	for _ = 1, rng:NextInteger(1, 3) do
		deco(ctx, {
			Name = "Ash",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.03, rng:NextNumber(2, 4.5), rng:NextNumber(2, 4.5)),
			CFrame = topCF(ctx, rng:NextNumber(-0.35, 0.35) * w, rng:NextNumber(-0.35, 0.35) * l, 0.03) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(38, 32, 30),
			Material = Enum.Material.Slate,
			Transparency = 0.25,
		})
	end
	for _ = 1, rng:NextInteger(4, 9) do
		local r = rng:NextNumber(0.25, 0.7)
		deco(ctx, {
			Name = "Pebble",
			Size = Vector3.new(r * 1.4, r * 0.6, r),
			CFrame = topCF(ctx, rng:NextNumber(-0.45, 0.45) * w, rng:NextNumber(-0.45, 0.45) * l, r * 0.6, rng:NextNumber(0, 6.28)),
			Color = HELLSTONE_DARK:Lerp(Color3.fromRGB(20, 10, 10), rng:NextNumber(0, 0.6)),
			Material = Enum.Material.Basalt,
		})
	end
	if rng:NextNumber() < 0.4 then
		local cx, cz = rng:NextNumber(-0.35, 0.35) * w, rng:NextNumber(-0.35, 0.35) * l
		for _ = 1, rng:NextInteger(2, 4) do
			local h = rng:NextNumber(0.4, 0.9)
			deco(ctx, {
				Name = "Sulfur",
				Class = "WedgePart",
				Size = Vector3.new(0.3, h, 0.3),
				CFrame = topCF(ctx, cx + rng:NextNumber(-0.6, 0.6), cz + rng:NextNumber(-0.6, 0.6), h, rng:NextNumber(0, 6.28)),
				Color = Color3.fromRGB(230, 200, 60),
				Material = Enum.Material.Glass,
			})
		end
	end
	chippedEdges(ctx, HELLSTONE_DARK, Enum.Material.Rock)
end

-- крыша автобуса/фургона: швы панелей, ржавые подтёки, листья, лужа
function roofFloor(ctx: Ctx, bus: boolean)
	local tile, rng = ctx.tile, ctx.rng
	local w, l = tile.width, tile.len
	local seam = Color3.fromRGB(176, 182, 192) -- стыки по светлой крыше
	local step = if bus then 3.2 else 2
	local n = math.floor(l / step)
	for k = 1, n - 1 do
		deco(ctx, {
			Name = "RoofSeam",
			Size = Vector3.new(w - 1.2, 0.03, if bus then 0.12 else 0.3),
			CFrame = topCF(ctx, 0, -l / 2 + k * (l / n), 0.03),
			Color = seam,
			Material = if bus then Enum.Material.SmoothPlastic else Enum.Material.Metal,
		})
	end
	for _ = 1, rng:NextInteger(1, 3) do
		deco(ctx, {
			Name = "Rust",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.03, rng:NextNumber(1, 2.5), rng:NextNumber(0.6, 1.4)),
			CFrame = topCF(ctx, rng:NextNumber(-0.4, 0.4) * w, rng:NextNumber(-0.4, 0.4) * l, 0.03) * CFrame.Angles(0, rng:NextNumber(0, 3.14), math.rad(90)),
			Color = Color3.fromRGB(130, 80, 50),
			Transparency = 0.45,
		})
	end
	for _ = 1, rng:NextInteger(0, 4) do
		deco(ctx, {
			Name = "Leaf",
			Size = Vector3.new(0.5, 0.02, 0.35),
			CFrame = topCF(ctx, rng:NextNumber(-0.45, 0.45) * w, rng:NextNumber(-0.45, 0.45) * l, 0.02, rng:NextNumber(0, 6.28)),
			Color = Color3.fromRGB(170 + rng:NextInteger(0, 60), 110, 40),
		})
	end
	if rng:NextNumber() < 0.35 then
		deco(ctx, {
			Name = "Puddle",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.02, rng:NextNumber(1.5, 3), rng:NextNumber(2, 4)),
			CFrame = topCF(ctx, rng:NextNumber(-0.3, 0.3) * w, rng:NextNumber(-0.3, 0.3) * l, 0.02) * CFrame.Angles(0, rng:NextNumber(0, 3.14), math.rad(90)),
			Color = Color3.fromRGB(60, 70, 85),
			Material = Enum.Material.Glass,
			Reflectance = 0.4,
			Transparency = 0.2,
		})
	end
end

---------------------------------------------------------------- портал

local LOC_COLORS = {
	School = Color3.fromRGB(120, 200, 255),
	Hell = Color3.fromRGB(255, 110, 40),
	Parking = Color3.fromRGB(255, 220, 90),
	Forest = Color3.fromRGB(120, 230, 110),
	Cave = Color3.fromRGB(175, 130, 255),
}

-- Портал: тяжёлая стальная рама поперёк дороги, в ней толстое стекло с переливом
-- (ForceField за стеклом даёт живую рябь цвета новой локации). Надписей нет: что за ним,
-- видно сквозь стекло. Стекло разбивают ударом (клиент Scenery рисует осколки).
local GLASS_W, GLASS_H = 58, 27

-- Проход перед порталом (28.11, вместо завесы во весь мир): за ~95 stud до стекла дорога входит
-- в проход из декора текущей локации (ад: скалы, лес: стволы и кроны, парковка: дома и эстакада,
-- школа: коридор с дверями, пещера: свод). Проход закрывает горизонт с боков и сверху, портал
-- стоит на выходе, вокруг рамы глухая стена. Новой локации за порталом у клиента пока нет вовсе
-- (её прячет PortalReveal до удара по стеклу), поэтому завеса не нужна.
-- Детали называются Passage*: клиент их не прячет (это ещё старый мир).
local PASS_LEN = 95 -- длина прохода до стекла
local PASS_X = 62 -- внутренняя стена прохода (дорога гуляет до ±53)
local PASS_TOP = 40 -- потолок
local PASS_BOTTOM = -70

type PassStyle = { wall: { Color3 }, ceil: Color3, glow: Color3?, mat: Enum.Material? }
local PASS: { [string]: PassStyle } = {
	Hell = { wall = HELL_ROCK, ceil = Color3.fromRGB(110, 44, 34), glow = HELL_LAVA },
	Forest = {
		wall = { Color3.fromRGB(130, 90, 56), Color3.fromRGB(112, 78, 48), Color3.fromRGB(146, 102, 62) },
		ceil = Color3.fromRGB(84, 156, 66),
	},
	Parking = {
		wall = { Color3.fromRGB(240, 112, 92), Color3.fromRGB(110, 190, 240), Color3.fromRGB(130, 206, 120), Color3.fromRGB(242, 150, 196) },
		ceil = Color3.fromRGB(178, 180, 188),
	},
	School = {
		wall = { Color3.fromRGB(236, 232, 222), Color3.fromRGB(226, 222, 210) },
		ceil = Color3.fromRGB(244, 244, 246),
		glow = Color3.fromRGB(255, 255, 250),
	},
	Cave = {
		wall = { Color3.fromRGB(128, 112, 146), Color3.fromRGB(112, 98, 130), Color3.fromRGB(140, 124, 158) },
		ceil = Color3.fromRGB(104, 90, 122),
		glow = Color3.fromRGB(190, 150, 255),
	},
}

local function portalPassage(ctx: Ctx, p: number, gx: number)
	local rng = ctx.rng
	local prev = ctx.folder:FindFirstChild("Tile" .. (ctx.tile.i - 1))
	local loc = (prev and prev:GetAttribute("Loc")) or ctx.tile.loc
	local st = PASS[loc] or PASS.School
	local p0 = p - PASS_LEN
	local function part(name: string, size: Vector3, x: number, y: number, pp: number, color: Color3, mat: Enum.Material?)
		local b = box(ctx, size, x, y, pp, { Name = name, Color = color, Material = mat or Enum.Material.SmoothPlastic })
		return b
	end
	-- стены: блоки разной толщины и высоты (ступеньками), со студами на лицевой стороне
	local seg = 12
	local n = math.ceil(PASS_LEN / seg)
	for _, sx in { -1, 1 } do
		for k = 0, n - 1 do
			local pc = p0 + seg * (k + 0.5)
			local depth = rng:NextNumber(8, 14)
			local inner = PASS_X + rng:NextNumber(-3, 2)
			local top = PASS_TOP + rng:NextNumber(0, 10)
			local h = top - PASS_BOTTOM
			local w = part(
				"PassageWall",
				Vector3.new(depth, h, seg + 0.2),
				sx * (inner + depth / 2),
				PASS_BOTTOM + h / 2,
				pc,
				st.wall[rng:NextInteger(1, #st.wall)]
			)
			bigStuds(w, 4, { if sx > 0 then Enum.NormalId.Left else Enum.NormalId.Right })
			if loc == "School" or loc == "Parking" then
				-- двери коридора / окна домов полосами на уровне дороги
				part(
					"PassageDoor",
					Vector3.new(0.2, if loc == "School" then 8 else 3, seg * 0.45),
					sx * (inner - 0.1),
					if loc == "School" then 4 else 12,
					pc,
					if loc == "School" then Color3.fromRGB(70, 120, 200) else Color3.fromRGB(150, 220, 255)
				)
			elseif loc == "Forest" then
				-- стволы перед стеной
				part("PassageTrunk", Vector3.new(3, 60, 3), sx * (inner - 1.6), 10, pc + rng:NextNumber(-3, 3), Color3.fromRGB(120, 82, 50))
			end
			if st.glow and loc ~= "School" and rng:NextNumber() < 0.5 then
				-- светящиеся трещины (ад: лава, пещера: кристаллы)
				part(
					"PassageGlow",
					Vector3.new(0.3, rng:NextNumber(6, 16), 0.6),
					sx * (inner - 0.05),
					rng:NextNumber(0, 24),
					pc + rng:NextNumber(-4, 4),
					st.glow,
					Enum.Material.Neon
				)
			end
		end
	end
	-- потолок: плиты поперёк, внизу рёбра; в лесу кроны кубами, в школе лампы полосами
	for k = 0, n - 1 do
		local pc = p0 + seg * (k + 0.5)
		local slab = part(
			"PassageCeil",
			Vector3.new(PASS_X * 2 + 24, 8, seg + 0.2),
			0,
			PASS_TOP + 4 + rng:NextNumber(0, 3),
			pc,
			st.ceil
		)
		bigStuds(slab, 4, { Enum.NormalId.Bottom })
		if loc == "Forest" then
			for _ = 1, 3 do
				part(
					"PassageLeaves",
					Vector3.new(rng:NextNumber(8, 16), rng:NextNumber(4, 8), rng:NextNumber(6, 12)),
					rng:NextNumber(-PASS_X, PASS_X),
					PASS_TOP - rng:NextNumber(0, 3),
					pc,
					Color3.fromRGB(96, 170, 72)
				)
			end
		elseif loc == "School" then
			part("PassageLamp", Vector3.new(30, 0.3, 2), 0, PASS_TOP - 0.2, pc, st.glow :: Color3, Enum.Material.Neon)
		elseif k % 2 == 0 then
			part("PassageRib", Vector3.new(PASS_X * 2, 3, 3), 0, PASS_TOP - 1.4, pc, st.ceil:Lerp(Color3.new(0, 0, 0), 0.15))
		end
	end
	-- вход: толстая арка, чтобы проход читался как ворота, а не обрыв мира
	for _, sx in { -1, 1 } do
		part("PassageArch", Vector3.new(16, PASS_TOP + 30 - PASS_BOTTOM, 6), sx * (PASS_X + 6), (PASS_TOP + 30 + PASS_BOTTOM) / 2, p0, st.wall[1])
	end
	part("PassageArch", Vector3.new(PASS_X * 2 + 28, 14, 6), 0, PASS_TOP + 7, p0, st.wall[1])
	-- глухая стена вокруг рамы на выходе (за рамой, в плоскости стекла + 2)
	local hw = GLASS_W / 2 + 3.3
	local holeTop = GLASS_H + 3
	local wallC = st.wall[1]:Lerp(Color3.new(0, 0, 0), 0.1)
	local pieces = {
		{ x0 = -PASS_X - 16, x1 = gx - hw, y0 = PASS_BOTTOM, y1 = PASS_TOP + 8 },
		{ x0 = gx + hw, x1 = PASS_X + 16, y0 = PASS_BOTTOM, y1 = PASS_TOP + 8 },
		{ x0 = gx - hw, x1 = gx + hw, y0 = holeTop, y1 = PASS_TOP + 8 },
		{ x0 = gx - hw, x1 = gx + hw, y0 = PASS_BOTTOM, y1 = -1.5 },
	}
	for _, q in pieces do
		if q.x1 - q.x0 > 0.5 then
			local b = part(
				"PassageEnd",
				Vector3.new(q.x1 - q.x0, q.y1 - q.y0, 2),
				(q.x0 + q.x1) / 2,
				(q.y0 + q.y1) / 2,
				p + 2,
				wallC
			)
			bigStuds(b, 4, { Enum.NormalId.Back })
		end
	end
end

function portalGlass(ctx: Ctx)
	local tile = ctx.tile
	local p = tile.p0 + 2
	local color = LOC_COLORS[tile.loc] or Color3.new(1, 1, 1)
	local gx = tile.x
	local steel = Color3.fromRGB(46, 48, 54)
	local steelLight = Color3.fromRGB(92, 96, 104)
	local yc = GLASS_H / 2
	local glass = box(ctx, Vector3.new(GLASS_W, GLASS_H, 0.6), gx, yc, p, {
		Name = "PortalGlass",
		Color = Color3.fromRGB(200, 225, 240):Lerp(color, 0.35),
		Material = Enum.Material.Glass,
		Transparency = 0.2, -- мутное: что за ним, почти не видно
		Reflectance = 0.2,
	})
	glass:SetAttribute("P", p)
	glass:SetAttribute("W", GLASS_W)
	glass:SetAttribute("H", GLASS_H)
	-- живая рябь за стеклом (цвет новой локации)
	local film = Instance.new("Part")
	film.Name = "Film"
	film.Anchored = true
	film.CanCollide = false
	film.CanQuery = false
	film.CanTouch = false
	film.CastShadow = false
	film.Material = Enum.Material.ForceField
	film.Color = color
	film.Transparency = 0
	film.Size = Vector3.new(GLASS_W - 0.4, GLASS_H - 0.4, 0.2)
	film.CFrame = glass.CFrame * CFrame.new(0, 0, -0.5)
	film.Parent = glass
	-- матовый слой за стеклом: дальше стекла почти ничего не видно (разбивается вместе с ним)
	local frost = film:Clone()
	frost.Name = "Frost"
	frost.Material = Enum.Material.SmoothPlastic
	-- светится цветом новой локации (вихрь поверх рисует клиент, Scenery): картинки мира за
	-- стеклом нет
	frost.Color = Color3.fromRGB(232, 237, 242):Lerp(color, 0.5)
	frost.Transparency = 0 -- непрозрачный: рябь перед полупрозрачным слоем делает в нём дыру
	frost.CFrame = glass.CFrame * CFrame.new(0, 0, -0.8)
	frost.Parent = glass
	-- блики наискосок: так глаз сразу читает «стекло»
	for k, d in { { -14, 2.2 }, { -10, 0.9 }, { 12, 1.6 }, { 16, 0.6 } } do
		local glint = Instance.new("Part")
		glint.Name = "Glint"
		glint.Anchored = true
		glint.CanCollide = false
		glint.CanQuery = false
		glint.CanTouch = false
		glint.CastShadow = false
		glint.Material = Enum.Material.SmoothPlastic
		glint.Color = Color3.new(1, 1, 1)
		glint.Transparency = if k % 2 == 0 then 0.75 else 0.55
		glint.Size = Vector3.new(d[2], GLASS_H * 1.1, 0.05)
		glint.CFrame = glass.CFrame * CFrame.new(d[1], 0, 0.36) * CFrame.Angles(0, 0, math.rad(-30))
		glint.Parent = glass
	end
	-- блёстки, плывущие по стеклу
	local att = Instance.new("Attachment")
	att.Parent = glass
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Name = "Sparkle"
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Shape = Enum.ParticleEmitterShape.Box
	sparkle.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	sparkle.Rate = 18
	sparkle.Lifetime = NumberRange.new(1.2, 2.4)
	sparkle.Speed = NumberRange.new(0.5, 2)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkle.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	sparkle.LightEmission = 1
	sparkle.Parent = glass
	-- эмиттер берёт форму от детали: шлём частицы по всей плоскости стекла
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Back
	light.Color = color
	light.Brightness = 1.2
	light.Range = 18
	light.Angle = 80
	light.Parent = glass

	-- рама: две колонны, балка сверху, укосины по углам, внутренний профиль вокруг стекла
	local hw = GLASS_W / 2
	for _, side in { -1, 1 } do
		local cx = gx + side * (hw + 1.6)
		box(ctx, Vector3.new(3.2, GLASS_H + 3.5, 3.2), cx, (GLASS_H + 3.5) / 2 - 1.5, p, {
			Name = "PortalPillar",
			Color = steel,
			Material = Enum.Material.Metal,
		})
		-- обода колонны и болты
		for k = 0, 4 do
			local y = 1 + k * (GLASS_H / 4)
			box(ctx, Vector3.new(3.6, 0.6, 3.6), cx, y, p, {
				Name = "PillarBand",
				Color = steelLight,
				Material = Enum.Material.DiamondPlate,
			})
		end
		-- жёлто-чёрные полосы внизу колонны (стройка, опасно)
		for k = 0, 3 do
			box(ctx, Vector3.new(3.25, 0.9, 3.25), cx, -0.8 + k * 0.9 + 0.45, p, {
				Name = "PillarStripe",
				Color = if k % 2 == 0 then Color3.fromRGB(240, 190, 30) else Color3.fromRGB(25, 25, 28),
			})
		end
		-- укосина в верхнем углу
		box(ctx, Vector3.new(1.2, 6, 1.2), gx + side * (hw - 2), GLASS_H - 2, p - 0.9, {
			Name = "Brace",
			Color = steelLight,
			Material = Enum.Material.Metal,
			Rot = CFrame.Angles(0, 0, side * math.rad(45)),
		})
		-- профиль у стекла по бокам
		box(ctx, Vector3.new(0.6, GLASS_H, 1.4), gx + side * (hw + 0.3), yc, p, {
			Name = "GlassFrame",
			Color = steelLight,
			Material = Enum.Material.Metal,
		})
		-- маячок на колонне светит цветом новой локации
		local beacon = box(ctx, Vector3.new(1.4, 1.1, 1.4), cx, GLASS_H + 2.8, p, {
			Name = "Beacon",
			Shape = Enum.PartType.Cylinder,
			Rot = CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
			Material = Enum.Material.Neon,
		})
		local bl = Instance.new("PointLight")
		bl.Color = color
		bl.Range = 22
		bl.Brightness = 2
		bl.Parent = beacon
	end
	box(ctx, Vector3.new(GLASS_W + 7.6, 3, 3.4), gx, GLASS_H + 1.2, p, {
		Name = "PortalBeam",
		Color = steel,
		Material = Enum.Material.Metal,
	})
	box(ctx, Vector3.new(GLASS_W + 7.8, 0.5, 3.6), gx, GLASS_H + 2.75, p, {
		Name = "BeamTop",
		Color = steelLight,
		Material = Enum.Material.DiamondPlate,
	})
	box(ctx, Vector3.new(GLASS_W, 0.6, 1.4), gx, GLASS_H - 0.3, p, {
		Name = "GlassFrame",
		Color = steelLight,
		Material = Enum.Material.Metal,
	})
	portalPassage(ctx, p, gx)
	-- провода свисают с балки
	local rng = ctx.rng
	for _ = 1, 4 do
		local cx = gx + rng:NextNumber(-hw + 4, hw - 4)
		local drop = rng:NextNumber(1.5, 4)
		box(ctx, Vector3.new(0.12, drop, 0.12), cx, GLASS_H - 0.3 - drop / 2, p + 1.6, {
			Name = "Cable",
			Color = Color3.fromRGB(20, 20, 22),
		})
	end
end

---------------------------------------------------------------- стена для бега у пропасти

-- лицо стены (сторона, по которой бежишь) стоит ровно на tile.wallX.
-- Стена начинается у края плитки и заходит на следующую плитку, чтобы с неё было куда сойти.
local WALL_BOTTOM, WALL_TOP = -14, 16

-- Парковка: стена для бега = борт фуры. Полуприцеп с рёбрами и надписью на борту,
-- задние двери и фонари у начала, сдвоенные колёса, опоры, впереди тягач с кабиной.
-- main = твёрдая стена (её лицо на fx), остальное декор за ней.
local TRAILER_LIVERY = {
	{ Color3.fromRGB(236, 236, 240), Color3.fromRGB(196, 40, 40) },
	{ Color3.fromRGB(190, 194, 200), Color3.fromRGB(30, 60, 140) },
	{ Color3.fromRGB(176, 40, 36), Color3.fromRGB(245, 240, 230) },
	{ Color3.fromRGB(40, 80, 160), Color3.fromRGB(250, 200, 40) },
	{ Color3.fromRGB(44, 110, 72), Color3.fromRGB(245, 240, 230) },
}
local FREIGHT = { "ROADKING FREIGHT", "BLUE LINE CARGO", "FAST HAUL", "MEGA MOVERS", "CITY EXPRESS", "IRONWAY LOGISTICS" }

local function truckTrailer(ctx: Ctx, main: BasePart, side: number, fx: number, wp0: number, wp1: number)
	local rng = ctx.rng
	local len, pc = wp1 - wp0, (wp0 + wp1) / 2
	local D = 8.6 -- ширина прицепа (вглубь от лица стены)
	local bottom, top = ASPHALT_Y + 4.6, 8.5
	local H = top - bottom
	local mid = (top + bottom) / 2
	local cx = fx + side * D / 2
	local ground = ASPHALT_Y + 0.5
	local livery = TRAILER_LIVERY[rng:NextInteger(1, #TRAILER_LIVERY)]
	local base, accent = livery[1], livery[2]
	local ribC = base:Lerp(Color3.new(0, 0, 0), 0.12)
	local steel = Color3.fromRGB(70, 72, 78)
	local tyre = Color3.fromRGB(20, 20, 22)
	local chrome = Color3.fromRGB(200, 204, 210)
	-- лицо дорожки: насколько впереди лица стены (к дороге)
	local function face(k: number): number
		return fx - side * k
	end
	main.Size = Vector3.new(2, H, len)
	main.CFrame = at(ctx, fx + side, mid, pc)
	main.Color = base
	main.Material = Enum.Material.SmoothPlastic
	-- кузов и крыша
	box(ctx, Vector3.new(D - 0.1, H, len), fx + side * (D / 2 + 0.08), mid, pc, { Color = base })
	box(ctx, Vector3.new(D + 0.2, 0.3, len + 0.2), cx, top + 0.15, pc, { Color = chrome, Material = Enum.Material.Metal })
	-- рёбра борта, верхняя и нижняя обвязка
	for rp = wp0 + 1.2, wp1 - 0.6, 2.4 do
		box(ctx, Vector3.new(0.05, H - 1.2, 0.35), face(0.025), mid, rp, { Color = ribC })
	end
	for _, y in { top - 0.3, bottom + 0.3 } do
		box(ctx, Vector3.new(0.12, 0.6, len), face(0.06), y, pc, { Color = steel, Material = Enum.Material.Metal })
	end
	-- надпись компании на цветной полосе
	local bandL = math.min(len * 0.7, 30)
	local band = box(ctx, Vector3.new(0.03, 4.2, bandL), face(0.065), mid + 0.8, pc, { Color = accent })
	local gui = Instance.new("SurfaceGui")
	gui.Face = if side > 0 then Enum.NormalId.Left else Enum.NormalId.Right
	gui.PixelsPerStud = 20
	gui.LightInfluence = 1
	gui.Parent = band
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextColor3 = base
	text.Text = FREIGHT[rng:NextInteger(1, #FREIGHT)]
	text.Parent = gui
	-- задние двери с запорами и фонари (у начала стены)
	box(ctx, Vector3.new(D - 0.4, H - 0.6, 0.2), cx, mid, wp0 - 0.1, { Color = ribC })
	for k = 1, 4 do
		box(ctx, Vector3.new(0.25, H - 1.4, 0.3), fx + side * (k * D / 5), mid, wp0 - 0.3, { Color = chrome, Material = Enum.Material.Metal })
	end
	for _, k in { 0.7, D - 0.7 } do
		box(ctx, Vector3.new(0.8, 1.6, 0.2), fx + side * k, bottom + 1.2, wp0 - 0.3, {
			Color = Color3.fromRGB(255, 40, 30),
			Material = Enum.Material.Neon,
		})
	end
	box(ctx, Vector3.new(D, 0.6, 0.6), cx, bottom - 1.6, wp0 + 0.3, { Color = steel, Material = Enum.Material.Metal })
	-- рама, боковая защита, колёса сзади (две оси, сдвоенные), опоры спереди
	box(ctx, Vector3.new(D - 1.5, 1, len - 2), cx, bottom - 0.5, pc, { Color = Color3.fromRGB(24, 24, 26) })
	if len > 24 then
		box(ctx, Vector3.new(0.15, 0.4, len - 22), face(-0.3), bottom - 1.4, pc + 1, { Color = steel, Material = Enum.Material.Metal })
	end
	local r = 2.2
	for _, ap in { wp0 + 3.2, wp0 + 7.4 } do
		for _, k in { 1.1, 2.9, D - 2.9, D - 1.1 } do
			box(ctx, Vector3.new(1.7, r * 2, r * 2), fx + side * k, ground + r, ap, {
				Shape = Enum.PartType.Cylinder,
				Color = tyre,
			})
		end
		box(ctx, Vector3.new(0.1, r * 1.1, r * 1.1), face(-0.2), ground + r, ap, {
			Shape = Enum.PartType.Cylinder,
			Color = chrome,
			Material = Enum.Material.Metal,
		})
		box(ctx, Vector3.new(0.12, r + 1.4, r * 2 + 1), face(-0.05), bottom - 0.2, ap, { Color = tyre })
	end
	local legH = bottom - 1 - ground
	for _, k in { 1.5, D - 1.5 } do
		box(ctx, Vector3.new(0.6, legH, 0.6), fx + side * k, ground + legH / 2, wp1 - 9, { Color = steel, Material = Enum.Material.Metal })
		box(ctx, Vector3.new(1.4, 0.3, 1.4), fx + side * k, ground + 0.15, wp1 - 9, { Color = steel })
	end

	-- тягач впереди: кабина, обтекатель на крыше, лобовое стекло, решётка, трубы
	local CL = 9
	local c0 = wp1 + 0.8
	local cabBottom = ground + 2.7
	local cabTop = cabBottom + 10
	local cabC = accent
	local ccx = cx
	box(ctx, Vector3.new(D + 0.4, cabTop - cabBottom, CL), ccx, (cabTop + cabBottom) / 2, c0 + CL / 2, { Color = cabC })
	local fh = top - cabTop - 0.3
	if fh > 1 then
		box(ctx, Vector3.new(D, fh, CL * 0.75), ccx, cabTop + fh / 2, c0 + CL * 0.375, {
			Class = "WedgePart",
			Color = cabC,
		})
	end
	local front = c0 + CL
	box(ctx, Vector3.new(D - 0.6, 3.6, 0.15), ccx, cabTop - 2.2, front + 0.05, {
		Color = Color3.fromRGB(26, 32, 42),
		Material = Enum.Material.Glass,
		Reflectance = 0.25,
	})
	box(ctx, Vector3.new(D * 0.5, 3.2, 0.15), ccx, cabBottom + 2.8, front + 0.05, { Color = chrome, Material = Enum.Material.DiamondPlate })
	box(ctx, Vector3.new(D + 0.6, 1, 0.8), ccx, cabBottom + 0.5, front + 0.3, { Color = steel, Material = Enum.Material.Metal })
	for _, k in { 1, D - 1 } do
		box(ctx, Vector3.new(1.4, 0.8, 0.15), fx + side * k, cabBottom + 2.2, front + 0.06, {
			Color = Color3.fromRGB(255, 250, 220),
			Material = Enum.Material.Neon,
		})
	end
	-- окно и дверь со стороны дороги
	box(ctx, Vector3.new(0.12, 3.2, 3.4), face(0.26), cabTop - 2.4, front - 2.6, {
		Color = Color3.fromRGB(26, 32, 42),
		Material = Enum.Material.Glass,
	})
	box(ctx, Vector3.new(0.08, 6.4, 3.8), face(0.22), cabTop - 4.2, front - 2.6, { Color = cabC:Lerp(Color3.new(0, 0, 0), 0.2) })
	box(ctx, Vector3.new(0.3, 1.2, 0.8), face(0.7), cabTop - 2.6, front - 0.6, { Color = steel })
	for _, k in { 0.6, D - 0.6 } do
		box(ctx, Vector3.new(top + 2 - cabBottom, 0.7, 0.7), fx + side * k, (top + 2 + cabBottom) / 2, c0 - 0.4, {
			Shape = Enum.PartType.Cylinder,
			Rot = CFrame.Angles(0, 0, math.rad(90)),
			Color = chrome,
			Material = Enum.Material.Metal,
		})
	end
	for k = -1, 1 do
		box(ctx, Vector3.new(0.5, 0.3, 0.3), ccx + k * 1.5, cabTop + 0.15, front - 0.4, {
			Color = Color3.fromRGB(255, 160, 30),
			Material = Enum.Material.Neon,
		})
	end
	for _, ap in { front - 2.6, c0 + 1.8 } do
		for _, k in { 1.1, D - 1.1 } do
			box(ctx, Vector3.new(1.7, 4.6, 4.6), fx + side * k, ground + 2.3, ap, {
				Shape = Enum.PartType.Cylinder,
				Color = tyre,
			})
		end
	end
end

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
	elseif loc == "Forest" or loc == "Cave" then
		Wilds.runWall(ctx, KIT, main, side, fx, wp0, wp1, WALL_TOP)
	else
		truckTrailer(ctx, main, side, fx, wp0, wp1)
	end
	-- метка «здесь бег по стене» (28.11): тонкая жёлтая полоса вдоль стены на высоте бега
	-- (жёлтый = действие)
	local color = ACTION_YELLOW
	box(ctx, Vector3.new(0.1, 0.35, len - 1), inner - side * 0.03, 5.2, pc, {
		Name = "WallStripe",
		Color = color,
		Material = Enum.Material.Neon,
	})
	-- стрелок нет: вблизи они закрывали полэкрана; хватает полосы (неброско, 28.11)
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
	elseif kind == "Stalactite" then
		-- падает на половину плитки со стороны side: обход с другой стороны
		p = tile.p0 + tile.len * 0.55
		x = tile.x + side * tile.width / 4
		w = Config.Hazards.StalactiteRadius * 2
		safeP = math.max(tile.p0 + 3, p - 8)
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
	elseif kind == "Lamp" then
		-- стальная ферма поперёк дороги высоко над плиткой: с неё на цепях падает лампа
		local span = ROAD * 2 + 30
		local steel = Color3.fromRGB(88, 70, 60)
		for _, dp in { -0.9, 0.9 } do
			box(ctx, Vector3.new(span, 0.8, 0.5), 0, 24, p + dp, {
				Name = "Truss",
				Color = steel,
				Material = Enum.Material.Metal,
			})
			box(ctx, Vector3.new(span, 0.5, 0.5), 0, 22.4, p + dp, {
				Name = "Truss",
				Color = steel,
				Material = Enum.Material.Metal,
			})
		end
		for k = 0, math.floor(span / 3) - 1 do
			box(ctx, Vector3.new(0.3, 2.2, 0.3), -span / 2 + 1.5 + k * 3, 23.2, p, {
				Name = "TrussRung",
				Color = steel,
				Material = Enum.Material.Metal,
				Rot = CFrame.Angles(0, 0, math.rad(if k % 2 == 0 then 40 else -40)),
			})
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

-- дыра, которую берёт только прыжок с рывком: у края плитки жёлтые шевроны
local function dashMarks(ctx: Ctx)
	local tile = ctx.tile
	local w, l = tile.width, tile.len
	local edge = tile.p0 + l
	ctx.part:SetAttribute("DashGap", true)
	ctx.part:SetAttribute("DashP", edge)
	ctx.part:SetAttribute("DashLen", tile.gapAfter)
	-- метка «здесь рывок» (28.11): жёлтые шевроны «^» на краю плитки перед дырой, остриём
	-- к дыре, и жёлтая полоса по краю. Текста нет: жёлтый в забеге значит «здесь действие»
	for k = 0, 2 do
		for _, sx in { -1, 1 } do
			deco(ctx, {
				Name = "DashArrow",
				Size = Vector3.new(0.45, 0.06, 2.4),
				CFrame = at(ctx, tile.x + sx * 0.75, 0.04, edge - 8 + k * 2.6)
					* CFrame.Angles(0, sx * math.rad(-40), 0),
				Color = ACTION_YELLOW,
				Material = Enum.Material.Neon,
			})
		end
	end
	deco(ctx, {
		Name = "DashEdge",
		Size = Vector3.new(w - 1, 0.06, 0.5),
		CFrame = at(ctx, tile.x, 0.04, edge - 0.5),
		Color = ACTION_YELLOW,
		Material = Enum.Material.Neon,
	})
end

local BUILDERS = {
	School = school,
	Hell = hell,
	Parking = parking,
	Forest = function(ctx: Ctx)
		Wilds.forest(ctx, KIT)
	end,
	Cave = function(ctx: Ctx)
		Wilds.cave(ctx, KIT)
	end,
}

-- декор позади старта (без самой плитки), чтобы обернувшись не видеть пустоту.
-- Длина: сколько дорожки назад закрыть до замыкающей стены/скалы/домов
local BACKDROPS = {
	School = { scene = schoolScene, len = 70 },
	Hell = { scene = hellScene, len = 160 },
	Parking = { scene = parkingScene, len = 110 },
	Forest = {
		scene = function(ctx: Ctx)
			Wilds.forestScene(ctx, KIT)
		end,
		len = 80,
	},
	Cave = {
		scene = function(ctx: Ctx)
			Wilds.caveScene(ctx, KIT)
		end,
		len = 80,
	},
}

-- Плитка с порталом уже в новой локации, а завеса стоит на p0 + 2. Всё новое, что торчит
-- перед завесой (нос автобуса под плиткой, машины у обочины, лава, стены), видно ещё из
-- старой локации. Поэтому до постройки портала срезаем всё перед cutP: ровные коробки
-- укорачиваем, остальное (повёрнутое, модели) убираем целиком. Саму плитку не трогаем.
local function pSpan(origin: Vector3, cf: CFrame, size: Vector3): (number, number)
	local _, _, _, _, _, _, r20, r21, r22 = cf:GetComponents()
	local ez = math.abs(r20) * size.X / 2 + math.abs(r21) * size.Y / 2 + math.abs(r22) * size.Z / 2
	local z = cf.Position.Z
	return origin.Z - (z + ez), origin.Z - (z - ez)
end

local function clipBefore(ctx: Ctx, cutP: number)
	local origin = ctx.origin
	for _, child in ctx.part:GetChildren() do
		if child:IsA("Model") then
			local cf, size = child:GetBoundingBox()
			local p0 = pSpan(origin, cf, size)
			if p0 < cutP then
				child:Destroy()
			end
		elseif child:IsA("BasePart") then
			local p0, p1 = pSpan(origin, child.CFrame, child.Size)
			if p0 < cutP then
				local _, _, _, r00, _, _, _, _, _, _, _, r22 = child.CFrame:GetComponents()
				local straight = child.ClassName == "Part"
					and (child :: Part).Shape == Enum.PartType.Block
					and math.abs(math.abs(r22) - 1) < 1e-3
					and math.abs(math.abs(r00) - 1) < 1e-3
				if p1 <= cutP + 0.3 or not straight then
					child:Destroy()
				else
					-- оставляем кусок от cutP до p1 (p растёт в сторону -Z)
					local len = p1 - cutP
					local look = child.CFrame - child.CFrame.Position
					child.Size = Vector3.new(child.Size.X, child.Size.Y, len)
					child.CFrame = CFrame.new(child.Position.X, child.Position.Y, origin.Z - (cutP + len / 2)) * look
				end
			end
		end
	end
end

-- построить плитку с декором. nextP = где начнётся следующая плитка.
---------------------------------------------------------------- скорость глазами (26.11)
-- Чтобы скорость читалась, мимо должно часто проноситься что-то рядом (столбы, деревья,
-- сталагмиты у края плиток, балки и провода над головой), а пол должен «бежать»
-- (крупные студы на верху плитки). Всё без столкновений, ниже глаз или выше прыжка.

local STUDS = "rbxassetid://6348166067" -- классические студы Roblox (бесплатная текстура)

local function studs(p: BasePart)
	local tex = Instance.new("Texture")
	tex.Name = "Studs"
	tex.Texture = STUDS
	tex.Face = Enum.NormalId.Top
	tex.StudsPerTileU = 2
	tex.StudsPerTileV = 2
	tex.Color3 = p.Color:Lerp(Color3.new(0, 0, 0), 0.45)
	tex.Transparency = 0.35
	tex.Parent = p
end

-- столбик у края плитки: от низа (ниже бездны) до top над верхом плитки
local function edgePost(ctx: Ctx, x: number, p: number, bottom: number, top: number, wdt: number, props)
	local h = top - bottom
	return box(ctx, Vector3.new(wdt, h, wdt), x, bottom + h / 2, p, props)
end

local EDGE = {}

function EDGE.School(ctx: Ctx, x: number, p: number)
	-- колонна с жёлто-чёрной полосой наверху
	edgePost(ctx, x, p, -34, 1.2, 1.6, { Color = Color3.fromRGB(214, 214, 220), Material = Enum.Material.Concrete })
	box(ctx, Vector3.new(1.75, 0.7, 1.75), x, 1.55, p, { Color = Color3.fromRGB(250, 200, 40) })
	box(ctx, Vector3.new(1.75, 0.7, 1.75), x, 2.25, p, { Color = Color3.fromRGB(40, 40, 46) })
	box(ctx, Vector3.new(1.75, 0.6, 1.75), x, 2.9, p, { Color = Color3.fromRGB(250, 200, 40) })
end

function EDGE.Parking(ctx: Ctx, x: number, p: number)
	-- столбик со знаком: красно-белые полосы, синяя табличка на уровне пояса
	local g = Config.Locations.Parking.GroundY
	for k = 0, 8 do
		local y0 = g + k * 1.8
		if y0 > 2.5 then
			break
		end
		box(ctx, Vector3.new(0.6, 1.8, 0.6), x, y0 + 0.9, p, {
			Color = if k % 2 == 0 then Color3.fromRGB(230, 40, 40) else Color3.fromRGB(245, 245, 245),
		})
	end
	box(ctx, Vector3.new(0.2, 1.6, 2.2), x, 2.6, p, { Color = Color3.fromRGB(40, 110, 220) })
end

function EDGE.Hell(ctx: Ctx, x: number, p: number)
	-- обсидиановый шип из лавы, кончик раскалён
	edgePost(ctx, x, p, LAVA_Y - 1, 0.5, 1.8, { Color = Color3.fromRGB(60, 34, 34), Material = Enum.Material.Basalt })
	box(ctx, Vector3.new(1.8, 2.2, 1.8), x, 1.6, p, {
		Class = "WedgePart",
		Color = Color3.fromRGB(210, 90, 40),
		Material = Enum.Material.CrackedLava,
		Rot = CFrame.Angles(0, math.rad(ctx.rng:NextNumber(0, 360)), 0),
	})
end

function EDGE.Forest(ctx: Ctx, x: number, p: number)
	-- берёзовый пень из реки с кустом сверху: ниже взгляда, не закрывает следующие плитки
	edgePost(ctx, x, p, Wilds.RIVER_Y - 1, 1.2, 1.3, { Color = Color3.fromRGB(236, 232, 222), Material = Enum.Material.Wood })
	for _ = 1, 2 do
		box(ctx, Vector3.new(1.35, 0.3, 0.6), x, ctx.rng:NextNumber(-5, 0.5), p, {
			Color = Color3.fromRGB(40, 38, 36),
			Rot = CFrame.Angles(0, ctx.rng:NextNumber(0, 3), 0),
		})
	end
	local k = ctx.rng:NextNumber(2, 2.8)
	box(ctx, Vector3.new(k, k * 0.8, k), x, 1.2 + k * 0.35, p, {
		Color = Color3.fromRGB(96, 180, 74),
		Material = Enum.Material.Grass,
		Rot = CFrame.Angles(0, ctx.rng:NextNumber(0, 1.5), 0),
	})
end

function EDGE.Cave(ctx: Ctx, x: number, p: number)
	-- сталагмит из воды: три яруса, светлый известняк; иногда с кристаллом
	local c = Color3.fromRGB(128, 112, 146) -- темнее песочного верха плиток
	edgePost(ctx, x, p, Wilds.RIVER_Y - 1, -2, 2.2, { Color = c, Material = Enum.Material.Limestone })
	edgePost(ctx, x, p, -2, 0.8, 1.6, { Color = c, Material = Enum.Material.Limestone })
	edgePost(ctx, x, p, 0.8, 2.6, 0.9, { Color = c, Material = Enum.Material.Limestone })
	if ctx.rng:NextNumber() < 0.35 then
		box(ctx, Vector3.new(0.7, 2.4, 0.7), x, 1.2, p + 1.2, {
			Color = Color3.fromRGB(190, 150, 255),
			Material = Enum.Material.Glass,
			Transparency = 0.15,
			Rot = CFrame.Angles(0, 0, math.rad(25)),
		})
	end
end

-- над головой поперёк дороги: балка, провод, ветка, каменное ребро. Низко, чтобы проносились
-- над самой головой (скорость заметнее), но выше прыжка: верх головы в прыжке ~11.5 stud над
-- плиткой. Не сталкиваются (deco), поэтому даже двойной прыжок сквозь них не ударит
local OVER = {
	School = { y = 13, h = 0.7, color = Color3.fromRGB(240, 240, 244), mat = Enum.Material.SmoothPlastic },
	Parking = { y = 12.8, h = 0.18, color = Color3.fromRGB(30, 30, 34), mat = Enum.Material.SmoothPlastic },
	Hell = { y = 13.6, h = 1.4, color = Color3.fromRGB(120, 58, 46), mat = Enum.Material.SmoothPlastic },
	Forest = { y = 13.2, h = 0.9, color = Color3.fromRGB(130, 90, 56), mat = Enum.Material.SmoothPlastic },
	Cave = { y = 14, h = 1.8, color = Color3.fromRGB(150, 140, 156), mat = Enum.Material.SmoothPlastic },
}

-- детали на верху плиток (поверх студов): следы, трещины, пятна. Пол «бежит» под ногами,
-- скорость заметнее. Плоские детали без тени, 2-3 на плитку (на телефоне дёшево)
type Mark = { kind: string, color: Color3, w: number, l: number, alpha: number?, neon: boolean? }
local MARKS: { [string]: { Mark } } = {
	Hell = {
		{ kind = "crack", color = Color3.fromRGB(70, 34, 28), w = 0.2, l = 3.6 },
		{ kind = "crack", color = Color3.fromRGB(255, 120, 50), w = 0.12, l = 2.2, neon = true },
		{ kind = "steps", color = Color3.fromRGB(96, 52, 40), w = 0.45, l = 0.8, alpha = 0.35 },
	},
	Forest = {
		{ kind = "spot", color = Color3.fromRGB(120, 88, 58), w = 1.8, l = 2.6, alpha = 0.3 },
		{ kind = "leaf", color = Color3.fromRGB(96, 156, 64), w = 0.55, l = 0.55 },
		{ kind = "steps", color = Color3.fromRGB(104, 76, 50), w = 0.45, l = 0.8, alpha = 0.3 },
	},
	Cave = {
		{ kind = "leaf", color = Color3.fromRGB(205, 170, 255), w = 0.32, l = 0.32, neon = true },
		{ kind = "spot", color = Color3.fromRGB(120, 104, 136), w = 1.6, l = 1.6, alpha = 0.35 },
		{ kind = "crack", color = Color3.fromRGB(100, 86, 116), w = 0.16, l = 3 },
	},
	School = {
		{ kind = "streak", color = Color3.fromRGB(96, 96, 104), w = 0.16, l = 2.6, alpha = 0.3 },
		{ kind = "steps", color = Color3.fromRGB(110, 110, 118), w = 0.45, l = 0.8, alpha = 0.45 },
		{ kind = "spot", color = Color3.fromRGB(180, 176, 168), w = 1.4, l = 1.4, alpha = 0.4 },
	},
	Parking = {
		{ kind = "skid", color = Color3.fromRGB(44, 44, 48), w = 0.35, l = 5.5, alpha = 0.25 },
		{ kind = "spot", color = Color3.fromRGB(36, 36, 40), w = 1.8, l = 1.3, alpha = 0.35 },
		{ kind = "crack", color = Color3.fromRGB(80, 80, 86), w = 0.14, l = 2.8 },
	},
}

local function floorMarks(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	local marks = MARKS[tile.loc]
	if not marks or tile.len < 6 then
		return
	end
	local top = (ctx.part:FindFirstChild("TopCap") or ctx.part:FindFirstChild("RoofCap") or ctx.part) :: BasePart
	local y = top.Position.Y + top.Size.Y / 2 + 0.01 - ctx.origin.Y
	local n = if tile.len > 18 then 3 else 2
	for _ = 1, n do
		local m = marks[rng:NextInteger(1, #marks)]
		local x = tile.x + rng:NextNumber(-1, 1) * math.max(0, tile.width / 2 - 1.5)
		local p = tile.p0 + rng:NextNumber(1.5, tile.len - 1.5)
		local props = {
			Name = "FloorMark",
			Color = m.color,
			Material = if m.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			Transparency = m.alpha or 0,
		}
		if m.kind == "steps" then
			-- следы: пара отпечатков по ходу бега
			for k = 0, 3 do
				local q = table.clone(props)
				q.Rot = CFrame.Angles(0, math.rad(rng:NextNumber(-8, 8)), 0)
				box(ctx, Vector3.new(m.w, 0.03, m.l), x + (if k % 2 == 0 then -0.45 else 0.45), y, p + k * 1.6, q)
			end
		elseif m.kind == "skid" then
			-- след шин: две полосы вдоль дороги
			local yaw = math.rad(rng:NextNumber(-6, 6))
			for _, dx in { -0.9, 0.9 } do
				local q = table.clone(props)
				q.Rot = CFrame.Angles(0, yaw, 0)
				box(ctx, Vector3.new(m.w, 0.03, m.l), x + dx, y, p, q)
			end
		else
			local yaw = if m.kind == "streak" then rng:NextNumber(-10, 10) else rng:NextNumber(0, 180)
			props.Rot = CFrame.Angles(0, math.rad(yaw), 0)
			local s = rng:NextNumber(0.75, 1.25)
			box(ctx, Vector3.new(m.w * s, 0.03, m.l * s), x, y, p, props)
		end
	end
end

local function speedProps(ctx: Ctx)
	local tile, rng = ctx.tile, ctx.rng
	if tile.i < 1 or tile.portal then
		return
	end
	floorMarks(ctx)
	local edge = EDGE[tile.loc]
	if edge and not tile.hazard then
		for _, s in { -1, 1 } do
			if tile.wallSide ~= s then
				local n = if tile.len > 18 then 2 else 1
				for k = 1, n do
					local x = tile.x + s * (tile.width / 2 + rng:NextNumber(2, 3.5))
					local p = tile.p0 + tile.len * (k - 0.5) / n + rng:NextNumber(-2, 2)
					edge(ctx, x, p)
				end
			end
		end
	end
	local o = OVER[tile.loc]
	if o and tile.i % 2 == 0 then
		local span = tile.width + 18
		box(ctx, Vector3.new(span, o.h, o.h + 0.4), tile.x, o.y + rng:NextNumber(-0.3, 1.2), tile.p0 + rng:NextNumber(2, math.max(2.5, tile.len - 2)), {
			Name = "Overhead",
			Color = o.color,
			Material = o.mat,
			Rot = CFrame.Angles(0, math.rad(rng:NextNumber(-12, 12)), math.rad(rng:NextNumber(-4, 4))),
		})
	end
end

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
	if tile.i >= 0 then
		local top = part:FindFirstChild("TopCap") or part:FindFirstChild("RoofCap") or part
		studs(top :: BasePart)
	end
	speedProps(ctx)
	local back = BACKDROPS[tile.loc]
	if tile.i == 0 and back then
		local ghost = table.clone(tile)
		ghost.i = -1
		ghost.p0 = -back.len
		ghost.len = 0
		ghost.gapAfter = back.len
		ghost.hazard = nil
		ghost.wallSide = nil
		ghost.portal = false
		back.scene({
			origin = origin,
			tile = ghost,
			part = part,
			rng = Random.new(seed + 104729),
			p1 = 0,
			folder = folder,
		})
	end
	if tile.portal then
		clipBefore(ctx, tile.p0 + 2.6)
		portalGlass(ctx)
	end
	if tile.wallSide then
		wallRunWall(ctx)
	end
	if tile.hazard then
		hazardSpot(ctx)
	end
	if tile.dashGap then
		dashMarks(ctx)
	end
	part.Parent = folder
	return part
end

return Locations
