-- Опасности на клиенте: рисуем и проверяем, задел ли игрок.
-- Сервер ставит на плитку место опасности (HazKind, HazP, HazX, HazW, HazSide, HazSafeP)
-- и время срабатывания HazT0 (время сервера). Дальше по часам сервера:
--   0 .. Warn          предупреждение: красная рамка и «!» (у поезда мигает светофор)
--   Шкафчики:   падают сразу после начала предупреждения и к LockerFallAt уже лежат поперёк
--               дороги: перепрыгни, иначе стан (пока падают, не бьют: только лежащие)
--   Лампа:       ряд ламп дневного света падает на цепях с фермы и повисает на высоте головы:
--               проскользи под ними (C), стоя или в прыжке не пройти. Проскользил = трюк Slide
--   Дерево (лес): скрипит и качается, к LockerFallAt падает поперёк плитки и лежит: перепрыгни
--   Сталактит (пещера): трещит, сыплется пыль, в Warn падает на половину плитки и торчит: обойди
--   Летучие мыши (пещера): кружат сбоку, к LampDropAt налетают и висят стаей на уровне головы
--               поперёк плитки: проскользни под ними (как под лампами)
--   Warn ..            сама опасность: столб огня
--   Поезд: сразу гудок, едет по рельсам на асфальте поперёк всей дороги со стороны HazSide
--          в сторону -HazSide с постоянной скоростью. Нос закрывает середину переезда через
--          TrainMargin секунд после прибега игрока (по скорости в момент гудка): спеши и
--          прыгай, лучше на сторону -HazSide. Замешкался = врезался в вагоны
-- Пока идёт предупреждение, сверху экрана крупная надпись, что впереди (шкафчики, огонь, поезд).
-- Задел: сообщаем серверу (он сбросит скорость и комбо), сами откидываемся назад и стоим StunSeconds.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Ui = require(script.Parent.Parent.Ui)
local Fx = require(script.Parent.Parent.Fx)
local Scenery = require(script.Parent.Scenery)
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
	smashed: boolean, -- стена/демон: попал кулаком (стана не будет)
	broken: boolean, -- уже разлетелся
	rig: { DemonBit }?, -- демон: детали и их место
	windT: number?, -- демон: когда начал замах
	chargeT: number?, -- демон: когда начал бросок
	from: Vector3?, -- демон: откуда бросился
	demonPos: Vector3?,
	gone: boolean, -- демон: промахнулся, улетает
	creaked: boolean, -- дерево/сталактит: первый звук (скрип, треск) уже был
}

-- движущаяся модель: держим её за центр, rot = поворот, k = где pivot относительно центра
type Moving = { m: Model, rot: CFrame, k: CFrame, len: number }

local entries: { [BasePart]: Entry } = {}

local function newPart(parent: Instance, props: { [string]: any }): BasePart
	local p = Instance.new(props.Class or "Part") :: BasePart
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		if k ~= "Class" then
			(p :: any)[k] = v
		end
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

-- контейнеры яркие (блочный стиль, 28.11): тёмные вагоны на светлом дне выглядели дырой
local CONTAINER_COLORS = {
	Color3.fromRGB(245, 130, 40),
	Color3.fromRGB(50, 132, 232),
	Color3.fromRGB(224, 62, 52),
	Color3.fromRGB(72, 182, 92),
	Color3.fromRGB(250, 200, 40),
}

-- вагон из модели: рёбра светлее корпуса, рамка белая, без металла (плоские цвета)
local function brightWagon(m: Model, body: Color3)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			local n = d.Name
			if string.sub(n, 1, 4) == "Rib_" then
				d.Color = body:Lerp(Color3.new(1, 1, 1), 0.35)
			elseif string.sub(n, 1, 5) == "Rail_" or string.sub(n, 1, 7) == "Chrome_" then
				d.Color = Color3.fromRGB(240, 240, 244)
			elseif string.sub(n, 1, 5) == "Dark_" then
				d.Color = Color3.fromRGB(70, 74, 86)
			end
			if d.Material == Enum.Material.Metal then
				d.Material = Enum.Material.SmoothPlastic
			end
		end
	end
end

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

---------------------------------------------------------------- испытания на удар

