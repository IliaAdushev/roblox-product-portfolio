--!strict
-- Эффекты машин на этом клиенте (для всех машин рядом): следы колёс и колея, пыль и брызги,
-- грязь на кузове, грязь вокруг севших колёс, звук мотора, удары, чавканье грязи.
-- Всё локальное, по сети не ходит (кроме глубины проседания: атрибут машины Sink).

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Units = require(Shared.Config.Units)
local Surfaces = require(Shared.Config.Surfaces)
local VehiclesConfig = require(Shared.Config.Vehicles)
local Builder = require(Shared.Vehicle.Builder)
local World = require(Shared.Config.World)

local Ruts = require(script.Parent:WaitForChild("Ruts"))
local DriverState = require(script.Parent:WaitForChild("DriverState"))
local MudClods = require(script.Parent:WaitForChild("MudClods"))

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local M = Units.METER

local VIEW_DISTANCE = 260
local TRACK_POOL = 700
local TRACK_STEP = 1.4 -- стад между отметками следа

-- Звуки мотора (один грузовой мотор: холостые, под нагрузкой, без нагрузки)
local SOUND_IDLE = "rbxassetid://95967741355962"
local SOUND_ON = "rbxassetid://94827127373547"
local SOUND_OFF = "rbxassetid://72194604568411"
-- Удары (Pro Sound Effects из библиотеки Roblox): подвеска и днище о кочки, сильный удар металла
local SOUND_BUMPS = { "rbxassetid://9126155907", "rbxassetid://9126155942", "rbxassetid://9126155918" }
local SOUND_CRASH = "rbxassetid://9116546593"
-- Мокрое чавканье: колёса месят грязь
local SOUND_MUD = "rbxassetid://9113536416"

local fxFolder = Instance.new("Folder")
fxFolder.Name = "ClientFX"
fxFolder.Parent = workspace

-- Пул сегментов следа
local trackPool: { BasePart } = {}
local trackIndex = 0
local function trackSegment(): BasePart
	trackIndex = trackIndex % TRACK_POOL + 1
	local seg = trackPool[trackIndex]
	if not seg then
		local p = Instance.new("Part")
		p.Name = "Track"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.Transparency = 0.3
		p.Parent = fxFolder
		trackPool[trackIndex] = p
		seg = p
	end
	return seg
end

type WheelFx = {
	last: Vector3?,
	emitter: ParticleEmitter,
	attachment: Attachment,
	accumulator: number,
	mound: BasePart?, -- грязь вокруг колеса, когда оно ушло в грунт
	clodAcc: number, -- накопитель кусков грязи из-под колеса
}

type CarFx = {
	car: Model,
	cls: VehiclesConfig.VehicleClass?,
	wheels: { Builder.WheelInfo },
	fx: { [string]: WheelFx },
	sounds: { idle: Sound, on: Sound, off: Sound, mud: Sound },
	lastSpeed: number,
	prevVel: Vector3,
	impactCooldown: number,
	lights: { Light }, -- фары и задние фонари
	tail: { BasePart }, -- задние фонари (ярче при торможении)
	reverse: { BasePart }, -- белые фонари заднего хода
	exhaust: ParticleEmitter?, -- дым из трубы
	smoothAccel: number,
	farLights: { Light }, -- дальний свет (L)
	beams: { { beam: Beam, a1: Attachment, near: Vector3 } }, -- видимые лучи фар
	dirtShown: number,
}

local cars: { [Model]: CarFx } = {}

local function makeSound(id: string, parent: Instance): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.RollOffMaxDistance = 160
	s.RollOffMinDistance = 12
	s.Parent = parent
	s:Play()
	return s
end

local function paintDirt(info: CarFx)
	local dirt = info.car:GetAttribute("Dirt")
	local dirtColor = info.car:GetAttribute("DirtColor")
	local paint = info.car:GetAttribute("PaintColor")
	if typeof(paint) ~= "Color3" then
		return
	end
	local d = if typeof(dirt) == "number" then dirt else 0
	local dc = if typeof(dirtColor) == "Color3" then dirtColor else Color3.fromRGB(110, 90, 70)
	info.dirtShown = d
	local color = paint:Lerp(dc, d * 0.65)
	for _, name in { "Body", "Cabin" } do
		local part = info.car:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Color = color
		end
	end
end

