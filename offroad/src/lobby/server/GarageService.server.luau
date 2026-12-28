--!strict
-- Гараж в лобби: выбрать свою машину, купить снаряжение с собой (доски, якоря, домкраты, ремонт).
-- Монеты и запас меняет только сервер (PlayerData), клиент присылает просьбу.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Tools = require(Shared.Config.Tools)
local PlayerData = require(ServerScriptService:WaitForChild("Common"):WaitForChild("PlayerData"))

local notify = Net.event("Notify")
local last: { [Player]: number } = {}

-- Подсказка "Гараж" на площадке гаража
task.spawn(function()
	local lobby = workspace:WaitForChild("Lobby", 30)
	local zone = lobby and lobby:WaitForChild("GarageZone", 30)
	if zone and zone:IsA("BasePart") then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "GaragePrompt"
		prompt.ActionText = "Открыть гараж"
		prompt.ObjectText = "Гараж и снаряжение"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 22
		prompt.RequiresLineOfSight = false
		prompt.Parent = zone
	end
end)

Net.event("GarageAction").OnServerEvent:Connect(function(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.action) ~= "string" or typeof(payload.id) ~= "string" then
		return
	end
	local now = os.clock()
	if last[player] and now - last[player] < 0.3 then
		return
	end
	last[player] = now
	if payload.action == "select" then
		if not PlayerData.selectCar(player, payload.id) then
			notify:FireClient(player, "Этой машины у тебя нет: машины выпадают из кейсов")
		end
	elseif payload.action == "buyTool" then
		local ok, why = PlayerData.buyTool(player, payload.id)
		local def = Tools.list[payload.id]
		if ok then
			notify:FireClient(player, "Куплено: " .. (if def then def.name else payload.id))
		else
			notify:FireClient(player, "Не вышло: " .. tostring(why))
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	last[player] = nil
end)
