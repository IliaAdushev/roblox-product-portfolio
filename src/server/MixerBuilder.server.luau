local Shapes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shapes"))
local Workspace = game:GetService("Workspace")

local CONFIG = {
	RemoveMainSpawn = true,
	Lights = true,
	Particles = true,
}

local mapFolder = Workspace:WaitForChild("Map")
mapFolder:WaitForChild("Base6")
local medallion = mapFolder:WaitForChild("PlazaMedallion")

if CONFIG.RemoveMainSpawn then
	local sp = mapFolder:FindFirstChild("MainSpawn")
	if sp then sp:Destroy() end
end

local G = medallion.Position.Y + medallion.Size.X / 2
local D = G + 3.0
local C = Vector3.new(0, D, 0)

local Block, Ball, Cyl = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local Mat = Enum.Material
local PI2 = math.pi * 2

local COPPER = Color3.fromRGB(176, 108, 62)
local BRASS = Color3.fromRGB(198, 160, 72)
local IRON = Color3.fromRGB(58, 60, 66)
local STEEL = Color3.fromRGB(132, 136, 146)
local PATINA = Color3.fromRGB(88, 150, 132)
local GLASS = Color3.fromRGB(196, 232, 224)
local WHITE = Color3.fromRGB(240, 244, 250)
local RED = Color3.fromRGB(200, 50, 45)
local PINK = Color3.fromRGB(255, 90, 160)
local CYAN = Color3.fromRGB(90, 220, 255)
local YELLOW = Color3.fromRGB(255, 220, 70)

local mixer = Instance.new("Model")
mixer.Name = "DnaMixer"

local function part(parent, name, shape, size, cf, color, material, collide, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide or false
	p.CanTouch = false
	Shapes.Apply(p, shape, size)
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function tube(parent, name, base, radius, height, color, material, collide, transparency)
	return part(parent, name, Cyl, Vector3.new(height, radius * 2, radius * 2),
		CFrame.new(base + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		color, material, collide, transparency)
end

local function ball(parent, name, pos, dia, color, material)
	return part(parent, name, Ball, Vector3.new(dia, dia, dia), CFrame.new(pos), color, material, false)
end

local function blob(parent, name, size, cf, color, material, collide)
	local p = part(parent, name, Block, size, cf, color, material, collide)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function rod(parent, name, a, b, dia, color, material, collide)
	local len = (b - a).Magnitude
	if len < 0.05 then return nil end
	local dir = (b - a).Unit
	local up = (math.abs(dir.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
	local cf = CFrame.lookAt(a, b, up) * CFrame.new(0, 0, -len / 2) * CFrame.Angles(0, math.rad(90), 0)
	return part(parent, name, Cyl, Vector3.new(len, dia, dia), cf, color, material, collide)
end

local function at(deg, r, y)
	local a = math.rad(deg)
	return Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
end

local function V(x, y, z)
	return Vector3.new(x, y, z)
end

local function invisible(name, pos, size)
	return part(mixer, name, Block, size, CFrame.new(pos), WHITE, Mat.SmoothPlastic, false, 1)
end

local function addLight(parent, color, range, brightness)
	if not CONFIG.Lights then return end
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = parent
end

local function addBubbles(pos, width, color, rate, speed, size, life)
	if not CONFIG.Particles then return end
	local p = invisible("Bubbles", pos, V(width, 0.2, width))
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = 0.8
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(1, size)})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.7, 0.5), NumberSequenceKeypoint.new(1, 1)})
	pe.Lifetime = NumberRange.new(life * 0.8, life * 1.2)
	pe.Rate = rate
	pe.Speed = NumberRange.new(speed * 0.8, speed * 1.2)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(6, 6)
	pe.Parent = p
end

local function addSmoke(pos, color, rate, size0, size1, speed, life, light)
	if not CONFIG.Particles then return end
	local p = invisible("Smoke", pos, V(1, 0.2, 1))
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = light or 0
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, size0), NumberSequenceKeypoint.new(1, size1)})
	pe.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1)})
	pe.Lifetime = NumberRange.new(life * 0.8, life * 1.2)
	pe.Rate = rate
	pe.Speed = NumberRange.new(speed * 0.8, speed * 1.2)
	pe.RotSpeed = NumberRange.new(-20, 20)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(12, 12)
	pe.Parent = p
end

