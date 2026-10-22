--!strict
-- Своя камера от первого лица (как в Mordhau): мышь крутит взгляд, тело поворачивается за ним.
-- Во время удара (release) скорость поворота ограничена turn cap оружия.
-- V: вид от третьего лица из-за плеча. После смерти камера смотрит на тело.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controls = require(Shared.Config.Controls)
local Swing = require(Shared.Combat.Swing)
local Weapons = require(Shared.Config.Weapons)

local LocalState = require(script.Parent.LocalState)

local CameraController = {}

CameraController.yaw = 0
CameraController.pitch = 0
CameraController.thirdPerson = false
CameraController.locked = true -- мышь захвачена (меню открывает курсор)
CameraController.shake = 0
-- Камера чуть позади глаз (голова скрыта): руки и оружие не прилипают к экрану
CameraController.EyeBack = 0.45

local targetYaw = 0
local targetPitch = 0
local deathTime = 0

local camera = workspace.CurrentCamera
local player = Players.LocalPlayer

-- История движения мыши для угла удара: { t, dx, dy }
local history: { { t: number, dx: number, dy: number } } = {}

function CameraController.mouseDirection(): (number, number)
	local now = os.clock()
	local sx, sy = 0, 0
	for i = #history, 1, -1 do
		local h = history[i]
		if now - h.t > Controls.AngleWindow then
			break
		end
		sx += h.dx
		sy += h.dy
	end
	return sx, sy
end

function CameraController.look(): Vector3
	return (CFrame.Angles(0, CameraController.yaw, 0) * CFrame.Angles(CameraController.pitch, 0, 0)).LookVector
end

function CameraController.addShake(amount: number)
	CameraController.shake = math.min(1, CameraController.shake + amount)
end

local function onInput(input: InputObject, _processed: boolean)
	if input.UserInputType == Enum.UserInputType.MouseMovement and CameraController.locked then
		local d = input.Delta
		local sens = Controls.MouseSensitivity * (UserSettings():GetService("UserGameSettings").MouseSensitivity)
		targetYaw -= d.X * sens
		targetPitch = math.clamp(targetPitch - d.Y * sens, -math.rad(80), math.rad(80))
		table.insert(history, { t = os.clock(), dx = d.X, dy = d.Y })
		if #history > 64 then
			table.remove(history, 1)
		end
	end
end

local function step(dt: number)
	camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseBehavior = if CameraController.locked then Enum.MouseBehavior.LockCenter else Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = not CameraController.locked

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")

	-- turn cap во время своего удара
	local snap = if char then LocalState.snapshot(char) else nil
	if snap and snap.phase == "Release" then
		local def = Weapons[snap.weapon] or Weapons.Fists
		local atk = if snap.kind == "Stab" then def.stab else def.strike
		local maxX = math.rad(atk.turnCapX) * dt
		local maxY = math.rad(atk.turnCapY) * dt
		local dy = (targetYaw - CameraController.yaw + math.pi) % (2 * math.pi) - math.pi
		local stepX = math.clamp(dy, -maxX, maxX)
		CameraController.yaw += stepX
		targetYaw = CameraController.yaw + (dy - stepX) * 0.5 -- лишнее движение мыши частично теряется
		local stepY = math.clamp(targetPitch - CameraController.pitch, -maxY, maxY)
		CameraController.pitch += stepY
	else
		CameraController.yaw = targetYaw
		CameraController.pitch = targetPitch
	end

	-- камера для проверки из Studio: атрибут F_DevCam (CFrame) на игроке
	local devCam = player:GetAttribute("F_DevCam")
	if typeof(devCam) == "CFrame" then
		camera.CFrame = devCam
		if root and humanoid and humanoid.Health > 0 then
			humanoid.AutoRotate = false
			root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, CameraController.yaw, 0)
		end
		return
	end

	if not root or not humanoid then
		return
	end

	local dead = humanoid.Health <= 0
	if dead then
		if deathTime == 0 then
			deathTime = os.clock()
		end
		local head = char and char:FindFirstChild("Head") :: BasePart?
		local focus = if head then head.Position else root.Position
		local a = (os.clock() - deathTime) * 0.25 + CameraController.yaw
		local pos = focus + Vector3.new(math.sin(a) * 9, 5, math.cos(a) * 9)
		camera.CFrame = CFrame.lookAt(pos, focus)
		return
	end
	deathTime = 0

	-- тело поворачивается за взглядом
	humanoid.AutoRotate = false
	local yawRot = CFrame.Angles(0, CameraController.yaw, 0)
	root.CFrame = CFrame.new(root.Position) * yawRot

	local rot = yawRot * CFrame.Angles(CameraController.pitch, 0, 0)
	local crouch = char and char:GetAttribute("FCrouch") == true
	local eye = root.Position + Vector3.new(0, Swing.EyeHeight - (if crouch then 0.9 else 0), 0)
	-- лёгкая тряска при ударе
	local shake = CameraController.shake
	CameraController.shake = math.max(0, shake - dt * 4)
	local jitter = CFrame.Angles((math.random() - 0.5) * shake * 0.03, (math.random() - 0.5) * shake * 0.03, 0)

	if CameraController.thirdPerson then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { char :: Model }
		local offset = rot:VectorToWorldSpace(Vector3.new(1.8, 0.6, 7.5))
		local hit = workspace:Raycast(eye, offset, params)
		local pos = if hit then hit.Position - offset.Unit * 0.5 else eye + offset
		camera.CFrame = CFrame.new(pos) * rot * jitter
	else
		camera.CFrame = CFrame.new(eye - rot.LookVector * CameraController.EyeBack) * rot * jitter
	end
	camera.FieldOfView = 72
end

function CameraController.start()
	UserInputService.InputChanged:Connect(onInput)
	RunService:BindToRenderStep("FeudalCamera", Enum.RenderPriority.Camera.Value + 1, step)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Controls.ToggleView then
			CameraController.thirdPerson = not CameraController.thirdPerson
		end
	end)
	-- Studio: атрибут F_DevLook (Vector2: yaw, pitch в градусах) поворачивает взгляд (для автотестов)
	player:GetAttributeChangedSignal("F_DevLook"):Connect(function()
		local v = player:GetAttribute("F_DevLook")
		if typeof(v) == "Vector2" and RunService:IsStudio() then
			targetYaw = math.rad(v.X)
			targetPitch = math.rad(v.Y)
			CameraController.yaw = targetYaw
			CameraController.pitch = targetPitch
		end
	end)
	player.CharacterAdded:Connect(function(char)
		local root = char:WaitForChild("HumanoidRootPart") :: BasePart
		local look = root.CFrame.LookVector
		targetYaw = Swing.yawOf(look)
		targetPitch = 0
		CameraController.yaw = targetYaw
		CameraController.pitch = 0
	end)
end

return CameraController
