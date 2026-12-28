--!strict
-- Главное меню. Показывается при входе и по клавише M.
-- На фоне идёт настоящий матч этого сервера: камера медленно кружит вокруг места, где сейчас дерутся.
--   Главный экран: Играть / Тест зона / Арсенал / Настройки и строка "что сейчас идёт".
--   После "Играть" или "Тест зона": выбор класса и кнопка "В бой".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Classes = require(Shared.Config.Classes)
local RoundsConfig = require(Shared.Config.Rounds)
local WeaponStats = require(Shared.Combat.WeaponStats)
local Attr = require(Shared.Combat.Attr)
local Net = require(Shared.Net)

local Settings = require(script.Parent.Settings)
local Arsenal = require(script.Parent.Arsenal)
local AutoScale = require(script.Parent.AutoScale)
local UiStyle = require(script.Parent.UiStyle)

local Menu = {}

local player = Players.LocalPlayer
local lobbyRemote = Net.lobby()

local ACCENT = Color3.fromRGB(255, 196, 60)
-- Облёт: скорость (радиан в секунду) и плавность, с которой центр облёта догоняет бой.
local ORBIT_SPEED = 0.06
local ORBIT_FOLLOW = 0.8

local gui: ScreenGui
local mainScreen: Frame
local classScreen: Frame
local goButton: TextButton
local infoText: TextLabel
local currencyText: TextLabel
local cards: { [string]: TextButton } = {}
local selected = Classes.Default
local pendingAction = "Play" -- куда идём после выбора класса: "Play" или "TestZone"
local wasOpen = false
local lastCharacter: Model? = nil
local characterSeenAt = 0
local orbitCenter: Vector3? = nil
local orbitRadius = 95
local nextStreamRequest = 0

