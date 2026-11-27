-- Камера: в забеге от первого лица (видны свои руки и ноги аватара), в лобби обычная от третьего.
-- На скорости угол обзора расширяется, чтобы скорость чувствовалась.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Camera = {}

local player = Players.LocalPlayer
local BASE_FOV = 72
local MAX_FOV = 100

local firstPerson = false

local function setFirstPerson(on: boolean, force: boolean?)
	if on == firstPerson and not force then
		return
	end
	firstPerson = on
	if on then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	else
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMinZoomDistance = 0.5
		player.CameraMaxZoomDistance = 20
		local cam = workspace.CurrentCamera
		cam.FieldOfView = BASE_FOV
		-- после первого лица камера остаётся в голове: отодвигаем
		task.defer(function()
			player.CameraMinZoomDistance = 10
			task.wait()
			player.CameraMinZoomDistance = 0.5
		end)
	end
	local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if h then
		-- камера чуть впереди головы, чтобы смотреть не изнутри туловища
		h.CameraOffset = if on then Vector3.new(0, 0, -1) else Vector3.zero
	end
end

-- от первого лица Roblox прячет всё тело; возвращаем предплечья, кисти и ноги (руки аватара
-- ставит ArmsIK, чтобы шли из нижних углов). Плечи и туловище не показываем: у камеры они
-- закрывают пол-экрана.
local VISIBLE = {
	LowerArm = true,
	Hand = true,
	UpperLeg = true,
	LowerLeg = true,
	Foot = true,
	LowerTorso = true,
	-- R6
	["Left Leg"] = true,
	["Right Leg"] = true,
}

local function isVisiblePart(name: string): boolean
	if VISIBLE[name] then
		return true
	end
	local stripped = string.gsub(name, "^Left", "")
	stripped = string.gsub(stripped, "^Right", "")
	return VISIBLE[stripped] == true
end

local function showBody()
	local c = player.Character
	if not c then
		return
	end
	local cam = workspace.CurrentCamera.CFrame.Position
	for _, d in c:GetChildren() do
		if d:IsA("BasePart") and isVisiblePart(d.Name) then
			-- рука у самой камеры закрыла бы пол-экрана: такую плавно прячем
			local near = 0
			if string.find(d.Name, "Arm") then
				near = math.clamp(1 - ((d.Position - cam).Magnitude - 1.1) / 0.3, 0, 1)
			elseif string.find(d.Name, "Hand") then
				near = math.clamp(1 - ((d.Position - cam).Magnitude - 0.85) / 0.35, 0, 1)
			end
			-- на скольжении таз выезжает вперёд камеры и лёг бы на спидометр
			if d.Name == "LowerTorso" and State.sliding() then
				near = 1
			end
			d.LocalTransparencyModifier = near
		end
	end
end

function Camera.start()
	player.CharacterAdded:Connect(function()
		setFirstPerson(State.onTrack(), true) -- новый персонаж: применить заново
	end)
	RunService:BindToRenderStep("TR_Camera", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local on = State.onTrack()
		setFirstPerson(on)
		if not on then
			return
		end
		showBody()
		local speed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
		local target =
			math.clamp(BASE_FOV + (speed - Config.Move.BaseSpeed) * 0.9, BASE_FOV, MAX_FOV)
		if player:GetAttribute("TR_Set_SpeedFov") == false then
			target = BASE_FOV -- настройка: без расширения обзора на скорости
		end
		-- скольжение и рывок расширяют обзор сверху (ставит CameraFx)
		target = math.min(target + State.fovExtra, MAX_FOV + 14)
		local cam = workspace.CurrentCamera
		cam.FieldOfView += (target - cam.FieldOfView) * math.min(1, dt * 3)
	end)
end

return Camera