local function addFire(pos)
	if not CONFIG.Particles then return end
	local p = invisible("Fire", pos, V(1.6, 0.2, 1.6))
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/fire_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 190, 60), Color3.fromRGB(255, 60, 20))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0.3)})
	pe.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1)})
	pe.Lifetime = NumberRange.new(0.5, 0.9)
	pe.Rate = 18
	pe.Speed = NumberRange.new(2, 3)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(10, 10)
	pe.Parent = p
end

local function makeGear(cf, radius, teeth, thick, color, speed)
	local g = Instance.new("Model")
	g.Name = "Gear"
	local disc = part(g, "Disc", Cyl, V(thick, radius * 2, radius * 2), cf, color, Mat.Metal, false)
	g.PrimaryPart = disc
	for k = 0, teeth - 1 do
		local th = k / teeth * PI2
		part(g, "Tooth", Block, V(thick, 0.9, radius * PI2 / teeth * 0.5),
			cf * CFrame.Angles(th, 0, 0) * CFrame.new(0, radius + 0.3, 0), color, Mat.Metal, false)
	end
	part(g, "Hub", Cyl, V(thick + 0.4, radius * 0.6, radius * 0.6), cf, IRON, Mat.Metal, false)
	g:SetAttribute("SpinSpeed", speed)
	g:SetAttribute("SpinAxis", Vector3.new(1, 0, 0))
	g.Parent = mixer
end

local function cable(a, b, sag, segs)
	local prev = a
	for i = 1, segs do
		local t = i / segs
		local p = a:Lerp(b, t) - V(0, sag * 4 * t * (1 - t), 0)
		rod(mixer, "Cable", prev, p, 0.35, Color3.fromRGB(30, 30, 34), Mat.SmoothPlastic, false)
		prev = p
	end
end

tube(mixer, "Plinth1", V(0, G, 0), 22, 1.2, Color3.fromRGB(62, 64, 70), Mat.Concrete, true)
tube(mixer, "Plinth2", V(0, G + 1.2, 0), 19.5, 1.2, Color3.fromRGB(92, 94, 102), Mat.Metal, true)
tube(mixer, "Deck", V(0, G + 2.4, 0), 18, 0.6, Color3.fromRGB(78, 80, 88), Mat.DiamondPlate, true)

for i = 0, 27 do
	local th = (i + 0.5) / 28 * PI2
	local pos = V(math.cos(th) * 20.8, G + 1.28, math.sin(th) * 20.8)
	local tangent = V(-math.sin(th), 0, math.cos(th))
	part(mixer, "Stripe", Block, V(1.8, 0.16, 4.4), CFrame.lookAt(pos, pos + tangent),
		(i % 2 == 0) and Color3.fromRGB(240, 200, 40) or Color3.fromRGB(30, 30, 32), Mat.SmoothPlastic, false)
	local th2 = i / 28 * PI2
	ball(mixer, "Rivet", V(math.cos(th2) * 19.55, G + 1.8, math.sin(th2) * 19.55), 0.8, BRASS, Mat.Metal)
end

tube(mixer, "TankBase", C, 7.5, 2, COPPER, Mat.Metal, true)
tube(mixer, "TankBaseRing", C + V(0, 2, 0), 7.9, 0.5, BRASS, Mat.Metal, false)
tube(mixer, "TankGlass", C + V(0, 2.5, 0), 6, 21, GLASS, Mat.Glass, true, 0.6)
local liquid = tube(mixer, "TankLiquid", C + V(0, 3, 0), 5.5, 17, Color3.fromRGB(90, 255, 130), Mat.Neon, false, 0.3)
addLight(liquid, Color3.fromRGB(90, 255, 130), 45, 1.5)

for _, h in ipairs({5, 10, 15, 20}) do
	tube(mixer, "Band", C + V(0, h, 0), 6.35, 0.7, BRASS, Mat.Metal, false)
end
for i = 0, 5 do
	local th = math.rad(i * 60 + 30)
	part(mixer, "Rib", Block, V(0.7, 21, 0.7),
		CFrame.new(math.cos(th) * 6.15, D + 13, math.sin(th) * 6.15), STEEL, Mat.Metal, false)
end

