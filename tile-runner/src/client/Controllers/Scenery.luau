-- Локации на клиенте:
--  * свет и дымка у каждой локации свои (Школа днём, Ад ночью в красной дымке, Парковка на закате,
--    Лес ярким днём с солнечными лучами, Пещера в светлой сиреневой дымке)
--  * стеклянный портал: стекло разлетается на осколки, короткое замедление, крупно название локации
-- Свет меняется только у себя, в лобби возвращается обычный.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
local Sfx = require(script.Parent.Parent.Sfx)
local Fx = require(script.Parent.Parent.Fx)
local PortalReveal = require(script.Parent.PortalReveal)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local Scenery = {}

local player = Players.LocalPlayer

-- свет локаций. Чего нет в списке, остаётся как в лобби.
local LIGHT = {
	School = {
		ClockTime = 13,
		Brightness = 2,
		Ambient = Color3.fromRGB(150, 150, 156),
		OutdoorAmbient = Color3.fromRGB(175, 172, 165),
		atmo = {
			Density = 0.3, -- даль коридора тонет в тёплой дымке (FarView дорисовывает его до портала)
			Color = Color3.fromRGB(235, 232, 220),
			Decay = Color3.fromRGB(200, 200, 210),
			Haze = 1.4,
			Glare = 0,
		},
	},
	-- ад светлый (26.11): тёплый вечерний день, оранжевая дымка вместо чёрного неба
	Hell = {
		ClockTime = 16.8,
		Brightness = 2.4,
		Ambient = Color3.fromRGB(176, 104, 80),
		OutdoorAmbient = Color3.fromRGB(205, 128, 96),
		atmo = {
			Density = 0.36,
			Color = Color3.fromRGB(255, 166, 104),
			Decay = Color3.fromRGB(240, 110, 60),
			Haze = 1.8,
			Glare = 0.5,
		},
		tint = Color3.fromRGB(255, 232, 214), -- тёплый оттенок всей сцены (ColorCorrection)
	},
	-- парковка днём (26.11): солнце, голубое небо, яркие фуры и дома
	Parking = {
		ClockTime = 13.5,
		Brightness = 2.6,
		Ambient = Color3.fromRGB(150, 152, 162),
		OutdoorAmbient = Color3.fromRGB(178, 180, 190),
		atmo = {
			Density = 0.26,
			Color = Color3.fromRGB(205, 224, 240),
			Decay = Color3.fromRGB(150, 182, 222),
			Haze = 1,
			Glare = 0.2,
		},
		sunRays = 0.08,
	},
	Forest = {
		ClockTime = 14,
		Brightness = 2.6,
		Ambient = Color3.fromRGB(150, 160, 140),
		OutdoorAmbient = Color3.fromRGB(172, 182, 152),
		atmo = {
			Density = 0.28,
			Color = Color3.fromRGB(214, 236, 204),
			Decay = Color3.fromRGB(150, 190, 140),
			Haze = 1.2,
			Glare = 0.3,
		},
		sunRays = 0.14, -- лучи от солнца (SunRaysEffect)
	},
	Cave = {
		ClockTime = 12,
		Brightness = 1.5,
		Ambient = Color3.fromRGB(168, 160, 192),
		OutdoorAmbient = Color3.fromRGB(178, 172, 202),
		atmo = {
			Density = 0.33,
			Color = Color3.fromRGB(196, 182, 236),
			Decay = Color3.fromRGB(110, 92, 150),
			Haze = 1.6,
			Glare = 0,
		},
	},
}

-- лучи солнца (только в лесу): свой эффект, в остальных локациях выключен
local function sunRays(intensity: number)
	local fx = Lighting:FindFirstChild("TR_SunRays") :: SunRaysEffect?
	if not fx then
		if intensity <= 0 then
			return
		end
		local e = Instance.new("SunRaysEffect")
		e.Name = "TR_SunRays"
		e.Intensity = 0
		e.Spread = 0.7
		e.Parent = Lighting
		fx = e
	end
	TweenService:Create(fx :: SunRaysEffect, TweenInfo.new(0.6), { Intensity = intensity }):Play()
