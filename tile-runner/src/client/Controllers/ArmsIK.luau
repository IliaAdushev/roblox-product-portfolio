-- Руки аватара от первого лица (как в Grace): видны НАСТОЯЩИЕ руки персонажа (его одежда, цвет,
-- размеры), а не отдельные руки у камеры. Чтобы они не торчали вбок, их суставы (плечо и локоть)
-- ставит IK из двух костей: для каждой руки задано, где на экране должна быть кисть, и плечо с
-- локтем поворачиваются так, чтобы кисть оказалась там (локоть смотрит вниз-наружу).
-- Позы как в Dying Light (разбор с кадрами в pm/refs/dying-light-arms.md):
--   бег        руки по очереди ходят по кругу в такт шагам: вперёд-вверх до нижней трети экрана
--              сбоку от центра, назад-вниз за край кадра. На скорости размах шире
--   прыжок     при отрыве одна рука выбрасывается вперёд-вверх, к приземлению обе вниз-вперёд,
--              на приземлении короткое пружинение
--   скольжение правая рука впереди для равновесия, левая сзади у пола
--   стена      ладонь со стороны стены лежит на стене, вторая рука работает как на бегу
--   удар       правый кулак к центру экрана; рывок и Surge: руки прижаты назад (из кадра)
-- Переходы между позами плавные (~0.1 с). Предплечья и кисти от первого лица тоньше (thin).
-- Место кисти задаётся в долях экрана (x от -1 слева до 1 справа, y от -1 снизу до 1 сверху),
-- а глубину IK подбирает сам: точка на луче из камеры, до которой рука дотягивается почти прямой.
-- Работает с любым R15 (длины костей берутся из суставов персонажа). Только у себя на экране
-- и только от первого лица: другие игроки видят обычные анимации бега Roblox.
-- Вызывает Pose в конце своего шага (после всех поз тела), поэтому руки ложатся поверх.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local WallRun = require(script.Parent.WallRun)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local ArmsIK = {}

local player = Players.LocalPlayer

-- насколько рука выпрямлена (доля длины): меньше = локоть согнут сильнее, кисть ближе к камере
local REACH = 0.94
local PUNCH_HIT = 0.13
-- куда смотрит локоть (в осях камеры, x наружу): вниз-наружу и чуть вперёд
local POLE = Vector3.new(0.2, -1, 0.15) -- локоть под кистью: предплечье идёт снизу вверх
local SLIDE_ARM_R = Vector2.new(-0.5, -0.7) -- где правая кисть на скольжении
local HAND_VIEW = 0.8 -- насколько кисть повёрнута широкой стороной к камере (0 = только сгиб вверх)
local RUN_BACK = Vector2.new(0.7, -2.3) -- где кисть внизу шага (за нижним краем, снаружи от цифр)
local RUN_FRONT = Vector2.new(0.58, -0.9) -- где кулак на пике шага (доли экрана, см. docs/arms-rule.md)
local HAND_UP = 1.4 -- насколько кисть согнута вверх (0 = по прямой с предплечьем) -- как Pose.PUNCH_HIT (кулак долетел)

ArmsIK.active = false
local arm: { [number]: Vector2 } = {} -- текущее место кисти на экране (сглаженное)
local landDip = 0
local wasAir = false
local lastVy = 0
-- камера в осях корня, снятая в кадре отрисовки. Pose (и мы) работаем до физики, а на низком FPS
-- физика делает несколько шагов за кадр: тело уезжает вперёд, а камера стоит до следующего кадра.
-- Считая от неё, руки улетали бы за кадр; относительно тела камера же держится ровно
local camRel: CFrame? = nil

-- C0 / C1 сустава: у Motor6D свои, у AnimationConstraint это вложения
local function frames(j: any): (CFrame, CFrame, BasePart?)
	if j:IsA("Motor6D") then
		return j.C0, j.C1, j.Part0
	end
	local a0, a1 = j.Attachment0, j.Attachment1
	if a0 and a1 then
		return a0.CFrame, a1.CFrame, a0.Parent :: BasePart
	end
	return CFrame.identity, CFrame.identity, nil
end

