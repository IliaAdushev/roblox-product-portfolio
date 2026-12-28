--!strict
-- Гараж на клиенте: счётчик монет, окно гаража (свои машины + снаряжение с собой),
-- выбранная машина на подиуме (только у себя, медленно крутится).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local VehiclesConfig = require(Shared.Config.Vehicles)
local Tools = require(Shared.Config.Tools)
local Builder = require(Shared.Vehicle.Builder)

local player = Players.LocalPlayer
local garageEvent = Net.event("GarageAction")

local INK = Color3.fromRGB(245, 240, 228)
local DIM = Color3.fromRGB(150, 146, 138)
local PANEL = Color3.fromRGB(28, 30, 34)
local CARD = Color3.fromRGB(44, 47, 52)
local ACCENT = Color3.fromRGB(96, 156, 230)
local GOOD = Color3.fromRGB(110, 200, 140)

local gui = Instance.new("ScreenGui")
gui.Name = "GarageHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(o: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = o
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = INK
	l.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function button(parent: Instance, props: { [string]: any }): TextButton
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = ACCENT
	b.TextColor3 = INK
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.AutoButtonColor = true
	for k, v in props do
		(b :: any)[k] = v
	end
	b.Parent = parent
	corner(b, 8)
	return b
end

-- Валюта сверху слева
local wallet = text(gui, {
	Position = UDim2.fromOffset(16, 56),
	Size = UDim2.fromOffset(260, 30),
	TextSize = 20,
	BackgroundTransparency = 0.25,
	BackgroundColor3 = PANEL,
	Text = "",
})
corner(wallet, 8)
local walletPad = Instance.new("UIPadding")
walletPad.PaddingLeft = UDim.new(0, 10)
walletPad.Parent = wallet
local function refreshWallet()
	wallet.Text = string.format("Монеты: %d", tonumber(player:GetAttribute("Coins")) or 0)
end

-- Окно гаража
local window = Instance.new("Frame")
window.Name = "Garage"
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.Size = UDim2.fromOffset(720, 440)
window.BackgroundColor3 = PANEL
window.BackgroundTransparency = 0.05
window.Visible = false
window.Parent = gui
corner(window, 14)
local scale = Instance.new("UIScale")
scale.Parent = window
local function rescale()
	local v = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.clamp(math.min(v.X / 800, v.Y / 520), 0.5, 1.1)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()

text(window, { Position = UDim2.fromOffset(20, 12), Size = UDim2.fromOffset(400, 32), TextSize = 24, Text = "Гараж и снаряжение" })
local close = button(window, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(34, 34), Text = "✕", BackgroundColor3 = CARD })
close.Activated:Connect(function()
	window.Visible = false
end)

text(window, { Position = UDim2.fromOffset(20, 52), Size = UDim2.fromOffset(220, 22), TextSize = 15, TextColor3 = DIM, Text = "Машина" })
local carList = Instance.new("Frame")
carList.BackgroundTransparency = 1
carList.Position = UDim2.fromOffset(20, 78)
carList.Size = UDim2.fromOffset(220, 340)
carList.Parent = window
local carLayout = Instance.new("UIListLayout")
carLayout.Padding = UDim.new(0, 8)
carLayout.Parent = carList

text(window, { Position = UDim2.fromOffset(262, 52), Size = UDim2.fromOffset(420, 22), TextSize = 15, TextColor3 = DIM, Text = "Снаряжение с собой (тратится, бесплатно по 1 в каждой миссии)" })
local upList = Instance.new("Frame")
upList.BackgroundTransparency = 1
upList.Position = UDim2.fromOffset(262, 78)
upList.Size = UDim2.fromOffset(440, 350)
upList.Parent = window
local upLayout = Instance.new("UIListLayout")
upLayout.Padding = UDim.new(0, 6)
upLayout.Parent = upList

local function owned(): { [string]: boolean }
	local set = {}
	local csv = player:GetAttribute("OwnedCars")
	if typeof(csv) == "string" then
		for id in string.gmatch(csv, "[^,]+") do
			set[id] = true
		end
	end
	return set
end

local function toolStock(): { [string]: number }
	local raw = player:GetAttribute("ToolStock")
	if typeof(raw) == "string" then
		local ok, t = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and typeof(t) == "table" then
			return t
		end
	end
	return {}
