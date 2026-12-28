-- Камера сверху под углом. Дистанция растёт вместе с дырой (плавно), Q/E вращают, колесо приближает.
-- Туман тоже по размеру: маленькой дыре мир вокруг, далёкое скрыто.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local CameraController = {}

local Hole
local View
local WorldRenderer
local yaw = 0
local zoom = 1
local shownSize = Config.StartSize
local shakeAmt = 0

-- тряска камеры (сила в долях дистанции), затухает сама
function CameraController.shake(amount: number)
	shakeAmt = math.min(shakeAmt + amount, 0.12)
end

function CameraController.init(_, controllers)
	Hole = controllers.HoleController
	View = controllers.View
	WorldRenderer = controllers.WorldRenderer
end

function CameraController.start()
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 60
	shownSize = Hole.size()
	-- при смене масштаба вида мир и камера уменьшаются вместе, скачка не видно

	UserInputService.InputChanged:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			zoom = math.clamp(zoom * (1 - input.Position.Z * 0.1), 0.6, 1.6)
		end
	end)

	RunService:BindToRenderStep("HoleCamera", Enum.RenderPriority.Camera.Value, function(dt)
		cam.CameraType = Enum.CameraType.Scriptable
		if UserInputService:IsKeyDown(Enum.KeyCode.Q) then
			yaw += dt * 1.5
		elseif UserInputService:IsKeyDown(Enum.KeyCode.E) then
			yaw -= dt * 1.5
		end

		-- плавный отъезд: догоняем реальный размер по логарифму
		local target = Hole.size()
		local k = 1 - math.exp(-dt * 3)
		shownSize = math.exp(math.log(shownSize) + (math.log(target) - math.log(shownSize)) * k)

		local viewSize = View.len(shownSize)
		local dist = viewSize * Config.CameraDistance * zoom
		local pitch = math.rad(Config.CameraPitch)
		local p = Hole.pos
		local focus = View.toRender(p.X, Config.GroundY, p.Y)
		local back = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
		local eye = focus + back * math.cos(pitch) * dist + Vector3.new(0, math.sin(pitch) * dist, 0)
		if shakeAmt > 0.001 then
			local r = dist * shakeAmt
			eye += Vector3.new((math.random() - 0.5) * r, (math.random() - 0.5) * r, (math.random() - 0.5) * r)
			shakeAmt *= math.exp(-dt * 8)
		end
		cam.CFrame = CFrame.lookAt(eye, focus)

		Lighting.FogColor = WorldRenderer.fogColor
		-- белёсая дымка вдаль, как в референсе
		Lighting.FogStart = viewSize * 26
		Lighting.FogEnd = viewSize * 60
	end)
end

return CameraController
