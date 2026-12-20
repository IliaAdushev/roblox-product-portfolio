-- Пр1 (Blender): собирает в Studio модель сундука Chest из загруженного GLB -> ReplicatedStorage/Models/Props/Chest.
-- (Так же собраны Сн2 и Лг2: tools/sn2_models.luau, tools/lg2_models.luau.) Запускается в Studio (Edit) через execute_luau.
-- Модель делает tools/pr1_chest_blender.py (части по материалу, без текстур), GLB лежит в assets/models/pr1/ и загружен через
-- Open Cloud. Здесь только цвета и материалы частей и невидимый Root = PrimaryPart внизу по центру (правило 5).
-- Цвета из Config.Palette (старое дерево, тёмная сталь, тусклая латунь = солома). Если модель уже есть, заменяется.
local Config = require(game.ReplicatedStorage.Shared.Config)
local PAL = Config.Palette
local function pal(name)
	local c = PAL[name]
	return Color3.fromRGB(c[1], c[2], c[3])
end
local models = game.ReplicatedStorage.Models
local folder = models:FindFirstChild("Props")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Props"
	folder.Parent = models
end
local ID = 139888644919792
local LOOK = {
	Wood = { pal("OldWood"), Enum.Material.Wood },
	Iron = { pal("Steel"), Enum.Material.Metal },
	Lock = { pal("Straw"), Enum.Material.Metal },
}
local loaded = game:GetService("InsertService"):LoadAsset(ID)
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
local old = folder:FindFirstChild("Chest")
if old then
	old:Destroy()
end
local m = Instance.new("Model")
m.Name = "Chest"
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
	local look = LOOK[p.Name]
	p.Color = look[1]
	p.Material = look[2]
	p.Parent = m
end
m.Parent = folder
loaded:Destroy()
return #parts .. " parts, size " .. tostring(hi - lo)
