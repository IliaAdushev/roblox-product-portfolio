-- Опасности на клиенте: рисуем и проверяем, задел ли игрок.
-- Сервер ставит на плитку место опасности (HazKind, HazP, HazX, HazW, HazSide, HazSafeP)
-- и время срабатывания HazT0 (время сервера). Дальше по часам сервера:
--   0 .. Warn          предупреждение: красная рамка и «!» (у поезда мигает светофор)
--   Warn ..            сама опасность: шкафчик падает и лежит, столб огня
--   Поезд: сразу гудок, въезжает по рельсам на асфальте в дыру после плитки и за TrainArrive
--          встаёт, закрыв сторону -HazSide; через TrainStay уезжает дальше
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
local TRAIN_STOP = 1 -- нос встаёт чуть дальше центра плитки: закрыта сторона -side
local TRAIN_RUNUP = ROAD * 2 + 60 -- откуда въезжает (от точки остановки)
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
	sounded: boolean, -- звук срабатывания уже был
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
		sounded = false,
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
		-- красная рамка над той половиной дыры, где встанет поезд
		local a0, a1 = e.x - e.side * (e.w / 2 + 3), e.x + e.side * TRAIN_STOP
		warning(e, math.abs(a1 - a0), HZ.TrainWidth + 1, 0.12, (a0 + a1) / 2)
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
		local rot = if e.side > 0 then CFrame.identity else CFrame.Angles(0, math.pi, 0)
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

-- где сейчас лежит/падает шкафчик (низ, от верха плитки)
local function lockerBottom(t: number): number
	local fall = 0.35
	if t < HZ.Warn then
		return 22 + math.sin(t * 40) * 0.15 -- висит под потолком и дрожит
	end
	local k = math.clamp((t - HZ.Warn) / fall, 0, 1)
	return 22 * (1 - k * k)
end

-- передний край поезда по ширине дороги: издалека тормозит до остановки у центра плитки,
-- стоит, потом разгоняется и уезжает дальше
local function trainFront(e: Entry, t: number): number
	local stop = e.x + e.side * TRAIN_STOP
	if t < HZ.TrainArrive then
		local u = 1 - math.max(t, 0) / HZ.TrainArrive
		return stop - e.side * TRAIN_RUNUP * u * u
	elseif t < HZ.TrainStay then
		return stop
	end
	local d = t - HZ.TrainStay
	return stop + e.side * 0.5 * 30 * d * d
end

local function update(e: Entry, t: number)
	-- звуки: гудок поезда сразу (это и есть предупреждение), шкафчик и огонь в момент срабатывания
	if not e.sounded then
		local spot = State.origin() + Vector3.new(e.x, 2, -e.p)
		if e.kind == "Train" then
			e.sounded = true
			Sfx.play("Horn", { at = spot + Vector3.new(-e.side * 40, 0, 0) })
		elseif t >= HZ.Warn + (if e.kind == "Locker" then 0.3 else 0) then
			e.sounded = true
			Sfx.play(if e.kind == "Locker" then "Metal" else "Fire", { at = spot })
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
	elseif e.kind == "Fire" then
		local on = t >= HZ.Warn and t <= HZ.Warn + HZ.FireSeconds
		local col = e.body[1]
		col.Transparency = if on then 0.15 + 0.2 * math.abs(math.sin(t * 25)) else 1
		if e.fire then
			e.fire.Enabled = on
		end
	elseif e.kind == "Train" then
		local lit = t < HZ.TrainStay
		for k, l in e.lights do
			local phase = (math.floor(t * 4) + k) % 2 == 0
			l.Transparency = if lit and phase then 0 else 0.8
		end
		local front = trainFront(e, t)
		local offset = 0
		for _, mm in e.models do
			moveModel(mm, front - e.side * (offset + mm.len / 2), TRAIN_Y, e.p)
			offset += mm.len + 0.6
		end
		for _, part in e.body do
			if part.Name == "TrainCar" then
				local len = part.Size.X
				part.CFrame = at(front - e.side * (offset + len / 2), TRAIN_Y, e.p)
				offset += len + 0.6
			else
				part.CFrame = at(front + e.side * 0.1, GROUND + 8, e.p)
			end
		end
	end
end

---------------------------------------------------------------- задел или нет

local stunLabel: TextLabel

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
	if e.hit or t < HZ.Warn - 0.05 or os.clock() < State.stunUntil then
		return
	end
	local o = State.origin()
	local pos = root.Position
	local lx = pos.X - o.X
	local pp = o.Z - pos.Z
	local feet = pos.Y - 3 - o.Y
	local head = pos.Y + 2 - o.Y
	if e.kind == "Locker" then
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
		local front = trainFront(e, t)
		local tail = front - e.side * TRAIN_LEN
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

	RunService.RenderStepped:Connect(function()
		if not State.onTrack() then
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
		for _, part in track:GetChildren() do
			if part:IsA("BasePart") and part:GetAttribute("HazT0") then
				local e = entries[part] or build(part)
				entries[part] = e
				local t = now - e.t0
				update(e, t)
				if root and State.running() then
					check(e, t, root)
				end
			end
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
