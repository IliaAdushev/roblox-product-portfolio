-- Переход через портал (28.11, Илья: "мир должен появляться только когда разбиваешь портал").
--   * Пока стекло цело, новой локации у тебя на экране нет: плитки за порталом и их декор
--     спрятаны (у себя, сдвинуты далеко вниз). Видны только проход из декора старой локации
--     (сервер, Passage*), рама и в ней вихрь цвета новой локации, по краю стекла мягко мерцает
--     жёлтый (жёлтый = здесь действие, бей).
--   * Удар по стеклу (или влетел без удара, со станом): короткая белая вспышка, и новый мир
--     собирается на глазах: от игрока вперёд плитки с декором вылетают снизу, дома, горы и
--     деревья по бокам выезжают сбоку. Порциями (по плиткам), быстрее, чем бежит игрок:
--     плитка, на которую приземлишься, уже на месте. Старый мир за спиной уходит вниз.
-- Сервер ничего не знает: сдвиги только у себя (запоминаем исходные CFrame и возвращаем).
-- Скрипт сборки зовёт Scenery, когда стекло разбилось (PortalReveal.reveal).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)

local PortalReveal = {}

local player = Players.LocalPlayer

local SPEED = 220 -- с какой скоростью (stud/с) сборка бежит вперёд от стекла (дома, горы по бокам)
-- дорога собирается быстрее: после портала бывает Surge, а плитка под ногами должна успеть
local ROAD_SPEED = 600
local DUR = 0.4 -- сколько летит одна порция
local HIDE = Vector3.new(0, -800, 0)
local YELLOW = Color3.fromRGB(255, 214, 40)
local LOC_COLORS = {
	School = Color3.fromRGB(120, 200, 255),
	Hell = Color3.fromRGB(255, 110, 40),
	Parking = Color3.fromRGB(255, 220, 90),
	Forest = Color3.fromRGB(120, 230, 110),
	Cave = Color3.fromRGB(175, 130, 255),
}

type Group = {
	road: boolean,
	parts: { BasePart },
	cfs: { CFrame },
	from: Vector3, -- откуда прилетает (сдвиг от места)
	p: number, -- где по дорожке (для очереди)
	start: number?,
	done: boolean,
}

type Portal = {
	glass: BasePart,
	glassP: number,
	tileI: number,
	groups: { [string]: Group },
	owner: { [BasePart]: Group },
	revealed: boolean,
	fx: { Instance },
	spin: { { part: BasePart, base: CFrame } },
}

local portals: { [BasePart]: Portal } = {}
local slow = 1
local sinking: { Group } = {}
local trackConn: RBXScriptConnection? = nil
local watched: Instance? = nil

local function pOf(pos: Vector3): number
	return State.origin().Z - pos.Z
end

-- к какой порции относится деталь плитки: дорога (снизу) или бок (сбоку)
local function groupKey(tile: BasePart, part: BasePart): (string, Vector3)
	local dx = part.Position.X - tile.Position.X
	local half = tile.Size.X / 2 + 3
	local i = tile:GetAttribute("I") or 0
	if math.abs(dx) <= half then
		return i .. "road", Vector3.new(0, -40, 0)
	end
	local s = if dx > 0 then 1 else -1
	return i .. (if s > 0 then "R" else "L"), Vector3.new(s * 70, -12, 0)
end

local function hidePart(pt: Portal, tile: BasePart, part: BasePart)
	if pt.owner[part] then
		return
	end
	local key, from = groupKey(tile, part)
	local g = pt.groups[key]
	if not g then
		g = {
			road = string.sub(key, -4) == "road",
			parts = {},
			cfs = {},
			from = from,
			p = pOf(tile.Position) - tile.Size.Z / 2,
			done = false,
		}
		pt.groups[key] = g
	end
	if g.start then
		return -- порция уже летит или на месте: новую деталь не прячем
	end
	table.insert(g.parts, part)
	table.insert(g.cfs, part.CFrame)
	pt.owner[part] = g
	part.CFrame = part.CFrame + HIDE
end

-- деталь плитки за порталом? (сама плитка портала и всё до стекла остаются)
local function shouldHide(pt: Portal, tile: BasePart, part: BasePart): boolean
	if pt.revealed then
		return false
	end
	local i = tile:GetAttribute("I") or 0
	if i > pt.tileI then
		return true
	end
	if i == pt.tileI and part ~= tile then
		if string.sub(part.Name, 1, 7) == "Passage" or part:IsDescendantOf(pt.glass) or part == pt.glass then
			return false
		end
		return pOf(part.Position) > pt.glassP + 3
	end
	return false
