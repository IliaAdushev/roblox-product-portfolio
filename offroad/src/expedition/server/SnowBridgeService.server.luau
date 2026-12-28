--!strict
-- Хрупкий снежный мост (launch-plan.md 5.6): мост из кусков (тег SnowBridgeSegment), у каждого
-- атрибут Durability. Прочность тратят: быстрая езда (удары на кочках), резкие рывки и торможения,
-- стоянка на мосту дольше пары секунд, лишние машины (больше MaxCars у моста). Плавная езда почти
-- не тратит. Износ видно (снег темнеет, трещины) и слышно; прочность 0 = кусок обваливается.
-- Если рухнул один кусок, провал короче досок; если всё, есть ледяная полка-объезд.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local notify = Net.event("Notify")

local M = 1 / 0.28 -- стадов в метре
local TICK = 0.1

type CarState = { lastVel: Vector3, stoppedFor: number }
local cars: { [Model]: CarState } = {}

local function carsOver(seg: BasePart): { Model }
	local list = {}
	local vehicles = workspace:FindFirstChild("Vehicles")
	if not vehicles then
		return list
	end
	for _, car in vehicles:GetChildren() do
		local root = car:IsA("Model") and car.PrimaryPart
		if root then
			local p = seg.CFrame:PointToObjectSpace(root.Position)
			local h = seg.Size / 2
			if math.abs(p.X) <= h.X + 2 and math.abs(p.Z) <= h.Z + 3 and p.Y > -2 and p.Y < 12 then
				table.insert(list, car :: Model)
			end
		end
	end
	return list
end

local function collapse(seg: BasePart)
	CollectionService:RemoveTag(seg, "SnowBridgeSegment")
	seg:SetAttribute("Durability", 0)
	seg.Anchored = false
	seg.CanCollide = false
	seg.AssemblyLinearVelocity = Vector3.new(0, -10, 0)
	-- снежная пыль
	local a = Instance.new("Attachment")
	a.Parent = seg
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(240, 244, 250))
	e.Size = NumberSequence.new(4, 9)
	e.Lifetime = NumberRange.new(1, 2)
	e.Speed = NumberRange.new(4, 10)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Parent = a
	e:Emit(40)
	task.delay(6, function()
		seg:Destroy()
	end)
	local bridge = seg.Parent
	if bridge then
		local left = 0
		for _, d in bridge:GetChildren() do
			if CollectionService:HasTag(d, "SnowBridgeSegment") then
				left += 1
			end
		end
		local sign = bridge:FindFirstChild("DetourSign")
		if left == 0 and sign then
			local label = sign:FindFirstChild("Text", true)
			if label and label:IsA("TextLabel") then
				label.BackgroundColor3 = Color3.fromRGB(255, 200, 80)
			end
		end
		for _, p in Players:GetPlayers() do
			notify:FireClient(p, if left == 0 then "Снежный мост рухнул! Объезд по ледяной полке" else "Кусок снежного моста обвалился! Перекрой провал досками (1)")
		end
	end
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < TICK then
		return
	end
	local step = acc
	acc = 0
	for _, seg in CollectionService:GetTagged("SnowBridgeSegment") do
		if not seg:IsA("BasePart") then
			continue
		end
		local over = carsOver(seg)
		if #over == 0 then
			continue
		end
		local bridge = seg.Parent
		local maxCars = if bridge then bridge:GetAttribute("MaxCars") else nil
		local wear = 0
		if typeof(maxCars) == "number" and #over > maxCars then
			wear += 40 * (#over - maxCars) -- в секунду
		end
		for _, car in over do
			local root = car.PrimaryPart :: BasePart
			local st = cars[car]
			if not st then
				st = { lastVel = root.AssemblyLinearVelocity, stoppedFor = 0 }
				cars[car] = st
			end
			local vel = root.AssemblyLinearVelocity
			local speed = vel.Magnitude / M -- м/с
			local jerk = (vel - st.lastVel).Magnitude / M / step -- м/с^2
			st.lastVel = vel
			if speed > 7 then
				wear += (speed - 7) * 6 -- быстро: удары на кочках
			end
			if jerk > 6 then
				wear += (jerk - 6) * 1.5 -- рывок, резкий тормоз, буксование
			end
			if speed < 0.7 then
				st.stoppedFor += step
				if st.stoppedFor > 2 then
					wear += 10 -- стоит: мост проседает
				end
			else
				st.stoppedFor = 0
			end
			wear += 1 -- сам вес машины
		end
		local maxD = seg:GetAttribute("MaxDurability")
		local d = (seg:GetAttribute("Durability") :: number? or 0) - wear * step
		seg:SetAttribute("Durability", d)
		-- вид: снег темнеет и проседает по мере износа
		local frac = math.clamp(d / (if typeof(maxD) == "number" then maxD else 100), 0, 1)
		seg.Color = Color3.fromRGB(150, 160, 175):Lerp(Color3.fromRGB(235, 240, 248), frac)
		if d <= 0 then
			collapse(seg)
		end
	end
end)

Players.PlayerRemoving:Connect(function()
	for car in cars do
		if not car.Parent then
			cars[car] = nil
		end
	end
end)
