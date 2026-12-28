--!strict
-- Визуальные модели оружия (только на клиенте, сервер считает удары по Config/Weapons).
--
-- Настоящая модель берётся из ReplicatedStorage/Assets/Weapons/<WeaponId>, если она там есть.
-- Требования к модели (см. docs/weapon-assets.md):
--   * Model с Attachment "Grip" в любой детали: точка основного хвата,
--     ось +Y этого Attachment смотрит к острию, ось -Z в сторону лезвия.
--   * Длина клинка должна примерно совпадать с bladeEnd в конфиге.
-- Если модели нет, собирается заглушка из простых Part.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Weapons = require(script.Parent.Config.Weapons)
local GearConfig = require(script.Parent.Config.Gear)

type WeaponDef = Weapons.WeaponDef
type GearDef = GearConfig.GearDef

export type WeaponVisual = {
	model: Model,
	root: BasePart,
	weaponToRoot: CFrame, -- где root относительно точки хвата
	mainGrip: Attachment,
	offGrip: Attachment,
	trail: Trail, -- след за клинком во время удара (по умолчанию выключен)
	def: WeaponDef,
}

local WeaponModels = {}

local METAL = Color3.fromRGB(200, 204, 210)
local DARK_METAL = Color3.fromRGB(90, 92, 98)
local WOOD = Color3.fromRGB(105, 70, 40)
local LEATHER = Color3.fromRGB(60, 40, 30)

