-- Лобби: площадка, куда игрок попадает при входе и после смерти.
-- Летающий остров в небе: плиточный пол, под ним скала (край в камнях, снизу сужается и висят
-- обломки), стеклянные перила, взлётная полоса из плиток к вывеске-арке, за ней мост к большому
-- порталу: вошёл в портал = начался забег (как кнопка BEGIN). Три угла-витрины локаций (школа,
-- ад, парковка), киоск магазина, табло лидеров, кадки с деревьями и фонари. Вокруг летают
-- плитки и облака, чтобы в небе не было пустоты. Упал с острова = вернуло на точку появления.
-- Модели из Blender (ReplicatedStorage.TR_Models) ставятся, если есть; без них просто блоки.
-- Слева от острова разгонная дорожка (практика): мостик через проём в левом борту, плитки
-- с дырами, трамплин, стена для бега, низкая балка под скольжение, финиш возвращает на старт.
-- Упал с неё = снова на старте дорожки (LobbyTrack.luau на клиенте). В лобби бегаешь быстро.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Models = require(Shared.Models)

local Lobby = {}

-- вход в портал лобби: Runs подставляет сюда старт забега (с учётом пати)
Lobby.onEnter = nil :: ((Player) -> ())?

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new(props.Class or "Part") :: Part
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		if k ~= "Class" then
			(p :: any)[k] = v
		end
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
local GAP = 7 -- проём в переднем борту (по x от -GAP до GAP): там начинается мост к порталу
local BRIDGE_LEN = 52 -- длина моста от края острова
local PORTAL_Z = -HALF - BRIDGE_LEN - 2
-- разгонная дорожка: начало её осей (как у дорожки забега: вперёд = -Z, верх плиток y = 0)
local PRACTICE_O = Vector3.new(-84, 0, 40)
local SIDE_GAP = { 29, 37 } -- проём в левом борту к мостику (по z)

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

-- пол: сочная зелёная шахматка со студами (как в блочных играх Roblox), светящиеся края
local LOBBY_STUDS = "rbxassetid://6348166067"
local function studs(p: BasePart)
	local t = Instance.new("Texture")
	t.Texture = LOBBY_STUDS
	t.Face = Enum.NormalId.Top
	t.StudsPerTileU = 2
	t.StudsPerTileV = 2
	t.Color3 = p.Color:Lerp(Color3.new(0, 0, 0), 0.4)
	t.Transparency = 0.4
	t.Parent = p
end

