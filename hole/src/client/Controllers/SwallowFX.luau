-- Яма и падение в неё на настоящей физике Roblox (как в Hole.io).
-- Дыра ничего не засасывает: это яма в полу. Вокруг своей дыры земля по-настоящему вырезана
-- (WorldRenderer.cutGround), внизу тёмные стенки и чёрное дно, поэтому падающее видно внутри.
-- Когда центр тяжести предмета оказался над ямой, предмет отдают физике: невидимая коробка его
-- размера. Та часть, что над ямой, теряет опору, предмет сам кренится и опрокидывается через край.
-- Коробка чуть меньше модели (влезает в шар FIT_BALL от диаметра дыры): раз по правилам предмет
-- влезает, он всегда проходит в яму в любом повороте и не застревает краями на ободе.
--
-- Физику считаем в координатах дыры: у каждой дыры своя невидимая "лаборатория" (пол с вырезом
-- и стенки) далеко в стороне от мира. Модель каждый кадр ставится туда, где коробка, со сдвигом на
-- текущее место дыры. Поэтому то, что уже падает, едет вместе с ямой и не остаётся позади.
-- Видимая яма (стенки, дно) только для красоты и ни с чем не сталкивается.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local SwallowFX = {}

local View, HoleVisuals, WorldRenderer

local SIDES = 24 -- сколько плит в кольце вокруг ямы
local DEPTH = 1.6 -- глубина ямы в размерах дыры
local WALL_IN = 0.9 -- стенка ямы от 0.9 до 1.0 радиуса: её верх прячет кольцо обода
local GRAVITY = 12 -- сила тяжести в размерах дыры за с² (меньше = падает плавнее)
local FRICTION = 0.5
-- застрял поперёк ямы дольше: не провалился, вылезает обратно на своё место (очков нет).
-- Пока висит, дыра может подрасти от другой еды, и тогда он провалится сам
local STUCK_TIME = 5
local MAX_TIME = 10 -- чужие и прочие без очков: просто убрать
-- физическая коробка предмета целиком влезает в шар такого диаметра (в размерах дыры).
-- Меньше 1: всё, что можно съесть, точно проходит в яму. Больше: крупное чаще застревает поперёк
local FIT_BALL = 0.92
-- помощь застрявшим: если предмет за столько секунд не ушёл под пол, его мягко тянет к центру ямы
-- и вниз (сильнее с каждой секундой). Так ничего не висит на краю, даже если физика его "усыпила"
local ASSIST_AFTER = 0.15
local ASSIST_PULL = 6 -- сила тяги к центру, в размерах дыры за с²
-- засасывание: всё, что лежит у края или дальше (мелочь от магнита), не катится по полу физикой,
-- а плавно и с ускорением въезжает в яму (наклоняясь внутрь) и только там отдаётся физике.
-- Раньше такие предметы на мгновение "отъезжали" вместе с дырой, стояли и потом залетали
local SUCK_FROM = 0.75 -- центр дальше этой доли радиуса: засасываем
local SUCK_TIME = 0.14 -- сек на засасывание у самого края
local SUCK_PER_D = 0.12 -- плюс сек за каждый диаметр дыры расстояния (магнит тянет издалека)
local SUCK_TILT = math.rad(35) -- насколько предмет наклоняется к яме, пока его тянет
-- стенки сверху вниз: всё темнее
local WALL_BANDS = {
	{ 0.22, Color3.fromRGB(46, 44, 58) },
	{ 0.3, Color3.fromRGB(22, 21, 30) },
	{ 0.48, Color3.fromRGB(6, 6, 9) },
}

local folder = Instance.new("Folder")
folder.Name = "Pits"

local function newPart(collide: boolean, visible: boolean): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = collide
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = visible
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = if visible then 0 else 1
	p.CustomPhysicalProperties = PhysicalProperties.new(1, FRICTION, 0.05, 1, 1)
	p.Parent = folder
	return p
end

