local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local remote = ReplicatedStorage:WaitForChild("FireNet")
local WeaponTypes = require(ReplicatedStorage:WaitForChild("WeaponTypes"))

local equipped = false

local function fire()
	if not equipped then return end
	remote:FireServer(mouse.Hit.Position)
end

local function hook(tool)
	-- Любое оружие сдерживания (сетка, ружьё-сетка, транквилизатор) стреляет через FireNet.
	if not WeaponTypes.IsWeapon(tool:GetAttribute("Kind")) then return end
	tool.Equipped:Connect(function() equipped = true end)
	tool.Unequipped:Connect(function() equipped = false end)
end

local function watch(container)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("Tool") then hook(child) end
	end
	container.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then hook(child) end
	end)
end

watch(player:WaitForChild("Backpack"))
player.CharacterAdded:Connect(watch)
if player.Character then watch(player.Character) end

-- Точка в мире под точкой экрана (для касаний: Mouse.Hit на телефоне обновляется не сразу).
local function worldPointAt(screenPos)
	local cam = workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	return hit and hit.Position or ray.Origin + ray.Direction * 500
end

-- На телефоне палец двигает камеру, поэтому стреляем только по короткому тапу,
-- а не по каждому касанию.
local TAP_MAX_TIME = 0.35
local TAP_MAX_MOVE = 20
local touches = {}

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		fire()
	elseif input.UserInputType == Enum.UserInputType.Touch then
		touches[input] = { Time = os.clock(), Pos = input.Position }
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local start = touches[input]
	if not start then return end
	touches[input] = nil
	local moved = (Vector2.new(input.Position.X, input.Position.Y) - Vector2.new(start.Pos.X, start.Pos.Y)).Magnitude
	if equipped and os.clock() - start.Time <= TAP_MAX_TIME and moved <= TAP_MAX_MOVE then
		remote:FireServer(worldPointAt(input.Position))
	end
end)