local function part(model: Model, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.Parent = model
	return p
end

local function wedge(model: Model, name: string, size: Vector3, cf: CFrame, color: Color3): BasePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.Metal
	p.Parent = model
	return p
end

-- Все заглушки строятся в "пространстве оружия": хват в (0,0,0), клинок вдоль +Y, лезвие в -Z.

-- Кольцо (цилиндр) вокруг рукояти на высоте y: обмотка, муфта, гарда катаны.
local function ring(model: Model, name: string, y: number, diameter: number, height: number, color: Color3, material: Enum.Material): BasePart
	-- цилиндр Roblox вытянут по X, поворачиваем его ось вдоль рукояти
	return part(
		model,
		name,
		Vector3.new(height, diameter, diameter),
		CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material,
		Enum.PartType.Cylinder
	)
end

-- Остриё: два клина, сходящихся в точку (над bladeTop).
local function tip(model: Model, bladeTop: number, length: number, width: number, thickness: number, color: Color3)
	local half = width / 2
	wedge(model, "TipA", Vector3.new(thickness, length, half), CFrame.new(0, bladeTop + length / 2, -half / 2), color)
	wedge(model, "TipB", Vector3.new(thickness, length, half), CFrame.new(0, bladeTop + length / 2, half / 2) * CFrame.Angles(0, math.rad(180), 0), color)
end

local function buildSword(model: Model, def: WeaponDef, slim: boolean): BasePart
	local bladeColor = def.color or METAL
	local handleTop = 0.2
	local handleBottom = (def.offGrip or -0.4) - 0.25
	local handleLength = handleTop - handleBottom
	local handle = part(
		model,
		"Handle",
		Vector3.new(0.16, handleLength, 0.16),
		CFrame.new(0, (handleTop + handleBottom) / 2, 0),
		LEATHER,
		Enum.Material.Fabric
	)
	-- обмотка рукояти
	local wraps = if slim then 6 else 4
	for i = 1, wraps do
		local y = handleBottom + handleLength * i / (wraps + 1)
		local color = if slim then Color3.fromRGB(235, 230, 220) else Color3.fromRGB(40, 26, 18)
		ring(model, "Wrap", y, 0.185, 0.04, color, Enum.Material.Fabric)
	end

	if slim then
		-- катана: круглая цуба, золотая муфта, плоское навершие
		ring(model, "Guard", handleTop + 0.03, 0.36, 0.06, DARK_METAL, Enum.Material.Metal)
		part(model, "Collar", Vector3.new(0.08, 0.12, 0.2), CFrame.new(0, handleTop + 0.12, 0), Color3.fromRGB(212, 170, 70), Enum.Material.Metal)
		part(model, "Pommel", Vector3.new(0.19, 0.08, 0.19), CFrame.new(0, handleBottom - 0.04, 0), DARK_METAL, Enum.Material.Metal)
	else
		-- меч: перекрестье с шарами на концах, тяжёлое навершие
		part(model, "Guard", Vector3.new(0.14, 0.12, 1.1), CFrame.new(0, handleTop + 0.06, 0), DARK_METAL, Enum.Material.Metal)
		for _, z in { -0.55, 0.55 } do
			part(model, "GuardEnd", Vector3.new(0.16, 0.16, 0.16), CFrame.new(0, handleTop + 0.06, z), DARK_METAL, Enum.Material.Metal, Enum.PartType.Ball)
		end
		part(model, "Pommel", Vector3.new(0.28, 0.28, 0.28), CFrame.new(0, handleBottom - 0.09, 0), DARK_METAL, Enum.Material.Metal, Enum.PartType.Ball)
		ring(model, "PommelCap", handleBottom - 0.22, 0.12, 0.06, DARK_METAL, Enum.Material.Metal)
	end

	local bladeBottom = handleTop + 0.1
	local tipLength = if slim then 0.35 else 0.45
	local bladeTop = def.bladeEnd - tipLength
	local width = if slim then 0.16 else 0.24
	local bladeLength = bladeTop - bladeBottom
	local blade = part(
		model,
		"Blade",
		Vector3.new(0.05, bladeLength, width),
		CFrame.new(0, (bladeTop + bladeBottom) / 2, 0),
		bladeColor,
		Enum.Material.Metal
	)
	blade.Reflectance = 0.12
	if slim then
		-- хамон: светлая полоса вдоль режущей кромки
		part(
			model,
			"Hamon",
			Vector3.new(0.056, bladeLength, width * 0.32),
			CFrame.new(0, (bladeTop + bladeBottom) / 2, -width * 0.34),
			bladeColor:Lerp(Color3.new(1, 1, 1), 0.55),
			Enum.Material.Metal
		)
	else
		-- дол: тёмная канавка по центру клинка
		part(
			model,
			"Fuller",
			Vector3.new(0.056, bladeLength * 0.7, width * 0.22),
			CFrame.new(0, bladeBottom + bladeLength * 0.38, 0),
			bladeColor:Lerp(Color3.new(0, 0, 0), 0.35),
			Enum.Material.Metal
		)
	end
	tip(model, bladeTop, tipLength, width, 0.05, bladeColor)
	return handle
end

local function buildPolearm(model: Model, def: WeaponDef, headKind: string): BasePart
	local bottom = (def.offGrip or -0.3) - 0.3
	local top = def.bladeEnd
	local haft = part(model, "Haft", Vector3.new(0.18, top - bottom, 0.18), CFrame.new(0, (top + bottom) / 2, 0), WOOD, Enum.Material.Wood)
	-- кожаная обмотка под руками и металлический наконечник снизу
	ring(model, "Grip", 0, 0.21, 0.45, LEATHER, Enum.Material.Fabric)
	if def.offGrip then
		ring(model, "GripOff", def.offGrip, 0.21, 0.4, LEATHER, Enum.Material.Fabric)
	end
	ring(model, "Butt", bottom + 0.05, 0.22, 0.1, DARK_METAL, Enum.Material.Metal)
	local headY = def.bladeEnd - 0.45

	if headKind == "Axe" or headKind == "BeardedAxe" then
		ring(model, "Collar", headY - 0.5, 0.24, 0.12, DARK_METAL, Enum.Material.Metal)
		if headKind == "BeardedAxe" then
			-- бородовидный: лезвие вытянуто вниз
			part(model, "Head", Vector3.new(0.1, 0.5, 0.55), CFrame.new(0, headY + 0.1, -0.36), DARK_METAL, Enum.Material.Metal)
			part(model, "Beard", Vector3.new(0.08, 0.75, 0.22), CFrame.new(0, headY - 0.12, -0.7), DARK_METAL, Enum.Material.Metal)
			local edge = part(model, "Edge", Vector3.new(0.06, 1.05, 0.12), CFrame.new(0, headY - 0.05, -0.86), METAL, Enum.Material.Metal)
			edge.Reflectance = 0.15
			part(model, "Back", Vector3.new(0.16, 0.3, 0.24), CFrame.new(0, headY + 0.1, 0.16), DARK_METAL, Enum.Material.Metal)
		else
			part(model, "Head", Vector3.new(0.12, 0.8, 0.75), CFrame.new(0, headY, -0.42), DARK_METAL, Enum.Material.Metal)
			local edge = part(model, "Edge", Vector3.new(0.07, 1.25, 0.16), CFrame.new(0, headY, -0.84), METAL, Enum.Material.Metal)
			edge.Reflectance = 0.15
			part(model, "Back", Vector3.new(0.18, 0.36, 0.3), CFrame.new(0, headY, 0.18), DARK_METAL, Enum.Material.Metal)
		end
		part(model, "Cap", Vector3.new(0.22, 0.12, 0.22), CFrame.new(0, top + 0.02, 0), DARK_METAL, Enum.Material.Metal)
	elseif headKind == "Hammer" then
		ring(model, "Collar", headY - 0.4, 0.26, 0.14, DARK_METAL, Enum.Material.Metal)
		part(model, "Head", Vector3.new(0.5, 0.5, 1.0), CFrame.new(0, headY, 0), DARK_METAL, Enum.Material.Metal)
		part(model, "Face", Vector3.new(0.58, 0.58, 0.1), CFrame.new(0, headY, -0.55), METAL, Enum.Material.Metal)
		part(model, "Spike", Vector3.new(0.14, 0.14, 0.45), CFrame.new(0, headY, 0.7), METAL, Enum.Material.Metal)
		part(model, "TopSpike", Vector3.new(0.1, 0.4, 0.1), CFrame.new(0, headY + 0.45, 0), METAL, Enum.Material.Metal)
	elseif headKind == "Staff" then
		local glow = def.color or METAL
		local orb = part(model, "Orb", Vector3.new(0.7, 0.7, 0.7), CFrame.new(0, def.bladeEnd - 0.2, 0), glow, Enum.Material.Neon, Enum.PartType.Ball)
		orb.Transparency = 0.1
		local light = Instance.new("PointLight")
		light.Color = glow
		light.Range = 7
		light.Brightness = 1.2
		light.Parent = orb
		part(model, "OrbHolder", Vector3.new(0.3, 0.5, 0.3), CFrame.new(0, def.bladeEnd - 0.75, 0), DARK_METAL, Enum.Material.Metal)
		-- три лапки, держащие шар
		for i = 0, 2 do
			local angle = math.rad(i * 120)
			local out = CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -0.32)
			part(
				model,
				"Prong",
				Vector3.new(0.07, 0.6, 0.07),
				CFrame.new(0, def.bladeEnd - 0.35, 0) * out * CFrame.Angles(math.rad(-15), 0, 0),
				DARK_METAL,
				Enum.Material.Metal
			)
		end
	elseif headKind == "Mace" then
		ring(model, "Collar", headY - 0.38, 0.24, 0.12, DARK_METAL, Enum.Material.Metal)
		part(model, "Head", Vector3.new(0.55, 0.55, 0.55), CFrame.new(0, headY, 0), DARK_METAL, Enum.Material.Metal, Enum.PartType.Ball)
		-- перья (пластины) вокруг шара
		for i = 0, 3 do
			part(
				model,
				"Flange",
				Vector3.new(0.06, 0.6, 0.78),
				CFrame.new(0, headY, 0) * CFrame.Angles(0, math.rad(i * 45), 0),
				METAL,
				Enum.Material.Metal
			)
		end
		part(model, "TopSpike", Vector3.new(0.1, 0.25, 0.1), CFrame.new(0, headY + 0.38, 0), METAL, Enum.Material.Metal)
	else -- копьё и алебарда: листовидный наконечник
		ring(model, "Socket", def.bladeEnd - 1.0, 0.22, 0.3, DARK_METAL, Enum.Material.Metal)
		local leafTop = def.bladeEnd - 0.3
		local leaf = part(model, "Tip", Vector3.new(0.05, 0.55, 0.26), CFrame.new(0, leafTop - 0.275, 0), METAL, Enum.Material.Metal)
		leaf.Reflectance = 0.12
		tip(model, leafTop, 0.3, 0.26, 0.05, METAL)
		if headKind == "Halberd" then
			local axeY = def.bladeEnd - 1.05
			part(model, "Head", Vector3.new(0.08, 0.7, 0.55), CFrame.new(0, axeY, -0.36), DARK_METAL, Enum.Material.Metal)
			local edge = part(model, "Edge", Vector3.new(0.06, 0.95, 0.12), CFrame.new(0, axeY, -0.68), METAL, Enum.Material.Metal)
			edge.Reflectance = 0.15
			part(model, "BackSpike", Vector3.new(0.08, 0.12, 0.45), CFrame.new(0, axeY, 0.3), METAL, Enum.Material.Metal)
		end
	end
	return haft
