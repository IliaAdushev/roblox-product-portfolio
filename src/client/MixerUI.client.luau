-- Окно ДНК-машины. Открывается подсказкой у машины в центре площади.
--   Слева    три ячейки для ДНК и список твоей ДНК (кнопка "+" кладёт мензурку в ячейку).
--   Центр    колесо шансов: сектор тем шире, чем вероятнее редкость.
--   Справа   кто может выпасть: 3D-иконка, имя цветом редкости, шанс, коллекция.
-- Кнопка "Смешать": сервер (MixerStation) выбирает мутанта по тем же шансам, колесо крутится
-- и останавливается на редкости выпавшего, потом появляется карточка мутанта.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))
local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))
local MutantModels = require(ReplicatedStorage:WaitForChild("MutantModels"))
local Rarity = require(ReplicatedStorage:WaitForChild("Rarity"))
local WindowManager = require(ReplicatedStorage:WaitForChild("WindowManager"))
local UiTheme = require(ReplicatedStorage:WaitForChild("UiTheme"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remote = ReplicatedStorage:WaitForChild("MixerRemote")

local C = UiTheme.Colors
local W, H = 780, 480
local WHEEL_BARS = 120 -- из скольких тонких лучей нарисовано колесо
local WHEEL_R = 108
local SPIN_TIME = 7.5 -- сколько секунд крутится колесо
local SPIN_TURNS = 8 -- сколько полных оборотов
local SPIN_EASE = 2.4 -- чем больше, тем дольше колесо "ползёт" в конце
local NEAR_MISS_CHANCE = 0.5 -- как часто стрелка останавливается у самого края сектора
local RED_TEXT = Color3.fromRGB(255, 130, 110)

-- Что лежит в ячейках: список id ДНК (до 3).
local slots = {}
local spinning = false -- окно заморожено: ждём ответ сервера или крутится колесо
local wheelTurning = false
local lastMixSent = 0

local function owned(dnaId)
	return player:GetAttribute(BeakerTypes.AttributeName(dnaId)) or 0
end

local function selection()
	local sel = {}
	for _, id in ipairs(slots) do
		sel[id] = (sel[id] or 0) + 1
	end
	return sel
end

---------------------------------------------------------------- Каркас окна

local gui = Instance.new("ScreenGui")
gui.Name = "MixerGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.Enabled = false
gui.Parent = playerGui

local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
backdrop.BackgroundTransparency = 0.5
backdrop.Parent = gui

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(W, H)
panel.Parent = backdrop
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 14)

local uiScale = Instance.new("UIScale")
uiScale.Parent = panel
local function fitToScreen()
	local cam = workspace.CurrentCamera
	if cam then
		local vp = cam.ViewportSize
		uiScale.Scale = math.min(1, (vp.X - 24) / W, (vp.Y - 60) / H)
	end
end
fitToScreen()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitToScreen)
end

UiTheme.Skin(gui, panel)

local function label(parent, text, pos, size, textSize, color, align, font)
	local l = Instance.new("TextLabel")
	l.Position = pos
	l.Size = size
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextSize = textSize
	l.TextColor3 = color or C.Cream
	l.Font = font or UiTheme.TitleFont
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Parent = parent
	return l
end

local function button(parent, text, pos, size, color, textSize)
	local b = Instance.new("TextButton")
	b.Position = pos
	b.Size = size
	b.Text = text
	b.TextSize = textSize or 18
	b.Font = UiTheme.TitleFont
	b.BackgroundColor3 = color
	b.TextColor3 = C.Cream
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	return b
end

label(panel, "ДНК-машина", UDim2.fromOffset(20, 12), UDim2.fromOffset(400, 36), 28)
local closeBtn = button(panel, "X", UDim2.new(1, -52, 0, 12), UDim2.fromOffset(38, 38), Color3.fromRGB(170, 60, 50))

