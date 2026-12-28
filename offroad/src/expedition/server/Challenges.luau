--!strict
-- Шаблоны испытаний (launch-plan.md 5.3): 6 типов, у каждого лёгкий и сложный вариант.
-- Каждый строится в своём гнезде на дороге: pos = середина дороги (на высоте дороги),
-- along = направление дороги, inward = в сторону горы (вверх по склону).
-- Пока из простых деталей; модели Forge заменят их в конце.

local CollectionService = game:GetService("CollectionService")

local MapKit = require(script.Parent:WaitForChild("MapKit"))

export type Ctx = {
	parent: Instance,
	rng: Random,
	pos: Vector3,
	along: Vector3,
	inward: Vector3,
	variant: string, -- "easy" | "hard"
	roadHalf: number,
	heightAt: (x: number, z: number) -> number,
	gapHalf: number?, -- для мостов: половина ширины пропасти
	ledge: { Vector3 }?, -- для снежного моста: точки полки-объезда
	follow: ((off: number) -> (Vector3, Vector3, Vector3))?, -- точка по изгибу дороги (pos, along, inward)
}

local WOOD = Color3.fromRGB(150, 110, 70)
local DARK_WOOD = Color3.fromRGB(110, 80, 50)
local ROCK = Color3.fromRGB(118, 114, 108)

local Challenges = {}

local function model(ctx: Ctx, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m:SetAttribute("Variant", ctx.variant)
	m.Parent = ctx.parent
	return m
end

-- CFrame на дороге: смещение вдоль и поперёк (в сторону горы +)
local function at(ctx: Ctx, alongOff: number, inOff: number, up: number?): Vector3
	return ctx.pos + ctx.along * alongOff + ctx.inward * inOff + Vector3.new(0, up or 0, 0)
end

-- Таблички перед испытаниями убраны (решение автора 29.10.2026): гора не должна выглядеть
-- искусственно, что делать, игрок понимает сам (подсказки только в обучении первого заезда).
local function signAhead(_ctx: Ctx, _parent: Instance, _text: string) end

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }

local function obstacle(p: BasePart, density: number, friction: number)
	p.Anchored = false
	p.CustomPhysicalProperties = PhysicalProperties.new(density, friction, 0, 1, 1)
	CollectionService:AddTag(p, "WinchPoint")
	CollectionService:AddTag(p, "Obstacle")
end

-- Столб для троса (на другой стороне препятствия)
local function post(ctx: Ctx, parent: Instance, alongOff: number, inOff: number)
	local p = at(ctx, alongOff, inOff)
	local y = ctx.heightAt(p.X, p.Z)
	local pole = MapKit.part(parent, "WinchPost", Vector3.new(1.2, 10, 1.2), CFrame.new(p.X, y + 3, p.Z), Color3.fromRGB(230, 170, 40), Enum.Material.Metal)
	CollectionService:AddTag(pole, "WinchPoint")
end

---------------------------------------------------------------- зона 1: дерево на дороге
function Challenges.tree(ctx: Ctx)
	local m = model(ctx, "Challenge_Tree")
	local hard = ctx.variant == "hard"
	local len = if hard then 50 else 30
	local thick = if hard then 4.6 else 2.4
	local c = at(ctx, 0, 0, thick / 2 + 0.2)
	local cf = CFrame.lookAt(c, c + ctx.inward) * CFrame.Angles(0, math.rad(ctx.rng:NextNumber(-12, 12)), 0)
	local trunk = MapKit.part(m, "Log", Vector3.new(thick, thick, len), cf, Color3.fromRGB(92, 64, 44), Enum.Material.Wood)
	-- лёгкое: спихнуть бампером или одной лебёдкой; тяжёлое: одной машине не сдвинуть (два троса)
	obstacle(trunk, if hard then 0.75 else 0.3, 0.5)
	if hard then
		-- ветки и крона мешают объехать по краю
		for k = 1, 4 do
			local z = len / 2 - 4 - k * 4
			local side = if k % 2 == 0 then 1 else -1
			local branch = MapKit.part(m, "Branch", Vector3.new(1.4, 1.4, 12), cf * CFrame.new(side * 3, 1, z) * CFrame.Angles(0, math.rad(side * 50), math.rad(side * 20)), Color3.fromRGB(92, 64, 44), Enum.Material.Wood)
			branch.Anchored = false
			branch.CustomPhysicalProperties = PhysicalProperties.new(0.3, 0.5, 0, 1, 1)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = trunk
			weld.Part1 = branch
			weld.Parent = branch
		end
		local crown = MapKit.part(m, "Crown", Vector3.new(14, 8, 14), cf * CFrame.new(0, 3, len / 2 + 2), Color3.fromRGB(50, 100, 55), Enum.Material.Grass)
		crown.Anchored = false
		crown.CanCollide = false
		crown.Massless = true
		local w2 = Instance.new("WeldConstraint")
		w2.Part0 = trunk
		w2.Part1 = crown
		w2.Parent = crown
	end
	signAhead(ctx, m, if hard then "Огромное дерево! Одной машине не сдвинуть: два троса" else "Дерево на дороге! Спихни бампером или оттащи тросом (E)")
end

