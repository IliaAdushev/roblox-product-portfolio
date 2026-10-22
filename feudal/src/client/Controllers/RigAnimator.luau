--!strict
-- Процедурная анимация бойцов на каждом клиенте.
-- Оружие: локальная модель (не реплицируется), ставится каждый кадр по Shared/Combat/Swing,
-- то есть ровно туда, где сервер считает трассеры. Руки тянутся к рукояти через IKControl.
-- Цели для кистей привязаны к телу (HumanoidRootPart), поэтому на бегу руки не отстают от оружия.
-- Корпус и голова поворачиваются за взглядом и заводятся в сторону удара (IK LookAt).
-- При ходьбе оружие покачивается, при беге опускается. Пинок: правая нога через IK.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared.Config.Combat)
local Movement = require(Shared.Config.Movement)
local State = require(Shared.Combat.State)
local Swing = require(Shared.Combat.Swing)
local WeaponModels = require(Shared.WeaponModels)
local Weapons = require(Shared.Config.Weapons)

local CameraController = require(script.Parent.CameraController)
local LocalState = require(script.Parent.LocalState)

local RigAnimator = {}

-- Поворот кисти относительно хвата: рукоять проходит сквозь кулак (-Z кисти вдоль клинка),
-- предплечье идёт от кисти к телу (+Y кисти = +Z оружия).
RigAnimator.HandRotation = CFrame.Angles(math.rad(90), 0, 0)

type Rig = {
	model: Model,
	root: BasePart,
	humanoid: Humanoid,
	weaponId: string,
	weapon: Model?,
	gripR: CFrame, -- хват относительно Handle
	gripL: CFrame?,
	targetR: Attachment, -- цели кистей, привязаны к телу
	targetL: Attachment,
	ikR: IKControl?,
	ikL: IKControl?,
	ikFoot: IKControl?,
	footTarget: Attachment,
	waist: ((CFrame) -> ())?,
	neck: ((CFrame) -> ())?,
	lastPhase: string,
	lastT0: number,
	lastSeq: number,
	fromPose: CFrame,
	pose: CFrame,
	twist: number,
	walkClock: number,
	isLocal: boolean,
	folder: Folder,
}

local rigs: { [Model]: Rig } = {}
local player = Players.LocalPlayer
local fxFolder: Folder

local function lerp(a: CFrame, b: CFrame, t: number): CFrame
	return a:Lerp(b, math.clamp(t, 0, 1))
end

local function makeIK(rig: Rig, name: string, chainRoot: string, endEffector: string, target: Instance, kind: Enum.IKControlType): IKControl?
	local cr = rig.model:FindFirstChild(chainRoot)
	local ee = rig.model:FindFirstChild(endEffector)
	if not cr or not ee then
		return nil
	end
	local ik = Instance.new("IKControl")
	ik.Name = name
	ik.Type = kind
	ik.ChainRoot = cr
	ik.EndEffector = ee
	ik.Target = target
	ik.SmoothTime = 0
	ik.Weight = 1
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
end

local function equip(rig: Rig, id: string)
	destroyWeapon(rig)
	rig.weaponId = id
	local m = WeaponModels.build(id)
	m.Name = rig.model.Name .. "_" .. id
	local handle = m.PrimaryPart :: BasePart
	local gr = handle:FindFirstChild("GripR") :: Attachment?
	local gl = handle:FindFirstChild("GripL") :: Attachment?
	rig.gripR = (if gr then gr.CFrame else CFrame.new()) * RigAnimator.HandRotation
	if gl then
		rig.gripL = gl.CFrame * RigAnimator.HandRotation
	elseif id == "Fists" then
		rig.gripL = CFrame.new(-0.95, -0.15, 0.3) * RigAnimator.HandRotation
	else
		rig.gripL = nil
	end
	m.Parent = rig.folder
	rig.weapon = m
	-- руки решаются после корпуса (больший Priority = позже)
	rig.ikR = makeIK(rig, "F_IK_R", "RightUpperArm", "RightHand", rig.targetR, Enum.IKControlType.Transform)
	if rig.ikR then
		(rig.ikR :: IKControl).Priority = 2
	end
	if rig.gripL then
		rig.ikL = makeIK(rig, "F_IK_L", "LeftUpperArm", "LeftHand", rig.targetL, Enum.IKControlType.Transform)
		if rig.ikL then
			(rig.ikL :: IKControl).Priority = 2
		end
	end
end

