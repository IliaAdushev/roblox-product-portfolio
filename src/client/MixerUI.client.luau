-- Меню смесителя ДНК. Открывается подсказкой у машины в центре.
-- Игрок кнопками +/- выбирает, сколько мензурок каждого вида положить (всего 1-3),
-- видит, какой мутант получится, и жмёт "Смешать". Всё проверяет сервер (MixerStation).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WindowManager = require(ReplicatedStorage:WaitForChild("WindowManager"))
local TweenService = game:GetService("TweenService")

local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))
local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remote = ReplicatedStorage:WaitForChild("MixerRemote")

local TEXT = Color3.fromRGB(225, 245, 235)
local DIM = Color3.fromRGB(150, 175, 165)
local GREEN = Color3.fromRGB(120, 230, 130)
local RED = Color3.fromRGB(255, 110, 100)

local selection = {}
for _, typeId in ipairs(BeakerTypes.Order) do
	selection[typeId] = 0
end

local gui = Instance.new("ScreenGui")
gui.Name = "MixerGui"
gui.DisplayOrder = 10 -- окна поверх табличек денег и мензурок
gui.ResetOnSpawn = false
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
panel.Size = UDim2.fromOffset(440, 540)
panel.BackgroundColor3 = Color3.fromRGB(22, 40, 44)
panel.Parent = backdrop
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 14)

local stroke = Instance.new("UIStroke")
stroke.Thickness = 3
stroke.Color = Color3.fromRGB(90, 220, 255)
stroke.Parent = panel

-- На маленьких экранах панель уменьшается, чтобы влезть.
local uiScale = Instance.new("UIScale")
uiScale.Parent = panel
local function fitToScreen()
	local camera = workspace.CurrentCamera
	if not camera then return end
	local vp = camera.ViewportSize
	uiScale.Scale = math.min(1, (vp.X - 32) / 440, (vp.Y - 90) / 540)
end
fitToScreen()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitToScreen)
end

local title = Instance.new("TextLabel")
title.Position = UDim2.new(0, 16, 0, 12)
title.Size = UDim2.new(1, -70, 0, 36)
title.BackgroundTransparency = 1
title.Text = "ДНК-машина"
title.Font = Enum.Font.GothamBold
title.TextSize = 26
title.TextColor3 = TEXT
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -12, 0, 12)
closeBtn.Size = UDim2.fromOffset(36, 36)
closeBtn.Text = "X"
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 18
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.BackgroundColor3 = Color3.fromRGB(120, 40, 40)
closeBtn.Parent = panel
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

local hint = Instance.new("TextLabel")
hint.Position = UDim2.new(0, 16, 0, 50)
hint.Size = UDim2.new(1, -32, 0, 34)
hint.TextWrapped = true
hint.BackgroundTransparency = 1
hint.Text = "1-3 мензурки. Больше лесной ДНК = лесной мутант. Все редкие = золотой."
hint.Font = Enum.Font.Gotham
hint.TextSize = 13
hint.TextColor3 = DIM
hint.TextXAlignment = Enum.TextXAlignment.Left
hint.Parent = panel

-- Список ДНК прокручивается: видов много, показываем только те, что есть у игрока.
local rowsFrame = Instance.new("ScrollingFrame")
rowsFrame.Position = UDim2.new(0, 16, 0, 88)
rowsFrame.Size = UDim2.new(1, -32, 1, -250)
rowsFrame.BackgroundTransparency = 1
rowsFrame.ScrollBarThickness = 6
rowsFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
rowsFrame.CanvasSize = UDim2.new()
rowsFrame.Parent = panel

local rowsLayout = Instance.new("UIListLayout")
rowsLayout.Padding = UDim.new(0, 8)
rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
rowsLayout.Parent = rowsFrame

local resultLabel = Instance.new("TextLabel")
resultLabel.Position = UDim2.new(0, 16, 1, -150)
resultLabel.Size = UDim2.new(1, -32, 0, 50)
resultLabel.BackgroundColor3 = Color3.fromRGB(14, 28, 30)
resultLabel.Font = Enum.Font.GothamBold
resultLabel.TextSize = 18
resultLabel.TextColor3 = TEXT
resultLabel.TextWrapped = true
resultLabel.Parent = panel
Instance.new("UICorner", resultLabel).CornerRadius = UDim.new(0, 10)

local mixBtn = Instance.new("TextButton")
mixBtn.Position = UDim2.new(0, 16, 1, -88)
mixBtn.Size = UDim2.new(1, -32, 0, 48)
mixBtn.Text = "Смешать"
mixBtn.Font = Enum.Font.GothamBold
mixBtn.TextSize = 22
mixBtn.TextColor3 = Color3.new(1, 1, 1)
mixBtn.Parent = panel
Instance.new("UICorner", mixBtn).CornerRadius = UDim.new(0, 10)

local statusLabel = Instance.new("TextLabel")
statusLabel.Position = UDim2.new(0, 16, 1, -34)
statusLabel.Size = UDim2.new(1, -32, 0, 24)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = ""
statusLabel.Font = Enum.Font.GothamBold
statusLabel.TextSize = 16
statusLabel.TextColor3 = GREEN
statusLabel.Parent = panel

local rowRefreshers = {}

local function totalSelected()
	local total = 0
	for _, n in pairs(selection) do
		total += n
	end
	return total
end

