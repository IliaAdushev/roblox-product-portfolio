-- Экран забега:
--  * сверху: время забега и метры
--  * внизу по центру СПИДОМЕТР: крупная скорость (км/ч) и полоса разгона. Это главный элемент экрана
--    (столп «скорость превыше всего»); на скорости цифра теплеет, полная полоса пульсирует
--  * над ним мелко комбо: «ранг  очки × множитель» и цепочка «Jump + Jump + ...» (деньги = метры × множитель)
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

-- спидометр: ширина и на какой настоящей скорости (stud/с, на экране ×3) полоса полная (дальше она пульсирует, цифра растёт без потолка)
local SPEEDO_W = 210
local SPEED_FULL = 70

local gui: Frame
local root: Frame
local timeLabel: TextLabel
local distLabel: TextLabel
local speedLabel: TextLabel
local speedFill: Frame
local speedGlow: UIStroke
local comboLabel: TextLabel
local chainLabel: TextLabel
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

	-- спидометр внизу по центру (на телефоне между кнопками)
	local speedo = Ui.new("Frame", {
		Name = "Speedo",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(SPEEDO_W, 112),
		BackgroundTransparency = 1,
		Parent = root,
	})
	speedLabel = Ui.label({
		Name = "Speed",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, 0, 0, 80),
		Text = "60",
		Parent = speedo,
	})
	Ui.stroke(speedLabel, 4)
	local speedBar = Ui.new("Frame", {
		Name = "Bar",
		Position = UDim2.fromOffset(0, 84),
		Size = UDim2.new(1, 0, 0, 12),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Parent = speedo,
	})
	Ui.corner(speedBar, 6)
	speedGlow = Ui.stroke(speedBar, 2, Color3.fromRGB(240, 240, 245))
	speedFill = Ui.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = speedBar,
	})
	Ui.corner(speedFill, 6)
	Ui.new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(235, 245, 255)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(90, 210, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 150, 50)),
		}),
		Parent = speedFill,
	})
	local unit = Ui.label({
		Name = "Unit",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 97),
		Size = UDim2.new(1, 0, 0, 15),
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Dim,
		Text = "KM/H",
		Parent = speedo,
	})
	Ui.stroke(unit, 1.5)

	-- комбо мелко над спидометром: деньги считаются от множителя, но это не главное на экране
	comboLabel = Ui.label({
		Name = "Combo",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -138),
		Size = UDim2.fromOffset(260, 24),
		TextColor3 = C.Gold,
		RichText = true,
		Text = "",
		Parent = root,
	})
	Ui.stroke(comboLabel, 2)
	chainLabel = Ui.label({
		Name = "Chain",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -164),
		Size = UDim2.fromOffset(420, 16),
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Dim,
		Text = "",
		Parent = root,
	})
	Ui.stroke(chainLabel, 1.5)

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

	countdown = Ui.label({
		Name = "Countdown",
		AnchorPoint = Vector2.new(0, 0.5),
		-- под названием локации и «Get ready» (Scenery): 0.3 + 62 px, отсчёт ниже, не налезает
		Position = UDim2.new(0.5, -150, 0.3, 150),
		Size = UDim2.fromOffset(300, 110),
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
	-- деньги, зафиксированные при стане: не сгорают, показываем их зелёным в конце строки
	local banked = player:GetAttribute("TR_Banked") or 0
	local saved = if banked > 0 then string.format('   <font color="#7CFF8A">+$%d</font>', banked) else ""
	if actions == 0 then
		comboLabel.Text = if banked > 0 then string.format('<font color="#7CFF8A">$%d saved</font>', banked) else ""
		chainLabel.Text = ""
		lastRank = ""
		return
	end
	local bankedStuds = player:GetAttribute("TR_BankedStuds") or 0
	local points = Rules.points(math.max(0, State.progress())) - Rules.points(bankedStuds)
	local r = Rules.rank(mult)
	-- ранг только маленькой цветной буквой в начале строки (без «Dull» и прочих подписей)
	comboLabel.Text = string.format(
		'<font color="#%s">%s</font>   %d  ×  %.1f%s',
		r.color:ToHex(),
		r.name,
		math.max(0, points),
		mult,
		saved
	)
	local chain = player:GetAttribute("TR_Chain") or ""
	if actions > Config.Style.ChainShown then
		chain = "... + " .. chain
	end
	chainLabel.Text = chain
	if r.name ~= lastRank then
		if lastRank ~= "" and r.min > Rules.rank(0).min then
			Sfx.play("RankUp") -- ранг вырос (сбрасывается он только в пусто при стане)
			pop(comboLabel)
		end
		lastRank = r.name
	end
end

local shownSpeed = 0
local function refreshSpeed()
	local speed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
	-- на экране «крутые» цифры: stud/с × ShownMult (старт 60). Полоса считается от настоящей скорости
	local n = math.floor(speed * Config.Move.ShownMult + 0.5)
	-- цифра подпрыгивает, когда перешла очередной десяток (скорость растёт почти непрерывно)
	if shownSpeed > 0 and n // 10 > shownSpeed // 10 then
		pop(speedLabel)
	end
	shownSpeed = n
	speedLabel.Text = tostring(n)
	local base = Config.Move.BaseSpeed
	local k = math.clamp((speed - base) / (SPEED_FULL - base), 0, 1)
	speedFill.Size = UDim2.fromScale(math.max(k, 0.04), 1)
	-- цифра теплеет: белая -> голубая -> оранжевая
	local cool = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(120, 225, 255), math.min(1, k * 2))
	speedLabel.TextColor3 = cool:Lerp(Color3.fromRGB(255, 170, 60), math.max(0, k * 2 - 1))
	-- полная полоса: рамка пульсирует
	local hot = if k >= 1 then 0.5 + 0.5 * math.sin(os.clock() * 9) else 0
	speedGlow.Color = Color3.fromRGB(240, 240, 245):Lerp(Color3.fromRGB(255, 170, 60), hot)
	speedGlow.Thickness = 2 + 2 * hot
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
		refreshSpeed()
		refreshStyle()
		local surges = player:GetAttribute("TR_Surge") or 0
		surgeLabel.Visible = false -- рывки Surge теперь значком R внизу слева (Abilities)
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