end

-- тёплый/холодный оттенок локации (ключ tint в LIGHT)
local function tint(color: Color3?)
	local fx = Lighting:FindFirstChild("TR_LocTint") :: ColorCorrectionEffect?
	if not fx then
		if not color then
			return
		end
		local e = Instance.new("ColorCorrectionEffect")
		e.Name = "TR_LocTint"
		e.Parent = Lighting
		fx = e
	end
	TweenService:Create(fx :: ColorCorrectionEffect, TweenInfo.new(0.6), { TintColor = color or Color3.new(1, 1, 1) }):Play()
end

local saved: { [string]: any } = {}
local atmo: Atmosphere? = nil
local savedAtmo: { [string]: any }? = nil
local currentLoc: string? = nil

local function getAtmo(): Atmosphere
	if atmo and atmo.Parent then
		return atmo
	end
	local a = Lighting:FindFirstChildOfClass("Atmosphere")
	if not a then
		a = Instance.new("Atmosphere")
		a.Density = 0
		a.Parent = Lighting
	end
	atmo = a
	if not savedAtmo then
		savedAtmo = {
			Density = a.Density,
			Color = a.Color,
			Decay = a.Decay,
			Haze = a.Haze,
			Glare = a.Glare,
		}
	end
	return a
end

local function applyLight(loc: string?)
	if loc == currentLoc then
		return
	end
	currentLoc = loc
	local preset = loc and LIGHT[loc]
	local info = TweenInfo.new(0.6)
	if preset then
		local props = {}
		for k, v in preset do
			if k ~= "atmo" and k ~= "sunRays" and k ~= "tint" then
				if saved[k] == nil then
					saved[k] = (Lighting :: any)[k]
				end
				props[k] = v
			end
		end
		-- время суток не твинится красиво, ставим сразу
		Lighting.ClockTime = props.ClockTime
		props.ClockTime = nil
		TweenService:Create(Lighting, info, props):Play()
		TweenService:Create(getAtmo(), info, preset.atmo):Play()
		sunRays(preset.sunRays or 0)
		tint(preset.tint)
	else
		sunRays(0)
		tint(nil)
		for k, v in saved do
			(Lighting :: any)[k] = v
		end
		if savedAtmo then
			TweenService:Create(getAtmo(), info, savedAtmo):Play()
		end
	end
end

---------------------------------------------------------------- надпись с названием локации

local banner: TextLabel
local bannerSub: TextLabel

local function buildBanner()
	local gui = Ui.screen({
		Name = "TR_Location",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		Parent = player:WaitForChild("PlayerGui"),
	})
	banner = Ui.label({
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(700, 96),
		Text = "",
		TextTransparency = 1,
		Parent = gui,
	})
	Ui.stroke(banner, 5)
	bannerSub = Ui.label({
		Name = "Sub",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(500, 30),
		Font = Enum.Font.GothamBold,
		Text = "",
		TextTransparency = 1,
		Parent = gui,
	})
	-- подпись под названием, отсчёт (Hud) ещё ниже: ничего не налезает
	bannerSub.Position = UDim2.new(0.5, 0, 0.3, 62)
	Ui.stroke(bannerSub, 2)
end

local COLORS = {
	School = Color3.fromRGB(120, 200, 255),
	Hell = Color3.fromRGB(255, 110, 40),
	Parking = Color3.fromRGB(255, 220, 90),
	Forest = Color3.fromRGB(120, 230, 110),
	Cave = Color3.fromRGB(175, 130, 255),
}

