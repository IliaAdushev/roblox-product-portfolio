--!strict
-- Процедурная анимация бойцов на каждом клиенте.
-- Оружие: локальная модель (не реплицируется), ставится каждый кадр по Shared/Combat/Swing,
-- то есть ровно туда, где сервер считает трассеры. Руки тянутся к рукояти через IKControl.
-- Пинок: правая нога через IK. Свой персонаж рисуется от первого лица: видны руки и тело, голова скрыта.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared.Config.Combat)
local State = require(Shared.Combat.State)
local Swing = require(Shared.Combat.Swing)
local WeaponModels = require(Shared.WeaponModels)
local Weapons = require(Shared.Config.Weapons)

local CameraController = require(script.Parent.CameraController)
local LocalState = require(script.Parent.LocalState)

local RigAnimator = {}

-- Поворот кисти относительно хвата: рукоять проходит сквозь кулак (-Z кисти вдоль клинка),
-- предплечье идёт от кисти к телу (+Y кисти = +Z оружия). Подбирается в Studio.
RigAnimator.HandRotation = CFrame.Angles(math.rad(90), 0, 0)
RigAnimator.HandOffset = CFrame.new(0, 0, 0)

type Rig = {
	model: Model,
	root: BasePart,
	humanoid: Humanoid,
	weaponId: string,
	weapon: Model?,
	handR: Attachment?,
	handL: Attachment?,
	ikR: IKControl?,
	ikL: IKControl?,
	ikFoot: IKControl?,
	footTarget: Attachment?,
	lastPhase: string,
	lastT0: number,
	lastSeq: number,
	fromPose: CFrame,
	pose: CFrame,
	isLocal: boolean,
	folder: Folder,
}

local rigs: { [Model]: Rig } = {}
local player = Players.LocalPlayer
local fxFolder: Folder

local function lerp(a: CFrame, b: CFrame, t: number): CFrame
	return a:Lerp(b, math.clamp(t, 0, 1))
end

local function makeIK(rig: Rig, name: string, chainRoot: string, endEffector: string, target: Instance): IKControl?
	local cr = rig.model:FindFirstChild(chainRoot)
	local ee = rig.model:FindFirstChild(endEffector)
	if not cr or not ee then
		return nil
	end
	local ik = Instance.new("IKControl")
	ik.Name = name
	ik.Type = Enum.IKControlType.Transform
	ik.ChainRoot = cr
	ik.EndEffector = ee
	ik.Target = target
	ik.SmoothTime = 0
	ik.Weight = 1
	ik.Priority = 1
	ik.Parent = rig.humanoid
	return ik
end

local function destroyWeapon(rig: Rig)
	if rig.weapon then
		rig.weapon:Destroy()
		rig.weapon = nil
	end
	for _, ik in { rig.ikR, rig.ikL } do
		if ik then
			ik:Destroy()
		end
	end
	rig.ikR = nil
	rig.ikL = nil
	rig.handR = nil
	rig.handL = nil
end

local function equip(rig: Rig, id: string)
	destroyWeapon(rig)
	rig.weaponId = id
	local m = WeaponModels.build(id)
	m.Name = rig.model.Name .. "_" .. id
	local handle = m.PrimaryPart :: BasePart
	local gr = handle:FindFirstChild("GripR") :: Attachment?
	local gl = handle:FindFirstChild("GripL") :: Attachment?
	-- цели для кистей с нужным поворотом
	local hr = Instance.new("Attachment")
	hr.Name = "HandR"
	hr.CFrame = (if gr then gr.CFrame else CFrame.new()) * RigAnimator.HandOffset * RigAnimator.HandRotation
	hr.Parent = handle
	rig.handR = hr
	if gl then
		local hl = Instance.new("Attachment")
		hl.Name = "HandL"
		hl.CFrame = gl.CFrame * RigAnimator.HandOffset * RigAnimator.HandRotation
		hl.Parent = handle
		rig.handL = hl
	elseif id == "Fists" then
		local hl = Instance.new("Attachment")
		hl.Name = "HandL"
		hl.CFrame = CFrame.new(-0.95, -0.15, 0.3) * RigAnimator.HandRotation
		hl.Parent = handle
		rig.handL = hl
	end
	m.Parent = rig.folder
	rig.weapon = m
	rig.ikR = makeIK(rig, "F_IK_R", "RightUpperArm", "RightHand", hr)
	if rig.handL then
		rig.ikL = makeIK(rig, "F_IK_L", "LeftUpperArm", "LeftHand", rig.handL)
	end
