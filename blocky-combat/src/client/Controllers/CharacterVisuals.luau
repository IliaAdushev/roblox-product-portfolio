--!strict
-- Вид со стороны для всех бойцов, кроме себя: оружие в руках (руки тянутся к рукояти через IKControl),
-- красные глаза в окне парирования, табличка над манекенами (имя, стамина, состояние).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Attr = require(Shared.Combat.Attr)
local Types = require(Shared.Combat.Types)
local WeaponStats = require(Shared.Combat.WeaponStats)
local SwingPath = require(Shared.Combat.SwingPath)
local WeaponModels = require(Shared.WeaponModels)
local GearConfig = require(Shared.Config.Gear)
local CombatConfig = require(Shared.Config.Combat)

local Snapshot = require(script.Parent.Snapshot)
local PoseAnimator = require(script.Parent.PoseAnimator)
local GearPose = require(script.Parent.GearPose)
local Readiness = require(script.Parent.Readiness)
local UiStyle = require(script.Parent.UiStyle)
local Sounds = require(script.Parent.Sounds)

local CharacterVisuals = {}

local player = Players.LocalPlayer
local CHARGED_TRAIL = Color3.fromRGB(120, 230, 255) -- след заряженного меча

type Entry = {
	model: Model,
	weaponId: string,
	visual: WeaponModels.WeaponVisual?,
	anim: PoseAnimator.Anim?,
	ikRight: IKControl?,
	ikLeft: IKControl?,
	rightTarget: Attachment, -- куда тянутся руки (двигаем каждый кадр)
	leftTarget: Attachment,
	gearVisuals: { [string]: WeaponModels.WeaponVisual },
	lastState: string, -- для звуков взмаха и смерти
	eyes: { BasePart },
	label: BillboardGui?,
	labelText: TextLabel?,
	staminaFill: Frame?,
}

local entries: { [Model]: Entry } = {}
local fxFolder: Folder

local STATE_NAMES: { [string]: string } = {
	Idle = "",
	Windup = "замах",
	Release = "удар",
	Recovery = "",
	Block = "блок",
	Stagger = "стаггер",
	Stun = "оглушён",
	Slide = "скольжение",
	Knockdown = "сбит с ног",
	Draw = "натягивает лук",
	Reload = "перезаряжает",
	Cast = "лечится",
	Dead = "",
}

local function makeIK(humanoid: Humanoid, model: Model, side: string, target: Attachment): IKControl?
	local upper = model:FindFirstChild(side .. "UpperArm")
	local hand = model:FindFirstChild(side .. "Hand")
	if not upper or not hand then
		return nil
	end
	local ik = Instance.new("IKControl")
	ik.Name = "BC_IK_" .. side
	ik.Type = Enum.IKControlType.Position
	ik.ChainRoot = upper
	ik.EndEffector = hand
	ik.Target = target
	ik.Weight = 1
	ik.Priority = 1
	ik.Parent = humanoid
	return ik
end

-- Умер: оружие выпадает из рук и падает на землю (копия только у этого клиента, физика своя).
local DROP_TIME = 8
local function dropWeapon(entry: Entry)
	local v = entry.visual
	if not v or v.model.Parent == nil then
		return
	end
	local copy = v.model:Clone()
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = true
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("Trail") then
			d.Enabled = false
		end
	end
	copy.Name = "BC_DroppedWeapon"
	copy.Parent = fxFolder
	local root = copy:FindFirstChild(v.root.Name, true)
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 6, 2, (math.random() - 0.5) * 6)
		root.AssemblyAngularVelocity = Vector3.new(math.random() * 4 - 2, math.random() * 4 - 2, math.random() * 4 - 2)
	end
	Debris:AddItem(copy, DROP_TIME)
end

local function destroyWeapon(entry: Entry)
	if entry.visual then
		entry.visual.model:Destroy()
		entry.visual = nil
	end
	if entry.ikRight then
		entry.ikRight:Destroy()
		entry.ikRight = nil
	end
	if entry.ikLeft then
		entry.ikLeft:Destroy()
		entry.ikLeft = nil
	end
	for _, gv in entry.gearVisuals do
		gv.model:Destroy()
	end
	entry.gearVisuals = {}