-- Функция, которая доворачивает сустав на rot поверх анимации. Работает и с Motor6D,
-- и с AnimationConstraint (новые аватары): меняем C0 или CFrame крепления, а не Transform.
local function jointRotator(model: Model, name: string): ((CFrame) -> ())?
	for _, d in model:GetDescendants() do
		if d.Name == name then
			if d:IsA("Motor6D") then
				local motor = d
				local base = motor.C0
				return function(rot: CFrame)
					motor.C0 = base * rot
				end
			elseif d:IsA("AnimationConstraint") and d.Attachment0 then
				local a0 = d.Attachment0 :: Attachment
				local base = a0.CFrame
				return function(rot: CFrame)
					a0.CFrame = base * rot
				end
			end
		end
	end
	return nil
end

local function addRig(model: Model)
	if rigs[model] then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = model:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid or not model.Parent or rigs[model] then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Rig_" .. model.Name
	folder.Parent = fxFolder
	local function att(name: string, parent: Instance): Attachment
		local a = Instance.new("Attachment")
		a.Name = name
		a.Parent = parent
		return a
	end
	local rig: Rig = {
		model = model,
		root = root,
		humanoid = humanoid,
		weaponId = "",
		weapon = nil,
		gripR = CFrame.new(),
		gripL = nil,
		targetR = att("F_HandR", root),
		targetL = att("F_HandL", root),
		ikR = nil,
		ikL = nil,
		ikFoot = nil,
		footTarget = att("F_FootTarget", workspace.Terrain),
		waist = nil,
		neck = nil,
		lastPhase = "Idle",
		lastT0 = 0,
		lastSeq = 0,
		fromPose = CFrame.new(),
		pose = CFrame.new(),
		twist = 0,
		walkClock = math.random() * 10,
		isLocal = model == player.Character,
		folder = folder,
	}
	rig.ikFoot = makeIK(rig, "F_IK_Foot", "RightUpperLeg", "RightFoot", rig.footTarget, Enum.IKControlType.Position)
	if rig.ikFoot then
		(rig.ikFoot :: IKControl).Weight = 0
	end
	-- корпус и голова: поворачиваем сами суставы (смещение C0 / крепления), анимации их не перезаписывают
	rig.waist = jointRotator(model, "Waist")
	rig.neck = jointRotator(model, "Neck")
	rigs[model] = rig
end

local function removeRig(model: Model)
	local rig = rigs[model]
	if not rig then
		return
	end
	destroyWeapon(rig)
	if rig.waist then
		(rig.waist :: (CFrame) -> ())(CFrame.identity)
	end
	if rig.neck then
		(rig.neck :: (CFrame) -> ())(CFrame.identity)
	end
	local list: { Instance? } = { rig.ikFoot, rig.footTarget, rig.targetR, rig.targetL }
	for _, inst in list do
		if inst then
			inst:Destroy()
		end
	end
	rig.folder:Destroy()
	rigs[model] = nil
end

-- Угол входящего удара для позы парирования (если сервер ещё не сказал): ближайший враг в замахе.
local function guessIncoming(rig: Rig): number?
	local best: number? = nil
	local bestDist = 10
	for _, m in CollectionService:GetTagged(State.Tag) do
		if m ~= rig.model and m:IsA("Model") then
			local phase = m:GetAttribute(State.Attr.Phase)
			if phase == "Windup" or phase == "Release" then
				local r = m:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r then
					local d = (r.Position - rig.root.Position).Magnitude
					if d < bestDist then
						bestDist = d
						local kind = m:GetAttribute(State.Attr.Kind)
						best = if kind == "Stab" then 25 else -((m:GetAttribute(State.Attr.Angle) or 0) :: number)
					end
				end
			end
		end
	end
	return best
end

-- Поза оружия в пространстве взгляда для текущего состояния.
local function computePose(rig: Rig, snap: State.Snapshot, n: number): CFrame?
	local def = Weapons[snap.weapon] or Weapons.Fists
	local e = n - snap.t0
	local phase = snap.phase
	local idle = Swing.idle(def)
	local a = if snap.dur > 0 then math.clamp(e / snap.dur, 0, 1) else 1
	if phase == "Idle" then
		return lerp(rig.pose, idle, 0.2)
	elseif phase == "Windup" then
		-- замах: быстро завести оружие и чуть "дотянуть" к концу (видно, что удар заряжен)
		local cocked = Swing.cocked(def, snap.kind, snap.angle)
		local pull = Swing.easeOut(math.min(1, a * 1.3))
		return lerp(rig.fromPose, cocked, pull)
	elseif phase == "Release" then
		return Swing.release(def, snap.kind, snap.angle, a)
	elseif phase == "Recovery" or phase == "Feint" or phase == "ParryRecovery" then
		return lerp(rig.fromPose, idle, Swing.easeInOut(a))
	elseif phase == "Parry" then
		local incoming = snap.incoming or guessIncoming(rig)
		return lerp(rig.fromPose, Swing.parry(def, incoming), e / 0.06)
	elseif phase == "Stun" then
		-- отскок: оружие откидывает назад, потом возврат в стойку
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

