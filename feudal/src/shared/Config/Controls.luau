--!strict
-- Управление (как в Mordhau, где получается на Roblox).
-- ЛКМ: рубящий удар, направление задаёт движение мыши перед кликом ("240"):
-- мышь ведёт клинок. Вниз = удар сверху, влево = справа налево, вправо = слева направо, вверх = снизу.
-- Колёсико или СКМ: укол. ПКМ: парирование. Q: финт. F: пинок.

local Controls = {
	Strike = Enum.UserInputType.MouseButton1,
	Parry = Enum.UserInputType.MouseButton2,
	StabButton = Enum.UserInputType.MouseButton3,
	StabKey = Enum.KeyCode.R, -- запасная клавиша укола (на тачпаде нет колёсика)
	Feint = Enum.KeyCode.Q,
	FlipSide = Enum.KeyCode.LeftAlt, -- сменить сторону удара (как Flip Attack Side в Mordhau)
	Kick = Enum.KeyCode.F,
	Sprint = Enum.KeyCode.LeftShift,
	Crouch = Enum.KeyCode.C,
	CrouchAlt = Enum.KeyCode.LeftControl,
	ToggleView = Enum.KeyCode.V,
	Loadout = Enum.KeyCode.B,
	Scoreboard = Enum.KeyCode.Tab,
	Help = Enum.KeyCode.H,

	MouseSensitivity = 0.0032, -- радиан на пиксель
	AngleWindow = 0.12, -- с: за сколько последних секунд движение мыши задаёт угол удара
	AngleMinMove = 6, -- пикселей: меньшее движение не меняет угол (стрелка держится)
	ShowAngleIndicator = true, -- стрелка направления удара у прицела (как в Mordhau)
}

return Controls
