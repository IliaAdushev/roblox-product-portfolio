-- Локации на клиенте:
--  * свет и дымка у каждой локации свои (Школа днём, Ад ночью в красной дымке, Парковка на закате)
--  * стеклянный портал: стекло разлетается на осколки, короткое замедление, крупно название локации
-- Свет меняется только у себя, в лобби возвращается обычный.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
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
			Density = 0.18,
			Color = Color3.fromRGB(235, 232, 220),
			Decay = Color3.fromRGB(200, 200, 210),
			Haze = 0.5,
			Glare = 0,
		},
	},
	Hell = {
		ClockTime = 0.3,
		Brightness = 1,
		Ambient = Color3.fromRGB(130, 52, 36),
		OutdoorAmbient = Color3.fromRGB(150, 62, 42),
		atmo = {
			Density = 0.42,
			Color = Color3.fromRGB(255, 110, 60),
			Decay = Color3.fromRGB(120, 28, 18),
			Haze = 2,
			Glare = 0,
		},
	},
	Parking = {
		ClockTime = 18.2,
		Brightness = 1.6,
		Ambient = Color3.fromRGB(112, 100, 116),
		OutdoorAmbient = Color3.fromRGB(150, 124, 128),
		atmo = {
			Density = 0.3,
			Color = Color3.fromRGB(255, 182, 140),
			Decay = Color3.fromRGB(110, 78, 120),
			Haze = 1.2,
			Glare = 0.4,
		},
	},
}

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
			if k ~= "atmo" then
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
	else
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
	local gui = Ui.new("ScreenGui", {
		Name = "TR_Location",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		Parent = player:WaitForChild("PlayerGui"),
	})
	banner = Ui.label({
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(700, 110),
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
	bannerSub.Position = UDim2.new(0.5, 0, 0.3, 66)
	Ui.stroke(bannerSub, 2)
end

local COLORS = {
	School = Color3.fromRGB(120, 200, 255),
	Hell = Color3.fromRGB(255, 110, 40),
	Parking = Color3.fromRGB(255, 220, 90),
}

local bannerToken = 0
local function showBanner(loc: string, sub: string)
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
	scale.Scale = 1.6
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(1.6, function()
		if my ~= bannerToken then
			return
		end
		local info = TweenInfo.new(0.6)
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

-- стекло разлетается: прячем целое и разбрасываем осколки от точки, где пролетел игрок
local function shatter(glass: BasePart)
	local root = player.Character
		and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hit = if root then root.Position else glass.Position
	glass.Transparency = 1
	for _, d in glass:GetDescendants() do
		if d:IsA("SurfaceGui") then
			d.Enabled = false
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = "TR_Shards"
	folder.Parent = workspace
	local rng = Random.new()
	local size = glass.Size
	for _ = 1, 46 do
		local s = Instance.new("Part")
		s.Anchored = false
		s.CanCollide = false
		s.CanQuery = false
		s.CanTouch = false
		s.CastShadow = false
		s.Massless = true
		s.Material = Enum.Material.Glass
		s.Color = glass.Color
		s.Transparency = 0.35
		s.Reflectance = 0.3
		s.Size = Vector3.new(rng:NextNumber(0.6, 2.6), rng:NextNumber(0.6, 2.6), 0.15)
		-- осколки гуще там, где пролетел игрок
		local near = rng:NextNumber() < 0.6
		local lx = if near
			then hit.X - glass.Position.X + rng:NextNumber(-8, 8)
			else rng:NextNumber(-size.X / 2, size.X / 2)
		local ly = if near
			then hit.Y - glass.Position.Y + rng:NextNumber(-6, 6)
			else rng:NextNumber(-size.Y / 2, size.Y / 2)
		s.CFrame = glass.CFrame
			* CFrame.new(
				math.clamp(lx, -size.X / 2, size.X / 2),
				math.clamp(ly, -size.Y / 2, size.Y / 2),
				0
			)
			* CFrame.Angles(
				rng:NextNumber(0, 6.28),
				rng:NextNumber(0, 6.28),
				rng:NextNumber(0, 6.28)
			)
		local away = (s.Position - hit) * Vector3.new(1, 1, 0)
		local dir = (if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis)
			* rng:NextNumber(6, 22)
		s.AssemblyLinearVelocity = dir
			+ Vector3.new(0, rng:NextNumber(4, 14), -rng:NextNumber(10, 34))
		s.AssemblyAngularVelocity =
			Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-12, 12), rng:NextNumber(-12, 12))
		s.Parent = folder
	end
	Debris:AddItem(folder, 3)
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

local function slowMo()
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
	slowUntil = os.clock() + Config.Locations.SlowMoSeconds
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
	Net.event("Portal").OnClientEvent:Connect(function(loc: string)
		local glass = findGlass()
		if glass then
			shatter(glass)
		end
		slowMo()
		showBanner(loc, "+ Portal")
	end)
	RunService.Heartbeat:Connect(slowStep)
	player.CharacterRemoving:Connect(endSlowMo)
	refresh()
end

return Scenery
