--!strict
-- Запуск покупок за Robux (задача Мт2): один ProcessReceipt на любом сервере (лобби и забег), каналы DonateRemotes.

require(game:GetService("ServerScriptService"):WaitForChild("BootLog"))

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.IsSafe() then
	return
end

local PlayerData = require(ServerScriptService:WaitForChild("PlayerData"))
PlayerData.Start() -- данные нужны для чеков (повторный вызов ничего не делает)
require(ServerScriptService:WaitForChild("Donate")).Start()
