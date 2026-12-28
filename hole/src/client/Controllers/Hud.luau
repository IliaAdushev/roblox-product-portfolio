-- Основной HUD:
--   слева снизу "желудок": наполняется едой до следующего уровня, на нём размер; справа Сингулярности и Материя
--   справа сверху топ-5 сервера по размеру
--   справа колонка кнопок окон (Hud.addButton из других контроллеров)
--   по краям экрана стрелки к другим игрокам
--   сверху баннер объявлений (Hud.banner)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Items = require(Shared.Items)
local Lang = require(Shared.Lang)
local Net = require(Shared.Net)
local UiKit = require(script.Parent.Parent.Ui.UiKit)

local Hud = {}

local Hole, View, HoleVisuals
local player = Players.LocalPlayer
local C = UiKit.colors

-- "желудок" вместо круга (автор 2026-11-13: круг слишком похож на чужую игру).
-- Три картинки (tools/stomach): задник, белая заливка (красим по ходу уровня), контур с мордочкой.
-- Заливка обрезается рамкой снизу вверх: желудок наполняется едой до следующего уровня.
local STOMACH = {
	back = "rbxassetid://104902249211509",
	fill = "rbxassetid://78188644583339",
	front = "rbxassetid://86470947014040",
}
local STOMACH_SIZE = 200
local FILL_EMPTY, FILL_FULL = 0.07, 0.94 -- доля высоты картинки, где у желудка дно и верх
local fillClip: Frame
local fillImage: ImageLabel
local stomachScale: UIScale
local shownT = 0
local lastSize = 0
local sizeLabel: TextLabel
local unitLabel: TextLabel
local matterLabel: TextLabel
local boostLabel: TextLabel -- "🚀 x2 12:34", пока действует буст роста
local singLabel: TextLabel
local column: Frame
local topList: Frame
local arrows: { [Player]: Frame } = {}
local bannerFrame: Frame

-- цвет еды в желудке по ходу уровня: фиолетовый → красный → оранжевый → жёлтый
local function fillColor(t: number): Color3
	if t < 0.5 then
		return Color3.fromRGB(170, 100, 240):Lerp(Color3.fromRGB(245, 90, 100), t * 2)
	end
	return Color3.fromRGB(245, 90, 100):Lerp(Color3.fromRGB(255, 200, 60), (t - 0.5) * 2)
end

local function img(parent: Instance, id: string, z: number): ImageLabel
	local i = Instance.new("ImageLabel")
	i.BackgroundTransparency = 1
	i.Image = id
	i.Size = UDim2.fromOffset(STOMACH_SIZE, STOMACH_SIZE)
	i.ZIndex = z
	i.Parent = parent
	return i
end

