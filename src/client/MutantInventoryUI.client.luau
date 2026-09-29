-- Окно "Мои мутанты": список мутантов игрока, кнопки "На базу" и "Снять",
-- сколько мест на базе занято и общий доход в секунду.
-- Открывается кнопкой "Мутанты" слева на экране. Все решения принимает сервер (MutantBase).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WindowManager = require(ReplicatedStorage:WaitForChild("WindowManager"))
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remote = ReplicatedStorage:WaitForChild("BaseRemote")

local TEXT = Color3.fromRGB(235, 240, 250)
local DIM = Color3.fromRGB(160, 170, 190)
local GREEN = Color3.fromRGB(120, 230, 130)
local ACCENT = Color3.fromRGB(150, 100, 230)

local onPhone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local gui = Instance.new("ScreenGui")
gui.Name = "MutantInventoryGui"
gui.DisplayOrder = 10 -- окна поверх табличек денег и мензурок
gui.ResetOnSpawn = false
gui.Parent = playerGui

-- Кнопка открытия, справа посередине экрана (слева уже заняты деньги и мензурки).
local openBtn = Instance.new("TextButton")
openBtn.Name = "OpenMutants"
openBtn.AnchorPoint = Vector2.new(1, 0.5)
openBtn.Position = UDim2.new(1, -16, 0.5, onPhone and -60 or 0)
openBtn.Size = UDim2.fromOffset(120, 44)
openBtn.Text = "Мутанты"
openBtn.Font = Enum.Font.GothamBold
openBtn.TextSize = 18
openBtn.TextColor3 = Color3.new(1, 1, 1)
openBtn.BackgroundColor3 = ACCENT
openBtn.Parent = gui
Instance.new("UICorner", openBtn).CornerRadius = UDim.new(0, 12)

local countBadge = Instance.new("TextLabel")
countBadge.AnchorPoint = Vector2.new(0.5, 0.5)
countBadge.Position = UDim2.new(1, -4, 0, 4)
countBadge.Size = UDim2.fromOffset(26, 26)
countBadge.BackgroundColor3 = Color3.fromRGB(230, 60, 80)
countBadge.Font = Enum.Font.GothamBold
countBadge.TextSize = 14
countBadge.TextColor3 = Color3.new(1, 1, 1)
countBadge.Text = "0"
countBadge.Visible = false
countBadge.Parent = openBtn
Instance.new("UICorner", countBadge).CornerRadius = UDim.new(0.5, 0)

local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
backdrop.BackgroundTransparency = 0.5
backdrop.Visible = false
backdrop.Parent = gui

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(460, 480)
panel.BackgroundColor3 = Color3.fromRGB(30, 26, 44)
panel.Parent = backdrop
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 14)
local stroke = Instance.new("UIStroke")
stroke.Thickness = 3
stroke.Color = ACCENT
stroke.Parent = panel

local uiScale = Instance.new("UIScale")
uiScale.Parent = panel
local function fit()
	local cam = workspace.CurrentCamera
	if cam then
		local vp = cam.ViewportSize
		uiScale.Scale = math.min(1, (vp.X - 32) / 460, (vp.Y - 90) / 480)
	end
end
fit()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end

local title = Instance.new("TextLabel")
title.Position = UDim2.new(0, 16, 0, 12)
title.Size = UDim2.new(1, -70, 0, 34)
title.BackgroundTransparency = 1
title.Text = "Мои мутанты"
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

local summary = Instance.new("TextLabel")
summary.Position = UDim2.new(0, 16, 0, 50)
summary.Size = UDim2.new(1, -32, 0, 22)
summary.BackgroundTransparency = 1
summary.Font = Enum.Font.GothamBold
summary.TextSize = 16
summary.TextColor3 = GREEN
summary.TextXAlignment = Enum.TextXAlignment.Left
summary.Text = ""
summary.Parent = panel

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.new(0, 16, 0, 80)
list.Size = UDim2.new(1, -32, 1, -120)
list.BackgroundTransparency = 1
list.ScrollBarThickness = 6
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = panel
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 8)
layout.Parent = list

local status = Instance.new("TextLabel")
status.Position = UDim2.new(0, 16, 1, -36)
status.Size = UDim2.new(1, -32, 0, 26)
status.BackgroundTransparency = 1
status.Font = Enum.Font.GothamBold
status.TextSize = 15
status.TextWrapped = true
status.TextColor3 = DIM
status.Text = "Мутанты получаются в ДНК-машине в центре."
status.Parent = panel

