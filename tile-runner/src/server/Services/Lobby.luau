-- Лобби: площадка, куда игрок попадает при входе и после смерти.
-- Летающий остров в небе: плиточный пол со светящимися краями, стеклянные перила, взлётная
-- полоса из плиток к вывеске, три угла-витрины локаций (школа, ад, парковка), киоск магазина,
-- табло лидеров. Вокруг летают плитки и облака, чтобы в небе не было пустоты.
-- Модели из Blender (ReplicatedStorage.TR_Models) ставятся, если есть; без них просто блоки.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Models = require(Shared.Models)

local Lobby = {}

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

function Lobby.spawnCFrame(): CFrame
	-- смотрим в сторону -Z (туда же, куда бежим на дорожке)
	return CFrame.new(Config.LobbySpawn)
end

-- вернуть персонажа в лобби (после смерти или выхода из забега)
function Lobby.teleport(p: Player)
	local char = p.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end
	local h = Lobby.spawnCFrame() + Vector3.new(math.random(-6, 6), 0, math.random(-4, 4))
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	char:PivotTo(h)
end

local SIZE = 120 -- пол SIZE x SIZE с центром в нуле
local HALF = SIZE / 2
local YELLOW = Color3.fromRGB(255, 200, 60)

-- окантовка краёв и рамок: раньше светилась, автор попросил убрать подсветку краёв везде,
-- теперь это крашеный металл того же цвета, только темнее
local function neon(parent: Instance, size: Vector3, cf: CFrame, color: Color3): Part
	return part({
		Name = "Trim",
		Size = size,
		CFrame = cf,
		Color = color:Lerp(Color3.new(0, 0, 0), 0.35),
		Material = Enum.Material.Metal,
		CanCollide = false,
	}, parent)
end

local function deco(parent: Instance, props: { [string]: any }): Part
	props.CanCollide = if props.CanCollide == nil then false else props.CanCollide
	return part(props, parent)
end

local function place(name: string, pos: Vector3, dir: Vector3, parent: Instance, opts): Model?
	return Models.place(name, Models.facing(pos, dir), parent, opts)
end