local function island(m: Model)
	local tile = 10
	for i = 0, SIZE / tile - 1 do
		for j = 0, SIZE / tile - 1 do
			local ft = deco(m, {
				Name = "FloorTile",
				Size = Vector3.new(tile, 0.1, tile),
				CFrame = CFrame.new(-HALF + (i + 0.5) * tile, 0.05, -HALF + (j + 0.5) * tile),
				Color = if (i + j) % 2 == 0 then Color3.fromRGB(128, 214, 96) else Color3.fromRGB(108, 196, 82),
			})
			studs(ft)
		end
	end
	for _, d in { { 0, HALF, SIZE, 0.6 }, { 0, -HALF, SIZE, 0.6 }, { HALF, 0, 0.6, SIZE }, { -HALF, 0, 0.6, SIZE } } do
		neon(m, Vector3.new(d[3], 0.3, d[4]), CFrame.new(d[1], 0.15, d[2]), YELLOW)
	end
	-- стеклянные перила со столбиками и светящимся поручнем
	-- спереди (z = -HALF) в борту проём к мосту: там два куска вместо одного
	local half = (SIZE / 2 - GAP) / 2
	local runs = {
		{ 0, HALF, 1, SIZE },
		{ -GAP - half, -HALF, 1, SIZE / 2 - GAP },
		{ GAP + half, -HALF, 1, SIZE / 2 - GAP },
		{ HALF, 0, 0, SIZE },
		{ -HALF, (-HALF + SIDE_GAP[1]) / 2, 0, SIDE_GAP[1] + HALF },
		{ -HALF, (SIDE_GAP[2] + HALF) / 2, 0, HALF - SIDE_GAP[2] },
	}
	for _, d in runs do
		local along = d[3] == 1
		local len = d[4]
		local size = if along then Vector3.new(len, 4, 0.3) else Vector3.new(0.3, 4, len)
		deco(m, {
			Name = "Glass",
			Size = size,
			CFrame = CFrame.new(d[1], 2, d[2]),
			Color = Color3.fromRGB(180, 220, 240),
			Material = Enum.Material.Glass,
			Transparency = 0.6,
		})
		neon(m, if along then Vector3.new(len, 0.3, 0.5) else Vector3.new(0.5, 0.3, len), CFrame.new(d[1], 4.1, d[2]), Color3.fromRGB(90, 200, 255))
	end
	for _, d in { { 0, HALF, 1 }, { 0, -HALF, 1 }, { HALF, 0, 0 }, { -HALF, 0, 0 } } do
		local along = d[3] == 1
		for k = 0, 12 do
			local o = -HALF + k * 10
			if along and d[2] < 0 and math.abs(o) < GAP then
				continue
			end
			if not along and d[1] < 0 and o > SIDE_GAP[1] - 1 and o < SIDE_GAP[2] + 1 then
				continue
			end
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
			Color = Color3.fromRGB(240, 242, 248),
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
		Color = Color3.fromRGB(236, 196, 160),
		Material = Enum.Material.Slate,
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
			-- опоры до пола
			local ph = cf.Position.Y - sz.Y / 2
			deco(m, { Name = "Pillar", Size = Vector3.new(1.4, ph, 1.4), CFrame = cf * CFrame.new(dx * (sz.X / 2 - 1), -sz.Y / 2 - ph / 2, 0), Color = Color3.fromRGB(40, 42, 50), Material = Enum.Material.Metal })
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
	-- облака: кучки из приплюснутых шаров (не прозрачные, иначе похожи на пузыри).
	-- Слой внизу под островом и редкие облака вдали на высоте острова
	local function cloud(c: Vector3, s: number)
		for _ = 1, rng:NextInteger(6, 9) do
			local d = s * rng:NextNumber(0.55, 1)
			deco(m, {
				Name = "Cloud",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(d * 1.5, d * 0.45, d),
				CFrame = CFrame.new(c + Vector3.new(rng:NextNumber(-0.8, 0.8) * s, rng:NextNumber(-0.08, 0.12) * s, rng:NextNumber(-0.45, 0.45) * s)),
				Color = Color3.fromRGB(250, 250, 253),
				Material = Enum.Material.SmoothPlastic,
				CastShadow = false,
			})
		end
	end
	for _ = 1, 16 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(60, 340)
		cloud(Vector3.new(math.cos(a) * r, rng:NextNumber(-120, -95), math.sin(a) * r), rng:NextNumber(45, 75))
	end
	for _ = 1, 10 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(300, 460)
		cloud(Vector3.new(math.cos(a) * r, rng:NextNumber(-25, 35), math.sin(a) * r), rng:NextNumber(30, 50))
	end
end