tube(mixer, "TankCap", C + V(0, 23.5, 0), 7, 2.5, COPPER, Mat.Metal, true)
tube(mixer, "TankCapRing", C + V(0, 26, 0), 6, 0.6, PATINA, Mat.Metal, false)
blob(mixer, "TankDome", V(9, 5, 9), CFrame.new(C + V(0, 27.4, 0)), COPPER, Mat.Metal, false)
rod(mixer, "Mast", C + V(0, 29, 0), C + V(0, 37, 0), 0.9, STEEL, Mat.Metal, false)
local topBall = ball(mixer, "MastBall", C + V(0, 37.4, 0), 2.4, Color3.fromRGB(150, 255, 255), Mat.Neon)
addLight(topBall, CYAN, 40, 2)

addBubbles(C + V(0, 3.5, 0), 8, Color3.fromRGB(150, 255, 170), 22, 4.5, 0.8, 3.2)

do
	local helix = Instance.new("Model")
	helix.Name = "Helix"
	local core = part(helix, "Core", Block, V(0.5, 0.5, 0.5), CFrame.new(C + V(0, 12, 0)), WHITE, Mat.SmoothPlastic, false, 1)
	helix.PrimaryPart = core
	helix:SetAttribute("SpinSpeed", 1.4)
	helix:SetAttribute("SpinAxis", Vector3.new(0, 1, 0))
	local N, H, R = 36, 14, 2.3
	for i = 0, N - 1 do
		local t = i / (N - 1)
		local y = 12 - H / 2 + t * H
		local a = i * 0.55
		local p1 = C + V(math.cos(a) * R, y, math.sin(a) * R)
		local p2 = C + V(-math.cos(a) * R, y, -math.sin(a) * R)
		ball(helix, "StrandA", p1, 1.0, PINK, Mat.Neon)
		ball(helix, "StrandB", p2, 1.0, CYAN, Mat.Neon)
		if i % 2 == 0 then
			rod(helix, "Rung", p1, p2, 0.28, Color3.fromRGB(220, 240, 255), Mat.Neon, false)
		end
	end
	helix.Parent = mixer
end

do
	local orb = Instance.new("Model")
	orb.Name = "Orbiter"
	local center = C + V(0, 33, 0)
	local core = part(orb, "Core", Block, V(0.5, 0.5, 0.5), CFrame.new(center), BRASS, Mat.Metal, false, 1)
	orb.PrimaryPart = core
	orb:SetAttribute("SpinSpeed", 2.2)
	orb:SetAttribute("SpinAxis", Vector3.new(0, 1, 0))
	local cols = {CYAN, PINK, YELLOW}
	local yoff = {-1.2, 0, 1.2}
	for i = 1, 3 do
		local a = (i - 1) * PI2 / 3
		local tip = center + V(math.cos(a) * 6, yoff[i], math.sin(a) * 6)
		rod(orb, "Arm", center, tip, 0.35, STEEL, Mat.Metal, false)
		ball(orb, "Orb", tip, 1.8, cols[i], Mat.Neon)
	end
	orb.Parent = mixer
end

local tankAngles = {90, 210, 330}
local tankColors = {Color3.fromRGB(180, 100, 255), Color3.fromRGB(255, 150, 50), Color3.fromRGB(70, 220, 255)}
for i, deg in ipairs(tankAngles) do
	local p = at(deg, 13.5, D)
	local u = V(p.X, 0, p.Z).Unit

	tube(mixer, "SideBase", p, 3.6, 1.1, COPPER, Mat.Metal, true)
	tube(mixer, "SideBaseRing", p + V(0, 1.1, 0), 3.9, 0.4, BRASS, Mat.Metal, false)
	tube(mixer, "SideGlass", p + V(0, 1.5, 0), 2.8, 12, GLASS, Mat.Glass, true, 0.6)
	tube(mixer, "SideLiquid", p + V(0, 1.9, 0), 2.4, 9.5, tankColors[i], Mat.Neon, false, 0.3)
	tube(mixer, "SideCap", p + V(0, 13.5, 0), 3.3, 1.2, COPPER, Mat.Metal, true)
	blob(mixer, "SideDome", V(4, 2.4, 4), CFrame.new(p + V(0, 15, 0)), PATINA, Mat.Metal, false)
	addBubbles(p + V(0, 2.2, 0), 3.6, tankColors[i], 10, 2.6, 0.5, 3)

	local A = p + V(0, 16, 0)
	local B = p + V(0, 19.5, 0)
	local E = V(u.X * 6.2, D + 19.5, u.Z * 6.2)
	rod(mixer, "PipeUp", A, B, 1.4, BRASS, Mat.Metal, false)
	ball(mixer, "Elbow", B, 2.0, COPPER, Mat.Metal)
	rod(mixer, "PipeAcross", B, E, 1.4, BRASS, Mat.Metal, false)
	rod(mixer, "Flange", V(u.X * 7, D + 19.5, u.Z * 7), V(u.X * 7.6, D + 19.5, u.Z * 7.6), 2.4, COPPER, Mat.Metal, false)
	rod(mixer, "Flange", V(u.X * 10.5, D + 19.5, u.Z * 10.5), V(u.X * 11.1, D + 19.5, u.Z * 11.1), 2.2, COPPER, Mat.Metal, false)

	rod(mixer, "PipeLow", V(u.X * 10, D + 1.4, u.Z * 10), V(u.X * 7.3, D + 1.4, u.Z * 7.3), 1.3, BRASS, Mat.Metal, false)
	local mid = V(u.X * 8.7, D + 1.4, u.Z * 8.7)
	rod(mixer, "ValveStem", mid, mid + V(0, 1.8, 0), 0.3, STEEL, Mat.Metal, false)
	tube(mixer, "ValveWheel", mid + V(0, 3.2 - 1.4, 0), 1.1, 0.3, RED, Mat.SmoothPlastic, false)
	part(mixer, "ValveSpoke", Block, V(2.2, 0.2, 0.25), CFrame.new(mid + V(0, 3.6 - 1.4, 0)), RED, Mat.SmoothPlastic, false)
	part(mixer, "ValveSpoke", Block, V(0.25, 0.2, 2.2), CFrame.new(mid + V(0, 3.6 - 1.4, 0)), RED, Mat.SmoothPlastic, false)