local function setupCar(car: Model): CarFx?
	local root = car.PrimaryPart
	if not root then
		return nil
	end
	local wheels = Builder.wheels(car)
	if #wheels == 0 then
		return nil
	end
	local fx: { [string]: WheelFx } = {}
	local radius = car:GetAttribute("TireRadius")
	local r = if typeof(radius) == "number" then radius else 1.4
	for _, w in wheels do
		local att = Instance.new("Attachment")
		att.Name = "DustFx"
		att.Position = Vector3.new(0, -r * 0.8, 0)
		att.Parent = w.knuckle
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Enabled = false
		e.Lifetime = NumberRange.new(0.6, 1.4)
		e.Speed = NumberRange.new(1.5, 4)
		e.SpreadAngle = Vector2.new(50, 50)
		e.Drag = 2.5
		e.Acceleration = Vector3.new(0, 2, 0)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4.5) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-40, 40)
		e.LightInfluence = 1
		e.Parent = att
		fx[w.name] = { last = nil, emitter = e, attachment = att, accumulator = 0, clodAcc = 0 }
	end
	local info: CarFx = {
		car = car,
		cls = VehiclesConfig.classes[tostring(car:GetAttribute("Class"))],
		wheels = wheels,
		fx = fx,
		sounds = {
			idle = makeSound(SOUND_IDLE, root),
			on = makeSound(SOUND_ON, root),
			off = makeSound(SOUND_OFF, root),
			mud = makeSound(SOUND_MUD, root),
		},
		lastSpeed = 0,
		prevVel = root.AssemblyLinearVelocity,
		impactCooldown = 0,
		lights = {},
		tail = {},
		reverse = {},
		exhaust = nil,
		smoothAccel = 0,
		farLights = {},
		beams = {},
		dirtShown = -1,
	}
	-- фары: ближний свет на фаре (широкий), дальний вынесен на 22 стада вперёд (прожектор Roblox
	-- светит не дальше 60 стадов, так дорога видна метров на 25), видимый луч (Beam) от фары.
	-- Без теней: стекло фары и кузов отбрасывали тень на собственный свет, и дорога была тёмной.
	for _, name in { "HeadlightL", "HeadlightR" } do
		local lamp = car:FindFirstChild(name, true)
		if lamp and lamp:IsA("BasePart") then
			local spot = Instance.new("SpotLight")
			spot.Face = Enum.NormalId.Front
			spot.Angle = 80
			spot.Range = 50
			spot.Brightness = 3
			spot.Color = Color3.fromRGB(255, 240, 210)
			spot.Shadows = false
			spot.Enabled = false
			spot.Parent = lamp
			table.insert(info.lights, spot)
			local localCF = root.CFrame:ToObjectSpace(lamp.CFrame)
			-- дальний: точка впереди и чуть выше, смотрит вперёд-вниз
			local farAtt = Instance.new("Attachment")
			farAtt.Name = name .. "Far"
			farAtt.CFrame = CFrame.new(localCF.Position + Vector3.new(0, 2.5, -22)) * CFrame.Angles(math.rad(-8), 0, 0)
			farAtt.Parent = root
			local far = Instance.new("SpotLight")
			far.Face = Enum.NormalId.Front
			far.Angle = 45
			far.Range = 60
			far.Brightness = 4
			far.Color = Color3.fromRGB(255, 244, 220)
			far.Shadows = false
			far.Enabled = false
			far.Parent = farAtt
			table.insert(info.farLights, far)
			-- видимый луч
			local a0 = Instance.new("Attachment")
			a0.Name = name .. "Beam0"
			a0.CFrame = CFrame.new(localCF.Position + Vector3.new(0, 0, -0.3))
			a0.Parent = root
			local a1 = Instance.new("Attachment")
			a1.Name = name .. "Beam1"
			a1.CFrame = CFrame.new(localCF.Position + Vector3.new(0, -1.5, -30))
			a1.Parent = root
			local beam = Instance.new("Beam")
			beam.Attachment0 = a0
			beam.Attachment1 = a1
			beam.Width0 = 0.8
			beam.Width1 = 9
			beam.FaceCamera = true
			beam.LightEmission = 1
			beam.LightInfluence = 0
			beam.Segments = 1
			beam.Color = ColorSequence.new(Color3.fromRGB(255, 240, 200))
			beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.82), NumberSequenceKeypoint.new(1, 1) })
			beam.Enabled = false
			beam.Parent = root
			table.insert(info.beams, { beam = beam, a1 = a1, near = localCF.Position })
		end
	end
	for _, name in { "TaillightL", "TaillightR" } do
		local lamp = car:FindFirstChild(name, true)
		if lamp and lamp:IsA("BasePart") then
			local glow = Instance.new("PointLight")
			glow.Range = 4
			glow.Brightness = 0.5
			glow.Color = Color3.fromRGB(255, 40, 30)
			glow.Enabled = false
			glow.Parent = lamp
			table.insert(info.lights, glow)
			table.insert(info.tail, lamp)
			-- белый фонарь заднего хода рядом (только на этом клиенте, кузов не трогаем)
			local rev = Instance.new("Part")
			rev.Name = "ReverseLight"
			rev.Anchored = false
			rev.CanCollide = false
			rev.CanQuery = false
			rev.CanTouch = false
			rev.Massless = true
			rev.CastShadow = false
			rev.Material = Enum.Material.Neon
			rev.Color = Color3.fromRGB(70, 70, 72)
			rev.Size = Vector3.new(lamp.Size.X * 0.5, lamp.Size.Y, lamp.Size.Z)
			local inward = if lamp.CFrame:PointToObjectSpace(root.Position).X > 0 then 1 else -1
			rev.CFrame = lamp.CFrame * CFrame.new(inward * lamp.Size.X * 0.8, 0, 0)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = lamp
			weld.Part1 = rev
			weld.Parent = rev
			rev.Parent = fxFolder
			table.insert(info.reverse, rev)
		end
	end
	-- дым из выхлопной трубы (сзади слева, у земли): сильнее под газом
	do
		local att = Instance.new("Attachment")
		att.Name = "Exhaust"
		att.Position = Vector3.new(-root.Size.X * 0.3, -root.Size.Y * 0.3, root.Size.Z / 2 + 0.3)
		att.Parent = root
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(120, 120, 125))
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 2.5) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.8, 1.6)
		e.Speed = NumberRange.new(2, 4)
		e.SpreadAngle = Vector2.new(15, 15)
		e.Acceleration = Vector3.new(0, 2, 0)
		e.Drag = 1.5
		e.EmissionDirection = Enum.NormalId.Back
		e.Rate = 3
		e.Parent = att
		info.exhaust = e
	end
	-- дым из-под капота: битая машина (здоровье < 30) чуть дымит, разбитая (Broken) густо и чёрно
	local smokeAtt = Instance.new("Attachment")
	smokeAtt.Name = "DamageSmoke"
	smokeAtt.Position = Vector3.new(0, 1, -(root.Size.Z / 2))
	smokeAtt.Parent = root
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Lifetime = NumberRange.new(1.5, 3)
	smoke.Speed = NumberRange.new(2, 4)
	smoke.SpreadAngle = Vector2.new(20, 20)
	smoke.Acceleration = Vector3.new(0, 3, 0)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 7) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-30, 30)
	smoke.Enabled = false
	smoke.Parent = smokeAtt
	local function updateSmoke()
		local hp = car:GetAttribute("Health")
		local broken = car:GetAttribute("Broken") == true
		local hurt = typeof(hp) == "number" and hp < 30
		smoke.Enabled = broken or hurt
		smoke.Rate = if broken then 18 else 5
		smoke.Color = ColorSequence.new(if broken then Color3.fromRGB(35, 35, 38) else Color3.fromRGB(150, 150, 150))
	end
	car:GetAttributeChangedSignal("Health"):Connect(updateSmoke)
	car:GetAttributeChangedSignal("Broken"):Connect(updateSmoke)
	updateSmoke()
	car:GetAttributeChangedSignal("Dirt"):Connect(function()
		paintDirt(info)
	end)
	paintDirt(info)
	return info
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Include
waterParams.IgnoreWater = false

