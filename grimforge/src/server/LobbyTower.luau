--!strict
-- Высота башни лобби (задача Л9): при взгляде вверх видно, что башня огромная.
--   кольца факелов по стене до самого верха (огонь частицами и светящаяся точка, без PointLight);
--   каменные карнизы-кольца через равные промежутки, их край подсвечен;
--   узкие бойницы с холодным лунным светом и светлыми полосами внутрь башни;
--   вверху холодная серо-синяя дымка, луна над открытым верхом и слабый лунный свет на верх стен.
-- Всё по высоте идёт с шагом Tower.Step (треть телепорта лестницы), а по кругу повторяется через 90°,
-- поэтому на лестнице петля незаметна. Там, где проходит лестница, карнизов, факелов и бойниц нет.
-- Числа: Config.Test.LobbyTest.Tower.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local LobbyStair = require(ServerScriptService:WaitForChild("LobbyStair"))
local SceneKit = require(ServerScriptService:WaitForChild("SceneKit"))

local rgb = SceneKit.rgb

local LobbyTower = {}

type WallPoint = (a: number, y: number) -> (Vector3, Vector3)
type TorchFn = (
	parent: Instance,
	name: string,
	mount: Vector3,
	normal: Vector3,
	fire: number,
	shadows: boolean,
	range: number?,
	lit: boolean?,
	boost: boolean?
) -> Model

local function ghost(p: BasePart, parent: Instance)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
end

-- лестница рядом с высотой от y0 до y1 (над полом) под углом a (радианы)?
local function stairNear(a: number, y0: number, y1: number, below: number, above: number): boolean
	for _, h in LobbyStair.TreadsAt(a) do
		if y1 > h - below and y0 < h + above then
			return true
		end
	end
	return false
end

-- высоты Step-сетки от first до top
local function levels(first: number, top: number, step: number): { number }
	local list = {}
	local y = first
	while y <= top do
		table.insert(list, y)
		y += step
	end
	return list
end