end

local cp = at(30, 13.5, D)
local u2 = V(math.cos(math.rad(30)), 0, math.sin(math.rad(30)))
local t2 = V(-u2.Z, 0, u2.X)

tube(mixer, "Furnace", cp, 3.8, 3.2, Color3.fromRGB(120, 72, 62), Mat.Brick, true)
tube(mixer, "FurnaceRing", cp + V(0, 3.0, 0), 4.1, 0.4, IRON, Mat.Metal, false)

local doorPos = cp + u2 * 3.5 + V(0, 1.4, 0)
local doorCF = CFrame.lookAt(doorPos, doorPos + u2)
part(mixer, "DoorFrame", Block, V(3.4, 2.6, 0.6), doorCF * CFrame.new(0, 0, -0.15), IRON, Mat.Metal, false)
local glow = part(mixer, "DoorGlow", Block, V(2.2, 1.4, 0.3), doorCF * CFrame.new(0, -0.1, -0.5),
	Color3.fromRGB(255, 120, 30), Mat.Neon, false)
addLight(glow, Color3.fromRGB(255, 140, 50), 28, 2)
addFire(cp + u2 * 4.1 + V(0, 0.4, 0))

blob(mixer, "Cauldron", V(8.8, 6, 8.8), CFrame.new(cp + V(0, 5.8, 0)), Color3.fromRGB(50, 50, 56), Mat.Metal, true)
tube(mixer, "CauldronRim", cp + V(0, 8.4, 0), 4.1, 0.7, IRON, Mat.Metal, false)
tube(mixer, "CauldronBrew", cp + V(0, 8.8, 0), 3.5, 0.5, Color3.fromRGB(140, 255, 60), Mat.Neon, false)
ball(mixer, "Handle", cp + t2 * 4.6 + V(0, 7.4, 0), 1.2, IRON, Mat.Metal)
ball(mixer, "Handle", cp - t2 * 4.6 + V(0, 7.4, 0), 1.2, IRON, Mat.Metal)
addBubbles(cp + V(0, 9.4, 0), 5, Color3.fromRGB(150, 255, 90), 14, 1.6, 0.9, 1.4)
addSmoke(cp + V(0, 9.6, 0), Color3.fromRGB(150, 255, 120), 5, 3, 8, 3, 4, 0.3)

