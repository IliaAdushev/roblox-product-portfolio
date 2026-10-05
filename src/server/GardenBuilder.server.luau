local Shapes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shapes"))
local Workspace = game:GetService("Workspace")

local CONFIG = {
	Seed = 2002,

	ZoneName = "Zone1",
	Inner = 300,
	Outer = 552,
	EdgeMargin = 8,

	BaseCount = 6,
	RoadClearWidth = 14,
	RoadReach = 95,

	HillHeight = 18,
	HillWavelength = 130,
	HillRamp = 100,
	EdgeFlat = 40,

	VeggieCount = 200,
	Weights = {Carrot = 35, Corn = 35, Cabbage = 15, Beet = 15},
	LyingChance = 0.45,
	Scale = 1,

	GrassTufts = 140,

	HayHills = 9,
	GrassHills = 9,
	HillBaseMin = 10,
	HillBaseMax = 18,
	HillHeightMin = 7,
	HillHeightMax = 12,
	StrawPerHill = 40,
	RoundBales = 12,
	Barrels = 5,
	Scarecrows = 4,
}

local S = CONFIG.Scale
local Y = Vector3.yAxis
local PI2 = math.pi * 2
local VOX = 4

local mapFolder = Workspace:WaitForChild("Map")
local zoneDisc = mapFolder:WaitForChild(CONFIG.ZoneName)
local GROUND = zoneDisc.Position.Y + zoneDisc.Size.X / 2
local terrain = Workspace.Terrain

zoneDisc.Transparency = 1
zoneDisc.CanCollide = false

local rng = Random.new(CONFIG.Seed)

local garden = Instance.new("Folder")
garden.Name = "Garden"
garden.Parent = mapFolder

local decor = Instance.new("Folder")
decor.Name = "Decor"
decor.Parent = garden

local COL = {
	Carrot = Color3.fromRGB(237, 122, 38),
	Leaf = Color3.fromRGB(72, 146, 58),
	Kernel = Color3.fromRGB(240, 198, 58),
	Husk = Color3.fromRGB(128, 168, 76),
	Cabbage = Color3.fromRGB(150, 198, 112),
	CabbageOuter = Color3.fromRGB(96, 158, 78),
	Beet = Color3.fromRGB(118, 30, 74),
	BeetStem = Color3.fromRGB(160, 44, 66),
	BeetLeaf = Color3.fromRGB(92, 146, 64),
	Grass = Color3.fromRGB(98, 170, 72),
	Hay = Color3.fromRGB(222, 186, 96),
	Straw = Color3.fromRGB(236, 205, 118),
	GrassHill = Color3.fromRGB(84, 150, 62),
	Wood = Color3.fromRGB(122, 88, 56),
	Metal = Color3.fromRGB(64, 64, 70),
	Twine = Color3.fromRGB(150, 112, 62),
	Shirt = Color3.fromRGB(172, 62, 52),
	Burlap = Color3.fromRGB(200, 170, 112),
	HatColor = Color3.fromRGB(96, 70, 44),
}

terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(102, 72, 48))
terrain:SetMaterialColor(Enum.Material.Mud, Color3.fromRGB(72, 50, 36))
terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(96, 150, 64))

