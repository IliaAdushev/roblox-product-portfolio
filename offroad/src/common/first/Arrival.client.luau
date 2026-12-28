--!strict
-- Экран загрузки при прибытии телепортом: тот же экран, что показывали перед телепортом,
-- держим, пока игра не загрузится (максимум 8 с). Получается один бесшовный переход.

local TeleportService = game:GetService("TeleportService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")

local screen = TeleportService:GetArrivingTeleportGui()
if not screen then
	return
end
ReplicatedFirst:RemoveDefaultLoadingScreen()
screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
local started = os.clock()
while not game:IsLoaded() and os.clock() - started < 8 do
	task.wait(0.1)
end
task.wait(1.5)
screen:Destroy()