-- скала под островом: край в камнях (выступают из-под перил), снизу сужается рваными
-- глыбами, висят шипы и отколовшиеся камни
local ROCK = { Color3.fromRGB(104, 94, 88), Color3.fromRGB(88, 80, 76), Color3.fromRGB(118, 106, 96) }
local function rockIsland(m: Model)
	local rng = Random.new(11)
	local function rock(size: Vector3, cf: CFrame, k: number)
		deco(m, {
			Name = "Rock",
			Size = size,
			CFrame = cf,
			Color = ROCK[rng:NextInteger(1, #ROCK)]:Lerp(Color3.fromRGB(40, 36, 40), k),
			Material = Enum.Material.Slate,
		})
	end
	-- край: камни вдоль всех четырёх сторон
	for _, e in { { Vector3.zAxis, Vector3.xAxis }, { -Vector3.zAxis, Vector3.xAxis }, { Vector3.xAxis, Vector3.zAxis }, { -Vector3.xAxis, Vector3.zAxis } } do
		local n, tv = e[1], e[2]
		for t = -HALF, HALF, 8 do
			local w, h, d = rng:NextNumber(8, 13), rng:NextNumber(7, 18), rng:NextNumber(6, 11)
			local out = rng:NextNumber(0.4, 2.2)
			local c = n * (HALF - d / 2 + out) + tv * (t + rng:NextNumber(-2, 2)) + Vector3.new(0, -0.4 - h / 2, 0)
			rock(Vector3.new(w, h, d), CFrame.lookAt(c, c + n) * CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), 0, math.rad(rng:NextNumber(-6, 6))), 0)
			-- трава на выступах
			if out > 1.4 and rng:NextNumber() < 0.6 then
				local g = n * (HALF + out / 2) + tv * t + Vector3.new(0, -0.25, 0)
				deco(m, {
					Name = "Grass",
					Size = Vector3.new(w * 0.7, 0.5, out + 0.6),
					CFrame = CFrame.lookAt(g, g + n),
					Color = Color3.fromRGB(86, 150, 70),
					Material = Enum.Material.Grass,
				})
			end
		end
	end
	-- тело скалы: слои всё уже и темнее, каждый из нескольких повёрнутых глыб
	for k = 1, 6 do
		local sz = SIZE * (0.98 - k * 0.13)
		local y = -4 - (k - 0.5) * 10
		for _ = 1, 3 do
			local off = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * SIZE * 0.06
			rock(
				Vector3.new(sz * rng:NextNumber(0.8, 1), 12, sz * rng:NextNumber(0.8, 1)),
				CFrame.new(off + Vector3.new(0, y, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-5, 5)), rng:NextNumber(0, 3.14), math.rad(rng:NextNumber(-5, 5))),
				k / 8
			)
		end
	end
	-- висящие шипы снизу (два клина спиной к спине = треугольник остриём вниз)
	for _ = 1, 9 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(0, SIZE * 0.3)
		local h = rng:NextNumber(12, 26)
		local w = rng:NextNumber(5, 10)
		local base = CFrame.new(math.cos(a) * r, -58 - h / 2, math.sin(a) * r) * CFrame.Angles(0, rng:NextNumber(0, 3.14), 0)
		for _, side in { 0, math.pi } do
			deco(m, {
				Class = "WedgePart",
				Name = "Spike",
				Size = Vector3.new(w, h, w / 2),
				CFrame = base * CFrame.Angles(0, side, 0) * CFrame.new(0, 0, w / 4) * CFrame.Angles(math.pi, 0, 0),
				Color = ROCK[2]:Lerp(Color3.fromRGB(30, 28, 32), 0.6),
				Material = Enum.Material.Slate,
			})
		end
	end
	-- отколовшиеся камни рядом с островом
	for _ = 1, 10 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(HALF + 14, HALF + 40)
		local s = rng:NextNumber(3, 8)
		rock(Vector3.new(s, s * 0.8, s), CFrame.new(math.cos(a) * r, rng:NextNumber(-30, -8), math.sin(a) * r) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), rng:NextNumber(0, 3)), 0.2)
	end
end

