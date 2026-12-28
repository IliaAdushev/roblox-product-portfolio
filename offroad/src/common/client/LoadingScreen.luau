--!strict
-- Экран перехода между лобби и экспедицией. Его же показываем при прибытии (Arrival в ReplicatedFirst).

local LoadingScreen = {}

function LoadingScreen.create(title: string, subtitle: string): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "OffroadLoading"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 100
	gui.ResetOnSpawn = false
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(34, 44, 40)
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.fromRGB(70, 96, 72), Color3.fromRGB(26, 30, 34))
	grad.Rotation = 90
	grad.Parent = bg
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Position = UDim2.fromScale(0.5, 0.45)
	t.Size = UDim2.fromScale(0.8, 0.12)
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(245, 238, 220)
	t.Text = title
	t.Parent = bg
	local s = Instance.new("TextLabel")
	s.BackgroundTransparency = 1
	s.AnchorPoint = Vector2.new(0.5, 0)
	s.Position = UDim2.fromScale(0.5, 0.53)
	s.Size = UDim2.fromScale(0.8, 0.05)
	s.Font = Enum.Font.GothamMedium
	s.TextScaled = true
	s.TextColor3 = Color3.fromRGB(190, 200, 190)
	s.Text = subtitle
	s.Parent = bg
	return gui
end

return LoadingScreen
