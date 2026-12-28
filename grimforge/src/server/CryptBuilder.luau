--!strict
-- Карта «Склеп» (задача Ск2, Б58, Б60-Б62). Собирает Workspace/Crypt каждый забег заново: 9 залов (shared/CryptHalls), ровный пол,
-- стены без потолка, туннели с арками. Вещи в залах это серые модели своего силуэта: у каждого вида своя модель с именем вида
-- в ReplicatedStorage/Models/Crypt (нет такой, строится серая). Этап 2 кладёт туда настоящие модели с тем же именем, код не меняется.
-- PrimaryPart у модели внизу по центру (деталь Root).
-- Отдаёт то же, что ForestBuilder (центр, препятствия, границы), и карту направлений для врагов (shared/FlowGrid).
-- Числа: Config.Crypt. Пересобрать в Studio: require(game.ServerScriptService.CryptBuilder).Build(seed)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local CryptHalls = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CryptHalls"))
local FlowGrid = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FlowGrid"))
local SceneKit = require(script.Parent:WaitForChild("SceneKit"))

type Obstacle = { c: Vector3, u: Vector3, v: Vector3, hu: number, hv: number }

export type Result = {
	model: Model,
	obstacles: { Obstacle },
	floorTop: number,
	center: Vector3,
	wallAt: number, -- половина стороны карты
	objects: number, -- брусков (стены и препятствия)
	flow: FlowGrid.Grid,
	layout: CryptHalls.Layout, -- в местных координатах
	rects: { CryptHalls.Rect }, -- все твёрдые бруски в мировых координатах
	report: CryptHalls.Report?,
	yards: { any }, -- у склепа дворов нет (поле для общего вида с лесом)
}

local C = Config.Crypt
local CryptBuilder = {}
local templates: { [string]: Model } = {}

-- ===== серые модели вещей =====
type PartSpec = { size: Vector3, at: Vector3, shape: Enum.PartType?, rotY: number?, color: Color3?, neon: boolean? } -- at: от низа и середины

local function shapeSpecs(kind: string, sx: number, sz: number, h: number): { PartSpec }
	local function p(w: number, hh: number, d: number, x: number, y: number, z: number, extra: any?): PartSpec
		local sp: any = { size = Vector3.new(w, hh, d), at = Vector3.new(x, y + hh / 2, z) }
		if extra then
			for k, v in extra do
				sp[k] = v
			end
		end
		return sp
	end
	local dark = Color3.fromRGB(58, 58, 62)
	if kind == "Column" then
		return { p(sx, 1.5, sz, 0, 0, 0), p(sx * 0.7, h - 3, sz * 0.7, 0, 1.5, 0, { shape = Enum.PartType.Cylinder, rotY = 0 }), p(sx, 1.5, sz, 0, h - 1.5, 0) }
	elseif kind == "ColumnBroken" then
		return { p(sx, 1.5, sz, 0, 0, 0), p(sx * 0.7, h - 2.5, sz * 0.7, 0, 1.5, 0), p(sx * 0.5, 1, sz * 0.4, 0.4, h - 1, 0.3) }
	elseif kind == "ColumnFallen" then
		return { p(sx * 0.7, h * 0.7, sz * 0.7, 0, 0, 0), p(sx, 1.5, sx, 0, 0, -sz / 2 + sx / 2), p(sx * 0.5, h * 0.4, sz * 0.15, 0.6, 0, sz / 2 - 1) }
	elseif kind == "Sarcophagus" then
		return { p(sx, h * 0.65, sz, 0, 0, 0), p(sx * 1.05, h * 0.35, sz * 1.02, 0, h * 0.65, 0) }
	elseif kind == "SarcophagusOpen" then
		return { p(sx, h * 0.65, sz, 0, 0, 0), p(sx * 1.05, h * 0.35, sz * 0.45, sx * 0.55, h * 0.3, sz * 0.2, { rotY = 0 }), p(sx * 0.6, 0.5, sz * 0.7, 0, h * 0.65, -sz * 0.12, { color = dark }) }
	elseif kind == "GraveSlab" then
		return { p(sx, h, sz, 0, 0, 0), p(sx * 0.7, 0.4, sz * 0.7, 0, h, 0, { color = dark }) }
	elseif kind == "Gravestone" then
		return { p(sx, h * 0.8, sx * 0.45, 0, 0, 0), p(sx, sx * 0.5, sx * 0.45, 0, h * 0.8, 0, { shape = Enum.PartType.Cylinder }) }
	elseif kind == "Mausoleum" then
		return {
			p(sx + 6, 1.5, 8, 0, 0, -sz / 2 - 4),
			p(sx, h * 0.72, sz, 0, 0, 0),
			p(sx * 1.08, h * 0.12, sz * 1.08, 0, h * 0.72, 0),
			p(sx * 0.75, h * 0.16, sz * 0.75, 0, h * 0.84, 0),
			p(sx * 0.3, h * 0.42, 0.8, 0, 1.5, -sz / 2 - 0.4, { color = dark }),
			p(sx * 0.12, h * 0.5, 2, -sx * 0.28, 0, -sz / 2 - 1),
			p(sx * 0.12, h * 0.5, 2, sx * 0.28, 0, -sz / 2 - 1),
		}
	elseif kind == "Guardian" then
		return {
			p(sx, 2, sx, 0, 0, 0),
			p(sx * 0.55, h * 0.5, sx * 0.4, 0, 2, 0),
			p(sx * 0.3, sx * 0.3, sx * 0.3, 0, 2 + h * 0.5, 0),
			p(sx * 0.15, h * 0.4, sx * 0.55, -sx * 0.4, 2, 0, { color = dark }),
			p(sx * 0.1, h * 0.7, sx * 0.1, sx * 0.4, 2, -sx * 0.1),
		}
	elseif kind == "SkullPile" then
		local out: { PartSpec } = { p(sx * 0.9, 1.5, sz * 0.9, 0, 0, 0, { shape = Enum.PartType.Cylinder }) }
		for _, b in { { 0, 0, 3.4 }, { 2.4, 1.6, 2.2 }, { -2.6, 1.2, 2.4 }, { 0.6, -2.6, 2.1 }, { -1, 2.4, 1.9 }, { 1.4, 0.4, 2.2 } } do
			table.insert(out, p(b[3], b[3], b[3], b[1], 1 + (b[3] - 2) * 0.2, b[2], { shape = Enum.PartType.Ball }))
		end
		table.insert(out, p(0.8, 0.8, 7, 2.5, 1, -2, { rotY = 30 }))
		return out
	elseif kind == "RubblePile" then
		return {
			p(sx * 0.7, h * 0.6, sz * 0.65, 0, 0, 0, { rotY = 20 }),
			p(sx * 0.4, h * 0.9, sz * 0.4, -sx * 0.15, h * 0.3, sz * 0.1, { rotY = 55 }),
			p(sx * 0.35, h * 0.45, sz * 0.4, sx * 0.3, 0, -sz * 0.25, { rotY = 10 }),
			p(sx * 0.3, h * 0.35, sz * 0.3, -sx * 0.3, 0, -sz * 0.3, { rotY = 70 }),
			p(0.8, 0.5, sz * 1.1, 0, h * 0.75, 0, { rotY = 25, color = Color3.fromRGB(88, 78, 66) }),
			p(0.8, 0.5, sz * 0.8, 1, h * 0.45, 1, { rotY = -40, color = Color3.fromRGB(88, 78, 66) }),
		}
	elseif kind == "Brazier" then
		return {
			p(sx * 0.2, h * 0.5, sx * 0.2, 0, 0, 0),
			p(sx * 0.9, h * 0.35, sx * 0.9, 0, h * 0.5, 0, { shape = Enum.PartType.Cylinder }),
			p(sx * 0.7, 0.4, sx * 0.7, 0, h * 0.85, 0, { shape = Enum.PartType.Cylinder, color = Color3.fromRGB(190, 70, 20), neon = true }),
		}
	elseif kind == "Grate" then
		local out: { PartSpec } = { p(sx, 0.8, sz, 0, 0, 0), p(sx, 0.8, sz, 0, h - 0.8, 0) }
		for i = 0, 7 do
			table.insert(out, p(0.5, h - 1.6, sz * 0.6, -sx / 2 + 1 + i * (sx - 2) / 7, 0.8, 0))
		end
		return out
	elseif kind == "Cage" then
		local out: { PartSpec } = { p(sx, 1, sz, 0, 0, 0), p(sx, 1, sz, 0, h - 1, 0) }
		for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
			table.insert(out, p(0.8, h - 2, 0.8, c[1] * (sx / 2 - 0.4), 1, c[2] * (sz / 2 - 0.4)))
		end
		for i = 1, 3 do
			table.insert(out, p(0.4, h - 2, 0.4, -sx / 2 + i * sx / 4, 1, sz / 2 - 0.4))
		end
		return out
	end
	return { p(sx, h, sz, 0, 0, 0) }
