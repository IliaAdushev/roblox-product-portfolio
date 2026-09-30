-- Окно продавца экипировки (ботинки, перчатки). Покупку проверяет сервер (Equipment).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UiTheme = require(ReplicatedStorage:WaitForChild("UiTheme"))
local WindowManager = require(ReplicatedStorage:WaitForChild("WindowManager"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remote = ReplicatedStorage:WaitForChild("EquipmentRemote")

local gui = Instance.new("ScreenGui")
gui.Name = "EquipmentShopGui"
gui.DisplayOrder = 10 -- окно поверх табличек денег и мензурок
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
panel.Size = UDim2.fromOffset(420, 420)
panel.BackgroundColor3 = Color3.fromRGB(26, 40, 28)
panel.Parent = backdrop
-- Стиль "дерево и латунь" для всего окна (и того, что в нём появится позже).
UiTheme.Skin(gui, panel)

-- На маленьких экранах окно уменьшается, чтобы не залезать под панель инструментов.
local uiScale = Instance.new("UIScale")
uiScale.Parent = panel
local function fitToScreen()
	local cam = workspace.CurrentCamera
	if cam then
		local vp = cam.ViewportSize
		uiScale.Scale = math.min(1, (vp.X - 32) / 420, (vp.Y - 90) / 420)
	end
end
fitToScreen()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitToScreen)
end

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 14)
corner.Parent = panel

local stroke = Instance.new("UIStroke")
stroke.Thickness = 2
stroke.Color = Color3.fromRGB(90, 170, 90)
stroke.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -20, 0, 50)
title.Position = UDim2.new(0, 10, 0, 10)
title.BackgroundTransparency = 1
title.Text = "Продавец экипировки"
title.Font = Enum.Font.GothamBold
title.TextSize = 26
title.TextColor3 = Color3.fromRGB(240, 220, 190)
title.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -10, 0, 10)
closeBtn.Size = UDim2.fromOffset(34, 34)
closeBtn.Text = "X"
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 18
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.BackgroundColor3 = Color3.fromRGB(120, 40, 40)
closeBtn.Parent = panel
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.new(0, 10, 0, 70)
list.Size = UDim2.new(1, -20, 1, -80)
list.BackgroundTransparency = 1
list.ScrollBarThickness = 6
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new(0, 0, 0, 0)
list.Parent = panel

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 10)
layout.Parent = list

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -20, 0, 24)
statusLabel.Position = UDim2.new(0, 10, 1, -30)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = ""
statusLabel.Font = Enum.Font.GothamBold
statusLabel.TextSize = 16
statusLabel.TextColor3 = Color3.fromRGB(120, 230, 130)
statusLabel.Parent = panel

local function closeShop()
	gui.Enabled = false
	WindowManager.Closed("Equipment")
end
closeBtn.MouseButton1Click:Connect(closeShop)

local function buildCard(info, owned)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 90)
	card.BackgroundColor3 = Color3.fromRGB(38, 58, 40)
	card.Parent = list
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)

	local name = Instance.new("TextLabel")
	name.Position = UDim2.new(0, 14, 0, 10)
	name.Size = UDim2.new(1, -140, 0, 26)
	name.BackgroundTransparency = 1
	name.Text = info.Name
	name.Font = Enum.Font.GothamBold
	name.TextSize = 20
	name.TextColor3 = Color3.fromRGB(240, 220, 190)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Parent = card

	local desc = Instance.new("TextLabel")
	desc.Position = UDim2.new(0, 14, 0, 38)
	desc.Size = UDim2.new(1, -140, 0, 40)
	desc.BackgroundTransparency = 1
	desc.Text = info.Description or ""
	desc.Font = Enum.Font.Gotham
	desc.TextSize = 14
	desc.TextWrapped = true
	desc.TextColor3 = Color3.fromRGB(200, 190, 175)
	desc.TextXAlignment = Enum.TextXAlignment.Left
	desc.TextYAlignment = Enum.TextYAlignment.Top
	desc.Parent = card

	local buyBtn = Instance.new("TextButton")
	buyBtn.AnchorPoint = Vector2.new(1, 0.5)
	buyBtn.Position = UDim2.new(1, -14, 0.5, 0)
	buyBtn.Size = UDim2.fromOffset(100, 44)
	buyBtn.Text = owned and "Куплено" or ("$" .. info.Price)
	buyBtn.AutoButtonColor = not owned
	buyBtn.Font = Enum.Font.GothamBold
	buyBtn.TextSize = 18
	buyBtn.TextColor3 = Color3.new(1, 1, 1)
	buyBtn.BackgroundColor3 = owned and Color3.fromRGB(90, 90, 90) or Color3.fromRGB(70, 140, 70)
	buyBtn.Parent = card
	Instance.new("UICorner", buyBtn).CornerRadius = UDim.new(0, 8)

	buyBtn.MouseButton1Click:Connect(function()
		if owned then return end
		remote:FireServer("Buy", info.Id)
	end)
end

remote.OnClientEvent:Connect(function(action, a, b)
	if action == "Open" then
		gui.Enabled = true
		WindowManager.Opened("Equipment", function()
			gui.Enabled = false
		end)
		statusLabel.Text = ""
		remote:FireServer("RequestCatalog")
	elseif action == "Catalog" then
		for _, child in ipairs(list:GetChildren()) do
			if child:IsA("Frame") then child:Destroy() end
		end
		for _, info in ipairs(a) do
			buildCard(info, info.Owned)
		end
	elseif action == "BuyResult" then
		local ok, msg = a, b
		statusLabel.Text = msg
		statusLabel.TextColor3 = ok and Color3.fromRGB(120, 230, 130) or Color3.fromRGB(255, 110, 100)
	end
end)