local function buildRing(parent: Instance)
	local holder = Instance.new("Frame")
	holder.Name = "Stomach"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0, 1)
	holder.Position = UDim2.new(0, 10, 1, -10)
	holder.Size = UDim2.fromOffset(STOMACH_SIZE, STOMACH_SIZE)
	holder.Parent = parent
	stomachScale = Instance.new("UIScale")
	stomachScale.Parent = holder

	img(holder, STOMACH.back, 1)
	-- рамка снизу, её высота = уровень еды; картинка заливки внутри стоит неподвижно
	fillClip = Instance.new("Frame")
	fillClip.BackgroundTransparency = 1
	fillClip.ClipsDescendants = true
	fillClip.AnchorPoint = Vector2.new(0, 1)
	fillClip.Position = UDim2.fromScale(0, 1)
	fillClip.Size = UDim2.fromScale(1, FILL_EMPTY)
	fillClip.ZIndex = 2
	fillClip.Parent = holder
	fillImage = img(fillClip, STOMACH.fill, 2)
	fillImage.AnchorPoint = Vector2.new(0, 1)
	fillImage.Position = UDim2.fromScale(0, 1)
	img(holder, STOMACH.front, 3)

	-- размер числом на животике, под мордочкой
	local disc = Instance.new("Frame")
	disc.BackgroundTransparency = 1
	disc.Size = UDim2.fromOffset(150, 70)
	disc.Position = UDim2.fromOffset(30, 124)
	disc.ZIndex = 4
	disc.Parent = holder
	sizeLabel = UiKit.label(disc, "0.10", 40, Color3.new(1, 1, 1))
	local sizeStroke = sizeLabel:FindFirstChildOfClass("UIStroke") :: UIStroke
	sizeStroke.Thickness = 4
	sizeLabel.Size = UDim2.new(1, 0, 0, 44)
	sizeLabel.ZIndex = 5
	local studs = UiKit.label(disc, Lang.t("mm"), 22, Color3.fromRGB(255, 225, 90))
	unitLabel = studs
	studs.Size = UDim2.new(1, 0, 0, 24)
	studs.Position = UDim2.fromOffset(0, 40)
	studs.ZIndex = 5

	-- Сингулярности и Материя справа от кольца, с 3D-значками
	local Icons3D = require(script.Parent.Parent.Ui.Icons3D)
	local function stat(y: number, icon: string, color: Color3, textSize: number): TextLabel
		local box = Instance.new("Frame")
		box.BackgroundTransparency = 1
		box.AnchorPoint = Vector2.new(0, 1)
		box.Position = UDim2.new(0, 212, 1, y)
		box.Size = UDim2.fromOffset(42, 42)
		box.Parent = parent
		Icons3D.make(box, icon)
		local l = UiKit.label(parent, "0", textSize, color)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.AnchorPoint = Vector2.new(0, 1)
		l.Position = UDim2.new(0, 258, 1, y - 4)
		l.Size = UDim2.fromOffset(240, 36)
		return l
	end
	singLabel = stat(-64, "star", Color3.fromRGB(255, 215, 80), 30)
	matterLabel = stat(-20, "matter", Color3.fromRGB(205, 165, 255), 34)
	boostLabel = UiKit.label(parent, "", 28, Color3.fromRGB(120, 255, 140))
	boostLabel.TextXAlignment = Enum.TextXAlignment.Left
	boostLabel.AnchorPoint = Vector2.new(0, 1)
	boostLabel.Position = UDim2.new(0, 216, 1, -110)
	boostLabel.Size = UDim2.fromOffset(260, 34)
	boostLabel.Visible = false
end

-- буст роста x2 (куплен, из Starter Pack или подарка): показываем, сколько осталось
local function updateBoost()
	local left = (player:GetAttribute("BoostUntil") or 0) - workspace:GetServerTimeNow()
	boostLabel.Visible = left > 0
	if left > 0 then
		local s = math.floor(left)
		boostLabel.Text = string.format("🚀 %s x2  %d:%02d", Lang.t("Growth"), s // 60, s % 60)
	end
end

local function updateRing(dt: number)
	local size = Hole.size()
	local lv, lo, hi = Growth.level(size)
	local t = if hi > lo then math.clamp(math.log(size / lo) / math.log(hi / lo), 0, 1) else 1
	if lv >= #Config.Levels or player:GetAttribute("WorldDone") then
		t = 1
	end
	-- новый уровень: желудок "переварил" и опустел, уровень сразу падает
	if t < shownT - 0.3 then
		shownT = t
	end
	shownT += (t - shownT) * math.min(1, dt * 8)
	fillClip.Size = UDim2.fromScale(1, FILL_EMPTY + (FILL_FULL - FILL_EMPTY) * shownT)
	fillImage.ImageColor3 = fillColor(shownT)
	-- съел что-то: желудок пружинит
	if size > lastSize * 1.0005 and lastSize > 0 then
		stomachScale.Scale = math.min(stomachScale.Scale + 0.04, 1.12)
	end
	lastSize = size
	stomachScale.Scale += (1 - stomachScale.Scale) * math.min(1, dt * 10)
	local w = Growth.world(workspace:GetAttribute("H_World"))
	local n, unit = Growth.realParts(Growth.realMeters(size * w.scale))
	sizeLabel.Text = n
	unitLabel.Text = unit
end

-- кнопка в правой колонке: квадрат с иконкой и подписью, красная точка уведомления
function Hud.addButton(name: string, icon: string, color: Color3, order: number, onClick: () -> ()): Frame
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(74, 74)
	holder.LayoutOrder = order
	local Icons3D = require(script.Parent.Parent.Ui.Icons3D)
	local iconName = UiKit.iconName(icon)
	local b = UiKit.button(holder, if Icons3D.has(iconName) then "" else icon, color, onClick)
	b.Size = UDim2.fromOffset(60, 56)
	b.Position = UDim2.fromOffset(7, 0)
	b.TextSize = 34
	UiKit.studs(b, 14, 0.14)
	local iconBox = Instance.new("Frame")
	iconBox.BackgroundTransparency = 1
	iconBox.AnchorPoint = Vector2.new(0.5, 0.5)
	iconBox.Position = UDim2.fromScale(0.5, 0.45)
	iconBox.Size = UDim2.fromScale(0.95, 0.95)
	iconBox.ZIndex = 3
	iconBox.Parent = b
	Icons3D.make(iconBox, iconName)
	local l = UiKit.label(holder, string.lower(Lang.t(name)), 15)
	l.Name = "Caption"
	l.Size = UDim2.new(1, 0, 0, 18)
	l.Position = UDim2.fromOffset(0, 54)
	l.ZIndex = 4
	local dot = Instance.new("TextLabel")
	dot.Name = "Dot"
	dot.Visible = false
	dot.Size = UDim2.fromOffset(24, 24)
	dot.Position = UDim2.fromOffset(50, -6)
	dot.BackgroundColor3 = C.red
	dot.Font = UiKit.FONT
	dot.TextColor3 = Color3.new(1, 1, 1)
	dot.TextSize = 15
	dot.Text = "!"
	dot.ZIndex = 5
	UiKit.corner(dot, 12)
	UiKit.stroke(dot, Color3.new(1, 1, 1), 2)
	dot.Parent = holder
	holder.Parent = column
	return holder
end

-- подпись под кнопкой (например, таймер подарка вместо слова "подарок"); nil вернёт название
function Hud.setCaption(name: string, text: string?)
	local h = column:FindFirstChild(name)
	local l = h and h:FindFirstChild("Caption") :: TextLabel?
	if l then
		l.Text = text or string.lower(Lang.t(name))
	end
end

function Hud.setDot(name: string, on: boolean, text: string?)
	local h = column:FindFirstChild(name)
	if h then
		local dot = h:FindFirstChild("Dot") :: TextLabel
		dot.Visible = on
		dot.Text = text or "!"
		-- подарок готов: "!" пульсирует, чтобы его заметили
		if name == "Gift" then
			local pulse = dot:FindFirstChild("Pulse") :: UIScale?
			if on and not pulse then
				local sc = Instance.new("UIScale")
				sc.Name = "Pulse"
				sc.Parent = dot
				local tw = TweenService:Create(sc, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.35 })
				tw:Play()
			elseif not on and pulse then
				pulse:Destroy()
			end
		end
	end
