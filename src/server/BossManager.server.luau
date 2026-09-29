local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local CONFIG = {
	ZoneMargin = 22,

	BaseCount = 6,
	RoadClearWidth = 14,
	RoadReach = 95,

	Bosses = {
		{
			Name = "Scarecrow",
			Label = "Пугало",
			Builder = "Scarecrow",
			Zone = "Zone1",
			InnerZone = "Center",
			Count = 1,
			Scale = 1.6,
			Radius = 2.5,
			Height = 3.2,
			WalkSpeed = 9,
			TurnSpeed = 2.4,
			IdleMin = 8,
			IdleMax = 18,
			MoveMin = 25,
			MoveMax = 70,
		},
	},
}

local mapFolder = Workspace:WaitForChild("Map")
local terrain = Workspace.Terrain

local garden = mapFolder:WaitForChild("Garden")
garden:WaitForChild("Grass")
task.wait(0.5)

local bossesFolder = Instance.new("Folder")
bossesFolder.Name = "Bosses"
bossesFolder.Parent = mapFolder

local rng = Random.new()

local function tint(color, amount)
	return Color3.new(
		math.clamp(color.R * (1 + amount), 0, 1),
		math.clamp(color.G * (1 + amount), 0, 1),
		math.clamp(color.B * (1 + amount), 0, 1)
	)
end

local function angleDiff(a, b)
	return (b - a + math.pi) % (math.pi * 2) - math.pi
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = {terrain}

local function groundAt(x, z)
	local res = Workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -500, 0), groundParams)
	if res then
		return res.Position.Y, res.Normal
	end
	return nil, Vector3.yAxis
end

local obstacleParams = RaycastParams.new()
obstacleParams.FilterType = Enum.RaycastFilterType.Include
obstacleParams.FilterDescendantsInstances = {garden}
obstacleParams.RespectCanCollide = true

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include
overlapParams.FilterDescendantsInstances = {garden}
overlapParams.RespectCanCollide = true

local roadDirs = {}
for i = 1, CONFIG.BaseCount do
	local a = math.rad(360 / CONFIG.BaseCount * (i - 1) + 180 / CONFIG.BaseCount)
	roadDirs[i] = {math.cos(a), math.sin(a)}
end

local function nearRoad(x, z, extra, inner)
	local half = CONFIG.RoadClearWidth + extra
	for _, d in ipairs(roadDirs) do
		local along = x * d[1] + z * d[2]
		local lateral = -x * d[2] + z * d[1]
		if along > inner - 20 and along < inner + CONFIG.RoadReach and math.abs(lateral) < half then
			return true
		end
	end
	return false
end

local function segmentMinRadius(a, b)
	local dx, dz = b.X - a.X, b.Z - a.Z
	local len2 = dx * dx + dz * dz
	local t = 0
	if len2 > 0 then
		t = math.clamp(-(a.X * dx + a.Z * dz) / len2, 0, 1)
	end
	local px, pz = a.X + dx * t, a.Z + dz * t
	return math.sqrt(px * px + pz * pz)
end

local BUILDERS = {}

