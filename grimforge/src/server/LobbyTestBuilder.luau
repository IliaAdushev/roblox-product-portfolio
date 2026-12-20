--!strict
-- Собирает Workspace/LobbyTest: круглый зал башни (задача 1.4b, планировка Ильи; до этого угол из 1.2-1.5).
-- Стена по кругу и вверх, статуя у дальней стены под лунным лучом, круги рун слева и справа,
-- колонны с факелами в центре, факелы по всей стене, группы свечей.
-- Все размеры берутся из Config, модели из ReplicatedStorage.Models по имени.
-- Build() удаляет старую сцену и строит заново, поэтому её всегда можно пересобрать.

local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local SceneKit = require(script.Parent:WaitForChild("SceneKit"))
local LobbyDecor = require(script.Parent:WaitForChild("LobbyDecor"))
local LobbyStair = require(script.Parent:WaitForChild("LobbyStair"))
local LobbyTower = require(script.Parent:WaitForChild("LobbyTower"))
local FxKit = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("FxKit"))

local findModel = SceneKit.findModel
local rgb = SceneKit.rgb
local attachmentAt = SceneKit.attachmentAt
local newTorch = SceneKit.newTorch

local LobbyTestBuilder = {}



local function stonePart(name: string, size: Vector3, cf: CFrame, variant: string, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Material = Enum.Material.Slate
	p.MaterialVariant = variant
	p.Color = Color3.new(1, 1, 1)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end



-- огонёк на каждом фитиле: точки Wick* лежат в Root модели свечей
-- Л8: модель целиком под нужную высоту (пропорции те же)
local function scaleToHeight(model: Model, height: number)
	local _, size = model:GetBoundingBox()
	if size.Y > 0 then
		model:ScaleTo(model:GetScale() * height / size.Y)
	end
end

-- огоньки на фитилях группы свечей (Л6: пламя и ореол из Config по описанию, как у фаербола).
-- maxWicks: зажечь только Wick1..N (по умолчанию Config.Effects.CandleWicks), scale: размер огня
local function scaledSpec(spec: any, k: number): any
	local copy = table.clone(spec)
	local size = {}
	for _, key in spec.Size do
		table.insert(size, { key[1], key[2] * k })
	end
	copy.Size = size
	return copy
end

local function lightCandleWicks(group: Model, maxWicks: number?, scale: number?)
	local fx = Config.Effects
	local k = scale or 1
	local limit = maxWicks or fx.CandleWicks
	local flame = scaledSpec(fx.CandleFlame, k)
	local glow = scaledSpec(fx.CandleGlow, k)
	local root = group.PrimaryPart :: BasePart
	for _, wick in root:GetChildren() do
		local n = tonumber(string.sub(wick.Name, 5))
		if wick:IsA("Attachment") and string.sub(wick.Name, 1, 4) == "Wick" and n and n <= limit then
			FxKit.Emitter(flame, wick)
			FxKit.Emitter(glow, wick)
		end
	end
end

-- размер плитки камня тоже из Config, чтобы подбирать его в одном месте
local function applyTiles()
	for name, t in Config.Materials do
		local v = MaterialService:FindFirstChild(name)
		if v and v:IsA("MaterialVariant") then
			v.StudsPerTile = t.StudsPerTile
		end
	end
end

local function dirAt(a: number): Vector3
	-- направление по полу: угол a в радианах от +Z (оси на статую), по часовой при взгляде сверху на +X
	return Vector3.new(math.sin(a), 0, math.cos(a))
end


local function asSet(list: { number }): { [number]: boolean }
	local set = {}
	for _, n in list do
		set[n] = true
	end
	return set
end

function LobbyTestBuilder.Build(): Model
	local c = Config.Test.LobbyTest
	local old = workspace:FindFirstChild("LobbyTest")
	if old then
		old:Destroy()
	end
	applyTiles()

	local root = Instance.new("Model")
	root.Name = "LobbyTest"
	root.Parent = workspace -- сразу в мир: колонны нужны для луча, который ищет их поверхность

	local center = Vector3.new(c.Center[1], c.Center[2], c.Center[3])
	local floorTop = center.Y + c.FloorThickness
	local R = c.WallRadius

	-- пол: круглая плита, весь верх на одной высоте; заходит под стену
	local floor = stonePart(
		"Floor",
		Vector3.new(c.FloorThickness, 2 * (R + c.WallThickness + c.Niche.Extra), 2 * (R + c.WallThickness + c.Niche.Extra)),
		CFrame.new(center.X, center.Y + c.FloorThickness / 2, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		"LobbyFloor",
		root
	)
	floor.Shape = Enum.PartType.Cylinder

	-- стена: замкнутый круг из плоских кусков; ширина куска = плитке LobbyWall, поэтому швов нет
	local wall = Instance.new("Model")
	wall.Name = "Wall"
	wall.Parent = root
	local step = 2 * math.pi / c.WallSegments
	local chord = 2 * R * math.sin(step / 2)
	local segs: { [number]: BasePart } = {} -- по номеру куска с 0 (0 = направление на статую)
	for k = 1, c.WallSegments do
		local ac = step * (k - 1)
		local pos = center + dirAt(ac) * (R + c.WallThickness / 2) + Vector3.new(0, floorTop + c.WallHeight / 2, 0)
		local cf = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
		segs[k - 1] = stonePart(
			string.format("Segment%02d", k),
			Vector3.new(chord + c.WallOverlap, c.WallHeight, c.WallThickness),
			cf,
			"LobbyWall",
			wall
		)
	end

	-- точка на внутренней стороне стены под углом a (радианы) на высоте y и нормаль от стены к центру
	local function wallPoint(a: number, y: number): (Vector3, Vector3)
		local ac = math.round(a / step) * step
		local dist = R / math.cos(a - ac)
		return Vector3.new(center.X, y, center.Z) + dirAt(a) * dist, -dirAt(ac)
	end

	-- статуя в 2 раза больше, на оси спавн-центр, ближе к дальней стене, лицом к спавну (-Z)
	local statue = findModel("Statue"):Clone()
	local statuePos = Vector3.new(center.X, floorTop, center.Z + c.StatueFromCenter)
	local scf, ssz = statue:GetBoundingBox()
	local statueTop = scf.Y + ssz.Y / 2 - statue:GetPivot().Y
	statue:ScaleTo(statue:GetScale() * c.StatueHeight / statueTop)
	statue:PivotTo(CFrame.new(statuePos))
	statue.Parent = root

	-- группа свечей со своим тёплым светом и огоньками на фитилях
	local candleCfg = Config.Lighting.Candle
	local portalCandle = Config.Lighting.PortalCandle
	-- свечи у порталов и в нишах: свет ярче, чем у свечей у статуи (статуя остаётся самым ярким местом)
	local function placeCandles(modelName: string, pos: Vector3, name: string)
		local group = findModel(modelName):Clone()
		group.Name = name
		group:PivotTo(CFrame.new(pos))
		lightCandleWicks(group)
		local light = Instance.new("PointLight")
		light.Name = "CandleLight"
		light.Color = rgb(candleCfg.Color)
		light.Brightness = portalCandle.Brightness
		light.Range = portalCandle.Range
		light.Shadows = candleCfg.Shadows
		light.Parent = attachmentAt(
			group.PrimaryPart :: BasePart,
			"LightAttachment",
			pos + Vector3.new(0, candleCfg.LightHeight, 0)
		)
		group.Parent = root
	end
	local candleModels = { "Candles1", "Candles2", "Candles3" }
	local candleTurn = 0
	local function nextCandles(): string
		candleTurn += 1
		return candleModels[(candleTurn - 1) % #candleModels + 1]
	end

	-- куски стены, которые задевает ниша шириной width вокруг куска k
	local function segmentsAround(k: number, width: number): { number }
		local list = {}
		local reach = math.ceil((width / 2) / chord - 0.5)
		for d = -reach, reach do
			table.insert(list, (k + d) % c.WallSegments)
		end
		return list
	end
	local function cutAt(k: number, width: number, rectHeight: number, depth: number?, extra: number?)
		local ks = segmentsAround(k, width)
		local parts = {}
		for _, kk in ks do
			table.insert(parts, segs[kk])
		end
		local a = step * k
		local pIn = Vector3.new(center.X, floorTop, center.Z) + dirAt(a) * R
		local cut = LobbyDecor.CutNiche(parts, pIn, dirAt(a), width, rectHeight, depth or c.Niche.Depth, extra or c.Niche.Extra)
		for i, kk in ks do
			segs[kk] = cut[i]
		end
		return pIn, dirAt(a)
	end

	-- Л1: 6 порталов вдоль стен (круги 16 студов, узор по числу игроков), за каждым арочная ниша со статуей 9 студов
	local portalR = R - c.PortalGap - Config.QueueCircle.Diameter / 2
	for i, pt in c.Portals do
		local a = step * pt.Segment
		local dir = dirAt(a)
		local tangent = dir:Cross(Vector3.yAxis).Unit
		local pos = Vector3.new(center.X, floorTop, center.Z) + dir * portalR
		local circle = findModel("QueueCircle" .. pt.Players):Clone() -- свой узор на каждое число игроков (Л2)
		circle.Name = string.format("Portal%d_P%d", i, pt.Players)
		circle:SetAttribute("Players", pt.Players)
		circle:PivotTo(CFrame.lookAt(pos, pos - dir))
		circle.Parent = root
		-- Л5: кольцо зажжённых свечей вокруг круга, как у ритуального круга (вместо одной группы сбоку)
		local ring = Config.Lighting.CandleRing
		for j = 0, ring.Count - 1 do
			local ang = math.rad(ring.AngleOffset + j * 360 / ring.Count)
			local gp = pos + (dir * math.cos(ang) + tangent * math.sin(ang)) * ring.Radius
			local group = findModel(candleModels[j % #candleModels + 1]):Clone()
			group.Name = string.format("RingCandles%d_%d", i, j + 1)
			group:ScaleTo(ring.Scale)
			group:PivotTo(CFrame.new(gp) * CFrame.Angles(0, ang * 2.3, 0))
			for _, part in group:GetDescendants() do
				if part:IsA("BasePart") then
					part.CanCollide = false -- через свечи можно пройти в круг
				end
			end
			lightCandleWicks(group, ring.Wicks, ring.Scale)
			if j % ring.LightEvery == 0 then
				local light = Instance.new("PointLight")
				light.Name = "CandleLight"
				light.Color = rgb(candleCfg.Color)
				light.Brightness = ring.Brightness
				light.Range = ring.Range
				light.Shadows = false
				light.Parent = attachmentAt(group.PrimaryPart :: BasePart, "LightAttachment", gp + Vector3.new(0, ring.LightHeight, 0))
			end
			group.Parent = root
		end
		-- ниша и статуя в ней, лицом в зал, свечи у подножия
		local pIn, out = cutAt(pt.Segment, c.Niche.Width, c.Niche.RectHeight)
		local nicheStatue = findModel("Statue"):Clone()
		nicheStatue.Name = "NicheStatue" .. i
		scaleToHeight(nicheStatue, c.NicheStatueHeight)
		local sPos = pIn + out * (c.Niche.Depth / 2)
		nicheStatue:PivotTo(CFrame.lookAt(sPos, sPos - out))
		nicheStatue.Parent = root
		placeCandles(
			nextCandles(),
			pIn - out * c.NicheCandleOut + tangent * c.NicheCandleSide,
			string.format("NicheCandles%d", i)
		)
	end

	-- ворота в башню за спавном (вариант A): в глубоком арочном проёме, утоплены в толщу стены
	local gateCfg = c.Gate
	local gateAngle = step * gateCfg.Segment
	do
		local pIn, out = cutAt(gateCfg.Segment, gateCfg.NicheWidth, gateCfg.NicheRectHeight, gateCfg.Depth, gateCfg.Extra)
		local gate = findModel(gateCfg.Model):Clone()
		scaleToHeight(gate, gateCfg.Height)
		local leaves = gate:FindFirstChild(gateCfg.Leaves.Part, true)
		if leaves and leaves:IsA("BasePart") then
			leaves.Material = (Enum.Material :: any)[gateCfg.Leaves.Material]
			leaves.MaterialVariant = ""
			leaves.Color = rgb(gateCfg.Leaves.Color)
		end
		local _, gsize = gate:GetBoundingBox()
		-- опора ворот внизу по центру, лицом по -Z (LookVector): ставим лицом в зал, задом к задней стенке проёма
		local back = pIn + out * (gateCfg.Depth - gateCfg.BackGap - gsize.Z / 2)
		gate:PivotTo(CFrame.lookAt(back, back - out))
		gate.Parent = root
		local tangent = out:Cross(Vector3.yAxis).Unit
		for _, sgn in { -1, 1 } do
			local mount = pIn + tangent * sgn * (gateCfg.NicheWidth / 2 + gateCfg.TorchOut) + Vector3.new(0, gateCfg.TorchHeight, 0)
			newTorch(root, "GateTorch" .. (sgn > 0 and "R" or "L"), mount, -out, 1, false)
		end
		local fill = Instance.new("Part")
		fill.Name = "GateFill"
		fill.Anchored = true
		fill.CanCollide = false
		fill.CanQuery = false
		fill.CanTouch = false
		fill.CastShadow = false
		fill.Transparency = 1
		fill.Size = Vector3.new(0.2, 0.2, 0.2)
		fill.Position = pIn - out * gateCfg.Fill.Out + Vector3.new(0, gateCfg.Fill.Height, 0)
		local light = Instance.new("PointLight")
		light.Color = rgb(Config.Lighting.Torch.Color)
		light.Brightness = gateCfg.Fill.Brightness
		light.Range = gateCfg.Fill.Range
		light.Shadows = false
		light.Parent = fill
		fill.Parent = root
	end

	-- ниши магазина и лидерборда по бокам от двери: шире, свои факелы, табличка над аркой
	local signCfg = c.Sign
	local function sideNiche(spec: any, fill: (Vector3, Vector3) -> ())
		local pIn, out = cutAt(spec.Segment, spec.Width, spec.RectHeight)
		local tangent = out:Cross(Vector3.yAxis).Unit
		fill(pIn, out)
		for _, sgn in { -1, 1 } do
			local mount = pIn + tangent * sgn * (spec.Width / 2 + c.SideNicheTorchOut) + Vector3.new(0, c.SideNicheTorchHeight, 0)
			newTorch(root, spec.Sign .. "Torch" .. (sgn > 0 and "R" or "L"), mount, -out, 1, false)
		end
		local top = spec.RectHeight + spec.Width / 2
		local sign = Instance.new("Part")
		sign.Name = "Sign_" .. spec.Sign
		sign.Anchored = true
		sign.Size = Vector3.new(signCfg.Width, signCfg.Height, 0.2)
		local sp = pIn - out * 0.1 + Vector3.new(0, top + signCfg.Above, 0)
		sign.CFrame = CFrame.lookAt(sp, sp - out)
		sign.Material = Enum.Material.Wood
		sign.Color = rgb(c.ShopTable.Color)
		sign.Parent = root
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.LightInfluence = 0
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = signCfg.PixelsPerStud
		gui.Parent = sign
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Text = spec.Sign
		label.TextScaled = true
		label.Font = Enum.Font.Garamond
		label.TextColor3 = rgb(signCfg.TextColor)
		label.Parent = gui
	end
	sideNiche(c.Shop, function(pIn, out)
		local t = Instance.new("Part")
		t.Name = "ShopTable"
		t.Anchored = true
		t.Size = Vector3.new(c.ShopTable.Size[1], c.ShopTable.Size[2], c.ShopTable.Size[3])
		local tp = pIn + out * (c.Niche.Depth / 2) + Vector3.new(0, c.ShopTable.Size[2] / 2, 0)
		t.CFrame = CFrame.lookAt(tp, tp - out)
		t.Material = Enum.Material.Wood
		t.Color = rgb(c.ShopTable.Color)
		t.Parent = root
	end)
	sideNiche(c.Leaderboard, function(pIn, out)
		local b = Instance.new("Part")
		b.Name = "LeaderBoard"
		b.Anchored = true
		b.Size = Vector3.new(c.LeaderBoard.Size[1], c.LeaderBoard.Size[2], c.LeaderBoard.Size[3])
		local bp = pIn + out * (c.Niche.Depth - c.LeaderBoard.Size[3] / 2) + Vector3.new(0, c.LeaderBoard.Height, 0)
		b.CFrame = CFrame.lookAt(bp, bp - out)
		b.Material = Enum.Material.Slate
		b.Color = rgb(c.LeaderBoard.Color)
		b.Parent = root
	end)

	-- лужи, капли, туман вверху
	local decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = root
	for i, pd in c.Puddles do
		LobbyDecor.Puddle(decor, Vector3.new(center.X + pd[1], floorTop, center.Z + pd[2]), pd[3], i)
	end
	for _, dr in c.Drops do
		LobbyDecor.Drops(decor, Vector3.new(center.X + dr[1], floorTop, center.Z + dr[2]), c.DropHeight)
		if #c.Puddles > 0 then -- рябь только на воде
			LobbyDecor.Ripples(decor, Vector3.new(center.X + dr[1], floorTop, center.Z + dr[2]))
		end
	end

	-- колонны в центре, на каждой 2 факела (А28): к спавну (-Z) и к стене (от центра зала)
	local columns = {}
	local torchCfg = Config.Lighting.Torch
	local colShadows = asSet(torchCfg.ShadowsOnColumns)
	local toSpawn = Vector3.new(0, 0, -1)
	for i, ang in c.ColumnAngles do
		local outward = dirAt(math.rad(ang))
		local pos = Vector3.new(center.X, floorTop, center.Z) + outward * c.ColumnRadius
		local column = findModel("Column"):Clone()
		column.Name = "Column" .. i
		scaleToHeight(column, c.ColumnHeight)
		column:PivotTo(CFrame.new(pos))
		column.Parent = root
		columns[i] = pos
		local y = floorTop + c.ColumnTorchHeight
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { column }
		for j, dir in { toSpawn, outward } do
			local n = 2 * (i - 1) + j -- номер факела колонн: 2i-1 к спавну, 2i к стене
			-- точная поверхность колонны: луч снаружи к оси колонны
			local from = Vector3.new(pos.X, y, pos.Z) + dir * c.ColumnRadius
			local hit = workspace:Raycast(from, -dir * c.ColumnRadius, params)
			local mount = hit and hit.Position or Vector3.new(pos.X, y, pos.Z) + dir
			local colTorch = newTorch(root, "ColumnTorch" .. n, mount, dir, c.ColumnFires[n], colShadows[n] == true, torchCfg.ColumnRange)
			local colLight = colTorch:FindFirstChild("TorchLight", true) :: PointLight?
			if colLight then
				colLight.Brightness = torchCfg.ColumnBrightness
				colLight:SetAttribute("Base", torchCfg.ColumnBrightness)
			end
		end
	end

	-- факелы на стенах по всему кругу через равные промежутки, огонь по очереди
	local wallShadows = asSet(Config.Lighting.Torch.ShadowsOnWall)
	local count = math.max(1, math.round(2 * math.pi * R / c.WallTorchStep))
	for i = 1, count do
		local a = (i - 0.5) * 2 * math.pi / count
		-- в проёме ворот и рядом с ним настенный факел не ставим (там свои факелы по бокам проёма)
		local da = math.abs((a - gateAngle + math.pi) % (2 * math.pi) - math.pi)
		local skip = da * R < c.Gate.NicheWidth / 2 + c.Gate.TorchOut + c.Gate.TorchMargin
			or not LobbyStair.TorchFree(a, c.TorchHeight) -- Л3: и там, где проходит лестница
		local mount, normal = wallPoint(a, floorTop + c.TorchHeight)
		local fire = c.WallTorchFires[(i - 1) % #c.WallTorchFires + 1]
		if not skip then
			newTorch(root, string.format("WallTorch%02d", i), mount, normal, fire, wallShadows[i] == true, nil, nil, true)
		end
	end

	-- Л3: бесконечная лестница по стене (справа от ворот вверх), свои факелы над площадками
	LobbyStair.Build(root, center, floorTop, wallPoint, newTorch)
	-- Л9: высота башни: кольца огней, карнизы, бойницы, дымка и луна вверху
	LobbyTower.Build(root, center, floorTop, wallPoint, newTorch)

	-- свечи: у статуи и у колонн; один тёплый свет на группу, огонёк на каждом фитиле
	for i, g in c.CandleGroups do
		local group = findModel(g.Model):Clone()
		group.Name = string.format("Candles%02d_%s", i, g.Model)
		local pos
		if g.Place == "statue" then
			pos = statuePos + Vector3.new(g.Offset[1], g.Offset[2], g.Offset[3])
		elseif g.Place == "column" then
			local colPos = columns[g.Index]
			local out = (colPos - Vector3.new(center.X, colPos.Y, center.Z)).Unit
			local turned = CFrame.Angles(0, math.rad(g.Side), 0):VectorToWorldSpace(out)
			pos = colPos + turned * g.Distance
		else
			local wallPos, normal = wallPoint(math.rad(g.Angle), floorTop)
			pos = wallPos + normal * g.Distance
		end
		group:PivotTo(CFrame.new(pos))
		lightCandleWicks(group)
		local light = Instance.new("PointLight")
		light.Name = "CandleLight"
		light.Color = rgb(candleCfg.Color)
		light.Brightness = candleCfg.Brightness
		light.Range = candleCfg.Range
		light.Shadows = candleCfg.Shadows
		light.Parent = attachmentAt(
			group.PrimaryPart :: BasePart,
			"LightAttachment",
			pos + Vector3.new(0, candleCfg.LightHeight, 0)
		)
		group.Parent = root
	end

	-- лунный луч (А27): лампа сверху и чуть ближе к спавну, светит под углом Tilt на грудь статуи.
	-- Видимый луч и пылинки идут по той же оси.
	local moon = Config.Lighting.Moon
	local tilt = math.rad(moon.Tilt)
	local aim = statuePos + Vector3.new(0, moon.AimHeight, 0)
	local drop = moon.Height - moon.AimHeight
	local lampPos = aim + Vector3.new(0, drop, -drop * math.tan(tilt))
	local axis = (aim - lampPos).Unit
	local floorHit = lampPos + axis * (moon.Height / math.cos(tilt)) -- где ось луча упирается в пол
	-- деталь, у которой нижняя грань (откуда светит SpotLight) смотрит вдоль оси
	local function alongAxis(at: Vector3): CFrame
		return CFrame.lookAt(at, at + axis) * CFrame.Angles(math.rad(90), 0, 0)
	end
	local lamp = Instance.new("Part")
	lamp.Name = "MoonLamp"
	lamp.Anchored = true
	lamp.CanCollide = false
	lamp.CanQuery = false
	lamp.CanTouch = false
	lamp.Transparency = 1
	lamp.Size = Vector3.new(1, 1, 1)
	lamp.CFrame = alongAxis(lampPos)
	lamp.Parent = root
	local spot = Instance.new("SpotLight")
	spot.Name = "MoonLight"
	spot.Face = Enum.NormalId.Bottom
	spot.Color = rgb(moon.Color)
	spot.Brightness = moon.Brightness
	spot.Angle = moon.Angle
	spot.Range = moon.Range
	spot.Shadows = moon.Shadows
	spot.Parent = lamp

	local b = Config.Effects.MoonBeam
	local top = attachmentAt(lamp, "BeamTop", lamp.Position)
	local bottom = attachmentAt(lamp, "BeamBottom", floorHit)
	local beam = Instance.new("Beam")
	beam.Name = "MoonBeam"
	beam.Attachment0 = top
	beam.Attachment1 = bottom
	beam.Texture = b.Texture
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.Color = ColorSequence.new(rgb(b.Color))
	beam.LightEmission = b.LightEmission
	beam.LightInfluence = 0
	beam.Width0 = b.WidthTop
	beam.Width1 = b.WidthBottom
	beam.FaceCamera = true -- луч всегда повёрнут к камере, поэтому сбоку не плоский
	beam.Segments = b.Segments
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(b.FadeTopEnd, b.Transparency),
		NumberSequenceKeypoint.new(b.FadeBottomStart, b.Transparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Parent = lamp

	local d = Config.Effects.MoonDust
	local dustBox = Instance.new("Part")
	dustBox.Name = "MoonDust"
	dustBox.Anchored = true
	dustBox.CanCollide = false
	dustBox.CanQuery = false
	dustBox.CanTouch = false
	dustBox.Transparency = 1
	-- объём с пылью вытянут вдоль оси луча между высотами VolumeBottom и VolumeTop
	local function onAxisAt(h: number): Vector3
		return lampPos + axis * ((moon.Height - h) / math.cos(tilt))
	end
	dustBox.Size = Vector3.new(d.VolumeWidth, (d.VolumeTop - d.VolumeBottom) / math.cos(tilt), d.VolumeWidth)
	dustBox.CFrame = alongAxis((onAxisAt(d.VolumeTop) + onAxisAt(d.VolumeBottom)) / 2)
	dustBox.Parent = root
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "Dust"
	dust.Texture = d.Texture
	dust.Shape = Enum.ParticleEmitterShape.Box
	dust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	dust.Size = NumberSequence.new(d.Size)
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(d.FadeIn, d.Transparency),
		NumberSequenceKeypoint.new(d.FadeOut, d.Transparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Lifetime = NumberRange.new(d.LifetimeMin, d.LifetimeMax)
	dust.Rate = d.Rate
	dust.Speed = NumberRange.new(d.SpeedMin, d.SpeedMax)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.RotSpeed = NumberRange.new(-d.RotSpeed, d.RotSpeed)
	dust.LightEmission = d.LightEmission
	dust.Parent = dustBox

	-- точка появления у ближней стены, лицом к центру; невидимая, без ForceField
	local spawnPos = Vector3.new(center.X, floorTop + c.SpawnSize[2] / 2, center.Z - (R - c.SpawnFromWall))
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(c.SpawnSize[1], c.SpawnSize[2], c.SpawnSize[3])
	spawn.CFrame = CFrame.lookAt(spawnPos, Vector3.new(center.X, spawnPos.Y, center.Z))
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Duration = 0 -- без пузыря ForceField вокруг аватара
	spawn.Parent = root

	root.PrimaryPart = floor
	return root
end

return LobbyTestBuilder
