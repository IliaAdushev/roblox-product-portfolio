--!strict
-- HUD вождения: слева внизу два инклинометра (наклон вид сбоку, крен вид сзади), справа скорость,
-- передача, H/L и обороты. На телефоне экранные кнопки, привязанные к Input Action System.

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local Hud = {}

local INK = Color3.fromRGB(245, 240, 228)
local DIM = Color3.fromRGB(150, 146, 138)
local PANEL = Color3.fromRGB(28, 30, 34)
local WARN = Color3.fromRGB(235, 92, 70)
local ACCENT = Color3.fromRGB(96, 156, 230)

local gui = Instance.new("ScreenGui")
gui.Name = "OffroadHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

-- Масштаб под размер экрана: на узком окне и телефоне всё уменьшается
local uiScale = Instance.new("UIScale")
uiScale.Parent = gui
local function rescale()
	local size = workspace.CurrentCamera.ViewportSize
	uiScale.Scale = math.clamp(math.min(size.X / 1000, size.Y / 640), 0.5, 1.15)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()

local function corner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function frame(props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in props do
		(f :: any)[k] = v
	end
	return f
end

local function label(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = INK
	for k, v in props do
		(l :: any)[k] = v
	end
	return l
end

-- Инклинометр: круг, внутри силуэт машины, который наклоняется
local function inclinometer(name: string, x: number, side: boolean): (Frame, TextLabel)
	local holder = frame({
		Name = name,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, x, 1, -22),
		Size = UDim2.fromOffset(104, 104),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.25,
		Parent = gui,
	})
	corner(holder, 52)
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Transparency = 0.6
	stroke.Thickness = 2
	stroke.Parent = holder
	-- горизонт
	frame({
		Size = UDim2.new(0.8, 0, 0, 2),
		Position = UDim2.fromScale(0.1, 0.62),
		BackgroundColor3 = DIM,
		BackgroundTransparency = 0.4,
		Parent = holder,
	})
	local rotor = frame({
		Name = "Rotor",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(70, 40),
		BackgroundTransparency = 1,
		Parent = holder,
	})
	if side then
		-- вид сбоку: кузов, кабина, два колеса
		frame({ Size = UDim2.fromOffset(62, 14), Position = UDim2.fromOffset(4, 14), BackgroundColor3 = INK, Parent = rotor })
		frame({ Size = UDim2.fromOffset(30, 12), Position = UDim2.fromOffset(18, 3), BackgroundColor3 = INK, Parent = rotor })
		for _, wx in { 10, 46 } do
			local w = frame({ Size = UDim2.fromOffset(13, 13), Position = UDim2.fromOffset(wx, 24), BackgroundColor3 = DIM, Parent = rotor })
			corner(w, 7)
		end
	else
		-- вид сзади
		frame({ Size = UDim2.fromOffset(46, 16), Position = UDim2.fromOffset(12, 12), BackgroundColor3 = INK, Parent = rotor })
		frame({ Size = UDim2.fromOffset(36, 11), Position = UDim2.fromOffset(17, 2), BackgroundColor3 = INK, Parent = rotor })
		for _, wx in { 8, 52 } do
			frame({ Size = UDim2.fromOffset(10, 14), Position = UDim2.fromOffset(wx, 25), BackgroundColor3 = DIM, Parent = rotor })
		end
	end
	local value = label({
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.new(0, 0, 1, -24),
		TextSize = 14,
		Text = "0°",
		Parent = holder,
	})
	return rotor, value
end

local pitchRotor, pitchText = inclinometer("Pitch", 20, true)
local rollRotor, rollText = inclinometer("Roll", 134, false)

-- Правый блок: скорость, передача, H/L, обороты
local panel = frame({
	Name = "Gauges",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -20, 1, -22),
	Size = UDim2.fromOffset(210, 104),
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.25,
	Parent = gui,
})
corner(panel, 14)
local speedText = label({ Size = UDim2.fromOffset(110, 52), Position = UDim2.fromOffset(12, 8), TextSize = 46, Text = "0", TextXAlignment = Enum.TextXAlignment.Left, Parent = panel })
label({ Size = UDim2.fromOffset(60, 16), Position = UDim2.fromOffset(14, 58), TextSize = 13, Text = "км/ч", TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Left, Parent = panel })
local gearText = label({ Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(112, 10), TextSize = 34, Text = "1", Parent = panel })
label({ Size = UDim2.fromOffset(44, 14), Position = UDim2.fromOffset(112, 52), TextSize = 11, Text = "ПЕРЕДАЧА", TextColor3 = DIM, Parent = panel })

