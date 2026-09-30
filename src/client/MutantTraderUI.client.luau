-- Окно торговца мутантов: вкладки "Мензурки", "Мутанты", "Донат".
-- Продажу проверяет и проводит сервер (MutantTrader), окно только показывает и просит.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UiTheme = require(ReplicatedStorage:WaitForChild("UiTheme"))
local WindowManager = require(ReplicatedStorage:WaitForChild("WindowManager"))

local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))
local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remote = ReplicatedStorage:WaitForChild("MutantTraderRemote")

local TEXT = Color3.fromRGB(240, 235, 250)
local DIM = Color3.fromRGB(175, 165, 195)
local GREEN = Color3.fromRGB(120, 230, 130)
local RED = Color3.fromRGB(255, 110, 100)
local ACCENT = Color3.fromRGB(140, 84, 200)

local gui = Instance.new("ScreenGui")
gui.Name = "MutantTraderGui"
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
panel.Size = UDim2.fromOffset(480, 500)
panel.BackgroundColor3 = Color3.fromRGB(36, 26, 48)
panel.Parent = backdrop
-- Стиль "дерево и латунь" для всего окна (и того, что в нём появится позже).
UiTheme.Skin(gui, panel)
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
		uiScale.Scale = math.min(1, (vp.X - 32) / 480, (vp.Y - 90) / 500)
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
title.Text = "Торговец мутантов"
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

-- Вкладки
local tabsFrame = Instance.new("Frame")
tabsFrame.Position = UDim2.new(0, 16, 0, 56)
tabsFrame.Size = UDim2.new(1, -32, 0, 40)
tabsFrame.BackgroundTransparency = 1
tabsFrame.Parent = panel
local tabsLayout = Instance.new("UIListLayout")
tabsLayout.FillDirection = Enum.FillDirection.Horizontal
tabsLayout.Padding = UDim.new(0, 8)
tabsLayout.Parent = tabsFrame

local content = Instance.new("ScrollingFrame")
content.Position = UDim2.new(0, 16, 0, 106)
content.Size = UDim2.new(1, -32, 1, -150)
content.BackgroundTransparency = 1
content.ScrollBarThickness = 6
content.AutomaticCanvasSize = Enum.AutomaticSize.Y
content.CanvasSize = UDim2.new()
content.Parent = panel
local contentLayout = Instance.new("UIListLayout")
contentLayout.Padding = UDim.new(0, 8)
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Parent = content

local status = Instance.new("TextLabel")
status.Position = UDim2.new(0, 16, 1, -38)
status.Size = UDim2.new(1, -32, 0, 28)
status.BackgroundTransparency = 1
status.Font = Enum.Font.GothamBold
status.TextSize = 16
status.TextColor3 = GREEN
status.Text = ""
status.Parent = panel

local currentTab = "Beakers"
local lastBeakers, lastMutants = {}, {}
local tabButtons = {}

-- Порядок строк = порядок создания.
local nextOrder = 0
local function order()
	nextOrder += 1
	return nextOrder
end

local function clearContent()
	for _, c in ipairs(content:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function makeRow(color, titleText, subText, buttonText, buttonColor, onClick)
	local row = Instance.new("Frame")
	row.LayoutOrder = order()
	row.Size = UDim2.new(1, -8, 0, 62)
	row.BackgroundColor3 = Color3.fromRGB(54, 42, 70)
	row.Parent = content
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 10)

	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(0, 12, 0.5, 0)
	dot.Size = UDim2.fromOffset(24, 24)
	dot.BackgroundColor3 = color
	dot.Parent = row
	Instance.new("UICorner", dot).CornerRadius = UDim.new(0.5, 0)

	local name = Instance.new("TextLabel")
	name.Position = UDim2.new(0, 46, 0, 8)
	name.Size = UDim2.new(1, -176, 0, 24)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.TextSize = 16
	name.TextColor3 = TEXT
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Text = titleText
	name.Parent = row

	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.new(0, 46, 0, 32)
	sub.Size = UDim2.new(1, -176, 0, 20)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.Gotham
	sub.TextSize = 14
	sub.TextColor3 = DIM
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.Text = subText
	sub.Parent = row

	if buttonText then
		local btn = Instance.new("TextButton")
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.Position = UDim2.new(1, -10, 0.5, 0)
		btn.Size = UDim2.fromOffset(112, 42)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 15
		btn.TextColor3 = Color3.new(1, 1, 1)
		btn.Text = buttonText
		btn.BackgroundColor3 = buttonColor
		btn.AutoButtonColor = onClick ~= nil
		btn.Parent = row
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
		if onClick then
			btn.MouseButton1Click:Connect(onClick)
		end
	end