-- Поворот корпуса для текущей фазы.
local function computeTwist(snap: State.Snapshot, n: number): number
	local a = if snap.dur > 0 then math.clamp((n - snap.t0) / snap.dur, 0, 1) else 1
	if snap.phase == "Windup" or snap.phase == "Release" then
		return Swing.torsoTwist(snap.kind, snap.angle, snap.phase, a)
	end
	return 0
end

-- Покачивание оружия при ходьбе и опускание при беге (в пространстве взгляда).
local function walkSway(rig: Rig, dt: number, phase: string): CFrame
	local v = rig.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local speed = v.Magnitude
	if speed < 0.5 or rig.humanoid.FloorMaterial == Enum.Material.Air then
		return CFrame.identity
	end
	rig.walkClock += dt * (4 + speed * 0.45)
	local k = math.clamp(speed / Movement.Walk, 0, 1.6)
	if phase ~= "Idle" and phase ~= "Recovery" then
		k *= 0.3 -- во время удара почти не качается
	end
	local t = rig.walkClock
	local bob = CFrame.new(math.cos(t) * 0.035 * k, -math.abs(math.sin(t)) * 0.05 * k, 0)
		* CFrame.Angles(0, 0, math.cos(t) * 0.02 * k)
	if speed > Movement.Walk * 1.2 and phase == "Idle" then
		-- бег: оружие опущено и чуть отведено
		bob = CFrame.new(0.1, -0.25, 0.15) * CFrame.Angles(math.rad(-15), 0, math.rad(-8)) * bob
	end
	return bob
end

local function kickFoot(rig: Rig, snap: State.Snapshot, n: number)
	local ik = rig.ikFoot
	if not ik then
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
		local a = math.clamp((e - w - r) / CombatConfig.KickRecovery, 0, 1)
		pos = front
		weight = 1 - a
	end
	rig.footTarget.WorldPosition = pos
	ik.Weight = weight
end

-- ===== Руки от первого лица (viewmodel) =====
-- Тонкие перчатки и предплечья, как в Mordhau. Только у себя, только от первого лица.
local SLEEVE = Color3.fromRGB(122, 98, 70)
local GLOVE = Color3.fromRGB(62, 44, 30)
local GAUNTLET = Color3.fromRGB(150, 154, 162)

type ArmVM = { glove: BasePart, forearm: BasePart, cuff: BasePart }
local viewArms: { [string]: ArmVM } = {}
local viewFolder: Folder? = nil

local function vmPart(size: Vector3, color: Color3, material: Enum.Material, parent: Instance): BasePart
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function ensureViewArms(): { [string]: ArmVM }
	if viewFolder and viewFolder.Parent then
		return viewArms
	end
	local f = Instance.new("Folder")
	f.Name = "F_ViewArms"
	f.Parent = workspace.CurrentCamera
	viewFolder = f
	for _, side in { "R", "L" } do
		viewArms[side] = {
			glove = vmPart(Vector3.new(0.26, 0.24, 0.34), GLOVE, Enum.Material.Leather, f),
			forearm = vmPart(Vector3.new(0.2, 0.2, 0.8), SLEEVE, Enum.Material.Fabric, f),
			cuff = vmPart(Vector3.new(0.25, 0.25, 0.16), GLOVE, Enum.Material.Leather, f),
		}
	end
	return viewArms
end

local function hideViewArms()
	if viewFolder then
		for _, arm in viewArms do
			arm.glove.Transparency = 1
			arm.forearm.Transparency = 1
			arm.cuff.Transparency = 1
		end
	end
end

-- Поставить руку: кисть на хвате, предплечье тянется к плечу.
local function placeViewArm(arm: ArmVM, hand: CFrame, shoulder: Vector3, plate: boolean)
	arm.glove.Transparency = 0
	arm.forearm.Transparency = 0
	arm.cuff.Transparency = 0
	arm.glove.Color = if plate then GAUNTLET else GLOVE
	arm.glove.Material = if plate then Enum.Material.Metal else Enum.Material.Leather
	arm.cuff.Color = arm.glove.Color
	arm.cuff.Material = arm.glove.Material
	local pos = hand.Position
	local toShoulder = shoulder - pos
	if toShoulder.Magnitude < 0.1 then
		toShoulder = Vector3.new(0, -1, 0)
	end
	local dir = toShoulder.Unit
	arm.glove.CFrame = CFrame.lookAt(pos, pos - dir) * CFrame.new(0, 0, 0.05)
	arm.cuff.CFrame = CFrame.lookAt(pos + dir * 0.22, pos + dir)
	local len = math.min(0.8, toShoulder.Magnitude * 0.5)
	arm.forearm.Size = Vector3.new(0.2, 0.2, len)
	arm.forearm.CFrame = CFrame.lookAt(pos + dir * (0.24 + len / 2), pos + dir * 2)