end

-- колонка кнопок справа. На низком экране (телефон) кнопки не влезают в один столбик:
-- сетка сама переносит их во второй столбик левее
local function buildColumn(parent: Instance)
	column = Instance.new("Frame")
	column.Name = "Buttons"
	column.BackgroundTransparency = 1
	column.AnchorPoint = Vector2.new(1, 0.5)
	column.Position = UDim2.new(1, -8, 0.58, 0)
	local l = Instance.new("UIGridLayout")
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.CellSize = UDim2.fromOffset(74, 74)
	l.CellPadding = UDim2.fromOffset(4, 0)
	l.FillDirection = Enum.FillDirection.Vertical
	l.StartCorner = Enum.StartCorner.TopRight
	l.HorizontalAlignment = Enum.HorizontalAlignment.Right
	l.VerticalAlignment = Enum.VerticalAlignment.Center
	l.Parent = column
	local function fit()
		-- сверху место под топ игроков (до 190), справа снизу ничего нет
		local h = math.clamp(UiKit.canvas().Y - 198, 222, 680)
		column.Size = UDim2.fromOffset(160, h)
		column.Position = UDim2.new(1, -8, 0, 190 + h / 2)
	end
	fit()
	UiKit.resized.Event:Connect(fit)
	column.Parent = parent
end

local function buildTop(parent: Instance)
	topList = Instance.new("Frame")
	topList.Name = "Top"
	topList.BackgroundTransparency = 1
	topList.AnchorPoint = Vector2.new(1, 0)
	topList.Position = UDim2.new(1, -12, 0, 12)
	topList.Size = UDim2.fromOffset(250, 180)
	local l = Instance.new("UIListLayout")
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, 4)
	l.Parent = topList
	topList.Parent = parent
end

local TOP_COLORS = { Color3.fromRGB(120, 240, 120), Color3.fromRGB(190, 140, 255), Color3.fromRGB(255, 120, 120) }

