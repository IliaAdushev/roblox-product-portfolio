--!strict
-- Сервер экспедиции: кто должен здесь быть (данные группы из MemoryStore по PrivateServerId),
-- чужих отправляем в лобби. Возврат в лобби по кнопке. В Studio и на публичном сервере
-- (без группы) пускаем всех: так удобно тестировать.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local Teleport = require(ServerScriptService:WaitForChild("Common"):WaitForChild("Teleport"))

local notify = Net.event("Notify")

local party = Teleport.readParty()
if party then
	workspace:SetAttribute("PartySize", party.size)
	workspace:SetAttribute("MapId", party.map)
	workspace:SetAttribute("Seed", party.seed)
else
	workspace:SetAttribute("PartySize", 0)
	workspace:SetAttribute("Seed", Random.new():NextInteger(1, 99999))
end

local function check(player: Player)
	if party and not table.find(party.players, player.UserId) then
		local ok = Teleport.toPlace(Places.lobby, { player })
		if not ok then
			player:Kick("Эта экспедиция только для своей группы")
		end
	end
end
Players.PlayerAdded:Connect(check)
for _, p in Players:GetPlayers() do
	check(p)
end

local lastReturn: { [Player]: number } = {}
Net.event("ReturnToLobby").OnServerEvent:Connect(function(player: Player, payload: any)
	local now = os.clock()
	if lastReturn[player] and now - lastReturn[player] < 5 then
		return
	end
	lastReturn[player] = now
	-- после вершины "В лобби вместе": вся группа одним телепортом попадает на один сервер лобби
	local together = typeof(payload) == "table" and payload.together == true and workspace:GetAttribute("MissionComplete") == true
	local ok, err = Teleport.toPlace(Places.lobby, if together then Players:GetPlayers() else { player })
	if not ok then
		notify:FireClient(player, if err == "studio" then "Тест: здесь ты вернулся бы в лобби (в Studio телепорт не работает)" else "Не получилось вернуться, попробуй ещё раз")
	end
end)
