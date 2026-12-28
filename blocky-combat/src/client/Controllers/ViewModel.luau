--!strict
-- Вид от первого лица: своё оружие и руки своего персонажа (копия рук аватара) перед камерой.
-- Оружие стоит там же, где его считает сервер (та же траектория SwingPath), только от камеры.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local WeaponStats = require(Shared.Combat.WeaponStats)
local SwingPath = require(Shared.Combat.SwingPath)
local Types = require(Shared.Combat.Types)
local WeaponModels = require(Shared.WeaponModels)
local GearConfig = require(Shared.Config.Gear)
local MovementConfig = require(Shared.Config.Movement)
local CombatConfig = require(Shared.Config.Combat)

local CombatInput = require(script.Parent.CombatInput)
local PoseAnimator = require(script.Parent.PoseAnimator)
local ArmIK = require(script.Parent.ArmIK)
local Readiness = require(script.Parent.Readiness)
local GearPose = require(script.Parent.GearPose)
local Sounds = require(script.Parent.Sounds)

local ViewModel = {}

local player = Players.LocalPlayer

-- Только для вида от первого лица: позы сжимаются к центру экрана, чтобы свой замах было видно.
-- Хитбокс на сервере считается по настоящей позе.
local VIEW_SQUASH = Vector3.new(0.6, 0.75, 1)
local VIEW_OFFSET = Vector3.new(0, 0.05, -0.75) -- всё оружие чуть дальше от глаз, чтобы руки не закрывали экран

local function viewPose(pose: CFrame): CFrame
	return CFrame.new(pose.Position * VIEW_SQUASH + VIEW_OFFSET) * pose.Rotation
end

-- Клинок, ушедший за плечо или за голову, поворачивается к взгляду: угол между клинком и
-- направлением вперёд сверх VIEW_FREE_ANGLE уменьшается (остаётся VIEW_ANGLE_KEEP от лишнего).
-- Так замах и удар видны на экране целиком. Хитбокс сервера считается по настоящей позе.
local VIEW_PIVOT = Vector3.new(0, -0.75, 0)
local VIEW_FREE_ANGLE = math.rad(40)
local VIEW_ANGLE_KEEP = 0.35
-- Хват не ближе этого к глазам (по глубине, в пространстве замаха): иначе руки закрывают экран.
local VIEW_MIN_DEPTH = -0.65

-- strength: 0 = поза как есть (оружие на плече почти не видно), 1 = полностью развернуть к взгляду.
local function viewSwing(pose: CFrame, strength: number): CFrame
	local blade = pose.UpVector
	local forward = Vector3.new(0, 0, -1)
	local angle = math.acos(math.clamp(blade:Dot(forward), -1, 1))
	local turned = pose
	if angle > VIEW_FREE_ANGLE then
		local axis = forward:Cross(blade)
		if axis.Magnitude < 1e-4 then
			axis = Vector3.xAxis
		end
		local wanted = VIEW_FREE_ANGLE + (angle - VIEW_FREE_ANGLE) * VIEW_ANGLE_KEEP
		local rot = CFrame.fromAxisAngle(axis.Unit, wanted - angle)
		-- руки поворачиваем только наполовину: при замахе сверху они остаются вверху экрана,
		-- при замахе сбоку у края, и не закрывают прицел
		local handRot = CFrame.fromAxisAngle(axis.Unit, (wanted - angle) * 0.5)
		local position = VIEW_PIVOT + handRot:VectorToWorldSpace(pose.Position - VIEW_PIVOT)
		-- чем дальше клинок ушёл за голову или за плечо, тем выше и дальше в ту сторону руки
		local excess = math.clamp((angle - VIEW_FREE_ANGLE) / (math.pi / 2), 0, 1)
		position += Vector3.new(blade.X * 0.3 + 0.25, math.max(blade.Y, 0) * 0.7, 0) * excess
		turned = CFrame.new(position) * rot * pose.Rotation
	end
	local p = turned.Position
	if p.Z > VIEW_MIN_DEPTH then
		turned = CFrame.new(p.X, p.Y, VIEW_MIN_DEPTH) * turned.Rotation
	end
	-- на марше (strength 0) оружие там, где оно на самом деле, в бою (1) развёрнуто к взгляду
	if strength >= 0.999 then
		return viewPose(turned)
	end
	return pose:Lerp(viewPose(turned), strength)
