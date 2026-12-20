--!strict
-- Сундуки и эффекты предметов на клиенте (задача Пр1, этап 2.6). Сервер (ChestService) шлёт ChestSpawned, ChestPicked,
-- ChestsCleared: здесь рисуется модель Chest (Models/Props, ищется по имени) с тёплым светом (PointLight, без Highlight).
-- ItemFx: круг Шипов и молния Тока (LevelRemotes.ItemFx). Всё только на клиенте, сервер считает урон.
-- Тестовая клавиша Config.Test.ChestKey (только Studio): сундук прямо перед игроком.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return -- только на сервере забега
end

local C = Config.Chests
local IF = Config.Items.Fx
local remotes = ReplicatedStorage:WaitForChild("LevelRemotes")

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local folder = Instance.new("Folder")
folder.Name = "ChestViews"
folder.Parent = workspace

type View = { model: Model, light: PointLight, born: number, phase: number, scaleBase: number }
local views: { [number]: View } = {}

local template: Model? = nil
local function chestModel(): Model?
	if not template then
		local models = ReplicatedStorage:WaitForChild("Models", 10)
		local m = models and models:FindFirstChild(C.Model, true)
		if m and m:IsA("Model") then
			template = m
		end
	end
	return template
end

local function floorAt(pos: Vector3): Vector3
	return pos + Vector3.new(0, C.Lift, 0)
end

remotes:WaitForChild("ChestSpawned").OnClientEvent:Connect(function(id: number, pos: Vector3)
	local t = chestModel()
	if not t or views[id] then
		return
	end
	local m = t:Clone()
	m:PivotTo(CFrame.new(floorAt(pos)) * CFrame.Angles(0, math.random() * math.pi * 2, 0))
	local root = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
	local att = Instance.new("Attachment")
	att.Position = Vector3.new(0, 1.6, 0)
	att.Parent = root
	local light = Instance.new("PointLight")
	light.Color = rgb(C.Light.Color)
	light.Brightness = C.Light.Brightness
	light.Range = C.Light.Range
	light.Shadows = false
	light.Parent = att
	m:ScaleTo(0.05)
	m.Parent = folder
	views[id] = { model = m, light = light, born = os.clock(), phase = math.random() * 6.28, scaleBase = 1 }
end)

local function remove(id: number)
	local v = views[id]
	if not v then
		return
	end
	views[id] = nil
	v.light:Destroy()
	task.spawn(function()
		-- коротко сжимается и исчезает
		local t0 = os.clock()
		while v.model.Parent and os.clock() - t0 < 0.2 do
			v.model:ScaleTo(math.max(0.05, 1 - (os.clock() - t0) / 0.2))
			RunService.RenderStepped:Wait()
		end
		v.model:Destroy()
	end)
end

remotes:WaitForChild("ChestPicked").OnClientEvent:Connect(remove)
remotes:WaitForChild("ChestsCleared").OnClientEvent:Connect(function()
	for id in views do
		remove(id)
	end
end)

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for _, v in views do
		local k = math.clamp((now - v.born) / C.Appear, 0, 1)
		if k < 1 and v.model.Parent then
			v.model:ScaleTo(math.max(0.05, 1 - (1 - k) ^ 3))
		end
		v.light.Brightness = C.Light.Brightness * (1 + C.Pulse * math.sin(now * 2 * math.pi / C.PulseTime + v.phase))
	end
end)

-- ---------- эффекты предметов ----------

local ringPool: { Part } = {}
local function newRing(): Part
	local p = table.remove(ringPool)
	if not p then
		p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = rgb(IF.Thorns.Color)
	end
	return p :: Part
end

local function thornsFx(pos: Vector3, radius: number)
	local ring = newRing()
	ring.Size = Vector3.new(0.2, 1, 1)
	ring.Transparency = 0.2
	ring.CFrame = CFrame.new(pos.X, pos.Y - 2.6 + IF.Thorns.Height, pos.Z) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = workspace
	local tween = TweenService:Create(ring, TweenInfo.new(IF.Thorns.Time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, radius * 2, radius * 2),
		Transparency = 1,
	})
	tween:Play()
	task.delay(IF.Thorns.Time, function()
		ring.Parent = nil
		table.insert(ringPool, ring)
	end)
end

local boltPool: { Part } = {}
local function newBolt(): Part
	local p = table.remove(boltPool)
	if not p then
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = rgb(IF.Shock.Color)
		p.Transparency = 0.1
	end
	return p :: Part
end

local function shockFx(from: Vector3, targets: { Vector3 })
	local S = IF.Shock
	local used: { Part } = {}
	local start = from + Vector3.new(0, S.Height, 0)
	for _, t in targets do
		local goal = t + Vector3.new(0, 1.2, 0)
		local prev = start
		for i = 1, S.Segments do
			local f = i / S.Segments
			local p = start:Lerp(goal, f)
			if i < S.Segments then
				p += Vector3.new((math.random() - 0.5) * S.Jitter * 2, (math.random() - 0.5) * S.Jitter, (math.random() - 0.5) * S.Jitter * 2)
			end
			local seg = newBolt()
			local len = (p - prev).Magnitude
			seg.Size = Vector3.new(S.Width, S.Width, math.max(len, 0.05))
			seg.CFrame = CFrame.lookAt((prev + p) / 2, p)
			seg.Parent = workspace
			table.insert(used, seg)
			prev = p
		end
	end
	task.delay(S.Time, function()
		for _, seg in used do
			seg.Parent = nil
			table.insert(boltPool, seg)
		end
	end)
end

remotes:WaitForChild("ItemFx").OnClientEvent:Connect(function(kind: string, pos: Vector3, arg: any)
	if kind == "Thorns" then
		thornsFx(pos, arg)
	elseif kind == "Shock" then
		shockFx(pos, arg)
	end
end)

-- ---------- тест ----------
if RunService:IsStudio() and Config.Test.ChestKey then
	local key = (Enum.KeyCode :: any)[Config.Test.ChestKey]
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == key then
			(remotes:WaitForChild("LevelTest") :: RemoteEvent):FireServer("Chest")
		end
	end)
end

