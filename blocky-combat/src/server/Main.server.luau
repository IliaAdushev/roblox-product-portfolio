--!strict
-- Точка входа сервера: строит мир и запускает системы по порядку.

local Players = game:GetService("Players")

-- Первым делом: персонажи появляются только после выбора в меню (иначе игрок успевает
-- появиться, пока строится мир).
Players.CharacterAutoLoads = false

local CombatService = require(script.Parent.Combat.CombatService)
local PlayerCombat = require(script.Parent.Combat.PlayerCombat)
local MoveGuard = require(script.Parent.Combat.MoveGuard)
local Lobby = require(script.Parent.Game.Lobby)
local RoundService = require(script.Parent.Game.RoundService)
local PlayerData = require(script.Parent.Data.PlayerData)
local Shop = require(script.Parent.Game.Shop)
local RateLimiter = require(script.Parent.Util.RateLimiter)
local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local Arena = require(script.Parent.TestZone.Arena)
local Dummies = require(script.Parent.TestZone.Dummies)
local DevHook = require(script.Parent.Dev.DevHook)
local Graphics = require(script.Parent.World.Graphics)

Graphics.apply()

PlayerData.start()
Arena.build(PlayerCombat.take)

CombatService.start()
PlayerCombat.start()
MoveGuard.start()

Lobby.matchSpawn = RoundService.spawnPoint
Lobby.testZoneSpawn = Arena.SpawnCFrame
Lobby.onJoinMatch = RoundService.assignTeam
Lobby.onLeaveMatch = RoundService.removeFromTeam
RoundService.respawnAll = function()
	for _, player in Players:GetPlayers() do
		if Lobby.mode(player) == "Match" then
			task.spawn(Lobby.spawn, player)
		end
	end
end
Lobby.start()
RoundService.start()
Shop.start()

local settingsLimiter = RateLimiter.new(4, 8)
Net.settings().OnServerEvent:Connect(function(player, incoming)
	if settingsLimiter:allow(player) then
		PlayerData.setSettings(player, incoming)
	end
end)

Dummies.spawn(Arena.DummySpots)
DevHook.start()

print("[BlockyCombat] сервер запущен")
