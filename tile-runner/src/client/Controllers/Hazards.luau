-- Опасности на клиенте: рисуем и проверяем, задел ли игрок.
-- Сервер ставит на плитку место опасности (HazKind, HazP, HazX, HazW, HazSide, HazSafeP)
-- и время срабатывания HazT0 (время сервера). Дальше по часам сервера:
--   0 .. Warn          предупреждение: красная рамка и «!» (у поезда мигает светофор)
--   Шкафчики:   падают сразу после начала предупреждения и к LockerFallAt уже лежат поперёк
--               дороги: перепрыгни, иначе стан (пока падают, не бьют: только лежащие)
--   Лампа:       ряд ламп дневного света падает на цепях с фермы и повисает на высоте головы:
--               проскользи под ними (C), стоя или в прыжке не пройти. Проскользил = трюк Slide
--   Warn ..            сама опасность: столб огня
--   Поезд: сразу гудок, едет по рельсам на асфальте поперёк всей дороги со стороны HazSide
--          в сторону -HazSide и не останавливается. Скорость подстраивает под игрока: хвост
--          проходит середину дыры как раз к его прибегу (сторона HazSide свободна, на -HazSide
--          ещё вагоны), потом поезд уезжает за край дороги
-- Пока идёт предупреждение, сверху экрана крупная надпись, что впереди (шкафчики, огонь, поезд).
-- Задел: сообщаем серверу (он сбросит скорость и комбо), сами откидываемся назад и стоим StunSeconds.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Ui = require(script.Parent.Parent.Ui)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Models = require(Shared.Models)
local Net = require(Shared.Net)

local Hazards = {}

local player = Players.LocalPlayer
local HZ = Config.Hazards
local RED = Color3.fromRGB(255, 40, 40)
local ROAD = Config.Track.RoadHalfWidth
-- поезд: от асфальта до TrainTop над крышами; центр по высоте, длина состава
local GROUND = Config.Locations.Parking.GroundY + 0.5 + 1.4 -- верх рельсов
local TRAIN_H = HZ.TrainTop - GROUND
local TRAIN_Y = GROUND + TRAIN_H / 2
local TRAIN_START = ROAD + 75 -- откуда въезжает нос (от оси дороги, со стороны HazSide)
local TRAIN_LEN = 0
for _, len in HZ.TrainCars do
	TRAIN_LEN += len + 0.6
end

type Entry = {
	part: BasePart,
	kind: string,
	t0: number,
	p: number,
	x: number,
	w: number,
	side: number,
	safeP: number,
	index: number,
	frame: { BasePart },
	mark: BillboardGui?,
	body: { BasePart },
	lights: { BasePart },
	fire: Fire?,
	models: { Moving }, -- модели из Blender (если есть), иначе body
	hit: boolean,
	slid: boolean, -- лампа: уже проскользил под ней
	sounded: boolean, -- звук срабатывания уже был
	tail: number, -- поезд: где хвост по ширине дороги (нос впереди по ходу, в сторону -side)
	speed: number, -- поезд: текущая скорость
	lastT: number?,
}

-- движущаяся модель: держим её за центр, rot = поворот, k = где pivot относительно центра
type Moving = { m: Model, rot: CFrame, k: CFrame, len: number }

local entries: { [BasePart]: Entry } = {}

local function newPart(parent: Instance, props: { [string]: any }): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function at(x: number, y: number, p: number): CFrame
	return CFrame.new(State.origin() + Vector3.new(x, y, -p))
end

local function addModel(e: Entry, name: string, rot: CFrame, opts, len: number): boolean
	local m = Models.place(name, rot, e.part, opts)
	if not m then
		return false
	end
	local center = m:GetBoundingBox()
	table.insert(e.models, { m = m, rot = rot, k = center:ToObjectSpace(m:GetPivot()), len = len })
	return true
end

local function moveModel(mm: Moving, x: number, y: number, p: number)
	mm.m:PivotTo(at(x, y, p) * mm.rot * mm.k)
