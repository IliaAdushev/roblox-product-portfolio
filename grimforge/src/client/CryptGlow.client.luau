--!strict
-- Тёплый свет склепа на клиенте (Ск2, этап 2). Дёшево:
-- 1) огоньки на стенах (светящиеся шарики с тегом CryptLamp) мерцают, но только ближние к игроку (Config.Crypt.Lamps.Flicker);
-- 2) PointLight жаровен (тег Config.Crypt.Glow.Tag) выключены на сервере: здесь включаются не больше MaxLights ближайших к игроку.
-- 3) мягкий PointLight вокруг игрока (отдельная деталь, не в аватаре).
-- Так в кадре никогда не больше нескольких настоящих источников света, сколько бы жаровен ни было на карте.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return
end

local LA = Config.Crypt.Lamps
local G = Config.Crypt.Glow
local FL = LA.Flicker
local player = Players.LocalPlayer
local rng = Random.new()

local lamps: { BasePart } = {}
local baseColor: { [BasePart]: Color3 } = {}
local lights: { PointLight } = {}

local function addLamp(inst: Instance)
	if inst:IsA("BasePart") then
		table.insert(lamps, inst)
		baseColor[inst] = inst.Color
	end
end
local function addLight(inst: Instance)
	if inst:IsA("PointLight") then
		table.insert(lights, inst)
	end
end
for _, i in CollectionService:GetTagged("CryptLamp") do
	addLamp(i)
end
CollectionService:GetInstanceAddedSignal("CryptLamp"):Connect(addLamp)
for _, i in CollectionService:GetTagged(G.Tag) do
	addLight(i)
end
CollectionService:GetInstanceAddedSignal(G.Tag):Connect(addLight)

local function focus(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

-- мягкий свет вокруг игрока: невидимая деталь следует за персонажем (в персонаж ничего не кладём)
local PL = Config.Crypt.PlayerLight
local lightPart = Instance.new("Part")
lightPart.Name = "CryptPlayerLight"
lightPart.Anchored = true
lightPart.CanCollide = false
lightPart.CanQuery = false
lightPart.CanTouch = false
lightPart.CastShadow = false
lightPart.Transparency = 1
lightPart.Size = Vector3.new(0.2, 0.2, 0.2)
local playerLight = Instance.new("PointLight")
playerLight.Range = PL.Range
playerLight.Brightness = PL.Brightness
playerLight.Color = Color3.fromRGB(PL.Color[1], PL.Color[2], PL.Color[3])
playerLight.Shadows = false
playerLight.Parent = lightPart
lightPart.Parent = workspace
RunService.RenderStepped:Connect(function()
	local at = focus()
	if at then
		lightPart.Position = at + Vector3.new(0, PL.Height, 0)
	end
end)

local flickerIn, pickIn = 0, 0
RunService.Heartbeat:Connect(function(dt)
	flickerIn -= dt
	pickIn -= dt
	if flickerIn > 0 and pickIn > 0 then
		return
	end
	local at = focus()
	if not at then
		return
	end
	if flickerIn <= 0 then
		flickerIn = 1 / FL.Hz
		local nearSq = FL.Near * FL.Near
		for i = #lamps, 1, -1 do
			local lamp = lamps[i]
			if not lamp.Parent then
				table.remove(lamps, i)
			else
				local d = lamp.Position - at
				if d.X * d.X + d.Z * d.Z < nearSq then
					local k = rng:NextNumber(FL.Min, FL.Max)
					lamp.Color = (baseColor[lamp] :: Color3):Lerp(Color3.new(0, 0, 0), 1 - k)
				end
			end
		end
	end
	if pickIn <= 0 then
		pickIn = G.Refresh
		-- ближайшие MaxLights жаровен включены, остальные нет
		local order: { { l: PointLight, d: number } } = {}
		for i = #lights, 1, -1 do
			local l = lights[i]
			local part = l.Parent
			if not (part and part:IsA("BasePart") and part:IsDescendantOf(workspace)) then
				table.remove(lights, i)
			else
				table.insert(order, { l = l, d = (part.Position - at).Magnitude })
			end
		end
		table.sort(order, function(a, b)
			return a.d < b.d
		end)
		for n, o in order do
			o.l.Enabled = n <= G.MaxLights
		end
	end
end)