-- мост из плиток от проёма к порталу. Пол сплошной (как полоса), по бокам перила.
-- Вошёл в портал = начался забег
local function gate(m: Model)
	local z0 = -HALF
	local z1 = PORTAL_Z - 4
	local len = z0 - z1
	local w = GAP * 2
	-- пол: одна твёрдая плита и поверх плитки как на дорожке
	deco(m, {
		Name = "BridgeFloor",
		Size = Vector3.new(w, 2, len),
		CFrame = CFrame.new(0, -1, (z0 + z1) / 2),
		Color = Color3.fromRGB(60, 64, 76),
		CanCollide = true,
	})
	local z = z0
	local k = 0
	while z > z1 + 0.5 do
		local tl = math.min(8 + (k % 2) * 2, z - z1)
		deco(m, {
			Name = "BridgeTile",
			Size = Vector3.new(w - 0.6, 0.3, tl - 0.4),
			CFrame = CFrame.new(0, 0.15, z - tl / 2),
			Color = if k % 2 == 0 then Color3.fromRGB(150, 154, 162) else Color3.fromRGB(135, 139, 148),
		})
		z -= tl
		k += 1
	end
	-- под мостом: балки и камни, чтобы он не висел плоской доской
	deco(m, { Name = "BridgeBeam", Size = Vector3.new(w * 0.6, 3, len), CFrame = CFrame.new(0, -3.5, (z0 + z1) / 2), Color = Color3.fromRGB(46, 48, 56), Material = Enum.Material.Metal })
	for _, sx in { -1, 1 } do
		-- перила: стекло, поручень и невидимая стенка
		deco(m, { Name = "Glass", Size = Vector3.new(0.3, 3, len), CFrame = CFrame.new(sx * GAP, 1.5, (z0 + z1) / 2), Color = Color3.fromRGB(180, 220, 240), Material = Enum.Material.Glass, Transparency = 0.6 })
		neon(m, Vector3.new(0.5, 0.3, len), CFrame.new(sx * GAP, 3.1, (z0 + z1) / 2), Color3.fromRGB(90, 200, 255))
		part({ Name = "Rail", Size = Vector3.new(1, 8, len), CFrame = CFrame.new(sx * (GAP + 0.5), 4, (z0 + z1) / 2), Transparency = 1 }, m)
		-- фонари вдоль моста
		for lz = z0 - 8, z1 + 6, -16 do
			local lamp = place("StreetLamp", Vector3.new(sx * (GAP + 1.2), 0, lz), Vector3.new(-sx, 0, 0), m, { scale = 0.5 })
			if lamp then
				for _, d in lamp:GetChildren() do
					if string.sub(d.Name, 1, 6) == "Light_" then
						local l = Instance.new("PointLight")
						l.Range = 16
						l.Color = Color3.fromRGB(255, 210, 150)
						l.Parent = d
					end
				end
			end
		end
	end
	-- за порталом стенка, чтобы не уйти мимо
	part({ Name = "Rail", Size = Vector3.new(w + 2, 8, 1), CFrame = CFrame.new(0, 4, z1 - 0.5), Transparency = 1 }, m)

	-- портал: рама как на дорожке, стекло с рябью и непрозрачная завеса позади
	local gw, gh = 22, 18
	local steel = Color3.fromRGB(46, 48, 54)
	for _, sx in { -1, 1 } do
		deco(m, { Name = "GatePillar", Size = Vector3.new(2.4, gh + 3, 2.4), CFrame = CFrame.new(sx * (gw / 2 + 1.2), (gh + 3) / 2, PORTAL_Z), Color = steel, Material = Enum.Material.Metal })
		for _, y in { 2, gh - 1 } do
			neon(m, Vector3.new(2.6, 0.5, 2.6), CFrame.new(sx * (gw / 2 + 1.2), y, PORTAL_Z), YELLOW)
		end
	end
	deco(m, { Name = "GateBeam", Size = Vector3.new(gw + 6, 2.4, 3), CFrame = CFrame.new(0, gh + 1.2, PORTAL_Z), Color = steel, Material = Enum.Material.Metal })
	local veilColor = Color3.fromRGB(150, 215, 255)
	deco(m, { Name = "GateVeil", Size = Vector3.new(gw, gh, 0.4), CFrame = CFrame.new(0, gh / 2, PORTAL_Z - 0.8), Color = veilColor:Lerp(Color3.new(1, 1, 1), 0.5), Material = Enum.Material.SmoothPlastic })
	deco(m, { Name = "GateFilm", Size = Vector3.new(gw, gh, 0.2), CFrame = CFrame.new(0, gh / 2, PORTAL_Z - 0.4), Color = veilColor, Material = Enum.Material.ForceField })
	local label = deco(m, { Name = "GateSign", Size = Vector3.new(gw, 3.2, 0.3), CFrame = CFrame.new(0, gh + 4.2, PORTAL_Z + 0.2), Color = Color3.fromRGB(30, 32, 40) })
	text(label, Enum.NormalId.Back, "RUN  ▶", YELLOW)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Rate = 10
	pe.Lifetime = NumberRange.new(1, 2)
	pe.Speed = NumberRange.new(1, 3)
	pe.SpreadAngle = Vector2.new(60, 60)
	pe.EmissionDirection = Enum.NormalId.Back
	pe.Size = NumberSequence.new(0.5, 0)
	pe.LightEmission = 1
	pe.Color = ColorSequence.new(veilColor)
	pe.Parent = label
	-- вход: невидимая зона в раме
	local trigger = part({
		Name = "GateTrigger",
		Size = Vector3.new(gw, gh, 3),
		CFrame = CFrame.new(0, gh / 2, PORTAL_Z + 1),
		Transparency = 1,
		CanCollide = false,
	}, m)
	local last: { [Player]: number } = {}
	trigger.Touched:Connect(function(hit)
		local p = Players:GetPlayerFromCharacter(hit.Parent)
		if not p or os.clock() - (last[p] or 0) < 2 then
			return
		end
		last[p] = os.clock()
		if Lobby.onEnter then
			Lobby.onEnter(p)
		end
	end)
