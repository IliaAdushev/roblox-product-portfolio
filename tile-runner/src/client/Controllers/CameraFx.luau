-- «Живая» камера от первого лица. Собрано из того, как это делают в играх:
--   * качание в такт шагам (Mirror's Edge): на обычном беге почти незаметно, на скорости сильнее;
--     вверх-вниз дважды за цикл (каждый шаг), крен и рыскание раз за цикл
--   * просадка при приземлении на пружине: чем выше падал, тем глубже, потом сама возвращается
--   * крен при стрейфе: камера чуть ложится в сторону движения
--   * тряска по «травме» (GDC, Squirrel Eiserloh): удары копят trauma 0..1, тряска = trauma²
--     по плавному шуму (math.noise), гаснет сама. На большой скорости лёгкий постоянный «ветер»
--   * скольжение: камера опускается к полу, чуть кренится, обзор шире
--   * рывок после портала: обзор шире всё время рывка
--   * пыль и искры летят навстречу по краям экрана (в аду угли): глазу есть за что зацепиться
-- Настройка «Camera shake and sway» (TR_Set_Shake) выключает качание и тряску.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Fx = require(script.Parent.Parent.Fx)
local Pose = require(script.Parent.Pose)
local WallRun = require(script.Parent.WallRun)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local CameraFx = {}

local player = Players.LocalPlayer
local rad = math.rad

local dip = 0 -- просадка (stud, минус = вниз)
local pitch = 0 -- кивок (рад)
local slideDrop = 0
local slideRoll = 0
local strafeRoll = 0
local wasAir = false
local lastVy = 0
local t = 0
-- сдвиг, который мы добавили к камере в прошлом кадре. Камера Roblox берёт свой поворот
-- из прошлого кадра, поэтому перед ней сдвиг снимаем, иначе он копится (камера уезжает вниз)
local applied = CFrame.identity

-- частицы ветра: три полосы (слева, справа, сверху) впереди камеры
type Stream = { part: Part, pe: ParticleEmitter, offset: CFrame }
local streams: { Stream } = {}

local DUST = {
	School = { color = Color3.fromRGB(235, 232, 220), glow = 0.2 },
	Hell = { color = Color3.fromRGB(255, 180, 120), glow = 0.3 }, -- пепел, не яркие угли
	Parking = { color = Color3.fromRGB(255, 220, 180), glow = 0.3 },
	Forest = { color = Color3.fromRGB(255, 245, 190), glow = 0.5 }, -- пыльца в солнце
	Cave = { color = Color3.fromRGB(200, 170, 255), glow = 0.8 }, -- искры кристаллов
}

local function makeStreams()
	local cam = workspace.CurrentCamera
	for _, d in
		{
			{ CFrame.new(-12, 0, -32), Vector3.new(7, 20, 6) },
			{ CFrame.new(12, 0, -32), Vector3.new(7, 20, 6) },
			{ CFrame.new(0, 9, -32), Vector3.new(26, 4, 6) },
			{ CFrame.new(0, -7, -32), Vector3.new(26, 3, 6) },
		}
	do
		local p = Instance.new("Part")
		p.Name = "TR_WindStream"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Size = d[2]
		p.Parent = cam
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.EmissionDirection = Enum.NormalId.Back
		pe.Shape = Enum.ParticleEmitterShape.Box
		pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		pe.Orientation = Enum.ParticleOrientation.VelocityParallel
		pe.Squash = NumberSequence.new(2.5)
		pe.Size = NumberSequence.new(0.14, 0.06)
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(0.45, 0.75)
		pe.Rate = 0
		pe.LockedToPart = false
		pe.Parent = p
		table.insert(streams, { part = p, pe = pe, offset = d[1] })
	end
end

local function spring(x: number, v: number, k: number, d: number, dt: number): (number, number)
	-- несколько маленьких шагов, чтобы пружина не «взрывалась» на низком FPS
	local n = math.max(1, math.ceil(dt / (1 / 120)))
	local h = dt / n
	for _ = 1, n do
		v += (-k * x - d * v) * h
		x += v * h
	end
	return x, v
end

local function step(dt: number)
	dt = math.min(dt, 0.05)
	t += dt
	local cam = workspace.CurrentCamera
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	local onTrack = State.onTrack()
	local running = State.running()
	local shakeOn = player:GetAttribute("TR_Set_Shake") ~= false

	-- ветер по краям экрана
	local speed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
	local k = math.clamp((speed - Config.Move.BaseSpeed) / 40, 0, 1)
	local surging = (player:GetAttribute("TR_SurgeUntil") or 0) > workspace:GetServerTimeNow()
	local dust = DUST[player:GetAttribute("TR_Loc") or ""] or DUST.School
	for _, s in streams do
		s.part.CFrame = cam.CFrame * s.offset
		local rate = if running then 10 + 90 * k + (if surging then 160 else 0) else 0
		s.pe.Rate = rate
		local v = 28 + speed * 1.1 + (if surging then 40 else 0)
		s.pe.Speed = NumberRange.new(v * 0.8, v * 1.2)
		s.pe.Color = ColorSequence.new(dust.color)
		s.pe.LightEmission = dust.glow
	end

	if not onTrack or not h or not root then
		applied = CFrame.identity
		dip, pitch, slideDrop, Fx.dipVel, Fx.pitchVel, Fx.trauma = 0, 0, 0, 0, 0, 0
		Fx.back = 0
		State.fovExtra = 0
		return
	end

	-- приземление: просадка по скорости падения
	local vy = root.AssemblyLinearVelocity.Y
	local air = h.FloorMaterial == Enum.Material.Air
	-- с маленького прыжка почти незаметно, с высокого (падение на 2 плитки) заметно;
	-- выключается настройкой тряски (TR_Set_Shake), как и качание
	if wasAir and not air and lastVy < -12 and shakeOn then
		-- обычный прыжок на ту же высоту садится со скоростью ~50 (JumpPower), падение ниже быстрее
		local hard = math.clamp((-lastVy - 45) / 35, 0, 1)
		Fx.dip(1.5 + 12 * hard ^ 1.2)
		Fx.pitch(-0.2 - 1.4 * hard)
		if hard > 0.4 then
			Fx.addTrauma(0.15 * hard)
		end
	end
	wasAir = air
	lastVy = vy

	dip, Fx.dipVel = spring(dip, Fx.dipVel, 170, 17, dt)
	dip = math.clamp(dip, -1.8, 0.6)
	pitch, Fx.pitchVel = spring(pitch, Fx.pitchVel, 210, 20, dt)
	pitch = math.clamp(pitch, -0.12, 0.12)

	local sliding = State.sliding()
	slideDrop += ((if sliding then -Config.Slide.CameraDrop else 0) - slideDrop) * math.min(1, dt * 14)
	slideRoll += ((if sliding then -rad(4) else 0) - slideRoll) * math.min(1, dt * 10)
	-- в скольжении камера чуть назад и смотрит немного вниз: снизу видны свои ноги
	local sk = if Config.Slide.CameraDrop > 0 then -slideDrop / Config.Slide.CameraDrop else 0
	-- Surge держит обзор чуть шире; резкий толчок обзора и отъезд даёт Fx.kick в начале
	State.fovExtra = (if sliding then 8 else 0) + (if surging then 6 else 0)
	Fx.back *= math.exp(-dt * 6)

	-- крен при стрейфе (вправо = +X)
	local vx = root.AssemblyLinearVelocity.X
	local wantRoll = if running and not WallRun.isActive() then -math.clamp(vx / math.max(speed, 10), -1, 1) * rad(3.5) else 0
	strafeRoll += (wantRoll - strafeRoll) * math.min(1, dt * 6)

	-- качание в такт шагам
	local bobY, bobRoll, bobYaw = 0, 0, 0
	if shakeOn and running and not air and not sliding and not WallRun.isActive() then
		local ph = Pose.phase
		local a = 0.035 + 0.11 * k
		bobY = -a * (1 - math.abs(math.cos(ph))) * 1.6 + a * 0.5
		bobRoll = rad(0.35 + 0.9 * k) * math.sin(ph)
		bobYaw = rad(0.25 + 0.35 * k) * math.sin(ph)
	elseif shakeOn and State.get() == "countdown" then
		bobY = 0.04 * math.sin(t * 1.7) -- дыхание перед стартом
	end

	-- тряска: trauma² по плавному шуму + лёгкий ветер на скорости
	Fx.trauma = math.max(0, Fx.trauma - dt * 1.3)
	local floor = if running and not air then 0.16 * k + (if surging then 0.32 else 0) else 0
	local tr = math.max(Fx.trauma, floor)
	local sh = if shakeOn then tr * tr else 0
	local f = t * 24
	local shakeP = rad(3) * sh * math.noise(f, 1.3)
	local shakeY = rad(3) * sh * math.noise(f, 7.1)
	local shakeR = rad(4) * sh * math.noise(f, 13.7)

	local y = dip + slideDrop + bobY
	applied = CFrame.new(0, y, 1.2 * sk + Fx.back)
		* CFrame.Angles(pitch + shakeP - rad(14) * sk, bobYaw + shakeY, bobRoll + shakeR + strafeRoll + slideRoll)
	cam.CFrame = cam.CFrame * applied
end

function CameraFx.start()
	makeStreams()
	RunService:BindToRenderStep("TR_CameraFxUndo", Enum.RenderPriority.Camera.Value - 1, function()
		local cam = workspace.CurrentCamera
		if applied ~= CFrame.identity then
			cam.CFrame = cam.CFrame * applied:Inverse()
			applied = CFrame.identity
		end
	end)
	RunService:BindToRenderStep("TR_CameraFx", Enum.RenderPriority.Camera.Value + 2, step)
end

return CameraFx