end

local function refreshWindow()
	for _, c in carList:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for _, c in upList:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local have = owned()
	local selected = player:GetAttribute("SelectedCar")
	for i, id in VehiclesConfig.order do
		local cls = VehiclesConfig.classes[id]
		local isOwned = have[id] == true
		local b = button(carList, {
			Size = UDim2.new(1, 0, 0, 58),
			Text = "",
			LayoutOrder = i,
			BackgroundColor3 = if selected == id then ACCENT elseif isOwned then CARD else Color3.fromRGB(34, 36, 40),
		})
		text(b, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 24), TextSize = 16, Text = cls.displayName })
		text(b, {
			Position = UDim2.fromOffset(12, 30),
			Size = UDim2.new(1, -24, 0, 20),
			TextSize = 13,
			TextColor3 = if isOwned then INK else DIM,
			Text = if selected == id then "Выбрана" elseif isOwned then "Нажми, чтобы выбрать" else "Выпадает из кейсов",
		})
		b.Activated:Connect(function()
			garageEvent:FireServer({ action = "select", id = id })
		end)
	end
	local stock = toolStock()
	local coins = tonumber(player:GetAttribute("Coins")) or 0
	for i, id in Tools.order do
		local def = Tools.list[id]
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 46)
		row.BackgroundColor3 = CARD
		row.LayoutOrder = i
		row.Parent = upList
		corner(row, 8)
		text(row, { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(150, 46), TextSize = 16, Text = def.name })
		text(row, { Position = UDim2.fromOffset(160, 0), Size = UDim2.fromOffset(110, 46), TextSize = 14, TextColor3 = GOOD, Text = string.format("в запасе: %d", stock[id] or 0) })
		local buy = button(row, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(140, 32),
			Text = string.format("+1 · %d монет", def.price),
			BackgroundColor3 = if coins >= def.price then ACCENT else Color3.fromRGB(70, 72, 78),
		})
		buy.Activated:Connect(function()
			garageEvent:FireServer({ action = "buyTool", id = id })
		end)
	end
end

-- Машина на подиуме (своя, локальная)
local podiumCar: Model? = nil
local function refreshPodium()
	local lobby = workspace:FindFirstChild("Lobby")
	local zone = lobby and lobby:FindFirstChild("GarageZone")
	local classId = player:GetAttribute("SelectedCar")
	if not zone or not zone:IsA("BasePart") or typeof(classId) ~= "string" then
		return
	end
	local cls = VehiclesConfig.classes[classId]
	if not cls then
		return
	end
	if podiumCar then
		podiumCar:Destroy()
	end
	local base = CFrame.new(zone.Position + Vector3.new(0, zone.Size.Y / 2, 0))
	local car = Builder.build(cls, base)
	for _, d in car:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		elseif d:IsA("Constraint") then
			d:Destroy()
		end
	end
	car.Name = "PodiumCar"
	car.Parent = workspace
	podiumCar = car
end

local angle = 0
RunService.RenderStepped:Connect(function(dt)
	local car = podiumCar
	if car and car.PrimaryPart then
		angle += dt * 0.35
		local lobby = workspace:FindFirstChild("Lobby")
		local zone = lobby and lobby:FindFirstChild("GarageZone")
		if zone and zone:IsA("BasePart") then
			local offset = car.PrimaryPart.CFrame:ToObjectSpace(car:GetPivot())
			local cls = VehiclesConfig.classes[tostring(car:GetAttribute("Class"))]
			local h = (if cls then cls.centerOfMassHeight else 0.6) / 0.28
			car:PivotTo(CFrame.new(zone.Position + Vector3.new(0, zone.Size.Y / 2 + h, 0)) * CFrame.Angles(0, angle, 0) * offset)
		end
	end
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name == "GaragePrompt" then
		refreshWindow()
		window.Visible = true
	end
end)

player.AttributeChanged:Connect(function(name)
	if name == "Coins" then
		refreshWallet()
	end
	if window.Visible and (name == "Coins" or name == "ToolStock" or name == "OwnedCars" or name == "SelectedCar") then
		refreshWindow()
	end
	if name == "SelectedCar" then
		refreshPodium()
	end
end)
refreshWallet()
task.delay(2, refreshPodium)
