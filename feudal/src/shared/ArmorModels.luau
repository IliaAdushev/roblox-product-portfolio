--!strict
-- Броня из простых деталей (заглушки до моделей ForgeGUI). Детали приварены к частям тела R15.
-- Тир 1: ткань (стёганка), 2: кольчуга, 3: латы. Цвет накидки = цвет команды.
-- Все детали CanQuery = false: трассеры бьют по телу, а урон считает таблица брони.

local ArmorModels = {}

local CLOTH = Color3.fromRGB(150, 128, 96)
local MAIL = Color3.fromRGB(120, 124, 130)
local PLATE = Color3.fromRGB(200, 204, 210)
local LEATHER = Color3.fromRGB(70, 46, 30)
local DARK_PLATE = Color3.fromRGB(110, 114, 122)

type Piece = {
	part: string, -- к какой части тела
	size: Vector3, -- в долях размера части тела (scale) + запас
	offset: CFrame?,
	color: Color3,
	material: Enum.Material,
	reflectance: number?,
	shape: ("Block" | "Ball" | "Cylinder")?,
	absolute: boolean?, -- size в студах, а не в долях
}

local function piece(t: Piece): Piece
	return t
end

local function torso(tier: number, team: Color3): { Piece }
	local list: { Piece } = {}
	if tier >= 1 then
		-- стёганка
		table.insert(list, piece({ part = "UpperTorso", size = Vector3.new(1.08, 1.04, 1.12), color = CLOTH, material = Enum.Material.Fabric }))
		table.insert(list, piece({ part = "LowerTorso", size = Vector3.new(1.1, 1.25, 1.14), offset = CFrame.new(0, -0.12, 0), color = CLOTH, material = Enum.Material.Fabric }))
		table.insert(list, piece({ part = "RightUpperArm", size = Vector3.new(1.12, 0.95, 1.12), color = CLOTH, material = Enum.Material.Fabric }))
		table.insert(list, piece({ part = "LeftUpperArm", size = Vector3.new(1.12, 0.95, 1.12), color = CLOTH, material = Enum.Material.Fabric }))
	end
	if tier >= 2 then
		-- кольчуга и накидка цвета команды
		table.insert(list, piece({ part = "UpperTorso", size = Vector3.new(1.12, 1.06, 1.16), color = MAIL, material = Enum.Material.DiamondPlate, reflectance = 0.05 }))
		table.insert(list, piece({ part = "UpperTorso", size = Vector3.new(0.7, 1.0, 1.2), offset = CFrame.new(0, -0.02, 0), color = team, material = Enum.Material.Fabric }))
		table.insert(list, piece({ part = "LowerTorso", size = Vector3.new(0.72, 1.6, 1.2), offset = CFrame.new(0, -0.25, 0), color = team, material = Enum.Material.Fabric }))
		table.insert(list, piece({ part = "RightLowerArm", size = Vector3.new(1.12, 0.9, 1.12), color = MAIL, material = Enum.Material.DiamondPlate }))
		table.insert(list, piece({ part = "LeftLowerArm", size = Vector3.new(1.12, 0.9, 1.12), color = MAIL, material = Enum.Material.DiamondPlate }))
	end
	if tier >= 3 then
		-- кираса и наплечники
		table.insert(list, piece({ part = "UpperTorso", size = Vector3.new(1.16, 0.95, 1.22), offset = CFrame.new(0, -0.05, 0), color = PLATE, material = Enum.Material.Metal, reflectance = 0.18 }))
		for _, side in { "Right", "Left" } do
			local sx = if side == "Right" then 0.12 else -0.12
			table.insert(list, piece({ part = side .. "UpperArm", size = Vector3.new(1.35, 0.6, 1.3), offset = CFrame.new(sx, 0.32, 0), color = PLATE, material = Enum.Material.Metal, reflectance = 0.18 }))
			table.insert(list, piece({ part = side .. "LowerArm", size = Vector3.new(1.2, 0.8, 1.2), color = PLATE, material = Enum.Material.Metal, reflectance = 0.15 }))
			table.insert(list, piece({ part = side .. "Hand", size = Vector3.new(1.2, 1.1, 1.2), color = DARK_PLATE, material = Enum.Material.Metal, reflectance = 0.1 }))
		end
	end
	return list
end

