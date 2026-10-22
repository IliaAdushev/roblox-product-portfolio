--!strict
-- Интерфейс как в Mordhau:
--   * внизу по центру одна тонкая полоса: слева жёлтая стамина, справа красное здоровье, цифры посередине,
--     потерянное здоровье/стамина видны светлой "тенью", которая догоняет;
--   * над полосой цель: "ВРАГ" / "СОЮЗНИК" мелко и имя крупно;
--   * справа вверху килфид, слева внизу чат;
--   * у прицела маленькая стрелка направления удара (задаётся последним движением мыши);
--   * после смерти: кто убил и через сколько возрождение.
-- Плюс для Roblox: подсказка по клавишам (H), таблица (Tab).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controls = require(Shared.Config.Controls)
local Net = require(Shared.Net)
local State = require(Shared.Combat.State)

local Fx = require(script.Parent.Fx)
local InputController = require(script.Parent.InputController)
local LocalState = require(script.Parent.LocalState)

local Hud = {}

local player = Players.LocalPlayer
local gui: ScreenGui

local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local FONT_REG = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular)
local FONT_CAPS = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Medium)
local YELLOW = Color3.fromRGB(222, 182, 48)
local RED = Color3.fromRGB(178, 26, 22)
local DARK = Color3.fromRGB(14, 12, 10)
local TEXT = Color3.fromRGB(236, 228, 212)
local ENEMY = Color3.fromRGB(226, 70, 60)
local ALLY = Color3.fromRGB(110, 150, 235)

local function make<T>(className: string, props: { [string]: any }, parent: Instance?): T
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst :: any
end

local function text(props: { [string]: any }, parent: Instance): TextLabel
	local t = make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		TextColor3 = TEXT,
		TextStrokeTransparency = 0.55,
		TextSize = 16,
	}, parent) :: TextLabel
	for k, v in props do
		(t :: any)[k] = v
	end
	return t
end

-- ===== Полоса здоровья и стамины =====
local barHolder: Frame
local staminaFill: Frame
local staminaGhost: Frame
local healthFill: Frame
local healthGhost: Frame
local staminaText: TextLabel
local healthText: TextLabel
local targetTag: TextLabel
local targetName: TextLabel
local shownHealth = 100
local shownStamina = 100

local function buildBars()
	barHolder = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -30),
		Size = UDim2.new(0.38, 0, 0, 14),
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
	}, gui) :: Frame
	make("UISizeConstraint", { MinSize = Vector2.new(320, 14), MaxSize = Vector2.new(700, 14) }, barHolder)
	make("UIStroke", { Color = Color3.fromRGB(70, 60, 46), Thickness = 1 }, barHolder)
	-- стамина слева: растёт от центра влево
	local left = make("Frame", { Size = UDim2.new(0.5, -26, 1, -4), Position = UDim2.fromOffset(2, 2), BackgroundTransparency = 1, ClipsDescendants = true }, barHolder) :: Frame
	staminaGhost = make("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 240, 190), BackgroundTransparency = 0.35, BorderSizePixel = 0 }, left)
	staminaFill = make("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(1, 1), BackgroundColor3 = YELLOW, BorderSizePixel = 0 }, left)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 226, 120), Color3.fromRGB(176, 132, 26)) }, staminaFill)
	-- здоровье справа: растёт от центра вправо
	local right = make("Frame", { AnchorPoint = Vector2.new(1, 0), Size = UDim2.new(0.5, -26, 1, -4), Position = UDim2.new(1, -2, 0, 2), BackgroundTransparency = 1, ClipsDescendants = true }, barHolder) :: Frame
	healthGhost = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 210, 200), BackgroundTransparency = 0.3, BorderSizePixel = 0 }, right)
	healthFill = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = RED, BorderSizePixel = 0 }, right)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(226, 60, 48), Color3.fromRGB(112, 12, 10)) }, healthFill)
	-- цифры посередине
	staminaText = text({ AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(24, 14), Position = UDim2.new(0.5, -1, 0.5, 0), Text = "100", TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Color3.fromRGB(255, 226, 120), FontFace = FONT_CAPS, TextSize = 13 }, barHolder)
	healthText = text({ AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(24, 14), Position = UDim2.new(0.5, 3, 0.5, 0), Text = "100", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 140, 128), FontFace = FONT_CAPS, TextSize = 13 }, barHolder)
	-- цель
	targetTag = text({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -26), Size = UDim2.fromOffset(300, 14), Text = "", FontFace = FONT_CAPS, TextSize = 13, TextColor3 = ENEMY }, barHolder)
	targetName = text({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -6), Size = UDim2.fromOffset(400, 22), Text = "", TextSize = 19 }, barHolder)