local function surfaceText(part: BasePart, face: Enum.NormalId, text: string, color: Color3, back: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0.3
	gui.Parent = part
	local l = Ui.label({
		Size = UDim2.fromScale(1, 1),
		Text = text,
		TextColor3 = color,
		BackgroundTransparency = if back then 0 else 1,
		BackgroundColor3 = back or Color3.new(0, 0, 0),
		Parent = gui,
	})
	return l
end

-- стена поперёк плитки, выше прыжка. Каждая зона своя. Детали стоят на месте, пока не пробил
-- реклама на щитах парковки (бренды выдуманные)
local ADS = {
	{ title = "FIZZ UP!", line = "THE COLA THAT RUNS", back = Color3.fromRGB(220, 30, 40), back2 = Color3.fromRGB(150, 10, 30), text = Color3.new(1, 1, 1) },
	{ title = "BURGER BLAST", line = "2 FOR 1 TODAY", back = Color3.fromRGB(255, 200, 40), back2 = Color3.fromRGB(255, 120, 20), text = Color3.fromRGB(120, 20, 10) },
	{ title = "ZOOM SHOES", line = "RUN FASTER. JUMP HIGHER.", back = Color3.fromRGB(30, 140, 255), back2 = Color3.fromRGB(20, 40, 160), text = Color3.new(1, 1, 1) },
	{ title = "MEGA SALE", line = "-50% EVERYTHING", back = Color3.fromRGB(255, 70, 160), back2 = Color3.fromRGB(140, 30, 200), text = Color3.fromRGB(255, 255, 120) },
	{ title = "TURBO GUM", line = "CHEW THE WIND", back = Color3.fromRGB(60, 210, 120), back2 = Color3.fromRGB(10, 120, 90), text = Color3.new(1, 1, 1) },
}
local WOOD = { Color3.fromRGB(150, 105, 60), Color3.fromRGB(125, 85, 48), Color3.fromRGB(170, 125, 75) }
local YELLOW_MARK = Color3.fromRGB(255, 214, 40) -- метка действия в мире (стена для удара)
local function buildWall(e: Entry)
	local H = HZ.SmashHeight
	local w = e.w
	local loc = e.part:GetAttribute("Loc")
	local rng = Random.new(e.index * 31)
	local function add(props: { [string]: any }): BasePart
		local p = newPart(e.part, props)
		table.insert(e.body, p)
		return p
	end
	if loc == "Hell" then
		-- раскалённая стена: светлые глыбы остывшей лавы на ярком оранжевом жаре, жёлтая кайма
		-- по краю и свет на игрока. В аду и так темно, поэтому стена светлая и хорошо видна
		add({
			Name = "Heat",
			Size = Vector3.new(w, H, 0.4),
			CFrame = at(e.x, H / 2, e.p + 0.5),
			Color = Color3.fromRGB(255, 140, 40),
			Material = Enum.Material.Neon,
		})
		local rows = 4
		local rh = H / rows
		for r = 0, rows - 1 do
			local x0 = -w / 2 + (if r % 2 == 0 then 0 else -1.5)
			while x0 < w / 2 - 0.3 do
				local bw = rng:NextNumber(3, 5.5)
				local l, rr = math.max(x0, -w / 2), math.min(x0 + bw, w / 2)
				if rr - l > 0.6 then
					add({
						Name = "Crust",
						Size = Vector3.new(rr - l - 0.45, rh - 0.45, rng:NextNumber(1, 1.5)),
						CFrame = at(e.x + (l + rr) / 2, r * rh + rh / 2, e.p)
							* CFrame.Angles(0, 0, math.rad(rng:NextNumber(-2, 2))),
						Color = Color3.fromRGB(150, 82, 56):Lerp(Color3.fromRGB(196, 120, 80), rng:NextNumber()),
						Material = Enum.Material.Slate,
					})
				end
				x0 += bw
			end
		end
		-- жёлтая кайма по краям: силуэт стены читается на тёмном фоне
		for _, b in {
			{ Vector3.new(w + 0.8, 0.5, 1.8), 0, H },
			{ Vector3.new(0.5, H, 1.8), -w / 2, H / 2 },
			{ Vector3.new(0.5, H, 1.8), w / 2, H / 2 },
		} do
			add({
				Name = "Rim",
				Size = b[1],
				CFrame = at(e.x + b[2], b[3], e.p),
				Color = Color3.fromRGB(255, 220, 80),
				Material = Enum.Material.Neon,
			})
		end
		for k = 0, math.floor(w / 4) do
			local sh = rng:NextNumber(1.5, 3)
			add({
				Name = "Spike",
				Size = Vector3.new(1.4, sh, 1),
				CFrame = at(e.x - w / 2 + k * 4 + rng:NextNumber(0, 1.5), H + sh / 2, e.p)
					* CFrame.Angles(0, 0, math.rad(rng:NextNumber(-12, 12))),
				Color = Color3.fromRGB(255, 170, 60),
				Material = Enum.Material.Neon,
			})
		end
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Back
		light.Range = 26
		light.Brightness = 3
		light.Angle = 120
		light.Color = Color3.fromRGB(255, 170, 90)
		light.Parent = e.body[1]
	elseif loc == "Parking" then
		-- рекламный щит на двух опорах поперёк крыши фуры: яркая реклама, рама, лампы подсветки
		local ad = ADS[rng:NextInteger(1, #ADS)]
		local legH = 3
		local bh = H - legH
		for _, sx in { -0.32, 0.32 } do
			add({
				Name = "Leg",
				Size = Vector3.new(0.9, legH + 1, 0.9),
				CFrame = at(e.x + sx * w, (legH + 1) / 2, e.p + 0.6),
				Color = Color3.fromRGB(90, 92, 100),
				Material = Enum.Material.Metal,
			})
		end
		local panel = add({
			Name = "AdPanel",
			Size = Vector3.new(w, bh, 0.6),
			CFrame = at(e.x, legH + bh / 2, e.p),
			Color = ad.back,
		})
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Back
		gui.PixelsPerStud = 24
		gui.LightInfluence = 0.15
		gui.Parent = panel
		Ui.new("UIGradient", {
			Color = ColorSequence.new(ad.back, ad.back2),
			Rotation = 90,
			Parent = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = gui }),
		})
		Ui.label({
			Position = UDim2.fromScale(0.05, 0.08),
			Size = UDim2.fromScale(0.9, 0.5),
			Text = ad.title,
			TextColor3 = ad.text,
			Font = Enum.Font.FredokaOne,
			Parent = gui,
		})
		Ui.label({
			Position = UDim2.fromScale(0.1, 0.62),
			Size = UDim2.fromScale(0.8, 0.26),
			Text = ad.line,
			TextColor3 = ad.text,
			Font = Enum.Font.GothamBold,
			Parent = gui,
		})
		-- рама и мостик с лампами сверху
		for _, b in {
			{ Vector3.new(w + 0.8, 0.6, 1), 0, H },
			{ Vector3.new(w + 0.8, 0.6, 1), 0, legH },
			{ Vector3.new(0.6, bh, 1), -w / 2, legH + bh / 2 },
			{ Vector3.new(0.6, bh, 1), w / 2, legH + bh / 2 },
		} do
			add({
				Name = "Frame",
				Size = b[1],
				CFrame = at(e.x + b[2], b[3], e.p),
				Color = Color3.fromRGB(235, 235, 240),
				Material = Enum.Material.Metal,
			})
		end
		add({
			Name = "Catwalk",
			Size = Vector3.new(w, 0.3, 1.6),
			CFrame = at(e.x, H + 0.3, e.p - 0.9),
			Color = Color3.fromRGB(80, 82, 90),
			Material = Enum.Material.DiamondPlate,
		})
		for k = 0, math.max(1, math.floor(w / 6)) do
			local lx = -w / 2 + 1.5 + k * (w - 3) / math.max(1, math.floor(w / 6))
			add({
				Name = "Spot",
				Size = Vector3.new(1.2, 0.6, 0.8),
				CFrame = at(e.x + lx, H + 0.75, e.p - 1.5) * CFrame.Angles(math.rad(-30), 0, 0),
				Color = Color3.fromRGB(255, 245, 200),
				Material = Enum.Material.Neon,
			})
		end
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Back
		light.Range = 18
		light.Brightness = 1.5
		light.Parent = panel
	elseif loc == "Forest" then
		-- завал из брёвен и веток: светлые сломанные ветки и листва сверху
		local bark = { Color3.fromRGB(116, 80, 50), Color3.fromRGB(136, 96, 60), Color3.fromRGB(100, 68, 42) }
		for k = 0, 4 do
			local n = if k % 2 == 0 then 1 else 2
			for j = 1, n do
				local lw = (w + rng:NextNumber(0, 3)) / n
				local cx = if n == 1 then 0 else (j - 1.5) * w / 2
				add({
					Name = "Log",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(lw, 2.5, 2.5),
					CFrame = at(e.x + cx + rng:NextNumber(-0.6, 0.6), 1.25 + k * 2.45, e.p + rng:NextNumber(-0.4, 0.4))
						* CFrame.Angles(0, rng:NextNumber(-0.12, 0.12), math.rad(rng:NextNumber(-4, 4))),
					Color = bark[rng:NextInteger(1, #bark)],
					Material = Enum.Material.Wood,
				})
			end
		end
		for _ = 1, 4 do
			add({
				Name = "Branch",
				Size = Vector3.new(rng:NextNumber(7, 12), 0.6, 0.6),
				CFrame = at(e.x + rng:NextNumber(-w / 3, w / 3), rng:NextNumber(4, H - 1), e.p - 1.4)
					* CFrame.Angles(0, 0, math.rad(rng:NextNumber(-55, 55))),
				Color = Color3.fromRGB(214, 176, 120),
				Material = Enum.Material.Wood,
			})
		end
		for _ = 1, 5 do
			local d = rng:NextNumber(3.5, 5.5)
			add({
				Name = "Leaves",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(d, d, d),
				CFrame = at(e.x + rng:NextNumber(-w / 2, w / 2), rng:NextNumber(H - 3, H + 0.5), e.p + rng:NextNumber(-1, 1)),
				Color = Color3.fromRGB(90, 170, 70):Lerp(Color3.fromRGB(150, 200, 80), rng:NextNumber()),
				Material = Enum.Material.Grass,
			})
		end
	elseif loc == "Cave" then
		-- кристаллическая преграда: светящиеся кристаллы стеной на каменном основании
		add({
			Name = "Base",
			Size = Vector3.new(w + 1, 1.4, 2.6),
			CFrame = at(e.x, 0.7, e.p),
			Color = Color3.fromRGB(130, 120, 140),
			Material = Enum.Material.Slate,
		})
		local colors = { Color3.fromRGB(180, 120, 255), Color3.fromRGB(110, 225, 255), Color3.fromRGB(255, 140, 225) }
		local n = math.max(4, math.floor(w / 2.3))
		for k = 0, n - 1 do
			local cw = w / n
			local ch = H * rng:NextNumber(0.78, 1.02)
			local color = colors[rng:NextInteger(1, #colors)]
			local cf = at(e.x - w / 2 + (k + 0.5) * cw, ch / 2 + 0.6, e.p)
				* CFrame.Angles(math.rad(rng:NextNumber(-5, 5)), 0, math.rad(rng:NextNumber(-7, 7)))
			add({
				Name = "Crystal",
				Size = Vector3.new(cw + 0.3, ch, 1.8),
				CFrame = cf,
				Color = color,
				Material = Enum.Material.Glass,
				Transparency = 0.2,
			})
			add({
				Name = "Core",
				Size = Vector3.new(cw * 0.35, ch * 0.8, 0.6),
				CFrame = cf,
				Color = color:Lerp(Color3.new(1, 1, 1), 0.3),
				Material = Enum.Material.Neon,
			})
		end
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Back
		light.Range = 22
		light.Brightness = 2
		light.Angle = 120
		light.Color = Color3.fromRGB(200, 160, 255)
		light.Parent = e.body[1]
	else
		-- школа: дощатая баррикада со стойками, раскосами и табличкой KEEP OUT
		local n = 9
		local ph = H / n
		for k = 0, n - 1 do
			add({
				Name = "Plank",
				Size = Vector3.new(w + rng:NextNumber(-0.5, 1), ph - 0.18, 0.5),
				CFrame = at(e.x + rng:NextNumber(-0.4, 0.4), k * ph + ph / 2, e.p)
					* CFrame.Angles(0, 0, math.rad(rng:NextNumber(-2.5, 2.5))),
				Color = WOOD[rng:NextInteger(1, #WOOD)],
				Material = Enum.Material.WoodPlanks,
			})
		end
		for _, sx in { -1, 1 } do
			add({
				Name = "Post",
				Size = Vector3.new(0.9, H + 0.8, 0.9),
				CFrame = at(e.x + sx * (w / 2 - 0.2), (H + 0.8) / 2, e.p - 0.6),
				Color = Color3.fromRGB(95, 62, 36),
				Material = Enum.Material.Wood,
			})
		end
		local diag = math.sqrt(w * w + H * H)
		for _, sx in { -1, 1 } do
			add({
				Name = "Brace",
				Size = Vector3.new(diag * 0.92, 0.7, 0.4),
				CFrame = at(e.x, H / 2, e.p - 0.55) * CFrame.Angles(0, 0, sx * math.atan2(H, w)),
				Color = Color3.fromRGB(110, 75, 42),
				Material = Enum.Material.Wood,
			})
		end
		local board = add({
			Name = "Board",
			Size = Vector3.new(7, 2.4, 0.2),
			CFrame = at(e.x, H * 0.5, e.p - 0.85),
			Color = Color3.fromRGB(240, 240, 236), -- не жёлтая: жёлтые здесь трещины «бей сюда»
		})
		surfaceText(board, Enum.NormalId.Back, "KEEP OUT", Color3.fromRGB(20, 20, 20))
	end
	-- метка «здесь удар» (28.11): жёлтые трещины звездой на уровне груди, во всех локациях
	-- одинаковые. Жёлтый в забеге значит «здесь действие», текста не нужно
	local cy = H * 0.42
	for k = 0, 6 do
		local a = k * math.pi * 2 / 7 + rng:NextNumber(-0.25, 0.25)
		local len = rng:NextNumber(1.3, 2.4)
		local mid = Vector3.new(math.cos(a), math.sin(a), 0) * (len / 2 + 0.25)
		add({
			Name = "SmashCrack",
			Size = Vector3.new(len, 0.2, 0.1),
			CFrame = at(e.x + mid.X, cy + mid.Y, e.p - 1.05) * CFrame.Angles(0, 0, a),
			Color = YELLOW_MARK,
			Material = Enum.Material.Neon,
		})
		-- излом на конце трещины
		local tip = Vector3.new(math.cos(a), math.sin(a), 0) * (len + 0.25)
		local b = a + rng:NextNumber(-0.7, 0.7)
		local l2 = rng:NextNumber(0.5, 0.9)
		local m2 = tip + Vector3.new(math.cos(b), math.sin(b), 0) * (l2 / 2)
		add({
			Name = "SmashCrack",
			Size = Vector3.new(l2, 0.14, 0.1),
			CFrame = at(e.x + m2.X, cy + m2.Y, e.p - 1.05) * CFrame.Angles(0, 0, b),
			Color = YELLOW_MARK,
			Material = Enum.Material.Neon,
		})
	end
end

-- демон (27.11): блочный, как существа в Steal An Egg. Тёмное тело из угля и обсидиана со студами
-- и трещинами лавы, плоское неоновое пламя на голове и плечах, большие рога, светящиеся глаза.
-- Висит без ног, снизу хвост пламени. Перед броском замах: правая лапа уходит назад, глаза и
-- пламя вспыхивают. rig: деталь и её место относительно центра (смотрит вперёд = -Z);
-- arm = деталь руки (±1, off относительно плеча), flame = язык пламени (мерцает)
type DemonBit = { p: BasePart, off: CFrame, arm: number?, flame: number?, size: Vector3?, color: Color3? }

local DEMON_CHAR = Color3.fromRGB(40, 32, 38)
local DEMON_OBS = Color3.fromRGB(66, 48, 66)
local DEMON_LAVA = Color3.fromRGB(255, 110, 25)
local DEMON_FLAME = Color3.fromRGB(255, 120, 20)
local DEMON_FLAME2 = Color3.fromRGB(255, 214, 60)
local DEMON_BONE = Color3.fromRGB(236, 214, 176)
local DEMON_EYE = Color3.fromRGB(255, 236, 110)
local DEMON_SHOULDER = { [1] = Vector3.new(2.7, 1.5, 0), [-1] = Vector3.new(-2.7, 1.5, 0) }
local STUD_TEX = "rbxassetid://6348166067"
-- бросок теперь кончается в DemonStopAt, а не у лица (1.2): окно удара оставляем той же доли пути
local DEMON_PUNCH_DIST = HZ.DemonStopAt
	+ (Config.Punch.Reach + 3 - 1.2) * (HZ.DemonAhead - HZ.DemonStopAt) / (HZ.DemonAhead - 1.2)

local function buildDemon(e: Entry)
	local rig: { DemonBit } = {}
	local function add(props: { [string]: any }, off: CFrame, extra: { [string]: any }?): BasePart
		local p = newPart(e.part, props)
		table.insert(e.body, p)
		local bit: DemonBit = { p = p, off = off, size = p.Size, color = p.Color }
		if extra then
			bit.arm = extra.arm
			bit.flame = extra.flame
		end
		table.insert(rig, bit)
		return p
	end
	-- блок тела со студами спереди и сверху
	local function block(name: string, size: Vector3, off: CFrame, color: Color3, extra: { [string]: any }?)
		local p = add({ Name = name, Size = size, Color = color }, off, extra)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Top } do
			local tex = Instance.new("Texture")
			tex.Texture = STUD_TEX
			tex.Face = face
			tex.StudsPerTileU = 1
			tex.StudsPerTileV = 1
			tex.Color3 = color:Lerp(Color3.new(0, 0, 0), 0.5)
			tex.Transparency = 0.25
			tex.Parent = p
		end
		return p
	end
	local function neon(name: string, size: Vector3, off: CFrame, color: Color3, extra: { [string]: any }?)
		return add({ Name = name, Size = size, Color = color, Material = Enum.Material.Neon }, off, extra)
	end
	-- плоский язык пламени: две клиновые половинки = острый треугольник лицом к игроку
	local flameN = 0
	local function flame(base: Vector3, h: number, w: number, lean: number, color: Color3, arm: number?)
		flameN += 1
		local rot = CFrame.Angles(0, 0, lean)
		for _, side in { -1, 1 } do
			add(
				{ Name = "Flame", Class = "WedgePart", Size = Vector3.new(0.16, h, w / 2), Color = color, Material = Enum.Material.Neon },
				CFrame.new(base) * rot * CFrame.new(side * w / 4, h / 2, 0) * CFrame.Angles(0, -side * math.pi / 2, 0),
				{ flame = flameN, arm = arm }
			)
		end
	end

	-- тело: грудь, плечи, живот, низ (без ног, снизу пламя)
	local core = block("DemonBody", Vector3.new(4.4, 3, 2.6), CFrame.new(0, 0.7, 0), DEMON_CHAR)
	block("Chest", Vector3.new(3, 1.4, 0.6), CFrame.new(0, 1.3, -1.45), DEMON_OBS)
	block("Belly", Vector3.new(3.4, 1.8, 2.2), CFrame.new(0, -1.6, 0.1), DEMON_OBS)
	block("Hips", Vector3.new(2.2, 1.3, 1.8), CFrame.new(0, -3, 0.3), DEMON_CHAR)
	-- трещины лавы
	neon("Crack", Vector3.new(0.28, 2, 0.12), CFrame.new(-0.8, 0.4, -1.33) * CFrame.Angles(0, 0, 0.35), DEMON_LAVA)
	neon("Crack", Vector3.new(0.25, 1.4, 0.12), CFrame.new(1.1, 0.1, -1.33) * CFrame.Angles(0, 0, -0.5), DEMON_LAVA)
	neon("Crack", Vector3.new(1.8, 0.24, 0.12), CFrame.new(0.1, -1.5, -1.23) * CFrame.Angles(0, 0, 0.12), DEMON_LAVA)
	neon("Crack", Vector3.new(0.9, 0.9, 0.12), CFrame.new(0, 1.3, -1.78), DEMON_LAVA) -- сердце-огонь
	-- голова: блок, надбровье, светящиеся глаза и пасть
	block("DemonHead", Vector3.new(2.6, 2.2, 2.4), CFrame.new(0, 3.3, -0.3), DEMON_CHAR)
	block("Brow", Vector3.new(2.9, 0.5, 0.6), CFrame.new(0, 3.85, -1.45), DEMON_OBS)
	block("Jaw", Vector3.new(2.2, 0.7, 1.4), CFrame.new(0, 2.2, -0.95), DEMON_OBS)
	neon("Mouth", Vector3.new(1.5, 0.28, 0.12), CFrame.new(0, 2.65, -1.52), DEMON_LAVA)
	for _, sx in { -1, 1 } do
		neon("Eye", Vector3.new(0.75, 0.36, 0.12), CFrame.new(sx * 0.62, 3.4, -1.52) * CFrame.Angles(0, 0, sx * 0.28), DEMON_EYE)
		-- рога: три блока наружу и вверх
		block("Horn", Vector3.new(0.85, 0.85, 0.85), CFrame.new(sx * 1.55, 4.1, -0.2), DEMON_BONE)
		block("Horn", Vector3.new(0.7, 1.1, 0.7), CFrame.new(sx * 2.15, 4.75, -0.1) * CFrame.Angles(0, 0, -sx * 0.55), DEMON_BONE)
		block("Horn", Vector3.new(0.55, 1.1, 0.55), CFrame.new(sx * 2.5, 5.65, 0) * CFrame.Angles(0, 0, -sx * 0.2), DEMON_BONE)
		block("Horn", Vector3.new(0.38, 0.7, 0.38), CFrame.new(sx * 2.55, 6.45, 0.05), DEMON_BONE)
		-- плечо (не двигается) с пламенем
		block("Shoulder", Vector3.new(1.9, 1.7, 2.3), CFrame.new(sx * 2.7, 1.9, 0.1), DEMON_OBS)
		flame(Vector3.new(sx * 2.4, 2.75, 0.2), 2.2, 1.1, -sx * 0.25, DEMON_FLAME)
		flame(Vector3.new(sx * 3.2, 2.75, 0.4), 1.6, 0.9, -sx * 0.5, DEMON_FLAME)
		flame(Vector3.new(sx * 2.4, 2.75, -0.05), 1.3, 0.6, -sx * 0.25, DEMON_FLAME2)
		-- рука от плеча: плечо, предплечье, кулак с когтями (off относительно плеча)
		block("Arm", Vector3.new(1.2, 2.2, 1.2), CFrame.new(0, -1.3, 0), DEMON_CHAR, { arm = sx })
		block("Arm", Vector3.new(1.5, 2, 1.5), CFrame.new(0, -3.2, 0), DEMON_OBS, { arm = sx })
		neon("Crack", Vector3.new(0.22, 1.2, 0.1), CFrame.new(0.2, -3.2, -0.78) * CFrame.Angles(0, 0, 0.4), DEMON_LAVA, { arm = sx })
		block("Fist", Vector3.new(1.9, 1.7, 1.9), CFrame.new(0, -5, 0), DEMON_CHAR, { arm = sx })
		for k = -1, 1 do
			block("Claw", Vector3.new(0.3, 0.9, 0.3), CFrame.new(k * 0.6, -6.1, -0.6) * CFrame.Angles(-0.3, 0, 0), DEMON_BONE, { arm = sx })
		end
	end
	-- корона пламени на голове (сзади оранжевое, впереди жёлтое) и хвост пламени снизу
	for i, f in { { 0, 3.4, 1.5, 0 }, { -1, 2.6, 1.2, 0.25 }, { 1, 2.6, 1.2, -0.25 }, { -1.8, 1.8, 1, 0.5 }, { 1.8, 1.8, 1, -0.5 } } do
		flame(Vector3.new(f[1], 4.3, 0.5), f[2], f[3], f[4], DEMON_FLAME)
		if i <= 3 then
			flame(Vector3.new(f[1] * 0.8, 4.3, 0.2), f[2] * 0.6, f[3] * 0.6, f[4], DEMON_FLAME2)
		end
	end
	for _, f in { { 0, 2.6 }, { -0.7, 1.8 }, { 0.7, 1.8 } } do
		flame(Vector3.new(f[1], -3.5, 0.3), f[2], 1, math.pi, DEMON_FLAME)
	end

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 120, 40)
	light.Range = 16
	light.Brightness = 2.5
	light.Parent = core
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "Embers"
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Rate = 18
	embers.Lifetime = NumberRange.new(0.4, 0.9)
	embers.Speed = NumberRange.new(1, 4)
	embers.SpreadAngle = Vector2.new(180, 180)
	embers.Size = NumberSequence.new(0.35, 0)
	embers.LightEmission = 1
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 140, 40))
	embers.Parent = core
	e.rig = rig
	for _, r in rig do
		r.p.Transparency = 1
	end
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
		smashed = false,
		broken = false,
		rig = nil,
		chargeT = nil,
		from = nil,
		demonPos = nil,
		gone = false,
		creaked = false,
	}
	if e.kind == "Smash" then
		buildWall(e)
		return e
	elseif e.kind == "Demon" then
		buildDemon(e)
		return e
	end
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
	elseif e.kind == "Tree" then
		warning(e, e.w, 4.5, 0.1)
		-- дерево стоит у края плитки на своём пне из оврага и падает поперёк неё
		local L = e.w + 14
		-- блочный стиль (28.11): квадратный ствол со студами и жёлтыми полосами (опасность видна
		-- на фоне леса), крона из кубов, как у деревьев фона
		local trunk = newPart(part, {
			Name = "TreeTrunk",
			Size = Vector3.new(L, 2.6, 2.6),
			Color = Color3.fromRGB(150, 96, 52),
		})
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Top, Enum.NormalId.Bottom } do
			local tex = Instance.new("Texture")
			tex.Texture = STUD_TEX
			tex.Face = face
			tex.StudsPerTileU = 1
			tex.StudsPerTileV = 1
			tex.Color3 = Color3.fromRGB(80, 50, 26)
			tex.Transparency = 0.35
			tex.Parent = trunk
		end
		table.insert(e.body, trunk)
		-- полосы на стволе: те же «листья» (место по Ox/Oy/Oz), просто кольца вокруг ствола
		for _, y in { L * 0.3, L * 0.5, L * 0.7 } do
			local band = newPart(part, {
				Name = "TreeLeaves",
				Size = Vector3.new(2.9, 0.9, 2.9),
				Color = Color3.fromRGB(255, 204, 40),
			})
			band:SetAttribute("Oy", y)
			table.insert(e.body, band)
		end
		local rng = Random.new(e.index * 17)
		for k, o in { Vector3.new(0, 1, 0), Vector3.new(2.8, -1.6, 1.4), Vector3.new(-2.6, -1.2, -1.4), Vector3.new(0.4, -3.4, 0), Vector3.new(0, 4.2, 0) } do
			local d = if k == 1 then 8.5 elseif k == 5 then 4.6 else rng:NextNumber(5.4, 6.8)
			local leaf = newPart(part, {
				Name = "TreeLeaves",
				Size = Vector3.new(d, d, d),
				Color = Color3.fromRGB(78, 176, 64):Lerp(Color3.fromRGB(132, 206, 80), rng:NextNumber()),
			})
			local tex = Instance.new("Texture")
			tex.Texture = STUD_TEX
			tex.Face = Enum.NormalId.Top
			tex.StudsPerTileU = 2
			tex.StudsPerTileV = 2
			tex.Color3 = leaf.Color:Lerp(Color3.new(0, 0, 0), 0.45)
			tex.Transparency = 0.35
			tex.Parent = leaf
			leaf:SetAttribute("Ox", o.X)
			leaf:SetAttribute("Oy", L + o.Y)
			leaf:SetAttribute("Oz", o.Z)
			table.insert(e.body, leaf)
		end
		local xb = e.x + e.side * (e.w / 2 + 3)
		newPart(part, {
			Name = "TreeStump",
			Size = Vector3.new(3.6, 27, 3.6),
			CFrame = at(xb, 1.4 - 13.5, e.p),
			Color = Color3.fromRGB(122, 80, 44),
		})
	elseif e.kind == "Stalactite" then
		local d = HZ.StalactiteRadius * 2
		warning(e, d + 1, d + 1, 0.1)
		-- три бруска, книзу тоньше. Dy = центр бруска над остриём
		local tipY = 0
		for _, b in { { 1.2, 2.6 }, { 2.4, 3.8 }, { 3.6, 4.6 } } do
			local piece = newPart(part, {
				Name = "Stalactite",
				Size = Vector3.new(b[1], b[2], b[1]),
				Color = Color3.fromRGB(186, 150, 130), -- темнее и теплее декора: опасный
				Material = Enum.Material.Limestone,
			})
			piece:SetAttribute("Dy", tipY + b[2] / 2)
			tipY += b[2]
			table.insert(e.body, piece)
		end
		-- корень сталактита: каменный столб от свода до места, где он висит (не падает)
		local rootTop = 64
		local rootBottom = HZ.StalactiteHang + tipY - 0.3
		newPart(part, {
			Name = "StalRoot",
			Size = Vector3.new(4.4, rootTop - rootBottom, 4.4),
			CFrame = at(e.x, (rootTop + rootBottom) / 2, e.p) * CFrame.Angles(0, math.rad(45), 0),
			Color = Color3.fromRGB(176, 164, 160),
			Material = Enum.Material.Limestone,
		})
		-- трещина, по которой он отломится
		newPart(part, {
			Name = "StalCrack",
			Size = Vector3.new(4.6, 0.35, 4.6),
			CFrame = at(e.x, rootBottom + 0.1, e.p) * CFrame.Angles(0, math.rad(45), 0),
			Color = Color3.fromRGB(255, 90, 60),
			Material = Enum.Material.Neon,
		})
		-- пыль сыплется из трещины, пока он трещит
		local spot = newPart(part, {
			Name = "DustSpot",
			Size = Vector3.new(d, 0.2, d),
			CFrame = at(e.x, HZ.StalactiteHang + tipY + 0.5, e.p),
			Transparency = 1,
		})
		local dust = Instance.new("ParticleEmitter")
		dust.Name = "Dust"
		dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
		dust.Rate = 30
		dust.Lifetime = NumberRange.new(1.2, 1.8)
		dust.Speed = NumberRange.new(2, 6)
		dust.EmissionDirection = Enum.NormalId.Bottom
		dust.Acceleration = Vector3.new(0, -25, 0)
		dust.Size = NumberSequence.new(0.5, 1.4)
		dust.Transparency = NumberSequence.new(0.2, 1)
		dust.Color = ColorSequence.new(Color3.fromRGB(225, 214, 196))
		dust.Enabled = false
		dust.Parent = spot
	elseif e.kind == "Bats" then
		warning(e, e.w, 3.5, 0.1)
		-- стая: тело, два крыла и красные глаза у каждой мыши
		local rng = Random.new(e.index * 13)
		local n = math.max(4, math.floor(e.w / 2.6))
		for k = 1, n do
			local slotX = -e.w / 2 + (k - 0.5) * e.w / n + rng:NextNumber(-0.4, 0.4)
			local dy = rng:NextNumber(0, 1.6)
			local dp = rng:NextNumber(-0.9, 0.9)
			local phase = rng:NextNumber(0, 6)
			for _, role in { "Body", "WingL", "WingR", "Eyes" } do
				local bp = newPart(part, {
					Name = "Bat" .. role,
					Size = if role == "Body"
						then Vector3.new(1.2, 1.1, 1.3) -- блок, а не шар (блочный стиль)
						elseif role == "Eyes" then Vector3.new(0.6, 0.16, 0.1)
						else Vector3.new(1.9, 0.22, 1),
					Color = if role == "Eyes"
						then Color3.fromRGB(255, 50, 40)
						elseif role == "Body" then Color3.fromRGB(64, 46, 76)
						else Color3.fromRGB(46, 34, 58),
					Material = if role == "Eyes" then Enum.Material.Neon else Enum.Material.SmoothPlastic,
				})
				bp:SetAttribute("Dx", slotX)
				bp:SetAttribute("Dy", dy)
				bp:SetAttribute("Dz", dp)
				bp:SetAttribute("Ph", phase)
				table.insert(e.body, bp)
			end
		end
	elseif e.kind == "Train" then
		-- красная рамка над той половиной дыры, которую поезд закроет первой
		local a0, a1 = e.x + e.side * (e.w / 2 + 3), e.x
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
			local color = if k == 1 then nil else CONTAINER_COLORS[rng:NextInteger(1, #CONTAINER_COLORS)]
			if addModel(e, if k == 1 then "TrainLoco" else "TrainWagon", rot, {
				size = Vector3.new(len, TRAIN_H, HZ.TrainWidth),
				color = color,
			}, len) and color then
				brightWagon(e.models[#e.models].m, color)
			end
		end
		if okModels then
			return e
		end
		for k, len in HZ.TrainCars do
			local car = newPart(part, {
				Name = "TrainCar",
				Size = Vector3.new(len, TRAIN_H, HZ.TrainWidth),
				Color = if k == 1 then Color3.fromRGB(170, 40, 30) else CONTAINER_COLORS[rng:NextInteger(1, #CONTAINER_COLORS)],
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

-- угол дерева от вертикали: качается и скрипит, потом падает и к LockerFallAt лежит (90°)
local TREE_FALL = 0.45
local function treeAngle(t: number): number
	local start = HZ.LockerFallAt - TREE_FALL
	if t < start then
		return math.sin(t * 6) * math.rad(3) * math.min(1, t / 0.3)
	end
	local k = math.clamp((t - start) / TREE_FALL, 0, 1)
	return math.rad(90) * k * k
end

-- остриё сталактита над плиткой: висит и дрожит, в Warn падает и втыкается в плитку
local STAL_FALL = 0.28
local function stalTip(t: number): number
	if t < HZ.Warn then
		local shake = if t > HZ.Warn - 0.6 then math.sin(t * 60) * 0.12 else 0
		return HZ.StalactiteHang + shake
	end
	local k = math.clamp((t - HZ.Warn) / STAL_FALL, 0, 1)
	return HZ.StalactiteHang - (HZ.StalactiteHang + 1.5) * k * k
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

local function trainFront(e: Entry): number
	return e.tail - e.side * TRAIN_LEN
end

-- поезд едет в сторону -side с постоянной скоростью. Её считаем один раз, в первом кадре:
-- нос дойдёт до середины переезда через TrainMargin секунд после прибега игрока
-- (по его скорости сейчас). Не ждёт: игрок затормозил = не успел
local function trainStep(e: Entry, dt: number)
	if e.speed == 0 then
		local pp, v = runner()
		local tArrive = if pp then math.max(0.3, (e.p - pp) / v) else 2
		local dist = (trainFront(e) - e.x) * e.side
		e.speed = math.clamp(dist / (tArrive + HZ.TrainMargin), HZ.TrainSpeedMin, HZ.TrainSpeedMax)
	end
	e.tail -= e.side * e.speed * dt
end

-- осколки: всё, что было стеной или демоном, разлетается вперёд и гаснет
local function burst(e: Entry, from: Vector3, color: Color3)
	local rng = Random.new()
	for _, p in e.body do
		if p.Parent then
			p.Anchored = false
			p.CanCollide = false
			p.Massless = true
			local away = p.Position - from
			local dir = if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis
			p.AssemblyLinearVelocity = dir * rng:NextNumber(10, 26) + Vector3.new(0, rng:NextNumber(6, 18), -rng:NextNumber(18, 40))
			p.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-10, 10), rng:NextNumber(-10, 10), rng:NextNumber(-10, 10))
			task.delay(rng:NextNumber(0.5, 0.9), function()
				if p.Parent then
					TweenService:Create(p, TweenInfo.new(0.4), { Transparency = 1 }):Play()
				end
			end)
			Debris:AddItem(p, 1.6)
		end
	end
	table.clear(e.lights)
	local spot = Instance.new("Part")
	spot.Anchored = true
	spot.CanCollide = false
	spot.CanQuery = false
	spot.Transparency = 1
	spot.Size = Vector3.one
	spot.CFrame = CFrame.new(from)
	spot.Parent = e.part
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Speed = NumberRange.new(8, 26)
	pe.SpreadAngle = Vector2.new(80, 80)
	pe.Lifetime = NumberRange.new(0.3, 0.7)
	pe.Size = NumberSequence.new(0.6, 0)
	pe.LightEmission = 0.8
	pe.Color = ColorSequence.new(color)
	pe.Acceleration = Vector3.new(0, -30, 0)
	pe.Rate = 0
	pe.Parent = spot
	pe:Emit(40)
	Debris:AddItem(spot, 1.5)
end

local BURST_COLOR = {
	School = Color3.fromRGB(210, 170, 110),
	Hell = Color3.fromRGB(255, 110, 30),
	Parking = Color3.fromRGB(255, 200, 120),
	Forest = Color3.fromRGB(190, 150, 90),
	Cave = Color3.fromRGB(190, 140, 255),
}

-- пробил (punched = кулаком: замедление и трюк) или врезался (стена всё равно ломается)
local function breakIt(e: Entry, from: Vector3, punched: boolean)
	if e.broken then
		return
	end
	e.broken = true
	e.smashed = e.smashed or punched
	local loc = if e.kind == "Demon" then "Hell" else (e.part:GetAttribute("Loc") or "School")
	burst(e, from, BURST_COLOR[loc] or Color3.new(1, 1, 1))
	Sfx.play("Hit", { pitch = if e.kind == "Demon" then 0.7 else 0.85, volume = 0.3 })
	if e.kind == "Demon" then
		Sfx.play("Fire", { pitch = 1.4, volume = 0.25 })
	elseif loc == "School" or loc == "Forest" then
		Sfx.play("Metal", { pitch = 0.55, volume = 0.2 })
	else
		Sfx.play("Shatter", { pitch = if loc == "Hell" then 0.7 else 1.2 })
	end
	if punched then
		Scenery.hitStop()
		Fx.addTrauma(0.45)
		Fx.dip(5)
	end
end

-- где демон сейчас (мировые координаты) и куда смотрит
local function demonStep(e: Entry, t: number, root: BasePart?, dt: number)
	if not e.rig or e.broken then
		return
	end
	local o = State.origin()
	local pp, v = runner()
	pp = pp or e.p
	local lx = if root then root.Position.X - o.X else e.x
	local head = if root then root.Position + Vector3.new(0, 1.6, 0) else o + Vector3.new(e.x, 3, -e.p)
	local target: Vector3
	if e.gone then
		-- промахнулся по тебе и улетает вверх
		target = (e.demonPos or head) + Vector3.new(0, 30 * dt, 10 * dt)
		e.demonPos = target
	elseif e.chargeT then
		-- бросок: от места зависания к игроку, к концу быстрее. Кончается в DemonStopAt перед
		-- камерой и чуть ниже: вплотную демон закрыл бы весь экран
		local k = math.clamp((t - e.chargeT) / HZ.DemonCharge, 0, 1)
		local cam = workspace.CurrentCamera
		local face = cam.CFrame.Position + cam.CFrame.LookVector * HZ.DemonStopAt - Vector3.new(0, 1.5, 0)
		e.demonPos = (e.from :: Vector3):Lerp(face, k * (0.6 + 0.4 * k))
	else
		local hover = o
			+ Vector3.new(
				lx * 0.75 + e.x * 0.25 + math.sin(t * 1.7) * 3,
				HZ.DemonHeight + math.sin(t * 3.3) * 0.8,
				-(pp + HZ.DemonAhead)
			)
		if t < 0.5 then
			-- вылетает из лавы впереди
			local k = t / 0.5
			target = hover:Lerp(hover - Vector3.new(0, 26, 0), (1 - k) * (1 - k))
			e.demonPos = target
		else
			local cur = e.demonPos or hover
			e.demonPos = cur:Lerp(hover, math.min(1, dt * 7))
		end
		-- замах, потом бросок, когда игрок подбежал к месту демона (удар придётся на середину
		-- плитки, как и раньше без замаха: замах начинается на DemonWindup раньше)
		local wind = HZ.DemonWindup
		if
			not e.windT
			and t >= HZ.DemonMinHover - wind
			and (pp >= e.p - v * (HZ.DemonCharge + wind) - 4 or t > 4.5 - wind)
		then
			e.windT = t
			Sfx.play("Fire", { at = e.demonPos, pitch = 0.45, volume = 0.5 })
		end
		if e.windT and t >= e.windT + wind then
			e.chargeT = t
			e.from = e.demonPos
			Sfx.play("Fire", { at = e.demonPos, pitch = 0.6, volume = 0.45 })
		end
	end
	local pos = e.demonPos :: Vector3
	local look = if (head - pos).Magnitude > 0.5 then CFrame.lookAt(pos, head) else CFrame.new(pos)
	local fade = if t < 0.15 then 1 - t / 0.15 else 0
	-- замах: 0..1 за DemonWindup (правая лапа назад-вверх), в броске лапа выбрасывается вперёд
	local wk = if e.windT then math.clamp((t - e.windT) / HZ.DemonWindup, 0, 1) else 0
	local ck = if e.chargeT then math.clamp((t - e.chargeT) / 0.15, 0, 1) else 0
	local flare = if e.chargeT then 1 else wk -- вспышка глаз и пламени
	local idle = math.sin(t * 4) * 0.12
	-- куда смотрит лапа (от плеча, в осях демона, -Z = к игроку): покой вниз-вперёд, замах
	-- правой вверх-назад-вбок (кулак у головы), бросок обеими вперёд
	local armDir = {}
	for _, sx in { 1, -1 } do
		local rest = Vector3.new(sx * 0.3, -0.85, -0.45 + (if sx > 0 then idle else -idle))
		local up = if sx > 0 then Vector3.new(0.55, 0.75, 0.45) else rest
		local hitDir = Vector3.new(-sx * 0.1, -0.2, -1)
		armDir[sx] = rest:Lerp(up, wk):Lerp(hitDir, ck * (if sx > 0 then 1 else 0.6)).Unit
	end
	for _, r in e.rig do
		local cf
		if r.arm and not r.flame then
			-- поворот, который направляет висящую лапу (0, -1, 0) вдоль armDir
			local dir = armDir[r.arm]
			local axis = Vector3.new(0, -1, 0):Cross(dir)
			local rot = if axis.Magnitude > 1e-4
				then CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(-dir.Y, -1, 1)))
				else CFrame.identity
			cf = look * CFrame.new(DEMON_SHOULDER[r.arm]) * rot * r.off
		else
			cf = look * r.off
		end
		if r.flame then
			-- язык пламени мерцает (растёт от основания), при замахе вспыхивает выше и светлее
			local s0 = r.size :: Vector3
			local k = 1 + 0.18 * math.sin(t * 13 + r.flame * 1.7) + 0.45 * flare
			r.p.Size = Vector3.new(s0.X, s0.Y * k, s0.Z)
			cf = cf * CFrame.new(0, s0.Y * (k - 1) / 2, 0)
			r.p.Color = (r.color :: Color3):Lerp(Color3.new(1, 0.95, 0.75), 0.4 * flare)
		elseif r.p.Name == "Eye" or r.p.Name == "Mouth" then
			r.p.Color = (r.color :: Color3):Lerp(Color3.new(1, 1, 1), 0.7 * flare)
		end
		r.p.CFrame = cf
		r.p.Transparency = fade
	end
end

local function update(e: Entry, t: number, root: BasePart?, frameDt: number)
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
		elseif e.kind == "Fire" and t >= HZ.Warn then
			e.sounded = true
			Sfx.play("Fire", { at = spot })
		elseif e.kind == "Tree" then
			if not e.creaked then
				e.creaked = true
				Sfx.play("Metal", { at = spot + Vector3.new(e.side * e.w / 2, 10, 0), pitch = 0.32, volume = 0.4 })
			elseif t >= HZ.LockerFallAt then
				e.sounded = true
				Sfx.play("Hit", { at = spot, pitch = 0.45, volume = 0.5 })
			end
		elseif e.kind == "Stalactite" then
			if not e.creaked then
				e.creaked = true
				Sfx.play("Metal", { at = spot + Vector3.new(0, 20, 0), pitch = 1.9, volume = 0.2 })
			elseif t >= HZ.Warn + STAL_FALL then
				e.sounded = true
				Sfx.play("Hit", { at = spot, pitch = 0.55, volume = 0.45 })
			end
		elseif e.kind == "Bats" and t >= HZ.LampDropAt then
			e.sounded = true
			Sfx.play("Whoosh", { at = spot + Vector3.new(e.side * 10, 3, 0), pitch = 1.8, volume = 0.4 })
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

	if e.kind == "Demon" then
		demonStep(e, t, root, frameDt)
	elseif e.kind == "Smash" then
		-- мигалки на стенах (если есть)
		for k, l in e.lights do
			l.Transparency = if (math.floor(os.clock() * 3) + k) % 2 == 0 then 0 else 0.7
		end
	elseif e.kind == "Locker" then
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
	elseif e.kind == "Tree" then
		local L = e.w + 14
		local pivot = at(e.x + e.side * (e.w / 2 + 3), 1.4, e.p) * CFrame.Angles(0, 0, e.side * treeAngle(t))
		for _, part in e.body do
			if part.Name == "TreeTrunk" then
				part.CFrame = pivot * CFrame.new(0, L / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
			elseif part.Name == "TreeLeaves" then
				part.CFrame = pivot * CFrame.new(part:GetAttribute("Ox") or 0, part:GetAttribute("Oy") or 0, part:GetAttribute("Oz") or 0)
			end
		end
	elseif e.kind == "Stalactite" then
		local tip = stalTip(t)
		for _, part in e.body do
			if part.Name == "Stalactite" then
				part.CFrame = at(e.x, tip + (part:GetAttribute("Dy") or 0), e.p) * CFrame.Angles(0, math.rad(45), 0)
			end
		end
		local spot = e.part:FindFirstChild("DustSpot")
		local dust = spot and spot:FindFirstChild("Dust") :: ParticleEmitter?
		if dust then
			dust.Enabled = t < HZ.Warn + 0.1
		end
	elseif e.kind == "Bats" then
		local arrive = math.clamp((t - HZ.LampDropAt) / 0.35, 0, 1)
		arrive = 1 - (1 - arrive) ^ 2
		for _, part in e.body do
			local dx, dy, dz = part:GetAttribute("Dx") or 0, part:GetAttribute("Dy") or 0, part:GetAttribute("Dz") or 0
			local ph = part:GetAttribute("Ph") or 0
			-- до налёта кружат сбоку от дороги, потом висят на своём месте поперёк плитки
			local away = Vector3.new(e.x + e.side * (e.w / 2 + 34) + math.cos(t * 2 + ph) * 6, 15 + dy + math.sin(t * 3 + ph), e.p + 8 + math.sin(t * 2 + ph) * 6)
			local slot = Vector3.new(e.x + dx + math.sin(t * 2.3 + ph) * 0.3, HZ.LampY + 0.9 + dy + math.sin(t * 5 + ph) * 0.3, e.p + dz)
			local pos = away:Lerp(slot, arrive)
			local body = at(pos.X, pos.Y, pos.Z)
			local flap = math.sin(t * 28 + ph) * 0.7
			if part.Name == "BatBody" then
				part.CFrame = body
			elseif part.Name == "BatEyes" then
				part.CFrame = body * CFrame.new(0, 0.18, 0.55)
			elseif part.Name == "BatWingL" then
				part.CFrame = body * CFrame.new(-0.5, 0.1, 0) * CFrame.Angles(0, 0, flap) * CFrame.new(-0.95, 0, 0)
			else
				part.CFrame = body * CFrame.new(0.5, 0.1, 0) * CFrame.Angles(0, 0, -flap) * CFrame.new(0.95, 0, 0)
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
local lastFrame: number? = nil

-- надпись сверху экрана, пока опасность впереди ещё предупреждает. Подсказывает, что делать:
-- игрок бежит в -Z, значит +X у него справа
local function alertText(e: Entry): string
	local key = if State.touchMode then "" else " (CLICK)"
	if e.kind == "Smash" then
		return "! WALL: PUNCH IT" .. key .. " !"
	elseif e.kind == "Demon" then
		return if e.chargeT then "PUNCH NOW!" else "! DEMON: PUNCH WHEN IT ATTACKS !"
	end
	if e.kind == "Locker" then
		return if State.touchMode then "! LOCKERS: JUMP OVER !" else "! LOCKERS: JUMP OVER (SPACE) !"
	elseif e.kind == "Lamp" then
		return if State.touchMode then "! LAMPS: SLIDE UNDER !" else "! LAMPS: SLIDE UNDER (C) !"
	elseif e.kind == "Fire" then
		return if e.side > 0 then "! FIRE: GO LEFT !" else "! FIRE: GO RIGHT !"
	elseif e.kind == "Tree" then
		return if State.touchMode then "! TREE FALLING: JUMP OVER !" else "! TREE FALLING: JUMP OVER (SPACE) !"
	elseif e.kind == "Stalactite" then
		return if e.side > 0 then "! STALACTITE: GO LEFT !" else "! STALACTITE: GO RIGHT !"
	elseif e.kind == "Bats" then
		return if State.touchMode then "! BATS: SLIDE UNDER !" else "! BATS: SLIDE UNDER (C) !"
	end
	-- поезд справа (+X) = прыгай левее: туда он доедет последним
	return if e.side > 0 then "! TRAIN: HURRY, JUMP LEFT !" else "! TRAIN: HURRY, JUMP RIGHT !"
end

local function alertFor(e: Entry, t: number, pp: number?): boolean
	if e.kind == "Demon" then
		return e.t0 ~= nil and not e.broken and not e.gone and not e.hit
	end
	if e.hit or (pp and pp > e.p + 1) then
		return false
	end
	if e.kind == "Smash" then
		return not e.broken and pp ~= nil and e.p - pp < 70
	end
	if e.kind == "Train" then
		-- пока нос не проехал всю ширину плитки
		return (trainFront(e) - (e.x - e.side * e.w / 2)) * e.side > 0
	end
	if e.kind == "Locker" or e.kind == "Lamp" or e.kind == "Tree" or e.kind == "Bats" or e.kind == "Stalactite" then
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
	if e.kind == "Demon" then
		-- долетел до тебя, а ты не ударил: стан, демон улетает
		if e.chargeT and not e.hit and not e.smashed and not e.broken and not e.gone and t - e.chargeT >= HZ.DemonCharge then
			if os.clock() >= State.stunUntil then
				local o = State.origin()
				hit(e, root, o.Z - root.Position.Z)
			end
			e.gone = true
			Sfx.play("Hit", { pitch = 0.6, volume = 0.3 })
		end
		return
	elseif e.kind == "Smash" then
		if e.broken or e.smashed or e.hit or os.clock() < State.stunUntil then
			return
		end
		local o = State.origin()
		local pos = root.Position
		local pp = o.Z - pos.Z
		if math.abs(pp - e.p) < 1.6 and math.abs(pos.X - o.X - e.x) < e.w / 2 + 0.5 and pos.Y - 3 - o.Y < HZ.SmashHeight then
			hit(e, root, pp)
			breakIt(e, pos + Vector3.new(0, 1, -1), false)
		end
		return
	end
	local guard = if e.kind == "Train"
		then HZ.Warn - 0.45
		elseif e.kind == "Locker" or e.kind == "Tree" then HZ.LockerFallAt
		elseif e.kind == "Lamp" or e.kind == "Bats" then HZ.LampDropAt + 0.3
		elseif e.kind == "Stalactite" then HZ.Warn + 0.15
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
	if e.kind == "Lamp" or e.kind == "Bats" then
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
	elseif e.kind == "Locker" or e.kind == "Tree" then
		local b = if e.kind == "Tree" then 0 else lockerBottom(t)
		if
			math.abs(pp - e.p) < 3
			and math.abs(lx - e.x) < e.w / 2 + 0.5
			and feet < b + HZ.LockerHeight - 0.2
			and head > b
		then
			hit(e, root, pp)
		end
	elseif e.kind == "Stalactite" then
		-- упал и торчит из плитки: задевает, пока не обошёл (выше не перепрыгнуть)
		local d = Vector2.new(lx - e.x, pp - e.p).Magnitude
		if d < HZ.StalactiteRadius + 0.8 and feet < 9 then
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

-- по чему сейчас попадёт удар: стена впереди рядом или демон в броске рядом с лицом
function Hazards.target(): Entry?
	local c = player.Character
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local o = State.origin()
	local pp = o.Z - root.Position.Z
	local lx = root.Position.X - o.X
	local v = math.max(-root.AssemblyLinearVelocity.Z, 0)
	local cam = workspace.CurrentCamera.CFrame.Position
	for _, e in entries do
		if not e.broken and not e.smashed and not e.hit then
			if e.kind == "Smash" then
				local d = e.p - pp
				if d > -1 and d < Config.Punch.Reach + v * 0.12 and math.abs(lx - e.x) < e.w / 2 + 2 then
					return e
				end
			elseif e.kind == "Demon" and e.chargeT and e.demonPos and not e.gone then
				if (e.demonPos - cam).Magnitude < DEMON_PUNCH_DIST then
					return e
				end
			end
		end
	end
	return nil
end

-- удар попал: кулак долетает чуть позже нажатия (после замаха)
function Hazards.punch(e: Entry)
	e.smashed = true
	task.delay(0.11, function() -- когда рука выпрямилась (Pose.PUNCH_HIT)
		local from = if e.kind == "Demon" and e.demonPos
			then e.demonPos
			else State.origin() + Vector3.new(e.x, 5, -e.p)
		breakIt(e, from, true)
	end)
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
		local dt = if lastFrame then math.clamp(os.clock() - lastFrame, 0, 0.1) else 0
		lastFrame = os.clock()
		for _, part in track:GetChildren() do
			local kind = part:GetAttribute("HazKind")
			-- стену видно издалека, остальное появляется, когда опасность сработала
			if part:IsA("BasePart") and kind and (part:GetAttribute("HazT0") or kind == "Smash") then
				local e = entries[part] or build(part)
				entries[part] = e
				e.t0 = part:GetAttribute("HazT0") or e.t0
				local t = if e.t0 then now - e.t0 else 0
				update(e, t, root, dt)
				if root and State.running() then
					check(e, t, root)
				end
				if alertFor(e, t, pp) and (not alert or e.p < alert.p) then
					alert = e
				end
			end
		end
		-- текст только с настройкой «Text hints»: без неё хватает знака «!» и сигнала самой опасности
		local showAlert = alert ~= nil and State.running() and State.hints()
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
