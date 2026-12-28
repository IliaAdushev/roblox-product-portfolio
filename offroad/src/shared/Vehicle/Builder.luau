--!strict
-- Собирает машину-заглушку из деталей по классу из Config/Vehicles.
-- Физика: тяжёлая рама (корень) низко, кузов и декор без массы, 4 ступицы на подвеске
-- (перед: CylindricalConstraint с поворотом руля, зад: PrismaticConstraint) + SpringConstraint,
-- колёса-цилиндры на HingeConstraint с мотором. Оси машины: X вправо, Y вверх, -Z вперёд.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Units = require(Shared.Config.Units)
local VehiclesConfig = require(Shared.Config.Vehicles)

type VehicleClass = VehiclesConfig.VehicleClass

local Builder = {}

Builder.WHEEL_GROUP = "OR_Wheel"
Builder.BODY_GROUP = "OR_Body"

local M = Units.METER

local function part(props: { [string]: any }): BasePart
	local p: BasePart
	if props.Shape == Enum.PartType.Cylinder then
		local cyl = Instance.new("Part")
		cyl.Shape = Enum.PartType.Cylinder
		p = cyl
	else
		p = Instance.new("Part")
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = false
	for k, v in props do
		if k ~= "Shape" then
			(p :: any)[k] = v
		end
	end
	return p
end

