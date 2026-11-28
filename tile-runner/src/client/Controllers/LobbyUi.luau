-- Экран лобби: большая кнопка BEGIN внизу, деньги и рекорды слева сверху, автобег и окно настроек.
-- И экран итогов после смерти: время, дистанция, очки × стиль = деньги, новый рекорд.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local Rules = require(Shared.Rules)
local Config = require(Shared.Config)

local LobbyUi = {}

local player = Players.LocalPlayer
local C = Ui.Colors

local gui: Frame
local lobbyRoot: Frame
local moneyLabel: TextLabel
local bestLabel: TextLabel
local autoButton: TextButton
local results: Frame
-- итоги в своём слое поверх всего лобби (магазин, пати): затемнение под окном ловит клики
local resultsGui: Frame
local resultsDim: Frame
local settings: Frame
local toggles: { [string]: TextButton } = {}

-- переключатели в окне настроек (сохраняются в сохранении игрока)
local SETTINGS = {
	{ id = "AutoRun", title = "Auto-run" },
	{ id = "SpeedFov", title = "Speed effects" },
	{ id = "WallTilt", title = "Camera tilt on walls" },
	{ id = "Shake", title = "Camera shake and sway" },
	{ id = "Music", title = "Music" },
	{ id = "Hints", title = "Text hints in runs" },
}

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
	Ui.corner(b, 16)
	Ui.stroke(b, 3)
	Ui.new("UIPadding", {
		PaddingTop = UDim.new(0.18, 0),
		PaddingBottom = UDim.new(0.18, 0),
		Parent = b,
	})
	return b
end

local function refreshStats()
	moneyLabel.Text = "$ " .. tostring(player:GetAttribute("TR_Money") or 0)
	bestLabel.Text = string.format(
		"Best: %s   %d m",
		Rules.formatTime(player:GetAttribute("TR_BestTime") or 0),
		player:GetAttribute("TR_BestDist") or 0
	)
	local on = player:GetAttribute("TR_AutoRun") == true
	autoButton.Text = "Auto-run: " .. (if on then "ON" else "OFF")
	autoButton.BackgroundColor3 = if on then C.Green else Color3.fromRGB(255, 160, 60)
	for _, opt in SETTINGS do
		local t = toggles[opt.id]
		if t then
			local v = player:GetAttribute("TR_Set_" .. opt.id)
			local isOn = if opt.id == "AutoRun" or opt.id == "Hints" then v == true else v ~= false
			t.Text = if isOn then "ON" else "OFF"
			t.BackgroundColor3 = if isOn then C.Green else Color3.fromRGB(150, 155, 170)
		end
	end
end

