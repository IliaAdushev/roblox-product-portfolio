--!strict
-- Окно кейсов (launch-plan.md 3): сверху машины с рамками цвета редкости и шансами (видны до
-- покупки), кнопки "500 монет" и "49 R$" (скрыта, где Robux-кейсы запрещены). Лента карточек как
-- в CS: едет, замедляется, тикает на каждой карточке, останавливается на выигрыше (сервер решил
-- заранее), вспышка цвета редкости. Ниже донат: стартер-пак, VIP, набор снаряжения.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Shop = require(Shared.Config.Shop)
local VehiclesConfig = require(Shared.Config.Vehicles)

local player = Players.LocalPlayer

local INK = Color3.fromRGB(245, 240, 228)
local DIM = Color3.fromRGB(170, 166, 158)
local BG = Color3.fromRGB(24, 26, 30)
local ACCENT = Color3.fromRGB(255, 200, 80)

local gui = Instance.new("ScreenGui")
gui.Name = "CaseHud"
gui.ResetOnSpawn = false
gui.DisplayOrder = 20
gui.Parent = player:WaitForChild("PlayerGui")

local function round(o: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = o
end
local function text(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = INK
	l.TextSize = 16
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end
local function button(parent: Instance, label: string, color: Color3, pos: UDim2, size: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = color
	b.TextColor3 = BG
	b.Font = Enum.Font.GothamBold
	b.TextSize = 17
	b.Text = label
	b.Parent = parent
	round(b, 10)
	return b
end

local window = Instance.new("Frame")
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.Size = UDim2.fromOffset(640, 520)
window.BackgroundColor3 = BG
window.BackgroundTransparency = 0.05
window.Visible = false
window.Parent = gui
round(window, 16)
-- уменьшается под маленький экран (телефон, маленькое окно)
local fit = Instance.new("UIScale")
fit.Parent = window
local function refit()
	local vp = workspace.CurrentCamera.ViewportSize
	fit.Scale = math.min(1, (vp.Y - 30) / 520, (vp.X - 20) / 640)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)
refit()

text(window, { Position = UDim2.fromOffset(20, 12), Size = UDim2.new(1, -40, 0, 34), TextSize = 26, Text = "Кейс с машинами", TextXAlignment = Enum.TextXAlignment.Left })
local wallet = text(window, { Position = UDim2.fromOffset(20, 12), Size = UDim2.new(1, -70, 0, 34), TextSize = 18, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Right })
local close = button(window, "X", Color3.fromRGB(70, 72, 78), UDim2.new(1, -44, 0, 12), UDim2.fromOffset(32, 32))
close.TextColor3 = INK
close.Activated:Connect(function()
	window.Visible = false
end)

-- машины и шансы
local odds = Instance.new("Frame")
odds.BackgroundTransparency = 1
odds.Position = UDim2.fromOffset(20, 54)
odds.Size = UDim2.new(1, -40, 0, 96)
odds.Parent = window
for i, o in Shop.case.odds do
	local rarity = VehiclesConfig.rarity[o.car] or "common"
	local cls = VehiclesConfig.classes[o.car]
	local card = Instance.new("Frame")
	card.Position = UDim2.new((i - 1) / #Shop.case.odds, 4, 0, 0)
	card.Size = UDim2.new(1 / #Shop.case.odds, -8, 1, 0)
	card.BackgroundColor3 = Color3.fromRGB(40, 42, 48)
	card.Parent = odds
	round(card, 10)
	local stroke = Instance.new("UIStroke")
	stroke.Color = VehiclesConfig.rarityColor[rarity]
	stroke.Thickness = 2
	stroke.Parent = card
	local swatch = Instance.new("Frame")
	swatch.Position = UDim2.fromOffset(10, 10)
	swatch.Size = UDim2.new(1, -20, 0, 30)
	swatch.BackgroundColor3 = if cls then cls.color else Color3.new(0.5, 0.5, 0.5)
	swatch.Parent = card
	round(swatch, 6)
	text(card, { Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 22), Text = if cls then cls.displayName else o.car })
	text(card, { Position = UDim2.fromOffset(0, 66), Size = UDim2.new(1, 0, 0, 20), TextSize = 14, TextColor3 = VehiclesConfig.rarityColor[rarity], Text = string.format("%s · %g%%", VehiclesConfig.rarityName[rarity] or rarity, o.chance * 100) })
end

-- лента
local strip = Instance.new("Frame")
strip.Position = UDim2.fromOffset(20, 160)
strip.Size = UDim2.new(1, -40, 0, 110)
strip.BackgroundColor3 = Color3.fromRGB(14, 15, 18)
strip.ClipsDescendants = true
strip.Parent = window
round(strip, 10)
local reel = Instance.new("Frame")
reel.BackgroundTransparency = 1
reel.Size = UDim2.fromOffset(0, 110)
reel.Parent = strip
local pointer = Instance.new("Frame")
pointer.AnchorPoint = Vector2.new(0.5, 0)
pointer.Position = UDim2.fromScale(0.5, 0)
pointer.Size = UDim2.new(0, 4, 1, 0)
pointer.BackgroundColor3 = ACCENT
pointer.ZIndex = 5
pointer.Parent = strip
local flash = Instance.new("Frame")
flash.Size = UDim2.fromScale(1, 1)
flash.BackgroundTransparency = 1
flash.ZIndex = 6
flash.Parent = strip

local resultLabel = text(window, { Position = UDim2.fromOffset(20, 276), Size = UDim2.new(1, -40, 0, 30), TextSize = 22, Text = "Шансы видны заранее. Повтор = +" .. Shop.case.duplicateCoins .. " монет" })

local payCoins = button(window, "Открыть за " .. Shop.case.coins .. " монет", ACCENT, UDim2.fromOffset(20, 314), UDim2.new(0.5, -26, 0, 46))
local payRobux = button(window, "Открыть за " .. Shop.case.robux .. " R$", Color3.fromRGB(110, 200, 140), UDim2.new(0.5, 6, 0, 314), UDim2.new(0.5, -26, 0, 46))

-- донат
text(window, { Position = UDim2.fromOffset(20, 372), Size = UDim2.new(1, -40, 0, 24), TextSize = 17, TextColor3 = DIM, Text = "Наборы", TextXAlignment = Enum.TextXAlignment.Left })
local packs = {
	{ item = "starter", title = "Стартер-пак", desc = "Ranger + снаряжение", price = Shop.starterPack.robux },
	{ item = "vip", title = "VIP", desc = "+15% монет за заезды", price = Shop.vip.robux },
	{ item = "bundle", title = "Снаряжение", desc = "5 досок, 3 якоря, 2 ремонта", price = Shop.toolBundle.robux },
}
for i, pk in packs do
	local card = Instance.new("TextButton")
	card.AutoButtonColor = true
	card.Text = ""
	card.Position = UDim2.new((i - 1) / 3, if i == 1 then 20 else 6, 0, 400)
	card.Size = UDim2.new(1 / 3, -18, 0, 100)
	card.BackgroundColor3 = Color3.fromRGB(40, 42, 48)
	card.Parent = window
	round(card, 10)
	text(card, { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 24), TextSize = 18, Text = pk.title })
	text(card, { Position = UDim2.fromOffset(6, 34), Size = UDim2.new(1, -12, 0, 34), TextSize = 13, TextColor3 = DIM, TextWrapped = true, Text = pk.desc })
	text(card, { Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, 0, 0, 22), TextSize = 17, TextColor3 = Color3.fromRGB(110, 200, 140), Text = pk.price .. " R$" })
	card.Activated:Connect(function()
		Net.event("ShopBuyPass"):FireServer({ item = pk.item })
	end)
end

local spinning = false
local function refresh()
	local c = player:GetAttribute("Coins")
	wallet.Text = tostring(if typeof(c) == "number" then c else 0) .. " монет"
	payRobux.Visible = player:GetAttribute("RobuxCasesHidden") ~= true
	payCoins.Active = not spinning
	payCoins.BackgroundTransparency = if spinning then 0.5 else 0
end
player:GetAttributeChangedSignal("Coins"):Connect(refresh)
player:GetAttributeChangedSignal("RobuxCasesHidden"):Connect(refresh)

payCoins.Activated:Connect(function()
	if not spinning then
		Net.event("CaseOpen"):FireServer({ pay = "coins" })
	end
end)
payRobux.Activated:Connect(function()
	if not spinning then
		Net.event("CaseOpen"):FireServer({ pay = "robux" })
	end
end)

local CARD_W = 120
local WIN_INDEX = 38
local function card(parent: Instance, car: string, x: number): Frame
	local rarity = VehiclesConfig.rarity[car] or "common"
	local cls = VehiclesConfig.classes[car]
	local f = Instance.new("Frame")
	f.Position = UDim2.fromOffset(x, 8)
	f.Size = UDim2.fromOffset(CARD_W - 8, 94)
	f.BackgroundColor3 = Color3.fromRGB(40, 42, 48)
	f.Parent = parent
	round(f, 8)
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.fromScale(0, 1)
	bar.Size = UDim2.new(1, 0, 0, 6)
	bar.BackgroundColor3 = VehiclesConfig.rarityColor[rarity]
	bar.Parent = f
	local swatch = Instance.new("Frame")
	swatch.Position = UDim2.fromOffset(8, 8)
	swatch.Size = UDim2.new(1, -16, 0, 44)
	swatch.BackgroundColor3 = if cls then cls.color else Color3.new(0.5, 0.5, 0.5)
	swatch.Parent = f
	round(swatch, 6)
	text(f, { Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 0, 24), Text = if cls then cls.displayName else car })
	return f
