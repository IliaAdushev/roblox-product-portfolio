-- Счётчик мензурок в инвентаре. Висит над панелью денег, по строке на каждый вид ДНК.
-- Данные берёт из атрибутов игрока "Beakers_<вид>", которые выставляет MoneyManager.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local ROW_HEIGHT = 30
local onPhone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
-- Та же нижняя граница, что у панели денег, плюс её высота (56) и зазор.
local bottomOffset = (onPhone and 190 or 24) + 56 + 8

local gui = Instance.new("ScreenGui")
gui.Name = "BeakerGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Name = "BeakerPanel"
panel.AnchorPoint = Vector2.new(0, 1)
panel.Position = UDim2.new(0, 24, 1, -bottomOffset)
panel.Size = UDim2.fromOffset(210, #BeakerTypes.Order * ROW_HEIGHT + 12)
panel.BackgroundColor3 = Color3.fromRGB(24, 26, 32)
panel.BackgroundTransparency = 0.12
panel.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 14)
corner.Parent = panel

local stroke = Instance.new("UIStroke")
stroke.Thickness = 2
stroke.Color = Color3.fromRGB(90, 200, 110)
stroke.Parent = panel

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 6)
padding.PaddingBottom = UDim.new(0, 6)
padding.PaddingLeft = UDim.new(0, 10)
padding.PaddingRight = UDim.new(0, 10)
padding.Parent = panel

local layout = Instance.new("UIListLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = panel

for index, typeId in ipairs(BeakerTypes.Order) do
	local info = BeakerTypes.Types[typeId]

	local row = Instance.new("Frame")
	row.LayoutOrder = index
	row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	row.BackgroundTransparency = 1
	row.Parent = panel

	-- Маленькая "мензурка": цветной кружок цвета жидкости.
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(0, 0, 0.5, 0)
	dot.Size = UDim2.fromOffset(18, 18)
	dot.BackgroundColor3 = info.LiquidColor
	dot.Parent = row

	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(0.5, 0)
	dotCorner.Parent = dot

	local label = Instance.new("TextLabel")
	label.Position = UDim2.new(0, 28, 0, 0)
	label.Size = UDim2.new(1, -28, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextColor3 = Color3.fromRGB(235, 240, 235)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = row

	local scale = Instance.new("UIScale")
	scale.Parent = row

	local attr = BeakerTypes.AttributeName(typeId)
	local last = nil

	local function refresh()
		local count = player:GetAttribute(attr) or 0
		label.Text = info.Rarity .. ": " .. count
		-- Когда мензурок стало больше, строка коротко "подпрыгивает".
		if last ~= nil and count > last then
			scale.Scale = 1.15
			TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
		last = count
	end

	player:GetAttributeChangedSignal(attr):Connect(refresh)
	refresh()
end
