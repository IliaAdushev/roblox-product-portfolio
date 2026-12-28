-- Настройки: тени, режим производительности, скрыть других игроков, звук, музыка.
-- Значения хранятся в профиле; другие контроллеры читают SettingsPanel.get(key).

local Lighting = game:GetService("Lighting")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Lang = require(Shared.Lang)
local UiKit = require(script.Parent.Parent.Ui.UiKit)

local SettingsPanel = {}

local C = UiKit.colors
local Hud, ClientData
local current = { shadows = true, perf = false, hideOthers = false, sound = true, music = true }
local changed = Instance.new("BindableEvent")
SettingsPanel.changed = changed.Event

function SettingsPanel.get(key: string): boolean
	return current[key]
end

local ROWS = {
	{ "shadows", "Shadows" },
	{ "perf", "Performance mode" },
	{ "hideOthers", "Hide other players" },
	{ "sound", "Sounds" },
	{ "music", "Music" },
}

local function apply()
	Lighting.GlobalShadows = current.shadows and not current.perf
	changed:Fire()
end

-- переключить настройку (кнопка в окне или быстрая кнопка на экране)
function SettingsPanel.toggle(key: string)
	current[key] = not current[key]
	ClientData.action("setting", key, current[key])
	apply()
	if SettingsPanel.refresh then
		SettingsPanel.refresh()
	end
end

function SettingsPanel.init(_, controllers)
	Hud = controllers.Hud
	ClientData = controllers.ClientData
end

function SettingsPanel.start()
	local win, body = UiKit.window("Settings", "⚙️", C.gray)
	local list = UiKit.list(body, 8)
	local buttons = {}
	for i, r in ROWS do
		local key = r[1]
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -10, 0, 58)
		row.BackgroundColor3 = C.panel2
		UiKit.corner(row, 10)
		local l = UiKit.label(row, Lang.t(r[2]), 24)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Position = UDim2.fromOffset(16, 0)
		l.Size = UDim2.new(1, -200, 1, 0)
		local b = UiKit.button(row, "", C.green, function()
			SettingsPanel.toggle(key)
		end)
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, -10, 0.5, 0)
		b.Size = UDim2.fromOffset(120, 44)
		row.Parent = list
		buttons[key] = b
	end
	function SettingsPanel.refresh()
		for key, b in buttons do
			b.Text = Lang.t(if current[key] then "On" else "Off")
			b.BackgroundColor3 = if current[key] then C.green else C.gray
		end
	end
	SettingsPanel.refresh()
	ClientData.changed:Connect(function(key)
		if key == "Settings" then
			for k, v in ClientData.get("Settings") do
				current[k] = v
			end
			apply()
			SettingsPanel.refresh()
		end
	end)
	Hud.addButton("Settings", "⚙️", C.gray, 90, function()
		UiKit.openWindow(win)
	end)
end

return SettingsPanel
