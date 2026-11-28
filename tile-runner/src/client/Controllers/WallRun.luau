-- Бег по стене у пропасти.
--  * в прыжке оказался рядом со стеной (Config.WallRun.Reach) и над пропастью: прилипаешь
--  * на стене бежишь вперёд со своей скоростью и медленно сползаешь, камера наклоняется от стены
--  * в конце стены маленький подскок на следующую плитку, сервер даёт «Wall Run» и ускорение
--  * пробел на стене: прыжок от стены (вверх и вбок)
--  * поза на стене: рука со стороны стены упирается в неё, вторая рука внизу, ноги бегут
--    по стене и отталкиваются (суставы R15 крутим сами поверх анимации, плавно;
--    проверено на копии персонажа: рука на стене, вторая внизу, ноги к стене)
-- Стены отмечены атрибутами плитки перед пропастью: WallSide, WallX, WallP0, WallP1 (координаты дорожки).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local WallRun = {}

local player = Players.LocalPlayer
local W = Config.WallRun

type Wall = { index: number, side: number, x: number, p0: number, p1: number }

local active: Wall? = nil
local attachedAt = 0
local used: { [number]: boolean } = {}
local roll = 0
local exitAt = -1e9 -- когда сошёл с конца стены (для прыжка «чуть позже»)
local exitSide = 1
local pendingJump = false -- пробел нажат в первые 0.2 с на стене: прыгнуть, как только можно
local wallWorldX: number? = nil -- где плоскость стены (X в мире), для руки на стене (ArmsIK)

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- где бежим: дорожка забега или разгонная дорожка лобби (у неё свои оси и свои стены)
local function frame(): (Vector3?, Instance?)
	if State.running() then
		return State.origin(), State.track()
	elseif State.get() == "lobby" then
		return State.practice()
	end
	return nil, nil
end

-- стена, рядом с которой сейчас игрок
local function findWall(track: Instance, pp: number, lx: number): Wall?
	for _, t in track:GetChildren() do
		local side = t:GetAttribute("WallSide")
		if side then
			local i = t:GetAttribute("I") :: number
			local p0, p1 = t:GetAttribute("WallP0") :: number, t:GetAttribute("WallP1") :: number
			local x = t:GetAttribute("WallX") :: number
			if not used[i] and pp >= p0 and pp <= p1 - 3 then
				local dist = (x - lx) * side -- сколько до стены со стороны дороги
				if dist > -0.5 and dist < W.Reach then
					return { index = i, side = side, x = x, p0 = p0, p1 = p1 }
				end
			end
		end
	end
	return nil
end

WallRun.lastJumpOff = 0 -- когда прыгнул от стены (чтобы тот же пробел не стал двойным прыжком)

function WallRun.isActive(): boolean
	return active ~= nil
end

local function detach()
	active = nil
	pendingJump = false
end

local function step()
	local o, track = frame()
	if not o or not track then
		if active then
			detach()
		end
		return
	end
	local h, root = parts()
	if not h or not root then
		return
	end
	local pp = o.Z - root.Position.Z
	local lx = root.Position.X - o.X
	if State.get() == "lobby" and pp < 12 then
		table.clear(used) -- в лобби вернулся к началу дорожки: стену можно пробежать снова
	end

	if not active then
		if h.FloorMaterial ~= Enum.Material.Air or root.Position.Y < o.Y - 2 then
			return
		end
		local wall = findWall(track, pp, lx)
		if wall then
			active = wall
			attachedAt = os.clock()
			Sfx.play("Whoosh", { pitch = 0.8, volume = 0.18 })
		else
			return
		end
	end

	local wall = active :: Wall
	wallWorldX = o.X + wall.x
	local speed = h.WalkSpeed
	-- конец стены: подскок на следующую плитку и сообщить серверу
	-- (стена заходит на следующую плитку на 3 stud: p1 - 3 = начало плитки)
	local landed = h.FloorMaterial ~= Enum.Material.Air and os.clock() - attachedAt > 0.2
	if pp >= wall.p1 - 2 or (landed and pp >= wall.p1 - 6) then
		if not landed then
			root.AssemblyLinearVelocity = Vector3.new(0, W.ExitUp, -speed)
		end
		used[wall.index] = true
		Net.event("WallRun"):FireServer(wall.index)
		exitAt, exitSide = os.clock(), wall.side
		detach()
		return
	end
	-- приземлился раньше пропасти (например, обратно на свою плитку): отпускаем без трюка
	if landed then
		detach()
		return
	end
	if pendingJump and os.clock() - attachedAt >= 0.2 then
		pendingJump = false
		WallRun.jumpOff()
		return
	end
	local standY = o.Y + 3
	local vy = if root.Position.Y > standY then -W.DropSpeed else (standY - root.Position.Y) * 6
	local targetX = o.X + wall.x - wall.side * 1.6
	local vx = (targetX - root.Position.X) * 8
	root.AssemblyLinearVelocity = Vector3.new(vx, vy, -speed)
end

local function jumpOff()
	local wall = active
	if not wall then
		return
	end
	if os.clock() - attachedAt < 0.2 then
		pendingJump = true -- нажал чуть раньше: прыжок сразу, как только можно
		return
	end
	local h, root = parts()
	if not h or not root then
		return
	end
	used[wall.index] = true
	WallRun.lastJumpOff = os.clock()
	root.AssemblyLinearVelocity = Vector3.new(-wall.side * W.JumpOffSide, W.JumpOffUp, -h.WalkSpeed)
	detach()