---------------------------------------------------------------- зона 1: глинистый подъём
-- (решение автора 29.10.2026, замена дерева) Поперёк дороги бугор, въезд мокрая глина
-- (Mud: держит слабо и вязнет). Уклон добавляется к уклону дороги (~8%).
-- Лёгкий: 4.5 стада, +14%. Сложный: 7 стад, +20% (всего ~28%): проверено, берётся только
-- с хорошего разгона, без разгона (и на пониженной) колёса буксуют: тогда трос за дерево наверху.
-- Спуск сухой и пологий.
function Challenges.clay(ctx: Ctx)
	local m = model(ctx, "Challenge_Clay")
	local hard = ctx.variant == "hard"
	local rise = if hard then 7 else 4.5
	local up = rise / (if hard then 0.2 else 0.14)
	local top = if hard then 12 else 10
	local down = rise / 0.14
	local t0 = -up - top / 2 -- начало подъёма (вдоль дороги от гнезда)
	local width = 2 * ctx.roadHalf + 10
	local terrain = workspace.Terrain
	local function frame(t: number): (Vector3, Vector3, Vector3)
		if ctx.follow then
			return ctx.follow(t)
		end
		return at(ctx, t, 0), ctx.along, ctx.inward
	end
	-- насыпь тремя ровными наклонными плитами (въезд, верх, спуск): срезы по 2 стада давали
	-- ступеньки до 37°, на них машина застревала. Дорога тут почти прямая, плита ложится ровно.
	local function ground(t: number): Vector3
		local q = frame(t)
		local hit = workspace:Raycast(Vector3.new(q.X, q.Y + 20, q.Z), Vector3.new(0, -40, 0), terrainOnly)
		return Vector3.new(q.X, if hit then hit.Position.Y else q.Y + 2.6, q.Z)
	end
	local ta, tb, tc, td = t0, t0 + up, t0 + up + top, t0 + up + top + down
	local pa, pb, pc, pd = ground(ta), ground(tb), ground(tc), ground(td)
	local lifted = Vector3.new(0, rise, 0)
	local function slab(p: Vector3, q: Vector3, mat: Enum.Material)
		local dir = (q - p).Unit
		local right = dir:Cross(Vector3.yAxis).Unit
		local upn = right:Cross(dir)
		local THICK = 14
		local center = (p + q) / 2 - upn * (THICK / 2)
		terrain:FillBlock(CFrame.fromMatrix(center, right, upn), Vector3.new(width, THICK, (q - p).Magnitude + 1), mat)
	end
	slab(pb + lifted, pc + lifted, Enum.Material.Ground)
	slab(pc + lifted, pd, Enum.Material.Ground)
	slab(pa, pb + lifted, Enum.Material.Mud) -- въезд последним: глина поверх стыка
	-- деревья наверху по краям: за них цепляют трос
	local _, _, inw = frame(t0 + up + top / 2)
	for _, side in { -1, 1 } do
		local q = frame(t0 + up + top / 2)
		local p = q + inw * side * (ctx.roadHalf + 2)
		local hit = workspace:Raycast(Vector3.new(p.X, p.Y + 40, p.Z), Vector3.new(0, -80, 0), terrainOnly)
		local y = if hit then hit.Position.Y else p.Y + rise
		MapKit.tree(m, Vector3.new(p.X, y - 1, p.Z), 1.2, ctx.rng)
	end
	m:SetAttribute("Length", up + top + down)
end

