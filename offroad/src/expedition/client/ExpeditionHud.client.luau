--!strict
-- Интерфейс миссии: компас сверху (следующий этап, цель, хижины), плашка миссии слева сверху,
-- полоса установки на финале, карта (M) с туманом и хижинами (быстрого перемещения нет), экран итогов.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)

local Controls = require(script.Parent:WaitForChild("Controls"))

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local INK = Color3.fromRGB(245, 240, 228)
local DIM = Color3.fromRGB(150, 146, 138)
local PANEL = Color3.fromRGB(28, 30, 34)
local ACCENT = Color3.fromRGB(96, 156, 230)
local GOLD = Color3.fromRGB(255, 205, 90)

local gui = Instance.new("ScreenGui")
gui.Name = "ExpeditionHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")
local uiScale = Instance.new("UIScale")
uiScale.Parent = gui
local function rescale()
	local v = camera.ViewportSize
	uiScale.Scale = math.clamp(math.min(v.X / 1000, v.Y / 640), 0.5, 1.15)
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()

local function corner(o: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = o
end

local function label(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = INK
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function myCar(): Model?
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	local car = vehicles and typeof(name) == "string" and vehicles:FindFirstChild(name)
	return if car and car:IsA("Model") then car else nil
end

local function poiPosition(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetPivot().Position
	end
	return nil
end

local function csvSet(attr: string): { [string]: boolean }
	local set = {}
	local v = player:GetAttribute(attr)
	if typeof(v) == "string" then
		for id in string.gmatch(v, "[^,]+") do
			set[id] = true
		end
	end
	return set
end

local function poiId(inst: Instance): string
	local id = inst:GetAttribute("PoiId")
	return if typeof(id) == "string" then id else inst:GetFullName()
end

---------------------------------------------------------------- компас
local COMPASS_W = 520
local compass = Instance.new("Frame")
compass.Name = "Compass"
compass.AnchorPoint = Vector2.new(0.5, 0)
compass.Position = UDim2.new(0.5, 0, 0, 8)
compass.Size = UDim2.fromOffset(COMPASS_W, 30)
compass.BackgroundColor3 = PANEL
compass.BackgroundTransparency = 0.45
compass.ClipsDescendants = true
compass.Parent = gui
corner(compass, 8)
local line = Instance.new("Frame")
line.Size = UDim2.new(1, -20, 0, 2)
line.Position = UDim2.new(0, 10, 0.5, 0)
line.BackgroundColor3 = INK
line.BackgroundTransparency = 0.5
line.BorderSizePixel = 0
line.Parent = compass

local DIRS = { { "N", 0 }, { "NE", 45 }, { "E", 90 }, { "SE", 135 }, { "S", 180 }, { "SW", 225 }, { "W", 270 }, { "NW", 315 } }
local dirLabels: { [string]: TextLabel } = {}
for _, d in DIRS do
	dirLabels[d[1]] = label(compass, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(30, 22),
		TextSize = if #d[1] == 1 then 16 else 12,
		BackgroundTransparency = 0,
		BackgroundColor3 = PANEL,
		Text = d[1],
	})
end
local markerPool: { TextLabel } = {}

-- угол направления в градусах (0 = север = -Z)
local function bearing(v: Vector3): number
	return math.deg(math.atan2(v.X, -v.Z))
end

local function placeOnCompass(obj: GuiObject, rel: number): boolean
	local wrapped = (rel + 540) % 360 - 180
	if math.abs(wrapped) > 90 then
		obj.Visible = false
		return false
	end
	obj.Visible = true
	obj.Position = UDim2.fromScale(0.5 + wrapped / 180 * 0.95, 0.5)
	return true
end

local function updateCompass()
	local look = camera.CFrame.LookVector
	local heading = bearing(Vector3.new(look.X, 0, look.Z))
	for _, d in DIRS do
		placeOnCompass(dirLabels[d[1]], d[2] - heading)
	end
	local car = myCar()
	local origin = if car and car.PrimaryPart then car.PrimaryPart.Position else camera.CFrame.Position
	local markers: { { pos: Vector3, text: string, color: Color3 } } = {}
	local nextOrder = player:GetAttribute("MissionNextOrder")
	if typeof(nextOrder) == "number" then
		-- ближайшая точка следующего этапа (на разных дорогах их несколько)
		local best: Vector3? = nil
		for _, st in CollectionService:GetTagged("MissionStage") do
			if st:GetAttribute("Order") == nextOrder and st:IsA("BasePart") then
				if not best or (st.Position - origin).Magnitude < ((best :: Vector3) - origin).Magnitude then
					best = st.Position
				end
			end
		end
		if best then
			table.insert(markers, { pos = best, text = "◆", color = GOLD })
		end
	end
	for _, g in CollectionService:GetTagged("MissionGoal") do
		local p = poiPosition(g)
		if p then
			table.insert(markers, { pos = p, text = "▲", color = INK })
		end
	end
	local open = csvSet("OpenCabins")
	for _, c in CollectionService:GetTagged("Cabin") do
		local p = poiPosition(c)
		if p then
			table.insert(markers, { pos = p, text = "⌂", color = if open[poiId(c)] then ACCENT else DIM })
		end
	end
	for i, m in markers do
		local l = markerPool[i]
		if not l then
			l = label(compass, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(24, 24), TextSize = 18 })
			markerPool[i] = l
		end
		l.Text = m.text
		l.TextColor3 = m.color
		l.ZIndex = 3
		placeOnCompass(l, bearing(m.pos - origin) - heading)
	end
	for i = #markers + 1, #markerPool do
		markerPool[i].Visible = false
	end
end

---------------------------------------------------------------- плашка миссии
local missionPanel = Instance.new("Frame")
missionPanel.Name = "Mission"
missionPanel.Position = UDim2.fromOffset(16, 56)
missionPanel.Size = UDim2.fromOffset(300, 58)
missionPanel.BackgroundColor3 = PANEL
missionPanel.BackgroundTransparency = 0.25
missionPanel.Parent = gui
corner(missionPanel, 10)
local missionTitle = label(missionPanel, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 20), TextSize = 14, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Left, Text = "" })
local missionNext = label(missionPanel, { Position = UDim2.fromOffset(12, 28), Size = UDim2.new(1, -24, 0, 22), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, Text = "" })