-- 3D-иконка мутанта во ViewportFrame.
local function mutantIcon(parent, typeId, size, pos)
	local vf = Instance.new("ViewportFrame")
	vf.Size = size
	vf.Position = pos or UDim2.new()
	vf.BackgroundColor3 = C.WoodDark
	vf.Ambient = Color3.fromRGB(200, 200, 200)
	vf.LightColor = Color3.fromRGB(255, 245, 225)
	vf.Parent = parent
	Instance.new("UICorner", vf).CornerRadius = UDim.new(0, 8)
	local model = MutantModels.Build(typeId)
	model.Parent = vf
	local cam = Instance.new("Camera")
	local cf, sz = model:GetBoundingBox()
	local dist = math.max(sz.X, sz.Y, sz.Z) * 1.45
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist * 0.35, dist * 0.15, -dist), cf.Position)
	cam.FieldOfView = 40
	cam.Parent = vf
	vf.CurrentCamera = cam
	return vf, model
end

local function clear(container)
	for _, c in ipairs(container:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function pct(x)
	if x >= 0.1 then
		return string.format("%.0f%%", x * 100)
	elseif x >= 0.01 then
		return string.format("%.1f%%", x * 100)
	end
	return string.format("%.2f%%", x * 100)
end

---------------------------------------------------------------- Левая колонка: ячейки и ДНК

local left = Instance.new("Frame")
left.Position = UDim2.fromOffset(16, 58)
left.Size = UDim2.fromOffset(236, H - 74)
left.BackgroundTransparency = 1
left.Parent = panel

label(left, "Ячейки машины (нажми, чтобы убрать)", UDim2.fromOffset(4, 0), UDim2.fromOffset(228, 22), 13, C.CreamDim)

local slotFrames = {}
for i = 1, MutantTypes.MaxBeakers do
	local sf = Instance.new("TextButton")
	sf.Position = UDim2.fromOffset(4 + (i - 1) * 76, 26)
	sf.Size = UDim2.fromOffset(68, 68)
	sf.Text = ""
	sf.BackgroundColor3 = C.Wood
	sf:SetAttribute("NoTheme", true)
	sf.Parent = left
	Instance.new("UICorner", sf).CornerRadius = UDim.new(0, 10)
	local st = Instance.new("UIStroke")
	st.Color = C.Brass
	st.Thickness = 2
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = sf
	-- Мензурка в ячейке: цвет ДНК (у смешанной два слоя).
	local liquid = Instance.new("Frame")
	liquid.AnchorPoint = Vector2.new(0.5, 1)
	liquid.Position = UDim2.new(0.5, 0, 1, -8)
	liquid.Size = UDim2.fromOffset(26, 42)
	liquid:SetAttribute("NoTheme", true)
	liquid.Parent = sf
	Instance.new("UICorner", liquid).CornerRadius = UDim.new(0, 6)
	local liquid2 = Instance.new("Frame")
	liquid2.Size = UDim2.new(1, 0, 0.5, 0)
	liquid2:SetAttribute("NoTheme", true)
	liquid2.Parent = liquid
	Instance.new("UICorner", liquid2).CornerRadius = UDim.new(0, 6)
	local plus = label(sf, "+", UDim2.new(), UDim2.fromScale(1, 1), 30, C.CreamDim, Enum.TextXAlignment.Center)
	local cross = label(sf, "×", UDim2.new(1, -20, 0, 0), UDim2.fromOffset(20, 20), 18, C.Cream, Enum.TextXAlignment.Center)
	slotFrames[i] = { button = sf, liquid = liquid, liquid2 = liquid2, plus = plus, cross = cross }
end

label(left, "Твоя ДНК (нажми +)", UDim2.fromOffset(4, 102), UDim2.fromOffset(228, 22), 13, C.CreamDim)

local dnaList = Instance.new("ScrollingFrame")
dnaList.Position = UDim2.fromOffset(0, 126)
dnaList.Size = UDim2.new(1, 0, 1, -126)
dnaList.BackgroundTransparency = 1
dnaList.ScrollBarThickness = 5
dnaList.AutomaticCanvasSize = Enum.AutomaticSize.Y
dnaList.CanvasSize = UDim2.new()
dnaList.Parent = left
local dnaLayout = Instance.new("UIListLayout")
dnaLayout.Padding = UDim.new(0, 6)
dnaLayout.SortOrder = Enum.SortOrder.LayoutOrder
dnaLayout.Parent = dnaList

---------------------------------------------------------------- Центр: колесо

local center = Instance.new("Frame")
center.Position = UDim2.fromOffset(262, 58)
center.Size = UDim2.fromOffset(256, H - 74)
center.BackgroundTransparency = 1
center.Parent = panel

local wheelHolder = Instance.new("Frame")
wheelHolder.AnchorPoint = Vector2.new(0.5, 0)
wheelHolder.Position = UDim2.new(0.5, 0, 0, 22)
wheelHolder.Size = UDim2.fromOffset(WHEEL_R * 2 + 12, WHEEL_R * 2 + 12)
wheelHolder.BackgroundColor3 = C.BrassDark
wheelHolder:SetAttribute("NoTheme", true)
wheelHolder.Parent = center
Instance.new("UICorner", wheelHolder).CornerRadius = UDim.new(0.5, 0)

local wheel = Instance.new("Frame")
wheel.AnchorPoint = Vector2.new(0.5, 0.5)
wheel.Position = UDim2.fromScale(0.5, 0.5)
wheel.Size = UDim2.fromOffset(WHEEL_R * 2, WHEEL_R * 2)
wheel.BackgroundColor3 = C.WoodDark
wheel:SetAttribute("NoTheme", true)
wheel.Parent = wheelHolder
Instance.new("UICorner", wheel).CornerRadius = UDim.new(0.5, 0)

-- Колесо из тонких лучей от центра: каждый луч красится цветом своей редкости.
-- Луч стоит в центре колеса и повёрнут на свой угол; поворот идёт вокруг центра луча,
-- поэтому сам луч сдвинут: его середина на половине радиуса в нужном направлении.
local bars = {}
for i = 1, WHEEL_BARS do
	local a = (i - 0.5) * 360 / WHEEL_BARS
	local rad = math.rad(a)
	local len = WHEEL_R - 3
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.new(0.5, math.sin(rad) * len / 2, 0.5, -math.cos(rad) * len / 2)
	bar.Size = UDim2.fromOffset(math.ceil(2 * math.pi * WHEEL_R / WHEEL_BARS) + 2, len)
	bar.Rotation = a
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = C.Off
	bar:SetAttribute("NoTheme", true)
	bar.Parent = wheel
	bars[i] = bar
end

local hub = Instance.new("Frame")
hub.AnchorPoint = Vector2.new(0.5, 0.5)
hub.Position = UDim2.fromScale(0.5, 0.5)
hub.Size = UDim2.fromOffset(62, 62)
hub.BackgroundColor3 = C.Brass
hub:SetAttribute("NoTheme", true)
hub.ZIndex = 5
hub.Parent = wheelHolder
Instance.new("UICorner", hub).CornerRadius = UDim.new(0.5, 0)
local hubText = label(hub, "ДНК", UDim2.new(), UDim2.fromScale(1, 1), 18, C.Ink, Enum.TextXAlignment.Center)
hubText.ZIndex = 6
hubText:SetAttribute("NoTheme", true)

-- Стрелка сверху колеса.
local pointer = label(center, "▼", UDim2.new(0.5, -15, 0, 4), UDim2.fromOffset(30, 30), 30, C.Cream, Enum.TextXAlignment.Center,
	Enum.Font.GothamBold)
pointer.TextStrokeTransparency = 0
pointer.ZIndex = 7
pointer:SetAttribute("NoTheme", true)

-- Легенда редкостей под колесом.
local legend = Instance.new("Frame")
legend.Position = UDim2.fromOffset(0, WHEEL_R * 2 + 42)
legend.Size = UDim2.new(1, 0, 0, 66)
legend.BackgroundTransparency = 1
legend.Parent = center
local legendLayout = Instance.new("UIGridLayout")
legendLayout.CellSize = UDim2.fromOffset(124, 20)
legendLayout.CellPadding = UDim2.fromOffset(6, 2)
legendLayout.SortOrder = Enum.SortOrder.LayoutOrder
legendLayout.Parent = legend

local mixBtn = button(center, "Смешать", UDim2.new(0, 18, 1, -50), UDim2.new(1, -36, 0, 46), Color3.fromRGB(120, 90, 220), 22)
local status = label(center, "", UDim2.new(0, 0, 1, -78), UDim2.new(1, 0, 0, 26), 14, C.CreamDim, Enum.TextXAlignment.Center)
status:SetAttribute("NoTheme", true)

---------------------------------------------------------------- Правая колонка: кто может выпасть

local right = Instance.new("Frame")
right.Position = UDim2.fromOffset(528, 58)
right.Size = UDim2.fromOffset(236, H - 74)
right.BackgroundTransparency = 1
right.Parent = panel

label(right, "Может выпасть", UDim2.fromOffset(4, 0), UDim2.fromOffset(228, 22), 13, C.CreamDim)

local poolList = Instance.new("ScrollingFrame")
poolList.Position = UDim2.fromOffset(0, 26)
poolList.Size = UDim2.new(1, 0, 1, -26)
poolList.BackgroundTransparency = 1
poolList.ScrollBarThickness = 5
poolList.AutomaticCanvasSize = Enum.AutomaticSize.Y
poolList.CanvasSize = UDim2.new()
poolList.Parent = right
local poolLayout = Instance.new("UIListLayout")
poolLayout.Padding = UDim.new(0, 6)
poolLayout.SortOrder = Enum.SortOrder.LayoutOrder
poolLayout.Parent = poolList

---------------------------------------------------------------- Отрисовка

local currentSegments = {} -- { {Rarity, From, To} } в градусах по часовой стрелке от верха

local function drawWheel(rarityChances)
	currentSegments = {}
	local angle = 0
	for _, seg in ipairs(rarityChances) do
		local span = seg.Chance * 360
		table.insert(currentSegments, { Rarity = seg.Rarity, From = angle, To = angle + span, Chance = seg.Chance })
		angle += span
	end
	for i, bar in ipairs(bars) do
		local a = (i - 0.5) * 360 / WHEEL_BARS
		local color = C.Off
		for _, seg in ipairs(currentSegments) do
			if a >= seg.From and a < seg.To then
				color = Rarity.Color(seg.Rarity)
				break
			end
		end
		-- Очень редкий сектор уже одного луча всё равно показываем хотя бы одним лучом.
		bar.BackgroundColor3 = color
	end
	for _, seg in ipairs(currentSegments) do
		if seg.To - seg.From < 360 / WHEEL_BARS then
			local idx = math.clamp(math.floor(seg.From / (360 / WHEEL_BARS)) + 1, 1, WHEEL_BARS)
			bars[idx].BackgroundColor3 = Rarity.Color(seg.Rarity)
		end
	end
	clear(legend)
	for i, seg in ipairs(currentSegments) do
		local info = Rarity.Get(seg.Rarity)
		local item = label(legend, "● " .. info.Name .. " " .. pct(seg.Chance), UDim2.new(), UDim2.new(), 13, info.Color)
		item.LayoutOrder = i
		item:SetAttribute("NoTheme", true)
	end
end

local function renderPool()
	clear(poolList)
	local list = MutantTypes.PoolFor(selection())
	if #list == 0 then
		local l = label(poolList, "Положи ДНК в ячейки, и здесь появятся мутанты, которые могут выпасть.", UDim2.new(),
			UDim2.new(1, -8, 0, 70), 14, C.CreamDim, Enum.TextXAlignment.Center, UiTheme.BodyFont)
		l.LayoutOrder = 1
		drawWheel({})
		hubText.Text = "ДНК"
		return
	end
	for i, entry in ipairs(list) do
		local info = MutantTypes.Types[entry.Id]
		local rarity = Rarity.Get(info.Rarity)
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -8, 0, 58)
		row.BackgroundColor3 = Color3.fromRGB(70, 60, 50)
		row.Parent = poolList
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
		mutantIcon(row, entry.Id, UDim2.fromOffset(50, 50), UDim2.fromOffset(4, 4))
		local name = label(row, info.Name, UDim2.fromOffset(60, 3), UDim2.new(1, -112, 0, 20), 14, rarity.Color)
		name:SetAttribute("NoTheme", true)
		local sub = label(row, rarity.Name, UDim2.fromOffset(60, 23), UDim2.new(1, -112, 0, 16), 12, rarity.Color, nil, UiTheme.BodyFont)
		sub:SetAttribute("NoTheme", true)
		label(row, MutantTypes.CollectionNames[info.Collection] or "", UDim2.fromOffset(60, 39), UDim2.new(1, -112, 0, 14), 11, C.CreamDim, nil,
			UiTheme.BodyFont)
		label(row, pct(entry.Chance), UDim2.new(1, -54, 0, 0), UDim2.fromOffset(48, 58), 15, C.Cream, Enum.TextXAlignment.Right)
	end
	drawWheel(MutantTypes.RarityChances(list))
	hubText.Text = #slots .. "/" .. MutantTypes.MaxBeakers
