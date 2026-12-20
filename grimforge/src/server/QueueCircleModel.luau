--!strict
-- Собирает модель круга очереди QueueCircleN (задачи 1.5 и Л2) из Config.QueueCircle.
-- Make(players) возвращает новую модель с опорой Root внизу по центру (в начале координат),
-- узор по числу игроков (Config.QueueCircle.Patterns); у круга на 4 ещё слои змея (их вращает клиент).
-- Готовые модели лежат в ReplicatedStorage.Models.Lobby (QueueCircle1..4); пересобрать их в Studio:
--   local QCM = require(game.ServerScriptService.QueueCircleModel)
--   for n = 1, 4 do local old = game.ReplicatedStorage.Models.Lobby:FindFirstChild("QueueCircle" .. n)
--   if old then old:Destroy() end; QCM.Make(n).Parent = game.ReplicatedStorage.Models.Lobby end

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local QueueCircleModel = {}

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function ghostPart(name: string, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function QueueCircleModel.Make(players: number?): Model
	local c = Config.QueueCircle
	local n = players or 2
	local pattern = c.Patterns[n] or c.Patterns[2]
	local model = Instance.new("Model")
	model.Name = "QueueCircle" .. n

	local root = ghostPart("Root", model)
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.CFrame = CFrame.new()

	-- каменный диск: подложка, на которой линии выглядят выбитыми
	local disk = ghostPart("Stone", model)
	disk.Shape = Enum.PartType.Cylinder
	disk.Size = Vector3.new(c.DiskThickness, c.Diameter, c.Diameter)
	disk.CFrame = CFrame.new(0, c.Lift - c.DiskThickness / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	disk.Material = Enum.Material.Slate
	disk.MaterialVariant = c.StoneVariant
	disk.Color = rgb(c.StoneColor)

	-- плоскость с рунами чуть выше диска, сама невидимая; руны на SurfaceGui сверху
	local runes = ghostPart("Runes", model)
	runes.Size = Vector3.new(c.Diameter, c.DiskThickness, c.Diameter)
	runes.CFrame = CFrame.new(0, c.Lift + c.ImageLift - c.DiskThickness / 2, 0)
	runes.Transparency = 1
	local gui = Instance.new("SurfaceGui")
	gui.Name = "RunesGui"
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.Brightness = c.GuiBrightness * c.LevelEmpty
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = c.PixelsPerStud
	gui.ResetOnSpawn = false
	gui.Parent = runes
	-- два белых слоя: кромка снизу, ядро сверху; цвет и яркость ставит клиент (QueueCircleFx)
	local layers = { { "RunesEdge", pattern.Edge, c.EdgeColor }, { "RunesCore", pattern.Core, c.CoreColor } }
	if pattern.SnakeEdge then -- змей поверх, отдельными картинками, чтобы вращался
		table.insert(layers, { "SnakeEdge", pattern.SnakeEdge, c.EdgeColor })
		table.insert(layers, { "SnakeCore", pattern.SnakeCore, c.CoreColor })
	end
	for z, layer in layers do
		local img = Instance.new("ImageLabel")
		img.Name = layer[1]
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.ZIndex = z
		img.Image = layer[2]
		img.ImageColor3 = rgb(layer[3])
		img.Parent = gui
	end

	-- стенка (Л7): гладкая полая труба из Models (без граней), растянута под диаметр круга и высоту
	local w = c.Wall
	local tube: BasePart? = nil
	for _, d in ReplicatedStorage:WaitForChild("Models"):GetDescendants() do
		if d.Name == w.Model and d:IsA("BasePart") then
			tube = d
			break
		end
	end
	if tube then
		local wall = tube:Clone()
		wall.Name = "Wall"
		wall.Anchored = true
		wall.CanCollide = false
		wall.CanQuery = false
		wall.CanTouch = false
		wall.CastShadow = false
		local k = c.Diameter / (tube.Size.X - 0.1) -- у меша середина стенки на диаметре 16, толщина 0.1
		wall.Size = Vector3.new(tube.Size.X * k, w.Height, tube.Size.Z * k)
		wall.CFrame = CFrame.new(0, w.Height / 2, 0)
		wall.Color = rgb(w.Color)
		wall.Material = Enum.Material.SmoothPlastic
		wall.Transparency = w.Transparency
		wall.Parent = model
	else
		warn("[Grimforge] нет модели зоны круга " .. w.Model)
	end

	model.PrimaryPart = root
	model.WorldPivot = root.CFrame
	model:SetAttribute(c.StateAttribute, 0)
	CollectionService:AddTag(model, c.Tag)
	return model
end

return QueueCircleModel
