-- Руки от первого лица (как в Grace и шутерах): две блочные руки (предплечье + кулак) живут
-- у камеры, а не в теле персонажа, поэтому их положение в кадре полностью под контролем.
-- Настоящие руки персонажа от первого лица спрятаны (Camera.luau), ноги видны как раньше.
--   бег        кулаки по очереди поднимаются из нижних углов к центру, в такт шагам (Pose.phase),
--              на скорости чаще; локоть «за кадром», предплечье идёт по диагонали вперёд
--   прыжок     обе руки вверх-вперёд; приземление: короткий провал рук вниз
--   скольжение правая рука в сторону для равновесия, левая у пола (за кадром)
--   стена      рука со стороны стены тянется к ней
--   удар       правый кулак выбрасывается в центр экрана (тайминг как у Pose.PUNCH_HIT)
--   рывок      руки отведены назад (уходят из кадра)
-- Рукав: копия предплечья персонажа + его Shirt (Humanoid в модели надевает рубашку на копию),
-- кулак: копия кисти. Если копировать нечего (R6), простые блоки цвета тела.
-- Положение задаётся в осях камеры: X вправо, Y вверх, -Z вперёд. W = запястье, D = направление
-- предплечья от локтя к запястью.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Pose = require(script.Parent.Pose)
local WallRun = require(script.Parent.WallRun)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Viewmodel = {}

local player = Players.LocalPlayer

-- размеры (stud): толщина рукава, длина предплечья, кулак. Подкрутить, если руки велики/малы
local ARM_T = 0.22
local ARM_LEN = 0.95
local FIST = 0.26

type Arm = { sleeve: BasePart, fist: BasePart, w: Vector3, d: Vector3 }

local model: Model? = nil
local builtFor: Model? = nil
local arms: { [number]: Arm } = {} -- [1] = правая, [-1] = левая

local landDip = 0
local wasAir = false
local lastVy = 0
local lastLook: Vector3? = nil
local swayX, swayY = 0, 0

local function strip(p: BasePart)
	for _, d in p:GetDescendants() do
		if
			d:IsA("JointInstance")
			or d:IsA("Constraint")
			or d:IsA("AnimationConstraint")
			or d:IsA("Attachment")
			or d:IsA("WrapTarget")
			or d:IsA("WrapLayer")
		then
			d:Destroy()
		end
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.LocalTransparencyModifier = 0
	p.Transparency = 0
end

