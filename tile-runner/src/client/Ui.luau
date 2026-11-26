-- Маленький помощник для интерфейса: создать объект с свойствами и детьми одной строкой.

local Ui = {}

Ui.Colors = {
	Panel = Color3.fromRGB(18, 20, 28),
	Text = Color3.fromRGB(240, 240, 245),
	Dim = Color3.fromRGB(160, 165, 180),
	Gold = Color3.fromRGB(255, 205, 50),
	Green = Color3.fromRGB(90, 220, 120),
	Red = Color3.fromRGB(240, 70, 70),
}

function Ui.new(class: string, props: { [string]: any }?, children: { Instance }?): any
	local o = Instance.new(class)
	if props then
		local parent = props.Parent
		for k, v in props do
			if k ~= "Parent" then
				(o :: any)[k] = v
			end
		end
		if children then
			for _, c in children do
				c.Parent = o
			end
		end
		if parent then
			o.Parent = parent
		end
	end
	return o
end

-- Экран под «дизайнерский» размер 1280×720: на телефоне всё уменьшается целиком, на ПК как есть.
-- Возвращает невидимую рамку на весь экран: в неё и кладём интерфейс (вместо ScreenGui).
local DESIGN = Vector2.new(1280, 720)

function Ui.screen(props: { [string]: any }): Frame
	local gui = Ui.new("ScreenGui", props)
	local root = Ui.new("Frame", {
		Name = "Fit",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	})
	local scale = Ui.new("UIScale", { Parent = root })
	local function fit()
		local v = workspace.CurrentCamera.ViewportSize
		local s = math.clamp(math.min(v.X / DESIGN.X, v.Y / DESIGN.Y), 0.5, 1)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	fit()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	return root
end

function Ui.label(props: { [string]: any }): TextLabel
	local l = Ui.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Ui.Colors.Text,
		TextScaled = true,
	})
	for k, v in props do
		(l :: any)[k] = v
	end
	return l
end

function Ui.stroke(parent: Instance, thickness: number?, color: Color3?)
	-- у кнопок и панелей обводим рамку, у надписей сам текст
	local mode = if parent:IsA("TextLabel")
		then Enum.ApplyStrokeMode.Contextual
		else Enum.ApplyStrokeMode.Border
	return Ui.new("UIStroke", {
		ApplyStrokeMode = mode,
		Thickness = thickness or 2,
		Color = color or Color3.new(0, 0, 0),
		Transparency = 0.2,
		Parent = parent,
	})
end

-- значок слева на кнопке (эмодзи), текст сдвигается вправо. Кнопка с UIPadding сверху/снизу
function Ui.icon(b: TextButton, glyph: string)
	local pad = b:FindFirstChildOfClass("UIPadding") or Ui.new("UIPadding", { Parent = b })
	pad.PaddingLeft = UDim.new(0, 50)
	pad.PaddingRight = UDim.new(0, 10)
	Ui.new("TextLabel", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -44, 0.5, 0),
		Size = UDim2.new(0, 38, 1.5, 0),
		BackgroundTransparency = 1,
		Text = glyph,
		TextScaled = true,
		Font = Enum.Font.GothamBlack,
		ZIndex = b.ZIndex + 1,
		Parent = b,
	})
end

function Ui.corner(parent: Instance, r: number?)
	return Ui.new("UICorner", { CornerRadius = UDim.new(0, r or 12), Parent = parent })
end

return Ui