-- Всплывающее сообщение сверху экрана (например, про доход вне игры).
local function toast(text, color)
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 80)
	label.Size = UDim2.fromOffset(520, 50)
	label.BackgroundColor3 = Color3.fromRGB(24, 26, 32)
	label.BackgroundTransparency = 0.1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextWrapped = true
	label.TextColor3 = color or GREEN
	label.Text = text
	label.Parent = gui
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 12)
	task.delay(4, function()
		local t = TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 1, BackgroundTransparency = 1 })
		t.Completed:Connect(function()
			label:Destroy()
		end)
		t:Play()
	end)
end

local function buildRow(m)
	local info = MutantTypes.Types[m.Type]
	if not info then return end

	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 64)
	row.BackgroundColor3 = m.Placed and Color3.fromRGB(46, 70, 52) or Color3.fromRGB(48, 42, 66)
	row.Parent = list
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 10)

	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(0, 12, 0.5, 0)
	dot.Size = UDim2.fromOffset(28, 28)
	dot.BackgroundColor3 = m.Golden and MutantTypes.GoldenColor or info.Color
	dot.Parent = row
	Instance.new("UICorner", dot).CornerRadius = UDim.new(0.5, 0)

	local name = Instance.new("TextLabel")
	name.Position = UDim2.new(0, 50, 0, 8)
	name.Size = UDim2.new(1, -180, 0, 24)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.TextSize = 17
	name.TextColor3 = m.Golden and MutantTypes.GoldenColor or TEXT
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Text = MutantTypes.DisplayName(m.Type, m.Golden)
	name.Parent = row

	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.new(0, 50, 0, 32)
	sub.Size = UDim2.new(1, -180, 0, 20)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.Gotham
	sub.TextSize = 14
	sub.TextColor3 = DIM
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.Text = info.Rarity .. " · $" .. MutantTypes.Income(m.Type, m.Golden) .. "/сек" .. (m.Placed and " · на базе" or "")
	sub.Parent = row

	local btn = Instance.new("TextButton")
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.Position = UDim2.new(1, -10, 0.5, 0)
	btn.Size = UDim2.fromOffset(110, 42)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 16
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Text = m.Placed and "Снять" or "На базу"
	btn.BackgroundColor3 = m.Placed and Color3.fromRGB(150, 80, 60) or Color3.fromRGB(60, 150, 90)
	btn.Parent = row
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
	btn.MouseButton1Click:Connect(function()
		remote:FireServer(m.Placed and "Unplace" or "Place", m.Id)
	end)
end

local function render(mutants, slots, income)
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local placed = 0
	-- Порядок не зависит от того, стоит ли мутант на базе: иначе после нажатия строки
	-- переезжают и под курсором оказывается кнопка другого мутанта.
	table.sort(mutants, function(a, b)
		local ia, ib = MutantTypes.Income(a.Type, a.Golden), MutantTypes.Income(b.Type, b.Golden)
		if ia ~= ib then
			return ia > ib
		end
		return a.Id < b.Id
	end)
	for _, m in ipairs(mutants) do
		if m.Placed then
			placed += 1
		end
		buildRow(m)
	end
	summary.Text = "На базе: " .. placed .. " / " .. slots .. "   Доход: $" .. income .. "/сек"
	countBadge.Text = tostring(#mutants)
	countBadge.Visible = #mutants > 0
	if #mutants == 0 then
		status.Text = "Пока пусто. Принеси мензурки и смешай их в ДНК-машине в центре."
		status.TextColor3 = DIM
	end
end

local function closeWindow()
	backdrop.Visible = false
	WindowManager.Closed("Mutants")
end

openBtn.MouseButton1Click:Connect(function()
	if backdrop.Visible then
		closeWindow()
		return
	end
	backdrop.Visible = true
	WindowManager.Opened("Mutants", function()
		backdrop.Visible = false
	end)
	status.Text = ""
	remote:FireServer("RequestList")
end)
closeBtn.MouseButton1Click:Connect(closeWindow)

remote.OnClientEvent:Connect(function(action, a, b, c)
	if action == "List" then
		render(a, b, c)
	elseif action == "Notice" then
		status.Text = a
		status.TextColor3 = Color3.fromRGB(255, 120, 100)
	elseif action == "Offline" then
		toast("Пока тебя не было " .. b .. " мин, мутанты заработали $" .. a, GREEN)
	end
end)
