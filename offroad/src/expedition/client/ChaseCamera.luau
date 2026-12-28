--!strict
-- Камера сзади машины, как в over the hill: следует за курсом машины.
-- Крутится мышью без кнопок (курсор спрятан по центру, как в машинных играх), тачпадом
-- (свайп двумя пальцами, щипок), правым стиком, пальцем; приближение колесом/щипком.
-- Через 1.5 с без ввода, если едем, сама возвращается за машину. Не проходит сквозь стены.
-- Курсор свободен, пока держишь Alt или открыто окно (GuiObject с атрибутом Modal = true).
-- При заднем ходе НЕ разворачивается сама (жалоба на официальный гоночный шаблон).

local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local ChaseCamera = {}

local camera = workspace.CurrentCamera
local player = Players.LocalPlayer

local yawOffset = 0 -- поворот камеры игроком относительно курса машины, рад
local pitch = math.rad(16)
local PITCH_MIN, PITCH_MAX = math.rad(-10), math.rad(50)
local distance = 30
local MIN_DIST, MAX_DIST = 14, 70
local RETURN_AFTER = 1.5 -- с без ввода
local lastManual = -math.huge
local smoothedYaw: number? = nil
local stick = Vector2.zero
local active = false
local smoothedTarget: Vector3? = nil
local shakeAmount = 0
local cursorFree = false
-- камера планирования (выбран инструмент): выше и дальше, курсор свободен (наводишь им),
-- крутить камеру правой кнопкой или тачпадом
local planning = false
local savedPitch, savedDistance = pitch, distance

local function turn(dx: number, dy: number)
	yawOffset -= dx
	pitch = math.clamp(pitch + dy, PITCH_MIN, PITCH_MAX)
	lastManual = os.clock()
end

-- Открыто ли окно, которому нужен курсор (карта, итоги, магазин...). Проверяем раз в 0.25 с.
local modalCache, modalCheckedAt = false, 0
local function modalOpen(): boolean
	local now = os.clock()
	if now - modalCheckedAt < 0.25 then
		return modalCache
	end
	modalCheckedAt = now
	modalCache = false
	local gui = player:FindFirstChildOfClass("PlayerGui")
	if gui then
		for _, d in gui:GetDescendants() do
			if d:IsA("GuiObject") and d:GetAttribute("Modal") == true and d.Visible then
				local sg = d:FindFirstAncestorOfClass("ScreenGui")
				if sg and sg.Enabled then
					modalCache = true
					break
				end
			end
		end
	end
	return modalCache
end

local function wantCursor(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightAlt)
		or modalOpen()
		or planning
end

UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stick = Vector2.zero
	end
end)
UserInputService.InputChanged:Connect(function(input, processed)
	if not active then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		if not cursorFree or (planning and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)) then
			turn(input.Delta.X * 0.005, input.Delta.Y * 0.004)
		end
	elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
		distance = math.clamp(distance * (1 - input.Position.Z * 0.1), MIN_DIST, MAX_DIST)
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stick = Vector2.new(input.Position.X, input.Position.Y)
	end
end)
-- Тачпад Mac: свайп двумя пальцами крутит, щипок приближает
UserInputService.PointerAction:Connect(function(_wheel, pan, pinch, processed)
	if not active or processed then
		return
	end
	if pan.Magnitude > 0 then
		turn(pan.X * 0.006, pan.Y * 0.005)
	end
	if pinch ~= 0 then
		distance = math.clamp(distance * (1 - pinch * 0.6), MIN_DIST, MAX_DIST)
	end
end)
-- Палец: тянем по пустому месту экрана
UserInputService.TouchPan:Connect(function(_touches, translation, _velocity, _state, processed)
	if not active or processed then
		return
	end
	turn(translation.X * 0.0004, translation.Y * 0.0003)
end)
UserInputService.TouchPinch:Connect(function(_touches, scale, _velocity, _state, processed)
	if not active or processed then
		return
	end
	distance = math.clamp(distance / math.max(scale, 0.5) ^ 0.05, MIN_DIST, MAX_DIST)
end)

local function angleLerp(a: number, b: number, t: number): number
	local d = (b - a + math.pi) % (2 * math.pi) - math.pi
	return a + d * t
