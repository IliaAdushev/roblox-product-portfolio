-- Экран лобби: большая кнопка BEGIN внизу, деньги и рекорды слева сверху, настройки (автобег).
-- И экран итогов после смерти: время, дистанция, очки × стиль = деньги, новый рекорд.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local Rules = require(Shared.Rules)

local LobbyUi = {}

local player = Players.LocalPlayer
local C = Ui.Colors

local gui: ScreenGui
local lobbyRoot: Frame
local moneyLabel: TextLabel
local bestLabel: TextLabel
local autoButton: TextButton
local results: Frame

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
	autoButton.BackgroundColor3 = if on then C.Green else Color3.fromRGB(150, 155, 170)
end

local function build()
	gui = Ui.new("ScreenGui", {
		Name = "TR_Lobby",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 5,
		Parent = player:WaitForChild("PlayerGui"),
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
	}, C.Dim)
	autoButton.Activated:Connect(function()
		local on = player:GetAttribute("TR_AutoRun") == true
		Net.event("Setting"):FireServer("AutoRun", not on)
	end)

	Ui.label({
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -146),
		Size = UDim2.fromOffset(600, 26),
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Dim,
		Text = "W run   A/D strafe   Space jump   Run along walls over chasms   Jump over hazards",
		Parent = lobbyRoot,
	})

	for _, a in { "TR_Money", "TR_BestTime", "TR_BestDist", "TR_AutoRun" } do
		player:GetAttributeChangedSignal(a):Connect(refreshStats)
	end
	refreshStats()
end

local REASONS = {
	fall = "You fell into the abyss",
	fog = "The fog caught you",
	lava = "You fell into the lava",
	asphalt = "You touched the asphalt",
	reset = "Run ended",
	left = "Run ended",
}

local function showResults(r)
	if results then
		results:Destroy()
	end
	results = Ui.new("Frame", {
		Name = "Results",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(440, 400),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.08,
		ZIndex = 10,
		Parent = gui,
	})
	Ui.corner(results, 18)
	Ui.stroke(results, 3, C.Gold)
	Ui.new("UISizeConstraint", { MaxSize = Vector2.new(440, 400), Parent = results })
	Ui.label({
		Position = UDim2.fromOffset(20, 16),
		Size = UDim2.new(1, -40, 0, 34),
		Text = REASONS[r.reason] or "Run ended",
		TextColor3 = C.Red,
		ZIndex = 11,
		Parent = results,
	})
	local rows = {
		{ "Time", Rules.formatTime(r.time) .. (if r.newBestTime then "  NEW BEST!" else "") },
		{ "Distance", r.meters .. " m" .. (if r.newBestDist then "  NEW BEST!" else "") },
		{ "Jumps", tostring(r.jumps) },
		{ "Points × Style", string.format("%d × %.1f", r.points, r.mult) },
	}
	for i, row in rows do
		local y = 66 + (i - 1) * 46
		Ui.label({
			Position = UDim2.fromOffset(28, y),
			Size = UDim2.new(0.5, -28, 0, 30),
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamBold,
			TextColor3 = C.Dim,
			Text = row[1],
			ZIndex = 11,
			Parent = results,
		})
		Ui.label({
			Position = UDim2.new(0.4, 0, 0, y),
			Size = UDim2.new(0.6, -28, 0, 30),
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = row[2],
			TextColor3 = if string.find(row[2], "NEW BEST") then C.Gold else C.Text,
			ZIndex = 11,
			Parent = results,
		})
	end
	Ui.label({
		Position = UDim2.fromOffset(20, 252),
		Size = UDim2.new(1, -40, 0, 50),
		Text = "+ $" .. r.money .. (if (r.moneyBoost or 0) > 0
			then string.format("  (+%d%%)", math.floor(r.moneyBoost * 100 + 0.5))
			else ""),
		TextColor3 = C.Gold,
		ZIndex = 11,
		Parent = results,
	})
	local ok = button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(220, 64),
		Text = "CONTINUE",
		ZIndex = 11,
		Parent = results,
	}, C.Gold)
	local box = results
	ok.Activated:Connect(function()
		box:Destroy()
	end)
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
			results:Destroy()
			results = nil :: any
		end
	end
	player:GetAttributeChangedSignal("TR_State"):Connect(refreshVisible)
	refreshVisible()
	-- Enter в лобби = Begin (удобно на клавиатуре)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if
			input.KeyCode == Enum.KeyCode.Return
			and not State.onTrack()
			and not (results and results.Parent)
		then
			Net.event("Begin"):FireServer()
		end
	end)
end

return LobbyUi