local function updateTop()
	local list = {}
	for _, p in Players:GetPlayers() do
		local s = p:GetAttribute("HoleSize")
		if s then
			table.insert(list, { p, s })
		end
	end
	table.sort(list, function(a, b)
		return a[2] > b[2]
	end)
	for _, c in topList:GetChildren() do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local w = Growth.world(workspace:GetAttribute("H_World"))
	local shown = 0
	for i, e in list do
		if i > 5 and e[1] ~= player then
			continue
		end
		shown += 1
		local row = UiKit.label(topList, string.format("%d - %s - %s", i, Growth.formatReal(e[2] * w.scale), e[1].DisplayName), 20)
		row.LayoutOrder = i
		row.Size = UDim2.new(1, 0, 0, 30)
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = TOP_COLORS[i] or Color3.new(1, 1, 1)
		row.BackgroundTransparency = if e[1] == player then 0.05 else 0.25
		row.BackgroundColor3 = if e[1] == player then Color3.fromRGB(80, 55, 140) else Color3.fromRGB(28, 24, 44)
		UiKit.corner(row, 10)
		UiKit.stroke(row, Color3.fromRGB(15, 10, 30), 2)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.Parent = row
		if shown >= 6 then
			break
		end
	end
end

-- стрелки к игрокам за краем экрана (у PvP-игроков красные)
local function updateArrows(parent: Instance)
	local cam = workspace.CurrentCamera
	local vp = cam.ViewportSize
	local scale = (UiKit.screen():FindFirstChild("Scale") :: UIScale).Scale
	for _, p in Players:GetPlayers() do
		if p == player then
			continue
		end
		local pos = HoleVisuals.posOf(p.UserId)
		local a = arrows[p]
		if not pos then
			if a then
				a.Visible = false
			end
			continue
		end
		if not a then
			a = Instance.new("Frame")
			a.BackgroundTransparency = 1
			a.Size = UDim2.fromOffset(120, 50)
			a.AnchorPoint = Vector2.new(0.5, 0.5)
			local tri = UiKit.label(a, "▲", 30)
			tri.Name = "Tri"
			tri.Size = UDim2.fromOffset(30, 30)
			tri.Position = UDim2.fromOffset(45, 0)
			local name = UiKit.label(a, p.DisplayName, 16)
			name.Size = UDim2.new(1, 0, 0, 18)
			name.Position = UDim2.fromOffset(0, 30)
			a.Parent = parent
			arrows[p] = a
		end
		local world = View.toRender(pos.X, Config.GroundY, pos.Y)
		local v, onScreen = cam:WorldToViewportPoint(world)
		if onScreen and v.X > 0 and v.X < vp.X and v.Y > 0 and v.Y < vp.Y then
			a.Visible = false
			continue
		end
		a.Visible = true
		local center = vp / 2
		local dir = Vector2.new(v.X, v.Y) - center
		if v.Z < 0 then
			dir = -dir
		end
		if dir.Magnitude < 1 then
			dir = Vector2.new(0, -1)
		end
		dir = dir.Unit
		local margin = 50
		local kx = (center.X - margin) / math.max(math.abs(dir.X), 1e-3)
		local ky = (center.Y - margin) / math.max(math.abs(dir.Y), 1e-3)
		local edge = center + dir * math.min(kx, ky)
		a.Position = UDim2.fromOffset(edge.X / scale, edge.Y / scale)
		local tri = a:FindFirstChild("Tri") :: TextLabel
		tri.Rotation = math.deg(math.atan2(dir.Y, dir.X)) + 90
		tri.TextColor3 = if p:GetAttribute("Pvp") then C.red else Color3.fromRGB(120, 220, 255)
	end
	Hud.updateTargets(parent, cam, vp, scale)
	for p, a in arrows do
		if not p.Parent then
			a:Destroy()
			arrows[p] = nil
		end
	end
end

-- дополнительные цели для стрелок (легендарный предмет): Hud.targets[name] = {pos = Vector2, color = Color3}
Hud.targets = {} :: { [string]: { pos: Vector2, color: Color3, label: string } }
local targetArrows: { [string]: Frame } = {}