local function chip(text: string, x: number): TextLabel
	local c = label({
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.fromOffset(x, 12),
		TextSize = 18,
		Text = text,
		BackgroundTransparency = 0,
		BackgroundColor3 = PANEL,
		Parent = panel,
	})
	corner(c, 6)
	return c
end
local chipH = chip("H", 164)
local chipL = chip("L", 164)
chipL.Position = UDim2.fromOffset(164, 46)

local rpmBack = frame({ Size = UDim2.new(1, -24, 0, 6), Position = UDim2.new(0, 12, 1, -18), BackgroundColor3 = Color3.fromRGB(60, 62, 66), Parent = panel })
corner(rpmBack, 3)
local rpmBar = frame({ Size = UDim2.fromScale(0.2, 1), BackgroundColor3 = ACCENT, Parent = rpmBack })
corner(rpmBar, 3)

-- Состояние машины: здоровье, значок ключа, вода (над правым блоком)
local condition = frame({
	Name = "Condition",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -20, 1, -132),
	Size = UDim2.fromOffset(210, 40),
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.25,
	Parent = gui,
})
corner(condition, 10)
local wrench = label({ Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(6, 6), TextSize = 20, Text = "🔧", Parent = condition })
local healthBack = frame({ Size = UDim2.new(1, -48, 0, 8), Position = UDim2.fromOffset(40, 10), BackgroundColor3 = Color3.fromRGB(60, 62, 66), Parent = condition })
corner(healthBack, 4)
local healthBar = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(120, 210, 120), Parent = healthBack })
corner(healthBar, 4)
local waterBack = frame({ Size = UDim2.new(1, -48, 0, 8), Position = UDim2.fromOffset(40, 24), BackgroundColor3 = Color3.fromRGB(60, 62, 66), Visible = false, Parent = condition })
corner(waterBack, 4)
local waterBar = frame({ Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(80, 160, 240), Parent = waterBack })
corner(waterBar, 4)
local stalledText = label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 72),
	Size = UDim2.fromOffset(300, 26),
	TextSize = 20,
	TextColor3 = Color3.fromRGB(110, 180, 255),
	TextStrokeTransparency = 0.4,
	Text = "МОТОР ЗАЛИТ ВОДОЙ · вытащи машину лебёдкой",
	Visible = false,
	Parent = gui,
})

function Hud.setCondition(health: number, floodFraction: number, stalled: boolean)
	healthBar.Size = UDim2.fromScale(math.clamp(health / 100, 0, 1), 1)
	healthBar.BackgroundColor3 = if health > 60 then Color3.fromRGB(120, 210, 120) elseif health > 30 then Color3.fromRGB(235, 190, 80) else WARN
	wrench.TextTransparency = if health < 70 then 0 else 0.6
	waterBack.Visible = floodFraction > 0.01
	waterBar.Size = UDim2.fromScale(math.clamp(floodFraction, 0, 1), 1)
	stalledText.Visible = stalled and health > 0 -- разбитую показывает OutClient
end

-- Подсказка/состояние сверху
local status = label({
	Name = "Status",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 44),
	Size = UDim2.fromOffset(520, 22),
	TextSize = 15,
	TextColor3 = INK,
	TextStrokeTransparency = 0.6,
	Text = "",
	Parent = gui,
})

local hint = label({
	Name = "Hint",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -8),
	Size = UDim2.fromOffset(640, 20),
	TextSize = 13,
	TextColor3 = DIM,
	TextStrokeTransparency = 0.7,
	Text = "W/S газ и тормоз (задний ход: держи S стоя) · A/D руль · Q пониженная · B блокировка · L дальний свет · R на колёса · мышь: камера · Alt: курсор",
	Parent = gui,
})

-- Подсказка действия (лебёдка, инструменты) над нижней строкой
local prompt = label({
	Name = "Prompt",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -140),
	Size = UDim2.fromOffset(460, 30),
	TextSize = 17,
	TextColor3 = INK,
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.25,
	Text = "",
	Visible = false,
	Parent = gui,
})
corner(prompt, 8)