BUILDERS.Scarecrow = function(K)
	local srng = Random.new(31)
	local model = Instance.new("Model")
	model.Name = "Scarecrow"

	local Block, Ball, Cyl = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
	local Fabric = Enum.Material.Fabric
	local Plastic = Enum.Material.SmoothPlastic

	local COL = {
		Shirt = Color3.fromRGB(172, 62, 52),
		ShirtDark = Color3.fromRGB(122, 40, 36),
		Pants = Color3.fromRGB(98, 84, 66),
		Burlap = Color3.fromRGB(200, 170, 112),
		Straw = Color3.fromRGB(236, 205, 118),
		Hat = Color3.fromRGB(108, 80, 50),
		HatBand = Color3.fromRGB(150, 50, 44),
		Boot = Color3.fromRGB(56, 40, 30),
		Rope = Color3.fromRGB(156, 120, 70),
		Patch1 = Color3.fromRGB(72, 104, 140),
		Patch2 = Color3.fromRGB(222, 178, 72),
		Dark = Color3.fromRGB(30, 24, 22),
		Eye = Color3.fromRGB(255, 140, 30),
		Buckle = Color3.fromRGB(200, 170, 60),
	}

	local function S(cf)
		return CFrame.new(cf.Position * K) * (cf - cf.Position)
	end

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(2, 0.4, 2) * K
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.Parent = model
	model.PrimaryPart = root

	local function part(name, shape, size, color, material, collide)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size * K
		p.Color = color
		p.Material = material
		p.CanCollide = collide
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local function joint(p0, p1, c0, c1)
		c1 = c1 or CFrame.new()
		p1.CFrame = p0.CFrame * c0 * c1:Inverse()
		local m = Instance.new("Motor6D")
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = c0
		m.C1 = c1
		m.Parent = p0
		return m
	end

	local function attach(parent, child, cf)
		return joint(parent, child, S(cf))
	end

	local function straws(parent, at, dir, count, len, spread)
		for _ = 1, count do
			local d = (dir + Vector3.new(
				srng:NextNumber(-spread, spread),
				srng:NextNumber(-spread, spread),
				srng:NextNumber(-spread, spread))).Unit
			local l = len * srng:NextNumber(0.7, 1.15)
			local center = at + d * (l / 2)
			local up = (math.abs(d.Y) > 0.95) and Vector3.xAxis or Vector3.yAxis
			local s = part("Straw", Block, Vector3.new(0.14, 0.14, l),
				tint(COL.Straw, srng:NextNumber(-0.12, 0.08)), Fabric, false)
			attach(parent, s, CFrame.lookAt(center, center + d, up))
		end
	end

	local hips = {}
	for i, sx in ipairs({-1, 1}) do
		local leg = part("Leg", Block, Vector3.new(1.0, 2.7, 1.0), COL.Pants, Fabric, true)
		local c0 = S(CFrame.new(sx * 0.75, 2.7, 0))
		hips[i] = {joint = joint(root, leg, c0, S(CFrame.new(0, 1.35, 0))), base = c0, sx = sx}

		local boot = part("Boot", Block, Vector3.new(1.15, 0.7, 1.6), COL.Boot, Enum.Material.Leather, false)
		attach(leg, boot, CFrame.new(0, -1.15, -0.25))
		straws(leg, Vector3.new(0, -1.2, 0.35), Vector3.new(0, -1, 0.7).Unit, 5, 0.9, 0.5)

		if sx > 0 then
			local patch = part("Patch", Block, Vector3.new(0.7, 0.7, 1.06), COL.Patch2, Fabric, false)
			attach(leg, patch, CFrame.new(0, 0.4, 0))
		end
	end

	local torso = part("Torso", Block, Vector3.new(2.6, 2.8, 1.4), COL.Shirt, Fabric, true)
	local torsoBase = S(CFrame.new(0, 4.1, 0))
	local torsoJ = joint(root, torso, torsoBase)

	for _, x in ipairs({-0.8, 0, 0.8}) do
		local st = part("Plaid", Block, Vector3.new(0.22, 2.8, 1.42), COL.ShirtDark, Fabric, false)
		attach(torso, st, CFrame.new(x, 0, 0))
	end
	for _, y in ipairs({0.7, -0.4}) do
		local st = part("Plaid", Block, Vector3.new(2.62, 0.22, 1.43), COL.ShirtDark, Fabric, false)
		attach(torso, st, CFrame.new(0, y, 0))
	end
	local patch1 = part("Patch", Block, Vector3.new(0.9, 0.9, 1.46), COL.Patch1, Fabric, false)
	attach(torso, patch1, CFrame.new(0.55, 0.45, 0))

	local belt = part("Belt", Block, Vector3.new(2.72, 0.4, 1.52), COL.Rope, Fabric, false)
	attach(torso, belt, CFrame.new(0, -1.0, 0))
	local buckle = part("Buckle", Block, Vector3.new(0.5, 0.5, 0.1), COL.Buckle, Enum.Material.Metal, false)
	attach(torso, buckle, CFrame.new(0, -1.0, -0.78))

	straws(torso, Vector3.new(0, 1.35, 0), Vector3.new(0, 1, 0), 8, 1.1, 1.0)

	local head = part("Head", Ball, Vector3.new(2.6, 2.6, 2.6), COL.Burlap, Fabric, true)
	local headBase = S(CFrame.new(0, 2.5, 0))
	local headJ = joint(torso, head, headBase)

	local function onHead(x, y)
		return -math.sqrt(math.max(0.2, 1.69 - x * x - y * y))
	end

	for _, sx in ipairs({-1, 1}) do
		local zs = onHead(sx * 0.5, 0.25)
		local socket = part("EyeSocket", Ball, Vector3.new(0.85, 0.85, 0.85), COL.Dark, Plastic, false)
		attach(head, socket, CFrame.new(sx * 0.5, 0.25, zs + 0.05))
		local eye = part("Eye", Ball, Vector3.new(0.42, 0.42, 0.42), COL.Eye, Enum.Material.Neon, false)
		attach(head, eye, CFrame.new(sx * 0.5, 0.25, zs - 0.25))
	end

	local nose = part("Nose", Block, Vector3.new(0.32, 0.32, 0.5), tint(COL.Burlap, -0.12), Fabric, false)
	attach(head, nose, CFrame.new(0, -0.1, onHead(0, -0.1) - 0.18) * CFrame.Angles(0, 0, math.rad(45)))

	for i = -3, 3 do
		local x = i * 0.28
		local st = part("Stitch", Block, Vector3.new(0.09, 0.55, 0.12), COL.Dark, Plastic, false)
		local tiltZ = (i % 2 == 0) and 0.45 or -0.45
		attach(head, st, CFrame.new(x, -0.55, onHead(x, -0.55) - 0.03) * CFrame.Angles(0, 0, tiltZ))
	end

	local tilt = CFrame.Angles(math.rad(-6), 0, math.rad(9))
	local upAxis = CFrame.Angles(0, 0, math.pi / 2)
	local brim = part("HatBrim", Cyl, Vector3.new(0.25, 4.8, 4.8), COL.Hat, Fabric, false)
	attach(head, brim, CFrame.new(0, 1.1, 0) * tilt * upAxis)
	local crown = part("HatCrown", Cyl, Vector3.new(1.7, 2.8, 2.8), COL.Hat, Fabric, false)
	attach(head, crown, CFrame.new(0, 1.1, 0) * tilt * CFrame.new(0, 1.0, 0) * upAxis)
	local band = part("HatBand", Cyl, Vector3.new(0.35, 2.9, 2.9), COL.HatBand, Fabric, false)
	attach(head, band, CFrame.new(0, 1.1, 0) * tilt * CFrame.new(0, 0.45, 0) * upAxis)

	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		local c, s = math.cos(a), math.sin(a)
		straws(head, Vector3.new(c * 1.05, 0.5, s * 1.05), Vector3.new(c * 0.9, -0.5, s * 0.9).Unit, 1, 1.5, 0.15)
	end

	local arms = {}
	for _, sx in ipairs({-1, 1}) do
		local arm = part("Arm", Block, Vector3.new(0.9, 3.0, 0.9), COL.Shirt, Fabric, false)
		local c0 = S(CFrame.new(sx * 1.5, 1.15, 0) * CFrame.Angles(0, 0, sx * math.rad(72)))
		arms[#arms + 1] = {joint = joint(torso, arm, c0, S(CFrame.new(0, 1.4, 0))), base = c0, sx = sx}

		local stripe = part("Plaid", Block, Vector3.new(0.94, 0.22, 0.94), COL.ShirtDark, Fabric, false)
		attach(arm, stripe, CFrame.new(0, 0.3, 0))
		local cuff = part("Cuff", Block, Vector3.new(1.0, 0.35, 1.0), COL.Rope, Fabric, false)
		attach(arm, cuff, CFrame.new(0, -1.25, 0))
		straws(arm, Vector3.new(0, -1.4, 0), Vector3.new(0, -1, 0), 9, 1.8, 0.75)
	end

	local rig = {
		hips = hips,
		torso = {joint = torsoJ, base = torsoBase},
		head = {joint = headJ, base = headBase},
		arms = arms,
	}
	return model, rig
end

local function poseScarecrow(rig, walk, phase, t, look)
	local sw = math.sin(phase) * walk

	for _, h in ipairs(rig.hips) do
		h.joint.C0 = h.base * CFrame.Angles(sw * h.sx * 0.65, 0, 0)
	end

	rig.torso.joint.C0 = rig.torso.base
		* CFrame.Angles(-0.1 * walk, sw * 0.18, math.sin(t * 0.9) * 0.03)

	rig.head.joint.C0 = rig.head.base
		* CFrame.Angles(math.sin(t * 1.1) * 0.04 + 0.05 * walk, look - sw * 0.12, math.sin(t * 0.7) * 0.04)

	for _, a in ipairs(rig.arms) do
		local idle = math.sin(t * 1.1 + a.sx) * 0.06
		a.joint.C0 = a.base * CFrame.Angles(-sw * a.sx * 0.3 + idle, 0, math.sin(t * 0.8 + a.sx * 2) * 0.05)
	end

	return math.abs(math.sin(phase)) * walk
end

local POSERS = {Scarecrow = poseScarecrow}

local function spawnBoss(def)
	local build = BUILDERS[def.Builder]
	local pose = POSERS[def.Builder]

	local inner = mapFolder:WaitForChild(def.InnerZone).Size.Y / 2
	local outer = mapFolder:WaitForChild(def.Zone).Size.Y / 2
	local minR = inner + CONFIG.ZoneMargin
	local maxR = outer - CONFIG.ZoneMargin

	local K = def.Scale
	local bodyR = def.Radius * K
	local bodyH = def.Height * K

	local function freeSpot(x, z)
		local r = math.sqrt(x * x + z * z)
		if r < minR or r > maxR then return nil end
		if nearRoad(x, z, bodyR, inner) then return nil end
		local gy, n = groundAt(x, z)
		if not gy or n.Y < 0.8 then return nil end
		if #Workspace:GetPartBoundsInRadius(Vector3.new(x, gy + bodyH, z), bodyR, overlapParams) > 0 then
			return nil
		end
		return gy
	end

	local function pathClear(fromX, fromZ, fromY, to)
		local a = Vector3.new(fromX, fromY + bodyH, fromZ)
		local b = Vector3.new(to.X, to.Y + bodyH, to.Z)
		return Workspace:Spherecast(a, bodyR, b - a, obstacleParams) == nil
	end

	local function pickTarget(pos, y)
		for _ = 1, 30 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local dist = rng:NextNumber(def.MoveMin, def.MoveMax)
			local x, z = pos.X + math.cos(ang) * dist, pos.Z + math.sin(ang) * dist
			local gy = freeSpot(x, z)
			if gy then
				local to = Vector3.new(x, gy, z)
				if segmentMinRadius(pos, to) >= minR and pathClear(pos.X, pos.Z, y, to) then
					return to
				end
			end
		end
		return nil
	end

	local start
	for _ = 1, 300 do
		local r = rng:NextNumber(minR + 8, maxR - 8)
		local th = rng:NextNumber(0, math.pi * 2)
		local x, z = math.cos(th) * r, math.sin(th) * r
		local gy = freeSpot(x, z)
		if gy then
			start = Vector3.new(x, gy, z)
			break
		end
	end
	if not start then
		local x = (minR + maxR) / 2
		start = Vector3.new(x, groundAt(x, 0) or 0.5, 0)
		warn("Босс " .. def.Name .. ": не нашлось свободного места, ставлю в запасную точку")
	end

	local model, rig = build(K)
	model.Name = def.Name
	model:SetAttribute("BossType", def.Name)
	model:SetAttribute("Label", def.Label)
	model:SetAttribute("Zone", def.Zone)
	model:SetAttribute("State", "Idle")
	model:SetAttribute("Stunned", false)
	model:SetAttribute("Angry", false)
	model:SetAttribute("Enraged", false)

	local pos = Vector3.new(start.X, 0, start.Z)
	local y = start.Y
	local yaw = rng:NextNumber(0, math.pi * 2)

	local state = "Idle"
	local idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax) * 0.5
	local target = nil
	local walkTime, maxWalk = 0, 0
	local walk, phase, t = 0, 0, 0
	local look, lookTarget, lookTimer = 0, 0, 2
	local teleportSeen = model:GetAttribute("TeleportRequest") or 0

	model:PivotTo(CFrame.new(pos.X, y, pos.Z) * CFrame.Angles(0, yaw, 0))
	model.Parent = bossesFolder

	RunService.Heartbeat:Connect(function(dt)
		dt = math.min(dt, 0.1)
		t += dt
		local moving, turning = false, false

		local reqId = model:GetAttribute("TeleportRequest")
		if reqId and reqId ~= teleportSeen then
			teleportSeen = reqId
			local tx, ty, tz = model:GetAttribute("TeleportX"), model:GetAttribute("TeleportY"), model:GetAttribute("TeleportZ")
			if tx then
				pos = Vector3.new(tx, 0, tz)
				y = ty or y
				state = "Idle"
				idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax)
				model:SetAttribute("State", "Idle")
			end
		end

		if not model:GetAttribute("Stunned") then
			if model:GetAttribute("Angry") and _G.Combat then
				local targetPlayer = _G.Combat.GetChaseTarget(model)
				local hrp = targetPlayer and targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart")
				if hrp then
					local dx, dz = hrp.Position.X - pos.X, hrp.Position.Z - pos.Z
					local dist = math.sqrt(dx * dx + dz * dz)

					if model:GetAttribute("Enraged") then
						local snap = model:GetAttribute("EnrageSnap") or 12
						if dist <= snap then
							model:SetAttribute("Enraged", false)
						end
					end

					local desired = math.atan2(-dx, -dz)
					local diff = angleDiff(yaw, desired)
					local stepTurn = def.TurnSpeed * 1.6 * dt
					yaw += math.clamp(diff, -stepTurn, stepTurn)
					local speed = model:GetAttribute("Enraged") and (model:GetAttribute("EnrageSpeed") or def.WalkSpeed)
						or (model:GetAttribute("ChaseSpeed") or def.WalkSpeed)
					if math.abs(diff) < 0.7 then
						local move = math.min(speed * dt, dist)
						pos += Vector3.new(dx, 0, dz) / math.max(dist, 0.001) * move
						phase += move / (5 * K) * math.pi * 2
						moving = true
					else
						turning = true
						phase += dt * 3
					end
					if dist < _G.Combat.CatchRadius then
						_G.Combat.Caught(model, targetPlayer)
					end
				end
			elseif state == "Idle" then
				idleLeft -= dt
				lookTimer -= dt
				if lookTimer <= 0 then
					lookTarget = (rng:NextNumber() < 0.35) and 0 or rng:NextNumber(-0.9, 0.9)
					lookTimer = rng:NextNumber(2, 5)
				end
				if idleLeft <= 0 then
					local to = pickTarget(pos, y)
					if to then
						target = to
						state = "Walk"
						walkTime = 0
						maxWalk = (to - Vector3.new(pos.X, to.Y, pos.Z)).Magnitude / def.WalkSpeed * 3 + 4
						model:SetAttribute("State", "Walk")
					else
						idleLeft = rng:NextNumber(2, 4)
					end
				end
			else
				lookTarget = 0
				walkTime += dt
				local dx, dz = target.X - pos.X, target.Z - pos.Z
				local dist = math.sqrt(dx * dx + dz * dz)
				if dist < 1.5 or walkTime > maxWalk then
					state = "Idle"
					idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax)
					model:SetAttribute("State", "Idle")
				else
					local desired = math.atan2(-dx, -dz)
					local diff = angleDiff(yaw, desired)
					local stepTurn = def.TurnSpeed * dt
					yaw += math.clamp(diff, -stepTurn, stepTurn)
					if math.abs(diff) < 0.5 then
						local move = math.min(def.WalkSpeed * dt, dist)
						pos += Vector3.new(dx, 0, dz) / dist * move
						phase += move / (5 * K) * math.pi * 2
						moving = true
					else
						turning = true
						phase += dt * 3
					end
				end
			end
		end

		local r = math.sqrt(pos.X * pos.X + pos.Z * pos.Z)
		local isChasing = model:GetAttribute("Angry")
		if isChasing then
			if r > 0 and r < minR then
				pos = Vector3.new(pos.X / r * minR, 0, pos.Z / r * minR)
			end
		else
			if r > 0 and (r < minR or r > maxR) then
				local c = math.clamp(r, minR, maxR)
				pos = Vector3.new(pos.X / r * c, 0, pos.Z / r * c)
			end
		end

		local gy = groundAt(pos.X, pos.Z)
		if gy then
			y += (gy - y) * math.min(1, dt * 12)
		end

		local walkTarget = moving and 1 or (turning and 0.4 or 0)
		walk += (walkTarget - walk) * math.min(1, dt * 6)
		look += (lookTarget - look) * math.min(1, dt * 2.5)

		local bob = pose(rig, walk, phase, t, look)
		model:PivotTo(CFrame.new(pos.X, y + bob * 0.35 * K, pos.Z) * CFrame.Angles(0, yaw, 0))
	end)
end

for _, def in ipairs(CONFIG.Bosses) do
	for _ = 1, def.Count do
		spawnBoss(def)
		task.wait()
	end
end