end

-- кадки с деревьями по полу, чтобы середина не была пустой
local function planters(m: Model)
	for _, pos in { Vector3.new(-26, 0, 18), Vector3.new(26, 0, 18), Vector3.new(-24, 0, -34), Vector3.new(24, 0, -34), Vector3.new(-40, 0, -4), Vector3.new(40, 0, -4) } do
		deco(m, { Name = "Planter", Size = Vector3.new(7, 1.6, 7), CFrame = CFrame.new(pos + Vector3.new(0, 0.8, 0)), Color = Color3.fromRGB(240, 170, 80), CanCollide = true })
		deco(m, { Name = "Soil", Size = Vector3.new(6, 0.2, 6), CFrame = CFrame.new(pos + Vector3.new(0, 1.65, 0)), Color = Color3.fromRGB(96, 170, 70) })
		if not place("Tree", pos + Vector3.new(0, 1.6, 0), Vector3.new(0, 0, -1), m, { scale = 0.9 }) then
			deco(m, { Name = "Bush", Size = Vector3.new(5, 5, 5), CFrame = CFrame.new(pos + Vector3.new(0, 4, 0)), Color = Color3.fromRGB(90, 170, 70) })
		end
	end
end

-- разгонная дорожка слева от острова (см. шапку). Координаты в осях дорожки: lx вбок, pp вперёд
local function practice(m: Model)
	local f = Instance.new("Model")
	f.Name = "Practice"
	f:SetAttribute("Origin", PRACTICE_O)
	f.Parent = m
	local function at(lx: number, y: number, pp: number): CFrame
		return CFrame.new(PRACTICE_O + Vector3.new(lx, y, -pp))
	end
	-- мостик от проёма в борту к стартовой площадке
	local bz = (SIDE_GAP[1] + SIDE_GAP[2]) / 2
	local bx0, bx1 = -HALF, PRACTICE_O.X - 7
	local bridge = part({
		Name = "PracticeBridge",
		Size = Vector3.new(bx0 - bx1, 1, SIDE_GAP[2] - SIDE_GAP[1]),
		CFrame = CFrame.new((bx0 + bx1) / 2, -0.5, bz),
		Color = Color3.fromRGB(255, 200, 60),
	}, f)
	studs(bridge)
	local colors = {
		Color3.fromRGB(120, 220, 120),
		Color3.fromRGB(110, 200, 255),
		Color3.fromRGB(255, 150, 180),
		Color3.fromRGB(255, 214, 90),
	}
	-- плитки: lx, начало pp, длина, ширина
	local tiles = {
		{ 0, 0, 14, 14 }, -- старт
		{ -2, 18, 10, 12 },
		{ 2, 32, 10, 12 },
		{ 0, 46, 12, 14 }, -- трамплин
		{ 2, 72, 12, 12 }, -- перед стеной
		{ 0, 106, 16, 14 }, -- балка под скольжение
		{ 0, 126, 12, 14 }, -- финиш: назад на старт
	}
	for i, t in tiles do
		local p = part({
			Name = "PracticeTile" .. i,
			Size = Vector3.new(t[4], 2, t[3]),
			CFrame = at(t[1], -1, t[2] + t[3] / 2),
			Color = colors[(i - 1) % #colors + 1],
		}, f)
		studs(p)
	end
	-- табличка на старте
	local sign = part({
		Name = "PracticeSign",
		Size = Vector3.new(14, 4, 0.5),
		CFrame = at(0, 9, 2) * CFrame.Angles(0, math.pi, 0),
		Color = Color3.fromRGB(30, 32, 40),
	}, f)
	text(sign, Enum.NormalId.Front, "SPEED TRACK", YELLOW)
	for _, sx in { -1, 1 } do
		part({ Name = "SignPost", Size = Vector3.new(0.6, 7, 0.6), CFrame = at(sx * 6, 3.5, 2), Color = Color3.fromRGB(40, 42, 50) }, f)
	end
	-- трамплин: наступил = подбрасывает вверх-вперёд (клиент, LobbyTrack)
	local pad = part({
		Name = "JumpPad",
		Size = Vector3.new(10, 0.4, 7),
		CFrame = at(0, 0.2, 54),
		Color = Color3.fromRGB(120, 255, 120),
		Material = Enum.Material.Neon,
		CanCollide = false,
	}, f)
	for k = 0, 2 do
		part({
			Name = "PadArrow",
			Class = "WedgePart",
			Size = Vector3.new(1.4, 0.3, 1.2),
			CFrame = at(0, 0.45, 48.5 + k * 1.6) * CFrame.Angles(0, math.pi, 0),
			Color = Color3.fromRGB(40, 140, 40),
			CanCollide = false,
		}, f)
	end
	pad:SetAttribute("Boost", 72)
	-- стена для бега над пропастью справа (атрибуты как у стен дорожки, WallRun.luau)
	local wallX, wp0, wp1 = 10.5, 80, 109
	local wall = part({
		Name = "PracticeWall",
		Size = Vector3.new(1, 22, wp1 - wp0),
		CFrame = at(wallX + 0.5, 4, (wp0 + wp1) / 2),
		Color = Color3.fromRGB(70, 150, 255),
		CanCollide = true,
	}, f)
	studs(wall)
	wall:SetAttribute("I", 1001)
	wall:SetAttribute("WallSide", 1)
	wall:SetAttribute("WallX", wallX)
	wall:SetAttribute("WallP0", wp0)
	wall:SetAttribute("WallP1", wp1)
	for k = 0, 4 do
		part({
			Name = "WallArrow",
			Size = Vector3.new(0.2, 0.6, 3),
			CFrame = at(wallX - 0.05, 3, wp0 + 4 + k * 5),
			Color = YELLOW,
			Material = Enum.Material.Neon,
			CanCollide = false,
		}, f)
	end
	-- низкая балка: проскользни под ней (C). Не задевает, но без скольжения клиент даёт «бум»
	local barP = 114
	local bar = part({
		Name = "SlideBar",
		Size = Vector3.new(14, 0.8, 0.8),
		CFrame = at(0, 3.9, barP),
		Color = Color3.fromRGB(255, 90, 60),
		CanCollide = false,
	}, f)
	bar:SetAttribute("P", barP)
	for _, sx in { -1, 1 } do
		part({ Name = "BarPost", Size = Vector3.new(0.6, 4.3, 0.6), CFrame = at(sx * 7.3, 2.15, barP), Color = Color3.fromRGB(40, 42, 50), CanCollide = false }, f)
	end
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 40)
	bb.StudsOffset = Vector3.new(0, 1.6, 0)
	bb.MaxDistance = 70 -- издалека (из лобби) не видно
	bb.Parent = bar
	local bl = Instance.new("TextLabel")
	bl.Size = UDim2.fromScale(1, 1)
	bl.BackgroundTransparency = 1
	bl.Font = Enum.Font.GothamBlack
	bl.TextScaled = true
	bl.TextColor3 = Color3.fromRGB(255, 230, 120)
	bl.TextStrokeTransparency = 0
	bl.Text = "SLIDE  (C)"
	bl.Parent = bb
	-- финиш: светящееся кольцо, вошёл = снова на старт (петля)
	local loop = part({
		Name = "LoopPad",
		Size = Vector3.new(10, 0.3, 6),
		CFrame = at(0, 0.15, 132),
		Color = Color3.fromRGB(255, 200, 60),
		Material = Enum.Material.Neon,
		CanCollide = false,
	}, f)
	local lb = bb:Clone()
	lb.TextLabel.Text = "AGAIN!"
	lb.StudsOffset = Vector3.new(0, 4, 0)
	lb.Parent = loop
