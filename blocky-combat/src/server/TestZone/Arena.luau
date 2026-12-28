--!strict
-- Тест зона в blocky стиле: пол, спавн, стойки с оружием, места для манекенов
-- и площадка для проверки отскоков (стены, низкий потолок, дерево с листвой NoBounce, разные материалы).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)
local GearConfig = require(ReplicatedStorage.Shared.Config.Gear)
local WeaponModels = require(ReplicatedStorage.Shared.WeaponModels)

local Arena = {}

-- Тест зона стоит далеко от карт. Внутри модуля всё строится вокруг (0, 0, 0), потом модель сдвигается сюда.
Arena.Origin = CFrame.new(600, 0, 0)

Arena.DummySpots = {
	Blocker = Arena.Origin * CFrame.new(-16, 0, 0),
	Attacker = Arena.Origin * CFrame.new(0, 0, 0),
	Plain = Arena.Origin * CFrame.new(16, 0, 0),
	Duelist = Arena.Origin * CFrame.new(-40, 0, 0),
} :: { [string]: CFrame }

-- Где появляется игрок, выбравший "Тест зона".
Arena.SpawnCFrame = Arena.Origin * CFrame.new(0, 0, 40)

local RACK_WEAPONS = { "Katana", "Longsword", "GreatAxe", "BeardedAxe", "Spear", "Halberd", "Mace", "WarHammer" }
-- второй ряд: посохи, дальнее и сап ("ClearGear" снимает дальнее и сап)
local RACK_GEAR = {
	"MageStaff",
	"FlameStaff",
	"Bow",
	"Crossbow",
	"WoodenShield",
	"RuneShield",
	"ThrowingKnives",
	"Medkit",
	"CharmStone",
	"ClearGear",
}

local folder: Model

local function block(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent or folder
	return p
end

-- Табличка с текстом (SurfaceGui на передней стороне).
local function sign(title: string, body: string, cf: CFrame, width: number?, face: Enum.NormalId?)
	local w = width or 10
	local board = block("Sign", Vector3.new(w, 4, 0.4), cf, Color3.fromRGB(245, 240, 225))
	local postHeight = cf.Position.Y - 2
	block("SignPost", Vector3.new(0.6, postHeight, 0.6), CFrame.new(cf.Position.X, postHeight / 2, cf.Position.Z - 0.5), Color3.fromRGB(120, 80, 45))
	local gui = Instance.new("SurfaceGui")
	gui.Face = face or Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = board
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.Merriweather
	text.TextColor3 = Color3.fromRGB(40, 40, 50)
	text.TextScaled = true
	text.RichText = true
	text.Text = `<font size="60">{title}</font>\n<font size="34">{body}</font>`
	text.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 16)
	padding.PaddingRight = UDim.new(0, 16)
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingBottom = UDim.new(0, 10)
	padding.Parent = text
end

-- Стойка с оружием: модель на постаменте и кнопка "Взять".
local function weaponRack(weaponId: string, position: Vector3, onTake: (Player, string) -> ())
	local base = block("Rack_" .. weaponId, Vector3.new(3, 2, 3), CFrame.new(position + Vector3.new(0, 1, 0)), Color3.fromRGB(150, 150, 160), Enum.Material.Slate)
	local name = "Снять доп. снаряжение"
	local height = 1
	local gear = GearConfig[weaponId]
	if WeaponStats.exists(weaponId) then
		local def = WeaponStats.get(weaponId)
		name = def.name
		height = def.bladeEnd
		local visual = WeaponModels.create(def)
		visual.model.Parent = folder
		WeaponModels.placeStatic(visual, CFrame.new(position + Vector3.new(0, 2.6 + 0.8, 0)) * CFrame.Angles(0, math.rad(90), 0))
	elseif gear then
		name = gear.name
		height = 2
		local visual = WeaponModels.createGear(gear)
		visual.model.Parent = folder
		WeaponModels.placeStatic(visual, CFrame.new(position + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.rad(90), 0))
	end

	-- размер подписи в studs (а не в пикселях): шириной со стойку, поэтому соседние подписи
	-- не налезают друг на друга ни вблизи, ни издалека
	local label = Instance.new("BillboardGui")
	label.Size = UDim2.fromScale(4.2, 0.9)
	label.StudsOffsetWorldSpace = Vector3.new(0, 4 + height, 0)
	label.AlwaysOnTop = false
	label.MaxDistance = 40
	label.Parent = base
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.Merriweather
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.4
	text.Text = name
	text.Parent = label

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Взять"
	prompt.ObjectText = name
	prompt.KeyboardKeyCode = Enum.KeyCode.G -- E занята пинком
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = base
	prompt.Triggered:Connect(function(player)
		onTake(player, weaponId)
	end)
end