-- надпись на грани face детали
local function text(p: BasePart, face: Enum.NormalId, str: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	gui.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.TextColor3 = color
	l.Text = str
	l.Parent = gui
end

-- пол из плиток двух тонов, светящиеся края, низ острова уходит вниз ступенями
local function island(m: Model)
	local tile = 10
	for i = 0, SIZE / tile - 1 do
		for j = 0, SIZE / tile - 1 do
			deco(m, {
				Name = "FloorTile",
				Size = Vector3.new(tile - 0.15, 0.1, tile - 0.15),
				CFrame = CFrame.new(-HALF + (i + 0.5) * tile, 0.05, -HALF + (j + 0.5) * tile),
				Color = if (i + j) % 2 == 0 then Color3.fromRGB(78, 82, 96) else Color3.fromRGB(66, 70, 84),
			})
		end
	end
	for _, d in { { 0, HALF, SIZE, 0.6 }, { 0, -HALF, SIZE, 0.6 }, { HALF, 0, 0.6, SIZE }, { -HALF, 0, 0.6, SIZE } } do
		neon(m, Vector3.new(d[3], 0.3, d[4]), CFrame.new(d[1], 0.15, d[2]), YELLOW)
	end
	-- низ острова: ступени вниз, всё уже и темнее, со светящимися швами
	for k = 1, 4 do
		local s = SIZE - k * 16
		deco(m, {
			Name = "Under",
			Size = Vector3.new(s, 8, s),
			CFrame = CFrame.new(0, -2 - (k - 0.5) * 8, 0) * CFrame.Angles(0, math.rad(k * 7), 0),
			Color = Color3.fromRGB(52 - k * 6, 54 - k * 6, 66 - k * 6),
			Material = Enum.Material.Slate,
		})
		neon(m, Vector3.new(s + 0.2, 0.3, s + 0.2), CFrame.new(0, -2 - k * 8 + 0.2, 0) * CFrame.Angles(0, math.rad(k * 7), 0), Color3.fromRGB(90, 200, 255))
	end
	-- стеклянные перила со столбиками и светящимся поручнем
	for _, d in { { 0, HALF, 1 }, { 0, -HALF, 1 }, { HALF, 0, 0 }, { -HALF, 0, 0 } } do
		local along = d[3] == 1
		local size = if along then Vector3.new(SIZE, 4, 0.3) else Vector3.new(0.3, 4, SIZE)
		deco(m, {
			Name = "Glass",
			Size = size,
			CFrame = CFrame.new(d[1], 2, d[2]),
			Color = Color3.fromRGB(180, 220, 240),
			Material = Enum.Material.Glass,
			Transparency = 0.6,
		})
		neon(m, if along then Vector3.new(SIZE, 0.3, 0.5) else Vector3.new(0.5, 0.3, SIZE), CFrame.new(d[1], 4.1, d[2]), Color3.fromRGB(90, 200, 255))
		for k = 0, 12 do
			local o = -HALF + k * 10
			deco(m, {
				Name = "Post",
				Size = Vector3.new(0.6, 4.4, 0.6),
				CFrame = CFrame.new(if along then o else d[1], 2.2, if along then d[2] else o),
				Color = Color3.fromRGB(40, 42, 50),
				Material = Enum.Material.Metal,
			})
		end
	end
end

-- полоса из плиток от точки появления к вывеске, как на дорожке
local function runway(m: Model)
	local z = Config.LobbySpawn.Z - 10
	local k = 0
	while z > -32 do
		local len = 8 + (k % 3) * 2
		local x = (if k % 2 == 0 then -1 else 1) * 3
		deco(m, {
			Name = "RunTile",
			Size = Vector3.new(12, 0.3, len),
			CFrame = CFrame.new(x, 0.2, z - len / 2),
			Color = Color3.fromRGB(150, 154, 162),
		})
		for _, e in { -1, 1 } do
			neon(m, Vector3.new(12, 0.1, 0.4), CFrame.new(x, 0.4, z - len / 2 + e * (len / 2 - 0.2)), YELLOW)
		end
		z -= len + 3
		k += 1
	end
end

-- угол школы: стены со шкафчиками, плакаты, дверь класса
local function schoolCorner(m: Model)
	local x0, z0 = -HALF + 1, HALF - 1 -- угол
	deco(m, {
		Name = "SchoolFloor",
		Size = Vector3.new(30, 0.12, 36),
		CFrame = CFrame.new(x0 + 15, 0.12, z0 - 18),
		Color = Color3.fromRGB(214, 205, 184),
	})
	deco(m, { Name = "SchoolWall", Size = Vector3.new(1, 16, 36), CFrame = CFrame.new(x0, 8, z0 - 18), Color = Color3.fromRGB(214, 202, 172), CanCollide = true })
	deco(m, { Name = "SchoolWall", Size = Vector3.new(30, 16, 1), CFrame = CFrame.new(x0 + 15, 8, z0), Color = Color3.fromRGB(214, 202, 172), CanCollide = true })
	deco(m, { Name = "Stripe", Size = Vector3.new(0.3, 0.8, 36), CFrame = CFrame.new(x0 + 0.6, 10.2, z0 - 18), Color = Color3.fromRGB(120, 32, 40) })
	for k = 0, 2 do
		if not place("LockerBank", Vector3.new(x0 + 1.2, 0.1, z0 - 4 - k * 12.2), Vector3.new(1, 0, 0), m, {
			size = Vector3.new(12, 9, 1.4),
			color = if k % 2 == 0 then Color3.fromRGB(52, 88, 160) else Color3.fromRGB(46, 78, 145),
		}) then
			deco(m, { Name = "Locker", Size = Vector3.new(1.4, 9, 12), CFrame = CFrame.new(x0 + 1.2, 4.6, z0 - 4 - k * 12.2), Color = Color3.fromRGB(52, 88, 160), Material = Enum.Material.Metal })
		end
	end
	place("ClassDoor", Vector3.new(x0 + 14, 0.1, z0 - 0.6), Vector3.new(0, 0, -1), m)
	local colors = { Color3.fromRGB(230, 70, 60), Color3.fromRGB(60, 150, 230), Color3.fromRGB(250, 200, 50), Color3.fromRGB(90, 190, 110) }
	for k, c in colors do
		deco(m, { Name = "Poster", Size = Vector3.new(0.1, 4, 3), CFrame = CFrame.new(x0 + 0.6, 13, z0 - 4 - k * 6.5), Color = c })
	end
	local sign = deco(m, { Name = "SchoolSign", Size = Vector3.new(16, 3, 0.3), CFrame = CFrame.new(x0 + 22, 13.5, z0 - 0.6), Color = Color3.fromRGB(30, 60, 140) })
	text(sign, Enum.NormalId.Front, "SCHOOL", YELLOW)
end

-- угол ада: багровый камень, лавовое озерцо с огнём, скала и шипы
local function hellCorner(m: Model)
	local x0, z0 = HALF - 1, HALF - 1
	deco(m, {
		Name = "HellFloor",
		Size = Vector3.new(30, 0.12, 36),
		CFrame = CFrame.new(x0 - 15, 0.12, z0 - 18),
		Color = Color3.fromRGB(92, 30, 28),
		Material = Enum.Material.Rock,
	})
	local lava = deco(m, {
		Name = "Lava",
		Size = Vector3.new(14, 0.14, 14),
		CFrame = CFrame.new(x0 - 14, 0.14, z0 - 16),
		Color = Color3.fromRGB(255, 110, 30),
		Material = Enum.Material.CrackedLava,
	})
	local pl = Instance.new("PointLight")
	pl.Range = 24
	pl.Brightness = 2
	pl.Color = Color3.fromRGB(255, 110, 40)
	pl.Parent = lava
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 150, 40), Color3.fromRGB(255, 60, 10))
	e.LightEmission = 1
	e.Rate = 8
	e.Lifetime = NumberRange.new(2, 4)
	e.Speed = NumberRange.new(3, 7)
	e.Size = NumberSequence.new(0.4, 0.1)
	e.Parent = lava
	-- камни по краю озерца
	for k = 0, 9 do
		local a = k / 10 * math.pi * 2
		deco(m, {
			Name = "Rock",
			Size = Vector3.new(2.6, 1.6 + (k % 3) * 0.6, 2.6),
			CFrame = CFrame.new(x0 - 14 + math.cos(a) * 7.6, 0.8, z0 - 16 + math.sin(a) * 7.6) * CFrame.Angles(0, a, math.rad(10)),
			Color = Color3.fromRGB(46, 14, 14),
			Material = Enum.Material.Rock,
			CanCollide = true,
		})
	end
	if not place("LavaRock", Vector3.new(x0 - 6, 0, z0 - 6), Vector3.new(-1, 0, -1), m, { scale = 0.8 }) then
		deco(m, { Name = "Rock", Size = Vector3.new(8, 12, 8), CFrame = CFrame.new(x0 - 6, 6, z0 - 6), Color = Color3.fromRGB(46, 14, 14), Material = Enum.Material.Rock })
	end
	place("Spikes", Vector3.new(x0 - 25, 0, z0 - 4), Vector3.new(0, 0, -1), m, { scale = 0.7 })
	place("Spikes", Vector3.new(x0 - 4, 0, z0 - 30), Vector3.new(-1, 0, 0), m, { scale = 0.55 })
	local sign = deco(m, { Name = "HellSign", Size = Vector3.new(12, 3, 0.3), CFrame = CFrame.new(x0 - 15, 10, z0 - 0.6), Color = Color3.fromRGB(30, 8, 8) })
	text(sign, Enum.NormalId.Front, "HELL", Color3.fromRGB(255, 90, 30))
	local fire = Instance.new("Fire")
	fire.Size = 6
	fire.Heat = 8
	fire.Color = Color3.fromRGB(255, 120, 30)
	fire.SecondaryColor = Color3.fromRGB(200, 30, 10)
	fire.Parent = sign
