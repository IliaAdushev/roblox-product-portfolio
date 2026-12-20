-- Пр2 (Blender): собирает в Studio 11 моделей-иконок предметов из загруженных GLB -> ReplicatedStorage/Models/Icons/<Имя>.
-- Запускается в Studio (Edit) через execute_luau. Модели делает tools/pr2_item_icons_blender.py (части по материалу, без
-- текстур, до 2000 треугольников), GLB лежат в assets/models/pr2/ и загружены через Open Cloud (id ниже).
-- Здесь только цвета и материалы частей и невидимый Root = PrimaryPart внизу по центру (правило 5). Если модель уже есть,
-- заменяется. Часть имени после точки (.001) отбрасывается.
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
local METAL, SMOOTH, WOOD, SLATE, LEATHER, FABRIC = Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Wood, Enum.Material.Slate, Enum.Material.Leather, Enum.Material.Fabric
local GOLD = rgb(226, 178, 70)
local SILVER = rgb(186, 190, 196)
local WING = rgb(226, 222, 206)

local IDS = {
	ItemAtkSpeedIcon = 131727340658529,
	ItemMaxHPIcon = 123825666123949,
	ItemDamageIcon = 115466418812007,
	ItemMoveSpeedIcon = 126039331343709,
	ItemPickupIcon = 73546756057220,
	ItemLuckIcon = 87876215790671,
	ItemDifficultyIcon = 92091424848322,
	ItemThornsIcon = 81730698253355,
	ItemShockIcon = 81610615505349,
	ItemStanceIcon = 104917349412567,
	ItemChestBonusIcon = 110667579703406,
}

local LOOK = {
	ItemAtkSpeedIcon = { Glass = { rgb(172, 206, 218), SMOOTH }, Sand = { GOLD, SMOOTH }, Frame = { rgb(150, 118, 62), METAL }, Wing = { WING, FABRIC } },
	ItemMaxHPIcon = { Heart = { rgb(176, 32, 40), SMOOTH }, Frame = { rgb(92, 96, 104), METAL } },
	ItemDamageIcon = { Stone = { rgb(154, 154, 148), SLATE }, Frame = { pal("OldWood"), WOOD }, Blade = { SILVER, METAL }, Sparks = { rgb(244, 156, 44), SMOOTH } },
	ItemMoveSpeedIcon = { Boot = { rgb(152, 98, 56), LEATHER }, Sole = { rgb(86, 62, 42), LEATHER }, Wing = { WING, FABRIC } },
	ItemPickupIcon = { Body = { rgb(176, 38, 38), SMOOTH }, Tips = { rgb(204, 208, 214), METAL }, Band = { rgb(70, 74, 82), METAL } },
	ItemLuckIcon = { Leaf = { rgb(64, 156, 74), SMOOTH }, Vein = { rgb(40, 108, 54), SMOOTH }, Stem = { rgb(46, 112, 52), SMOOTH } },
	ItemDifficultyIcon = { Bone = { rgb(208, 200, 172), SMOOTH }, Eyes = { rgb(18, 12, 12), SMOOTH }, Horn = { rgb(124, 94, 66), SMOOTH } },
	ItemThornsIcon = { Shield = { rgb(112, 74, 44), WOOD }, Rim = { rgb(98, 102, 110), METAL }, Spike = { rgb(186, 190, 196), METAL } },
	ItemShockIcon = { Bolt = { rgb(120, 204, 255), SMOOTH }, Ring = { rgb(94, 100, 110), METAL } },
	ItemStanceIcon = { Stone = { rgb(132, 132, 126), SLATE }, Blade = { SILVER, METAL }, Guard = { GOLD, METAL }, Grip = { rgb(98, 58, 38), LEATHER } },
	ItemChestBonusIcon = { Wood = { pal("OldWood"), WOOD }, Iron = { pal("Steel"), METAL }, Lock = { GOLD, METAL }, Coin = { rgb(240, 192, 62), METAL } },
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
		p.Parent = m
	end
	m.Parent = folder
	loaded:Destroy()
	out[#out + 1] = name .. " " .. #parts .. " parts, size " .. tostring(hi - lo)
end
return table.concat(out, "\n")
