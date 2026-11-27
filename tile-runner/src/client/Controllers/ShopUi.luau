-- Магазин в лобби и вопрос о возрождении после смерти.
--  * кнопка SHOP слева от BEGIN или подойти к стенду SHOP и нажать E
--  * окно: способности, пассивки (уровни), расходники; кнопка с ценой шлёт серверу Buy
--  * после смерти (TR_State = "revive"): «Revive?» с отсчётом: потратить Revive, купить за Robux, нет

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local ShopUi = {}

local player = Players.LocalPlayer
local C = Ui.Colors
local SH = Config.Shop

local gui: Frame
local shopButton: TextButton
local panel: Frame
local dim: TextButton -- затемнение под окном магазина
local moneyLabel: TextLabel
local toast: TextLabel
type Card = {
	frame: Frame,
	status: TextLabel,
	buy: TextButton,
	pips: { Frame },
	scale: UIScale,
}
local cards: { [string]: Card } = {}
local pages: { [string]: Frame } = {}
local tabs: { [string]: TextButton } = {}
local pending: { id: string, at: number }? = nil

-- как выглядит товар: значок и цвет карточки
local LOOK = {
	DoubleJump = { icon = "2x", color = Color3.fromRGB(110, 200, 255) },
	Dash = { icon = "»", color = Color3.fromRGB(255, 150, 90) },
	StartSpeed = { icon = "+?", color = Color3.fromRGB(120, 230, 150) }, -- цифра ниже из Config
	MoneyBoost = { icon = "$", color = C.Gold },
	Boost = { icon = "⚡", color = Color3.fromRGB(200, 160, 255) },
	Revive = { icon = "♥", color = Color3.fromRGB(255, 100, 120) },
}

-- значок Fast Start: прибавка за уровень в цифрах спидометра
for _, item in Config.Shop.Items do
	if item.id == "StartSpeed" then
		LOOK.StartSpeed.icon = "+" .. tostring(item.per * Config.Move.ShownMult)
	end
end

local function button(props: { [string]: any }, color: Color3): TextButton
	local b = Ui.new("TextButton", {
		AutoButtonColor = true,
		BackgroundColor3 = color,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(25, 25, 30),
		TextScaled = true,
	})
	for k, v in props do
		(b :: any)[k] = v
	end
	Ui.corner(b, 12)
	Ui.stroke(b, 2)
	Ui.new("UIPadding", {
		PaddingTop = UDim.new(0.2, 0),
		PaddingBottom = UDim.new(0.2, 0),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		Parent = b,
	})
	return b
end

local function count(id: string): number
	return player:GetAttribute("TR_S_" .. id) or 0
end

-- цена следующей покупки (как на сервере, Shop.priceOf)
local function priceOf(item, have: number): number?
	if item.kind == "ability" then
		return if have >= 1 then nil else item.price
	elseif item.kind == "passive" then
		return item.prices[have + 1]
	end
	return if have >= 99 then nil else item.price
end

local function itemById(id: string)
	for _, item in SH.Items do
		if item.id == id then
			return item
		end
	end
	return nil
end

local function showToast(text: string, color: Color3)
	toast.Text = text
	toast.TextColor3 = color
	toast.TextTransparency = 0
	local st = toast:FindFirstChildOfClass("UIStroke")
	if st then
		st.Transparency = 0.2
	end
	task.delay(1.4, function()
		if toast.Text == text then
			TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			if st then
				TweenService:Create(st, TweenInfo.new(0.4), { Transparency = 1 }):Play()
			end
		end
	end)
end

