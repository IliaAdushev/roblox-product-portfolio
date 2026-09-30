local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local CONFIG = {
	BaseCount = 6,
	FenceInset = 2,
	Segments = 8,

	PostBuried = 0.8,
	BrokenPostChance = 0.15,
	MissingRailChance = 0.15,
	HangingRailChance = 0.20,
	ExtraLooseBoards = 4,

	DirtClumps = 22,
	DirtMounds = true,

	NailScale = 1.4,
	NailsPerEnd = 1,
	NailBentChance = 0.25,
	NailMissingChance = 0.35,
	FloorNailChance = 0.2,
	LooseNails = 4,

	BrightenLighting = false, -- свет теперь настраивает LightingSetup

	FloorColor = Color3.fromRGB(138, 102, 68),
	FloorMaterial = Enum.Material.Ground,
	WoodColor = Color3.fromRGB(176, 132, 88),
	DirtColor = Color3.fromRGB(96, 68, 44),
}

if CONFIG.BrightenLighting then
	Lighting.ClockTime = 14
	Lighting.Ambient = Color3.fromRGB(105, 105, 105)
	Lighting.OutdoorAmbient = Color3.fromRGB(135, 135, 135)
end

local mapFolder = Workspace:WaitForChild("Map")

local function tint(color, shade)
	return Color3.fromRGB(
		math.clamp(color.R * 255 + shade, 0, 255),
		math.clamp(color.G * 255 + shade, 0, 255),
		math.clamp(color.B * 255 + shade, 0, 255)
	)
end

local NAIL_COLORS = {
	Color3.fromRGB(70, 68, 66),
	Color3.fromRGB(104, 88, 76),
	Color3.fromRGB(132, 78, 46),
}

