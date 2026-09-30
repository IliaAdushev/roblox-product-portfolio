-- Оформление интерфейса в стиле "дерево и латунь" (под базар и ДНК-машину). Только для клиента.
--
-- UiTheme.Skin(root) перекрашивает окно и всё, что в нём появится позже:
--   панель         тёмное дерево, латунная рамка, заклёпки по углам, лёгкий градиент
--   строки/плашки  дерево посветлее с тонкой латунной обводкой
--   кнопки         по смыслу: зелёная "да", красная "назад", латунная главная, серая выключенная
--   текст          кремовый, заголовки и кнопки шрифтом FredokaOne
-- Цветные точки (цвет ДНК или мутанта), цветной текст (редкость, статус) и маленькие значки не трогаются.
-- Так все окна получают единый стиль, а код окон почти не меняется.

local UiTheme = {}

UiTheme.Colors = {
	WoodDark = Color3.fromRGB(58, 38, 24),
	Wood = Color3.fromRGB(92, 62, 38),
	WoodLight = Color3.fromRGB(122, 84, 52),
	Brass = Color3.fromRGB(214, 172, 82),
	BrassDark = Color3.fromRGB(150, 108, 44),
	Cream = Color3.fromRGB(252, 238, 208),
	CreamDim = Color3.fromRGB(214, 190, 150),
	Ink = Color3.fromRGB(58, 36, 18),
	Go = Color3.fromRGB(92, 150, 68),
	Back = Color3.fromRGB(176, 76, 52),
	Off = Color3.fromRGB(104, 90, 76),
}

UiTheme.TitleFont = Enum.Font.FredokaOne
UiTheme.BodyFont = Enum.Font.GothamMedium

local C = UiTheme.Colors

local themeColors = {}
for _, c in pairs(C) do
	themeColors[c:ToHex()] = true
end

local function isTheme(c)
	return themeColors[c:ToHex()] == true
end

local function isCircle(obj)
	local corner = obj:FindFirstChildOfClass("UICorner")
	return corner ~= nil and corner.CornerRadius.Scale >= 0.5
end

local function isSmall(obj)
	local s = obj.AbsoluteSize
	return s.X > 0 and s.X <= 46 and s.Y <= 46
end

local function gradient(obj, top, bottom)
	local g = obj:FindFirstChild("ThemeGradient") or Instance.new("UIGradient")
	g.Name = "ThemeGradient"
	g.Rotation = 90
	g.Color = ColorSequence.new(top, bottom)
	g.Parent = obj
end

local function stroke(obj, color, thickness)
	local s = obj:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
end

-- Кнопка: цвет по смыслу исходного цвета.
local function skinButton(btn)
	local c = btn.BackgroundColor3
	if isTheme(c) or btn.BackgroundTransparency >= 1 then
		return
	end
	local h, s, v = c:ToHSV()
	local target, textColor
	-- Тёмные кнопки (например, невыбранные вкладки) деревянные, яркие акцентные латунные:
	-- так выбранная вкладка заметно отличается от остальных.
	if s < 0.2 or v < 0.4 then
		target, textColor = C.Off, C.CreamDim
	elseif h > 0.18 and h < 0.48 then
		target, textColor = C.Go, C.Cream
	elseif h < 0.07 or h > 0.93 then
		target, textColor = C.Back, C.Cream
	else
		-- Синие, фиолетовые и прочие акцентные кнопки становятся латунными.
		target, textColor = C.Brass, C.Ink
	end
	btn.BackgroundColor3 = target
	btn.TextColor3 = textColor
	btn.Font = UiTheme.TitleFont
	gradient(btn, Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200))
	stroke(btn, target == C.Brass and C.BrassDark or C.WoodDark, 2)
end

