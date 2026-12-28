--!strict
-- Тело после смерти обмякает (ragdoll), а не разваливается на куски и не падает столбом.
-- Новые аватары Roblox уже держат суставы шарнирами (BallSocketConstraint) и "мышцами"
-- (AnimationConstraint): достаточно выключить мышцы. Для старых суставов (Motor6D) ставим шарнир сами.
-- Связь с HumanoidRootPart (Root) оставляем: за неё держится камера и сеть.

local Ragdoll = {}

-- Сколько суставы могут гнуться (градусы): чтобы тело не выворачивалось.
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

-- Шарнир между двумя частями по их RigAttachment (как у суставов Roblox).
local function socketFor(jointName: string, part0: BasePart?, part1: BasePart?)
	local a1 = rigAttachment(part1, jointName .. "RigAttachment")
	local a0 = rigAttachment(part0, jointName .. "RigAttachment")
	if not a0 or not a1 or not part1 then
		return
	end
	local socket = Instance.new("BallSocketConstraint")
	socket.Name = "BC_Ragdoll_" .. jointName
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
	-- части тела сталкиваются с землёй (иначе проваливаются)
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and string.sub(d.Name, 1, 3) ~= "HB_" then
			d.CanCollide = true
		end
	end
end

-- Заранее: чтобы Roblox при смерти не разорвал суставы раньше нас.
function Ragdoll.prepare(humanoid: Humanoid)
	humanoid.BreakJointsOnDeath = false
end

return Ragdoll
