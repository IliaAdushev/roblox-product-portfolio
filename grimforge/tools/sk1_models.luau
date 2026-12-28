-- Ск1, этап 1b: собирает в Studio модели врагов склепа -> ReplicatedStorage/Models/Enemies/<Имя>.
-- Запускается в Studio (Edit) через execute_luau, пересобирает всё с нуля.
-- Форма и текстура сделаны генератором Studio (generate_mesh, как у врагов леса в В1), потом сюда записаны id готовых ассетов
-- (Mesh = MeshId, Tex = текстура 1024). Blender для этих трёх моделей не нужен: генератор отдал их в пределах бюджета с UV.
-- Устройство как у Zombie: невидимый Root (PrimaryPart внизу по центру) и Body (один MeshPart) с SurfaceAppearance (нужен для Tint).
-- Смотрят в -Z, как Zombie. Скриптов 0, ничего не светится. Низ тела ставится на 0, центр по X и Z на 0.
-- k: во сколько раз растянуть меш до нужного роста (Zombie 6 студов); color: базовый цвет SurfaceAppearance (грязнее, ниже MaxLight)
local IDS = {
	Mummy = { mesh = 76202548469071, tex = 113164041546361, tris = 2000, k = 1.5, color = Color3.fromRGB(158, 158, 152) },
	Ghost = { mesh = 100234918025727, tex = 78359569824345, tris = 2000, k = 1.4, color = Color3.fromRGB(170, 195, 185) },
	Lich = { mesh = 114810118714960, tex = 94841712379471, tris = 9428, k = 1.5, color = Color3.fromRGB(208, 204, 190) },
	-- этап 2 (rot: поворот вокруг Y в градусах, чтобы смотрела в -Z)
	SkeletonWalker = { mesh = 87810546168694, tex = 97528484762457, tris = 2000, k = 1.7, rot = 0, color = Color3.fromRGB(150, 156, 160) },
	Rat = { mesh = 72338227599701, tex = 107544998751844, tris = 1000, k = 1.6, rot = 0, color = Color3.fromRGB(120, 114, 108) },
	BoneHound = { mesh = 122807209679276, tex = 104022379608640, tris = 2000, k = 1.4, rot = 0, color = Color3.fromRGB(150, 156, 160) },
	BoneBall = { mesh = 78331490130649, tex = 83661870778008, tris = 1498, k = 1, rot = 0, color = Color3.fromRGB(150, 156, 160) },
	BoneGolem = { mesh = 82340733142484, tex = 93779775829861, tris = 9978, k = 1.8, rot = 0, color = Color3.fromRGB(150, 156, 160) },
	HeadlessKnight = { mesh = 100177144869523, tex = 81147020785040, tris = 9410, k = 1.5, rot = 0, color = Color3.fromRGB(62, 72, 92) },
}

local folder = game.ReplicatedStorage.Models.Enemies
local out = {}
for name, info in IDS do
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
	root.CanCollide, root.CanQuery, root.CanTouch = false, false, false
	root.CFrame = CFrame.new(0, 0, 0)
	root.Parent = m
	m.PrimaryPart = root
	m.WorldPivot = root.CFrame
	local body = game:GetService("AssetService"):CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. info.mesh))
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide, body.CanQuery, body.CanTouch = false, true, false -- как у Zombie
	body.Material = Enum.Material.Plastic
	body.Transparency = info.transparency or 0
	local sa = Instance.new("SurfaceAppearance")
	sa.ColorMap = "rbxassetid://" .. info.tex
	sa.Color = info.color
	sa.Parent = body
	body.Size = body.Size * info.k
	body.CFrame = CFrame.new(0, body.Size.Y / 2, 0) * CFrame.Angles(0, math.rad(info.rot or 0), 0) -- низ на 0, центр по X и Z на 0
	body.Parent = m
	m:SetAttribute("Triangles", info.tris)
	m.Parent = folder
	out[#out + 1] = name .. " " .. info.tris
end
return table.concat(out, "\n")