-- кольцо плит вокруг центра c: внутренний радиус r0, ширина w, плиты от y0 вниз на высоту h
local function ring(parts: { Part }, first: number, c: Vector3, r0: number, w: number, y0: number, h: number)
	local tan = math.tan(math.pi / SIDES)
	for i = 1, SIDES do
		local a = (i - 1) / SIDES * math.pi * 2
		local n = Vector3.new(math.cos(a), 0, math.sin(a))
		local p = parts[first + i - 1]
		p.Size = Vector3.new(2 * (r0 + w) * tan * 1.06, h, w)
		p.CFrame = CFrame.fromMatrix(c + n * (r0 + w / 2) + Vector3.new(0, y0 - h / 2, 0), Vector3.new(-n.Z, 0, n.X), Vector3.yAxis)
	end
end

---------------------------------------------------------------------
-- видимая яма (только своя)

local pit: { parts: { Part }, bottom: Part }? = nil

local function showPit(c: Vector3?, d: number)
	if not c then
		if pit then
			for _, p in pit.parts do
				p:Destroy()
			end
			pit.bottom:Destroy()
			pit = nil
		end
		return
	end
	if not pit then
		local parts = {}
		for b = 1, #WALL_BANDS do
			for _ = 1, SIDES do
				local p = newPart(false, true)
				p.Color = WALL_BANDS[b][2]
				table.insert(parts, p)
			end
		end
		local bottom = newPart(false, true)
		bottom.Shape = Enum.PartType.Cylinder
		bottom.Color = Color3.new(0, 0, 0)
		bottom.CastShadow = false
		pit = { parts = parts, bottom = bottom }
	end
	local cur = pit :: { parts: { Part }, bottom: Part }
	local r = d / 2
	local y = 0
	for b, band in WALL_BANDS do
		local h = d * DEPTH * band[1]
		ring(cur.parts, (b - 1) * SIDES + 1, c, r * WALL_IN, r * (1 - WALL_IN), -y, h)
		y += h
	end
	cur.bottom.Size = Vector3.new(0.05, d * 1.2, d * 1.2)
	cur.bottom.CFrame = CFrame.new(c - Vector3.new(0, d * DEPTH, 0)) * CFrame.Angles(0, 0, math.pi / 2)
end

---------------------------------------------------------------------
-- лаборатории физики (по одной на дыру, в которую что-то падает)

type Lab = {
	origin: CFrame, -- центр выреза на уровне пола
	parts: { Part },
	d: number, -- диаметр, под который построена
	last: Vector3?, -- где была дыра в прошлом кадре (для скорости)
	vel: Vector3,
	used: number,
}
local labs: { [number]: Lab } = {}
local labCount = 0

local function buildLab(lab: Lab, d: number)
	local r = d / 2
	local o = lab.origin.Position
	-- пол вокруг выреза и стенки ямы на всю глубину
	ring(lab.parts, 1, o, r, r * 4 + 1, 0, math.max(r * 0.1, 0.02))
	-- стенки ровно по краю выреза (видимые стоят чуть внутри, но они ни с чем не сталкиваются)
	ring(lab.parts, SIDES + 1, o, r, r * 0.3, 0, d * DEPTH)
	lab.d = d
end

local function labFor(userId: number, d: number): Lab
	local lab = labs[userId]
	if not lab then
		labCount += 1
		lab = {
			origin = CFrame.new(6000 + labCount * 500, 3000, 0),
			parts = {},
			d = 0,
			vel = Vector3.zero,
			used = os.clock(),
		}
		for i = 1, SIDES * 2 do
			lab.parts[i] = newPart(true, false)
		end
		labs[userId] = lab
	end
	-- дыра растёт, пока ест: перестраиваем, если заметно поменялась
	if math.abs(lab.d - d) > d * 0.03 then
		buildLab(lab, d)
	end
	return lab
end

local function removeLab(userId: number)
	local lab = labs[userId]
	if lab then
		for _, p in lab.parts do
			p:Destroy()
		end
		labs[userId] = nil
	end
end

---------------------------------------------------------------------

type Fall = {
	m: Model,
	box: Part,
	offset: CFrame, -- коробка → опора модели
	user: number,
	t: number,
	done: (Model) -> (),
	onDeep: (() -> ())?, -- упал достаточно глубоко: засчитать
	onOut: (() -> ())?, -- не провалился: вернуть предмет
	d0: number?, -- где был центр в начале (в диаметрах дыры), для отладки
	suck: { from: CFrame, to: Vector3, axis: Vector3, dur: number }?, -- засасывание (без физики)
}
local falling: { Fall } = {}
local growing: { { m: Model, it: any, t: number } } = {}