local bannerToken = 0
-- small = после портала: меньше и на ~1.2 с (в забеге название не должно мешать)
local function showBanner(loc: string, sub: string, small: boolean?)
	bannerToken += 1
	local my = bannerToken
	local l = Config.Locations[loc]
	banner.Text = if l then l.Title else loc
	banner.TextColor3 = COLORS[loc] or Color3.new(1, 1, 1)
	bannerSub.Text = sub
	for _, lbl in { banner, bannerSub } do
		lbl.TextTransparency = 0
		local s = lbl:FindFirstChildOfClass("UIStroke")
		if s then
			s.Transparency = 0
		end
	end
	local scale = banner:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", { Parent = banner })
	local final = if small then 0.6 else 1
	scale.Scale = final * 1.5
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = final }):Play()
	task.delay(if small then 0.9 else 1.6, function()
		if my ~= bannerToken then
			return
		end
		local info = TweenInfo.new(if small then 0.35 else 0.6)
		for _, lbl in { banner, bannerSub } do
			TweenService:Create(lbl, info, { TextTransparency = 1 }):Play()
			local s = lbl:FindFirstChildOfClass("UIStroke")
			if s then
				TweenService:Create(s, info, { Transparency = 1 }):Play()
			end
		end
	end)
end

---------------------------------------------------------------- стекло и замедление

local function findGlass(): BasePart?
	local track = State.track()
	if not track then
		return nil
	end
	local best, bestD = nil, math.huge
	local pp = State.progress()
	for _, d in track:GetDescendants() do
		if d.Name == "PortalGlass" and d:IsA("BasePart") then
			local dist = math.abs((d:GetAttribute("P") or 0) - pp)
			if dist < bestD then
				best, bestD = d, dist
			end
		end
	end
	return best
end

-- Стекло разлетается от точки удара:
--   1) сразу белые трещины лучами от точки (видно куда ударил),
--   2) через миг стекло рассыпается на треугольные осколки: мелкие у точки, крупные к краям;
--      летят от игрока и в стороны, крутятся и гаснут, плюс вспышка искр.
-- Разбил кулаком: удар у кулака. Влетел телом: удар на уровне груди, тряска сильнее.
local broken: { [BasePart]: boolean } = {}

function Scenery.isBroken(glass: BasePart): boolean
	return broken[glass] == true
end

