local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UiTheme = require(ReplicatedStorage:WaitForChild("UiTheme"))
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GREEN = Color3.fromRGB(120, 230, 130)
local RED = Color3.fromRGB(255, 110, 100)

local onPhone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local bottomOffset = onPhone and 190 or 24

local gui = Instance.new("ScreenGui")
gui.Name = "MoneyGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Name = "MoneyPanel"
panel.AnchorPoint = Vector2.new(0, 1)
panel.Position = UDim2.new(0, 24, 1, -bottomOffset)
panel.Size = UDim2.fromOffset(210, 56)
panel.BackgroundColor3 = Color3.fromRGB(24, 26, 32)
panel.BackgroundTransparency = 0.12
panel.Parent = gui
-- Стиль "дерево и латунь" для всего окна (и того, что в нём появится позже).
UiTheme.Skin(gui, panel)

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 14)
panelCorner.Parent = panel

local panelStroke = Instance.new("UIStroke")
panelStroke.Thickness = 2
panelStroke.Color = Color3.fromRGB(90, 200, 110)
panelStroke.Parent = panel

local scale = Instance.new("UIScale")
scale.Parent = panel

local coin = Instance.new("Frame")
coin.AnchorPoint = Vector2.new(0, 0.5)
coin.Position = UDim2.new(0, 10, 0.5, 0)
coin.Size = UDim2.fromOffset(38, 38)
coin.BackgroundColor3 = Color3.fromRGB(246, 196, 60)
coin.Parent = panel

local coinCorner = Instance.new("UICorner")
coinCorner.CornerRadius = UDim.new(0.5, 0)
coinCorner.Parent = coin

local coinStroke = Instance.new("UIStroke")
coinStroke.Thickness = 2
coinStroke.Color = Color3.fromRGB(170, 120, 20)
coinStroke.Parent = coin

local coinText = Instance.new("TextLabel")
coinText.Size = UDim2.new(1, 0, 1, 0)
coinText.BackgroundTransparency = 1
coinText.Text = "$"
coinText.Font = Enum.Font.GothamBold
coinText.TextSize = 24
coinText.TextColor3 = Color3.fromRGB(120, 78, 10)
coinText.Parent = coin

local label = Instance.new("TextLabel")
label.Position = UDim2.new(0, 58, 0, 0)
label.Size = UDim2.new(1, -68, 1, 0)
label.BackgroundTransparency = 1
label.Text = "..."
label.Font = Enum.Font.GothamBold
label.TextSize = 28
label.TextColor3 = GREEN
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextTruncate = Enum.TextTruncate.AtEnd
label.Parent = panel

local function format(n)
	local s = tostring(math.floor(n))
	local withCommas = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	withCommas = withCommas:gsub("^,", "")
	return "$" .. withCommas
end

local shown = Instance.new("NumberValue")
shown.Parent = gui
shown.Changed:Connect(function(v)
	label.Text = format(v + 0.5)
end)

local current = nil

local function onMoneyChanged()
	local value = player:GetAttribute("Money")
	if value == nil then return end

	if current == nil then
		current = value
		shown.Value = value
		label.Text = format(value)
		return
	end

	local diff = value - current
	current = value
	if diff == 0 then return end

	TweenService:Create(shown, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Value = value}):Play()

	local up = diff > 0
	scale.Scale = 1.12
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
	label.TextColor3 = up and Color3.fromRGB(200, 255, 205) or RED
	TweenService:Create(label, TweenInfo.new(0.6), {TextColor3 = GREEN}):Play()

	local pop = Instance.new("TextLabel")
	pop.AnchorPoint = Vector2.new(0, 1)
	pop.Position = UDim2.new(0, 62, 0, -2)
	pop.Size = UDim2.fromOffset(150, 28)
	pop.BackgroundTransparency = 1
	pop.Text = (up and "+" or "-") .. format(math.abs(diff))
	pop.Font = Enum.Font.GothamBold
	pop.TextSize = 22
	pop.TextColor3 = up and GREEN or RED
	pop.TextStrokeTransparency = 0.5
	pop.TextXAlignment = Enum.TextXAlignment.Left
	pop.Parent = panel

	local tween = TweenService:Create(pop, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 62, 0, -30),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	tween.Completed:Connect(function()
		pop:Destroy()
	end)
	tween:Play()
end

player:GetAttributeChangedSignal("Money"):Connect(onMoneyChanged)
onMoneyChanged()