local function holeAt(userId: number): (Vector3?, number?)
	local center, size = HoleVisuals.posOf(userId)
	if not center or not size then
		return nil, nil
	end
	return View.toRender(center.X, Config.GroundY, center.Y), View.len(size)
end

-- m может быть nil (предмет не был нарисован): тогда ничего не показываем
-- onDeep зовётся, когда предмет провалился глубоко (только тогда даются очки),
-- onOut, когда застрял и так и не упал (предмет надо вернуть)
function SwallowFX.swallow(
	m: Model?,
	it,
	_itemSize: number,
	userId: number,
	done: ((Model) -> ())?,
	onDeep: (() -> ())?,
	onOut: (() -> ())?
)
	if not m then
		if onDeep then
			onDeep()
		end
		return
	end
	local c, d = holeAt(userId)
	if not c or not d then
		(done or WorldRenderer.give)(m)
		if onDeep then
			onDeep()
		end
		return
	end
	local lab = labFor(userId, d)
	lab.used = os.clock()
	local bbCF, bbSize = m:GetBoundingBox()
	local rel = CFrame.new(c):Inverse() * bbCF
	local box = Instance.new("Part")
	-- рамка модели с торчащими лапками и усиками шире самого предмета: ужимаем коробку,
	-- чтобы она в любом повороте пролезала в дыру
	local fit = math.min(1, d * FIT_BALL / math.max(bbSize.Magnitude, 1e-6))
	local bs = bbSize * fit
	box.Size = Vector3.new(math.max(bs.X, 0.02), math.max(bs.Y, 0.02), math.max(bs.Z, 0.02))
	box.Transparency = 1
	box.CanCollide = true
	box.CanQuery = false
	box.CanTouch = false
	box.CastShadow = false
	box.CustomPhysicalProperties = PhysicalProperties.new(1, FRICTION, 0.05, 1, 1)
	box.CFrame = lab.origin * rel
	box.Parent = folder
	-- для дыры предмет едет навстречу (она на него наехала), плюс лёгкий толчок к центру.
	-- Мелочь с магнитом лежит дальше края: ей хватает скорости докатиться до ямы
	local g = GRAVITY * d
	local flat = Vector3.new(rel.Position.X, 0, rel.Position.Z)
	local dist = flat.Magnitude
	local dir = if dist > 1e-6 then -flat / dist else Vector3.zero
	local need = math.max(0, dist - d / 2 + bbSize.X * 0.3)
	local speed = math.max(d * 0.2, math.sqrt(2 * FRICTION * g * need) * 1.25)
	local into = -lab.vel
	into = Vector3.new(into.X, 0, into.Z)
	if into.Magnitude > d * 2 then
		into = into.Unit * d * 2
	end
	box.AssemblyLinearVelocity = dir * speed + into * 0.5

	-- у края или дальше: засасываем. Цель: точка, где коробка целиком над ямой, чуть ниже пола
	local suck = nil
	if dist > d / 2 * SUCK_FROM then
		local half = math.max(box.Size.X, box.Size.Z) * 0.5
		local rt = math.clamp(d / 2 * 0.85 - half, 0, dist)
		local to = dir * rt + Vector3.new(0, rel.Position.Y - box.Size.Y * 0.4, 0)
		suck = {
			from = rel,
			to = to,
			axis = Vector3.new(dir.Z, 0, -dir.X), -- поворот вокруг этой оси клонит верх к центру
			dur = SUCK_TIME + SUCK_PER_D * math.max(0, dist - d / 2) / d,
		}
		box.Anchored = true
	end

	table.insert(falling, {
		m = m,
		box = box,
		offset = bbCF:Inverse() * m:GetPivot(),
		user = userId,
		t = 0,
		done = done or WorldRenderer.give,
		onDeep = onDeep,
		onOut = onOut,
		d0 = dist / d,
		suck = suck,
	})
	WorldRenderer.lean[it.id] = nil
end

function SwallowFX.grow(m: Model, it)
	table.insert(growing, { m = m, it = it, t = 0 })
