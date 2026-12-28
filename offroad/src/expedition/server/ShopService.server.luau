--!strict
-- Лавка снаряжения (launch-plan.md: в деревне и в каждом лагере, цены как в лобби).
-- Прилавок = деталь с атрибутом Shop (MapKit.cabin). Купить можно, только стоя рядом.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Tools = require(Shared.Config.Tools)
local PlayerData = require(ServerScriptService:WaitForChild("Common"):WaitForChild("PlayerData"))

local notify = Net.event("Notify")
local RANGE = 34 -- стад от прилавка до машины

local function nearShop(player: Player): boolean
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	local car = vehicles and typeof(name) == "string" and vehicles:FindFirstChild(name)
	local root = car and car:IsA("Model") and car.PrimaryPart
	if not root then
		return false
	end
	local map = workspace:FindFirstChild("Map")
	if not map then
		return false
	end
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Shop") and (d.Position - root.Position).Magnitude <= RANGE then
			return true
		end
	end
	return false
end

local last: { [Player]: number } = {}
Net.event("ShopBuy").OnServerEvent:Connect(function(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.tool) ~= "string" or not Tools.list[payload.tool] then
		return
	end
	local now = os.clock()
	if last[player] and now - last[player] < 0.25 then
		return
	end
	last[player] = now
	if not nearShop(player) then
		notify:FireClient(player, "Лавка далеко: подъезжай к прилавку у хижины")
		return
	end
	local ok, err = PlayerData.buyTool(player, payload.tool)
	if ok then
		notify:FireClient(player, "Куплено: " .. Tools.list[payload.tool].name)
	else
		notify:FireClient(player, "Не купить: " .. tostring(err))
	end
end)

Players.PlayerRemoving:Connect(function(player)
	last[player] = nil
end)
