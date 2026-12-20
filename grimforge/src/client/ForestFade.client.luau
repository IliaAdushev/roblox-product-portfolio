--!strict
-- Камера сверху на карте забега (задача Ф2, правило 7): если дерево, руина или стена стоит между
-- камерой и игроком, объект плавно становится полупрозрачным (у деревьев только крона, ствол нет).
-- Дёшево: раз в Config.Forest.Fade.CheckEvery секунд простая геометрия (объект = вертикальный цилиндр),
-- без лучей. Прозрачность только у этого игрока (LocalTransparencyModifier), сервер не трогаем.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return
end

local cfg = Config.Forest.Fade
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local keepSolid: { [string]: boolean } = {}
for _, n in cfg.KeepSolid do
	keepSolid[n] = true
end

type Item = {
	pos: Vector3, -- центр основания
	radius: number,
	y0: number,
	y1: number,
	parts: { BasePart },
	target: number,
	current: number,
}

local items: { Item } = {}
local loadedFor: Instance? = nil

local function addItem(m: Model)
	local cf, size = m:GetBoundingBox()
	local parts = {}
	local isTree = false
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			if d.Name == "Foliage" then
				isTree = true
			end
			if not keepSolid[d.Name] then
				table.insert(parts, d)
			end
		end
	end
	if #parts == 0 then
		return
	end
	local bottom = cf.Position.Y - size.Y / 2
	table.insert(items, {
		pos = Vector3.new(cf.Position.X, 0, cf.Position.Z),
		radius = math.max(size.X, size.Z) / 2 * cfg.RadiusFactor,
		y0 = if isTree then bottom + size.Y * cfg.CrownFrom else bottom,
		y1 = bottom + size.Y,
		parts = parts,
		target = 0,
		current = 0,
	})
end

-- все объекты леса: одиночные модели, деревья групп и чащи (декор не мешает, он низкий)
local function load(forest: Instance)
	items = {}
	for _, f in { forest:FindFirstChild("Objects"), forest:FindFirstChild("Border") } do
		if f then
			for _, m in f:GetChildren() do
				if m:IsA("Model") and m.PrimaryPart == nil and m:FindFirstChildWhichIsA("Model") then
					for _, t in m:GetChildren() do
						if t:IsA("Model") then
							addItem(t)
						end
					end
				elseif m:IsA("Model") then
					addItem(m)
				end
			end
		end
	end
	loadedFor = forest
end

-- расстояние по горизонтали от точки до отрезка a-b
local function distToSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local len2 = ab:Dot(ab)
	local t = if len2 > 1e-6 then math.clamp((p - a):Dot(ab) / len2, 0, 1) else 0
	return (a + ab * t - p).Magnitude
end

local function check()
	local forest = workspace:FindFirstChild("Forest")
	if not forest then
		return
	end
	if forest ~= loadedFor then
		load(forest)
	end
	local character = player.Character
	local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
	if not (head and head:IsA("BasePart")) then
		return
	end
	local p = head.Position
	local c = camera.CFrame.Position
	local flatP = Vector3.new(p.X, 0, p.Z)
	for _, it in items do
		it.target = 0
		if (it.pos - flatP).Magnitude < cfg.Near then
			-- часть отрезка игрок-камера на высоте объекта
			local dy = c.Y - p.Y
			local t0, t1 = 0, 1
			if math.abs(dy) > 1e-3 then
				local a, b = (it.y0 - p.Y) / dy, (it.y1 - p.Y) / dy
				t0, t1 = math.max(0, math.min(a, b)), math.min(1, math.max(a, b))
			end
			if t0 <= t1 then
				local s0 = p:Lerp(c, t0)
				local s1 = p:Lerp(c, t1)
				local d = distToSegment(it.pos, Vector3.new(s0.X, 0, s0.Z), Vector3.new(s1.X, 0, s1.Z))
				if d < it.radius then
					it.target = cfg.Transparency
				end
			end
		end
	end
end

local since = 0
RunService.RenderStepped:Connect(function(dt)
	since += dt
	if since >= cfg.CheckEvery then
		since = 0
		check()
	end
	local k = 1 - math.exp(-cfg.Speed * dt)
	for _, it in items do
		if it.current ~= it.target then
			local v = it.current + (it.target - it.current) * k
			if math.abs(v - it.target) < 0.01 then
				v = it.target
			end
			it.current = v
			for _, part in it.parts do
				part.LocalTransparencyModifier = v
			end
		end
	end
end)
