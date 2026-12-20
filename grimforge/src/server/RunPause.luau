--!strict
-- Пауза забега (задача 2.3, У1, Б13). В соло, пока открыт экран прокачки, всё стоит: враги не ходят и не бьют,
-- новые не появляются, оружие не стреляет, фаерболы висят, кристаллы не подбираются.
-- Ставит LevelService. Сервер читает RunPause.Is(), клиенты атрибут Config.Xp.Attr.Paused на ReplicatedStorage.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local RunPause = {}

local paused = false

function RunPause.Is(): boolean
	return paused
end

function RunPause.Set(on: boolean)
	if paused == on then
		return
	end
	paused = on
	ReplicatedStorage:SetAttribute(Config.Xp.Attr.Paused, on)
end

-- У1: сколько игроков в забеге (для паузы, таймера и множителя опыта). В Studio можно подменить Config.Test.CoopPlayers
function RunPause.PlayerCount(): number
	local fake = Config.Test.CoopPlayers
	if typeof(fake) == "number" and RunService:IsStudio() then
		return fake
	end
	return #Players:GetPlayers()
end

return RunPause
