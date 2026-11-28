-- Свои позы тела поверх стандартной анимации Roblox (она слишком «базовая» для паркура).
-- Суставы R15 (Motor6D или AnimationConstraint, у обоих есть Transform) крутим сами каждый кадр
-- после Animator, плавно смешивая:
--   бег       спринт: корпус наклонён вперёд, колени высоко, руки работают согнутыми в локтях
--             (отсюда их видно снизу экрана), бёдра и плечи крутятся навстречу друг другу.
--             Темп шагов растёт со скоростью.
--   прыжок    одна нога вперёд коленом вверх, вторая сзади, руки навстречу ногам
--   скольжение  корпус откинут назад и опущен к полу, ведущая нога вытянута вперёд,
--             вторая подогнута, одна рука сзади у пола, вторая впереди для равновесия
--   удар      правая рука от плеча выбрасывается прямой в центр экрана, левая внизу, плечи
--             доворачиваются за кулаком. От кулака летит ветер (Moves.windFx)
-- Поза на стене (WallRun) сильнее всех: под ней эти позы гаснут.
-- Pose.phase = фаза шага (по ней CameraFx качает камеру в такт ногам).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local WallRun = require(script.Parent.WallRun)
local ArmsIK = require(script.Parent.ArmsIK)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Pose = {}

local player = Players.LocalPlayer
local rad = math.rad

Pose.phase = 0
Pose.grounded = true

local JOINTS = {
	"Root",
	"Waist",
	"Neck",
	"RightShoulder",
	"LeftShoulder",
	"RightElbow",
	"LeftElbow",
	"RightWrist",
	"LeftWrist",
	"RightHip",
	"LeftHip",
	"RightKnee",
	"LeftKnee",
	"RightAnkle",
	"LeftAnkle",
}

local joints: { [string]: any } = {}
local jointsOf: Model? = nil

local wRun, wAir, wSlide, wPunch, wLand = 0, 0, 0, 0, 0
local leadRight = true -- какая нога впереди в прыжке
local airAt = 0 -- когда оторвался от земли
local tuck = 0
local landAt = -1e9 -- когда приземлился с высоты
local fallVy = 0

local function findJoints(c: Model)
	if jointsOf == c then
		return
	end
	jointsOf = c
	table.clear(joints)
	for _, d in c:GetDescendants() do
		if (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) and table.find(JOINTS, d.Name) then
			joints[d.Name] = d
		end
	end
end

-- поворот, который направляет висящую вниз руку/ногу (0, -1, 0) вдоль dir (в осях родителя)
local function aim(dir: Vector3): CFrame
	local down = Vector3.new(0, -1, 0)
	local d = dir.Unit
	local axis = down:Cross(d)
	if axis.Magnitude < 1e-4 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(down:Dot(d), -1, 1)))
end

-- угол «вперёд» (+ = конечность вперёд, для колена минус = сгиб назад) и отвод в сторону
local function swing(fwd: number, out: number?): CFrame
	return CFrame.Angles(fwd, 0, out or 0)
end

local function blend(out: { [string]: CFrame }, pose: { [string]: CFrame }, w: number)
	if w <= 0.001 then
		return
	end
	for name, cf in pose do
		local cur = out[name]
		if cur then
			out[name] = cur:Lerp(cf, w)
		end
	end
end

local function sprintPose(ph: number, k: number): { [string]: CFrame }
	local lean = rad(9 + 7 * k)
	local p: { [string]: CFrame } = {}
	p.Root = CFrame.new(0, -0.08 + 0.12 * math.cos(2 * ph), 0)
		* CFrame.Angles(-lean, rad(7) * math.sin(ph), 0)
	p.Waist = CFrame.Angles(-rad(4), -rad(11) * math.sin(ph), 0)
	p.Neck = CFrame.Angles(lean * 0.8, rad(4) * math.sin(ph), 0)
	for i, side in { "Right", "Left" } do
		local lp = ph + (i - 1) * math.pi -- фаза этой ноги
		local s = if side == "Right" then 1 else -1
		-- нога: мах вперёд-назад, колено высоко сгибается после толчка
		local hip = rad(12 + (46 + 10 * k) * math.sin(lp)) + lean
		local bend = math.max(0, math.cos(lp + 0.4))
		p[side .. "Hip"] = swing(hip, -s * rad(2))
		p[side .. "Knee"] = swing(-rad(14 + (90 + 15 * k) * bend ^ 1.3))
		p[side .. "Ankle"] = swing(rad(10) - rad(25) * bend)
		-- рука навстречу ноге своей стороны, локоть согнут почти под прямым углом
		local arm = -math.sin(lp)
		-- руки не к самому лицу: от первого лица кисть видна снизу сбоку, а не во весь экран
		p[side .. "Shoulder"] = swing(rad(4 + (38 + 8 * k) * arm), s * rad(14))
		p[side .. "Elbow"] = swing(rad(68 + 10 * math.max(0, arm)))
		p[side .. "Wrist"] = CFrame.identity
	end
	return p
end