local function attach(parent: BasePart, name: string, cf: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.CFrame = cf
	a.Parent = parent
	return a
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

-- Поворот, при котором ось X аттачмента смотрит вверх (ось хода подвески).
local AXIS_UP = CFrame.Angles(0, 0, math.rad(90))
local FRAME_SHARE = 0.6 -- доля массы кузова в раме, остальное в угловых грузах

export type WheelInfo = {
	name: string,
	wheel: BasePart,
	knuckle: BasePart,
	hinge: HingeConstraint,
	suspension: Constraint, -- CylindricalConstraint (перед) или PrismaticConstraint (зад)
	spring: SpringConstraint,
	front: boolean,
	left: boolean,
	x: number,
	z: number,
}

-- extras: апгрейды { travelBonus = м, intakeMul = x }
function Builder.build(cls: VehicleClass, groundCFrame: CFrame, extras: { travelBonus: number?, intakeMul: number? }?): Model
	local model = Instance.new("Model")
	model.Name = "Car_" .. cls.id
	model:SetAttribute("Class", cls.id)

	local L, W, H = cls.length * M, cls.width * M, cls.height * M
	local r = cls.tireRadius * M
	local tw = cls.tireWidth * M
	local clearance = cls.groundClearance * M
	local travel = (cls.suspensionTravel + ((extras and extras.travelBonus) or 0)) * M
	local halfBase = cls.wheelbase * M / 2
	local halfTrack = cls.track * M / 2

	local wheelMass = Units.mass(cls.wheelMassKg)
	local knuckleMass = wheelMass * 0.25
	local bodyMass = Units.mass(cls.massKg) - 4 * (wheelMass + knuckleMass)

	-- Рама: корень сборки, в ней почти вся масса, на высоте центра масс.
	local frameSize = Vector3.new(W * 0.62, 0.22 * M, L * 0.78)
	local frameVolume = frameSize.X * frameSize.Y * frameSize.Z
	local chassis = part({
		Name = "Chassis",
		Size = frameSize,
		CFrame = groundCFrame * CFrame.new(0, cls.centerOfMassHeight * M, 0),
		Color = Color3.fromRGB(40, 40, 42),
		Material = Enum.Material.Metal,
		-- в раме 60% массы, остальное в четырёх грузах по углам (см. ниже): так у машины
		-- инерция как у настоящей (тяжело раскачать и развернуть), а центр масс остаётся низко
		CustomPhysicalProperties = PhysicalProperties.new(bodyMass * FRAME_SHARE / frameVolume, 0.3, 0, 1, 1),
		CanCollide = false,
		Transparency = 1,
	})
	chassis.CollisionGroup = Builder.BODY_GROUP
	chassis.Parent = model
	model.PrimaryPart = chassis

	-- Грузы по углам на высоте центра масс: невидимые, без коллизий, приварены к раме
	local ballastSize = Vector3.new(0.5 * M, 0.3 * M, 0.5 * M)
	local ballastDensity = bodyMass * (1 - FRAME_SHARE) / 4 / (ballastSize.X * ballastSize.Y * ballastSize.Z)
	for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local b = part({
			Name = "Ballast",
			Size = ballastSize,
			CFrame = chassis.CFrame * CFrame.new(c[1] * W * 0.36, 0, c[2] * L * 0.4),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CustomPhysicalProperties = PhysicalProperties.new(math.min(ballastDensity, 100), 0.3, 0, 1, 1),
		})
		b.CollisionGroup = Builder.BODY_GROUP
		weld(chassis, b)
		b.Parent = model
	end

	local function bodyPart(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, collide: boolean?): BasePart
		local p = part({
			Name = name,
			Size = size,
			CFrame = groundCFrame * offset,
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
			Massless = true,
			CanCollide = collide == true,
			CanQuery = collide == true,
			CanTouch = false,
		})
		p.CollisionGroup = Builder.BODY_GROUP
		weld(chassis, p)
		p.Parent = model
		return p
	end

	-- Кузов: нижняя часть и кабина. Это и коллизия (переворот, удары), и вид.
	local lowerBottom = clearance + 0.12 * M
	local beltY = math.max(lowerBottom + 0.55 * M, H * 0.58)
	local lowerH = beltY - lowerBottom
	bodyPart("Body", Vector3.new(W, lowerH, L), CFrame.new(0, lowerBottom + lowerH / 2, 0), cls.color, nil, true)
	local cabinL = L * 0.5
	local cabinZ = -L * 0.04
	if cls.id == "workhorse" then
		cabinL = L * 0.36
		cabinZ = -L * 0.12
	end
	local cabinH = H - beltY
	bodyPart("Cabin", Vector3.new(W * 0.94, cabinH, cabinL), CFrame.new(0, beltY + cabinH / 2, cabinZ), cls.color, nil, true)
	-- Стёкла (только вид)
	local glass = Color3.fromRGB(40, 52, 62)
	bodyPart("Windshield", Vector3.new(W * 0.86, cabinH * 0.7, 0.08 * M), CFrame.new(0, beltY + cabinH * 0.45, cabinZ - cabinL / 2 - 0.02 * M), glass, Enum.Material.Glass)
	bodyPart("WindowL", Vector3.new(0.06 * M, cabinH * 0.6, cabinL * 0.8), CFrame.new(-W * 0.47 - 0.02 * M, beltY + cabinH * 0.45, cabinZ), glass, Enum.Material.Glass)
	bodyPart("WindowR", Vector3.new(0.06 * M, cabinH * 0.6, cabinL * 0.8), CFrame.new(W * 0.47 + 0.02 * M, beltY + cabinH * 0.45, cabinZ), glass, Enum.Material.Glass)
	-- Бамперы, фары, полоса
	local dark = Color3.fromRGB(35, 35, 38)
	bodyPart("BumperF", Vector3.new(W * 1.02, 0.18 * M, 0.2 * M), CFrame.new(0, lowerBottom + 0.12 * M, -L / 2 - 0.08 * M), dark, Enum.Material.Metal)
	bodyPart("BumperR", Vector3.new(W * 1.02, 0.18 * M, 0.2 * M), CFrame.new(0, lowerBottom + 0.12 * M, L / 2 + 0.08 * M), dark, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		bodyPart(
			side < 0 and "HeadlightL" or "HeadlightR",
			Vector3.new(0.28 * M, 0.2 * M, 0.06 * M),
			CFrame.new(side * W * 0.34, beltY - 0.18 * M, -L / 2 - 0.02 * M),
			Color3.fromRGB(255, 244, 214),
			Enum.Material.Neon
		)
		bodyPart(
			side < 0 and "TaillightL" or "TaillightR",
			Vector3.new(0.18 * M, 0.14 * M, 0.06 * M),
			CFrame.new(side * W * 0.4, beltY - 0.15 * M, L / 2 + 0.02 * M),
			Color3.fromRGB(200, 30, 30),
			Enum.Material.Neon
		)
	end
	-- Точки крепления троса лебёдки: на раме (корне сборки), спереди и сзади.
	-- Трос только к корню, иначе Roblox забирает владение физикой (guides.md, этап 2).
	local chassisCF0 = chassis.CFrame
	attach(chassis, "WinchFront", chassisCF0:ToObjectSpace(groundCFrame * CFrame.new(0, lowerBottom + 0.15 * M, -L / 2 - 0.15 * M) * CFrame.Angles(0, 0, math.rad(-90))))
	attach(chassis, "WinchRear", chassisCF0:ToObjectSpace(groundCFrame * CFrame.new(0, lowerBottom + 0.15 * M, L / 2 + 0.15 * M) * CFrame.Angles(0, 0, math.rad(-90))))
	-- Воздухозаборник (вода): невидимая точка на высоте intakeHeight с датчиком воды
	local intake = part({
		Name = "Intake",
		Size = Vector3.new(0.3, 0.3, 0.3),
		CFrame = groundCFrame * CFrame.new(W * 0.3, cls.intakeHeight * ((extras and extras.intakeMul) or 1) * M, -L * 0.3),
		Transparency = 1,
		Massless = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	weld(chassis, intake)
	intake.Parent = model
	local sensor = Instance.new("BuoyancySensor")
	sensor.Parent = intake
	bodyPart("Stripe", Vector3.new(W * 1.005, 0.1 * M, L * 0.8), CFrame.new(0, beltY - 0.3 * M, 0), Color3.fromRGB(240, 220, 170))

	-- Сиденье водителя (слева, как у старых джипов) — аватар будет виден в кабине.
	local seat = Instance.new("Seat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(0.5 * M, 0.2 * M, 0.5 * M)
	seat.CFrame = groundCFrame * CFrame.new(-W * 0.22, beltY - 0.25 * M, cabinZ + cabinL * 0.12)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.CanTouch = true
	seat.Massless = true
	seat.Anchored = false
	seat.CollisionGroup = Builder.BODY_GROUP
	weld(chassis, seat)
	seat.Parent = model

	-- Колёса и подвеска
	local cornerMass = Units.mass(cls.massKg) / 4
	local omega = 2 * math.pi * cls.suspensionFrequency
	local stiffness = cornerMass * omega * omega
	local damping = 2 * cls.suspensionDamping * math.sqrt(stiffness * cornerMass)
	local sag = cornerMass * Units.GRAVITY / stiffness
	local springLen = 0.55 * M

	local wheelsFolder = Instance.new("Folder")
	wheelsFolder.Name = "Wheels"
	wheelsFolder.Parent = model

	local chassisCF = chassis.CFrame
	for _, def in { { "FL", true, true }, { "FR", true, false }, { "RL", false, true }, { "RR", false, false } } do
		local name, front, left = def[1], def[2], def[3]
		local x = (left and -1 or 1) * halfTrack
		local z = front and -halfBase or halfBase
		local centerWorld = groundCFrame * CFrame.new(x, r, z)

		local knuckle = part({
			Name = name .. "Knuckle",
			Size = Vector3.new(0.3 * M, 0.3 * M, 0.3 * M),
			CFrame = centerWorld,
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		})
		local kv = knuckle.Size.X * knuckle.Size.Y * knuckle.Size.Z
		knuckle.CustomPhysicalProperties = PhysicalProperties.new(knuckleMass / kv, 0.3, 0, 1, 1)
		knuckle.CollisionGroup = Builder.WHEEL_GROUP
		knuckle.Parent = wheelsFolder

		local wheel = part({
			Name = name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(tw, 2 * r, 2 * r),
			CFrame = centerWorld * CFrame.new((left and -1 or 1) * 0.02 * M, 0, 0),
			Color = Color3.fromRGB(28, 28, 30),
			Material = Enum.Material.Rubber,
		})
		local wv = math.pi * r * r * tw
		wheel.CustomPhysicalProperties = PhysicalProperties.new(wheelMass / wv, 0.85, 0, 100, 1)
		wheel.CollisionGroup = Builder.WHEEL_GROUP
		wheel.Parent = wheelsFolder
		-- Диск (вид)
		local hub = part({
			Name = "Hub",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(tw + 0.02 * M, r * 1.1, r * 1.1),
			CFrame = wheel.CFrame,
			Color = Color3.fromRGB(190, 190, 185),
			Material = Enum.Material.Metal,
			Massless = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		})
		hub.CollisionGroup = Builder.WHEEL_GROUP
		weld(wheel, hub)
		hub.Parent = wheel

		-- Подвеска: ось хода вверх. Положение аттачментов в пространстве рамы.
		local localCenter = chassisCF:ToObjectSpace(centerWorld)
		local a0 = attach(chassis, name .. "Susp", CFrame.new(localCenter.Position) * AXIS_UP)
		local a1 = attach(knuckle, "Susp", AXIS_UP)
		local susp: Constraint
		if front then
			local c = Instance.new("CylindricalConstraint")
			c.LimitsEnabled = true
			c.LowerLimit = -travel * 0.5
			c.UpperLimit = travel * 0.5
			c.AngularActuatorType = Enum.ActuatorType.Servo
			c.ServoMaxTorque = Units.torque(30000)
			c.AngularSpeed = math.rad(cls.steerSpeedDeg)
			c.TargetAngle = 0
			c.AngularLimitsEnabled = true
			c.LowerAngle = -cls.maxSteerDeg - 2
			c.UpperAngle = cls.maxSteerDeg + 2
			c.Attachment0 = a0
			c.Attachment1 = a1
			susp = c
		else
			local c = Instance.new("PrismaticConstraint")
			c.LimitsEnabled = true
			c.LowerLimit = -travel * 0.5
			c.UpperLimit = travel * 0.5
			c.Attachment0 = a0
			c.Attachment1 = a1
			susp = c
		end
		susp.Name = name .. "Suspension"
		susp.Parent = knuckle

		local s0 = attach(chassis, name .. "SpringTop", CFrame.new(localCenter.Position + Vector3.new(0, springLen, 0)))
		local s1 = attach(knuckle, "SpringBottom", CFrame.new())
		local spring = Instance.new("SpringConstraint")
		spring.Name = name .. "Spring"
		spring.Attachment0 = s0
		spring.Attachment1 = s1
		spring.Stiffness = stiffness
		spring.Damping = damping
		spring.FreeLength = springLen + sag
		spring.Parent = knuckle

		-- Ось колеса: X аттачмента смотрит вправо от машины у обоих бортов.
		-- Тогда "вперёд" = отрицательная угловая скорость у всех колёс.
		local h0 = attach(knuckle, "Axle", CFrame.new())
		local h1 = attach(wheel, "Axle", wheel.CFrame:ToObjectSpace(knuckle.CFrame))
		local hinge = Instance.new("HingeConstraint")
		hinge.Name = name .. "Axle"
		hinge.Attachment0 = h0
		hinge.Attachment1 = h1
		hinge.ActuatorType = Enum.ActuatorType.Motor
		hinge.MotorMaxTorque = 0
		hinge.MotorMaxAcceleration = 60
		hinge.AngularVelocity = 0
		hinge.Parent = knuckle

		wheel:SetAttribute("Front", front)
		wheel:SetAttribute("Left", left)
	end

	model:SetAttribute("TireRadius", r)
	model:SetAttribute("PaintColor", cls.color)
	model:SetAttribute("Health", 100)
	return model
end

-- Найти колёса уже собранной машины (на клиенте).
function Builder.wheels(model: Model): { WheelInfo }
	local infos: { WheelInfo } = {}
	local folder = model:FindFirstChild("Wheels")
	if not folder then
		return infos
	end
	for _, name in { "FL", "FR", "RL", "RR" } do
		local wheel = folder:FindFirstChild(name) :: BasePart?
		local knuckle = folder:FindFirstChild(name .. "Knuckle") :: BasePart?
		if wheel and knuckle then
			local hinge = knuckle:FindFirstChild(name .. "Axle") :: HingeConstraint
			local susp = knuckle:FindFirstChild(name .. "Suspension") :: Constraint
			local spring = knuckle:FindFirstChild(name .. "Spring") :: SpringConstraint
			local chassis = model.PrimaryPart :: BasePart
			local lp = chassis.CFrame:PointToObjectSpace(knuckle.Position)
			table.insert(infos, {
				name = name,
				wheel = wheel,
				knuckle = knuckle,
				hinge = hinge,
				suspension = susp,
				spring = spring,
				front = wheel:GetAttribute("Front") == true,
				left = wheel:GetAttribute("Left") == true,
				x = lp.X,
				z = lp.Z,
			})
		end
	end
	return infos
end

return Builder
