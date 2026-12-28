-- Своя дыра: ввод и движение. Двигаемся сразу на клиенте, сервер только проверяет.
-- Управление: WASD/стрелки относительно камеры; зажать ЛКМ или палец: ехать в сторону курсора от дыры.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Net = require(Shared.Net)
local WorldGen = require(Shared.WorldGen)

local player = Players.LocalPlayer

local HoleController = {}
HoleController.pos = Vector2.zero -- X, Z на земле
HoleController.moving = false

local View
local pointerDown = false
local pointerPos = Vector2.zero

function HoleController.size(): number
	return player:GetAttribute("HoleSize") or Config.StartSize
end

function HoleController.world()
	return Growth.world(workspace:GetAttribute("H_World"))
end

local KEYS = {
	[Enum.KeyCode.W] = Vector2.new(0, 1),
	[Enum.KeyCode.Up] = Vector2.new(0, 1),
	[Enum.KeyCode.S] = Vector2.new(0, -1),
	[Enum.KeyCode.Down] = Vector2.new(0, -1),
	[Enum.KeyCode.A] = Vector2.new(-1, 0),
	[Enum.KeyCode.Left] = Vector2.new(-1, 0),
	[Enum.KeyCode.D] = Vector2.new(1, 0),
	[Enum.KeyCode.Right] = Vector2.new(1, 0),
}

-- направление движения в мире (X, Z), длина 0..1
local function moveDir(): Vector2
	local cam = workspace.CurrentCamera
	local look = cam.CFrame.LookVector
	local fwd = Vector2.new(look.X, look.Z)
	if fwd.Magnitude < 1e-3 then
		return Vector2.zero
	end
	fwd = fwd.Unit
	local right = Vector2.new(-fwd.Y, fwd.X)

	local input = Vector2.zero
	if not UserInputService:GetFocusedTextBox() then
		for key, v in KEYS do
			if UserInputService:IsKeyDown(key) then
				input += v
			end
		end
	end
	if input.Magnitude > 0 then
		input = input.Unit
		return fwd * input.Y + right * input.X
	end
	-- тест в Studio: направление из атрибута игрока (ставится скриптом, клавиши не нужны)
	local dev = RunService:IsStudio() and player:GetAttribute("H_DevDir")
	if typeof(dev) == "Vector2" and dev.Magnitude > 0 then
		return dev.Unit
	end

	if pointerDown then
		-- от дыры на экране к курсору
		local p = HoleController.pos
		local screen = cam:WorldToViewportPoint(View.toRender(p.X, Config.GroundY, p.Y))
		local d = pointerPos - Vector2.new(screen.X, screen.Y)
		local dead = 12
		if d.Magnitude < dead then
			return Vector2.zero
		end
		local strength = math.clamp((d.Magnitude - dead) / 80, 0.3, 1)
		d = d.Unit
		-- экран: X вправо, Y вниз; мир: right и -fwd
		return (right * d.X - fwd * d.Y) * strength
	end
	return Vector2.zero
end

function HoleController.init(_, controllers)
	View = controllers.View
	HoleController.pos = WorldGen.get(workspace:GetAttribute("H_World") or "City").spawn
end

function HoleController.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			pointerDown = true
			pointerPos = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		then
			pointerPos = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			pointerDown = false
		end
	end)

	Net.event("Correct").OnClientEvent:Connect(function(x, z)
		HoleController.pos = Vector2.new(x, z)
	end)

	local send = Net.unreliable("HolePos")
	local sentMoved = false
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		local dir = if player:GetAttribute("Dead") then Vector2.zero else moveDir()
		HoleController.moving = dir.Magnitude > 0
		if HoleController.moving and not sentMoved then
			sentMoved = true
			Net.event("Action"):FireServer("an", "Moved") -- аналитика: игрок поехал
		end
		if HoleController.moving then
			local speed = Growth.speed(HoleController.size(), HoleController.world()) * (player:GetAttribute("SpeedMult") or 1)
			local p = HoleController.pos + dir * speed * dt
			local h = Config.WorldHalf
			HoleController.pos = Vector2.new(math.clamp(p.X, -h, h), math.clamp(p.Y, -h, h))
		end
		acc += dt
		if acc >= 1 / Config.SendRate then
			acc = 0
			send:FireServer(HoleController.pos.X, HoleController.pos.Y)
		end
	end)
end

return HoleController
