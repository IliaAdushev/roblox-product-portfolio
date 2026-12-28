--!strict
-- Всплывающие сообщения от сервера (Net "Notify"): сверху по центру, исчезают через 4 с.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)

local gui = Instance.new("ScreenGui")
gui.Name = "OffroadNotify"
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local holder = Instance.new("Frame")
holder.BackgroundTransparency = 1
holder.AnchorPoint = Vector2.new(0.5, 0)
holder.Position = UDim2.new(0.5, 0, 0, 70)
holder.Size = UDim2.fromOffset(520, 300)
holder.Parent = gui
local list = Instance.new("UIListLayout")
list.HorizontalAlignment = Enum.HorizontalAlignment.Center
list.Padding = UDim.new(0, 6)
list.Parent = holder

Net.event("Notify").OnClientEvent:Connect(function(text: any)
	if typeof(text) ~= "string" then
		return
	end
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromOffset(500, 34)
	label.BackgroundColor3 = Color3.fromRGB(28, 30, 34)
	label.BackgroundTransparency = 0.2
	label.TextColor3 = Color3.fromRGB(245, 240, 228)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextWrapped = true
	label.Text = text
	label.Parent = holder
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label
	task.delay(4, function()
		TweenService:Create(label, TweenInfo.new(0.4), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		task.wait(0.45)
		label:Destroy()
	end)
end)
