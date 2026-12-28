-- Общие элементы интерфейса в стиле игры: толстые цветные кнопки, окна с цветной шапкой,
-- тёмное тело, крупный шрифт FredokaOne. Одно окно открыто за раз.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Lang = require(Shared.Lang)

local UiKit = {}

UiKit.FONT = Enum.Font.FredokaOne
UiKit.OUTLINE = Color3.fromRGB(22, 14, 40) -- одна тёмная обводка у всего
UiKit.OUTLINE_W = 3

-- тень/низ: темнее и сдвинуто к синему (так делают в "дорогих" Roblox-интерфейсах)
function UiKit.shade(c: Color3, k: number): Color3
	local h, sat, v = c:ToHSV()
	local target = 0.7
	local dh = ((target - h + 0.5) % 1) - 0.5
	return Color3.fromHSV((h + dh * 0.12) % 1, math.min(sat * 1.05, 1), v * k)
end
UiKit.colors = {
	panel = Color3.fromRGB(38, 38, 52),
	panel2 = Color3.fromRGB(28, 22, 50),
	text = Color3.fromRGB(255, 255, 255),
	dim = Color3.fromRGB(180, 180, 200),
	purple = Color3.fromRGB(150, 90, 240),
	green = Color3.fromRGB(80, 200, 90),
	yellow = Color3.fromRGB(250, 200, 50),
	orange = Color3.fromRGB(250, 140, 50),
	blue = Color3.fromRGB(60, 140, 240),
	red = Color3.fromRGB(230, 60, 60),
	pink = Color3.fromRGB(240, 90, 190),
	gray = Color3.fromRGB(120, 120, 140),
	cyan = Color3.fromRGB(60, 200, 230),
}

local player = Players.LocalPlayer
local screen: ScreenGui? = nil
UiKit.resized = Instance.new("BindableEvent") -- поменялся размер экрана или масштаб

-- размер экрана в единицах интерфейса (уже с учётом масштаба)
function UiKit.canvas(): Vector2
	local g = UiKit.screen()
	local s = (g:FindFirstChild("Scale") :: UIScale).Scale
	return g.AbsoluteSize / s
end

function UiKit.isTouch(): boolean
	local UIS = game:GetService("UserInputService")
	return UIS.TouchEnabled and not UIS.KeyboardEnabled
end

function UiKit.screen(): ScreenGui
	if screen then
		return screen
	end
	local g = Instance.new("ScreenGui")
	g.Name = "HoleUI"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = 10
	local scale = Instance.new("UIScale")
	scale.Name = "Scale"
	scale.Parent = g
	-- не залезать под вырез и закруглённые углы телефона
	g.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	g.Parent = player:WaitForChild("PlayerGui")
	-- масштаб под экран: эталон 1280×720. На низком экране (телефон) эталон меньше, 1000×540,
	-- иначе всё ужимается почти вдвое и подписи не прочитать (автор 2026-11-15)
	local function fit()
		local v = workspace.CurrentCamera.ViewportSize
		if v.Y < 600 then
			scale.Scale = math.clamp(math.min(v.X / 1000, v.Y / 540), 0.5, 1)
		else
			scale.Scale = math.clamp(math.min(v.X / 1280, v.Y / 720), 0.55, 1.4)
		end
		UiKit.resized:Fire()
	end
	fit()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	screen = g
	return g
end

function UiKit.corner(parent: Instance, r: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 12)
	c.Parent = parent
	return c
end

function UiKit.stroke(parent: Instance, color: Color3?, thick: number?)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.fromRGB(20, 20, 30)
	s.Thickness = thick or 3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

-- обводка текста: толстая тёмная, как в Roblox-симуляторах
function UiKit.textStroke(t: GuiObject, thick: number?, color: Color3?)
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Thickness = thick or 2.5
	s.Color = color or Color3.fromRGB(25, 15, 45)
	s.LineJoinMode = Enum.LineJoinMode.Bevel
	s.Parent = t
	return s
end

