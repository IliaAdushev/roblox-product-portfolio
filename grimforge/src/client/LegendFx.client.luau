--!strict
-- Вид легендарок (задача Лг1, 10-й уровень оружия), только то, что видно. Эффекты на клиенте, без Highlight:
--  «вау»: золотое кольцо расходится вокруг персонажа и искры (видят все), у взявшего сверху золотая надпись на 2 с;
--  меч: волна по направлению удара (лента-полумесяц и искры), летит и тает;
--  огненная палочка: огненная зона на земле после взрыва метеорита (пламя по кругу, полупрозрачная гарь);
--  Молотов: огненное кольцо вокруг игрока, едет за ним (атрибут игрока Config.Weapons.Molotov.RingAttr);
--  ножи: кровотечение, мелкие тёмно-красные искры на враге, пока оно идёт (без крови).
-- Всё из запаса, новых деталей каждый кадр нет. Время идёт только без паузы (соло, экран прокачки): как у остального.
-- Числа и описания частиц: Config.LegendFx.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return -- только на сервере забега
end
local FxKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FxKit"))
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local FX = Config.LegendFx
local me = Players.LocalPlayer
local wandRemotes = ReplicatedStorage:WaitForChild("WandRemotes")
local enemyRemotes = ReplicatedStorage:WaitForChild("EnemyRemotes")
local levelRemotes = ReplicatedStorage:WaitForChild("LevelRemotes")
local pausedAttr = Config.Xp.Attr.Paused

local PARKED = CFrame.new(0, -500, 0)
local folder = Instance.new("Folder")
folder.Name = "LegendFx"
folder.Parent = workspace

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function ghost(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size
	p.CFrame = PARKED
	p.Parent = folder
	return p
end

local function pool<T>(make: () -> T): { take: () -> T, give: (T) -> () }
	local free: { T } = {}
	return {
		take = function(): T
			return table.remove(free) or make()
		end,
		give = function(x: T)
			table.insert(free, x)
		end,
	}
end

local function isPaused(): boolean
	return ReplicatedStorage:GetAttribute(pausedAttr) == true
end

-- уровень пола под игроком: как на сервере (центр тела минус высота бёдер и половина туловища)
local function feetOf(character: Model): Vector3?
	local root = character:FindFirstChild("HumanoidRootPart")
	local hum = character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and hum then
		return root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0)
	end
	return nil
end

-- ---------------------------------------------------------------- «вау»

local W = FX.Wow
-- кольцо: прозрачная плоская деталь, на верхней грани круг с золотым ободком (SurfaceGui), размер детали = размер кольца
type RingPart = { part: Part, stroke: UIStroke }
local wowRing = pool(function(): RingPart
	local p = ghost("WowRing", Vector3.new(2, W.Ring.Height, 2))
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Top
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(400, 400)
	sg.LightInfluence = 0
	sg.Brightness = 2
	sg.Parent = p
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 1)
	f.Parent = sg
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	local st = Instance.new("UIStroke")
	st.Color = rgb(W.Ring.Color)
	st.Thickness = 400 * W.Ring.Width -- толщина ободка в пикселях полотна 400 на 400
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = f
	return { part = p, stroke = st }
end)
local wowSparks = ghost("WowSparks", Vector3.new(0.2, 0.2, 0.2))
do
	local sp = W.Sparks
	local e = Instance.new("ParticleEmitter")
	e.Name = "Sparks"
	e.Color = ColorSequence.new(rgb(sp.Color))
	e.Size = NumberSequence.new(sp.Size, 0.05)
	e.Transparency = NumberSequence.new(0, 0.8)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Lifetime = NumberRange.new(sp.Lifetime * 0.6, sp.Lifetime)
	e.Speed = NumberRange.new(sp.Speed[1], sp.Speed[2])
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -10, 0)
	e.Drag = 2
	e.Rate = 0
	e.Parent = wowSparks
end

type Ring = { ring: RingPart, at: Vector3, born: number }
local rings: { Ring } = {}

local gui = Instance.new("ScreenGui")
gui.Name = "LegendWow"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 20
gui.Enabled = true
gui.Parent = me:WaitForChild("PlayerGui")

