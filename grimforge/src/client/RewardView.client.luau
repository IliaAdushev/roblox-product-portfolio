--!strict
-- Награды за время в игре (задача Мт1, Б46). Работает и в лобби, и в забеге.
--  * Сервер (PlayerData) сам начисляет монеты за порог времени и шлёт Reward (монеты, минуты): сверху экрана на пару секунд
--    маленькое сообщение «+50 монет: 5 минут в игре» в стиле игры (тёмная панель, монета, шрифт экрана прокачки).
--  * Только лобби: у кнопки магазина маленький значок «+50 · 4:32»: сколько монет и сколько осталось до следующей награды.
-- Данные для значка: атрибуты игрока Config.Session.Attr (секунд до следующей награды, монеты; -1 = все получены).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.IsSafe() then
	return
end
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local SE = Config.Session
local SU = SE.Ui
local U = Config.LevelUi
local rgb = UiKit.Rgb
local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild(SE.Remotes):WaitForChild("Reward") :: RemoteEvent

local gui = Instance.new("ScreenGui")
gui.Name = "GrimforgeReward"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 20
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local function label(name: string, size: number, color: { number }, parent: Instance): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.FontFace = UiKit.RunFont(true)
	t.TextSize = size
	t.TextColor3 = rgb(color)
	t.Parent = parent
	return t
end

-- ---------- сообщение о награде ----------
local toast = Instance.new("Frame")
toast.Name = "Toast"
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Position = UDim2.fromScale(0.5, SU.Top)
toast.Size = UDim2.fromOffset(SU.Width, SU.Height)
toast.BackgroundColor3 = rgb(U.Panel)
toast.BackgroundTransparency = 1
toast.BorderSizePixel = 0
toast.Visible = false
toast.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = toast
local stroke = Instance.new("UIStroke")
stroke.Color = rgb(U.Accent)
stroke.Thickness = 1
stroke.Transparency = 1
stroke.Parent = toast
local scale = Instance.new("UIScale")
scale.Parent = toast
local iconHolder = Instance.new("Frame")
iconHolder.BackgroundTransparency = 1
iconHolder.Size = UDim2.fromOffset(SU.Icon, SU.Icon)
iconHolder.Position = UDim2.fromOffset(14, (SU.Height - SU.Icon) / 2)
iconHolder.Parent = toast
UiKit.Medallion("coins", SU.Icon, iconHolder, 3)
local msg = label("Text", SU.TextSize, U.Text, toast)
msg.TextXAlignment = Enum.TextXAlignment.Left
msg.Size = UDim2.new(1, -(SU.Icon + 40), 1, 0)
msg.Position = UDim2.fromOffset(SU.Icon + 28, 0)
msg.TextScaled = true
local lim = Instance.new("UITextSizeConstraint")
lim.MaxTextSize = SU.TextSize
lim.MinTextSize = 10
lim.Parent = msg

local shownAt = 0
local function setAlpha(a: number) -- 0 видно, 1 нет
	toast.BackgroundTransparency = U.PanelTransparency + (1 - U.PanelTransparency) * a
	stroke.Transparency = a
	msg.TextTransparency = a
	for _, d in iconHolder:GetDescendants() do
		if d:IsA("Frame") then
			d.BackgroundTransparency = math.max(d.BackgroundTransparency, a)
		end
	end
end

local function layoutToast()
	local vp = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.clamp((vp.X - 24) / SU.Width, 0.5, 1)
end
layoutToast()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layoutToast)

remote.OnClientEvent:Connect(function(coins: number, minutes: number)
	shownAt = os.clock()
	local mine = shownAt
	msg.Text = string.format(SE.Texts.Message, coins, minutes)
	toast.Visible = true
	setAlpha(1)
	local t = {}
	for _, d in iconHolder:GetDescendants() do
		if d:IsA("Frame") then
			t[d] = d.BackgroundTransparency
		end
	end
	-- появиться, подержать Show секунд, погаснуть
	TweenService:Create(toast, TweenInfo.new(SU.Fade), { BackgroundTransparency = U.PanelTransparency }):Play()
	TweenService:Create(stroke, TweenInfo.new(SU.Fade), { Transparency = 0 }):Play()
	TweenService:Create(msg, TweenInfo.new(SU.Fade), { TextTransparency = 0 }):Play()
	for d, v in t do
		d.BackgroundTransparency = 1
		TweenService:Create(d, TweenInfo.new(SU.Fade), { BackgroundTransparency = v }):Play()
	end
	task.delay(SU.Show, function()
		if shownAt ~= mine then
			return
		end
		TweenService:Create(toast, TweenInfo.new(SU.Fade), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(stroke, TweenInfo.new(SU.Fade), { Transparency = 1 }):Play()
		TweenService:Create(msg, TweenInfo.new(SU.Fade), { TextTransparency = 1 }):Play()
		for d in t do
			TweenService:Create(d, TweenInfo.new(SU.Fade), { BackgroundTransparency = 1 }):Play()
		end
		task.delay(SU.Fade, function()
			if shownAt == mine then
				toast.Visible = false
			end
		end)
	end)
end)

-- ---------- значок у кнопки магазина (лобби) ----------
if ServerMode.Get() == "Lobby" then
	local S = Config.Shop
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.BackgroundTransparency = 1
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.new(1, -S.Ui.ToggleRight, S.Ui.ToggleY, S.Ui.Toggle / 2 + SU.BadgeGap)
	badge.Size = UDim2.fromOffset(S.Ui.Toggle + 24, SU.BadgeSize + 6)
	badge.Visible = false
	badge.Parent = gui
	local coin = Instance.new("Frame")
	coin.BackgroundTransparency = 1
	coin.Size = UDim2.fromOffset(SU.BadgeSize, SU.BadgeSize)
	coin.Position = UDim2.new(0, 0, 0.5, -SU.BadgeSize / 2)
	coin.Parent = badge
	UiKit.Medallion("coins", SU.BadgeSize, coin, 3)
	local txt = label("Left", SU.BadgeSize - 2, U.Text, badge)
	txt.TextXAlignment = Enum.TextXAlignment.Right
	txt.Size = UDim2.new(1, -SU.BadgeSize - 4, 1, 0)
	txt.Position = UDim2.fromOffset(SU.BadgeSize + 4, 0)

	local function refresh()
		local left = player:GetAttribute(SE.Attr.Left)
		local nextCoins = player:GetAttribute(SE.Attr.Next)
		if typeof(left) ~= "number" or left < 0 then
			badge.Visible = false
			return
		end
		badge.Visible = true
		local sec = math.ceil(left)
		txt.Text = string.format("+%d · %d:%02d", if typeof(nextCoins) == "number" then nextCoins else 0, sec // 60, sec % 60)
	end
	player:GetAttributeChangedSignal(SE.Attr.Left):Connect(refresh)
	player:GetAttributeChangedSignal(SE.Attr.Next):Connect(refresh)
	refresh()
end

gui.Parent = player:WaitForChild("PlayerGui")