end

function ChaseCamera.setActive(on: boolean)
	active = on
	if on then
		camera.CameraType = Enum.CameraType.Scriptable
	else
		camera.CameraType = Enum.CameraType.Custom
		smoothedYaw = nil
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

function ChaseCamera.setPlanning(on: boolean)
	if on == planning then
		return
	end
	planning = on
	if on then
		savedPitch, savedDistance = pitch, distance
		pitch = math.max(pitch, math.rad(38))
		distance = math.max(distance, 44)
	else
		pitch, distance = savedPitch, savedDistance
	end
end

-- Встряска камеры (удар, натяжение троса): сила 0..1, затухает сама
function ChaseCamera.shake(amount: number)
	shakeAmount = math.max(shakeAmount, amount)
end

local isStudio = game:GetService("RunService"):IsStudio()

function ChaseCamera.update(dt: number, car: Model, speed: number)
	-- Studio: смотреть на карту из любой точки (атрибут игрока OR_DebugCam = CFrame)
	local debugCam = if isStudio then player:GetAttribute("OR_DebugCam") else nil
	if typeof(debugCam) == "CFrame" then
		camera.CFrame = debugCam
		return
	end
	local root = car.PrimaryPart
	if not root then
		return
	end
	-- курсор: спрятан по центру (мышь крутит камеру), свободен с Alt или при открытом окне
	cursorFree = wantCursor() or not UserInputService.MouseEnabled
	if UserInputService.MouseEnabled then
		local dragging = planning and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
		UserInputService.MouseBehavior = if dragging
			then Enum.MouseBehavior.LockCurrentPosition
			elseif cursorFree then Enum.MouseBehavior.Default
			else Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = cursorFree
	end
	if stick.Magnitude > 0.15 then
		turn(stick.X * dt * 2.4, -stick.Y * dt * 1.2)
	end
	-- Через 1.5 с без ввода камера сама возвращается назад, если едем вперёд (стоя не дёргается)
	if not planning and os.clock() - lastManual > RETURN_AFTER and speed > 1.5 then
		yawOffset = angleLerp(yawOffset, 0, math.min(1, dt * 1.5))
	end

	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	local carYaw = if flat.Magnitude > 0.05 then math.atan2(-flat.X, -flat.Z) else (smoothedYaw or 0)
	if smoothedYaw == nil then
		smoothedYaw = carYaw
	end
	smoothedYaw = angleLerp(smoothedYaw :: number, carYaw, math.min(1, dt * 3))
	local yaw = (smoothedYaw :: number) + yawOffset

	-- камера чуть отстаёт от машины: чувствуется, что машина тяжёлая и её качает
	local rawTarget = root.Position + Vector3.new(0, 4, 0)
	if smoothedTarget == nil or ((smoothedTarget :: Vector3) - rawTarget).Magnitude > 40 then
		smoothedTarget = rawTarget
	end
	smoothedTarget = (smoothedTarget :: Vector3):Lerp(rawTarget, 1 - math.exp(-dt * 9))
	local target = smoothedTarget :: Vector3
	local rot = CFrame.fromEulerAnglesYXZ(-pitch, yaw, 0)
	local desired = target + rot:VectorToWorldSpace(Vector3.new(0, 0, distance))

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { car }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	local vehicles = workspace:FindFirstChild("Vehicles")
	if vehicles then
		table.insert(ignore, vehicles)
	end
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local offset = desired - target
	local hit = workspace:Raycast(target, offset, params)
	local camPos = desired
	if hit then
		camPos = hit.Position - offset.Unit * 1.5
	end
	local cf = CFrame.lookAt(camPos, target)
	if shakeAmount > 0.001 then
		local t = os.clock() * 31
		local a = shakeAmount * 0.6
		cf *= CFrame.new(math.noise(t, 0.3) * a, math.noise(0.7, t) * a, 0) * CFrame.Angles(math.noise(t, 1.9) * a * 0.03, math.noise(2.3, t) * a * 0.03, 0)
		shakeAmount *= math.exp(-dt * 6)
	end
	camera.CFrame = cf
end

return ChaseCamera