local function smoothstep(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function tint(color, amount)
	return Color3.new(
		math.clamp(color.R * (1 + amount), 0, 1),
		math.clamp(color.G * (1 + amount), 0, 1),
		math.clamp(color.B * (1 + amount), 0, 1)
	)
end

local function newPart(parent, name, shape, size, cf, color, material, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide
	Shapes.Apply(p, shape, size)
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function blob(parent, name, size, cf, color, material, collide)
	local p = newPart(parent, name, Enum.PartType.Block, size, cf, color, material, collide)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function frameAt(a, b)
	local dir = (b - a).Unit
	local up = (math.abs(dir.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
	return CFrame.lookAt(a, b, up)
end

local function rod(parent, name, a, b, diameter, color, material, collide)
	local len = (b - a).Magnitude
	if len < 0.05 then return end
	local cf = frameAt(a, b) * CFrame.new(0, 0, -len / 2) * CFrame.Angles(0, math.rad(90), 0)
	return newPart(parent, name, Enum.PartType.Cylinder, Vector3.new(len, diameter, diameter), cf, color, material, collide)
end

local function blade(parent, from, dir, length, width, color)
	local roll = rng:NextNumber(-0.7, 0.7)
	local p1 = from + dir * (length * 0.55)
	local dir2 = Vector3.new(dir.X, dir.Y - 0.9, dir.Z).Unit
	local p2 = p1 + dir2 * (length * 0.45)

	local function seg(a, b, w)
		local d = b - a
		local mid = (a + b) / 2
		local up = (math.abs(d.Unit.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
		local cf = CFrame.lookAt(mid, mid + d, up) * CFrame.Angles(0, 0, roll)
		blob(parent, "Leaf", Vector3.new(w, 0.4, d.Magnitude + w * 0.5), cf, color, Enum.Material.Grass, false)
	end

	seg(from, p1, width)
	seg(p1, p2, width * 0.7)
end

local function crownLeaves(parent, origin, count, stemMin, stemMax, bladeMin, bladeMax, bladeW, stemColor, bladeColor)
	for _ = 1, count do
		local ang = rng:NextNumber(0, PI2)
		local spread = rng:NextNumber(0.3, 1.0)
		local dir = Vector3.new(math.cos(ang) * spread, 1, math.sin(ang) * spread).Unit
		local tip = origin + dir * (rng:NextNumber(stemMin, stemMax) * S)
		rod(parent, "Stem", origin, tip, 0.5 * S, stemColor, Enum.Material.Grass, false)
		blade(parent, tip, dir, rng:NextNumber(bladeMin, bladeMax) * S, bladeW * S * rng:NextNumber(0.8, 1.2), bladeColor)
	end
end

local roadDirs = {}
for i = 1, CONFIG.BaseCount do
	local a = math.rad(360 / CONFIG.BaseCount * (i - 1) + 180 / CONFIG.BaseCount)
	roadDirs[i] = {math.cos(a), math.sin(a)}
end

local function nearRoad(x, z, extra)
	local half = CONFIG.RoadClearWidth + (extra or 0)
	for _, d in ipairs(roadDirs) do
		local along = x * d[1] + z * d[2]
		local lateral = -x * d[2] + z * d[1]
		if along > CONFIG.Inner - 20 and along < CONFIG.Inner + CONFIG.RoadReach and math.abs(lateral) < half then
			return true
		end
	end
	return false
end

local OFF = CONFIG.Seed * 0.1371 + 0.5
local FREQ = 1 / CONFIG.HillWavelength
local AMP = CONFIG.HillHeight

local function heightAt(x, z)
	local r = math.sqrt(x * x + z * z)
	local fade = smoothstep((r - CONFIG.Inner) / CONFIG.HillRamp)
		* (1 - smoothstep((r - (CONFIG.Outer - CONFIG.EdgeFlat)) / CONFIG.EdgeFlat))

	local w = math.noise(x * FREQ * 0.5 + OFF, z * FREQ * 0.5 + OFF * 1.7, 7.3) * 0.7
	local px, pz = x * FREQ + w, z * FREQ - w
	local n1 = math.noise(px + OFF, pz + OFF * 1.7, 1.3)
	local n2 = math.noise(px * 2.3 + OFF, pz * 2.3 + OFF * 1.7, 4.1)
	local n3 = math.noise(px * 5.1 + OFF, pz * 5.1 + OFF * 1.7, 9.7)
	local v = (n1 + 0.45 * n2 + 0.18 * n3) * 1.6 + 0.2
	local h = math.clamp(v, -1.1, 1.5) * AMP

	if fade <= 0 then return 0, n2 end

	local road = 0
	for _, d in ipairs(roadDirs) do
		local along = x * d[1] + z * d[2]
		if along > CONFIG.Inner - 20 then
			local lateral = -x * d[2] + z * d[1]
			local infl = (1 - smoothstep((math.abs(lateral) - CONFIG.RoadClearWidth) / 14))
				* (1 - smoothstep((along - (CONFIG.Inner + CONFIG.RoadReach - 30)) / 30))
			if infl > road then road = infl end
		end
	end

	return h * fade * (1 - road), n2
end

local bottomY = math.floor((GROUND - AMP * 1.1 - 12) / VOX) * VOX
local topY = math.ceil((GROUND + AMP * 1.5 + 4) / VOX) * VOX
local NY = (topY - bottomY) / VOX
local CH = 32

do
	local half = math.ceil(CONFIG.Outer / (VOX * CH))
	for cx = -half, half - 1 do
		for cz = -half, half - 1 do
			local minX, minZ = cx * CH * VOX, cz * CH * VOX
			local mx, mz = minX + CH * VOX / 2, minZ + CH * VOX / 2
			local d = math.sqrt(mx * mx + mz * mz)

			if d + 91 >= CONFIG.Inner - 6 and d - 91 <= CONFIG.Outer then
				local materials, occupancy = {}, {}
				for ix = 1, CH do
					materials[ix], occupancy[ix] = {}, {}
					for iy = 1, NY do
						materials[ix][iy], occupancy[ix][iy] = {}, {}
					end
				end

				for ix = 1, CH do
					local wx = minX + (ix - 0.5) * VOX
					for iz = 1, CH do
						local wz = minZ + (iz - 0.5) * VOX
						local r = math.sqrt(wx * wx + wz * wz)
						local inRing = r >= CONFIG.Inner - 6 and r <= CONFIG.Outer

						local h, n2 = 0, 0
						local mat = Enum.Material.Ground
						if inRing then
							h, n2 = heightAt(wx, wz)
							if h < -AMP * 0.35 then
								mat = Enum.Material.Mud
							elseif n2 > 0.07 then
								mat = Enum.Material.Grass
							end
						end

						for iy = 1, NY do
							local yc = bottomY + (iy - 0.5) * VOX
							local occ = 0
							if inRing then
								occ = math.clamp((GROUND + h - (yc - VOX / 2)) / VOX, 0, 1)
							end
							occupancy[ix][iy][iz] = occ
							materials[ix][iy][iz] = (occ > 0) and mat or Enum.Material.Air
						end
					end
				end

				terrain:WriteVoxels(
					Region3.new(Vector3.new(minX, bottomY, minZ), Vector3.new(minX + CH * VOX, topY, minZ + CH * VOX)),
					VOX, materials, occupancy)
			end
			task.wait()
		end
	end
end

task.wait(0.2)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = {terrain}

local function groundAt(x, z)
	local res = Workspace:Raycast(Vector3.new(x, GROUND + 200, z), Vector3.new(0, -400, 0), rayParams)
	if res then
		return res.Position.Y, res.Normal
	end
	return GROUND, Y
end

local function lowGround(x, z, rad)
	local y = groundAt(x, z)
	for _, o in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
		local yy = groundAt(x + o[1] * rad, z + o[2] * rad)
		if yy < y then y = yy end
	end
	return y
end

local occupied = {}
local function isFree(x, z, r)
	for _, o in ipairs(occupied) do
		local dx, dz = x - o.x, z - o.z
		local rr = r + o.r
		if dx * dx + dz * dz < rr * rr then
			return false
		end
	end
	return true
end

local function findSpot(radius, minN)
	for _ = 1, 60 do
		local r = rng:NextNumber(CONFIG.Inner + CONFIG.EdgeMargin + radius, CONFIG.Outer - radius - 6)
		local th = rng:NextNumber(0, PI2)
		local x, z = math.cos(th) * r, math.sin(th) * r
		if isFree(x, z, radius) and not nearRoad(x, z, radius) then
			local _, n = groundAt(x, z)
			if n.Y >= minN then
				table.insert(occupied, {x = x, z = z, r = radius})
				return x, z, lowGround(x, z, radius * 0.6)
			end
		end
	end
	return nil
end

local function buildCarrot(model, P, yaw, lying)
	local L = rng:NextNumber(16, 28) * S
	local R = rng:NextNumber(3.0, 4.6) * S
	local tipR = 0.4 * S
	local horiz = Vector3.new(math.cos(yaw), 0, math.sin(yaw))

	local pitch, T
	if lying then
		pitch = math.atan2(R - tipR, L)
		T = P + Y * tipR
	else
		pitch = math.rad(rng:NextNumber(52, 78))
		T = P - Y * (L * math.sin(pitch) * 0.3)
	end
	local axis = horiz * math.cos(pitch) + Y * math.sin(pitch)
	local C = T + axis * L

	local base = tint(COL.Carrot, rng:NextNumber(-0.1, 0.1))
	local N = 9
	for i = 0, N - 1 do
		local t0, t1 = i / N, (i + 1) / N
		local tm = (t0 + t1) / 2
		local r = tipR + (R - tipR) * (tm ^ 0.75)
		local a = T + axis * (L * t0)
		local b = T + axis * (L * t1 + 0.15)
		rod(model, "Body", a, b, r * 2, tint(base, (i % 2 == 0) and 0.05 or -0.05), Enum.Material.SmoothPlastic, true)
	end

	-- Макушка приплюснутая вдоль оси моркови (шаром она похожа на лампочку).
	local d = R * 2.05
	local topCF = CFrame.lookAt(C, C + axis) * CFrame.Angles(-math.pi / 2, 0, 0)
	blob(model, "Top", Vector3.new(d, d * 0.42, d), topCF, tint(base, 0.08), Enum.Material.SmoothPlastic, true)
	-- Поперечные бороздки.
	for i = 1, 5 do
		local t = 0.15 + i * 0.14
		local r = tipR + (R - tipR) * (t ^ 0.75)
		local c = T + axis * (L * t)
		rod(model, "Groove", c - axis * 0.12, c + axis * 0.12, r * 2 + 0.25 * S, tint(base, -0.22), Enum.Material.SmoothPlastic, false)
	end
	crownLeaves(model, C + axis * 0.3, rng:NextInteger(6, 8), 5, 9, 7, 11, 3.0, COL.Leaf, COL.Leaf)
end

local function buildCorn(model, P, yaw, lying)
	local L = rng:NextNumber(12, 20) * S
	local D = rng:NextNumber(4.2, 6.2) * S
	local horiz = Vector3.new(math.cos(yaw), 0, math.sin(yaw))

	local pitch, T
	if lying then
		pitch = math.rad(rng:NextNumber(0, 5))
		T = P + Y * (D / 2)
	else
		pitch = math.rad(rng:NextNumber(50, 80))
		T = P - Y * (L * math.sin(pitch) * 0.22)
	end
	local axis = horiz * math.cos(pitch) + Y * math.sin(pitch)
	local C = T + axis * L
	local huskEnd = T + axis * (L * 0.32)

	rod(model, "Husk", T, huskEnd, D * 1.1, tint(COL.Husk, rng:NextNumber(-0.08, 0.08)), Enum.Material.Grass, true)

	local n = 7
	for i = 0, n - 1 do
		local a = huskEnd + (C - huskEnd) * (i / n)
		local b = huskEnd + (C - huskEnd) * ((i + 1) / n) + axis * 0.1
		rod(model, "Kernels", a, b, D, tint(COL.Kernel, (i % 2 == 0) and 0.06 or -0.06), Enum.Material.SmoothPlastic, true)
	end
	blob(model, "Tip", Vector3.new(D, D, D), CFrame.new(C), tint(COL.Kernel, 0.1), Enum.Material.SmoothPlastic, true)

	for _ = 1, rng:NextInteger(3, 4) do
		local ang = rng:NextNumber(0, PI2)
		local dir = Vector3.new(math.cos(ang), rng:NextNumber(0.35, 0.9), math.sin(ang)).Unit
		blade(model, huskEnd, dir, rng:NextNumber(10, 16) * S, rng:NextNumber(2.4, 3.6) * S, COL.Leaf)
	end
	-- Отогнутые листья обёртки вдоль початка: так кукуруза узнаётся сразу.
	local side = axis:Cross(Vector3.yAxis)
	if side.Magnitude < 0.1 then
		side = Vector3.xAxis
	end
	side = side.Unit
	local up2 = axis:Cross(side).Unit
	for i = 0, 2 do
		local a = i * PI2 / 3 + rng:NextNumber(-0.3, 0.3)
		local out = side * math.cos(a) + up2 * math.sin(a)
		local from = huskEnd - axis * (L * 0.05) + out * (D * 0.45)
		local to = huskEnd + axis * (L * 0.45) + out * (D * 0.75)
		local mid = (from + to) / 2
		blob(model, "HuskLeaf", Vector3.new(D * 0.55, D * 0.12, (to - from).Magnitude), CFrame.lookAt(mid, to),
			tint(COL.Husk, rng:NextNumber(-0.05, 0.1)), Enum.Material.Grass, false)
	end
	-- Кукурузные рыльца на кончике.
	for _ = 1, 5 do
		local dir = (axis + Vector3.new(rng:NextNumber(-0.6, 0.6), rng:NextNumber(-0.2, 0.4), rng:NextNumber(-0.6, 0.6))).Unit
		rod(model, "Silk", C, C + dir * rng:NextNumber(2.5, 4.5) * S, 0.3 * S, Color3.fromRGB(170, 110, 60), Enum.Material.Fabric, false)
	end
end

local function buildCabbage(model, P, yaw)
	local D = rng:NextNumber(8, 13) * S
	local center = P + Y * (D * 0.18)
	blob(model, "Head", Vector3.new(D, D * 0.9, D), CFrame.new(center) * CFrame.Angles(0, yaw, 0),
		tint(COL.Cabbage, rng:NextNumber(-0.06, 0.06)), Enum.Material.Grass, true)

	-- Светлая сердцевина сверху.
	blob(model, "Core", Vector3.new(D * 0.55, D * 0.35, D * 0.55), CFrame.new(center + Y * (D * 0.35)),
		tint(COL.Cabbage, 0.18), Enum.Material.Grass, false)
	for i = 1, 6 do
		local ang = i * (math.pi / 3) + rng:NextNumber(-0.3, 0.3)
		local offset = Vector3.new(math.sin(ang), 0, math.cos(ang)) * (D * 0.3)
			+ Y * (-D * 0.12 + (i % 2) * D * 0.1)
		local cf = CFrame.new(center + offset)
			* CFrame.Angles(0, ang, 0)
			* CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), 0, 0)
		blob(model, "OuterLeaf", Vector3.new(D * 0.9, D * 0.25, D * 0.85), cf,
			tint(COL.CabbageOuter, rng:NextNumber(-0.08, 0.08)), Enum.Material.Grass, true)
	end
end

local function buildBeet(model, P, yaw)
	local D = rng:NextNumber(6, 10) * S
	local center = P + Y * (D * 0.2)
	blob(model, "Root", Vector3.new(D, D * 0.95, D), CFrame.new(center) * CFrame.Angles(0, yaw, 0),
		tint(COL.Beet, rng:NextNumber(-0.1, 0.1)), Enum.Material.SmoothPlastic, true)
	-- Хвостик-корешок снизу: свёкла не просто шар.
	local tailDir = Vector3.new(math.cos(yaw), -0.4, math.sin(yaw)).Unit
	rod(model, "Tail", center - Y * (D * 0.3), center - Y * (D * 0.3) + tailDir * (D * 0.6), D * 0.18, tint(COL.Beet, -0.1),
		Enum.Material.SmoothPlastic, false)
	blob(model, "Shoulder", Vector3.new(D * 0.7, D * 0.3, D * 0.7), CFrame.new(center + Y * (D * 0.38)), tint(COL.Beet, 0.12),
		Enum.Material.SmoothPlastic, false)
	crownLeaves(model, center + Y * (D * 0.45), rng:NextInteger(5, 7), 3, 6, 7, 11, 3.0, COL.BeetStem, COL.BeetLeaf)
end

local function bladeAt(parent, p, dir, h, color)
	local cf = frameAt(p, p + dir) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.new(0, h / 2, 0)
	newPart(parent, "Blade", Enum.PartType.Block, Vector3.new(0.35, h, 0.14), cf, color, Enum.Material.Grass, false)
end

local function tuftAt(parent, p, normal, count, spread)
	for _ = 1, count do
		local dir = (normal + Vector3.new(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 0.3), rng:NextNumber(-0.5, 0.5))).Unit
		local base = p + Vector3.new(rng:NextNumber(-spread, spread), 0, rng:NextNumber(-spread, spread))
		bladeAt(parent, base, dir, rng:NextNumber(2.5, 5.5), tint(COL.Grass, rng:NextNumber(-0.15, 0.15)))
	end
end

local function surfacePoint(c, R, depth)
	local y = rng:NextNumber(depth / R + 0.03, 1)
	local s = math.sqrt(math.max(0, 1 - y * y))
	local ang = rng:NextNumber(0, PI2)
	local dir = Vector3.new(math.cos(ang) * s, y, math.sin(ang) * s)
	return c + dir * R, dir
end

local function domeShape(B, H)
	local R = (B * B + H * H) / (2 * H)
	return R, R - H
end

local function hayHill(x, z, y, B, H)
	local R, depth = domeShape(B, H)
	local c = Vector3.new(x, y - depth, z)
	local model = Instance.new("Model")
	model.Name = "HayHill"
	model.Parent = decor

	newPart(model, "Mound", Enum.PartType.Ball, Vector3.new(R * 2, R * 2, R * 2), CFrame.new(c),
		tint(COL.Hay, rng:NextNumber(-0.06, 0.06)), Enum.Material.Fabric, true)

	for _ = 1, CONFIG.StrawPerHill do
		local p, dir = surfacePoint(c, R, depth)
		local jitter = Vector3.new(rng:NextNumber(-0.5, 0.5), rng:NextNumber(-0.1, 0.4), rng:NextNumber(-0.5, 0.5))
		local tip = p + (dir + jitter).Unit * rng:NextNumber(2.5, 4.5)
		rod(model, "Straw", p - dir * 0.5, tip, 0.22, tint(COL.Straw, rng:NextNumber(-0.12, 0.08)), Enum.Material.Fabric, false)
	end
end

local function grassHill(x, z, y, B, H)
	local R, depth = domeShape(B, H)
	local c = Vector3.new(x, y - depth, z)
	local model = Instance.new("Model")
	model.Name = "GrassHill"
	model.Parent = decor

	newPart(model, "Mound", Enum.PartType.Ball, Vector3.new(R * 2, R * 2, R * 2), CFrame.new(c),
		tint(COL.GrassHill, rng:NextNumber(-0.08, 0.08)), Enum.Material.Grass, true)

	for _ = 1, 8 do
		local p, dir = surfacePoint(c, R, depth)
		tuftAt(model, p, dir, 4, 0.3)
	end
end

local function roundBale(x, z, y)
	local D = rng:NextNumber(6, 8)
	local W = rng:NextNumber(4.5, 6)
	local yaw = rng:NextNumber(0, PI2)
	local upright = rng:NextNumber() < 0.3

	local cf
	if upright then
		cf = CFrame.new(x, y + W / 2 - 0.3, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, math.pi / 2)
	else
		cf = CFrame.new(x, y + D / 2 - 0.3, z) * CFrame.Angles(0, yaw, 0)
	end

	local model = Instance.new("Model")
	model.Name = "RoundBale"
	model.Parent = decor

	newPart(model, "Bale", Enum.PartType.Cylinder, Vector3.new(W, D, D), cf,
		tint(COL.Hay, rng:NextNumber(-0.1, 0.06)), Enum.Material.Fabric, true)
	for _, ox in ipairs({-W * 0.25, W * 0.25}) do
		newPart(model, "Twine", Enum.PartType.Cylinder, Vector3.new(0.3, D + 0.2, D + 0.2), cf * CFrame.new(ox, 0, 0),
			COL.Twine, Enum.Material.Fabric, false)
	end
end

local function barrel(x, z, y)
	local yaw = rng:NextNumber(0, PI2)
	local cy = y + 2.3
	local model = Instance.new("Model")
	model.Name = "Barrel"
	model.Parent = decor

	newPart(model, "Body", Enum.PartType.Cylinder, Vector3.new(5.2, 4.4, 4.4),
		CFrame.new(x, cy, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, math.pi / 2),
		tint(COL.Wood, rng:NextNumber(-0.1, 0.1)), Enum.Material.Wood, true)
	for _, oy in ipairs({-1.7, 1.7}) do
		newPart(model, "Ring", Enum.PartType.Cylinder, Vector3.new(0.4, 4.7, 4.7),
			CFrame.new(x, cy + oy, z) * CFrame.Angles(0, 0, math.pi / 2),
			COL.Metal, Enum.Material.Metal, false)
	end
end

local function scarecrow(x, z, y)
	local yaw = rng:NextNumber(0, PI2)
	local base = CFrame.new(x, y - 0.5, z) * CFrame.Angles(0, yaw, 0)
		* CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), 0, math.rad(rng:NextNumber(-8, 8)))
	local model = Instance.new("Model")
	model.Name = "Scarecrow"
	model.Parent = decor

	local wood = tint(COL.Wood, rng:NextNumber(-0.1, 0.1))
	newPart(model, "Post", Enum.PartType.Block, Vector3.new(0.9, 13, 0.9), base * CFrame.new(0, 5.5, 0), wood, Enum.Material.Wood, true)
	newPart(model, "Arms", Enum.PartType.Block, Vector3.new(10, 0.8, 0.8), base * CFrame.new(0, 8.2, 0), wood, Enum.Material.Wood, false)
	newPart(model, "Shirt", Enum.PartType.Block, Vector3.new(3.4, 4.2, 1.8), base * CFrame.new(0, 7.6, 0), COL.Shirt, Enum.Material.Fabric, false)
	newPart(model, "Head", Enum.PartType.Ball, Vector3.new(2.8, 2.8, 2.8), base * CFrame.new(0, 10.9, 0.1), COL.Burlap, Enum.Material.Fabric, false)
	newPart(model, "HatBrim", Enum.PartType.Cylinder, Vector3.new(0.35, 5, 5),
		base * CFrame.new(0, 12, 0) * CFrame.Angles(0, 0, math.pi / 2), COL.HatColor, Enum.Material.Fabric, false)
	newPart(model, "HatCrown", Enum.PartType.Cylinder, Vector3.new(1.8, 2.8, 2.8),
		base * CFrame.new(0, 12.8, 0) * CFrame.Angles(0, 0, math.pi / 2), COL.HatColor, Enum.Material.Fabric, false)

	for _, sx in ipairs({-1, 1}) do
		local hand = base:PointToWorldSpace(Vector3.new(sx * 5, 8.2, 0))
		for _ = 1, 4 do
			local tip = hand + Vector3.new(sx * rng:NextNumber(1, 2.5), rng:NextNumber(-2.5, -0.5), rng:NextNumber(-1, 1))
			rod(model, "Straw", hand, tip, 0.2, tint(COL.Straw, rng:NextNumber(-0.1, 0.06)), Enum.Material.Fabric, false)
		end
	end
end

for _ = 1, CONFIG.HayHills do
	local B = rng:NextNumber(CONFIG.HillBaseMin, CONFIG.HillBaseMax)
	local H = rng:NextNumber(CONFIG.HillHeightMin, CONFIG.HillHeightMax)
	local x, z, y = findSpot(B + 2, 0.85)
	if x then hayHill(x, z, y, B, H) end
	task.wait()
end

for _ = 1, CONFIG.GrassHills do
	local B = rng:NextNumber(CONFIG.HillBaseMin, CONFIG.HillBaseMax)
	local H = rng:NextNumber(CONFIG.HillHeightMin, CONFIG.HillHeightMax)
	local x, z, y = findSpot(B + 2, 0.85)
	if x then grassHill(x, z, y, B, H) end
	task.wait()
end

for i = 1, CONFIG.RoundBales do
	local x, z, y = findSpot(6, 0.9)
	if x then roundBale(x, z, y) end
	if i % 4 == 0 then task.wait() end
end

for _ = 1, CONFIG.Barrels do
	local x, z, y = findSpot(4, 0.9)
	if x then barrel(x, z, y) end
end

for _ = 1, CONFIG.Scarecrows do
	local x, z, y = findSpot(7, 0.9)
	if x then scarecrow(x, z, y) end
	task.wait()
end

local FOOTPRINT = {
	Carrot = {stand = 12, lying = 16},
	Corn = {stand = 10, lying = 12},
	Cabbage = {stand = 9, lying = 9},
	Beet = {stand = 8, lying = 8},
}

local KINDS = {"Carrot", "Corn", "Cabbage", "Beet"}
local function pickKind()
	local total = 0
	for _, k in ipairs(KINDS) do
		total += (CONFIG.Weights[k] or 0)
	end
	if total <= 0 then return nil end
	local roll = rng:NextNumber(0, total)
	for _, k in ipairs(KINDS) do
		roll -= (CONFIG.Weights[k] or 0)
		if roll <= 0 then return k end
	end
	return KINDS[1]
end

local placed, attempts = 0, 0
while placed < CONFIG.VeggieCount and attempts < CONFIG.VeggieCount * 30 do
	attempts += 1
	local kind = pickKind()
	if not kind then break end

	local canLie = (kind == "Carrot" or kind == "Corn")
	local lying = canLie and rng:NextNumber() < CONFIG.LyingChance
	local radius = (lying and FOOTPRINT[kind].lying or FOOTPRINT[kind].stand) * S

	local r = rng:NextNumber(CONFIG.Inner + CONFIG.EdgeMargin + radius * 0.5, CONFIG.Outer - radius - 6)
	local theta = rng:NextNumber(0, PI2)
	local x, z = math.cos(theta) * r, math.sin(theta) * r

	if isFree(x, z, radius) and not nearRoad(x, z, radius * 0.6) then
		local gy, n = groundAt(x, z)
		local okSlope = lying and (n.Y >= 0.93) or (not lying and n.Y >= 0.7)
		if okSlope then
			table.insert(occupied, {x = x, z = z, r = radius})
			placed += 1

			local P = Vector3.new(x, gy, z)
			local yaw = rng:NextNumber(0, PI2)

			local model = Instance.new("Model")
			model.Name = kind
			model.Parent = garden

			if kind == "Carrot" then
				buildCarrot(model, P, yaw, lying)
			elseif kind == "Corn" then
				buildCorn(model, P, yaw, lying)
			elseif kind == "Cabbage" then
				buildCabbage(model, P, yaw)
			else
				buildBeet(model, P, yaw)
			end

			if placed % 20 == 0 then
				task.wait()
			end
		end
	end
end

local grassFolder = Instance.new("Folder")
grassFolder.Name = "Grass"
grassFolder.Parent = garden

local grassPlaced, grassAttempts = 0, 0
while grassPlaced < CONFIG.GrassTufts and grassAttempts < CONFIG.GrassTufts * 10 do
	grassAttempts += 1
	local r = rng:NextNumber(CONFIG.Inner + CONFIG.EdgeMargin, CONFIG.Outer - 10)
	local theta = rng:NextNumber(0, PI2)
	local x, z = math.cos(theta) * r, math.sin(theta) * r

	if isFree(x, z, 2.5) and not nearRoad(x, z, 1) then
		table.insert(occupied, {x = x, z = z, r = 2.5})
		grassPlaced += 1
		tuftAt(grassFolder, Vector3.new(x, groundAt(x, z), z), Y, rng:NextInteger(4, 6), 0.8)
	end
end

-- Ничего не должно висеть в воздухе: опускаем овощи и предметы огорода на землю.
local GroundSnap = require(game:GetService("ReplicatedStorage"):WaitForChild("GroundSnap"))
local snapped = GroundSnap.SnapChildren(garden, { Grass = true, Decor = true }) + GroundSnap.SnapChildren(decor)
print("[GardenBuilder] Опущено на землю предметов:", snapped)