local installPanel = Instance.new("Frame")
installPanel.AnchorPoint = Vector2.new(0.5, 0)
installPanel.Position = UDim2.new(0.5, 0, 0, 100)
installPanel.Size = UDim2.fromOffset(360, 50)
installPanel.BackgroundColor3 = PANEL
installPanel.BackgroundTransparency = 0.2
installPanel.Visible = false
installPanel.Parent = gui
corner(installPanel, 10)
local installText = label(installPanel, { Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 20), TextSize = 15, Text = "" })
local installBack = Instance.new("Frame")
installBack.Position = UDim2.fromOffset(14, 30)
installBack.Size = UDim2.new(1, -28, 0, 10)
installBack.BackgroundColor3 = Color3.fromRGB(60, 62, 66)
installBack.Parent = installPanel
corner(installBack, 5)
local installBar = Instance.new("Frame")
installBar.Size = UDim2.fromScale(0, 1)
installBar.BackgroundColor3 = GOLD
installBar.Parent = installBack
corner(installBar, 5)

-- Время и погода под плашкой миссии: игрок понимает, почему стало скользко
local weatherLabel = label(gui, {
	Position = UDim2.fromOffset(16, 120),
	Size = UDim2.fromOffset(300, 24),
	TextSize = 14,
	TextColor3 = INK,
	TextXAlignment = Enum.TextXAlignment.Left,
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.35,
	Text = "",
})
corner(weatherLabel, 8)
local weatherPad = Instance.new("UIPadding")
weatherPad.PaddingLeft = UDim.new(0, 12)
weatherPad.Parent = weatherLabel
task.spawn(function()
	local Lighting = game:GetService("Lighting")
	local World = require(Shared.Config.World)
	while true do
		local clock = Lighting.ClockTime
		local id = workspace:GetAttribute("Weather")
		local w = World.weathers[if typeof(id) == "string" then id else "clear"]
		local wet = workspace:GetAttribute("Wetness")
		local wetText = if typeof(wet) == "number" and wet > 0.3 then " · мокро, скользко" else ""
		local ev = workspace:GetAttribute("Event")
		local evText = if ev == "winter" then " · ЗИМА" elseif ev == "storm" then " · БУРЯ" elseif ev == "flood" then " · ПАВОДОК" else ""
		weatherLabel.Text = string.format("%02d:%02d · %s%s%s", math.floor(clock), math.floor((clock % 1) * 60), if w then w.name else "", wetText, evText)
		weatherLabel.TextColor3 = if wetText ~= "" then Color3.fromRGB(150, 200, 255) else INK
		task.wait(0.5)
	end
end)

