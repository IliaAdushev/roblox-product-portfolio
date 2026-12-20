--!strict
-- Очередь в порталы на клиенте (задача Л4): индикатор над каждым кругом (как в Doors)
-- и карточки выбора карты внизу экрана. Всё читается из атрибутов круга, которые ставит сервер
-- (QueueService); клиент только рисует и просит сервер выбрать карту.
-- Надписей нет, кроме цифры отсчёта и счётчика «2/4». Числа и цвета в Config.Queue.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Lobby" then
	return -- Р1: очередь только в лобби
end
local Q = Config.Queue
local A = Q.Attr
local ind = Q.Indicator
local cardCfg = Q.Cards

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local chooseRemote = ReplicatedStorage:WaitForChild("QueueRemotes"):WaitForChild("ChooseMap") :: RemoteEvent
-- Р1: строки сервера про телепорт в консоль клиента (F9, вкладка Client)
local statusRemote = ReplicatedStorage.QueueRemotes:WaitForChild("Status") :: RemoteEvent
statusRemote.OnClientEvent:Connect(function(isError: boolean, line: string)
	if isError then
		warn(line)
	else
		print(line)
	end
end)

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local font = (Enum.Font :: any)[ind.Font] :: Enum.Font
local textColor = rgb(ind.TextColor)
local mapIcons: { [string]: string } = {}
for _, m in Q.Maps do
	mapIcons[m.Id] = m.Icon
end

local function round(gui: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = gui
end

local function avatarImage(id: number): string
	if id > 0 then
		return string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", id)
	end
	return "" -- манекен в Studio или нет картинки: просто занятый кружок
end

-- ---------------------------------------------------------------- индикатор над кругом

type Indicator = {
	model: Model,
	gui: BillboardGui,
	number: TextLabel,
	slots: { ImageLabel },
	counter: TextLabel,
	icon: ImageLabel,
}

local indicators: { [Model]: Indicator } = {}
local folder = Instance.new("Folder")
folder.Name = "QueueIndicators"
folder.Parent = playerGui

local function build(model: Model): Indicator?
	local max = model:GetAttribute(A.Max)
	local root = model.PrimaryPart or model:WaitForChild("Root", Config.QueueCircle.WaitTimeout)
	if typeof(max) ~= "number" or not (root and root:IsA("BasePart")) then
		return nil
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = model.Name
	gui.Adornee = root
	gui.Size = UDim2.fromScale(ind.Width, ind.Tall) -- у BillboardGui доли = студы: выглядит как предмет в мире
	gui.StudsOffsetWorldSpace = Vector3.new(0, ind.Height, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = ind.MaxDistance
	gui.ResetOnSpawn = false
	gui.Parent = folder

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0.03, 0)
	list.Parent = gui

	-- крупная цифра отсчёта (видна только во время отсчёта)
	local number = Instance.new("TextLabel")
	number.Name = "Countdown"
	number.LayoutOrder = 1
	number.BackgroundTransparency = 1
	number.Size = UDim2.fromScale(1, 0.42)
	number.Font = font
	number.TextScaled = true
	number.TextColor3 = textColor
	number.TextStrokeTransparency = 0.6
	number.Visible = false
	number.Parent = gui

	-- аватарки вошедших, пустой слот бледный кружок
	local row = Instance.new("Frame")
	row.Name = "Slots"
	row.LayoutOrder = 2
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 0.28)
	row.Parent = gui
	local rowList = Instance.new("UIListLayout")
	rowList.FillDirection = Enum.FillDirection.Horizontal
	rowList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowList.VerticalAlignment = Enum.VerticalAlignment.Center
	rowList.Padding = UDim.new(0.03, 0)
	rowList.Parent = row
	local slots = {}
	for i = 1, max do
		local slot = Instance.new("ImageLabel")
		slot.Name = "Slot" .. i
		slot.LayoutOrder = i
		slot.Size = UDim2.fromScale(0.22, 1)
		slot.BorderSizePixel = 0
		local aspect = Instance.new("UIAspectRatioConstraint")
		aspect.AspectRatio = 1
		aspect.Parent = slot
		round(slot)
		slot.Parent = row
		slots[i] = slot
	end

	-- иконка выбранной карты и счётчик «2/4»
	local bottom = Instance.new("Frame")
	bottom.Name = "Bottom"
	bottom.LayoutOrder = 3
	bottom.BackgroundTransparency = 1
	bottom.Size = UDim2.fromScale(1, 0.22)
	bottom.Parent = gui
	local bottomList = Instance.new("UIListLayout")
	bottomList.FillDirection = Enum.FillDirection.Horizontal
	bottomList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	bottomList.VerticalAlignment = Enum.VerticalAlignment.Center
	bottomList.SortOrder = Enum.SortOrder.LayoutOrder
	bottomList.Padding = UDim.new(0.02, 0)
	bottomList.Parent = bottom
	local icon = Instance.new("ImageLabel")
	icon.Name = "MapIcon"
	icon.LayoutOrder = 1
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromScale(0.2, 1)
	icon.ImageColor3 = rgb(ind.IconColor)
	icon.Visible = false
	local iconAspect = Instance.new("UIAspectRatioConstraint")
	iconAspect.AspectRatio = 1
	iconAspect.Parent = icon
	icon.Parent = bottom
	local counter = Instance.new("TextLabel")
	counter.Name = "Counter"
	counter.LayoutOrder = 2
	counter.BackgroundTransparency = 1
	counter.Size = UDim2.fromScale(0.35, 1)
	counter.Font = font
	counter.TextScaled = true
	counter.TextColor3 = textColor
	counter.TextStrokeTransparency = 0.6
	counter.Parent = bottom

	return { model = model, gui = gui, number = number, slots = slots, counter = counter, icon = icon }