end

local function tileOf(d: Instance, track: Instance): BasePart?
	local cur = d
	while cur and cur.Parent ~= track do
		cur = cur.Parent :: Instance
	end
	if cur and cur:IsA("BasePart") then
		return cur
	end
	return nil
end

local function consider(pt: Portal, track: Instance, d: Instance)
	if not d:IsA("BasePart") then
		return
	end
	local tile = tileOf(d, track)
	if tile and shouldHide(pt, tile, d) then
		hidePart(pt, tile, d)
	end
end

---------------------------------------------------------------- вихрь и метка на стекле

local function fxPart(props: { [string]: any }): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = workspace
	return p
end

local function decorate(pt: Portal)
	local g = pt.glass
	local tile = g.Parent
	local loc = tile and tile:GetAttribute("Loc")
	local color = LOC_COLORS[loc or ""] or Color3.new(1, 1, 1)
	local w, h = g.Size.X, g.Size.Y
	-- вихрь за стеклом: 4 спиральных рукава из светящихся блоков, крутится (step)
	for arm = 0, 3 do
		for k = 1, 8 do
			local r = 1 + k * 1.45
			local a = arm * math.pi / 2 + k * 0.42
			local s = 0.5 + k * 0.22
			local part = fxPart({
				Name = "TR_Vortex",
				Color = color:Lerp(Color3.new(1, 1, 1), 0.35 - k * 0.03),
				Size = Vector3.new(s * 1.6, s, 0.1),
				-- непрозрачный и перед рябью (ForceField) стекла: рябь прорезает полупрозрачное за собой
			})
			local base = CFrame.new(0, 0, -0.4) * CFrame.Angles(0, 0, a) * CFrame.new(r, 0, 0) * CFrame.Angles(0, 0, math.pi / 2)
			table.insert(pt.spin, { part = part, base = base })
			table.insert(pt.fx, part)
		end
	end
	local core = fxPart({
		Name = "TR_VortexCore",
		Shape = Enum.PartType.Cylinder,
		Color = Color3.new(1, 1, 1):Lerp(color, 0.3),
		Size = Vector3.new(0.1, 4, 4),
		CFrame = g.CFrame * CFrame.new(0, 0, -0.4) * CFrame.Angles(0, math.rad(90), 0),
	})
	table.insert(pt.fx, core)
	-- жёлтая кромка по краю стекла: мерцает (step), «бей сюда»
	for _, e in { { 0, h / 2 - 0.25, w, 0.5 }, { 0, -h / 2 + 0.25, w, 0.5 }, { w / 2 - 0.25, 0, 0.5, h }, { -w / 2 + 0.25, 0, 0.5, h } } do
		local edge = fxPart({
			Name = "TR_GlassEdge",
			Color = YELLOW,
			Size = Vector3.new(e[3], e[4], 0.1),
			CFrame = g.CFrame * CFrame.new(e[1], e[2], 0.4),
		})
		table.insert(pt.fx, edge)
	end
end

local function clearFx(pt: Portal)
	for _, f in pt.fx do
		f:Destroy()
	end
	table.clear(pt.fx)
	table.clear(pt.spin)
end

---------------------------------------------------------------- сборка

