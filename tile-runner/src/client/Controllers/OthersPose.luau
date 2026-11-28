-- Свой бег, который видят другие игроки. Анимации Roblox (прогулочный шаг) у чужих персонажей
-- заменяем теми же позами, что у себя (Pose): спринт с наклоном и работой рук (темп от скорости),
-- прыжок с поджатыми коленями, приземление с высоты (присед), скольжение (ноги вперёд, рука у пола),
-- бег по стене (тело от стены, ладонь на стене, ноги бегут по стене), удар.
-- Каждый клиент позирует чужих персонажей у себя: суставы (Transform) по сети не передаются.
-- Бег и прыжок видно по скорости персонажа, остальное сообщает его клиент (ремоут Pose, атрибуты
-- TR_PSlide / TR_PWall / TR_PPunch на персонаже ставит сервер, PoseRelay). Здесь же свой клиент
-- сообщает о своих скольжении, стене и ударе. Копии друзей в забеге (Ghosts) берут позу
-- с настоящего персонажа, поэтому тоже бегут так.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local WallRun = require(script.Parent.WallRun)
local Pose = require(script.Parent.Pose)
local Net = require(game:GetService("ReplicatedStorage").Shared.Net)

local OthersPose = {}

local player = Players.LocalPlayer
local rad = math.rad

type Rig = {
	joints: { [string]: any },
	phase: number,
	grounded: boolean,
	airAt: number,
	landAt: number,
	lead: boolean,
	vy: number,
	tuck: number,
	w: { [string]: number },
}

local rigs: { [Model]: Rig } = {}

local function findJoints(c: Model): { [string]: any }
	local j = {}
	for _, d in c:GetDescendants() do
		if (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) and table.find(Pose.JOINTS, d.Name) then
			j[d.Name] = d
		end
	end
	return j
end

local function approach(cur: number, target: number, rate: number, dt: number): number
	return cur + (target - cur) * math.min(1, dt * rate)
end

-- на стене: тело наклонено от стены (ноги к стене), ладонь на стене, вторая рука внизу,
-- ноги бегут по стене
local function wallPose(s: number, t: number): { [string]: CFrame }
	local wallSide = if s > 0 then "Right" else "Left"
	local freeSide = if s > 0 then "Left" else "Right"
	local p: { [string]: CFrame } = {
		Root = CFrame.Angles(-rad(8), 0, s * rad(24)),
		[wallSide .. "Shoulder"] = Pose.aim(Vector3.new(s * 0.9, 0.55, -0.35)),
		[wallSide .. "Elbow"] = CFrame.Angles(rad(18), 0, 0),
		[freeSide .. "Shoulder"] = Pose.aim(Vector3.new(-s * 0.3, -0.95, -0.15)),
		[freeSide .. "Elbow"] = CFrame.Angles(rad(40), 0, 0),
	}
	for k, leg in { "Right", "Left" } do
		local ph = t * 11 + (k - 1) * math.pi
		p[leg .. "Hip"] = Pose.aim(Vector3.new(s * 0.65, -0.7, -0.45 * math.sin(ph)))
		p[leg .. "Knee"] = CFrame.Angles(-rad(15 + 55 * math.max(0, math.cos(ph))), 0, 0)
	end
	return p
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

