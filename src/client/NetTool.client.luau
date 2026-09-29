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

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		fire()
	end
end)