function Hud.updateTargets(parent: Instance, cam: Camera, vp: Vector2, scale: number)
	for name, t in Hud.targets do
		local a = targetArrows[name]
		if not a then
			a = Instance.new("Frame")
			a.BackgroundTransparency = 1
			a.Size = UDim2.fromOffset(140, 56)
			a.AnchorPoint = Vector2.new(0.5, 0.5)
			local tri = UiKit.label(a, "▲", 38, t.color)
			tri.Name = "Tri"
			tri.Size = UDim2.fromOffset(40, 40)
			tri.Position = UDim2.fromOffset(50, 0)
			local l = UiKit.label(a, t.label, 16, t.color)
			l.Size = UDim2.new(1, 0, 0, 18)
			l.Position = UDim2.fromOffset(0, 38)
			a.Parent = parent
			targetArrows[name] = a
		end
		local v, onScreen = cam:WorldToViewportPoint(View.toRender(t.pos.X, Config.GroundY, t.pos.Y))
		if onScreen and v.X > 0 and v.X < vp.X and v.Y > 0 and v.Y < vp.Y then
			a.Visible = false
			continue
		end
		a.Visible = true
		local center = vp / 2
		local dir = Vector2.new(v.X, v.Y) - center
		if v.Z < 0 then
			dir = -dir
		end
		dir = if dir.Magnitude < 1 then Vector2.new(0, -1) else dir.Unit
		local kx = (center.X - 60) / math.max(math.abs(dir.X), 1e-3)
		local ky = (center.Y - 60) / math.max(math.abs(dir.Y), 1e-3)
		local edge = center + dir * math.min(kx, ky)
		a.Position = UDim2.fromOffset(edge.X / scale, edge.Y / scale)
		local tri = a:FindFirstChild("Tri") :: TextLabel
		tri.Rotation = math.deg(math.atan2(dir.Y, dir.X)) + 90
	end
	for name, a in targetArrows do
		if not Hud.targets[name] then
			a:Destroy()
			targetArrows[name] = nil
		end
	end
end

-- баннер сверху на несколько секунд
function Hud.banner(text: string, color: Color3?, seconds: number?)
	local f = bannerFrame:Clone()
	f.Visible = true
	f.BackgroundColor3 = color or C.yellow
	local l = f:FindFirstChild("Text") :: TextLabel
	l.Text = text
	f.Parent = bannerFrame.Parent
	local s = Instance.new("UIScale")
	s.Scale = 0.4
	s.Parent = f
	TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(seconds or 5, function()
		TweenService:Create(s, TweenInfo.new(0.25), { Scale = 0 }):Play()
		task.wait(0.25)
		f:Destroy()
	end)
end

function Hud.init(_, controllers)
	Hole = controllers.HoleController
	View = controllers.View
	HoleVisuals = controllers.HoleVisuals
	local g = UiKit.screen()
	buildRing(g)
	buildColumn(g)
	buildTop(g)
	bannerFrame = Instance.new("Frame")
	bannerFrame.Visible = false
	bannerFrame.AnchorPoint = Vector2.new(0.5, 0)
	bannerFrame.Position = UDim2.new(0.5, 0, 0, 60)
	bannerFrame.Size = UDim2.fromOffset(620, 54)
	UiKit.corner(bannerFrame, 12)
	UiKit.stroke(bannerFrame, Color3.fromRGB(60, 40, 10), 3)
	local bl = UiKit.label(bannerFrame, "", 22)
	bl.Name = "Text"
	bl.Size = UDim2.new(1, -20, 1, 0)
	bl.Position = UDim2.fromOffset(10, 0)
	bl.TextWrapped = true
	bannerFrame.Parent = g
end

function Hud.start()
	local g = UiKit.screen()
	local function stats()
		matterLabel.Text = UiKit.short(player:GetAttribute("Matter") or 0)
		singLabel.Text = UiKit.short(player:GetAttribute("Singularity") or 0)
	end
	stats()
	player:GetAttributeChangedSignal("Matter"):Connect(stats)
	player:GetAttributeChangedSignal("Singularity"):Connect(stats)

	Net.event("Notify").OnClientEvent:Connect(function(key, args, color)
		-- аргументы тоже переводим: "item:id" → имя предмета, остальное через словарь
		local out = {}
		for i, a in args or {} do
			if typeof(a) == "string" and string.sub(a, 1, 5) == "size:" then
				out[i] = Growth.formatReal(tonumber(string.sub(a, 6)) or 0)
			elseif typeof(a) == "string" and string.sub(a, 1, 5) == "item:" then
				local k = Items.byId[string.sub(a, 6)]
				out[i] = if k then Items.displayName(k) else a
			elseif typeof(a) == "string" then
				out[i] = Lang.t(a)
			else
				out[i] = a
			end
		end
		Hud.banner(Lang.t(key, table.unpack(out)), color, 7)
	end)

	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		updateRing(dt)
		updateArrows(g)
		acc += dt
		if acc > 0.5 then
			acc = 0
			updateTop()
			updateBoost()
		end
	end)
end

return Hud