local function buildPen(basePart, seed)
	local rng = Random.new(seed)

	local old = basePart:FindFirstChild("Pen")
	if old then old:Destroy() end

	local pen = Instance.new("Folder")
	pen.Name = "Pen"
	pen.Parent = basePart

	basePart.Color = CONFIG.FloorColor
	basePart.Material = CONFIG.FloorMaterial

	local half = basePart.Size.X / 2 - CONFIG.FenceInset
	local seg = (half * 2) / CONFIG.Segments
	local topY = basePart.Size.Y / 2
	local S = CONFIG.NailScale

	local frames = {}
	for side = 0, 3 do
		frames[side] = basePart.CFrame * CFrame.Angles(0, math.rad(90 * side), 0) * CFrame.new(0, topY, -half)
	end

	local occupied = {}

	-- Метка детали для улучшений дома: "Junk" (мусор на полу, убирает "Прибраться"),
	-- "Fence" (старый кривой забор, его заменяет "Починить забор").
	local currentTag = nil
	local function tag(part)
		if currentTag then
			part:SetAttribute("PenTag", currentTag)
		end
		part:SetAttribute("Collide", part.CanCollide)
	end

	local function sample(a, b, radius, from)
		local pts = {}
		local dist = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
		local n = math.max(1, math.ceil(dist / 1.0))
		for k = math.ceil(from * n), n do
			local p = a:Lerp(b, k / n)
			pts[#pts + 1] = {x = p.X, z = p.Z, r = radius}
		end
		return pts
	end

	local function isFree(pts)
		for _, p in ipairs(pts) do
			for _, o in ipairs(occupied) do
				local dx, dz = p.x - o.x, p.z - o.z
				local rr = p.r + o.r
				if dx * dx + dz * dz < rr * rr then
					return false
				end
			end
		end
		return true
	end

	local function claim(pts)
		for _, p in ipairs(pts) do
			occupied[#occupied + 1] = p
		end
	end

	local function claimPoint(worldPos, r)
		occupied[#occupied + 1] = {x = worldPos.X, z = worldPos.Z, r = r}
	end

	local function localToWorld(lx, lz)
		return basePart.CFrame:PointToWorldSpace(Vector3.new(lx, topY, lz))
	end

	local spawnZ = -(basePart.Size.X / 2 - 10)
	for _, lx in ipairs({-5, 0, 5}) do
		claimPoint(localToWorld(lx, spawnZ), 6.5)
	end
	for _, lx in ipairs({-6, 0, 6}) do
		claimPoint(localToWorld(lx, -half + 1), 3.5)
	end

	if CONFIG.DirtMounds then
		for _, sx in ipairs({-1, 1}) do
			claimPoint(localToWorld(sx * 24, half - 6), 4.5)
		end
	end

	local function makeWood(name, size, cf)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Size = size
		part.CFrame = cf
		part.Color = tint(CONFIG.WoodColor, rng:NextInteger(-14, 14))
		part.Material = Enum.Material.Wood
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = pen
		tag(part)
		return part
	end

	local function nailHead(pos, normal, diameter, color)
		local part = Instance.new("Part")
		part.Name = "NailHead"
		part.Shape = Enum.PartType.Cylinder
		part.Anchored = true
		part.CanCollide = false
		part.Size = Vector3.new(0.14 * S, diameter * S, diameter * S)
		part.CFrame = CFrame.lookAt(pos, pos + normal) * CFrame.Angles(0, math.rad(90), 0)
		part.Color = color
		part.Material = Enum.Material.Metal
		part.Parent = pen
		tag(part)
	end

	local function nailShaft(a, b, color)
		local len = (b - a).Magnitude
		if len < 0.05 then return end
		local dir = (b - a).Unit
		local up = (math.abs(dir.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
		local part = Instance.new("Part")
		part.Name = "NailShaft"
		part.Anchored = true
		part.CanCollide = false
		part.Size = Vector3.new(0.12 * S, 0.12 * S, len)
		part.CFrame = CFrame.lookAt((a + b) / 2, b, up)
		part.Color = color
		part.Material = Enum.Material.Metal
		part.Parent = pen
		tag(part)
	end

	local function addNail(surface, normal, tangent)
		if rng:NextNumber() < CONFIG.NailMissingChance then return end
		local color = NAIL_COLORS[rng:NextInteger(1, #NAIL_COLORS)]

		if rng:NextNumber() < CONFIG.NailBentChance then
			local side = (rng:NextNumber() < 0.5) and 1 or -1
			local p1 = surface + normal * rng:NextNumber(0.35, 0.7) * S
			local bend = (normal * rng:NextNumber(0.2, 0.6) + tangent * side).Unit
			local p2 = p1 + bend * rng:NextNumber(0.5, 0.8) * S
			nailShaft(surface - normal * 0.05, p1, color)
			nailShaft(p1, p2, color)
			nailHead(p2, bend, 0.3, color)
		elseif rng:NextNumber() < 0.3 then
			local lift = 0.3 * S
			nailShaft(surface - normal * 0.05, surface + normal * lift, color)
			nailHead(surface + normal * (lift + 0.07 * S), normal, 0.32, color)
		else
			nailHead(surface + normal * 0.07 * S, normal, 0.32, color)
		end
	end

	local function railBetween(name, a, b, outward, nailA, nailB)
		local len = (b - a).Magnitude
		if len < 0.5 then return end
		local part = makeWood(name, Vector3.new(0.4, 0.9, len), CFrame.lookAt((a + b) / 2, b))

		local dir = (b - a).Unit
		local right = part.CFrame.RightVector
		if right:Dot(outward) < 0 then right = -right end
		local up = part.CFrame.UpVector

		local offsets = (CONFIG.NailsPerEnd <= 1) and {0} or {-0.22, 0.22}
		for _, off in ipairs(offsets) do
			if nailA then
				addNail(a + dir * 0.35 + right * 0.2 + up * off, right, up)
			end
			if nailB then
				addNail(b - dir * 0.35 + right * 0.2 + up * off, right, up)
			end
		end
	end

	local function attachPoint(post, h, frame, zOff)
		return post.pivot:PointToWorldSpace(Vector3.new(0, h, 0))
			+ frame:VectorToWorldSpace(Vector3.new(0, 0, zOff))
	end

	local function floorPoint(frame, x, z)
		return frame:PointToWorldSpace(Vector3.new(x, 0.55, z))
	end

	local function tryFloorBoard(frame, xMin, xMax, zMin, zMax, lenMin, lenMax)
		local prevTag = currentTag
		currentTag = "Junk"
		local ok = false
		for _ = 1, 14 do
			local len = rng:NextNumber(lenMin, lenMax)
			local x = rng:NextNumber(xMin, xMax)
			local z = rng:NextNumber(zMin, zMax)
			local angle = rng:NextNumber(0, 180)
			local dir = Vector3.new(math.sin(math.rad(angle)), 0, math.cos(math.rad(angle)))
			local center = Vector3.new(x, 0, z)
			local a = frame:PointToWorldSpace(center - dir * (len / 2))
			local b = frame:PointToWorldSpace(center + dir * (len / 2))
			local pts = sample(a, b, 0.75, 0)
			if isFree(pts) then
				claim(pts)
				local cf = frame * CFrame.new(x, 0.2, z) * CFrame.Angles(0, math.rad(angle), 0)
				makeWood("FallenBoard", Vector3.new(0.9, 0.4, len), cf)

				if rng:NextNumber() < CONFIG.FloorNailChance then
					for _ = 1, rng:NextInteger(1, 2) do
						local off = rng:NextNumber(-len / 2 + 0.7, len / 2 - 0.7)
						local basePoint = cf:PointToWorldSpace(Vector3.new(rng:NextNumber(-0.25, 0.25), 0.2, off))
						local tilt = Vector3.new(rng:NextNumber(-0.25, 0.25), 1, rng:NextNumber(-0.25, 0.25)).Unit
						local color = NAIL_COLORS[rng:NextInteger(1, #NAIL_COLORS)]
						nailShaft(basePoint - tilt * 0.1, basePoint + tilt * rng:NextNumber(0.5, 0.9) * S, color)
					end
				end
				ok = true
				break
			end
		end
		currentTag = prevTag
		return ok
	end

	local RAIL_HEIGHTS = {1.8, 3.8}
	currentTag = "Fence"
	local posts = {}
	for side = 0, 3 do
		posts[side] = {}
		local frame = frames[side]
		for i = 0, CONFIG.Segments - 1 do
			local x = -half + i * seg
			local isGate = (side == 0 and math.abs(x) < 1)
			if not isGate then
				local height = rng:NextNumber(4.5, 6)
				local lean = 6
				if rng:NextNumber() < CONFIG.BrokenPostChance then
					height = rng:NextNumber(2, 3.2)
					lean = 15
				end
				local pivot = frame
					* CFrame.new(x, 0, 0)
					* CFrame.Angles(
						math.rad(rng:NextNumber(-lean, lean)),
						math.rad(rng:NextNumber(-15, 15)),
						math.rad(rng:NextNumber(-lean, lean)))
				local buried = CONFIG.PostBuried
				makeWood("Post", Vector3.new(1, height + buried, 1),
					pivot * CFrame.new(0, (height - buried) / 2, 0))
				posts[side][i] = {
					pivot = pivot,
					height = height,
					jitter = {rng:NextNumber(-0.15, 0.15), rng:NextNumber(-0.15, 0.15)},
				}
				claimPoint(pivot.Position, 1.2)
			end
		end
	end

	local function getPost(side, i)
		if i >= CONFIG.Segments then
			return posts[(side - 1) % 4][0]
		end
		return posts[side][i]
	end

	for side = 0, 3 do
		for i = 0, CONFIG.Segments - 1 do
			local pa, pb = getPost(side, i), getPost(side, i + 1)
			if pa and pb then
				claim(sample(pa.pivot.Position, pb.pivot.Position, 0.9, 0))
			end
		end
	end

	for side = 0, 3 do
		local frame = frames[side]
		local inward = (side % 2 == 0)
		local zOff = inward and 0.7 or -0.7
		local outward = frame:VectorToWorldSpace(Vector3.new(0, 0, inward and 1 or -1))

		for i = 0, CONFIG.Segments - 1 do
			local pa, pb = getPost(side, i), getPost(side, i + 1)
			if pa and pb then
				local xA = -half + i * seg
				local xB = xA + seg
				local hangingUsed = false

				for idx, railY in ipairs(RAIL_HEIGHTS) do
					local aOk = pa.height >= railY + 0.4
					local bOk = pb.height >= railY + 0.4
					local r = rng:NextNumber()

					local kind
					if aOk and bOk then
						if r < CONFIG.MissingRailChance then
							kind = "fall"
						elseif r < CONFIG.MissingRailChance + CONFIG.HangingRailChance then
							kind = "hang"
						else
							kind = "normal"
						end
					elseif aOk or bOk then
						kind = "hang"
					else
						kind = "fall"
					end

					if kind == "hang" and ((not inward) or hangingUsed) then
						kind = "fall"
					end

					if kind == "normal" then
						local a = attachPoint(pa, railY + pa.jitter[idx], frame, zOff)
						local b = attachPoint(pb, railY + pb.jitter[idx], frame, zOff)
						railBetween("Rail", a, b, outward, true, true)

					elseif kind == "hang" then
						local fromA
						if aOk and bOk then
							fromA = rng:NextNumber() < 0.5
						else
							fromA = aOk
						end
						local post = fromA and pa or pb
						local x0 = fromA and xA or xB
						local dir = fromA and 1 or -1
						local top = attachPoint(post, railY + post.jitter[idx], frame, zOff)

						local placed = false
						for _ = 1, 10 do
							local ground = floorPoint(frame,
								x0 + dir * rng:NextNumber(seg * 0.35, seg * 0.85),
								rng:NextNumber(2.6, 4.5))
							local pts = sample(top, ground, 0.6, 0.5)
							if isFree(pts) then
								claim(pts)
								railBetween("HangingRail", top, ground, outward, true, false)
								hangingUsed = true
								placed = true
								break
							end
						end
						if not placed then
							tryFloorBoard(frame, xA + 1, xB - 1, 2.6, 5.5, 3.5, 6)
						end

					else
						tryFloorBoard(frame, xA + 1, xB - 1, 2.6, 5.5, 3.5, 6)
					end
				end
			end
		end
	end

	currentTag = "Junk"
	for _ = 1, CONFIG.ExtraLooseBoards do
		tryFloorBoard(frames[rng:NextInteger(0, 3)], -half + 6, half - 6, 3, 9, 3, 6)
	end

	local function dirtLump(lx, lz, sx, sy, sz, color)
		local part = Instance.new("Part")
		part.Name = "Dirt"
		part.Anchored = true
		part.CanCollide = false
		part.Size = Vector3.new(sx, sy, sz)
		part.CFrame = basePart.CFrame
			* CFrame.new(lx, topY + sy * 0.25, lz)
			* CFrame.Angles(0, math.rad(rng:NextNumber(0, 180)), 0)
		part.Color = color
		part.Material = Enum.Material.Ground
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = pen
		tag(part)

		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end

	local placedDirt = 0
	local dirtAttempts = 0
	while placedDirt < CONFIG.DirtClumps and dirtAttempts < 250 do
		dirtAttempts += 1
		local lx = rng:NextNumber(-half + 4, half - 4)
		local lz = rng:NextNumber(-half + 4, half - 4)
		local wp = localToWorld(lx, lz)
		local pts = {{x = wp.X, z = wp.Z, r = 2.0}}
		if isFree(pts) then
			claim(pts)
			placedDirt += 1
			local tone = tint(CONFIG.DirtColor, rng:NextInteger(-16, 14))
			dirtLump(lx, lz,
				rng:NextNumber(1.4, 2.6), rng:NextNumber(0.6, 1.1), rng:NextNumber(1.2, 2.2), tone)
			for _ = 1, rng:NextInteger(2, 4) do
				local ang = rng:NextNumber(0, math.pi * 2)
				local dist = rng:NextNumber(0.9, 1.5)
				local s = rng:NextNumber(0.4, 0.9)
				dirtLump(lx + math.cos(ang) * dist, lz + math.sin(ang) * dist,
					s, s * 0.6, s * 0.9, tint(tone, rng:NextInteger(-8, 8)))
			end
		end
	end

	if CONFIG.DirtMounds then
		for _, sx in ipairs({-1, 1}) do
			local cx, cz = sx * 24, half - 6
			dirtLump(cx, cz,
				rng:NextNumber(7, 9), rng:NextNumber(2.2, 3), rng:NextNumber(5, 6.5),
				tint(CONFIG.DirtColor, -6))
			for _ = 1, 3 do
				dirtLump(cx + rng:NextNumber(-4, 4), cz + rng:NextNumber(-3, 3),
					rng:NextNumber(2, 3.5), rng:NextNumber(1, 1.6), rng:NextNumber(2, 3),
					tint(CONFIG.DirtColor, rng:NextInteger(-10, 8)))
			end
		end
	end

	local placedNails = 0
	local nailAttempts = 0
	while placedNails < CONFIG.LooseNails and nailAttempts < 100 do
		nailAttempts += 1
		local lx = rng:NextNumber(-half + 3, half - 3)
		local lz = rng:NextNumber(-half + 3, half - 3)
		local wp = localToWorld(lx, lz)
		local pts = {{x = wp.X, z = wp.Z, r = 0.6}}
		if isFree(pts) then
			claim(pts)
			placedNails += 1
			local color = NAIL_COLORS[rng:NextInteger(1, #NAIL_COLORS)]
			local center = basePart.CFrame
				* CFrame.new(lx, topY + 0.08 * S, lz)
				* CFrame.Angles(0, math.rad(rng:NextNumber(0, 180)), 0)
			local a = center:PointToWorldSpace(Vector3.new(0, 0, -0.5 * S))
			local b = center:PointToWorldSpace(Vector3.new(0, 0, 0.5 * S))
			nailShaft(a, b, color)
			nailHead(b, (b - a).Unit, 0.3, color)
		end
	end
end

for i = 1, CONFIG.BaseCount do
	buildPen(mapFolder:WaitForChild("Base" .. i), 1000 + i)
end
