--!strict
-- Собирает Workspace/ArenaTest: ровную площадку для теста оружия (задача 1.7, А19, А30).
-- Размеры из Config.Test.Arena. Потолка нет, общий свет как в лобби (ночь),
-- плюс 4 факела на столбах по углам и слабый холодный свет сверху на всю площадку.
-- Для проверки стоят тестовые зомби (обычный и гнилой), неподвижные.
-- Пересобрать в Studio: require(game.ServerScriptService.ArenaTestBuilder).Build()

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyLook = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EnemyLook"))
local SceneKit = require(script.Parent:WaitForChild("SceneKit"))

local ArenaTestBuilder = {}

function ArenaTestBuilder.Build(): Model
	local a = Config.Test.Arena
	local old = workspace:FindFirstChild("ArenaTest")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "ArenaTest"
	model.Parent = workspace -- сразу в мир: столбы нужны лучу, который ищет их поверхность

	local center = Vector3.new(a.Center[1], a.Center[2], a.Center[3])
	local floorTop = center.Y + a.Thickness

	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Anchored = true
	floor.Size = Vector3.new(a.Size, a.Thickness, a.Size)
	floor.CFrame = CFrame.new(center.X, center.Y + a.Thickness / 2, center.Z)
	floor.Material = Enum.Material.Slate
	floor.MaterialVariant = a.Variant
	floor.Color = Color3.new(1, 1, 1)
	floor.TopSurface = Enum.SurfaceType.Smooth
	floor.BottomSurface = Enum.SurfaceType.Smooth
	floor.Parent = model

	-- столбы с факелами по углам, факел смотрит к центру площадки
	local half = a.Size / 2 - a.CornerInset
	local corners = { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }
	for i, cxz in corners do
		local pos = Vector3.new(center.X + cxz[1] * half, floorTop, center.Z + cxz[2] * half)
		local column = SceneKit.findModel("Column"):Clone()
		column.Name = "CornerColumn" .. i
		column:PivotTo(CFrame.new(pos))
		column.Parent = model
		local toCenter = (Vector3.new(center.X, 0, center.Z) - Vector3.new(pos.X, 0, pos.Z)).Unit
		local y = floorTop + a.CornerTorchHeight
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { column }
		local from = Vector3.new(pos.X, y, pos.Z) + toCenter * a.CornerInset
		local hit = workspace:Raycast(from, -toCenter * a.CornerInset, params)
		local mount = hit and hit.Position or Vector3.new(pos.X, y, pos.Z) + toCenter
		SceneKit.newTorch(model, "CornerTorch" .. i, mount, toCenter, a.CornerFires[i], false)
	end

	-- слабый холодный свет сверху: 4 источника над площадкой, без теней
	local sky = a.SkyLight
	for i, cxz in corners do
		local holder = Instance.new("Part")
		holder.Name = "SkyLight" .. i
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CanTouch = false
		holder.Transparency = 1
		holder.Size = Vector3.new(1, 1, 1)
		holder.CFrame = CFrame.new(center.X + cxz[1] * sky.Grid, floorTop + sky.Height, center.Z + cxz[2] * sky.Grid)
		holder.Parent = model
		local light = Instance.new("PointLight")
		light.Color = SceneKit.rgb(sky.Color)
		light.Brightness = sky.Brightness
		light.Range = sky.Range
		light.Shadows = false
		light.Parent = holder
	end

	-- тестовые зомби: неподвижные, для проверки силуэта с боевой камеры
	for i, e in a.TestEnemies do
		local z = EnemyLook.Make(e.Kind)
		z.Name = "Test" .. e.Kind .. i
		z:PivotTo(CFrame.new(center.X + e.Offset[1], floorTop, center.Z + e.Offset[2]))
		z.Parent = model
	end

	model.PrimaryPart = floor
	return model
end

return ArenaTestBuilder
