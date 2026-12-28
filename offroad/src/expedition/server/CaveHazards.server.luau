--!strict
-- Шаткие сталактиты в пещере (решение автора 29.10.2026). Машина проехала под сталактитом:
-- он качается и сыплет пыль 2 секунды, потом падает. Попал по машине = урон.
-- Проехал не останавливаясь = успел. Встал под ним = получил.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local WARN_TIME = 2 -- секунд качается перед падением
local DAMAGE = 22 -- урона машине от попадания (из 100)
local TRIGGER_RADIUS = 7 -- по горизонтали от сталактита до машины

local vehicles = workspace:WaitForChild("Vehicles")

local function carOfPart(part: BasePart): Model?
	local node: Instance? = part
	while node and node.Parent ~= vehicles do
		node = node.Parent
	end
	return if node and node:IsA("Model") then node else nil
end

local function dust(at: BasePart): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(150, 140, 125))
	e.Size = NumberSequence.new(0.6, 1.6)
	e.Transparency = NumberSequence.new(0.3, 1)
	e.Speed = NumberRange.new(4, 8)
	e.Acceleration = Vector3.new(0, -25, 0)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Lifetime = NumberRange.new(0.8, 1.2)
	e.Rate = 30
	e.Parent = at
	return e
end

local function drop(st: Model)
	local root = st.PrimaryPart
	if not root then
		return
	end
	st:SetAttribute("Falling", true)
	-- качается: маленькие повороты вокруг точки крепления к своду
	local home = root.CFrame
	local pivot = home * CFrame.new(0, root.Size.Y / 2, 0)
	local parts: { BasePart } = {}
	local rel: { CFrame } = {}
	for _, d in st:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			table.insert(rel, pivot:ToObjectSpace(d.CFrame))
		end
	end
	local e = dust(root)
	local t0 = os.clock()
	while os.clock() - t0 < WARN_TIME and st.Parent do
		local k = (os.clock() - t0) / WARN_TIME
		local a = math.rad(2 + 5 * k) * math.sin(os.clock() * 28)
		local b = math.rad(2 + 5 * k) * math.cos(os.clock() * 23)
		local cf = pivot * CFrame.Angles(a, 0, b)
		for i, p in parts do
			p.CFrame = cf * rel[i]
		end
		task.wait(0.05)
	end
	if not st.Parent then
		return
	end
	e.Enabled = false
	-- падение: физика, острый конец вниз
	local hitCars: { [Model]: boolean } = {}
	for i, p in parts do
		p.CFrame = pivot * rel[i]
		p.CanCollide = true
		p.Anchored = false
		p.CustomPhysicalProperties = PhysicalProperties.new(2.5, 0.5, 0.1)
		p.Touched:Connect(function(other: BasePart)
			local car = carOfPart(other)
			if car and not hitCars[car] then
				hitCars[car] = true
				local health = car:GetAttribute("Health")
				if typeof(health) == "number" and health > 0 then
					car:SetAttribute("Health", math.max(0, health - DAMAGE))
				end
			end
		end)
	end
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	-- разбился: исчезает через пару секунд, чтобы не загораживать дорогу
	task.delay(2.5, function()
		if not st.Parent then
			return
		end
		local burst = dust(root)
		burst.Rate = 0
		burst:Emit(25)
		for _, p in parts do
			p.Transparency = 1
			p.CanCollide = false
		end
		task.delay(1.5, function()
			st:Destroy()
		end)
	end)
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.2 then
		return
	end
	acc = 0
	local cars = vehicles:GetChildren()
	for _, st in CollectionService:GetTagged("LooseStalactite") do
		if st:IsA("Model") and st.PrimaryPart and not st:GetAttribute("Falling") then
			local p = st.PrimaryPart.Position
			for _, car in cars do
				local c = car:IsA("Model") and car.PrimaryPart
				if c then
					local d = c.Position - p
					if Vector2.new(d.X, d.Z).Magnitude < TRIGGER_RADIUS and d.Y < 0 and d.Y > -30 then
						st:SetAttribute("Falling", true)
						task.spawn(drop, st)
						break
					end
				end
			end
		end
	end
end)
