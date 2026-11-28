-- Вид вдаль. Сервер строит дорожку только на Config.Track.AheadDistance вперёд, дальше была
-- пустота. Здесь у себя на клиенте дорисовываем мир дальше, до портала: стены и потолок школы,
-- лаву и горы ада, дома и машины парковки, овраг и деревья леса, стены и свод пещеры,
-- плюс силуэты плиток посреди дороги.
-- Всё простое (несколько деталей на отрезок) и тонет в дымке локации (Atmosphere в Scenery),
-- поэтому чем дальше, тем хуже видно. Ближе к игроку всё это убирается: там уже настоящие плитки.
-- За порталом ничего не рисуем: новый мир появляется только после удара по стеклу (PortalReveal),
-- а до тех пор горизонт закрывает проход перед порталом.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local FarView = {}

local player = Players.LocalPlayer

local SEG = 60 -- длина отрезка дальнего мира
local NEAR = Config.Track.AheadDistance - 30 -- отсюда начинается дальний мир (стены заходят под настоящие, без щели)
local GHOST_NEAR = Config.Track.AheadDistance + 20 -- силуэты плиток пропадают ближе этого: там уже настоящие плитки
local FAR = 1000 -- докуда рисуем
local ROAD = Config.Track.RoadHalfWidth

type Seg = { model: Model, ghosts: { { part: BasePart, p: number } } }

local folder: Folder? = nil
local segs: { [number]: Seg } = {}
local curLoc: string? = nil
local curLimit: number? = nil
local lastScan = 0
local portalP: number? = nil

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "TR_Far"
	f.Parent = workspace
	folder = f
	return f
end

local function clear()
	for _, s in segs do
		s.model:Destroy()
	end
	segs = {}
end

-- деталь: x вбок, y вверх от верха плиток, p вперёд по дорожке (как в Locations)
local function part(parent: Instance, size: Vector3, x: number, y: number, p: number, props: { [string]: any }?): BasePart
	local cls = props and props.Class or "Part"
	local pt = Instance.new(cls) :: BasePart
	pt.Anchored = true
	pt.CanCollide = false
	pt.CanQuery = false
	pt.CanTouch = false
	pt.CastShadow = false
	pt.Material = Enum.Material.SmoothPlastic
	pt.TopSurface = Enum.SurfaceType.Smooth
	pt.BottomSurface = Enum.SurfaceType.Smooth
	pt.Size = size
	local rot = CFrame.identity
	for k, v in props or {} do
		if k == "Rot" then
			rot = v
		elseif k ~= "Class" then
			(pt :: any)[k] = v
		end
	end
	pt.CFrame = CFrame.new(State.origin() + Vector3.new(x, y, -p)) * rot
	pt.Parent = parent
	return pt
end

---------------------------------------------------------------- школа

local WALL_X = ROAD + 18
local PIT_X = WALL_X - 8

local function school(m: Model, p0: number, len: number, rng: Random, ghost: (BasePart, number) -> ())
	local pc = p0 + len / 2
	part(m, Vector3.new(WALL_X * 2 + 6, 1, len), 0, 26.4, pc, { Color = Color3.fromRGB(232, 230, 222) })
	for _, lx in { -20, 20 } do
		for lp = p0 + 4, p0 + len - 2, 12 do
			part(m, Vector3.new(5, 0.2, 2.5), lx, 25.8, lp, { Color = Color3.fromRGB(255, 253, 240), Material = Enum.Material.Neon })
		end
	end
	part(m, Vector3.new(WALL_X * 2, 1, len), 0, -95, pc, { Color = Color3.new(0, 0, 0) })
	for _, s in { -1, 1 } do
		part(m, Vector3.new(2, 28, len), s * (WALL_X + 1.3), 12, pc, { Color = Color3.fromRGB(214, 202, 172) })
		part(m, Vector3.new(1.2, 9, len), s * (WALL_X - 0.4), 4.5, pc, { Color = Color3.fromRGB(52, 88, 160), Material = Enum.Material.Metal })
		part(m, Vector3.new(0.4, 0.8, len), s * (WALL_X - 1.1), 9.6, pc, { Color = Color3.fromRGB(120, 32, 40) })
		part(m, Vector3.new(8, 1, len), s * (WALL_X - 4.2), -0.65, pc, { Color = Color3.fromRGB(150, 140, 120) })
		part(m, Vector3.new(2, 5, len), s * (PIT_X + 1.3), -3.6, pc, { Color = Color3.fromRGB(120, 114, 104), Material = Enum.Material.Concrete })
		part(m, Vector3.new(2, 88, len), s * (PIT_X + 1.3), -50, pc, { Color = Color3.fromRGB(14, 14, 16) })
	end
	-- куски пола посреди пропасти
	local pp = p0 + rng:NextNumber(0, 8)
	while pp < p0 + len - 8 do
		local l = rng:NextNumber(10, 24)
		local w = rng:NextNumber(15, 30)
		local x = rng:NextNumber(-(ROAD - w / 2), ROAD - w / 2)
		ghost(part(m, Vector3.new(w, 4, l), x, -2, pp + l / 2, { Color = Color3.fromRGB(226, 226, 220), Material = Enum.Material.Concrete }), pp)
		pp += l + rng:NextNumber(5, 8)
	end
