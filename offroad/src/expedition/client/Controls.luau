--!strict
-- Управление машиной через Input Action System: одно действие сразу на клавиатуре,
-- геймпаде и экранной кнопке телефона. Контекст "Driving" создаётся кодом в PlayerScripts.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

local Controls = {}

local folder = Instance.new("Folder")
folder.Name = "OffroadInputs"
folder.Parent = player:WaitForChild("PlayerScripts")

local context = Instance.new("InputContext")
context.Name = "Driving"
context.Priority = 2000
context.Sink = true
context.Parent = folder

local actions: { [string]: InputAction } = {}

local function action(name: string, actionType: Enum.InputActionType): InputAction
	local a = Instance.new("InputAction")
	a.Name = name
	a.Type = actionType
	a.Parent = context
	actions[name] = a
	return a
end

local function bind(a: InputAction, props: { [string]: any })
	local b = Instance.new("InputBinding")
	for k, v in props do
		(b :: any)[k] = v
	end
	b.Parent = a
	return b
end

-- Газ и тормоз: плавные (курки геймпада дают 0..1)
local throttle = action("Throttle", Enum.InputActionType.Direction1D)
bind(throttle, { KeyCode = Enum.KeyCode.W })
bind(throttle, { KeyCode = Enum.KeyCode.Up })
bind(throttle, { KeyCode = Enum.KeyCode.ButtonR2 })

local brake = action("Brake", Enum.InputActionType.Direction1D)
bind(brake, { KeyCode = Enum.KeyCode.S })
bind(brake, { KeyCode = Enum.KeyCode.Down })
bind(brake, { KeyCode = Enum.KeyCode.ButtonL2 })

-- Руль: двумерное действие, берём X (A/D, стрелки, левый стик)
local steer = action("Steer", Enum.InputActionType.Direction2D)
bind(steer, { Left = Enum.KeyCode.A, Right = Enum.KeyCode.D })
bind(steer, { Left = Enum.KeyCode.Left, Right = Enum.KeyCode.Right })
bind(steer, { KeyCode = Enum.KeyCode.Thumbstick1 })

local range = action("Range", Enum.InputActionType.Bool)
bind(range, { KeyCode = Enum.KeyCode.Q })
bind(range, { KeyCode = Enum.KeyCode.DPadUp })

-- Блокировка: колёса не разгоняются сильно быстрее машины и тянут сильнее (меньше копают в грязи)
local lock = action("DiffLock", Enum.InputActionType.Bool)
bind(lock, { KeyCode = Enum.KeyCode.B })
bind(lock, { KeyCode = Enum.KeyCode.ButtonL3 })

-- Фары: L дальний свет вкл/выкл
local lights = action("Lights", Enum.InputActionType.Bool)
bind(lights, { KeyCode = Enum.KeyCode.L })
bind(lights, { KeyCode = Enum.KeyCode.ButtonL1 })

local reset = action("Reset", Enum.InputActionType.Bool)
bind(reset, { KeyCode = Enum.KeyCode.R })
bind(reset, { KeyCode = Enum.KeyCode.ButtonSelect })

-- Лебёдка: E прицепить / держать = тянуть, F держать = отпускать трос, X отцепить
local winch = action("Winch", Enum.InputActionType.Bool)
bind(winch, { KeyCode = Enum.KeyCode.E })
bind(winch, { KeyCode = Enum.KeyCode.ButtonY })
local extend = action("WinchExtend", Enum.InputActionType.Bool)
bind(extend, { KeyCode = Enum.KeyCode.F })
bind(extend, { KeyCode = Enum.KeyCode.ButtonA })
local release = action("WinchRelease", Enum.InputActionType.Bool)
bind(release, { KeyCode = Enum.KeyCode.X })
bind(release, { KeyCode = Enum.KeyCode.ButtonB })

-- Инструменты: 1-4 выбрать ячейку, ЛКМ/R1 поставить, Backspace/B-повторно отменить
for i, key in { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four } do
	local a = action("Tool" .. i, Enum.InputActionType.Bool)
	bind(a, { KeyCode = key })
end
local nextTool = action("ToolNext", Enum.InputActionType.Bool)
bind(nextTool, { KeyCode = Enum.KeyCode.DPadRight })
local place = action("ToolPlace", Enum.InputActionType.Bool)
bind(place, { KeyCode = Enum.KeyCode.MouseLeftButton })
bind(place, { KeyCode = Enum.KeyCode.ButtonR1 })
bind(place, { KeyCode = Enum.KeyCode.Return })
local cancel = action("ToolCancel", Enum.InputActionType.Bool)
bind(cancel, { KeyCode = Enum.KeyCode.Backspace })
bind(cancel, { KeyCode = Enum.KeyCode.DPadDown })

-- Тестовые: смена класса машины на полигоне (7/8/9)
for i, key in { Enum.KeyCode.Seven, Enum.KeyCode.Eight, Enum.KeyCode.Nine } do
	local a = action("Class" .. i, Enum.InputActionType.Bool)
	bind(a, { KeyCode = key })
end

Controls.actions = actions

-- Экранные кнопки телефона привязываются к тем же действиям.
function Controls.bindButton(actionName: string, button: GuiButton)
	local a = actions[actionName]
	if a then
		bind(a, { UIButton = button })
	end
end

local function num(v: any): number
	if typeof(v) == "number" then
		return v
	elseif typeof(v) == "boolean" then
		return if v then 1 else 0
	end
	return 0
end

-- Тестовый ввод (только Studio, автопилот проверки карты): атрибут игрока OR_TestInput =
-- Vector3(газ, тормоз, руль). Атрибут, а не функция: скрипты проверки работают в другой копии модулей.
local localPlayer = game:GetService("Players").LocalPlayer
local isStudio = game:GetService("RunService"):IsStudio()
local function testInput(): Vector3?
	if not isStudio then
		return nil
	end
	local v = localPlayer:GetAttribute("OR_TestInput")
	return if typeof(v) == "Vector3" then v else nil
end

function Controls.throttle(): number
	local ti = testInput()
	if ti then
		return ti.X
	end
	return math.clamp(math.abs(num(throttle:GetState())), 0, 1)
end

function Controls.brake(): number
	local ti = testInput()
	if ti then
		return ti.Y
	end
	return math.clamp(math.abs(num(brake:GetState())), 0, 1)
end

-- Ручной руль с экранных кнопок (на телефоне кнопки "влево"/"вправо")
local touchSteer = 0
function Controls.setTouchSteer(value: number)
	touchSteer = value
end

function Controls.steer(): number
	local ti = testInput()
	if ti then
		return ti.Z
	end
	local v = steer:GetState()
	local x = 0
	if typeof(v) == "Vector2" then
		x = v.X
	end
	if math.abs(x) < 0.12 then
		x = 0
	end
	if touchSteer ~= 0 then
		x = touchSteer
	end
	return math.clamp(x, -1, 1)
end

function Controls.setEnabled(on: boolean)
	context.Enabled = on
end

Controls.isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

return Controls