-- прыжок: в начале шаг в воздухе (одна нога вперёд), на пике колени поджаты к груди (их видно,
-- если посмотреть вниз), к приземлению ноги выпрямляются вниз-вперёд. tuck 0..1 = поджатость
local function airPose(tk: number, right: boolean): { [string]: CFrame }
	local lead = if right then "Right" else "Left"
	local back = if right then "Left" else "Right"
	local sl = if right then 1 else -1
	local function mix(a: number, b: number): number
		return a + (b - a) * tk
	end
	return {
		Root = CFrame.Angles(-rad(10), 0, 0),
		Waist = CFrame.Angles(-rad(mix(6, 14)), 0, 0),
		[lead .. "Hip"] = swing(rad(mix(78, 112)), sl * rad(6 * tk)),
		[lead .. "Knee"] = swing(-rad(mix(92, 128))),
		[lead .. "Ankle"] = swing(rad(15)),
		[back .. "Hip"] = swing(rad(mix(-22, 100)), -sl * rad(6 * tk)),
		[back .. "Knee"] = swing(-rad(mix(70, 130))),
		[back .. "Ankle"] = swing(-rad(mix(20, -10))),
		-- руки навстречу ногам: со стороны задней ноги вперёд-вверх
		[back .. "Shoulder"] = swing(rad(48), -sl * rad(16)),
		[back .. "Elbow"] = swing(rad(38)),
		[lead .. "Shoulder"] = swing(-rad(35), sl * rad(18)),
		[lead .. "Elbow"] = swing(rad(35)),
	}
end

-- приземление с высоты: присел, колени впереди (на долю секунды видны снизу экрана)
local function landPose(): { [string]: CFrame }
	return {
		Root = CFrame.new(0, -0.9, 0) * CFrame.Angles(-rad(22), 0, 0),
		Waist = CFrame.Angles(-rad(10), 0, 0),
		RightHip = swing(rad(88), -rad(8)),
		LeftHip = swing(rad(80), rad(8)),
		RightKnee = swing(-rad(105)),
		LeftKnee = swing(-rad(112)),
		RightAnkle = swing(rad(18)),
		LeftAnkle = swing(rad(22)),
	}
end

-- скольжение: ноги уходят влево (сдвиг SLIDE_X и разворот SLIDE_YAW), чтобы не лежать на спидометре
local SLIDE_YAW = 30
local SLIDE_X = -2.1
local function slidePose(t: number, fp: boolean?): { [string]: CFrame }
	-- лёгкое покачивание, чтобы не было «статуи»
	local wob = math.sin(t * 22) * rad(1.5)
	local lp = Players.LocalPlayer
	-- от первого лица корпус развёрнут вбок (SLIDE_YAW) и сдвинут, чтобы ноги уходили в левый
	-- угол, а не на спидометр; со стороны (другие игроки) скользит ровно
	local shift = if fp
		then CFrame.new(lp:GetAttribute("TR_DevSlideX") or SLIDE_X, 0, 0)
			* CFrame.Angles(0, rad(lp:GetAttribute("TR_DevSlideYaw") or SLIDE_YAW), 0)
		else CFrame.identity
	return {
		Root = CFrame.new(0, -2.05, 0.3) * shift * CFrame.Angles(rad(62) + wob, rad(8), -rad(6)),
		Waist = CFrame.Angles(-rad(26), -rad(6), 0),
		Neck = CFrame.Angles(-rad(28), 0, 0),
		-- правая нога вытянута вперёд, левая подогнута под себя
		RightHip = swing(rad(4), rad(4)),
		RightKnee = swing(-rad(6)),
		RightAnkle = swing(rad(25)),
		LeftHip = swing(rad(32), -rad(16)),
		LeftKnee = swing(-rad(118)),
		LeftAnkle = swing(-rad(10)),
		-- левая рука сзади у пола, правая впереди для равновесия
		LeftShoulder = aim(Vector3.new(-0.6, -0.55, 0.6)),
		LeftElbow = swing(rad(12)),
		RightShoulder = swing(rad(105), rad(12)),
		RightElbow = swing(rad(35)),
	}
end

-- удар правой: замах к правому плечу, выброс прямой рукой в центр экрана, задержка, возврат
-- (t в секундах с нажатия). Левая рука уходит вниз к поясу: от первого лица её не видно,
-- и не кажется, что бьёшь левой
Pose.PUNCH_HIT = 0.13 -- когда рука выпрямилась (кулак «долетел»)
local function punchPose(t: number): ({ [string]: CFrame }, number)
	local w
	local ext -- 0 = замах, 1 = рука выпрямлена
	if t < 0.07 then
		w, ext = t / 0.07, 0
	elseif t < Pose.PUNCH_HIT then
		w, ext = 1, (t - 0.07) / (Pose.PUNCH_HIT - 0.07)
	elseif t < 0.25 then
		w, ext = 1, 1
	elseif t < 0.42 then
		w, ext = 1 - (t - 0.25) / 0.17, 1
	else
		return {}, 0
	end
	ext = 1 - (1 - ext) ^ 3 -- резкий выброс, мягкий конец
	-- плечи: в замахе правое назад, в ударе вперёд (корпус доворачивается за кулаком)
	local twist = rad(14 - 34 * ext)
	-- замах: кулак у правого плеча; удар: прямая рука вперёд и чуть вверх к центру экрана
	local cocked = Vector3.new(0.35, -0.75, 0.35)
	local thrown = Vector3.new(-0.2, 0.22, -1)
	return {
		Waist = CFrame.Angles(0, twist, 0),
		RightShoulder = aim(cocked:Lerp(thrown, ext)),
		RightElbow = swing(rad(125 * (1 - ext) + 2 * ext)),
		RightWrist = CFrame.identity,
		LeftShoulder = swing(-rad(18), -rad(12)),
		LeftElbow = swing(rad(55)),
	}, w
