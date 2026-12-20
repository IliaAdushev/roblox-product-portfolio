--!strict
-- Мерцание факелов на клиенте (задача 1.3). Свет факелов помечен тегом Config.Lighting.Torch.Tag.
-- Каждые FlickerPauseMin..FlickerPauseMax секунд яркость плавно (Tween) идёт к своей яркости факела
-- (атрибут Base), умноженной на случайное число от FlickerMin до FlickerMax (Л7). У каждого факела свой генератор случайных чисел, поэтому свой ритм.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local cfg = Config.Lighting.Torch

local running: { [Instance]: boolean } = {}

local function flicker(light: Instance)
	if running[light] or not light:IsA("PointLight") then
		return
	end
	running[light] = true
	local rng = Random.new()
	local base = (light:GetAttribute("Base") :: number?) or cfg.Brightness
	task.spawn(function()
		while light.Parent and running[light] do
			local pause = rng:NextNumber(cfg.FlickerPauseMin, cfg.FlickerPauseMax)
			local target = base * rng:NextNumber(cfg.FlickerMin, cfg.FlickerMax)
			local info = TweenInfo.new(pause, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			TweenService:Create(light, info, { Brightness = target }):Play()
			task.wait(pause)
		end
		running[light] = nil
	end)
end

for _, light in CollectionService:GetTagged(cfg.Tag) do
	flicker(light)
end
CollectionService:GetInstanceAddedSignal(cfg.Tag):Connect(flicker)
CollectionService:GetInstanceRemovedSignal(cfg.Tag):Connect(function(light)
	running[light] = nil
end)