local function updateAudio(info: CarFx, dt: number, speed: number)
	local cls = info.cls
	local idleRpm = if cls then cls.idleRpm else 800
	local maxRpm = if cls then cls.maxRpm else 5000
	local rpm, throttle
	if info.car == DriverState.car then
		rpm, throttle = DriverState.rpm, DriverState.throttle
		if DriverState.stalled then
			info.sounds.idle.Volume = 0
			info.sounds.on.Volume = 0
			info.sounds.off.Volume = 0
			return
		end
	else
		-- чужая машина: обороты прикидываем по скорости (пила передач), газ — по разгону
		local kmh = math.abs(speed) / M * 3.6
		local inGear = (kmh % 18) / 18
		rpm = idleRpm + (maxRpm - idleRpm) * (if kmh < 1 then 0 else 0.25 + inGear * 0.6)
		throttle = if (math.abs(speed) - info.lastSpeed) / math.max(dt, 1e-3) > 0.5 then 1 else 0
	end
	local t = math.clamp((rpm - idleRpm) / (maxRpm - idleRpm), 0, 1)
	local pitch = 0.75 + t * 1.05
	local base = 0.55
	info.sounds.idle.Volume = base * (1 - t) * (1 - throttle * 0.6)
	info.sounds.idle.PlaybackSpeed = 0.9 + t * 0.6
	info.sounds.on.Volume = base * throttle * (0.35 + t * 0.65)
	info.sounds.on.PlaybackSpeed = pitch
	info.sounds.off.Volume = base * (1 - throttle) * t * 0.8
	info.sounds.off.PlaybackSpeed = pitch
