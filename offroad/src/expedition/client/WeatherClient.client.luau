--!strict
-- Небо и погода на этом клиенте (по состоянию от WorldService): туман, облака, цвет, ночь,
-- дождь вокруг камеры, звук дождя, молнии с громом. Всё плавно перетекает при смене погоды.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("World"))

local camera = workspace.CurrentCamera

-- Звуки (Pro Sound Effects из библиотеки Roblox)
local SOUND_RAIN = "rbxassetid://9112853422" -- ливень по траве, далёкий гром, петля
local SOUND_THUNDER = "rbxassetid://9113169432" -- глухой раскат

local function ensure<T>(parent: Instance, className: string, name: string): T
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing :: any
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = parent
	return inst :: any
end

local atmosphere: Atmosphere = ensure(Lighting, "Atmosphere", "OR_Atmosphere")
local clouds: Clouds = ensure(workspace.Terrain, "Clouds", "OR_Clouds")
local grade: ColorCorrectionEffect = ensure(Lighting, "ColorCorrectionEffect", "OR_Grade")
clouds.Enabled = true

-- Дождь: невидимая деталь над камерой, из неё летят капли-штрихи.
-- Деталь в workspace, не в камере: частицы внутри камеры не рисуются.
local rainPart = Instance.new("Part")
rainPart.Name = "OR_Rain"
rainPart.Anchored = true
rainPart.CanCollide = false
rainPart.CanQuery = false
rainPart.CanTouch = false
rainPart.Transparency = 1
rainPart.Size = Vector3.new(60, 1, 60)
rainPart.Parent = workspace
local drops = Instance.new("ParticleEmitter")
drops.Name = "Drops"
drops.Texture = "rbxasset://textures/particles/smoke_main.dds"
drops.Color = ColorSequence.new(Color3.fromRGB(200, 215, 230))
drops.LightEmission = 0.3
drops.LightInfluence = 0.8
drops.Transparency = NumberSequence.new(0.3)
drops.Size = NumberSequence.new(0.5)
drops.Squash = NumberSequence.new(-2.5) -- вытянуть в вертикальный штрих (минус = выше и уже)
drops.Orientation = Enum.ParticleOrientation.VelocityParallel
drops.EmissionDirection = Enum.NormalId.Bottom
drops.Speed = NumberRange.new(70, 85)
drops.SpreadAngle = Vector2.new(4, 4)
drops.Lifetime = NumberRange.new(0.45, 0.65)
drops.Rate = 0
drops.Parent = rainPart

-- снегопад (ивент "Зима"): хлопья медленно падают и кружатся
local flakes = Instance.new("ParticleEmitter")
flakes.Name = "Flakes"
flakes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
flakes.Color = ColorSequence.new(Color3.fromRGB(245, 248, 255))
flakes.LightEmission = 0.4
flakes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.8, 0.2), NumberSequenceKeypoint.new(1, 1) })
flakes.Size = NumberSequence.new(0.35)
flakes.EmissionDirection = Enum.NormalId.Bottom
flakes.Speed = NumberRange.new(9, 13)
flakes.SpreadAngle = Vector2.new(25, 25)
flakes.Lifetime = NumberRange.new(2.5, 3.5)
flakes.RotSpeed = NumberRange.new(-90, 90)
flakes.Rate = 0
flakes.Parent = rainPart

local rainSound = Instance.new("Sound")
rainSound.Name = "OR_RainSound"
rainSound.SoundId = SOUND_RAIN
rainSound.Looped = true
rainSound.Volume = 0
rainSound.Parent = SoundService
rainSound:Play()

-- Текущие (плавные) значения
local cur = { rain = 0, fog = 0.05, clouds = 0.25, gloom = 0, snow = 0, cave = 0 }
local CollectionService = game:GetService("CollectionService")
local player = game:GetService("Players").LocalPlayer

-- камера в пещере (зона CaveZone): внутри темно, светят только фары
local function inCave(pos: Vector3): boolean
	for _, zone in CollectionService:GetTagged("CaveZone") do
		if zone:IsA("BasePart") then
			local q = zone.CFrame:PointToObjectSpace(pos)
			local h = zone.Size / 2
			if math.abs(q.X) <= h.X and math.abs(q.Y) <= h.Y and math.abs(q.Z) <= h.Z then
				return true
			end
		end
	end
	return false
end
local flash = 0

local function nightFactor(clock: number): number
	-- 0 днём, 1 ночью, плавно в сумерки (5-7 и 18-20)
	if clock >= 7 and clock <= 18 then
		return 0
	elseif clock > 18 and clock < 20 then
		return (clock - 18) / 2
	elseif clock > 5 and clock < 7 then
		return 1 - (clock - 5) / 2
	end
	return 1
