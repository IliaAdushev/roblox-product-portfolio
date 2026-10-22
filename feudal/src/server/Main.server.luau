--!strict
-- Точка входа сервера: собрать мир и запустить системы по порядку.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
require(Shared.Net) -- создать RemoteEvent'ы до того, как их ждут клиенты

local LightingSetup = require(script.Parent.World.Lighting)
local Map = require(script.Parent.World.Map)
local CombatService = require(script.Parent.Combat.CombatService)
local Pickups = require(script.Parent.Game.Pickups)
local Feed = require(script.Parent.Game.Feed)
local Characters = require(script.Parent.Game.Characters)
local Dummies = require(script.Parent.TestZone.Dummies)
local DevHook = require(script.Parent.Dev.DevHook)

LightingSetup.apply()
Map.build()
CombatService.start()
Pickups.start()
Feed.start()
Characters.SpawnPoint = Map.Spawn
Characters.start()
Dummies.start()
DevHook.start()

print("[Feudal] сервер запущен")