rod(mixer, "Spindle", cp + V(0, 9, 0), cp + V(0, 16.2, 0), 0.8, STEEL, Mat.Metal, false)
blob(mixer, "Gearbox", V(2.2, 2, 2.2), CFrame.new(cp + V(0, 16.4, 0)), BRASS, Mat.Metal, false)
do
	local st = Instance.new("Model")
	st.Name = "Stirrer"
	local coreY = D + 9.6
	local core = part(st, "Core", Block, V(0.4, 0.4, 0.4), CFrame.new(cp.X, coreY, cp.Z), IRON, Mat.Metal, false, 1)
	st.PrimaryPart = core
	st:SetAttribute("SpinSpeed", 0.9)
	st:SetAttribute("SpinAxis", Vector3.new(0, 1, 0))
	local topArm = V(cp.X, coreY + 5, cp.Z)
	local outArm = V(cp.X + 1.8, coreY + 5, cp.Z)
	rod(st, "Arm", topArm, outArm, 0.5, IRON, Mat.Metal, false)
	rod(st, "Pole", outArm, V(cp.X + 1.8, coreY - 1.6, cp.Z), 0.5, IRON, Mat.Metal, false)
	part(st, "Paddle", Block, V(1.6, 0.3, 1.2), CFrame.new(cp.X + 1.8, coreY - 1.6, cp.Z), STEEL, Mat.Metal, false)
	st.Parent = mixer
end

local chp = at(55, 16, D)
tube(mixer, "Chimney", chp, 1.4, 22, Color3.fromRGB(110, 70, 62), Mat.Brick, true)
for _, h in ipairs({5, 11, 17}) do
	tube(mixer, "ChimneyBand", chp + V(0, h, 0), 1.65, 0.5, IRON, Mat.Metal, false)
end
tube(mixer, "ChimneyTop", chp + V(0, 22, 0), 2.0, 1.2, IRON, Mat.Metal, false)
do
	local dv = V(chp.X - cp.X, 0, chp.Z - cp.Z).Unit
	rod(mixer, "FluePipe", V(cp.X, D + 2.2, cp.Z) + dv * 3.6, V(chp.X, D + 2.2, chp.Z) - dv * 0.9, 1.7, IRON, Mat.Metal, false)
end
addSmoke(chp + V(0, 23.3, 0), Color3.fromRGB(70, 70, 74), 8, 3, 10, 5, 5, 0)

local cpos = at(270, 13.5, D)
local cb = CFrame.lookAt(cpos, V(0, D, 0))
local function LC(x, y, z) return cb * CFrame.new(x, y, z) end
local function L(x, y, z) return cb:PointToWorldSpace(V(x, y, z)) end

part(mixer, "ConsoleFoot", Block, V(11, 0.8, 6), LC(0, 0.4, 0), IRON, Mat.DiamondPlate, true)
part(mixer, "Console", Block, V(10, 9, 5), LC(0, 4.5, 0), Color3.fromRGB(64, 88, 80), Mat.Metal, true)
part(mixer, "ConsoleTop", Block, V(10.6, 0.6, 5.6), LC(0, 9.3, 0), IRON, Mat.Metal, true)
part(mixer, "Panel", Block, V(8.6, 4.2, 0.3), LC(0, 6.6, -2.6), Color3.fromRGB(40, 44, 46), Mat.Metal, false)

local needleAngles = {-50, 20, 70}
for i, x in ipairs({-2.8, 0, 2.8}) do
	part(mixer, "GaugeRim", Cyl, V(0.4, 2.7, 2.7), LC(x, 7.2, -2.8) * CFrame.Angles(0, math.pi / 2, 0), BRASS, Mat.Metal, false)
	part(mixer, "GaugeFace", Cyl, V(0.3, 2.4, 2.4), LC(x, 7.2, -2.88) * CFrame.Angles(0, math.pi / 2, 0),
		Color3.fromRGB(240, 232, 200), Mat.SmoothPlastic, false)
	part(mixer, "Needle", Block, V(0.14, 1.0, 0.12),
		LC(x, 7.2, -3.05) * CFrame.Angles(0, 0, math.rad(needleAngles[i])) * CFrame.new(0, 0.4, 0),
		RED, Mat.SmoothPlastic, false)
end

local lampColors = {RED, Color3.fromRGB(90, 255, 110), YELLOW, RED, Color3.fromRGB(90, 255, 110)}
for i, x in ipairs({-3.2, -1.6, 0, 1.6, 3.2}) do
	local lamp = ball(mixer, "Lamp", L(x, 5.0, -2.85), 0.8, lampColors[i], Mat.Neon)
	lamp:SetAttribute("BlinkPeriod", 0.6 + 0.25 * i)
	lamp:SetAttribute("BlinkPhase", i * 1.3)
end
for _, x in ipairs({-2, 2}) do
	part(mixer, "Knob", Cyl, V(0.5, 0.9, 0.9), LC(x, 3.6, -2.75) * CFrame.Angles(0, math.pi / 2, 0), STEEL, Mat.Metal, false)
