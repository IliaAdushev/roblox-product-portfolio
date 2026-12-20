-- Сн2 (Blender): собирает в Studio пять моделей-иконок из загруженных GLB: SwordBowIcon, EarthStaffIcon, HellfireIcon,
-- CanisterIcon, KnifeLIcon -> ReplicatedStorage/Models/Icons/<Имя>. Запускается в Studio (Edit) через execute_luau.
-- Модели делает tools/sn2_weapons_blender.py (части по материалу, без текстур), GLB лежат в assets/models/sn2/ и загружены
-- через Open Cloud (id ниже). Здесь только цвета и материалы частей и невидимый Root = PrimaryPart (правило 5, внизу по центру).
-- Старые блочные версии из частей заменяются (то же имя). Цвета из Config.Palette (Св1) и золото легендарок; свечения нет.
local Config = require(game.ReplicatedStorage.Shared.Config)
local PAL = Config.Palette
local folder = game.ReplicatedStorage.Models.Icons

local function pal(name)
	local c = PAL[name]
	return Color3.fromRGB(c[1], c[2], c[3])
end
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local GOLD = rgb(230, 185, 70)
local METAL, SMOOTH, WOOD, SLATE, LEATHER, FABRIC = Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Wood, Enum.Material.Slate, Enum.Material.Leather, Enum.Material.Fabric
local SILVER = rgb(186, 190, 196)

local IDS = {
	SwordBowIcon = 107723116327863,
	EarthStaffIcon = 96321119470644,
	HellfireIcon = 103499754825305,
	CanisterIcon = 120208600824245,
	KnifeLIcon = 112599740976037,
}
-- "flat": лежит (остриё к -Z, вид сверху), "up": стоит (вверх +Y, лицом +Z)
local KIND = { SwordBowIcon = "flat", EarthStaffIcon = "flat", KnifeLIcon = "flat", HellfireIcon = "up", CanisterIcon = "up" }

local LOOK = {
	SwordBowIcon = {
		Limbs = { pal("Bark"), WOOD }, Silver = { SILVER, METAL }, String = { pal("Web"), SMOOTH },
		Blade = { GOLD, METAL }, Guard = { GOLD, METAL }, Pommel = { GOLD, METAL }, Grip = { pal("Bark"), LEATHER },
	},
	EarthStaffIcon = {
		Wood = { pal("Bark"), WOOD }, Roots = { pal("OldWood"), WOOD }, Stone = { pal("GreyStone"), SLATE },
		Crystal = { rgb(72, 128, 92), SMOOTH }, Pebbles = { rgb(112, 114, 108), SLATE },
	},
	KnifeLIcon = {
		Blade = { rgb(168, 174, 184), METAL }, Fuller = { rgb(132, 138, 148), METAL }, Guard = { GOLD, METAL }, Pommel = { GOLD, METAL },
		Gem = { rgb(100, 22, 30), SMOOTH }, Grip = { rgb(104, 60, 40), LEATHER },
	},
}
local CAN = {
	Body = { rgb(138, 44, 38), METAL }, Ribs = { rgb(104, 32, 28), METAL }, Handle = { rgb(62, 64, 68), METAL }, Neck = { rgb(62, 64, 68), METAL },
	Rag = { pal("Straw"), FABRIC }, Flame = { rgb(222, 112, 38), SMOOTH }, Spikes = { pal("Steel"), METAL },
}
LOOK.HellfireIcon, LOOK.CanisterIcon = CAN, CAN

local out = {}
for name, id in IDS do
	local loaded = game:GetService("InsertService"):LoadAsset(id)
	local parts = {}
	for _, d in loaded:GetDescendants() do
		if d:IsA("MeshPart") then
			d.Name = string.gsub(d.Name, "%.%d+$", "") -- имя части = имя объекта Blender без хвоста .001
			-- импорт GLB в Studio разворачивает модель на 180 градусов вокруг Y: возвращаем, чтобы остриё шло к -Z, лицо к +Z
			d.CFrame = CFrame.Angles(0, math.pi, 0) * d.CFrame
			table.insert(parts, d)
		end
	end
	-- габариты по частям (поворота у частей нет)
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in parts do
		lo = lo:Min(p.Position - p.Size / 2)
		hi = hi:Max(p.Position + p.Size / 2)
	end
	local mid = (lo + hi) / 2
	local shift = if KIND[name] == "flat" then Vector3.new(mid.X, mid.Y, hi.Z) else Vector3.new(mid.X, lo.Y, mid.Z) -- низ по центру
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