end

---------------------------------------------------------------- ад

local LAVA_Y = -20

local function hell(m: Model, p0: number, len: number, rng: Random, ghost: (BasePart, number) -> ())
	local pc = p0 + len / 2
	part(m, Vector3.new(1600, 1, len), 0, LAVA_Y - 0.1, pc, { Color = Color3.fromRGB(255, 120, 40), Material = Enum.Material.CrackedLava })
	for _, s in { -1, 1 } do
		-- горы: ближний и дальний ряд (клин высоким краем от дороги)
		for k, row in { { ROAD + 160, 50, 120, 80 }, { ROAD + 290, 120, 240, 120 } } do
			local h = rng:NextNumber(row[2], row[3])
			part(m, Vector3.new(len + 12, h, row[4]), s * row[1], LAVA_Y - 2 + h / 2, pc, {
				Class = "WedgePart",
				Color = if k == 1 then Color3.fromRGB(118, 56, 44) else Color3.fromRGB(96, 48, 42),
				Material = Enum.Material.SmoothPlastic,
				Rot = CFrame.Angles(0, s * math.rad(90), 0),
			})
			part(m, Vector3.new(row[4] * 0.8, h, len + 12), s * (row[1] + row[4] * 0.85), LAVA_Y - 2 + h / 2, pc, {
				Color = if k == 1 then Color3.fromRGB(118, 56, 44) else Color3.fromRGB(96, 48, 42),
				Material = Enum.Material.SmoothPlastic,
			})
		end
		-- плато у дороги
		if rng:NextNumber() < 0.7 then
			local w = rng:NextNumber(16, 40)
			local h = rng:NextNumber(6, 34)
			part(m, Vector3.new(w, h + 6, rng:NextNumber(14, 34)), s * (ROAD + 18 + w / 2 + rng:NextNumber(0, 70)), LAVA_Y - 6 + (h + 6) / 2, p0 + rng:NextNumber(0, len), {
				Color = Color3.fromRGB(104, 48, 38),
				Material = Enum.Material.SmoothPlastic,
				Rot = CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0),
			})
		end
	end
	-- вулкан вдали светится
	if rng:NextNumber() < 0.35 then
		local s = if rng:NextNumber() < 0.5 then -1 else 1
		part(m, Vector3.new(4, 30, 30), s * (ROAD + 120), 48, pc, {
			Class = "Part",
			Shape = Enum.PartType.Cylinder,
			Color = Color3.fromRGB(255, 110, 20),
			Material = Enum.Material.Neon,
			Rot = CFrame.Angles(0, 0, math.rad(90)),
		})
	end
	-- каменные столбы-плитки
	local pp = p0 + rng:NextNumber(0, 8)
	while pp < p0 + len - 8 do
		local l = rng:NextNumber(10, 24)
		local w = rng:NextNumber(12, 20)
		local x = rng:NextNumber(-(ROAD - w / 2), ROAD - w / 2)
		ghost(part(m, Vector3.new(w, 26, l), x, -13, pp + l / 2, { Color = Color3.fromRGB(214, 172, 140), Material = Enum.Material.Slate }), pp) -- светлый верх, как у плиток
		pp += l + rng:NextNumber(5, 8)
	end
end

---------------------------------------------------------------- парковка

local ASPHALT_Y = Config.Locations.Parking.GroundY
local SIDEWALK_X = ROAD + 34
local HOUSE_X = ROAD + 52
-- дома как в Locations (блочный стиль, 28.11): плоские яркие цвета
local BRICK = {
	Color3.fromRGB(240, 112, 92),
	Color3.fromRGB(255, 196, 80),
	Color3.fromRGB(110, 190, 240),
	Color3.fromRGB(130, 206, 120),
	Color3.fromRGB(242, 150, 196),
	Color3.fromRGB(244, 240, 230),
	Color3.fromRGB(176, 140, 236),
}
local BUS = {
	Color3.fromRGB(245, 190, 30),
	Color3.fromRGB(196, 40, 40),
	Color3.fromRGB(40, 90, 190),
	Color3.fromRGB(235, 235, 235),
	Color3.fromRGB(60, 140, 80),
}