end

local function viewPoint(point: Vector3): Vector3
	return point * VIEW_SQUASH + VIEW_OFFSET
end
local AIM_BELOW_CAMERA = 0.35
-- Руки перед камерой: толщина и длины (руки аватара ужимаются до этих размеров).
local ARM_THICKNESS = 0.3
local UPPER_ARM = 1.0
local LOWER_ARM = 1.05
local CHARGED_TRAIL = Color3.fromRGB(120, 230, 255) -- след заряженного меча

local folder: Model? = nil
local visual: WeaponModels.WeaponVisual? = nil
local anim: PoseAnimator.Anim? = nil
local arms: { ArmIK.Arm } = {}
local currentWeapon = ""
local gearVisuals: { [string]: WeaponModels.WeaponVisual } = {}
local lastState = ""
local viewStrength = 0 -- насколько разворачивать оружие к взгляду (плавно)
-- покачивание камеры и отставание оружия
local bobPhase = 0
local bobAmp = 0
local lastYaw: number? = nil
local lastPitch = 0
local swayYaw = 0
local swayPitch = 0
local kick = 0 -- толчок камеры от попадания (затухает)
-- своя нога для пинка (голень и стопа с персонажа)
local leg: { shin: BasePart, foot: BasePart }? = nil

-- Разница углов с учётом перехода через ±180°.
local function angleDelta(a: number, b: number): number
	return (a - b + math.pi) % (2 * math.pi) - math.pi
end
-- руки собрались брусками (аватар ещё не загрузился): пробуем пересобрать раз в секунду
local fallbackArms = false
local armRetries = 0
local nextArmRetry = 0

local function clear()
	if folder then
		folder:Destroy()
	end
	folder = nil
	leg = nil
	visual = nil
	anim = nil
	arms = {}
	currentWeapon = ""
	gearVisuals = {}
end

-- Визуал снаряжения (создаётся один раз и прячется, когда не нужен).
local function gearVisual(id: string): WeaponModels.WeaponVisual?
	local def = GearConfig[id]
	if not def or not folder then
		return nil
	end
	local existing = gearVisuals[id]
	if existing then
		return existing
	end
	local v = WeaponModels.createGear(def)
	for _, d in v.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = false
		end
	end
	gearVisuals[id] = v
	return v
end

local function armColor(): Color3
	local character = player.Character
	local part = character and character:FindFirstChild("RightUpperArm")
	if part and part:IsA("BasePart") then
		return part.Color
	end
	return Color3.fromRGB(245, 205, 150)
end

-- Копия части тела для вида от первого лица: только внешний вид, без суставов и физики.
local function bodyPiece(source: Instance?, fallbackSize: Vector3, color: Color3): BasePart
	local piece: BasePart
	if source and source:IsA("BasePart") then
		piece = source:Clone()
		for _, child in piece:GetChildren() do
			if not (child:IsA("SpecialMesh") or child:IsA("SurfaceAppearance") or child:IsA("Decal")) then
				child:Destroy()
			end
		end
	else
		local box = Instance.new("Part")
		box.Size = fallbackSize
		box.Color = color
		box.Material = Enum.Material.SmoothPlastic
		piece = box
	end
	piece.Anchored = true
	piece.CanCollide = false
	piece.CanQuery = false
	piece.CanTouch = false
	piece.CastShadow = false
	piece.Massless = true
	piece.LocalTransparencyModifier = 0
	piece.Transparency = 0
	return piece
end