local function refreshMission()
	local title = workspace:GetAttribute("MissionTitle")
	local total = workspace:GetAttribute("MissionStages")
	local doneN = player:GetAttribute("MissionDone")
	missionTitle.Text = "Миссия: " .. (if typeof(title) == "string" then title else "...")
	local nextTitle = player:GetAttribute("MissionNextTitle")
	missionNext.Text = string.format("%s  (%d/%d)", if typeof(nextTitle) == "string" then nextTitle else "", tonumber(doneN) or 0, tonumber(total) or 0)
	local prog = workspace:GetAttribute("InstallProgress")
	local near = workspace:GetAttribute("InstallNear")
	local need = workspace:GetAttribute("InstallNeed")
	local showInstall = typeof(near) == "number" and near > 0
	installPanel.Visible = showInstall
	if showInstall then
		installBar.Size = UDim2.fromScale(math.clamp(tonumber(prog) or 0, 0, 1), 1)
		installText.Text = if near == need
			then "Установка... все на месте"
			else string.format("Ждём всю группу: %d из %d у цели", near, tonumber(need) or 0)
	end
end
workspace.AttributeChanged:Connect(refreshMission)
refreshMission()

---------------------------------------------------------------- карта (M)
local mapAction = Instance.new("InputAction")
mapAction.Name = "Map"
mapAction.Type = Enum.InputActionType.Bool
mapAction.Parent = Controls.actions.Throttle.Parent
local mb = Instance.new("InputBinding")
mb.KeyCode = Enum.KeyCode.M
mb.Parent = mapAction
local mb2 = Instance.new("InputBinding")
mb2.KeyCode = Enum.KeyCode.DPadLeft
mb2.Parent = mapAction

local GRID = 48
local mapFrame = Instance.new("Frame")
mapFrame.Name = "Map"
mapFrame.AnchorPoint = Vector2.new(0.5, 0.5)
mapFrame.Position = UDim2.fromScale(0.5, 0.5)
mapFrame.Size = UDim2.fromOffset(520, 560)
mapFrame.BackgroundColor3 = PANEL
mapFrame.Visible = false
mapFrame:SetAttribute("Modal", true) -- курсор свободен, пока открыта карта
mapFrame.Parent = gui
corner(mapFrame, 12)
label(mapFrame, { Position = UDim2.fromOffset(16, 8), Size = UDim2.fromOffset(400, 26), TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, Text = "Карта · нажми на открытую хижину, чтобы переместиться" })
local grid = Instance.new("Frame")
grid.Position = UDim2.fromOffset(10, 40)
grid.Size = UDim2.fromOffset(500, 500)
grid.BackgroundColor3 = Color3.fromRGB(20, 22, 24)
grid.ClipsDescendants = true
grid.Parent = mapFrame
local icons = Instance.new("Frame")
icons.BackgroundTransparency = 1
icons.Size = UDim2.fromScale(1, 1)
icons.ZIndex = 5
icons.Parent = grid