-- поворот, переводящий вектор a в вектор b
local function rotBetween(a: Vector3, b: Vector3): CFrame
	a, b = a.Unit, b.Unit
	local axis = a:Cross(b)
	local d = math.clamp(a:Dot(b), -1, 1)
	if axis.Magnitude < 1e-5 then
		if d > 0 then
			return CFrame.identity
		end
		local perp = if math.abs(a.X) < 0.9 then Vector3.xAxis else Vector3.yAxis
		return CFrame.fromAxisAngle(a:Cross(perp).Unit, math.pi)
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(d))
end

---------------------------------------------------------------- где кисть на экране

local function v2(x: number, y: number): Vector2
	return Vector2.new(x, y)
end

-- бег, как в Dying Light: рука ходит по кругу. Вперёд-вверх по внутренней дуге до нижней трети
-- экрана сбоку от центра, назад-вниз по внешней дуге за нижний край кадра. a = 0 сзади, 1 впереди;
-- g < 0 рука идёт вперёд, g > 0 назад. Чем быстрее (k), тем выше пик и дальше назад
local function runPose(s: number, a: number, g: number, k: number): Vector2
	-- a² : рука дольше внизу за кадром и коротко выныривает на пике (как в Dying Light, где
	-- большую часть времени рук не видно)
	a = a * a
	a = a * a * (3 - 2 * a)
	-- правило рук (docs/arms-rule.md): рука выходит СНИЗУ (не из угла), предплечье почти
	-- вертикально, на пике виден только кулак в нижней части экрана сбоку от спидометра
	local b = player:GetAttribute("TR_DevArmBack") or RUN_BACK
	local back = v2(s * b.X, b.Y)
	-- правее цепочки трюков (она до ~63% ширины). TR_DevArmFront (только MCP) для подбора
	local f = player:GetAttribute("TR_DevArmFront") or RUN_FRONT
	local front = v2(s * f.X, f.Y + 0.05 * k)
	return back:Lerp(front, a) + v2(s * 0.03 * g, -0.06 * g)
end

local function punchWeight(t: number): (number, number)
	if t < 0 then
		return 0, 0
	elseif t < 0.07 then
		return t / 0.07, 0
	elseif t < PUNCH_HIT then
		return 1, 1 - (1 - (t - 0.07) / (PUNCH_HIT - 0.07)) ^ 3
	elseif t < 0.25 then
		return 1, 1
	elseif t < 0.42 then
		return 1 - (t - 0.25) / 0.17, 1
	end
	return 0, 0
end

-- позы рук и их веса: переходы между позами плавные (вес догоняет цель за ~0.1 с),
-- а внутри позы рука идёт за целью сразу, без запаздывания (иначе размах на бегу съедается)
local POSES = { "idle", "stun", "slide", "dash", "air", "run" }
local weight: { [string]: number } = { idle = 1, stun = 0, slide = 0, dash = 0, air = 0, run = 0 }
local jumpAt = 0
local throwSide = 1 -- какая рука выброшена вперёд в прыжке

local function current(air: boolean, now: number): string
	-- тест: TR_DevArmPose (ставит только MCP) держит одну позу для раскадровки
	local force = player:GetAttribute("TR_DevArmPose")
	if force then
		return force
	end
	-- (TR_DevArmPose вместе с ним гасит стену и удар, см. target: раскадровка чистой позы)
	local surging = (player:GetAttribute("TR_SurgeUntil") or 0) > workspace:GetServerTimeNow()
	if not State.running() then
		return "idle"
	elseif State.stunned() then
		return "stun"
	elseif State.sliding() then
		return "slide"
	elseif now < State.dashUntil or surging then
		return "dash"
	elseif air then
		return "air"
	end
	return "run"
end