---------------------------------------------------------------- зона 1: оползень
-- (решение автора 29.10.2026, замена дерева) Внешняя половина дороги съехала вниз, осталась
-- полоса вдоль склона. Лёгкий: 16 стад, просто аккуратно. Сложный: 13 стад и камни у стены
-- сужают до ~10 (машина ~8): медленно, прижимаясь. Сорвался = улетел вниз по склону.
function Challenges.slide(ctx: Ctx)
	local m = model(ctx, "Challenge_Slide")
	local hard = ctx.variant == "hard"
	local strip = if hard then 13 else 16
	local len = if hard then 44 else 34
	local TAPER = 10
	local terrain = workspace.Terrain
	local function frame(t: number): (Vector3, Vector3, Vector3)
		if ctx.follow then
			return ctx.follow(t)
		end
		return at(ctx, t, 0), ctx.along, ctx.inward
	end
	local half = ctx.roadHalf
	local cuts = {}
	for t = -len / 2 - TAPER, len / 2 + TAPER, 2 do
		local q, al, inw = frame(t)
		local hit = workspace:Raycast(Vector3.new(q.X, q.Y + 20, q.Z), Vector3.new(0, -40, 0), terrainOnly)
		table.insert(cuts, { t = t, q = q, al = al, inw = inw, y = if hit then hit.Position.Y else q.Y + 2.6 })
	end
	local STONE = Color3.fromRGB(120, 110, 100)
	for _, c in cuts do
		-- ширина оставшейся полосы: на краях оползня плавно до полной дороги
		local edge = math.clamp((math.abs(c.t) - len / 2) / TAPER, 0, 1)
		local keep = strip + (2 * half - strip) * edge * edge
		if keep < 2 * half - 1 then
			-- срез: от кромки полосы вниз и наружу откос 40° (сорвался = съехал по склону вниз)
			local out = -c.inw
			local a = math.rad(40)
			local d = out * math.cos(a) - Vector3.yAxis * math.sin(a)
			local nrm = out * math.sin(a) + Vector3.yAxis * math.cos(a)
			local e = Vector3.new(c.q.X, c.y, c.q.Z) + c.inw * (half - keep)
			terrain:FillBlock(CFrame.fromMatrix(e + d * 33 + nrm * 15, d, nrm), Vector3.new(70, 30, 3), Enum.Material.Air)
			terrain:FillBlock(CFrame.fromMatrix(e + d * 35.5 - nrm * 0.5, d, nrm), Vector3.new(69, 2, 3), Enum.Material.Ground)
			-- рваный край полосы: камешки у кромки
			if ctx.rng:NextNumber() < 0.35 then
				local p = c.q + c.inw * (half - keep + 0.6)
				local r = ctx.rng:NextNumber(0.8, 1.6)
				local pebble = MapKit.part(m, "Edge", Vector3.new(r, r * 0.6, r), CFrame.new(p.X, c.y + r * 0.2, p.Z) * CFrame.Angles(0, ctx.rng:NextNumber(0, 3), 0), STONE, Enum.Material.Slate)
				pebble.CanCollide = false
			end
		end
	end
	-- обломки съехавшей дороги ниже по склону
	for _ = 1, 6 do
		local c = cuts[ctx.rng:NextInteger(1, #cuts)]
		local p = c.q - c.inw * (half + ctx.rng:NextNumber(10, 30))
		local hit = workspace:Raycast(Vector3.new(p.X, c.y + 10, p.Z), Vector3.new(0, -120, 0), terrainOnly)
		if hit then
			local r = ctx.rng:NextNumber(2, 4.5)
			local rock = MapKit.part(m, "Debris", Vector3.new(r, r, r), CFrame.new(hit.Position + Vector3.new(0, r * 0.3, 0)), STONE, Enum.Material.Slate)
			rock.Shape = Enum.PartType.Ball
		end
	end
	if hard then
		-- два завала у стены: проезд в этих местах ~10 стад
		for _, t in { -len / 4, len / 4 } do
			local q, al, inw = frame(t)
			local hit = workspace:Raycast(Vector3.new(q.X, q.Y + 20, q.Z), Vector3.new(0, -40, 0), terrainOnly)
			local y = if hit then hit.Position.Y else q.Y + 2.6
			for i = -1, 1 do
				local r = 4 + ctx.rng:NextNumber(0, 1.2)
				local p = q + inw * (half - r / 2 + 1.5) + al * (i * 3.2)
				local rock = MapKit.part(m, "Rockfall", Vector3.new(r, r, r), CFrame.new(p.X, y + r * 0.3, p.Z), STONE, Enum.Material.Slate)
				rock.Shape = Enum.PartType.Ball
			end
		end
	end
	m:SetAttribute("Length", len)
end

---------------------------------------------------------------- зона 1: завал из камней
function Challenges.rocks(ctx: Ctx)
	-- Решение автора: камни круглые, перекрывают дорогу целиком (объехать нельзя), стоят намертво,
	-- пока на них не прицепят трос (WinchService будит камень). Лёгкий: один ряд, убрать 1 камень;
	-- сложный: два ряда крупнее и тяжелее, убрать 2. Щель между камнями уже машины.
	local m = model(ctx, "Challenge_Rocks")
	local hard = ctx.variant == "hard"
	local rows = if hard then { -5, 5 } else { 0 }
	-- и обочины: со стороны горы стена, со стороны обрыва пологий спуск, его тоже перекрываем
	local edge = ctx.roadHalf + 4
	local outerEdge = ctx.roadHalf + 16
	local k = 0
	for r, alongOff in rows do
		local x = -outerEdge
		while x < edge do
			k += 1
			local d = if hard then ctx.rng:NextNumber(9, 11) else ctx.rng:NextNumber(7.5, 9)
			local inOff = x + d / 2
			-- второй ряд со сдвигом на полкамня, щели перекрыты
			if r == 2 then
				inOff += d / 2
			end
			local q = at(ctx, alongOff + ctx.rng:NextNumber(-1, 1), inOff)
			-- по настоящей земле (рельеф уже записан): иначе камень утоплен и трос его еле тащит
			local hit = workspace:Raycast(Vector3.new(q.X, q.Y + 60, q.Z), Vector3.new(0, -140, 0), terrainOnly)
			local ground = if hit then hit.Position.Y else ctx.heightAt(q.X, q.Z)
			local rock = MapKit.part(m, "Boulder" .. k, Vector3.new(d, d, d), CFrame.new(q.X, ground + d / 2 + 0.05, q.Z), ROCK, Enum.Material.Rock)
			rock.Shape = Enum.PartType.Ball
			-- ~60% веса машины: машина на ручнике держится, а камень едет к ней
			obstacle(rock, if hard then 0.15 else 0.3, 0.5)
			rock.Anchored = true
			rock:SetAttribute("Sleeping", true)
			x += d + ctx.rng:NextNumber(0.5, 2.5)
		end
	end
	signAhead(ctx, m, if hard then "Обвал! Оттащи тросом (E) хотя бы по камню из каждого ряда" else "Камни на дороге! Оттащи один тросом (E)")
end

---------------------------------------------------------------- зона 1: пещера
-- (решение автора 29.10.2026) Дорога идёт сквозь скальный бугор (его поднимает генератор),
-- внутри темно (клиент: зона CaveZone). Испытание: подземная вода затопила низину в пещере.
-- Лёгкий: по ступицу, проехать ровно. Сложный: выше воздухозаборника (мотор заглохнет, если
-- стоять в воде): проскочить без остановки или тянуться тросом за сталагмиты.
-- ctx.caveFloor: высота пола пещеры по точкам дороги, ctx.follow: точки по изгибу.
function Challenges.cave(ctx: Ctx)
	local m = model(ctx, "Challenge_Cave")
	local hard = ctx.variant == "hard"
	local terrain = workspace.Terrain
	local depth = if hard then 6.5 else 3 -- глубина воды, стад (воздухозаборник ~3.8)
	local RAMP = depth / 0.18 -- въезд и выезд не круче 18%
	local length = 2 * RAMP + (if hard then 20 else 8) -- вдоль дороги
	local follow = ctx.follow
	-- низина пола пещеры: пол меряем лучом (настоящая поверхность), яма срезами по 2 стада,
	-- первые и последние RAMP стад плавно глубже (пологий въезд и выезд), вода до края
	local width = 2 * ctx.roadHalf + 2
	local function frame(t: number): (Vector3, Vector3, Vector3)
		if follow then
			return follow(t)
		end
		return at(ctx, t, 0), ctx.along, ctx.inward
	end
	local cuts = {}
	for t = -length / 2, length / 2, 2 do
		local q, al = frame(t)
		local hit = workspace:Raycast(Vector3.new(q.X, q.Y + 14, q.Z), Vector3.new(0, -30, 0), terrainOnly)
		local floorY = if hit then hit.Position.Y else q.Y
		local d = depth * math.clamp((length / 2 - math.abs(t)) / RAMP, 0, 1)
		table.insert(cuts, { q = q, al = al, floorY = floorY, d = d })
	end
	for _, c in cuts do
		if c.d > 0.3 then
			local center = Vector3.new(c.q.X, c.floorY - c.d / 2 + 0.5, c.q.Z)
			local cf = CFrame.lookAt(center, center + c.al)
			terrain:FillBlock(cf, Vector3.new(width, c.d + 1, 3), Enum.Material.Air)
			terrain:FillBlock(cf * CFrame.new(0, -c.d / 2 - 0.5 - 1, 0), Vector3.new(width, 2, 3), Enum.Material.Slate)
		end
	end
	for _, c in cuts do
		if c.d > 0.6 then
			local center = Vector3.new(c.q.X, c.floorY - c.d / 2 - 0.3, c.q.Z)
			terrain:FillBlock(CFrame.lookAt(center, center + c.al), Vector3.new(width, c.d - 0.6, 3), Enum.Material.Water)
		end
	end
	-- сталагмиты у выхода из воды (за них цепляют трос) и сталактиты с потолка
	local STONE = Color3.fromRGB(110, 104, 98)
	for _, t in { length / 2 + 8, length / 2 + 20, -length / 2 - 10 } do
		for _, side in { -1, 1 } do
			local p = at(ctx, t, side * (ctx.roadHalf - 1))
			if follow then
				local q, _, inw = follow(t)
				p = q + inw * side * (ctx.roadHalf - 1)
			end
			local hgt = ctx.rng:NextNumber(5, 8)
			local w = MapKit.part(m, "Stalagmite", Vector3.new(2.6, hgt, 2.6), CFrame.new(p + Vector3.new(0, hgt / 2 - 0.5, 0)) * CFrame.Angles(0, ctx.rng:NextNumber(0, 3), math.rad(ctx.rng:NextNumber(-6, 6))), STONE, Enum.Material.Slate)
			CollectionService:AddTag(w, "WinchPoint")
		end
	end
	-- сталактиты на настоящем своде (луч вверх). Часть из них шаткие: проехал под ним, он
	-- качается 2 секунды и падает (CaveHazards). Стоять под ними нельзя.
	for t = -100, 100, 7 do
		local q, _, inw = frame(t)
		local off = ctx.rng:NextNumber(-ctx.roadHalf + 2, ctx.roadHalf - 2)
		local base = q + inw * off
		local hit = workspace:Raycast(base + Vector3.new(0, 4, 0), Vector3.new(0, 26, 0), terrainOnly)
		if hit and hit.Position.Y - q.Y > 9 then
			local roof = hit.Position.Y + 0.6
			-- над водой не шатаются: там на сложном стоят и тянутся тросом
			local shaky = math.abs(t) > length / 2 + 4 and ctx.rng:NextNumber() < 0.7
			local st = Instance.new("Model")
			st.Name = if shaky then "LooseStalactite" else "Stalactite"
			st.Parent = m
			-- три сужающихся куска: похоже на сосульку из камня
			local len = ctx.rng:NextNumber(4, 7)
			local y = roof
			local root: BasePart? = nil
			for i, w in { 2.2, 1.5, 0.8 } do
				local seg = len * (if i == 1 then 0.4 else 0.3)
				local piece = MapKit.part(st, if i == 1 then "Base" else "Tip", Vector3.new(w, seg, w), CFrame.new(base.X, y - seg / 2, base.Z) * CFrame.Angles(0, ctx.rng:NextNumber(0, 3), 0), STONE, Enum.Material.Slate)
				piece.CanCollide = false
				y -= seg * 0.9
				if root then
					local weld = Instance.new("WeldConstraint")
					weld.Part0 = root
					weld.Part1 = piece
					weld.Parent = piece
				else
					root = piece
				end
			end
			st.PrimaryPart = root
			if shaky then
				CollectionService:AddTag(st, "LooseStalactite")
			end
		end
	end
	-- капли воды с потолка над низиной
	local drip = MapKit.marker(m, "Drips", Vector3.new(2 * ctx.roadHalf, 1, length), CFrame.lookAt(ctx.pos + Vector3.new(0, 14, 0), ctx.pos + Vector3.new(0, 14, 0) + ctx.along))
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(170, 200, 230))
	e.Size = NumberSequence.new(0.2)
	e.Speed = NumberRange.new(20, 26)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Lifetime = NumberRange.new(0.6, 0.8)
	e.Rate = 12
	e.Shape = Enum.ParticleEmitterShape.Box
	e.Parent = drip
end

---------------------------------------------------------------- зона 2: мост над ущельем
function Challenges.bridge(ctx: Ctx)
	local m = model(ctx, "Challenge_Bridge")
	local hard = ctx.variant == "hard"
	local half = (ctx.gapHalf or 30) + 10
	local deckY = ctx.pos.Y - 0.7
	local width = 16
	-- хлипкая часть (рушится целиком) отдельной моделью, чтобы опора и столб не падали вместе с ней
	local deckModel = Instance.new("Model")
	deckModel.Name = "Deck"
	deckModel.Parent = m
	local function deck(name: string, a0: number, a1: number)
		local mid = (a0 + a1) / 2
		local c = Vector3.new(ctx.pos.X, deckY, ctx.pos.Z) + ctx.along * mid
		local piece = MapKit.part(deckModel, name, Vector3.new(width, 1.4, a1 - a0), CFrame.lookAt(c, c + ctx.along), WOOD, Enum.Material.WoodPlanks)
		for _, side in { -1, 1 } do
			MapKit.part(deckModel, "Rail", Vector3.new(0.6, 2.5, a1 - a0), piece.CFrame * CFrame.new(side * (width / 2 - 0.4), 1.9, 0), DARK_WOOD, Enum.Material.Wood)
		end
		return piece
	end
	if hard then
		-- длинный хлипкий мост: провал ~15 м (длиннее доски) с опорой посередине (6 м, машина встаёт целиком), пролёты ~4 м:
		-- две доски до опоры, заехал, забрал их (Z) и положил дальше. Хватает бесплатных двух.
		local gap = 26
		deck("DeckPiece", -half, -gap)
		deck("DeckPiece", gap, half)
		local stubC = Vector3.new(ctx.pos.X, deckY - 20, ctx.pos.Z)
		MapKit.part(m, "Pillar", Vector3.new(width, 41.4, 22), CFrame.lookAt(stubC, stubC + ctx.along), Color3.fromRGB(120, 112, 104), Enum.Material.Cobblestone)
		deckModel:SetAttribute("MaxCars", 1)
		CollectionService:AddTag(deckModel, "FragileBridge")
		post(ctx, m, half + 6, ctx.roadHalf - 5)
		signAhead(ctx, m, "Мост разрушен! Две доски (1) до опоры, забери их (Z) и положи дальше. По одному: мост хлипкий")
	else
		local gap = 6
		deck("DeckPiece", -half, -gap)
		deck("DeckPiece", gap, half)
		signAhead(ctx, m, "Мост провалился! Положи две доски (1) через провал, под каждую колею")
	end
	-- обломки досок свисают в провал
	for _, s in { -1, 1 } do
		local c = Vector3.new(ctx.pos.X, deckY - 2, ctx.pos.Z) + ctx.along * s * (if hard then 27 else 7)
		local broke = MapKit.part(m, "BrokenBoards", Vector3.new(width - 2, 0.6, 4), CFrame.lookAt(c, c + ctx.along) * CFrame.Angles(math.rad(s * -35), 0, 0), Color3.fromRGB(120, 90, 60), Enum.Material.WoodPlanks)
		broke.CanCollide = false
	end
end

---------------------------------------------------------------- зона 2: мокрая грязь
-- Водопад (решение автора 28.10.2026, вместо грязи): ручей падает со скалы на дорогу, течёт поперёк
-- и срывается с края вниз. Течение (зона WaterCurrent, клиент Driving) толкает машину к обрыву.
-- Лёгкий: узкий, течение слабое, под водой камень. Сложный: широкий, течение сильное, под водой
-- скользкий мокрый базальт: без троса (дерево за потоком, якорь, крюк в скалу) снесёт.
local FOAM = "rbxasset://textures/particles/smoke_main.dds"

type SheetStyle = {
	color: Color3,
	transparency: number,
	texTransparency: number,
	lift: number, -- над поверхностью
	speed: number, -- стад/с, для клиента (WaterFlow)
}

-- полоса воды по точкам поверхности (сверху вниз), ширина меняется от w0 к w1;
-- текстуру пены двигает клиент (тег FlowingWater, атрибут FlowSpeed)
local function waterSheet(m: Instance, pts: { Vector3 }, w0: number, w1: number, name: string, style: SheetStyle)
	for k = 1, #pts - 1 do
		local p0, p1 = pts[k] + Vector3.new(0, style.lift, 0), pts[k + 1] + Vector3.new(0, style.lift, 0)
		local len = (p1 - p0).Magnitude
		if len < 0.2 then
			continue
		end
		local width = w0 + (w1 - w0) * (k - 0.5) / (#pts - 1)
		local part = MapKit.part(m, name, Vector3.new(width, 0.4, len + 0.6), CFrame.lookAt((p0 + p1) / 2, p1), style.color, Enum.Material.SmoothPlastic)
		part.Transparency = style.transparency
		part.CanCollide = false
		part.CanQuery = false
		part.CastShadow = false
		part:SetAttribute("FlowSpeed", style.speed)
		local tex = Instance.new("Texture")
		tex.Texture = FOAM
		tex.Face = Enum.NormalId.Top
		tex.StudsPerTileU = math.max(8, width * 0.5)
		tex.StudsPerTileV = 10
		tex.Transparency = style.texTransparency
		tex.Color3 = Color3.new(1, 1, 1)
		tex.Parent = part
		CollectionService:AddTag(part, "FlowingWater")
	end
end

-- облако брызг/тумана (как у подножия водопада на фото)
local function mist(parent: BasePart, rate: number, size: number, life: number, speed: number)
	local e = Instance.new("ParticleEmitter")
	e.Texture = FOAM
	e.Color = ColorSequence.new(Color3.fromRGB(238, 244, 250))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.4), NumberSequenceKeypoint.new(1, size) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.4, speed)
	e.SpreadAngle = Vector2.new(80, 80)
	e.Acceleration = Vector3.new(0, 1.5, 0)
	e.Drag = 1.2
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-20, 20)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.Rate = rate
	e.LightInfluence = 0.8
	e.Parent = parent