end

-- уголки-витрины леса и пещеры: передние углы острова (у портала), табличка смотрит к точке появления
local function forestCorner(m: Model)
	local x0, z0 = -HALF + 1, -HALF + 1
	deco(m, { Name = "ForestFloor", Size = Vector3.new(28, 0.14, 22), CFrame = CFrame.new(x0 + 14, 0.13, z0 + 11), Color = Color3.fromRGB(150, 210, 90) })
	-- пруд с бревном через него
	deco(m, { Name = "Pond", Size = Vector3.new(9, 0.16, 7), CFrame = CFrame.new(x0 + 16, 0.15, z0 + 12), Color = Color3.fromRGB(80, 180, 230) })
	deco(m, { Name = "Log", Shape = Enum.PartType.Cylinder, Size = Vector3.new(11, 1.6, 1.6), CFrame = CFrame.new(x0 + 16, 0.9, z0 + 12) * CFrame.Angles(0, math.rad(20), 0), Color = Color3.fromRGB(130, 90, 56), CanCollide = true })
	-- пень со светлым срезом, как плитки леса
	deco(m, { Name = "Stump", Size = Vector3.new(4, 2.4, 4), CFrame = CFrame.new(x0 + 6, 1.2, z0 + 17), Color = Color3.fromRGB(120, 84, 52), CanCollide = true })
	deco(m, { Name = "StumpTop", Size = Vector3.new(3.6, 0.1, 3.6), CFrame = CFrame.new(x0 + 6, 2.45, z0 + 17), Color = Color3.fromRGB(232, 204, 156) })
	-- блочные деревья
	for _, t in { { 5, 6, 1.1 }, { 24, 4, 0.9 }, { 25, 18, 1.2 } } do
		local x, z, k = x0 + t[1], z0 + t[2], t[3]
		deco(m, { Name = "Trunk", Size = Vector3.new(1.6 * k, 9 * k, 1.6 * k), CFrame = CFrame.new(x, 4.5 * k, z), Color = Color3.fromRGB(120, 84, 52), CanCollide = true })
		deco(m, { Name = "Leaves", Size = Vector3.new(7 * k, 5 * k, 7 * k), CFrame = CFrame.new(x, 10 * k, z), Color = Color3.fromRGB(90, 180, 70) })
		deco(m, { Name = "Leaves", Size = Vector3.new(4.5 * k, 3 * k, 4.5 * k), CFrame = CFrame.new(x, 13.5 * k, z), Color = Color3.fromRGB(110, 200, 80) })
	end
	for _, b in { { 12, 3 }, { 3, 12 }, { 20, 20 } } do
		deco(m, { Name = "Bush", Size = Vector3.new(2.6, 2, 2.6), CFrame = CFrame.new(x0 + b[1], 1, z0 + b[2]), Color = Color3.fromRGB(80, 170, 70) })
	end
	local sign = deco(m, { Name = "ForestSign", Size = Vector3.new(12, 3, 0.3), CFrame = CFrame.new(x0 + 14, 7, z0 + 1), Color = Color3.fromRGB(110, 76, 46) })
	text(sign, Enum.NormalId.Back, "FOREST", Color3.fromRGB(170, 255, 120))
	for _, dx in { -5, 5 } do
		deco(m, { Name = "SignPost", Size = Vector3.new(0.5, 7, 0.5), CFrame = CFrame.new(x0 + 14 + dx, 3.5, z0 + 1), Color = Color3.fromRGB(90, 60, 36) })
	end
