--!strict
-- Лавка у хижины: подъехал к прилавку (деталь с атрибутом Shop) = подсказка "G: лавка",
-- G открывает окно с ценами (курсор свободен, атрибут Modal), покупка через ShopBuy.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Tools = require(Shared.Config.Tools)

local player = Players.LocalPlayer
local RANGE = 30

local INK = Color3.fromRGB(240, 240, 235)
local BG = Color3.fromRGB(20, 22, 26)
local ACCENT = Color3.fromRGB(255, 200, 80)

local gui = Instance.new("ScreenGui")
gui.Name = "ShopHud"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10 -- поверх кнопки "В лобби"
gui.Parent = player:WaitForChild("PlayerGui")

local function round(o: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = o
end

local hint = Instance.new("TextButton") -- на телефоне нажимается пальцем
hint.AnchorPoint = Vector2.new(0.5, 1)
hint.Position = UDim2.new(0.5, 0, 1, -150)
hint.Size = UDim2.fromOffset(260, 34)
hint.BackgroundColor3 = BG
hint.BackgroundTransparency = 0.25
hint.Font = Enum.Font.GothamBold
hint.TextSize = 16
hint.TextColor3 = ACCENT
hint.Text = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then "Лавка снаряжения" else "G: лавка снаряжения"
hint.Visible = false
hint.Parent = gui
round(hint, 10)

local window = Instance.new("Frame")
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.Size = UDim2.fromOffset(420, 330)
window.BackgroundColor3 = BG
window.BackgroundTransparency = 0.1
window.Visible = false
window:SetAttribute("Modal", true) -- курсор свободен (ChaseCamera)
window.Parent = gui
round(window, 14)

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(18, 10)
title.Size = UDim2.new(1, -36, 0, 30)
title.Font = Enum.Font.GothamBold
title.TextSize = 22
title.TextColor3 = INK
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "Лавка"
title.Parent = window

local coins = Instance.new("TextLabel")
coins.BackgroundTransparency = 1
coins.Position = UDim2.fromOffset(18, 10)
coins.Size = UDim2.new(1, -36, 0, 30)
coins.Font = Enum.Font.GothamBold
coins.TextSize = 18
coins.TextColor3 = ACCENT
coins.TextXAlignment = Enum.TextXAlignment.Right
coins.Parent = window

type Row = { owned: TextLabel, buy: TextButton, price: number }
local rows: { [string]: Row } = {}
for i, id in Tools.order do
	local def = Tools.list[id]
	local row = Instance.new("Frame")
	row.Position = UDim2.fromOffset(14, 50 + (i - 1) * 58)
	row.Size = UDim2.new(1, -28, 0, 50)
	row.BackgroundColor3 = Color3.fromRGB(44, 46, 52)
	row.Parent = window
	round(row, 10)
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Position = UDim2.fromOffset(12, 4)
	name.Size = UDim2.new(0.5, 0, 0, 24)
	name.Font = Enum.Font.GothamBold
	name.TextSize = 17
	name.TextColor3 = INK
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Text = def.name
	name.Parent = row
	local owned = Instance.new("TextLabel")
	owned.BackgroundTransparency = 1
	owned.Position = UDim2.fromOffset(12, 26)
	owned.Size = UDim2.new(0.5, 0, 0, 18)
	owned.Font = Enum.Font.Gotham
	owned.TextSize = 13
	owned.TextColor3 = Color3.fromRGB(180, 180, 175)
	owned.TextXAlignment = Enum.TextXAlignment.Left
	owned.Parent = row
	local buy = Instance.new("TextButton")
	buy.AnchorPoint = Vector2.new(1, 0.5)
	buy.Position = UDim2.new(1, -8, 0.5, 0)
	buy.Size = UDim2.fromOffset(130, 36)
	buy.BackgroundColor3 = ACCENT
	buy.Font = Enum.Font.GothamBold
	buy.TextSize = 16
	buy.TextColor3 = BG
	buy.Text = "Купить · " .. def.price
	buy.Parent = row
	round(buy, 8)
	buy.Activated:Connect(function()
		Net.event("ShopBuy"):FireServer({ tool = id })
	end)
	rows[id] = { owned = owned, buy = buy, price = def.price }
end

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -10, 0, 10)
closeBtn.Size = UDim2.fromOffset(30, 30)
closeBtn.BackgroundColor3 = Color3.fromRGB(70, 72, 78)
closeBtn.TextColor3 = INK
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 16
closeBtn.Text = "X"
closeBtn.Parent = window
round(closeBtn, 8)
closeBtn.Activated:Connect(function()
	window.Visible = false
end)
coins.Size = UDim2.new(1, -80, 0, 30)

local close = Instance.new("TextLabel")
close.BackgroundTransparency = 1
close.AnchorPoint = Vector2.new(0.5, 1)
close.Position = UDim2.new(0.5, 0, 1, -8)
close.Size = UDim2.new(1, 0, 0, 20)
close.Font = Enum.Font.Gotham
close.TextSize = 13
close.TextColor3 = Color3.fromRGB(170, 170, 165)
close.Text = "По 1 штуке бесплатно на заезд · G: закрыть"
close.Parent = window

local function refresh()
	local c = player:GetAttribute("Coins")
	local money = if typeof(c) == "number" then c else 0
	coins.Text = tostring(money) .. " монет"
	local stock = {}
	local raw = player:GetAttribute("ToolStock")
	if typeof(raw) == "string" then
		local ok, t = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and typeof(t) == "table" then
			stock = t
		end
	end
	for id, row in rows do
		row.owned.Text = "Куплено в запасе: " .. tostring(stock[id] or 0)
		row.buy.AutoButtonColor = money >= row.price
		row.buy.BackgroundTransparency = if money >= row.price then 0 else 0.6
	end
end
player:GetAttributeChangedSignal("Coins"):Connect(refresh)
player:GetAttributeChangedSignal("ToolStock"):Connect(refresh)

local function nearShop(): boolean
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	local car = vehicles and typeof(name) == "string" and vehicles:FindFirstChild(name)
	local root = car and car:IsA("Model") and car.PrimaryPart
	local map = workspace:FindFirstChild("Map")
	if not root or not map or player:GetAttribute("OR_Out") then
		return false
	end
	for _, cabin in game:GetService("CollectionService"):GetTagged("Cabin") do
		local counter = cabin:FindFirstChild("Counter")
		if counter and counter:IsA("BasePart") and (counter.Position - root.Position).Magnitude <= RANGE then
			return true
		end
	end
	return false
end

hint.Activated:Connect(function()
	refresh()
	window.Visible = true
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.G or input.KeyCode == Enum.KeyCode.DPadLeft then
		if window.Visible then
			window.Visible = false
		elseif hint.Visible then
			refresh()
			window.Visible = true
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(0.3)
		local near = nearShop()
		hint.Visible = near and not window.Visible
		if not near then
			window.Visible = false
		end
	end
end)