function LobbyTower.Build(root: Instance, center: Vector3, floorTop: number, wallPoint: WallPoint, newTorch: TorchFn)
	local c = Config.Test.LobbyTest
	local t = c.Tower
	local R = c.WallRadius
	local model = Instance.new("Model")
	model.Name = "Tower"
	model.Parent = root
	local function dirAt(a: number): Vector3
		return Vector3.new(math.sin(a), 0, math.cos(a))
	end

	-- кольца факелов: огонь и светящаяся точка, чтобы издали было видно кольцо огней
	local tr, glow = t.TorchRings, t.TorchGlow
	local torches = Instance.new("Folder")
	torches.Name = "TorchRings"
	torches.Parent = model
	for li, y in levels(tr.First, tr.Top, t.Step) do
		for i = 1, tr.Count do
			local a = (i - 0.5) * 2 * math.pi / tr.Count
			if LobbyStair.TorchFree(a, y) then
				local mount, normal = wallPoint(a, floorTop + y)
				local torch = newTorch(torches, string.format("RingTorch%02d_%02d", li, i), mount, normal, (i - 1) % 3 + 1, false, nil, false, true)
				-- дальние факелы дешевле: только язык огня, сияние даёт светящаяся точка
				for _, e in torch:GetDescendants() do
					if e:IsA("ParticleEmitter") and not table.find(tr.KeepEmitters, e.Name) then
						e:Destroy()
					end
				end
				local anchor = torch:FindFirstChild("FlameAnchor", true) :: BasePart?
				if anchor then
					local g = Instance.new("Part")
					g.Name = "Glow"
					g.Shape = Enum.PartType.Ball
					g.Size = Vector3.one * glow.Size
					g.Material = Enum.Material.Neon
					g.Color = rgb(glow.Color)
					g.Transparency = glow.Transparency
					g.CFrame = CFrame.new(anchor.Position)
					ghost(g, torch)
				end
			end
		end
	end

	-- карнизы: каменный выступ по всей стене и светящийся край снизу спереди
	local co = t.Cornice
	local cornices = Instance.new("Folder")
	cornices.Name = "Cornices"
	cornices.Parent = model
	local pieces = math.round(360 / co.PieceDeg)
	local pieceA = 2 * math.pi / pieces
	local rIn = R - co.Out
	for li, y in levels(co.First, co.Top, t.Step) do
		for k = 0, pieces - 1 do
			local a0 = k * pieceA
			local am = a0 + pieceA / 2
			local blocked = false
			for _, a in { a0, am, a0 + pieceA } do
				if stairNear(a, y - co.Height / 2, y + co.Height / 2, co.ClearBelow, co.ClearAbove) then
					blocked = true
					break
				end
			end
			if not blocked then
				local d = dirAt(am)
				local depth = co.Out + co.Embed
				local chord = 2 * (R + co.Embed) * math.sin(pieceA / 2) + co.Overlap
				local pos = Vector3.new(center.X, floorTop + y, center.Z) + d * (R + co.Embed - depth / 2)
				local p = Instance.new("Part")
				p.Name = string.format("Cornice%02d_%02d", li, k + 1)
				p.Size = Vector3.new(chord, co.Height, depth)
				p.CFrame = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
				p.Material = Enum.Material.Slate
				p.MaterialVariant = c.Stair.WallVariant
				p.Color = rgb(c.Stair.WallColor)
				ghost(p, cornices)
				local e = co.Edge
				local innerChord = 2 * rIn * math.sin(pieceA / 2) + co.Overlap
				local ePos = Vector3.new(center.X, floorTop + y - co.Height / 2 + e.Height / 2, center.Z) + d * (rIn + e.Depth / 2 - 0.05)
				local edge = Instance.new("Part")
				edge.Name = "Edge"
				edge.Size = Vector3.new(innerChord, e.Height, e.Depth)
				edge.CFrame = CFrame.lookAt(ePos, Vector3.new(center.X, ePos.Y, center.Z))
				edge.Material = Enum.Material.Neon
				edge.Color = rgb(e.Color)
				edge.Transparency = e.Transparency
				ghost(edge, p)
			end
		end
	end

	-- бойницы: узкая холодная щель в стене и полоса лунного света вниз внутрь башни
	local sl = t.Slits
	local slits = Instance.new("Folder")
	slits.Name = "Slits"
	slits.Parent = model
	for li, y in levels(sl.First, sl.Top, t.Step) do
		for j = 0, sl.PerLevel - 1 do
			local a = math.rad(sl.AngleOffset + (li - 1) * sl.TurnPerLevel + j * 360 / sl.PerLevel)
			if not stairNear(a, y - sl.Height / 2, y + sl.Height / 2, sl.ClearBelow, sl.ClearAbove) then
				local mount, normal = wallPoint(a, floorTop + y)
				local slit = Instance.new("Part")
				slit.Name = string.format("Slit%02d_%d", li, j + 1)
				slit.Size = Vector3.new(sl.Width, sl.Height, 0.3)
				slit.CFrame = CFrame.lookAt(mount + normal * 0.1, mount + normal * 2)
				slit.Material = Enum.Material.Neon
				slit.Color = rgb(sl.Color)
				ghost(slit, slits)
				local sh = sl.Shaft
				local tilt = math.rad(sh.Tilt)
				local dir = (normal * math.cos(tilt) - Vector3.yAxis * math.sin(tilt)).Unit
				local mid = mount + dir * (sh.Length / 2)
				local shaft = Instance.new("Part")
				shaft.Name = "Shaft"
				shaft.Size = Vector3.new(sh.Width, sh.Width, sh.Length)
				shaft.CFrame = CFrame.lookAt(mid, mid + dir)
				shaft.Material = Enum.Material.Neon
				shaft.Color = rgb(sl.Color)
				shaft.Transparency = sh.Transparency
				ghost(shaft, slit)
			end
		end
	end

	-- дымка: прозрачные холодные круги посреди шахты, сверху их видно один сквозь другой
	local hz = t.Haze
	local haze = Instance.new("Folder")
	haze.Name = "Haze"
	haze.Parent = model
	for li, y in levels(hz.First, hz.Top, t.Step) do
		local p = Instance.new("Part")
		p.Name = string.format("Haze%02d", li)
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(hz.Thickness, 2 * hz.Radius, 2 * hz.Radius)
		p.CFrame = CFrame.new(center.X, floorTop + y, center.Z) * CFrame.Angles(0, 0, math.rad(90))
		p.Material = Enum.Material.Neon
		p.Color = rgb(hz.Color)
		p.Transparency = hz.Transparency
		ghost(p, haze)
	end

	-- луна над открытым верхом и мягкое сияние вокруг
	local mo = t.Moon
	local moonPos = Vector3.new(center.X + mo.Offset[1], floorTop + mo.Height, center.Z + mo.Offset[2])
	for i, spec in { { mo.Diameter, 0, "Moon" }, { mo.HaloDiameter, mo.HaloTransparency, "MoonHalo" } } do
		local p = Instance.new("Part")
		p.Name = spec[3] :: string
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(0.5, spec[1] :: number, spec[1] :: number)
		p.CFrame = CFrame.new(moonPos + Vector3.new(0, i, 0)) * CFrame.Angles(0, 0, math.rad(90))
		p.Material = Enum.Material.Neon
		p.Color = rgb(mo.Color)
		p.Transparency = spec[2] :: number
		ghost(p, model)
	end

	-- слабый холодный свет на верх стен (единственные PointLight башни)
	local ml = t.MoonLights
	for i = 1, ml.Count do
		local a = (i - 0.5) * 2 * math.pi / ml.Count
		local holder = Instance.new("Part")
		holder.Name = "MoonLight" .. i
		holder.Size = Vector3.one * 0.2
		holder.Transparency = 1
		holder.Position = Vector3.new(center.X, floorTop + ml.Height, center.Z) + dirAt(a) * ml.Radius
		local light = Instance.new("PointLight")
		light.Color = rgb(ml.Color)
		light.Brightness = ml.Brightness
		light.Range = ml.Range
		light.Shadows = false
		light.Parent = holder
		ghost(holder, model)
	end
	return model
end

return LobbyTower