end

local function buildWeapon(entry: Entry, weaponId: string)
	destroyWeapon(entry)
	local def = WeaponStats.get(weaponId)
	local visual = WeaponModels.create(def)
	visual.model.Parent = fxFolder
	entry.visual = visual
	entry.anim = PoseAnimator.new(def)
	entry.weaponId = weaponId
	local humanoid = entry.model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		entry.ikRight = makeIK(humanoid, entry.model, "Right", entry.rightTarget)
		entry.ikLeft = makeIK(humanoid, entry.model, "Left", entry.leftTarget)
	end
end

local function makeEyes(entry: Entry)
	for _ = 1, 2 do
		local eye = Instance.new("Part")
		eye.Name = "BC_RedEye"
		eye.Anchored = true
		eye.CanCollide = false
		eye.CanQuery = false
		eye.CanTouch = false
		eye.CastShadow = false
		eye.Size = Vector3.new(0.22, 0.12, 0.05)
		eye.Color = Color3.fromRGB(255, 30, 30)
		eye.Material = Enum.Material.Neon
		eye.Transparency = 1
		eye.Parent = fxFolder
		table.insert(entry.eyes, eye)
	end
end

local function makeLabel(entry: Entry)
	local head = entry.model:FindFirstChild("Head")
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "BC_Label"
	-- размер в studs, а не в пикселях: издалека подпись уменьшается вместе с бойцом
	-- и не налезает на подписи соседей
	gui.Size = UDim2.fromScale(4.5, 1.15)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.MaxDistance = 70
	gui.Adornee = head :: BasePart
	gui.Parent = fxFolder

	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 0.62)
	text.BackgroundTransparency = 1
	text.FontFace = UiStyle.from(Enum.Font.GothamBold)
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.3
	text.Text = ""
	text.Parent = gui

	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(0.7, 0.13)
	bar.Position = UDim2.fromScale(0.15, 0.74)
	bar.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	bar.BorderSizePixel = 0
	bar.Parent = gui
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(240, 200, 60)
	fill.BorderSizePixel = 0
	fill.Parent = bar

	entry.label = gui
	entry.labelText = text
	entry.staminaFill = fill
end

local function add(model: Model)
	if entries[model] or model == player.Character then
		return
	end
	local entry: Entry = {
		model = model,
		weaponId = "",
		visual = nil,
		anim = nil,
		ikRight = nil,
		ikLeft = nil,
		rightTarget = Instance.new("Attachment"),
		leftTarget = Instance.new("Attachment"),
		gearVisuals = {},
		lastState = "",
		eyes = {},
		label = nil,
		labelText = nil,
		staminaFill = nil,
	}
	entry.rightTarget.Name = "BC_IKRight"
	entry.rightTarget.Parent = workspace.Terrain
	entry.leftTarget.Name = "BC_IKLeft"
	entry.leftTarget.Parent = workspace.Terrain
	entries[model] = entry
	makeEyes(entry)
	if model:GetAttribute(Attr.DisplayName) then
		makeLabel(entry)
	end
end

local function remove(model: Model)
	local entry = entries[model]
	if not entry then
		return
	end
	entries[model] = nil
	destroyWeapon(entry)
	entry.rightTarget:Destroy()
	entry.leftTarget:Destroy()
	for _, eye in entry.eyes do
		eye:Destroy()
	end
	if entry.label then
		entry.label:Destroy()
	end
end