end

local function approach(cur: number, target: number, rate: number, dt: number): number
	return cur + (target - cur) * math.min(1, dt * rate)
end

local function step(dt: number)
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not c or not h or not root then
		return
	end
	findJoints(c)
	if not joints.RightShoulder or not joints.Root then
		return -- не R15
	end
	local onTrack = State.canMove() and not State.stunned() -- и в лобби (разгонная дорожка)
	local grounded = h.FloorMaterial ~= Enum.Material.Air
	local v = root.AssemblyLinearVelocity
	if grounded ~= Pose.grounded and not grounded then
		-- оторвался от земли: вперёд та нога, что была впереди
		leadRight = math.sin(Pose.phase) > 0
		airAt = os.clock()
	elseif grounded and not Pose.grounded and fallVy < -62 then
		landAt = os.clock() -- приземление с высоты (обычный прыжок садится на ~-50)
	end
	Pose.grounded = grounded
	fallVy = v.Y
	local flat = Vector3.new(v.X, 0, v.Z).Magnitude
	local speed = math.max(flat, 0)
	local k = math.clamp((speed - Config.Move.BaseSpeed) / 40, 0, 1)
	-- темп: шагов в секунду больше на скорости (циклов = пар шагов)
	if grounded and speed > 2 then
		-- до 2.5 циклов в секунду = 5 шагов: каденс спринтера (чаще руки мельтешат)
		local cycles = math.clamp(speed / 13, 1.2, 2.5)
		-- тест: TR_DevSlowMo (ставит только MCP) замедляет шаги для раскадровки
		local slow = player:GetAttribute("TR_DevSlowMo") or 1
		Pose.phase = (Pose.phase + dt * cycles * slow * math.pi * 2) % (math.pi * 2)
	end

	local wall = WallRun.poseWeight()
	local sliding = State.sliding()
	local tPunch = os.clock() - State.punchAt
	local free = 1 - wall
	wSlide = approach(wSlide, if onTrack and sliding then free else 0, 16, dt)
	wAir = approach(wAir, if onTrack and not grounded and not sliding then free else 0, 9, dt)
	-- колени к груди через ~0.12 с после отрыва, к приземлению (падаем быстро) выпрямляются
	local wantTuck = math.clamp((os.clock() - airAt - 0.08) / 0.15, 0, 1) * math.clamp(1 - (-v.Y - 18) / 22, 0, 1)
	tuck = approach(tuck, if grounded then 0 else wantTuck, 10, dt)
	local tl = os.clock() - landAt
	wLand = if tl < 0.1 then 1 elseif tl < 0.32 then 1 - (tl - 0.1) / 0.22 else 0
	wLand *= free * (if onTrack and grounded and not sliding then 1 else 0)
	wRun = approach(wRun, if onTrack and grounded and speed > 4 and not sliding then free else 0, 10, dt)
	local pp, pw = punchPose(tPunch)
	wPunch = if State.onTrack() or State.canMove() then pw * free else 0
	if wRun + wAir + wSlide + wPunch + wLand < 0.002 then
		ArmsIK.apply(joints, Pose.phase, dt) -- руки от первого лица (отсчёт, стан)
		return
	end
	local out: { [string]: CFrame } = {}
	for name, j in joints do
		out[name] = j.Transform
	end
	blend(out, sprintPose(Pose.phase, k), wRun)
	blend(out, airPose(tuck, leadRight), wAir)
	blend(out, landPose(), wLand)
	blend(out, slidePose(os.clock(), ArmsIK.active), wSlide)
	blend(out, pp, wPunch)
	for name, cf in out do
		joints[name].Transform = cf
	end
	-- от первого лица руки ставит IK поверх поз тела (кисть в нужном месте экрана)
	ArmsIK.apply(joints, Pose.phase, dt)
end

-- позы для чужих персонажей (OthersPose): те же, что у себя, только со стороны
Pose.sprintPose = sprintPose
Pose.airPose = airPose
Pose.landPose = landPose
Pose.slidePose = slidePose
Pose.punchPose = punchPose
Pose.blend = blend
Pose.aim = aim
Pose.JOINTS = JOINTS

function Pose.start()
	-- после Animator (он пишет Transform раньше), поэтому позы ложатся поверх анимации
	RunService.PreSimulation:Connect(step)
end

return Pose