end

local function modelsRoot(): Instance
	local models = ReplicatedStorage:FindFirstChild("Models")
	if not models then
		models = Instance.new("Folder")
		models.Name = "Models"
		models.Parent = ReplicatedStorage
	end
	return models :: Instance
end

-- шаблон вещи: берём готовую модель с таким именем из Models (любая подпапка), нет её, строим серую в Models/Crypt
local function template(kind: string): Model
	local models = modelsRoot()
	local found = models:FindFirstChild(kind, true)
	if found and found:IsA("Model") then
		return found
	end
	local folder = models:FindFirstChild("Crypt")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Crypt"
		folder.Parent = models
	end
	local t = C.Things[kind]
	local sx, sz = t.Size[1], t.Size[2]
	local m = Instance.new("Model")
	m.Name = kind
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.new(0, 0.1, 0)
	root.Parent = m
	m.PrimaryPart = root
	local base = SceneKit.rgb(C.Look.Prop.Color)
	for n, sp in shapeSpecs(kind, sx, sz, t.Height) do
		local part = Instance.new("Part")
		part.Name = "Part" .. n
		part.Anchored = true
		part.Size = sp.size
		part.Material = if sp.neon then Enum.Material.Neon else (Enum.Material :: any)[C.Look.Prop.Material]
		part.Color = sp.color or base
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		local cf = CFrame.new(sp.at) * CFrame.Angles(0, math.rad(sp.rotY or 0), 0)
		if sp.shape == Enum.PartType.Cylinder then
			part.Shape = Enum.PartType.Cylinder
			-- цилиндр Roblox лежит вдоль X: ставим вертикально, диаметр по Z и Y берём из ширины
			part.Size = Vector3.new(sp.size.Y, sp.size.X, sp.size.Z)
			cf = CFrame.new(sp.at) * CFrame.Angles(0, math.rad(sp.rotY or 0), math.rad(90))
		elseif sp.shape then
			part.Shape = sp.shape
		end
		part.CFrame = cf + Vector3.new(0, 0.1, 0)
		part.Parent = m
	end
	m.Parent = folder
	return m
end


-- вещь из модели с именем name, вытянутая под рамку sx на sy на sz (Body растягивается), низ на высоте y, поворот rotY вокруг Y.
-- Нет модели с таким именем: nil (вызывающий строит запасную коробку)
local function placeFit(name: string, cx: number, y: number, cz: number, sx: number, sy: number, sz: number, rotY: number, parent: Instance): Instance?
	local found = modelsRoot():FindFirstChild(name, true)
	if not (found and found:IsA("Model")) then
		return nil
	end
	local m = found:Clone()
	local body = m:FindFirstChild("Body")
	if not (body and body:IsA("BasePart")) then
		m:Destroy()
		return nil
	end
	body.Size = Vector3.new(sx, sy, sz)
	body.CFrame = CFrame.new(cx, y + sy / 2, cz) * CFrame.Angles(0, rotY, 0)
	if m.PrimaryPart then
		m.PrimaryPart.CFrame = CFrame.new(cx, y, cz)
	end
	m.Parent = parent
	return m