local function updateEntry(entry: Entry, t: number, dt: number)
	local model = entry.model
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = model:FindFirstChild("Head") :: BasePart?
	if not root or not head then
		return
	end
	local snap = Snapshot.read(model)
	if snap.state ~= entry.lastState then
		if snap.state == "Release" and snap.slot == 1 then
			Sounds.playAt(Sounds.swingFor(snap.weapon, snap.dir), root.Position)
		elseif snap.state == "Dead" and entry.lastState ~= "" then
			Sounds.playAt("Death", head.Position)
			dropWeapon(entry)
		end
		entry.lastState = snap.state
	end
	if snap.weapon ~= entry.weaponId or entry.visual == nil then
		buildWeapon(entry, snap.weapon)
	end
	local visual = entry.visual :: WeaponModels.WeaponVisual
	local anim = entry.anim :: PoseAnimator.Anim

	local hidden = snap.state == "Dead"
	visual.model.Parent = if hidden then nil else fxFolder
	if entry.ikRight then
		entry.ikRight.Enabled = not hidden
	end
	if hidden and entry.ikLeft then
		entry.ikLeft.Enabled = false -- мёртвое тело обмякает, руки ни к чему не тянутся
	end

	local shown: { [string]: boolean } = {}
	if not hidden then
		PoseAnimator.devOverride(model, snap, t)
		local ready = Readiness.update(model, snap.state, dt)
		local pose, offY = PoseAnimator.update(anim, visual.def, snap, t, ready)
		local dirForPitch: Types.Direction? = if (snap.state == "Windup" or snap.state == "Release") then snap.dir else nil
		local aim = SwingPath.aimFrame(root.Position, SwingPath.yawOf(root.CFrame), snap.aimHeight, snap.pitch, dirForPitch)
		local weaponCF = aim * pose
		WeaponModels.place(visual, weaponCF)
		WeaponModels.setTrail(visual, snap.state == "Release" and snap.slot == 1, if snap.charged then CHARGED_TRAIL else nil)
		local right: Vector3 = weaponCF.Position
		local left: Vector3? = if offY then weaponCF:PointToWorldSpace(Vector3.new(0, offY, 0)) else nil

		local function showGear(id: string, blocking: boolean): GearPose.Pose?
			local def = GearConfig[id]
			if not def then
				return nil
			end
			local gv = entry.gearVisuals[id]
			if not gv then
				gv = WeaponModels.createGear(def)
				entry.gearVisuals[id] = gv
			end
			local gp = GearPose.get(def, snap.state, snap.t0, t, blocking)
			WeaponModels.place(gv, aim * gp.item)
			shown[id] = true
			return gp
		end

		if snap.slot == 1 then
			local shieldDef = GearConfig[snap.sap]
			if shieldDef and shieldDef.kind == "Shield" and not visual.def.twoHanded then
				local gp = showGear(snap.sap, snap.state == "Block")
				if gp then
					left = aim * gp.item.Position
				end
			end
		else
			visual.model.Parent = nil
			local gp = showGear(if snap.slot == 2 then snap.ranged else snap.sap, false)
			if gp then
				right = aim * gp.right
				left = if gp.left then aim * gp.left else nil
			end
		end
		entry.rightTarget.WorldPosition = right
		if left then
			entry.leftTarget.WorldPosition = left
		end
		if entry.ikLeft then
			entry.ikLeft.Enabled = left ~= nil
		end
	end
	for id, gv in entry.gearVisuals do
		gv.model.Parent = if shown[id] then fxFolder else nil
	end

	-- красные глаза: окно парирования
	local perfect = snap.state == "Block" and t <= snap.perfectUntil
	local face = head.CFrame
	local front = head.Size.Z / 2 + 0.03
	entry.eyes[1].CFrame = face * CFrame.new(-0.2, 0.1, -front)
	entry.eyes[2].CFrame = face * CFrame.new(0.2, 0.1, -front)
	for _, eye in entry.eyes do
		eye.Transparency = if perfect then 0 else 1
	end

	-- табличка манекена
	local text = entry.labelText
	if text then
		local name = model:GetAttribute(Attr.DisplayName)
		local stateName = STATE_NAMES[snap.state] or ""
		-- стороны пишем так, как их видит тот, кто стоит напротив (то есть игрок)
		local side = Types.DirectionNames[Types.incomingSide(snap.dir)] or ""
		if snap.state == "Block" then
			stateName = `закрыт удар {side}`
		elseif snap.state == "Windup" then
			stateName = `бьёт {side}: блок {side}`
		end
		text.Text = if stateName ~= "" then `{name}\n[{stateName}]` else tostring(name)
	end
	local fill = entry.staminaFill
	if fill then
		fill.Size = UDim2.fromScale(math.clamp(snap.stamina / snap.maxStamina, 0, 1), 1)
	end