local function tween(obj: Instance, t: number, props: { [string]: any })
	TweenService:Create(obj, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

local function shatter(glass: BasePart, hit: Vector3)
	if broken[glass] then
		return
	end
	broken[glass] = true
	PortalReveal.reveal(glass) -- вспышка и сборка нового мира
	local size = glass.Size
	local cf = glass.CFrame
	local local0 = cf:PointToObjectSpace(hit)
	local hx = math.clamp(local0.X, -size.X / 2 + 1, size.X / 2 - 1)
	local hy = math.clamp(local0.Y, -size.Y / 2 + 1, size.Y / 2 - 1)
	local folder = Instance.new("Folder")
	folder.Name = "TR_Shards"
	folder.Parent = workspace
	local rng = Random.new()
	-- 1) трещины лучами
	for k = 1, 12 do
		local a = (k + rng:NextNumber(-0.3, 0.3)) / 12 * math.pi * 2
		local len = rng:NextNumber(5, 16)
		local crack = Instance.new("Part")
		crack.Anchored = true
		crack.CanCollide = false
		crack.CanQuery = false
		crack.CanTouch = false
		crack.CastShadow = false
		crack.Material = Enum.Material.Neon
		crack.Color = Color3.fromRGB(235, 245, 255)
		crack.Size = Vector3.new(len, 0.12, 0.05)
		crack.CFrame = cf
			* CFrame.new(hx, hy, -0.35)
			* CFrame.Angles(0, 0, a)
			* CFrame.new(len / 2, 0, 0)
		crack.Parent = folder
		tween(crack, 0.25, { Transparency = 1 })
	end
	-- 2) само стекло пропадает, рябь гаснет
	glass.Transparency = 1
	for _, d in glass:GetDescendants() do
		if d:IsA("BasePart") then
			tween(d, 0.15, { Transparency = 1 })
		elseif d:IsA("ParticleEmitter") or d:IsA("SurfaceLight") or d:IsA("SurfaceGui") then
			(d :: any).Enabled = false
		end
	end
	-- осколки: треугольники (WedgePart), чем дальше от удара, тем крупнее
	for _ = 1, 70 do
		local near = rng:NextNumber() < 0.55
		local lx = if near then hx + rng:NextNumber(-7, 7) else rng:NextNumber(-size.X / 2, size.X / 2)
		local ly = if near then hy + rng:NextNumber(-6, 6) else rng:NextNumber(-size.Y / 2, size.Y / 2)
		lx = math.clamp(lx, -size.X / 2, size.X / 2)
		ly = math.clamp(ly, -size.Y / 2, size.Y / 2)
		local dist = Vector2.new(lx - hx, ly - hy).Magnitude
		local big = math.clamp(0.5 + dist / 7, 0.5, 4)
		local sh = Instance.new("WedgePart")
		sh.Anchored = false
		sh.CanCollide = false
		sh.CanQuery = false
		sh.CanTouch = false
		sh.CastShadow = false
		sh.Massless = true
		sh.Material = Enum.Material.Glass
		sh.Color = glass.Color
		sh.Transparency = 0.3
		sh.Reflectance = 0.35
		sh.Size = Vector3.new(0.12, rng:NextNumber(0.5, 1) * big, rng:NextNumber(0.5, 1) * big)
		sh.CFrame = cf * CFrame.new(lx, ly, 0) * CFrame.Angles(0, math.pi / 2, rng:NextNumber(0, 6.28))
		-- от точки удара в стороны и вперёд (по ходу бега = -Z), ближние быстрее
		local away = Vector3.new(lx - hx, ly - hy, 0)
		local push = math.clamp(26 - dist * 1.1, 6, 26)
		local dir = if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis
		sh.AssemblyLinearVelocity = cf:VectorToWorldSpace(dir * push * rng:NextNumber(0.5, 1))
			+ Vector3.new(0, rng:NextNumber(2, 10), -rng:NextNumber(14, 40))
		sh.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-14, 14), rng:NextNumber(-14, 14), rng:NextNumber(-14, 14))
		sh.Parent = folder
		task.delay(rng:NextNumber(0.6, 1.2), function()
			if sh.Parent then
				tween(sh, 0.5, { Transparency = 1 })
			end
		end)
	end
	-- искры и пыль стекла из точки удара
	local burst = Instance.new("Part")
	burst.Anchored = true
	burst.CanCollide = false
	burst.CanQuery = false
	burst.Transparency = 1
	burst.Size = Vector3.one
	burst.CFrame = cf * CFrame.new(hx, hy, 0)
	burst.Parent = folder
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Speed = NumberRange.new(10, 34)
	pe.SpreadAngle = Vector2.new(70, 70)
	pe.EmissionDirection = Enum.NormalId.Front
	pe.Lifetime = NumberRange.new(0.3, 0.8)
	pe.Size = NumberSequence.new(0.5, 0)
	pe.LightEmission = 1
	pe.Color = ColorSequence.new(Color3.fromRGB(230, 245, 255))
	pe.Acceleration = Vector3.new(0, -30, 0)
	pe.Rate = 0
	pe.Parent = burst
	pe:Emit(50)
	Debris:AddItem(folder, 3)
	-- вспышка экрана
	local flash = Instance.new("ColorCorrectionEffect")
	flash.Name = "TR_GlassFlash"
	flash.Brightness = 0.22
	flash.Contrast = 0.1
	flash.Parent = Lighting
	tween(flash, 0.35, { Brightness = 0, Contrast = 0 })
	Debris:AddItem(flash, 0.5)
	Sfx.play("Shatter", { pitch = rng:NextNumber(0.95, 1.08) })
end