end

local function addRig(model: Model)
	if rigs[model] then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = model:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid or not model.Parent then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Rig_" .. model.Name
	folder.Parent = fxFolder
	local rig: Rig = {
		model = model,
		root = root,
		humanoid = humanoid,
		weaponId = "",
		weapon = nil,
		handR = nil,
		handL = nil,
		ikR = nil,
		ikL = nil,
		ikFoot = nil,
		footTarget = nil,
		lastPhase = "Idle",
		lastT0 = 0,
		lastSeq = 0,
		fromPose = CFrame.new(),
		pose = CFrame.new(),
		isLocal = model == player.Character,
		folder = folder,
	}
	-- нога для пинка
	local ft = Instance.new("Attachment")
	ft.Name = "F_FootTarget"
	ft.Parent = workspace.Terrain
	rig.footTarget = ft
	rig.ikFoot = makeIK(rig, "F_IK_Foot", "RightUpperLeg", "RightFoot", ft)
	if rig.ikFoot then
		(rig.ikFoot :: IKControl).Type = Enum.IKControlType.Position;
		(rig.ikFoot :: IKControl).Weight = 0
	end
	rigs[model] = rig
end

local function removeRig(model: Model)
	local rig = rigs[model]
	if not rig then
		return
	end
	destroyWeapon(rig)
	if rig.ikFoot then
		rig.ikFoot:Destroy()
	end
	if rig.footTarget then
		rig.footTarget:Destroy()
	end
	rig.folder:Destroy()
	rigs[model] = nil
end

-- Поза оружия в пространстве взгляда для текущего состояния.
local function computePose(rig: Rig, snap: State.Snapshot, n: number): CFrame?
	local def = Weapons[snap.weapon] or Weapons.Fists
	local e = n - snap.t0
	local phase = snap.phase
	local idle = Swing.idle(def)
	if phase == "Idle" then
		-- плавно вернуться в стойку
		return lerp(rig.pose, idle, 0.25)
	elseif phase == "Windup" then
		local cocked = Swing.cocked(def, snap.kind, snap.angle)
		local a = if snap.dur > 0 then e / snap.dur else 1
		return lerp(rig.fromPose, cocked, Swing.easeOut(a * 1.15))
	elseif phase == "Release" then
		local a = if snap.dur > 0 then e / snap.dur else 1
		return Swing.release(def, snap.kind, snap.angle, a)
	elseif phase == "Recovery" or phase == "Feint" or phase == "ParryRecovery" then
		local a = if snap.dur > 0 then e / snap.dur else 1
		return lerp(rig.fromPose, idle, Swing.easeInOut(a))
	elseif phase == "Parry" then
		return lerp(rig.fromPose, Swing.parry(def, snap.incoming), e / 0.07)
	elseif phase == "Stun" then
		-- отскок: оружие откидывает назад, потом возврат в стойку
		local a = if snap.dur > 0 then e / snap.dur else 1
		local knocked = rig.fromPose * CFrame.new(0, -0.2, 0.5) * CFrame.Angles(math.rad(25), 0, 0)
		if a < 0.3 then
			return lerp(rig.fromPose, knocked, a / 0.3)
		end
		return lerp(knocked, idle, Swing.easeInOut((a - 0.3) / 0.7))
	elseif phase == "Kick" then
		return lerp(rig.pose, idle * CFrame.new(0, 0.25, 0.35), 0.3)
	end
	return nil
end

local function kickFoot(rig: Rig, snap: State.Snapshot, n: number)
	local ik = rig.ikFoot
	local ft = rig.footTarget
	if not ik or not ft then
		return
	end
	if snap.phase ~= "Kick" then
		ik.Weight = 0
		return
	end
	local e = n - snap.t0
	local w = CombatConfig.KickWindup
	local r = CombatConfig.KickRelease
	local cf = rig.root.CFrame
	local back = cf * Vector3.new(0.5, -1.4, 0.6)
	local front = cf * Vector3.new(0.4, -0.4, -2.6)
	local pos: Vector3
	local weight: number
	if e < w then
		pos = back
		weight = math.clamp(e / w, 0, 1) * 0.6
	elseif e < w + r then
		pos = back:Lerp(front, Swing.easeOut((e - w) / r))
		weight = 1
	else
		local rec = CombatConfig.KickRecovery
		local a = math.clamp((e - w - r) / rec, 0, 1)
		pos = front
		weight = 1 - a
	end
	ft.WorldPosition = pos
	ik.Weight = weight