end
for _, x in ipairs({-3, 0, 3}) do
	part(mixer, "Vent", Block, V(1.8, 0.8, 0.3), LC(x, 9.9, -1.6), IRON, Mat.Metal, false)
end
rod(mixer, "Antenna", L(3.5, 9.6, 1.5), L(3.5, 13.5, 1.5), 0.25, STEEL, Mat.Metal, false)
local beacon = ball(mixer, "Beacon", L(3.5, 13.8, 1.5), 0.9, RED, Mat.Neon)
beacon:SetAttribute("BlinkPeriod", 1.2)
beacon:SetAttribute("BlinkPhase", 0)

part(mixer, "LeverBase", Block, V(0.8, 1.8, 1.4), LC(5.3, 6, 0), IRON, Mat.Metal, false)
rod(mixer, "Lever", L(5.7, 5.5, 0), L(6.9, 8.6, 0), 0.4, STEEL, Mat.Metal, false)
ball(mixer, "LeverKnob", L(6.9, 8.6, 0), 1.1, RED, Mat.SmoothPlastic)

part(mixer, "GearPlate", Block, V(0.4, 6.5, 9.5), LC(-5.2, 6.3, 1.25), IRON, Mat.Metal, false)
makeGear(cb * CFrame.new(-5.9, 6.3, -0.9), 2.2, 10, 0.8, BRASS, 1.0)
makeGear(cb * CFrame.new(-5.9, 6.3, 3.4), 1.5, 7, 0.8, COPPER, -1.47)

cable(L(-3, 9.6, 0), C + V(-3.4, 25, -6.0), 3, 8)
cable(L(0, 9.6, 0), C + V(0, 25.5, -6.6), 3.5, 8)
cable(L(3, 9.6, 0), C + V(3.4, 25, -6.0), 3, 8)

local ppos = at(150, 13.5, D)
local pb = CFrame.lookAt(ppos, V(0, D, 0))
part(mixer, "PistonSlab", Block, V(10, 0.8, 4.4), pb * CFrame.new(0, 0.4, 0), IRON, Mat.DiamondPlate, true)
for i, x in ipairs({-3, 0, 3}) do
	local hp = pb:PointToWorldSpace(V(x, 0.8, 0))
	tube(mixer, "PistonHousing", hp, 1.2, 5, COPPER, Mat.Metal, true)
	tube(mixer, "PistonRing", hp + V(0, 4.6, 0), 1.45, 0.5, BRASS, Mat.Metal, false)
	local pm = Instance.new("Model")
	pm.Name = "Piston"
	local core = part(pm, "Core", Block, V(0.4, 0.4, 0.4), CFrame.new(hp + V(0, 3, 0)), STEEL, Mat.Metal, false, 1)
	pm.PrimaryPart = core
	tube(pm, "Rod", hp + V(0, 1.5, 0), 0.6, 7, STEEL, Mat.Metal, false)
	ball(pm, "Cap", hp + V(0, 8.8, 0), 1.8, BRASS, Mat.Metal)
	pm:SetAttribute("BobAmp", 2.2)
	pm:SetAttribute("BobSpeed", 2.4)
	pm:SetAttribute("BobPhase", i * 1.7)
	pm.Parent = mixer
end

for i, deg in ipairs({182, 192}) do
	local bp = at(deg, 16.6, D)
	tube(mixer, "Barrel", bp, 1.3, 3.4, Color3.fromRGB(70, 84, 70), Mat.CorrodedMetal, true)
	tube(mixer, "BarrelBand", bp + V(0, 0.4, 0), 1.38, 0.3, IRON, Mat.Metal, false)
	tube(mixer, "BarrelGlowBand", bp + V(0, 1.5, 0), 1.38, 0.45, Color3.fromRGB(120, 255, 90), Mat.Neon, false)
	tube(mixer, "BarrelBand", bp + V(0, 3.0, 0), 1.38, 0.3, IRON, Mat.Metal, false)
	tube(mixer, "BarrelLid", bp + V(0, 3.4, 0), 1.15, 0.2, STEEL, Mat.Metal, false)
	if i == 2 then
		tube(mixer, "Puddle", at(200, 16.4, D), 2.2, 0.08, Color3.fromRGB(120, 255, 90), Mat.Neon, false, 0.25)
	end
end

mixer.Parent = mapFolder
