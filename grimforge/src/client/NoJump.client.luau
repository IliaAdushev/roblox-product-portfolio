--!strict
-- П1: в забеге прыжка нет. Сервер ставит высоту прыжка 0 (Config.Run.Jump, RunDirector), от этого Roblox сам убирает
-- кнопку прыжка на телефоне. Здесь ещё выключаем само состояние прыжка у своего персонажа, чтобы пробел не давал
-- даже анимацию подскока. Вид аватара и его анимации не трогаем. В лобби скрипт молчит.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return
end

local function apply(character: Model)
	local hum = character:WaitForChild("Humanoid", 10)
	if hum and hum:IsA("Humanoid") and Config.Run.Jump <= 0 then
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end
end

local me = Players.LocalPlayer
me.CharacterAdded:Connect(apply)
if me.Character then
	task.spawn(apply, me.Character)
end