end

local function caveCorner(m: Model)
	local x0, z0 = HALF - 1, -HALF + 1
	local rock = Color3.fromRGB(196, 186, 214)
	deco(m, { Name = "CaveFloor", Size = Vector3.new(28, 0.14, 22), CFrame = CFrame.new(x0 - 14, 0.13, z0 + 11), Color = Color3.fromRGB(222, 214, 232) })
	-- светящееся озерцо
	deco(m, { Name = "CavePool", Size = Vector3.new(8, 0.16, 6), CFrame = CFrame.new(x0 - 12, 0.15, z0 + 12), Color = Color3.fromRGB(60, 200, 220), Material = Enum.Material.Neon, Transparency = 0.2 })
	-- каменные глыбы по углу
	for _, b in { { -3, 4, 6, 9 }, { -9, 3, 5, 6 }, { -3, 12, 5, 7 } } do
		deco(m, { Name = "CaveRock", Size = Vector3.new(b[3], b[4], b[3]), CFrame = CFrame.new(x0 + b[1], b[4] / 2, z0 + b[2]) * CFrame.Angles(0, math.rad(15), 0), Color = rock, Material = Enum.Material.Slate, CanCollide = true })
	end
	-- сталагмиты
	for _, s in { { -20, 6 }, { -23, 15 }, { -16, 19 } } do
		for k, sz in { { 2.4, 2 }, { 1.7, 1.8 }, { 1, 1.6 } } do
			deco(m, { Name = "Stalagmite", Size = Vector3.new(sz[1], sz[2], sz[1]), CFrame = CFrame.new(x0 + s[1], (k - 1) * 1.8 + sz[2] / 2, z0 + s[2]), Color = rock:Lerp(Color3.new(1, 1, 1), 0.3), Material = Enum.Material.Limestone })
		end
	end
	-- кристаллы
	for i, c in { { -8, 16, 5 }, { -5, 9, 4 }, { -14, 4, 3.5 }, { -25, 10, 4.5 } } do
		local color = if i % 2 == 0 then Color3.fromRGB(110, 230, 255) else Color3.fromRGB(190, 130, 255)
		deco(m, { Name = "Crystal", Size = Vector3.new(1.2, c[3], 1.2), CFrame = CFrame.new(x0 + c[1], c[3] / 2, z0 + c[2]) * CFrame.Angles(math.rad(18), math.rad(i * 40), math.rad(-14)), Color = color, Material = Enum.Material.Neon })
	end
	local sign = deco(m, { Name = "CaveSign", Size = Vector3.new(12, 3, 0.3), CFrame = CFrame.new(x0 - 14, 7, z0 + 1), Color = Color3.fromRGB(60, 50, 90) })
	text(sign, Enum.NormalId.Back, "CAVE", Color3.fromRGB(200, 160, 255))
	for _, dx in { -5, 5 } do
		deco(m, { Name = "SignPost", Size = Vector3.new(0.5, 7, 0.5), CFrame = CFrame.new(x0 - 14 + dx, 3.5, z0 + 1), Color = Color3.fromRGB(60, 50, 90) })
	end