end

-- полоса парковки за точкой появления: асфальт с разметкой, машина, фонари, дерево, гидрант
local function parkingStrip(m: Model)
	local z0 = HALF - 1
	deco(m, {
		Name = "Asphalt",
		Size = Vector3.new(56, 0.12, 14),
		CFrame = CFrame.new(0, 0.12, z0 - 7),
		Color = Color3.fromRGB(52, 52, 56),
		Material = Enum.Material.Asphalt,
	})
	for k = -2, 2 do
		deco(m, { Name = "Line", Size = Vector3.new(0.4, 0.14, 10), CFrame = CFrame.new(k * 11, 0.13, z0 - 7), Color = Color3.fromRGB(240, 240, 240) })
	end
	local colors = { Color3.fromRGB(196, 40, 40), Color3.fromRGB(245, 190, 30) }
	for k, x in { -16.5, 5.5 } do
		if not place("Sedan", Vector3.new(x, 0.12, z0 - 7), Vector3.new(0, 0, -1), m, { color = colors[k] }) then
			deco(m, { Name = "Car", Size = Vector3.new(7, 3, 14), CFrame = CFrame.new(x, 1.6, z0 - 7), Color = colors[k], Material = Enum.Material.Metal, CanCollide = true })
		end
	end
	for _, x in { -27, 27 } do
		local lamp = place("StreetLamp", Vector3.new(x, 0.1, z0 - 2), Vector3.new(-math.sign(x), 0, 0), m, { scale = 0.6 })
		if lamp then
			for _, d in lamp:GetChildren() do
				if string.sub(d.Name, 1, 6) == "Light_" then
					local l = Instance.new("PointLight")
					l.Range = 24
					l.Color = Color3.fromRGB(255, 200, 140)
					l.Parent = d
				end
			end
		end
	end
	place("Hydrant", Vector3.new(-6, 0.1, z0 - 1.5), Vector3.new(0, 0, -1), m)
	place("Tree", Vector3.new(16, 0.1, z0 - 2), Vector3.new(0, 0, -1), m)
