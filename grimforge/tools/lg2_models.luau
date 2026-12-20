-- Лг2 (Blender): собирает в Studio четыре легендарные модели-иконки из загруженных GLB: SwordLIcon, BowLIcon, FireStaffLIcon,
-- WaterStaffLIcon -> ReplicatedStorage/Models/Icons/<Имя>. (Так же собран Сн2: tools/sn2_models.luau.) Запускается в Studio (Edit) через execute_luau.
-- Модели делает tools/lg2_weapons_blender.py (части по материалу, без текстур), GLB лежат в assets/models/lg2/ и загружены
-- через Open Cloud (id ниже). Здесь только цвета и материалы частей и невидимый Root = PrimaryPart (правило 5, внизу по центру).
-- Если модель с таким именем уже есть, она заменяется. Цвета из Config.Palette (Св1) и золото легендарок; свечения нет.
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
	SwordLIcon = 106107848896909,
	BowLIcon = 135117797167825,
	FireStaffLIcon = 70933690403814,
	WaterStaffLIcon = 90688472760978,
}
-- все лежат: остриё к -Z, вид сверху
local KIND = { SwordLIcon = "flat", BowLIcon = "flat", FireStaffLIcon = "flat", WaterStaffLIcon = "flat" }

local LOOK = {
	SwordLIcon = {
		Blade = { rgb(190, 196, 206), METAL }, Fuller = { rgb(120, 126, 138), METAL }, Guard = { GOLD, METAL }, Pommel = { GOLD, METAL },
		Gem = { rgb(100, 22, 30), SMOOTH }, Grip = { rgb(104, 60, 40), LEATHER },
	},
	BowLIcon = {
		Limbs = { pal("Bark"), WOOD }, Gold = { GOLD, METAL }, String = { rgb(38, 36, 34), SMOOTH }, Grip = { rgb(84, 46, 32), LEATHER },
	},
	FireStaffLIcon = {
		Wood = { rgb(52, 38, 30), WOOD }, Gold = { GOLD, METAL }, Crystal = { rgb(215, 98, 38), SMOOTH }, Steel = { pal("Steel"), METAL },
	},
	WaterStaffLIcon = {
		Shaft = { rgb(40, 56, 92), WOOD }, Silver = { SILVER, METAL }, Wave = { rgb(150, 200, 235), SMOOTH }, Orb = { rgb(60, 130, 215), SMOOTH },
	},
}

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