end

local function refresh(it: Indicator)
	local m = it.model
	local max = #it.slots
	local count = (m:GetAttribute(A.Count) :: number?) or 0
	local ids = string.split((m:GetAttribute(A.Members) :: string?) or "", ",")
	for i, slot in it.slots do
		local id = tonumber(ids[i])
		if id and i <= count then
			slot.BackgroundColor3 = rgb(ind.SlotFilledColor)
			slot.BackgroundTransparency = 0
			slot.Image = avatarImage(id)
		else
			slot.BackgroundColor3 = rgb(ind.SlotEmptyColor)
			slot.BackgroundTransparency = ind.SlotEmptyTransparency
			slot.Image = ""
		end
	end
	it.counter.Text = string.format("%d/%d", count, max)
	local map = (m:GetAttribute(A.Map) :: string?) or ""
	it.icon.Image = mapIcons[map] or ""
	it.icon.Visible = mapIcons[map] ~= nil
end

local function track(model: Instance)
	if not (model:IsA("Model") and model:IsDescendantOf(workspace)) or indicators[model] then
		return
	end
	local it = build(model)
	if not it then
		return
	end
	indicators[model] = it
	refresh(it)
	for _, name in { A.Count, A.Members, A.Map } do
		model:GetAttributeChangedSignal(name):Connect(function()
			refresh(it)
		end)
	end
end

local tag = Config.QueueCircle.Tag
for _, m in CollectionService:GetTagged(tag) do
	task.spawn(track, m)
end
CollectionService:GetInstanceAddedSignal(tag):Connect(function(m)
	task.spawn(track, m)
end)
CollectionService:GetInstanceRemovedSignal(tag):Connect(function(m)
	local it = indicators[m :: Model]
	if it then
		it.gui:Destroy()
		indicators[m :: Model] = nil
	end
end)

-- ---------------------------------------------------------------- карточки выбора карты (Л7)
-- Панель внизу: заголовок «Выбери карту», три карточки (картинка, под ней название), у закрытых картинка
-- приглушена, в углу замок и подпись «Скоро». Открытая подсвечивается при наведении и нажатии,
-- выбранная остаётся подсвеченной, пока панель не закроется. Тем, кто в круге с уже выбранной картой,
-- внизу маленькая подпись «Карта: Лес». Шрифт и цвета одни на всё (Config.Queue).

local textColor2 = rgb(cardCfg.TextColor)
local strokeColor = rgb(cardCfg.StrokeColor)
local highlight = rgb(cardCfg.HighlightColor)
local mapNames: { [string]: string } = {}
for _, m in Q.Maps do
	mapNames[m.Id] = m.Name