local function makeLeg(character: Model?): { shin: BasePart, foot: BasePart }
	local pants = Color3.fromRGB(60, 70, 90)
	local shin = bodyPiece(character and character:FindFirstChild("RightLowerLeg"), Vector3.new(0.9, 1.3, 0.9), pants)
	local foot = bodyPiece(character and character:FindFirstChild("RightFoot"), Vector3.new(0.9, 0.35, 1.1), pants)
	shin.Name = "KickShin"
	foot.Name = "KickFoot"
	return { shin = shin, foot = foot }
end

-- Насколько нога выброшена вперёд (0..1) во время своего пинка.
local KICK = CombatConfig.Kick
local function kickExtension(input: PoseAnimator.PoseInput, t: number): number
	if input.state ~= "Recovery" or (input.reason ~= "Kick" and input.reason ~= "KickMiss") then
		return 0
	end
	local elapsed = t - input.t0 + (if input.reason == "KickMiss" then KICK.Windup else 0)
	if elapsed < KICK.Windup then
		return SwingPath.easeOut(math.clamp(elapsed / KICK.Windup, 0, 1))
	end
	return 1 - SwingPath.easeInOut(math.clamp((elapsed - KICK.Windup) / 0.3, 0, 1))
end

local function placeLeg(model: Model, camCF: CFrame, yaw: number, extension: number)
	local l = leg
	if not l then
		return
	end
	if extension <= 0.01 then
		l.shin.Parent = nil
		l.foot.Parent = nil
		return
	end
	-- ровная рамка (только поворот головы): нога выходит снизу и бьёт вперёд подошвой
	local flat = CFrame.new(camCF.Position) * CFrame.Angles(0, yaw, 0)
	local center = Vector3.new(0.2, -3.2, -0.6):Lerp(Vector3.new(0.05, -1.15, -2.6), extension)
	local angle = math.rad(10 + 75 * extension)
	local shinCF = flat * CFrame.new(center) * CFrame.Angles(angle, 0, 0)
	local shinHalf = l.shin.Size.Y / 2
	local footHalf = l.foot.Size.Y / 2
	l.shin.CFrame = shinCF
	l.foot.CFrame = shinCF * CFrame.new(0, -(shinHalf + footHalf), -0.15)
	l.shin.Parent = model
	l.foot.Parent = model
end

local function build(weaponId: string)
	clear()
	local camera = workspace.CurrentCamera
	local def = WeaponStats.get(weaponId)
	local model = Instance.new("Model")
	model.Name = "BC_ViewModel"
	model.Parent = camera
	folder = model

	local v = WeaponModels.create(def)
	v.model.Parent = model
	for _, d in v.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = false
		end
	end
	visual = v
	anim = PoseAnimator.new(def)
	arms = {}
	fallbackArms = false
	local character = player.Character
	for _, side in { "Right", "Left" } do
		local arm = if character then ArmIK.fromCharacter(model, character, side, ARM_THICKNESS, UPPER_ARM, LOWER_ARM) else nil
		fallbackArms = fallbackArms or arm == nil
		table.insert(arms, arm or ArmIK.newArm(model, armColor(), 0.28, UPPER_ARM, LOWER_ARM))
	end
	-- рубашка аватара рисуется на руках, только если рядом есть Humanoid и сама рубашка
	if character then
		local humanoid = Instance.new("Humanoid")
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.RequiresNeck = false
		humanoid.EvaluateStateMachine = false
		humanoid.Parent = model
		for _, d in character:GetChildren() do
			if d:IsA("Shirt") or d:IsA("BodyColors") then
				d:Clone().Parent = model
			end
		end
	end
	currentWeapon = weaponId
	leg = makeLeg(character)
end