end

local CONTAINER_COLORS = {
	Color3.fromRGB(70, 75, 85),
	Color3.fromRGB(40, 90, 150),
	Color3.fromRGB(150, 60, 40),
	Color3.fromRGB(60, 120, 70),
}

-- красная рамка зоны удара (sx поперёк, sp вдоль дорожки) и «!» над ней
local function warning(e: Entry, sx: number, sp: number, y: number, cx: number?)
	local x0 = cx or e.x
	local t = 0.4
	local bars = {
		{ Vector3.new(sx, 0.15, t), 0, sp / 2 },
		{ Vector3.new(sx, 0.15, t), 0, -sp / 2 },
		{ Vector3.new(t, 0.15, sp), sx / 2, 0 },
		{ Vector3.new(t, 0.15, sp), -sx / 2, 0 },
	}
	for _, b in bars do
		table.insert(
			e.frame,
			newPart(e.part, {
				Name = "HazFrame",
				Size = b[1],
				CFrame = at(x0 + b[2], y, e.p + b[3]),
				Color = RED,
				Material = Enum.Material.Neon,
			})
		)
	end
	local fill = newPart(e.part, {
		Name = "HazFill",
		Size = Vector3.new(sx, 0.1, sp),
		CFrame = at(x0, y - 0.02, e.p),
		Color = RED,
		Material = Enum.Material.Neon,
		Transparency = 0.7,
	})
	table.insert(e.frame, fill)
	local anchor = newPart(e.part, {
		Name = "HazMark",
		Size = Vector3.new(1, 1, 1),
		CFrame = at(x0, y + 7, e.p),
		Transparency = 1,
	})
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 120)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	gui.Parent = anchor
	local l = Ui.label({
		Size = UDim2.fromScale(1, 1),
		Text = "!",
		TextColor3 = RED,
		Parent = gui,
	})
	Ui.stroke(l, 4)
	e.mark = gui
end