end

-- камера наклоняется от стены, плавно
local function cameraRoll(dt: number)
	local tilt = player:GetAttribute("TR_Set_WallTilt") ~= false -- настройка «наклон камеры»
	local target = if active and tilt then active.side * math.rad(W.CameraRoll) else 0
	roll += (target - roll) * math.min(1, dt * 10)
	if math.abs(roll) > 0.001 then
		local cam = workspace.CurrentCamera
		cam.CFrame = cam.CFrame * CFrame.Angles(0, 0, roll)
	end
end

-- поза на стене. Повороты суставов в осях туловища: перед = -Z, верх = +Y, side = сторона стены по X
local POSE_JOINTS = {
	"RightShoulder",
	"LeftShoulder",
	"RightElbow",
	"LeftElbow",
	"RightHip",
	"LeftHip",
	"RightKnee",
	"LeftKnee",
}
-- суставы: Motor6D (старые персонажи) или AnimationConstraint (новые), у обоих есть Transform
local joints: { [string]: any } = {}
local jointsOf: Model? = nil
local pose = 0 -- 0 = обычная анимация, 1 = поза на стене
local poseSide = 1

-- поворот, который направляет висящую вниз руку/ногу (0, -1, 0) вдоль dir
local function aim(dir: Vector3): CFrame
	local down = Vector3.new(0, -1, 0)
	local d = dir.Unit
	local axis = down:Cross(d)
	if axis.Magnitude < 1e-4 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(down:Dot(d), -1, 1)))
end

local function findJoints(c: Model)
	if jointsOf == c then
		return
	end
	jointsOf = c
	table.clear(joints)
	for _, d in c:GetDescendants() do
		if
			(d:IsA("Motor6D") or d:IsA("AnimationConstraint")) and table.find(POSE_JOINTS, d.Name)
		then
			joints[d.Name] = d
		end
	end
end

local function wallPose(dt: number)
	local target = if active then 1 else 0
	if active then
		poseSide = active.side
	end
	pose += (target - pose) * math.min(1, dt * 12)
	if pose < 0.01 then
		return
	end
	local c = player.Character
	if not c then
		return
	end
	findJoints(c)
	if not joints.RightShoulder then
		return -- не R15
	end
	local s = poseSide
	local wallSide = if s > 0 then "Right" else "Left"
	local freeSide = if s > 0 then "Left" else "Right"
	local cycle = os.clock() * 11
	local want: { [string]: CFrame } = {
		-- ладонь на стене: рука в сторону стены, чуть вперёд и вверх, локоть почти прямой
		[wallSide .. "Shoulder"] = aim(Vector3.new(s * 0.9, 0.55, -0.35)),
		[wallSide .. "Elbow"] = CFrame.Angles(math.rad(18), 0, 0),
		-- вторая рука внизу перед собой, согнута
		[freeSide .. "Shoulder"] = aim(Vector3.new(-s * 0.3, -0.95, -0.15)),
		[freeSide .. "Elbow"] = CFrame.Angles(math.rad(40), 0, 0),
	}
	-- ноги к стене, бег по ней: шаг вперёд-назад, колено сгибается, когда нога уходит назад
	for k, leg in { "Right", "Left" } do
		local ph = cycle + (k - 1) * math.pi
		want[leg .. "Hip"] = aim(Vector3.new(s * 0.65, -0.7, -0.45 * math.sin(ph)))
		want[leg .. "Knee"] = CFrame.Angles(-math.rad(15 + 55 * math.max(0, math.cos(ph))), 0, 0)
	end
	-- от первого лица руки ставит ArmsIK (через Pose), здесь только ноги
	local fp = player.CameraMode == Enum.CameraMode.LockFirstPerson
	for name, cf in want do
		local m = joints[name]
		if m and not (fp and (string.find(name, "Shoulder") or string.find(name, "Elbow"))) then
			m.Transform = m.Transform:Lerp(cf, pose)
		end
	end
end

WallRun.jumpOff = jumpOff -- для сенсорной кнопки прыжка

-- пробел чуть позже конца стены (не больше 0.1 с): всё равно прыжок от стены
function WallRun.coyote(): boolean
	if active or os.clock() - exitAt > 0.1 then
		return false
	end
	local h, root = parts()
	if not h or not root then
		return false
	end
	exitAt = -1e9
	WallRun.lastJumpOff = os.clock()
	root.AssemblyLinearVelocity = Vector3.new(-exitSide * W.JumpOffSide, W.JumpOffUp, -h.WalkSpeed)
	return true
end

-- насколько сейчас включена поза на стене (0..1): Pose под ней свои позы гасит
function WallRun.poseWeight(): number
	return pose
end

-- с какой стороны стена (1 справа, -1 слева), последняя, на которой был
function WallRun.side(): number
	return poseSide
end

-- X плоскости последней стены в мире (ArmsIK кладёт на неё ладонь)
function WallRun.wallX(): number?
	return wallWorldX
end

function WallRun.start()
	RunService.PreSimulation:Connect(step)
	-- после Animator (он пишет Transform раньше), поэтому поза ложится поверх анимации
	RunService.PreSimulation:Connect(wallPose)
	RunService:BindToRenderStep("TR_WallRoll", Enum.RenderPriority.Camera.Value + 1, cameraRoll)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			if not WallRun.coyote() then
				jumpOff()
			end
		end
	end)
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		if State.get() == "countdown" then
			table.clear(used)
			detach()
		end
	end)
end

return WallRun