end

-- Присед и скольжение: сгибаем ноги R15 поверх анимации (Stepped идёт после анимаций).
local CROUCH_JOINTS: { [string]: CFrame } = {
	LeftHip = CFrame.Angles(math.rad(65), 0, 0),
	RightHip = CFrame.Angles(math.rad(65), 0, 0),
	LeftKnee = CFrame.Angles(math.rad(-95), 0, 0),
	RightKnee = CFrame.Angles(math.rad(-95), 0, 0),
}

-- Пинок: колено к груди, потом нога выстреливает вперёд и возвращается (углы в градусах).
local KICK = CombatConfig.Kick
local function kickAngles(elapsed: number): (number, number)
	local windup = KICK.Windup
	if elapsed < windup * 0.6 then
		local a = elapsed / (windup * 0.6)
		return 85 * a, -100 * a
	elseif elapsed < windup then
		local a = (elapsed - windup * 0.6) / (windup * 0.4)
		return 85 + 10 * a, -100 * (1 - a)
	end
	local back = math.clamp((elapsed - windup) / 0.3, 0, 1)
	return 95 * (1 - back), -40 * math.sin(back * math.pi)
end

local function legPartOf(jointName: string): string
	return if string.find(jointName, "Hip")
		then (string.gsub(jointName, "Hip", "UpperLeg"))
		else (string.gsub(jointName, "Knee", "LowerLeg"))
end

-- Сустав бывает старый (Motor6D) или новый (AnimationConstraint, новые аватары Roblox): у обоих есть Transform.
local function setJoint(model: Model, partName: string, jointName: string, transform: CFrame)
	local part = model:FindFirstChild(partName)
	local joint = part and part:FindFirstChild(jointName)
	if joint and joint:IsA("Motor6D") then
		joint.Transform = transform
	elseif joint and joint:IsA("AnimationConstraint") then
		joint.Transform = transform
	end
end

-- Корпус за ударом (в градусах): (поворот вокруг вертикали, наклон вперёд-назад).
-- Удар справа: на замахе корпус закручен вправо, на ударе раскручивается влево. Сверху: назад, потом вперёд.
local TWIST: { [string]: { windup: Vector2, release: Vector2 } } = {
	Right = { windup = Vector2.new(-28, 4), release = Vector2.new(22, -6) },
	Left = { windup = Vector2.new(28, 4), release = Vector2.new(-22, -6) },
	Top = { windup = Vector2.new(-6, 12), release = Vector2.new(4, -16) },
	Center = { windup = Vector2.new(-14, 5), release = Vector2.new(10, -10) },
}
local torso: { [Model]: Vector2 } = setmetatable({}, { __mode = "k" }) :: any
local reacts: { [Model]: Vector2 } = setmetatable({}, { __mode = "k" }) :: any

local function torsoTarget(model: Model, t: number): Vector2
	local state = model:GetAttribute(Attr.State)
	local dir = model:GetAttribute(Attr.Dir)
	local t0 = model:GetAttribute(Attr.T0)
	local dur = model:GetAttribute(Attr.Dur)
	local twist = if type(dir) == "string" then TWIST[dir] else nil
	if not twist or type(t0) ~= "number" or type(dur) ~= "number" or dur <= 0 then
		return Vector2.zero
	end
	local alpha = math.clamp((t - t0) / dur, 0, 1)
	if state == "Windup" then
		return twist.windup * SwingPath.easeOut(alpha)
	elseif state == "Release" then
		return twist.windup:Lerp(twist.release, SwingPath.easeInOut(alpha))
	elseif state == "Recovery" and model:GetAttribute(Attr.Reason) ~= "Blocked" then
		return twist.release:Lerp(Vector2.zero, SwingPath.easeInOut(alpha))
	end
	return Vector2.zero
end