local function build()
	gui = Ui.screen({
		Name = "TR_Lobby",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 5,
		Parent = player:WaitForChild("PlayerGui"),
	})
	resultsGui = Ui.screen({
		Name = "TR_Results",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 20,
		Parent = player:WaitForChild("PlayerGui"),
	})
	resultsDim = Ui.new("TextButton", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Text = "",
		AutoButtonColor = false,
		Visible = false,
		ZIndex = 1,
		Parent = resultsGui,
	})
	lobbyRoot = Ui.new(
		"Frame",
		{ Name = "Lobby", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui }
	)

	local begin = button({
		Name = "Begin",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.fromOffset(320, 96),
		Text = "BEGIN",
		Parent = lobbyRoot,
	}, C.Gold)
	Ui.new("UISizeConstraint", { MaxSize = Vector2.new(320, 96), Parent = begin })
	begin.Activated:Connect(function()
		Net.event("Begin"):FireServer()
	end)
	-- кнопка «дышит», чтобы её было видно
	local s = Ui.new("UIScale", { Parent = begin })
	TweenService:Create(
		s,
		TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.06 }
	):Play()

	local stats = Ui.new("Frame", {
		Name = "Stats",
		Position = UDim2.fromOffset(20, 70),
		Size = UDim2.fromOffset(280, 92),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.25,
		Parent = lobbyRoot,
	})
	Ui.corner(stats, 14)
	moneyLabel = Ui.label({
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, -32, 0, 44),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.Gold,
		Parent = stats,
	})
	bestLabel = Ui.label({
		Position = UDim2.fromOffset(16, 54),
		Size = UDim2.new(1, -32, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Dim,
		Parent = stats,
	})

	autoButton = button({
		Name = "AutoRun",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 70),
		Size = UDim2.fromOffset(220, 50),
		Text = "Auto-run: OFF",
		Parent = lobbyRoot,
	}, Color3.fromRGB(255, 160, 60))
	Ui.icon(autoButton, "🏃")
	autoButton.Activated:Connect(function()
		local on = player:GetAttribute("TR_AutoRun") == true
		Net.event("Setting"):FireServer("AutoRun", not on)
	end)

	-- настройки: окно с переключателями
	local settingsButton = button({
		Name = "Settings",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 130),
		Size = UDim2.fromOffset(220, 50),
		Text = "Settings",
		Parent = lobbyRoot,
	}, Color3.fromRGB(190, 140, 255))
	Ui.icon(settingsButton, "⚙️")
	settingsButton.Activated:Connect(function()
		settings.Visible = not settings.Visible
	end)
	settings = Ui.new("Frame", {
		Name = "SettingsPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(460, 540),
		BackgroundColor3 = C.Panel,
		Visible = false,
		ZIndex = 15,
		Parent = gui,
	})
	Ui.corner(settings, 18)
	Ui.stroke(settings, 3, C.Gold)
	Ui.label({
		Position = UDim2.fromOffset(24, 14),
		Size = UDim2.new(1, -100, 0, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "SETTINGS",
		TextColor3 = C.Gold,
		ZIndex = 16,
		Parent = settings,
	})
	local close = button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.fromOffset(42, 42),
		Text = "X",
		ZIndex = 16,
		Parent = settings,
	}, C.Red)
	close.Activated:Connect(function()
		settings.Visible = false
	end)
	for i, opt in SETTINGS do
		local y = 70 + (i - 1) * 62
		Ui.label({
			Position = UDim2.fromOffset(24, y + 8),
			Size = UDim2.new(1, -190, 0, 34),
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamBold,
			Text = opt.title,
			ZIndex = 16,
			Parent = settings,
		})
		local t = button({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -24, 0, y),
			Size = UDim2.fromOffset(130, 50),
			Text = "",
			ZIndex = 16,
			Parent = settings,
		}, C.Dim)
		t.Activated:Connect(function()
			local v = player:GetAttribute("TR_Set_" .. opt.id)
			local on = if opt.id == "AutoRun" or opt.id == "Hints" then v == true else v ~= false
			Net.event("Setting"):FireServer(opt.id, not on)
		end)
		toggles[opt.id] = t
	end
	local replay = button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.fromOffset(280, 52),
		Text = "Replay tutorial",
		ZIndex = 16,
		Parent = settings,
	}, Color3.fromRGB(110, 200, 255))
	replay.Activated:Connect(function()
		Net.event("Setting"):FireServer("ResetHints")
		settings.Visible = false
	end)

	-- управление: клавиши крупными «кнопками клавиатуры» над BEGIN (на телефоне свои кнопки)
	local keys = Ui.new("Frame", {
		Name = "Keys",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -150),
		Size = UDim2.fromOffset(900, 40),
		BackgroundTransparency = 1,
		Parent = lobbyRoot,
	})
	Ui.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = keys,
	})
	for i, k in { { "W", "run" }, { "A D", "move" }, { "SPACE", "jump" }, { "C", "slide" }, { "CLICK", "punch" }, { "R", "surge" } } do
		local g = Ui.new("Frame", { Size = UDim2.fromOffset(0, 40), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, LayoutOrder = i, Parent = keys })
		Ui.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), Parent = g })
		local cap = Ui.label({
			Size = UDim2.fromOffset(if #k[1] > 2 then 76 else 40, 36),
			BackgroundTransparency = 0,
			BackgroundColor3 = Color3.fromRGB(250, 250, 252),
			TextColor3 = Color3.fromRGB(25, 25, 30),
			Text = k[1],
			LayoutOrder = 1,
			Parent = g,
		})
		Ui.corner(cap, 8)
		Ui.new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 3, Color = Color3.fromRGB(25, 25, 30), Parent = cap })
		Ui.new("UIPadding", { PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 9), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = cap })
		local l = Ui.label({ Size = UDim2.fromOffset(62, 26), TextXAlignment = Enum.TextXAlignment.Left, Text = k[2], LayoutOrder = 2, Parent = g })
		Ui.stroke(l, 2)
	end
	task.spawn(function()
		while gui.Parent do
			keys.Visible = not State.touchMode and not (results and results.Parent)
			task.wait(1)
		end
	end)

	for _, a in
		{
			"TR_Money",
			"TR_BestTime",
			"TR_BestDist",
			"TR_AutoRun",
			"TR_Set_SpeedFov",
			"TR_Set_WallTilt",
			"TR_Set_Shake",
			"TR_Set_Music",
			"TR_Set_Hints",
		}
	do
		player:GetAttributeChangedSignal(a):Connect(refreshStats)
	end
	refreshStats()