local function refresh()
	if not panel then
		return
	end
	local money = player:GetAttribute("TR_Money") or 0
	moneyLabel.Text = "$ " .. money
	for _, item in SH.Items do
		local card = cards[item.id]
		local have = count(item.id)
		if item.kind == "ability" then
			card.status.Text = if have > 0 then "OWNED" else "Forever"
		elseif item.kind == "passive" then
			card.status.Text = string.format("Level %d / %d", have, #item.prices)
			for i, pip in card.pips do
				pip.BackgroundColor3 = if i <= have then (LOOK[item.id] or LOOK.Boost).color else Color3.fromRGB(60, 64, 80)
			end
		else
			card.status.Text = if have > 0 then ("You have " .. have) else "Single use"
		end
		local price = priceOf(item, have)
		if not price then
			card.buy.Text = if item.kind == "ability" then "OWNED" else "MAX"
			card.buy.BackgroundColor3 = Color3.fromRGB(110, 115, 130)
			card.buy.AutoButtonColor = false
		else
			card.buy.Text = "$ " .. price
			card.buy.BackgroundColor3 = if money >= price then C.Gold else Color3.fromRGB(150, 155, 170)
			card.buy.AutoButtonColor = money >= price
		end
	end
end

-- после покупки сервер меняет TR_S_<id>: празднуем на карточке
local function bought(id: string)
	local card = cards[id]
	if not card then
		return
	end
	card.scale.Scale = 1.12
	TweenService:Create(card.scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	local flash = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.3,
		ZIndex = 30,
		Parent = card.frame,
	})
	Ui.corner(flash, 14)
	TweenService:Create(flash, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
	task.delay(0.45, function()
		flash:Destroy()
	end)
	local item = itemById(id)
	showToast("Bought " .. (if item then item.title else id) .. "!", C.Green)
end

local SECTIONS = {
	{ kind = "ability", title = "ABILITIES" },
	{ kind = "passive", title = "UPGRADES" },
	{ kind = "consumable", title = "ITEMS" },
}

local function selectTab(kind: string)
	for k, page in pages do
		page.Visible = k == kind
		tabs[k].BackgroundColor3 = if k == kind then C.Gold else Color3.fromRGB(48, 52, 68)
		tabs[k].TextColor3 = if k == kind then Color3.fromRGB(25, 25, 30) else C.Text
	end
end

local function makeCard(item, page: Frame, order: number)
	local look = LOOK[item.id] or LOOK.Boost
	local f = Ui.new("Frame", {
		LayoutOrder = order,
		BackgroundColor3 = Color3.fromRGB(30, 33, 46),
		ZIndex = 22,
		Parent = page,
	})
	Ui.corner(f, 14)
	Ui.stroke(f, 2, look.color:Lerp(Color3.new(0, 0, 0), 0.4))
	local scale = Ui.new("UIScale", { Parent = f })
	-- значок
	local icon = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(96, 96),
		BackgroundColor3 = look.color,
		ZIndex = 23,
		Parent = f,
	})
	Ui.corner(icon, 22)
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(160, 160, 160)),
		Parent = icon,
	})
	Ui.label({
		Size = UDim2.fromScale(1, 1),
		Text = look.icon,
		TextColor3 = Color3.fromRGB(25, 25, 30),
		ZIndex = 24,
		Parent = icon,
	})
	Ui.new("UIPadding", { PaddingTop = UDim.new(0.16, 0), PaddingBottom = UDim.new(0.16, 0), Parent = icon })
	Ui.label({
		Position = UDim2.fromOffset(10, 118),
		Size = UDim2.new(1, -20, 0, 28),
		Text = item.title,
		ZIndex = 23,
		Parent = f,
	})
	Ui.label({
		Position = UDim2.fromOffset(12, 148),
		Size = UDim2.new(1, -24, 0, 38),
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Dim,
		TextWrapped = true,
		Text = item.desc,
		ZIndex = 23,
		Parent = f,
	})
	local pips = {}
	if item.kind == "passive" then
		local n = #item.prices
		for i = 1, n do
			local pip = Ui.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, (i - (n + 1) / 2) * 30, 0, 192),
				Size = UDim2.fromOffset(24, 8),
				BackgroundColor3 = Color3.fromRGB(60, 64, 80),
				ZIndex = 23,
				Parent = f,
			})
			Ui.corner(pip, 4)
			table.insert(pips, pip)
		end
	end
	local status = Ui.label({
		Position = UDim2.fromOffset(10, 204),
		Size = UDim2.new(1, -20, 0, 20),
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Green,
		Text = "",
		ZIndex = 23,
		Parent = f,
	})
	local buy = button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -28, 0, 46),
		Text = "",
		ZIndex = 23,
		Parent = f,
	}, C.Gold)
	local id = item.id
	buy.Activated:Connect(function()
		local have = count(id)
		local price = priceOf(item, have)
		if not price then
			return
		end
		if (player:GetAttribute("TR_Money") or 0) < price then
			-- не хватает: кнопка трясётся
			showToast("Not enough money. Run more!", C.Red)
			local p0 = buy.Position
			for k = 1, 6 do
				task.delay(k * 0.04, function()
					buy.Position = p0 + UDim2.fromOffset(if k % 2 == 0 then -6 else 6, 0)
				end)
			end
			task.delay(0.28, function()
				buy.Position = p0
			end)
			return
		end
		pending = { id = id, at = os.clock() }
		Net.event("Buy"):FireServer(id)
	end)
	cards[id] = { frame = f, status = status, buy = buy, pips = pips, scale = scale }
