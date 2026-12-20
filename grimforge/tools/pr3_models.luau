-- Пр3 (Blender): собирает в Studio модели-иконки предметов качественнее, чем Пр2, из загруженных GLB -> ReplicatedStorage/Models/Icons/<Имя>.
-- Запускается в Studio (Edit) через execute_luau. Модели делает tools/pr3_item_icons_blender.py (фаски, сглаженные нормали, части
-- по материалам: Metal, Gold, Leather, Wood, Slate, Glass, Neon; до 5000 треугольников), GLB лежат в assets/models/pr3/.
-- Здесь только цвета и материалы частей и невидимый Root = PrimaryPart внизу по центру (правило 5). Если модель уже есть,
-- заменяется. Часть имени после точки (.001) отбрасывается. Модели, которых нет в IDS, остаются от Пр2.
local Config = require(game.ReplicatedStorage.Shared.Config)
local PAL = Config.Palette
local folder = game.ReplicatedStorage.Models:FindFirstChild("Icons")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Icons"
	folder.Parent = game.ReplicatedStorage.Models
end
local function pal(name)
	local c = PAL[name]
	return Color3.fromRGB(c[1], c[2], c[3])
end
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local METAL, SMOOTH, WOOD, SLATE, LEATHER, FABRIC, GLASS, NEON = Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Wood, Enum.Material.Slate, Enum.Material.Leather, Enum.Material.Fabric, Enum.Material.Glass, Enum.Material.Neon
local GOLD = rgb(226, 178, 70)
local SILVER = rgb(196, 200, 208)
local WING = rgb(236, 232, 216)

local IDS = {
	ItemAtkSpeedIcon = 99434402273912,
	ItemDamageIcon = 92211904773855,
	ItemMoveSpeedIcon = 133376015452367,
	ItemMaxHPIcon = 79855909891854,
	ItemPickupIcon = 103744527117018,
	ItemLuckIcon = 139616755872150,
	ItemDifficultyIcon = 97764398602235,
	ItemThornsIcon = 99371623844842,
	ItemShockIcon = 134593546492296,
	ItemStanceIcon = 93047091632162,
	ItemChestBonusIcon = 110464106578216,
}

-- { цвет, материал, прозрачность (необязательно) }
local LOOK = {
	ItemAtkSpeedIcon = {
		Glass = { rgb(176, 214, 230), GLASS, 0.35 },
		Sand = { rgb(238, 190, 80), SMOOTH },
		Frame = { rgb(96, 70, 44), METAL },
		Gold = { GOLD, METAL },
		Wing = { WING, FABRIC },
		Glow = { rgb(255, 214, 110), NEON },
	},
	ItemDamageIcon = {
		Stone = { rgb(158, 156, 150), SLATE },
		Wood = { pal("OldWood"), WOOD },
		Metal = { rgb(120, 124, 132), METAL },
		Blade = { SILVER, METAL },
		Gold = { GOLD, METAL },
		Grip = { rgb(88, 52, 34), LEATHER },
		Sparks = { rgb(255, 170, 50), NEON },
	},
	ItemMoveSpeedIcon = {
		Boot = { rgb(158, 100, 56), LEATHER },
		Sole = { rgb(70, 48, 34), LEATHER },
		Strap = { rgb(96, 58, 34), LEATHER },
		Gold = { GOLD, METAL },
		Metal = { SILVER, METAL },
		Stitch = { rgb(232, 214, 170), FABRIC },
		Wing = { WING, FABRIC },
		Glow = { rgb(110, 220, 255), NEON },
	},
	ItemMaxHPIcon = {
		Heart = { rgb(176, 32, 40), SMOOTH },
		Frame = { rgb(96, 100, 108), METAL },
		Gold = { GOLD, METAL },
		Shine = { rgb(255, 214, 214), SMOOTH },
		Glow = { rgb(255, 120, 120), NEON },
	},
	ItemPickupIcon = {
		Body = { rgb(186, 40, 40), SMOOTH },
		Tips = { SILVER, METAL },
		Band = { GOLD, METAL },
		Stripe = { rgb(255, 150, 150), SMOOTH },
		Glow = { rgb(110, 200, 255), NEON },
	},
	ItemLuckIcon = {
		Leaf = { rgb(64, 170, 78), SMOOTH },
		Vein = { rgb(40, 120, 56), SMOOTH },
		Stem = { rgb(46, 112, 52), SMOOTH },
		Dew = { rgb(190, 230, 255), GLASS, 0.3 },
		Glow = { rgb(255, 236, 120), NEON },
	},
	ItemDifficultyIcon = {
		Bone = { rgb(214, 206, 178), SMOOTH },
		Eyes = { rgb(18, 12, 12), SMOOTH },
		Horn = { rgb(118, 88, 62), SMOOTH },
		Gold = { GOLD, METAL },
		Glow = { rgb(255, 60, 40), NEON },
	},
	ItemThornsIcon = {
		Shield = { rgb(112, 74, 44), WOOD },
		Rim = { rgb(98, 102, 110), METAL },
		Strap = { rgb(70, 74, 82), METAL },
		Spike = { SILVER, METAL },
		Gold = { GOLD, METAL },
		Glow = { rgb(120, 255, 120), NEON },
	},
	ItemShockIcon = {
		Bolt = { rgb(60, 170, 255), NEON },
		Core = { rgb(230, 250, 255), NEON },
		Ring = { rgb(94, 100, 110), METAL },
		Gold = { GOLD, METAL },
		Back = { rgb(26, 28, 38), SLATE },
		Spark = { rgb(140, 220, 255), NEON },
	},
	ItemStanceIcon = {
		Stone = { rgb(132, 132, 126), SLATE },
		Moss = { rgb(70, 120, 50), FABRIC },
		Blade = { SILVER, METAL },
		Fuller = { rgb(130, 136, 146), METAL },
		Gold = { GOLD, METAL },
		Grip = { rgb(98, 58, 38), LEATHER },
		Rune = { rgb(110, 220, 255), NEON },
	},
	ItemChestBonusIcon = {
		Wood = { pal("OldWood"), WOOD },
		Iron = { pal("Steel"), METAL },
		Lock = { GOLD, METAL },
		Coin = { rgb(240, 192, 62), METAL },
		Glow = { rgb(255, 240, 140), NEON },
	},
}

local out = {}
for name, id in IDS do
	local loaded = game:GetService("InsertService"):LoadAsset(id)
	local parts = {}
	for _, d in loaded:GetDescendants() do
		if d:IsA("MeshPart") then
			d.Name = string.gsub(d.Name, "%.%d+$", "")
			d.CFrame = CFrame.Angles(0, math.pi, 0) * d.CFrame -- импорт GLB разворачивает на 180 градусов вокруг Y
			table.insert(parts, d)
		end
	end
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in parts do
		lo = lo:Min(p.Position - p.Size / 2)
		hi = hi:Max(p.Position + p.Size / 2)
	end
	local shift = Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2) -- низ по центру
	local old = folder:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide, root.CanQuery, root.CanTouch, root.CastShadow = false, false, false, false
	root.CFrame = CFrame.new(0, 0, 0)
	root.Parent = m
	m.PrimaryPart = root
	m.WorldPivot = root.CFrame
	for _, p in parts do
		p.Position = p.Position - shift
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		local look = LOOK[name][p.Name]
		p.Color = look[1]
		p.Material = look[2]
		p.Transparency = look[3] or 0
		p.Parent = m
	end
	m.Parent = folder
	loaded:Destroy()
	out[#out + 1] = name .. " " .. #parts .. " parts, size " .. tostring(hi - lo)
end
return table.concat(out, "\n")