end

local function renderSlots()
	for i, sf in ipairs(slotFrames) do
		local id = slots[i]
		local info = id and BeakerTypes.Types[id]
		sf.liquid.Visible = info ~= nil
		sf.cross.Visible = info ~= nil
		sf.plus.Visible = info == nil
		if info then
			sf.liquid.BackgroundColor3 = info.LiquidColor
			sf.liquid2.Visible = info.LiquidColor2 ~= nil
			sf.liquid2.BackgroundColor3 = info.LiquidColor2 or info.LiquidColor
		end
	end
end

local renderAll

local function renderDna()
	clear(dnaList)
	local order = 0
	local sel = selection()
	for _, id in ipairs(BeakerTypes.Order) do
		local have = owned(id)
		if have > 0 then
			order += 1
			local used = sel[id] or 0
			local info = BeakerTypes.Types[id]
			local rarity = Rarity.Get(info.Rarity)
			local row = Instance.new("Frame")
			row.LayoutOrder = order
			row.Size = UDim2.new(1, -8, 0, 46)
			row.BackgroundColor3 = Color3.fromRGB(70, 60, 50)
			row.Parent = dnaList
			Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
			local dot = Instance.new("Frame")
			dot.Position = UDim2.fromOffset(8, 11)
			dot.Size = UDim2.fromOffset(24, 24)
			dot.BackgroundColor3 = info.LiquidColor
			dot.Parent = row
			Instance.new("UICorner", dot).CornerRadius = UDim.new(0.5, 0)
			if info.LiquidColor2 then
				local dot2 = Instance.new("Frame")
				dot2.Position = UDim2.fromOffset(20, 22)
				dot2.Size = UDim2.fromOffset(15, 15)
				dot2.BackgroundColor3 = info.LiquidColor2
				dot2.Parent = row
				Instance.new("UICorner", dot2).CornerRadius = UDim.new(0.5, 0)
			end
			local name = label(row, info.Name, UDim2.fromOffset(40, 3), UDim2.new(1, -90, 0, 20), 13, rarity.Color)
			name:SetAttribute("NoTheme", true)
			label(row, "свободно " .. (have - used) .. " из " .. have, UDim2.fromOffset(40, 23), UDim2.new(1, -90, 0, 18), 12, C.CreamDim, nil,
				UiTheme.BodyFont)
			local add = button(row, "+", UDim2.new(1, -44, 0, 5), UDim2.fromOffset(38, 36), C.Go, 22)
			add.MouseButton1Click:Connect(function()
				if spinning then return end
				if #slots >= MutantTypes.MaxBeakers then
					status.Text = "В машину влезает максимум " .. MutantTypes.MaxBeakers .. " мензурки"
					status.TextColor3 = RED_TEXT
					return
				end
				if (selection()[id] or 0) >= owned(id) then return end
				table.insert(slots, id)
				status.Text = ""
				renderAll()
			end)
		end
	end
	if order == 0 then
		local l = label(dnaList, "ДНК нет. Оглуши моба, схвати мензурку и донеси её в безопасную зону.", UDim2.new(),
			UDim2.new(1, -8, 0, 80), 14, C.CreamDim, Enum.TextXAlignment.Center, UiTheme.BodyFont)
		l.LayoutOrder = 1
	end