end

-- киоск магазина вокруг стенда SHOP и рамка табло лидеров
local function stands(m: Model)
	local shop = m:FindFirstChild("SHOP") :: BasePart?
	if shop then
		local cf = shop.CFrame
		deco(m, { Name = "Counter", Size = Vector3.new(18, 4, 4), CFrame = cf * CFrame.new(0, -3, 5), Color = Color3.fromRGB(40, 90, 190), CanCollide = true })
		neon(m, Vector3.new(18.2, 0.3, 4.2), cf * CFrame.new(0, -0.9, 5), YELLOW)
		for _, sx in { -1, 1 } do
			deco(m, { Name = "Post", Size = Vector3.new(0.8, 14, 0.8), CFrame = cf * CFrame.new(sx * 8.6, 2, 6.6), Color = Color3.fromRGB(230, 230, 235), Material = Enum.Material.Metal })
		end
		for k = 0, 8 do
			deco(m, {
				Name = "Awning",
				Size = Vector3.new(2, 0.3, 8),
				CFrame = cf * CFrame.new(-8 + k * 2, 9.2, 4) * CFrame.Angles(math.rad(12), 0, 0),
				Color = if k % 2 == 0 then Color3.fromRGB(230, 50, 50) else Color3.fromRGB(245, 245, 245),
			})
		end
		local pl = Instance.new("PointLight")
		pl.Range = 20
		pl.Color = Color3.fromRGB(255, 220, 150)
		pl.Parent = shop
	end
	local lb = m:FindFirstChild("LEADERBOARD") :: BasePart?
	if lb then
		local cf = lb.CFrame
		local sz = lb.Size
		for _, d in { { 0, sz.Y / 2 + 0.4, sz.X + 1.6, 0.8 }, { 0, -sz.Y / 2 - 0.4, sz.X + 1.6, 0.8 } } do
			neon(m, Vector3.new(d[3], d[4], 0.6), cf * CFrame.new(d[1], d[2], 0), YELLOW)
		end
		for _, sx in { -1, 1 } do
			neon(m, Vector3.new(0.8, sz.Y + 1.6, 0.6), cf * CFrame.new(sx * (sz.X / 2 + 0.4), 0, 0), YELLOW)
			deco(m, { Name = "Leg", Size = Vector3.new(1.2, 1, 1.2), CFrame = cf * CFrame.new(sx * (sz.X / 2 - 2), -sz.Y / 2 - 0.5, 0.8), Color = Color3.fromRGB(40, 42, 50) })
		end
	end
	-- вывеска: светящаяся рамка
	local sign = m:FindFirstChild("Sign") :: BasePart?
	if sign then
		local cf, sz = sign.CFrame, sign.Size
		for _, dy in { -1, 1 } do
			neon(m, Vector3.new(sz.X + 1.2, 0.6, 0.6), cf * CFrame.new(0, dy * (sz.Y / 2 + 0.3), 0), YELLOW)
		end
		for _, dx in { -1, 1 } do
			neon(m, Vector3.new(0.6, sz.Y + 1.2, 0.6), cf * CFrame.new(dx * (sz.X / 2 + 0.3), 0, 0), YELLOW)
			deco(m, { Name = "Pillar", Size = Vector3.new(1.4, 4, 1.4), CFrame = cf * CFrame.new(dx * (sz.X / 2 - 3), -sz.Y / 2 - 2, 0), Color = Color3.fromRGB(40, 42, 50), Material = Enum.Material.Metal })
		end
	end
	-- скамейки вдоль полосы
	for _, x in { -14, 14 } do
		for _, z in { 8, -12 } do
			deco(m, { Name = "Bench", Size = Vector3.new(2, 0.4, 7), CFrame = CFrame.new(x, 1.4, z), Color = Color3.fromRGB(120, 78, 44), Material = Enum.Material.Wood, CanCollide = true })
			for _, dz in { -3, 3 } do
				deco(m, { Name = "BenchLeg", Size = Vector3.new(1.6, 1.2, 0.4), CFrame = CFrame.new(x, 0.6, z + dz), Color = Color3.fromRGB(40, 42, 50) })
			end
		end
	end