function UiKit.label(parent: Instance, text: string, size: number, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = UiKit.FONT
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color or UiKit.colors.text
	l.TextStrokeTransparency = 1
	UiKit.textStroke(l, math.clamp(size / 7, 1.5, 4))
	l.Parent = parent
	return l
end

-- эмодзи кнопок → имя 3D-иконки (Icons3D)
local ICONS = {
	["🎁"] = "gift",
	["🛒"] = "shop",
	["📖"] = "book",
	["🏆"] = "trophy",
	["⬆️"] = "upgrade",
	["📊"] = "boards",
	["⚙️"] = "settings",
	["👥"] = "party",
}
function UiKit.iconName(emoji: string): string
	return ICONS[emoji] or emoji
end

-- узор "лего"-пупырок поверх плашки (светлые квадратики с обводкой)
function UiKit.studs(parent: GuiObject, cell: number?, alpha: number?)
	local holder = Instance.new("Frame")
	holder.Name = "Studs"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.ClipsDescendants = true
	holder.ZIndex = parent.ZIndex
	local c = cell or 16
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(c * 0.62, c * 0.62)
	grid.CellPadding = UDim2.fromOffset(c * 0.38, c * 0.38)
	grid.Parent = holder
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, c * 0.25)
	pad.PaddingTop = UDim.new(0, c * 0.25)
	pad.Parent = holder
	local w = parent.AbsoluteSize.X > 0 and parent.AbsoluteSize.X or 700
	local h = parent.AbsoluteSize.Y > 0 and parent.AbsoluteSize.Y or 80
	local n = math.min(math.ceil(w / c) * math.ceil(h / c), 260)
	for _ = 1, n do
		local d = Instance.new("Frame")
		d.BackgroundColor3 = Color3.new(1, 1, 1)
		d.BackgroundTransparency = 1 - (alpha or 0.13)
		d.BorderSizePixel = 0
		local cr = Instance.new("UICorner")
		cr.CornerRadius = UDim.new(0, c * 0.14)
		cr.Parent = d
		local st = Instance.new("UIStroke")
		st.Color = Color3.new(0, 0, 0)
		st.Transparency = 0.85
		st.Thickness = 1
		st.Parent = d
		d.Parent = holder
	end
	holder.Parent = parent
	return holder
end

-- кнопка "с объёмом": верх светлее, внизу тёмная полоса-бортик (оттенок к синему),
-- блик сверху, светлая внутренняя кромка, одинаковая тёмная обводка у всех кнопок.
-- Цвет меняется через BackgroundColor3 (градиент умножает его), поэтому вызывающий код не меняется.
function UiKit.button(parent: Instance, text: string, color: Color3, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = color
	b.Font = UiKit.FONT
	b.Text = text
	b.TextColor3 = UiKit.colors.text
	b.TextSize = 22
	b.TextStrokeTransparency = 1
	UiKit.textStroke(b, 3)
	UiKit.corner(b, 10)
	UiKit.stroke(b, UiKit.OUTLINE, UiKit.OUTLINE_W)
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.78, Color3.fromRGB(215, 215, 225)),
		ColorSequenceKeypoint.new(0.8, Color3.fromRGB(140, 140, 175)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(125, 125, 165)),
	})
	grad.Rotation = 90
	grad.Parent = b
	-- блик в верхней части
	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.Active = false
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.78
	shine.BorderSizePixel = 0
	shine.AnchorPoint = Vector2.new(0.5, 0)
	shine.Position = UDim2.new(0.5, 0, 0, 4)
	shine.Size = UDim2.new(1, -12, 0.32, 0)
	UiKit.corner(shine, 6)
	shine.Parent = b
	-- светлая внутренняя кромка
	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.Active = false
	edge.BackgroundTransparency = 1
	edge.Position = UDim2.fromOffset(2, 2)
	edge.Size = UDim2.new(1, -4, 0.8, -3)
	UiKit.corner(edge, 8)
	local es = UiKit.stroke(edge, Color3.new(1, 1, 1), 2)
	es.Transparency = 0.55
	edge.Parent = b
	b.Activated:Connect(function()
		local s = b:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		s.Parent = b
		s.Scale = 0.92
		TweenService:Create(s, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		onClick()
	end)
	-- лёгкое увеличение под мышкой
	b.MouseEnter:Connect(function()
		local s = b:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		s.Parent = b
		TweenService:Create(s, TweenInfo.new(0.1), { Scale = 1.05 }):Play()
	end)
	b.MouseLeave:Connect(function()
		local s = b:FindFirstChildOfClass("UIScale")
		if s then
			TweenService:Create(s, TweenInfo.new(0.1), { Scale = 1 }):Play()
		end
	end)
	b.Parent = parent
	return b
end

-- окна: открыто одно за раз
local openWindow: Frame? = nil
UiKit.windowChanged = Instance.new("BindableEvent")

function UiKit.closeWindow()
	if openWindow then
		openWindow.Visible = false
		openWindow = nil
		UiKit.windowChanged:Fire(nil)
	end
end

function UiKit.openWindow(w: Frame)
	if openWindow == w then
		UiKit.closeWindow()
		return
	end
	UiKit.closeWindow()
	openWindow = w
	w.Visible = true
	-- окно целиком влезает в экран: сверху место под меню Roblox (64), снизу отступ 20.
	-- На телефоне большое окно чуть уменьшается
	local c = UiKit.canvas()
	local k = math.min(1, (c.Y - 84) / w.Size.Y.Offset, (c.X - 40) / w.Size.X.Offset)
	w.Position = UDim2.new(0.5, 0, 0, (64 + c.Y - 20) / 2)
	local s = w:FindFirstChild("Pop") :: UIScale
	s.Scale = 0.85 * k
	TweenService:Create(s, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = k }):Play()
	UiKit.windowChanged:Fire(w)