function Menu.isOpen(): boolean
	return player:GetAttribute(Attr.Mode) ~= "Match" and player:GetAttribute(Attr.Mode) ~= "TestZone"
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(parent: Instance, value: string, size: number, font: Enum.Font?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = UiStyle.from(font or Enum.Font.GothamBold)
	t.TextSize = size
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Text = value
	t.TextWrapped = true
	t.Parent = parent
	return t
end

local function shadow(label: TextLabel)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Transparency = 0.4
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Parent = label
end

local function bigButton(parent: Instance, label: string, color: Color3, size: UDim2, position: UDim2, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = position
	b.AnchorPoint = Vector2.new(0.5, 0)
	b.BackgroundColor3 = color
	b.FontFace = UiStyle.from(Enum.Font.GothamBlack)
	b.TextSize = 24
	b.TextColor3 = UiStyle.Parchment
	b.Text = label
	b.AutoButtonColor = true
	b.Parent = parent
	corner(b, 8)
	-- тонкая золотая окантовка, как у старой книги
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = UiStyle.Gold
	stroke.Thickness = 1.5
	stroke.Transparency = 0.35
	stroke.Parent = b
	b.Activated:Connect(onClick)
	return b
end

local function refreshCards()
	for id, card in cards do
		local stroke = card:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Transparency = if id == selected then 0 else 1
		end
	end
end

local function showMain()
	mainScreen.Visible = true
	classScreen.Visible = false
end

local function showClasses(action: string)
	pendingAction = action
	goButton.Text = if action == "Play" then "В бой" else "В тест зону"
	goButton.BackgroundColor3 = if action == "Play" then Color3.fromRGB(128, 26, 26) else Color3.fromRGB(70, 52, 30)
	mainScreen.Visible = false
	classScreen.Visible = true
end

local function buildMain(root: Frame)
	mainScreen = Instance.new("Frame")
	mainScreen.BackgroundTransparency = 1
	mainScreen.Size = UDim2.fromScale(1, 1)
	mainScreen.Parent = root

	local title = text(mainScreen, "BLOCKY COMBAT", 64, Enum.Font.GothamBlack)
	title.Size = UDim2.new(1, 0, 0, 80)
	title.Position = UDim2.fromScale(0, 0.07)
	shadow(title)
	infoText = text(mainScreen, "", 20, Enum.Font.GothamBold)
	infoText.Size = UDim2.new(1, -40, 0, 30)
	infoText.Position = UDim2.new(0, 20, 0.07, 84)
	infoText.RichText = true
	shadow(infoText)

	local size = UDim2.fromOffset(230, 64)
	bigButton(mainScreen, "Играть", Color3.fromRGB(128, 26, 26), UDim2.fromOffset(500, 78), UDim2.fromScale(0.5, 0.66), function()
		showClasses("Play")
	end)
	bigButton(mainScreen, "Тест зона", Color3.fromRGB(44, 34, 26), size, UDim2.new(0.5, -245, 0.66, 92), function()
		showClasses("TestZone")
	end)
	bigButton(mainScreen, "Арсенал", Color3.fromRGB(44, 34, 26), size, UDim2.new(0.5, 0, 0.66, 92), function()
		Arsenal.open()
	end)
	bigButton(mainScreen, "Настройки", Color3.fromRGB(44, 34, 26), size, UDim2.new(0.5, 245, 0.66, 92), function()
		Settings.open()
	end)
	local hint = text(mainScreen, "Сзади идёт настоящий бой на этом сервере. Играть = зайти в него. Тест зона = отдельная площадка для тренировки.", 15, Enum.Font.GothamMedium)
	hint.Size = UDim2.new(1, -40, 0, 22)
	hint.Position = UDim2.new(0, 20, 0.66, 168)
	hint.TextTransparency = 0.15
	shadow(hint)
end

local function buildClasses(root: Frame)
	classScreen = Instance.new("Frame")
	classScreen.BackgroundTransparency = 1
	classScreen.Size = UDim2.fromScale(1, 1)
	classScreen.Visible = false
	classScreen.Parent = root

	local title = text(classScreen, "Выбери класс", 40, Enum.Font.GothamBlack)
	title.Size = UDim2.new(1, 0, 0, 60)
	title.Position = UDim2.fromScale(0, 0.12)
	shadow(title)

	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromOffset(5 * 190 + 4 * 14, 250)
	row.Position = UDim2.fromScale(0.5, 0.28)
	row.AnchorPoint = Vector2.new(0.5, 0)
	row.Parent = classScreen
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 14)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row

	for i, id in Classes.Order do
		local class = Classes.List[id]
		local card = Instance.new("TextButton")
		card.LayoutOrder = i
		card.Size = UDim2.fromOffset(190, 250)
		card.BackgroundColor3 = if class.enabled then Color3.fromRGB(36, 28, 22) else Color3.fromRGB(28, 24, 22)
		card.BackgroundTransparency = 0.1
		card.AutoButtonColor = class.enabled
		card.Text = ""
		card.Parent = row
		corner(card, 12)
		local stroke = Instance.new("UIStroke")
		stroke.Color = ACCENT
		stroke.Thickness = 3
		stroke.Transparency = 1
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = card

		local name = text(card, class.name, 26, Enum.Font.GothamBlack)
		name.Size = UDim2.new(1, -16, 0, 40)
		name.Position = UDim2.fromOffset(8, 16)
		local weapon = text(card, if class.enabled then WeaponStats.get(class.weapon).name else "", 17, Enum.Font.GothamBold)
		weapon.Size = UDim2.new(1, -16, 0, 26)
		weapon.Position = UDim2.fromOffset(8, 60)
		weapon.TextColor3 = ACCENT
		local desc = text(card, class.description, 15, Enum.Font.Gotham)
		desc.Size = UDim2.new(1, -20, 0, 120)
		desc.Position = UDim2.fromOffset(10, 96)
		desc.TextYAlignment = Enum.TextYAlignment.Top
		if not class.enabled then
			name.TextTransparency = 0.5
			desc.Text = "Скоро"
			desc.TextSize = 22
			desc.TextTransparency = 0.4
		end

		cards[id] = card
		card.Activated:Connect(function()
			if class.enabled then
				selected = id
				refreshCards()
			end
		end)
	end
	refreshCards()

	goButton = bigButton(classScreen, "В бой", Color3.fromRGB(128, 26, 26), UDim2.fromOffset(300, 66), UDim2.new(0.5, 160, 0.28, 280), function()
		lobbyRemote:FireServer(pendingAction, selected)
		showMain()
	end)
	bigButton(classScreen, "Назад", Color3.fromRGB(44, 34, 26), UDim2.fromOffset(300, 66), UDim2.new(0.5, -160, 0.28, 280), showMain)
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "BC_Menu"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Modal освобождает мышь в виде от первого лица; сам слой прозрачный, чтобы был виден бой
	local root = Instance.new("TextButton")
	root.Text = ""
	root.AutoButtonColor = false
	root.Modal = true
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(8, 10, 18)
	root.BackgroundTransparency = 0
	root.Parent = gui
	-- затемнение только сверху и снизу (там текст и кнопки), середина прозрачная
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.3, 0.85),
		NumberSequenceKeypoint.new(0.55, 0.95),
		NumberSequenceKeypoint.new(0.75, 0.6),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	gradient.Parent = root

	local content = Instance.new("Frame")
	content.BackgroundTransparency = 1
	content.Size = UDim2.fromScale(1, 1)
	content.Parent = root
	buildMain(content)
	buildClasses(content)

	currencyText = text(root, "", 26, Enum.Font.GothamBlack)
	currencyText.Size = UDim2.fromOffset(240, 40)
	currencyText.Position = UDim2.new(1, -260, 0, 20)
	currencyText.TextXAlignment = Enum.TextXAlignment.Right
	currencyText.TextColor3 = ACCENT
	shadow(currencyText)
	AutoScale.attach(gui, 1100, 700)
end