end

local DAY_OUT = Color3.fromRGB(140, 135, 128)
local NIGHT_OUT = Color3.fromRGB(48, 54, 78) -- ночью темно, но дорогу видно
local DAY_AMB = Color3.fromRGB(77, 77, 84)
local NIGHT_AMB = Color3.fromRGB(30, 34, 50)

workspace:GetAttributeChangedSignal("Lightning"):Connect(function()
	flash = 1
	task.delay(0.4 + math.random() * 1.6, function()
		local t = Instance.new("Sound")
		t.SoundId = SOUND_THUNDER
		t.Volume = 0.6 + math.random() * 0.4
		t.PlaybackSpeed = 0.7 + math.random() * 0.2
		t.Parent = SoundService
		t:Play()
		t.Ended:Connect(function()
			t:Destroy()
		end)
	end)
end)

RunService.RenderStepped:Connect(function(dt)
	local id = workspace:GetAttribute("Weather")
	local w = World.weathers[if typeof(id) == "string" then id else "clear"] or World.weathers.clear
	local k = math.min(1, dt * 0.25) -- смена погоды за ~10 с
	cur.rain += (w.rain - cur.rain) * k
	cur.fog += (w.fog - cur.fog) * k
	cur.clouds += (w.clouds - cur.clouds) * k
	cur.gloom += (w.gloom - cur.gloom) * k
	cur.snow += ((w.snow or 0) - cur.snow) * k

	local caveNow = inCave(camera.CFrame.Position)
	cur.cave += ((if caveNow then 1 else 0) - cur.cave) * math.min(1, dt * 2)
	player:SetAttribute("InCave", caveNow) -- для фар (CarVisuals)
	local night = math.max(nightFactor(Lighting.ClockTime), cur.cave)
	-- небо и туман
	atmosphere.Density = 0.28 + cur.fog * 0.42
	atmosphere.Offset = 0.1
	atmosphere.Haze = 0.6 + cur.gloom * 2 + cur.fog * 3
	atmosphere.Glare = 0.4 * (1 - cur.gloom)
	atmosphere.Color = Color3.fromRGB(199, 199, 199):Lerp(Color3.fromRGB(150, 155, 165), cur.gloom)
	atmosphere.Decay = Color3.fromRGB(106, 112, 125):Lerp(Color3.fromRGB(80, 84, 92), cur.gloom)
	clouds.Cover = 0.45 + cur.clouds * 0.5
	clouds.Density = 0.25 + cur.clouds * 0.6
	clouds.Color = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(110, 115, 125), cur.gloom)
	-- свет: ночь темнее, в непогоду серее; вспышка молнии
	flash = math.max(0, flash - dt * 5)
	local out = DAY_OUT:Lerp(NIGHT_OUT, night):Lerp(Color3.fromRGB(95, 98, 105), cur.gloom * (1 - night) * 0.6)
	Lighting.OutdoorAmbient = out
	Lighting.Ambient = DAY_AMB:Lerp(NIGHT_AMB, night):Lerp(Color3.fromRGB(8, 8, 10), cur.cave)
	Lighting.OutdoorAmbient = Lighting.OutdoorAmbient:Lerp(Color3.fromRGB(10, 10, 12), cur.cave)
	Lighting.Brightness = (2.5 - night * 1.5) * (1 - cur.gloom * 0.45) * (1 - cur.cave * 0.85) + flash * 4
	grade.Saturation = -0.3 * cur.gloom + 0.08 * (1 - cur.gloom)
	grade.Contrast = 0.05
	grade.Brightness = flash * 0.35
	grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(205, 215, 255), night * 0.6)
	-- дождь вокруг камеры (чуть впереди по взгляду)
	local look = camera.CFrame.LookVector
	local at = camera.CFrame.Position + Vector3.new(look.X, 0, look.Z) * 12 + Vector3.new(0, 30, 0)
	rainPart.CFrame = CFrame.new(at)
	drops.Rate = cur.rain * 1500
	flakes.Rate = cur.snow * 600
	rainSound.Volume = cur.rain * 0.7
	-- буря: дождь и снег летят косо по ветру
	local windDir = workspace:GetAttribute("WindDir")
	local storm = workspace:GetAttribute("WindStrength")
	local push = if typeof(windDir) == "Vector3" and typeof(storm) == "number" then windDir * 160 * storm else Vector3.zero
	drops.Acceleration = push * 2
	flakes.Acceleration = push
end)