local mapCenter = Vector3.zero
local mapSize = 900
local fog: { Frame } = {}
local seen: { boolean } = {}
local built = false

local MATERIAL_COLORS: { [Enum.Material]: Color3 } = {
	[Enum.Material.Grass] = Color3.fromRGB(96, 140, 70),
	[Enum.Material.LeafyGrass] = Color3.fromRGB(86, 128, 64),
	[Enum.Material.Ground] = Color3.fromRGB(130, 110, 80),
	[Enum.Material.Mud] = Color3.fromRGB(92, 72, 52),
	[Enum.Material.Sand] = Color3.fromRGB(210, 190, 140),
	[Enum.Material.Snow] = Color3.fromRGB(235, 240, 245),
	[Enum.Material.Rock] = Color3.fromRGB(120, 118, 116),
	[Enum.Material.Slate] = Color3.fromRGB(100, 100, 104),
	[Enum.Material.Water] = Color3.fromRGB(70, 120, 170),
	[Enum.Material.Ice] = Color3.fromRGB(190, 220, 235),
}

local function cellIndex(pos: Vector3): number?
	local u = (pos.X - (mapCenter.X - mapSize / 2)) / mapSize
	local v = (pos.Z - (mapCenter.Z - mapSize / 2)) / mapSize
	if u < 0 or u >= 1 or v < 0 or v >= 1 then
		return nil
	end
	return math.floor(v * GRID) * GRID + math.floor(u * GRID) + 1
end

local function readBounds()
	local center = workspace:GetAttribute("MapCenter")
	local size = workspace:GetAttribute("MapSize")
	mapCenter = if typeof(center) == "Vector3" then center else Vector3.zero
	mapSize = if typeof(size) == "number" then size else 900
end
readBounds()
workspace:GetAttributeChangedSignal("MapSize"):Connect(readBounds)