end

local REASONS = {
	fall = "You fell into the abyss",
	fog = "The tsunami caught you",
	lava = "You fell into the lava",
	asphalt = "You touched the asphalt",
	river = "You fell into the river",
	reset = "Run ended",
	left = "Run ended",
}

-- ближайшая некупленная покупка (способности и уровни улучшений, без расходников): (название, цена)
local function nextGoal(): (string?, number?)
	local best, bestPrice = nil, nil
	for _, item in Config.Shop.Items do
		local have = player:GetAttribute("TR_S_" .. item.id) or 0
		local price = nil
		if item.kind == "ability" then
			price = if have >= 1 then nil else item.price
		elseif item.kind == "passive" then
			price = item.prices[have + 1]
		end
		if price and (not bestPrice or price < bestPrice) then
			best, bestPrice = item.title, price
		end
	end
	return best, bestPrice
end

-- пока открыты итоги, BEGIN и подсказки клавиш спрятаны, остальное лобби под затемнением
local function setResultsOpen(open: boolean)
	resultsDim.Visible = open
	for _, name in { "Begin", "Keys" } do
		local g = lobbyRoot:FindFirstChild(name)
		if g then
			(g :: GuiObject).Visible = not open and not (name == "Keys" and State.touchMode)
		end
	end
end

local function closeResults()
	if results then
		results:Destroy()
		results = nil :: any
	end
	setResultsOpen(false)
end

local function runAgain()
	closeResults()
	Net.event("Begin"):FireServer()
end

