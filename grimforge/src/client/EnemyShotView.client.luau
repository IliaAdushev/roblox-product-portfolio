--!strict
-- В1 (Б29): рисует стрелы скелетов. Сервер (EnemyShots) решает полёт и попадание, клиент только рисует:
-- стрела летит прямо от точки вылета с присланной скоростью и исчезает по EnemyShotEnd или на дальности.
-- Модель Models/Effects/SkeletonArrow (тёмная, не как у игрока), наконечник смотрит в -Z, точка опоры в центре.
-- На паузе (соло, экран прокачки) стрелы висят. Модели берутся из запаса.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return
end

local remotes = ReplicatedStorage:WaitForChild("EnemyRemotes")
local sh = (Config.Enemies :: any).Skeleton.Shoot
local pausedAttr = Config.Xp.Attr.Paused
local PARKED = CFrame.new(0, -500, 0)

local folder = Instance.new("Folder")
folder.Name = "EnemyShotViews"
folder.Parent = workspace

local template = ReplicatedStorage:WaitForChild("Models"):FindFirstChild(sh.Model, true)

local function make(): Model
	local m: Model
	if template and template:IsA("Model") then
		m = template:Clone()
	else
		-- модели нет: тёмный брусок, чтобы было видно, что стрела летит
		m = Instance.new("Model")
		local p = Instance.new("Part")
		p.Size = Vector3.new(0.15, 0.15, 2.4)
		p.Color = Color3.fromRGB(35, 30, 28)
		p.Parent = m
		m.PrimaryPart = p
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
	m.Name = "SkeletonArrow"
	-- след: две точки поперёк стрелы, лента между ними
	local root = m.PrimaryPart :: BasePart
	local t = sh.Trail
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, t.Width / 2, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -t.Width / 2, 0)
	a1.Parent = root
	local trail = Instance.new("Trail")
	trail.Name = "Trail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(Color3.fromRGB(t.Color[1], t.Color[2], t.Color[3]))
	trail.Transparency = NumberSequence.new(t.Transparency, 1)
	trail.Lifetime = t.Time
	trail.LightEmission = t.Emission
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = root
	m:PivotTo(PARKED)
	m.Parent = folder
	return m
end

local free: { Model } = {}
type Flying = { model: Model, pos: Vector3, dir: Vector3, speed: number, left: number }
local flying: { [number]: Flying } = {}

local function trailOf(m: Model): Trail
	return (m.PrimaryPart :: BasePart):FindFirstChild("Trail") :: Trail
end

local function give(m: Model)
	local tr = trailOf(m)
	tr.Enabled = false
	tr:Clear()
	m:PivotTo(PARKED)
	table.insert(free, m)
end

remotes:WaitForChild("EnemyShot").OnClientEvent:Connect(
	function(id: number, pos: Vector3, dir: Vector3, speed: number, maxDist: number)
		local m = table.remove(free) or make()
		m:PivotTo(CFrame.lookAt(pos, pos + dir))
		local tr = trailOf(m)
		tr:Clear()
		tr.Enabled = true
		flying[id] = { model = m, pos = pos, dir = dir, speed = speed, left = maxDist }
	end
)

remotes:WaitForChild("EnemyShotEnd").OnClientEvent:Connect(function(id: number)
	local f = flying[id]
	if f then
		flying[id] = nil
		give(f.model)
	end
end)

remotes:WaitForChild("EnemyShotsCleared").OnClientEvent:Connect(function()
	for id, f in flying do
		give(f.model)
		flying[id] = nil
	end
end)

RunService.RenderStepped:Connect(function(dt)
	if ReplicatedStorage:GetAttribute(pausedAttr) == true then
		return
	end
	for id, f in flying do
		local step = math.min(f.speed * dt, f.left)
		f.left -= step
		f.pos += f.dir * step
		if f.left <= 0 then
			flying[id] = nil
			give(f.model)
		else
			f.model:PivotTo(CFrame.lookAt(f.pos, f.pos + f.dir))
		end
	end
end)
