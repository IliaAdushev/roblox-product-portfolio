--!strict
-- Модели оружия из простых деталей (заглушки до моделей ForgeGUI).
-- Договорённость: точка (0,0,0) модели = основной хват (правая рука), +Y вдоль клинка к острию,
-- -Z сторона лезвия. Attachment "GripR" и "GripL" показывают, куда ставить руки.
-- Чтобы заменить на настоящую модель: положить Model в ReplicatedStorage.Assets.Weapons с именем id,
-- у модели должна быть часть "Handle" в точке хвата с той же ориентацией.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Weapons = require(script.Parent.Config.Weapons)

local WeaponModels = {}

local STEEL = Color3.fromRGB(196, 200, 206)
local DARK_STEEL = Color3.fromRGB(92, 96, 104)
local WOOD = Color3.fromRGB(104, 70, 44)
local LEATHER = Color3.fromRGB(58, 38, 26)
local BRASS = Color3.fromRGB(176, 140, 72)

type PartSpec = {
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: ("Block" | "Ball" | "Cylinder" | "Wedge")?,
	reflectance: number?,
}

local function blade(y0: number, y1: number, width: number, thick: number, color: Color3?): { PartSpec }
	local len = y1 - y0
	local tipLen = math.min(width * 1.6, len * 0.25)
	local body = len - tipLen
	local c = color or STEEL
	return {
		{
			size = Vector3.new(width, body, thick),
			cf = CFrame.new(0, y0 + body / 2, 0),
			color = c,
			material = Enum.Material.Metal,
			reflectance = 0.15,
		},
		-- остриё: два клина
		{
			size = Vector3.new(thick, tipLen, width / 2),
			cf = CFrame.new(width / 4, y0 + body + tipLen / 2, 0) * CFrame.Angles(0, math.rad(90), 0),
			color = c,
			material = Enum.Material.Metal,
			shape = "Wedge",
			reflectance = 0.15,
		},
		{
			size = Vector3.new(thick, tipLen, width / 2),
			cf = CFrame.new(-width / 4, y0 + body + tipLen / 2, 0) * CFrame.Angles(0, math.rad(-90), 0),
			color = c,
			material = Enum.Material.Metal,
			shape = "Wedge",
			reflectance = 0.15,
		},
		-- дол (тёмная полоса по центру)
		{
			size = Vector3.new(width * 0.22, body * 0.75, thick + 0.01),
			cf = CFrame.new(0, y0 + body * 0.4, 0),
			color = DARK_STEEL,
			material = Enum.Material.Metal,
		},
	}
end

