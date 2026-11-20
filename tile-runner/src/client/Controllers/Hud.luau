-- Экран забега:
--  * сверху: время забега и метры, справа скорость
--  * внизу по центру комбо как в Tony Hawk: «очки × множитель», под ним цепочка «Jump + Jump + ...»
--  * сбоку большая буква ранга как в Devil May Cry (D ... SSS)
--  * отсчёт 3-2-1 перед стартом и красные края экрана, когда туман близко

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
local Sfx = require(script.Parent.Parent.Sfx)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)

local Hud = {}

local player = Players.LocalPlayer
local C = Ui.Colors

local gui: Frame
local root: Frame
local timeLabel: TextLabel
local distLabel: TextLabel
local speedLabel: TextLabel
local comboLabel: TextLabel
local chainLabel: TextLabel
local rankLabel: TextLabel
local rankTitle: TextLabel
local countdown: TextLabel
local vignette: ImageLabel
local fogBar: Frame
local surgeLabel: TextLabel

local function build()
	gui = Ui.screen({
		Name = "TR_Hud",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	vignette = Ui.new("ImageLabel", {
		Name = "FogVignette",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ImageTransparency = 1,
		Parent = gui,
	})
	-- красная рамка по краям (4 градиентные полосы)
	for _, side in { "Top", "Bottom", "Left", "Right" } do
		local horizontal = side == "Top" or side == "Bottom"
		local f = Ui.new("Frame", {
			Name = side,
			BackgroundColor3 = C.Red,
			BorderSizePixel = 0,
			Size = if horizontal then UDim2.fromScale(1, 0.18) else UDim2.fromScale(0.14, 1),
			Position = if side == "Bottom"
				then UDim2.fromScale(0, 0.82)
				elseif side == "Right" then UDim2.fromScale(0.86, 0)
				else UDim2.fromScale(0, 0),
			Parent = vignette,
		})
		local rot = ({ Top = 90, Bottom = -90, Left = 0, Right = 180 })[side]
		Ui.new("UIGradient", {
			Rotation = rot,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = f,
		})
	end
	vignette.ImageTransparency = 1

	root = Ui.new(
		"Frame",
		{ Name = "Run", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui }
	)

	timeLabel = Ui.label({
		Name = "Time",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 52),
		Size = UDim2.fromOffset(240, 54),
		Text = "0:00",
		Parent = root,
	})
	Ui.stroke(timeLabel, 3)
	distLabel = Ui.label({
		Name = "Dist",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 104),
		Size = UDim2.fromOffset(240, 30),
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Dim,
		Text = "0 m",
		Parent = root,
	})
	Ui.stroke(distLabel, 2)

	-- полоска «насколько близко туман» под временем
	local barBack = Ui.new("Frame", {
		Name = "FogBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 140),
		Size = UDim2.fromOffset(220, 8),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		Parent = root,
	})
	Ui.corner(barBack, 4)
	fogBar = Ui.new("Frame", {
		Size = UDim2.fromScale(0.5, 1),
		BackgroundColor3 = Color3.fromRGB(220, 220, 230),
		BorderSizePixel = 0,
		Parent = barBack,
	})
	Ui.corner(fogBar, 4)

	speedLabel = Ui.label({
		Name = "Speed",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 56),
		Size = UDim2.fromOffset(200, 40),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "16",
		Parent = root,
	})
	Ui.stroke(speedLabel, 2)

	comboLabel = Ui.label({
		Name = "Combo",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -70),
		Size = UDim2.fromOffset(520, 56),
		TextColor3 = C.Gold,
		Text = "",
		Parent = root,
	})
	Ui.stroke(comboLabel, 3)
	chainLabel = Ui.label({
		Name = "Chain",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -36),
		Size = UDim2.fromOffset(760, 30),
		Font = Enum.Font.GothamBold,
		Text = "",
		Parent = root,
	})
	Ui.stroke(chainLabel, 2)

	-- накопленные рывки (на телефоне вместо этого кнопка SURGE)
	surgeLabel = Ui.label({
		Name = "Surge",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 28, 1, -40),
		Size = UDim2.fromOffset(260, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(120, 230, 255),
		Text = "",
		Visible = false,
		Parent = root,
	})
	Ui.stroke(surgeLabel, 3)

	rankLabel = Ui.label({
		Name = "Rank",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -36, 0.5, 72), -- ниже полоски игроков (RaceBar)
		Size = UDim2.fromOffset(170, 130),
		Text = "",
		Parent = root,
	})
	Ui.stroke(rankLabel, 4)
	rankTitle = Ui.label({
		Name = "RankTitle",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -36, 0.5, 138),
		Size = UDim2.fromOffset(240, 28),
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = root,
	})
	Ui.stroke(rankTitle, 2)

	countdown = Ui.label({
		Name = "Countdown",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(300, 160),
		Text = "",
		Visible = false,
		Parent = gui,
	})
	Ui.stroke(countdown, 5)
