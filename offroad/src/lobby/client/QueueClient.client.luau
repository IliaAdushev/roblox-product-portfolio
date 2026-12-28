--!strict
-- Кружок на клиенте: плашка "ты в группе" с отсчётом и тиканьем, окно хозяина (места 1-4,
-- "только друзья", "Поехали сейчас"), экран загрузки перед телепортом.

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local LoadingScreen = require(script.Parent.Parent:WaitForChild("Common"):WaitForChild("LoadingScreen"))

local player = Players.LocalPlayer
local hostEvent = Net.event("QueueHost")

local INK = Color3.fromRGB(245, 240, 228)
local BG = Color3.fromRGB(28, 30, 34)
local ACCENT = Color3.fromRGB(255, 200, 80)

local gui = Instance.new("ScreenGui")
gui.Name = "QueueHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function round(o: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = o
end

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.new(0.5, 0, 1, -24)
panel.Size = UDim2.fromOffset(420, 64)
panel.BackgroundColor3 = BG
panel.BackgroundTransparency = 0.15
panel.Visible = false
panel.Parent = gui
round(panel, 12)

local status = Instance.new("TextLabel")
status.BackgroundTransparency = 1
status.Position = UDim2.fromOffset(14, 6)
status.Size = UDim2.new(1, -28, 0, 28)
status.Font = Enum.Font.GothamBold
status.TextSize = 20
status.TextColor3 = INK
status.Parent = panel

local hint = Instance.new("TextLabel")
hint.BackgroundTransparency = 1
hint.Position = UDim2.fromOffset(14, 34)
hint.Size = UDim2.new(1, -28, 0, 22)
hint.Font = Enum.Font.Gotham
hint.TextSize = 14
hint.TextColor3 = Color3.fromRGB(190, 186, 176)
hint.Text = "Выйди из круга, чтобы покинуть группу"
hint.Parent = panel

-- окно хозяина (над плашкой)
local host = Instance.new("Frame")
host.AnchorPoint = Vector2.new(0.5, 1)
host.Position = UDim2.new(0.5, 0, 1, -96)
host.Size = UDim2.fromOffset(420, 104)
host.BackgroundColor3 = BG
host.BackgroundTransparency = 0.1
host.Visible = false
host.Parent = gui
round(host, 12)

local hostTitle = status:Clone()
hostTitle.TextSize = 15
hostTitle.Text = "Ты хозяин группы"
hostTitle.Parent = host

local function button(text: string, x: number, y: number, w: number): TextButton
	local b = Instance.new("TextButton")
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, 32)
	b.BackgroundColor3 = Color3.fromRGB(60, 62, 70)
	b.TextColor3 = INK
	b.Font = Enum.Font.GothamBold
	b.TextSize = 15
	b.Text = text
	b.Parent = host
	round(b, 8)
	return b
end

local seatLabel = hint:Clone()
seatLabel.Position = UDim2.fromOffset(14, 34)
seatLabel.Size = UDim2.fromOffset(60, 32)
seatLabel.Text = "Мест:"
seatLabel.TextXAlignment = Enum.TextXAlignment.Left
seatLabel.Parent = host
local seats: { TextButton } = {}
for n = 1, 4 do
	local b = button(tostring(n), 70 + (n - 1) * 40, 34, 34)
	b.Activated:Connect(function()
		hostEvent:FireServer({ action = "capacity", value = n })
	end)
	seats[n] = b
end
local friends = button("Только друзья: выкл", 236, 34, 170)
friends.Activated:Connect(function()
	hostEvent:FireServer({ action = "friends", value = not player:GetAttribute("QueueFriends") })
end)
local go = button("Поехали сейчас", 14, 68, 392)
go.BackgroundColor3 = ACCENT
go.TextColor3 = BG
go.Activated:Connect(function()
	hostEvent:FireServer({ action = "go" })
end)

local loading: ScreenGui? = nil
local lastTick: number? = nil

local function tick(n: number)
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	s.Volume = if n <= 5 then 0.5 else 0.2
	s.PlaybackSpeed = if n <= 3 then 1.4 else 1
	s.Parent = gui
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
end

local function refresh()
	local padName = player:GetAttribute("QueuePad")
	local state = player:GetAttribute("QueueState")
	if state == "launching" then
		panel.Visible = false
		host.Visible = false
		if not loading then
			local screen = LoadingScreen.create("Mountain Car Climb", "Едем к горе...")
			TeleportService:SetTeleportGui(screen)
			screen.Parent = player:WaitForChild("PlayerGui")
			loading = screen
		end
		return
	end
	if loading then
		loading:Destroy()
		loading = nil
	end
	if typeof(padName) ~= "string" then
		panel.Visible = false
		host.Visible = false
		lastTick = nil
		return
	end
	local count = player:GetAttribute("QueueCount")
	local cap = player:GetAttribute("QueueCapacity")
	local cd = player:GetAttribute("QueueCountdown")
	status.Text = string.format("Группа %s/%s%s", tostring(count or 1), tostring(cap or 4), if typeof(cd) == "number" then " · старт через " .. cd else "")
	panel.Visible = true
	if typeof(cd) == "number" and cd ~= lastTick then
		lastTick = cd
		tick(cd)
	end
	local isHost = player:GetAttribute("QueueHost") == true
	host.Visible = isHost
	if isHost then
		for n, b in seats do
			b.BackgroundColor3 = if n == cap then ACCENT else Color3.fromRGB(60, 62, 70)
			b.TextColor3 = if n == cap then BG else INK
		end
		local fo = player:GetAttribute("QueueFriends") == true
		friends.Text = "Только друзья: " .. (if fo then "вкл" else "выкл")
		friends.BackgroundColor3 = if fo then ACCENT else Color3.fromRGB(60, 62, 70)
		friends.TextColor3 = if fo then BG else INK
	end
end

player.AttributeChanged:Connect(function(name)
	if string.sub(name, 1, 5) == "Queue" then
		refresh()
	end
end)
refresh()