end

-- ===== Прицел и стрелка направления удара =====
local crosshair: Frame
local arrow: TextLabel
local ticks: { Frame } = {}
local hitMarker: Frame
local vignette: ImageLabel
local hurtFlash: Frame

local ARROW_RADIUS = 20

local function buildCrosshair()
	crosshair = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4, 4), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.2, BorderSizePixel = 0 }, gui)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, crosshair)
	make("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.5, Thickness = 1 }, crosshair)
	-- еле заметные засечки возможных углов (±120 с шагом 30)
	for a = -120, 120, 30 do
		local r = math.rad(a)
		local t = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, math.sin(r) * ARROW_RADIUS, 0.5, -math.cos(r) * ARROW_RADIUS),
			Size = UDim2.fromOffset(2, 2),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.7,
			BorderSizePixel = 0,
		}, gui) :: Frame
		table.insert(ticks, t)
	end
	-- стрелка: стоит там, откуда пойдёт удар, и указывает, куда пойдёт клинок
	arrow = text({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(16, 16),
		Text = "▼",
		TextSize = 14,
		FontFace = FONT_REG,
		TextStrokeTransparency = 0.3,
		TextColor3 = Color3.new(1, 1, 1),
	}, gui)
	hitMarker = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Rotation = 45, Visible = false }, gui)
	for i = 0, 3 do
		local a = i * math.pi / 2
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, math.cos(a) * 9, 0.5, math.sin(a) * 9),
			Size = if i % 2 == 0 then UDim2.fromOffset(7, 2) else UDim2.fromOffset(2, 7),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
		}, hitMarker)
	end
	vignette = make("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = "rbxasset://textures/ui/TopBar/WhiteOverlayAsset.png",
		ImageColor3 = Color3.fromRGB(120, 0, 0),
		ImageTransparency = 1,
		ZIndex = 0,
	}, gui)
	hurtFlash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(150, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0 }, gui)
end

-- ===== Килфид =====
local feedList: Frame
local feedOrder = 0