end

local function buildPanel()
	dim = Ui.new("TextButton", {
		Name = "ShopDim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		ZIndex = 19,
		Parent = gui,
	})
	panel = Ui.new("Frame", {
		Name = "Shop",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(880, 560),
		BackgroundColor3 = Color3.fromRGB(38, 42, 58),
		ZIndex = 20,
		Parent = dim,
	})
	Ui.corner(panel, 20)
	Ui.stroke(panel, 3, C.Gold)
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 150, 150)),
		Parent = panel,
	})
	Ui.label({
		Position = UDim2.fromOffset(28, 16),
		Size = UDim2.fromOffset(220, 50),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "SHOP",
		TextColor3 = C.Gold,
		ZIndex = 21,
		Parent = panel,
	})
	local pill = Ui.new("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -76, 0, 20),
		Size = UDim2.fromOffset(220, 44),
		BackgroundColor3 = Color3.fromRGB(12, 13, 18),
		ZIndex = 21,
		Parent = panel,
	})
	Ui.corner(pill, 22)
	moneyLabel = Ui.label({
		Position = UDim2.fromOffset(14, 6),
		Size = UDim2.new(1, -28, 1, -12),
		TextColor3 = C.Gold,
		ZIndex = 22,
		Parent = pill,
	})
	local close = button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 20),
		Size = UDim2.fromOffset(44, 44),
		Text = "X",
		ZIndex = 21,
		Parent = panel,
	}, C.Red)
	close.Activated:Connect(function()
		dim.Visible = false
	end)
	-- вкладки
	for i, sec in SECTIONS do
		local t = button({
			Position = UDim2.fromOffset(28 + (i - 1) * 190, 80),
			Size = UDim2.fromOffset(176, 44),
			Text = sec.title,
			ZIndex = 21,
			Parent = panel,
		}, Color3.fromRGB(48, 52, 68))
		tabs[sec.kind] = t
		local kind = sec.kind
		t.Activated:Connect(function()
			selectTab(kind)
		end)
		local page = Ui.new("Frame", {
			Name = "Page_" .. sec.kind,
			Position = UDim2.fromOffset(28, 140),
			Size = UDim2.new(1, -56, 1, -186),
			BackgroundTransparency = 1,
			ZIndex = 21,
			Parent = panel,
		})
		Ui.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(260, 330),
			CellPadding = UDim2.fromOffset(18, 18),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = page,
		})
		pages[sec.kind] = page
		local order = 0
		for _, item in SH.Items do
			if item.kind == sec.kind then
				order += 1
				makeCard(item, page, order)
			end
		end
	end
	toast = Ui.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(520, 30),
		Text = "",
		TextTransparency = 1,
		ZIndex = 25,
		Parent = panel,
	})
	Ui.stroke(toast, 2)
	selectTab("ability")
	refresh()
end

local function open()
	if State.onTrack() then
		return
	end
	dim.Visible = true
	refresh()
	local s = panel:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", { Parent = panel })
	s.Scale = 0.7
	TweenService:Create(s, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

---------------------------------------------------------------- возрождение

local REASONS = {
	fall = "You fell into the abyss",
	fog = "The tsunami caught you",
	lava = "You fell into the lava",
	asphalt = "You touched the asphalt",
	river = "You fell into the river",
}

local revive: Frame
local reviveTimer: TextLabel
local useButton: TextButton
local buyButton: TextButton
local reasonLabel: TextLabel

local function buildRevive()
	revive = Ui.new("Frame", {
		Name = "Revive",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(440, 330),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.08,
		Visible = false,
		ZIndex = 30,
		Parent = gui,
	})
	Ui.corner(revive, 18)
	Ui.stroke(revive, 3, C.Green)
	reasonLabel = Ui.label({
		Position = UDim2.fromOffset(20, 16),
		Size = UDim2.new(1, -40, 0, 32),
		TextColor3 = C.Red,
		Text = "",
		ZIndex = 31,
		Parent = revive,
	})
	Ui.label({
		Position = UDim2.fromOffset(20, 56),
		Size = UDim2.new(1, -40, 0, 50),
		Text = "REVIVE?",
		TextColor3 = C.Green,
		ZIndex = 31,
		Parent = revive,
	})
	reviveTimer = Ui.label({
		Position = UDim2.fromOffset(20, 108),
		Size = UDim2.new(1, -40, 0, 26),
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Dim,
		Text = "",
		ZIndex = 31,
		Parent = revive,
	})
	useButton = button({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 146),
		Size = UDim2.fromOffset(300, 54),
		Text = "USE REVIVE",
		ZIndex = 31,
		Parent = revive,
	}, C.Green)
	useButton.Activated:Connect(function()
		Net.event("Revive"):FireServer("use")
	end)
	buyButton = button({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 146),
		Size = UDim2.fromOffset(300, 54),
		Text = string.format("REVIVE  %d R$", SH.ReviveRobux),
		ZIndex = 31,
		Parent = revive,
	}, C.Gold)
	buyButton.Activated:Connect(function()
		Net.event("Revive"):FireServer("buy")
	end)
	local no = button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(200, 48),
		Text = "NO THANKS",
		ZIndex = 31,
		Parent = revive,
	}, Color3.fromRGB(150, 155, 170))
	no.Activated:Connect(function()
		Net.event("Revive"):FireServer("no")
	end)