local function poseTorso(model: Model, t: number, dt: number)
	local target = torsoTarget(model, t)
	local current = torso[model] or Vector2.zero
	-- сглаживаем, чтобы финт, отскок и смена направления не дёргали корпус
	current = current:Lerp(target, math.clamp(dt * 18, 0, 1))
	torso[model] = current
	-- отдача от попадания: резко, потом затухает
	local react = reacts[model] or Vector2.zero
	react *= math.exp(-dt * 9)
	if react.Magnitude > 0.05 then
		reacts[model] = react
	else
		reacts[model] = nil
	end
	local shown = current + react
	if shown.Magnitude < 0.05 then
		return
	end
	setJoint(model, "UpperTorso", "Waist", CFrame.Angles(math.rad(shown.Y), math.rad(shown.X), 0))
end

-- Чьи ноги мы сгибали: когда поза кончилась, возвращаем их (у манекенов без анимаций сами не вернутся).
local legsPosed: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function poseLegs(_time: number, dt: number)
	local t = workspace:GetServerTimeNow()
	for model in entries do
		poseTorso(model, t, dt)
		local reason = model:GetAttribute(Attr.Reason)
		local t0 = model:GetAttribute(Attr.T0)
		if model:GetAttribute(Attr.State) == "Recovery" and (reason == "Kick" or reason == "KickMiss") and type(t0) == "number" then
			-- после промаха отсчёт начинается заново с момента, когда нога уже дошла
			local hip, knee = kickAngles(t - t0 + (if reason == "KickMiss" then KICK.Windup else 0))
			setJoint(model, "RightUpperLeg", "RightHip", CFrame.Angles(math.rad(hip), 0, 0))
			setJoint(model, "RightLowerLeg", "RightKnee", CFrame.Angles(math.rad(knee), 0, 0))
			legsPosed[model] = true
		elseif model:GetAttribute(Attr.Crouching) == true then
			for jointName, transform in CROUCH_JOINTS do
				setJoint(model, legPartOf(jointName), jointName, transform)
			end
			legsPosed[model] = true
		elseif legsPosed[model] then
			legsPosed[model] = nil
			for jointName in CROUCH_JOINTS do
				setJoint(model, legPartOf(jointName), jointName, CFrame.identity)
			end
		end
	end
end

local function step(dt: number)
	local t = workspace:GetServerTimeNow()
	for model, entry in entries do
		if model.Parent == nil then
			remove(model)
		else
			updateEntry(entry, t, dt)
		end
	end
end

-- Попали по бойцу: корпус дёргается от удара (откуда пришёл удар, туда и отворачивается).
-- attackDir: направление удара атакующего (Right / Left / Top / Center).
function CharacterVisuals.hitReact(model: Model, attackDir: string?, strength: number)
	local kick = if attackDir == "Right" then Vector2.new(18, 6)
		elseif attackDir == "Left" then Vector2.new(-18, 6)
		elseif attackDir == "Top" then Vector2.new(0, -14)
		else Vector2.new(0, 14)
	reacts[model] = (reacts[model] or Vector2.zero) + kick * strength
end

-- Остановка удара чужого бойца в момент попадания (hit-stop).
function CharacterVisuals.hitStop(model: Model, duration: number)
	local entry = entries[model]
	local a = entry and entry.anim
	if a then
		PoseAnimator.hitStop(a, duration)
	end
end

function CharacterVisuals.start()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "BC_ClientVisuals"
	fxFolder.Parent = workspace

	CollectionService:GetInstanceAddedSignal(Attr.Combatant):Connect(function(inst)
		if inst:IsA("Model") then
			add(inst)
		end
	end)
	CollectionService:GetInstanceRemovedSignal(Attr.Combatant):Connect(function(inst)
		if inst:IsA("Model") then
			remove(inst)
		end
	end)
	for _, inst in CollectionService:GetTagged(Attr.Combatant) do
		if inst:IsA("Model") then
			add(inst)
		end
	end
	RunService:BindToRenderStep("BC_CharacterVisuals", Enum.RenderPriority.Camera.Value + 2, step)
	RunService.Stepped:Connect(poseLegs)
end

return CharacterVisuals