local function buildFeed()
	feedList = make("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(420, 300), BackgroundTransparency = 1 }, gui)
	make("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, feedList)
end

local function addFeed(data: { [string]: any })
	feedOrder += 1
	local row = make("Frame", { Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = DARK, BackgroundTransparency = 0.45, BorderSizePixel = 0, LayoutOrder = feedOrder }, feedList) :: Frame
	make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, row)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	local mine = data.killerUserId == player.UserId or data.victimUserId == player.UserId
	if mine then
		make("UIStroke", { Color = Color3.fromRGB(220, 190, 110), Thickness = 1 }, row)
	end
	local order = 0
	local function part(str: string, color: Color3, font: Font, size: number)
		order += 1
		text({ Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, Text = str, TextColor3 = color, FontFace = font, TextSize = size, LayoutOrder = order }, row)
	end
	local myTeam = player.Character and player.Character:GetAttribute(State.Attr.Team)
	local function teamColor(team: any): Color3
		if team == "FFA" or team == nil then
			return ENEMY
		end
		return if team == myTeam then ALLY else ENEMY
	end
	if data.killer then
		part(data.killer, teamColor(data.killerTeam), FONT, 14)
		part(string.upper(data.weapon or "?") .. (if data.head then " ✦" else ""), Color3.fromRGB(205, 196, 176), FONT_CAPS, 13)
	else
		part("RIP", Color3.fromRGB(205, 196, 176), FONT_CAPS, 13)
	end
	part(data.victim or "?", teamColor(data.victimTeam), FONT, 14)
	task.delay(7, function()
		TweenService:Create(row, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		for _, c in row:GetChildren() do
			if c:IsA("TextLabel") then
				TweenService:Create(c, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			end
		end
		task.wait(0.55)
		row:Destroy()
	end)
	local rows = {}
	for _, c in feedList:GetChildren() do
		if c:IsA("Frame") then
			table.insert(rows, c)
		end
	end
	if #rows > 7 then
		rows[1]:Destroy()
	end
end

-- ===== Подсказки и экран смерти =====
local noticeLabel: TextLabel
local helpPanel: Frame
local deathPanel: Frame
local deathTitle: TextLabel
local deathTimer: TextLabel
local respawnAt = 0
local deathGrade: ColorCorrectionEffect

local noticeToken = 0
function Hud.notice(msg: string, color: Color3?, duration: number?)
	noticeToken += 1
	local token = noticeToken
	noticeLabel.Text = msg
	noticeLabel.TextColor3 = color or TEXT
	noticeLabel.TextTransparency = 0
	noticeLabel.TextStrokeTransparency = 0.4
	task.delay(duration or 1.2, function()
		if token == noticeToken then
			TweenService:Create(noticeLabel, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local HELP = [[
<b>Мышь + ЛКМ</b>  удар: веди мышью туда, куда пойдёт клинок (вниз = сверху, влево = справа налево). Стрелка у прицела
<b>Left Alt</b>  сменить сторону удара    <b>Колёсико / СКМ / R</b>  укол
<b>ПКМ</b>  парирование (лицом к врагу)    <b>сразу после него ЛКМ</b>  рипост
<b>Q</b>  финт    <b>укол во время замаха</b>  морф    <b>ЛКМ во время удара</b>  комбо
<b>тот же удар, что у врага, в момент его удара</b>  чамбер    <b>F</b>  пинок
<b>Shift</b>  бег  <b>C</b>  присед  <b>Пробел</b>  прыжок  <b>V</b>  3-е лицо  <b>B</b>  снаряжение  <b>Tab</b>  таблица  <b>H</b>  подсказка
Крути камеру во время удара: в сторону удара быстрее (accel), от удара медленнее (drag)]]

local function buildHelp()
	helpPanel = make("Frame", { Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(500, 150), BackgroundColor3 = DARK, BackgroundTransparency = 0.4, BorderSizePixel = 0 }, gui)
	make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingTop = UDim.new(0, 8), PaddingRight = UDim.new(0, 10) }, helpPanel)
	local scale = make("UIScale", {}, helpPanel) :: UIScale
	local function fit()
		local v = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(v.X / 1400, 0.55, 1)
	end
	fit()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	text({ Size = UDim2.fromScale(1, 1), Text = HELP, RichText = true, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, FontFace = FONT_REG, TextSize = 12, LineHeight = 1.1 }, helpPanel)
	task.delay(25, function()
		helpPanel.Visible = false
	end)
	noticeLabel = text({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.64), Size = UDim2.fromOffset(500, 30), Text = "", TextSize = 22, TextTransparency = 1, TextStrokeTransparency = 1 }, gui)

	deathPanel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.72), Size = UDim2.fromOffset(460, 70), BackgroundTransparency = 1, Visible = false }, gui)
	deathTitle = text({ Size = UDim2.new(1, 0, 0, 32), Text = "", TextSize = 24, TextColor3 = ENEMY, RichText = true }, deathPanel)
	deathTimer = text({ Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 0, 24), Text = "", FontFace = FONT_CAPS, TextSize = 18 }, deathPanel)
	deathGrade = make("ColorCorrectionEffect", { Name = "F_DeathGrade", Saturation = 0, Enabled = false }, Lighting)
end

local function showDeath(data: { [string]: any })
	deathPanel.Visible = true
	deathGrade.Enabled = true
	deathGrade.Saturation = 0
	TweenService:Create(deathGrade, TweenInfo.new(1.2), { Saturation = -0.8, TintColor = Color3.fromRGB(255, 225, 220) }):Play()
	if data.killer then
		deathTitle.Text = string.format("Тебя убил <b>%s</b>  [%s]", data.killer, data.weapon or "?")
	else
		deathTitle.Text = "Ты погиб"
	end
	respawnAt = os.clock() + 4