local function build(part: BasePart): Entry
	local e: Entry = {
		part = part,
		kind = part:GetAttribute("HazKind"),
		t0 = part:GetAttribute("HazT0"),
		p = part:GetAttribute("HazP"),
		x = part:GetAttribute("HazX"),
		w = part:GetAttribute("HazW"),
		side = part:GetAttribute("HazSide") or 1,
		safeP = part:GetAttribute("HazSafeP"),
		index = part:GetAttribute("I"),
		frame = {},
		mark = nil,
		body = {},
		lights = {},
		fire = nil,
		models = {},
		hit = false,
		slid = false,
		sounded = false,
		tail = 0,
		speed = 0,
		lastT = nil,
	}
	if e.kind == "Locker" then
		warning(e, e.w, 4.5, 0.1)
		-- шкафчики из Blender лежат на спине дверцами вверх
		if
			addModel(
				e,
				"LockerBank",
				CFrame.Angles(math.pi / 2, 0, 0),
				{ size = Vector3.new(e.w, 4, HZ.LockerHeight) },
				e.w
			)
		then
			return e
		end
		local body = newPart(part, {
			Name = "Locker",
			Size = Vector3.new(e.w, HZ.LockerHeight, 4),
			Color = Color3.fromRGB(52, 88, 160),
			Material = Enum.Material.Metal,
		})
		table.insert(e.body, body)
		-- дверцы шкафчиков: тёмные полоски
		for k = 1, math.floor(e.w / 3) - 1 do
			local line = newPart(part, {
				Name = "LockerLine",
				Size = Vector3.new(0.2, 0.1, 3.6),
				Color = Color3.fromRGB(25, 40, 80),
			})
			line:SetAttribute("Dx", -e.w / 2 + k * 3)
			table.insert(e.body, line)
		end
	elseif e.kind == "Lamp" then
		warning(e, e.w, 3.5, 0.1)
		-- длинный короб-рейка поперёк дороги и под ним светильники с двумя трубками
		local rail = newPart(part, {
			Name = "LampRail",
			Size = Vector3.new(e.w, 0.35, 1.6),
			Color = Color3.fromRGB(205, 205, 200),
			Material = Enum.Material.Metal,
		})
		rail:SetAttribute("Dy", 0.95)
		table.insert(e.body, rail)
		local n = math.max(2, math.floor(e.w / 5))
		local fw = e.w / n
		for k = 0, n - 1 do
			local dx = -e.w / 2 + (k + 0.5) * fw
			local housing = newPart(part, {
				Name = "LampHousing",
				Size = Vector3.new(fw - 0.5, 0.5, 1.3),
				Color = Color3.fromRGB(225, 225, 220),
				Material = Enum.Material.SmoothPlastic,
			})
			housing:SetAttribute("Dx", dx)
			housing:SetAttribute("Dy", 0.5)
			table.insert(e.body, housing)
			for _, dz in { -0.32, 0.32 } do
				local tube = newPart(part, {
					Name = "LampTube",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(fw - 0.9, 0.28, 0.28),
					Color = Color3.fromRGB(235, 248, 255),
					Material = Enum.Material.Neon,
				})
				tube:SetAttribute("Dx", dx)
				tube:SetAttribute("Dy", 0.12)
				tube:SetAttribute("Dz", dz)
				table.insert(e.body, tube)
			end
		end
		-- цепи вверх до фермы
		for _, cx in { -e.w / 2 + 1.5, e.w / 2 - 1.5, -e.w / 6, e.w / 6 } do
			local chain = newPart(part, {
				Name = "LampChain",
				Size = Vector3.new(0.12, 1, 0.12),
				Color = Color3.fromRGB(60, 60, 64),
				Material = Enum.Material.Metal,
			})
			chain:SetAttribute("Dx", cx)
			table.insert(e.body, chain)
		end
		-- свет вниз и искры при ударе
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Bottom
		light.Color = Color3.fromRGB(220, 240, 255)
		light.Brightness = 2
		light.Range = 14
		light.Angle = 120
		light.Parent = rail
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "Sparks"
		sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparks.Rate = 0
		sparks.Speed = NumberRange.new(6, 16)
		sparks.SpreadAngle = Vector2.new(80, 80)
		sparks.EmissionDirection = Enum.NormalId.Bottom
		sparks.Lifetime = NumberRange.new(0.3, 0.7)
		sparks.Acceleration = Vector3.new(0, -40, 0)
		sparks.Size = NumberSequence.new(0.25, 0)
		sparks.LightEmission = 1
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 140))
		sparks.Parent = rail
	elseif e.kind == "Fire" then
		local d = HZ.FireRadius * 2
		warning(e, d + 1, d + 1, 0.1)
		local col = newPart(part, {
			Name = "FireColumn",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(52, d, d),
			CFrame = at(e.x, 6, e.p) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(255, 120, 20),
			Material = Enum.Material.Neon,
			Transparency = 1,
		})
		table.insert(e.body, col)
		local fire = Instance.new("Fire")
		fire.Size = 18
		fire.Heat = 25
		fire.Color = Color3.fromRGB(255, 140, 30)
		fire.SecondaryColor = Color3.fromRGB(255, 40, 10)
		fire.Enabled = false
		fire.Parent = col
		e.fire = fire
	elseif e.kind == "Train" then
		-- красная рамка над той половиной дыры, где к прибегу ещё будут вагоны
		local a0, a1 = e.x - e.side * (e.w / 2 + 3), e.x - e.side * HZ.TrainClear
		warning(e, math.abs(a1 - a0), HZ.TrainWidth + 1, 0.12, (a0 + a1) / 2)
		-- старт: нос за краем дороги со стороны side, едет в сторону -side
		e.tail = e.side * TRAIN_START + e.side * TRAIN_LEN
		-- светофор переезда по обе стороны дороги
		for _, sx in { -1, 1 } do
			newPart(part, {
				Name = "SignalPole",
				Size = Vector3.new(0.6, 9, 0.6),
				CFrame = at(sx * (ROAD + 4), 4.5, e.p - 4),
				Color = Color3.fromRGB(230, 230, 230),
			})
			for _, dx in { -0.9, 0.9 } do
				table.insert(
					e.lights,
					newPart(part, {
						Name = "SignalLight",
						Size = Vector3.new(1.2, 1.2, 0.4),
						CFrame = at(sx * (ROAD + 4) + dx, 8.4, e.p - 4.4),
						Color = RED,
						Material = Enum.Material.Neon,
						Transparency = 0.8,
					})
				)
			end
		end
		-- высокий поезд: тепловоз и вагоны с двумя контейнерами
		-- модели из Blender: длина вдоль X, нос в +X, так что едущий в -X разворачиваем
		-- (едет в сторону -side)
		local rot = if e.side < 0 then CFrame.identity else CFrame.Angles(0, math.pi, 0)
		local rng = Random.new(e.index)
		local okModels = Models.has("TrainLoco") and Models.has("TrainWagon")
		for k, len in (if okModels then HZ.TrainCars else {}) do
			addModel(e, if k == 1 then "TrainLoco" else "TrainWagon", rot, {
				size = Vector3.new(len, TRAIN_H, HZ.TrainWidth),
				color = if k == 1
					then nil
					else CONTAINER_COLORS[rng:NextInteger(1, #CONTAINER_COLORS)],
			}, len)
		end
		if okModels then
			return e
		end
		for k, len in HZ.TrainCars do
			local car = newPart(part, {
				Name = "TrainCar",
				Size = Vector3.new(len, TRAIN_H, HZ.TrainWidth),
				Color = if k == 1 then Color3.fromRGB(170, 40, 30) else Color3.fromRGB(70, 75, 85),
				Material = Enum.Material.Metal,
			})
			table.insert(e.body, car)
		end
		local lamp = newPart(part, {
			Name = "TrainLamp",
			Size = Vector3.new(0.3, 1.4, 2),
			Color = Color3.fromRGB(255, 250, 210),
			Material = Enum.Material.Neon,
		})
		table.insert(e.body, lamp)
	end
	return e
end

-- где сейчас лежит/падает шкафчик (низ, от верха плитки). Падает рано и лежит к LockerFallAt
local function lockerBottom(t: number): number
	local fall = 0.35
	local start = HZ.LockerFallAt - fall
	if t < start then
		return 22 + math.sin(t * 40) * 0.15 -- висит под потолком и дрожит
	end
	local k = math.clamp((t - start) / fall, 0, 1)
	return 22 * (1 - k * k)
end

-- низ лампы над плиткой: висит у фермы и мигает, падает, отскакивает на цепях и качается
local function lampBottom(t: number): number
	local fall = 0.35
	if t < HZ.LampDropAt then
		return 21.4
	end
	local k = (t - HZ.LampDropAt) / fall
	if k < 1 then
		return 21.4 + (HZ.LampY - 21.4) * k * k
	end
	local after = t - HZ.LampDropAt - fall
	return HZ.LampY - 0.7 * math.exp(-after * 6) * math.cos(after * 20)
end

-- где игрок по дорожке и как быстро бежит (для поезда)
local function runner(): (number?, number)
	local c = player.Character
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil, 0
	end
	local pp = State.origin().Z - root.Position.Z
	local v = -root.AssemblyLinearVelocity.Z
	local h = c and c:FindFirstChildOfClass("Humanoid")
	return pp, math.max(v, if h then h.WalkSpeed * 0.8 else 8, 8)
end

-- поезд едет в сторону -side. Скорость: чтобы хвост дошёл до (середина - side*TrainClear)
-- как раз к прибегу игрока. Игрок ускорился (рывок) = поезд тоже, плавно
local function trainStep(e: Entry, dt: number)
	local target = e.x - e.side * HZ.TrainClear
	local left = (e.tail - target) * e.side -- сколько хвосту ещё ехать до цели
	local pp, v = runner()
	local want = HZ.TrainSpeedMin
	if pp and pp < e.p and left > 0 then
		local tRemain = math.max(0.15, (e.p - pp) / v)
		want = left / tRemain
	elseif left > 0 then
		want = e.speed -- игрок уже пробежал или его нет: едем как ехали
	else
		want = math.max(e.speed, 60) -- хвост прошёл, разгоняемся и уезжаем
	end
	want = math.clamp(want, HZ.TrainSpeedMin, HZ.TrainSpeedMax)
	if e.speed == 0 then
		e.speed = want
	else
		e.speed += (want - e.speed) * math.min(1, dt * 4)
	end
	e.tail -= e.side * e.speed * dt
end

local function trainFront(e: Entry): number
	return e.tail - e.side * TRAIN_LEN
end

local function update(e: Entry, t: number)
	-- звуки: гудок поезда сразу (это и есть предупреждение), шкафчик и огонь в момент срабатывания
	if not e.sounded then
		local spot = State.origin() + Vector3.new(e.x, 2, -e.p)
		if e.kind == "Train" then
			e.sounded = true
			Sfx.play("Horn", { at = spot + Vector3.new(e.side * 40, 0, 0) })
		elseif e.kind == "Locker" then
			if t >= HZ.LockerFallAt then
				e.sounded = true
				Sfx.play("Metal", { at = spot })
			end
		elseif e.kind == "Lamp" then
			if t >= HZ.LampDropAt + 0.35 then
				e.sounded = true
				Sfx.play("Metal", { at = spot + Vector3.new(0, 4, 0), pitch = 1.45 })
				local sp = e.body[1] and e.body[1]:FindFirstChild("Sparks") :: ParticleEmitter?
				if sp then
					sp:Emit(40)
				end
			end
		elseif t >= HZ.Warn then
			e.sounded = true
			Sfx.play("Fire", { at = spot })
		end
	end
	-- предупреждение мигает, после срабатывания гаснет
	local warn = t < HZ.Warn
	local blink = (math.sin(t * 18) > 0)
	for _, f in e.frame do
		if f.Name == "HazFill" then
			f.Transparency = if warn then (if blink then 0.55 else 0.8) else 1
		else
			f.Transparency = if warn then (if blink then 0 else 0.4) else 1
		end
	end
	if e.mark then
		e.mark.Enabled = warn and blink
	end

	if e.kind == "Locker" then
		local b = lockerBottom(t)
		if e.models[1] then
			moveModel(e.models[1], e.x, b + HZ.LockerHeight / 2, e.p)
		end
		for _, part in e.body do
			if part.Name == "Locker" then
				part.CFrame = at(e.x, b + HZ.LockerHeight / 2, e.p)
			else
				part.CFrame =
					at(e.x + (part:GetAttribute("Dx") or 0), b + HZ.LockerHeight + 0.02, e.p)
			end
		end
	elseif e.kind == "Lamp" then
		local b = lampBottom(t)
		local sway = math.sin(t * 2.6) * math.rad(2.5) * (if t > HZ.LampDropAt + 0.35 then 1 else 0)
		local base = at(e.x, b, e.p) * CFrame.Angles(sway, 0, 0)
		-- мигает перед падением и пару раз после удара, потом горит ровно
		local flick = (t < HZ.LampDropAt + 0.7) and (math.noise(t * 14, e.index) > 0.15)
		for _, part in e.body do
			local dx, dy, dz = part:GetAttribute("Dx") or 0, part:GetAttribute("Dy") or 0, part:GetAttribute("Dz") or 0
			if part.Name == "LampChain" then
				local top = 22.4
				local len = math.max(0.2, top - (b + 1.1))
				part.Size = Vector3.new(0.12, len, 0.12)
				part.CFrame = at(e.x + dx, b + 1.1 + len / 2, e.p)
			else
				if part.Name == "LampTube" then
					part.CFrame = base * CFrame.new(dx, dy, dz)
					part.Transparency = if flick then 0.85 else 0
				else
					part.CFrame = base * CFrame.new(dx, dy, dz)
				end
			end
		end
	elseif e.kind == "Fire" then
		local on = t >= HZ.Warn and t <= HZ.Warn + HZ.FireSeconds
		local col = e.body[1]
		col.Transparency = if on then 0.15 + 0.2 * math.abs(math.sin(t * 25)) else 1
		if e.fire then
			e.fire.Enabled = on
		end
	elseif e.kind == "Train" then
		local dt = if e.lastT then math.clamp(t - e.lastT, 0, 0.1) else 0
		e.lastT = t
		trainStep(e, dt)
		-- огни мигают, пока хвост не ушёл за край дороги
		local lit = e.tail * e.side > -(ROAD + 10)
		for k, l in e.lights do
			local phase = (math.floor(t * 4) + k) % 2 == 0
			l.Transparency = if lit and phase then 0 else 0.8
		end
		-- вагоны от носа назад (нос впереди по ходу, ход в сторону -side)
		local front = trainFront(e)
		local offset = 0
		for _, mm in e.models do
			moveModel(mm, front + e.side * (offset + mm.len / 2), TRAIN_Y, e.p)
			offset += mm.len + 0.6
		end
		for _, part in e.body do
			if part.Name == "TrainCar" then
				local len = part.Size.X
				part.CFrame = at(front + e.side * (offset + len / 2), TRAIN_Y, e.p)
				offset += len + 0.6
			else
				part.CFrame = at(front - e.side * 0.1, GROUND + 8, e.p)
			end
		end
	end
end

---------------------------------------------------------------- задел или нет

local stunLabel: TextLabel
local alertLabel: TextLabel

-- надпись сверху экрана, пока опасность впереди ещё предупреждает. Подсказывает, что делать:
-- игрок бежит в -Z, значит +X у него справа
local function alertText(e: Entry): string
	if e.kind == "Locker" then
		return if State.touchMode then "! LOCKERS: JUMP OVER !" else "! LOCKERS: JUMP OVER (SPACE) !"
	elseif e.kind == "Lamp" then
		return if State.touchMode then "! LAMPS: SLIDE UNDER !" else "! LAMPS: SLIDE UNDER (C) !"
	elseif e.kind == "Fire" then
		return if e.side > 0 then "! FIRE: GO LEFT !" else "! FIRE: GO RIGHT !"
	end
	return if e.side > 0 then "! TRAIN: GO RIGHT !" else "! TRAIN: GO LEFT !"
end

local function alertFor(e: Entry, t: number, pp: number?): boolean
	if e.hit or (pp and pp > e.p + 1) then
		return false
	end
	if e.kind == "Train" then
		return (e.tail - (e.x - e.side * HZ.TrainClear)) * e.side > 0
	end
	if e.kind == "Locker" or e.kind == "Lamp" then
		return true -- лежат и висят, пока не пробежал мимо
	end
	return t < HZ.Warn
end

local function stunFx()
	stunLabel.Visible = true
	stunLabel.TextTransparency = 0
	local s = stunLabel:FindFirstChildOfClass("UIScale")
		or Ui.new("UIScale", { Parent = stunLabel })
	s.Scale = 1.6
	TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(HZ.StunSeconds, function()
		stunLabel.Visible = false
	end)
end

local function hit(e: Entry, root: BasePart, pp: number)
	e.hit = true
	State.stunUntil = os.clock() + HZ.StunSeconds
	Net.event("Hit"):FireServer(e.index)
	-- откидывает назад на безопасное место (HazSafeP), чтобы стан не убивал падением
	local up = HZ.KnockUp
	local flight = 2 * up / workspace.Gravity
	local back = math.clamp((pp - e.safeP) / flight, 4, 60)
	root.AssemblyLinearVelocity = Vector3.new(0, up, back)
	stunFx()
end

local function check(e: Entry, t: number, root: BasePart)
	local guard = if e.kind == "Train"
		then HZ.Warn - 0.45
		elseif e.kind == "Locker" then HZ.LockerFallAt
		elseif e.kind == "Lamp" then HZ.LampDropAt + 0.3
		else HZ.Warn - 0.05
	if e.hit or t < guard or os.clock() < State.stunUntil then
		return
	end
	local o = State.origin()
	local pos = root.Position
	local lx = pos.X - o.X
	local pp = o.Z - pos.Z
	local feet = pos.Y - 3 - o.Y
	local head = pos.Y + 2 - o.Y
	if e.kind == "Lamp" then
		local inside = math.abs(pp - e.p) < 1.8
			and math.abs(lx - e.x) < e.w / 2 + 0.5
			and feet < HZ.LampY + 6
		if inside then
			if State.sliding() then
				if not e.slid then
					e.slid = true
					Net.event("Ability"):FireServer("Slide", e.index)
				end
			else
				hit(e, root, pp)
			end
		end
	elseif e.kind == "Locker" then
		local b = lockerBottom(t)
		if
			math.abs(pp - e.p) < 3
			and math.abs(lx - e.x) < e.w / 2 + 0.5
			and feet < b + HZ.LockerHeight - 0.2
			and head > b
		then
			hit(e, root, pp)
		end
	elseif e.kind == "Fire" then
		if t <= HZ.Warn + HZ.FireSeconds then
			local d = Vector2.new(lx - e.x, pp - e.p).Magnitude
			if d < HZ.FireRadius + 1 then
				hit(e, root, pp)
			end
		end
	elseif e.kind == "Train" then
		local front, tail = trainFront(e), e.tail
		if
			math.abs(pp - e.p) < HZ.TrainWidth / 2 + 0.9
			and lx > math.min(front, tail) - 1
			and lx < math.max(front, tail) + 1
			and feet < HZ.TrainTop
		then
			hit(e, root, pp)
		end
	end
end

function Hazards.start()
	local gui = Ui.screen({
		Name = "TR_Stun",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		Parent = player:WaitForChild("PlayerGui"),
	})
	stunLabel = Ui.label({
		Name = "Stun",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(500, 90),
		Text = "STUNNED!",
		TextColor3 = RED,
		Visible = false,
		Parent = gui,
	})
	Ui.stroke(stunLabel, 4)
	alertLabel = Ui.label({
		Name = "Alert",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.27),
		Size = UDim2.fromOffset(640, 56),
		Text = "",
		TextColor3 = Color3.fromRGB(255, 70, 50),
		Visible = false,
		Parent = gui,
	})
	Ui.stroke(alertLabel, 3)

	RunService.RenderStepped:Connect(function()
		if not State.onTrack() then
			alertLabel.Visible = false
			if next(entries) then
				table.clear(entries)
			end
			return
		end
		local track = State.track()
		if not track then
			return
		end
		local now = workspace:GetServerTimeNow()
		local c = player.Character
		local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		local pp = if root then State.origin().Z - root.Position.Z else nil
		local alert: Entry? = nil
		for _, part in track:GetChildren() do
			if part:IsA("BasePart") and part:GetAttribute("HazT0") then
				local e = entries[part] or build(part)
				entries[part] = e
				local t = now - e.t0
				update(e, t)
				if root and State.running() then
					check(e, t, root)
				end
				if alertFor(e, t, pp) and (not alert or e.p < alert.p) then
					alert = e
				end
			end
		end
		local showAlert = alert ~= nil and State.running()
		alertLabel.Visible = showAlert and (math.floor(os.clock() * 6) % 2 == 0)
		if alert then
			alertLabel.Text = alertText(alert)
		end
		for part in entries do
			if not part.Parent then
				entries[part] = nil
			end
		end
	end)
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		State.stunUntil = 0
		stunLabel.Visible = false
	end)
end

return Hazards
