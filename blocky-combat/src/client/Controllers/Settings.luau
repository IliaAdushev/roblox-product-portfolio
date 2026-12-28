--!strict
-- Настройки: чувствительность мыши, поле зрения, громкость, цифры урона.
-- Значения приходят с сервера (сохранение в DataStore) атрибутами Set_* на игроке.
-- Панель открывается из меню, изменения сразу применяются и отправляются на сервер.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local SettingsConfig = require(Shared.Config.Settings)
local Net = require(Shared.Net)

local AutoScale = require(script.Parent.AutoScale)
local CombatInput = require(script.Parent.CombatInput)
local UiStyle = require(script.Parent.UiStyle)

local Settings = {}

local player = Players.LocalPlayer
local settingsRemote = Net.settings()

export type Values = {
	sensitivity: number,
	fov: number,
	volume: number,
	damageNumbers: boolean,
}

local values: Values = {
	sensitivity = SettingsConfig.Sensitivity.Default,
	fov = SettingsConfig.FieldOfView.Default,
	volume = SettingsConfig.Volume.Default,
	damageNumbers = SettingsConfig.DamageNumbers.Default,
}

local gui: ScreenGui
local panel: TextButton
local rows: { [string]: TextLabel } = {}
local master: SoundGroup

function Settings.get(): Values
	return values
end

local function readAttributes()
	local function num(name: string, current: number): number
		local v = player:GetAttribute(name)
		return if type(v) == "number" then v else current
	end
	values.sensitivity = num("Set_Sensitivity", values.sensitivity)
	values.fov = num("Set_FOV", values.fov)
	values.volume = num("Set_Volume", values.volume)
	local dn = player:GetAttribute("Set_DamageNumbers")
	if type(dn) == "boolean" then
		values.damageNumbers = dn
	end
end

local function apply()
	-- во время удара тяжёлым оружием поворот медленнее (CombatInput.turnScale)
	UserInputService.MouseDeltaSensitivity = values.sensitivity * CombatInput.turnScale
	master.Volume = values.volume
	local camera = workspace.CurrentCamera
	if camera and camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.FieldOfView = values.fov
	end
end

local function refreshRows()
	rows.sensitivity.Text = string.format("%.1f", values.sensitivity)
	rows.fov.Text = tostring(math.floor(values.fov + 0.5))
	rows.volume.Text = `{math.floor(values.volume * 100 + 0.5)}%`
	rows.damageNumbers.Text = if values.damageNumbers then "Вкл" else "Выкл"
end

local function changed()
	refreshRows()
	apply()
	settingsRemote:FireServer(values)
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(parent: Instance, value: string, size: UDim2, position: UDim2): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = UiStyle.from(Enum.Font.GothamBold)
	t.TextSize = 20
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Text = value
	t.Size = size
	t.Position = position
	t.Parent = parent
	return t
end

local function smallButton(parent: Instance, label: string, position: UDim2, onClick: () -> ())
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(40, 36)
	b.Position = position
	b.BackgroundColor3 = Color3.fromRGB(44, 34, 26)
	b.FontFace = UiStyle.from(Enum.Font.GothamBlack)
	b.TextSize = 22
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = label
	b.Parent = parent
	corner(b, 8)
	b.Activated:Connect(onClick)
end

-- Строка настройки: подпись, "-", значение, "+".
local function row(index: number, title: string, key: string, minus: () -> (), plus: () -> ())
	local y = 70 + (index - 1) * 56
	local name = text(panel, title, UDim2.fromOffset(220, 36), UDim2.fromOffset(24, y))
	name.TextXAlignment = Enum.TextXAlignment.Left
	smallButton(panel, "-", UDim2.fromOffset(250, y), minus)
	rows[key] = text(panel, "", UDim2.fromOffset(90, 36), UDim2.fromOffset(294, y))
	smallButton(panel, "+", UDim2.fromOffset(388, y), plus)
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "BC_Settings"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	AutoScale.attach(gui, 500, 400)

	panel = Instance.new("TextButton")
	panel.Text = ""
	panel.AutoButtonColor = false
	panel.Modal = true
	panel.Size = UDim2.fromOffset(460, 360)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundColor3 = Color3.fromRGB(26, 20, 16)
	panel.Parent = gui
	corner(panel, 14)

	local title = text(panel, "Настройки", UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 10))
	title.TextSize = 30
	title.FontFace = UiStyle.from(Enum.Font.GothamBlack)

	local s, f, v = SettingsConfig.Sensitivity, SettingsConfig.FieldOfView, SettingsConfig.Volume
	row(1, "Чувствительность", "sensitivity", function()
		values.sensitivity = math.clamp(values.sensitivity - 0.1, s.Min, s.Max)
		changed()
	end, function()
		values.sensitivity = math.clamp(values.sensitivity + 0.1, s.Min, s.Max)
		changed()
	end)
	row(2, "Поле зрения (FOV)", "fov", function()
		values.fov = math.clamp(values.fov - 5, f.Min, f.Max)
		changed()
	end, function()
		values.fov = math.clamp(values.fov + 5, f.Min, f.Max)
		changed()
	end)
	row(3, "Громкость", "volume", function()
		values.volume = math.clamp(values.volume - 0.1, v.Min, v.Max)
		changed()
	end, function()
		values.volume = math.clamp(values.volume + 0.1, v.Min, v.Max)
		changed()
	end)
	row(4, "Цифры урона", "damageNumbers", function()
		values.damageNumbers = not values.damageNumbers
		changed()
	end, function()
		values.damageNumbers = not values.damageNumbers
		changed()
	end)

	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(200, 48)
	close.Position = UDim2.new(0.5, -100, 1, -64)
	close.BackgroundColor3 = Color3.fromRGB(128, 26, 26)
	close.FontFace = UiStyle.from(Enum.Font.GothamBlack)
	close.TextSize = 20
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Text = "Готово"
	close.Parent = panel
	corner(close, 10)
	close.Activated:Connect(function()
		gui.Enabled = false
	end)
	refreshRows()
end

function Settings.open()
	refreshRows()
	gui.Enabled = true
end

function Settings.start()
	master = Instance.new("SoundGroup")
	master.Name = "Master"
	master.Parent = SoundService
	build()
	readAttributes()
	refreshRows()
	for _, name in { "Set_Sensitivity", "Set_FOV", "Set_Volume", "Set_DamageNumbers" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			readAttributes()
			refreshRows()
		end)
	end
	-- камера может пересоздаться и сбросить FOV, поэтому применяем каждый кадр (дёшево)
	RunService.RenderStepped:Connect(apply)
end

return Settings