end

renderAll = function()
	-- Если мензурок стало меньше (продал, смешал), убираем лишние из ячеек.
	local counts = {}
	for i = #slots, 1, -1 do
		local id = slots[i]
		counts[id] = (counts[id] or 0) + 1
		if counts[id] > owned(id) then
			table.remove(slots, i)
		end
	end
	renderSlots()
	renderDna()
	renderPool()
end

for i, sf in ipairs(slotFrames) do
	sf.button.MouseButton1Click:Connect(function()
		if spinning or not slots[i] then return end
		table.remove(slots, i)
		renderAll()
	end)
end

---------------------------------------------------------------- Карточка выпавшего мутанта

local reveal = Instance.new("Frame")
reveal.Size = UDim2.fromScale(1, 1)
reveal.BackgroundColor3 = Color3.new(0, 0, 0)
reveal:SetAttribute("NoTheme", true) -- во время вспышки цвет меняется, тема не должна его перекрашивать
reveal.BackgroundTransparency = 0.35
reveal.Visible = false
reveal.ZIndex = 20
reveal.Parent = gui

local REVEAL_TITLES = { "Новый мутант!", "Редкий мутант!", "ЭПИЧЕСКИЙ!", "МИФИЧЕСКИЙ!!", "ЛЕГЕНДАРНЫЙ!!!" }