end

local ARM_PARTS = {
	RightLowerArm = true,
	LeftLowerArm = true,
	RightHand = true,
	LeftHand = true,
}

-- Прозрачность своего тела от первого лица: голову, шлем и плечи скрыть,
-- предплечья и кисти рядом с камерой плавно убрать (иначе закрывают экран на замахе).
local function firstPersonVisibility(rig: Rig)
	local hideHead = not CameraController.thirdPerson
	for _, d in rig.model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			local p = d.Parent
			local isHead = d.Name == "Head"
				or (p ~= nil and p.Name == "Head")
				or d:GetAttribute("BodyPart") == "Head"
				or d:FindFirstAncestorOfClass("Accessory") ~= nil
			local bodyPart = (d:GetAttribute("BodyPart") or d.Name) :: string
			local isArm = bodyPart == "RightUpperArm" or bodyPart == "LeftUpperArm" or ARM_PARTS[bodyPart] == true
			-- от первого лица настоящие руки скрыты: вместо них тонкие руки-перчатки (viewmodel)
			local hide = hideHead and (isHead or isArm)
			local inst: any = d
			inst.LocalTransparencyModifier = if hide then 1 else 0
		end
	end
end

local function step(dt: number)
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
		-- свой вид от первого лица: замах доворачиваем в кадр (иначе клинок за плечом не виден)
		if rig.isLocal and not CameraController.thirdPerson then
			local w = 0
			local a = if snap.dur > 0 then math.clamp((n - snap.t0) / snap.dur, 0, 1) else 1
			if snap.phase == "Windup" then
				w = Swing.easeOut(a)
			elseif snap.phase == "Release" then
				w = 1 - math.clamp(a / 0.35, 0, 1)
			end
			if w > 0 then
				pose = Swing.firstPersonBias(snap.kind, snap.angle, pose, math.rad(75) * w)
			end
		end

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
		-- в release оружие строго по формуле (как у сервера), в остальное время с покачиванием
		local sway = if snap.phase == "Release" then CFrame.identity else walkSway(rig, dt, snap.phase)
		local world = aim * sway * pose
		if rig.weapon then
			rig.weapon:PivotTo(world)
		end
		-- цели для кистей в пространстве тела: IK решает их относительно текущего положения тела
		rig.targetR.WorldCFrame = world * rig.gripR
		if rig.gripL then
			rig.targetL.WorldCFrame = world * (rig.gripL :: CFrame)
		end

		-- корпус и голова: смотрят по взгляду, на ударе заводятся в сторону удара
		local twist = computeTwist(snap, n)
		rig.twist += (twist - rig.twist) * math.min(1, dt * 18)
		if rig.waist then
			(rig.waist :: (CFrame) -> ())(CFrame.Angles(pitch * 0.25, rig.twist, 0))
		end
		if rig.neck then
			(rig.neck :: (CFrame) -> ())(CFrame.Angles(pitch * 0.5, -rig.twist * 0.4, 0))
		end
		kickFoot(rig, snap, n)
		if rig.isLocal then
			firstPersonVisibility(rig)
			if CameraController.thirdPerson then
				hideViewArms()
			else
				local arms = ensureViewArms()
				local plate = ((model:GetAttribute(State.Attr.ArmorTorso) or 0) :: number) >= 3
				local shoulderR = (aim * CFrame.new(1.0, -0.8, 0.2)).Position
				local shoulderL = (aim * CFrame.new(-1.0, -0.8, 0.2)).Position
				placeViewArm(arms.R, rig.targetR.WorldCFrame, shoulderR, plate)
				if rig.gripL then
					placeViewArm(arms.L, rig.targetL.WorldCFrame, shoulderL, plate)
				else
					arms.L.glove.Transparency = 1
					arms.L.forearm.Transparency = 1
					arms.L.cuff.Transparency = 1
				end
			end
		end
	end
	if not me or not rigs[me] or (me:FindFirstChildOfClass("Humanoid") and (me:FindFirstChildOfClass("Humanoid") :: Humanoid).Health <= 0) then
		hideViewArms()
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

-- Для эффектов: модель оружия бойца.
function RigAnimator.weaponOf(model: Model): Model?
	local rig = rigs[model]
	return rig and rig.weapon
end

return RigAnimator
