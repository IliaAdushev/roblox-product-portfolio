--!strict
-- Тело после смерти обмякает (ragdoll). Новые аватары Roblox держат суставы шарнирами
-- (BallSocketConstraint) и "мышцами" (AnimationConstraint): достаточно выключить мышцы.
-- Для старых суставов (Motor6D) ставим шарнир сами.

local Ragdoll = {}

local CONE: { [string]: number } = {
	Neck = 35,
	Waist = 25,
	LeftShoulder = 80,
	RightShoulder = 80,
	LeftElbow = 70,
	RightElbow = 70,
	LeftWrist = 30,
	RightWrist = 30,
	LeftHip = 60,
	RightHip = 60,
	LeftKnee = 70,
	RightKnee = 70,
	LeftAnkle = 25,
	RightAnkle = 25,
}

local function rigAttachment(part: BasePart?, name: string): Attachment?
	local a = part and part:FindFirstChild(name)
	return if a and a:IsA("Attachment") then a else nil
end

local function socketFor(jointName: string, part0: BasePart?, part1: BasePart?)
	local a1 = rigAttachment(part1, jointName .. "RigAttachment")
	local a0 = rigAttachment(part0, jointName .. "RigAttachment")
	if not a0 or not a1 or not part1 then
		return
	end
	local socket = Instance.new("BallSocketConstraint")
	socket.Name = "F_Ragdoll_" .. jointName
	socket.Attachment0 = a0
	socket.Attachment1 = a1
	socket.LimitsEnabled = true
	socket.UpperAngle = CONE[jointName] or 45
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = -20
	socket.TwistUpperAngle = 20
	socket.Parent = part1
end

function Ragdoll.apply(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.BreakJointsOnDeath = false
		humanoid.RequiresNeck = false
		humanoid.PlatformStand = true
	end
	for _, d in model:GetDescendants() do
		if d:IsA("AnimationConstraint") and d.Name ~= "Root" then
			d.Enabled = false
		elseif d:IsA("Motor6D") and d.Name ~= "Root" and d.Name ~= "RootJoint" then
			socketFor(d.Name, d.Part0, d.Part1)
			d.Enabled = false
		elseif d:IsA("BallSocketConstraint") then
			d.Enabled = true
		end
	end
	-- Humanoid сам выключает столкновения у конечностей, поэтому к каждой части тела
	-- привариваем невидимый коллайдер: тело падает на землю, а не проваливается.
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			local col = Instance.new("Part")
			col.Name = "F_Collider"
			col.Size = d.Size * 0.85
			col.CFrame = d.CFrame
			col.Transparency = 1
			col.CanCollide = true
			col.CanQuery = false
			col.CanTouch = false
			col.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = d
			w.Part1 = col
			w.Parent = col
			col.Parent = d
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.CanCollide = false
	end
end

-- Отрубить голову: убрать шею, голове дать толчок.
function Ragdoll.decapitate(model: Model)
	local head = model:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	for _, d in model:GetDescendants() do
		local isNeck = d.Name == "Neck" or d.Name == "F_Ragdoll_Neck"
		if isNeck and (d:IsA("JointInstance") or d:IsA("Constraint")) then
			d:Destroy()
		end
	end
	head.CanCollide = true
	head.AssemblyLinearVelocity = Vector3.new(math.random(-8, 8), 18, math.random(-8, 8))
	head.AssemblyAngularVelocity = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10))
end

return Ragdoll