-- Лучи за карточкой (только для эпических и выше).
local rays = Instance.new("Frame")
rays.AnchorPoint = Vector2.new(0.5, 0.5)
rays.Position = UDim2.fromScale(0.5, 0.5)
rays.Size = UDim2.fromOffset(900, 900)
rays.BackgroundTransparency = 1
rays.Visible = false
rays.ZIndex = 20
rays.Parent = reveal
for i = 1, 12 do
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.5)
	bar.Size = UDim2.new(0, 46, 1, 0)
	bar.Rotation = i * 15
	bar.BackgroundTransparency = 0.75
	bar.BorderSizePixel = 0
	bar.ZIndex = 20
	bar:SetAttribute("NoTheme", true)
	bar.Parent = rays
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) })
	g.Parent = bar
end

local card = Instance.new("Frame")
card.AnchorPoint = Vector2.new(0.5, 0.5)
card.Position = UDim2.fromScale(0.5, 0.5)
card.Size = UDim2.fromOffset(340, 420)
card.BackgroundColor3 = C.WoodDark
card:SetAttribute("NoTheme", true)
card.ZIndex = 21
card.Parent = reveal
Instance.new("UICorner", card).CornerRadius = UDim.new(0, 16)
local cardStroke = Instance.new("UIStroke")
cardStroke.Thickness = 5
cardStroke.Parent = card
local cardScale = Instance.new("UIScale")
cardScale.Parent = card

