-- После Studio › File › Import (tools/models/out/tr_models.glb) превращает импорт
-- в шаблоны ReplicatedStorage.TR_Models, которые читает src/shared/Models.luau.
-- Запуск в Edit (Studio MCP execute_luau или Command Bar):
--   loadstring(game:GetService("HttpService"):GetAsync("http://localhost:34882/install.luau?"..os.time()))()
-- (tools/_out раздаётся сервером из вкладки "push server"; файл туда копирует Claude).
--
-- Что делает: находит все MeshPart с именем "<Модель>__<Метка>_<RRGGBB>_<Материал>",
-- раскладывает их по моделям, ставит цвет и материал из имени, выключает коллизии,
-- подгоняет размер под manifest (на случай, если импорт поменял единицы),
-- ставит низ по центру в начало координат и сохраняет размер в атрибут Size.
-- Остатки импорта удаляет. Повторный запуск заменяет шаблоны.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- высоты моделей в studs (из tools/models/out/manifest.json, ось Y)
local HEIGHT = {
	LockerBank = 9,
	ClassDoor = 14.2,
	Volcano = 80,
	LavaRock = 20,
	Sedan = 6.6,
	StreetLamp = 34,
	TrafficLight = 24.8,
	RailCrossing = 14.5,
	TrainLoco = 21.5,
	TrainWagon = 21.5,
	Mountain1 = 90,
	Mountain2 = 80,
	Spikes = 18,
	BuildingA = 47.5,
	BuildingB = 37.8,
	Tower = 169,
	Tree = 13,
	Hydrant = 2.8,
	Billboard = 16,
}

-- Import 3D разворачивает glb на 180 градусов вокруг Y (проверено 2026-11-17:
-- фары машины смотрели в +Z, нос поезда в -X). Возвращаем: перед в -Z, нос поезда в +X.
local FLIP = CFrame.Angles(0, math.pi, 0)

local old = ReplicatedStorage:FindFirstChild("TR_Models")
local groups: { [string]: { MeshPart } } = {}
local roots: { [Instance]: boolean } = {}

for _, d in game:GetDescendants() do
	if d:IsA("MeshPart") and not (old and d:IsDescendantOf(old)) then
		local model, label = string.match(d.Name, "^(%w+)__(.+)$")
		if model and HEIGHT[model] then
			groups[model] = groups[model] or {}
			table.insert(groups[model], d)
			-- корень импорта (самый верхний предок в Workspace), потом удалим
			local r: Instance = d
			while r.Parent and r.Parent ~= workspace and r.Parent ~= game do
				r = r.Parent
			end
			if r.Parent == workspace then
				roots[r] = true
			end
			d:SetAttribute("TR_Label", label)
		end
	end
end

-- нечего ставить (повторный запуск без нового импорта): старые шаблоны не трогаем
if next(groups) == nil then
	print("[TR_Models] no imported meshes found, kept existing templates")
	return
end

local folder = Instance.new("Folder")
folder.Name = "TR_Models"
local report = {}

for name, parts in groups do
	-- общий габарит в мировых осях
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in parts do
		local h = p.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local c = p.CFrame * Vector3.new(sx * h.X, sy * h.Y, sz * h.Z)
					lo = lo:Min(c)
					hi = hi:Max(c)
				end
			end
		end
	end
	local size = hi - lo
	local f = HEIGHT[name] / size.Y
	-- Import 3D уже даёт studs; масштаб чиним, только если единицы явно другие (метры, см)
	if math.abs(f - 1) < 0.5 then
		f = 1
	end
	local base = Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)

	local m = Instance.new("Model")
	m.Name = name
	for _, p in parts do
		local label = p:GetAttribute("TR_Label") :: string
		p:SetAttribute("TR_Label", nil)
		local lbl, hex, mat = string.match(label, "^(%w+)_(%x%x%x%x%x%x)_(%w+)")
		p.Name = label
		local rel = p.CFrame - base
		p.Size *= f
		p.CFrame = FLIP * CFrame.new(rel.Position * f) * rel.Rotation
		if hex then
			p.Color = Color3.fromHex(hex)
			local ok, em = pcall(function()
				return (Enum.Material :: any)[mat]
			end)
			if ok and em then
				p.Material = em
			end
		end
		p.TextureID = ""
		for _, c in p:GetChildren() do
			if c:IsA("SurfaceAppearance") or c:IsA("Decal") or c:IsA("Texture") then
				c:Destroy()
			end
		end
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = (name == "Volcano" or name == "LavaRock" or name == "Sedan" or name == "Tree")
		p.CollisionFidelity = Enum.CollisionFidelity.Box
		if lbl == "Glass" then
			p.Transparency = 0.25
		end
		p.Parent = m
	end
	m.WorldPivot = CFrame.identity
	m:SetAttribute("Size", size * f)
	m.Parent = folder
	table.insert(report, string.format("%s: %d parts, %.1fx%.1fx%.1f (x%.3f)", name, #parts, size.X * f, size.Y * f, size.Z * f, f))
end

for r in roots do
	r:Destroy()
end
if old then
	old:Destroy()
end
folder.Parent = ReplicatedStorage
table.sort(report)
print("[TR_Models] " .. table.concat(report, " | "))
return table.concat(report, "\n")
