-- 3D-иконки для кнопок и окон: маленькие модельки из деталей, отрисованные в ViewportFrame.
-- Так иконки выглядят "объёмными", как в Roblox-симуляторах, и не нужны картинки-ассеты.
-- Icons3D.make(parent, "gift") → ViewportFrame на весь parent.

local Shapes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Shapes"))

local Icons3D = {}

local rgb = Color3.fromRGB

local function P(m: Model, shape: string, sx, sy, sz, px, py, pz, color: Color3, rx: number?, ry: number?, rz: number?, neon: boolean?)
	local p = Instance.new(if shape == "w" then "WedgePart" else "Part") :: BasePart
	p.Anchored = true
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Color = color
	local rot = CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
	if shape == "s" then
		Shapes.Apply(p :: Part, Enum.PartType.Ball, Vector3.new(sx, sy, sz))
	elseif shape == "c" then
		(p :: Part).Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(sy, sx, sz)
		rot = rot * CFrame.Angles(0, 0, math.rad(90))
	else
		p.Size = Vector3.new(sx, sy, sz)
	end
	p.CFrame = CFrame.new(px, py, pz) * rot
	p.Parent = m
	return p
end

local B = {}

B.gift = function(m)
	P(m, "b", 1.6, 1.2, 1.6, 0, 0, 0, rgb(230, 50, 70))
	P(m, "b", 1.75, 0.35, 1.75, 0, 0.7, 0, rgb(245, 70, 90))
	P(m, "b", 0.32, 1.62, 1.78, 0, 0.1, 0, rgb(255, 205, 60))
	P(m, "b", 1.78, 1.62, 0.32, 0, 0.1, 0, rgb(255, 205, 60))
	P(m, "s", 0.7, 0.45, 0.45, -0.35, 1.1, 0, rgb(255, 215, 70), 0, 0, 25)
	P(m, "s", 0.7, 0.45, 0.45, 0.35, 1.1, 0, rgb(255, 215, 70), 0, 0, -25)
end
B.shop = function(m)
	P(m, "b", 1.8, 1.5, 1.1, 0, 0, 0, rgb(250, 150, 50))
	P(m, "b", 1.85, 0.25, 1.15, 0, 0.62, 0, rgb(255, 175, 70))
	P(m, "b", 0.12, 0.7, 0.12, -0.45, 1.1, 0, rgb(120, 70, 40))
	P(m, "b", 0.12, 0.7, 0.12, 0.45, 1.1, 0, rgb(120, 70, 40))
	P(m, "b", 1.02, 0.12, 0.12, 0, 1.45, 0, rgb(120, 70, 40))
	P(m, "c", 0.6, 0.1, 0.6, 0, 0, 0.58, rgb(255, 225, 80), 90)
end
B.book = function(m)
	P(m, "b", 1.5, 1.9, 0.45, 0, 0, 0, rgb(60, 130, 240))
	P(m, "b", 1.38, 1.8, 0.4, 0.1, 0, 0, rgb(245, 245, 235))
	P(m, "b", 1.5, 1.9, 0.08, 0, 0, 0.24, rgb(70, 145, 250))
	P(m, "b", 0.15, 1.92, 0.5, -0.72, 0, 0, rgb(40, 100, 200))
	P(m, "b", 0.5, 0.5, 0.05, 0.15, 0.25, 0.29, rgb(255, 215, 70))
end
B.trophy = function(m)
	P(m, "b", 1.2, 0.3, 1.2, 0, -1, 0, rgb(130, 80, 50))
	P(m, "c", 0.3, 0.6, 0.3, 0, -0.6, 0, rgb(255, 200, 50))
	P(m, "c", 1.4, 1.1, 1.4, 0, 0.2, 0, rgb(255, 205, 50))
	P(m, "c", 1.1, 0.12, 1.1, 0, 0.77, 0, rgb(200, 150, 30))
	P(m, "c", 0.6, 0.15, 0.6, -0.85, 0.3, 0, rgb(255, 205, 50), 0, 0, 90)
	P(m, "c", 0.6, 0.15, 0.6, 0.85, 0.3, 0, rgb(255, 205, 50), 0, 0, 90)
	P(m, "s", 0.3, 0.3, 0.1, 0, 0.25, 0.72, rgb(255, 255, 220))
end
B.upgrade = function(m)
	P(m, "b", 0.7, 1.1, 0.5, 0, -0.45, 0, rgb(80, 210, 90))
	P(m, "w", 0.5, 0.9, 0.85, -0.42, 0.55, 0, rgb(100, 230, 110), 0, 90)
	P(m, "w", 0.5, 0.9, 0.85, 0.42, 0.55, 0, rgb(80, 210, 90), 0, -90)
end
B.boards = function(m)
	P(m, "b", 0.5, 1.6, 0.5, 0, 0, 0, rgb(255, 205, 50))
	P(m, "b", 0.5, 1.1, 0.5, -0.6, -0.25, 0, rgb(200, 200, 215))
	P(m, "b", 0.5, 0.8, 0.5, 0.6, -0.4, 0, rgb(220, 140, 80))
	P(m, "b", 1.9, 0.12, 0.7, 0, -0.85, 0, rgb(110, 90, 160))
	P(m, "s", 0.35, 0.35, 0.15, 0, 1.05, 0, rgb(255, 255, 230), 0, 0, 0, true)