end

-- Прозрачность своего тела от первого лица: голову и шлем скрыть, руки и тело показать.
local ARM_PARTS = {
	RightLowerArm = true,
	LeftLowerArm = true,
	RightHand = true,
	LeftHand = true,
}

local function firstPersonVisibility(rig: Rig)
	local hideHead = not CameraController.thirdPerson
	local camPos = workspace.CurrentCamera.CFrame.Position
	for _, d in rig.model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			local p = d.Parent
			local isHead = d.Name == "Head"
				or (p ~= nil and p.Name == "Head")
				or d:GetAttribute("BodyPart") == "Head"
				or d:FindFirstAncestorOfClass("Accessory") ~= nil
			-- плечи от первого лица закрывают пол-экрана: видны только предплечья и кисти (как в Mordhau)
			local bodyPart = (d:GetAttribute("BodyPart") or d.Name) :: string
			local isUpperArm = bodyPart == "RightUpperArm" or bodyPart == "LeftUpperArm"
			local hide = hideHead and (isHead or isUpperArm)
			local value = if hide then 1 else 0
			-- предплечья и кисти рядом с камерой плавно исчезают, иначе закрывают экран на замахе
			if hideHead and not hide and d:IsA("BasePart") and ARM_PARTS[bodyPart] then
				local dist = (d.Position - camPos).Magnitude
				value = 1 - math.clamp((dist - 1.0) / 0.7, 0, 1)
			end
			local inst: any = d
			inst.LocalTransparencyModifier = value
		end
	end
end

local function step(_dt: number)
	local now = workspace:GetServerTimeNow()
	local me = player.Character
	for model, rig in rigs do
		if not model.Parent then
			removeRig(model)
			continue
		end
		rig.isLocal = model == me
		local snap = LocalState.snapshot(model)
		local n = now
		-- Studio: атрибут F_DevFreeze (секунды от начала фазы) замораживает позу для скриншотов
		local freeze = model:GetAttribute("F_DevFreeze")
		if type(freeze) == "number" and RunService:IsStudio() then
			n = snap.t0 + freeze
		end
		if snap.phase == "Dead" or rig.humanoid.Health <= 0 then
			if rig.weapon then
				destroyWeapon(rig)
			end
			if rig.ikFoot then
				rig.ikFoot.Weight = 0
			end
			continue
		end
		if snap.weapon ~= rig.weaponId or not rig.weapon then
			equip(rig, snap.weapon)
		end
		-- смена фазы: запомнить, откуда начинать плавный переход
		if snap.phase ~= rig.lastPhase or snap.t0 ~= rig.lastT0 or snap.seq ~= rig.lastSeq then
			rig.fromPose = rig.pose
			rig.lastPhase = snap.phase
			rig.lastT0 = snap.t0
			rig.lastSeq = snap.seq
		end
		local pose = computePose(rig, snap, n) or Swing.idle(Weapons[snap.weapon] or Weapons.Fists)
		rig.pose = pose
		-- пространство взгляда: свой персонаж по камере, чужие по повороту тела и атрибуту наклона
		local yaw, pitch
		if rig.isLocal then
			yaw = CameraController.yaw
			pitch = CameraController.pitch
		else
			yaw = Swing.yawOf(rig.root.CFrame.LookVector)
			pitch = snap.pitch
		end
		local aim = Swing.aimFrame(rig.root.Position, yaw, pitch, snap.kind)
		if rig.weapon then
			rig.weapon:PivotTo(aim * pose)
		end
		kickFoot(rig, snap, n)
		if rig.isLocal then
			firstPersonVisibility(rig)
		end
	end
end

function RigAnimator.start()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "F_LocalRigs"
	fxFolder.Parent = workspace
	for _, m in CollectionService:GetTagged(State.Tag) do
		if m:IsA("Model") then
			task.spawn(addRig, m)
		end
	end
	CollectionService:GetInstanceAddedSignal(State.Tag):Connect(function(m)
		if m:IsA("Model") then
			addRig(m)
		end
	end)
	CollectionService:GetInstanceRemovedSignal(State.Tag):Connect(function(m)
		if m:IsA("Model") then
			removeRig(m)
		end
	end)
	RunService:BindToRenderStep("FeudalRigs", Enum.RenderPriority.Camera.Value + 2, step)
end

-- Для эффектов: текущая мировая поза оружия бойца.
function RigAnimator.weaponOf(model: Model): Model?
	local rig = rigs[model]
	return rig and rig.weapon
end

return RigAnimator
