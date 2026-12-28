-- Ск2, этап 2: собирает в Studio 14 вещей склепа -> ReplicatedStorage/Models/Crypt/<Имя> (имена те же, что у серых форм этапа 1c).
-- Запускается в Studio (Edit) через execute_luau, пересобирает всё с нуля. Формы и текстуры 1024 сделал генератор Studio (generate_mesh),
-- сюда записаны id готовых ассетов (mesh, tex), число треугольников и исходный размер меша (size).
-- Устройство: невидимый Root (PrimaryPart внизу по центру) и Body (один MeshPart с TextureID). Низ на нуле, центр по X и Z на нуле.
-- Размер: под рамку вещи из Config.Crypt.Things (Size, Height): rot поворачивает вокруг Y, чтобы длинная сторона легла вдоль Z,
-- stretch = тянуть точно в рамку, иначе одинаково во все стороны по меньшей стороне рамки, высота в пределах 0.8..1.3 от Height.
-- tint: SurfaceAppearance.Color поверх текстуры (темнее и холодный зеленовато-серый, текстуры генератор рисует светлее и ярче).
local Config = require(game.ReplicatedStorage.Shared.Config)
local IDS = {
	Column = { mesh = 100723046804927, tex = 118007905956040, tris = 1956, size = Vector3.new(4.95, 12.00, 4.97) },
	ColumnBroken = { mesh = 107202252243938, tex = 126415342526149, tris = 1970, size = Vector3.new(3.85, 6.00, 3.82) },
	ColumnFallen = { mesh = 98896793968609, tex = 112093225124078, tris = 2000, size = Vector3.new(6.00, 4.77, 10.37), stretch = true },
	Sarcophagus = { mesh = 80535675549158, tex = 132288558919166, tris = 1126, size = Vector3.new(8.00, 4.70, 3.49), rot = 90 },
	SarcophagusOpen = { mesh = 71054439713209, tex = 105709402398257, tris = 1906, size = Vector3.new(8.00, 3.75, 3.39), rot = 90 },
	GraveSlab = { mesh = 119954442155974, tex = 125702883417049, tris = 1494, size = Vector3.new(7.34, 2.00, 4.86), rot = 90, tint = Color3.fromRGB(110, 112, 110) },
	Gravestone = { mesh = 127482822252057, tex = 122090212131436, tris = 992, size = Vector3.new(2.02, 2.67, 2.00) },
	Mausoleum = { mesh = 105658539946878, tex = 125220029266801, tris = 4966, size = Vector3.new(23.25, 22.00, 23.23) },
	Guardian = { mesh = 92319159201893, tex = 109530454323835, tris = 4848, size = Vector3.new(6.00, 13.60, 5.36) },
	SkullPile = { mesh = 103683339396049, tex = 115289377138289, tris = 2000, size = Vector3.new(5.69, 4.00, 5.52), tint = Color3.fromRGB(150, 156, 158) },
	RubblePile = { mesh = 118512262236845, tex = 93636521578929, tris = 2000, size = Vector3.new(12.02, 4.96, 11.70), tint = Color3.fromRGB(135, 145, 142) },
	Brazier = { mesh = 127022898882063, tex = 129744086881293, tris = 1500, size = Vector3.new(3.51, 5.00, 3.51), tint = Color3.fromRGB(170, 150, 140) },
	Grate = { mesh = 72392823342778, tex = 122391002665060, tris = 1996, size = Vector3.new(8.06, 8.00, 1.72), stretch = true, tint = Color3.fromRGB(150, 140, 135) },
	-- модульные части карты: размер задаёт сборщик (CryptBuilder.placeFit), своей рамки в Config.Crypt.Things нет
	CryptTower = { mesh = 82622448682540, tex = 84927717749572, tris = 2982, size = Vector3.new(11.9, 18.0, 11.9), part = true, tint = Color3.fromRGB(150, 164, 162) },
	CryptArch = { mesh = 94241617818537, tex = 134795457384426, tris = 2422, size = Vector3.new(10.6, 10.7, 4.0), part = true, tint = Color3.fromRGB(150, 164, 162) },
	-- этап 2b: стены в стиле Диабло (кирпичная ниша со свечами, обломок стены, связка цепей)
	WallNiche = { mesh = 75103634466031, tex = 126990514982982, tris = 1800, size = Vector3.new(6.44, 8.25, 2.5), part = true, tint = Color3.fromRGB(125, 132, 130) },
	WallRubble = { mesh = 106093229801215, tex = 80180513371910, tris = 1496, size = Vector3.new(2.97, 1.97, 3.0), part = true, tint = Color3.fromRGB(120, 124, 118) },
	WallChain = { mesh = 90185096852581, tex = 110090879129498, tris = 1200, size = Vector3.new(1.01, 2.09, 1.0), part = true, tint = Color3.fromRGB(170, 160, 150) },
	Cage = { mesh = 132397993466704, tex = 71465054303499, tris = 1988, size = Vector3.new(7.44, 10.00, 7.31), tint = Color3.fromRGB(150, 140, 135) },
}
local STONE = Color3.fromRGB(105, 118, 116) -- тёмный мокрый камень с холодным зеленовато-серым оттенком
local AS = game:GetService("AssetService")
local models = game.ReplicatedStorage.Models
local folder = models:FindFirstChild("Crypt")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Crypt"
	folder.Parent = models
end
local out = {}
for name, info in IDS do
	local t = Config.Crypt.Things[name] or { Size = { info.size.X, info.size.Z }, Height = info.size.Y }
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
	local body = AS:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. info.mesh))
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide, body.CanQuery, body.CanTouch = not info.part, true, false -- вещи твёрдые (коробка), башня и арка нет
	body.CollisionFidelity = Enum.CollisionFidelity.Box
	body.Material = Enum.Material.Plastic
	local sa = Instance.new("SurfaceAppearance")
	sa.ColorMap = "rbxassetid://" .. info.tex
	sa.Color = info.tint or STONE
	sa.Parent = body
	local sx, sy, sz = info.size.X, info.size.Y, info.size.Z
	local rot = info.rot or 0
	if rot == 90 then
		sx, sz = sz, sx
	end
	local tx, tz, th = t.Size[1], t.Size[2], t.Height
	local fx, fy, fz
	if info.stretch then
		fx, fz = tx / sx, tz / sz
		fy = math.clamp(th / sy, 0.8, 1.3)
	else
		local s = math.min(tx / sx, tz / sz)
		fx, fz = s, s
		fy = math.clamp(th / sy, 0.8 * s, 1.3 * s)
	end
	local mx, my, mz = info.size.X, info.size.Y, info.size.Z -- размер меша до поворота
	if rot == 90 then
		body.Size = Vector3.new(mx * fz, my * fy, mz * fx) -- до поворота X меша станет Z
	else
		body.Size = Vector3.new(mx * fx, my * fy, mz * fz)
	end
	body.CFrame = CFrame.new(0, body.Size.Y / 2, 0) * CFrame.Angles(0, math.rad(rot), 0)
	body.Parent = m
	m:SetAttribute("Triangles", info.tris)
	m.Parent = folder
	local bb = m:GetExtentsSize()
	out[#out + 1] = string.format("%s tris %d  %.1f x %.1f x %.1f (рамка %d x %d, высота %d)", name, info.tris, bb.X, bb.Y, bb.Z, tx, tz, th)
end
table.sort(out)
return table.concat(out, "\n")