end

-- окно с цветной шапкой: возвращает (окно, тело)
function UiKit.window(title: string, icon: string, color: Color3): (Frame, Frame)
	local w = Instance.new("Frame")
	w.Name = title
	w.AnchorPoint = Vector2.new(0.5, 0.5)
	w.Position = UDim2.fromScale(0.5, 0.52)
	w.Size = UDim2.fromOffset(640, 440)
	w.ZIndex = 20 -- поверх кнопок HUD (PvP, музыка, подсказки)
	-- тело окна в тон шапке, тёмное, с узором пупырок по всей площади
	w.BackgroundColor3 = UiKit.shade(color, 0.42)
	w.Visible = false
	UiKit.corner(w, 16)
	UiKit.stroke(w, UiKit.OUTLINE, UiKit.OUTLINE_W + 1)
	local bodyClip = Instance.new("CanvasGroup")
	bodyClip.Name = "BodyStuds"
	bodyClip.BackgroundTransparency = 1
	bodyClip.Size = UDim2.fromScale(1, 1)
	bodyClip.GroupTransparency = 0.5
	UiKit.corner(bodyClip, 16)
	bodyClip.Parent = w
	local bodyStuds = Instance.new("Frame")
	bodyStuds.BackgroundTransparency = 1
	bodyStuds.Size = UDim2.fromOffset(900, 620)
	bodyStuds.Parent = bodyClip
	UiKit.studs(bodyStuds, 34, 0.09)
	local pop = Instance.new("UIScale")
	pop.Name = "Pop"
	pop.Parent = w

	local head = Instance.new("Frame")
	head.Size = UDim2.new(1, 0, 0, 62)
	head.BackgroundColor3 = color
	UiKit.corner(head, 16)
	head.Parent = w
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190))
	grad.Rotation = 90
	grad.Parent = head
	UiKit.stroke(head, UiKit.OUTLINE, UiKit.OUTLINE_W)
	local studsHolder = Instance.new("Frame")
	studsHolder.BackgroundTransparency = 1
	studsHolder.Size = UDim2.fromOffset(900, 62)
	studsHolder.Parent = head
	local clip = Instance.new("CanvasGroup")
	clip.BackgroundTransparency = 1
	clip.Size = UDim2.fromScale(1, 1)
	clip.ZIndex = 1
	clip.Parent = head
	UiKit.corner(clip, 16)
	studsHolder.Parent = clip
	UiKit.studs(studsHolder, 18, 0.16)
	-- глянцевые косые полосы на шапке
	for i = 0, 5 do
		local stripe = Instance.new("Frame")
		stripe.BackgroundColor3 = Color3.new(1, 1, 1)
		stripe.BackgroundTransparency = 0.82
		stripe.BorderSizePixel = 0
		stripe.Size = UDim2.fromOffset(14, 140)
		stripe.AnchorPoint = Vector2.new(0.5, 0.5)
		stripe.Position = UDim2.fromOffset(120 + i * 150, 31)
		stripe.Rotation = 35
		stripe.Parent = clip
	end
	local iconBox = Instance.new("Frame")
	iconBox.BackgroundTransparency = 1
	iconBox.Position = UDim2.fromOffset(10, 4)
	iconBox.Size = UDim2.fromOffset(54, 54)
	iconBox.ZIndex = 5
	iconBox.Parent = head
	local Icons3D = require(script.Parent.Icons3D)
	local hasIcon = Icons3D.make(iconBox, UiKit.iconName(icon)) ~= nil
	local t = UiKit.label(head, (if hasIcon then "" else icon .. "  ") .. string.lower(Lang.t(title)), 34)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Position = UDim2.fromOffset(if hasIcon then 72 else 18, 0)
	t.Size = UDim2.new(1, -200, 1, 0)
	t.ZIndex = 5
	local titleStroke = t:FindFirstChildOfClass("UIStroke") :: UIStroke
	titleStroke.Thickness = 3.5

	local balance = UiKit.label(head, "", 22)
	balance.ZIndex = 5
	balance.Name = "Balance"
	balance.AnchorPoint = Vector2.new(1, 0.5)
	balance.Position = UDim2.new(1, -70, 0.5, 0)
	balance.Size = UDim2.fromOffset(150, 34)
	balance.BackgroundTransparency = 0.3
	balance.BackgroundColor3 = UiKit.shade(color, 0.3)
	UiKit.corner(balance, 8)
	UiKit.stroke(balance, UiKit.OUTLINE, 2)
	local function upd()
		balance.Text = "✨ " .. UiKit.short(player:GetAttribute("Matter") or 0)
	end
	upd()
	player:GetAttributeChangedSignal("Matter"):Connect(upd)

	local close = UiKit.button(head, "X", UiKit.colors.red, UiKit.closeWindow)
	close.ZIndex = 5
	close.AnchorPoint = Vector2.new(1, 0.5)
	close.Position = UDim2.new(1, -12, 0.5, 0)
	close.Size = UDim2.fromOffset(46, 46)
	close.TextSize = 26

	local bodyGrad = Instance.new("UIGradient")
	bodyGrad.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 175))
	bodyGrad.Rotation = 90
	bodyGrad.Parent = w

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(14, 74)
	body.Size = UDim2.new(1, -28, 1, -88)
	body.Parent = w

	w.Parent = UiKit.screen()
	return w, body
end

-- прокручиваемый список внутри тела окна
function UiKit.list(parent: Instance, padding: number?): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.Size = UDim2.fromScale(1, 1)
	s.ScrollBarThickness = 8
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.CanvasSize = UDim2.new()
	local l = Instance.new("UIListLayout")
	l.Padding = UDim.new(0, padding or 8)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Parent = s
	s.Parent = parent
	return s
end

-- 1234 → 1,234; 1234567 → 1.23M; дальше B, T, Qa, Qi
function UiKit.short(n: number): string
	n = math.floor(n)
	if n >= 1e6 then
		local suf = { "K", "M", "B", "T", "Qa", "Qi", "Sx" }
		local i = 0
		local v = n
		while v >= 1000 and i < #suf do
			v /= 1000
			i += 1
		end
		return string.format("%.2f%s", v, suf[i])
	end
	local s = tostring(n)
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end

return UiKit