local function showResults(r)
	if results then
		results:Destroy()
	end
	setResultsOpen(true)
	results = Ui.new("Frame", {
		Name = "Results",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromOffset(460, 500),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.02,
		ZIndex = 10,
		Parent = resultsGui,
	})
	Ui.corner(results, 18)
	Ui.stroke(results, 3, C.Gold)
	Ui.new("UISizeConstraint", { MaxSize = Vector2.new(460, 500), Parent = results })
	Ui.label({
		Position = UDim2.fromOffset(20, 14),
		Size = UDim2.new(1, -40, 0, 32),
		Text = REASONS[r.reason] or "Run ended",
		TextColor3 = C.Red,
		ZIndex = 11,
		Parent = results,
	})
	-- рекорд: крупно NEW RECORD!, иначе лучший результат мелко
	local record = r.newBestTime or r.newBestDist
	local recLabel = Ui.label({
		Position = UDim2.fromOffset(20, 50),
		Size = UDim2.new(1, -40, 0, if record then 34 else 22),
		Font = if record then Enum.Font.GothamBlack else Enum.Font.GothamBold,
		Text = if record
			then "NEW RECORD!"
			else string.format(
				"Best: %s   %d m",
				Rules.formatTime(player:GetAttribute("TR_BestTime") or 0),
				player:GetAttribute("TR_BestDist") or 0
			),
		TextColor3 = if record then C.Gold else C.Dim,
		ZIndex = 11,
		Parent = results,
	})
	if record then
		Ui.stroke(recLabel, 2)
		local rs = Ui.new("UIScale", { Parent = recLabel })
		TweenService:Create(rs, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.08 }):Play()
	end
	local rows = {
		{ "Time", Rules.formatTime(r.time) .. (if r.newBestTime then "  NEW!" else "") },
		{ "Distance", r.meters .. " m" .. (if r.newBestDist then "  NEW!" else "") },
		{
			"Points × Style",
			string.format("%d × %.1f", r.points, r.mult)
				.. (if (r.banked or 0) > 0 then string.format(" + $%d", r.banked) else ""),
		},
	}
	for i, row in rows do
		local y = 92 + (i - 1) * 40
		Ui.label({
			Position = UDim2.fromOffset(28, y),
			Size = UDim2.new(0.5, -28, 0, 28),
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamBold,
			TextColor3 = C.Dim,
			Text = row[1],
			ZIndex = 11,
			Parent = results,
		})
		Ui.label({
			Position = UDim2.new(0.4, 0, 0, y),
			Size = UDim2.new(0.6, -28, 0, 28),
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = row[2],
			TextColor3 = if string.find(row[2], "NEW!") then C.Gold else C.Text,
			ZIndex = 11,
			Parent = results,
		})
	end
	Ui.label({
		Position = UDim2.fromOffset(20, 214),
		Size = UDim2.new(1, -40, 0, 46),
		Text = "+ $" .. r.money .. (if (r.moneyBoost or 0) > 0
			then string.format("  (+%d%%)", math.floor(r.moneyBoost * 100 + 0.5))
			else ""),
		TextColor3 = C.Gold,
		ZIndex = 11,
		Parent = results,
	})
	-- полоса до ближайшей покупки: зачем бежать ещё раз
	local goal, price = nextGoal()
	if goal and price then
		local money = player:GetAttribute("TR_Money") or 0
		local k = math.clamp(money / price, 0, 1)
		local bar = Ui.new("Frame", {
			Position = UDim2.fromOffset(28, 296),
			Size = UDim2.new(1, -56, 0, 16),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.4,
			ZIndex = 11,
			Parent = results,
		})
		Ui.corner(bar, 8)
		local fill = Ui.new("Frame", {
			Size = UDim2.fromScale(math.max(k, 0.03), 1),
			BackgroundColor3 = if k >= 1 then C.Green else Color3.fromRGB(110, 200, 255),
			ZIndex = 12,
			Parent = bar,
		})
		Ui.corner(fill, 8)
		Ui.label({
			Position = UDim2.fromOffset(28, 268),
			Size = UDim2.new(1, -56, 0, 24),
			Font = Enum.Font.GothamBold,
			Text = if k >= 1
				then string.format("%s: you can buy it in the SHOP!", goal)
				else string.format("%s: $%d more", goal, price - money),
			TextColor3 = if k >= 1 then C.Green else C.Text,
			ZIndex = 11,
			Parent = results,
		})
	end
	-- главная кнопка: сразу новый забег (пробел или Enter); маленькая: в лобби
	local again = button({
		Name = "RunAgain",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -78),
		Size = UDim2.fromOffset(300, 78),
		Text = "RUN AGAIN",
		ZIndex = 11,
		Parent = results,
	}, C.Gold)
	local as = Ui.new("UIScale", { Parent = again })
	TweenService:Create(as, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.05 }):Play()
	again.Activated:Connect(runAgain)
	local lobby = button({
		Name = "ToLobby",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(150, 46),
		Text = "Lobby",
		ZIndex = 11,
		Parent = results,
	}, Color3.fromRGB(170, 175, 190))
	lobby.Activated:Connect(closeResults)
	local sc = Ui.new("UIScale", { Scale = 0.6, Parent = results })
	TweenService
		:Create(
			sc,
			TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		:Play()
end

function LobbyUi.start()
	build()
	Net.event("Result").OnClientEvent:Connect(showResults)
	local function refreshVisible()
		lobbyRoot.Visible = not State.onTrack()
		if State.onTrack() and results then
			closeResults()
		end
	end
	player:GetAttributeChangedSignal("TR_State"):Connect(refreshVisible)
	refreshVisible()
	-- Enter в лобби = Begin (удобно на клавиатуре)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if State.onTrack() then
			return
		end
		local k = input.KeyCode
		if results and results.Parent then
			-- на итогах пробел или Enter = ещё раз
			if k == Enum.KeyCode.Space or k == Enum.KeyCode.Return then
				runAgain()
			end
		elseif k == Enum.KeyCode.Return then
			Net.event("Begin"):FireServer()
		end
	end)
end

return LobbyUi