end

-- вокруг острова: летающие плитки трёх локаций и облака внизу
local function sky(m: Model)
	local rng = Random.new(7)
	local colors = {
		{ Color3.fromRGB(214, 205, 184), Color3.fromRGB(120, 200, 255) },
		{ Color3.fromRGB(92, 30, 28), Color3.fromRGB(255, 80, 20) },
		{ Color3.fromRGB(245, 190, 30), Color3.fromRGB(255, 220, 90) },
	}
	for k = 1, 28 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(95, 260)
		local c = colors[k % 3 + 1]
		local w, l = rng:NextNumber(10, 26), rng:NextNumber(10, 30)
		local cf = CFrame.new(math.cos(a) * r, rng:NextNumber(-45, 25), math.sin(a) * r)
			* CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), rng:NextNumber(0, math.pi), math.rad(rng:NextNumber(-8, 8)))
		deco(m, { Name = "SkyTile", Size = Vector3.new(w, 3, l), CFrame = cf, Color = c[1] })
		for _, e in { -1, 1 } do
			neon(m, Vector3.new(w, 0.2, 0.4), cf * CFrame.new(0, 1.6, e * (l / 2 - 0.2)), c[2])
		end
	end
	for _ = 1, 30 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(30, 300)
		local d = rng:NextNumber(30, 70)
		deco(m, {
			Name = "Cloud",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(d, d * 0.6, d),
			CFrame = CFrame.new(math.cos(a) * r, rng:NextNumber(-90, -50), math.sin(a) * r),
			Color = Color3.fromRGB(245, 245, 250),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.35,
			CastShadow = false,
		})
	end
end