end

local function tickSound(pitch: number)
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	s.Volume = 0.3
	s.PlaybackSpeed = pitch
	s.Parent = gui
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
end

local function randomCar(): string
	local r = math.random()
	for _, o in Shop.case.odds do
		r -= o.chance
		if r <= 0 then
			return o.car
		end
	end
	return Shop.case.odds[1].car
end

Net.event("CaseResult").OnClientEvent:Connect(function(result: any)
	if typeof(result) ~= "table" or typeof(result.car) ~= "string" then
		return
	end
	window.Visible = true
	spinning = true
	refresh()
	resultLabel.Text = "Крутим..."
	for _, c in reel:GetChildren() do
		c:Destroy()
	end
	for i = 1, WIN_INDEX + 6 do
		card(reel, if i == WIN_INDEX then result.car else randomCar(), (i - 1) * CARD_W)
	end
	-- конечная позиция: центр выигрышной карточки под указателем, с небольшим "дразнящим" сдвигом
	local width = strip.AbsoluteSize.X
	local tease = (math.random() - 0.5) * (CARD_W - 30)
	local finalX = -((WIN_INDEX - 1) * CARD_W + CARD_W / 2 - width / 2 + tease)
	reel.Position = UDim2.fromOffset(0, 0)
	local duration = 5
	local start = os.clock()
	local lastCard = -1
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - start) / duration, 0, 1)
		local eased = 1 - (1 - t) ^ 4 -- быстро, потом медленно
		local x = finalX * eased
		reel.Position = UDim2.fromOffset(x, 0)
		local idx = math.floor((-x + width / 2) / CARD_W)
		if idx ~= lastCard then
			lastCard = idx
			tickSound(1 + 0.3 * (1 - t))
		end
		if t >= 1 then
			conn:Disconnect()
			spinning = false
			local rarity = VehiclesConfig.rarity[result.car] or "common"
			local color = VehiclesConfig.rarityColor[rarity]
			flash.BackgroundColor3 = color
			flash.BackgroundTransparency = 0.2
			TweenService:Create(flash, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()
			tickSound(if rarity == "legendary" then 0.6 else 1.8)
			local cls = VehiclesConfig.classes[result.car]
			local name = if cls then cls.displayName else result.car
			resultLabel.TextColor3 = color
			resultLabel.Text = if result.duplicate
				then string.format("%s уже есть: повтор, +%d монет", name, tonumber(result.coins) or 0)
				else string.format("Выпала %s машина: %s! Выбери её в гараже", VehiclesConfig.rarityName[rarity] or "", name)
			refresh()
		end
	end)
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name == "CasePrompt" then
		resultLabel.TextColor3 = INK
		refresh()
		window.Visible = true
	end
end)
refresh()
