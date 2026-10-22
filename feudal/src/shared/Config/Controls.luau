--!strict
-- Управление (как в Mordhau, где получается на Roblox).
-- ЛКМ: рубящий удар, направление задаёт движение мыши перед кликом ("240").
-- Колёсико или СКМ: укол. ПКМ: парирование. Q: финт. F: пинок.

local Controls = {
	Strike = Enum.UserInputType.MouseButton1,
	Parry = Enum.UserInputType.MouseButton2,
	StabButton = Enum.UserInputType.MouseButton3,
	StabKey = Enum.KeyCode.R, -- запасная клавиша укола (на тачпаде нет колёсика)
	Feint = Enum.KeyCode.Q,
	Kick = Enum.KeyCode.F,
	Sprint = Enum.KeyCode.LeftShift,
	Crouch = Enum.KeyCode.C,
	CrouchAlt = Enum.KeyCode.LeftControl,
	ToggleView = Enum.KeyCode.V,
	Loadout = Enum.KeyCode.B,
	Scoreboard = Enum.KeyCode.Tab,
	Help = Enum.KeyCode.H,

	MouseSensitivity = 0.0032, -- радиан на пиксель
	AngleWindow = 0.14, -- с: за сколько последних секунд движение мыши задаёт угол удара
	ShowAngleIndicator = true, -- подсказка угла у прицела (в Mordhau её нет, на Roblox помогает)
}

return Controls