-- далеко стоящих тоже позируем: копии друзей в забеге (Ghosts) снимают позу с настоящего
-- персонажа, а он на своей полосе мира далеко сбоку
local function poseOne(c: Model, dt: number, now: number, serverNow: number)
	local h = c:FindFirstChildOfClass("Humanoid")
	local root = c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not h or not root or h.Health <= 0 then
		return
	end
	local r = rigs[c]
	if not r then
		local j = findJoints(c)
		if not j.Root or not j.RightShoulder then
			return -- не R15
		end
		r = {
			joints = j,
			phase = 0,
			grounded = true,
			airAt = 0,
			landAt = -1e9,
			lead = true,
			vy = 0,
			tuck = 0,
			w = { run = 0, air = 0, slide = 0, wall = 0, land = 0 },
		}
		rigs[c] = r
		c.Destroying:Connect(function()
			rigs[c] = nil
		end)
	end
	local v = root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	rayParams.FilterDescendantsInstances = { c }
	local down = h.HipHeight + root.Size.Y / 2 + 0.6
	local grounded = workspace:Raycast(root.Position, Vector3.new(0, -down, 0), rayParams) ~= nil and v.Y < 12
	if grounded ~= r.grounded then
		if not grounded then
			r.lead = math.sin(r.phase) > 0
			r.airAt = now
		elseif r.vy < -62 then
			r.landAt = now
		end
		r.grounded = grounded
	end
	r.vy = v.Y
	if grounded and speed > 2 then
		local cycles = math.clamp(speed / 13, 1.2, 2.5)
		r.phase = (r.phase + dt * cycles * math.pi * 2) % (math.pi * 2)
	end
	local k = math.clamp((speed - 20) / 40, 0, 1)
	local sliding = (c:GetAttribute("TR_PSlide") or 0) > serverNow
	local wallS = c:GetAttribute("TR_PWall") or 0
	local onWall = wallS ~= 0 and not grounded
	local w = r.w
	w.wall = approach(w.wall, if onWall then 1 else 0, 12, dt)
	local free = 1 - w.wall
	w.slide = approach(w.slide, if sliding then free else 0, 16, dt)
	w.air = approach(w.air, if not grounded and not sliding then free else 0, 9, dt)
	w.run = approach(w.run, if grounded and speed > 4 and not sliding then free else 0, 10, dt)
	local wantTuck = math.clamp((now - r.airAt - 0.08) / 0.15, 0, 1) * math.clamp(1 - (-v.Y - 18) / 22, 0, 1)
	r.tuck = approach(r.tuck, if grounded then 0 else wantTuck, 10, dt)
	local tl = now - r.landAt
	w.land = (if tl < 0.1 then 1 elseif tl < 0.32 then 1 - (tl - 0.1) / 0.22 else 0)
		* free
		* (if grounded and not sliding then 1 else 0)
	local pp, pw = Pose.punchPose(serverNow - (c:GetAttribute("TR_PPunch") or -1e9))
	pw *= free
	if w.run + w.air + w.slide + w.wall + w.land + pw < 0.002 then
		return -- стоит: обычная анимация Roblox
	end
	local out: { [string]: CFrame } = {}
	for name, j in r.joints do
		out[name] = j.Transform
	end
	Pose.blend(out, Pose.sprintPose(r.phase, k), w.run)
	Pose.blend(out, Pose.airPose(r.tuck, r.lead), w.air)
	Pose.blend(out, Pose.landPose(), w.land)
	Pose.blend(out, Pose.slidePose(now, false), w.slide)
	Pose.blend(out, wallPose(if wallS ~= 0 then wallS else 1, now), w.wall)
	Pose.blend(out, pp, pw)
	for name, cf in out do
		r.joints[name].Transform = cf
	end
end

---------------------------------------------------------------- сообщаем о себе

local sentSlide = false
local sentWall = 0
local sentPunch = -1e9

local function sync()
	local ev = Net.event("Pose")
	local sliding = State.sliding()
	if sliding ~= sentSlide then
		sentSlide = sliding
		ev:FireServer("slide", if sliding then State.slideUntil - os.clock() else 0)
	end
	local wall = if WallRun.isActive() then WallRun.side() else 0
	if wall ~= sentWall then
		sentWall = wall
		ev:FireServer("wall", wall)
	end
	if State.punchAt ~= sentPunch then
		sentPunch = State.punchAt
		if os.clock() - State.punchAt < 0.2 then
			ev:FireServer("punch")
		end
	end
end

function OthersPose.start()
	-- после Animator (он пишет Transform раньше), как Pose у себя
	RunService.PreSimulation:Connect(function(dt)
		sync()
		local now = os.clock()
		local serverNow = workspace:GetServerTimeNow()
		for _, p in Players:GetPlayers() do
			if p ~= player and p.Character then
				poseOne(p.Character, math.min(dt, 0.05), now, serverNow)
			end
		end
	end)
end

return OthersPose
