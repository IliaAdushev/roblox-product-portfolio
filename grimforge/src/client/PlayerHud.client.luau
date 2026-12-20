--!strict
-- Экран игрока в забеге (задача 2.2, Б10): красный край экрана при уроне, полоска HP внизу по центру
-- с числом, экран смерти с фразой, когда умерли все (К1). Временно до полного HUD (2.3).
-- HP считает сервер (PlayerHealth): атрибуты HP, MaxHP, Fallen на Player. Клиент только показывает.
-- Без тряски камеры, без крови, без цифры урона над игроком. Числа: Config.Hud.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then -- Р3: в SafeMode тоже молчим
	return -- Р1: урон и HP только на сервере забега, в лобби ничего нет
end

local hud = Config.Hud
local player = Players.LocalPlayer
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local gui = Instance.new("ScreenGui")
gui.Name = "GrimforgeHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

-- ---------- красный край экрана: 4 полосы по краям, к середине прозрачные ----------
local H = hud.Hurt
local hurtFrame = Instance.new("Frame")
hurtFrame.Name = "Hurt"
hurtFrame.BackgroundTransparency = 1
hurtFrame.Size = UDim2.fromScale(1, 1)
hurtFrame.Visible = false
hurtFrame.Parent = gui

local gradients: { UIGradient } = {}
-- размер, место, поворот градиента (0 у края экрана, 1 к середине)
for _, e in {
	{ UDim2.fromScale(1, H.Depth), UDim2.fromScale(0, 0), 90 }, -- верх
	{ UDim2.fromScale(1, H.Depth), UDim2.fromScale(0, 1 - H.Depth), -90 }, -- низ
	{ UDim2.fromScale(H.Depth, 1), UDim2.fromScale(0, 0), 0 }, -- лево
	{ UDim2.fromScale(H.Depth, 1), UDim2.fromScale(1 - H.Depth, 0), 180 }, -- право
} do
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = rgb(H.Color)
	f.Size = e[1]
	f.Position = e[2]
	local g = Instance.new("UIGradient")
	g.Rotation = e[3]
	g.Parent = f
	f.Parent = hurtFrame
	table.insert(gradients, g)
end

local function edgeFade(alpha: number): NumberSequence
	-- alpha 0: край как в Config, 1: совсем прозрачно
	local edge = H.Transparency + (1 - H.Transparency) * alpha
	return NumberSequence.new(math.min(edge, 1), 1)
end

-- ---------- полоска HP ----------
local B = hud.HpBar
local bar = Instance.new("Frame")
bar.Name = "HpBar"
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -B.Bottom)
bar.Size = UDim2.fromOffset(B.Width, B.Height)
bar.BackgroundColor3 = rgb(B.Back)
bar.BackgroundTransparency = B.BackTransparency
bar.BorderSizePixel = 0
bar.Parent = gui
local stroke = Instance.new("UIStroke")
stroke.Color = rgb(B.Stroke)
stroke.Thickness = B.StrokeThickness
stroke.Parent = bar
local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.BackgroundColor3 = rgb(B.Fill)
fill.BorderSizePixel = 0
fill.Size = UDim2.fromScale(1, 1)
fill.Parent = bar
local label = Instance.new("TextLabel")
label.Name = "Text"
label.BackgroundTransparency = 1
label.Size = UDim2.fromScale(1, 1)
label.FontFace = UiKit.RunFont()
label.TextSize = B.TextSize
label.TextColor3 = rgb(B.TextColor)
label.TextStrokeTransparency = 0.5
label.ZIndex = 2
label.Parent = bar

-- ---------- экран смерти: умерли все (К1) ----------
local F = Config.Death.Screen
local fallen = Instance.new("Frame")
fallen.Name = "Fallen"
fallen.Size = UDim2.fromScale(1, 1)
fallen.BackgroundColor3 = rgb(F.Color)
fallen.BorderSizePixel = 0
fallen.Visible = false
fallen.ZIndex = 5
fallen.Parent = gui
local fallenText = Instance.new("TextLabel")
fallenText.BackgroundTransparency = 1
fallenText.Size = UDim2.fromScale(1, 1)
fallenText.FontFace = UiKit.RunFont(true)
fallenText.Text = ""
fallenText.TextSize = F.TextSize
fallenText.TextColor3 = rgb(F.TextColor)
fallenText.ZIndex = 6
fallenText.Parent = fallen

gui.Parent = player:WaitForChild("PlayerGui")

-- ---------- связь с атрибутами ----------
local lastHp: number? = nil
local hurtAt = -math.huge
local fallenAt = -math.huge
local function overChanged()
	if ReplicatedStorage:GetAttribute("RunOver") then
		fallenAt = os.clock()
		fallenText.Text = tostring(ReplicatedStorage:GetAttribute("DeathPhrase") or "")
	end
end
ReplicatedStorage:GetAttributeChangedSignal("RunOver"):Connect(overChanged)

local function refresh()
	local hp = player:GetAttribute("HP")
	local max = player:GetAttribute("MaxHP")
	if typeof(hp) ~= "number" or typeof(max) ~= "number" or max <= 0 then
		bar.Visible = false
		return
	end
	bar.Visible = true
	fill.Size = UDim2.fromScale(math.clamp(hp / max, 0, 1), 1)
	label.Text = string.format("%d / %d", math.ceil(hp), max)
	if lastHp and hp < lastHp then
		hurtAt = os.clock()
	end
	lastHp = hp
end

player:GetAttributeChangedSignal("HP"):Connect(refresh)
player:GetAttributeChangedSignal("MaxHP"):Connect(refresh)
refresh()

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	local t = (now - hurtAt) / H.Time
	if t < 1 then
		hurtFrame.Visible = true
		local seq = edgeFade(t)
		for _, g in gradients do
			g.Transparency = seq
		end
	elseif hurtFrame.Visible then
		hurtFrame.Visible = false
	end
	local down = ReplicatedStorage:GetAttribute("RunOver") == true
	fallen.Visible = down
	if down then
		local k = math.clamp((now - fallenAt) / F.FadeIn, 0, 1)
		fallen.BackgroundTransparency = 1 - (1 - F.Transparency) * k
		fallenText.TextTransparency = 1 - k
	end
end)