end

local last: Result? = nil

-- последняя собранная карта (для проверок в Studio)
function CryptBuilder.Last(): Result?
	return last
end

-- seed: для повторяемости (проверки); nil = каждый раз новый. check: прогнать проверку лабиринта (медленнее, для тестов)
function CryptBuilder.Build(seed: number?, check: boolean?): Result
	local rng = if seed then Random.new(seed) else Random.new()
	local old = workspace:FindFirstChild("Crypt")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Crypt"
	model.Parent = workspace

	local layout = CryptHalls.Generate(function()
		return rng:NextNumber()
	end, C)
	local report = if check then CryptHalls.Check(layout, C, C.Check.PassWidth) else nil

	local center = Vector3.new(C.Center[1], C.Center[2], C.Center[3])
	local floorTop = center.Y + C.FloorThickness
	local size = layout.size
	local half = size / 2
	local ox, oz = center.X - half, center.Z - half

	-- пол: одна деталь, ровный
	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Anchored = true
	floor.Size = Vector3.new(size, C.FloorThickness, size)
	floor.CFrame = CFrame.new(center.X, center.Y + C.FloorThickness / 2, center.Z)
	floor.Material = (Enum.Material :: any)[C.Look.Floor.Material]
	floor.Color = SceneKit.rgb(C.Look.Floor.Color)
	floor.Reflectance = C.Look.Floor.Reflectance or 0
	floor.TopSurface = Enum.SurfaceType.Smooth
	floor.BottomSurface = Enum.SurfaceType.Smooth
	floor.Parent = model
	model.PrimaryPart = floor

	-- темнота за краем карты
	local outer = Instance.new("Part")
	outer.Name = "OuterGround"
	outer.Anchored = true
	outer.CanCollide = false
	outer.CanQuery = false
	outer.CanTouch = false
	outer.CastShadow = false
	outer.Material = Enum.Material.SmoothPlastic
	outer.Color = SceneKit.rgb(C.Look.Outer.Color)
	outer.Size = Vector3.new(C.Look.Outer.Size, 1, C.Look.Outer.Size)
	outer.CFrame = CFrame.new(center.X, floorTop - C.Look.Outer.Below - 0.5, center.Z)
	outer.Parent = model

	-- бруски: каждый это одна деталь и одно препятствие для врагов. Стены и колонны (высокие) в Walls, их клиент
	-- делает прозрачными перед камерой; гробницы и завалы (низкие) в Props
	local wallsF = Instance.new("Folder")
	wallsF.Name = "Walls"
	wallsF.Parent = model
	local propsF = Instance.new("Folder")
	propsF.Name = "Props"
	propsF.Parent = model
	local rects: { CryptHalls.Rect } = {}
	local obstacles: { Obstacle } = {}
	local CAP = C.Look.Cap
	for _, r in CryptHalls.All(layout) do
		local w = { x0 = r.x0 + ox, z0 = r.z0 + oz, x1 = r.x1 + ox, z1 = r.z1 + oz, h = r.h, kind = r.kind }
		table.insert(rects, w)
		local cx, cz = (w.x0 + w.x1) / 2, (w.z0 + w.z1) / 2
		local hu, hv = (w.x1 - w.x0) / 2, (w.z1 - w.z0) / 2
		table.insert(obstacles, { c = Vector3.new(cx, floorTop, cz), u = Vector3.xAxis, v = Vector3.zAxis, hu = hu, hv = hv })
		local thing = C.Things[r.kind]
		if r.kind == "Wall" or not thing then
			-- Ск2 2b: твёрдая стена невидимая (игрок и враги упираются), видимое строится ниже (Shell: чёрная толща + кирпичная кромка)
			local p = Instance.new("Part")
			p.Name = r.kind
			p.Anchored = true
			p.Transparency = 1
			p.CastShadow = false
			p.Size = Vector3.new(hu * 2, r.h, hv * 2)
			p.CFrame = CFrame.new(cx, floorTop + r.h / 2, cz)
			p.Parent = wallsF
		else
			local tpl = templates[r.kind]
			if not tpl or not tpl.Parent then
				tpl = template(r.kind)
				templates[r.kind] = tpl
			end
			local m = tpl:Clone()
			-- шаблон стоит по размеру Size при повороте 0, коробка шире по Z, чем Size[1] / Size[2] подсказывает, значит повернуть на 90
			local swapped = (r.x1 - r.x0) ~= thing.Size[1]
			m:PivotTo(CFrame.new(cx, floorTop, cz) * CFrame.Angles(0, if swapped then math.rad(90) else 0, 0))
			m.Parent = if thing.Tall then wallsF else propsF
			if r.kind == "Brazier" then
				-- PointLight выключен, ближайшие к игроку включает клиент (CryptGlow), чтобы не было десятков светов сразу
				local anchor = m:FindFirstChildWhichIsA("BasePart", true)
				if anchor then
					local G = C.Glow
					local light = Instance.new("PointLight")
					light.Range = G.Range
					light.Brightness = G.Brightness
					light.Color = SceneKit.rgb(G.Color)
					light.Shadows = false
					light.Enabled = false
					light.Parent = anchor
					CollectionService:AddTag(light, G.Tag)
				end
			end
		end
	end
	-- арки туннелей: над проходом, ходить не мешают (в препятствия не входят), клиент делает прозрачными как стены.
	-- Модель CryptArch тянется на ширину прохода и всю высоту стены; нет модели: плоская плита как в этапе 1c
	local WH = C.WallHeight
	for _, a in layout.arches do
		local ax, az = (a.x0 + a.x1) / 2 + ox, (a.z0 + a.z1) / 2 + oz
		local spanZ = (a.z1 - a.z0) > (a.x1 - a.x0)
		local width = if spanZ then a.z1 - a.z0 else a.x1 - a.x0
		local thick = if spanZ then a.x1 - a.x0 else a.z1 - a.z0
		local placed = placeFit(C.Parts.Arch.Model, ax, floorTop, az, width, WH, thick, if spanZ then math.rad(90) else 0, wallsF)
		if not placed then
			local p = Instance.new("Part")
			p.Name = "Arch"
			p.Anchored = true
			p.CanCollide = false
			p.Size = Vector3.new(a.x1 - a.x0, a.h, a.z1 - a.z0)
			p.CFrame = CFrame.new(ax, floorTop + (a.y0 or 0) + a.h / 2, az)
			p.Material = (Enum.Material :: any)[C.Look.Wall.Material]
			p.Color = SceneKit.rgb(C.Look.Wall.Color)
			p.Parent = wallsF
		end
	end

	-- башни на стыках толстых стен (4 пересечения): сверху квадратная башня, а не крест из стен
	local P = C.Hall + C.Thick
	local TW = C.Parts.Tower
	for k = 1, 2 do
		for l = 1, 2 do
			if not TW.Enabled then
				continue
			end
			local jx = ox + C.Wall + k * P - C.Thick / 2
			local jz = oz + C.Wall + l * P - C.Thick / 2
			local side = C.Thick - TW.Inset * 2
			local placed = placeFit(TW.Model, jx, floorTop + WH + C.Look.Cap.Height, jz, side, TW.Height, side, 0, wallsF)
			if not placed then
				local t = Instance.new("Part")
				t.Name = "Tower"
				t.Anchored = true
				t.CanCollide = false
				t.Size = Vector3.new(side, TW.Height, side)
				t.CFrame = CFrame.new(jx, floorTop + WH + C.Look.Cap.Height + TW.Height / 2, jz)
				t.Material = (Enum.Material :: any)[C.Look.Cap.Material]
				t.Color = SceneKit.rgb(C.Look.Cap.Color)
				t.Parent = wallsF
			end
		end
	end

	-- Ск2 2b: видимые стены как в Диабло. Все стены собираются по сетке клеток Shell.Cell (стены стоят на чётных координатах):
	-- клетка стены, рядом с которой (в том числе по диагонали) есть свободный пол, это кирпичная кромка в одну клетку,
	-- остальные клетки это чёрная толща (Core) ровно внутри кромок. Верх кромки ровные зубцы (мерлоны), толща на уровне
	-- впадин между зубцами, то есть не выше кромки. Кромка, у которой зал с +Z (нижняя на экране), низкая «по колено»,
	-- и толща за ней на глубину Low.Step тоже низкая. Края карты снаружи не обшиты. Всё без столкновений, в папке Shell
	-- (прозрачность перед камерой нужна только вещам в Walls).
	local SH = C.Shell
	local shellF = Instance.new("Folder")
	shellF.Name = "Shell"
	shellF.Parent = model
	local S = SH.Cell
	local nC = math.floor(size / S + 0.5)
	local solid: { [number]: { [number]: boolean } } = {}
	for i = 0, nC - 1 do
		solid[i] = {}
	end
	for _, r in rects do
		if r.kind == "Wall" then
			for i = math.floor((r.x0 - ox) / S + 0.5), math.floor((r.x1 - ox) / S + 0.5) - 1 do
				for j = math.floor((r.z0 - oz) / S + 0.5), math.floor((r.z1 - oz) / S + 0.5) - 1 do
					if solid[i] then
						solid[i][j] = true
					end
				end
			end
		end
	end
	local function isFree(i: number, j: number): boolean -- свободный пол внутри карты
		return i >= 0 and i < nC and j >= 0 and j < nC and not solid[i][j]
	end
	local function exposed(i: number, j: number): boolean
		for di = -1, 1 do
			for dj = -1, 1 do
				if (di ~= 0 or dj ~= 0) and isFree(i + di, j + dj) then
					return true
				end
			end
		end
		return false
	end
	local WHt = C.WallHeight
	local notchTop = WHt - SH.Skin.Notch -- верх впадин между зубцами и верх чёрной толщи
	local lowTop = SH.Low.Height
	local coreMat = (Enum.Material :: any)[SH.Core.Material]
	local coreColor = SceneKit.rgb(SH.Core.Color)
	local skinMat = (Enum.Material :: any)[SH.Skin.Material]
	local flameColor = SceneKit.rgb(C.Lamps.Color)
	local counts = { skins = 0, teeth = 0, niches = 0, chains = 0, rubble = 0, flames = 0, core = 0, torches = 0, darkRubble = 0, darkBeams = 0 }
	-- Ск2 темнота: расстояние (в клетках) от кирпичной кромки до клетки толщи через толщу, считается волной от кромок.
	-- Чем дальше от зала, тем темнее верх толщи (полосы), за Dark.Bands клеток чёрный Plastic
	local DK = SH.Dark
	local dist: { [number]: { [number]: number } } = {}
	do
		local queue: { { number } } = {}
		for i = 0, nC - 1 do
			dist[i] = {}
		end
		for i = 0, nC - 1 do
			for j = 0, nC - 1 do
				if solid[i][j] and exposed(i, j) then
					dist[i][j] = 0
					table.insert(queue, { i, j })
				end
			end
		end
		local head = 1
		while head <= #queue do
			local c = queue[head]
			head += 1
			local d = dist[c[1]][c[2]]
			for _, dd in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local ni, nj = c[1] + dd[1], c[2] + dd[2]
				if ni >= 0 and ni < nC and nj >= 0 and nj < nC and solid[ni][nj] and dist[ni][nj] == nil then
					dist[ni][nj] = d + 1
					table.insert(queue, { ni, nj })
				end
			end
		end
	end
	-- тип клетки и высота верха
	local function cellInfo(i: number, j: number): (string?, number)
		if not solid[i][j] then
			return nil, 0
		end
		if exposed(i, j) then
			if isFree(i, j + 1) then
				return "S", lowTop -- низкая кромка
			end
			local m = SH.Skin.Merlon
			if (math.floor(i / m) + math.floor(j / m)) % 2 == 0 then
				return "M", WHt -- зубец
			end
			return "N", notchTop -- впадина
		end
		-- толща: низкая, если за ней (по +Z) в пределах Low.Step стоит низкая кромка
		for k = 1, math.floor(SH.Low.Step / S) + 1 do
			if isFree(i, j + k) then
				return "k" .. math.min(dist[i][j] or DK.Bands + 1, DK.Bands + 1), lowTop
			end
			if not (j + k < nC and solid[i][j + k]) then
				break
			end
		end
		return "K" .. math.min(dist[i][j] or DK.Bands + 1, DK.Bands + 1), notchTop
	end
	local kinds: { [number]: { [number]: string } } = {}
	local tops: { [number]: { [number]: number } } = {}
	for i = 0, nC - 1 do
		kinds[i], tops[i] = {}, {}
		for j = 0, nC - 1 do
			local kd, tp = cellInfo(i, j)
			if kd then
				kinds[i][j], tops[i][j] = kd, tp
			end
		end
	end
	local function block(name: string, i0: number, j0: number, i1: number, j1: number, top: number, mat: Enum.Material, color: Color3)
		local pt = Instance.new("Part")
		pt.Name = name
		pt.Anchored = true
		pt.CanCollide = false
		pt.CanQuery = false
		pt.CanTouch = false
		pt.CastShadow = false
		pt.TopSurface = Enum.SurfaceType.Smooth
		pt.BottomSurface = Enum.SurfaceType.Smooth
		pt.Size = Vector3.new((i1 - i0 + 1) * S, top, (j1 - j0 + 1) * S)
		pt.CFrame = CFrame.new(ox + (i0 + i1 + 1) * S / 2, floorTop + top / 2, oz + (j0 + j1 + 1) * S / 2)
		pt.Material = mat
		pt.Color = color
		pt.Parent = shellF
	end
	-- склейка в прямоугольники: по строкам (j) вдоль i, потом одинаковые полосы соседних строк объединяются
	local open: { [string]: { i0: number, i1: number, j0: number, j1: number, kind: string, top: number } } = {}
	local function flush(rect)
		local first = string.sub(rect.kind, 1, 1)
		if first == "K" or first == "k" then
			local band = tonumber(string.sub(rect.kind, 2)) :: number
			if band > DK.Bands then
				block("Core", rect.i0, rect.j0, rect.i1, rect.j1, rect.top, coreMat, coreColor)
			else
				local f = (1 - (band - 1) / DK.Bands) ^ DK.Falloff
				block("CoreDusk", rect.i0, rect.j0, rect.i1, rect.j1, rect.top, (Enum.Material :: any)[DK.Material], Color3.fromRGB(DK.Near[1] * f, DK.Near[2] * f, DK.Near[3] * f))
			end
			counts.core += 1
		else
			local v = rng:NextInteger(-SH.Skin.Vary, SH.Skin.Vary)
			local col = Color3.fromRGB(math.clamp(SH.Skin.Color[1] + v, 0, 255), math.clamp(SH.Skin.Color[2] + v, 0, 255), math.clamp(SH.Skin.Color[3] + v, 0, 255))
			block(if rect.kind == "M" then "Merlon" else "Skin", rect.i0, rect.j0, rect.i1, rect.j1, rect.top, skinMat, col)
			counts.skins += 1
			if rect.kind == "M" then
				counts.teeth += 1
			end
		end
	end
	for j = 0, nC do
		local nextOpen: { [string]: any } = {}
		if j < nC then
			local i = 0
			while i < nC do
				local kd = kinds[i][j]
				if kd then
					local i1 = i
					while i1 + 1 < nC and kinds[i1 + 1][j] == kd do
						i1 += 1
					end
					-- зубцы, впадины и кромки склеиваем только вдоль строки, толщу и вдоль, и поперёк
					local key = i .. ":" .. i1 .. ":" .. kd
					local prev = open[key]
					local first = string.sub(kd, 1, 1)
					if prev and (first == "K" or first == "k") then
						prev.j1 = j
						nextOpen[key] = prev
						open[key] = nil
					else
						nextOpen[key] = { i0 = i, i1 = i1, j0 = j, j1 = j, kind = kd, top = tops[i][j] }
					end
					i = i1 + 1
				else
					i += 1
				end
			end
		end
		for _, rect in open do
			flush(rect)
		end
		open = nextOpen
	end
	-- края кромок, обращённые в зал: для ниш (высокие) и обломков (низкие). Ищем по клеткам кромки, у которых сосед по оси свободен
	local function onFaceCell(axisX: boolean, along: number, faceCoord: number, nx: number, nz: number, out: number): Vector3
		if axisX then
			return Vector3.new(along, floorTop, faceCoord + nz * out)
		end
		return Vector3.new(faceCoord + nx * out, floorTop, along)
	end
	local function put(name: string, base: Vector3, front: Vector3, w: number, h: number, d: number, yaw: number?): Instance?
		local found = modelsRoot():FindFirstChild(name, true)
		if not (found and found:IsA("Model")) then
			return nil
		end
		local m = found:Clone()
		local body = m:FindFirstChild("Body")
		if not (body and body:IsA("BasePart")) then
			m:Destroy()
			return nil
		end
		local cf = CFrame.lookAt(base, base + front) * CFrame.Angles(0, yaw or 0, 0)
		body.Size = Vector3.new(w, h, d)
		body.CFrame = cf * CFrame.new(0, h / 2, 0)
		if m.PrimaryPart then
			m.PrimaryPart.CFrame = cf
		end
		m.Parent = shellF
		return m
	end
	-- Ск2 темнота: на верхе толщи у кромки тёмные обломки кладки и балки (без света и столкновений), по мере удаления от зала
	-- темнее (тон обломка гаснет вместе с полосами)
	do
		local RB, BM = DK.Rubble, DK.Beams
		for i = 0, nC - 1 do
			for j = 0, nC - 1 do
				local kd = kinds[i][j]
				local d = dist[i][j]
				if kd and string.sub(kd, 1, 1) == "K" and d and d >= 1 and d <= RB.Bands then
					local t = (d - 1) / RB.Bands
					local tone = RB.Tone * (1 - t) ^ DK.Falloff
					local cx = ox + (i + 0.5) * S + rng:NextNumber(-S / 2, S / 2)
					local cz = oz + (j + 0.5) * S + rng:NextNumber(-S / 2, S / 2)
					local topY = floorTop + notchTop
					if rng:NextNumber() < RB.Chance then
						local w = rng:NextNumber(RB.Width[1], RB.Width[2])
						local m = put(RB.Model, Vector3.new(cx, topY - 0.3, cz), Vector3.new(math.cos(rng:NextNumber(0, 6.28)), 0, math.sin(rng:NextNumber(0, 6.28))), w, rng:NextNumber(RB.Height[1], RB.Height[2]), rng:NextNumber(RB.Depth[1], RB.Depth[2]), rng:NextNumber(0, 6.28))
						if m then
							local sa = m:FindFirstChildWhichIsA("SurfaceAppearance", true)
							if sa then
								sa.Color = Color3.new(tone * RB.Cool[1], tone * RB.Cool[2], tone * RB.Cool[3]) -- холодно-серый, без жёлтого мха
							end
							counts.darkRubble += 1
						end
					elseif d <= BM.Bands and rng:NextNumber() < BM.Chance then
						local len = rng:NextNumber(BM.Length[1], BM.Length[2])
						local pt = Instance.new("Part")
						pt.Name = "DarkBeam"
						pt.Anchored = true
						pt.CanCollide = false
						pt.CanQuery = false
						pt.CanTouch = false
						pt.CastShadow = false
						pt.Material = Enum.Material.Wood
						local g = tone * BM.Tone
						pt.Color = Color3.fromRGB(BM.Color[1] * g, BM.Color[2] * g, BM.Color[3] * g)
						pt.Size = Vector3.new(BM.Thick, BM.Thick, len)
						pt.CFrame = CFrame.new(cx, topY + BM.Thick / 2, cz) * CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), rng:NextNumber(0, 6.28), 0)
						pt.Parent = shellF
						counts.darkBeams += 1
					end
				end
			end
		end
	end
	local function lamp(at: Vector3, sizeV: number, y: number)
		local pt = Instance.new("Part")
		pt.Name = "Lamp"
		pt.Shape = Enum.PartType.Ball
		pt.Anchored = true
		pt.CanCollide = false
		pt.CanQuery = false
		pt.CanTouch = false
		pt.CastShadow = false
		pt.Size = Vector3.new(sizeV, sizeV * 1.4, sizeV)
		pt.CFrame = CFrame.new(at.X, y, at.Z)
		pt.Material = Enum.Material.Neon
		pt.Color = flameColor
		pt.Parent = shellF
		CollectionService:AddTag(pt, "CryptLamp")
		counts.flames += 1
	end
	local N, R = SH.Niche, SH.Rubble
	-- направления: сосед свободен по (dx, dz); вдоль какой оси идёт кромка
	local dirs = {
		{ di = 0, dj = -1, axisX = true, nx = 0, nz = -1 },
		{ di = 0, dj = 1, axisX = true, nx = 0, nz = 1 },
		{ di = -1, dj = 0, axisX = false, nx = -1, nz = 0 },
		{ di = 1, dj = 0, axisX = false, nx = 1, nz = 0 },
	}
	for _, d in dirs do
		-- линии: для axisX фиксируем j, бежим по i; иначе наоборот
		for line = 0, nC - 1 do
			local pos = 0
			while pos < nC do
				local i = if d.axisX then pos else line
				local j = if d.axisX then line else pos
				local kd = kinds[i][j]
				local faces = kd ~= nil and (kd == "M" or kd == "N" or kd == "S") and isFree(i + d.di, j + d.dj)
				if faces then
					local p1 = pos
					while p1 + 1 < nC do
						local i2 = if d.axisX then p1 + 1 else line
						local j2 = if d.axisX then line else p1 + 1
						local k2 = kinds[i2][j2]
						if not (k2 and (k2 == "M" or k2 == "N" or k2 == "S") and isFree(i2 + d.di, j2 + d.dj)) then
							break
						end
						p1 += 1
					end
					-- сплошная кромка от клетки pos до p1 вдоль оси; координата грани
					local a = (if d.axisX then ox else oz) + pos * S
					local b = (if d.axisX then ox else oz) + (p1 + 1) * S
					local faceCoord: number
					if d.axisX then
						faceCoord = oz + (if d.nz < 0 then line * S else (line + 1) * S)
					else
						faceCoord = ox + (if d.nx < 0 then line * S else (line + 1) * S)
					end
					local front = Vector3.new(d.nx, 0, d.nz)
					local isLow = kd == "S"
					if isLow then
						if R.Enabled then
							local along = a + R.Spacing / 2
							while along < b - R.Spacing / 2 do
								local w = rng:NextNumber(R.Width[1], R.Width[2])
								local m = put(R.Model, onFaceCell(d.axisX, along, faceCoord, d.nx, d.nz, R.Out), front, w, rng:NextNumber(R.Height[1], R.Height[2]), rng:NextNumber(R.Depth[1], R.Depth[2]), if rng:NextNumber() < 0.5 then 0 else math.pi)
								if m then
									counts.rubble += 1
								end
								along += R.Spacing * rng:NextNumber(0.8, 1.4)
							end
						end
					elseif b - a >= N.MinFace then
						local count = math.max(1, math.floor((b - a - 2 * N.Margin) / N.Spacing) + 1)
						for n = 0, count - 1 do
							local along = (a + b) / 2 + (n - (count - 1) / 2) * N.Spacing
							local base = onFaceCell(d.axisX, along, faceCoord, d.nx, d.nz, -N.Sink)
							local m = put(N.Model, base, front, N.Size[1], N.Size[2], N.Size[3])
							if m then
								counts.niches += 1
								for _, kx in N.Candles do
									local at = onFaceCell(d.axisX, along + kx * N.Size[1], faceCoord, d.nx, d.nz, N.FlameOut)
									lamp(at, N.FlameSize, floorTop + N.Size[2] * N.FlameY)
								end
								-- факел: невидимая точка света перед нишей, PointLight включает клиент (CryptGlow) только у ближайших
								local TL = C.Glow.Torch
								local tAt = onFaceCell(d.axisX, along, faceCoord, d.nx, d.nz, TL.Out)
								local tp = Instance.new("Part")
								tp.Name = "TorchLight"
								tp.Anchored = true
								tp.CanCollide = false
								tp.CanQuery = false
								tp.CanTouch = false
								tp.CastShadow = false
								tp.Transparency = 1
								tp.Size = Vector3.new(0.2, 0.2, 0.2)
								tp.Position = Vector3.new(tAt.X, floorTop + N.Size[2] * TL.Height, tAt.Z)
								local tl = Instance.new("PointLight")
								tl.Range = TL.Range
								tl.Brightness = TL.Brightness
								tl.Color = SceneKit.rgb(TL.Color)
								tl.Shadows = false
								tl.Enabled = false
								tl.Parent = tp
								tp.Parent = shellF
								CollectionService:AddTag(tl, C.Glow.Tag)
								counts.torches += 1
							end
						end
					end
					pos = p1 + 1
				else
					pos += 1
				end
			end
		end
	end
	for k, v in counts do
		model:SetAttribute("Shell_" .. k, v)
	end

	-- украшения: выступы с огоньком на стенах, лучи в залах, обломки и доски на полу
	local decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = model
	local function inside(x: number, z: number, pad: number, skip: number?): boolean
		for i, r in rects do
			if i ~= skip and x > r.x0 - pad and x < r.x1 + pad and z > r.z0 - pad and z < r.z1 + pad then
				return true
			end
		end
		return false
	end
	local PL, LA = C.Parts.Pilaster, C.Lamps
	local lampColor = SceneKit.rgb(LA.Color)
	local lamps = 0
	for idx, r in rects do
		if r.kind == "Wall" and PL.Enabled then
			local lx, lz = r.x1 - r.x0, r.z1 - r.z0
			if math.abs(lx - lz) > 0.01 then -- стык (квадрат) без выступов
				local horizontal = lx > lz
				local len = if horizontal then lx else lz
				if len >= PL.MinLength then
					local count = math.floor((len - 2 * PL.Margin) / PL.Spacing) + 1
					for _, sign in { -1, 1 } do
						local face = if horizontal then (if sign < 0 then r.z0 else r.z1) else (if sign < 0 then r.x0 else r.x1)
						local axisLo, axisHi = if horizontal then oz else ox, (if horizontal then oz else ox) + size
						if face > axisLo + 0.01 and face < axisHi - 0.01 then -- снаружи карты выступов нет
							local mid = (if horizontal then (r.x0 + r.x1) else (r.z0 + r.z1)) / 2
							for n = 0, count - 1 do
								local along = mid + (n - (count - 1) / 2) * PL.Spacing
								local px = if horizontal then along else face + sign * PL.Depth / 2
								local pz = if horizontal then face + sign * PL.Depth / 2 else along
								local sx = if horizontal then PL.Width else PL.Depth
								local sz = if horizontal then PL.Depth else PL.Width
								if not inside(px, pz, 0.5, idx) then
									local pil = Instance.new("Part")
									pil.Name = "Pilaster"
									pil.Anchored = true
									pil.CanCollide = false
									pil.CanQuery = false
									pil.CanTouch = false
									pil.Size = Vector3.new(sx, WH, sz)
									pil.CFrame = CFrame.new(px, floorTop + WH / 2, pz)
									pil.Material = (Enum.Material :: any)[CAP.Material]
									pil.Color = SceneKit.rgb(CAP.Color)
									pil.Parent = decor
									-- огонёк: светящийся шарик на выступе (свет даёт Neon и Bloom, PointLight нет)
									local fx = if horizontal then along else face + sign * (PL.Depth + LA.Size * 0.4)
									local fz = if horizontal then face + sign * (PL.Depth + LA.Size * 0.4) else along
									local flame = Instance.new("Part")
									flame.Name = "Lamp"
									flame.Anchored = true
									flame.CanCollide = false
									flame.CanQuery = false
									flame.CanTouch = false
									flame.CastShadow = false
									flame.Shape = Enum.PartType.Ball
									flame.Size = Vector3.new(LA.Size, LA.Size, LA.Size)
									flame.Material = Enum.Material.Neon
									flame.Color = lampColor
									flame.CFrame = CFrame.new(fx, floorTop + LA.Height, fz)
									flame.Parent = decor
									CollectionService:AddTag(flame, "CryptLamp")
									lamps += 1
								end
							end
						end
					end
				end
			end
		end
	end
	model:SetAttribute("Lamps", lamps)

	-- холодные лучи: по одному в зале (случайное место), луч сверху вниз, светлое пятно на полу, пылинки
	local BE = C.Beams
	local beams = 0
	for i = 0, 2 do
		for j = 0, 2 do
			if rng:NextNumber() <= BE.Chance then
				local hx = ox + C.Wall + i * P + C.Hall / 2 + rng:NextNumber(-C.Hall * 0.25, C.Hall * 0.25)
				local hz = oz + C.Wall + j * P + C.Hall / 2 + rng:NextNumber(-C.Hall * 0.25, C.Hall * 0.25)
				local w = rng:NextNumber(BE.Width[1], BE.Width[2])
				local lean = if rng:NextNumber() < 0.5 then BE.Lean else -BE.Lean
				local function holder(name: string, pos: Vector3): (Part, Attachment)
					local h = Instance.new("Part")
					h.Name = name
					h.Anchored = true
					h.CanCollide = false
					h.CanQuery = false
					h.CanTouch = false
					h.CastShadow = false
					h.Transparency = 1
					h.Size = Vector3.new(1, 1, 1)
					h.CFrame = CFrame.new(pos)
					h.Parent = decor
					local at = Instance.new("Attachment")
					at.Parent = h
					return h, at
				end
				local _, top = holder("BeamTop", Vector3.new(hx + lean, floorTop + BE.Height, hz))
				local _, bottom = holder("BeamBottom", Vector3.new(hx, floorTop + 0.2, hz))
				local beam = Instance.new("Beam")
				beam.Attachment0 = top
				beam.Attachment1 = bottom
				beam.Texture = BE.Texture
				beam.Color = ColorSequence.new(SceneKit.rgb(BE.Color))
				beam.LightEmission = 1
				beam.LightInfluence = 0
				beam.FaceCamera = true
				beam.Width0 = w * 0.6
				beam.Width1 = w
				beam.Segments = 10
				beam.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.3, BE.Transparency),
					NumberSequenceKeypoint.new(0.9, BE.Transparency),
					NumberSequenceKeypoint.new(1, 1),
				})
				beam.Parent = top.Parent
				local spot = Instance.new("Part")
				spot.Name = "BeamSpot"
				spot.Anchored = true
				spot.CanCollide = false
				spot.CanQuery = false
				spot.CanTouch = false
				spot.CastShadow = false
				spot.Shape = Enum.PartType.Cylinder
				spot.Size = Vector3.new(0.1, BE.Spot.Size, BE.Spot.Size)
				spot.CFrame = CFrame.new(hx, floorTop + 0.08, hz) * CFrame.Angles(0, 0, math.rad(90))
				spot.Material = Enum.Material.Neon
				spot.Color = SceneKit.rgb(BE.Spot.Color)
				spot.Transparency = BE.Spot.Transparency
				spot.Parent = decor
				local motes = Instance.new("Part")
				motes.Name = "BeamMotes"
				motes.Anchored = true
				motes.CanCollide = false
				motes.CanQuery = false
				motes.CanTouch = false
				motes.Transparency = 1
				motes.Size = Vector3.new(w * 0.6, 14, w * 0.6)
				motes.CFrame = CFrame.new(hx, floorTop + 8, hz)
				motes.Parent = decor
				local em = Instance.new("ParticleEmitter")
				em.Texture = BE.Motes.Texture
				em.Rate = BE.Motes.Rate
				em.Lifetime = NumberRange.new(5, 8)
				em.Speed = NumberRange.new(0.2, 0.5)
				em.Size = NumberSequence.new(BE.Motes.Size)
				em.Color = ColorSequence.new(SceneKit.rgb(BE.Motes.Color))
				em.LightEmission = 1
				em.LightInfluence = 0
				em.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.3), NumberSequenceKeypoint.new(1, 1) })
				em.Acceleration = Vector3.new(0, 0.1, 0)
				em.Parent = motes
				beams += 1
			end
		end
	end
	model:SetAttribute("Beams", beams)

	-- обломки и доски на полу: мелкие, не мешают, лежат только на свободном месте
	local DB = C.Debris
	local function scatterDebris(count: number, make: () -> Part)
		local placed, tries = 0, 0
		while placed < count and tries < count * 20 do
			tries += 1
			local x = rng:NextNumber(ox + C.Wall + 2, ox + size - C.Wall - 2)
			local z = rng:NextNumber(oz + C.Wall + 2, oz + size - C.Wall - 2)
			if not inside(x, z, DB.Clearance) then
				local part = make()
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CFrame = CFrame.new(x, floorTop + part.Size.Y / 2, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
				part.Parent = decor
				placed += 1
			end
		end
	end
	scatterDebris(DB.Planks, function()
		local p = Instance.new("Part")
		p.Name = "Plank"
		p.Size = Vector3.new(rng:NextNumber(DB.Plank.Length[1], DB.Plank.Length[2]), DB.Plank.Thick, DB.Plank.Width)
		p.Material = Enum.Material.Wood
		p.Color = SceneKit.rgb(DB.Plank.Color)
		return p
	end)
	scatterDebris(DB.Chips, function()
		local p = Instance.new("Part")
		p.Name = "Chip"
		local sz = rng:NextNumber(DB.Chip.Size[1], DB.Chip.Size[2])
		p.Size = Vector3.new(sz, sz * rng:NextNumber(0.4, 0.8), sz * rng:NextNumber(0.6, 1))
		p.Material = Enum.Material.Slate
		p.Color = SceneKit.rgb(DB.Chip.Color)
		return p
	end)

	-- карта направлений: центры клеток в серединах коридоров
	local F = C.Flow
	local flow = FlowGrid.new(ox, oz, ox + size, oz + size, F.Cell, F.Margin, rects, ox + F.Cell / 2, oz + F.Cell / 2)

	model:SetAttribute("Halls", 9)
	model:SetAttribute("Walls", #rects)
	model:SetAttribute("Size", size)
	last = {
		model = model,
		obstacles = obstacles,
		floorTop = floorTop,
		center = Vector3.new(center.X, floorTop, center.Z),
		wallAt = half,
		objects = #rects,
		flow = flow,
		layout = layout,
		rects = rects,
		report = report,
		yards = {},
	}
	return last :: Result
end

return CryptBuilder