-- силуэт фуры: кузов, кабина впереди (другого цвета) с лобовым стеклом, верх на высоте плиток
local function bus(m: Model, w: number, l: number, x: number, p: number, rng: Random): (BasePart, BasePart)
	local body = part(m, Vector3.new(w, 9.2, l), x, -4.6, p, { Color = BUS[rng:NextInteger(1, #BUS)] })
	local cl = math.min(7, l * 0.35)
	local cab = part(m, Vector3.new(w + 0.1, 10.6, cl), x, -5.3, p + l / 2 - cl / 2, { Color = BUS[rng:NextInteger(1, #BUS)] })
	-- лобовое стекло прямо в кабине: тёмная полоса спереди
	part(m, Vector3.new(w - 1.4, 3.4, 0.2), x, -4.9, p + l / 2 + 0.05, { Color = Color3.fromRGB(26, 32, 42), Material = Enum.Material.Glass }).Parent = cab
	return body, cab
end

local function parking(m: Model, p0: number, len: number, rng: Random, ghost: (BasePart, number) -> ())
	local pc = p0 + len / 2
	part(m, Vector3.new(HOUSE_X * 2 + 60, 1, len), 0, ASPHALT_Y - 0.1, pc, { Color = Color3.fromRGB(52, 52, 56), Material = Enum.Material.Asphalt })
	for _, s in { -1, 1 } do
		part(m, Vector3.new(HOUSE_X - SIDEWALK_X, 1, len), s * (SIDEWALK_X + HOUSE_X) / 2, ASPHALT_Y + 0.6, pc, { Color = Color3.fromRGB(140, 138, 132), Material = Enum.Material.Concrete })
		-- дома стеной, окна светятся полосами
		for hp = p0, p0 + len - 1, 30 do
			local h = rng:NextNumber(28, 58)
			part(m, Vector3.new(26, h, 29.6), s * (HOUSE_X + 13), ASPHALT_Y + h / 2, hp + 15, { Color = BRICK[rng:NextInteger(1, #BRICK)] })
			for wy = ASPHALT_Y + 8, ASPHALT_Y + h - 4, 8 do
				part(m, Vector3.new(0.2, 1.6, 24), s * (HOUSE_X - 0.15), wy, hp + 15, {
					Color = Color3.fromRGB(120, 170, 214),
					Material = Enum.Material.Glass,
				})
			end
		end
		-- высотки за домами
		local th = rng:NextNumber(80, 170)
		part(m, Vector3.new(37, th, 37), s * (HOUSE_X + 60), ASPHALT_Y + th / 2, pc, { Color = Color3.fromRGB(120, 160, 200), Material = Enum.Material.Glass })
		for wy = ASPHALT_Y + 12, ASPHALT_Y + th - 6, 14 do
			part(m, Vector3.new(0.2, 1.4, 34), s * (HOUSE_X + 41.4), wy, pc, {
				Color = Color3.fromRGB(220, 230, 240),
				Material = Enum.Material.SmoothPlastic,
			})
		end
		-- машины у обочины и фонарь
		local vl = rng:NextNumber(12, 26)
		bus(m, 11, vl, s * (ROAD + 24), p0 + rng:NextNumber(vl / 2, len - vl / 2), rng)
		part(m, Vector3.new(0.5, 16, 0.5), s * (ROAD + 14), ASPHALT_Y + 8, p0 + 10, { Color = Color3.fromRGB(60, 62, 66) })
		part(m, Vector3.new(2, 0.6, 1.2), s * (ROAD + 12.5), ASPHALT_Y + 16, p0 + 10, { Color = Color3.fromRGB(255, 220, 160), Material = Enum.Material.Neon })
	end
	-- фуры-плитки посреди дороги
	local pp = p0 + rng:NextNumber(0, 8)
	while pp < p0 + len - 8 do
		local l = rng:NextNumber(10, 24)
		local w = rng:NextNumber(13, 20)
		local x = rng:NextNumber(-(ROAD - w / 2), ROAD - w / 2)
		local body, win = bus(m, w, l, x, pp + l / 2, rng)
		ghost(body, pp)
		ghost(win, pp)
		pp += l + rng:NextNumber(5, 8)
	end
end

---------------------------------------------------------------- лес и пещера (как в Wilds.luau)

local RIVER_Y = -24
local LEAF = { Color3.fromRGB(64, 150, 64), Color3.fromRGB(86, 170, 70), Color3.fromRGB(50, 128, 60) }

local function forest(m: Model, p0: number, len: number, rng: Random, ghost: (BasePart, number) -> ())
	local pc = p0 + len / 2
	part(m, Vector3.new(ROAD * 2 + 100, 1, len), 0, RIVER_Y, pc, { Color = Color3.fromRGB(70, 160, 210) })
	for _, s in { -1, 1 } do
		part(m, Vector3.new(len + 12, 29, 26), s * (ROAD + 21), RIVER_Y - 1 + 14.5, pc, {
			Class = "WedgePart",
			Color = Color3.fromRGB(132, 100, 66),
			Material = Enum.Material.Ground,
			Rot = CFrame.Angles(0, s * math.rad(90), 0),
		})
		part(m, Vector3.new(240, 2, len), s * (ROAD + 154), 3, pc, { Color = Color3.fromRGB(104, 172, 72), Material = Enum.Material.Grass })
		local h = rng:NextNumber(50, 110)
		part(m, Vector3.new(len + 12, h, 90), s * (ROAD + 250), 2 + h / 2, pc, {
			Class = "WedgePart",
			Color = Color3.fromRGB(96, 156, 84),
			Material = Enum.Material.Grass,
			Rot = CFrame.Angles(0, s * math.rad(90), 0),
		})
		-- кроны деревьев (без стволов: вдали их не видно)
		for _, row in { { 12, ROAD + 40, 20, 1 }, { 18, ROAD + 70, 40, 1.6 } } do
			for tp = p0 + rng:NextNumber(0, row[1]), p0 + len, row[1] do
				local k = row[4] * rng:NextNumber(0.9, 1.3)
				part(m, Vector3.new(8 * k, 16 * k, 8 * k), s * (row[2] + rng:NextNumber(0, row[3])), 4 + 9 * k, tp, {
					Color = LEAF[rng:NextInteger(1, #LEAF)],
					Material = Enum.Material.Grass,
					Rot = CFrame.Angles(0, math.rad(45), 0),
				})
			end
		end
	end
	local pp = p0 + rng:NextNumber(0, 8)
	while pp < p0 + len - 8 do
		local l = rng:NextNumber(10, 24)
		local w = rng:NextNumber(14, 24)
		local x = rng:NextNumber(-(ROAD - w / 2), ROAD - w / 2)
		ghost(part(m, Vector3.new(w, 10, l), x, -5, pp + l / 2, { Color = Color3.fromRGB(232, 204, 156), Material = Enum.Material.Wood }), pp)
		pp += l + rng:NextNumber(5, 8)
	end
end

local CAVE_X = ROAD + 58
local CEIL_Y = 64

local function cave(m: Model, p0: number, len: number, rng: Random, ghost: (BasePart, number) -> ())
	local pc = p0 + len / 2
	part(m, Vector3.new(CAVE_X * 2, 1, len), 0, RIVER_Y - 0.9, pc, { Color = Color3.fromRGB(16, 120, 136), Material = Enum.Material.Neon })
	part(m, Vector3.new(CAVE_X * 2 + 48, 8, len), 0, CEIL_Y + 4, pc, { Color = Color3.fromRGB(108, 100, 112), Material = Enum.Material.Slate })
	for _, s in { -1, 1 } do
		part(m, Vector3.new(24, CEIL_Y - RIVER_Y + 12, len), s * (CAVE_X + 12), (CEIL_Y + RIVER_Y) / 2, pc, {
			Color = Color3.fromRGB(128, 118, 132),
			Material = Enum.Material.Slate,
		})
		if rng:NextNumber() < 0.8 then
			part(m, Vector3.new(4, rng:NextNumber(10, 20), 4), s * (CAVE_X - 7), RIVER_Y + rng:NextNumber(6, 12), p0 + rng:NextNumber(0, len), {
				Color = if rng:NextNumber() < 0.5 then Color3.fromRGB(180, 120, 255) else Color3.fromRGB(100, 230, 255),
				Material = Enum.Material.Neon,
				Rot = CFrame.Angles(0, 0, s * math.rad(rng:NextNumber(10, 30))),
			})
		end
	end
	local pp = p0 + rng:NextNumber(0, 8)
	while pp < p0 + len - 8 do
		local l = rng:NextNumber(10, 24)
		local w = rng:NextNumber(13, 22)
		local x = rng:NextNumber(-(ROAD - w / 2), ROAD - w / 2)
		ghost(part(m, Vector3.new(w, 26, l), x, -13, pp + l / 2, { Color = Color3.fromRGB(244, 204, 120), Material = Enum.Material.Limestone }), pp) -- песочный верх, как у плиток
		pp += l + rng:NextNumber(5, 8)
	end
end

local BUILDERS = {
	School = school,
	Hell = hell,
	Parking = parking,
	Forest = forest,
	Cave = cave,
}

---------------------------------------------------------------- обновление

-- ближайший портал впереди (по стеклу в дорожке)
local function scanPortal(pp: number): number?
	local track = State.track()
	if not track then
		return nil
	end
	local best: number? = nil
	for _, t in track:GetChildren() do
		local g = t:FindFirstChild("PortalGlass")
		if g then
			local gp = g:GetAttribute("P") :: number?
			if gp and gp > pp - 5 and (not best or gp < best) then
				best = gp
			end
		end
	end
	return best
end

local function build(k: number, loc: string, limit: number): Seg?
	local p0 = k * SEG
	local len = math.min(SEG, limit - p0)
	if len < 4 then
		return nil
	end
	local m = Instance.new("Model")
	m.Name = "Far" .. k
	local seg: Seg = { model = m, ghosts = {} }
	local seed = (player:GetAttribute("TR_OriginX") or 0) + k * 7919 + #loc * 104729
	local rng = Random.new(seed)
	BUILDERS[loc](m, p0, len, rng, function(gp: BasePart, p: number)
		table.insert(seg.ghosts, { part = gp, p = p })
	end)
	m.Parent = getFolder()
	return seg
end

-- торец коридора школы в самом конце дальнего мира: иначе там видно небо.
-- Цвет как у дымки, поэтому он просто растворяется
local cap: BasePart? = nil

local function placeCap(loc: string?, endP: number?)
	if loc ~= "School" or not endP then
		if cap then
			cap:Destroy()
			cap = nil
		end
		return
	end
	if not cap then
		local c = Instance.new("Part")
		c.Name = "FarCap"
		c.Anchored = true
		c.CanCollide = false
		c.CanQuery = false
		c.CanTouch = false
		c.CastShadow = false
		c.Material = Enum.Material.SmoothPlastic
		c.Color = Color3.fromRGB(228, 225, 214)
		c.Size = Vector3.new(WALL_X * 2 + 8, 130, 1)
		c.Parent = getFolder()
		cap = c
	end
	(cap :: BasePart).CFrame = CFrame.new(State.origin() + Vector3.new(0, -38, -endP))
end

local function update()
	if not State.running() then
		if next(segs) then
			clear()
		end
		placeCap(nil, nil)
		curLoc = nil
		return
	end
	local loc = player:GetAttribute("TR_Loc") :: string?
	if not loc or not BUILDERS[loc] then
		clear()
		return
	end
	local pp = State.progress()
	local now = os.clock()
	if now - lastScan > 0.3 then
		lastScan = now
		portalP = scanPortal(pp)
	end
	local limit = pp + FAR
	if portalP then
		limit = math.min(limit, portalP - 3)
	end
	-- сменилась локация или появился портал: всё заново (дальше портала ничего)
	if loc ~= curLoc or (portalP and curLimit ~= portalP) then
		clear()
		curLoc = loc
		curLimit = portalP
	end
	local k0 = math.floor((pp + NEAR) / SEG)
	local k1 = math.floor(limit / SEG)
	for k, s in segs do
		if k < k0 or k > k1 then
			s.model:Destroy()
			segs[k] = nil
		else
			for i = #s.ghosts, 1, -1 do
				local g = s.ghosts[i]
				if g.p < pp + GHOST_NEAR then
					g.part:Destroy()
					table.remove(s.ghosts, i)
				end
			end
		end
	end
	local endP: number? = nil
	for k = k0, k1 do
		-- последний отрезок обрезаем только у портала, иначе ждём, пока поместится целиком
		local fits = portalP ~= nil or (k + 1) * SEG <= limit
		if fits and not segs[k] then
			local s = build(k, loc, limit)
			if s then
				segs[k] = s
			end
		end
		if segs[k] then
			endP = math.min((k + 1) * SEG, limit)
		end
	end
	placeCap(loc, endP)
end

function FarView.start()
	RunService.Heartbeat:Connect(update)
	player.CharacterRemoving:Connect(function()
		clear()
		placeCap(nil, nil)
	end)
end

return FarView