end

local FOAM_STYLE: SheetStyle = { color = Color3.fromRGB(236, 243, 248), transparency = 0.08, texTransparency = 0.2, lift = 1.4, speed = 46 }
local VEIL_STYLE: SheetStyle = { color = Color3.fromRGB(210, 228, 240), transparency = 0.45, texTransparency = 0.35, lift = 2.6, speed = 60 }
local ROAD_STYLE: SheetStyle = { color = Color3.fromRGB(205, 228, 240), transparency = 0.3, texTransparency = 0.15, lift = 0.9, speed = 22 }

function Challenges.waterfall(ctx: Ctx)
	local m = model(ctx, "Challenge_Waterfall")
	local hard = ctx.variant == "hard"
	local width = if hard then 40 else 16 -- вдоль дороги
	-- течение мешает, но не сносит (решение автора 29.10.2026): держи руль против потока
	local strength = if hard then 0.32 else 0.14 -- доля веса машины
	-- погодные ивенты: зимой водопад замёрз (течения нет, на дороге лёд), в паводок течение сильнее
	local event = workspace:GetAttribute("Event")
	local frozen = event == "winter"
	if event == "flood" then
		strength = strength * 1.4
	end
	-- дно ручья на дороге: камень (скользкий базальт на сложном)
	local terrain = workspace.Terrain
	local bed = if frozen then Enum.Material.Glacier elseif hard then Enum.Material.Basalt else Enum.Material.Rock
	for t = -width / 2, width / 2, 4 do
		for sOff = -ctx.roadHalf - 8, ctx.roadHalf + 4, 4 do
			local p = at(ctx, t, sOff)
			local region = Region3.new(p - Vector3.new(3, 8, 3), p + Vector3.new(3, 4, 3)):ExpandToGrid(4)
			for _, mat in { Enum.Material.Ground, Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Rock, Enum.Material.Mud, Enum.Material.Salt, Enum.Material.Snow } do
				terrain:ReplaceMaterial(region, 4, mat, bed)
			end
		end
	end
	-- сам поток (фото автора): широкий белый каскад сверху по скале прямо на дорогу, вода
	-- растекается по полотну и срывается с края вниз
	local function surfaceAt(alongOff: number, inOff: number): Vector3
		local q = at(ctx, alongOff, inOff)
		return Vector3.new(q.X, ctx.heightAt(q.X, q.Z), q.Z)
	end
	local foamStyle, veilStyle, roadStyle = FOAM_STYLE, VEIL_STYLE, ROAD_STYLE
	if frozen then
		-- замёрзший каскад: голубоватый лёд, пена не бежит
		foamStyle = { color = Color3.fromRGB(205, 232, 245), transparency = 0.15, texTransparency = 0.6, lift = 0.7, speed = 0 }
		veilStyle = { color = Color3.fromRGB(180, 215, 235), transparency = 0.5, texTransparency = 0.8, lift = 1.8, speed = 0 }
		roadStyle = { color = Color3.fromRGB(200, 228, 242), transparency = 0.3, texTransparency = 0.8, lift = 0.3, speed = 0 }
	end
	local function fall(alongOff: number, wTop: number, wBottom: number, topIn: number)
		local pts = {}
		-- точки часто и по самому высокому месту поперёк потока: иначе камень проступает сквозь воду
		for inOff = topIn, ctx.roadHalf - 2, -3 do
			local best = surfaceAt(alongOff, inOff)
			for _, side in { -0.35, 0.35 } do
				local q = surfaceAt(alongOff + side * wTop, inOff)
				if q.Y > best.Y then
					best = Vector3.new(best.X, q.Y, best.Z)
				end
			end
			table.insert(pts, best)
		end
		table.insert(pts, surfaceAt(alongOff, ctx.roadHalf - 2))
		waterSheet(m, pts, wTop, wBottom, "Fall", foamStyle)
		waterSheet(m, pts, wTop * 1.15, wBottom * 1.2, "FallVeil", veilStyle)
		-- брызги по всей высоте каскада (замёрзший без брызг)
		for k = 1, if frozen then 0 else #pts, 8 do
			local spot = MapKit.marker(m, "FallMist", Vector3.new(wTop + (wBottom - wTop) * k / #pts, 2, 4), CFrame.new(pts[k] + Vector3.new(0, 3, 0)))
			mist(spot, 4, 9, 2.5, 3)
		end
	end
	local topIn = ctx.roadHalf + (if hard then 140 else 100)
	-- русло (автор 29.10.2026: вода по ровной стене выглядела отстойно): тёмное мокрое
	-- каменное дно, по берегам валуны.
	local STONE = Color3.fromRGB(118, 112, 104)
	local boulders: { { p: Vector3, r: number } } = {}
	local function channel(alongOff: number, w: number, top: number)
		for inOff = ctx.roadHalf + 1, top, 3 do
			local p = surfaceAt(alongOff, inOff)
			-- дно русла: мокрый тёмный камень (не вырезаем: на крутом склоне вырезка давала дыры)
			local region = Region3.new(p - Vector3.new(w / 2, 6, w / 2), p + Vector3.new(w / 2, 3, w / 2)):ExpandToGrid(4)
			for _, mat in { Enum.Material.Ground, Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Rock, Enum.Material.Mud, Enum.Material.Salt, Enum.Material.Snow } do
				terrain:ReplaceMaterial(region, 4, mat, bed)
			end
			if (inOff - ctx.roadHalf) % 9 < 3 then
				for _, side in { -1, 1 } do
					local r = ctx.rng:NextNumber(2.5, 5.5) * (0.6 + 0.4 * w / 18)
					table.insert(boulders, { p = p + ctx.along * side * (w / 2 + r * 0.3) + Vector3.new(0, r * 0.15, 0), r = r })
				end
			end
		end
	end
	channel(0, width * 0.7, topIn)
	channel(width * 0.5 + 8, math.max(6, width * 0.3), topIn - 30)
	fall(0, width * 0.45, width * 0.95, topIn)
	-- второй поток рядом (как на фото), поменьше
	fall(width * 0.5 + 8, width * 0.15, width * 0.35, topIn - 30)
	for _, b in boulders do
		local rock = MapKit.part(m, "Boulder", Vector3.new(b.r, b.r, b.r), CFrame.new(b.p) * CFrame.Angles(0, ctx.rng:NextNumber(0, 3), 0), STONE, Enum.Material.Slate)
		rock.Shape = Enum.PartType.Ball
	end
	-- вода по дороге (вся ширина потока) и срыв с края
	local road = { surfaceAt(0, ctx.roadHalf - 2), surfaceAt(0, 0), surfaceAt(0, -ctx.roadHalf - 2) }
	waterSheet(m, road, width * 1.1, width * 1.25, "Stream", roadStyle)
	local lower = {}
	for inOff = -ctx.roadHalf - 2, -ctx.roadHalf - 90, -6 do
		table.insert(lower, surfaceAt(0, inOff))
	end
	waterSheet(m, lower, width * 1.1, width * 0.8, "Fall", foamStyle)
	-- облако брызг там, где каскад бьёт о дорогу, и над срывом
	local base = MapKit.marker(m, "SplashTop", Vector3.new(width, 4, 10), CFrame.lookAt(surfaceAt(0, ctx.roadHalf - 4) + Vector3.new(0, 3, 0), surfaceAt(0, ctx.roadHalf - 4) + Vector3.new(0, 3, 0) + ctx.along))
	mist(base, if hard then 28 else 16, if hard then 22 else 15, 3.5, 6)
	local splashUp = base
	local edge = MapKit.marker(m, "SplashEdge", Vector3.new(width, 3, 6), CFrame.lookAt(surfaceAt(0, -ctx.roadHalf - 4) + Vector3.new(0, 2, 0), surfaceAt(0, -ctx.roadHalf - 4) + Vector3.new(0, 2, 0) + ctx.along))
	mist(edge, if hard then 25 else 12, 16, 3, 5)
	-- мелкие брызги над водой на дороге
	local roadSpray = MapKit.marker(m, "RoadSpray", Vector3.new(width, 1, 2 * ctx.roadHalf), CFrame.lookAt(surfaceAt(0, 0) + Vector3.new(0, 1, 0), surfaceAt(0, 0) + Vector3.new(0, 1, 0) + ctx.along))
	mist(roadSpray, if hard then 20 else 10, 5, 1.5, 3)
	-- шум воды
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://9112853422"
	sound.Looped = true
	sound.Volume = if hard then 0.9 else 0.6
	sound.PlaybackSpeed = 0.7
	sound.RollOffMaxDistance = 160
	sound.Parent = splashUp
	sound:Play()
	if frozen then
		for _, d in m:GetDescendants() do
			if d:IsA("ParticleEmitter") then
				d.Enabled = false
			elseif d:IsA("Sound") then
				d:Destroy()
			end
		end
		signAhead(ctx, m, "Водопад замёрз! На дороге лёд, езжай медленно")
		return
	end
	-- зона течения: смотрит туда, куда сносит (к обрыву)
	local c = at(ctx, 0, -4, 3)
	local zone = MapKit.marker(m, "WaterCurrent", Vector3.new(width, 10, 2 * ctx.roadHalf + 14), CFrame.lookAt(c, c - ctx.inward))
	zone:SetAttribute("Strength", strength)
	CollectionService:AddTag(zone, "WaterCurrent")
	-- деревья за потоком по обе стороны дороги (для троса) на сложном
	if hard then
		for _, t in { -width / 2 - 14, width / 2 + 14, width / 2 + 30 } do
			local p = at(ctx, t, ctx.roadHalf + 8)
			MapKit.tree(m, Vector3.new(p.X, ctx.heightAt(p.X, p.Z) - 1, p.Z), 1.2, ctx.rng)
		end
		-- столб сразу за потоком у стены: дотягивается трос с края воды
		post(ctx, m, width / 2 + 6, ctx.roadHalf - 3)
	end
	signAhead(ctx, m, if hard then "Водопад! Течение сносит к обрыву, камень скользкий: трос (E) к дереву или скале за потоком" else "Ручей через дорогу! Течение тянет к краю, езжай поперёк и держи руль")
end

---------------------------------------------------------------- зона 3: ледяной мост
function Challenges.iceBridge(ctx: Ctx)
	local m = model(ctx, "Challenge_IceBridge")
	local hard = ctx.variant == "hard"
	local half = (ctx.gapHalf or 20) + 9
	local width = if hard then 12 else 24 -- ~1.5 и ~3 ширины машины
	local c = Vector3.new(ctx.pos.X, ctx.pos.Y - 1.5, ctx.pos.Z)
	local cf = CFrame.lookAt(c, c + ctx.along)
	if hard then
		-- чуть наклонён к обрыву (внешний край ниже)
		local tilt = if ctx.inward:Dot(cf.RightVector) > 0 then 1 else -1
		cf *= CFrame.Angles(0, 0, math.rad(4 * tilt))
	end
	local slab = MapKit.part(m, "IceDeck", Vector3.new(width, 3, half * 2), cf, Color3.fromRGB(190, 225, 245), Enum.Material.Glacier)
	slab.Transparency = 0.1
	-- под перемычкой сосульки (вид)
	for k = -3, 3 do
		local ic = MapKit.part(m, "Icicle", Vector3.new(width * 0.7, 6, 3), cf * CFrame.new(0, -4, k * half / 4), Color3.fromRGB(200, 230, 250), Enum.Material.Glacier)
		ic.CanCollide = false
	end
	post(ctx, m, half + 8, ctx.roadHalf - 5)
	signAhead(ctx, m, if hard then "Узкий ледяной мост без перил! Медленно и ровно. Можно страховаться тросом" else "Ледяной мост! Без перил, скользко: медленно, по центру")
end

---------------------------------------------------------------- зона 3: хрупкий снежный мост
function Challenges.snowBridge(ctx: Ctx)
	local m = model(ctx, "Challenge_SnowBridge")
	local hard = ctx.variant == "hard"
	local half = (ctx.gapHalf or 10) + 3
	local count = if hard then 5 else 3
	local width = if hard then 14 else 20
	local segLen = half * 2 / count
	for k = 1, count do
		local a = -half + (k - 0.5) * segLen
		local c = Vector3.new(ctx.pos.X, ctx.pos.Y - 1.2, ctx.pos.Z) + ctx.along * a
		local seg = MapKit.part(m, "SnowSegment" .. k, Vector3.new(width, 2.4, segLen + 0.05), CFrame.lookAt(c, c + ctx.along), Color3.fromRGB(235, 240, 248), Enum.Material.Snow)
		seg:SetAttribute("Durability", if hard then 35 else 100)
		seg:SetAttribute("MaxDurability", if hard then 35 else 100)
		CollectionService:AddTag(seg, "SnowBridgeSegment")
	end
	m:SetAttribute("MaxCars", if hard then 1 else 4)
	-- полка-объезд всегда есть (лёд в рельефе)
	signAhead(ctx, m, if hard then "Хрупкий снежный мост! По одному, плавно и без остановок" else "Снежный мост над трещиной: не буксуй и не останавливайся")
end

return Challenges
