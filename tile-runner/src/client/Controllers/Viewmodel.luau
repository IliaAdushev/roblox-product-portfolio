-- Руки от первого лица (как в Grace и шутерах): две блочные руки (рукав + кулак) живут
-- у камеры, а не в теле персонажа, поэтому их положение в кадре полностью под контролем.
-- Настоящие руки персонажа от первого лица спрятаны (Camera.luau), ноги видны как раньше.
--   бег        кулаки по очереди поднимаются из нижних углов, в такт шагам (Pose.phase)
--   прыжок     обе руки вверх-вперёд; приземление: короткий провал рук вниз
--   скольжение правая рука в сторону для равновесия, левая у пола (за кадром)
--   стена      рука со стороны стены тянется к ней
--   удар       правый кулак выбрасывается к центру (тайминг как у Pose.PUNCH_HIT)
--   рывок      руки отведены назад (уходят из кадра)
-- Пропорции как в Grace (задача 26.11): толстое квадратное предплечье (~22% высоты экрана у кисти),
-- видна короткая часть, рука ВСЕГДА выходит из нижнего угла (локоть за кадром, ближе к камере,
-- поэтому край рукава у угла крупный) и идёт по диагонали ~40°. Кулак крупнее рукава и тёмный
-- (перчатка), чтобы читался. Рукав: копия предплечья персонажа + его Shirt (Humanoid R15 в
-- модели надевает рубашку на копию); если копировать нечего (R6), блок цвета торса.
-- Положение задаётся в долях экрана (NDC: x от -1 слева до 1 справа, y от -1 снизу до 1 сверху)
-- и глубине d (stud от камеры), поэтому на ПК и телефоне рука на том же месте экрана при любом FOV.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Pose = require(script.Parent.Pose)
local WallRun = require(script.Parent.WallRun)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Viewmodel = {}

local player = Players.LocalPlayer

-- Подкрутить: толщина рукава у кисти в долях высоты экрана, кулак во сколько раз толще рукава,
-- цвет перчатки, где локоть относительно кисти (в долях экрана) и как близко он к камере
local ARM_H = 0.2
local FIST_K = 1.1
local GLOVE = Color3.fromRGB(70, 72, 84)
local ELBOW_DX, ELBOW_DY = 0.62, -0.95
local ELBOW_D = 0.72 -- глубина локтя = глубина кисти × это (меньше = край рукава у угла крупнее)

type Arm = { sleeve: BasePart, fist: BasePart, w: Vector3 } -- w = (ndcX, ndcY, глубина) кисти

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
		local sleeve: BasePart
		if srcArm then
			sleeve = srcArm:Clone()
		else
			sleeve = box(side .. "LowerArm", if bc then bc.TorsoColor3 else Color3.fromRGB(60, 120, 220))
		end
		strip(sleeve)
		local fist = box(side .. "Fist", GLOVE)
		strip(fist)
		sleeve.Parent = m
		fist.Parent = m
		arms[s] = { sleeve = sleeve, fist = fist, w = Vector3.new(s * 0.7, -1.6, 1.6) }
	end
	m.Parent = workspace.CurrentCamera
	model = m
end

local function hide()
	if model and model.Parent then
		model.Parent = nil
	end
end

---------------------------------------------------------------- позы: кисть (ndcX, ndcY, глубина)
-- для правой руки (s = 1); левая зеркально по X

local function v(x: number, y: number, d: number): Vector3
	return Vector3.new(x, y, d)
end

-- бег: a = 0 кулак у бедра (за кадром снизу), 1 кулак впереди (~63% ширины, ~70% высоты сверху)
local function runPose(s: number, a: number, k: number): Vector3
	a = a * a * (3 - 2 * a) -- мягко в крайних точках
	local back = v(s * 0.62, -1.35, 1.5)
	local front = v(s * (0.27 - 0.03 * k), -0.4 + 0.03 * k, 1.65)
	return back:Lerp(front, a) + v(0, 0.06 * math.sin(math.pi * a), 0)
end

local function airPose(s: number): Vector3
	return v(s * 0.56, -0.36, 1.8)
end

local function slidePose(s: number): Vector3
	if s > 0 then
		return v(0.62, -0.42, 1.7) -- правая в сторону для равновесия
	end
	return v(-0.9, -1.6, 1.4)
end

local function wallPose(s: number, side: number, ph: number): Vector3
	if s == side then
		return v(s * 0.78, -0.05, 1.7) -- рука к стене: в сторону и вверх
	end
	return runPose(s, 0.3 + 0.2 * math.sin(ph), 0)
