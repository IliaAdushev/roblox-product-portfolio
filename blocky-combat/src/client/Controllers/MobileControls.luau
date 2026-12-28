--!strict
-- Кнопки на экране для телефона. Появляются только на сенсорных устройствах без клавиатуры.
-- Справа: четыре кнопки направления (как движение мыши), Удар, Блок (удержание), Финт.
-- Сверху по центру: слоты 1/2/3, бег (вкл/выкл), присед (удержание), магия, способность, меню.
-- Ходьба и прыжок остаются стандартными (джойстик слева, кнопка прыжка справа внизу).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Types = require(ReplicatedStorage.Shared.Combat.Types)
local Net = require(ReplicatedStorage.Shared.Net)

local CombatInput = require(script.Parent.CombatInput)
local UiStyle = require(script.Parent.UiStyle)

local MobileControls = {}

local player = Players.LocalPlayer

local IDLE_COLOR = Color3.fromRGB(30, 32, 45)
local ACTIVE_COLOR = Color3.fromRGB(230, 180, 60)
local ATTACK_COLOR = Color3.fromRGB(190, 60, 60)
local BLOCK_COLOR = Color3.fromRGB(60, 110, 190)

-- Место под панели: боевая панель стоит выше стандартной кнопки прыжка.
local COMBAT_SIZE = Vector2.new(330, 300)
local JUMP_GAP = 100

local gui: ScreenGui
local dirButtons: { [string]: TextButton } = {}
local sprintButton: TextButton

function MobileControls.isTouch(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

-- Круглая кнопка с центром в (x, y) внутри панели.
local function button(parent: Instance, text: string, x: number, y: number, size: number, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(size, size)
	b.Position = UDim2.fromOffset(x, y)
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.BackgroundColor3 = color
	b.BackgroundTransparency = 0.35
	b.AutoButtonColor = true
	b.FontFace = UiStyle.from(Enum.Font.GothamBlack)
	b.TextSize = math.floor(size * 0.28)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = text
	b.Parent = parent
	corner(b, UDim.new(0.5, 0))
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Transparency = 0.6
	stroke.Thickness = 2
	stroke.Parent = b
	return b
end

-- Нажатие и отпускание (палец может уйти с кнопки, отпускание всё равно придёт).
local function onHold(b: TextButton, callback: (down: boolean) -> ())
	b.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t ~= Enum.UserInputType.Touch and t ~= Enum.UserInputType.MouseButton1 then
			return
		end
		callback(true)
		local conn: RBXScriptConnection
		conn = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			local state = input.UserInputState
			if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
				conn:Disconnect()
				callback(false)
			end
		end)
	end)
end

local function action(b: TextButton, name: string)
	onHold(b, function(down)
		CombatInput.press(name, down)
	end)
end

-- Панель с UIScale: на маленьком экране сжимается, оставаясь прижатой к своему углу.
local function panel(size: Vector2, anchor: Vector2, position: UDim2): Frame
	local f = Instance.new("Frame")
	f.Size = UDim2.fromOffset(size.X, size.Y)
	f.AnchorPoint = anchor
	f.Position = position
	f.BackgroundTransparency = 1
	f.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = f
	local function update()
		local camera = workspace.CurrentCamera
		if camera then
			local h = camera.ViewportSize.Y
			scale.Scale = math.clamp((h - JUMP_GAP - 70) / COMBAT_SIZE.Y, 0.55, 1)
		end
	end
	update()
	RunService.RenderStepped:Connect(update)
	return f
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "BC_Mobile"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	-- боевая панель
	local combat = panel(COMBAT_SIZE, Vector2.new(1, 1), UDim2.new(1, -16, 1, -JUMP_GAP))
	local dirs: { { dir: Types.Direction, text: string, x: number, y: number } } = {
		{ dir = "Top", text = "▲", x = 85, y = 45 },
		{ dir = "Left", text = "◀", x = 30, y = 105 },
		{ dir = "Right", text = "▶", x = 140, y = 105 },
		{ dir = "Center", text = "●", x = 85, y = 165 },
	}
	for _, d in dirs do
		local b = button(combat, d.text, d.x, d.y, 56, IDLE_COLOR)
		b.TextSize = 28
		dirButtons[d.dir] = b
		b.Activated:Connect(function()
			CombatInput.setDirection(d.dir)
		end)
	end
	action(button(combat, "Удар", 255, 215, 100, ATTACK_COLOR), "Attack")
	action(button(combat, "Блок", 255, 90, 80, BLOCK_COLOR), "Block")
	action(button(combat, "Финт", 140, 255, 60, IDLE_COLOR), "Feint")
	action(button(combat, "Пинок", 65, 255, 60, IDLE_COLOR), "Kick")

	-- ряд мелких кнопок сверху по центру (справа сверху места нет: там боевая панель)
	local small = 50
	local items = { "1", "2", "3", "Бег", "Сесть", "Магия", "R", "Меню" }
	local top = panel(Vector2.new(#items * (small + 8), small + 10), Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 8))
	for i, text in items do
		local b = button(top, text, (i - 0.5) * (small + 8), (small + 10) / 2, small, IDLE_COLOR)
		b.TextSize = if #text > 1 then 13 else 20
		if text == "1" or text == "2" or text == "3" then
			action(b, "Slot" .. text)
		elseif text == "Бег" then
			sprintButton = b
			b.Activated:Connect(function()
				CombatInput.press("Sprint", not CombatInput.sprintHeld)
			end)
		elseif text == "Сесть" then
			action(b, "Crouch")
		elseif text == "Магия" then
			action(b, "Cast")
		elseif text == "R" then
			action(b, "Ability")
		else
			b.Activated:Connect(function()
				Net.lobby():FireServer("Menu")
			end)
		end
	end
end

local function step()
	-- кнопки нужны только в бою (в меню и в Арсенале их нет)
	gui.Enabled = CombatInput.character() ~= nil
	for dir, b in dirButtons do
		b.BackgroundColor3 = if dir == CombatInput.inputDir then ACTIVE_COLOR else IDLE_COLOR
	end
	sprintButton.BackgroundColor3 = if CombatInput.sprintHeld then ACTIVE_COLOR else IDLE_COLOR
end

-- force = true показывает кнопки и на компьютере (для проверки в Studio).
function MobileControls.start(force: boolean?)
	if not force and not MobileControls.isTouch() then
		return
	end
	build()
	RunService.RenderStepped:Connect(step)
end

return MobileControls
