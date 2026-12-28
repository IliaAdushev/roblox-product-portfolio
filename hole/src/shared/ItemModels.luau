-- Модели предметов из деталей. Каждая строится в "единичном" размере: ширина ≈ 1, низ на y = 0,
-- длинная сторона вдоль Z. Рендер клонирует шаблон и делает ScaleTo(размер в виде).
-- Стиль: яркий, блочный, SmoothPlastic, без текстур.

local Shapes = require(script.Parent.Shapes)

local ItemModels = {}

local rgb = Color3.fromRGB
local C = {
	white = rgb(250, 250, 250),
	cream = rgb(245, 235, 210),
	black = rgb(30, 30, 35),
	gray = rgb(150, 155, 165),
	dark = rgb(70, 75, 90),
	red = rgb(230, 60, 60),
	orange = rgb(250, 150, 50),
	yellow = rgb(255, 210, 60),
	green = rgb(90, 200, 80),
	leaf = rgb(70, 185, 75),
	lime = rgb(150, 230, 90),
	blue = rgb(70, 140, 235),
	sky = rgb(130, 200, 250),
	purple = rgb(160, 100, 230),
	pink = rgb(255, 140, 190),
	brown = rgb(140, 95, 60),
	wood = rgb(190, 140, 90),
	tan = rgb(225, 190, 130),
	skin = rgb(240, 195, 150),
	glass = rgb(160, 215, 245),
}

type M = Model

-- деталь: shape "b" блок, "s" шар (вытянутый через меш), "c" вертикальный цилиндр, "w" клин
local function P(m: M, shape: string, sx, sy, sz, px, py, pz, color: Color3, ry: number?, rx: number?, rz: number?)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	local rot = CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
	if shape == "s" then
		Shapes.Apply(p, Enum.PartType.Ball, Vector3.new(sx, sy, sz))
	elseif shape == "c" then
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(sy, sx, sz)
		rot = rot * CFrame.Angles(0, 0, math.rad(90))
	elseif shape == "w" then
		local w = Instance.new("WedgePart")
		w.Anchored = true
		w.CanCollide = false
		w.CanQuery = false
		w.CanTouch = false
		w.Material = Enum.Material.SmoothPlastic
		w.Color = color
		w.Size = Vector3.new(sx, sy, sz)
		w.CFrame = CFrame.new(px, py, pz) * rot
		w.Parent = m
		p:Destroy()
		return w
	else
		p.Size = Vector3.new(sx, sy, sz)
	end
	p.CFrame = CFrame.new(px, py, pz) * rot
	p.Parent = m
	return p
end

-- двускатная крыша из двух клиньев: ширина w (по X), длина l (по Z), высота h, низ на y
local function roof(m: M, w, l, h, y, color: Color3)
	P(m, "w", l, h, w / 2, -w / 4, y + h / 2, 0, color, 90)
	P(m, "w", l, h, w / 2, w / 4, y + h / 2, 0, color, -90)
end

-- окна полосой на стене
local function windows(m: M, faceZ: number, w, y, n, color: Color3)
	for i = 1, n do
		local x = -w / 2 + (i - 0.5) * (w / n)
		P(m, "b", w / n * 0.55, 0.12, 0.02, x, y, faceZ, color)
	end
end

local function carBody(m: M, body: Color3, top: Color3?)
	P(m, "b", 0.5, 0.18, 1, 0, 0.17, 0, body)
	P(m, "b", 0.46, 0.15, 0.55, 0, 0.33, 0.05, top or body)
	P(m, "b", 0.47, 0.11, 0.02, 0, 0.33, -0.23, C.glass)
	P(m, "b", 0.47, 0.11, 0.02, 0, 0.33, 0.33, C.glass)
	for _, z in { -0.32, 0.32 } do
		for _, x in { -0.25, 0.25 } do
			local w = P(m, "b", 0.08, 0.16, 0.16, x, 0.08, z, C.black)
			w.Shape = Enum.PartType.Cylinder
		end
	end
	P(m, "b", 0.1, 0.05, 0.02, -0.17, 0.2, -0.501, C.yellow)
	P(m, "b", 0.1, 0.05, 0.02, 0.17, 0.2, -0.501, C.yellow)
end

local function person(m: M, shirt: Color3, pants: Color3)
	P(m, "b", 0.34, 0.45, 0.2, 0, 0.225, 0, pants)
	P(m, "b", 0.5, 0.42, 0.24, 0, 0.66, 0, shirt)
	P(m, "b", 0.14, 0.4, 0.16, -0.32, 0.66, 0, C.skin)
	P(m, "b", 0.14, 0.4, 0.16, 0.32, 0.66, 0, C.skin)
	P(m, "b", 0.26, 0.26, 0.26, 0, 1.0, 0, C.skin)
	P(m, "b", 0.28, 0.08, 0.28, 0, 1.15, 0, C.brown)
end

local function tree(m: M, a: Color3, b: Color3)
	P(m, "b", 0.14, 0.55, 0.14, 0, 0.275, 0, C.brown)
	P(m, "b", 0.95, 0.35, 0.95, 0, 0.6, 0, a)
	P(m, "b", 0.7, 0.3, 0.7, 0, 0.9, 0, b)
	P(m, "b", 0.42, 0.25, 0.42, 0, 1.15, 0, a)
end

local B = {}

-- пикник
B.sugar = function(m)
	P(m, "b", 0.9, 0.9, 0.9, 0, 0.45, 0, C.white, 20, 10)
end
B.crumb = function(m)
	P(m, "b", 1, 0.55, 0.8, 0, 0.27, 0, C.tan, 15, 8)
	P(m, "b", 0.6, 0.4, 0.5, 0.2, 0.45, 0.1, rgb(200, 150, 90), 40)
end
B.seed = function(m)
	P(m, "s", 0.55, 0.3, 1, 0, 0.15, 0, C.cream)
end
B.cheese = function(m)
	P(m, "w", 0.8, 0.6, 1, 0, 0.3, 0, C.yellow)
end
B.sugarcube = function(m)
	P(m, "b", 0.8, 0.8, 0.8, 0, 0.4, 0, C.white, 12)
	P(m, "b", 0.82, 0.1, 0.82, 0, 0.75, 0, rgb(235, 235, 240), 12)
end
B.berry = function(m)
	P(m, "s", 1, 1, 1, 0, 0.5, 0, rgb(70, 80, 200))
	P(m, "b", 0.25, 0.1, 0.25, 0, 0.98, 0, rgb(40, 50, 120))
end
B.grape = function(m)
	P(m, "s", 0.85, 1, 1, 0, 0.5, 0, rgb(150, 70, 170))
	P(m, "b", 0.08, 0.3, 0.08, 0, 1.05, 0, C.brown)
end
B.ant = function(m)
	P(m, "s", 0.32, 0.3, 0.42, 0, 0.22, -0.3, C.black)
	P(m, "s", 0.24, 0.22, 0.26, 0, 0.22, 0.02, C.black)
	P(m, "s", 0.3, 0.28, 0.3, 0, 0.26, 0.3, C.black)
	for i = -1, 1 do
		P(m, "b", 0.9, 0.04, 0.04, 0, 0.12, i * 0.12, C.black, i * 20)
	end
	P(m, "b", 0.03, 0.03, 0.3, -0.08, 0.38, 0.5, C.black, 0, -30)
	P(m, "b", 0.03, 0.03, 0.3, 0.08, 0.38, 0.5, C.black, 0, -30)
end

-- трава
B.pebble = function(m)
	P(m, "s", 1, 0.5, 0.8, 0, 0.22, 0, rgb(170, 170, 180))
end
B.ladybug = function(m)
	P(m, "s", 0.9, 0.55, 1, 0, 0.27, 0, C.red)
	P(m, "s", 0.45, 0.35, 0.35, 0, 0.2, 0.5, C.black)
	for _, d in { { -0.2, -0.1 }, { 0.2, -0.1 }, { -0.18, 0.2 }, { 0.18, 0.2 }, { 0, -0.3 } } do
		P(m, "b", 0.15, 0.04, 0.15, d[1], 0.53, d[2], C.black)
	end
end
B.coin = function(m)
	P(m, "c", 1, 0.12, 1, 0, 0.06, 0, rgb(250, 200, 70))
end
B.clover = function(m)
	P(m, "b", 0.05, 0.4, 0.05, 0, 0.2, 0, C.leaf)
	for i = 0, 2 do
		local a = i * math.pi * 2 / 3
		P(m, "s", 0.45, 0.06, 0.45, math.cos(a) * 0.25, 0.42, math.sin(a) * 0.25, C.green)
	end
end
B.cap = function(m)
	P(m, "c", 1, 0.25, 1, 0, 0.125, 0, C.red)
	P(m, "c", 0.8, 0.02, 0.8, 0, 0.255, 0, C.white)
end
B.candy = function(m)
	P(m, "s", 0.5, 0.45, 0.45, 0, 0.23, 0, C.pink)
	P(m, "w", 0.4, 0.3, 0.25, 0, 0.23, 0.35, C.yellow, 0, 0, 90)
	P(m, "w", 0.4, 0.3, 0.25, 0, 0.23, -0.35, C.yellow, 180, 0, 90)
end
B.leaf = function(m)
	P(m, "s", 0.55, 0.05, 1, 0, 0.05, 0, C.lime)
	P(m, "b", 0.03, 0.03, 0.9, 0, 0.08, 0, C.leaf)
end
B.beetle = function(m)
	P(m, "s", 0.7, 0.45, 1, 0, 0.25, 0, rgb(40, 140, 110))
	P(m, "s", 0.4, 0.3, 0.3, 0, 0.2, 0.5, C.black)
	for i = -1, 1 do
		P(m, "b", 1, 0.05, 0.05, 0, 0.1, i * 0.2, C.black)
	end
end
B.strawberry = function(m)
	P(m, "s", 0.9, 1, 0.9, 0, 0.5, 0, C.red)
	P(m, "b", 0.6, 0.12, 0.6, 0, 1.0, 0, C.green, 45)
end
B.snail = function(m)
	P(m, "s", 0.4, 0.25, 1, 0, 0.12, 0, rgb(220, 200, 150))
	P(m, "s", 0.45, 0.75, 0.75, 0, 0.45, -0.05, rgb(200, 120, 60))
	P(m, "s", 0.25, 0.4, 0.4, 0.15, 0.5, -0.05, rgb(240, 170, 90))
	P(m, "b", 0.04, 0.25, 0.04, -0.06, 0.32, 0.45, rgb(220, 200, 150))
	P(m, "b", 0.04, 0.25, 0.04, 0.06, 0.32, 0.45, rgb(220, 200, 150))
end
B.mushroom = function(m)
	P(m, "c", 0.35, 0.5, 0.35, 0, 0.25, 0, C.cream)
	P(m, "s", 1, 0.45, 1, 0, 0.6, 0, C.red)
	for _, d in { { 0.2, 0.1 }, { -0.25, -0.05 }, { 0, -0.3 } } do
		P(m, "s", 0.18, 0.08, 0.18, d[1], 0.8, d[2], C.white)
	end
end
B.cookie = function(m)
	P(m, "c", 1, 0.15, 1, 0, 0.075, 0, rgb(215, 160, 90))
	for _, d in { { 0.2, 0.15 }, { -0.25, 0.05 }, { 0.05, -0.25 }, { -0.1, 0.3 } } do
		P(m, "b", 0.12, 0.06, 0.12, d[1], 0.16, d[2], C.brown)
	end
end
B.apple = function(m)
	P(m, "s", 1, 0.95, 1, 0, 0.47, 0, C.red)
	P(m, "b", 0.06, 0.2, 0.06, 0, 1.0, 0, C.brown)
	P(m, "s", 0.25, 0.05, 0.15, 0.1, 1.02, 0, C.green)
end

-- парк
B.cup = function(m)
	P(m, "c", 0.7, 1.2, 0.7, 0, 0.6, 0, C.white)
	P(m, "c", 0.72, 0.4, 0.72, 0, 0.6, 0, C.red)
end
B.flower = function(m)
	P(m, "b", 0.06, 0.9, 0.06, 0, 0.45, 0, C.leaf)
	P(m, "s", 0.4, 0.06, 0.25, 0.12, 0.4, 0, C.green)
	local c = ({ C.pink, C.yellow, C.purple, C.red, C.white })[math.random(1, 5)]
	for i = 0, 4 do
		local a = i * math.pi * 2 / 5
		P(m, "s", 0.32, 0.08, 0.32, math.cos(a) * 0.22, 0.92, math.sin(a) * 0.22, c)
	end
	P(m, "s", 0.2, 0.12, 0.2, 0, 0.95, 0, C.yellow)
end
B.duck = function(m)
	P(m, "s", 0.8, 0.6, 1, 0, 0.3, 0, C.yellow)
	P(m, "s", 0.5, 0.5, 0.5, 0, 0.75, 0.25, C.yellow)
	P(m, "b", 0.25, 0.1, 0.25, 0, 0.72, 0.55, C.orange)
	P(m, "b", 0.06, 0.08, 0.04, -0.12, 0.85, 0.48, C.black)
	P(m, "b", 0.06, 0.08, 0.04, 0.12, 0.85, 0.48, C.black)
end
B.ball = function(m)
	P(m, "s", 1, 1, 1, 0, 0.5, 0, C.blue)
	P(m, "s", 1.02, 0.3, 1.02, 0, 0.5, 0, C.yellow)
end
B.sandwich = function(m)
	P(m, "b", 1, 0.15, 0.8, 0, 0.075, 0, C.tan)
	P(m, "b", 1.05, 0.06, 0.85, 0, 0.18, 0, C.green)
	P(m, "b", 0.95, 0.07, 0.75, 0, 0.24, 0, C.red)
	P(m, "b", 1, 0.07, 0.8, 0, 0.3, 0, C.yellow)
	P(m, "b", 1, 0.15, 0.8, 0, 0.4, 0, C.tan)
end
B.book = function(m)
	P(m, "b", 0.75, 0.22, 1, 0, 0.11, 0, C.blue)
	P(m, "b", 0.7, 0.18, 0.96, 0.03, 0.11, 0, C.white)
end
B.toycar = function(m)
	carBody(m, C.orange, C.yellow)
end
B.shoe = function(m)
	P(m, "b", 0.45, 0.12, 1, 0, 0.06, 0, C.white)
	P(m, "b", 0.42, 0.25, 0.55, 0, 0.24, -0.2, C.red)
	P(m, "w", 0.42, 0.18, 0.45, 0, 0.21, 0.28, C.red)
	P(m, "b", 0.3, 0.03, 0.4, 0, 0.37, -0.15, C.white)
end
B.bucket = function(m)
	P(m, "c", 0.85, 0.8, 0.85, 0, 0.4, 0, C.sky)
	P(m, "c", 1, 0.08, 1, 0, 0.8, 0, C.blue)
	P(m, "b", 0.05, 0.4, 0.05, -0.45, 1.0, 0, C.blue)
	P(m, "b", 0.05, 0.4, 0.05, 0.45, 1.0, 0, C.blue)
	P(m, "b", 0.95, 0.05, 0.05, 0, 1.2, 0, C.blue)
end
B.teddy = function(m)
	P(m, "s", 0.7, 0.7, 0.6, 0, 0.4, 0, C.wood)
	P(m, "s", 0.55, 0.5, 0.5, 0, 0.95, 0, C.wood)
	P(m, "s", 0.2, 0.2, 0.1, -0.22, 1.2, 0, C.wood)
	P(m, "s", 0.2, 0.2, 0.1, 0.22, 1.2, 0, C.wood)
	P(m, "s", 0.22, 0.15, 0.12, 0, 0.9, 0.26, C.tan)
	P(m, "s", 0.25, 0.25, 0.4, -0.25, 0.15, 0.2, C.wood)
	P(m, "s", 0.25, 0.25, 0.4, 0.25, 0.15, 0.2, C.wood)
	P(m, "b", 0.3, 0.1, 0.05, 0, 0.75, 0.3, C.red)
end
B.basket = function(m)
	P(m, "b", 0.8, 0.45, 1, 0, 0.225, 0, C.wood)
	P(m, "b", 0.82, 0.08, 1.02, 0, 0.45, 0, C.brown)
	P(m, "b", 0.84, 0.06, 0.4, 0, 0.47, -0.2, C.red)
	P(m, "b", 0.05, 0.35, 0.05, 0, 0.6, 0.4, C.brown)
	P(m, "b", 0.05, 0.35, 0.05, 0, 0.6, -0.4, C.brown)
	P(m, "b", 0.05, 0.05, 0.85, 0, 0.78, 0, C.brown)
end
B.cat = function(m)
	local c = rgb(250, 170, 80)
	P(m, "b", 0.4, 0.35, 0.75, 0, 0.35, -0.05, c)
	P(m, "b", 0.36, 0.32, 0.3, 0, 0.6, 0.38, c)
	P(m, "w", 0.1, 0.12, 0.1, -0.12, 0.82, 0.38, c)
	P(m, "w", 0.1, 0.12, 0.1, 0.12, 0.82, 0.38, c)
	for _, x in { -0.13, 0.13 } do
		for _, z in { -0.3, 0.2 } do
			P(m, "b", 0.1, 0.2, 0.1, x, 0.1, z, c)
		end
	end
	P(m, "b", 0.06, 0.06, 0.45, 0, 0.6, -0.55, c, 0, 30)
	P(m, "b", 0.05, 0.06, 0.02, -0.08, 0.64, 0.535, C.black)
	P(m, "b", 0.05, 0.06, 0.02, 0.08, 0.64, 0.535, C.black)
end
B.bush = function(m)
	P(m, "s", 1, 0.7, 1, 0, 0.35, 0, C.green)
	P(m, "s", 0.6, 0.5, 0.6, 0.2, 0.6, 0.1, C.lime)
	P(m, "s", 0.12, 0.12, 0.12, -0.3, 0.6, 0.25, C.red)
	P(m, "s", 0.12, 0.12, 0.12, 0.25, 0.4, -0.4, C.red)
end

-- улица
B.cone = function(m)
	P(m, "b", 1, 0.08, 1, 0, 0.04, 0, C.orange)
	P(m, "c", 0.6, 0.6, 0.6, 0, 0.38, 0, C.orange)
	P(m, "c", 0.4, 0.5, 0.4, 0, 0.9, 0, C.orange)
	P(m, "c", 0.52, 0.12, 0.52, 0, 0.6, 0, C.white)
end
B.hydrant = function(m)
	P(m, "c", 0.6, 0.9, 0.6, 0, 0.45, 0, C.red)
	P(m, "s", 0.6, 0.4, 0.6, 0, 0.95, 0, C.red)
	P(m, "b", 1, 0.2, 0.2, 0, 0.6, 0, C.red)
	P(m, "c", 0.75, 0.1, 0.75, 0, 0.05, 0, C.red)
end
B.trash = function(m)
	P(m, "c", 0.9, 1.1, 0.9, 0, 0.55, 0, rgb(70, 160, 90))
	P(m, "c", 1, 0.12, 1, 0, 1.15, 0, rgb(50, 120, 70))