function Hud.setPrompt(text: string?)
	prompt.Visible = text ~= nil and text ~= ""
	prompt.Text = text or ""
end

-- Панель инструментов (ячейки 1-4) над нижней строкой
local toolBar = frame({
	Name = "ToolBar",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -42),
	Size = UDim2.fromOffset(4 * 92, 64),
	BackgroundTransparency = 1,
	Parent = gui,
})
local toolList = Instance.new("UIListLayout")
toolList.FillDirection = Enum.FillDirection.Horizontal
toolList.HorizontalAlignment = Enum.HorizontalAlignment.Center
toolList.Padding = UDim.new(0, 6)
toolList.Parent = toolBar

export type ToolSlot = { name: string, count: number }
local slotFrames: { Frame } = {}
-- телефон: ячейки нажимаются пальцем (кнопка поверх ячейки привязана к действию ToolN)
local slotBinder: ((string, GuiButton) -> ())? = nil
local function bindSlot(i: number, f: Frame)
	local binder = slotBinder
	if binder and not f:FindFirstChild("Tap") then
		local tap = Instance.new("TextButton")
		tap.Name = "Tap"
		tap.BackgroundTransparency = 1
		tap.Text = ""
		tap.Size = UDim2.fromScale(1, 1)
		tap.ZIndex = 5
		tap.Parent = f
		binder("Tool" .. i, tap)
	end
end

function Hud.setTools(slots: { ToolSlot }, selected: number?)
	for i = #slotFrames + 1, #slots do
		local f = frame({ Name = "Slot" .. i, Size = UDim2.fromOffset(86, 60), BackgroundColor3 = PANEL, BackgroundTransparency = 0.25, Parent = toolBar })
		corner(f, 10)
		local stroke = Instance.new("UIStroke")
		stroke.Name = "Stroke"
		stroke.Thickness = 2
		stroke.Color = ACCENT
		stroke.Parent = f
		label({ Name = "Key", Size = UDim2.fromOffset(18, 16), Position = UDim2.fromOffset(4, 2), TextSize = 12, TextColor3 = DIM, Text = tostring(i), Parent = f })
		label({ Name = "ToolName", Size = UDim2.new(1, -8, 0, 30), Position = UDim2.fromOffset(4, 10), TextSize = 13, TextWrapped = true, Text = "", Parent = f })
		label({ Name = "Count", Size = UDim2.new(1, -8, 0, 16), Position = UDim2.new(0, 4, 1, -18), TextSize = 13, TextColor3 = DIM, Text = "", Parent = f })
		slotFrames[i] = f
		bindSlot(i, f)
	end
	for i, f in slotFrames do
		local slot = slots[i]
		f.Visible = slot ~= nil
		if slot then
			(f:FindFirstChild("ToolName") :: TextLabel).Text = slot.name;
			(f:FindFirstChild("Count") :: TextLabel).Text = "x" .. slot.count;
			(f:FindFirstChild("Stroke") :: UIStroke).Enabled = selected == i
			f.BackgroundTransparency = if slot.count > 0 then 0.25 else 0.6
		end
	end
end