local revealTitle = label(card, "Новый мутант!", UDim2.fromOffset(0, 12), UDim2.new(1, 0, 0, 30), 24, C.Cream, Enum.TextXAlignment.Center)
local revealIconHolder = Instance.new("Frame")
revealIconHolder.Position = UDim2.fromOffset(40, 50)
revealIconHolder.Size = UDim2.fromOffset(260, 220)
revealIconHolder.BackgroundTransparency = 1
revealIconHolder.Parent = card
local revealName = label(card, "", UDim2.fromOffset(0, 276), UDim2.new(1, 0, 0, 34), 28, C.Cream, Enum.TextXAlignment.Center)
local revealRarity = label(card, "", UDim2.fromOffset(0, 310), UDim2.new(1, 0, 0, 26), 20, C.Cream, Enum.TextXAlignment.Center)
local revealInfo = label(card, "", UDim2.fromOffset(0, 336), UDim2.new(1, 0, 0, 20), 14, C.CreamDim, Enum.TextXAlignment.Center,
	UiTheme.BodyFont)
local revealOk = button(card, "Отлично!", UDim2.new(0.5, -90, 1, -56), UDim2.fromOffset(180, 44), C.Go, 20)
for _, obj in ipairs({ revealTitle, revealName, revealRarity, revealInfo, revealOk }) do
	obj.ZIndex = 22
	obj:SetAttribute("NoTheme", true)