local function bounceArea()
	local stone = Color3.fromRGB(163, 162, 165)
	local brick = Color3.fromRGB(180, 90, 70)
	local wood = Color3.fromRGB(150, 100, 55)

	-- Узкий коридор: удары справа и слева упираются в стены.
	block("CorridorWallL", Vector3.new(2, 10, 18), CFrame.new(43, 5, -6), brick, Enum.Material.Brick)
	block("CorridorWallR", Vector3.new(2, 10, 18), CFrame.new(51, 5, -6), brick, Enum.Material.Brick)
	sign("Узкий коридор", "Удары справа и слева бьются о стены и отскакивают. Укол проходит.", CFrame.new(47, 5, 5.5), 8)

	-- Низкий потолок: удар сверху отскакивает.
	block("TunnelRoof", Vector3.new(10, 1, 14), CFrame.new(62, 7, -6), stone, Enum.Material.Concrete)
	for _, x in { 57.5, 66.5 } do
		for _, z in { -12.5, 0.5 } do
			block("TunnelPillar", Vector3.new(1, 6.5, 1), CFrame.new(x, 3.25, z), stone, Enum.Material.Concrete)
		end
	end
	sign("Низкий потолок", "Удар сверху бьётся о потолок. Удары сбоку проходят.", CFrame.new(62, 5, 5.5), 8)

	-- Материалы: дерево, металл, камень, песок.
	block("WoodFence", Vector3.new(10, 4, 1), CFrame.new(47, 2, 18), wood, Enum.Material.WoodPlanks)
	block("MetalPost", Vector3.new(1.5, 7, 1.5), CFrame.new(55, 3.5, 18), Color3.fromRGB(110, 115, 125), Enum.Material.DiamondPlate)
	block("StoneBlock", Vector3.new(4, 4, 4), CFrame.new(62, 2, 18), stone, Enum.Material.Slate)
	block("SandPit", Vector3.new(10, 0.2, 10), CFrame.new(72, 0.1, 18), Color3.fromRGB(230, 210, 150), Enum.Material.Sand)
	sign("Материалы", "Дерево, металл, камень, песок. Посмотри вниз и уколи в песок.", CFrame.new(60, 5, 26), 10)

	-- Дерево: ствол останавливает клинок, листва (тег NoBounce) нет.
	local trunk = block("TreeTrunk", Vector3.new(1.6, 9, 1.6), CFrame.new(40, 4.5, 30), wood, Enum.Material.Wood)
	trunk.Name = "TreeTrunk"
	local leaves = block("TreeLeaves", Vector3.new(8, 4, 8), CFrame.new(40, 9, 30), Color3.fromRGB(80, 160, 70), Enum.Material.Grass)
	CollectionService:AddTag(leaves, "NoBounce")
	local lowBranch = block("LowLeaves", Vector3.new(5, 1.5, 5), CFrame.new(40, 6.2, 34), Color3.fromRGB(95, 175, 80), Enum.Material.Grass)
	lowBranch.CanCollide = false
	CollectionService:AddTag(lowBranch, "NoBounce")
	sign("Дерево", "Ствол останавливает клинок. Листва (NoBounce) нет.", CFrame.new(40, 5, 40), 8)
end

function Arena.build(onTakeWeapon: (Player, string) -> ())
	local existing = workspace:FindFirstChild("TestZone")
	if existing then
		existing:Destroy()
	end
	folder = Instance.new("Model")
	folder.Name = "TestZone"

	-- пол
	block("Ground", Vector3.new(220, 2, 220), CFrame.new(0, -1, 0), Color3.fromRGB(96, 150, 76), Enum.Material.Grass)
	-- дорожки из плиток, чтобы пол не был пустым
	for i = -4, 4 do
		block("Path", Vector3.new(4, 0.2, 4), CFrame.new(i * 5, 0.1, 20), Color3.fromRGB(200, 190, 160), Enum.Material.Slate)
	end

	block("SpawnPad", Vector3.new(8, 0.3, 8), CFrame.new(0, 0.15, 40), Color3.fromRGB(80, 130, 230))

	-- подставки под манекены
	local padColors = {
		Blocker = Color3.fromRGB(70, 120, 220),
		Attacker = Color3.fromRGB(220, 80, 70),
		Plain = Color3.fromRGB(230, 200, 70),
		Duelist = Color3.fromRGB(140, 70, 200),
	}
	for name, cf in Arena.DummySpots do
		block("Pad_" .. name, Vector3.new(9, 0.3, 9), Arena.Origin:ToObjectSpace(cf) * CFrame.new(0, 0.15, 0), padColors[name])
	end
	sign("Манекен-блокер", "Держит блок и меняет сторону каждые 5 с. Над головой видно, какой твой удар закрыт: бей с другой стороны.", CFrame.new(-16, 6, -7), 10)
	sign("Манекен-атакующий", "Бьёт раз в 2 с, когда ты рядом. Красная стрелка у прицела: ставь блок (F) с этой стороны. Вовремя = парирование.", CFrame.new(0, 6, -7), 10)
	sign("Спарринг-манекен", "Дерётся сам: ставит блок с нужной стороны, парирует, перехватывает, бьёт с разных сторон и иногда делает финт.", CFrame.new(-40, 6, -7), 10)
	sign("Обычный манекен", "Просто стоит. 100 HP, после смерти встаёт через 3 с. Голова x1.5.", CFrame.new(16, 6, -7), 10)

	-- стойки со всеми видами оружия ближнего боя
	for i, weaponId in RACK_WEAPONS do
		weaponRack(weaponId, Vector3.new((i - (#RACK_WEAPONS + 1) / 2) * 4.5, 0, 28), onTakeWeapon)
	end
	for i, id in RACK_GEAR do
		weaponRack(id, Vector3.new((i - (#RACK_GEAR + 1) / 2) * 4.5, 0, 52), onTakeWeapon)
	end
	sign("Снаряжение", "Посохи (ПКМ заклинание), лук и арбалет (клавиша 2), ножи и аптечка (3). Щит только с одноручным оружием.", CFrame.new(0, 6, 58), 14, Enum.NormalId.Front)

	bounceArea()

	folder.WorldPivot = CFrame.identity
	folder:PivotTo(Arena.Origin)
	folder.Parent = workspace
end

return Arena