local function buildMap()
	built = true
	readBounds()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = false
	local step = mapSize / GRID
	for j = 0, GRID - 1 do
		for i = 0, GRID - 1 do
			local x = mapCenter.X - mapSize / 2 + (i + 0.5) * step
			local z = mapCenter.Z - mapSize / 2 + (j + 0.5) * step
			local hit = workspace:Raycast(Vector3.new(x, 2000, z), Vector3.new(0, -4000, 0), params)
			local color = Color3.fromRGB(40, 44, 40)
			if hit then
				color = MATERIAL_COLORS[hit.Material] or Color3.fromRGB(120, 120, 110)
				local shade = math.clamp(0.75 + hit.Position.Y / 600, 0.6, 1.2)
				color = Color3.new(math.min(color.R * shade, 1), math.min(color.G * shade, 1), math.min(color.B * shade, 1))
			end
			local cell = Instance.new("Frame")
			cell.BorderSizePixel = 0
			cell.BackgroundColor3 = color
			cell.Size = UDim2.fromScale(1 / GRID + 0.002, 1 / GRID + 0.002)
			cell.Position = UDim2.fromScale(i / GRID, j / GRID)
			cell.Parent = grid
			local f = Instance.new("Frame")
			f.BorderSizePixel = 0
			f.BackgroundColor3 = Color3.fromRGB(16, 18, 20)
			f.BackgroundTransparency = 0.05
			f.Size = cell.Size
			f.Position = cell.Position
			f.ZIndex = 2
			f.Parent = grid
			table.insert(fog, f)
			f.Visible = not seen[#fog]
		end
		if j % 8 == 0 then
			task.wait()
		end
	end
end

-- туман войны: открываем клетки в 180 стадах (50 м) от машины
local function revealAround(pos: Vector3)
	local step = mapSize / GRID
	local r = math.ceil(180 / step)
	local idx = cellIndex(pos)
	if not idx then
		return
	end
	local ci = (idx - 1) % GRID
	local cj = (idx - 1) // GRID
	for dj = -r, r do
		for di = -r, r do
			local i, j = ci + di, cj + dj
			if i >= 0 and i < GRID and j >= 0 and j < GRID and di * di + dj * dj <= r * r then
				local k = j * GRID + i + 1
				if not seen[k] then
					seen[k] = true
					if fog[k] then
						fog[k].Visible = false
					end
				end
			end
		end
	end
end

local function mapPoint(pos: Vector3): UDim2
	return UDim2.fromScale((pos.X - (mapCenter.X - mapSize / 2)) / mapSize, (pos.Z - (mapCenter.Z - mapSize / 2)) / mapSize)
end

local function refreshIcons()
	for _, c in icons:GetChildren() do
		c:Destroy()
	end
	local open = csvSet("OpenCabins")
	for _, c in CollectionService:GetTagged("Cabin") do
		local p = poiPosition(c)
		if p then
			local id = poiId(c)
			local b = Instance.new("TextButton")
			b.AnchorPoint = Vector2.new(0.5, 0.5)
			b.Size = UDim2.fromOffset(26, 26)
			b.Position = mapPoint(p)
			b.Text = "⌂"
			b.TextSize = 18
			b.Font = Enum.Font.GothamBold
			b.TextColor3 = INK
			b.BackgroundColor3 = if open[id] then ACCENT else Color3.fromRGB(70, 72, 78)
			b.ZIndex = 6
			b.Parent = icons
			b.AutoButtonColor = false -- быстрого перемещения нет, только отметка
			corner(b, 13)
		end
	end
	for _, g in CollectionService:GetTagged("MissionGoal") do
		local p = poiPosition(g)
		if p then
			label(icons, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(26, 26), Position = mapPoint(p), Text = "▲", TextSize = 20, ZIndex = 6 })
		end
	end
	local car = myCar()
	if car and car.PrimaryPart then
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Size = UDim2.fromOffset(12, 12)
		dot.Position = mapPoint(car.PrimaryPart.Position)
		dot.BackgroundColor3 = GOLD
		dot.ZIndex = 7
		dot.Parent = icons
		corner(dot, 6)
	end
end

mapAction.Pressed:Connect(function()
	if not built then
		buildMap()
	end
	mapFrame.Visible = not mapFrame.Visible
	if mapFrame.Visible then
		refreshIcons()
	end
end)

---------------------------------------------------------------- итоги
-- (launch-plan.md 6): затемнение, "Вершина покорена!", строчки появляются по одной, цифры
-- накручиваются со звуком, в конце итог. Монеты уже зачислены сервером.
local TICK_SOUND = "rbxasset://sounds/electronicpingshort.wav"
local function tickSound(pitch: number)
	local snd = Instance.new("Sound")
	snd.SoundId = TICK_SOUND
	snd.Volume = 0.35
	snd.PlaybackSpeed = pitch
	snd.Parent = workspace.CurrentCamera
	snd:Play()
	snd.Ended:Connect(function()
		snd:Destroy()
	end)
end