local title = Instance.new("TextLabel")
title.Name = "Title"
title.BackgroundTransparency = 1
title.AnchorPoint = Vector2.new(0.5, 0)
title.Position = UDim2.new(0.5, 0, 0, W.TextTop)
title.Size = UDim2.new(1, 0, 0, W.TextSize + 10)
title.FontFace = UiKit.RunFont(true) -- шрифт как у экрана прокачки
title.TextSize = W.TextSize
title.TextColor3 = rgb(W.TextColor)
title.TextStrokeColor3 = rgb(W.StrokeColor)
title.TextStrokeTransparency = 0.3
title.Visible = false
title.Parent = gui
local titleUntil = 0

local function showTitle(text: string)
	title.Text = text
	title.TextTransparency = 0
	title.TextStrokeTransparency = 0.3
	title.Visible = true
	titleUntil = os.clock() + W.TextTime
end

levelRemotes:WaitForChild("Legend").OnClientEvent:Connect(function(player: Player, weaponId: string, synergy: boolean?)
	local character = player and player.Character
	local feet = character and feetOf(character)
	local SW = Config.Synergies.Wow -- Сн1: то же «вау», только фиолетовое
	local ringColor = rgb(if synergy then SW.Color else W.Ring.Color)
	if feet then
		local ring = wowRing.take()
		ring.stroke.Color = ringColor
		ring.stroke.Transparency = W.Ring.Transparency
		ring.part.Size = Vector3.new(1, W.Ring.Height, 1)
		ring.part.CFrame = CFrame.new(feet + Vector3.new(0, W.Ring.Height, 0))
		table.insert(rings, { ring = ring, at = feet, born = os.clock() })
		wowSparks.CFrame = CFrame.new(feet + Vector3.new(0, 3, 0))
		local sp = wowSparks:FindFirstChild("Sparks") :: ParticleEmitter
		sp.Color = ColorSequence.new(rgb(if synergy then SW.Color else W.Sparks.Color))
		sp:Emit(W.Sparks.Count)
	end
	if player == me then
		local cfg = (Config.Weapons :: any)[weaponId]
		title.TextColor3 = rgb(if synergy then SW.TextColor else W.TextColor)
		title.TextStrokeColor3 = rgb(if synergy then SW.StrokeColor else W.StrokeColor)
		showTitle(
			(if cfg and cfg.Title then cfg.Title else weaponId)
				.. ": "
				.. (if synergy then SW.Text else Config.LevelUi.Texts.LegendWow)
		)
	end
end)

-- ---------------------------------------------------------------- меч: волна

local WV = FX.Sword.Wave
local POINTS = 5

type BeamItem = { beam: Beam, base: number, w: number, i: number }
type Wave = {
	fade: number, -- секунд, как волна тает в конце пути (0 = ещё летит)
	part: Part, -- несёт ленту и искры, едет вперёд
	dir: Vector3,
	origin: Vector3,
	speed: number,
	length: number,
	dist: number,
	beams: { BeamItem },
	sparks: ParticleEmitter,
}

local waves: { Wave } = {}
local wavePool = pool(function(): Wave
	local part = ghost("SwordWave", Vector3.new(2, 0.2, 0.6))
	local atts: { Attachment } = {}
	for _ = 1, POINTS do
		local a = Instance.new("Attachment")
		a.Parent = part
		table.insert(atts, a)
	end
	local beams: { BeamItem } = {}
	for _, l in WV.Layers do
		for i = 1, POINTS - 1 do
			local b = Instance.new("Beam")
			b.Attachment0 = atts[i]
			b.Attachment1 = atts[i + 1]
			b.FaceCamera = false
			b.Segments = 1
			b.Color = ColorSequence.new(rgb(l.Color))
			b.LightEmission = l.Emission
			b.LightInfluence = 0
			b.Enabled = false
			b.Parent = part
			table.insert(beams, { beam = b, base = l.Transparency, w = l.Width, i = i })
		end
	end
	local sp = WV.Sparks
	local e = Instance.new("ParticleEmitter")
	e.Name = "Sparks"
	e.Color = ColorSequence.new(rgb(sp.Color))
	e.Size = NumberSequence.new(sp.Size, 0)
	e.Transparency = NumberSequence.new(0, 0.8)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Lifetime = NumberRange.new(sp.Lifetime * 0.6, sp.Lifetime)
	e.Speed = NumberRange.new(sp.Speed[1], sp.Speed[2])
	e.SpreadAngle = Vector2.new(60, 60)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = part
	return {
		part = part,
		dir = Vector3.zero,
		origin = Vector3.zero,
		speed = 0,
		length = 0,
		dist = 0,
		beams = beams,
		sparks = e,
		fade = 0,
	}
end)