end

function SwallowFX.busy(): number
	return #falling
end

function SwallowFX.init(_, controllers)
	View = controllers.View
	HoleVisuals = controllers.HoleVisuals
	WorldRenderer = controllers.WorldRenderer
end

-- how: "deep" провалился (засчитать), "out" не провалился (вернуть), nil просто убрать
local function finish(i: number, how: string?)
	local a = falling[i]
	table.remove(falling, i)
	-- в Studio считаем, как кончились падения и сколько длились (проверка застреваний)
	if RunService:IsStudio() then
		local key = "H_Fall_" .. (how or "none")
		workspace:SetAttribute(key, (workspace:GetAttribute(key) or 0) + 1)
		workspace:SetAttribute("H_FallMaxT", math.max(workspace:GetAttribute("H_FallMaxT") or 0, a.t))
		workspace:SetAttribute("H_FallSumT", (workspace:GetAttribute("H_FallSumT") or 0) + a.t)
		if how == "out" then
			local lab = labs[a.user]
			local rel = if lab then lab.origin:Inverse() * a.box.CFrame else CFrame.new()
			local dd = if lab then lab.d else 1
			local line = string.format(
				"t%.1f d0=%.2f flat=%.2f y=%.2f box=%.2f v=%.2f|",
				a.t,
				a.d0 or -1,
				Vector3.new(rel.Position.X, 0, rel.Position.Z).Magnitude / dd,
				rel.Position.Y / dd,
				a.box.Size.Magnitude / dd,
				a.box.AssemblyLinearVelocity.Magnitude / dd
			)
			workspace:SetAttribute("H_FallOutLog", string.sub((workspace:GetAttribute("H_FallOutLog") or "") .. line, -1500))
		end
	end
	a.box:Destroy()
	a.done(a.m)
	-- "deep" или убрали без проверки (сменился масштаб, дыры нет): засчитать, не теряем упавшее
	if how == "out" then
		if a.onOut then
			a.onOut()
		end
	elseif a.onDeep then
		a.onDeep()
	end
end

-- самая высокая точка коробки над полом ямы (в осях лаборатории)
local function topY(rel: CFrame, size: Vector3): number
	local r = rel.RightVector
	local u = rel.UpVector
	local l = rel.LookVector
	return rel.Position.Y + 0.5 * (math.abs(r.Y) * size.X + math.abs(u.Y) * size.Y + math.abs(l.Y) * size.Z)
end

-- nil = ещё падает, иначе как закончить
local function step(a: Fall, dt: number): string?
	a.t += dt
	local lab = labs[a.user]
	local c, d = holeAt(a.user)
	if not lab or not c or not d then
		return "gone"
	end
	local s = a.suck
	if s then
		-- засасывание: с ускорением к цели, наклоняясь к яме; в конце отдаём физике с разгоном вниз
		local f = math.min(a.t / s.dur, 1)
		local e = f * f
		local p = s.from.Position:Lerp(s.to, e)
		local tilt = if s.axis.Magnitude > 1e-6 then CFrame.fromAxisAngle(s.axis.Unit, SUCK_TILT * e) else CFrame.new()
		local cf = CFrame.new(p) * tilt * s.from.Rotation
		a.box.CFrame = lab.origin * cf
		a.m:PivotTo(CFrame.new(c) * cf * a.offset)
		if f >= 1 then
			a.suck = nil
			a.box.Anchored = false
			local flat = Vector3.new(s.to.X - s.from.X, 0, s.to.Z - s.from.Z)
			local v = if s.dur > 0 then flat / s.dur else Vector3.zero
			a.box.AssemblyLinearVelocity = v * 0.5 - Vector3.new(0, d * 2, 0)
			a.t = ASSIST_AFTER -- дальше обычное падение (тяга к центру сразу включена)
		end
		return nil
	end
	local rel = lab.origin:Inverse() * a.box.CFrame
	-- провалился: целиком ниже пола или почти у дна
	if topY(rel, a.box.Size) < -lab.d * 0.05 or rel.Position.Y < -lab.d * DEPTH * 0.8 then
		return "deep"
	end
	local flatV = Vector3.new(rel.Position.X, 0, rel.Position.Z)
	local flat = flatV.Magnitude
	-- ещё на уровне пола: тянем к центру ямы и вниз, тяга растёт со временем
	if a.t > ASSIST_AFTER and rel.Position.Y > -lab.d * 0.5 then
		local k = math.min((a.t - ASSIST_AFTER) * 2, 3) * ASSIST_PULL * lab.d * dt
		local toC = if flat > 1e-6 then -flatV / flat else Vector3.zero
		a.box.AssemblyLinearVelocity += toC * k + Vector3.new(0, -k * 0.5, 0)
	end
	-- так и не провалился (тяга к центру не помогла): вернуть на место. Раньше возвращали уже через
	-- секунду, если предмет остановился на полу у края, и мелочь от магнита часто "застревала"
	-- мелочь (её тянет магнит) засчитываем, даже если она так и не докатилась: по правилам она съедена
	if a.t > STUCK_TIME * 0.6 and a.box.Size.Magnitude < lab.d * 0.3 then
		return "deep"
	end
	if a.t > STUCK_TIME then
		return if a.onDeep then "out" else (if a.t > MAX_TIME then "gone" else nil)
	end
	a.m:PivotTo(CFrame.new(c) * rel * a.offset)
	return nil