end
revealOk.BackgroundColor3 = C.Go

local spinConn
local function showReveal(mutantType)
	local info = MutantTypes.Types[mutantType]
	if not info then return end
	local rarity = Rarity.Get(info.Rarity)
	clear(revealIconHolder)
	local vf, model = mutantIcon(revealIconHolder, mutantType, UDim2.fromScale(1, 1))
	vf.ZIndex = 22
	vf.BackgroundTransparency = 1
	revealName.Text = info.Name
	revealName.TextColor3 = rarity.Color
	revealRarity.Text = rarity.Name
	revealRarity.TextColor3 = rarity.Color
	revealInfo.Text = (MutantTypes.CollectionNames[info.Collection] or "") .. " · $" .. info.IncomePerSecond .. "/сек · уже в инвентаре"
	cardStroke.Color = rarity.Color
	local rank = Rarity.Rank(info.Rarity)
	revealTitle.Text = REVEAL_TITLES[rank] or "Новый мутант!"
	revealTitle.TextColor3 = rank >= 2 and rarity.Color or C.Cream
	revealTitle.TextSize = 22 + rank * 2
	-- Редкие: вспышка цвета редкости на весь экран и лучи за карточкой.
	reveal.BackgroundColor3 = rank >= 3 and rarity.Color or Color3.new(0, 0, 0)
	reveal.BackgroundTransparency = rank >= 3 and 0 or 0.35
	if rank >= 3 then
		TweenService:Create(reveal, TweenInfo.new(0.8), { BackgroundTransparency = 0.35, BackgroundColor3 = Color3.new(0, 0, 0) }):Play()
	end
	rays.Visible = rank >= 3
	for _, bar in ipairs(rays:GetChildren()) do
		bar.BackgroundColor3 = rarity.Color
	end
	reveal.Visible = true
	-- Карточка "выпрыгивает", мутант медленно крутится.
	-- На маленьком экране карточка уменьшается, чтобы кнопка "Отлично!" была видна целиком.
	local cam = workspace.CurrentCamera
	local fit = cam and math.min(1, (cam.ViewportSize.Y - 40) / 420, (cam.ViewportSize.X - 20) / 340) or 1
	cardScale.Scale = 0.4 * fit
	TweenService:Create(cardScale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit }):Play()
	local pivot = model:GetPivot()
	local t0 = os.clock()
	if spinConn then spinConn:Disconnect() end
	spinConn = RunService.RenderStepped:Connect(function()
		if not model.Parent then
			spinConn:Disconnect()
			return
		end
		model:PivotTo(pivot * CFrame.Angles(0, (os.clock() - t0) * 1.2, 0))
		rays.Rotation = (os.clock() - t0) * 12
	end)
end