end

-- ===== Таблица (Tab) =====
local board: Frame

local function buildBoard()
	board = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(460, 320), BackgroundColor3 = DARK, BackgroundTransparency = 0.2, BorderSizePixel = 0, Visible = false }, gui)
	make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingTop = UDim.new(0, 10), PaddingRight = UDim.new(0, 12) }, board)
	make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, board)
end

local function refreshBoard()
	for _, c in board:GetChildren() do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	text({ Size = UDim2.new(1, 0, 0, 26), Text = "Игрок                          Убийства   Смерти", TextXAlignment = Enum.TextXAlignment.Left, TextSize = 17, LayoutOrder = 0 }, board)
	local rows = {}
	for _, p in Players:GetPlayers() do
		local ls = p:FindFirstChild("leaderstats")
		local k = ls and ls:FindFirstChild("Убийства") :: IntValue?
		local d = ls and ls:FindFirstChild("Смерти") :: IntValue?
		table.insert(rows, { name = p.DisplayName, k = if k then k.Value else 0, d = if d then d.Value else 0 })
	end
	table.sort(rows, function(a, b)
		return a.k > b.k
	end)
	for i, r in rows do
		text({ Size = UDim2.new(1, 0, 0, 22), Text = string.format("%-28s %8d %9d", r.name, r.k, r.d), FontFace = FONT_REG, TextXAlignment = Enum.TextXAlignment.Left, TextSize = 15, LayoutOrder = i }, board)
	end
end

-- ===== Каждый кадр =====
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Include

local function placeArrow(angle: number, color: Color3, transparency: number)
	local r = math.rad(angle)
	arrow.Position = UDim2.new(0.5, math.sin(r) * ARROW_RADIUS, 0.5, -math.cos(r) * ARROW_RADIUS)
	arrow.Rotation = angle
	arrow.TextColor3 = color
	arrow.TextTransparency = transparency
end

local function update(dt: number)
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not humanoid then
		return
	end
	local alive = humanoid.Health > 0
	local stamina = (char:GetAttribute(State.Attr.Stamina) or 100) :: number
	local health = humanoid.Health / humanoid.MaxHealth * 100
	staminaFill.Size = UDim2.fromScale(math.clamp(stamina / 100, 0, 1), 1)
	healthFill.Size = UDim2.fromScale(math.clamp(health / 100, 0, 1), 1)
	-- "тень" потерь догоняет с задержкой
	shownHealth = if health > shownHealth then health else shownHealth + (health - shownHealth) * math.min(1, dt * 2.5)
	shownStamina = if stamina > shownStamina then stamina else shownStamina + (stamina - shownStamina) * math.min(1, dt * 3)
	healthGhost.Size = UDim2.fromScale(math.clamp(shownHealth / 100, 0, 1), 1)
	staminaGhost.Size = UDim2.fromScale(math.clamp(shownStamina / 100, 0, 1), 1)
	staminaText.Text = tostring(math.floor(stamina))
	healthText.Text = tostring(math.ceil(math.max(0, humanoid.Health)))
	-- мигает, если стамины мало (скоро выбьют оружие)
	staminaFill.BackgroundTransparency = if stamina < 25 then 0.35 + 0.35 * math.sin(os.clock() * 10) else 0
	vignette.ImageTransparency = 1 - math.clamp((1 - health / 100) * 0.6, 0, 0.5)
	barHolder.Visible = alive

	-- цель
	local list = {}
	for _, m in CollectionService:GetTagged(State.Tag) do
		if m ~= char then
			table.insert(list, m)
		end
	end
	aimParams.FilterDescendantsInstances = list
	local cam = workspace.CurrentCamera
	local res = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 40, aimParams)
	local tag, name = "", ""
	if res and alive then
		local m = res.Instance:FindFirstAncestorOfClass("Model")
		while m and not CollectionService:HasTag(m, State.Tag) do
			m = m:FindFirstAncestorOfClass("Model")
		end
		if m then
			local team = m:GetAttribute(State.Attr.Team)
			local friendly = team == char:GetAttribute(State.Attr.Team) and team ~= "FFA"
			tag = if friendly then "СОЮЗНИК" else "ВРАГ"
			name = tostring(m:GetAttribute(State.Attr.Name) or m.Name)
			targetTag.TextColor3 = if friendly then ALLY else ENEMY
		end
	end
	targetTag.Text = tag
	targetName.Text = name

	-- стрелка направления удара
	local snap = LocalState.snapshot(char)
	local show = Controls.ShowAngleIndicator and alive
	arrow.Visible = show
	for _, t in ticks do
		t.Visible = show
	end
	if show then
		if snap.phase == "Windup" or snap.phase == "Release" then
			-- удар уже идёт: стрелка показывает выбранную сторону (укол = в центре)
			if snap.kind == "Stab" then
				arrow.Visible = false
			else
				placeArrow(snap.angle, Color3.fromRGB(255, 170, 70), 0)
			end
		elseif snap.phase == "Idle" then
			placeArrow(InputController.currentAngle(), Color3.new(1, 1, 1), 0.1)
		else
			placeArrow(InputController.currentAngle(), Color3.new(1, 1, 1), 0.6)
		end
	end
	crosshair.BackgroundColor3 = if snap.phase == "Parry" then Color3.fromRGB(255, 220, 120) else Color3.new(1, 1, 1)
	crosshair.Visible = alive

	-- экран смерти
	if alive then
		if deathPanel.Visible then
			deathPanel.Visible = false
			deathGrade.Enabled = false
		end
	elseif deathPanel.Visible then
		local left = math.max(0, respawnAt - os.clock())
		deathTimer.Text = string.format("Возрождение через %d", math.ceil(left))
	end
