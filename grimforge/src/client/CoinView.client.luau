--!strict
-- Монеты на земле (задача Мт1, этап 2.8). Сервер (CoinService) шлёт CoinSpawned, CoinChanged, CoinPicked, CoinsCleared.
-- Монета простая золотая: тонкий диск цвета Config.LevelUi.Icons.Coin с кромкой CoinRim, вращается и чуть качается.
-- Всё на клиенте, без Highlight; детали из пула (на карте не больше Config.Coins.MaxLying).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return -- только на сервере забега
end

local C = Config.Coins
local IC = Config.LevelUi.Icons
local remotes = ReplicatedStorage:WaitForChild(C.Remotes)

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local folder = Instance.new("Folder")
folder.Name = "CoinViews"
folder.Parent = workspace

type View = {
	disc: Part,
	rim: Part,
	base: Vector3,
	born: number,
	phase: number,
	size: number, -- множитель размера по стоимости
	flyTo: Player?,
	flyStart: number,
	flyFrom: Vector3,
}
local views: { [number]: View } = {}
local free: { { disc: Part, rim: Part } } = {}
local PARKED = CFrame.new(0, -5000, 0)

local function disc(name: string, radius: number, thick: number, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(thick, radius * 2, radius * 2) -- ось цилиндра X: толщина по X
	p.Color = color
	p.Material = Enum.Material.Metal
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = folder
	return p
end

local function take(): { disc: Part, rim: Part }
	local t = table.remove(free)
	if t then
		return t
	end
	-- кромка чуть шире и толще, тёмнее: видна по краю диска
	local rim = disc("Rim", C.Radius, C.Thickness, rgb(IC.CoinRim))
	local d = disc("Coin", C.Radius * 0.82, C.Thickness * 1.5, rgb(IC.Coin))
	return { disc = d, rim = rim }
end

local function sizeFor(value: number): number
	return math.min(C.MaxScale, 1 + C.ValueScale * (value - 1))
end

local function place(v: View, pos: Vector3, angle: number, scale: number)
	-- ось цилиндра горизонтальна: монета стоит на ребре и вращается вокруг вертикали
	local cf = CFrame.new(pos) * CFrame.Angles(0, angle, 0)
	v.rim.CFrame = cf
	v.disc.CFrame = cf
	local r = C.Radius * scale
	v.rim.Size = Vector3.new(C.Thickness * scale, r * 2, r * 2)
	v.disc.Size = Vector3.new(C.Thickness * 1.5 * scale, r * 2 * 0.82, r * 2 * 0.82)
end

remotes:WaitForChild("CoinSpawned").OnClientEvent:Connect(function(id: number, pos: Vector3, value: number)
	if views[id] then
		return
	end
	local t = take()
	local v: View = {
		disc = t.disc,
		rim = t.rim,
		base = pos + Vector3.new(0, C.Lift, 0),
		born = os.clock(),
		phase = math.random() * math.pi * 2,
		size = sizeFor(value),
		flyTo = nil,
		flyStart = 0,
		flyFrom = pos,
	}
	views[id] = v
	place(v, v.base, v.phase, 0.01)
end)

remotes:WaitForChild("CoinChanged").OnClientEvent:Connect(function(id: number, value: number)
	local v = views[id]
	if v then
		v.size = sizeFor(value)
	end
end)

remotes:WaitForChild("CoinPicked").OnClientEvent:Connect(function(id: number, by: Player)
	local v = views[id]
	if v and not v.flyTo then
		v.flyTo = by
		v.flyStart = os.clock()
		v.flyFrom = v.disc.Position
	end
end)

local function release(v: View)
	v.disc.CFrame = PARKED
	v.rim.CFrame = PARKED
	table.insert(free, { disc = v.disc, rim = v.rim })
end

remotes:WaitForChild("CoinsCleared").OnClientEvent:Connect(function()
	for _, v in views do
		release(v)
	end
	table.clear(views)
end)

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for id, v in views do
		if v.flyTo then
			local k = (now - v.flyStart) / C.FlyTime
			local root = v.flyTo.Character and v.flyTo.Character:FindFirstChild("HumanoidRootPart")
			if k >= 1 or not (root and root:IsA("BasePart")) then
				release(v)
				views[id] = nil
			else
				local target = (root :: BasePart).Position
				local pos = v.flyFrom:Lerp(target, k * k)
				place(v, pos, v.phase + (now - v.born) * C.Spin, v.size * (1 - 0.5 * k))
			end
		else
			local grow = math.min(1, (now - v.born) / C.Appear)
			local bob = math.sin((now - v.born) * C.Bob.Speed + v.phase) * C.Bob.Height
			place(v, v.base + Vector3.new(0, bob, 0), v.phase + (now - v.born) * C.Spin, v.size * math.max(grow, 0.01))
		end
	end
end)