end

local function buildPlaceholder(def: WeaponDef): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = def.id
	local root: BasePart
	local kind = def.placeholder
	if kind == "Sword" then
		root = buildSword(model, def, false)
	elseif kind == "Katana" then
		root = buildSword(model, def, true)
	else
		-- древковое: топоры, молот, булава, копьё, алебарда, посох
		root = buildPolearm(model, def, kind)
	end
	local grip = Instance.new("Attachment")
	grip.Name = "Grip"
	grip.CFrame = root.CFrame:Inverse() -- хват в начале координат пространства оружия
	grip.Parent = root
	return model, root
end

local function findGrip(model: Model): Attachment?
	for _, d in model:GetDescendants() do
		if d:IsA("Attachment") and d.Name == "Grip" then
			return d
		end
	end
	return nil
end

local function finishVisual(model: Model, grip: Attachment, def: WeaponDef): WeaponVisual
	local root = (grip.Parent :: BasePart)
	model.PrimaryPart = root
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = d == root
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			if d ~= root then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = root
				weld.Part1 = d
				weld.Parent = d
			end
		end
	end
	local weaponToRoot = grip.WorldCFrame:Inverse() * root.CFrame
	local mainGrip = Instance.new("Attachment")
	mainGrip.Name = "BC_MainGrip"
	mainGrip.CFrame = weaponToRoot:Inverse()
	mainGrip.Parent = root
	local offGrip = Instance.new("Attachment")
	offGrip.Name = "BC_OffGrip"
	offGrip.CFrame = weaponToRoot:Inverse() * CFrame.new(0, def.offGrip or 0, 0)
	offGrip.Parent = root
	-- след: полоса между началом и концом клинка
	local a0 = Instance.new("Attachment")
	a0.Name = "BC_TrailStart"
	a0.CFrame = weaponToRoot:Inverse() * CFrame.new(0, def.bladeStart, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = "BC_TrailEnd"
	a1.CFrame = weaponToRoot:Inverse() * CFrame.new(0, def.bladeEnd, 0)
	a1.Parent = root
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.15
	trail.MinLength = 0.05
	trail.FaceCamera = false
	trail.LightEmission = 0.3
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1))
	trail.Transparency = NumberSequence.new(0.55, 1)
	trail.Enabled = false
	trail.Parent = root
	return {
		model = model,
		root = root,
		weaponToRoot = weaponToRoot,
		mainGrip = mainGrip,
		offGrip = offGrip,
		trail = trail,
		def = def,
	}