-- Строка "что сейчас идёт на сервере".
local function matchInfo(): string
	local state = ReplicatedStorage:FindFirstChild("RoundState")
	if not state then
		return ""
	end
	local mode = tostring(state:GetAttribute("Mode") or "")
	local map = tostring(state:GetAttribute("Map") or "")
	local phase = state:GetAttribute("State")
	local fighters = 0
	for _, other in Players:GetPlayers() do
		if other:GetAttribute(Attr.Mode) == "Match" then
			fighters += 1
		end
	end
	local parts = { `<font color="#FFC43C">{RoundsConfig.ModeNames[mode] or mode}</font>`, RoundsConfig.MapNames[map] or map }
	if phase == "Playing" then
		local left = math.max(0, ((state:GetAttribute("EndsAt") :: number?) or 0) - workspace:GetServerTimeNow())
		table.insert(parts, string.format("%d:%02d", math.floor(left / 60), math.floor(left % 60)))
		if mode == "TDM" then
			local a, b = RoundsConfig.Teams[1], RoundsConfig.Teams[2]
			table.insert(
				parts,
				`<font color="#FF6A5A">{a.name} {state:GetAttribute("Score_" .. a.id) or 0}</font> : <font color="#6AA8FF">{state:GetAttribute("Score_" .. b.id) or 0} {b.name}</font>`
			)
		end
	elseif phase == "Results" then
		table.insert(parts, "итоги раунда")
	elseif phase == "Vote" then
		table.insert(parts, "голосование за карту")
	end
	table.insert(parts, `в бою: {fighters}`)
	return "Сейчас идёт: " .. table.concat(parts, "  ·  ")
end

-- Куда смотрит камера меню: туда, где дерутся живые игроки, иначе в центр карты.
local function actionCenter(): (Vector3, number)
	local map: Model? = nil
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and string.sub(child.Name, 1, 4) == "Map_" then
			map = child
			break
		end
	end
	local center = Vector3.zero
	local radius = 95
	if map then
		local cf, size = map:GetBoundingBox()
		center = Vector3.new(cf.Position.X, 0, cf.Position.Z)
		radius = math.clamp(math.max(size.X, size.Z) * 0.45, 40, 120)
	end
	local sum = Vector3.zero
	local count = 0
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if other:GetAttribute(Attr.Mode) == "Match" and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			sum += root.Position
			count += 1
		end
	end
	if count > 0 then
		local players = sum / count
		-- держим бой в кадре, но не уходим с карты
		center = center:Lerp(Vector3.new(players.X, 0, players.Z), 0.7)
		radius *= 0.7
	end
	return center, radius
end

local function step(dt: number)
	local open = Menu.isOpen()
	gui.Enabled = open
	local camera = workspace.CurrentCamera
	if open then
		UserInputService.MouseIconEnabled = true
		currencyText.Text = `{player:GetAttribute("Currency") or 0} $`
		infoText.Text = matchInfo()
		-- камера медленно кружит вокруг боя
		local center, radius = actionCenter()
		local previous = orbitCenter
		local alpha = math.clamp(dt * ORBIT_FOLLOW, 0, 1)
		orbitCenter = if previous then previous:Lerp(center, alpha) else center
		orbitRadius += (radius - orbitRadius) * alpha
		-- в игре включена подгрузка мира (streaming): без персонажа сервер не присылает карту,
		-- поэтому просим подгрузить то место, на которое смотрит камера
		if os.clock() >= nextStreamRequest then
			nextStreamRequest = os.clock() + 3
			local around = orbitCenter :: Vector3
			task.spawn(function()
				pcall(function()
					player:RequestStreamAroundAsync(around, 3)
				end)
			end)
		end
		camera.CameraType = Enum.CameraType.Scriptable
		local angle = os.clock() * ORBIT_SPEED
		local focus = orbitCenter :: Vector3
		local position = focus + Vector3.new(math.cos(angle) * orbitRadius, orbitRadius * 0.5, math.sin(angle) * orbitRadius)
		camera.CFrame = CFrame.lookAt(position, focus + Vector3.new(0, 2, 0))
	elseif wasOpen then
		showMain()
		camera.CameraType = Enum.CameraType.Custom
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
	wasOpen = open

	-- После появления смотрим туда же, куда смотрит персонаж (на спавне это центр карты).
	-- Первые полсекунды: сервер в это время переносит персонажа на точку спавна.
	local character = player.Character
	if character ~= lastCharacter then
		lastCharacter = character
		characterSeenAt = os.clock()
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not open and root and root:IsA("BasePart") and os.clock() - characterSeenAt < 0.5 then
		local eye = root.Position + Vector3.new(0, 1.5, 0)
		camera.CFrame = CFrame.lookAt(eye, eye + root.CFrame.LookVector)
	end
end

function Menu.start()
	local saved = player:GetAttribute(Attr.Class)
	if type(saved) == "string" and Classes.List[saved] and Classes.List[saved].enabled then
		selected = saved
	end
	build()
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.M and not Menu.isOpen() then
			lobbyRemote:FireServer("Menu")
		end
	end)
	RunService:BindToRenderStep("BC_Menu", Enum.RenderPriority.Camera.Value + 3, step)
end

return Menu