end

local lastRank = ""
local function pop(label: TextLabel)
	local s = label:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", { Parent = label })
	s.Scale = 1.35
	TweenService
		:Create(
			s,
			TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		:Play()
end

local function refreshStyle()
	local actions = player:GetAttribute("TR_Actions") or 0
	local mult = player:GetAttribute("TR_Mult") or 1
	if actions == 0 then
		comboLabel.Text = ""
		chainLabel.Text = ""
		rankLabel.Text = ""
		rankTitle.Text = ""
		lastRank = ""
		return
	end
	local points = Rules.points(math.max(0, State.progress()))
	comboLabel.Text = string.format("%d  ×  %.1f", points, mult)
	local chain = player:GetAttribute("TR_Chain") or ""
	if actions > Config.Style.ChainShown then
		chain = "... + " .. chain
	end
	chainLabel.Text = chain
	local r = Rules.rank(mult)
	rankLabel.Text = r.name
	rankLabel.TextColor3 = r.color
	rankTitle.Text = r.title
	rankTitle.TextColor3 = r.color
	if r.name ~= lastRank then
		if lastRank ~= "" and r.min > Rules.rank(0).min then
			Sfx.play("RankUp") -- ранг вырос (сбрасывается он только в пусто при стане)
		end
		lastRank = r.name
		pop(rankLabel)
	end
end

local function runCountdown()
	countdown.Visible = true
	for i = Config.CountdownSeconds, 1, -1 do
		if State.get() ~= "countdown" then
			break
		end
		countdown.Text = tostring(i)
		pop(countdown)
		task.wait(1)
	end
	countdown.Text = "RUN!"
	pop(countdown)
	task.wait(0.6)
	countdown.Visible = false
end

function Hud.start()
	build()
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		if State.get() == "countdown" then
			task.spawn(runCountdown)
		end
	end)
	player:GetAttributeChangedSignal("TR_Actions"):Connect(function()
		pop(comboLabel)
	end)
	RunService.RenderStepped:Connect(function()
		local on = State.onTrack()
		root.Visible = on
		if not on then
			vignette.ImageTransparency = 1
			for _, f in vignette:GetChildren() do
				(f :: Frame).BackgroundTransparency = 1
			end
			return
		end
		local pp = State.progress()
		timeLabel.Text = Rules.formatTime(State.elapsed())
		distLabel.Text = Rules.meters(math.max(0, pp)) .. " m"
		speedLabel.Text =
			string.format("%d", player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed)
		refreshStyle()
		local surges = player:GetAttribute("TR_Surge") or 0
		surgeLabel.Visible = surges > 0 and not State.touchMode
		surgeLabel.Text = string.rep("⚡", surges) .. "  SURGE [R]"

		-- туман: полоска и красные края
		local gap = if State.running() then pp - State.fogP() else Config.Fog.StartGap
		local warn = Config.Fog.WarnDistance
		fogBar.Size = UDim2.fromScale(math.clamp(gap / (warn * 2), 0, 1), 1)
		fogBar.BackgroundColor3 = if gap < warn then C.Red else Color3.fromRGB(220, 220, 230)
		local danger = math.clamp(1 - gap / warn, 0, 1)
		local pulse = 0.85 + 0.15 * math.sin(os.clock() * 10)
		for _, f in vignette:GetChildren() do
			(f :: Frame).BackgroundTransparency = 1 - danger * 0.75 * pulse
		end
	end)
end

return Hud