end

-- Создать визуальную модель оружия. Все детали прикреплены к root, двигаем только root.
function WeaponModels.create(def: WeaponDef): WeaponVisual
	local model: Model
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Weapons")
	local template = folder and folder:FindFirstChild(def.id)
	if template and template:IsA("Model") and findGrip(template) then
		model = template:Clone()
	else
		if template then
			warn(`[WeaponModels] У модели {def.id} нет Attachment "Grip", использую заглушку`)
		end
		model = buildPlaceholder(def)
	end

	return finishVisual(model, findGrip(model) :: Attachment, def)
end

-- Заглушки снаряжения. Пространство то же: хват в (0,0,0), ось +Y "вперёд вдоль предмета".
local function buildGear(model: Model, def: GearDef): BasePart
	local kind = def.kind
	local color = def.color
	if kind == "Bow" then
		-- лук держат вертикально: +Y вверх по луку, тетива в +Z (к стрелку)
		local grip = part(model, "Grip", Vector3.new(0.2, 0.6, 0.2), CFrame.new(), WOOD, Enum.Material.Wood)
		for _, sign in { 1, -1 } do
			part(model, "Limb", Vector3.new(0.14, 1.9, 0.14), CFrame.new(0, sign * 1.2, -0.25) * CFrame.Angles(math.rad(sign * 15), 0, 0), color, Enum.Material.Wood)
		end
		local bowString = part(model, "String", Vector3.new(0.03, 4.1, 0.03), CFrame.new(0, 0, 0.2), Color3.fromRGB(235, 235, 220), Enum.Material.SmoothPlastic)
		bowString.Name = "BowString"
		return grip
	elseif kind == "Crossbow" then
		-- +Y вперёд по ложу
		local stock = part(model, "Stock", Vector3.new(0.3, 2.4, 0.35), CFrame.new(0, 0.6, 0), color, Enum.Material.Wood)
		part(model, "Prod", Vector3.new(2.4, 0.15, 0.2), CFrame.new(0, 1.7, 0), DARK_METAL, Enum.Material.Metal)
		part(model, "Bolt", Vector3.new(0.06, 1.3, 0.06), CFrame.new(0, 1.3, -0.22), METAL, Enum.Material.Metal)
		return stock
	elseif kind == "Shield" then
		-- щит: лицевая сторона в -Z, ручка в центре
		local face = part(model, "Face", Vector3.new(0.3, 3, 3), CFrame.new(0, 0, -0.3) * CFrame.Angles(0, math.rad(90), 0), color, if def.blocksMagic then Enum.Material.Neon else Enum.Material.WoodPlanks, Enum.PartType.Cylinder)
		face.Name = "ShieldFace"
		part(model, "Boss", Vector3.new(0.6, 0.6, 0.6), CFrame.new(0, 0, -0.5), DARK_METAL, Enum.Material.Metal, Enum.PartType.Ball)
		return part(model, "Handle", Vector3.new(0.15, 0.6, 0.15), CFrame.new(), LEATHER, Enum.Material.Fabric)
	elseif kind == "Knives" then
		local handle = part(model, "Handle", Vector3.new(0.12, 0.4, 0.12), CFrame.new(0, -0.1, 0), LEATHER, Enum.Material.Fabric)
		part(model, "Blade", Vector3.new(0.04, 0.7, 0.2), CFrame.new(0, 0.45, 0), color, Enum.Material.Metal)
		return handle
	elseif kind == "Medkit" then
		local box = part(model, "Box", Vector3.new(1, 0.7, 0.5), CFrame.new(), color, Enum.Material.SmoothPlastic)
		part(model, "CrossH", Vector3.new(0.6, 0.15, 0.52), CFrame.new(), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
		part(model, "CrossV", Vector3.new(0.15, 0.5, 0.52), CFrame.new(), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
		return box
	end
	-- камень-оберег
	return part(model, "Stone", Vector3.new(0.6, 0.6, 0.6), CFrame.new(), color, Enum.Material.Neon, Enum.PartType.Ball)
end

-- Псевдо-оружие для снаряжения, чтобы у визуала было одинаковое поле def.
local function gearAsWeapon(def: GearDef): WeaponDef
	return {
		id = def.id,
		name = def.name,
		category = def.category,
		rarity = def.rarity,
		twoHanded = def.kind == "Bow" or def.kind == "Crossbow",
		damageType = "Physical",
		slash = 0,
		thrust = 0,
		speed = "Medium",
		attackCost = "Small",
		blockCost = "Small",
		pressure = "Small",
		bladeStart = 0,
		bladeEnd = 1,
		offGrip = nil,
		placeholder = def.kind,
		color = def.color,
	}
end

-- Визуал снаряжения: модель из Assets/Weapons/<id> (с Attachment "Grip") или заглушка.
function WeaponModels.createGear(def: GearDef): WeaponVisual
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Weapons")
	local template = folder and folder:FindFirstChild(def.id)
	local model: Model
	if template and template:IsA("Model") and findGrip(template) then
		model = template:Clone()
	else
		model = Instance.new("Model")
		model.Name = def.id
		local root = buildGear(model, def)
		local grip = Instance.new("Attachment")
		grip.Name = "Grip"
		grip.CFrame = root.CFrame:Inverse()
		grip.Parent = root
	end
	return finishVisual(model, findGrip(model) :: Attachment, gearAsWeapon(def))
end

-- Поставить оружие так, чтобы точка хвата оказалась в weaponCFrame.
function WeaponModels.place(visual: WeaponVisual, weaponCFrame: CFrame)
	visual.root.CFrame = weaponCFrame * visual.weaponToRoot
end

-- Поставить модель целиком (для неподвижных моделей, например на стойке).
-- place двигает только root и рассчитывает на сварку, а сварка работает только в workspace.
function WeaponModels.placeStatic(visual: WeaponVisual, weaponCFrame: CFrame)
	visual.model:PivotTo(weaponCFrame * visual.weaponToRoot)
end

-- Включить след клинка. color задаёт цвет (например, голубой у заряженного меча).
function WeaponModels.setTrail(visual: WeaponVisual, on: boolean, color: Color3?)
	if on and not visual.trail.Enabled then
		visual.trail.Color = ColorSequence.new(color or Color3.new(1, 1, 1))
		visual.trail:Clear()
	end
	visual.trail.Enabled = on
end

-- Передвинуть вторую руку вдоль оружия (y в пространстве оружия).
function WeaponModels.setOffHand(visual: WeaponVisual, y: number)
	visual.offGrip.CFrame = visual.weaponToRoot:Inverse() * CFrame.new(0, y, 0)
end

return WeaponModels