end

RunService.Heartbeat:Connect(function(dt)
	local vehicles = workspace:FindFirstChild("Vehicles")
	if not vehicles then
		return
	end
	local camPos = camera.CFrame.Position
	-- новые и удалённые машины
	for car, info in cars do
		if not car.Parent then
			for _, s in info.sounds do
				s:Destroy()
			end
			for _, wfx in info.fx do
				if wfx.mound then
					wfx.mound:Destroy()
				end
			end
			for _, rev in info.reverse do
				rev:Destroy()
			end
			cars[car] = nil
		end
	end
	local ignore: { Instance } = { vehicles, fxFolder }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	rayParams.FilterDescendantsInstances = ignore
	waterParams.FilterDescendantsInstances = { workspace.Terrain }

	for _, car in vehicles:GetChildren() do
		if not car:IsA("Model") or not car.PrimaryPart then
			continue
		end
		local root = car.PrimaryPart :: BasePart
		local far = (root.Position - camPos).Magnitude > VIEW_DISTANCE
		local info = cars[car]
		if not info then
			if far then
				continue
			end
			info = setupCar(car)
			if not info then
				continue
			end
			cars[car] = info
		end
		local carInfo = info :: CarFx
		local vel = root.AssemblyLinearVelocity
		local speed = vel:Dot(root.CFrame.LookVector)
		updateAudio(carInfo, dt, speed)
		carInfo.lastSpeed = math.abs(speed)
		-- фары: ночью, в сумерки, в туман и грозу
		local clock = Lighting.ClockTime
		local weatherId = workspace:GetAttribute("Weather")
		local lightsOn = clock < World.lightsBefore
			or clock > World.lightsAfter
			or weatherId == "fog"
			or weatherId == "storm"
			or player:GetAttribute("InCave") == true -- в пещере фары сами
		local high = carInfo.car:GetAttribute("HighBeam") == true
		lightsOn = lightsOn or high -- дальний включает фары и днём
		for _, light in carInfo.lights do
			if light.Enabled ~= lightsOn then
				light.Enabled = lightsOn
			end
		end
		for _, light in carInfo.farLights do
			if light.Enabled ~= high then
				light.Enabled = high
			end
		end
		-- луч виден ночью, в тумане и дожде сильнее; дальний длиннее
		local murk = if weatherId == "fog" or weatherId == "storm" then 1 elseif weatherId == "rain" then 0.6 else 0.25
		local dark = if clock < World.lightsBefore or clock > World.lightsAfter then 1 else 0.3
		-- луч виден, только когда смотришь примерно вдоль машины: сбоку плоский луч торчал из машины
		local along = math.abs(camera.CFrame.LookVector:Dot(root.CFrame.LookVector))
		local view = math.clamp((along - 0.55) / 0.3, 0, 1)
		local alpha = 1 - (0.1 + 0.16 * murk) * dark * view
		for _, b in carInfo.beams do
			b.beam.Enabled = lightsOn
			if lightsOn then
				b.beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, alpha), NumberSequenceKeypoint.new(1, 1) })
				b.a1.Position = b.near + Vector3.new(0, -1.5, if high then -55 else -30)
				b.beam.Width1 = if high then 14 else 9
			end
		end
		-- стоп-сигналы, задний ход, дым из трубы. Своя машина: по педалям; чужие: по движению
		-- (замедляется на ходу = тормозит, едет назад = задний ход, разгоняется = газ)
		local accel = (vel - carInfo.prevVel):Dot(root.CFrame.LookVector) / M / math.max(dt, 1 / 120)
		carInfo.smoothAccel += (accel - carInfo.smoothAccel) * math.min(1, dt * 6)
		local braking, reversing, gas
		if carInfo.car == DriverState.car then
			braking, reversing, gas = DriverState.braking, DriverState.reversing, DriverState.throttle
		else
			local sp = speed / M
			braking = math.abs(sp) > 0.5 and carInfo.smoothAccel * math.sign(sp) < -2.5
			reversing = sp < -0.4
			gas = math.clamp(carInfo.smoothAccel * math.sign(sp) / 3, 0, 1)
		end
		local broken = carInfo.car:GetAttribute("Broken") == true
		for _, lamp in carInfo.tail do
			lamp.Color = if braking and not broken then Color3.fromRGB(255, 40, 30) elseif lightsOn then Color3.fromRGB(200, 30, 30) else Color3.fromRGB(120, 22, 22)
		end
		for _, rev in carInfo.reverse do
			rev.Color = if reversing and not broken then Color3.fromRGB(245, 245, 240) else Color3.fromRGB(70, 70, 72)
		end
		if carInfo.exhaust then
			carInfo.exhaust.Enabled = not broken
			carInfo.exhaust.Rate = 3 + 22 * gas
		end
		-- удар: резкое изменение скорости за кадр
		local dv = (vel - carInfo.prevVel).Magnitude / M
		carInfo.prevVel = vel
		carInfo.impactCooldown = math.max(0, carInfo.impactCooldown - dt)
		if dv > 2.5 and carInfo.impactCooldown <= 0 and not far then
			carInfo.impactCooldown = 0.3
			local hitSound = Instance.new("Sound")
			hitSound.SoundId = if dv > 8 then SOUND_CRASH else SOUND_BUMPS[math.random(1, #SOUND_BUMPS)]
			hitSound.Volume = math.clamp((dv - 2) / 6, 0.25, 1)
			hitSound.PlaybackSpeed = 0.9 + math.random() * 0.2
			hitSound.RollOffMaxDistance = 200
			hitSound.RollOffMinDistance = 10
			hitSound.Parent = root
			hitSound:Play()
			Debris:AddItem(hitSound, 5)
		end
		if far then
			continue
		end
		local radius = car:GetAttribute("TireRadius")
		local r = if typeof(radius) == "number" then radius else 1.4
		local tireWidth = (if carInfo.cls then carInfo.cls.tireWidth else 0.26) * M
		local sinkAttr = car:GetAttribute("Sink")
		local sinkStuds = (if typeof(sinkAttr) == "number" then sinkAttr else 0) * M
		local mudLevel = 0 -- сколько колёс месят грязь (0..1 на колесо)
		for _, w in carInfo.wheels do
			local wfx = carInfo.fx[w.name]
			if not wfx or not w.wheel.Parent then
				continue
			end
			local origin = w.wheel.Position
			local hit = workspace:Raycast(origin, -root.CFrame.UpVector * (r + 0.6), rayParams)
			local wheelSpeed = w.wheel.AssemblyLinearVelocity.Magnitude
			-- колесо ушло в грязь: вокруг него вал грязи высотой с глубину проседания
			local soft = hit ~= nil and Surfaces.get(hit.Material).sink > 0.05
			if soft then
				-- крутится колесо (даже если машина стоит) или едет по грязи
				local rim = w.wheel.AssemblyAngularVelocity.Magnitude * r
				mudLevel += math.clamp(rim / 18, 0, 1)
			end
			-- куски грунта из-под колеса: чем сильнее буксует, тем больше летит ("петушиный хвост")
			if hit and (root.Position - camPos).Magnitude < 140 then
				local surface = Surfaces.get(hit.Material)
				local clodColor = surface.track or surface.dust
				if surface.soft and clodColor then
					local fwd = root.CFrame.LookVector
					local axle = w.knuckle.CFrame.RightVector
					local spin = -(w.wheel.AssemblyAngularVelocity - root.AssemblyAngularVelocity):Dot(axle) -- рад/с, + вперёд
					local rimSpeed = spin * r -- стад/с по ободу
					local groundSpeed = w.wheel.AssemblyLinearVelocity:Dot(fwd)
					local slip = rimSpeed - groundSpeed
					local isMud = hit.Material == Enum.Material.Mud
					local mul = if isMud then 1 else 0.35
					local rate = (math.clamp(math.abs(slip) / 10, 0, 1) * 45 + math.clamp(math.abs(groundSpeed) / 25, 0, 1) * 14) * mul
					wfx.clodAcc += rate * dt
					while wfx.clodAcc >= 1 do
						wfx.clodAcc -= 1
						-- назад по ходу вращения колеса, вверх, немного в стороны
						local back = -fwd * (if math.abs(slip) > 1 then math.sign(slip) else math.sign(groundSpeed + 0.01))
						local throw = math.clamp(math.abs(slip) * 0.6 + math.abs(groundSpeed) * 0.3, 6, 30)
						local side = axle * (math.random() - 0.5) * 8
						local v = back * throw * (0.6 + math.random() * 0.5)
							+ Vector3.new(0, 6 + math.random() * 10, 0)
							+ side
							+ w.wheel.AssemblyLinearVelocity * 0.5
						local at = hit.Position + Vector3.new(0, 0.4, 0) + back * r * 0.6
						local size = (if isMud then 0.25 + math.random() * 0.4 else 0.15 + math.random() * 0.2)
						local col = (clodColor :: Color3):Lerp(Color3.new(0, 0, 0), math.random() * 0.25)
						MudClods.emit(at, v, col, size, if isMud then Enum.Material.Mud else Enum.Material.Ground)
					end
				end
			end
			if soft and sinkStuds > 0.15 and hit then
				local mound = wfx.mound
				if not mound then
					local m = Instance.new("Part")
					m.Name = "MudMound"
					m.Anchored = true
					m.CanCollide = false
					m.CanQuery = false
					m.CanTouch = false
					m.CastShadow = false
					m.Material = Enum.Material.Mud
					m.Parent = workspace.CurrentCamera
					wfx.mound = m
					mound = m
				end
				local mm = mound :: BasePart
				local dirtColor = car:GetAttribute("DirtColor")
				mm.Color = if typeof(dirtColor) == "Color3" then dirtColor:Lerp(Color3.new(0, 0, 0), 0.25) else Color3.fromRGB(78, 58, 40)
				mm.Size = Vector3.new(tireWidth + 0.9, sinkStuds * 1.2, 2 * r + 1)
				local look = root.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				local base = hit.Position + Vector3.new(0, sinkStuds * 0.6 - 0.1, 0)
				mm.CFrame = CFrame.lookAt(base, base + (if flat.Magnitude > 0.05 then flat else Vector3.zAxis))
			elseif wfx.mound then
				wfx.mound:Destroy()
				wfx.mound = nil
			end
			-- след и колея
			if hit then
				local surface = Surfaces.get(hit.Material)
				local p = hit.Position
				local last = wfx.last
				if surface.track and wheelSpeed > 0.5 then
					if last == nil then
						wfx.last = p
					elseif (p - last).Magnitude >= TRACK_STEP then
						local seg = trackSegment()
						local mid = (p + last) / 2 + hit.Normal * 0.05
						seg.Size = Vector3.new(tireWidth * 0.9, 0.06, (p - last).Magnitude + 0.25)
						seg.CFrame = CFrame.lookAt(mid, mid + (p - last), hit.Normal)
						seg.Color = surface.track
						wfx.last = p
						if surface.soft then
							Ruts.mark(p)
						end
					end
				else
					wfx.last = nil
				end
				-- пыль: тем больше, чем быстрее и мягче грунт
				if surface.dust and wheelSpeed > 3 then
					wfx.emitter.Color = ColorSequence.new(surface.dust)
					wfx.accumulator += dt * math.min(wheelSpeed, 40) * (if surface.soft then 0.9 else 0.4)
				end
			else
				wfx.last = nil
			end
			-- брызги: колесо в воде
			local splash = workspace:Raycast(origin + Vector3.new(0, r + 2, 0), Vector3.new(0, -(2 * r + 2), 0), waterParams)
			if splash and splash.Material == Enum.Material.Water and wheelSpeed > 2 then
				wfx.emitter.Color = ColorSequence.new(Color3.fromRGB(225, 238, 245))
				wfx.accumulator += dt * math.min(wheelSpeed, 40) * 1.2
			end
			if wfx.accumulator >= 1 then
				local n = math.floor(wfx.accumulator)
				wfx.accumulator -= n
				wfx.emitter:Emit(math.min(n, 6))
			end
		end
		local mudTarget = 0.7 * mudLevel / math.max(1, #carInfo.wheels)
		local mudSound = carInfo.sounds.mud
		mudSound.Volume += (mudTarget - mudSound.Volume) * math.min(1, dt * 4)
		mudSound.PlaybackSpeed = 0.8 + mudTarget * 0.4
	end
end)