-- Экранные кнопки для телефона
function Hud.buildTouch(bindButton: (string, GuiButton) -> (), setTouchSteer: (number) -> ())
	hint.Visible = false
	local function button(name: string, text: string, pos: UDim2, size: number): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.Position = pos
		b.Size = UDim2.fromOffset(size, size)
		b.BackgroundColor3 = PANEL
		b.BackgroundTransparency = 0.3
		b.TextColor3 = INK
		b.Font = Enum.Font.GothamBold
		b.TextSize = 18
		b.Text = text
		b.AutoButtonColor = true
		b.Parent = gui
		corner(b, size // 2)
		return b
	end
	local gas = button("Gas", "ГАЗ", UDim2.new(1, -70, 1, -190), 96)
	local brakeB = button("Brake", "ТОРМ", UDim2.new(1, -170, 1, -170), 78)
	bindButton("Throttle", gas)
	bindButton("Brake", brakeB)
	local left = button("Left", "◀", UDim2.new(0, 70, 1, -190), 84)
	local right = button("Right", "▶", UDim2.new(0, 170, 1, -190), 84)
	local held = { left = false, right = false }
	local function refresh()
		setTouchSteer((if held.right then 1 else 0) - (if held.left then 1 else 0))
	end
	left.MouseButton1Down:Connect(function()
		held.left = true
		refresh()
	end)
	left.MouseButton1Up:Connect(function()
		held.left = false
		refresh()
	end)
	right.MouseButton1Down:Connect(function()
		held.right = true
		refresh()
	end)
	right.MouseButton1Up:Connect(function()
		held.right = false
		refresh()
	end)
	left.MouseLeave:Connect(function()
		held.left = false
		refresh()
	end)
	right.MouseLeave:Connect(function()
		held.right = false
		refresh()
	end)
	bindButton("Range", button("RangeBtn", "H/L", UDim2.new(1, -60, 0.45, 0), 56))
	bindButton("Reset", button("ResetBtn", "⟳", UDim2.new(1, -60, 0.45, 66), 56))
	bindButton("Winch", button("WinchBtn", "ТРОС", UDim2.new(1, -130, 0.45, 0), 64))
	bindButton("WinchExtend", button("ExtendBtn", "↧", UDim2.new(1, -130, 0.45, 72), 52))
	bindButton("WinchRelease", button("ReleaseBtn", "✕", UDim2.new(1, -190, 0.45, 72), 52))
	bindButton("ToolPlace", button("PlaceBtn", "ОК", UDim2.new(1, -190, 0.45, 0), 52))
	bindButton("ToolCancel", button("CancelBtn", "↩", UDim2.new(1, -250, 0.45, 0), 52))
	bindButton("DiffLock", button("LockBtn", "БЛОК", UDim2.new(1, -60, 0.45, -66), 56))
	bindButton("Lights", button("LightsBtn", "ФАРЫ", UDim2.new(1, -130, 0.45, -66), 56))
	slotBinder = bindButton
	for i, f in slotFrames do
		bindSlot(i, f)
	end
	toolBar.Position = UDim2.new(0.5, 0, 0, 12)
	toolBar.AnchorPoint = Vector2.new(0.5, 0)
	-- инклинометры выше, чтобы не мешали кнопкам
	local pitchHolder = pitchRotor.Parent :: Frame
	local rollHolder = rollRotor.Parent :: Frame
	pitchHolder.AnchorPoint = Vector2.zero
	rollHolder.AnchorPoint = Vector2.zero
	pitchHolder.Position = UDim2.fromOffset(20, 60)
	rollHolder.Position = UDim2.fromOffset(134, 60)
end

export type HudData = {
	speedKmh: number,
	gear: number,
	low: boolean,
	rpm: number,
	maxRpm: number,
	pitchDeg: number,
	rollDeg: number,
	status: string,
}

function Hud.update(d: HudData)
	speedText.Text = tostring(math.floor(math.abs(d.speedKmh) + 0.5))
	gearText.Text = if d.gear < 0 then "R" else tostring(d.gear)
	chipH.BackgroundColor3 = if d.low then PANEL else ACCENT
	chipH.TextColor3 = if d.low then DIM else INK
	chipL.BackgroundColor3 = if d.low then ACCENT else PANEL
	chipL.TextColor3 = if d.low then INK else DIM
	rpmBar.Size = UDim2.fromScale(math.clamp(d.rpm / d.maxRpm, 0.03, 1), 1)
	rpmBar.BackgroundColor3 = if d.rpm > d.maxRpm * 0.9 then WARN else ACCENT
	pitchRotor.Rotation = -d.pitchDeg
	rollRotor.Rotation = d.rollDeg
	pitchText.Text = string.format("%d°", math.floor(math.abs(d.pitchDeg) + 0.5))
	rollText.Text = string.format("%d°", math.floor(math.abs(d.rollDeg) + 0.5))
	pitchText.TextColor3 = if math.abs(d.pitchDeg) > 30 then WARN else INK
	rollText.TextColor3 = if math.abs(d.rollDeg) > 30 then WARN else INK
	status.Text = d.status
end

function Hud.setVisible(on: boolean)
	gui.Enabled = on
end

return Hud