end

-- удар правой: замах у плеча, выброс к центру, задержка, возврат (как Pose.punchPose)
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

local function punchPose(s: number, ext: number): Vector3
	if s > 0 then
		-- рука всё равно идёт из правого нижнего угла, кулак до ~57% ширины
		return v(0.6, -0.85, 1.4):Lerp(v(0.14, -0.22, 2.0), ext)
	end
	return v(-0.8, -1.5, 1.4)
end

local function backPose(s: number): Vector3
	return v(s * 0.95, -1.7, 1.3)
end

local function readyPose(s: number, t: number): Vector3
	return v(s * 0.42, -0.62 + 0.02 * math.sin(t * 1.7), 1.6)
end

---------------------------------------------------------------- кадр

-- точка в осях камеры по доле экрана и глубине
local function toCam(n: Vector3, tanV: number, aspect: number): Vector3
	return Vector3.new(n.X * n.Z * tanV * aspect, n.Y * n.Z * tanV, -n.Z)
end

local function place(s: number, arm: Arm, cam: CFrame, tanV: number, aspect: number)
	local wn = arm.w
	local wrist = toCam(wn, tanV, aspect)
	-- локоть за нижним углом и ближе к камере: край рукава у угла выглядит крупным
	local en = Vector3.new(wn.X + s * ELBOW_DX, wn.Y + ELBOW_DY, wn.Z * ELBOW_D)
	local elbow = toCam(en, tanV, aspect)
	local dir = wrist - elbow
	local len = dir.Magnitude
	dir = dir.Unit
	-- толщина: доля высоты экрана на глубине кисти
	local t = ARM_H * 2 * wn.Z * tanV
	local up = -dir -- у предплечья Roblox верх (+Y) смотрит к локтю
	local x = up:Cross(Vector3.new(0, 0, 1))
	if x.Magnitude < 1e-3 then
		x = Vector3.new(1, 0, 0)
	end
	x = x.Unit
	local z = x:Cross(up).Unit
	arm.sleeve.Size = Vector3.new(t, len, t)
	arm.sleeve.CFrame = cam * CFrame.fromMatrix(elbow + dir * (len / 2), x, up, z)
	local f = t * FIST_K
	arm.fist.Size = Vector3.new(f, f * 0.95, f)
	arm.fist.CFrame = cam * CFrame.fromMatrix(wrist + dir * (f * 0.42), x, up, z)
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
	local camera = workspace.CurrentCamera
	if m.Parent ~= camera then
		m.Parent = camera
	end
	local cam = camera.CFrame
	local tanV = math.tan(math.rad(camera.FieldOfView) / 2)
	local vp = camera.ViewportSize
	local aspect = if vp.Y > 0 then vp.X / vp.Y else 16 / 9
	local now = os.clock()

	-- приземление: руки проваливаются вниз и возвращаются
	local vy = root.AssemblyLinearVelocity.Y
	local air = h.FloorMaterial == Enum.Material.Air
	if wasAir and not air and lastVy < -8 then
		landDip = -math.clamp(0.12 + (-lastVy - 8) / 160, 0.12, 0.3)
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
		swayX = math.clamp(swayX + dYaw * 0.6, -0.12, 0.12)
		swayY = math.clamp(swayY - dPitch * 0.6, -0.1, 0.1)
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
		local w
		if not running then
			w = readyPose(s, now)
		elseif stunned then
			w = v(s * 0.5, -0.1 + 0.05 * math.sin(now * 18 + s), 1.6) -- оглушило: руки вверх
		elseif sliding then
			w = slidePose(s)
		elseif dashing or surging then
			w = backPose(s)
		elseif air then
			w = airPose(s)
		else
			local lp = Pose.phase + (if s > 0 then 0 else math.pi)
			w = runPose(s, (1 - math.sin(lp)) / 2, k)
		end
		if wall > 0.01 then
			w = w:Lerp(wallPose(s, wallSide, now * 11), wall)
		end
		if pw > 0.001 then
			w = w:Lerp(punchPose(s, ext), pw)
		end
		w += v(swayX, swayY + landDip, 0)
		-- удар не сглаживаем (должен быть резким), остальное плавно
		local rate = if pw > 0.5 then 60 else 16
		arm.w = arm.w:Lerp(w, math.min(1, dt * rate))
		place(s, arm, cam, tanV, aspect)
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