Net.event("ExpeditionComplete").OnClientEvent:Connect(function(summary: any)
	if typeof(summary) ~= "table" then
		return
	end
	local items = if typeof(summary.items) == "table" then summary.items else {}
	-- свой слой поверх всего интерфейса (лавка, подсказки)
	local layer = Instance.new("ScreenGui")
	layer.Name = "SummaryLayer"
	layer.DisplayOrder = 50
	layer.IgnoreGuiInset = true
	layer.ResetOnSpawn = false
	layer.Parent = gui.Parent
	local shade = Instance.new("Frame")
	shade.Name = "SummaryShade"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 1
	shade.ZIndex = 19
	shade.Parent = layer
	TweenService:Create(shade, TweenInfo.new(0.8), { BackgroundTransparency = 0.45 }):Play()

	local rowH = 30
	local height = 150 + #items * rowH + 70
	local panel = Instance.new("Frame")
	panel.Name = "Summary"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(460, math.min(height, 620))
	panel.BackgroundColor3 = PANEL
	panel.ZIndex = 20
	panel:SetAttribute("Modal", true)
	panel.Parent = layer
	local fit = Instance.new("UIScale")
	local vp = workspace.CurrentCamera.ViewportSize
	fit.Scale = math.min(1, (vp.Y - 30) / panel.Size.Y.Offset, (vp.X - 20) / panel.Size.X.Offset)
	fit.Parent = panel
	corner(panel, 14)
	local title = label(panel, { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 40), TextSize = 30, Text = "Вершина покорена!", ZIndex = 21 })
	title.TextTransparency = 1
	TweenService:Create(title, TweenInfo.new(0.6), { TextTransparency = 0 }):Play()
	label(panel, { Position = UDim2.fromOffset(0, 60), Size = UDim2.new(1, 0, 0, 22), TextSize = 15, TextColor3 = DIM, Text = tostring(summary.title or ""), ZIndex = 21 })

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(24, 96)
	list.Size = UDim2.new(1, -48, 1, -96 - 120)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.CanvasSize = UDim2.fromOffset(0, #items * rowH)
	list.ZIndex = 21
	list.Parent = panel

	local totalLabel = label(panel, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -76), Size = UDim2.new(1, -48, 0, 34), TextSize = 26, TextColor3 = ACCENT, Text = "", ZIndex = 21 })
	totalLabel.TextXAlignment = Enum.TextXAlignment.Right

	local back = Instance.new("TextButton")
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.3, 0, 1, -18)
	back.Size = UDim2.fromOffset(170, 44)
	back.BackgroundColor3 = ACCENT
	back.TextColor3 = INK
	back.Font = Enum.Font.GothamBold
	back.TextSize = 16
	back.Text = "В лобби вместе"
	back.ZIndex = 21
	back.Visible = false
	back.Parent = panel
	corner(back, 10)
	back.Activated:Connect(function()
		Net.event("ReturnToLobby"):FireServer({ together = true })
	end)
	local stay = back:Clone()
	stay.Position = UDim2.new(0.7, 0, 1, -18)
	stay.BackgroundColor3 = Color3.fromRGB(70, 72, 78)
	stay.Text = "Покататься ещё"
	stay.Parent = panel
	stay.Activated:Connect(function()
		layer:Destroy()
	end)

	-- торжественная музыка (бесплатная библиотека Roblox, APM "Heroic Quest")
	local music = Instance.new("Sound")
	music.SoundId = "rbxassetid://1845423103"
	music.Volume = 0.4
	music.Parent = layer
	music:Play()
	-- строчки по одной, цифра накручивается
	task.spawn(function()
		task.wait(1)
		local total = 0
		for i, item in items do
			local coins = tonumber(item.coins) or 0
			local row = label(list, { Position = UDim2.fromOffset(0, (i - 1) * rowH), Size = UDim2.new(1, -10, 0, rowH), TextSize = 18, Text = tostring(item.text), ZIndex = 22 })
			row.TextXAlignment = Enum.TextXAlignment.Left
			local num = label(row, { Size = UDim2.fromScale(1, 1), TextSize = 18, TextColor3 = ACCENT, Text = "+0", ZIndex = 22 })
			num.TextXAlignment = Enum.TextXAlignment.Right
			list.CanvasPosition = Vector2.new(0, math.max(0, i * rowH - list.AbsoluteSize.Y))
			local steps = math.clamp(coins, 1, 12)
			for k = 1, steps do
				num.Text = "+" .. math.floor(coins * k / steps + 0.5)
				tickSound(0.9 + 0.5 * k / steps)
				task.wait(0.04)
			end
			total += coins
			totalLabel.Text = "Итого: " .. total .. " монет"
			task.wait(0.25)
		end
		if #items == 0 then
			totalLabel.Text = "Итого: " .. tostring(summary.coins or 0) .. " монет"
		end
		tickSound(1.6)
		back.Visible = true
		stay.Visible = true
	end)