local function head(tier: number): { Piece }
	local list: { Piece } = {}
	if tier == 1 then
		-- стёганый подшлемник
		table.insert(list, piece({ part = "Head", size = Vector3.new(1.12, 0.62, 1.12), offset = CFrame.new(0, 0.22, 0.04), color = CLOTH, material = Enum.Material.Fabric }))
	elseif tier == 2 then
		-- шлем-капалин с полями и кольчужная бармица
		table.insert(list, piece({ part = "Head", size = Vector3.new(1.18, 0.62, 1.18), offset = CFrame.new(0, 0.28, 0), color = PLATE, material = Enum.Material.Metal, reflectance = 0.15, shape = "Ball" }))
		table.insert(list, piece({ part = "Head", size = Vector3.new(1.6, 0.06, 1.6), offset = CFrame.new(0, 0.2, 0), color = PLATE, material = Enum.Material.Metal, reflectance = 0.15, shape = "Cylinder" }))
		table.insert(list, piece({ part = "Head", size = Vector3.new(1.16, 0.55, 1.16), offset = CFrame.new(0, -0.3, 0.06), color = MAIL, material = Enum.Material.DiamondPlate }))
	elseif tier >= 3 then
		-- закрытый шлем (бацинет) со смотровой щелью
		table.insert(list, piece({ part = "Head", size = Vector3.new(1.22, 1.18, 1.22), offset = CFrame.new(0, 0.04, 0), color = PLATE, material = Enum.Material.Metal, reflectance = 0.2 }))
		table.insert(list, piece({ part = "Head", size = Vector3.new(0.9, 0.08, 0.1), offset = CFrame.new(0, 0.08, -0.62), color = Color3.fromRGB(20, 20, 22), material = Enum.Material.SmoothPlastic, absolute = false }))
		table.insert(list, piece({ part = "Head", size = Vector3.new(0.12, 0.5, 0.12), offset = CFrame.new(0, 0.62, 0), color = PLATE, material = Enum.Material.Metal, reflectance = 0.2 }))
	end
	return list
end

local function legs(tier: number): { Piece }
	local list: { Piece } = {}
	if tier >= 1 then
		for _, side in { "Right", "Left" } do
			table.insert(list, piece({ part = side .. "LowerLeg", size = Vector3.new(1.14, 0.75, 1.14), offset = CFrame.new(0, -0.1, 0), color = LEATHER, material = Enum.Material.Leather }))
			table.insert(list, piece({ part = side .. "Foot", size = Vector3.new(1.14, 1.2, 1.12), color = LEATHER, material = Enum.Material.Leather }))
		end
	end
	if tier >= 2 then
		for _, side in { "Right", "Left" } do
			table.insert(list, piece({ part = side .. "UpperLeg", size = Vector3.new(1.12, 0.98, 1.12), color = MAIL, material = Enum.Material.DiamondPlate }))
		end
	end
	if tier >= 3 then
		for _, side in { "Right", "Left" } do
			table.insert(list, piece({ part = side .. "LowerLeg", size = Vector3.new(1.2, 0.85, 1.22), color = PLATE, material = Enum.Material.Metal, reflectance = 0.18 }))
			table.insert(list, piece({ part = side .. "UpperLeg", size = Vector3.new(1.2, 0.7, 1.24), offset = CFrame.new(0, 0.05, 0), color = PLATE, material = Enum.Material.Metal, reflectance = 0.18 }))
			table.insert(list, piece({ part = side .. "LowerLeg", size = Vector3.new(0.6, 0.35, 1.3), offset = CFrame.new(0, 0.45, -0.05), color = DARK_PLATE, material = Enum.Material.Metal, reflectance = 0.12, shape = "Ball" }))
		end
	end
	return list
end

-- Снять старую броню и надеть новую.
function ArmorModels.apply(character: Model, tiers: { Head: number, Torso: number, Legs: number }, teamColor: Color3?)
	local old = character:FindFirstChild("F_Armor")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "F_Armor"
	local all: { Piece } = {}
	for _, p in torso(tiers.Torso, teamColor or Color3.fromRGB(120, 32, 32)) do
		table.insert(all, p)
	end
	for _, p in head(tiers.Head) do
		table.insert(all, p)
	end
	for _, p in legs(tiers.Legs) do
		table.insert(all, p)
	end
	for _, spec in all do
		local body = character:FindFirstChild(spec.part)
		if body and body:IsA("BasePart") then
			local p = Instance.new("Part")
			p.Name = "Armor_" .. spec.part
			if spec.shape == "Ball" then
				p.Shape = Enum.PartType.Ball
			elseif spec.shape == "Cylinder" then
				p.Shape = Enum.PartType.Cylinder
			end
			local size = if spec.absolute then spec.size else body.Size * spec.size
			if spec.shape == "Cylinder" then
				-- ось цилиндра X: кладём плашмя (поля шлема)
				p.Size = Vector3.new(size.Y, size.X, size.Z)
				p.CFrame = body.CFrame * (spec.offset or CFrame.new()) * CFrame.Angles(0, 0, math.rad(90))
			else
				p.Size = size
				p.CFrame = body.CFrame * (spec.offset or CFrame.new())
			end
			p.Color = spec.color
			p.Material = spec.material
			p.Reflectance = spec.reflectance or 0
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			p:SetAttribute("BodyPart", spec.part)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = body
			weld.Part1 = p
			weld.Parent = p
			p.Parent = folder
		end
	end
	folder.Parent = character
end

return ArmorModels