end

function Hud.start()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	-- чат слева внизу, как в Mordhau
	pcall(function()
		local cfg = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		if cfg then
			cfg.HorizontalAlignment = Enum.HorizontalAlignment.Left
			cfg.VerticalAlignment = Enum.VerticalAlignment.Bottom
			cfg.BackgroundTransparency = 0.6
		end
	end)
	gui = make("ScreenGui", { Name = "FeudalHud", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui")) :: ScreenGui
	buildBars()
	buildCrosshair()
	buildFeed()
	buildHelp()
	buildBoard()

	Net.event("Feed").OnClientEvent:Connect(function(data)
		addFeed(data)
		if data.victimUserId == player.UserId then
			showDeath(data)
		end
	end)
	Net.event("Notice").OnClientEvent:Connect(function(msg)
		Hud.notice(tostring(msg))
	end)
	Fx.Event:connect(function(kind)
		if kind == "HitMarker" then
			hitMarker.Visible = true
			task.delay(0.12, function()
				hitMarker.Visible = false
			end)
		elseif kind == "Hurt" then
			hurtFlash.BackgroundTransparency = 0.75
			TweenService:Create(hurtFlash, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		elseif kind == "Parried" then
			Hud.notice("Парирование! Бей в ответ", Color3.fromRGB(255, 220, 120), 0.8)
		elseif kind == "GotParried" then
			Hud.notice("Отпарировали", Color3.fromRGB(230, 180, 160), 0.7)
		elseif kind == "Chambered" then
			Hud.notice("Чамбер!", Color3.fromRGB(255, 240, 160), 0.9)
		elseif kind == "Disarmed" then
			Hud.notice("Оружие выбито! Подбери: E", Color3.fromRGB(255, 120, 100), 2)
		elseif kind == "Kicked" then
			Hud.notice("Пинок!", Color3.fromRGB(230, 200, 160), 0.6)
		elseif kind == "Clash" then
			Hud.notice("Клэш", Color3.fromRGB(240, 240, 220), 0.6)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Controls.Scoreboard then
			refreshBoard()
			board.Visible = true
		elseif input.KeyCode == Controls.Help then
			helpPanel.Visible = not helpPanel.Visible
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Controls.Scoreboard then
			board.Visible = false
		end
	end)
	RunService:BindToRenderStep("FeudalHud", Enum.RenderPriority.Last.Value, update)
end

return Hud