end

local function refreshRevive()
	local on = State.get() == "revive"
	revive.Visible = on
	if not on then
		return
	end
	reasonLabel.Text = REASONS[player:GetAttribute("TR_ReviveReason") or ""] or "You died"
	local left = (player:GetAttribute("TR_ReviveUntil") or 0) - workspace:GetServerTimeNow()
	reviveTimer.Text = string.format("%d", math.max(0, math.ceil(left)))
	local n = count("Revive")
	useButton.Visible = n > 0
	useButton.Text = string.format("USE REVIVE  (%d)", n)
	-- если своего Revive нет, на его месте кнопка за Robux
	buyButton.Visible = n == 0 and SH.ReviveProductId ~= 0
end

function ShopUi.start()
	gui = Ui.screen({
		Name = "TR_Shop",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 8,
		Parent = player:WaitForChild("PlayerGui"),
	})
	shopButton = button({
		Name = "ShopButton",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0.5, -180, 1, -52),
		Size = UDim2.fromOffset(170, 72),
		Text = "SHOP",
		Parent = gui,
	}, Color3.fromRGB(110, 200, 255))
	-- значок тележки над кнопкой, чтобы магазин было видно сразу
	local badge = Ui.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.fromOffset(54, 30),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Gold,
		TextColor3 = Color3.fromRGB(25, 25, 30),
		Text = "!",
		Visible = false,
		Parent = shopButton,
	})
	Ui.corner(badge, 10)
	-- «!» мигает, если хватает денег на способность или уровень улучшения (расходники не в счёт:
	-- на них хватает почти всегда, и метка висела бы всегда)
	local blink = TweenService:Create(
		badge,
		TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ BackgroundColor3 = Color3.fromRGB(255, 90, 60) }
	)
	local function badgeRefresh()
		local money = player:GetAttribute("TR_Money") or 0
		local any = false
		for _, item in SH.Items do
			local price = priceOf(item, count(item.id))
			if item.kind ~= "consumable" and price and money >= price then
				any = true
			end
		end
		badge.Visible = any
		if any then
			blink:Play()
		else
			blink:Cancel()
		end
	end
	player:GetAttributeChangedSignal("TR_Money"):Connect(badgeRefresh)
	for _, item in SH.Items do
		player:GetAttributeChangedSignal("TR_S_" .. item.id):Connect(badgeRefresh)
	end
	badgeRefresh()
	shopButton.Activated:Connect(open)
	buildPanel()
	buildRevive()

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "ShopPrompt" then
			open()
		end
	end)
	for _, a in
		{
			"TR_Money",
			"TR_S_DoubleJump",
			"TR_S_Dash",
			"TR_S_StartSpeed",
			"TR_S_MoneyBoost",
			"TR_S_Boost",
			"TR_S_Revive",
		}
	do
		player:GetAttributeChangedSignal(a):Connect(function()
			refresh()
			local id = string.match(a, "^TR_S_(.+)$")
			if id and pending and pending.id == id and os.clock() - pending.at < 3 then
				pending = nil
				bought(id)
			end
		end)
	end
	local function onState()
		shopButton.Visible = not State.onTrack()
		if State.onTrack() then
			dim.Visible = false
		end
	end
	player:GetAttributeChangedSignal("TR_State"):Connect(onState)
	onState()
	RunService.RenderStepped:Connect(refreshRevive)
end

ShopUi.open = open

return ShopUi