end

local function note(text)
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order()
	label.Size = UDim2.new(1, -8, 0, 60)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextSize = 16
	label.TextWrapped = true
	label.TextColor3 = DIM
	label.Text = text
	label.Parent = content
end

local function renderBeakers()
	local any = false
	for _, b in ipairs(lastBeakers) do
		local info = BeakerTypes.Types[b.Id]
		if info and b.Count > 0 then
			any = true
			makeRow(info.LiquidColor, info.Name .. " x" .. b.Count, "$" .. b.Price .. " за штуку", "Продать 1", Color3.fromRGB(70, 150, 90), function()
				remote:FireServer("SellBeaker", b.Id, 1)
			end)
			if b.Count > 1 then
				makeRow(info.LiquidColor, "Все: " .. info.Name, "$" .. (b.Price * b.Count) .. " за " .. b.Count .. " шт.", "Продать все",
					Color3.fromRGB(50, 120, 70), function()
						remote:FireServer("SellBeaker", b.Id, b.Count)
					end)
			end
		end
	end
	if not any then
		note("Мензурок нет. Оглуши моба сеткой, схвати мензурку и донеси до безопасной зоны.")
	end
end

local function renderMutants()
	if #lastMutants == 0 then
		note("Мутантов нет. Их делают в ДНК-машине в центре площади.")
		return
	end
	table.sort(lastMutants, function(a, b)
		return a.Price > b.Price
	end)
	for _, m in ipairs(lastMutants) do
		local info = MutantTypes.Types[m.Type]
		if info then
			local sub = MutantTypes.RarityName(m.Type) .. " · " .. (MutantTypes.CollectionNames[info.Collection] or "") .. " · $" .. MutantTypes.Income(m.Type) .. "/сек"
			if m.Placed then
				sub ..= " · стоит на базе"
			end
			makeRow(info.Color, MutantTypes.DisplayName(m.Type), sub,
				"Продать $" .. m.Price, Color3.fromRGB(170, 90, 60), function()
					remote:FireServer("SellMutant", m.Id)
				end)
		end
	end
end

local function renderDonate()
	note("Скоро здесь появятся особые мензурки и бонусы за Robux. Coming soon!")
	makeRow(Color3.fromRGB(240, 200, 60), "VIP-пасс", "x2 доход мутантов", "Скоро", Color3.fromRGB(90, 90, 100), nil)
	makeRow(Color3.fromRGB(200, 90, 255), "Крутка мензурок", "Случайная мензурка, шансы будут показаны", "Скоро",
		Color3.fromRGB(90, 90, 100), nil)
end

local function render()
	clearContent()
	for id, btn in pairs(tabButtons) do
		btn.BackgroundColor3 = (id == currentTab) and ACCENT or Color3.fromRGB(70, 56, 90)
	end
	if currentTab == "Beakers" then
		renderBeakers()
	elseif currentTab == "Mutants" then
		renderMutants()
	else
		renderDonate()
	end
end

for _, tab in ipairs({ { "Beakers", "Мензурки" }, { "Mutants", "Мутанты" }, { "Donate", "Донат" } }) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1 / 3, -6, 1, 0)
	btn.Text = tab[2]
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 16
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Parent = tabsFrame
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
	tabButtons[tab[1]] = btn
	btn.MouseButton1Click:Connect(function()
		currentTab = tab[1]
		status.Text = ""
		render()
	end)
end

closeBtn.MouseButton1Click:Connect(function()
	gui.Enabled = false
	WindowManager.Closed("Trader")
end)

remote.OnClientEvent:Connect(function(action, a, b)
	if action == "Open" then
		gui.Enabled = true
		WindowManager.Opened("Trader", function()
			gui.Enabled = false
		end)
		status.Text = ""
		render()
		remote:FireServer("RequestData")
	elseif action == "Data" then
		lastBeakers, lastMutants = a, b
		if gui.Enabled then
			render()
		end
	elseif action == "Result" then
		status.Text = b
		status.TextColor3 = a and GREEN or RED
	end
end)