end)

-- Поражение (решение автора 29.10.2026): все выбыли. Итоги с рангом, кнопка "Попробовать снова":
-- нужно, чтобы нажали все, счётчик N/M виден всем. Все нажали = новый заезд с новой картой.
local RANK_COLOR = {
	S = Color3.fromRGB(255, 205, 60),
	A = Color3.fromRGB(120, 220, 120),
	B = Color3.fromRGB(110, 180, 255),
	C = Color3.fromRGB(220, 220, 220),
	D = Color3.fromRGB(200, 120, 110),
}
Net.event("ExpeditionDefeat").OnClientEvent:Connect(function(summary: any)
	if typeof(summary) ~= "table" then
		return
	end
	local old = gui.Parent and gui.Parent:FindFirstChild("DefeatLayer")
	if old then
		old:Destroy()
	end
	local items = if typeof(summary.items) == "table" then summary.items else {}
	local layer = Instance.new("ScreenGui")
	layer.Name = "DefeatLayer"
	layer.DisplayOrder = 50
	layer.IgnoreGuiInset = true
	layer.ResetOnSpawn = false
	layer.Parent = gui.Parent
	local shade = Instance.new("Frame")
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 1
	shade.ZIndex = 19
	shade.Parent = layer
	TweenService:Create(shade, TweenInfo.new(0.8), { BackgroundTransparency = 0.4 }):Play()

	local rowH = 30
	local height = 230 + math.max(#items, 1) * rowH + 70
	local panel = Instance.new("Frame")
	panel.Name = "Defeat"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(460, math.min(height, 640))
	panel.BackgroundColor3 = PANEL
	panel.ZIndex = 20
	panel:SetAttribute("Modal", true)
	panel.Parent = layer
	local fit = Instance.new("UIScale")
	local vp = workspace.CurrentCamera.ViewportSize
	fit.Scale = math.min(1, (vp.Y - 30) / panel.Size.Y.Offset, (vp.X - 20) / panel.Size.X.Offset)
	fit.Parent = panel
	corner(panel, 14)
	label(panel, { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 36), TextSize = 28, Text = "Экспедиция провалена", ZIndex = 21 })
	local minutes = tonumber(summary.minutes) or 0
	label(panel, {
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 15,
		TextColor3 = DIM,
		Text = string.format("Пройдено %d%% пути, время %d:%02d", tonumber(summary.percent) or 0, math.floor(minutes), math.floor((minutes % 1) * 60)),
		ZIndex = 21,
	})
	-- ранг: большая буква, вылетает с "ударом"
	local letter = tostring(summary.rank or "D")
	label(panel, { Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 0, 20), TextSize = 14, TextColor3 = DIM, Text = "Ранг заезда", ZIndex = 21 })
	local rank = label(panel, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 104), Size = UDim2.fromOffset(120, 70), TextSize = 64, TextColor3 = RANK_COLOR[letter] or ACCENT, Text = letter, ZIndex = 21 })
	rank.TextTransparency = 1
	local rankScale = Instance.new("UIScale")
	rankScale.Scale = 2.2
	rankScale.Parent = rank

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(24, 186)
	list.Size = UDim2.new(1, -48, 1, -186 - 130)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.CanvasSize = UDim2.fromOffset(0, #items * rowH)
	list.ZIndex = 21
	list.Parent = panel

	local totalLabel = label(panel, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -84), Size = UDim2.new(1, -48, 0, 34), TextSize = 24, TextColor3 = ACCENT, Text = "", ZIndex = 21 })
	totalLabel.TextXAlignment = Enum.TextXAlignment.Right

	local retry = Instance.new("TextButton")
	retry.AnchorPoint = Vector2.new(0.5, 1)
	retry.Position = UDim2.new(0.33, 0, 1, -22)
	retry.Size = UDim2.fromOffset(220, 48)
	retry.BackgroundColor3 = ACCENT
	retry.TextColor3 = INK
	retry.Font = Enum.Font.GothamBold
	retry.TextSize = 16
	retry.ZIndex = 21
	retry.Parent = panel
	corner(retry, 10)
	local lobby = retry:Clone()
	lobby.Position = UDim2.new(0.8, 0, 1, -22)
	lobby.Size = UDim2.fromOffset(120, 48)
	lobby.BackgroundColor3 = Color3.fromRGB(70, 72, 78)
	lobby.TextColor3 = Color3.new(1, 1, 1)
	lobby.Text = "В лобби"
	lobby.Parent = panel
	lobby.Activated:Connect(function()
		Net.event("ReturnToLobby"):FireServer({})
	end)
	local voted = false
	local function refreshVotes()
		local n = tonumber(workspace:GetAttribute("RetryVotes")) or 0
		local need = tonumber(workspace:GetAttribute("RetryNeed")) or 1
		if voted then
			retry.Text = string.format("Ждём остальных %d/%d", n, need)
			retry.BackgroundColor3 = Color3.fromRGB(110, 112, 118)
		else
			retry.Text = string.format("Попробовать снова %d/%d", n, need)
		end
	end
	retry.Activated:Connect(function()
		if voted then
			return
		end
		voted = true
		Net.event("RetryVote"):FireServer()
		refreshVotes()
	end)
	local conns = {
		workspace:GetAttributeChangedSignal("RetryVotes"):Connect(refreshVotes),
		workspace:GetAttributeChangedSignal("RetryNeed"):Connect(refreshVotes),
		-- новый заезд на этом же сервере (Studio): окно закрыть
		workspace:GetAttributeChangedSignal("RunDefeat"):Connect(function()
			if workspace:GetAttribute("RunDefeat") ~= true then
				layer:Destroy()
			end
		end),
	}
	layer.Destroying:Connect(function()
		for _, c in conns do
			c:Disconnect()
		end
	end)
	refreshVotes()

	task.spawn(function()
		task.wait(0.8)
		local total = 0
		for i, item in items do
			local coins = tonumber(item.coins) or 0
			local row = label(list, { Position = UDim2.fromOffset(0, (i - 1) * rowH), Size = UDim2.new(1, -10, 0, rowH), TextSize = 18, Text = tostring(item.text), ZIndex = 22 })
			row.TextXAlignment = Enum.TextXAlignment.Left
			local num = label(row, { Size = UDim2.fromScale(1, 1), TextSize = 18, TextColor3 = ACCENT, Text = "+0", ZIndex = 22 })
			num.TextXAlignment = Enum.TextXAlignment.Right
			list.CanvasPosition = Vector2.new(0, math.max(0, i * rowH - list.AbsoluteSize.Y))
			local steps = math.clamp(coins, 1, 12)
			for k = 1, steps do
				num.Text = "+" .. math.floor(coins * k / steps + 0.5)
				tickSound(0.9 + 0.5 * k / steps)
				task.wait(0.04)
			end
			total += coins
			totalLabel.Text = "Заработано: " .. total .. " монет"
			task.wait(0.2)
		end
		if #items == 0 then
			totalLabel.Text = "Заработано: " .. tostring(summary.coins or 0) .. " монет"
		end
		task.wait(0.3)
		TweenService:Create(rank, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { TextTransparency = 0 }):Play()
		TweenService:Create(rankScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		tickSound(1.6)
	end)
end)

---------------------------------------------------------------- обновление
player.AttributeChanged:Connect(function(name)
	if string.sub(name, 1, 7) == "Mission" then
		refreshMission()
	end
end)

local acc = 0
RunService.RenderStepped:Connect(function(dt)
	updateCompass()
	acc += dt
	if acc > 0.5 then
		acc = 0
		local car = myCar()
		if car and car.PrimaryPart then
			revealAround(car.PrimaryPart.Position)
		end
		if mapFrame.Visible then
			refreshIcons()
		end
	end
end)
