--!strict
-- Окно магазина оружия в лобби (задача Мг1, Б52, Б53). Открывается круглой кнопкой с монетой справа на экране
-- и подсказкой «Магазин» у стола ShopTable. Вверху баланс, ниже 6 карточек оружия (Config.Shop.Order):
-- иконка (UiKit.Medallion), название, урон и перезарядка из Config.Weapons, особенность одной строкой, состояние:
-- закрыто (кнопка «500» с монетой, тусклая, если монет мало), своё («Сделать стартовым»), стартовое (отметка, рамка).
-- Вид как у экрана прокачки (Config.LevelUi: шрифт, тёмные панели). Низкий экран (телефон лёжа): окно по ширине,
-- карточки прокручиваются. Данные (монеты, своё, стартовое) читаются из атрибутов игрока, их ставит сервер;
-- клиент только просит купить или сделать стартовым (ShopRemotes), всё проверяет сервер.
-- Мт1: вторая вкладка «Улучшения»: 5 постоянных улучшений по 5 уровней (Config.Upgrades). На карточке иконка, название, пять
-- точек уровня, строка «было → станет», цена и кнопка «Купить». Уровни читаются из атрибута игрока Config.Upgrades.Attr.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local DN = Config.Donate
local DT = DN.Texts
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Lobby" then
	return -- Мг1: в забеге магазина нет
end
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local S = Config.Shop
local SU = S.Ui
local T = S.Texts
local A = S.Attr
local U = Config.LevelUi
local rgb = UiKit.Rgb
local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("ShopRemotes")
local buyRemote = remotes:WaitForChild("Buy") :: RemoteEvent
local startRemote = remotes:WaitForChild("SetStart") :: RemoteEvent
local resultRemote = remotes:WaitForChild("Result") :: RemoteEvent
local upgradeRemote = remotes:WaitForChild("BuyUpgrade") :: RemoteEvent
local donateRemotes = ReplicatedStorage:WaitForChild(DN.Remotes)
local robuxRemote = donateRemotes:WaitForChild("Request") :: RemoteEvent
local robuxResult = donateRemotes:WaitForChild("Result") :: RemoteEvent
local UPG = Config.Upgrades
local UT = UPG.Texts

local gui = Instance.new("ScreenGui")
gui.Name = "GrimforgeShop"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 8
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local function text(name: string, size: number, color: { number }, parent: Instance): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.FontFace = UiKit.RunFont()
	t.TextSize = size
	t.TextColor3 = rgb(color)
	t.Parent = parent
	return t
end

-- Мт2: кнопка за Robux с ценой («39 R$», под ценой мелкая подпись); тот же вид, что кнопки магазина
local function robuxButton(parent: Instance, x: number, y: number, w: number, h: number, price: number, sub: string?): TextButton
	local b = Instance.new("TextButton")
	b.Name = "Robux"
	b.AutoButtonColor = true
	b.Size = UDim2.fromOffset(w, h)
	b.Position = UDim2.fromOffset(x, y)
	b.BackgroundColor3 = rgb(DN.Ui.Robux)
	b.BorderSizePixel = 0
	b.RichText = true
	b.FontFace = UiKit.RunFont(true)
	b.TextSize = SU.ButtonTextSize - 2
	b.TextColor3 = rgb(U.Text)
	local label = string.format(DT.Price, price)
	b.Text = if sub then label .. '\n<font size="13">' .. sub .. "</font>" else label
	b.ZIndex = 6
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = b
	local st = Instance.new("UIStroke")
	st.Color = rgb({ 90, 200, 130 })
	st.Thickness = 1
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = b
	b.Parent = parent
	return b
end

local function panelLook(f: GuiObject, stroke: { number }?, thickness: number?): UIStroke?
	f.BackgroundColor3 = rgb(U.Panel)
	f.BackgroundTransparency = U.PanelTransparency
	f.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = f
	if stroke then
		local s = Instance.new("UIStroke")
		s.Name = "Stroke"
		s.Color = rgb(stroke)
		s.Thickness = thickness or 1
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = f
		return s
	end
	return nil