end

-- картинки карт и замка грузим сразу при входе, чтобы карточки не были пустыми (Л7)
task.spawn(function()
	local ids = { Q.LockIcon }
	for _, m in Q.Maps do
		table.insert(ids, m.Icon)
	end
	pcall(function()
		game:GetService("ContentProvider"):PreloadAsync(ids)
	end)
end)

local screen = Instance.new("ScreenGui")
screen.Name = "MapChoice"
screen.ResetOnSpawn = false
screen.Enabled = false
screen.Parent = playerGui

local function label(name: string, text: string, size: UDim2, color: Color3, parent: Instance): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Size = size
	t.Font = font
	t.Text = text
	t.TextScaled = true
	t.TextColor3 = color
	t.Parent = parent
	return t
end

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.fromScale(0.5, 1 - cardCfg.Bottom)
panel.Size = UDim2.fromScale(cardCfg.PanelWidth, cardCfg.PanelHeight)
panel.BackgroundColor3 = rgb(cardCfg.PanelColor)
panel.BackgroundTransparency = cardCfg.PanelTransparency
panel.Parent = screen
local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0.04, 0)
panelCorner.Parent = panel
local panelStroke = Instance.new("UIStroke")
panelStroke.Color = strokeColor
panelStroke.Thickness = 2
panelStroke.Parent = panel
local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0.04, 0)
pad.PaddingBottom = UDim.new(0.05, 0)
pad.PaddingLeft = UDim.new(0.03, 0)
pad.PaddingRight = UDim.new(0.03, 0)
pad.Parent = panel
local panelList = Instance.new("UIListLayout")
panelList.FillDirection = Enum.FillDirection.Vertical
panelList.HorizontalAlignment = Enum.HorizontalAlignment.Center
panelList.SortOrder = Enum.SortOrder.LayoutOrder
panelList.Padding = UDim.new(0.03, 0)
panelList.Parent = panel

local title = label("Title", cardCfg.Title, UDim2.fromScale(1, 0.15), textColor2, panel)
title.LayoutOrder = 1

local holder = Instance.new("Frame")
holder.Name = "Cards"
holder.LayoutOrder = 2
holder.BackgroundTransparency = 1
holder.Size = UDim2.fromScale(1, 0.82)
holder.Parent = panel
local cardList = Instance.new("UIListLayout")
cardList.FillDirection = Enum.FillDirection.Horizontal
cardList.HorizontalAlignment = Enum.HorizontalAlignment.Center
cardList.VerticalAlignment = Enum.VerticalAlignment.Center
cardList.SortOrder = Enum.SortOrder.LayoutOrder
cardList.Padding = UDim.new(0.04, 0)
cardList.Parent = holder

local selected: string? = nil
local strokes: { [string]: UIStroke } = {}
local hovered: { [string]: boolean } = {}

local function paint(id: string)
	local st = strokes[id]
	local on = selected == id or hovered[id] == true
	st.Color = if on then highlight else strokeColor
	st.Thickness = if on then cardCfg.HighlightThickness else cardCfg.StrokeThickness
end

