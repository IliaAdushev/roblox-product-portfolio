--!strict
-- Интерфейс как в Mordhau: внизу одна полоса (слева жёлтая стамина, справа красное здоровье),
-- над ней имя цели, справа вверху килфид, в центре маленький прицел.
-- Плюс для Roblox: подсказка угла удара у прицела, подсказки управления (H), таблица (Tab).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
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
local YELLOW = Color3.fromRGB(214, 176, 52)
local RED = Color3.fromRGB(176, 30, 28)
local DARK = Color3.fromRGB(16, 14, 12)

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
		TextColor3 = Color3.fromRGB(235, 228, 214),
		TextStrokeTransparency = 0.5,
		TextSize = 16,
	}, parent) :: TextLabel
	for k, v in props do
		(t :: any)[k] = v
	end
	return t
end

-- ===== Полоса здоровья и стамины =====
local staminaFill: Frame
local healthFill: Frame
local staminaText: TextLabel
local healthText: TextLabel
local targetName: TextLabel
local crosshair: Frame
local angleArrow: Frame
local feedList: Frame
local noticeLabel: TextLabel
local helpPanel: Frame
local board: Frame
local hitMarker: Frame
local vignette: ImageLabel

local function buildBars()
	local holder = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -34),
		Size = UDim2.fromOffset(520, 18),
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
	}, gui) :: Frame
	make("UIStroke", { Color = Color3.fromRGB(60, 52, 40), Thickness = 1.5 }, holder)
	-- стамина слева (растёт от центра влево)
	local left = make("Frame", { Size = UDim2.new(0.5, -22, 1, -4), Position = UDim2.fromOffset(2, 2), BackgroundTransparency = 1, ClipsDescendants = true }, holder) :: Frame
	staminaFill = make("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(1, 1), BackgroundColor3 = YELLOW, BorderSizePixel = 0 }, left)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 225, 120), Color3.fromRGB(170, 130, 30)) }, staminaFill)
	local right = make("Frame", { AnchorPoint = Vector2.new(1, 0), Size = UDim2.new(0.5, -22, 1, -4), Position = UDim2.new(1, -2, 0, 2), BackgroundTransparency = 1, ClipsDescendants = true }, holder) :: Frame
	healthFill = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = RED, BorderSizePixel = 0 }, right)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(220, 60, 50), Color3.fromRGB(120, 16, 14)) }, healthFill)
	staminaText = text({ Size = UDim2.fromOffset(40, 18), Position = UDim2.new(0.5, -40, 0, 0), Text = "100", TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = YELLOW, TextSize = 14 }, holder)
	healthText = text({ Size = UDim2.fromOffset(40, 18), Position = UDim2.new(0.5, 2, 0, 0), Text = "100", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 120, 110), TextSize = 14 }, holder)
	targetName = text({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -6), Size = UDim2.fromOffset(400, 22), Text = "", TextSize = 18 }, holder)
end

local function buildCrosshair()
	crosshair = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4, 4), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.25, BorderSizePixel = 0 }, gui)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, crosshair)
	-- подсказка угла: короткая черта, показывает откуда пойдёт удар
	angleArrow = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(2, 18), BackgroundColor3 = Color3.fromRGB(255, 236, 200), BackgroundTransparency = 0.45, BorderSizePixel = 0 }, gui)
	hitMarker = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Rotation = 45 }, gui)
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
	hitMarker.Visible = false
	vignette = make("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = "rbxasset://textures/ui/TopBar/WhiteOverlayAsset.png",
		ImageColor3 = Color3.fromRGB(120, 0, 0),
		ImageTransparency = 1,
		ZIndex = 0,
	}, gui)
end

-- ===== Килфид =====
local function buildFeed()
	feedList = make("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(380, 300), BackgroundTransparency = 1 }, gui)
	make("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, feedList)
end

local feedOrder = 0
local function addFeed(data: { [string]: any })
	feedOrder += 1
	local row = make("Frame", { Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = DARK, BackgroundTransparency = 0.35, BorderSizePixel = 0, LayoutOrder = feedOrder }, feedList) :: Frame
	make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, row)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6) }, row)
	local me = player.DisplayName
	local function name(n: string?, color: Color3)
		text({ Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, Text = n or "", TextColor3 = if n == me then Color3.fromRGB(255, 230, 140) else color, TextSize = 15 }, row)
	end
	if data.killer then
		name(data.killer, Color3.fromRGB(230, 120, 110))
		text({ Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, Text = "[" .. (data.weapon or "?") .. (if data.head then ", голова" else "") .. "]", TextColor3 = Color3.fromRGB(200, 190, 170), FontFace = FONT_REG, TextSize = 14 }, row)
	else
		text({ Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, Text = "RIP", TextColor3 = Color3.fromRGB(200, 190, 170), TextSize = 14 }, row)
	end
	name(data.victim, Color3.fromRGB(130, 160, 230))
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