local function step(dt: number)
	local input, snap = CombatInput.display()
	local camera = workspace.CurrentCamera
	-- свои звуки: взмах и смерть
	local state = if snap then snap.state else ""
	if state ~= lastState then
		if snap and state == "Release" and snap.slot == 1 then
			Sounds.play(Sounds.swingFor(snap.weapon, snap.dir))
		elseif state == "Dead" then
			Sounds.play("Death")
		end
		lastState = state
	end
	if not input or not snap or not camera or snap.state == "Dead" then
		if folder then
			folder.Parent = nil
		end
		return
	end
	if fallbackArms and armRetries < 10 and os.clock() >= nextArmRetry then
		armRetries += 1
		nextArmRetry = os.clock() + 1
		clear()
	end
	if snap.weapon ~= currentWeapon or folder == nil then
		build(snap.weapon)
	end
	local model = folder :: Model
	local v = visual :: WeaponModels.WeaponVisual
	local a = anim :: PoseAnimator.Anim
	model.Parent = camera

	local def = v.def
	local t = workspace:GetServerTimeNow()
	PoseAnimator.devOverride(player, input, t)
	local character = player.Character
	local ready = if character then Readiness.update(character, input.state, dt) else 1
	local pose, offY = PoseAnimator.update(a, def, input, t, ready)

	-- вес оружия в руках чувствуется камерой: шаг покачивает, тяжёлый удар наклоняет
	local camCfg = MovementConfig.Camera
	local weight = if snap.slot == 1 then CombatInput.weight(snap.weapon) else 0.2
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local groundSpeed = 0
	if root and root:IsA("BasePart") and humanoid and humanoid.FloorMaterial ~= Enum.Material.Air then
		local velocity = root.AssemblyLinearVelocity
		groundSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	end
	bobPhase += dt * groundSpeed * 0.75
	local wantAmp = (if snap.sprinting then camCfg.BobSprint else camCfg.BobWalk) * math.clamp(groundSpeed / 14, 0, 1.4) * (1 + 0.4 * weight)
	bobAmp += (wantAmp - bobAmp) * math.clamp(dt * 8, 0, 1)
	local roll = 0
	if input.state == "Release" and snap.slot == 1 and input.dur > 0 then
		local swing = math.clamp((workspace:GetServerTimeNow() - input.t0) / input.dur, 0, 1)
		local side = if input.dir == "Right" then 1 elseif input.dir == "Left" then -1 else 0
		roll = math.rad(camCfg.SwingRollHeavy) * weight * math.sin(swing * math.pi) * side
	end
	kick = math.max(0, kick - dt * 8)
	camera.CFrame = camera.CFrame
		* CFrame.new(math.sin(bobPhase) * bobAmp * 0.6, math.abs(math.cos(bobPhase)) * bobAmp, 0)
		* CFrame.Angles(math.rad(-1.2) * kick, 0, roll)

	local camCF = camera.CFrame
	local look = camCF.LookVector
	local pitch = math.asin(math.clamp(look.Y, -1, 1))
	local yaw = SwingPath.yawOf(camCF)
	local origin = camCF.Position - Vector3.new(0, AIM_BELOW_CAMERA, 0)
	local dirForPitch: Types.Direction? = if (input.state == "Windup" or input.state == "Release") then input.dir else nil
	local aim = SwingPath.aimFrame(origin, yaw, 0, pitch, dirForPitch)
	-- оружие отстаёт от поворота головы (тяжёлое сильнее), потом догоняет
	local swayK = camCfg.SwayLight + (camCfg.SwayHeavy - camCfg.SwayLight) * weight
	local previousYaw = lastYaw
	if previousYaw then
		local frames = math.max(dt * 60, 0.25)
		local wantYaw = math.clamp(-angleDelta(yaw, previousYaw) * swayK / frames, -0.15, 0.15)
		local wantPitch = math.clamp(-(pitch - lastPitch) * swayK / frames, -0.1, 0.1)
		swayYaw += (wantYaw - swayYaw) * math.clamp(dt * 10, 0, 1)
		swayPitch += (wantPitch - swayPitch) * math.clamp(dt * 10, 0, 1)
	end
	lastYaw = yaw
	lastPitch = pitch
	aim *= CFrame.Angles(swayPitch, swayYaw, 0)

	-- в бою и при ударе оружие разворачивается к взгляду, на марше остаётся на плече
	local wantStrength = if input.state == "Idle" then ready else 1
	viewStrength += (wantStrength - viewStrength) * math.clamp(dt * 10, 0, 1)
	local weaponCF = aim * viewSwing(pose, viewStrength)
	WeaponModels.place(v, weaponCF)
	WeaponModels.setTrail(v, input.state == "Release" and snap.slot == 1, if snap.charged then CHARGED_TRAIL else nil)

	-- что в руках: основное оружие (слот 1, возможно со щитом) или снаряжение (слоты 2 и 3)
	local shown: { [string]: boolean } = {}
	local rightTarget: Vector3 = weaponCF.Position
	local leftTarget: Vector3? = if offY then weaponCF:PointToWorldSpace(Vector3.new(0, offY, 0)) else nil
	local shieldDef = GearConfig[snap.sap]
	if snap.slot == 1 then
		v.model.Parent = model
		if shieldDef and shieldDef.kind == "Shield" and not def.twoHanded then
			local sv = gearVisual(snap.sap)
			if sv then
				local gp = GearPose.get(shieldDef, snap.state, snap.t0, t, snap.state == "Block")
				local shieldCF = aim * viewPose(gp.item)
				WeaponModels.place(sv, shieldCF)
				shown[snap.sap] = true
				leftTarget = shieldCF.Position
			end
		end
	else
		v.model.Parent = nil
		local id = if snap.slot == 2 then snap.ranged else snap.sap
		local gearDef = GearConfig[id]
		local gv = gearVisual(id)
		if gearDef and gv then
			local gp = GearPose.get(gearDef, input.state, input.t0, t, false)
			WeaponModels.place(gv, aim * viewPose(gp.item))
			shown[id] = true
			rightTarget = aim:PointToWorldSpace(viewPoint(gp.right))
			leftTarget = if gp.left then aim:PointToWorldSpace(viewPoint(gp.left)) else nil
		end
	end
	for id, gv in gearVisuals do
		gv.model.Parent = if shown[id] then model else nil
	end

	local extension = kickExtension(input, t)

	-- руки
	local rightShoulder = aim:PointToWorldSpace(Vector3.new(0.75, -0.45, 0.25))
	local leftShoulder = aim:PointToWorldSpace(Vector3.new(-0.75, -0.45, 0.25))
	local pole = aim:VectorToWorldSpace(Vector3.new(0, -1, 0.3))
	ArmIK.solve(arms[1], rightShoulder, rightTarget, aim:VectorToWorldSpace(Vector3.new(1, -1, 0)) + pole)
	if leftTarget then
		ArmIK.solve(arms[2], leftShoulder, leftTarget, aim:VectorToWorldSpace(Vector3.new(-1, -1, 0)) + pole)
	else
		-- свободная рука висит; при пинке уходит в сторону для равновесия (и не закрывает ногу)
		local rest = Vector3.new(-0.7, -1.6, -0.5):Lerp(Vector3.new(-1.5, -1.0, -0.9), extension)
		ArmIK.solve(arms[2], leftShoulder, aim:PointToWorldSpace(rest), aim:VectorToWorldSpace(Vector3.new(-1, -1, 0)))
	end

	-- пинок: своя нога видна снизу
	placeLeg(model, camCF, yaw, extension)
end

-- Остановка своего удара в момент попадания (hit-stop) и лёгкий толчок камеры.
function ViewModel.hitStop(duration: number)
	local a = anim
	if a then
		PoseAnimator.hitStop(a, duration)
		kick = math.max(kick, duration * 12)
	end
end

function ViewModel.start()
	player.CharacterRemoving:Connect(clear)
	player.CharacterAdded:Connect(function()
		armRetries = 0
	end)
	-- аватар (рубашка, руки) догружается позже персонажа: пересобрать руки
	player.CharacterAppearanceLoaded:Connect(clear)
	RunService:BindToRenderStep("BC_ViewModel", Enum.RenderPriority.Camera.Value + 1, step)
end

return ViewModel