-- Обновляет подсказку "что получится" и доступность кнопки.
local function refreshResult()
	local total = totalSelected()
	local mutantType, golden = MutantTypes.ResultOf(selection)
	if total == 0 or not mutantType then
		resultLabel.Text = "Выбери мензурки"
		resultLabel.TextColor3 = DIM
		mixBtn.BackgroundColor3 = Color3.fromRGB(70, 80, 80)
		mixBtn.AutoButtonColor = false
		return
	end
	local info = MutantTypes.Types[mutantType]
	resultLabel.Text = "Получится: " .. MutantTypes.DisplayName(mutantType, golden)
		.. " (" .. info.Rarity .. ", $" .. MutantTypes.Income(mutantType, golden) .. "/сек)"
	resultLabel.TextColor3 = golden and MutantTypes.GoldenColor or info.Color
	mixBtn.BackgroundColor3 = Color3.fromRGB(40, 150, 110)
	mixBtn.AutoButtonColor = true
end

local function refreshAll()
	-- Нельзя выбрать больше, чем есть: если мензурки кончились, урезаем выбор.
	for _, typeId in ipairs(BeakerTypes.Order) do
		local owned = player:GetAttribute(BeakerTypes.AttributeName(typeId)) or 0
		selection[typeId] = math.min(selection[typeId], owned)
	end
	for _, fn in ipairs(rowRefreshers) do
		fn()
	end
	refreshResult()
end

local function smallButton(parent, text, x)
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, x, 0.5, 0)
	b.Size = UDim2.fromOffset(40, 40)
	b.Text = text
	b.Font = Enum.Font.GothamBold
	b.TextSize = 24
	b.TextColor3 = Color3.new(1, 1, 1)
	b.BackgroundColor3 = Color3.fromRGB(50, 90, 95)
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	return b
end

for index, typeId in ipairs(BeakerTypes.Order) do
	local info = BeakerTypes.Types[typeId]
	local attr = BeakerTypes.AttributeName(typeId)

	local row = Instance.new("Frame")
	row.LayoutOrder = index
	row.Size = UDim2.new(1, -8, 0, 50)
	row.BackgroundColor3 = Color3.fromRGB(32, 58, 62)
	row.Parent = rowsFrame
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 10)

	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(0, 12, 0.5, 0)
	dot.Size = UDim2.fromOffset(22, 22)
	dot.BackgroundColor3 = info.LiquidColor
	dot.Parent = row
	Instance.new("UICorner", dot).CornerRadius = UDim.new(0.5, 0)

	local name = Instance.new("TextLabel")
	name.Position = UDim2.new(0, 44, 0, 0)
	name.Size = UDim2.new(1, -190, 1, 0)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.TextSize = 16
	name.TextColor3 = TEXT
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Parent = row

	local plus = smallButton(row, "+", -6)
	local count = Instance.new("TextLabel")
	count.AnchorPoint = Vector2.new(1, 0.5)
	count.Position = UDim2.new(1, -50, 0.5, 0)
	count.Size = UDim2.fromOffset(36, 40)
	count.BackgroundTransparency = 1
	count.Font = Enum.Font.GothamBold
	count.TextSize = 22
	count.TextColor3 = TEXT
	count.Parent = row
	local minus = smallButton(row, "-", -90)

	table.insert(rowRefreshers, function()
		local owned = player:GetAttribute(attr) or 0
		row.Visible = owned > 0 or selection[typeId] > 0
		name.Text = info.Name .. " (есть " .. owned .. ")"
		count.Text = tostring(selection[typeId])
	end)

	plus.MouseButton1Click:Connect(function()
		local owned = player:GetAttribute(attr) or 0
		if selection[typeId] < owned and totalSelected() < MutantTypes.MaxBeakers then
			selection[typeId] += 1
			refreshAll()
		end
	end)
	minus.MouseButton1Click:Connect(function()
		if selection[typeId] > 0 then
			selection[typeId] -= 1
			refreshAll()
		end
	end)

	player:GetAttributeChangedSignal(attr):Connect(refreshAll)
end

closeBtn.MouseButton1Click:Connect(function()
	gui.Enabled = false
	WindowManager.Closed("Mixer")
end)

mixBtn.MouseButton1Click:Connect(function()
	if totalSelected() < MutantTypes.MinBeakers then
		return
	end
	statusLabel.Text = "Машина гудит..."
	statusLabel.TextColor3 = DIM
	remote:FireServer("Mix", selection)
end)

remote.OnClientEvent:Connect(function(action, ok, message, _mutantType, golden)
	if action == "Open" then
		for typeId in pairs(selection) do
			selection[typeId] = 0
		end
		statusLabel.Text = ""
		refreshAll()
		gui.Enabled = true
		WindowManager.Opened("Mixer", function()
			gui.Enabled = false
		end)
	elseif action == "MixResult" then
		if ok then
			statusLabel.Text = "Готово! " .. message .. " теперь в твоём инвентаре"
			statusLabel.TextColor3 = golden and MutantTypes.GoldenColor or GREEN
			for typeId in pairs(selection) do
				selection[typeId] = 0
			end
			-- Короткая "встряска" панели в честь нового мутанта.
			fitToScreen()
			local target = uiScale.Scale
			uiScale.Scale = target * 1.05
			TweenService:Create(uiScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = target }):Play()
		else
			statusLabel.Text = message
			statusLabel.TextColor3 = RED
		end
		refreshAll()
	end
end)