local function poseAt(name: string, s: number, phase: number, now: number, k: number, vy: number): Vector2
	if name == "idle" then
		return v2(s * 0.38, -0.95 + 0.02 * math.sin(now * 1.7)) -- отсчёт: кулаки у нижнего края
	elseif name == "stun" then
		return v2(s * 0.5, -0.15 + 0.05 * math.sin(now * 18 + s))
	elseif name == "slide" then
		-- корпус на скольжении сдвинут влево (Pose): правая рука впереди для равновесия,
		-- левая сзади у пола (за краем кадра)
		return if s > 0 then player:GetAttribute("TR_DevSlideArm") or SLIDE_ARM_R else v2(-0.95, -1.6)
	elseif name == "dash" then
		return v2(s * 0.95, -1.7) -- руки прижаты назад, из кадра
	elseif name == "air" then
		-- отрыв: одна рука выбрасывается вперёд-вверх, вторая назад; к приземлению обе
		-- тянутся вниз-вперёд (вниз = падаем быстрее)
		local t = now - jumpAt
		local throw = math.clamp(1 - (t - 0.3) / 0.25, 0, 1) * math.clamp(t / 0.08, 0, 1)
		-- рука вперёд выше и шире, чем на бегу, но снаружи от цифр внизу (правило рук)
		local p = if s == throwSide then v2(s * 0.55, -0.55) else v2(s * 0.6, -1.8)
		local reach = v2(s * 0.55, -0.88)
		local down = math.clamp((-vy - 4) / 20, 0, 1)
		local free = reach:Lerp(v2(s * 0.6, -1.4), 1 - down)
		return free:Lerp(p, throw)
	end
	local lp = phase + (if s > 0 then 0 else math.pi)
	return runPose(s, (1 - math.sin(lp)) / 2, math.cos(lp), k)
end

local function target(s: number, phase: number, now: number, vy: number): Vector2
	local speed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
	local k = math.clamp((speed - Config.Move.BaseSpeed) / 40, 0, 1)
	local sum, w = 0, Vector2.zero
	for _, name in POSES do
		local wt = weight[name]
		if wt > 0.001 then
			w += poseAt(name, s, phase, now, k, vy) * wt
			sum += wt
		end
	end
	w = if sum > 0 then w / sum else v2(s * 0.38, -0.95)
	local clean = player:GetAttribute("TR_DevArmPose") ~= nil -- тест: только заданная поза
	local wall = if clean then 0 else WallRun.poseWeight()
	if wall > 0.01 then
		-- на стене: рука со стороны стены ложится ладонью на стену (её ставит wallHand),
		-- вторая работает как на бегу, чаще
		local side = WallRun.side()
		if s ~= side then
			local lp = now * 11 + math.pi
			w = w:Lerp(runPose(s, (1 - math.sin(lp)) / 2, math.cos(lp), k), wall)
		end
	end
	local pw, ext = punchWeight(if clean then -1 else now - State.punchAt)
	if pw > 0.001 then
		local pp = if s > 0 then v2(0.6, -0.9):Lerp(v2(0.26, -0.22), ext) else v2(-0.85, -1.5)
		w = w:Lerp(pp, pw)
	end
	return w + v2(0, landDip)
end

---------------------------------------------------------------- IK

-- точка на луче из камеры (через dirCam), до которой от плеча S ровно R (дальняя), иначе ближайшая
local function reachPoint(origin: Vector3, dir: Vector3, s: Vector3, r: number): Vector3
	local oc = origin - s
	local b = oc:Dot(dir)
	local c = oc:Dot(oc) - r * r
	local disc = b * b - c
	if disc < 0 then
		return origin + dir * math.max(0.3, -b)
	end
	return origin + dir * math.max(0.3, -b + math.sqrt(disc))
end