end

local function decorate(m: Model)
	island(m)
	forestCorner(m)
	caveCorner(m)
	rockIsland(m)
	gate(m)
	planters(m)
	runway(m)
	schoolCorner(m)
	hellCorner(m)
	parkingStrip(m)
	stands(m)
	sky(m)
	practice(m)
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
	local half = (SIZE / 2 - GAP) / 2
	for _, d in {
		{ 0, HALF, SIZE, 2 },
		{ -GAP - half, -HALF, SIZE / 2 - GAP, 2 },
		{ GAP + half, -HALF, SIZE / 2 - GAP, 2 },
		{ HALF, 0, 2, SIZE },
		{ -HALF, (-HALF + SIDE_GAP[1]) / 2, 2, SIDE_GAP[1] + HALF },
		{ -HALF, (SIDE_GAP[2] + HALF) / 2, 2, HALF - SIDE_GAP[2] },
	} do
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
		CFrame = CFrame.new(0, 15, -40), -- арка: проходишь под ней к мосту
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
	sub.Text = "jump the tiles, outrun the tsunami"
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

-- упал с острова или моста (не в забеге): обратно на точку появления
function Lobby.start()
	local t = 0
	-- в лобби бегаешь быстро (не медленнее старта забега): там разгонная дорожка
	local lobbySpeed = Config.Move.BaseSpeed + 4
	RunService.Heartbeat:Connect(function(dt)
		t += dt
		if t < 0.5 then
			return
		end
		t = 0
		for _, p in Players:GetPlayers() do
			local state = p:GetAttribute("TR_State")
			local c = p.Character
			local hrp = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp and (state == nil or state == "lobby") and hrp.Position.Y < -40 and hrp.Position.Y > -400 then
				Lobby.teleport(p)
			end
			local h = c and c:FindFirstChildOfClass("Humanoid")
			if h and (state == nil or state == "lobby") and h.WalkSpeed ~= lobbySpeed then
				h.WalkSpeed = lobbySpeed
			end
		end
	end)
end

return Lobby