local function handle(y0: number, y1: number, radius: number, color: Color3?): PartSpec
	return {
		size = Vector3.new(y1 - y0, radius * 2, radius * 2),
		cf = CFrame.new(0, (y0 + y1) / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = color or LEATHER,
		material = Enum.Material.Fabric,
		shape = "Cylinder",
	}
end

local function guard(y: number, width: number, color: Color3?): PartSpec
	return {
		size = Vector3.new(width, 0.09, 0.16),
		cf = CFrame.new(0, y, 0),
		color = color or DARK_STEEL,
		material = Enum.Material.Metal,
		reflectance = 0.1,
	}
end

local function pommel(y: number, size: number, color: Color3?): PartSpec
	return {
		size = Vector3.new(size, size, size),
		cf = CFrame.new(0, y, 0),
		color = color or DARK_STEEL,
		material = Enum.Material.Metal,
		shape = "Ball",
		reflectance = 0.1,
	}
end

type Spec = { parts: { PartSpec }, offHand: number? }

local SPECS: { [string]: () -> Spec } = {
	ArmingSword = function()
		local parts = blade(0.22, 2.5, 0.2, 0.055)
		table.insert(parts, handle(-0.28, 0.2, 0.055))
		table.insert(parts, guard(0.2, 0.85))
		table.insert(parts, pommel(-0.33, 0.17))
		return { parts = parts }
	end,
	Longsword = function()
		local parts = blade(0.22, 3.5, 0.21, 0.055)
		table.insert(parts, handle(-0.75, 0.2, 0.055))
		table.insert(parts, guard(0.2, 1.05))
		table.insert(parts, pommel(-0.8, 0.18))
		return { parts = parts, offHand = -0.5 }
	end,
	Messer = function()
		local parts = blade(0.22, 3.27, 0.28, 0.06)
		-- обух темнее: лезвие с одной стороны
		table.insert(parts, {
			size = Vector3.new(0.05, 2.6, 0.045),
			cf = CFrame.new(0, 0.22 + 1.3, 0.0) * CFrame.new(0, 0, 0),
			color = DARK_STEEL,
			material = Enum.Material.Metal,
		})
		table.insert(parts, handle(-0.75, 0.2, 0.06, WOOD))
		table.insert(parts, guard(0.2, 0.75))
		-- нагель (шип на гарде)
		table.insert(parts, {
			size = Vector3.new(0.06, 0.06, 0.22),
			cf = CFrame.new(0.1, 0.25, -0.1),
			color = DARK_STEEL,
			material = Enum.Material.Metal,
		})
		table.insert(parts, pommel(-0.8, 0.16, BRASS))
		return { parts = parts, offHand = -0.5 }
	end,
	Mace = function()
		local parts: { PartSpec } = {
			handle(-0.35, 1.6, 0.06, DARK_STEEL),
			handle(-0.35, 0.15, 0.07, LEATHER),
		}
		-- голова с перьями
		for i = 0, 5 do
			local a = math.rad(i * 60)
			table.insert(parts, {
				size = Vector3.new(0.06, 0.42, 0.26),
				cf = CFrame.new(0, 1.75, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -0.12),
				color = STEEL,
				material = Enum.Material.Metal,
				reflectance = 0.1,
			})
		end
		table.insert(parts, pommel(1.98, 0.14))
		table.insert(parts, pommel(-0.38, 0.13))
		return { parts = parts }
	end,
	WarAxe = function()
		local parts: { PartSpec } = {
			handle(-1.1, 2.25, 0.07, WOOD),
			-- лезвие топора смотрит в -Z
			{
				size = Vector3.new(0.06, 0.7, 0.55),
				cf = CFrame.new(0, 1.95, -0.3),
				color = STEEL,
				material = Enum.Material.Metal,
				reflectance = 0.15,
			},
			{
				size = Vector3.new(0.06, 0.3, 0.35),
				cf = CFrame.new(0, 1.95, -0.62) * CFrame.Angles(math.rad(180), 0, 0),
				color = STEEL,
				material = Enum.Material.Metal,
				shape = "Wedge",
			},
			{
				size = Vector3.new(0.14, 0.32, 0.22),
				cf = CFrame.new(0, 1.95, 0.02),
				color = DARK_STEEL,
				material = Enum.Material.Metal,
			},
		}
		return { parts = parts, offHand = -0.8 }
	end,
	Zweihander = function()
		local parts = blade(0.45, 4.5, 0.24, 0.06)
		-- рикассо, обмотанное кожей
		table.insert(parts, {
			size = Vector3.new(0.12, 0.6, 0.06),
			cf = CFrame.new(0, 0.6, 0),
			color = LEATHER,
			material = Enum.Material.Fabric,
		})
		-- крюки
		table.insert(parts, {
			size = Vector3.new(0.45, 0.06, 0.06),
			cf = CFrame.new(0, 0.95, 0),
			color = DARK_STEEL,
			material = Enum.Material.Metal,
		})
		table.insert(parts, handle(-0.95, 0.2, 0.06))
		table.insert(parts, guard(0.22, 1.5))
		table.insert(parts, pommel(-1.0, 0.2))
		return { parts = parts, offHand = -0.6 }
	end,
	Maul = function()
		local parts: { PartSpec } = {
			handle(-1.6, 1.75, 0.075, WOOD),
			{
				size = Vector3.new(0.5, 0.5, 0.95),
				cf = CFrame.new(0, 1.85, 0),
				color = DARK_STEEL,
				material = Enum.Material.Metal,
				reflectance = 0.05,
			},
			{
				size = Vector3.new(0.56, 0.12, 1.0),
				cf = CFrame.new(0, 1.85, 0),
				color = Color3.fromRGB(70, 72, 78),
				material = Enum.Material.Metal,
			},
		}
		return { parts = parts, offHand = -1.0 }
	end,
	Spear = function()
		local parts: { PartSpec } = {
			handle(-2.2, 5.5, 0.065, WOOD),
			-- наконечник
			{
				size = Vector3.new(0.05, 0.55, 0.1),
				cf = CFrame.new(0, 5.78, -0.05) * CFrame.Angles(0, math.rad(90), 0),
				color = STEEL,
				material = Enum.Material.Metal,
				shape = "Wedge",
				reflectance = 0.15,
			},
			{
				size = Vector3.new(0.05, 0.55, 0.1),
				cf = CFrame.new(0, 5.78, 0.05) * CFrame.Angles(0, math.rad(-90), 0),
				color = STEEL,
				material = Enum.Material.Metal,
				shape = "Wedge",
				reflectance = 0.15,
			},
			handle(5.4, 5.55, 0.08, DARK_STEEL),
		}
		return { parts = parts, offHand = -1.2 }
	end,
	Fists = function()
		return { parts = {} }
	end,
}

local function makePart(spec: PartSpec, handleCF: CFrame): BasePart
	local p: BasePart
	if spec.shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		local part = Instance.new("Part")
		if spec.shape == "Ball" then
			part.Shape = Enum.PartType.Ball
		elseif spec.shape == "Cylinder" then
			part.Shape = Enum.PartType.Cylinder
		end
		p = part
	end
	p.Size = spec.size
	p.CFrame = handleCF * spec.cf
	p.Color = spec.color
	p.Material = spec.material
	p.Reflectance = spec.reflectance or 0
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = true
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

-- Собрать модель оружия. Если есть готовая модель в ReplicatedStorage.Assets.Weapons, берём её.
function WeaponModels.build(id: string): Model
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local custom = assets and assets:FindFirstChild("Weapons") and assets.Weapons:FindFirstChild(id)
	if custom and custom:IsA("Model") and custom:FindFirstChild("Handle") then
		local m = custom:Clone()
		m.PrimaryPart = m:FindFirstChild("Handle") :: BasePart
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.Massless = true
			end
		end
		return m
	end

	local spec = (SPECS[id] or SPECS.Fists)()
	local model = Instance.new("Model")
	model.Name = id
	local h = Instance.new("Part")
	h.Name = "Handle"
	h.Size = Vector3.new(0.1, 0.1, 0.1)
	h.Transparency = 1
	h.CanCollide = false
	h.CanQuery = false
	h.CanTouch = false
	h.Massless = true
	h.Anchored = true
	h.CFrame = CFrame.new()
	h.Parent = model
	model.PrimaryPart = h
	for _, ps in spec.parts do
		local p = makePart(ps, CFrame.new())
		p.Parent = model
	end
	local gr = Instance.new("Attachment")
	gr.Name = "GripR"
	gr.Parent = h
	local def = Weapons[id]
	if spec.offHand and def and def.hands == "Two" then
		local gl = Instance.new("Attachment")
		gl.Name = "GripL"
		gl.Position = Vector3.new(0, spec.offHand, 0)
		gl.Parent = h
	end
	return model
end

-- Переставить все детали оружия: модель анкерная, двигаем PivotTo.
function WeaponModels.place(model: Model, cf: CFrame)
	model:PivotTo(cf)
end

return WeaponModels