-- всё считаем в осях корня персонажа (HumanoidRootPart): камера и тело едут вместе с ним,
-- поэтому результат не отстаёт на кадр. torsoL = верхняя часть тела в этом кадре (после поз Pose)
local function solveArm(
	joints: { [string]: any },
	side: string,
	s: number,
	screen: Vector2,
	cam: Camera,
	camL: CFrame,
	torsoL: CFrame,
	onWall: Vector3?,
	wallW: number
)
	local sh, el, wr = joints[side .. "Shoulder"], joints[side .. "Elbow"], joints[side .. "Wrist"]
	if not sh or not el then
		return
	end
	local c0s, c1s = frames(sh)
	local c0e, c1e = frames(el)
	local c0w = if wr then (frames(wr)) else c0e
	-- длины костей из суставов: плечо→локоть (в верхней руке), локоть→запястье (в предплечье)
	local l1 = (c0e.Position - c1s.Position).Magnitude
	local l2 = if wr then (c0w.Position - c1e.Position).Magnitude else l1
	local J = torsoL * c0s -- сустав плеча (до поворота)
	local S = J.Position
	-- луч из камеры через нужную точку экрана
	local tanV = math.tan(math.rad(cam.FieldOfView) / 2)
	local vp = cam.ViewportSize
	local aspect = if vp.Y > 0 then vp.X / vp.Y else 16 / 9
	local camCf = camL
	local dirCam = Vector3.new(screen.X * tanV * aspect, screen.Y * tanV, -1).Unit
	local dir = camCf:VectorToWorldSpace(dirCam)
	local T = reachPoint(camCf.Position, dir, S, (l1 + l2) * (player:GetAttribute("TR_DevReach") or REACH))
	if onWall and wallW > 0 then
		-- ладонь на стене: точка на стене впереди плеча (не дальше, чем достаёт рука)
		local d = onWall - S
		if d.Magnitude > (l1 + l2) * 0.97 then
			d = d.Unit * (l1 + l2) * 0.97
		end
		T = T:Lerp(S + d, wallW)
	end
	-- треугольник плечо-локоть-запястье, локоть смотрит вниз-наружу
	local d = math.clamp((T - S).Magnitude, 0.05, l1 + l2 - 0.01)
	local n = (T - S).Unit
	local pv = player:GetAttribute("TR_DevPole") or POLE
	local pole = camCf:VectorToWorldSpace(Vector3.new(s * pv.X, pv.Y, pv.Z))
	local u = pole - n * pole:Dot(n)
	u = if u.Magnitude > 1e-4 then u.Unit else camCf.UpVector * -1
	local cosA = math.clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1)
	local a = math.acos(cosA)
	local E = S + n * (l1 * math.cos(a)) + u * (l1 * math.sin(a))
	local W = S + n * d

	-- плечо: вектор плечо→локоть в осях верхней руки повернуть на нужный
	local restUp = c1s:Inverse():VectorToWorldSpace(c0e.Position - c1s.Position)
	local wantUp = J:VectorToObjectSpace(E - S)
	local tShoulder = rotBetween(restUp, wantUp)
	sh.Transform = tShoulder
	local upper = J * tShoulder * c1s:Inverse() -- новая верхняя рука
	-- локоть: вектор локоть→запястье в осях предплечья повернуть на нужный
	local J2 = upper * c0e
	local restLow = c1e:Inverse():VectorToWorldSpace(c0w.Position - c1e.Position)
	local wantLow = J2:VectorToObjectSpace(W - E)
	local tElbow = rotBetween(restLow, wantLow)
	el.Transform = tElbow
	if wr then
		-- кисть: рука смотрит от камеры, и кисть по прямой пряталась бы за концом рукава.
		-- Сгибаем её вверх (к верху экрана), как кулак бегуна: так она видна над рукавом
		local _, c1w = frames(wr)
		local lower = J2 * tElbow * c1e:Inverse()
		local J3 = lower * c0w
		local fore = (W - E).Unit
		local handDir = (camCf.UpVector * (player:GetAttribute("TR_DevHandUp") or HAND_UP) + fore).Unit
		-- у блочного аватара кисть плоская (1 × 0.3 × 1): сбоку видно только ребро. Поворачиваем
		-- её широкой стороной к камере, тогда у конца рукава виден квадрат кулака
		local view = (W - camCf.Position).Unit
		handDir = handDir:Lerp(view, player:GetAttribute("TR_DevHandView") or HAND_VIEW).Unit
		local restHand = c1w:Inverse():VectorToWorldSpace(Vector3.new(0, -1, 0))
		wr.Transform = rotBetween(restHand, J3:VectorToObjectSpace(handDir))
	end
end

-- от первого лица руки аватара тоньше: у блочного аватара предплечье толщиной в 1 stud, у камеры
-- это пол-экрана. У человека рука раза в три тоньше относительно длины, поэтому делаем предплечья
-- и кисти тоньше (длина та же, суставы на месте). Только у себя на экране: Size, поменянный
-- на клиенте, другим игрокам не виден. Вне забега возвращаем как было
local THIN_ARM = 0.36 -- толщина предплечья (stud)
local THIN_HAND = 0.42 -- ширина кисти (кулак чуть шире предплечья)
local original: { [BasePart]: Vector3 } = {}

