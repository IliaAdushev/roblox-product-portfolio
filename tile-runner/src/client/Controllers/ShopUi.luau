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

local gui: ScreenGui
local shopButton: TextButton
local panel: Frame
local dim: Frame -- затемнение под окном магазина
local moneyLabel: TextLabel
local rows: { [string]: { status: TextLabel, buy: TextButton } } = {}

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

local function refresh()
	if not panel then
		return
	end
	local money = player:GetAttribute("TR_Money") or 0
	moneyLabel.Text = "$ " .. money
	for _, item in SH.Items do
		local r = rows[item.id]
		local have = count(item.id)
		if item.kind == "ability" then
			r.status.Text = if have > 0 then "Owned" else ""
		elseif item.kind == "passive" then
			r.status.Text = string.format("Level %d/%d", have, #item.prices)
		else
			r.status.Text = if have > 0 then ("You have " .. have) else ""
		end
		local price = priceOf(item, have)
		if not price then
			r.buy.Text = if item.kind == "ability" then "OWNED" else "MAX"
			r.buy.BackgroundColor3 = Color3.fromRGB(110, 115, 130)
			r.buy.AutoButtonColor = false
		else
			r.buy.Text = "$" .. price
			r.buy.BackgroundColor3 = if money >= price
				then C.Gold
				else Color3.fromRGB(150, 155, 170)
			r.buy.AutoButtonColor = money >= price
		end
	end
end

local SECTIONS = {
	{ kind = "ability", title = "ABILITIES" },
	{ kind = "passive", title = "PASSIVES" },
	{ kind = "consumable", title = "ITEMS" },
}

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
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromScale(0.9, 0.8),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0,
		ZIndex = 20,
		Parent = dim,
	})
	Ui.new("UISizeConstraint", { MaxSize = Vector2.new(720, 520), Parent = panel })
	Ui.corner(panel, 18)
	Ui.stroke(panel, 3, C.Gold)
	Ui.label({
		Position = UDim2.fromOffset(24, 14),
		Size = UDim2.new(0.5, 0, 0, 44),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "SHOP",
		TextColor3 = C.Gold,
		ZIndex = 21,
		Parent = panel,
	})
	moneyLabel = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -76, 0, 20),
		Size = UDim2.fromOffset(220, 34),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.Gold,
		ZIndex = 21,
		Parent = panel,
	})
	local close = button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.fromOffset(44, 44),
		Text = "X",
		ZIndex = 21,
		Parent = panel,
	}, C.Red)
	close.Activated:Connect(function()
		dim.Visible = false
	end)

	local list = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(16, 70),
		Size = UDim2.new(1, -32, 1, -86),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 21,
		Parent = panel,
	})
	Ui.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
		Parent = list,
	})
	local order = 0
	for _, sec in SECTIONS do
		order += 1
		Ui.label({
			Size = UDim2.new(1, 0, 0, 26),
			LayoutOrder = order,
			Font = Enum.Font.GothamBlack,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = C.Dim,
			Text = sec.title,
			ZIndex = 22,
			Parent = list,
		})
		for _, item in SH.Items do
			if item.kind == sec.kind then
				order += 1
				local row = Ui.new("Frame", {
					Size = UDim2.new(1, -10, 0, 72),
					LayoutOrder = order,
					BackgroundColor3 = Color3.fromRGB(34, 37, 50),
					ZIndex = 22,
					Parent = list,
				})
				Ui.corner(row, 12)
				Ui.label({
					Position = UDim2.fromOffset(16, 8),
					Size = UDim2.new(0.55, -16, 0, 30),
					TextXAlignment = Enum.TextXAlignment.Left,
					Text = item.title,
					ZIndex = 23,
					Parent = row,
				})
				Ui.label({
					Position = UDim2.fromOffset(16, 40),
					Size = UDim2.new(0.6, -16, 0, 22),
					TextXAlignment = Enum.TextXAlignment.Left,
					Font = Enum.Font.GothamBold,
					TextColor3 = C.Dim,
					Text = item.desc,
					ZIndex = 23,
					Parent = row,
				})
				local status = Ui.label({
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -150, 0.5, 0),
					Size = UDim2.fromOffset(130, 24),
					TextXAlignment = Enum.TextXAlignment.Right,
					Font = Enum.Font.GothamBold,
					TextColor3 = C.Green,
					Text = "",
					ZIndex = 23,
					Parent = row,
				})
				local buy = button({
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -12, 0.5, 0),
					Size = UDim2.fromOffset(124, 50),
					Text = "",
					ZIndex = 23,
					Parent = row,
				}, C.Gold)
				local id = item.id
				buy.Activated:Connect(function()
					Net.event("Buy"):FireServer(id)
				end)
				rows[id] = { status = status, buy = buy }
			end
		end
	end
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
	fog = "The fog caught you",
	lava = "You fell into the lava",
	asphalt = "You touched the asphalt",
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
	gui = Ui.new("ScreenGui", {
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
		player:GetAttributeChangedSignal(a):Connect(refresh)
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
