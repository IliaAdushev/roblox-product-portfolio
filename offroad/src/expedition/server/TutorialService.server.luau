--!strict
-- Обучение в первом заезде (launch-plan.md, Д): подсказки по шагам показывает TutorialClient,
-- один раз за всю игру (флаг в профиле: stats.tutorialDone). Атрибут игрока ShowTutorial.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local PlayerData = require(ServerScriptService:WaitForChild("Common"):WaitForChild("PlayerData"))

local function onJoin(player: Player)
	PlayerData.get(player)
	if player.Parent then
		player:SetAttribute("ShowTutorial", PlayerData.stat(player, "tutorialDone") == nil)
	end
end
Players.PlayerAdded:Connect(onJoin)
for _, p in Players:GetPlayers() do
	task.spawn(onJoin, p)
end

Net.event("TutorialDone").OnServerEvent:Connect(function(player: Player)
	if PlayerData.stat(player, "tutorialDone") == nil then
		PlayerData.addStat(player, "tutorialDone", 1)
	end
	player:SetAttribute("ShowTutorial", false)
end)