revealOk.MouseButton1Click:Connect(function()
	reveal.Visible = false
	if spinConn then spinConn:Disconnect() end
end)

---------------------------------------------------------------- Вращение колеса

-- Колесо крутится несколько оборотов и останавливается так, чтобы стрелка сверху
-- указала на сектор редкости выпавшего мутанта. В конце оно медленно ползёт,
-- а иногда останавливается у самого края сектора ("чуть не выпал редкий!").
local spinStep
local function spinTo(rarityId, onDone)
	local target
	for _, seg in ipairs(currentSegments) do
		if seg.Rarity == rarityId then
			target = seg
			break
		end
	end
	local angle = 0
	if target then
		local span = target.To - target.From
		if span > 8 and math.random() < NEAR_MISS_CHANCE then
			-- У края, за которым более редкий сектор.
			angle = target.To - (1 + math.random() * 2.5)
		else
			local margin = math.min(6, span * 0.25)
			angle = target.From + margin + math.random() * math.max(0, span - margin * 2)
		end
	end
	local start = wheel.Rotation % 360
	wheel.Rotation = start
	local final = 360 * SPIN_TURNS + (360 - angle)
	local distance = final - start
	local t0 = os.clock()
	if spinStep then spinStep:Disconnect() end
	spinStep = RunService.RenderStepped:Connect(function()
		local t = math.min((os.clock() - t0) / SPIN_TIME, 1)
		wheel.Rotation = start + distance * (1 - (1 - t) ^ SPIN_EASE)
		if t >= 1 then
			spinStep:Disconnect()
			spinStep = nil
			onDone()
		end
	end)
end

---------------------------------------------------------------- Открытие и смешивание

local function closeWindow()
	if spinning then return end
	gui.Enabled = false
	WindowManager.Closed("Mixer")
end
closeBtn.MouseButton1Click:Connect(closeWindow)

mixBtn.MouseButton1Click:Connect(function()
	if spinning then return end
	if #slots == 0 then
		status.Text = "Сначала положи ДНК в ячейки"
		status.TextColor3 = RED_TEXT
		return
	end
	status.Text = "Машина гудит..."
	status.TextColor3 = C.CreamDim
	-- Сразу замораживаем окно: сервер сейчас спишет мензурки, и без этого колесо
	-- перерисовалось бы пустым (серым) ещё до вращения.
	spinning = true
	local sent = os.clock()
	lastMixSent = sent
	remote:FireServer("Mix", selection())
	task.delay(5, function()
		-- Сервер не ответил: размораживаем, чтобы окно не зависло.
		if lastMixSent == sent and not wheelTurning then
			spinning = false
			renderAll()
		end
	end)
end)

for _, id in ipairs(BeakerTypes.Order) do
	player:GetAttributeChangedSignal(BeakerTypes.AttributeName(id)):Connect(function()
		if gui.Enabled and not spinning then
			renderAll()
		end
	end)
end

remote.OnClientEvent:Connect(function(action, ok, message, mutantType)
	if action == "Open" then
		slots = {}
		status.Text = ""
		wheel.Rotation = 0
		reveal.Visible = false
		renderAll()
		gui.Enabled = true
		WindowManager.Opened("Mixer", function()
			gui.Enabled = false
		end)
	elseif action == "MixResult" then
		if not ok then
			spinning = false
			status.Text = message
			status.TextColor3 = RED_TEXT
			renderAll()
			return
		end
		spinning = true
		wheelTurning = true
		status.Text = "Крутим колесо..."
		status.TextColor3 = C.CreamDim
		local info = MutantTypes.Types[mutantType]
		spinTo(info and info.Rarity or "Common", function()
			spinning = false
			wheelTurning = false
			slots = {}
			status.Text = "Готово! " .. message .. " в инвентаре"
			status.TextColor3 = info and Rarity.Color(info.Rarity) or C.Cream
			renderAll()
			showReveal(mutantType)
		end)
	end
end)
