--!strict
-- Кнопка «Возродиться за 29 R$» (задача Мт2, Б44). Только на сервере забега, только когда игрок лежит.
--  * Лежат все (сервер поставил ReplicatedStorage.ReviveUntil): большая кнопка по центру с таймером секунд (Config.Donate.ReviveWindow).
--  * Кто-то из команды жив: маленькая кнопка внизу экрана, можно нажать в любой момент, пока лежишь.
-- Кнопки нет, если возрождения за забег кончились (Config.Donate.ReviveMax) или товар не создан (id 0 на сервере ответит отказом).
-- Нажатие это просьба серверу (DonateRemotes.Request "Revive"); окно покупки и выдачу делает сервер.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return
end
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local DN = Config.Donate
local DU = DN.Ui
local U = Config.LevelUi
local rgb = UiKit.Rgb
local player = Players.LocalPlayer
local request = ReplicatedStorage:WaitForChild(DN.Remotes):WaitForChild("Request") :: RemoteEvent
local result = ReplicatedStorage:WaitForChild(DN.Remotes):WaitForChild("Result") :: RemoteEvent

local gui = Instance.new("ScreenGui")
gui.Name = "GrimforgeRevive"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 30 -- над тёмным экраном смерти
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local function makeButton(name: string, w: number, h: number, textSize: number): (TextButton, UIScale)
	local b = Instance.new("TextButton")
	b.Name = name
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Size = UDim2.fromOffset(w, h)
	b.AutoButtonColor = true
	b.BackgroundColor3 = rgb(DU.Back)
	b.BorderSizePixel = 0
	b.FontFace = UiKit.RunFont(true)
	b.TextSize = textSize
	b.TextColor3 = rgb(U.Text)
	b.Visible = false
	b.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = b
	local s = Instance.new("UIStroke")
	s.Color = rgb(U.Accent)
	s.Thickness = 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = b
	local sc = Instance.new("UIScale")
	sc.Parent = b
	return b, sc
end

local big, bigScale = makeButton("Big", DU.BigWidth, DU.BigHeight, DU.TextSize)
big.Position = UDim2.fromScale(0.5, DU.BigTop)
big.Text = string.format(DN.Texts.Revive, DN.Prices.Revive)
local timer = Instance.new("TextLabel")
timer.Name = "Timer"
timer.BackgroundTransparency = 1
timer.AnchorPoint = Vector2.new(0.5, 0)
timer.Position = UDim2.new(0.5, 0, 1, 6)
timer.Size = UDim2.fromOffset(DU.BigWidth, DU.TimerSize + 6)
timer.FontFace = UiKit.RunFont(true)
timer.TextSize = DU.TimerSize
timer.TextColor3 = rgb(U.Text)
timer.Parent = big

local small, smallScale = makeButton("Small", DU.SmallWidth, DU.SmallHeight, DU.SmallTextSize)
small.AnchorPoint = Vector2.new(0.5, 1)
small.Position = UDim2.new(0.5, 0, 1, -DU.SmallBottom)
small.Text = string.format(DN.Texts.ReviveShort, DN.Prices.Revive)

local function ask()
	request:FireServer("Revive")
end
big.Activated:Connect(ask)
small.Activated:Connect(ask)

-- отказ сервера (товар не создан, лимит): кнопка коротко мигает красным
result.OnClientEvent:Connect(function(kind: string, _what: string, ok: boolean)
	if kind == "Revive" and not ok then
		for _, b in { big, small } do
			b.BackgroundColor3 = rgb({ 200, 60, 50 })
			task.delay(0.4, function()
				b.BackgroundColor3 = rgb(DU.Back)
			end)
		end
	end
end)

local function layout()
	local vp = workspace.CurrentCamera.ViewportSize
	bigScale.Scale = math.clamp((vp.X - 24) / DU.BigWidth, 0.5, 1)
	smallScale.Scale = math.clamp((vp.X - 24) / DU.SmallWidth, 0.5, 1)
end
layout()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)

RunService.RenderStepped:Connect(function()
	local fallen = player:GetAttribute("Fallen") == true
	local used = ReplicatedStorage:GetAttribute(DN.Attr.Used)
	local left = DN.ReviveMax - (if typeof(used) == "number" then used else 0)
	local show = fallen and left > 0
	local untilT = ReplicatedStorage:GetAttribute(DN.Attr.Until)
	local remain = if typeof(untilT) == "number" and untilT > 0 then untilT - workspace:GetServerTimeNow() else -1
	local pending = player:GetAttribute(DN.Attr.Pending) == true
	-- большая кнопка: лежат все; пока идёт время или открыто окно покупки
	local isBig = show and typeof(untilT) == "number" and untilT > 0 and (remain > 0 or pending)
	big.Visible = isBig
	small.Visible = show and not isBig
	if isBig then
		timer.Text = if remain > 0 then string.format(DN.Texts.Seconds, math.ceil(remain)) else ""
	end
end)

gui.Parent = player:WaitForChild("PlayerGui")
