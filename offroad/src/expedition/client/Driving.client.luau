--!strict
-- Водитель: каждый шаг физики читает управление, считает трансмиссию (shared/Vehicle/Drivetrain),
-- задаёт моторы колёс и руль, меняет сцепление колёс по материалу земли, добавляет
-- сопротивление мягкого грунта. Машина считается на клиенте водителя (он владелец физики).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Units = require(Shared.Config.Units)
local Surfaces = require(Shared.Config.Surfaces)
local VehiclesConfig = require(Shared.Config.Vehicles)
local Builder = require(Shared.Vehicle.Builder)
local Drivetrain = require(Shared.Vehicle.Drivetrain)
local Damage = require(Shared.Vehicle.Damage)
local Net = require(Shared.Net)

local Controls = require(script.Parent:WaitForChild("Controls"))
local ChaseCamera = require(script.Parent:WaitForChild("ChaseCamera"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local Ruts = require(script.Parent:WaitForChild("Ruts"))
local DriverState = require(script.Parent:WaitForChild("DriverState"))

local player = Players.LocalPlayer
local M = Units.METER
local vehicleCommand = Net.event("VehicleCommand")
local sinkReport = Net.event("SinkReport")
local mudContact = Net.event("MudContact")
-- колея: последние точки колёс в грязи и что отправить серверу
local mudLastPos: { [string]: Vector3 } = {}
local mudLastDig: { [string]: number } = {}
local mudQueue: { { any } } = {}
local mudSentAt = 0
local damageReport = Net.event("DamageReport")

if Controls.isTouch then
	Hud.buildTouch(Controls.bindButton, Controls.setTouchSteer)
end

type Session = {
	car: Model,
	root: BasePart,
	wheels: { Builder.WheelInfo },
	geometry: { [string]: { x: number, z: number, front: boolean } },
	state: Drivetrain.State,
	cls: VehiclesConfig.VehicleClass,
	drag: VectorForce,
	wind: VectorForce,
	friction: { [BasePart]: number },
	density: { [BasePart]: number },
	surfaceName: string,
	totalMass: number,
	prevVel: Vector3,
	impactMax: number,
	impactTimer: number,
	flood: number, -- секунды под водой (до cls.floodSeconds)
	throttle: number, -- сглаженный газ (тяжёлая машина: мотор набирает тягу не мгновенно)
	brake: number,
	stalled: boolean,
	sensor: BuoyancySensor?,
	sink: { [string]: number }, -- насколько колесо ушло в мягкий грунт, м
	belly: number, -- 0..1: машина легла брюхом на грунт (колёса почти без веса)
	lock: boolean, -- блокировка (B): колёса не обгоняют машину, тянут сильнее
	ground: { [string]: number }, -- скорость земли под колесом вдоль машины, м/с
}

local session: Session? = nil

local function stopSession()
	local s = session
	if s then
		if s.drag.Parent then
			s.drag:Destroy()
		end
	end
	session = nil
	DriverState.car = nil
	ChaseCamera.setActive(false)
end

local function startSession(car: Model)
	stopSession()
	local root = car.PrimaryPart
	local classId = car:GetAttribute("Class")
	if not root or typeof(classId) ~= "string" then
		return
	end
	local cls = VehiclesConfig.classes[classId]
	if not cls then
		return
	end
	local wheels = Builder.wheels(car)
	if #wheels ~= 4 then
		return
	end
	local geometry = {}
	local density = {}
	for _, w in wheels do
		geometry[w.name] = { x = w.x / M, z = w.z / M, front = w.front }
		local props = w.wheel.CustomPhysicalProperties
		density[w.wheel] = if props then props.Density else 0.7
	end
	-- Сопротивление мягкого грунта: сила на центр масс, против движения
	local att = Instance.new("Attachment")
	att.Name = "DragAttachment"
	att.Parent = root
	local drag = Instance.new("VectorForce")
	drag.Name = "SoilDrag"
	drag.Attachment0 = att
	drag.RelativeTo = Enum.ActuatorRelativeTo.World
	drag.ApplyAtCenterOfMass = true
	drag.Force = Vector3.zero
	drag.Parent = root
	-- ветер зоны 3: сила приложена высоко к кузову (почти не сдвигает, но добавляет крен на грани)
	local windAtt = Instance.new("Attachment")
	windAtt.Name = "WindPoint"
	windAtt.Position = Vector3.new(0, cls.height * 0.5 / 0.28, 0)
	windAtt.Parent = root
	local wind = Instance.new("VectorForce")
	wind.Name = "Wind"
	wind.Attachment0 = windAtt
	wind.RelativeTo = Enum.ActuatorRelativeTo.World
	wind.ApplyAtCenterOfMass = false
	wind.Force = Vector3.zero
	wind.Parent = root

	local intake = car:FindFirstChild("Intake")
	local intakeSensor = if intake then intake:FindFirstChildOfClass("BuoyancySensor") else nil
	session = {
		car = car,
		root = root,
		wheels = wheels,
		geometry = geometry,
		state = Drivetrain.new(cls),
		cls = cls,
		drag = drag,
		wind = wind,
		friction = {},
		density = density,
		surfaceName = "",
		totalMass = root.AssemblyMass,
		prevVel = root.AssemblyLinearVelocity,
		impactMax = 0,
		impactTimer = 0,
		flood = 0,
		throttle = 0,
		brake = 0,
		stalled = false,
		sensor = intakeSensor,
		sink = {},
		belly = 0,
		lock = false,
		ground = {},
	}
	DriverState.car = car
	DriverState.maxRpm = cls.maxRpm
	DriverState.idleRpm = cls.idleRpm
	ChaseCamera.setActive(true)
end

-- Следим, в какой машине сидит игрок
local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	local function onSeat()
		local seatPart = humanoid.SeatPart
		if seatPart and seatPart.Name == "DriverSeat" and seatPart.Parent and seatPart.Parent:IsA("Model") then
			startSession(seatPart.Parent)
		else
			stopSession()
		end
	end
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(onSeat)
	onSeat()
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	task.spawn(watchCharacter, player.Character)
end

-- Кнопки-события
Controls.actions.Range.Pressed:Connect(function()
	local s = session
	if s then
		Drivetrain.toggleRange(s.state)
	end
end)
-- автопилот проверки в Studio: атрибут игрока OR_TestRange меняется = переключить передачу и блокировку
if game:GetService("RunService"):IsStudio() then
	player:GetAttributeChangedSignal("OR_TestRange"):Connect(function()
		local s = session
		if s then
			Drivetrain.toggleRange(s.state)
			s.lock = not s.lock
		end
	end)
end
Controls.actions.DiffLock.Pressed:Connect(function()
	local s = session
	if s then
		s.lock = not s.lock
	end
end)
Controls.actions.Lights.Pressed:Connect(function()
	if session then
		vehicleCommand:FireServer({ action = "beam" })
	end
end)
Controls.actions.Reset.Pressed:Connect(function()
	vehicleCommand:FireServer({ action = "flip" })
end)
for i, id in VehiclesConfig.order do
	local a = Controls.actions["Class" .. i]
	if a then
		a.Pressed:Connect(function()
			vehicleCommand:FireServer({ action = "class", value = id })
		end)
	end
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Include
waterParams.IgnoreWater = false
waterParams.FilterDescendantsInstances = { workspace.Terrain }

-- Трясина: внутри деталей с тегом DeepMud грязь глубже клиренса (можно сесть на брюхо)
local CollectionService = game:GetService("CollectionService")
local DEEP_MUD_SINK = 0.6
local function inDeepMud(p: Vector3): boolean
	for _, zone in CollectionService:GetTagged("DeepMud") do
		if zone:IsA("BasePart") then
			local q = zone.CFrame:PointToObjectSpace(p)
			local h = zone.Size / 2
			if math.abs(q.X) <= h.X and math.abs(q.Y) <= h.Y and math.abs(q.Z) <= h.Z then
				return true
			end
		end
	end
	return false
end

local SURFACE_NAMES: { [string]: string } = {
	Ground = "грунт",
	Grass = "трава",
	LeafyGrass = "трава",
	Snow = "снег",
	Salt = "укатанный снег",
	Rock = "камень",
	Slate = "камень",
	Glacier = "лёд",
	Ice = "лёд",
	Mud = "грязь",
	Basalt = "мокрый камень",
	WoodPlanks = "доски",
	Wood = "дерево",
	Cobblestone = "камень",
	Sand = "песок",
	Water = "вода",
}
local function surfaceNameOf(material: Enum.Material?): string
	if material == nil then
		return "в воздухе"
	end
	return SURFACE_NAMES[material.Name] or material.Name
end

RunService.PreSimulation:Connect(function(dt: number)
	local s = session
	if not s then
		return
	end
	if not s.car.Parent or not s.root.Parent then
		stopSession()
		return
	end
	local root = s.root
	local cf = root.CFrame
	local look = cf.LookVector
	local vel = root.AssemblyLinearVelocity
	-- Защита от "выброса" физики (редкий скачок скорости после удара о край): гасим.
	if vel.Magnitude > Units.kmh(150) then
		vel = vel.Unit * Units.kmh(40)
		root.AssemblyLinearVelocity = vel
		root.AssemblyAngularVelocity *= 0.2
	end
	local speed = vel:Dot(look) / M -- м/с, + вперёд

	-- Средняя скорость вращения колёс относительно рамы (рад/с, + вперёд)
	local omegaSum, grounded = 0, 0
	local ignore: { Instance } = { s.car }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	rayParams.FilterDescendantsInstances = ignore
	local radius = s.cls.tireRadius * M
	local dragSum = 0
	local softSum = 0 -- часть сопротивления от мягкого грунта (растёт со скоростью)
	local mainMaterial: Enum.Material? = nil
	local axleSink = { front = 0, rear = 0 }
	local winching = s.car:GetAttribute("WinchState") == "pull" and s.car:GetAttribute("WinchLoose") ~= true
	for _, w in s.wheels do
		local axle = w.knuckle.CFrame.RightVector
		local rel = w.wheel.AssemblyAngularVelocity - root.AssemblyAngularVelocity
		local spin = -rel:Dot(axle)
		omegaSum += spin
		-- Земля под колесом
		local hit = workspace:Raycast(w.wheel.Position, -cf.UpVector * (radius + 0.8), rayParams)
		local material = if hit then hit.Material else nil
		if hit then
			grounded += 1
			mainMaterial = mainMaterial or material
		end
		local surface = Surfaces.forHit(hit)
		-- Проседание колеса (как в жизни): буксует -> копает яму; стоит -> машина садится под своим весом;
		-- катится без пробуксовки -> колесо выбирается наверх. В накатанной колее грунт плотнее, глубоко не уйти.
		local sink = s.sink[w.name] or 0
		local rut = if hit and surface.soft then Ruts.factor(hit.Position) else 1
		local ground = w.wheel.AssemblyLinearVelocity:Dot(look) / M
		s.ground[w.name] = ground
		local wheelSlip = math.abs(spin * s.cls.tireRadius - ground)
		local deep = hit ~= nil and hit.Material == Enum.Material.Mud and inDeepMud(hit.Position)
		local depth = if deep then DEEP_MUD_SINK else surface.sink
		local maxSink = if hit and surface.soft then depth * rut else 0
		if maxSink > 0.02 then
			local rate = 0.015 * math.min(wheelSlip, 4) -- буксует: копает (до 6 см/с)
			if deep and winching then
				-- трясина, но лебёдка тянет: трос вытягивает машину вверх из колеи, она не оседает
				rate -= 0.3 * math.min(math.abs(ground), 2) * math.max(0, 1 - wheelSlip / 0.6)
			elseif deep then
				-- трясина: на малой скорости машина оседает под своим весом, даже если не буксует;
				-- выползти можно только на ходу (плывёт поверху) или тросом
				if math.abs(ground) < 3 then
					rate += 0.06
				end
				rate -= 0.2 * math.max(0, math.min(math.abs(ground), 6) - 3) * math.max(0, 1 - wheelSlip / 0.4)
			else
				if math.abs(ground) < 0.08 then
					rate += 0.03 -- стоит на месте: медленно садится под своим весом
				end
				-- катится чисто, без пробуксовки (накатом или тянут тросом): колесо выползает наверх
				rate -= 0.2 * math.min(math.abs(ground), 3) * math.max(0, 1 - wheelSlip / 0.4)
			end
			sink = math.clamp(sink + rate * dt, 0, maxSink)
		elseif hit then
			sink = math.max(0, sink - 0.6 * dt) -- твёрдо (доски, камень): колесо на опоре
		end
		s.sink[w.name] = sink
		-- колея в рельефе: проехал 2 стада по грязи или буксует (раз в 0.6 с) -> точка серверу
		if hit and hit.Material == Enum.Material.Mud and #mudQueue < 16 then
			local last = mudLastPos[w.name]
			local now = os.clock()
			if last == nil or (hit.Position - last).Magnitude >= 2 then
				mudLastPos[w.name] = hit.Position
				table.insert(mudQueue, { hit.Position, true, math.clamp((wheelSlip - 1) / 4, 0, 1) })
			elseif wheelSlip > 1.5 and now - (mudLastDig[w.name] or 0) > 0.6 then
				mudLastDig[w.name] = now
				table.insert(mudQueue, { hit.Position, false, math.clamp((wheelSlip - 1) / 4, 0, 1) })
			end
		end
		local axleName = if w.front then "front" else "rear"
		axleSink[axleName] += sink / 2
		if hit then
			-- в накатанной колее мягкий грунт держит меньше; глубоко севшее колесо толкает перед собой грунт;
			-- трясина вязкая сама по себе
			local base = surface.drag * rut + (if deep then (if winching then 0.3 else 0.6) else 0)
			dragSum += base + 0.15 * sink / s.cls.tireRadius
			if surface.soft then
				softSum += base
			end
		end
		local gripAttr = s.car:GetAttribute("GripBonus")
		-- мокро после дождя (WorldService): почти везде держит хуже, на песке лучше
		local wetAttr = workspace:GetAttribute("Wetness")
		local friction = Surfaces.wheelFriction(
			surface,
			if typeof(gripAttr) == "number" then gripAttr else 0,
			if typeof(wetAttr) == "number" then wetAttr else 0
		)
		if surface.sink > 0.02 then
			-- протектор забивается грязью; на брюхе вес уходит с колёс, они крутятся впустую
			friction *= (1 - 0.2 * sink / math.max(surface.sink, 0.01)) * (1 - 0.75 * s.belly)
			-- колесо, которое бешено буксует, держит хуже катящегося (трение скольжения меньше)
			if wheelSlip > 1.5 then
				friction *= 0.75
			end
		end
		local current = s.friction[w.wheel]
		if hit and (current == nil or math.abs(current - friction) > 0.02) then
			s.friction[w.wheel] = friction
			w.wheel.CustomPhysicalProperties = PhysicalProperties.new(s.density[w.wheel], friction, 0, 100, 1)
		end
	end
	local wheelOmega = omegaSum / #s.wheels
	if #mudQueue > 0 and os.clock() - mudSentAt > 0.25 then
		mudSentAt = os.clock()
		mudContact:FireServer(mudQueue)
		mudQueue = {}
	end
	-- брюхо: хотя бы один мост ушёл глубже клиренса (перед или зад лёг на грунт)
	local deepest = math.max(axleSink.front, axleSink.rear)
	s.belly = math.clamp((deepest - s.cls.groundClearance) / 0.08, 0, 1)
	dragSum += 1.2 * s.belly -- на брюхе: ~0.85 веса держит, лебёдка (1.6 веса) вытянет, друг на буксире тоже

	-- Удар: резкое изменение скорости за кадр. Копим максимум за 0.2 с и шлём серверу.
	local dv = (vel - s.prevVel).Magnitude / M
	s.prevVel = vel
	s.impactMax = math.max(s.impactMax, dv)
	s.impactTimer += dt
	if dv > 2.5 then
		ChaseCamera.shake(math.min(dv / 12, 1))
	end
	if s.impactTimer >= 0.2 then
		if Damage.fromImpact(s.impactMax) > 0 then
			damageReport:FireServer(s.impactMax)
		end
		s.impactMax = 0
		s.impactTimer = 0
	end
	local healthAttr = s.car:GetAttribute("Health")
	local health = if typeof(healthAttr) == "number" then healthAttr else 100
	local speedMul, torqueMul = Damage.modifiers(health)
	local upTorque = s.car:GetAttribute("TorqueMul")
	local upPower = s.car:GetAttribute("PowerMul")
	s.state.mods.speedMul = speedMul
	s.state.mods.torqueMul = torqueMul * (if typeof(upTorque) == "number" then upTorque else 1)
	s.state.mods.powerMul = if typeof(upPower) == "number" then upPower else 1

	-- Вода: воздухозаборник под водой дольше floodSeconds -> мотор глохнет; сохнет за 12 с
	local floodAttr = s.car:GetAttribute("FloodSeconds")
	local floodSeconds = if typeof(floodAttr) == "number" then floodAttr else s.cls.floodSeconds
	local submerged = s.sensor ~= nil and s.sensor.FullySubmerged
	if submerged then
		s.flood = math.min(floodSeconds, s.flood + dt)
		if s.flood >= floodSeconds then
			s.stalled = true
		end
	else
		s.flood = math.max(0, s.flood - dt * floodSeconds / 12)
		if s.flood <= 0 then
			s.stalled = false
		end
	end
	-- разбита (OutService): мотор не заводится
	if s.car:GetAttribute("Broken") then
		s.stalled = true
	end

	-- газ нарастает за ~0.45 с, отпускается за ~0.2 с: машина "тяжело" трогается, без рывка
	local function approach(current: number, target: number, up: number, down: number): number
		if target > current then
			return math.min(target, current + up * dt)
		end
		return math.max(target, current - down * dt)
	end
	s.throttle = approach(s.throttle, Controls.throttle(), 2.2, 5)
	s.brake = approach(s.brake, Controls.brake(), 4, 6)
	local input = {
		throttle = s.throttle,
		brake = s.brake,
		steer = Controls.steer(),
		towed = s.car:GetAttribute("TowLink") ~= nil,
		stalled = s.stalled,
		hold = s.car:GetAttribute("WinchState") == "pull" and s.car:GetAttribute("WinchLoose") == true,
	}
	local out = Drivetrain.step(s.state, input, dt, speed, wheelOmega, s.geometry)

	for _, w in s.wheels do
		local cmd = out.wheels[w.name]
		if cmd then
			local omega, torque = cmd.targetOmega, cmd.maxTorque
			if s.lock and not out.braking then
				-- блокировка: колесо обгоняет землю не больше чем на 1 м/с, зато тянет на 30% сильнее
				local g = s.ground[w.name] or 0
				local cap = (math.abs(g) + 1) / s.cls.tireRadius
				if math.abs(omega) > cap then
					omega = math.sign(omega) * cap
				end
				torque *= 1.3
			end
			w.hinge.AngularVelocity = -omega
			w.hinge.MotorMaxTorque = Units.torque(torque)
			if w.front then
				(w.suspension :: CylindricalConstraint).TargetAngle = cmd.steerDeg
			end
		end
	end

	-- Сопротивление грунта: доля от веса машины на колёсах в мягком грунте
	local horizontal = Vector3.new(vel.X, 0, vel.Z)
	local hspeed = horizontal.Magnitude
	local force = Vector3.zero
	if dragSum > 0 and hspeed > 0.05 then
		local weight = s.totalMass * workspace.Gravity
		-- в мягком грунте чем быстрее, тем сильнее держит (колёса гонят перед собой грязь):
		-- первая машина в трясине ползёт, по накатанной колее друзья едут быстрее
		local mps = hspeed / M
		local total = dragSum + softSum * mps / 4
		-- почти как трение покоя: сопротивление в полную силу уже с 0.25 м/с (иначе машина "ползёт" из ямы)
		local magnitude = weight * (total / 4) * math.min(1, hspeed / (0.25 * M))
		force = -horizontal.Unit * magnitude
	end
	-- Вода выталкивает по объёму деталей, и большой кузов плавал бы как лодка.
	-- Гасим почти всю выталкивающую силу: машина тяжело стоит на дне, как настоящая.
	local waterHit = workspace:Raycast(cf.Position + Vector3.new(0, 30, 0), Vector3.new(0, -40, 0), waterParams)
	if waterHit and waterHit.Material == Enum.Material.Water then
		local cls = s.cls
		local bottom = cf.Position.Y - (cls.centerOfMassHeight - cls.groundClearance) * M
		local bodyHeight = (cls.height - cls.groundClearance) * M
		local depth = math.clamp(waterHit.Position.Y - bottom, 0, bodyHeight)
		local volume = cls.width * M * cls.length * M * depth * 0.85
		force += Vector3.new(0, -volume * workspace.Gravity * 0.92, 0)
	end
	-- течение водопада (Challenges.waterfall): толкает к обрыву, доля веса из атрибута Strength
	for _, zone in CollectionService:GetTagged("WaterCurrent") do
		if zone:IsA("BasePart") then
			local q = zone.CFrame:PointToObjectSpace(cf.Position)
			local h = zone.Size / 2
			if math.abs(q.X) <= h.X and math.abs(q.Y) <= h.Y and math.abs(q.Z) <= h.Z then
				local strength = zone:GetAttribute("Strength")
				local k = if typeof(strength) == "number" then strength else 0.2
				-- у краёв потока слабее
				local edge = 1 - math.clamp((math.abs(q.X) - h.X * 0.6) / (h.X * 0.4), 0, 1)
				force += zone.CFrame.LookVector * (s.totalMass * workspace.Gravity * k * edge)
			end
		end
	end
	s.drag.Force = force
	-- ветер высокогорья: ~5% веса, порывы, сильнее бортом к ветру
	local windForce = Vector3.zero
	local map = workspace:FindFirstChild("Map")
	local zone3 = if map then map:GetAttribute("Zone3Height") else nil
	local windDir = workspace:GetAttribute("WindDir")
	local stormWind = workspace:GetAttribute("WindStrength")
	local stormGust = workspace:GetAttribute("WindGust")
	if typeof(windDir) == "Vector3" and typeof(stormWind) == "number" then
		-- ивент "Буря": ветер по всей горе, порывы раз в 5-15 с; бортом к ветру сильнее
		local t = os.clock()
		local g = math.max(0, math.noise(t * 0.12, 5.3)) * 2 -- 0..~1, редкие порывы
		local gust = if typeof(stormGust) == "number" then stormGust * math.clamp(g, 0, 1) else 0
		local side = math.abs(windDir:Dot(cf.RightVector)) * 0.8 + 0.2
		windForce = windDir * (s.totalMass * workspace.Gravity * (stormWind + gust) * side)
	elseif typeof(zone3) == "number" and typeof(windDir) == "Vector3" and cf.Position.Y > zone3 - 10 then
		local t = os.clock()
		local gust = 0.6 + 0.4 * math.noise(t * 0.12, 3.7) + math.max(0, math.noise(t * 0.5, 9.1)) * 0.9
		local side = math.abs(windDir:Dot(cf.RightVector)) * 0.8 + 0.2
		windForce = windDir * (s.totalMass * workspace.Gravity * 0.05 * gust * side)
	end
	s.wind.Force = windForce

	-- лёгкая дрожь камеры, пока лебёдка тянет под нагрузкой
	if s.car:GetAttribute("WinchState") == "pull" then
		ChaseCamera.shake(0.06)
	end
	-- выбыл: камера смотрит за другом (OutClient кладёт имя его машины в атрибут OR_Spectate)
	local watch = player:GetAttribute("OR_Spectate")
	local watchCar = if typeof(watch) == "string" and workspace:FindFirstChild("Vehicles") then workspace.Vehicles:FindFirstChild(watch) else nil
	if watchCar and watchCar:IsA("Model") and watchCar.PrimaryPart then
		local wr = watchCar.PrimaryPart :: BasePart
		ChaseCamera.update(dt, watchCar, wr.AssemblyLinearVelocity:Dot(wr.CFrame.LookVector) / M)
	else
		ChaseCamera.update(dt, s.car, speed)
	end

	-- Наклон и крен для инклинометров
	local pitch = math.deg(math.asin(math.clamp(look.Y, -1, 1)))
	local roll = math.deg(math.asin(math.clamp(cf.RightVector.Y, -1, 1)))
	s.surfaceName = if grounded > 0 then surfaceNameOf(mainMaterial) else "в воздухе"
	DriverState.rpm = out.rpm
	DriverState.throttle = if s.stalled then 0 else math.max(input.throttle, if out.gear < 0 then input.brake else 0)
	DriverState.stalled = s.stalled
	DriverState.reversing = out.gear < 0
	DriverState.braking = out.gear >= 0 and input.brake > 0.1 and math.abs(speed) > 0.3
	Hud.setCondition(health, s.flood / floodSeconds, s.stalled)
	Hud.update({
		speedKmh = speed * 3.6,
		gear = out.gear,
		low = out.low,
		rpm = out.rpm,
		maxRpm = s.cls.maxRpm,
		pitchDeg = pitch,
		rollDeg = roll,
		status = if s.belly > 0.5
			then string.format("%s · сел на брюхо! Нужен трос или буксир", s.cls.displayName)
			elseif deepest > 0.08 then string.format("%s · вязнет (не буксуй!)", s.cls.displayName)
			else string.format("%s · %s%s", s.cls.displayName, s.surfaceName, if s.lock then " · блокировка" else ""),
	})
end)

-- Для автотестов в Studio: состояние водителя в атрибутах игрока
local lastSentSink = 0
task.spawn(function()
	while true do
		task.wait(0.25)
		local s = session
		if s and RunService:IsStudio() then
			local v = s.root.AssemblyLinearVelocity
			player:SetAttribute("OR_SpeedKmh", math.floor(v:Dot(s.root.CFrame.LookVector) / M * 3.6 * 10) / 10)
			player:SetAttribute("OR_Gear", s.state.gear)
			player:SetAttribute("OR_Low", s.state.low)
			player:SetAttribute("OR_Rpm", math.floor(s.state.rpm))
			player:SetAttribute("OR_Surface", s.surfaceName)
			local sum = 0
			for _, depth in s.sink do
				sum += depth
			end
			player:SetAttribute("OR_Sink", math.floor(sum / 4 * 100) / 100)
			player:SetAttribute("OR_Belly", math.floor(s.belly * 100) / 100)
		end
		-- глубина проседания для вида (грязь вокруг колёс видят все)
		if s then
			local total = 0
			for _, v in s.sink do
				total += v
			end
			local avg = total / math.max(1, #s.wheels)
			if math.abs(avg - lastSentSink) > 0.03 then
				lastSentSink = avg
				sinkReport:FireServer(avg)
			end
		end
	end
end)
