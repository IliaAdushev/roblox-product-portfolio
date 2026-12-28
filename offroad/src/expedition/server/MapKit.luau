--!strict
-- Кирпичики карты: деталь, ёлка, хижина-лагерь, домик деревни, табличка, слой тумана.
-- Общие для генератора горы (MountainGenerator) и шаблонов испытаний (Challenges).
-- Пока простые детали; модели из Forge заменят их в конце (по команде автора).

local CollectionService = game:GetService("CollectionService")
local Assets = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Assets"))

local MapKit = {}

function MapKit.part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end
local part = MapKit.part

-- Невидимая деталь-метка (не мешает физике и лучам)
function MapKit.marker(parent: Instance, name: string, size: Vector3, cf: CFrame): Part
	local p = part(parent, name, size, cf, Color3.new())
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	return p
end

-- Ёлка в blocky-стиле: ствол (точка лебёдки) + 3 ступени кроны
function MapKit.tree(parent: Instance, pos: Vector3, scale: number, rng: Random, snowy: boolean?): Model
	return Assets.pine(parent, pos, scale, rng, snowy) -- общая ель (shared/Assets, можно брать в другие режимы)
end

-- Хижина-лагерь. facing: куда смотрит дверь (к дороге). Точка появления машины в 26 стадах перед дверью.
function MapKit.cabin(parent: Instance, id: string, pos: Vector3, facing: Vector3): Model
	local m = Instance.new("Model")
	m.Name = "Cabin_" .. id
	local cf = CFrame.lookAt(pos, pos + Vector3.new(facing.X, 0, facing.Z))
	local floor = part(m, "Floor", Vector3.new(18, 2, 16), cf, Color3.fromRGB(110, 84, 58), Enum.Material.WoodPlanks)
	part(m, "Walls", Vector3.new(15, 9, 13), cf * CFrame.new(0, 5.5, 0), Color3.fromRGB(150, 108, 70), Enum.Material.WoodPlanks)
	part(m, "RoofL", Vector3.new(9.5, 1.2, 17), cf * CFrame.new(-4, 11, 0) * CFrame.Angles(0, 0, math.rad(28)), Color3.fromRGB(150, 60, 50))
	part(m, "RoofR", Vector3.new(9.5, 1.2, 17), cf * CFrame.new(4, 11, 0) * CFrame.Angles(0, 0, math.rad(-28)), Color3.fromRGB(150, 60, 50))
	part(m, "Door", Vector3.new(3.4, 6.5, 0.4), cf * CFrame.new(0, 4.2, -6.6), Color3.fromRGB(80, 56, 36), Enum.Material.Wood)
	part(m, "Chimney", Vector3.new(2, 5, 2), cf * CFrame.new(4, 13, 3), Color3.fromRGB(120, 110, 100), Enum.Material.Cobblestone)
	-- стол-прилавок у двери (лавка снаряжения)
	local counter = part(m, "Counter", Vector3.new(6, 3, 2.4), cf * CFrame.new(-6, 1.5, -9), Color3.fromRGB(120, 86, 56), Enum.Material.WoodPlanks)
	counter:SetAttribute("Shop", true)
	MapKit.marker(m, "Spawn", Vector3.new(8, 1, 14), cf * CFrame.new(0, 0.5, -26))
	m.PrimaryPart = floor
	m:SetAttribute("PoiId", id)
	m.Parent = parent
	CollectionService:AddTag(m, "Cabin")
	return m
end

