--!strict
-- Общий стиль интерфейса: книжный шрифт с засечками (средневековый вид).
-- Merriweather выбран потому, что в нём есть кириллица (в Garamond и Fondamento её нет).

local UiStyle = {}

local function make(weight: Enum.FontWeight): Font
	local font = Font.fromEnum(Enum.Font.Merriweather)
	font.Weight = weight
	return font
end

UiStyle.Regular = make(Enum.FontWeight.Regular)
UiStyle.Bold = make(Enum.FontWeight.Bold)
UiStyle.Heavy = make(Enum.FontWeight.Heavy)

-- Золото для акцентов и цвет пергамента для текста.
UiStyle.Gold = Color3.fromRGB(232, 199, 122)
UiStyle.Parchment = Color3.fromRGB(245, 236, 220)

-- Старый шрифт (Gotham) -> шрифт игры с похожей жирностью.
function UiStyle.from(font: Enum.Font): Font
	if font == Enum.Font.GothamBlack then
		return UiStyle.Heavy
	elseif font == Enum.Font.GothamBold then
		return UiStyle.Bold
	end
	return UiStyle.Regular
end

return UiStyle