local function decorate(m: Model)
	island(m)
	runway(m)
	schoolCorner(m)
	hellCorner(m)
	parkingStrip(m)
	stands(m)
	sky(m)
end

local function build()
	local old = workspace:FindFirstChild("Lobby")
	if old then
		old:Destroy()
	end
	local base = workspace:FindFirstChild("Baseplate")
	if base then
		base:Destroy() -- под дорожкой должна быть бездна
	end
	-- точки появления из шаблона Studio: у нас своя в лобби
	for _, d in workspace:GetChildren() do
		if d:IsA("SpawnLocation") then
			d:Destroy()
		end
	end

	local m = Instance.new("Model")
	m.Name = "Lobby"

	part({
		Name = "Floor",
		Size = Vector3.new(SIZE, 2, SIZE),
		CFrame = CFrame.new(0, -1, 0),
		Color = Color3.fromRGB(60, 64, 76),
	}, m)
	-- невидимые бортики, чтобы не упасть с края лобби (видно стеклянные перила)
	for _, d in { { 0, HALF, SIZE, 2 }, { 0, -HALF, SIZE, 2 }, { HALF, 0, 2, SIZE }, { -HALF, 0, 2, SIZE } } do
		part({
			Name = "Rail",
			Size = Vector3.new(d[3], 8, d[4]),
			CFrame = CFrame.new(d[1], 4, d[2]),
			Transparency = 1,
		}, m)
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.CFrame = CFrame.new(Config.LobbySpawn.X, 0.5, Config.LobbySpawn.Z)
	spawn.Color = Color3.fromRGB(255, 200, 60)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Duration = 0
	spawn.Neutral = true
	spawn.Parent = m

	-- вывеска с названием
	local sign = part({
		Name = "Sign",
		Size = Vector3.new(40, 12, 1),
		CFrame = CFrame.new(0, 10, -40),
		Color = Color3.fromRGB(30, 32, 40),
	}, m)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 25
	gui.Parent = sign
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.7)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = "TILE RUNNER"
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 210, 70)
	title.Parent = gui
	local sub = title:Clone()
	sub.Position = UDim2.fromScale(0, 0.68)
	sub.Size = UDim2.fromScale(1, 0.25)
	sub.Font = Enum.Font.GothamBold
	sub.Text = "jump the tiles, outrun the fog"
	sub.TextColor3 = Color3.fromRGB(220, 220, 230)
	sub.Parent = gui

	-- магазин и табло лидеров
	for i, name in { "SHOP", "LEADERBOARD" } do
		local x = if i == 1 then -35 else 35
		local stand = part({
			Name = name,
			Size = Vector3.new(16, 10, 1),
			CFrame = CFrame.new(x, 5, -20)
				* CFrame.Angles(0, if i == 1 then math.rad(30) else math.rad(-30), 0),
			Color = Color3.fromRGB(45, 48, 58),
		}, m)
		if name == "LEADERBOARD" then
			-- большое табло: таблицы рисует клиент (LeaderboardUi), у каждого свои друзья
			stand.Size = Vector3.new(26, 22, 1)
			stand.CFrame = CFrame.new(38, 11.5, -22) * CFrame.Angles(0, math.rad(-28), 0)
			continue
		end
		local g = gui:Clone()
		g:ClearAllChildren()
		g.Parent = stand
		local l = title:Clone()
		l.Size = UDim2.fromScale(1, 1)
		l.Text = name
		l.TextColor3 = Color3.fromRGB(255, 210, 70)
		l.Parent = g
		if name == "SHOP" then
			-- подойти и нажать E: откроется магазин (окно рисует клиент, ShopUi)
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "ShopPrompt"
			prompt.ActionText = "Open shop"
			prompt.ObjectText = "Shop"
			prompt.MaxActivationDistance = 14
			prompt.RequiresLineOfSight = false
			prompt.Parent = stand
		end
	end

	decorate(m)
	m.Parent = workspace
end

function Lobby.init()
	build()
	Lighting.ClockTime = 15
	Players.RespawnTime = 1
end

return Lobby