end
B.settings = function(m)
	P(m, "c", 1.5, 0.45, 1.5, 0, 0, 0, rgb(170, 175, 190), 90)
	for i = 0, 7 do
		local a = i * math.pi / 4
		P(m, "b", 0.35, 0.35, 0.42, math.cos(a) * 0.85, math.sin(a) * 0.85, 0, rgb(160, 165, 180), 0, 0, math.deg(a))
	end
	P(m, "c", 0.6, 0.5, 0.6, 0, 0, 0, rgb(90, 95, 110), 90)
end
B.party = function(m)
	for _, d in { { -0.45, rgb(255, 120, 190), 0.1 }, { 0.45, rgb(90, 170, 250), -0.1 } } do
		P(m, "b", 0.75, 0.8, 0.5, d[1], -0.45, d[3], d[2])
		P(m, "b", 0.55, 0.55, 0.55, d[1], 0.3, d[3], rgb(255, 210, 170))
		P(m, "b", 0.58, 0.18, 0.58, d[1], 0.62, d[3], rgb(110, 70, 45))
	end
end
B.pvp = function(m)
	P(m, "b", 0.18, 1.7, 0.08, 0, 0.3, 0, rgb(220, 225, 235), 0, 0, 40)
	P(m, "b", 0.18, 1.7, 0.08, 0, 0.3, 0, rgb(220, 225, 235), 0, 0, -40)
	P(m, "b", 0.6, 0.12, 0.15, -0.55, -0.35, 0.05, rgb(255, 200, 50), 0, 0, 40)
	P(m, "b", 0.6, 0.12, 0.15, 0.55, -0.35, 0.05, rgb(255, 200, 50), 0, 0, -40)
end
B.shield = function(m)
	P(m, "b", 1.3, 1.2, 0.25, 0, 0.2, 0, rgb(80, 150, 240))
	P(m, "w", 1.3, 0.7, 0.25, 0, -0.75, 0, rgb(80, 150, 240), 180, 0, 0)
	P(m, "b", 0.25, 1.4, 0.3, 0, -0.05, 0.02, rgb(255, 210, 60))
end
B.star = function(m)
	for i = 0, 4 do
		local a = i * math.pi * 2 / 5 + math.pi / 2
		P(m, "w", 0.55, 0.9, 0.3, math.cos(a) * 0.45, math.sin(a) * 0.45, 0, rgb(255, 210, 50), 0, 0, math.deg(a) - 90)
	end
	P(m, "c", 0.95, 0.32, 0.95, 0, 0, 0, rgb(255, 220, 70), 90)
end
B.matter = function(m)
	P(m, "b", 0.9, 0.9, 0.9, 0, 0, 0, rgb(180, 120, 255), 45, 45, 0, true)
	P(m, "b", 0.55, 0.55, 0.55, 0, 0, 0, rgb(240, 210, 255), 45, 45, 0, true)
end
B.rocket = function(m)
	P(m, "c", 0.7, 1.6, 0.7, 0, 0, 0, rgb(240, 240, 250))
	P(m, "s", 0.7, 0.9, 0.7, 0, 0.95, 0, rgb(230, 60, 70))
	P(m, "c", 0.35, 0.05, 0.35, 0, 0.3, 0.36, rgb(100, 180, 250), 90)
	P(m, "w", 0.12, 0.5, 0.4, -0.38, -0.65, 0, rgb(230, 60, 70), 0, 90)
	P(m, "w", 0.12, 0.5, 0.4, 0.38, -0.65, 0, rgb(230, 60, 70), 0, -90)
	P(m, "s", 0.45, 0.6, 0.45, 0, -1.05, 0, rgb(255, 170, 50), 0, 0, 0, true)
end
B.collapse = function(m)
	P(m, "s", 1, 1, 1, 0, 0, 0, rgb(20, 15, 30))
	P(m, "c", 2, 0.06, 2, 0, 0, 0, rgb(255, 140, 70), 70, 0, 0, true)
	P(m, "c", 1.5, 0.07, 1.5, 0, 0, 0, rgb(170, 100, 255), 70, 0, 0, true)
end

-- новая модель иконки (без кэша: каждой кнопке своя копия во ViewportFrame)
function Icons3D.has(name: string): boolean
	return B[name] ~= nil
end

function Icons3D.make(parent: GuiObject, name: string, tilt: number?): ViewportFrame?
	local builder = B[name]
	if not builder then
		return nil
	end
	local vf = Instance.new("ViewportFrame")
	vf.BackgroundTransparency = 1
	vf.Size = UDim2.fromScale(1, 1)
	vf.Ambient = rgb(170, 170, 185)
	vf.LightColor = Color3.new(1, 1, 1)
	vf.LightDirection = Vector3.new(-0.6, -1, -0.8)
	local m = Instance.new("Model")
	builder(m)
	m.Parent = vf
	local cf, size = m:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 28
	local r = math.max(size.X, size.Y, size.Z)
	local yaw = math.rad(tilt or 25)
	local dir = Vector3.new(math.sin(yaw), 0.35, math.cos(yaw)).Unit
	cam.CFrame = CFrame.lookAt(cf.Position + dir * r * 2.55, cf.Position)
	cam.Parent = vf
	vf.CurrentCamera = cam
	vf.Parent = parent
	return vf
end

return Icons3D