end
B.dog = function(m)
	local c = rgb(200, 150, 100)
	P(m, "b", 0.4, 0.38, 0.8, 0, 0.42, 0, c)
	P(m, "b", 0.36, 0.35, 0.35, 0, 0.72, 0.42, c)
	P(m, "b", 0.2, 0.15, 0.18, 0, 0.66, 0.65, rgb(240, 210, 170))
	P(m, "b", 0.08, 0.25, 0.15, -0.2, 0.72, 0.4, C.brown)
	P(m, "b", 0.08, 0.25, 0.15, 0.2, 0.72, 0.4, C.brown)
	for _, x in { -0.13, 0.13 } do
		for _, z in { -0.3, 0.3 } do
			P(m, "b", 0.1, 0.25, 0.1, x, 0.12, z, c)
		end
	end
	P(m, "b", 0.06, 0.06, 0.3, 0, 0.62, -0.5, c, 0, -40)
	P(m, "b", 0.3, 0.06, 0.06, 0, 0.6, 0.27, C.red)
end
B.mailbox = function(m)
	P(m, "b", 0.15, 0.8, 0.15, 0, 0.4, 0, C.wood)
	P(m, "b", 0.6, 0.45, 1, 0, 1.0, 0, C.blue)
	P(m, "c", 0.6, 1, 0.6, 0, 1.22, 0, C.blue).CFrame = CFrame.new(0, 1.22, 0) * CFrame.Angles(0, math.rad(90), 0)
	P(m, "b", 0.04, 0.3, 0.1, 0.32, 1.2, -0.2, C.red)