for i, map in Q.Maps do
	local card = Instance.new("ImageButton")
	card.Name = map.Id
	card.LayoutOrder = i
	card.AutoButtonColor = false
	card.Active = not map.Locked
	card.BackgroundColor3 = rgb(cardCfg.FrameColor)
	card.Size = UDim2.fromScale(0.3, 1)
	card.Image = ""
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = cardCfg.Aspect
	aspect.Parent = card
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.08, 0)
	corner.Parent = card
	local stroke = Instance.new("UIStroke")
	stroke.Color = strokeColor
	stroke.Thickness = cardCfg.StrokeThickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = card
	strokes[map.Id] = stroke
	-- крупная картинка сверху
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.fromScale(0.5, 0.05)
	icon.Size = UDim2.fromScale(0.85, 0.66)
	icon.Image = map.Icon
	icon.ImageColor3 = rgb(cardCfg.IconColor)
	icon.ImageTransparency = if map.Locked then cardCfg.LockedIconTransparency else 0
	local iconAspect = Instance.new("UIAspectRatioConstraint")
	iconAspect.AspectRatio = 1
	iconAspect.Parent = icon
	icon.Parent = card
	-- название под картинкой
	local name = label("MapName", map.Name, UDim2.fromScale(0.9, 0.15), textColor2, card)
	name.AnchorPoint = Vector2.new(0.5, 0)
	name.Position = UDim2.fromScale(0.5, if map.Locked then 0.7 else 0.76)
	if map.Locked then
		-- замок в углу картинки (картинку видно) и «Скоро»
		local lock = Instance.new("ImageLabel")
		lock.Name = "Lock"
		lock.BackgroundTransparency = 1
		lock.AnchorPoint = Vector2.new(1, 1)
		lock.Position = UDim2.fromScale(0.95, 0.7)
		lock.Size = UDim2.fromScale(cardCfg.LockSize, cardCfg.LockSize)
		lock.Image = Q.LockIcon
		lock.ImageColor3 = rgb(cardCfg.LockColor)
		local lockAspect = Instance.new("UIAspectRatioConstraint")
		lockAspect.AspectRatio = 1
		lockAspect.Parent = lock
		lock.Parent = card
		local soon = label("Soon", cardCfg.SoonText, UDim2.fromScale(0.6, 0.1), rgb(cardCfg.SoonColor), card)
		soon.AnchorPoint = Vector2.new(0.5, 0)
		soon.Position = UDim2.fromScale(0.5, 0.86)
	else
		card.MouseEnter:Connect(function()
			hovered[map.Id] = true
			paint(map.Id)
		end)
		card.MouseLeave:Connect(function()
			hovered[map.Id] = false
			paint(map.Id)
		end)
		card.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				hovered[map.Id] = true
				paint(map.Id)
			end
		end)
		card.Activated:Connect(function()
			selected = map.Id
			paint(map.Id)
			chooseRemote:FireServer(map.Id)
		end)
	end
	card.Parent = holder
end

-- подпись «Карта: Лес» для тех, кто в круге, где карта уже выбрана
local info = Instance.new("ScreenGui")
info.Name = "MapInfo"
info.ResetOnSpawn = false
info.Enabled = false
info.Parent = playerGui
local infoLabel = label("Text", "", UDim2.fromScale(0.3, 0.05), textColor2, info)
infoLabel.AnchorPoint = Vector2.new(0.5, 1)
infoLabel.Position = UDim2.fromScale(0.5, 1 - cardCfg.Bottom)
infoLabel.TextStrokeTransparency = 0.5

-- ---------------------------------------------------------------- каждый кадр: цифра отсчёта и показ карточек

local hideAt = 0
RunService.RenderStepped:Connect(function()
	local t = workspace:GetServerTimeNow()
	local choosing = false
	local myMap: string? = nil
	local me = tostring(player.UserId)
	for model, it in indicators do
		local finish = (model:GetAttribute(A.CountdownEnd) :: number?) or 0
		if finish > 0 then
			it.number.Visible = true
			it.number.Text = tostring(math.max(0, math.ceil(finish - t)))
		else
			it.number.Visible = false
		end
		local map = (model:GetAttribute(A.Map) :: string?) or ""
		if model:GetAttribute(A.Chooser) == player.UserId and map == "" then
			choosing = true
		end
		if map ~= "" and table.find(string.split((model:GetAttribute(A.Members) :: string?) or "", ","), me) then
			myMap = map
		end
	end
	local now = os.clock()
	if choosing then
		hideAt = math.huge
		screen.Enabled = true
	elseif screen.Enabled then
		if hideAt == math.huge then
			hideAt = if selected then now + cardCfg.SelectedHold else now -- выбранная видна ещё чуть-чуть
		end
		if now >= hideAt then
			screen.Enabled = false
			selected = nil
			for id in strokes do
				hovered[id] = false
				paint(id)
			end
		end
	end
	info.Enabled = myMap ~= nil and not screen.Enabled
	if myMap then
		infoLabel.Text = string.format(cardCfg.ChosenText, mapNames[myMap] or myMap)
	end
end)