local function thin(c: Model, on: boolean)
	for _, n in { "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand" } do
		local p = c:FindFirstChild(n) :: BasePart?
		if p then
			if on and not original[p] then
				original[p] = p.Size
				local w = if string.find(n, "Hand") then THIN_HAND else THIN_ARM
				p.Size = Vector3.new(math.min(w, p.Size.X), p.Size.Y, math.min(w, p.Size.Z))
			elseif not on and original[p] then
				p.Size = original[p]
				original[p] = nil
			end
		end
	end
end

local thinOf: Model? = nil

-- вызывает Pose в конце шага (до физики); joints = суставы персонажа по именам.
-- Ставить суставы позже (в кадре отрисовки) бесполезно: Roblox рисует позу из этого шага
function ArmsIK.apply(joints: { [string]: any }, phase: number, dt: number)
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	ArmsIK.active = State.onTrack() and player.CameraMode == Enum.CameraMode.LockFirstPerson and h ~= nil
	if thinOf and (thinOf ~= c or not ArmsIK.active) then
		thin(thinOf, false)
		thinOf = nil
	end
	if not ArmsIK.active or not h or not root or not c then
		table.clear(arm)
		return
	end
	if not thinOf then
		thinOf = c
		thin(c, true)
	end
	dt = math.min(dt, 0.05)
	local now = os.clock()
	-- тест: атрибут TR_DevArmPhase (ставит только MCP) замораживает фазу шага для скриншота
	phase = player:GetAttribute("TR_DevArmPhase") or phase
	local vy = root.AssemblyLinearVelocity.Y
	local air = h.FloorMaterial == Enum.Material.Air
	if air and not wasAir then
		-- отрыв: вперёд выбрасывается рука, противоположная ноге, что впереди
		jumpAt = now
		throwSide = if math.sin(phase) > 0 then -1 else 1
	end
	if wasAir and not air and lastVy < -8 then
		landDip = -math.clamp(0.06 + (-lastVy - 45) / 140, 0.06, 0.3)
	end
	wasAir = air
	lastVy = vy
	landDip += (0 - landDip) * math.min(1, dt * 9)
	local devT = player:GetAttribute("TR_DevJumpT") -- тест: сколько секунд с отрыва (раскадровка)
	if devT then
		jumpAt = now - devT
		vy = player:GetAttribute("TR_DevVy") or vy
	end
	local cur = current(air, now)
	for _, name in POSES do
		local want = if name == cur then 1 else 0
		weight[name] += (want - weight[name]) * math.min(1, dt * 11)
	end
	local cam = workspace.CurrentCamera
	local camL = camRel or root.CFrame:ToObjectSpace(cam.CFrame)
	-- верх тела в осях корня по суставам Root и Waist с уже выставленными позами
	local rj, wj = joints.Root, joints.Waist
	if not rj or not wj then
		return
	end
	local r0, r1 = frames(rj)
	local w0, w1 = frames(wj)
	local torsoL = r0 * rj.Transform * r1:Inverse() * w0 * wj.Transform * w1:Inverse()
	-- стена: точка на ней впереди и чуть выше плеча (в осях корня)
	local wallW = if player:GetAttribute("TR_DevArmPose") then 0 else WallRun.poseWeight()
	local wallX = WallRun.wallX()
	local onWall: Vector3? = nil
	if wallW > 0.01 and wallX then
		local camW = root.CFrame * camL
		local p = Vector3.new(wallX, camW.Position.Y - 0.2, root.Position.Z - 2.4)
		onWall = root.CFrame:PointToObjectSpace(p)
	end
	local punching = now - State.punchAt < 0.25
	for s, side in { [1] = "Right", [-1] = "Left" } do
		local want = target(s, phase, now, vy)
		local cur2 = arm[s] or want
		-- удар быстрее, остальное и так плавно по весам поз
		cur2 = cur2:Lerp(want, math.min(1, dt * (if punching and s > 0 then 60 else 30)))
		arm[s] = cur2
		local ww = if s == WallRun.side() then wallW else 0
		solveArm(joints, side, s, cur2, cam, camL, torsoL, onWall, ww)
	end
end

function ArmsIK.start()
	-- после камеры Roblox и наших эффектов камеры (Camera + 2)
	RunService:BindToRenderStep("TR_ArmsCam", Enum.RenderPriority.Camera.Value + 3, function()
		local c = player.Character
		local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		camRel = if root then root.CFrame:ToObjectSpace(workspace.CurrentCamera.CFrame) else nil
	end)
end

return ArmsIK