-- Домик деревни (декор), size 1..1.4
function MapKit.house(parent: Instance, pos: Vector3, facing: Vector3, size: number, rng: Random): Model
	local m = Instance.new("Model")
	m.Name = "House"
	local cf = CFrame.lookAt(pos, pos + Vector3.new(facing.X, 0, facing.Z))
	local wall = Color3.fromRGB(rng:NextInteger(170, 225), rng:NextInteger(150, 200), rng:NextInteger(120, 170))
	local roof = ({ Color3.fromRGB(150, 60, 50), Color3.fromRGB(70, 90, 120), Color3.fromRGB(90, 110, 70) })[rng:NextInteger(1, 3)]
	local base = part(m, "Base", Vector3.new(22, 2, 18) * Vector3.new(size, 1, size), cf, Color3.fromRGB(120, 110, 100), Enum.Material.Cobblestone)
	part(m, "Walls", Vector3.new(20 * size, 11, 16 * size), cf * CFrame.new(0, 6.5, 0), wall, Enum.Material.Plaster)
	part(m, "RoofL", Vector3.new(12 * size, 1.4, 20 * size), cf * CFrame.new(-5 * size, 13.5, 0) * CFrame.Angles(0, 0, math.rad(30)), roof)
	part(m, "RoofR", Vector3.new(12 * size, 1.4, 20 * size), cf * CFrame.new(5 * size, 13.5, 0) * CFrame.Angles(0, 0, math.rad(-30)), roof)
	part(m, "Door", Vector3.new(4, 7, 0.4), cf * CFrame.new(0, 4.5, -8 * size - 0.1), Color3.fromRGB(90, 62, 40), Enum.Material.Wood)
	for _, x in { -6, 6 } do
		part(m, "Window", Vector3.new(3, 3, 0.3), cf * CFrame.new(x * size, 7, -8 * size - 0.1), Color3.fromRGB(255, 220, 150), Enum.Material.Neon).Transparency = 0.3
	end
	m.PrimaryPart = base
	m.Parent = parent
	return m
end

-- Табличка-подсказка (видно издалека)
function MapKit.sign(parent: Instance, text: string, pos: Vector3): Part
	local post = part(parent, "Sign", Vector3.new(0.6, 8, 0.6), CFrame.new(pos + Vector3.new(0, 4, 0)), Color3.fromRGB(110, 80, 50), Enum.Material.Wood)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(16, 3.2)
	gui.StudsOffset = Vector3.new(0, 6, 0)
	gui.MaxDistance = 220
	gui.Parent = post
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(245, 235, 210)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.fromRGB(50, 40, 30)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = text
	label.Parent = gui
	local c = Instance.new("UICorner")
	c.Parent = label
	return post
end

-- Указатель со стрелкой (доска на столбе, стрелка смотрит по направлению dir)
function MapKit.arrowSign(parent: Instance, text: string, pos: Vector3, dir: Vector3): Model
	local m = Instance.new("Model")
	m.Name = "ArrowSign"
	local flat = Vector3.new(dir.X, 0, dir.Z).Unit
	part(m, "Post", Vector3.new(0.8, 10, 0.8), CFrame.new(pos + Vector3.new(0, 5, 0)), Color3.fromRGB(110, 80, 50), Enum.Material.Wood)
	local board = part(m, "Board", Vector3.new(0.4, 2.6, 9), CFrame.lookAt(pos + Vector3.new(0, 9, 0), pos + Vector3.new(0, 9, 0) + flat) * CFrame.new(0, 0, -3) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(200, 160, 100), Enum.Material.WoodPlanks)
	local tip = Instance.new("WedgePart")
	tip.Anchored = true
	tip.Size = Vector3.new(0.4, 2.6, 2.4)
	tip.CFrame = CFrame.lookAt(pos + Vector3.new(0, 9, 0), pos + Vector3.new(0, 9, 0) + flat) * CFrame.new(0, 0, -8.7) * CFrame.Angles(0, math.rad(180), 0)
	tip.Color = board.Color
	tip.Material = Enum.Material.WoodPlanks
	tip.Parent = m
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Right
	gui.PixelsPerStud = 40
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(60, 40, 20)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = text
	label.Parent = gui
	local gui2 = gui:Clone()
	gui2.Face = Enum.NormalId.Left
	gui2.Parent = board
	m.Parent = parent
	return m
end

-- Туман в ущелье: несколько полупрозрачных слоёв (дно "в облаках")
function MapKit.fog(parent: Instance, center: Vector3, size: Vector2, layers: number, step: number)
	for k = 0, layers - 1 do
		local f = MapKit.marker(parent, "Fog", Vector3.new(size.X, 0.2, size.Y), CFrame.new(center + Vector3.new(0, k * step, 0)))
		f.Transparency = 0.35 + k * (0.5 / math.max(1, layers - 1))
		f.Color = Color3.fromRGB(225, 230, 238)
		f.Material = Enum.Material.SmoothPlastic
		f.CastShadow = false
	end
end

return MapKit
