-- Рисует все дыры: тонкая невидимая плита на земле + SurfaceGui с кругами (обод, кольца глубины, чернота).
-- Картинки-ассеты не нужны: круги это Frame с UICorner. Над дырой ник.
-- Своя дыра берёт позицию из HoleController, чужие плавно догоняют снапшоты сервера.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Net = require(Shared.Net)

local HoleVisuals = {}

local Hole
local SwallowFX
local View
local Settings
local localPlayer = Players.LocalPlayer

-- цвета ободов (по UserId), красный оставляем для PvP
local RIMS = {
	Color3.fromRGB(80, 200, 255),
	Color3.fromRGB(120, 230, 90),
	Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(190, 110, 255),
	Color3.fromRGB(255, 140, 200),
	Color3.fromRGB(255, 255, 255),
}
local PVP_RIM = Color3.fromRGB(235, 50, 50)

local function skinColor(p: Player): Color3
	local id = p:GetAttribute("SkinRim")
	if id == "vip" then
		return Color3.fromHSV((os.clock() * 0.25) % 1, 0.7, 1)
	end
	for _, s in Config.Skins do
		if s.id == id and id ~= "default" then
			return s.color
		end
	end
	return RIMS[(p.UserId % #RIMS) + 1]
end

local function trailColor(p: Player): Color3?
	local id = p:GetAttribute("SkinTrail")
	if not id or id == "" then
		return nil
	end
	for _, t in Config.Trails do
		if t.id == id then
			return t.color
		end
	end
	return nil
end

-- след: плоские кружки, которые гаснут
type Dot = { part: Part, t: number, x: number, z: number, size: number }
local dots: { Dot } = {}
local lastDot: { [Player]: Vector2 } = {}

local function spawnDot(pos: Vector2, size: number, color: Color3)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Shape = Enum.PartType.Cylinder
	part.Color = color
	part.Transparency = 0.2
	part.Parent = workspace:FindFirstChild("Holes")
	table.insert(dots, { part = part, t = 0, x = pos.X, z = pos.Y, size = size })
end

type Visual = {
	part: Part,
	disk: Part,
	rim: Frame,
	body: CanvasGroup?, -- чужая дыра целиком (чтобы делать её полупрозрачной)
	label: TextLabel,
	billboard: BillboardGui,
	pos: Vector2, -- что рисуем
	target: Vector2, -- куда тянемся (для чужих)
}
local visuals: { [Player]: Visual } = {}
-- чужая дыра во столько раз больше своей начинает становиться прозрачной, полностью за GHOST_RANGE
local GHOST_FROM, GHOST_RANGE, GHOST_MAX = 3, 6, 0.85

local folder = Instance.new("Folder")
folder.Name = "Holes"
folder.Parent = workspace

local function circle(parent: Instance, scale: number, color: Color3, z: number): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = UDim2.fromScale(scale, scale)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.ZIndex = z
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = f
	f.Parent = parent
	return f
end

local function create(player: Player): Visual
	local part = Instance.new("Part")
	part.Name = player.Name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 0.01, 1)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(512, 512)
	gui.LightInfluence = 0
	gui.Adornee = part
	gui.Parent = part

	local rim
	local body: CanvasGroup? = nil
	if player == localPlayer then
		-- своя дыра это настоящая яма (SwallowFX + вырез земли): рисуем только кольцо обода,
		-- оно же прячет ступеньки плиток по краю выреза
		rim = circle(gui, 0.88, RIMS[(player.UserId % #RIMS) + 1], 1)
		rim.BackgroundTransparency = 1
		local stroke = Instance.new("UIStroke")
		stroke.Name = "Ring"
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Thickness = 512 * 0.06
		stroke.Color = rim.BackgroundColor3
		stroke.Parent = rim
		rim:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
			stroke.Color = rim.BackgroundColor3
		end)
	else
		body = Instance.new("CanvasGroup")
		body.Size = UDim2.fromScale(1, 1)
		body.BackgroundTransparency = 1
		body.Parent = gui
		rim = circle(body, 1, RIMS[(player.UserId % #RIMS) + 1], 1)
		circle(body, 0.9, Color3.fromRGB(34, 34, 42), 2)
		circle(body, 0.84, Color3.fromRGB(16, 16, 22), 3)
		circle(body, 0.74, Color3.fromRGB(6, 6, 10), 4)
		circle(body, 0.6, Color3.new(0, 0, 0), 5)
	end

	-- аккреционный диск для космических миров (светящееся кольцо вокруг чёрной дыры)
	local disk = Instance.new("Part")
	disk.Name = "Disk"
	disk.Anchored = true
	disk.CanCollide = false
	disk.CanQuery = false
	disk.CanTouch = false
	disk.CastShadow = false
	disk.Transparency = 1
	disk.Size = Vector3.new(1, 0.01, 1)
	local dgui = Instance.new("SurfaceGui")
	dgui.Face = Enum.NormalId.Top
	dgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	dgui.CanvasSize = Vector2.new(512, 512)
	dgui.LightInfluence = 0
	dgui.Brightness = 2
	dgui.Adornee = disk
	dgui.Parent = disk
	for i, c in { { 1, Color3.fromRGB(150, 70, 255), 0.75 }, { 0.82, Color3.fromRGB(255, 120, 60), 0.45 }, { 0.68, Color3.fromRGB(255, 220, 140), 0.2 } } do
		local f = circle(dgui, c[1], c[2], i)
		f.BackgroundTransparency = c[3]
	end
	disk.Parent = folder

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(220, 30)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = math.huge
	bb.Adornee = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = player.DisplayName
	label.Parent = bb
	bb.Parent = part

	part.Parent = folder
	return {
		part = part,
		disk = disk,
		rim = rim,
		body = body,
		label = label,
		billboard = bb,
		pos = Vector2.zero,
		target = Vector2.zero,
	}
end

-- где сейчас нарисована дыра игрока (в координатах мира) и её размер
function HoleVisuals.posOf(userId: number): (Vector2?, number?)
	local p = Players:GetPlayerByUserId(userId)
	if not p then
		return nil, nil
	end
	if p == localPlayer then
		return Hole.pos, Hole.size()
	end
	local v = visuals[p]
	if not v then
		return nil, nil
	end
	return v.pos, p:GetAttribute("HoleSize")
end

function HoleVisuals.init(_, controllers)
	Hole = controllers.HoleController
	SwallowFX = controllers.SwallowFX
	View = controllers.View
	Settings = controllers.SettingsPanel
end

function HoleVisuals.start()
	Net.unreliable("HoleSnapshot").OnClientEvent:Connect(function(list)
		for _, entry in list do
			local p = Players:GetPlayerByUserId(entry[1])
			if p and p ~= localPlayer then
				local v = visuals[p]
				if v then
					v.target = Vector2.new(entry[2], entry[3])
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(p)
		local v = visuals[p]
		if v then
			v.part:Destroy()
			v.disk:Destroy()
			visuals[p] = nil
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		for i = #dots, 1, -1 do
			local d = dots[i]
			d.t += dt
			local a = d.t / 0.9
			if a >= 1 then
				d.part:Destroy()
				table.remove(dots, i)
			else
				local sz = View.len(d.size) * (1 - a * 0.6)
				d.part.Size = Vector3.new(math.max(sz * 0.05, 0.001), sz, sz)
				d.part.CFrame = CFrame.new(View.toRender(d.x, Config.GroundY, d.z) + Vector3.new(0, sz * 0.03, 0)) * CFrame.Angles(0, 0, math.rad(90))
				d.part.Transparency = 0.2 + 0.8 * a
			end
		end
		for _, p in Players:GetPlayers() do
			local size = p:GetAttribute("HoleSize")
			if not size then
				continue
			end
			local v = visuals[p]
			if not v then
				v = create(p)
				visuals[p] = v
			end
			if p == localPlayer then
				v.pos = Hole.pos
			else
				-- догоняем снапшот (10 Гц) без рывков
				v.pos = v.pos:Lerp(v.target, 1 - math.exp(-dt * 12))
			end
			local d = View.len(size)
			v.part.Size = Vector3.new(d, math.max(d * 0.002, 0.001), d)
			v.part.CFrame = CFrame.new(View.toRender(v.pos.X, Config.GroundY, v.pos.Y) + Vector3.new(0, d * 0.004, 0))
			local space = Growth.world(workspace:GetAttribute("H_World")).space
			if space then
				v.disk.Size = Vector3.new(d * 1.9, math.max(d * 0.002, 0.001), d * 1.9)
				v.disk.CFrame = v.part.CFrame * CFrame.new(0, -d * 0.002, 0) * CFrame.Angles(0, os.clock() * 0.8, 0)
				v.disk.Parent = folder
			else
				v.disk.Parent = nil
			end
			v.billboard.StudsOffset = Vector3.new(0, d * 0.75, 0)
			local hidden = p:GetAttribute("Dead") or (p ~= localPlayer and Settings.get("hideOthers") and not p:GetAttribute("Pvp"))
			-- чужая дыра намного больше своей закрыла бы весь экран чёрным: делаем её "призраком".
			-- Если она может съесть тебя в PvP, остаётся заметнее, чтобы было видно, от кого убегать
			local ghost = 0
			if v.body then
				local ratio = size / math.max(Hole.size(), 1e-6)
				local danger = p:GetAttribute("Pvp") and localPlayer:GetAttribute("Pvp")
				ghost = math.clamp((ratio - GHOST_FROM) / GHOST_RANGE, 0, if danger then 0.5 else GHOST_MAX)
				v.body.GroupTransparency = ghost
				if ghost > 0.4 then
					v.disk.Parent = nil
				end
			end
			v.part.Parent = if hidden then nil else folder
			v.rim.BackgroundColor3 = if p:GetAttribute("Pvp") then PVP_RIM else skinColor(p)
			if p == localPlayer then
				SwallowFX.ownPit(dt)
			end
			local tc = trailColor(p)
			if tc and not hidden and ghost < 0.4 then
				local last = lastDot[p]
				if not last or (last - v.pos).Magnitude > size * 0.35 then
					lastDot[p] = v.pos
					spawnDot(v.pos, size * 0.3, tc)
				end
			end
		end
	end)
end

return HoleVisuals