-- форма ленты-полумесяца для полуширины half: точки по параболе, середина выступает вперёд
local function shapeWave(w: Wave, half: number)
	local atts = {}
	for _, c in w.part:GetChildren() do
		if c:IsA("Attachment") then
			table.insert(atts, c)
		end
	end
	for i, a in atts do
		local u = (i - (POINTS + 1) / 2) / ((POINTS - 1) / 2) -- от -1 до 1
		-- ось X вдоль ленты, ось Y горизонтально вперёд (лента лежит плоско)
		a.CFrame = CFrame.fromMatrix(Vector3.new(u * half, 0, -WV.Bulge * half * (1 - u * u)), Vector3.xAxis, -Vector3.zAxis)
	end
	for _, item in w.beams do
		local i = item.i
		local u0 = (i - (POINTS + 1) / 2) / ((POINTS - 1) / 2)
		local u1 = (i + 1 - (POINTS + 1) / 2) / ((POINTS - 1) / 2)
		item.beam.Width0 = item.w * (1 - math.abs(u0) ^ 1.5)
		item.beam.Width1 = item.w * (1 - math.abs(u1) ^ 1.5)
		item.beam.Transparency = NumberSequence.new(item.base)
		item.beam.Enabled = true
	end
	w.part.Size = Vector3.new(half * 2, 0.2, 0.6)
end

wandRemotes:WaitForChild("SwordWave").OnClientEvent:Connect(
	function(origin: Vector3, dir: Vector3, length: number, speed: number, half: number)
		local w = wavePool.take()
		w.origin = origin + Vector3.new(0, WV.Height, 0)
		w.dir = dir
		w.length = length
		w.speed = speed
		w.dist = 0
		w.fade = 0
		shapeWave(w, half)
		w.part.CFrame = CFrame.lookAt(w.origin, w.origin + dir)
		w.sparks.Rate = WV.Sparks.Rate * half / 8
		table.insert(waves, w)
	end
)

-- ---------------------------------------------------------------- огненная зона метеорита

local Z = FX.Meteor.Zone
type Zone = {
	scorch: Part,
	area: Part,
	flames: { ParticleEmitter },
	rates: { number },
	light: PointLight,
}
local zonePool = pool(function(): Zone
	local scorch = ghost("MeteorScorch", Vector3.new(Z.Scorch.Height, 2, 2))
	scorch.Shape = Enum.PartType.Cylinder
	scorch.Material = Enum.Material.SmoothPlastic
	scorch.Color = rgb(Z.Scorch.Color)
	local area = ghost("MeteorFire", Vector3.new(2, 0.2, 2))
	local flames, rates = {}, {}
	for _, spec in Config.Molotov.Flames do
		local e = FxKit.Emitter(spec, area)
		e.Enabled = false
		table.insert(flames, e)
		table.insert(rates, spec.Rate or 0)
	end
	local att = Instance.new("Attachment")
	att.Parent = area
	local light = Instance.new("PointLight")
	light.Color = rgb(Z.Light.Color)
	light.Range = Z.Light.Range
	light.Brightness = Z.Light.Brightness
	light.Shadows = false
	light.Enabled = false
	light.Parent = att
	return { scorch = scorch, area = area, flames = flames, rates = rates, light = light }
end)
type LiveZone = { z: Zone, left: number, total: number, fading: boolean }
local liveZones: { LiveZone } = {}
local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude

wandRemotes:WaitForChild("Explode").OnClientEvent:Connect(
	function(_id: number, pos: Vector3, _count: number?, radius: number?, legend: boolean?, zoneTime: number?)
		if legend ~= true or not radius or not zoneTime or zoneTime <= 0 then
			return
		end
		floorParams.FilterDescendantsInstances = { folder, workspace:FindFirstChild("EnemyViews") :: Instance }
		local hit = workspace:Raycast(pos, Vector3.new(0, -12, 0), floorParams)
		local floorPos = if hit then hit.Position else pos - Vector3.new(0, Config.Fireball.TargetHeight, 0)
		local z = zonePool.take()
		z.scorch.Size = Vector3.new(Z.Scorch.Height, radius * 2, radius * 2)
		z.scorch.CFrame = CFrame.new(floorPos + Vector3.new(0, Z.Scorch.Height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		z.scorch.Transparency = Z.Scorch.Transparency
		z.area.Size = Vector3.new(radius * 2, 0.2, radius * 2)
		z.area.CFrame = CFrame.new(floorPos + Vector3.new(0, 0.2, 0))
		local k = (radius / Config.Weapons.Molotov.Radius) ^ 2 -- Rate в Config для радиуса Молотова
		for i, e in z.flames do
			e.Rate = z.rates[i] * k
			e.Enabled = true
		end
		z.light.Enabled = true
		z.light.Brightness = Z.Light.Brightness
		table.insert(liveZones, { z = z, left = zoneTime, total = zoneTime, fading = false })
	end
)

-- ---------------------------------------------------------------- Молотов: огненное кольцо

local R = FX.Ring
type RingFx = { scorch: Part, area: Part, flames: { ParticleEmitter }, rates: { number }, radius: number }
local ringPool = pool(function(): RingFx
	local scorch = ghost("RingScorch", Vector3.new(0.06, 2, 2))
	scorch.Shape = Enum.PartType.Cylinder
	scorch.Material = Enum.Material.Neon
	scorch.Color = rgb(R.Scorch.Color)
	scorch.Transparency = R.Scorch.Transparency
	local area = ghost("RingFire", Vector3.new(2, 0.2, 2))
	local flames, rates = {}, {}
	for _, spec in R.Flames do
		local e = FxKit.Emitter(spec, area)
		e.Enabled = false
		table.insert(flames, e)
		table.insert(rates, spec.Rate or 0)
	end
	return { scorch = scorch, area = area, flames = flames, rates = rates, radius = 0 }
end)
local ringFx: { [Player]: RingFx } = {}

local function dropRing(player: Player)
	local r = ringFx[player]
	if r then
		ringFx[player] = nil
		for _, e in r.flames do
			e.Enabled = false
			e:Clear()
		end
		r.scorch.CFrame = PARKED
		r.area.CFrame = PARKED
		ringPool.give(r)
	end
end

local function updateRings()
	local attr = Config.Weapons.Molotov.RingAttr
	for _, player in Players:GetPlayers() do
		local radius = player:GetAttribute(attr)
		local character = player.Character
		local feet = if typeof(radius) == "number" and character and not player:GetAttribute("Fallen") then feetOf(character) else nil
		if not feet or typeof(radius) ~= "number" then
			dropRing(player)
			continue
		end
		local r = ringFx[player]
		if not r then
			r = ringPool.take()
			ringFx[player] = r
		end
		if r.radius ~= radius then
			r.radius = radius
			r.scorch.Size = Vector3.new(0.06, radius * 2, radius * 2)
			r.area.Size = Vector3.new(radius * 2, 0.2, radius * 2)
			local k = radius / Config.Weapons.Molotov.Radius
			for i, e in r.flames do
				e.Rate = r.rates[i] * k
				e.Enabled = true
			end
		end
		r.scorch.CFrame = CFrame.new(feet + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.rad(90))
		r.area.CFrame = CFrame.new(feet + Vector3.new(0, R.Height, 0))
	end
end

Players.PlayerRemoving:Connect(dropRing)

-- ---------------------------------------------------------------- кровотечение

local B = FX.Bleed
type Bleeding = { part: Part, emitter: ParticleEmitter, left: number, model: Model? }
local bleedPool = pool(function(): Bleeding
	local part = ghost("Bleed", Vector3.new(0.4, 0.4, 0.4))
	local e = FxKit.Emitter(B.Spark, part)
	e.Enabled = false
	return { part = part, emitter = e, left = 0, model = nil }
end)
local bleeding: { [number]: Bleeding } = {}
local bleedCount = 0
local viewFolder = workspace:WaitForChild("EnemyViews", 10)

local function findModel(id: number): Model?
	if not viewFolder then
		return nil
	end
	local suffix = "_" .. id
	for _, m in viewFolder:GetChildren() do
		if m:IsA("Model") and string.sub(m.Name, -#suffix) == suffix then
			return m
		end
	end
	return nil
end

local function stopBleed(id: number)
	local b = bleeding[id]
	if b then
		bleeding[id] = nil
		bleedCount -= 1
		b.emitter.Enabled = false
		b.emitter:Clear()
		b.part.CFrame = PARKED
		bleedPool.give(b)
	end
end

wandRemotes:WaitForChild("Bleed").OnClientEvent:Connect(function(id: number, time: number)
	local b = bleeding[id]
	if not b then
		if bleedCount >= B.PoolSize then
			return
		end
		bleedCount += 1
		b = bleedPool.take()
		b.model = findModel(id)
		b.emitter.Enabled = true
		bleeding[id] = b
	end
	b.left = time
end)
enemyRemotes:WaitForChild("EnemyDied").OnClientEvent:Connect(function(id: number)
	stopBleed(id)
end)
enemyRemotes:WaitForChild("EnemiesCleared").OnClientEvent:Connect(function()
	for id in bleeding do
		stopBleed(id)
	end
end)

-- ---------------------------------------------------------------- каждый кадр

RunService.RenderStepped:Connect(function(rawDt)
	local now = os.clock()
	local dt = if isPaused() then 0 else rawDt
	-- надпись
	if title.Visible then
		local left = titleUntil - now
		if left <= 0 then
			title.Visible = false
		elseif left < W.TextFade then
			local a = 1 - left / W.TextFade
			title.TextTransparency = a
			title.TextStrokeTransparency = 0.3 + 0.7 * a
		end
	end
	-- кольца «вау»
	for i = #rings, 1, -1 do
		local item = rings[i]
		local t = (now - item.born) / W.Ring.Time
		if t >= 1 then
			item.ring.part.CFrame = PARKED
			wowRing.give(item.ring)
			table.remove(rings, i)
		else
			local d = math.max(0.5, W.Ring.Radius * 2 * t)
			item.ring.part.Size = Vector3.new(d, W.Ring.Height, d)
			item.ring.stroke.Transparency = W.Ring.Transparency + (1 - W.Ring.Transparency) * t
			item.ring.part.CFrame = CFrame.new(item.at + Vector3.new(0, W.Ring.Height, 0))
		end
	end
	-- волны меча
	for i = #waves, 1, -1 do
		local w = waves[i]
		w.dist = math.min(w.length, w.dist + w.speed * dt)
		local pos = w.origin + w.dir * w.dist
		w.part.CFrame = CFrame.lookAt(pos, pos + w.dir)
		if w.dist >= w.length then
			w.fade += dt
			local a = math.clamp(w.fade / WV.FadeOut, 0, 1)
			for _, item in w.beams do
				item.beam.Transparency = NumberSequence.new(item.base + (1 - item.base) * a)
			end
			w.sparks.Rate = 0
			if a >= 1 then
				for _, item in w.beams do
					item.beam.Enabled = false
				end
				w.part.CFrame = PARKED
				wavePool.give(w)
				table.remove(waves, i)
			end
		end
	end
	-- зоны огня
	for i = #liveZones, 1, -1 do
		local item = liveZones[i]
		item.left -= dt
		if item.left <= 0 then
			for _, e in item.z.flames do
				e.Enabled = false
			end
			item.z.light.Enabled = false
			item.z.scorch.CFrame = PARKED
			item.z.area.CFrame = PARKED
			zonePool.give(item.z)
			table.remove(liveZones, i)
		elseif item.left <= Z.Fade then
			if not item.fading then
				item.fading = true
				for _, e in item.z.flames do
					e.Enabled = false
				end
			end
			local f = item.left / Z.Fade
			item.z.scorch.Transparency = 1 - (1 - Z.Scorch.Transparency) * f
			item.z.light.Brightness = Z.Light.Brightness * f
		end
	end
	updateRings()
	-- кровь: искры едут за врагом
	for id, b in bleeding do
		b.left -= dt
		if b.left <= 0 then
			stopBleed(id)
			continue
		end
		local m = b.model
		if m and not m.Parent then
			m = nil
			b.model = nil
		end
		if not m then
			b.model = findModel(id)
			m = b.model
		end
		if m then
			b.part.CFrame = CFrame.new(m:GetPivot().Position + Vector3.new(0, B.Height, 0))
		end
	end
end)