end
B.person = function(m)
	local shirts = { C.red, C.blue, C.green, C.yellow, C.purple, C.orange }
	person(m, shirts[math.random(1, #shirts)], ({ C.dark, C.blue, C.brown })[math.random(1, 3)])
end
B.lamp = function(m)
	P(m, "c", 0.18, 2.6, 0.18, 0, 1.3, 0, C.dark)
	P(m, "c", 0.5, 0.15, 0.5, 0, 0.075, 0, C.dark)
	P(m, "b", 0.1, 0.1, 0.7, 0, 2.6, 0.3, C.dark)
	P(m, "b", 0.35, 0.12, 0.35, 0, 2.52, 0.6, C.yellow)
end
B.bike = function(m)
	for _, z in { -0.35, 0.35 } do
		local w = P(m, "c", 0.45, 0.06, 0.45, 0, 0.23, z, C.black)
		w.CFrame = CFrame.new(0, 0.23, z)
	end
	P(m, "b", 0.05, 0.05, 0.7, 0, 0.42, 0, C.red, 0, -10)
	P(m, "b", 0.05, 0.3, 0.05, 0, 0.45, -0.15, C.red)
	P(m, "b", 0.15, 0.05, 0.2, 0, 0.62, -0.15, C.black)
	P(m, "b", 0.4, 0.05, 0.05, 0, 0.65, 0.32, C.dark)
end
B.bench = function(m)
	P(m, "b", 1, 0.06, 0.3, 0, 0.28, 0, C.wood)
	P(m, "b", 1, 0.25, 0.05, 0, 0.45, -0.15, C.wood)
	for _, x in { -0.42, 0.42 } do
		P(m, "b", 0.06, 0.28, 0.28, x, 0.14, 0, C.dark)
	end
end
B.kiosk = function(m)
	P(m, "b", 0.8, 0.5, 0.45, 0, 0.35, 0, C.white)
	P(m, "b", 0.82, 0.1, 0.47, 0, 0.35, 0, C.pink)
	P(m, "b", 0.05, 0.6, 0.05, 0, 0.9, 0, C.dark)
	P(m, "c", 1, 0.08, 1, 0, 1.2, 0, C.pink)
	P(m, "c", 0.6, 0.1, 0.6, 0, 1.25, 0, C.white)
	for _, x in { -0.3, 0.3 } do
		local w = P(m, "c", 0.2, 0.05, 0.2, x, 0.1, 0.25, C.black)
		w.CFrame = CFrame.new(x, 0.1, 0.25)
	end
end

-- город
B.car = function(m)
	local cols = { C.red, C.blue, rgb(240, 240, 245), C.green, rgb(250, 120, 60), C.purple }
	carBody(m, cols[math.random(1, #cols)])
end
B.taxi = function(m)
	carBody(m, C.yellow)
	P(m, "b", 0.15, 0.06, 0.08, 0, 0.44, 0.05, C.white)
end
B.tree = function(m)
	local sets = { { C.green, C.lime }, { rgb(250, 170, 60), rgb(250, 120, 50) }, { rgb(255, 170, 200), rgb(250, 130, 170) }, { C.leaf, C.green } }
	local s = sets[math.random(1, #sets)]
	tree(m, s[1], s[2])
end
B.van = function(m)
	P(m, "b", 0.5, 0.45, 1, 0, 0.3, 0, C.white)
	P(m, "b", 0.47, 0.15, 0.02, 0, 0.4, 0.501, C.glass)
	P(m, "b", 0.52, 0.06, 0.8, 0, 0.3, -0.05, C.sky)
	for _, z in { -0.32, 0.32 } do
		for _, x in { -0.25, 0.25 } do
			P(m, "b", 0.08, 0.16, 0.16, x, 0.08, z, C.black).Shape = Enum.PartType.Cylinder
		end
	end
end
B.fountain = function(m)
	P(m, "c", 1, 0.15, 1, 0, 0.075, 0, rgb(200, 205, 215))
	P(m, "c", 0.9, 0.04, 0.9, 0, 0.16, 0, C.sky)
	P(m, "c", 0.15, 0.4, 0.15, 0, 0.35, 0, rgb(200, 205, 215))
	P(m, "c", 0.45, 0.06, 0.45, 0, 0.55, 0, rgb(200, 205, 215))
	P(m, "s", 0.2, 0.3, 0.2, 0, 0.7, 0, C.sky)
end
B.truck = function(m)
	P(m, "b", 0.42, 0.42, 0.7, 0, 0.32, -0.15, C.white)
	P(m, "b", 0.4, 0.28, 0.28, 0, 0.25, 0.36, C.red)
	P(m, "b", 0.36, 0.1, 0.02, 0, 0.3, 0.501, C.glass)
	for _, z in { -0.35, 0.05, 0.38 } do
		for _, x in { -0.2, 0.2 } do
			P(m, "b", 0.06, 0.14, 0.14, x, 0.07, z, C.black).Shape = Enum.PartType.Cylinder
		end
	end
end
B.bus = function(m)
	P(m, "b", 0.32, 0.36, 1, 0, 0.24, 0, C.yellow)
	P(m, "b", 0.33, 0.1, 0.85, 0, 0.32, -0.02, C.glass)
	P(m, "b", 0.3, 0.08, 0.02, 0, 0.3, 0.501, C.glass)
	P(m, "b", 0.33, 0.03, 1, 0, 0.18, 0, C.black)
	for _, z in { -0.35, 0.35 } do
		for _, x in { -0.16, 0.16 } do
			P(m, "b", 0.05, 0.11, 0.11, x, 0.055, z, C.black).Shape = Enum.PartType.Cylinder
		end
	end
end
B.playground = function(m)
	P(m, "b", 1, 0.02, 1, 0, 0.01, 0, rgb(245, 225, 160))
	P(m, "b", 0.3, 0.3, 0.3, -0.25, 0.2, -0.2, C.red)
	P(m, "w", 0.2, 0.25, 0.45, -0.25, 0.15, 0.17, C.yellow)
	P(m, "b", 0.04, 0.4, 0.04, 0.2, 0.2, -0.3, C.blue)
	P(m, "b", 0.04, 0.4, 0.04, 0.2, 0.2, 0.1, C.blue)
	P(m, "b", 0.04, 0.04, 0.44, 0.2, 0.4, -0.1, C.blue)
	P(m, "b", 0.1, 0.02, 0.1, 0.2, 0.12, -0.1, C.red)
	P(m, "b", 0.3, 0.06, 0.06, 0.15, 0.08, 0.35, C.green, 0, 0, 15)
end

-- здания
-- окно в белой рамке на стене, смотрящей в +Z (z = координата стены)
local function frameWindow(m: M, x, y, z, w, h, face: number?)
	local f = face or 1
	P(m, "b", w + 0.03, h + 0.03, 0.012, x, y, z + 0.004 * f, C.white)
	P(m, "b", w, h, 0.014, x, y, z + 0.008 * f, rgb(120, 190, 230))
	P(m, "b", w + 0.04, 0.02, 0.03, x, y - h / 2 - 0.015, z + 0.012 * f, C.white)
end

local HOUSE_WALLS = { rgb(255, 240, 240), C.cream, rgb(215, 238, 255), rgb(255, 232, 205), rgb(245, 245, 235) }
local HOUSE_ROOFS = { rgb(205, 95, 85), rgb(70, 140, 220), rgb(95, 110, 130), rgb(85, 175, 110), rgb(160, 90, 70) }

B.house = function(m)
	local wall = HOUSE_WALLS[math.random(1, #HOUSE_WALLS)]
	local roofC = HOUSE_ROOFS[math.random(1, #HOUSE_ROOFS)]
	local kind = math.random(1, 3)
	-- тёмный фундамент чуть шире дома
	P(m, "b", 0.95, 0.04, 0.78, 0, 0.02, 0, rgb(120, 125, 140))
	if kind == 1 then
		-- двухэтажный с портиком и колоннами
		P(m, "b", 0.78, 0.62, 0.6, 0, 0.35, 0, wall)
		roof(m, 0.88, 0.7, 0.32, 0.66, roofC)
		for _, x in { -0.24, 0.24 } do
			frameWindow(m, x, 0.24, 0.3, 0.12, 0.13)
			frameWindow(m, x, 0.5, 0.3, 0.12, 0.13)
		end
		P(m, "b", 0.13, 0.22, 0.02, 0, 0.15, 0.305, rgb(130, 80, 50))
		-- портик
		P(m, "b", 0.36, 0.03, 0.14, 0, 0.47, 0.37, C.white)
		P(m, "w", 0.36, 0.1, 0.07, 0, 0.535, 0.385, C.white, 180)
		for _, x in { -0.15, -0.05, 0.05, 0.15 } do
			P(m, "c", 0.035, 0.42, 0.035, x, 0.25, 0.42, C.white)
		end
		P(m, "b", 0.4, 0.04, 0.16, 0, 0.06, 0.38, C.white)
		P(m, "b", 0.1, 0.22, 0.1, 0.26, 0.95, -0.05, rgb(225, 60, 70))
		P(m, "b", 0.1, 0.22, 0.1, -0.26, 0.95, 0.05, rgb(225, 60, 70))
	elseif kind == 2 then
		-- одноэтажный широкий с гаражом
		P(m, "b", 0.6, 0.38, 0.6, -0.12, 0.23, 0, wall)
		roof(m, 0.7, 0.7, 0.26, 0.42, roofC)
		local kids = m:GetChildren()
		for i = #kids - 1, #kids do
			local w = kids[i] :: BasePart
			w.CFrame = w.CFrame + Vector3.new(-0.12, 0, 0)
		end
		P(m, "b", 0.3, 0.3, 0.5, 0.33, 0.19, 0.02, wall:Lerp(Color3.new(0.8, 0.8, 0.8), 0.3))
		P(m, "b", 0.32, 0.03, 0.52, 0.33, 0.355, 0.02, roofC)
		P(m, "b", 0.22, 0.2, 0.012, 0.33, 0.14, 0.275, rgb(235, 235, 240))
		for i = 0, 2 do
			P(m, "b", 0.22, 0.008, 0.016, 0.33, 0.07 + i * 0.06, 0.28, rgb(200, 200, 210))
		end
		frameWindow(m, -0.28, 0.24, 0.3, 0.12, 0.12)
		frameWindow(m, 0.02, 0.24, 0.3, 0.12, 0.12)
		P(m, "b", 0.1, 0.2, 0.02, -0.13, 0.14, 0.305, rgb(110, 160, 220))
		P(m, "b", 0.09, 0.2, 0.09, -0.3, 0.68, -0.1, rgb(225, 60, 70))
	else
		-- двухобъёмный: дом + низкое крыло
		P(m, "b", 0.5, 0.6, 0.55, -0.15, 0.34, -0.03, wall)
		roof(m, 0.6, 0.65, 0.3, 0.64, roofC)
		local kids = m:GetChildren()
		for i = #kids - 1, #kids do
			local w = kids[i] :: BasePart
			w.CFrame = w.CFrame + Vector3.new(-0.15, 0, -0.03)
		end
		P(m, "b", 0.4, 0.34, 0.45, 0.28, 0.21, 0.05, wall)
		P(m, "w", 0.45, 0.16, 0.25, 0.28, 0.46, 0.165, roofC)
		P(m, "w", 0.45, 0.16, 0.25, 0.28, 0.46, -0.07, roofC, 180)
		frameWindow(m, -0.15, 0.5, 0.245, 0.12, 0.12)
		frameWindow(m, -0.25, 0.22, 0.245, 0.1, 0.12)
		frameWindow(m, 0.28, 0.22, 0.275, 0.14, 0.11)
		P(m, "b", 0.1, 0.22, 0.02, -0.05, 0.15, 0.25, rgb(130, 80, 50))
		P(m, "b", 0.09, 0.2, 0.09, -0.3, 0.95, -0.1, rgb(225, 60, 70))
	end
end
B.shop = function(m)
	P(m, "b", 0.98, 0.04, 0.88, 0, 0.02, 0, rgb(120, 125, 140))
	local cols = { C.pink, C.sky, rgb(255, 220, 140), C.lime }
	P(m, "b", 0.9, 0.5, 0.8, 0, 0.25, 0, cols[math.random(1, #cols)])
	P(m, "b", 0.85, 0.2, 0.02, 0, 0.15, 0.401, C.glass)
	P(m, "w", 0.92, 0.1, 0.12, 0, 0.32, 0.45, C.red, 0, 0, 0)
	P(m, "b", 0.6, 0.12, 0.04, 0, 0.44, 0.405, C.white)
	P(m, "b", 0.92, 0.04, 0.82, 0, 0.52, 0, C.gray)
end
B.apartment = function(m)
	local cols = { rgb(200, 140, 110), rgb(240, 220, 190), rgb(180, 190, 220) }
	local c = cols[math.random(1, #cols)]
	P(m, "b", 0.9, 0.04, 0.9, 0, 0.02, 0, rgb(120, 125, 140))
	P(m, "b", 0.8, 1.4, 0.8, 0, 0.72, 0, c)
	for f = 0, 5 do
		for i = 0, 3 do
			local x = -0.3 + i * 0.2
			frameWindow(m, x, 0.2 + f * 0.21, 0.4, 0.1, 0.12)
		end
		windows(m, -0.401, 0.7, 0.2 + f * 0.21, 4, C.glass)
	end
	P(m, "b", 0.84, 0.05, 0.84, 0, 1.42, 0, C.gray)
	P(m, "b", 0.15, 0.15, 0.15, 0.2, 1.5, 0.1, C.gray)
end
B.gas = function(m)
	P(m, "b", 1, 0.02, 1, 0, 0.01, 0, C.gray)
	P(m, "b", 0.35, 0.3, 0.3, -0.3, 0.15, -0.3, C.white)
	P(m, "b", 0.36, 0.08, 0.31, -0.3, 0.27, -0.3, C.red)
	P(m, "b", 0.7, 0.05, 0.4, 0.1, 0.42, 0.2, C.white)
	P(m, "b", 0.72, 0.06, 0.42, 0.1, 0.38, 0.2, C.red)
	for _, x in { -0.15, 0.35 } do
		P(m, "b", 0.04, 0.4, 0.04, x, 0.2, 0.2, C.white)
		P(m, "b", 0.08, 0.15, 0.06, x + 0.1, 0.075, 0.2, C.red)
	end
end
B.school = function(m)
	P(m, "b", 1, 0.35, 0.5, 0, 0.175, -0.15, rgb(220, 120, 90))
	P(m, "b", 0.3, 0.5, 0.3, 0, 0.25, 0.15, rgb(220, 120, 90))
	roof(m, 0.36, 0.34, 0.15, 0.5, rgb(90, 95, 110))
	windows(m, 0.101, 0.95, 0.12, 8, C.glass)
	windows(m, 0.101, 0.95, 0.26, 8, C.glass)
	P(m, "c", 0.12, 0.02, 0.12, 0, 0.42, 0.301, C.white).CFrame = CFrame.new(0, 0.42, 0.302)
		* CFrame.Angles(0, math.rad(90), 0)
	P(m, "b", 1, 0.02, 0.35, 0, 0.01, 0.32, rgb(230, 120, 80))
	P(m, "b", 0.02, 0.6, 0.02, 0.4, 0.3, 0.4, C.gray)
	P(m, "b", 0.15, 0.1, 0.01, 0.48, 0.55, 0.4, C.blue)
end
B.tower = function(m)
	local cols = { rgb(140, 190, 230), rgb(110, 160, 210), rgb(170, 210, 235) }
	local c = cols[math.random(1, #cols)]
	P(m, "b", 0.7, 2.6, 0.7, 0, 1.3, 0, c)
	for f = 0, 11 do
		P(m, "b", 0.72, 0.03, 0.72, 0, 0.12 + f * 0.21, 0, rgb(230, 235, 245))
	end
	P(m, "b", 0.5, 0.3, 0.5, 0, 2.75, 0, c)
	P(m, "b", 0.03, 0.4, 0.03, 0, 3.1, 0, C.gray)
end
B.factory = function(m)
	P(m, "b", 1, 0.35, 0.65, 0, 0.175, 0, rgb(200, 200, 210))
	for i = -1, 1 do
		P(m, "w", 0.3, 0.15, 0.65, i * 0.33, 0.425, 0, rgb(150, 160, 175), 90)
	end
	P(m, "c", 0.12, 0.8, 0.12, 0.38, 0.4, -0.22, C.red)
	P(m, "c", 0.13, 0.08, 0.13, 0.38, 0.75, -0.22, C.white)
	P(m, "c", 0.12, 0.65, 0.12, 0.2, 0.33, -0.22, C.red)
	windows(m, 0.326, 0.9, 0.18, 6, C.glass)
end
B.mall = function(m)
	P(m, "b", 1, 0.3, 0.8, 0, 0.15, 0, rgb(240, 235, 225))
	P(m, "b", 0.6, 0.15, 0.5, 0, 0.375, 0, rgb(250, 200, 120))
	P(m, "b", 0.9, 0.12, 0.02, 0, 0.12, 0.401, C.glass)
	P(m, "b", 0.4, 0.06, 0.03, 0, 0.27, 0.405, C.red)
	P(m, "s", 0.3, 0.15, 0.3, 0, 0.45, 0, C.glass)
end
B.stadium = function(m)
	P(m, "c", 1, 0.25, 1, 0, 0.125, 0, rgb(220, 225, 235))
	P(m, "c", 0.8, 0.02, 0.8, 0, 0.26, 0, C.red)
	P(m, "c", 0.7, 0.05, 0.7, 0, 0.255, 0, rgb(90, 200, 90))
	P(m, "b", 0.4, 0.002, 0.01, 0, 0.29, 0, C.white)
	P(m, "c", 0.15, 0.01, 0.15, 0, 0.285, 0, C.white)
	for i = 0, 3 do
		local a = i * math.pi / 2 + math.pi / 4
		P(m, "b", 0.03, 0.55, 0.03, math.cos(a) * 0.48, 0.27, math.sin(a) * 0.48, C.gray)
		P(m, "b", 0.1, 0.05, 0.03, math.cos(a) * 0.48, 0.55, math.sin(a) * 0.48, C.white)
	end
end


-- Регион (всё мельче и "с высоты": целые места одним предметом)
local function miniHouse(m: M, x, z, s, wall: Color3, roofC: Color3)
	P(m, "b", 0.8 * s, 0.45 * s, 0.65 * s, x, 0.225 * s, z, wall)
	roof(m, 0.9 * s, 0.75 * s, 0.3 * s, 0.45 * s, roofC)
	-- roof() строит по центру, сдвигаем последние две детали
	local kids = m:GetChildren()
	for i = #kids - 1, #kids do
		local w = kids[i] :: BasePart
		w.CFrame = w.CFrame + Vector3.new(x, 0, z)
	end
end
local function miniTree(m: M, x, z, s, c: Color3)
	P(m, "b", 0.12 * s, 0.4 * s, 0.12 * s, x, 0.2 * s, z, C.brown)
	P(m, "b", 0.7 * s, 0.35 * s, 0.7 * s, x, 0.5 * s, z, c)
	P(m, "b", 0.45 * s, 0.25 * s, 0.45 * s, x, 0.75 * s, z, c:Lerp(Color3.new(1, 1, 1), 0.2))
end
B.rhay = function(m)
	P(m, "c", 1, 0.6, 1, 0, 0.3, 0, rgb(240, 200, 90))
	P(m, "s", 1, 0.5, 1, 0, 0.6, 0, rgb(250, 215, 110))
end
B.rcow = function(m)
	for i, d in { { -0.25, -0.2 }, { 0.25, 0.1 }, { -0.05, 0.3 } } do
		local x, z = d[1], d[2]
		P(m, "b", 0.22, 0.18, 0.4, x, 0.2, z, C.white)
		P(m, "b", 0.1, 0.08, 0.12, x + 0.04, 0.27, z - 0.05, C.black)
		P(m, "b", 0.14, 0.14, 0.14, x, 0.28, z + 0.25, C.white)
		P(m, "b", 0.08, 0.05, 0.04, x, 0.24, z + 0.33, C.pink)
		if i == 1 then
			P(m, "b", 0.08, 0.06, 0.1, x - 0.05, 0.3, z + 0.05, C.black)
		end
		for _, lx in { -0.07, 0.07 } do
			for _, lz in { -0.13, 0.13 } do
				P(m, "b", 0.05, 0.11, 0.05, x + lx, 0.055, z + lz, C.white)
			end
		end
	end
end
B.rcottage = function(m)
	P(m, "b", 1, 0.02, 1, 0, 0.01, 0, C.lime)
	miniHouse(m, -0.05, -0.05, 0.75, C.cream, C.red)
	P(m, "b", 1, 0.06, 0.03, 0, 0.03, 0.48, C.wood)
	miniTree(m, 0.35, 0.3, 0.35, C.green)
end
B.rtinycity = function(m)
	P(m, "b", 1, 0.03, 1, 0, 0.015, 0, rgb(110, 215, 90))
	P(m, "b", 1, 0.035, 0.08, 0, 0.018, 0, C.dark)
	P(m, "b", 0.08, 0.035, 1, 0, 0.018, 0, C.dark)
	for _, d in { { -0.25, -0.25, 0.25, C.red }, { 0.25, -0.25, 0.4, C.blue }, { -0.25, 0.25, 0.6, C.sky }, { 0.25, 0.25, 0.3, C.yellow } } do
		P(m, "b", 0.3, d[3], 0.3, d[1], d[3] / 2, d[2], d[4])
	end
	P(m, "c", 0.15, 0.06, 0.15, 0, 0.04, 0, C.white)
end
B.rbarn = function(m)
	P(m, "b", 0.6, 0.45, 0.9, 0, 0.225, 0, C.red)
	roof(m, 0.68, 0.95, 0.3, 0.45, rgb(110, 60, 50))
	P(m, "b", 0.3, 0.3, 0.02, 0, 0.15, 0.451, C.white)
	P(m, "c", 0.25, 0.8, 0.25, 0.42, 0.4, -0.25, rgb(200, 205, 215))
	P(m, "s", 0.25, 0.15, 0.25, 0.42, 0.8, -0.25, rgb(200, 205, 215))
end
B.rwindmill = function(m)
	P(m, "c", 0.45, 0.8, 0.45, 0, 0.4, 0, C.cream)
	P(m, "s", 0.5, 0.3, 0.5, 0, 0.85, 0, C.red)
	for i = 0, 3 do
		P(m, "b", 0.08, 0.9, 0.02, 0, 0.8, 0.27, C.white, 0, 0, i * 90 + 20)
	end
end
B.rpond = function(m)
	P(m, "c", 1, 0.03, 0.8, 0, 0.015, 0, C.sky)
	P(m, "c", 0.85, 0.035, 0.65, 0, 0.018, 0, rgb(80, 170, 230))
	P(m, "s", 0.12, 0.05, 0.12, 0.2, 0.04, 0.1, C.green)
	P(m, "s", 0.1, 0.05, 0.1, -0.25, 0.04, -0.1, C.green)
	P(m, "b", 0.05, 0.05, 0.08, 0.05, 0.05, -0.15, C.yellow)
end
B.rgrove = function(m)
	for _, d in { { -0.25, -0.2, C.green }, { 0.2, -0.25, C.leaf }, { 0, 0.15, C.lime }, { -0.3, 0.3, C.green }, { 0.3, 0.25, rgb(250, 170, 60) } } do
		miniTree(m, d[1], d[2], 0.45, d[3])
	end
end
B.rchurch = function(m)
	P(m, "b", 0.5, 0.4, 0.8, 0, 0.2, 0.05, C.white)
	roof(m, 0.56, 0.85, 0.25, 0.4, C.blue)
	P(m, "b", 0.25, 0.8, 0.25, 0, 0.4, -0.4, C.white)
	P(m, "w", 0.25, 0.3, 0.25, 0, 0.95, -0.4, C.blue)
	P(m, "b", 0.03, 0.15, 0.03, 0, 1.15, -0.4, C.yellow)
end
B.rfarm = function(m)
	for i = 0, 3 do
		P(m, "b", 0.24, 0.02, 1, -0.37 + i * 0.25, 0.01, 0, if i % 2 == 0 then rgb(230, 200, 90) else rgb(120, 200, 80))
	end
	miniHouse(m, 0.25, -0.25, 0.4, C.white, C.red)
	P(m, "b", 0.2, 0.25, 0.3, -0.25, 0.125, 0.3, C.red)
end
B.rlighthouse = function(m)
	P(m, "s", 1, 0.3, 1, 0, 0.1, 0, rgb(150, 150, 160))
	P(m, "c", 0.3, 1.2, 0.3, 0, 0.8, 0, C.white)
	P(m, "c", 0.31, 0.15, 0.31, 0, 0.6, 0, C.red)
	P(m, "c", 0.31, 0.15, 0.31, 0, 1.0, 0, C.red)
	P(m, "c", 0.25, 0.15, 0.25, 0, 1.47, 0, C.yellow)
	P(m, "w", 0.32, 0.12, 0.32, 0, 1.6, 0, C.red)
end
B.rbridge = function(m)
	P(m, "b", 0.6, 0.02, 1, 0, 0.01, 0, rgb(80, 170, 230))
	P(m, "b", 0.25, 0.06, 1.0, 0, 0.18, 0, rgb(200, 120, 90))
	for _, z in { -0.35, 0, 0.35 } do
		P(m, "b", 0.2, 0.18, 0.06, 0, 0.09, z, rgb(170, 100, 80))
	end
	P(m, "b", 0.02, 0.05, 1, -0.12, 0.24, 0, C.white)
	P(m, "b", 0.02, 0.05, 1, 0.12, 0.24, 0, C.white)
end
B.rtrain = function(m)
	P(m, "b", 0.12, 0.02, 1, 0, 0.01, 0, C.dark)
	P(m, "b", 0.1, 0.1, 0.25, 0, 0.07, 0.36, C.red)
	P(m, "c", 0.08, 0.06, 0.08, 0, 0.15, 0.42, C.black)
	for i = 0, 2 do
		P(m, "b", 0.1, 0.09, 0.2, 0, 0.065, 0.1 - i * 0.24, ({ C.blue, C.yellow, C.green })[i + 1])
	end
end
B.rcastle = function(m)
	P(m, "b", 0.7, 0.35, 0.7, 0, 0.175, 0, rgb(190, 190, 200))
	for _, x in { -0.38, 0.38 } do
		for _, z in { -0.38, 0.38 } do
			P(m, "c", 0.22, 0.55, 0.22, x, 0.275, z, rgb(170, 170, 185))
			P(m, "w", 0.22, 0.2, 0.22, x, 0.65, z, C.blue)
		end
	end
	P(m, "b", 0.3, 0.6, 0.3, 0, 0.3, 0, rgb(200, 200, 210))
	P(m, "b", 0.02, 0.2, 0.02, 0, 0.7, 0, C.dark)
	P(m, "b", 0.12, 0.07, 0.01, 0.06, 0.76, 0, C.red)
end
B.rvillage = function(m)
	P(m, "c", 1, 0.02, 1, 0, 0.01, 0, C.lime)
	P(m, "b", 0.08, 0.025, 1, 0, 0.012, 0, rgb(225, 200, 150))
	for _, d in { { -0.25, -0.3, C.red }, { 0.25, -0.2, C.blue }, { -0.28, 0.15, C.green }, { 0.25, 0.25, C.red }, { 0, 0.4, rgb(80, 85, 100) } } do
		miniHouse(m, d[1], d[2], 0.28, C.cream, d[3])
	end
	miniTree(m, -0.05, -0.05, 0.2, C.green)
end
B.rlake = function(m)
	P(m, "c", 1, 0.02, 0.8, 0, 0.01, 0, rgb(240, 225, 160))
	P(m, "c", 0.9, 0.025, 0.7, 0, 0.012, 0, C.sky)
	P(m, "c", 0.6, 0.03, 0.45, 0.05, 0.014, 0, rgb(70, 160, 230))
	P(m, "b", 0.06, 0.04, 0.12, -0.2, 0.04, 0.1, C.white)
	P(m, "w", 0.01, 0.08, 0.06, -0.2, 0.09, 0.1, C.white)
end
B.rforest = function(m)
	local cols = { C.green, C.leaf, rgb(60, 160, 70), rgb(250, 170, 60), C.lime }
	local i = 0
	for x = -0.38, 0.38, 0.19 do
		for z = -0.38, 0.38, 0.19 do
			i += 1
			miniTree(m, x + (i % 3) * 0.02, z, 0.24, cols[(i % #cols) + 1])
		end
	end
end
B.rhill = function(m)
	P(m, "s", 1, 0.5, 1, 0, 0.12, 0, rgb(120, 205, 90))
	P(m, "s", 0.55, 0.3, 0.55, 0.1, 0.33, -0.05, rgb(140, 220, 100))
	miniTree(m, -0.2, 0.2, 0.15, C.green)
	miniTree(m, 0.25, 0.15, 0.15, C.leaf)
end
B.rwindfarm = function(m)
	for _, d in { { -0.3, -0.3 }, { 0.3, -0.3 }, { 0, 0 }, { -0.3, 0.3 }, { 0.3, 0.3 } } do
		P(m, "c", 0.04, 0.6, 0.04, d[1], 0.3, d[2], C.white)
		for k = 0, 2 do
			P(m, "b", 0.02, 0.3, 0.01, d[1], 0.6, d[2] + 0.025, C.white, 0, 0, k * 120)
		end
	end
	P(m, "b", 1, 0.01, 1, 0, 0.005, 0, C.lime)
end
B.rharbor = function(m)
	P(m, "b", 1, 0.02, 0.5, 0, 0.01, 0.25, C.sky)
	P(m, "b", 1, 0.05, 0.5, 0, 0.025, -0.25, rgb(200, 200, 210))
	for i = -1, 1 do
		P(m, "b", 0.08, 0.04, 0.3, i * 0.3, 0.03, 0.15, C.wood)
		P(m, "b", 0.12, 0.08, 0.25, i * 0.3 + 0.1, 0.05, 0.3, ({ C.red, C.white, C.yellow })[i + 2])
	end
	for i = -1, 1 do
		P(m, "b", 0.15, 0.12, 0.12, i * 0.3, 0.11, -0.3, ({ C.blue, C.red, C.green })[i + 2])
	end
end
B.rtown = function(m)
	P(m, "c", 1, 0.02, 1, 0, 0.01, 0, rgb(170, 175, 185))
	P(m, "b", 1, 0.025, 0.06, 0, 0.012, 0, C.dark)
	P(m, "b", 0.06, 0.025, 1, 0, 0.012, 0, C.dark)
	for _, d in { { -0.25, -0.25, 0.3, C.sky }, { 0.25, -0.25, 0.2, C.cream }, { -0.25, 0.25, 0.15, C.pink }, { 0.25, 0.25, 0.4, rgb(180, 190, 220) }, { -0.1, -0.4, 0.12, C.red } } do
		P(m, "b", 0.2, d[3], 0.2, d[1], d[3] / 2, d[2], d[4])
	end
end
B.rairport = function(m)
	P(m, "b", 1, 0.02, 1, 0, 0.01, 0, rgb(150, 205, 110))
	P(m, "b", 0.15, 0.025, 1, -0.2, 0.012, 0, C.dark)
	P(m, "b", 0.4, 0.12, 0.25, 0.25, 0.06, 0, C.white)
	P(m, "c", 0.06, 0.25, 0.06, 0.3, 0.17, 0.25, C.white)
	P(m, "b", 0.04, 0.03, 0.25, -0.2, 0.04, 0.2, C.white)
	P(m, "b", 0.25, 0.01, 0.06, -0.2, 0.04, 0.18, C.white)
end
B.rdam = function(m)
	P(m, "b", 1, 0.02, 0.5, 0, 0.01, -0.25, C.sky)
	P(m, "b", 1, 0.3, 0.1, 0, 0.15, 0.02, rgb(200, 200, 210))
	P(m, "b", 0.3, 0.015, 0.45, 0, 0.008, 0.28, C.sky)
	P(m, "b", 1, 0.02, 0.45, 0, 0.005, 0.28, C.lime)
end
B.rmountain = function(m)
	P(m, "w", 1, 0.8, 0.5, 0, 0.4, -0.25, rgb(140, 140, 155))
	P(m, "w", 1, 0.8, 0.5, 0, 0.4, 0.25, rgb(120, 120, 135), 180)
	P(m, "w", 0.4, 0.2, 0.2, 0, 0.7, -0.1, C.white)
	P(m, "w", 0.4, 0.2, 0.2, 0, 0.7, 0.1, rgb(235, 240, 250), 180)
	miniTree(m, -0.4, 0.4, 0.12, C.green)
end
B.rcity = function(m)
	P(m, "c", 1, 0.02, 1, 0, 0.01, 0, rgb(160, 165, 175))
	local i = 0
	for x = -0.3, 0.3, 0.2 do
		for z = -0.3, 0.3, 0.2 do
			i += 1
			local h = 0.12 + ((i * 37) % 9) * 0.06
			P(m, "b", 0.13, h, 0.13, x, h / 2, z, ({ C.sky, rgb(180, 190, 220), C.cream, rgb(140, 190, 230) })[(i % 4) + 1])
		end
	end
end
B.rvalley = function(m)
	P(m, "b", 1, 0.02, 1, 0, 0.01, 0, C.lime)
	P(m, "b", 0.1, 0.025, 1, 0.05, 0.012, 0, C.sky)
	P(m, "w", 0.3, 0.4, 1, -0.35, 0.2, 0, rgb(140, 140, 155), 90)
	P(m, "w", 0.3, 0.4, 1, 0.38, 0.2, 0, rgb(130, 130, 145), -90)
	miniTree(m, -0.1, 0.3, 0.12, C.green)
	miniTree(m, 0.2, -0.3, 0.12, C.green)
	miniHouse(m, -0.05, -0.2, 0.12, C.cream, C.red)
end

-- Континент, Планета, космос: помощники
local function neon(p: BasePart, transparency: number?)
	p.Material = Enum.Material.Neon
	p.Transparency = transparency or 0
	p.CastShadow = false
	return p
end
local function blob(m: M, w, d, h, x, z, color: Color3)
	return P(m, "c", w, h, d, x, h / 2, z, color)
end
local function cityBlock(m: M, x, z, r, n, seed)
	local cols = { C.sky, rgb(180, 190, 220), C.cream, rgb(140, 190, 230), C.white }
	for i = 1, n do
		local a = (i * 2.399 + seed)
		local d = r * math.sqrt(i / n)
		local h = 0.05 + ((i * 37 + seed * 11) % 7) * 0.035
		local bx, bz = x + math.cos(a) * d, z + math.sin(a) * d
		P(m, "b", r * 0.28, h, r * 0.28, bx, h / 2, bz, cols[(i % #cols) + 1])
	end
end
local function treeBlob(m: M, x, z, r, c: Color3)
	P(m, "s", r, r * 0.6, r, x, r * 0.3, z, c)
end
local function planet(m: M, base: Color3, bands: { Color3 }?, ring: Color3?)
	P(m, "s", 1, 1, 1, 0, 0.5, 0, base)
	if bands then
		for i, c in bands do
			local y = 0.5 + (i - (#bands + 1) / 2) * 0.18
			local r = math.sqrt(math.max(0.25 - (y - 0.5) ^ 2, 0.01)) * 2.02
			P(m, "c", r, 0.07, r, 0, y, 0, c)
		end
	end
	if ring then
		local rg = P(m, "c", 1.9, 0.02, 1.9, 0, 0.5, 0, ring, 0, 20, 0)
		rg.Transparency = 0.25
	end
end
local function star(m: M, color: Color3, size: number)
	neon(P(m, "s", size, size, size, 0, size / 2 + 0.05, 0, color))
	local glow = neon(P(m, "s", size * 1.6, size * 1.6, size * 1.6, 0, size / 2 + 0.05, 0, color), 0.75)
	glow.CastShadow = false
end
local function spiral(m: M, core: Color3, arm: Color3, arms: number, scale: number)
	neon(P(m, "s", 0.3 * scale, 0.12 * scale, 0.3 * scale, 0, 0.08, 0, core))
	neon(P(m, "c", 1 * scale, 0.02, 1 * scale, 0, 0.02, 0, arm), 0.7)
	for a = 0, arms - 1 do
		for i = 1, 7 do
			local ang = a * math.pi * 2 / arms + i * 0.45
			local d = (0.08 + i * 0.058) * scale
			neon(P(m, "s", 0.09 * scale, 0.04, 0.09 * scale, math.cos(ang) * d, 0.04, math.sin(ang) * d, arm:Lerp(Color3.new(1, 1, 1), i % 2 * 0.3)))
		end
	end
end
local function scatterStars(m: M, n: number, r: number, cols: { Color3 }, seed: number)
	for i = 1, n do
		local a = i * 2.399 + seed
		local d = r * math.sqrt(i / n)
		local sz = 0.05 + (i % 3) * 0.03
		neon(P(m, "s", sz, sz, sz, math.cos(a) * d, 0.1 + (i % 4) * 0.05, math.sin(a) * d, cols[(i % #cols) + 1]))
	end
end

-- Континент
B.ctown = function(m)
	blob(m, 1, 1, 0.02, 0, 0, C.lime)
	cityBlock(m, 0, 0, 0.4, 9, 1)
end
B.cfields = function(m)
	for i = 0, 4 do
		P(m, "b", 0.19, 0.02, 1, -0.4 + i * 0.2, 0.01, 0, if i % 2 == 0 then rgb(240, 210, 90) else rgb(200, 220, 90))
	end
end
B.cport = function(m)
	P(m, "b", 1, 0.02, 0.45, 0, 0.01, 0.27, C.sky)
	P(m, "b", 1, 0.02, 0.55, 0, 0.01, -0.22, C.lime)
	cityBlock(m, 0, -0.22, 0.25, 6, 2)
	for i = -1, 1 do
		P(m, "b", 0.14, 0.05, 0.08, i * 0.3, 0.035, 0.3, ({ C.red, C.white, C.yellow })[i + 2])
	end
end
B.cforest = function(m)
	blob(m, 1, 1, 0.02, 0, 0, rgb(90, 170, 70))
	for i = 1, 14 do
		local a, d = i * 2.4, 0.42 * math.sqrt(i / 14)
		treeBlob(m, math.cos(a) * d, math.sin(a) * d, 0.22, ({ C.green, C.leaf, rgb(60, 150, 60) })[(i % 3) + 1])
	end
end
B.clake = function(m)
	blob(m, 1, 0.75, 0.02, 0, 0, rgb(240, 225, 160))
	blob(m, 0.9, 0.65, 0.03, 0, 0, C.sky)
	blob(m, 0.5, 0.35, 0.035, 0.05, 0, rgb(70, 160, 230))
end
B.chills = function(m)
	for _, d in { { -0.25, -0.1, 0.55 }, { 0.2, 0.15, 0.6 }, { 0.05, -0.3, 0.4 } } do
		P(m, "s", d[3], d[3] * 0.45, d[3], d[1], d[3] * 0.12, d[2], rgb(120, 205, 90))
	end
end
B.ccity = function(m)
	blob(m, 1, 1, 0.02, 0, 0, rgb(160, 165, 175))
	cityBlock(m, 0, 0, 0.42, 16, 3)
end
B.criver = function(m)
	blob(m, 1, 1, 0.02, 0, 0, C.lime)
	for i = -3, 3 do
		P(m, "b", 0.08, 0.025, 0.3, i * 0.12, 0.012, 0.25 - math.abs(i) * 0.05, C.sky, i * 15)
	end
	P(m, "b", 0.12, 0.025, 0.5, 0, 0.012, -0.2, C.sky)
end
B.cdesert = function(m)
	blob(m, 1, 1, 0.02, 0, 0, rgb(240, 210, 140))
	for _, d in { { -0.2, 0.1 }, { 0.2, -0.2 }, { 0.25, 0.25 } } do
		P(m, "s", 0.3, 0.08, 0.15, d[1], 0.03, d[2], rgb(230, 190, 120), 30)
	end
	P(m, "w", 0.15, 0.15, 0.15, -0.1, 0.075, -0.25, rgb(220, 180, 100))
end
B.cvolcano = function(m)
	P(m, "c", 1, 0.15, 1, 0, 0.075, 0, rgb(110, 90, 80))
	P(m, "c", 0.7, 0.25, 0.7, 0, 0.27, 0, rgb(90, 75, 70))
	P(m, "c", 0.4, 0.2, 0.4, 0, 0.48, 0, rgb(80, 65, 60))
	neon(P(m, "c", 0.25, 0.03, 0.25, 0, 0.59, 0, C.orange))
	neon(P(m, "b", 0.05, 0.02, 0.4, 0.1, 0.35, 0.25, C.orange, 0, 50))
	P(m, "s", 0.3, 0.3, 0.3, 0, 0.8, 0, rgb(120, 120, 130)).Transparency = 0.4
end
B.cmetro = function(m)
	blob(m, 1, 1, 0.02, 0, 0, rgb(150, 155, 165))
	cityBlock(m, 0, 0, 0.45, 24, 4)
	P(m, "b", 0.08, 0.6, 0.08, 0, 0.3, 0, C.sky)
end
B.cswamp = function(m)
	blob(m, 1, 1, 0.02, 0, 0, rgb(100, 140, 80))
	for i = 1, 6 do
		blob(m, 0.18, 0.14, 0.025, math.cos(i) * 0.3, math.sin(i * 1.7) * 0.3, rgb(90, 130, 110))
	end
	for i = 1, 6 do
		treeBlob(m, math.cos(i * 2) * 0.35, math.sin(i * 2) * 0.35, 0.14, rgb(80, 120, 60))
	end
end
B.cjungle = function(m)
	blob(m, 1, 1, 0.02, 0, 0, rgb(50, 140, 60))
	for i = 1, 18 do
		local a, d = i * 2.4, 0.45 * math.sqrt(i / 18)
		treeBlob(m, math.cos(a) * d, math.sin(a) * d, 0.2, ({ rgb(40, 160, 70), rgb(70, 190, 60), rgb(30, 130, 60) })[(i % 3) + 1])
	end
	P(m, "b", 0.06, 0.025, 1, 0.1, 0.02, 0, C.sky, 20)
end
B.cglacier = function(m)
	blob(m, 1, 1, 0.04, 0, 0, rgb(220, 240, 255))
	P(m, "w", 0.5, 0.2, 0.3, -0.15, 0.1, 0.1, C.white)
	P(m, "w", 0.4, 0.15, 0.3, 0.2, 0.075, -0.15, rgb(200, 230, 250), 180)
end
B.ccanyon = function(m)
	P(m, "b", 1, 0.2, 0.42, 0, 0.1, -0.29, rgb(210, 120, 70))
	P(m, "b", 1, 0.2, 0.42, 0, 0.1, 0.29, rgb(200, 110, 65))
	P(m, "b", 1, 0.04, 0.16, 0, 0.02, 0, C.sky)
	P(m, "b", 1, 0.03, 0.42, 0, 0.21, -0.29, rgb(230, 150, 90))
	P(m, "b", 1, 0.03, 0.42, 0, 0.21, 0.29, rgb(225, 145, 85))
end
B.cmountains = function(m)
	for i = -2, 2 do
		local h = 0.5 + (2 - math.abs(i)) * 0.15
		P(m, "w", 0.25, h, 0.3, i * 0.2, h / 2, -0.15, rgb(140, 140, 155))
		P(m, "w", 0.25, h, 0.3, i * 0.2, h / 2, 0.15, rgb(120, 120, 135), 180)
		P(m, "w", 0.1, 0.12, 0.12, i * 0.2, h - 0.06, -0.06, C.white)
	end
end
B.cmegacity = function(m)
	blob(m, 1, 1, 0.02, 0, 0, rgb(140, 145, 160))
	cityBlock(m, 0, 0, 0.46, 34, 5)
	for _, x in { -0.1, 0.1 } do
		P(m, "b", 0.07, 0.75, 0.07, x, 0.375, 0, rgb(120, 180, 230))
	end
end
B.csea = function(m)
	blob(m, 1, 0.8, 0.02, 0, 0, rgb(240, 225, 160))
	blob(m, 0.92, 0.72, 0.03, 0, 0, rgb(60, 150, 225))
	P(m, "b", 0.06, 0.04, 0.12, 0.2, 0.04, 0, C.white)
end
B.cplateau = function(m)
	P(m, "c", 1, 0.25, 1, 0, 0.125, 0, rgb(190, 140, 90))
	P(m, "c", 0.85, 0.03, 0.85, 0, 0.26, 0, rgb(150, 200, 90))
	treeBlob(m, 0.2, 0.1, 0.18, C.green)
end
B.ccountry = function(m)
	blob(m, 1, 0.85, 0.02, 0, 0, C.lime)
	cityBlock(m, -0.2, -0.15, 0.2, 9, 6)
	cityBlock(m, 0.25, 0.2, 0.15, 6, 7)
	P(m, "b", 0.05, 0.025, 0.9, 0.05, 0.015, 0, C.sky, 25)
	for i = 1, 6 do
		treeBlob(m, math.cos(i) * 0.35, math.sin(i * 1.3) * 0.3, 0.12, C.green)
	end
	P(m, "w", 0.2, 0.2, 0.2, 0.3, 0.1, -0.25, rgb(140, 140, 155))
end

-- Планета (вид сверху на земной шар: суша, вода, облака)
B.pcloud = function(m)
	for _, d in { { 0, 0, 0.6 }, { -0.25, 0.1, 0.45 }, { 0.25, -0.05, 0.5 } } do
		P(m, "s", d[3], d[3] * 0.5, d[3], d[1], 0.3, d[2], C.white).Transparency = 0.1
	end
end
B.pisland = function(m)
	blob(m, 1, 0.8, 0.02, 0, 0, rgb(245, 225, 160))
	blob(m, 0.8, 0.6, 0.06, 0, 0, C.green)
	treeBlob(m, 0.1, 0.05, 0.3, C.leaf)
end
B.piceberg = function(m)
	P(m, "w", 0.8, 0.5, 0.6, 0, 0.25, 0, C.white)
	P(m, "b", 1, 0.08, 0.9, 0, 0.04, 0, rgb(200, 235, 255))
end
B.pstorm = function(m)
	P(m, "s", 1, 0.4, 1, 0, 0.4, 0, rgb(110, 115, 140)).Transparency = 0.1
	neon(P(m, "b", 0.05, 0.4, 0.05, 0.1, 0.2, 0, C.yellow, 0, 0, 20))
end
B.patoll = function(m)
	blob(m, 1, 1, 0.03, 0, 0, rgb(245, 225, 160))
	blob(m, 0.75, 0.75, 0.035, 0, 0, rgb(100, 210, 230))
	treeBlob(m, 0.42, 0, 0.12, C.leaf)
	treeBlob(m, -0.3, 0.3, 0.12, C.leaf)
end
B.ppeninsula = function(m)
	blob(m, 1, 0.5, 0.05, 0, -0.25, C.green)
	P(m, "s", 0.35, 0.05, 0.7, 0.1, 0.03, 0.2, C.green)
	cityBlock(m, 0, -0.25, 0.15, 5, 8)
end
B.pbigisland = function(m)
	blob(m, 1, 0.75, 0.03, 0, 0, rgb(245, 225, 160))
	blob(m, 0.88, 0.62, 0.06, 0, 0, C.green)
	P(m, "w", 0.25, 0.2, 0.2, 0.1, 0.16, 0, rgb(140, 140, 155))
	cityBlock(m, -0.25, 0.1, 0.12, 4, 9)
end
B.phurricane = function(m)
	P(m, "c", 1, 0.1, 1, 0, 0.3, 0, C.white).Transparency = 0.3
	P(m, "c", 0.65, 0.12, 0.65, 0, 0.32, 0, rgb(230, 235, 245)).Transparency = 0.2
	P(m, "c", 0.15, 0.13, 0.15, 0, 0.33, 0, rgb(70, 140, 220))
	for i = 0, 3 do
		P(m, "s", 0.5, 0.06, 0.15, math.cos(i * 1.57) * 0.3, 0.36, math.sin(i * 1.57) * 0.3, C.white, i * 90 + 30)
	end
end
B.parchipelago = function(m)
	for i = 1, 7 do
		local a, d = i * 2.4, 0.4 * math.sqrt(i / 7)
		blob(m, 0.22, 0.17, 0.05, math.cos(a) * d, math.sin(a) * d, if i % 2 == 0 then C.green else rgb(245, 225, 160))
	end
end
B.pdesert = function(m)
	blob(m, 1, 0.7, 0.04, 0, 0, rgb(240, 205, 130))
	for i = 1, 5 do
		P(m, "s", 0.25, 0.06, 0.1, math.cos(i) * 0.3, 0.05, math.sin(i * 2) * 0.2, rgb(225, 185, 110), i * 30)
	end
end
B.prainforest = function(m)
	blob(m, 1, 0.8, 0.04, 0, 0, rgb(40, 140, 60))
	for i = 1, 16 do
		local a, d = i * 2.4, 0.42 * math.sqrt(i / 16)
		treeBlob(m, math.cos(a) * d, math.sin(a) * d * 0.8, 0.16, ({ rgb(40, 170, 70), rgb(60, 190, 60) })[(i % 2) + 1])
	end
end
B.pice = function(m)
	blob(m, 1, 0.9, 0.08, 0, 0, rgb(235, 245, 255))
	P(m, "w", 0.4, 0.1, 0.3, 0.1, 0.13, 0, rgb(210, 235, 250))
end
B.prange = function(m)
	blob(m, 1, 0.6, 0.02, 0, 0, C.green)
	for i = -3, 3 do
		local h = 0.3 + (3 - math.abs(i)) * 0.06
		P(m, "w", 0.14, h, 0.2, i * 0.13, h / 2, -0.1, rgb(140, 140, 155))
		P(m, "w", 0.14, h, 0.2, i * 0.13, h / 2, 0.1, rgb(125, 125, 140), 180)
	end
end
B.psmallcont = function(m)
	blob(m, 1, 0.8, 0.04, 0, 0, C.green)
	blob(m, 0.4, 0.3, 0.05, -0.2, 0.15, rgb(240, 205, 130))
	cityBlock(m, 0.2, -0.1, 0.15, 6, 10)
	P(m, "w", 0.2, 0.18, 0.2, 0.25, 0.1, 0.25, rgb(140, 140, 155))
end
B.pcontinent = function(m)
	P(m, "s", 1, 0.08, 0.75, 0, 0.04, 0, C.green)
	P(m, "s", 0.45, 0.09, 0.35, -0.2, 0.045, -0.15, rgb(240, 205, 130))
	P(m, "s", 0.3, 0.1, 0.25, 0.25, 0.05, 0.15, rgb(50, 150, 60))
	cityBlock(m, 0.1, -0.1, 0.12, 6, 11)
	cityBlock(m, -0.25, 0.2, 0.1, 4, 12)
end
B.pocean = function(m)
	blob(m, 1, 1, 0.02, 0, 0, rgb(40, 120, 210))
	blob(m, 0.7, 0.7, 0.025, 0.05, 0, rgb(50, 140, 225))
	for i = 1, 5 do
		blob(m, 0.06, 0.04, 0.03, math.cos(i * 1.3) * 0.35, math.sin(i * 1.3) * 0.35, rgb(245, 225, 160))
	end
	P(m, "s", 0.25, 0.05, 0.15, -0.2, 0.15, 0.2, C.white).Transparency = 0.2
end
B.psupercont = function(m)
	P(m, "s", 1, 0.1, 0.9, 0, 0.05, 0, C.green)
	P(m, "s", 0.5, 0.11, 0.4, 0.2, 0.055, 0.15, rgb(240, 205, 130))
	P(m, "s", 0.4, 0.12, 0.3, -0.25, 0.06, -0.2, rgb(235, 245, 255))
	for i = 1, 4 do
		cityBlock(m, math.cos(i * 1.6) * 0.25, math.sin(i * 1.6) * 0.25, 0.08, 4, 12 + i)
	end
end

-- Солнечная система
B.sdebris = function(m)
	P(m, "b", 0.5, 0.2, 0.3, 0, 0.3, 0, C.gray, 30, 20)
	P(m, "b", 0.6, 0.02, 0.25, 0.15, 0.32, 0, C.blue, 30, 20)
	P(m, "b", 0.3, 0.15, 0.2, -0.3, 0.25, 0.2, rgb(120, 120, 130), 70)
end
B.sasteroid = function(m)
	P(m, "s", 1, 0.7, 0.8, 0, 0.4, 0, rgb(140, 125, 115))
	P(m, "s", 0.2, 0.05, 0.2, 0.15, 0.73, 0.1, rgb(110, 100, 95))
end
B.ssatellite = function(m)
	P(m, "b", 0.3, 0.3, 0.3, 0, 0.4, 0, rgb(220, 200, 120))
	P(m, "b", 1, 0.02, 0.25, 0, 0.4, 0, C.blue)
	P(m, "c", 0.25, 0.05, 0.25, 0, 0.6, 0, C.white)
end
B.scomet = function(m)
	P(m, "s", 0.3, 0.3, 0.3, 0, 0.4, 0.35, rgb(200, 220, 240))
	neon(P(m, "s", 0.25, 0.2, 0.9, 0, 0.4, -0.1, rgb(150, 220, 255)), 0.5)
end
B.sstation = function(m)
	P(m, "c", 0.25, 0.8, 0.25, 0, 0.4, 0, C.white, 0, 90)
	P(m, "b", 1, 0.02, 0.3, 0, 0.4, 0.2, C.blue)
	P(m, "b", 1, 0.02, 0.3, 0, 0.4, -0.2, C.blue)
	P(m, "s", 0.3, 0.3, 0.3, 0, 0.4, 0, C.gray)
end
B.smoonlet = function(m)
	P(m, "s", 1, 1, 1, 0, 0.5, 0, rgb(180, 175, 170))
	P(m, "s", 0.25, 0.1, 0.25, 0.2, 0.95, 0.1, rgb(150, 145, 140))
end
B.sbigrock = function(m)
	P(m, "s", 1, 0.75, 0.85, 0, 0.42, 0, rgb(130, 115, 105))
	P(m, "s", 0.5, 0.4, 0.45, 0.3, 0.6, -0.1, rgb(120, 105, 100))
end
B.smoon = function(m)
	planet(m, rgb(210, 210, 215))
	for _, d in { { 0.2, 0.15 }, { -0.25, -0.1 }, { 0.05, -0.3 } } do
		P(m, "s", 0.22, 0.05, 0.22, d[1], 0.97, d[2], rgb(180, 180, 190))
	end
end
B.smercury = function(m)
	planet(m, rgb(170, 150, 140))
end
B.smars = function(m)
	planet(m, rgb(220, 110, 70), { rgb(200, 95, 60), rgb(235, 130, 85) })
	P(m, "s", 0.3, 0.06, 0.3, 0, 1.0, 0, C.white)
end
B.svenus = function(m)
	planet(m, rgb(240, 200, 120), { rgb(250, 215, 140), rgb(230, 185, 100) })
end
B.searth = function(m)
	planet(m, rgb(60, 140, 230))
	P(m, "s", 0.5, 0.08, 0.4, -0.1, 0.97, 0.05, C.green)
	P(m, "s", 0.25, 0.06, 0.3, 0.25, 0.95, -0.2, C.green)
	P(m, "s", 0.4, 0.04, 0.15, 0.05, 1.0, -0.2, C.white).Transparency = 0.2
end
B.sneptune = function(m)
	planet(m, rgb(60, 100, 230), { rgb(80, 120, 240), rgb(50, 90, 210) })
end
B.suranus = function(m)
	planet(m, rgb(150, 220, 230), nil, rgb(200, 240, 245))
end
B.ssaturn = function(m)
	planet(m, rgb(230, 200, 140), { rgb(240, 215, 160), rgb(215, 180, 120), rgb(235, 205, 150) }, rgb(220, 200, 160))
end
B.sjupiter = function(m)
	planet(m, rgb(220, 170, 120), { rgb(200, 140, 100), rgb(240, 210, 170), rgb(190, 120, 90), rgb(235, 200, 160) })
	P(m, "s", 0.2, 0.05, 0.12, 0.25, 0.55, 0.42, rgb(200, 90, 70))
end
B.ssun = function(m)
	star(m, rgb(255, 200, 60), 1)
end

-- Галактика
B.grock = function(m)
	planet(m, rgb(120, 110, 140))
end
B.gdwarf = function(m)
	star(m, rgb(255, 110, 80), 0.7)
end
B.gstar = function(m)
	star(m, rgb(255, 220, 100), 0.7)
end
B.gbluestar = function(m)
	star(m, rgb(130, 180, 255), 0.7)
end
B.gpulsar = function(m)
	star(m, rgb(200, 230, 255), 0.4)
	neon(P(m, "c", 0.08, 1.2, 0.08, 0, 0.3, 0, rgb(180, 220, 255)), 0.3)
end
B.gsystem = function(m)
	star(m, rgb(255, 220, 100), 0.3)
	for i = 1, 4 do
		local a = i * 1.7
		P(m, "s", 0.08 + i * 0.02, 0.08 + i * 0.02, 0.08 + i * 0.02, math.cos(a) * (0.15 + i * 0.08), 0.2, math.sin(a) * (0.15 + i * 0.08), ({ C.red, C.blue, C.orange, C.sky })[i])
	end
end
B.gredgiant = function(m)
	star(m, rgb(255, 90, 60), 0.6)
end
local function nebula(m: M, cols: { Color3 })
	for i = 1, 8 do
		local a, d = i * 2.4, 0.35 * math.sqrt(i / 8)
		neon(P(m, "s", 0.45, 0.25, 0.4, math.cos(a) * d, 0.2, math.sin(a) * d, cols[(i % #cols) + 1]), 0.55)
	end
	scatterStars(m, 6, 0.4, { C.white }, 3)
end
B.gnebula = function(m)
	nebula(m, { rgb(90, 160, 255), rgb(150, 100, 255), rgb(80, 220, 230) })
end
B.gcluster = function(m)
	scatterStars(m, 22, 0.45, { C.white, rgb(255, 230, 150), rgb(170, 200, 255) }, 1)
end
B.gblackhole = function(m)
	P(m, "s", 0.4, 0.4, 0.4, 0, 0.25, 0, C.black)
	neon(P(m, "c", 1, 0.03, 1, 0, 0.25, 0, rgb(255, 150, 60), 0, 15), 0.2)
	P(m, "c", 0.55, 0.035, 0.55, 0, 0.25, 0, C.black, 0, 15)
end
B.gpinknebula = function(m)
	nebula(m, { rgb(255, 120, 200), rgb(255, 160, 120), rgb(200, 100, 255) })
end
B.gglobular = function(m)
	scatterStars(m, 40, 0.45, { rgb(255, 230, 160), C.white, rgb(255, 200, 120) }, 2)
	neon(P(m, "s", 0.25, 0.2, 0.25, 0, 0.15, 0, rgb(255, 240, 200)), 0.3)
end
B.gsupernova = function(m)
	neon(P(m, "s", 0.3, 0.3, 0.3, 0, 0.3, 0, C.white))
	neon(P(m, "s", 0.7, 0.7, 0.7, 0, 0.3, 0, rgb(255, 180, 90)), 0.6)
	neon(P(m, "s", 1, 1, 1, 0, 0.3, 0, rgb(255, 100, 140)), 0.85)
end
B.garm = function(m)
	for i = 1, 26 do
		local t = i / 26
		local ang = t * 2.5
		local d = 0.1 + t * 0.4
		neon(P(m, "s", 0.07, 0.04, 0.07, math.cos(ang) * d, 0.05, math.sin(ang) * d, (rgb(150, 190, 255)):Lerp(rgb(255, 210, 160), t)))
	end
	neon(P(m, "b", 0.15, 0.02, 1, 0, 0.02, 0, rgb(120, 140, 255), 40), 0.8)
end
B.gcore = function(m)
	spiral(m, rgb(255, 230, 170), rgb(170, 190, 255), 2, 1)
	neon(P(m, "s", 0.35, 0.25, 0.35, 0, 0.12, 0, rgb(255, 240, 200)), 0.2)
end

-- Вселенная
B.udwarfgal = function(m)
	scatterStars(m, 14, 0.4, { rgb(200, 210, 255), C.white }, 4)
	neon(P(m, "s", 0.2, 0.08, 0.2, 0, 0.08, 0, rgb(230, 230, 255)), 0.3)
end
B.uspiral = function(m)
	spiral(m, rgb(255, 230, 170), rgb(150, 180, 255), 2, 1)
end
B.uelliptical = function(m)
	neon(P(m, "s", 1, 0.45, 0.7, 0, 0.25, 0, rgb(255, 220, 170)), 0.45)
	neon(P(m, "s", 0.5, 0.25, 0.35, 0, 0.25, 0, rgb(255, 240, 210)), 0.1)
end
B.uquasar = function(m)
	neon(P(m, "s", 0.25, 0.25, 0.25, 0, 0.3, 0, C.white))
	neon(P(m, "c", 0.9, 0.03, 0.9, 0, 0.3, 0, rgb(255, 160, 80)), 0.3)
	neon(P(m, "c", 0.06, 1.4, 0.06, 0, 0.3, 0, rgb(160, 200, 255)), 0.2)
end
B.uring = function(m)
	for i = 1, 20 do
		local a = i / 20 * math.pi * 2
		neon(P(m, "s", 0.12, 0.05, 0.12, math.cos(a) * 0.42, 0.05, math.sin(a) * 0.42, rgb(140, 190, 255)))
	end
	neon(P(m, "s", 0.18, 0.1, 0.18, 0, 0.08, 0, rgb(255, 220, 160)))
end
B.ugroup = function(m)
	for i = 1, 5 do
		local a = i * 1.26
		local g = Instance.new("Model")
		spiral(g, rgb(255, 230, 170), ({ rgb(150, 180, 255), rgb(255, 150, 200), rgb(170, 255, 200) })[(i % 3) + 1], 2, 0.3)
		g:PivotTo(CFrame.new(math.cos(a) * 0.32, 0, math.sin(a) * 0.32) * CFrame.Angles(0, a, 0))
		for _, d in g:GetChildren() do
			d.Parent = m
		end
	end
end
B.ucluster = function(m)
	scatterStars(m, 30, 0.46, { rgb(255, 220, 170), rgb(170, 200, 255), rgb(255, 170, 220) }, 5)
	for _, d in m:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			d.Size = d.Size * 1.8
		end
	end
end
B.ufilament = function(m)
	for i = 1, 24 do
		local t = i / 24
		neon(P(m, "s", 0.06, 0.05, 0.06, -0.5 + t, 0.08, math.sin(t * 7) * 0.2, rgb(150, 170, 255):Lerp(rgb(255, 170, 230), t)))
	end
	neon(P(m, "b", 1, 0.02, 0.1, 0, 0.03, 0, rgb(120, 130, 255)), 0.8)
end
B.usuper = function(m)
	for i = 1, 6 do
		local a, d = i * 2.4, 0.35 * math.sqrt(i / 6)
		local g = Instance.new("Model")
		scatterStars(g, 10, 0.12, { rgb(255, 220, 170), rgb(170, 200, 255) }, i)
		g:PivotTo(CFrame.new(math.cos(a) * d, 0, math.sin(a) * d))
		for _, x in g:GetChildren() do
			x.Parent = m
		end
	end
end
B.uwall = function(m)
	for i = 1, 30 do
		local t = i / 30
		neon(P(m, "s", 0.08, 0.06, 0.08, -0.5 + t, 0.1 + math.sin(i) * 0.05, math.cos(t * 9) * 0.08, rgb(200, 180, 255)))
	end
	neon(P(m, "b", 1, 0.04, 0.2, 0, 0.05, 0, rgb(150, 120, 255)), 0.75)
end
B.uweb = function(m)
	for i = 1, 6 do
		neon(P(m, "b", 0.9, 0.02, 0.03, 0, 0.05, 0, rgb(150, 160, 255), i * 30), 0.5)
	end
	scatterStars(m, 20, 0.45, { rgb(255, 210, 170), C.white }, 6)
end
B.uvoid = function(m)
	P(m, "c", 1, 0.02, 1, 0, 0.01, 0, rgb(10, 10, 20))
	for i = 1, 16 do
		local a = i / 16 * math.pi * 2
		neon(P(m, "s", 0.06, 0.05, 0.06, math.cos(a) * 0.48, 0.05, math.sin(a) * 0.48, rgb(160, 150, 255)))
	end
end
B.ubigbang = function(m)
	neon(P(m, "s", 0.3, 0.3, 0.3, 0, 0.3, 0, C.white))
	for i, c in { rgb(255, 220, 120), rgb(255, 140, 200), rgb(140, 180, 255) } do
		neon(P(m, "s", 0.3 + i * 0.23, 0.3 + i * 0.23, 0.3 + i * 0.23, 0, 0.3, 0, c), 0.6 + i * 0.1)
	end
end

-- в этих моделях повороты пишутся в порядке (наклон X, поворот Y, наклон Z)
local function R(m: M, shape: string, sx, sy, sz, px, py, pz, color: Color3, rx: number?, ry: number?, rz: number?)
	return P(m, shape, sx, sy, sz, px, py, pz, color, ry, rx, rz)
end
-- ===== Улучшенные модели (узнаваемость) и новые виды =====

-- нуб в стиле Roblox: shirt/pants/head задают цвета
local function noob(m: M, head: Color3, shirt: Color3, pants: Color3)
	R(m, "b", 0.17, 0.42, 0.2, -0.09, 0.21, 0, pants)
	R(m, "b", 0.17, 0.42, 0.2, 0.09, 0.21, 0, pants)
	R(m, "b", 0.36, 0.4, 0.2, 0, 0.62, 0, shirt)
	R(m, "b", 0.16, 0.4, 0.18, -0.27, 0.62, 0, head)
	R(m, "b", 0.16, 0.4, 0.18, 0.27, 0.62, 0, head)
	R(m, "c", 0.26, 0.22, 0.26, 0, 0.94, 0, head)
	-- лицо: глаза и улыбка на +Z
	R(m, "b", 0.03, 0.05, 0.01, -0.05, 0.97, 0.13, C.black)
	R(m, "b", 0.03, 0.05, 0.01, 0.05, 0.97, 0.13, C.black)
	R(m, "b", 0.09, 0.02, 0.01, 0, 0.9, 0.13, C.black)
end

B.person = function(m)
	local shirts = { C.red, C.blue, C.green, C.yellow, C.purple, C.orange, C.pink, C.white }
	local pants = { C.dark, C.blue, C.brown, rgb(60, 70, 120) }
	local skins = { rgb(255, 220, 180), rgb(240, 190, 140), rgb(200, 140, 100), rgb(140, 95, 70) }
	noob(m, skins[math.random(1, #skins)], shirts[math.random(1, #shirts)], pants[math.random(1, #pants)])
	R(m, "b", 0.28, 0.08, 0.28, 0, 1.08, -0.01, ({ C.brown, C.black, C.yellow, rgb(200, 90, 40) })[math.random(1, 4)])
end
B.noob = function(m)
	noob(m, rgb(245, 205, 50), rgb(15, 120, 220), rgb(80, 170, 70))
end

B.sugar = function(m)
	R(m, "b", 0.8, 0.8, 0.8, 0, 0.42, 0, C.white, 20, 35, 10)
	R(m, "b", 0.4, 0.4, 0.4, 0.15, 0.62, 0.1, rgb(235, 245, 255), 40, 10, 30)
end
B.sugarcube = function(m)
	R(m, "b", 0.85, 0.85, 0.85, 0, 0.425, 0, C.white, 0, 15, 0)
	for _, d in { { -0.2, 0.86, -0.2 }, { 0.2, 0.86, 0.15 }, { -0.1, 0.86, 0.25 }, { 0.25, 0.86, -0.25 } } do
		R(m, "b", 0.1, 0.03, 0.1, d[1], d[2], d[3], rgb(225, 230, 240), 0, 15, 0)
	end
end
B.seed = function(m)
	R(m, "s", 0.5, 0.25, 1, 0, 0.12, 0, rgb(40, 40, 45))
	R(m, "s", 0.1, 0.26, 0.9, -0.12, 0.13, 0, C.white)
	R(m, "s", 0.1, 0.26, 0.9, 0.12, 0.13, 0, C.white)
end
B.crumb = function(m)
	R(m, "b", 1, 0.5, 0.75, 0, 0.25, 0, rgb(250, 225, 170), 10, 20, 5)
	R(m, "b", 1.02, 0.18, 0.77, 0, 0.47, 0, rgb(190, 120, 60), 10, 20, 5)
	R(m, "b", 0.15, 0.15, 0.15, 0.25, 0.32, 0.3, rgb(240, 210, 150))
end
B.cheese = function(m)
	R(m, "w", 0.7, 0.55, 1, 0, 0.275, 0, rgb(255, 210, 60))
	for _, d in { { -0.36, 0.2, 0.2 }, { -0.36, 0.38, -0.2 }, { 0.36, 0.15, -0.1 }, { 0.36, 0.3, 0.25 } } do
		R(m, "c", 0.14, 0.02, 0.14, d[1], d[2], d[3], rgb(220, 170, 30), 0, 0, 90)
	end
end
B.strawberry = function(m)
	R(m, "s", 0.85, 0.75, 0.85, 0, 0.45, 0, C.red)
	R(m, "w", 0.6, 0.35, 0.6, 0, 0.12, 0, C.red, 180, 0, 0)
	for i = 1, 8 do
		local a = i * 0.8
		R(m, "b", 0.05, 0.08, 0.05, math.cos(a) * 0.38, 0.35 + (i % 3) * 0.12, math.sin(a) * 0.38, C.yellow)
	end
	for i = 0, 4 do
		local a = i * math.pi * 2 / 5
		R(m, "b", 0.1, 0.04, 0.32, math.cos(a) * 0.12, 0.84, math.sin(a) * 0.12, C.green, 0, math.deg(-a) + 90, 0)
	end
end
B.candy = function(m)
	R(m, "s", 0.45, 0.45, 0.55, 0, 0.23, 0, C.pink)
	R(m, "b", 0.47, 0.08, 0.57, 0, 0.23, 0, C.white)
	R(m, "w", 0.35, 0.35, 0.22, 0, 0.23, 0.38, C.pink, 0, 0, 0)
	R(m, "w", 0.35, 0.35, 0.22, 0, 0.23, -0.38, C.pink, 0, 180, 0)
end
B.leaf = function(m)
	R(m, "s", 0.6, 0.06, 1, 0, 0.05, 0.05, rgb(120, 205, 80), 0, 0, 0)
	R(m, "b", 0.03, 0.04, 1, 0, 0.09, 0, rgb(80, 150, 50))
	for i = -1, 1 do
		R(m, "b", 0.25, 0.03, 0.02, 0.1, 0.09, i * 0.22, rgb(80, 150, 50), 0, -35, 0)
		R(m, "b", 0.25, 0.03, 0.02, -0.1, 0.09, i * 0.22, rgb(80, 150, 50), 0, 35, 0)
	end
end
B.book = function(m)
	R(m, "b", 0.78, 0.2, 1, 0, 0.1, 0, C.red)
	R(m, "b", 0.7, 0.16, 0.96, 0.05, 0.1, 0, C.white)
	R(m, "b", 0.78, 0.03, 1, 0, 0.215, 0, rgb(240, 70, 70))
	R(m, "b", 0.35, 0.01, 0.3, 0, 0.232, 0.1, C.yellow)
	R(m, "b", 0.08, 0.21, 1.01, -0.36, 0.1, 0, rgb(190, 40, 40))
end
B.shoe = function(m)
	R(m, "b", 0.42, 0.1, 1, 0, 0.05, 0, C.white)
	R(m, "b", 0.4, 0.22, 0.55, 0, 0.21, -0.2, C.blue)
	R(m, "s", 0.4, 0.3, 0.55, 0, 0.1, 0.2, C.blue)
	R(m, "b", 0.38, 0.14, 0.12, 0, 0.36, -0.42, C.blue)
	for i = 0, 2 do
		R(m, "b", 0.3, 0.025, 0.04, 0, 0.3 - i * 0.03, -0.05 + i * 0.1, C.white, -20, 0, 0)
	end
	R(m, "b", 0.42, 0.04, 0.3, 0, 0.12, -0.3, C.red)
end
B.cat = function(m)
	local c = ({ rgb(250, 170, 80), rgb(80, 80, 90), C.white, rgb(200, 150, 100) })[math.random(1, 4)]
	R(m, "s", 0.45, 0.4, 0.8, 0, 0.3, -0.05, c)
	R(m, "s", 0.42, 0.38, 0.38, 0, 0.55, 0.38, c)
	R(m, "w", 0.12, 0.16, 0.1, -0.12, 0.78, 0.36, c)
	R(m, "w", 0.12, 0.16, 0.1, 0.12, 0.78, 0.36, c)
	R(m, "b", 0.06, 0.08, 0.02, -0.08, 0.59, 0.565, C.black)
	R(m, "b", 0.06, 0.08, 0.02, 0.08, 0.59, 0.565, C.black)
	R(m, "b", 0.05, 0.04, 0.02, 0, 0.53, 0.57, C.pink)
	for _, x in { -0.12, 0.12 } do
		for _, z in { -0.3, 0.2 } do
			R(m, "b", 0.09, 0.18, 0.09, x, 0.09, z, c)
		end
	end
	R(m, "b", 0.06, 0.06, 0.4, 0, 0.55, -0.55, c, 50, 0, 0)
end
B.cone = function(m)
	R(m, "b", 0.9, 0.06, 0.9, 0, 0.03, 0, C.orange)
	R(m, "c", 0.6, 0.25, 0.6, 0, 0.18, 0, C.orange)
	R(m, "c", 0.52, 0.12, 0.52, 0, 0.36, 0, C.white)
	R(m, "c", 0.42, 0.22, 0.42, 0, 0.53, 0, C.orange)
	R(m, "c", 0.33, 0.1, 0.33, 0, 0.69, 0, C.white)
	R(m, "c", 0.25, 0.25, 0.25, 0, 0.86, 0, C.orange)
end
B.kiosk = function(m)
	R(m, "b", 0.85, 0.45, 0.5, 0, 0.35, 0, C.white)
	R(m, "b", 0.86, 0.1, 0.51, 0, 0.5, 0, C.pink)
	R(m, "c", 0.3, 0.06, 0.3, -0.3, 0.12, 0.26, C.black, 90)
	R(m, "c", 0.3, 0.06, 0.3, 0.3, 0.12, -0.26, C.black, 90)
	R(m, "b", 0.04, 0.6, 0.04, 0, 0.85, 0, C.dark)
	for i = 0, 5 do
		local a = i * math.pi / 3
		R(m, "w", 0.45, 0.2, 0.5, math.cos(a) * 0.22, 1.2, math.sin(a) * 0.22, if i % 2 == 0 then C.pink else C.white, 0, math.deg(-a) - 90, 0)
	end
	R(m, "c", 0.1, 0.25, 0.1, -0.2, 0.68, 0.1, rgb(230, 180, 120))
	R(m, "s", 0.16, 0.16, 0.16, -0.2, 0.85, 0.1, C.pink)
end

-- новые: еда и мелочь
B.sprinkle = function(m)
	R(m, "s", 0.3, 0.3, 1, 0, 0.15, 0, ({ C.pink, C.blue, C.yellow, C.green })[math.random(1, 4)])
end
B.popcorn = function(m)
	for _, d in { { 0, 0.3, 0, 0.6 }, { -0.25, 0.25, 0.1, 0.45 }, { 0.22, 0.28, -0.12, 0.5 }, { 0.05, 0.55, 0.05, 0.4 } } do
		R(m, "s", d[4], d[4], d[4], d[1], d[2], d[3], rgb(255, 250, 230))
	end
	R(m, "s", 0.25, 0.2, 0.25, 0.1, 0.1, 0.2, rgb(240, 200, 100))
end
B.chip = function(m)
	R(m, "s", 1, 0.12, 0.85, 0, 0.15, 0, rgb(245, 205, 100), 15, 0, 10)
	R(m, "s", 0.15, 0.13, 0.15, 0.2, 0.17, 0.1, rgb(220, 160, 70), 15, 0, 10)
end
B.marble = function(m)
	R(m, "s", 1, 1, 1, 0, 0.5, 0, rgb(120, 200, 255)).Transparency = 0.25
	R(m, "s", 0.5, 0.5, 0.2, 0, 0.5, 0, C.red)
end
B.worm = function(m)
	for i = 0, 5 do
		R(m, "s", 0.28, 0.25, 0.28, math.sin(i * 0.9) * 0.15, 0.13, -0.4 + i * 0.16, rgb(240, 140, 150))
	end
	R(m, "b", 0.04, 0.05, 0.02, -0.05, 0.2, 0.42, C.black)
	R(m, "b", 0.04, 0.05, 0.02, 0.05, 0.2, 0.42, C.black)
end
B.bee = function(m)
	R(m, "s", 0.5, 0.45, 0.75, 0, 0.3, 0, C.yellow)
	R(m, "b", 0.51, 0.46, 0.1, 0, 0.3, 0, C.black)
	R(m, "b", 0.51, 0.46, 0.1, 0, 0.3, -0.22, C.black)
	R(m, "s", 0.35, 0.35, 0.35, 0, 0.32, 0.38, C.black)
	R(m, "s", 0.6, 0.05, 0.35, -0.3, 0.55, 0, rgb(220, 240, 255), 0, 20, 20).Transparency = 0.3
	R(m, "s", 0.6, 0.05, 0.35, 0.3, 0.55, 0, rgb(220, 240, 255), 0, -20, -20).Transparency = 0.3
	R(m, "w", 0.08, 0.15, 0.08, 0, 0.3, -0.42, C.black, 90, 0, 0)
end
B.spider = function(m)
	R(m, "s", 0.45, 0.35, 0.5, 0, 0.25, -0.12, rgb(50, 40, 50))
	R(m, "s", 0.3, 0.25, 0.3, 0, 0.22, 0.25, rgb(60, 50, 60))
	for i = -1, 2 do
		R(m, "b", 1, 0.04, 0.04, 0, 0.18, i * 0.1, rgb(40, 30, 40), 0, i * 12, 0)
	end
	R(m, "b", 0.05, 0.05, 0.02, -0.06, 0.28, 0.4, C.white)
	R(m, "b", 0.05, 0.05, 0.02, 0.06, 0.28, 0.4, C.white)
end
B.legobrick = function(m)
	local c = ({ C.red, C.blue, C.yellow, C.green })[math.random(1, 4)]
	R(m, "b", 0.5, 0.35, 1, 0, 0.175, 0, c)
	for _, z in { -0.25, 0.25 } do
		for _, x in { -0.12, 0.12 } do
			R(m, "c", 0.16, 0.08, 0.16, x, 0.39, z, c)
		end
	end
end
B.crayon = function(m)
	local c = ({ C.red, C.blue, C.green, C.purple, C.orange })[math.random(1, 5)]
	R(m, "c", 0.2, 0.8, 0.2, 0, 0.1, -0.05, c, 90, 0, 0)
	R(m, "c", 0.21, 0.5, 0.21, 0, 0.1, -0.05, C.white, 90, 0, 0)
	R(m, "w", 0.18, 0.18, 0.2, 0, 0.1, 0.43, c, 0, 0, 0)
end
B.caterpillar = function(m)
	for i = 0, 6 do
		R(m, "s", 0.25, 0.25, 0.25, math.sin(i * 1.1) * 0.06, 0.13, -0.45 + i * 0.14, if i % 2 == 0 then C.lime else C.green)
	end
	R(m, "s", 0.3, 0.3, 0.3, 0, 0.18, 0.5, C.green)
	R(m, "b", 0.03, 0.15, 0.03, -0.08, 0.38, 0.52, C.black)
	R(m, "b", 0.03, 0.15, 0.03, 0.08, 0.38, 0.52, C.black)
end
B.key = function(m)
	R(m, "c", 0.45, 0.06, 0.45, 0, 0.03, -0.3, rgb(240, 200, 80))
	R(m, "c", 0.2, 0.07, 0.2, 0, 0.03, -0.3, C.black)
	R(m, "b", 0.1, 0.06, 0.6, 0, 0.03, 0.18, rgb(240, 200, 80))
	R(m, "b", 0.12, 0.06, 0.06, 0.1, 0.03, 0.4, rgb(240, 200, 80))
	R(m, "b", 0.1, 0.06, 0.06, 0.09, 0.03, 0.28, rgb(240, 200, 80))
end
B.donut = function(m)
	R(m, "c", 1, 0.32, 1, 0, 0.16, 0, rgb(215, 160, 90))
	R(m, "c", 0.95, 0.1, 0.95, 0, 0.33, 0, C.pink)
	R(m, "c", 0.32, 0.36, 0.32, 0, 0.18, 0, rgb(100, 210, 120))
	for i = 1, 7 do
		local a = i * 0.9
		R(m, "b", 0.1, 0.03, 0.04, math.cos(a) * 0.32, 0.39, math.sin(a) * 0.32, ({ C.yellow, C.blue, C.white })[(i % 3) + 1], 0, i * 40, 0)
	end
end
B.butterfly = function(m)
	local c = ({ C.orange, C.blue, C.pink, C.yellow })[math.random(1, 4)]
	R(m, "s", 0.1, 0.1, 0.5, 0, 0.2, 0, C.black)
	R(m, "s", 0.45, 0.04, 0.4, -0.25, 0.25, 0.1, c, 0, 0, 25)
	R(m, "s", 0.45, 0.04, 0.4, 0.25, 0.25, 0.1, c, 0, 0, -25)
	R(m, "s", 0.35, 0.04, 0.3, -0.2, 0.22, -0.22, c:Lerp(Color3.new(1, 1, 1), 0.3), 0, 0, 25)
	R(m, "s", 0.35, 0.04, 0.3, 0.2, 0.22, -0.22, c:Lerp(Color3.new(1, 1, 1), 0.3), 0, 0, -25)
	R(m, "s", 0.12, 0.05, 0.12, -0.28, 0.27, 0.12, C.black)
	R(m, "s", 0.12, 0.05, 0.12, 0.28, 0.27, 0.12, C.black)
end
B.lollipop = function(m)
	R(m, "c", 0.06, 0.1, 0.06, 0, 0.03, -0.15, C.white, 90, 0, 0)
	R(m, "b", 0.05, 0.05, 0.55, 0, 0.03, -0.2, C.white)
	R(m, "c", 0.6, 0.12, 0.6, 0, 0.06, 0.25, C.pink)
	R(m, "c", 0.4, 0.13, 0.4, 0, 0.065, 0.25, C.white)
	R(m, "c", 0.22, 0.14, 0.22, 0, 0.07, 0.25, C.purple)
end
B.sodacan = function(m)
	local c = ({ C.red, C.blue, C.green, C.orange })[math.random(1, 4)]
	R(m, "c", 0.55, 1, 0.55, 0, 0.5, 0, c)
	R(m, "c", 0.56, 0.25, 0.56, 0, 0.5, 0, C.white)
	R(m, "c", 0.5, 0.04, 0.5, 0, 1.01, 0, C.gray)
end
B.pizza = function(m)
	R(m, "w", 0.9, 0.08, 1, 0, 0.04, 0, rgb(250, 210, 100), 0, 180, 0)
	R(m, "b", 0.9, 0.12, 0.12, 0, 0.06, -0.47, rgb(210, 150, 70))
	for _, d in { { -0.15, -0.2 }, { 0.15, -0.25 }, { 0, 0.05 }, { -0.08, 0.25 } } do
		R(m, "c", 0.16, 0.03, 0.16, d[1], 0.09, d[2], C.red)
	end
end
B.sunglasses = function(m)
	R(m, "c", 0.4, 0.06, 0.32, -0.25, 0.04, 0.1, C.black)
	R(m, "c", 0.4, 0.06, 0.32, 0.25, 0.04, 0.1, C.black)
	R(m, "b", 0.12, 0.04, 0.04, 0, 0.05, 0.18, C.black)
	R(m, "b", 0.04, 0.04, 0.6, -0.44, 0.03, -0.2, C.black)
	R(m, "b", 0.04, 0.04, 0.6, 0.44, 0.03, -0.2, C.black)
end
B.mouse = function(m)
	R(m, "s", 0.45, 0.4, 0.75, 0, 0.2, 0, C.gray)
	R(m, "s", 0.3, 0.3, 0.35, 0, 0.22, 0.4, C.gray)
	R(m, "c", 0.2, 0.03, 0.2, -0.13, 0.4, 0.35, C.pink, 90, 0, 0)
	R(m, "c", 0.2, 0.03, 0.2, 0.13, 0.4, 0.35, C.pink, 90, 0, 0)
	R(m, "s", 0.06, 0.06, 0.06, 0, 0.22, 0.58, C.pink)
	R(m, "b", 0.03, 0.03, 0.5, 0, 0.08, -0.55, C.pink, 10, 0, 0)
end
B.icecream = function(m)
	R(m, "w", 0.3, 0.6, 0.3, 0, 0.3, 0.15, rgb(230, 180, 110), 180, 0, 0)
	R(m, "w", 0.3, 0.6, 0.3, 0, 0.3, -0.15, rgb(215, 165, 95), 180, 180, 0)
	R(m, "s", 0.55, 0.45, 0.55, 0, 0.75, 0, C.pink)
	R(m, "s", 0.45, 0.38, 0.45, 0, 1.05, 0, rgb(250, 240, 220))
	R(m, "s", 0.12, 0.12, 0.12, 0, 1.28, 0, C.red)
end
B.burger = function(m)
	R(m, "s", 1, 0.35, 1, 0, 0.12, 0, rgb(220, 160, 80))
	R(m, "c", 0.95, 0.12, 0.95, 0, 0.3, 0, rgb(110, 60, 40))
	R(m, "c", 1.02, 0.05, 1.02, 0, 0.38, 0, C.yellow)
	R(m, "c", 1.04, 0.05, 1.04, 0, 0.42, 0, C.green)
	R(m, "c", 0.9, 0.05, 0.9, 0, 0.46, 0, C.red)
	R(m, "s", 1, 0.45, 1, 0, 0.55, 0, rgb(230, 170, 85))
	for i = 1, 5 do
		R(m, "s", 0.06, 0.03, 0.1, math.cos(i * 1.3) * 0.25, 0.77, math.sin(i * 1.3) * 0.25, rgb(255, 245, 220))
	end
end
B.frog = function(m)
	local g = rgb(80, 200, 80)
	R(m, "s", 0.7, 0.45, 0.8, 0, 0.25, 0, g)
	R(m, "s", 0.22, 0.22, 0.22, -0.18, 0.5, 0.25, g)
	R(m, "s", 0.22, 0.22, 0.22, 0.18, 0.5, 0.25, g)
	R(m, "s", 0.12, 0.12, 0.08, -0.18, 0.53, 0.34, C.black)
	R(m, "s", 0.12, 0.12, 0.08, 0.18, 0.53, 0.34, C.black)
	R(m, "b", 0.4, 0.03, 0.03, 0, 0.25, 0.4, rgb(40, 120, 40))
	R(m, "s", 0.25, 0.15, 0.45, -0.38, 0.08, -0.2, g)
	R(m, "s", 0.25, 0.15, 0.45, 0.38, 0.08, -0.2, g)
end
B.banana = function(m)
	for i = 0, 4 do
		local a = (i - 2) * 0.35
		R(m, "s", 0.25, 0.25, 0.3, math.sin(a) * 0.1 - 0.1, 0.13, a * 0.6, C.yellow)
	end
	R(m, "b", 0.08, 0.08, 0.1, -0.1, 0.13, 0.66, C.brown)
end
B.phone = function(m)
	R(m, "b", 0.55, 0.08, 1, 0, 0.04, 0, C.black)
	R(m, "b", 0.48, 0.02, 0.88, 0, 0.09, 0, rgb(70, 160, 240))
	for i = 0, 3 do
		R(m, "b", 0.1, 0.02, 0.1, -0.15 + i * 0.1, 0.1, 0.25, ({ C.red, C.yellow, C.green, C.pink })[i + 1])
	end
end
B.hedgehog = function(m)
	R(m, "s", 0.75, 0.55, 0.9, 0, 0.27, -0.05, rgb(120, 90, 70))
	for i = 1, 14 do
		local a, b = i * 0.9, (i % 4) * 0.35
		R(m, "w", 0.08, 0.2, 0.08, math.cos(a) * 0.28, 0.42 + b * 0.15, -0.1 + math.sin(a) * 0.3, rgb(90, 60, 45), 0, math.deg(a), 0)
	end
	R(m, "s", 0.3, 0.28, 0.35, 0, 0.18, 0.4, rgb(220, 190, 150))
	R(m, "s", 0.08, 0.08, 0.08, 0, 0.18, 0.58, C.black)
end
B.sparrow = function(m)
	R(m, "s", 0.45, 0.45, 0.7, 0, 0.32, 0, rgb(150, 110, 80))
	R(m, "s", 0.4, 0.3, 0.5, 0, 0.27, 0.05, rgb(230, 210, 180))
	R(m, "s", 0.32, 0.32, 0.32, 0, 0.58, 0.28, rgb(150, 110, 80))
	R(m, "w", 0.08, 0.06, 0.12, 0, 0.56, 0.47, C.orange)
	R(m, "b", 0.04, 0.05, 0.02, -0.1, 0.62, 0.43, C.black)
	R(m, "b", 0.04, 0.05, 0.02, 0.1, 0.62, 0.43, C.black)
	R(m, "b", 0.2, 0.05, 0.3, 0, 0.38, -0.45, rgb(120, 85, 60), -20, 0, 0)
	R(m, "b", 0.03, 0.12, 0.03, -0.08, 0.06, 0, C.orange)
	R(m, "b", 0.03, 0.12, 0.03, 0.08, 0.06, 0, C.orange)
end
B.watermelon = function(m)
	R(m, "w", 1, 0.5, 0.35, 0, 0.25, 0.05, C.red, 0, 0, 0)
	R(m, "w", 1, 0.5, 0.35, 0, 0.25, -0.05, C.red, 0, 180, 0)
	R(m, "b", 1, 0.1, 0.08, 0, 0.05, 0, rgb(60, 160, 60))
	for i = -2, 2 do
		R(m, "b", 0.05, 0.08, 0.02, i * 0.15, 0.25, 0.12, C.black)
	end
end
B.squirrel = function(m)
	local c = rgb(200, 110, 50)
	R(m, "s", 0.4, 0.5, 0.45, 0, 0.28, 0.1, c)
	R(m, "s", 0.3, 0.3, 0.3, 0, 0.6, 0.18, c)
	R(m, "w", 0.08, 0.12, 0.08, -0.08, 0.78, 0.15, c)
	R(m, "w", 0.08, 0.12, 0.08, 0.08, 0.78, 0.15, c)
	R(m, "s", 0.05, 0.05, 0.03, -0.07, 0.63, 0.32, C.black)
	R(m, "s", 0.05, 0.05, 0.03, 0.07, 0.63, 0.32, C.black)
	R(m, "s", 0.35, 0.8, 0.35, 0, 0.5, -0.3, rgb(220, 130, 60), -15, 0, 0)
	R(m, "s", 0.12, 0.12, 0.1, 0, 0.42, 0.33, C.brown)
end
B.gnome = function(m)
	R(m, "c", 0.6, 0.45, 0.6, 0, 0.225, 0, C.blue)
	R(m, "s", 0.4, 0.3, 0.3, 0, 0.42, 0.12, C.white)
	R(m, "s", 0.3, 0.3, 0.3, 0, 0.6, 0.05, rgb(255, 210, 180))
	R(m, "s", 0.1, 0.1, 0.1, 0, 0.6, 0.2, C.pink)
	R(m, "w", 0.4, 0.5, 0.4, 0, 0.98, 0, C.red)
	R(m, "w", 0.4, 0.5, 0.4, 0, 0.98, 0, C.red, 0, 180, 0)
end
B.beachball = function(m)
	R(m, "s", 1, 1, 1, 0, 0.5, 0, C.white)
	for i, c in { C.red, C.yellow, C.blue } do
		R(m, "s", 1.01, 1.01, 0.3, 0, 0.5, 0, c, 0, i * 60, 0)
	end
	R(m, "s", 0.2, 0.08, 0.2, 0, 1.0, 0, C.white)
end
B.chicken = function(m)
	R(m, "s", 0.55, 0.55, 0.75, 0, 0.42, -0.05, C.white)
	R(m, "s", 0.35, 0.4, 0.35, 0, 0.78, 0.25, C.white)
	R(m, "b", 0.1, 0.16, 0.15, 0, 1.02, 0.25, C.red)
	R(m, "w", 0.12, 0.08, 0.14, 0, 0.78, 0.48, C.orange)
	R(m, "b", 0.06, 0.12, 0.06, 0, 0.66, 0.42, C.red)
	R(m, "b", 0.04, 0.06, 0.02, -0.1, 0.84, 0.41, C.black)
	R(m, "b", 0.04, 0.06, 0.02, 0.1, 0.84, 0.41, C.black)
	R(m, "b", 0.04, 0.2, 0.04, -0.1, 0.1, 0, C.orange)
	R(m, "b", 0.04, 0.2, 0.04, 0.1, 0.1, 0, C.orange)
	R(m, "w", 0.3, 0.3, 0.2, 0, 0.62, -0.42, C.white, 0, 180, 0)
end
B.rabbit = function(m)
	local c = ({ C.white, rgb(200, 170, 140), rgb(160, 160, 170) })[math.random(1, 3)]
	R(m, "s", 0.55, 0.5, 0.75, 0, 0.27, -0.05, c)
	R(m, "s", 0.38, 0.36, 0.38, 0, 0.55, 0.3, c)
	R(m, "s", 0.1, 0.5, 0.14, -0.08, 0.95, 0.25, c, -10, 0, -8)
	R(m, "s", 0.1, 0.5, 0.14, 0.08, 0.95, 0.25, c, -10, 0, 8)
	R(m, "s", 0.06, 0.38, 0.06, -0.08, 0.95, 0.31, C.pink, -10, 0, -8)
	R(m, "s", 0.06, 0.38, 0.06, 0.08, 0.95, 0.31, C.pink, -10, 0, 8)
	R(m, "b", 0.05, 0.06, 0.02, -0.1, 0.6, 0.49, C.black)
	R(m, "b", 0.05, 0.06, 0.02, 0.1, 0.6, 0.49, C.black)
	R(m, "s", 0.18, 0.18, 0.18, 0, 0.3, -0.45, C.white)
end
B.flamingo = function(m)
	local pk = rgb(255, 120, 170)
	R(m, "b", 0.03, 0.55, 0.03, 0, 0.27, 0, C.black)
	R(m, "s", 0.45, 0.4, 0.75, 0, 0.7, -0.05, pk)
	R(m, "c", 0.06, 0.45, 0.06, 0, 1.05, 0.25, pk)
	R(m, "s", 0.2, 0.2, 0.25, 0, 1.3, 0.3, pk)
	R(m, "w", 0.08, 0.1, 0.15, 0, 1.25, 0.48, C.black)
end
B.guitar = function(m)
	R(m, "s", 0.9, 0.2, 0.75, 0, 0.1, -0.25, rgb(220, 130, 60))
	R(m, "s", 0.7, 0.2, 0.55, 0, 0.1, 0.15, rgb(220, 130, 60))
	R(m, "c", 0.25, 0.22, 0.25, 0, 0.1, -0.1, C.black)
	R(m, "b", 0.12, 0.08, 0.7, 0, 0.18, 0.5, C.brown)
	R(m, "b", 0.2, 0.08, 0.15, 0, 0.18, 0.88, C.brown)
end
B.skateboard = function(m)
	R(m, "b", 0.3, 0.04, 1, 0, 0.12, 0, ({ C.red, C.purple, C.orange })[math.random(1, 3)])
	for _, z in { -0.32, 0.32 } do
		R(m, "b", 0.26, 0.04, 0.06, 0, 0.08, z, C.gray)
		for _, x in { -0.13, 0.13 } do
			R(m, "c", 0.1, 0.06, 0.1, x, 0.05, z, C.yellow, 0, 0, 0).CFrame = CFrame.new(x, 0.05, z)
		end
	end
end
B.umbrella = function(m)
	R(m, "c", 0.04, 1, 0.04, 0, 0.5, 0, C.white)
	for i = 0, 7 do
		local a = i * math.pi / 4
		R(m, "w", 0.42, 0.18, 0.5, math.cos(a) * 0.23, 1.0, math.sin(a) * 0.23, if i % 2 == 0 then C.red else C.white, 0, math.deg(-a) - 90, 0)
	end
	R(m, "b", 0.3, 0.05, 0.5, 0.25, 0.02, 0.2, rgb(110, 200, 240))
end
B.scooter = function(m)
	R(m, "b", 0.2, 0.06, 0.8, 0, 0.08, 0, C.red)
	R(m, "c", 0.2, 0.06, 0.2, 0, 0.1, 0.4, C.black, 0, 0, 0).CFrame = CFrame.new(0, 0.1, 0.4)
	R(m, "c", 0.2, 0.06, 0.2, 0, 0.1, -0.4, C.black, 0, 0, 0).CFrame = CFrame.new(0, 0.1, -0.4)
	R(m, "b", 0.04, 0.8, 0.04, 0, 0.5, 0.38, C.gray, -10, 0, 0)
	R(m, "b", 0.4, 0.04, 0.04, 0, 0.9, 0.45, C.black)
end
B.cart = function(m)
	R(m, "b", 0.6, 0.45, 0.9, 0, 0.55, 0, C.gray).Transparency = 0.5
	R(m, "b", 0.62, 0.04, 0.92, 0, 0.78, 0, C.gray)
	R(m, "b", 0.62, 0.05, 0.05, 0, 0.9, -0.5, C.red)
	R(m, "b", 0.04, 0.25, 0.04, -0.29, 0.8, -0.48, C.gray)
	R(m, "b", 0.04, 0.25, 0.04, 0.29, 0.8, -0.48, C.gray)
	for _, x in { -0.25, 0.25 } do
		for _, z in { -0.35, 0.35 } do
			R(m, "b", 0.04, 0.3, 0.04, x, 0.2, z, C.gray)
			R(m, "c", 0.1, 0.04, 0.1, x, 0.05, z, C.black).CFrame = CFrame.new(x, 0.05, z)
		end
	end
end
B.phonebooth = function(m)
	R(m, "b", 0.6, 1.5, 0.6, 0, 0.75, 0, C.red)
	for _, x in { -0.301, 0.301 } do
		R(m, "b", 0.01, 0.9, 0.45, x, 0.8, 0, C.glass)
	end
	R(m, "b", 0.45, 0.9, 0.01, 0, 0.8, 0.301, C.glass)
	R(m, "b", 0.5, 0.1, 0.02, 0, 1.38, 0.305, C.white)
	R(m, "b", 0.64, 0.08, 0.64, 0, 1.54, 0, rgb(200, 40, 40))
end
B.vending = function(m)
	R(m, "b", 0.8, 1.5, 0.6, 0, 0.75, 0, C.red)
	R(m, "b", 0.5, 0.9, 0.02, -0.1, 0.9, 0.301, C.glass)
	for r = 0, 2 do
		for c = 0, 2 do
			R(m, "c", 0.1, 0.2, 0.1, -0.25 + c * 0.15, 0.6 + r * 0.28, 0.27, ({ C.blue, C.yellow, C.green })[c + 1])
		end
	end
	R(m, "b", 0.15, 0.4, 0.02, 0.28, 0.95, 0.305, C.dark)
	R(m, "b", 0.5, 0.12, 0.02, -0.1, 0.25, 0.305, C.black)
	R(m, "b", 0.7, 0.18, 0.02, 0, 1.38, 0.305, C.white)
end
B.busstop = function(m)
	R(m, "b", 1, 0.04, 0.4, 0, 0.02, 0, C.gray)
	R(m, "b", 1, 0.6, 0.02, 0, 0.32, -0.18, C.glass).Transparency = 0.3
	R(m, "b", 1.05, 0.04, 0.45, 0, 0.64, -0.02, C.blue)
	for _, x in { -0.48, 0.48 } do
		R(m, "b", 0.04, 0.62, 0.04, x, 0.32, 0.18, C.dark)
	end
	R(m, "b", 0.6, 0.04, 0.12, 0, 0.18, -0.08, C.wood)
	R(m, "b", 0.03, 0.8, 0.03, 0.6, 0.4, 0.15, C.dark)
	R(m, "c", 0.18, 0.03, 0.18, 0.6, 0.78, 0.15, C.yellow, 0, 90, 0)
end
B.police = function(m)
	carBody(m, C.white, C.black)
	R(m, "b", 0.12, 0.05, 0.08, -0.06, 0.43, 0.05, C.red)
	R(m, "b", 0.12, 0.05, 0.08, 0.06, 0.43, 0.05, C.blue)
	R(m, "b", 0.51, 0.06, 0.4, 0, 0.18, 0.05, C.black)
end
B.icetruck = function(m)
	R(m, "b", 0.5, 0.5, 1, 0, 0.33, 0, C.white)
	R(m, "b", 0.47, 0.15, 0.02, 0, 0.45, 0.501, C.glass)
	R(m, "b", 0.52, 0.06, 0.6, 0, 0.42, -0.1, C.pink)
	R(m, "b", 0.02, 0.2, 0.35, 0.26, 0.4, -0.1, C.glass)
	R(m, "s", 0.25, 0.25, 0.25, 0, 0.7, -0.2, C.pink)
	R(m, "w", 0.15, 0.2, 0.15, 0, 0.5, -0.2, rgb(230, 180, 110), 180, 0, 0)
	for _, z in { -0.32, 0.32 } do
		for _, x in { -0.25, 0.25 } do
			R(m, "b", 0.08, 0.16, 0.16, x, 0.08, z, C.black).Shape = Enum.PartType.Cylinder
		end
	end
end
B.statue = function(m)
	R(m, "b", 0.8, 0.3, 0.8, 0, 0.15, 0, rgb(200, 200, 210))
	R(m, "b", 0.6, 0.1, 0.6, 0, 0.35, 0, rgb(220, 220, 230))
	local g = Instance.new("Model")
	noob(g, rgb(120, 200, 170), rgb(120, 200, 170), rgb(120, 200, 170))
	g:ScaleTo(1)
	for _, d in g:GetChildren() do
		local bp = d :: BasePart
		bp.Size *= 1.1
		bp.CFrame = CFrame.new(0, 0.4, 0) * (bp.CFrame - Vector3.zero)
		bp.CFrame = bp.CFrame + Vector3.new(0, bp.Position.Y * 0.1, 0)
		bp.Parent = m
	end
	R(m, "b", 0.18, 0.5, 0.18, 0.3, 1.25, 0, rgb(120, 200, 170), 0, 0, -20)
end
B.firetruck = function(m)
	R(m, "b", 0.45, 0.42, 0.7, 0, 0.3, -0.15, C.red)
	R(m, "b", 0.43, 0.32, 0.28, 0, 0.28, 0.36, C.red)
	R(m, "b", 0.4, 0.12, 0.02, 0, 0.36, 0.501, C.glass)
	R(m, "b", 0.08, 0.06, 0.8, 0, 0.56, -0.15, C.gray)
	for i = 0, 5 do
		R(m, "b", 0.2, 0.02, 0.03, 0, 0.6, -0.5 + i * 0.13, C.gray)
	end
	R(m, "b", 0.15, 0.05, 0.08, 0, 0.47, 0.36, C.blue)
	R(m, "b", 0.46, 0.04, 0.7, 0, 0.2, -0.15, C.white)
	for _, z in { -0.35, 0.05, 0.38 } do
		for _, x in { -0.22, 0.22 } do
			R(m, "b", 0.06, 0.15, 0.15, x, 0.075, z, C.black).Shape = Enum.PartType.Cylinder
		end
	end
end
B.carousel = function(m)
	R(m, "c", 1, 0.1, 1, 0, 0.05, 0, C.white)
	R(m, "c", 0.15, 0.6, 0.15, 0, 0.4, 0, C.yellow)
	for i = 0, 7 do
		local a = i * math.pi / 4
		R(m, "w", 0.4, 0.2, 0.55, math.cos(a) * 0.26, 0.8, math.sin(a) * 0.26, if i % 2 == 0 then C.red else C.white, 0, math.deg(-a) - 90, 0)
		if i % 2 == 0 then
			R(m, "b", 0.02, 0.6, 0.02, math.cos(a) * 0.38, 0.4, math.sin(a) * 0.38, C.yellow)
			R(m, "b", 0.1, 0.12, 0.22, math.cos(a) * 0.38, 0.32, math.sin(a) * 0.38, ({ C.white, C.pink, C.sky, C.yellow })[i / 2 + 1], 0, math.deg(-a), 0)
		end
	end
	R(m, "s", 0.12, 0.12, 0.12, 0, 0.98, 0, C.yellow)
end
B.ferris = function(m)
	R(m, "b", 1, 0.04, 0.4, 0, 0.02, 0, C.gray)
	R(m, "b", 0.05, 1.0, 0.05, -0.25, 0.5, 0.1, C.white, 0, 0, -14)
	R(m, "b", 0.05, 1.0, 0.05, 0.25, 0.5, 0.1, C.white, 0, 0, 14)
	R(m, "c", 1.4, 0.04, 1.4, 0, 1.0, 0.14, C.white, 90, 0, 0).Transparency = 0
	R(m, "c", 1.3, 0.05, 1.3, 0, 1.0, 0.14, rgb(150, 200, 255), 90, 0, 0)
	for i = 0, 9 do
		local a = i * math.pi / 5
		R(m, "b", 0.02, 0.65, 0.02, math.cos(a) * 0.33, 1.0 + math.sin(a) * 0.33, 0.16, C.white, 0, 0, math.deg(a) + 90)
		R(m, "b", 0.12, 0.12, 0.12, math.cos(a) * 0.68, 1.0 + math.sin(a) * 0.68, 0.18, ({ C.red, C.yellow, C.blue, C.green, C.pink })[(i % 5) + 1])
	end
end
B.watertower = function(m)
	for _, x in { -0.3, 0.3 } do
		for _, z in { -0.3, 0.3 } do
			R(m, "b", 0.05, 1.2, 0.05, x, 0.6, z, C.gray)
		end
	end
	R(m, "c", 0.9, 0.55, 0.9, 0, 1.45, 0, rgb(120, 180, 230))
	R(m, "w", 0.5, 0.25, 0.5, 0, 1.85, 0.12, rgb(90, 150, 210))
	R(m, "w", 0.5, 0.25, 0.5, 0, 1.85, -0.12, rgb(90, 150, 210), 0, 180, 0)
	R(m, "c", 0.92, 0.08, 0.92, 0, 1.35, 0, C.white)
end

-- ===== Доработка неудачных моделей =====

-- купол зонта/крыши: концентрические кольца двух цветов (читается как полосатый зонт)
local function canopy(m: M, x, y, z, r, h, c1: Color3, c2: Color3)
	local n = 4
	for i = 0, n - 1 do
		local k = 1 - i / n
		R(m, "c", r * 2 * k, h / n, r * 2 * k, x, y + i * h / n, z, if i % 2 == 0 then c1 else c2)
	end
	R(m, "s", r * 0.25, r * 0.25, r * 0.25, x, y + h + r * 0.05, z, c2)
end

-- треугольник, если смотреть сверху (кусок сыра, долька арбуза): высота h
local function topTriangle(m: M, w, l, h, y, color: Color3)
	return R(m, "w", h, w, l, 0, y + h / 2, 0, color, 0, 0, 90)
end

B.cheese = function(m)
	topTriangle(m, 0.85, 1, 0.45, 0, rgb(255, 205, 60))
	for _, d in { { -0.1, 0.2 }, { 0.15, -0.1 }, { -0.2, -0.3 } } do
		R(m, "c", 0.13, 0.02, 0.13, d[1], 0.455, d[2], rgb(225, 165, 30))
	end
	R(m, "c", 0.12, 0.02, 0.12, 0.43, 0.2, -0.25, rgb(225, 165, 30), 0, 0, 90)
end
B.watermelon = function(m)
	topTriangle(m, 0.9, 1, 0.3, 0, rgb(240, 70, 80))
	R(m, "b", 0.12, 0.3, 1, -0.47, 0.15, 0, rgb(60, 170, 70))
	R(m, "b", 0.04, 0.3, 1, -0.4, 0.15, 0, rgb(240, 245, 220))
	for _, d in { { -0.2, 0.25 }, { -0.25, -0.2 }, { 0, 0 }, { -0.05, 0.3 }, { 0.15, -0.05 } } do
		R(m, "s", 0.05, 0.02, 0.08, d[1], 0.305, d[2], C.black)
	end
end
B.gnome = function(m)
	R(m, "c", 0.55, 0.42, 0.55, 0, 0.21, 0, C.blue)
	R(m, "s", 0.42, 0.32, 0.3, 0, 0.45, 0.1, C.white)
	R(m, "s", 0.3, 0.3, 0.3, 0, 0.62, 0.05, rgb(255, 210, 180))
	R(m, "s", 0.1, 0.1, 0.1, 0, 0.62, 0.21, C.pink)
	for i = 0, 4 do
		local k = 1 - i / 5
		R(m, "c", 0.36 * k, 0.12, 0.36 * k, 0, 0.78 + i * 0.12, -0.01 * i, C.red)
	end
end
B.umbrella = function(m)
	R(m, "c", 0.04, 1, 0.04, 0, 0.5, 0, C.white)
	canopy(m, 0, 0.92, 0, 0.5, 0.2, C.red, C.white)
	R(m, "b", 0.35, 0.04, 0.55, 0.3, 0.02, 0.15, rgb(110, 200, 240))
end
B.kiosk = function(m)
	R(m, "b", 0.85, 0.42, 0.5, 0, 0.34, 0, C.white)
	R(m, "b", 0.86, 0.1, 0.51, 0, 0.5, 0, C.pink)
	R(m, "c", 0.28, 0.06, 0.28, -0.3, 0.12, 0.26, C.black, 90)
	R(m, "c", 0.28, 0.06, 0.28, 0.3, 0.12, -0.26, C.black, 90)
	R(m, "b", 0.04, 0.55, 0.04, 0, 0.82, 0, C.dark)
	canopy(m, 0, 1.08, 0, 0.5, 0.2, C.pink, C.white)
	R(m, "c", 0.1, 0.22, 0.1, -0.22, 0.66, 0.1, rgb(230, 180, 120))
	R(m, "s", 0.16, 0.16, 0.16, -0.22, 0.82, 0.1, C.pink)
end
B.carousel = function(m)
	R(m, "c", 1, 0.1, 1, 0, 0.05, 0, C.white)
	R(m, "c", 0.98, 0.04, 0.98, 0, 0.11, 0, C.red)
	R(m, "c", 0.15, 0.62, 0.15, 0, 0.42, 0, C.yellow)
	for i = 0, 7 do
		local a = i * math.pi / 4
		local x, z = math.cos(a) * 0.38, math.sin(a) * 0.38
		R(m, "b", 0.02, 0.62, 0.02, x, 0.42, z, C.yellow)
		R(m, "b", 0.1, 0.12, 0.24, x, 0.34, z, ({ C.white, C.pink, C.sky, C.yellow })[(i % 4) + 1], 0, math.deg(-a), 0)
		R(m, "b", 0.06, 0.08, 0.08, x + math.cos(a + 1.57) * 0.1, 0.42, z + math.sin(a + 1.57) * 0.1, ({ C.white, C.pink, C.sky, C.yellow })[(i % 4) + 1])
	end
	canopy(m, 0, 0.74, 0, 0.55, 0.3, C.red, C.white)
end
B.statue = function(m)
	R(m, "b", 0.8, 0.3, 0.8, 0, 0.15, 0, rgb(200, 200, 210))
	R(m, "b", 0.62, 0.1, 0.62, 0, 0.35, 0, rgb(220, 220, 230))
	local copper = rgb(110, 195, 165)
	local g = Instance.new("Model")
	noob(g, copper, copper, copper)
	for _, d in g:GetChildren() do
		local bp = d :: BasePart
		bp.CFrame = bp.CFrame + Vector3.new(0, 0.4, 0)
		bp.Parent = m
	end
	-- поднятая рука с факелом
	R(m, "b", 0.16, 0.42, 0.18, 0.3, 1.2, 0, copper, 0, 0, -15)
	R(m, "c", 0.1, 0.12, 0.1, 0.35, 1.45, 0, copper)
	R(m, "s", 0.12, 0.18, 0.12, 0.35, 1.58, 0, C.yellow)
end

-- ===== Переделка неузнаваемых (v3) =====

B.sugar = function(m)
	R(m, "b", 0.6, 0.6, 0.6, -0.15, 0.32, 0, C.white, 15, 30, 10)
	R(m, "b", 0.45, 0.45, 0.45, 0.25, 0.25, 0.15, rgb(235, 245, 255), -20, 15, 25)
	R(m, "b", 0.35, 0.35, 0.35, 0.05, 0.2, -0.3, C.white, 30, 45, 0)
	R(m, "b", 0.12, 0.12, 0.12, -0.12, 0.68, 0.05, rgb(255, 255, 255), 45, 45, 0).Material = Enum.Material.Neon
end
B.chip = function(m)
	local g = rgb(250, 200, 90)
	R(m, "s", 0.6, 0.1, 0.9, -0.2, 0.18, 0, g, 0, 0, 18)
	R(m, "s", 0.6, 0.1, 0.9, 0.2, 0.18, 0, g, 0, 0, -18)
	R(m, "s", 0.5, 0.11, 0.7, 0, 0.1, 0, rgb(245, 190, 80))
	for _, d in { { -0.25, 0.2 }, { 0.2, -0.2 }, { 0.15, 0.25 } } do
		R(m, "s", 0.08, 0.12, 0.08, d[1], 0.2, d[2], rgb(200, 130, 50))
	end
end
B.coin = function(m)
	local gold = rgb(255, 200, 50)
	R(m, "c", 1, 0.14, 1, 0, 0.07, 0, rgb(230, 165, 30))
	R(m, "c", 0.8, 0.16, 0.8, 0, 0.08, 0, gold)
	-- звезда из двух повёрнутых квадратов
	R(m, "b", 0.36, 0.05, 0.36, 0, 0.17, 0, rgb(255, 230, 120), 0, 0, 0)
	R(m, "b", 0.36, 0.05, 0.36, 0, 0.17, 0, rgb(255, 230, 120), 0, 45, 0)
end
B.cap = function(m)
	R(m, "c", 0.9, 0.22, 0.9, 0, 0.11, 0, C.red)
	for i = 0, 15 do
		local a = i * math.pi / 8
		R(m, "b", 0.08, 0.2, 0.06, math.cos(a) * 0.47, 0.1, math.sin(a) * 0.47, rgb(200, 40, 40), 0, -math.deg(a), 0)
	end
	R(m, "c", 0.6, 0.02, 0.6, 0, 0.225, 0, C.white)
	R(m, "c", 0.35, 0.03, 0.35, 0, 0.23, 0, C.red)
end
B.banana = function(m)
	local y = rgb(255, 220, 70)
	for i = -2, 2 do
		local a = i * 0.32
		local x, z = -math.cos(a) * 0.45 + 0.45, math.sin(a) * 0.45
		R(m, "b", 0.22, 0.22, 0.26, x - 0.2, 0.12, z, if math.abs(i) == 2 then rgb(240, 200, 60) else y, 0, math.deg(a), 0)
	end
	R(m, "b", 0.08, 0.08, 0.1, -0.2 - math.cos(0.64) * 0.45 + 0.45, 0.12, math.sin(0.64) * 0.45 + 0.1, C.brown, 0, 37, 0)
	R(m, "b", 0.08, 0.08, 0.08, -0.2 - math.cos(0.64) * 0.45 + 0.45, 0.12, -math.sin(0.64) * 0.45 - 0.08, rgb(90, 70, 40), 0, -37, 0)
end
B.cup = function(m)
	R(m, "c", 0.55, 0.5, 0.55, 0, 0.25, 0, C.white)
	R(m, "c", 0.65, 0.5, 0.65, 0, 0.7, 0, C.white)
	R(m, "c", 0.68, 0.3, 0.68, 0, 0.6, 0, rgb(170, 110, 60))
	R(m, "c", 0.74, 0.08, 0.74, 0, 0.98, 0, rgb(240, 240, 240))
	R(m, "c", 0.6, 0.08, 0.6, 0, 1.04, 0, C.white)
	R(m, "b", 0.12, 0.03, 0.06, 0.15, 1.09, 0, rgb(80, 60, 50))
	R(m, "b", 0.2, 0.12, 0.01, 0, 0.6, 0.345, C.white)
end
B.beachball = function(m)
	R(m, "s", 1, 1, 1, 0, 0.5, 0, C.white)
	-- полосы-пояса: кольца по сфере (диаметр = сечение шара на этой высоте)
	for _, band in { { 0, C.red }, { 0.27, C.blue }, { -0.27, C.yellow } } do
		local h = band[1]
		local d = 2 * math.sqrt(0.25 - h * h) + 0.02
		R(m, "c", d, 0.16, d, 0, 0.5 + h, 0, band[2])
	end
	R(m, "c", 0.3, 0.06, 0.3, 0, 0.99, 0, C.red)
end
B.mouse = function(m)
	local g = rgb(170, 170, 185)
	R(m, "s", 0.6, 0.45, 0.8, 0, 0.23, -0.05, g)
	R(m, "s", 0.42, 0.38, 0.42, 0, 0.3, 0.38, g)
	for _, x in { -0.17, 0.17 } do
		R(m, "c", 0.3, 0.04, 0.3, x, 0.55, 0.3, g, 90, 0, 0)
		R(m, "c", 0.2, 0.045, 0.2, x, 0.55, 0.31, C.pink, 90, 0, 0)
		R(m, "s", 0.07, 0.09, 0.05, x * 0.55, 0.36, 0.57, C.black)
	end
	R(m, "s", 0.09, 0.09, 0.09, 0, 0.27, 0.6, C.pink)
	R(m, "b", 0.04, 0.04, 0.4, 0, 0.1, -0.6, C.pink, 15, 0, 0)
	R(m, "b", 0.04, 0.04, 0.25, 0.08, 0.06, -0.85, C.pink, 0, 40, 0)
end
B.trash = function(m)
	local g = rgb(70, 160, 90)
	R(m, "c", 0.8, 0.95, 0.8, 0, 0.48, 0, g)
	for i = 0, 7 do
		local a = i * math.pi / 4
		R(m, "b", 0.06, 0.85, 0.04, math.cos(a) * 0.4, 0.48, math.sin(a) * 0.4, rgb(55, 135, 75), 0, -math.deg(a), 0)
	end
	R(m, "c", 0.9, 0.1, 0.9, 0, 1.0, 0, rgb(50, 120, 70))
	R(m, "s", 0.8, 0.25, 0.8, 0, 1.06, 0, rgb(60, 140, 80))
	R(m, "b", 0.3, 0.06, 0.08, 0, 1.2, 0, rgb(40, 90, 55))
end
B.bush = function(m)
	local g1, g2 = rgb(70, 175, 80), rgb(110, 210, 100)
	R(m, "s", 0.7, 0.6, 0.7, -0.15, 0.3, 0, g1)
	R(m, "s", 0.6, 0.55, 0.6, 0.22, 0.28, 0.1, g2)
	R(m, "s", 0.55, 0.5, 0.55, 0.05, 0.5, -0.1, g2)
	R(m, "s", 0.45, 0.4, 0.45, 0.1, 0.25, -0.3, g1)
	local fc = ({ C.pink, C.yellow, C.white, C.red })[math.random(1, 4)]
	for _, d in { { -0.3, 0.5, 0.2 }, { 0.3, 0.45, 0.2 }, { 0.05, 0.72, 0 }, { -0.1, 0.4, -0.38 } } do
		R(m, "s", 0.1, 0.1, 0.1, d[1], d[2], d[3], fc)
	end
end
B.tree = function(m)
	local kind = math.random(1, 4)
	R(m, "b", 0.18, 0.6, 0.18, 0, 0.3, 0, C.brown)
	if kind == 1 then
		-- круглое лиственное (как в Roblox): блочные слои
		R(m, "b", 0.9, 0.35, 0.9, 0, 0.72, 0, C.leaf)
		R(m, "b", 0.75, 0.3, 0.75, 0, 1.0, 0, C.green, 0, 45, 0)
		R(m, "b", 0.5, 0.25, 0.5, 0, 1.22, 0, C.lime)
	elseif kind == 2 then
		-- ёлка
		R(m, "b", 1, 0.25, 1, 0, 0.6, 0, rgb(40, 140, 70), 0, 45, 0)
		R(m, "b", 0.75, 0.25, 0.75, 0, 0.85, 0, rgb(50, 160, 80))
		R(m, "b", 0.5, 0.25, 0.5, 0, 1.1, 0, rgb(40, 140, 70), 0, 45, 0)
		R(m, "b", 0.25, 0.22, 0.25, 0, 1.32, 0, rgb(60, 175, 90))
	elseif kind == 3 then
		-- шапка из шаров (осень)
		R(m, "s", 0.8, 0.8, 0.8, 0, 1.0, 0, rgb(245, 160, 55))
		R(m, "s", 0.5, 0.5, 0.5, 0.32, 0.8, 0.15, rgb(250, 190, 70))
		R(m, "s", 0.5, 0.5, 0.5, -0.3, 0.78, -0.12, rgb(230, 125, 50))
		R(m, "s", 0.45, 0.45, 0.45, 0.05, 0.8, -0.32, rgb(240, 145, 55))
	else
		-- цветущее
		R(m, "s", 0.8, 0.8, 0.8, 0, 1.0, 0, rgb(255, 170, 205))
		R(m, "s", 0.5, 0.5, 0.5, -0.3, 0.8, 0.12, rgb(255, 200, 225))
		R(m, "s", 0.5, 0.5, 0.5, 0.3, 0.82, -0.1, rgb(250, 150, 190))
		for _, d in { { 0.35, 1.0, 0.25 }, { -0.35, 0.9, -0.25 }, { 0.1, 1.38, -0.15 }, { -0.1, 1.2, 0.35 } } do
			R(m, "s", 0.1, 0.1, 0.1, d[1], d[2], d[3], C.white)
		end
	end
end
B.cart = function(m)
	local metal = rgb(185, 190, 200)
	R(m, "b", 0.6, 0.04, 0.85, 0, 0.42, 0, metal)
	for _, x in { -0.3, 0.3 } do
		R(m, "b", 0.03, 0.4, 0.85, x, 0.62, 0, metal)
	end
	R(m, "b", 0.6, 0.4, 0.03, 0, 0.62, 0.42, metal)
	R(m, "b", 0.6, 0.4, 0.03, 0, 0.62, -0.42, metal)
	for i = 1, 4 do
		R(m, "b", 0.62, 0.02, 0.87, 0, 0.42 + i * 0.09, 0, rgb(150, 155, 165)).Transparency = 0.2
	end
	R(m, "b", 0.62, 0.06, 0.06, 0, 0.92, -0.55, C.red)
	R(m, "b", 0.03, 0.3, 0.03, -0.29, 0.8, -0.5, metal, -20, 0, 0)
	R(m, "b", 0.03, 0.3, 0.03, 0.29, 0.8, -0.5, metal, -20, 0, 0)
	for _, x in { -0.25, 0.25 } do
		for _, z in { -0.35, 0.35 } do
			R(m, "b", 0.03, 0.35, 0.03, x, 0.22, z, metal)
			R(m, "c", 0.1, 0.05, 0.1, x, 0.05, z, C.black, 0, 0, 90)
		end
	end
end
B.scooter = function(m)
	local c = ({ C.red, C.blue, C.pink, C.green })[math.random(1, 4)]
	R(m, "b", 0.25, 0.06, 0.75, 0, 0.12, -0.05, c)
	for _, z in { -0.4, 0.38 } do
		R(m, "c", 0.2, 0.08, 0.2, 0, 0.1, z, C.black, 0, 0, 90)
	end
	R(m, "b", 0.06, 0.85, 0.06, 0, 0.55, 0.38, c, -8, 0, 0)
	R(m, "b", 0.5, 0.06, 0.06, 0, 0.97, 0.44, C.dark)
	R(m, "b", 0.1, 0.08, 0.08, -0.25, 0.97, 0.44, C.black)
	R(m, "b", 0.1, 0.08, 0.08, 0.25, 0.97, 0.44, C.black)
end

---------------------------------------------------------------------

local templates: { [string]: { Model } } = {}
local VARIANTS = 4 -- у видов со случайными цветами несколько шаблонов

-- меши из Blender: загружаются один раз на клиенте (preload), до этого виды строятся из деталей
local MeshAssets = require(script.Parent.MeshAssets)
local meshParts: { [string]: MeshPart } = {}

function ItemModels.preload()
	local AssetService = game:GetService("AssetService")
	local left = 0
	for _ in MeshAssets.meshes do
		left += 1
	end
	-- части анимируемых моделей грузятся так же, ключ "модель/часть"
	local rigParts = {}
	for name, rig in MeshAssets.rigs or {} do
		for _, pd in rig.parts do
			rigParts[name .. "/" .. pd.name] = { mesh = pd.mesh, tex = rig.tex, lod = rig.lod }
			left += 1
		end
	end
	local function one(name, info)
		local ok, mp = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromUri(info.mesh))
		end)
		if ok and mp then
			mp.TextureID = info.tex
			mp.Color = Color3.new(1, 1, 1)
			mp.Material = Enum.Material.SmoothPlastic
			mp.Anchored = true
			mp.CanCollide = false
			mp.CanQuery = false
			mp.CanTouch = false
			mp:SetAttribute("LodColor", info.lod)
			meshParts[name] = mp
		else
			warn("[Hole] mesh " .. name .. " failed: " .. tostring(mp))
		end
		left -= 1
	end
	-- только Studio: модели из частей из временного модуля RigLocalData (собираются в памяти, без загрузки),
	-- чтобы проверить анимацию в Play до загрузки мешей в Roblox
	local localData = game:GetService("RunService"):IsStudio() and script.Parent:FindFirstChild("RigLocalData")
	if localData then
		local all = game:GetService("HttpService"):JSONDecode(require(localData) :: any)
		MeshAssets.rigs = MeshAssets.rigs or {}
		for name, data in all do
			local rig = { tex = "", lod = Color3.new(0.6, 0.4, 0.3), parts = {} }
			for pname, p in data do
				local em = AssetService:CreateEditableMesh()
				if not em then
					warn("[Hole] local rig: EditableMesh budget reached at " .. name)
					break
				end
				local ids = {}
				for i = 1, #p.v, 3 do
					ids[#ids + 1] = em:AddVertex(Vector3.new(p.v[i], p.v[i + 1], p.v[i + 2]))
				end
				local colIds = {}
				for q, hex in p.c do
					colIds[q] = em:AddColor(Color3.fromHex(hex), 1)
				end
				for f = 0, #p.t / 3 - 1 do
					local fid = em:AddTriangle(ids[p.t[f * 3 + 1] + 1], ids[p.t[f * 3 + 2] + 1], ids[p.t[f * 3 + 3] + 1])
					local cid = colIds[math.floor(f / 2) + 1]
					em:SetFaceColors(fid, { cid, cid, cid })
				end
				local mp = AssetService:CreateMeshPartAsync(Content.fromObject(em))
				mp.Color = Color3.new(1, 1, 1)
				mp.Material = Enum.Material.SmoothPlastic
				mp.Anchored = true
				mp.CanCollide = false
				mp.CanQuery = false
				mp.CanTouch = false
				meshParts[name .. "/" .. pname] = mp
				table.insert(rig.parts, {
					name = pname,
					c = Vector3.new(table.unpack(p.center)),
					p = Vector3.new(table.unpack(p.pivot)),
					anim = p.anim,
					phase = p.phase,
					side = p.side,
					amp = p.amp,
				})
			end
			MeshAssets.rigs[name] = rig
		end
		print("[Hole] local rigs (Studio test) loaded")
	end
	-- грузим параллельно, ждём все (до 15 с)
	for name, info in MeshAssets.meshes do
		task.spawn(one, name, info)
	end
	for name, info in rigParts do
		task.spawn(one, name, info)
	end
	local t0 = os.clock()
	while left > 0 and os.clock() - t0 < 15 do
		task.wait()
	end
	table.clear(templates)
end

local function meshFor(id: string, variant: number): MeshPart?
	local list = MeshAssets.kinds[id]
	if not list then
		return nil
	end
	return meshParts[list[((variant - 1) % #list) + 1]]
end

local function rigFor(id: string, variant: number): string?
	local list = MeshAssets.kinds[id]
	local rigs = MeshAssets.rigs
	if not list or not rigs then
		return nil
	end
	local name = list[((variant - 1) % #list) + 1]
	return if rigs[name] then name else nil
end

-- шаблон вида (с вариантом): единичный размер, PrimaryPart = невидимая опора в (0,0,0)
function ItemModels.template(id: string, variant: number): Model
	local list = templates[id]
	if not list then
		list = {}
		templates[id] = list
	end
	local v = ((variant - 1) % VARIANTS) + 1
	local t = list[v]
	if t then
		return t
	end
	local m = Instance.new("Model")
	m.Name = id
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.05, 0.05, 0.05)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Parent = m
	m.PrimaryPart = root
	local builder = B[id]
	local mesh = meshFor(id, v)
	local rigName = rigFor(id, v)
	if rigName then
		-- модель из частей: каждая часть стоит в своём центре; опора и вид движения в атрибутах,
		-- их читает RigAnimator (координаты в единичном размере модели)
		local rig = MeshAssets.rigs[rigName]
		local any = false
		for _, pd in rig.parts do
			local src = meshParts[rigName .. "/" .. pd.name]
			if src then
				local mp = src:Clone()
				mp.Name = pd.name
				mp.CFrame = CFrame.new(pd.c) * CFrame.Angles(0, math.pi, 0)
				if pd.anim then
					mp:SetAttribute("Anim", pd.anim)
					mp:SetAttribute("Pivot", pd.p)
					mp:SetAttribute("Center", pd.c)
					mp:SetAttribute("Phase", pd.phase)
					mp:SetAttribute("Side", pd.side)
					if pd.amp then
						mp:SetAttribute("Amp", pd.amp)
					end
				end
				mp.Parent = m
				any = true
			end
		end
		if any then
			m:SetAttribute("Rig", true)
		end
	elseif mesh then
		local mp = mesh:Clone()
		-- импорт Roblox разворачивает glTF на 180°: возвращаем морду в +Z
		mp.CFrame = CFrame.new(0, mp.Size.Y / 2, 0) * CFrame.Angles(0, math.pi, 0)
		mp.Parent = m
	elseif builder then
		math.randomseed(v * 1000 + #id)
		builder(m)
	else
		P(m, "b", 1, 1, 1, 0, 0.5, 0, C.pink)
	end
	-- тени только у крупных частей, мелочь без теней
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = d.Size.Magnitude > 0.4
		end
	end
	list[v] = m
	return m
end

-- упрощённая модель для дальних: один блок размером с габарит, цвет самой крупной детали
local lods: { [string]: Model } = {}
function ItemModels.lod(id: string, variant: number): Model
	local key = id .. "#" .. variant
	local t = lods[key]
	if t then
		return t
	end
	local full = ItemModels.template(id, variant)
	local cf, size = full:GetBoundingBox()
	local biggest, vol = nil, 0
	for _, d in full:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			local v = d.Size.X * d.Size.Y * d.Size.Z
			if v > vol then
				biggest, vol = d, v
			end
		end
	end
	local m = Instance.new("Model")
	m.Name = id .. "_lod"
	local root = full.PrimaryPart:Clone()
	root.Parent = m
	m.PrimaryPart = root
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = if biggest and biggest:GetAttribute("LodColor") then biggest:GetAttribute("LodColor")
		elseif biggest then biggest.Color
		else Color3.new(1, 1, 1)
	p.Size = Vector3.new(size.X * 0.85, size.Y * 0.8, size.Z * 0.85)
	p.CFrame = CFrame.new(cf.Position.X, size.Y * 0.4, cf.Position.Z)
	p.Parent = m
	lods[key] = m
	return m
end

function ItemModels.has(id: string): boolean
	return B[id] ~= nil
end

return ItemModels