local function box(name: string, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function build(c: Model)
	if model then
		model:Destroy()
	end
	builtFor = c
	table.clear(arms)
	local m = Instance.new("Model")
	m.Name = "TR_Arms"
	-- Humanoid нужен, чтобы рубашка персонажа легла на копии рукавов
	local hum = Instance.new("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.RequiresNeck = false
	hum.EvaluateStateMachine = false
	hum.RigType = Enum.HumanoidRigType.R15 -- без этого рубашка ляжет только на руки R6
	hum.Parent = m
	local shirt = c:FindFirstChildOfClass("Shirt")
	if shirt then
		shirt:Clone().Parent = m
	end
	local bc = c:FindFirstChildOfClass("BodyColors")
	for s, side in { [1] = "Right", [-1] = "Left" } do
		local srcArm = c:FindFirstChild(side .. "LowerArm") :: BasePart?
		local srcHand = c:FindFirstChild(side .. "Hand") :: BasePart?
		local sleeve: BasePart
		local fist: BasePart
		if srcArm and srcHand then
			sleeve = srcArm:Clone()
			fist = srcHand:Clone()
		else
			local skin = if bc then bc.RightArmColor3 else Color3.fromRGB(240, 200, 160)
			local cloth = if bc then bc.TorsoColor3 else Color3.fromRGB(60, 120, 220)
			sleeve = box(side .. "LowerArm", cloth)
			fist = box(side .. "Hand", skin)
		end
		strip(sleeve)
		strip(fist)
		sleeve.Size = Vector3.new(ARM_T, ARM_LEN, ARM_T)
		fist.Size = Vector3.new(FIST, FIST * 0.95, FIST)
		sleeve.Parent = m
		fist.Parent = m
		arms[s] = { sleeve = sleeve, fist = fist, w = Vector3.new(s, -2, -1), d = Vector3.new(0, 1, -1).Unit }
	end
	m.Parent = workspace.CurrentCamera
	model = m
end

local function hide()
	if model and model.Parent then
		model.Parent = nil
	end
end

---------------------------------------------------------------- позы (W, D в осях камеры)

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

-- бег: a = 0 кулак у бедра (за кадром), 1 кулак впереди у груди
local function runPose(s: number, a: number, k: number): (Vector3, Vector3)
	a = a * a * (3 - 2 * a) -- мягко в крайних точках
	local back = v(s * 1.0, -1.5, -1.1)
	local front = v(s * (0.78 - 0.06 * k), -0.74 + 0.05 * k, -1.65)
	local w = back:Lerp(front, a) + v(0, 0.1 * math.sin(math.pi * a), 0)
	local dBack = v(-s * 0.12, 0.3, -0.95)
	local dFront = v(-s * 0.32, 0.55, -0.78)
	return w, dBack:Lerp(dFront, a).Unit
end

local function airPose(s: number): (Vector3, Vector3)
	return v(s * 0.92, -0.42, -1.75), v(-s * 0.15, 0.7, -0.7).Unit
end

local function slidePose(s: number): (Vector3, Vector3)
	if s > 0 then
		-- правая в сторону и чуть вперёд, для равновесия
		return v(1.15, -0.6, -1.45), v(0.7, 0.15, -0.7).Unit
	end
	return v(-1.25, -1.6, -0.7), v(-0.4, -0.5, -0.75).Unit
end

local function wallPose(s: number, side: number, ph: number): (Vector3, Vector3)
	if s == side then
		-- ладонь к стене: рука уходит в сторону стены, вперёд и вверх
		return v(s * 1.3, 0.12, -1.35), v(s * 0.85, 0.35, -0.4).Unit
	end
	return runPose(s, 0.35 + 0.25 * math.sin(ph), 0)
end

-- удар правой: замах у плеча, выброс в центр экрана, задержка, возврат (как Pose.punchPose)
local function punchWeight(t: number): (number, number)
	if t < 0 then
		return 0, 0
	elseif t < 0.07 then
		return t / 0.07, 0
	elseif t < Pose.PUNCH_HIT then
		return 1, 1 - (1 - (t - 0.07) / (Pose.PUNCH_HIT - 0.07)) ^ 3
	elseif t < 0.25 then
		return 1, 1
	elseif t < 0.42 then
		return 1 - (t - 0.25) / 0.17, 1
	end
	return 0, 0
end

local function punchPose(s: number, ext: number): (Vector3, Vector3)
	if s > 0 then
		local w = v(0.75, -0.95, -1.0):Lerp(v(0.1, -0.22, -1.95), ext)
		local d = v(-0.2, 0.9, -0.4):Lerp(v(-0.1, 0.12, -1), ext).Unit
		return w, d
	end
	return v(-1.0, -1.5, -0.9), v(0.1, 0.4, -0.9).Unit
end

local function backPose(s: number): (Vector3, Vector3)
	return v(s * 1.2, -1.75, -0.6), v(s * 0.2, -0.6, 0.75).Unit
end

local function readyPose(s: number, t: number): (Vector3, Vector3)
	return v(s * 0.8, -0.95 + 0.03 * math.sin(t * 1.7), -1.6), v(-s * 0.3, 0.6, -0.74).Unit
end

---------------------------------------------------------------- кадр

local function place(arm: Arm, cam: CFrame)
	local d = arm.d
	local x = d:Cross(Vector3.new(0, 0, 1))
	if x.Magnitude < 1e-3 then
		x = Vector3.new(1, 0, 0)
	end
	x = x.Unit
	local z = x:Cross(d).Unit
	local wrist = arm.w
	local sleeveCf = CFrame.fromMatrix(wrist - d * (ARM_LEN / 2), x, d, z)
	local fistCf = CFrame.fromMatrix(wrist + d * (FIST * 0.45), x, d, z)
	arm.sleeve.CFrame = cam * sleeveCf
	arm.fist.CFrame = cam * fistCf
end

local function step(dt: number)
	dt = math.min(dt, 0.05)
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not c or not h or not root or not State.onTrack() or player.CameraMode ~= Enum.CameraMode.LockFirstPerson then
		hide()
		lastLook = nil
		return
	end
	if builtFor ~= c or not model then
		build(c)
	end
	local m = model :: Model
	if m.Parent ~= workspace.CurrentCamera then
		m.Parent = workspace.CurrentCamera
	end
	local cam = workspace.CurrentCamera.CFrame
	local now = os.clock()

	-- приземление: руки проваливаются вниз и возвращаются
	local vy = root.AssemblyLinearVelocity.Y
	local air = h.FloorMaterial == Enum.Material.Air
	if wasAir and not air and lastVy < -8 then
		landDip = -math.clamp(0.18 + (-lastVy - 8) / 90, 0.18, 0.5)
	end
	wasAir = air
	lastVy = vy
	landDip += (0 - landDip) * math.min(1, dt * 9)

	-- руки чуть отстают от поворота камеры
	local look = cam.LookVector
	if lastLook then
		local dYaw = math.atan2(-look.X, -look.Z) - math.atan2(-lastLook.X, -lastLook.Z)
		if dYaw > math.pi then
			dYaw -= 2 * math.pi
		elseif dYaw < -math.pi then
			dYaw += 2 * math.pi
		end
		local dPitch = math.asin(math.clamp(look.Y, -1, 1)) - math.asin(math.clamp(lastLook.Y, -1, 1))
		swayX = math.clamp(swayX + dYaw * 0.9, -0.25, 0.25)
		swayY = math.clamp(swayY - dPitch * 0.9, -0.2, 0.2)
	end
	lastLook = look
	swayX += (0 - swayX) * math.min(1, dt * 8)
	swayY += (0 - swayY) * math.min(1, dt * 8)

	local speed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
	local k = math.clamp((speed - Config.Move.BaseSpeed) / 40, 0, 1)
	local running = State.running()
	local stunned = State.stunned()
	local sliding = State.sliding()
	local wall = WallRun.poseWeight()
	local wallSide = WallRun.side()
	local surging = (player:GetAttribute("TR_SurgeUntil") or 0) > workspace:GetServerTimeNow()
	local dashing = now < State.dashUntil
	local pw, ext = punchWeight(now - State.punchAt)

	for s, arm in arms do
		local w, d
		if not running then
			w, d = readyPose(s, now)
		elseif stunned then
			-- оглушило: руки разлетаются вверх
			w, d = v(s * 0.8, -0.1 + 0.08 * math.sin(now * 18 + s), -1.4), v(s * 0.3, 0.9, -0.3).Unit
		elseif sliding then
			w, d = slidePose(s)
		elseif dashing or surging then
			w, d = backPose(s)
		elseif air then
			w, d = airPose(s)
		else
			local lp = Pose.phase + (if s > 0 then 0 else math.pi)
			w, d = runPose(s, (1 - math.sin(lp)) / 2, k)
		end
		if wall > 0.01 then
			local ww, wd = wallPose(s, wallSide, now * 11)
			w, d = w:Lerp(ww, wall), d:Lerp(wd, wall).Unit
		end
		if pw > 0.001 then
			local pw2, pd = punchPose(s, ext)
			w, d = w:Lerp(pw2, pw), d:Lerp(pd, pw).Unit
		end
		w += v(swayX, swayY + landDip, 0)
		-- удар не сглаживаем (должен быть резким), остальное плавно
		local rate = if pw > 0.5 then 60 else 16
		local a = math.min(1, dt * rate)
		arm.w = arm.w:Lerp(w, a)
		arm.d = arm.d:Lerp(d, a).Unit
		place(arm, cam)
	end
end

-- где сейчас правый кулак (для ветра от удара), nil если рук нет
function Viewmodel.fistPosition(): Vector3?
	local a = arms[1]
	if a and model and model.Parent then
		return a.fist.Position
	end
	return nil
end

function Viewmodel.start()
	-- после камеры и всех её эффектов (WallRun +1, CameraFx +2), чтобы руки шли с финальной камерой
	RunService:BindToRenderStep("TR_Viewmodel", Enum.RenderPriority.Camera.Value + 5, step)
	player.CharacterAppearanceLoaded:Connect(function(c)
		if builtFor == c then
			builtFor = nil -- внешность догрузилась: пересобрать руки с рубашкой
		end
	end)
end

return Viewmodel