local flash: Frame? = nil
local function whiteFlash()
	if not flash then
		local gui = Ui.screen({
			Name = "TR_PortalFlash",
			ResetOnSpawn = false,
			IgnoreGuiInset = true,
			DisplayOrder = 30,
			Parent = player:WaitForChild("PlayerGui"),
		})
		flash = Ui.new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Parent = gui,
		})
	end
	local f = flash :: Frame
	f.BackgroundTransparency = 0.25
	TweenService:Create(f, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end

function PortalReveal.reveal(glass: BasePart)
	local pt = portals[glass]
	if not pt or pt.revealed then
		return
	end
	pt.revealed = true
	clearFx(pt)
	whiteFlash()
	local now = os.clock()
	-- тест: TR_DevRevealSlow (только MCP) замедляет сборку для раскадровки
	slow = player:GetAttribute("TR_DevRevealSlow") or 1
	for _, g in pt.groups do
		-- дорога всегда в обычном темпе (иначе на раскадровке игрок падал бы в пропасть)
		local k = if g.road then 1 else slow
		g.start = now + (0.05 + math.max(0, g.p - pt.glassP) / (if g.road then ROAD_SPEED else SPEED)) * k
	end
	-- старый мир за спиной уходит вниз (всё, что дальше 3 stud позади стекла)
	local track = State.track()
	if track then
		local old: Group =
			{ road = false, parts = {}, cfs = {}, from = Vector3.new(0, -70, 0), p = 0, start = now + 0.2, done = false }
		for _, d in track:GetDescendants() do
			if d:IsA("BasePart") and not pt.owner[d] and pOf(d.Position) < pt.glassP - 3 then
				local tile = tileOf(d, track)
				local ti = tile and tile:GetAttribute("I") or 0
				if ti < pt.tileI or (ti == pt.tileI and string.sub(d.Name, 1, 7) == "Passage") then
					table.insert(old.parts, d)
					table.insert(old.cfs, d.CFrame)
				end
			end
		end
		table.insert(sinking, old)
	end
end

local function easeOutBack(x: number): number
	local c1, c3 = 1.4, 2.4
	return 1 + c3 * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end

local function moveGroup(g: Group, offset: Vector3)
	local list = table.create(#g.cfs)
	for i, cf in g.cfs do
		list[i] = cf + offset
	end
	workspace:BulkMoveTo(g.parts, list, Enum.BulkMoveMode.FireCFrameChanged)
end

local function step()
	local now = os.clock()
	local track = State.track()
	if not State.onTrack() or not track then
		table.clear(sinking)
		for _, pt in portals do
			clearFx(pt)
		end
		table.clear(portals)
		return
	end
	-- новые порталы на дорожке
	for _, t in track:GetChildren() do
		local glass = t:FindFirstChild("PortalGlass")
		if glass and glass:IsA("BasePart") and not portals[glass] then
			local pt: Portal = {
				glass = glass,
				glassP = glass:GetAttribute("P") or pOf(glass.Position),
				tileI = t:GetAttribute("I") or 0,
				groups = {},
				owner = {},
				revealed = pOf(player.Character and player.Character:GetPivot().Position or Vector3.zero)
					> (glass:GetAttribute("P") or 0),
				fx = {},
				spin = {},
			}
			portals[glass] = pt
			if not pt.revealed then
				decorate(pt)
				for _, d in track:GetDescendants() do
					consider(pt, track, d)
				end
			end
		end
	end
	local pp = State.progress()
	for glass, pt in portals do
		if not glass.Parent then
			clearFx(pt)
			portals[glass] = nil
			continue
		end
		-- пролетел стекло, а сигнала не было (лаг): собрать всё равно
		if not pt.revealed and pp > pt.glassP + 1 then
			PortalReveal.reveal(glass)
		end
		if not pt.revealed then
			-- вихрь крутится, кромка мерцает
			local spinCf = glass.CFrame * CFrame.Angles(0, 0, -now * 1.6)
			for _, s in pt.spin do
				s.part.CFrame = spinCf * s.base
			end
			local pulse = 0.35 + 0.3 * math.sin(now * 5)
			for _, f in pt.fx do
				if f.Name == "TR_GlassEdge" then
					(f :: BasePart).Transparency = pulse
				end
			end
		else
			for _, g in pt.groups do
				if not g.done and g.start and now >= g.start then
					local a = math.clamp((now - g.start) / (DUR * (if g.road then 0.75 else slow)), 0, 1)
					moveGroup(g, g.from * (1 - easeOutBack(a)))
					if a >= 1 then
						g.done = true
					end
				end
			end
		end
	end
	for i = #sinking, 1, -1 do
		local g = sinking[i]
		local start = g.start :: number
		if now >= start then
			local a = math.clamp((now - start) / 1.1, 0, 1)
			moveGroup(g, g.from * a * a)
			if a >= 1 then
				table.remove(sinking, i)
			end
		end
	end
end

function PortalReveal.start()
	RunService.RenderStepped:Connect(step)
	-- детали, пришедшие с сервера позже (плитки строятся по ходу забега), прячем сразу
	RunService.Heartbeat:Connect(function()
		local track = State.track()
		if track ~= watched then
			if trackConn then
				trackConn:Disconnect()
				trackConn = nil
			end
			watched = track
			if track then
				trackConn = track.DescendantAdded:Connect(function(d)
					for _, pt in portals do
						consider(pt, track, d)
					end
				end)
			end
		end
	end)
end

return PortalReveal
