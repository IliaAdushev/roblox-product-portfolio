--!strict
-- В3: эффекты боссов на земле, только на клиенте, без Highlight.
-- Волк замер перед рывком: короткая красная полоса от него в сторону рывка (Config.Bosses.Kinds.Wolf.Dash.Stripe).
-- Удар лешего: тёмное кольцо по земле до PushRadius и пыль (Slam.Ring, Slam.Dust).
-- В4 (3б): и зона урона: тёмный круг с трещинами ровно на Slam.Radius (Slam.Zone).
-- Яйца паука: модель SpiderEgg (Models) лежит, пока не вылупится паучок (сервер шлёт SpiderEggHatched).

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return
end
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local K = Config.Bosses.Kinds
local rgb = UiKit.Rgb
local remotes = ReplicatedStorage:WaitForChild("EnemyRemotes")

local folder = Instance.new("Folder")
folder.Name = "BossFx"
folder.Parent = workspace

local LIFT = 0.06 -- над полом, чтобы не мерцало

local function flatPart(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	return p
end

-- ---------- волк: красная полоса ----------
remotes:WaitForChild("WolfAim").OnClientEvent:Connect(function(_id: number, pos: Vector3, dir: Vector3, hold: number)
	local S = K.Wolf.Dash.Stripe
	local p = flatPart("WolfStripe")
	p.Size = Vector3.new(S.Width, 0.05, S.Length)
	p.Color = rgb(S.Color)
	p.Material = Enum.Material.Neon
	p.Transparency = 1
	local from = pos + Vector3.new(0, LIFT, 0)
	p.CFrame = CFrame.lookAt(from + dir * (S.Length / 2), from + dir * S.Length)
	p.Parent = folder
	TweenService:Create(p, TweenInfo.new(math.min(0.15, hold / 3)), { Transparency = S.Transparency }):Play()
	task.delay(hold, function()
		TweenService:Create(p, TweenInfo.new(0.15), { Transparency = 1 }):Play()
	end)
	Debris:AddItem(p, hold + 0.3)
end)

-- ---------- леший: кольцо и пыль ----------
-- В4 (3б): зона урона ровно на радиус урона: кромка, тёмный круг, трещины; держится Hold и гаснет за Fade
local function slamZone(pos: Vector3, s: any)
	local Z = s.Zone
	local r = s.Radius
	local parts: { { part: Part, alpha: number } } = {}
	local function disc(name: string, radius: number, lift: number, color: { number }, alpha: number)
		local d = flatPart(name)
		d.Shape = Enum.PartType.Cylinder
		d.Size = Vector3.new(0.05, radius * 2, radius * 2)
		d.CFrame = CFrame.new(pos + Vector3.new(0, lift, 0)) * CFrame.Angles(0, 0, math.rad(90))
		d.Color = rgb(color)
		d.Transparency = alpha
		d.Parent = folder
		table.insert(parts, { part = d, alpha = alpha })
	end
	disc("SlamZone", r - Z.Rim.Width, LIFT, Z.Color, Z.Transparency)
	-- кромка: кольцо из коротких кусков, внешний край ровно на r
	local rim = Z.Rim
	local rimR = r - rim.Width / 2
	local len = 2 * math.pi * rimR / rim.Segments * 1.08
	for i = 1, rim.Segments do
		local a = (i / rim.Segments) * 2 * math.pi
		local at = pos + Vector3.new(math.cos(a) * rimR, LIFT + 0.01, math.sin(a) * rimR)
		local seg = flatPart("SlamZoneRim")
		seg.Size = Vector3.new(rim.Width, 0.05, len)
		seg.CFrame = CFrame.lookAt(at, at + Vector3.new(-math.sin(a), 0, math.cos(a)))
		seg.Color = rgb(rim.Color)
		seg.Transparency = rim.Transparency
		seg.Material = Enum.Material.Neon
		seg.Parent = folder
		table.insert(parts, { part = seg, alpha = rim.Transparency })
	end
	local function crack(a: Vector3, b: Vector3)
		local c = flatPart("SlamCrack")
		c.Size = Vector3.new(Z.CrackWidth, 0.05, (b - a).Magnitude)
		c.CFrame = CFrame.lookAt((a + b) / 2, b)
		c.Color = rgb(Z.CrackColor)
		c.Parent = folder
		table.insert(parts, { part = c, alpha = 0 })
	end
	local y = Vector3.new(0, LIFT + 0.03, 0)
	for i = 1, Z.Cracks do
		local a = (i / Z.Cracks + math.random() * 0.05) * 2 * math.pi
		local bend = (math.random() * 2 - 1) * Z.CrackBend
		local mid = pos + y + Vector3.new(math.cos(a + bend), 0, math.sin(a + bend)) * (r * 0.5)
		local tip = pos + y + Vector3.new(math.cos(a), 0, math.sin(a)) * (r - Z.Rim.Width)
		crack(pos + y, mid)
		crack(mid, tip)
	end
	task.delay(Z.Hold, function()
		for _, p in parts do
			TweenService:Create(p.part, TweenInfo.new(Z.Fade), { Transparency = 1 }):Play()
		end
	end)
	for _, p in parts do
		Debris:AddItem(p.part, Z.Hold + Z.Fade + 0.1)
	end
end

remotes:WaitForChild("LeshySlam").OnClientEvent:Connect(function(_id: number, pos: Vector3)
	local s = K.Leshy.Slam
	slamZone(pos, s)
	local R = s.Ring
	local ring = flatPart("SlamRing")
	ring.Shape = Enum.PartType.Cylinder
	ring.Color = rgb(R.Color)
	ring.Transparency = R.Transparency
	ring.Size = Vector3.new(0.08, 2, 2)
	ring.CFrame = CFrame.new(pos + Vector3.new(0, LIFT, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = folder
	local d = s.PushRadius * 2
	TweenService:Create(ring, TweenInfo.new(R.Time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.08, d, d),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, R.Time + 0.1)
	-- комья земли по краю волны: от лешего до PushRadius и гаснут
	local cs = R.ChunkSize
	for i = 1, R.Chunks do
		local a = (i / R.Chunks) * 2 * math.pi + math.random() * 0.2
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local c = flatPart("SlamChunk")
		c.Size = Vector3.new(cs[1], cs[2], cs[3]) * (0.7 + math.random() * 0.6)
		c.Color = rgb(R.ChunkColor)
		c.Material = Enum.Material.Slate
		c.CFrame = CFrame.lookAt(pos + out * 1.5 + Vector3.new(0, cs[2] / 2, 0), pos + out * 3 + Vector3.new(0, cs[2] / 2, 0))
			* CFrame.Angles(math.random() * 0.6, 0, math.random() * 0.6)
		c.Parent = folder
		TweenService:Create(c, TweenInfo.new(R.Time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = c.CFrame + out * (s.PushRadius - 1.5),
		}):Play()
		TweenService:Create(c, TweenInfo.new(R.Time * 0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, R.Time * 0.5), {
			Transparency = 1,
		}):Play()
		Debris:AddItem(c, R.Time * 1.2)
	end
	-- пыль: вылетает в стороны над землёй
	local D = s.Dust
	local holder = flatPart("SlamDust")
	holder.Size = Vector3.new(1, 1, 1)
	holder.Transparency = 1
	holder.CFrame = CFrame.new(pos + Vector3.new(0, 0.5, 0))
	holder.Parent = folder
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(rgb(D.Color))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, D.Size * 0.6), NumberSequenceKeypoint.new(1, D.Size * 1.6) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(D.Lifetime * 0.6, D.Lifetime)
	e.Speed = NumberRange.new(D.Speed[1], D.Speed[2])
	e.SpreadAngle = Vector2.new(180, 15) -- по кругу, почти вдоль земли
	e.EmissionDirection = Enum.NormalId.Front
	e.Drag = 4
	e.Rate = 0
	e.LightInfluence = D.Light
	e.Parent = holder
	e:Emit(D.Count)
	Debris:AddItem(holder, D.Lifetime + 0.2)
end)

-- ---------- паук: яйца ----------
local eggs: { [number]: Model } = {}
local eggTemplate: Model? = nil

local function egg(): Model?
	if not eggTemplate then
		local t = ReplicatedStorage:WaitForChild("Models"):FindFirstChild(K.Spider.Eggs.Model, true)
		if t and t:IsA("Model") then
			eggTemplate = t
		end
	end
	return if eggTemplate then eggTemplate:Clone() else nil
end

remotes:WaitForChild("SpiderEgg").OnClientEvent:Connect(function(id: number, pos: Vector3)
	local m = egg()
	if not m then
		return
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, math.random() * 2 * math.pi, 0))
	m.Parent = folder
	eggs[id] = m
end)

remotes:WaitForChild("SpiderEggHatched").OnClientEvent:Connect(function(id: number)
	local m = eggs[id]
	if m then
		eggs[id] = nil
		m:Destroy()
	end
end)

local function clearEggs()
	for id, m in eggs do
		eggs[id] = nil
		m:Destroy()
	end
end
remotes:WaitForChild("SpiderEggsCleared").OnClientEvent:Connect(clearEggs)
remotes:WaitForChild("EnemiesCleared").OnClientEvent:Connect(clearEggs)