end

-- ---------- кнопка магазина справа ----------
local toggle = Instance.new("TextButton")
toggle.Name = "ShopButton"
toggle.Text = ""
toggle.AutoButtonColor = false
toggle.BackgroundTransparency = 1
toggle.AnchorPoint = Vector2.new(1, 0.5)
toggle.Size = UDim2.fromOffset(SU.Toggle, SU.Toggle)
toggle.Position = UDim2.new(1, -SU.ToggleRight, SU.ToggleY, 0)
toggle.Parent = gui
UiKit.Medallion("coins", SU.Toggle, toggle, 2)

-- ---------- окно ----------
local cols = SU.Columns
local rows = math.ceil(#S.Order / cols)
local pad = 24
local headerH = 80
local gridW = cols * SU.CardWidth + (cols - 1) * SU.Gap
local gridH = rows * SU.CardHeight + (rows - 1) * SU.Gap
local W = gridW + 2 * pad
local H = headerH + gridH + pad

local win = Instance.new("Frame")
win.Name = "Window"
win.AnchorPoint = Vector2.new(0.5, 0.5)
win.Position = UDim2.fromScale(0.5, 0.5)
win.Size = UDim2.fromOffset(W, H)
win.Visible = false
win.Active = true
panelLook(win, U.TextDim, 1)
win.BackgroundTransparency = 0.05
win.ZIndex = 3
win.Parent = gui
local scale = Instance.new("UIScale")
scale.Parent = win

local title = text("Title", SU.TitleSize, U.Accent, win)
title.FontFace = UiKit.RunFont(true)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Size = UDim2.fromOffset(300, headerH)
title.Position = UDim2.fromOffset(pad, 0)
title.Text = T.Title
title.ZIndex = 4
title.Visible = false -- Мт1: вместо заголовка две вкладки

local tabs: { [string]: TextButton } = {}
for i, name in { "Weapons", "Upgrades" } do
	local b = Instance.new("TextButton")
	b.Name = "Tab" .. name
	b.AutoButtonColor = false
	b.Size = UDim2.fromOffset(UPG.Ui.TabWidth, UPG.Ui.TabHeight)
	b.Position = UDim2.fromOffset(pad + (i - 1) * (UPG.Ui.TabWidth + 8), (headerH - UPG.Ui.TabHeight) / 2)
	panelLook(b, U.TextDim, 1)
	b.FontFace = UiKit.RunFont(true)
	b.TextSize = UPG.Ui.TabSize
	b.Text = if name == "Weapons" then UT.TabWeapons else UT.Tab
	b.TextColor3 = rgb(U.Text)
	b.ZIndex = 4
	b.Parent = win
	tabs[name] = b
end

-- баланс: монета и число посередине шапки
local balance = Instance.new("Frame")
balance.Name = "Balance"
balance.BackgroundTransparency = 1
balance.AnchorPoint = Vector2.new(0.5, 0)
balance.Position = UDim2.fromScale(0.5, 0)
balance.Size = UDim2.fromOffset(240, headerH)
balance.ZIndex = 4
balance.Parent = win
local coinHolder = Instance.new("Frame")
coinHolder.BackgroundTransparency = 1
coinHolder.Size = UDim2.fromOffset(44, 44)
coinHolder.Position = UDim2.fromOffset(40, (headerH - 44) / 2)
coinHolder.Parent = balance
UiKit.Medallion("coins", 44, coinHolder, 5)
local coinsLabel = text("Coins", SU.CoinsSize, U.Text, balance)
coinsLabel.FontFace = UiKit.RunFont(true)
coinsLabel.TextXAlignment = Enum.TextXAlignment.Left
coinsLabel.Size = UDim2.fromOffset(150, headerH)
coinsLabel.Position = UDim2.fromOffset(94, 0)
coinsLabel.ZIndex = 5

local close = Instance.new("TextButton")
close.Name = "Close"
close.AnchorPoint = Vector2.new(1, 0.5)
close.Position = UDim2.new(1, -pad + 6, 0, headerH / 2)
close.Size = UDim2.fromOffset(SU.Close, SU.Close)
panelLook(close, U.TextDim, 1)
close.FontFace = UiKit.RunFont(true)
close.TextSize = 28
close.TextColor3 = rgb(U.Text)
close.Text = "X"
close.ZIndex = 4
close.Parent = win

local scroll = Instance.new("ScrollingFrame")
scroll.Name = "Cards"
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.Position = UDim2.fromOffset(pad, headerH)
scroll.Size = UDim2.fromOffset(gridW + 12, gridH)
scroll.CanvasSize = UDim2.fromOffset(gridW, gridH)
scroll.ScrollBarThickness = 8
scroll.ScrollingDirection = Enum.ScrollingDirection.Y
scroll.ZIndex = 4
scroll.Parent = win

-- ---------- карточки ----------
local upScroll = Instance.new("ScrollingFrame")
upScroll.Name = "Upgrades"
upScroll.BackgroundTransparency = 1
upScroll.BorderSizePixel = 0
upScroll.Position = scroll.Position
upScroll.Size = scroll.Size
upScroll.CanvasSize = scroll.CanvasSize
upScroll.ScrollBarThickness = 8
upScroll.ScrollingDirection = Enum.ScrollingDirection.Y
upScroll.ZIndex = 4
upScroll.Visible = false
upScroll.Parent = win

type CardUi = {
	frame: Frame,
	stroke: UIStroke,
	icon: Frame,
	button: TextButton,
	price: Frame,
	mark: TextLabel,
	rPool: TextButton,
	rStart: TextButton,
}
local cards: { [string]: CardUi } = {}
local pending: { [string]: boolean } = {}

local function statLine(id: string): string
	local w = (Config.Weapons :: any)[id]
	if not w then
		return ""
	end
	local dmg = T.Damage .. " " .. UiKit.Num(w.Damage, 1)
	if w.Tick then
		dmg ..= " " .. T.PerTick
	end
	return dmg .. "  ·  " .. T.Cooldown .. " " .. UiKit.Num(w.Cooldown, 1) .. " " .. T.Seconds
end

for i, id in S.Order do
	local c = (i - 1) % cols
	local r = (i - 1) // cols
	local w = (Config.Weapons :: any)[id] or {}
	local f = Instance.new("Frame")
	f.Name = id
	f.Size = UDim2.fromOffset(SU.CardWidth, SU.CardHeight)
	f.Position = UDim2.fromOffset(c * (SU.CardWidth + SU.Gap), r * (SU.CardHeight + SU.Gap))
	local stroke = panelLook(f, U.TextDim, 1) :: UIStroke
	f.ZIndex = 5
	f.Parent = scroll

	local iconHolder = Instance.new("Frame")
	iconHolder.Name = "IconHolder"
	iconHolder.BackgroundTransparency = 1
	iconHolder.Size = UDim2.fromOffset(SU.Icon, SU.Icon)
	iconHolder.Position = UDim2.fromOffset(14, 14)
	iconHolder.Parent = f
	local icon = UiKit.Medallion(id, SU.Icon, iconHolder, 6)

	local name = text("Name", SU.NameSize, U.Text, f)
	name.FontFace = UiKit.RunFont(true)
	name.TextWrapped = true
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Size = UDim2.fromOffset(SU.CardWidth - SU.Icon - 40, SU.Icon)
	name.Position = UDim2.fromOffset(SU.Icon + 26, 14)
	name.Text = w.Title or id
	name.ZIndex = 6

	local stat = text("Stats", SU.StatSize, U.Text, f)
	stat.TextXAlignment = Enum.TextXAlignment.Left
	stat.Size = UDim2.fromOffset(SU.CardWidth - 28, SU.StatSize + 4)
	stat.Position = UDim2.fromOffset(14, SU.Icon + 22)
	stat.Text = statLine(id)
	stat.ZIndex = 6

	local feat = text("Feature", SU.StatSize, U.TextDim, f)
	feat.TextXAlignment = Enum.TextXAlignment.Left
	feat.TextWrapped = false
	feat.Size = UDim2.fromOffset(SU.CardWidth - 28, SU.StatSize + 4)
	feat.Position = UDim2.fromOffset(14, SU.Icon + 26 + SU.StatSize)
	feat.Text = (S.Feature :: any)[id] or ""
	feat.ZIndex = 6
	-- длинная особенность уменьшается, чтобы влезть в одну строку
	feat.TextScaled = true
	local fc = Instance.new("UITextSizeConstraint")
	fc.MaxTextSize = SU.StatSize
	fc.MinTextSize = 8
	fc.Parent = feat

	local btn = Instance.new("TextButton")
	btn.Name = "Action"
	btn.AutoButtonColor = true
	btn.Size = UDim2.fromOffset(SU.CardWidth - 28, SU.ButtonHeight)
	btn.Position = UDim2.fromOffset(14, SU.CardHeight - 14 - SU.ButtonHeight)
	panelLook(btn, U.Accent, 1)
	btn.FontFace = UiKit.RunFont(true)
	btn.TextSize = SU.ButtonTextSize
	btn.TextColor3 = rgb(U.Text)
	btn.ZIndex = 6
	btn.Parent = f

	-- «500» с монетой слева от числа (только у закрытого)
	local price = Instance.new("Frame")
	price.Name = "Price"
	price.BackgroundTransparency = 1
	price.AnchorPoint = Vector2.new(0.5, 0.5)
	price.Position = UDim2.fromScale(0.5, 0.5)
	price.Size = UDim2.fromOffset(120, SU.ButtonHeight)
	price.ZIndex = 7
	price.Parent = btn
	local pc = Instance.new("Frame")
	pc.BackgroundTransparency = 1
	pc.Size = UDim2.fromOffset(32, 32)
	pc.Position = UDim2.fromOffset(4, (SU.ButtonHeight - 32) / 2)
	pc.Parent = price
	UiKit.Medallion("coins", 32, pc, 8)
	local pt = text("Value", SU.ButtonTextSize + 2, U.Text, price)
	pt.FontFace = UiKit.RunFont(true)
	pt.TextXAlignment = Enum.TextXAlignment.Left
	pt.Size = UDim2.fromOffset(46, SU.ButtonHeight)
	pt.Position = UDim2.fromOffset(38, 0)
	pt.TextScaled = false
	pt.TextSize = UPG.Ui.PriceTextSize
	pt.Text = tostring(S.Price)
	pt.ZIndex = 8

	local mark = text("Start", SU.ButtonTextSize, U.Accent, f)
	mark.FontFace = UiKit.RunFont(true)
	mark.Size = btn.Size
	mark.Position = btn.Position
	mark.Text = T.Start
	mark.ZIndex = 6

	-- Мт2: у закрытого оружия рядом с кнопкой за монеты две кнопки за Robux: в пул выпадения и сразу стартовым
	local full = SU.CardWidth - 28
	local rw = (full - SU.CoinButton - 12) / 2
	local by = SU.CardHeight - 14 - SU.ButtonHeight
	local rPool = robuxButton(f, 14 + SU.CoinButton + 6, by, rw, SU.ButtonHeight, DN.Prices.WeaponPool, DT.Pool)
	local rStart = robuxButton(f, 14 + SU.CoinButton + 12 + rw, by, rw, SU.ButtonHeight, DN.Prices.WeaponStart, DT.Start)
	rPool.Activated:Connect(function()
		robuxRemote:FireServer("WeaponPool", id)
	end)
	rStart.Activated:Connect(function()
		robuxRemote:FireServer("WeaponStart", id)
	end)
	price.Size = UDim2.fromOffset(SU.CoinButton, SU.ButtonHeight)
	cards[id] = { frame = f, stroke = stroke, icon = icon, button = btn, price = price, mark = mark, rPool = rPool, rStart = rStart }

	btn.Activated:Connect(function()
		if pending[id] or player:GetAttribute(A.Ready) ~= true then
			return
		end
		local owned = string.split(tostring(player:GetAttribute(A.Owned) or ""), ",")
		if table.find(owned, id) then
			if player:GetAttribute(A.Start) ~= id then
				pending[id] = true
				startRemote:FireServer(id)
			end
		else
			local coins = player:GetAttribute(A.Coins)
			if typeof(coins) == "number" and coins >= S.Price then
				pending[id] = true
				buyRemote:FireServer(id)
			end
		end
	end)
end

-- ---------- карточки улучшений (Мт1) ----------
type UpCard = {
	frame: Frame,
	dots: { Frame },
	line: TextLabel,
	button: TextButton,
	price: Frame,
	robux: TextButton,
	priceValue: TextLabel,
	label: TextLabel,
	mark: TextLabel,
}
local upCards: { [string]: UpCard } = {}
local ARROW = UiKit.Arrow()

local function upgradeLevels(): { [string]: number }
	local out: { [string]: number } = {}
	for part in string.gmatch(tostring(player:GetAttribute(UPG.Attr) or ""), "[^,]+") do
		local key, val = string.match(part, "^(%w+)=(%d+)$")
		if key then
			out[key] = tonumber(val) or 0
		end
	end
	return out
end


local function upText(id: string, level: number): string
	local k = (UPG.Kinds :: any)[id]
	local v = level * k.Per
	if k.Kind == "percent" then
		return "+" .. UiKit.Num(v * 100, 0) .. "%"
	end
	return "+" .. UiKit.Num(v, 0)
end

for i, id in UPG.Order do
	local k = (UPG.Kinds :: any)[id]
	local c = (i - 1) % cols
	local r = (i - 1) // cols
	local f = Instance.new("Frame")
	f.Name = id
	f.Size = UDim2.fromOffset(SU.CardWidth, SU.CardHeight)
	f.Position = UDim2.fromOffset(c * (SU.CardWidth + SU.Gap), r * (SU.CardHeight + SU.Gap))
	panelLook(f, U.TextDim, 1)
	f.ZIndex = 5
	f.Parent = upScroll

	local iconHolder = Instance.new("Frame")
	iconHolder.BackgroundTransparency = 1
	iconHolder.Size = UDim2.fromOffset(SU.Icon, SU.Icon)
	iconHolder.Position = UDim2.fromOffset(14, 14)
	iconHolder.Parent = f
	UiKit.Medallion(k.Icon, SU.Icon, iconHolder, 6)

	local name = text("Name", SU.NameSize, U.Text, f)
	name.FontFace = UiKit.RunFont(true)
	name.TextWrapped = true
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Size = UDim2.fromOffset(SU.CardWidth - SU.Icon - 40, SU.Icon)
	name.Position = UDim2.fromOffset(SU.Icon + 26, 14)
	name.Text = k.Title
	name.ZIndex = 6

	-- пять точек уровня
	local dots: { Frame } = {}
	local ds, dg = UPG.Ui.DotSize, UPG.Ui.DotGap
	for n = 1, UPG.MaxLevel do
		local d = Instance.new("Frame")
		d.Name = "Dot" .. n
		d.Size = UDim2.fromOffset(ds, ds)
		d.Position = UDim2.fromOffset(14 + (n - 1) * (ds + dg), SU.Icon + 24)
		d.BorderSizePixel = 0
		d.ZIndex = 6
		local dc = Instance.new("UICorner")
		dc.CornerRadius = UDim.new(0.5, 0)
		dc.Parent = d
		d.Parent = f
		dots[n] = d
	end

	local line = text("Line", UPG.Ui.LineSize, U.Text, f)
	line.RichText = true
	line.TextXAlignment = Enum.TextXAlignment.Left
	line.Size = UDim2.fromOffset(SU.CardWidth - 28, UPG.Ui.LineSize + 6)
	line.Position = UDim2.fromOffset(14, SU.Icon + 24 + ds + 10)
	line.ZIndex = 6

	local btn = Instance.new("TextButton")
	btn.Name = "Action"
	btn.AutoButtonColor = true
	btn.Size = UDim2.fromOffset(UPG.Ui.CoinButton, SU.ButtonHeight)
	btn.Position = UDim2.fromOffset(14, SU.CardHeight - 14 - SU.ButtonHeight)
	panelLook(btn, U.Accent, 1)
	btn.BackgroundColor3 = rgb(SU.Buy)
	btn.Text = ""
	btn.ZIndex = 6
	btn.Parent = f

	-- слева монета и цена, справа «Купить»
	local price = Instance.new("Frame")
	price.Name = "Price"
	price.BackgroundTransparency = 1
	price.Size = UDim2.fromOffset(UPG.Ui.CoinButton - 52, SU.ButtonHeight)
	price.Position = UDim2.fromOffset(4, 0)
	price.ZIndex = 7
	price.Parent = btn
	local pc = Instance.new("Frame")
	pc.BackgroundTransparency = 1
	pc.Size = UDim2.fromOffset(32, 32)
	pc.Position = UDim2.fromOffset(2, (SU.ButtonHeight - 32) / 2)
	pc.Parent = price
	UiKit.Medallion("coins", 32, pc, 8)
	local pt = text("Value", SU.ButtonTextSize + 2, U.Text, price)
	pt.FontFace = UiKit.RunFont(true)
	pt.TextXAlignment = Enum.TextXAlignment.Left
	pt.Size = UDim2.fromOffset(UPG.Ui.CoinButton - 52 - 38, SU.ButtonHeight)
	pt.Position = UDim2.fromOffset(36, 0)
	pt.TextScaled = false
	pt.TextSize = UPG.Ui.PriceTextSize
	pt.ZIndex = 8
	local buyLabel = text("Buy", SU.ButtonTextSize, U.Text, btn)
	buyLabel.FontFace = UiKit.RunFont(true)
	buyLabel.TextXAlignment = Enum.TextXAlignment.Right
	buyLabel.TextSize = UPG.Ui.BuyLabelSize
	buyLabel.Size = UDim2.fromOffset(54, SU.ButtonHeight)
	buyLabel.Position = UDim2.fromOffset(UPG.Ui.CoinButton - 58, 0)
	buyLabel.Text = UT.Buy
	buyLabel.ZIndex = 8

	local mark = text("Max", SU.ButtonTextSize, U.Accent, f)
	mark.FontFace = UiKit.RunFont(true)
	mark.Size = btn.Size
	mark.Position = btn.Position
	mark.Text = UT.Max
	mark.ZIndex = 6

	-- Мт2: рядом кнопка за Robux (цена ступени зависит от следующего уровня, подпись обновляет refreshUpgrades)
	local rBtn = robuxButton(f, 14 + UPG.Ui.CoinButton + 6, SU.CardHeight - 14 - SU.ButtonHeight, SU.CardWidth - 28 - UPG.Ui.CoinButton - 6, SU.ButtonHeight, DN.Prices.Upgrade[1], nil)
	rBtn.Activated:Connect(function()
		robuxRemote:FireServer("Upgrade", id)
	end)
	upCards[id] = { frame = f, dots = dots, line = line, button = btn, price = price, robux = rBtn, priceValue = pt, label = buyLabel, mark = mark }

	btn.Activated:Connect(function()
		if pending["up:" .. id] or player:GetAttribute(A.Ready) ~= true then
			return
		end
		local level = upgradeLevels()[id] or 0
		local coins = player:GetAttribute(A.Coins)
		if level < UPG.MaxLevel and typeof(coins) == "number" and coins >= UPG.Prices[level + 1] then
			pending["up:" .. id] = true
			upgradeRemote:FireServer(id)
		end
	end)
end

local function refreshUpgrades(ready: boolean, n: number)
	local levels = upgradeLevels()
	for id, c in upCards do
		local level = levels[id] or 0
		local maxed = level >= UPG.MaxLevel
		for i, d in c.dots do
			d.BackgroundColor3 = if i <= level then rgb(U.Icons.Coin) else rgb(UPG.Ui.DotOff)
		end
		local from = upText(id, level)
		c.line.Text = if maxed
			then from
			else from .. ARROW .. '<font color="rgb(' .. table.concat(U.Accent, ",") .. ')">' .. upText(id, level + 1) .. "</font>"
		c.button.Visible = not maxed
		c.robux.Visible = not maxed
		c.robux.Text = string.format(DT.Price, DN.Prices.Upgrade[math.min(level + 1, UPG.MaxLevel)])
		c.robux.BackgroundTransparency = if ready then 0 else DN.Ui.RobuxDim
		c.mark.Visible = maxed
		local price = UPG.Prices[math.min(level + 1, UPG.MaxLevel)]
		c.priceValue.Text = tostring(price)
		local cant = not ready or n < price
		c.button.BackgroundTransparency = if cant then SU.BuyDim else 0
		c.label.TextTransparency = if cant then 0.5 else 0
		for _, x in c.price:GetDescendants() do
			if x:IsA("TextLabel") then
				x.TextTransparency = if cant then 0.5 else 0
			end
		end
		c.frame.BackgroundColor3 = rgb(if maxed then U.Rarity.New.Card else U.Panel)
	end
end

local function refresh()
	local ready = player:GetAttribute(A.Ready) == true
	local coins = player:GetAttribute(A.Coins)
	local n = if typeof(coins) == "number" then coins else 0
	coinsLabel.Text = if ready then tostring(n) else "..."
	local owned = string.split(tostring(player:GetAttribute(A.Owned) or ""), ",")
	local start = player:GetAttribute(A.Start)
	for id, c in cards do
		local own = table.find(owned, id) ~= nil
		local isStart = own and start == id
		c.button.Visible = not isStart
		c.mark.Visible = isStart
		c.price.Visible = not own
		c.button.Size = UDim2.fromOffset(if own then SU.CardWidth - 28 else SU.CoinButton, SU.ButtonHeight)
		c.rPool.Visible = not own
		c.rStart.Visible = not own
		c.button.Text = if own then T.MakeStart else ""
		c.button.BackgroundColor3 = rgb(if own then SU.Owned else SU.Buy)
		local cant = not ready or (not own and n < S.Price)
		c.button.BackgroundTransparency = if cant then SU.BuyDim else 0
		c.button.TextTransparency = if cant then 0.5 else 0
		for _, x in c.price:GetDescendants() do
			if x:IsA("TextLabel") then
				x.TextTransparency = if cant then 0.5 else 0
			end
		end
		c.rPool.BackgroundTransparency = if ready then 0 else DN.Ui.RobuxDim
		c.rStart.BackgroundTransparency = if ready then 0 else DN.Ui.RobuxDim
		c.stroke.Color = rgb(if isStart then U.Accent else U.TextDim)
		c.stroke.Thickness = if isStart then SU.StartStroke else 1
		c.frame.BackgroundColor3 = rgb(if isStart then U.Rarity.New.Card else U.Panel)
		c.icon.BackgroundTransparency = if own then 0 else SU.Locked
		local view = c.icon:FindFirstChild("View")
		if view and view:IsA("ViewportFrame") then
			view.ImageTransparency = if own then 0 else SU.Locked
		end
	end
	refreshUpgrades(ready, n)
end

for _, a in { A.Coins, A.Owned, A.Start, A.Ready, UPG.Attr } do
	player:GetAttributeChangedSignal(a):Connect(refresh)
end
refresh()

-- ответ сервера: просьба обработана; отказ: кнопка коротко мигает красным
resultRemote.OnClientEvent:Connect(function(kind: string, id: string, ok: boolean)
	if kind == "Upgrade" then
		pending["up:" .. id] = nil
		local u = upCards[id]
		if u and not ok then
			u.button.BackgroundColor3 = rgb(SU.Error)
			task.delay(0.35, function()
				u.button.BackgroundColor3 = rgb(SU.Buy)
			end)
		end
		return
	end
	pending[id] = nil
	local c = cards[id]
	if c and not ok then
		c.button.BackgroundColor3 = rgb(SU.Error)
		task.delay(0.35, refresh)
	end
end)

-- Мт2: ответ сервера на просьбу за Robux: отказ красным мельканием кнопок карточки
robuxResult.OnClientEvent:Connect(function(kind: string, what: string, ok: boolean)
	if ok then
		return
	end
	local list: { TextButton } = {}
	if kind == "Upgrade" and upCards[what] then
		table.insert(list, upCards[what].robux)
	elseif cards[what] then
		table.insert(list, cards[what].rPool)
		table.insert(list, cards[what].rStart)
	end
	for _, b in list do
		b.BackgroundColor3 = rgb(SU.Error)
		task.delay(0.35, function()
			b.BackgroundColor3 = rgb(DN.Ui.Robux)
		end)
	end
end)

-- ---------- размер под экран ----------
local function layout()
	local vp = workspace.CurrentCamera.ViewportSize
	local availW = vp.X - 2 * SU.Margin
	local availH = vp.Y - 2 * SU.Margin
	-- окно уменьшается целиком; если по высоте не влезает даже на MinScale, карточки прокручиваются
	local sc = math.clamp(math.min(availW / W, availH / H), SU.MinScale, 1)
	if availH / H < SU.MinScale then
		sc = math.clamp(availW / W, SU.MinScale, 1) -- низкий экран: по ширине, крупные кнопки
	end
	scale.Scale = sc
	local h = math.min(H, availH / sc)
	win.Size = UDim2.fromOffset(W, h)
	scroll.Size = UDim2.fromOffset(gridW + 12, h - headerH - 10)
	upScroll.Size = scroll.Size
end
layout()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)

-- вкладки: "Weapons" (оружие) или "Upgrades" (улучшения)
local function setTab(name: string)
	scroll.Visible = name == "Weapons"
	upScroll.Visible = name == "Upgrades"
	for id, b in tabs do
		local on = id == name
		b.BackgroundColor3 = rgb(if on then U.Rarity.New.Card else U.Panel)
		local st = b:FindFirstChild("Stroke") :: UIStroke
		st.Color = rgb(if on then U.Accent else U.TextDim)
		st.Thickness = if on then 2 else 1
	end
end
tabs.Weapons.Activated:Connect(function()
	setTab("Weapons")
end)
tabs.Upgrades.Activated:Connect(function()
	setTab("Upgrades")
end)
setTab("Weapons")

local function setOpen(v: boolean)
	win.Visible = v
	if v then
		layout()
		refresh()
	end
end

toggle.Activated:Connect(function()
	setOpen(not win.Visible)
end)
close.Activated:Connect(function()
	setOpen(false)
end)
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name == "ShopPrompt" then
		setOpen(true)
	end
end)

gui.Parent = player:WaitForChild("PlayerGui")