end

-- своя яма: вызывает HoleVisuals сразу после того, как поставил обод, чтобы вырез не отставал
function SwallowFX.ownPit(_dt: number)
	local me = Players.LocalPlayer
	local c, d = holeAt(me.UserId)
	if c and d and not me:GetAttribute("Dead") then
		showPit(c, d)
		WorldRenderer.cutGround(c, d / 2)
		-- в Studio можно замедлить падение для проверки: атрибут workspace H_FallSlow (например 10)
		local slow = if RunService:IsStudio() then workspace:GetAttribute("H_FallSlow") or 1 else 1
		workspace.Gravity = GRAVITY * d / slow
	else
		showPit(nil, 0)
		WorldRenderer.cutGround(nil, 0)
	end
end

function SwallowFX.start()
	folder.Parent = workspace
	-- масштаб вида сменился: физика считала в старых размерах, просто дороняем всё сразу
	View.changed.Event:Connect(function()
		for i = #falling, 1, -1 do
			finish(i)
		end
		for _, lab in labs do
			lab.last = nil
			lab.d = 0
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		-- скорость каждой дыры (нужна для толчка), размер лаборатории, уборка пустых
		for user, lab in labs do
			local c, d = holeAt(user)
			if c and d then
				if lab.last and dt > 0 then
					lab.vel = lab.vel:Lerp((c - lab.last) / dt, 0.5)
				end
				lab.last = c
				labFor(user, d)
			end
			local busy = false
			for _, a in falling do
				if a.user == user then
					busy = true
					break
				end
			end
			if busy then
				lab.used = now
			elseif now - lab.used > 3 then
				removeLab(user)
			end
		end
		-- своя лаборатория живёт всегда: скорость дыры известна до первого предмета
		local me = Players.LocalPlayer.UserId
		if not labs[me] then
			local _, d = holeAt(me)
			if d then
				labFor(me, d)
			end
		elseif labs[me] then
			labs[me].used = now
		end

		for i = #falling, 1, -1 do
			local how = step(falling[i], dt)
			if how then
				finish(i, how)
			end
		end

		for i = #growing, 1, -1 do
			local g = growing[i]
			g.t += dt
			local a = math.min(g.t / 0.4, 1)
			-- небольшой "пружинящий" перелёт
			local f = if a < 0.7 then a / 0.7 * 1.12 else 1.12 - 0.12 * (a - 0.7) / 0.3
			if g.m.Parent then
				g.m:ScaleTo(math.max(View.len(WorldRenderer.itemSize(g.it)) * math.max(f, 0.05), 0.0005))
				local gx, gz, gy, gyaw = WorldRenderer.posOf(g.it)
				g.m:PivotTo(CFrame.new(View.toRender(gx, Config.GroundY + gy, gz)) * CFrame.Angles(0, gyaw, 0))
			end
			if a >= 1 then
				table.remove(growing, i)
			end
		end
	end)
end

return SwallowFX
