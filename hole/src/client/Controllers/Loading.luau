-- Экран загрузки: тёмный фон, полоска из цветных квадратиков и совет. Пропадает, когда мир нарисован.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Lang = require(Shared.Lang)

local Loading = {}

local TIPS = {
	"tip: small things are pulled into the hole from a bit further away",
	"tip: invite a friend to a party to grow twice as fast",
	"tip: golden items give a trophy with a bonus",
	"tip: eat the whole city to go to the next world",
}
local COLORS = {
	Color3.fromRGB(240, 70, 80),
	Color3.fromRGB(250, 150, 50),
	Color3.fromRGB(250, 220, 60),
	Color3.fromRGB(110, 210, 90),
	Color3.fromRGB(60, 200, 200),
	Color3.fromRGB(70, 140, 240),
	Color3.fromRGB(150, 100, 240),
}

function Loading.init()
	pcall(function()
		ReplicatedFirst:RemoveDefaultLoadingScreen()
	end)
	local g = Instance.new("ScreenGui")
	g.Name = "Loading"
	g.IgnoreGuiInset = true
	g.DisplayOrder = 100
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(14, 14, 32)
	bg.Parent = g
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.4)
	title.Size = UDim2.fromOffset(700, 110)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.Text = "HUNGRY HOLE"
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextStrokeTransparency = 0
	title.TextStrokeColor3 = Color3.fromRGB(90, 50, 160)
	title.Parent = bg
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(0.5, 0.5)
	row.Position = UDim2.fromScale(0.5, 0.62)
	row.Size = UDim2.fromOffset(7 * 34, 28)
	row.Parent = bg
	local squares = {}
	for i, c in COLORS do
		local s = Instance.new("Frame")
		s.Size = UDim2.fromOffset(28, 28)
		s.Position = UDim2.fromOffset((i - 1) * 34, 0)
		s.BackgroundColor3 = Color3.fromRGB(60, 50, 100)
		s:SetAttribute("C", c)
		local cr = Instance.new("UICorner")
		cr.CornerRadius = UDim.new(0, 6)
		cr.Parent = s
		s.Parent = row
		squares[i] = s
	end
	local tip = title:Clone()
	tip.TextScaled = false
	tip.TextSize = 20
	tip.TextStrokeTransparency = 1
	tip.TextColor3 = Color3.fromRGB(200, 200, 230)
	tip.Position = UDim2.fromScale(0.5, 0.7)
	tip.Size = UDim2.fromOffset(800, 30)
	tip.Text = Lang.t(TIPS[math.random(1, #TIPS)])
	tip.Parent = bg
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	Loading.gui = g
	Loading.squares = squares
end

function Loading.start()
	local g = Loading.gui
	for i, s in Loading.squares do
		task.wait(0.12)
		s.BackgroundColor3 = s:GetAttribute("C")
		if i == #Loading.squares then
			task.wait(0.3)
		end
	end
	local bg = g:FindFirstChildOfClass("Frame")
	TweenService:Create(bg, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
	for _, d in bg:GetDescendants() do
		if d:IsA("TextLabel") then
			TweenService:Create(d, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		elseif d:IsA("Frame") and d.BackgroundTransparency < 1 then
			TweenService:Create(d, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		end
	end
	task.wait(0.6)
	g:Destroy()
end

return Loading
