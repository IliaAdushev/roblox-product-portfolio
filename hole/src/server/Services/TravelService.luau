-- Переход между мирами и Схлопывание.
-- Мир съеден (размер ≥ max * WorldDoneAt): клиенту приходит Fx "worldDone", там кнопки
-- "В следующий мир" (Action "nextWorld") и, начиная с Региона, "Схлопнуться" (Action "collapse").
-- Опубликованная игра: телепорт на место мира (Config.PlaceIds). В Studio / без PlaceId:
-- карта перезагружается на этом же сервере (меняется атрибут workspace H_World).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Net = require(Shared.Net)
local WorldGen = require(Shared.WorldGen)
local An = require(script.Parent.Parent.Lib.Analytics)

local TravelService = {}

local HoleService, PlayerData, WorldService

local function worldIndex(id: string): number
	for i, w in Config.Worlds do
		if w.id == id then
			return i
		end
	end
	return 1
end

local function current()
	return Growth.world(workspace:GetAttribute("H_World"))
end

function TravelService.isDone(p: Player): boolean
	local w = current()
	return HoleService.size(p) >= w.maxSize * Config.WorldDoneAt
end

-- перезагрузить карту на этом сервере (Studio / неопубликованная игра)
function TravelService.loadLocal(worldId: string)
	local data = WorldGen.get(worldId)
	WorldService.reset()
	workspace:SetAttribute("H_World", worldId)
	workspace:SetAttribute("H_WorldHash", data.hash)
	HoleService.spawn = data.spawn
	local w = Growth.world(worldId)
	for _, p in Players:GetPlayers() do
		local d = PlayerData.get(p)
		local size = w.startSize
		if d then
			-- игрок в этом мире: берём его сохранённый размер
			if d.World == worldId and d.Size > 0 then
				size = d.Size
			end
			d.World = worldId
			d.Size = size
		end
		p:SetAttribute("HoleSize", size)
		p:SetAttribute("WorldDone", nil)
		HoleService.teleport(p, data.spawn.X, data.spawn.Y)
	end
	Net.event("Fx"):FireAllClients("worldLoaded", worldId)
end

local function travel(p: Player, worldId: string)
	local d = PlayerData.get(p)
	if not d then
		return
	end
	local w = Growth.world(worldId)
	d.World = worldId
	d.Size = w.startSize
	d.WorldsReached[worldId] = true
	d.BestWorld = math.max(d.BestWorld, worldIndex(worldId))
	p:SetAttribute("BestWorld", d.BestWorld)
	PlayerData.push(p, "WorldsReached")
	local placeId = Config.PlaceIds[worldId] or 0
	if placeId ~= 0 and not RunService:IsStudio() then
		local ok, err = pcall(function()
			TeleportService:TeleportAsync(placeId, { p })
		end)
		if not ok then
			warn("[Hole] teleport failed: " .. tostring(err))
		end
	else
		TravelService.loadLocal(worldId)
	end
end

function TravelService.init(_, services)
	HoleService = services.HoleService
	PlayerData = services.PlayerData
	WorldService = services.WorldService

	services.ActionService.on("nextWorld", function(p: Player)
		if not TravelService.isDone(p) then
			return
		end
		local i = worldIndex(current().id)
		local nextW = Config.Worlds[i + 1]
		if nextW then
			travel(p, nextW.id)
		end
	end)

	services.ActionService.on("collapse", function(p: Player)
		local w = current()
		local reward = Config.CollapseReward[w.id]
		if not reward or not TravelService.isDone(p) then
			return
		end
		local d = PlayerData.get(p)
		if not d then
			return
		end
		An.add(p, "Singularity", reward, "Gameplay", "Collapse")
		d.Stats.collapses += 1
		Net.event("Fx"):FireClient(p, "collapsed", reward)
		travel(p, "City")
	end)

	services.DevHook.register("world", function(worldId: string)
		TravelService.loadLocal(worldId)
		return workspace:GetAttribute("H_World")
	end)
end

function TravelService.start()
	-- следим за "мир съеден"
	while true do
		task.wait(0.5)
		for _, p in Players:GetPlayers() do
			local done = TravelService.isDone(p)
			if done and not p:GetAttribute("WorldDone") then
				p:SetAttribute("WorldDone", true)
				Net.event("Fx"):FireClient(p, "worldDone", current().id)
			elseif not done and p:GetAttribute("WorldDone") then
				p:SetAttribute("WorldDone", nil)
			end
		end
	end
end

return TravelService