local function skinFrame(frame)
	if frame.BackgroundTransparency >= 0.95 or isCircle(frame) or isSmall(frame) then
		return
	end
	local c = frame.BackgroundColor3
	if isTheme(c) then
		return
	end
	-- Полупрозрачное чёрное затемнение за окном не трогаем.
	if c.R < 0.02 and c.G < 0.02 and c.B < 0.02 and frame.BackgroundTransparency >= 0.3 then
		return
	end
	local _, s, v = c:ToHSV()
	if s > 0.45 and v > 0.45 then
		return -- яркая цветная плашка (значок, выделение), пусть остаётся
	end
	if v < 0.17 then
		frame.BackgroundColor3 = C.WoodDark
		gradient(frame, Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190))
		stroke(frame, C.Brass, 3)
	else
		-- Выделенная строка (зеленоватая) чуть светлее обычной.
		local h = c:ToHSV()
		frame.BackgroundColor3 = (h > 0.2 and h < 0.45 and s > 0.1) and C.WoodLight or C.Wood
		stroke(frame, C.BrassDark, 1.5)
	end
end

local function skinText(label)
	local c = label.TextColor3
	if isTheme(c) then
		return
	end
	local _, s, v = c:ToHSV()
	if s < 0.25 then
		label.TextColor3 = (v > 0.85) and C.Cream or C.CreamDim
	end
	if label.Font == Enum.Font.GothamBold then
		label.Font = UiTheme.TitleFont
	elseif label.Font == Enum.Font.Gotham then
		label.Font = UiTheme.BodyFont
	end
end

local function skinOne(obj)
	if obj:GetAttribute("NoTheme") then
		return
	end
	if obj:IsA("TextButton") then
		skinButton(obj)
		skinText(obj)
	elseif obj:IsA("TextLabel") then
		skinText(obj)
		if obj.BackgroundTransparency < 0.95 then
			skinFrame(obj)
		end
	elseif obj:IsA("Frame") or obj:IsA("ScrollingFrame") then
		skinFrame(obj)
		if obj:IsA("ScrollingFrame") then
			obj.ScrollBarImageColor3 = C.Brass
		end
	end
end

-- Латунные заклёпки по углам панели.
function UiTheme.Rivets(panel)
	for _, pos in ipairs({ UDim2.new(0, 8, 0, 8), UDim2.new(1, -8, 0, 8), UDim2.new(0, 8, 1, -8), UDim2.new(1, -8, 1, -8) }) do
		local r = Instance.new("Frame")
		r.Name = "Rivet"
		r.AnchorPoint = Vector2.new(0.5, 0.5)
		r.Position = pos
		r.Size = UDim2.fromOffset(9, 9)
		r.BackgroundColor3 = C.Brass
		r.ZIndex = panel.ZIndex + 5
		r:SetAttribute("NoTheme", true)
		r.Parent = panel
		Instance.new("UICorner", r).CornerRadius = UDim.new(0.5, 0)
	end
end

-- Рамки, которые окно добавляет само (например, зелёная у денег), тоже становятся латунными.
local function skinStroke(st)
	local parent = st.Parent
	if not parent or parent:GetAttribute("NoTheme") or isTheme(st.Color) then
		return
	end
	st.Color = parent:GetAttribute("ThemePanel") and C.Brass or C.BrassDark
end

local function watch(obj)
	if obj:IsA("UIStroke") then
		skinStroke(obj)
		return
	end
	skinOne(obj)
	if obj:IsA("GuiObject") then
		-- Код окна может сам поменять цвет позже (например, выбранная вкладка): перекрашиваем снова.
		obj:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
			skinOne(obj)
		end)
		if obj:IsA("TextLabel") or obj:IsA("TextButton") then
			obj:GetPropertyChangedSignal("TextColor3"):Connect(function()
				skinText(obj)
			end)
		end
	end
end

-- panel: главная панель окна (получает заклёпки), root: всё, что перекрашивать (обычно сам ScreenGui).
function UiTheme.Skin(root, panel)
	for _, obj in ipairs(root:GetDescendants()) do
		watch(obj)
	end
	root.DescendantAdded:Connect(function(obj)
		-- Размер известен после вставки в дерево: даём кадр на раскладку.
		task.defer(watch, obj)
	end)
	if panel then
		panel:SetAttribute("ThemePanel", true)
		UiTheme.Rivets(panel)
		panel.BackgroundColor3 = C.WoodDark
		stroke(panel, C.Brass, 4)
	end
end

return UiTheme
