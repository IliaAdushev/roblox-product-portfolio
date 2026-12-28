--!strict
-- Хижины на маршруте миссии (тег "Cabin", атрибут PoiId): при первом заезде в этой миссии монеты;
-- каждый раз ремонт, пополнение бесплатного снаряжения, точка возвращения выбывших (OutService).
-- Быстрого перемещения нет. Внутри модели может быть часть "Spawn".

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Rewards = require(Shared.Config.Rewards)
local Awards = require(script.Parent:WaitForChild("Awards"))

local notify = Net.event("Notify")
-- игрок доехал до хижины (для OutService: выбывшие возвращаются в этот лагерь)
local reachedEvent = Instance.new("BindableEvent")
reachedEvent.Name = "OR_CabinReached"
reachedEvent.Parent = ServerStorage
local refillEvent = ServerStorage:WaitForChild("OR_RefillTools") :: BindableEvent

local function poiId(inst: Instance): string
	local id = inst:GetAttribute("PoiId")
	return if typeof(id) == "string" then id else inst:GetFullName()
end

local function poiPosition(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetPivot().Position
	end
	return nil
end

local function cabinSpawn(cabin: Instance): CFrame?
	local spawnPart = cabin:FindFirstChild("Spawn", true)
	if spawnPart and spawnPart:IsA("BasePart") then
		return spawnPart.CFrame
	end
	local pos = poiPosition(cabin)
	return if pos then CFrame.new(pos + Vector3.new(16, 0, 0)) else nil
end

type Session = {
	inCabin: { [string]: boolean },
	lastService: number,
	cabins: { [string]: boolean },
}
local sessions: { [Player]: Session } = {}

local function session(player: Player): Session
	local s = sessions[player]
	if not s then
		s = { inCabin = {}, lastService = 0, cabins = {} }
		sessions[player] = s
	end
	return s
end

local function setList(player: Player, attr: string, set: { [string]: boolean })
	local list = {}
	for id in set do
		table.insert(list, id)
	end
	table.sort(list)
	player:SetAttribute(attr, table.concat(list, ","))
end

local function carOf(player: Player): Model?
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	local car = vehicles and typeof(name) == "string" and vehicles:FindFirstChild(name)
	return if car and car:IsA("Model") then car else nil
end

local function onCabin(player: Player, s: Session, cabin: Instance, car: Model)
	local id = poiId(cabin)
	if s.inCabin[id] then
		return
	end
	s.inCabin[id] = true
	if not s.cabins[id] then
		s.cabins[id] = true
		setList(player, "OpenCabins", s.cabins)
		-- деревня (старт) не считается лагерем
		if id ~= "village" then
			local num = string.match(id, "^s(%d+)$")
			Awards.give(player, Rewards.cabin.coins, nil, "cabins", "Лагерь" .. (if num then " " .. num else ""))
		end
	end
	local spawnCF = cabinSpawn(cabin)
	if spawnCF then
		player:SetAttribute("RespawnAt", spawnCF)
		reachedEvent:Fire(player, id, spawnCF)
	end
	if os.clock() - s.lastService > 20 then
		s.lastService = os.clock()
		car:SetAttribute("Health", 100)
		refillEvent:Fire(player)
		notify:FireClient(player, "Хижина: машина отремонтирована, снаряжение пополнено")
	end
end

local function tick()
	local cabins = CollectionService:GetTagged("Cabin")
	for _, player in Players:GetPlayers() do
		local car = carOf(player)
		local root = car and car.PrimaryPart
		if not car or not root then
			continue
		end
		local s = session(player)
		for _, cabin in cabins do
			local p = poiPosition(cabin)
			if p then
				if (p - root.Position).Magnitude <= Rewards.cabin.radius then
					onCabin(player, s, cabin, car)
				else
					s.inCabin[poiId(cabin)] = nil
				end
			end
		end
	end
end

-- Быстрого перемещения нет (решение автора: только своим ходом)
Net.event("FastTravel").OnServerEvent:Connect(function(player: Player)
	notify:FireClient(player, "Быстрого перемещения нет: только своим ходом")
end)

Players.PlayerRemoving:Connect(function(player)
	sessions[player] = nil
end)

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc >= 0.25 then
		acc = 0
		tick()
	end
end)