-- ===== Подсказки =====
local noticeToken = 0
function Hud.notice(msg: string, color: Color3?, duration: number?)
	noticeToken += 1
	local token = noticeToken
	noticeLabel.Text = msg
	noticeLabel.TextColor3 = color or Color3.fromRGB(240, 230, 210)
	noticeLabel.TextTransparency = 0
	noticeLabel.TextStrokeTransparency = 0.4
	task.delay(duration or 1.2, function()
		if token == noticeToken then
			TweenService:Create(noticeLabel, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local HELP = [[
<b>ЛКМ</b>  удар: поведи мышью и кликни, направление = откуда пойдёт удар
<b>Колёсико / СКМ / R</b>  укол
<b>ПКМ</b>  парирование (смотри на удар!)    <b>ПКМ сразу после парирования, потом ЛКМ</b>  рипост
<b>Q</b>  финт (отмена замаха)    <b>Укол во время замаха</b>  морф
<b>Тот же удар, что у врага, в момент его удара</b>  чамбер
<b>ЛКМ во время своего удара</b>  комбо    <b>F</b>  пинок
<b>Shift</b>  бег    <b>C</b>  присед    <b>Пробел</b>  прыжок (10 стамины)
<b>V</b>  вид от 3-го лица    <b>B</b>  снаряжение    <b>Tab</b>  таблица    <b>H</b>  скрыть подсказку
Крути камеру во время удара: в сторону удара ускоряет (accel), от удара замедляет (drag)]]

local function buildHelp()
	helpPanel = make("Frame", { Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(470, 170), BackgroundColor3 = DARK, BackgroundTransparency = 0.35, BorderSizePixel = 0 }, gui)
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
	noticeLabel = text({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.62, 0), Size = UDim2.fromOffset(500, 34), Text = "", TextSize = 24, TextTransparency = 1, TextStrokeTransparency = 1 }, gui)
end

-- ===== Таблица (Tab) =====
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

local function update()
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not humanoid then
		return
	end
	local stamina = (char:GetAttribute(State.Attr.Stamina) or 100) :: number
	staminaFill.Size = UDim2.fromScale(math.clamp(stamina / 100, 0, 1), 1)
	healthFill.Size = UDim2.fromScale(math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1), 1)
	staminaText.Text = tostring(math.floor(stamina))
	healthText.Text = tostring(math.ceil(humanoid.Health))
	-- мигает, если стамины мало (скоро выбьют оружие)
	staminaFill.BackgroundTransparency = if stamina < 25 then 0.3 + 0.3 * math.sin(os.clock() * 10) else 0
	vignette.ImageTransparency = 1 - math.clamp((1 - humanoid.Health / humanoid.MaxHealth) * 0.6, 0, 0.5)

	-- имя цели
	local tagged = CollectionService:GetTagged(State.Tag)
	local list = {}
	for _, m in tagged do
		if m ~= char then
			table.insert(list, m)
		end
	end
	aimParams.FilterDescendantsInstances = list
	local cam = workspace.CurrentCamera
	local res = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 40, aimParams)
	local name = ""
	if res then
		local m = res.Instance:FindFirstAncestorOfClass("Model")
		while m and not CollectionService:HasTag(m, State.Tag) do
			m = m:FindFirstAncestorOfClass("Model")
		end
		if m then
			local team = m:GetAttribute(State.Attr.Team)
			local friendly = team == char:GetAttribute(State.Attr.Team) and team ~= "FFA"
			name = (if friendly then "СОЮЗНИК  " else "ВРАГ  ") .. tostring(m:GetAttribute(State.Attr.Name) or m.Name)
			targetName.TextColor3 = if friendly then Color3.fromRGB(140, 170, 240) else Color3.fromRGB(235, 120, 110)
		end
	end
	targetName.Text = name

	-- подсказка угла удара
	local snap = LocalState.snapshot(char)
	local show = Controls.ShowAngleIndicator and snap.phase == "Idle" and humanoid.Health > 0
	angleArrow.Visible = show
	if show then
		local a = InputController.currentAngle()
		angleArrow.Rotation = a
		local r = math.rad(a)
		angleArrow.Position = UDim2.new(0.5, math.sin(r) * 10, 0.5, -math.cos(r) * 10)
	end
	crosshair.BackgroundColor3 = if snap.phase == "Parry" then Color3.fromRGB(255, 220, 120) else Color3.new(1, 1, 1)
end

function Hud.start()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	gui = make("ScreenGui", { Name = "FeudalHud", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui")) :: ScreenGui
	buildBars()
	buildCrosshair()
	buildFeed()
	buildHelp()
	buildBoard()

	Net.event("Feed").OnClientEvent:Connect(addFeed)
	Net.event("Notice").OnClientEvent:Connect(function(msg)
		Hud.notice(tostring(msg))
	end)
	Fx.Event:connect(function(kind)
		if kind == "HitMarker" then
			hitMarker.Visible = true
			task.delay(0.12, function()
				hitMarker.Visible = false
			end)
		elseif kind == "Parried" then
			Hud.notice("Парирование! Бей в ответ (рипост)", Color3.fromRGB(255, 220, 120), 0.9)
		elseif kind == "GotParried" then
			Hud.notice("Тебя отпарировали", Color3.fromRGB(230, 180, 160), 0.8)
		elseif kind == "Chambered" then
			Hud.notice("Чамбер!", Color3.fromRGB(255, 240, 160), 0.9)
		elseif kind == "Disarmed" then
			Hud.notice("Оружие выбито! (кончилась стамина) Подбери: E", Color3.fromRGB(255, 120, 100), 2)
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