-- удар кулаком: точка удара перед камерой, на высоте руки
function Scenery.punchShatter(glass: BasePart)
	local cam = workspace.CurrentCamera
	local hit = cam.CFrame.Position + cam.CFrame.LookVector * 3 + cam.CFrame.RightVector * 0.6 - Vector3.new(0, 0.6, 0)
	shatter(glass, hit)
end

local slowUntil = 0
local slowing = false

local function humanoid(): Humanoid?
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

-- замедление: персонаж движется и падает медленнее (гравитация ×f², скорость ×f),
-- траектория прыжка та же, только растянута по времени. Туман не замедляется.
local baseGravity = workspace.Gravity
local cc: ColorCorrectionEffect? = nil

local function slowMo(seconds: number?)
	local f = Config.Locations.SlowMoFactor
	local root = player.Character
		and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not slowing then
		baseGravity = workspace.Gravity
		if root then
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X * f, v.Y * f, v.Z * f)
		end
	end
	slowing = true
	slowUntil = math.max(slowUntil, os.clock() + (seconds or Config.Locations.SlowMoSeconds))
	workspace.Gravity = baseGravity * f * f
	if not cc then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "TR_SlowMo"
		cc.Parent = Lighting
	end
	local c = cc :: ColorCorrectionEffect
	c.Saturation = -0.5
	c.Contrast = 0.15
	c.TintColor = Color3.fromRGB(200, 225, 255)
end

local function endSlowMo()
	if not slowing then
		return
	end
	slowing = false
	local f = Config.Locations.SlowMoFactor
	workspace.Gravity = baseGravity
	local root = player.Character
		and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, v.Y / f, v.Z)
	end
	local h = humanoid()
	if h then
		h.WalkSpeed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
		h.JumpPower = Config.Move.JumpPower
	end
	if cc then
		local info = TweenInfo.new(0.4)
		TweenService:Create(cc, info, {
			Saturation = 0,
			Contrast = 0,
			TintColor = Color3.new(1, 1, 1),
		}):Play()
	end
end

local function slowStep()
	if not slowing then
		return
	end
	if os.clock() >= slowUntil or not State.running() then
		endSlowMo()
		return
	end
	-- сервер может прислать новую скорость: держим замедленную каждый кадр
	local f = Config.Locations.SlowMoFactor
	local h = humanoid()
	if h then
		h.WalkSpeed = (player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed) * f
		h.JumpPower = Config.Move.JumpPower * f
	end
end

-- замедление в момент попадания кулаком (стекло, стена, демон). Промах или влетел телом: нет
function Scenery.hitStop()
	slowMo(Config.Punch.HitSlowSeconds)
end

function Scenery.isSlow(): boolean
	return slowing
end

function Scenery.start()
	buildBanner()
	local function refresh()
		if State.onTrack() then
			applyLight(player:GetAttribute("TR_Loc"))
		else
			applyLight(nil)
			endSlowMo()
		end
	end
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		refresh()
		if State.get() == "countdown" then
			local loc = player:GetAttribute("TR_Loc")
			if loc then
				showBanner(loc, "Get ready")
			end
		end
	end)
	player:GetAttributeChangedSignal("TR_Loc"):Connect(refresh)
	Net.event("Portal").OnClientEvent:Connect(function(loc: string, punched: boolean?)
		local glass = findGlass()
		if glass and not broken[glass] then
			-- не ударил: влетел в стекло грудью, трясёт сильнее
			local root = player.Character
				and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			shatter(glass, if root then root.Position + Vector3.new(0, 1, 0) else glass.Position)
			Fx.addTrauma(0.7)
			Fx.dip(8)
		end
		-- после портала название меньше и короче, без подписи (трюк и так виден в цепочке)
		local sub = if not punched and State.hints() then "Crashed! Punch the glass next time" else ""
		showBanner(loc, sub, true)
	end)
	RunService.Heartbeat:Connect(slowStep)
	player.CharacterRemoving:Connect(endSlowMo)
	refresh()
end

return Scenery
