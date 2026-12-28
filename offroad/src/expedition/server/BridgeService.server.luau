--!strict
-- Хлипкие мосты (тег "FragileBridge" на модели из досок). Атрибуты: MaxCars (по умолчанию 1),
-- HeavyBreaks (true: тяжёлый пикап ломает в одиночку). Если на мосту больше машин, чем можно,
-- мост трещит и через 1 с рушится: доски падают. Дальше только доски из снаряжения или другой путь.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local notify = Net.event("Notify")

local creaking: { [Model]: number } = {}

local function carsOn(bridge: Model): { Model }
	local cf, size = bridge:GetBoundingBox()
	local list = {}
	local vehicles = workspace:FindFirstChild("Vehicles")
	if not vehicles then
		return list
	end
	for _, car in vehicles:GetChildren() do
		local root = car:IsA("Model") and car.PrimaryPart
		if root then
			local p = cf:PointToObjectSpace(root.Position)
			local half = size / 2 + Vector3.new(1, 8, 1)
			if math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z then
				table.insert(list, car)
			end
		end
	end
	return list
end

local function collapse(bridge: Model)
	bridge:SetAttribute("Broken", true)
	CollectionService:RemoveTag(bridge, "FragileBridge")
	for _, d in bridge:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.AssemblyLinearVelocity = Vector3.new(0, -6, 0)
		end
	end
	for _, p in Players:GetPlayers() do
		notify:FireClient(p, "Мост рухнул!")
	end
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.2 then
		return
	end
	local step = acc
	acc = 0
	for _, bridge in CollectionService:GetTagged("FragileBridge") do
		if not bridge:IsA("Model") then
			continue
		end
		local maxAttr = bridge:GetAttribute("MaxCars")
		local maxCars = if typeof(maxAttr) == "number" then maxAttr else 1
		local cars = carsOn(bridge)
		local overload = #cars > maxCars
		if bridge:GetAttribute("HeavyBreaks") == true then
			for _, car in cars do
				if car:GetAttribute("Class") == "workhorse" then
					overload = true
				end
			end
		end
		if overload then
			local t = (creaking[bridge] or 0) + step
			creaking[bridge] = t
			if t <= step + 0.01 then
				for _, car in cars do
					local owner = car:GetAttribute("OwnerUserId")
					local player = if typeof(owner) == "number" then Players:GetPlayerByUserId(owner) else nil
					if player then
						notify:FireClient(player, "Мост трещит! Слишком тяжело")
					end
				end
			end
			if t >= 1 then
				creaking[bridge] = nil
				collapse(bridge)
			end
		else
			creaking[bridge] = nil
		end
	end
end)
