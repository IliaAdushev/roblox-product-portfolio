--!strict
-- Экран прокачки (задача 2.3, У1, дизайн-док «Экран прокачки», Б13, Б20; У4: карточки как карты таро).
-- Посередине 3 крупные карточки: иконка, название, эффект одной строкой, цифры «было → станет», 10 точек уровня
-- оружия (последняя особая: легендарка). У4: цвет карточки = редкость (Config.LevelUi.Rarity), карточки появляются
-- рубашкой вверх и по очереди переворачиваются лицом (Config.LevelUi.Card.Flip), до переворота выбрать нельзя.
-- Иконки: 3D модели в медальоне (UiKit.Medallion). Справа статы игрока, слева оружие.
-- ПК: наведение подсвечивает стат и оружие, клик или клавиши 1, 2, 3 берут карточку.
-- Телефон: первое касание выделяет, кнопка «Взять» под карточкой подтверждает.
-- Кооп: таймер выбора (сервер сам возьмёт случайную, когда время выйдет). Пока экран открыт, персонаж не ходит
-- (Config.Levels.LockMove). Карточки и проверку выбора делает сервер (LevelService), клиент только показывает.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return -- только на сервере забега
end
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local U = Config.LevelUi
local T = U.Texts
local CD = U.Card
local SD = U.Side
local player = Players.LocalPlayer
local rgb = UiKit.Rgb
local remotes = ReplicatedStorage:WaitForChild("LevelRemotes")
local chooseRemote = remotes:WaitForChild("Choose") :: RemoteEvent
local MOVE_INPUTS: { any } = {
	Enum.PlayerActions.CharacterForward,
	Enum.PlayerActions.CharacterBackward,
	Enum.PlayerActions.CharacterLeft,
	Enum.PlayerActions.CharacterRight,
	Enum.PlayerActions.CharacterJump,
	Enum.KeyCode.W,
	Enum.KeyCode.A,
	Enum.KeyCode.S,
	Enum.KeyCode.D,
	Enum.KeyCode.Up,
	Enum.KeyCode.Down,
	Enum.KeyCode.Left,
	Enum.KeyCode.Right,
	Enum.KeyCode.Space,
	Enum.KeyCode.Thumbstick1,
	Enum.KeyCode.ButtonA,
}

local gui = Instance.new("ScreenGui")
gui.Name = "GrimforgeLevelUp"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 10
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = false

local dim = Instance.new("Frame")
dim.Name = "Dim"
dim.Size = UDim2.fromScale(1, 1)
dim.BackgroundColor3 = Color3.new(0, 0, 0)
dim.BackgroundTransparency = U.Dim
dim.BorderSizePixel = 0
dim.Parent = gui

local W, H = U.Design[1], U.Design[2]
local root = Instance.new("Frame")
root.Name = "Root"
root.AnchorPoint = Vector2.new(0.5, 0.5)
root.Position = UDim2.fromScale(0.5, 0.5)
root.Size = UDim2.fromOffset(W, H)
root.BackgroundTransparency = 1
root.Parent = gui
local scale = Instance.new("UIScale")
scale.Parent = root

local function text(name: string, size: number, color: { number }, parent: Instance): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.FontFace = UiKit.RunFont()
	t.TextSize = size
	t.TextColor3 = rgb(color)
	t.Parent = parent
	return t
end

local function panelLook(f: GuiObject, stroke: { number }?, thickness: number?)
	f.BackgroundColor3 = rgb(U.Panel)
	f.BackgroundTransparency = U.PanelTransparency
	f.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = f
	if stroke then
		local s = Instance.new("UIStroke")
		s.Name = "Stroke"
		s.Color = rgb(stroke)
		s.Thickness = thickness or 1
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = f
	end
end

local title = text("Title", U.TitleSize, U.Accent, root)
title.FontFace = UiKit.RunFont(true)
title.Size = UDim2.new(1, 0, 0, U.TitleSize + 6)
title.Position = UDim2.fromOffset(0, 40)

local timer = text("Timer", U.TimerSize, U.Text, root)
timer.Size = UDim2.new(1, 0, 0, U.TimerSize + 4)
timer.Position = UDim2.fromOffset(0, 40 + U.TitleSize + 12)

local rowW = 3 * CD.Width + 2 * CD.Gap
local cardsTop = 170
local cardsArea = Instance.new("Frame")
cardsArea.Name = "Cards"
cardsArea.BackgroundTransparency = 1
cardsArea.Size = UDim2.fromOffset(rowW, CD.Height + CD.TakeHeight + 20)
cardsArea.Position = UDim2.fromOffset((W - rowW) / 2, cardsTop)
cardsArea.Parent = root

-- ---------- боковые панели ----------
local function sidePanel(name: string, caption: string, x: number): Frame
	local p = Instance.new("Frame")
	p.Name = name
	p.Size = UDim2.fromOffset(SD.Width, CD.Height)
	p.Position = UDim2.fromOffset(x, cardsTop)
	panelLook(p, U.TextDim, 1)
	p.Parent = root
	local t = text("Caption", SD.TitleSize, U.Accent, p)
	t.FontFace = UiKit.RunFont(true)
	t.Size = UDim2.new(1, 0, 0, SD.TitleSize + 16)
	t.Text = caption
	return p
end

local inventory = sidePanel("Inventory", T.Inventory, (W - rowW) / 2 - SD.Gap - SD.Width)
local stats = sidePanel("Stats", T.Stats, (W + rowW) / 2 + SD.Gap)

-- обычный экран: панели по бокам. Низкий экран (телефон лёжа): только карточки, крупнее, заголовок выше,
-- а панели «Оружие» и «Статы» открывает и закрывает кнопка в правом верхнем углу (поверх карточек)
local K = U.Compact
local panelsOpen = false
local statsButton = Instance.new("TextButton")
statsButton.Name = "StatsButton"
statsButton.AutoButtonColor = true
statsButton.Size = UDim2.fromOffset(K.Button.Width, K.Button.Height)
panelLook(statsButton, U.Accent, 2)
statsButton.FontFace = UiKit.RunFont(true)
statsButton.TextSize = K.Button.TextSize
statsButton.Text = T.Stats
statsButton.ZIndex = 4
statsButton.Visible = false
statsButton.Parent = root

local function layout()
	local vp = workspace.CurrentCamera.ViewportSize
	local compact = vp.Y < K.Below
	local top = if compact then K.TitleTop else 40
	cardsTop = if compact then K.CardsTop else 170
	local h = if compact then cardsTop + CD.Height + CD.TakeHeight + 20 else H
	local w = if compact then rowW + 2 * K.Margin else W
	title.Position = UDim2.fromOffset(0, top)
	timer.Position = UDim2.fromOffset(0, top + U.TitleSize + 4)
	cardsArea.Position = UDim2.fromOffset(cardsArea.Position.X.Offset, cardsTop)
	-- ПК: панели по бокам от карточек. Телефон: поверх крайних карточек, только когда открыты кнопкой
	local invX = if compact then (W - rowW) / 2 else (W - rowW) / 2 - SD.Gap - SD.Width
	local statX = if compact then (W + rowW) / 2 - SD.Width else (W + rowW) / 2 + SD.Gap
	inventory.Position = UDim2.fromOffset(invX, cardsTop)
	stats.Position = UDim2.fromOffset(statX, cardsTop)
	inventory.Visible = not compact or panelsOpen
	stats.Visible = not compact or panelsOpen
	inventory.ZIndex = if compact then 3 else 1
	stats.ZIndex = if compact then 3 else 1
	inventory.BackgroundTransparency = if compact then 0 else U.PanelTransparency
	stats.BackgroundTransparency = if compact then 0 else U.PanelTransparency
	statsButton.Visible = compact
	statsButton.Position = UDim2.fromOffset((W + w) / 2 - K.Margin - K.Button.Width, top + K.Button.Top)
	statsButton.BackgroundColor3 = rgb(if panelsOpen then U.Accent else U.Panel)
	statsButton.TextColor3 = rgb(if panelsOpen then U.Panel else U.Accent)
	root.Size = UDim2.fromOffset(W, h)
	scale.Scale = math.clamp(math.min(vp.X / w, vp.Y / h), U.MinScale, 1)
end
layout()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
statsButton.Activated:Connect(function()
	panelsOpen = not panelsOpen
	layout()
end)

-- самый крупный размер (от size вниз до minSize), при котором строка влезает в maxW точек макета
local function fitTextSize(str: string, face: Font, size: number, maxW: number, minSize: number): number
	local params = Instance.new("GetTextBoundsParams")
	params.Text = str
	params.Font = face
	params.Width = 100000
	for s = size, minSize, -1 do
		params.Size = s
		local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
		if not ok or bounds.X <= maxW then
			return s
		end
	end
	return minSize
end

-- высота текста str при ширине maxW (с переносом строк)
local function textHeight(str: string, face: Font, size: number, maxW: number): number
	local params = Instance.new("GetTextBoundsParams")
	params.Text = str
	params.Font = face
	params.Size = size
	params.Width = maxW
	local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
	return if ok then bounds.Y else size * 2
end

type Row = { frame: Frame, value: TextLabel }
local function makeRow(parent: Frame, i: number, label: string, icon: string?, legend: boolean?): Row
	local f = Instance.new("Frame")
	f.Name = "Row" .. i
	f.BackgroundColor3 = rgb(U.Accent)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Size = UDim2.new(1, -16, 0, SD.RowHeight)
	f.Position = UDim2.fromOffset(8, SD.TitleSize + 18 + (i - 1) * (SD.RowHeight + 4))
	f.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = f
	local left = 8
	if icon then
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(SD.Icon, SD.RowHeight)
		holder.Position = UDim2.fromOffset(4, 0)
		holder.Parent = f
		UiKit.Medallion(icon, SD.Icon, holder, 3, nil, legend) -- Лг1: золотая рамка у оружия 10-го уровня
		left = SD.Icon + 10
	end
	local l = text("Label", SD.RowSize, U.Text, f)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Size = UDim2.new(0.55, -left, 1, 0)
	l.Position = UDim2.fromOffset(left, 0)
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = label
	-- У3: длинное название («Метательные ножи») уменьшается, пока не влезет (как заголовок карточки)
	l.TextSize = fitTextSize(label, l.FontFace, SD.RowSize, (SD.Width - 16) * 0.55 - left, SD.RowMin)
	local v = text("Value", SD.RowSize, U.Text, f)
	v.RichText = true
	v.TextXAlignment = Enum.TextXAlignment.Right
	v.Size = UDim2.new(0.45, -8, 1, 0)
	v.Position = UDim2.fromScale(0.55, 0)
	return { frame = f, value = v }
end

local function mark(r: Row, on: boolean)
	r.frame.BackgroundTransparency = if on then 0.75 else 1
	r.value.TextColor3 = rgb(if on then U.Accent else U.Text)
end

-- статы: ключ, подпись, значение сейчас
-- значение в строке панели: длинное «100% → 108%» уменьшается, чтобы влезть
local function setVal(r: Row, str: string)
	r.value.Text = str
	local plain = string.gsub(str, "<[^>]+>", "")
	r.value.TextSize = fitTextSize(plain, r.value.FontFace, SD.RowSize, (SD.Width - 16) * 0.45 - 8, SD.RowMin)
end

-- Пр1: Damage, Attack, Luck, Diff показываются, только если не 100% / не 0 (или их меняет карточка предмета на экране)
local STAT_KEYS = { "Level", "HP", "MaxHP", "WalkSpeed", "Pickup", "CritChance", "CritMultiplier", "Damage", "Attack", "Luck", "Diff", "Xp", "Coins" }
local OPTIONAL = { Damage = 1, Attack = 1, Luck = 0, Diff = 0, Xp = 0, Coins = 0 } -- значение по умолчанию
local STAT_ATTR = Config.Chests.Attr
local statRows: { [string]: Row } = {}
for i, key in STAT_KEYS do
	statRows[key] = makeRow(stats, i, (T :: any)[key], nil)
end

local function statNumber(key: string): number
	local a = (STAT_ATTR :: any)[key]
	local v = player:GetAttribute(a)
	return if typeof(v) == "number" then v else OPTIONAL[key]
end

-- какие строки видны: обычные всегда, новые только если не по умолчанию или нужны карточке (extra)
local function layoutStats(extra: { [string]: boolean })
	local shown = {}
	for _, key in STAT_KEYS do
		local opt = OPTIONAL[key]
		if not opt or statNumber(key) ~= opt or extra[key] then
			table.insert(shown, key)
		end
	end
	local avail = CD.Height - (SD.TitleSize + 18) - 8
	local step = math.min(SD.RowHeight + 4, avail / #shown)
	for _, key in STAT_KEYS do
		statRows[key].frame.Visible = table.find(shown, key) ~= nil
	end
	for i, key in shown do
		local f = statRows[key].frame
		f.Size = UDim2.new(1, -16, 0, step - 4)
		f.Position = UDim2.fromOffset(8, SD.TitleSize + 18 + (i - 1) * step)
	end
end
layoutStats({})

local function statNow(key: string): string
	if key == "Level" then
		return tostring(ReplicatedStorage:GetAttribute(Config.Xp.Attr.Level) or "")
	elseif key == "HP" or key == "MaxHP" then
		local v = player:GetAttribute(key)
		return if typeof(v) == "number" then UiKit.Num(v, 0) else ""
	elseif key == "WalkSpeed" then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		return UiKit.Num(if hum then hum.WalkSpeed else Config.Player.WalkSpeed, 1)
	elseif key == "Pickup" then
		local v = player:GetAttribute(STAT_ATTR.Pickup)
		return UiKit.Num(if typeof(v) == "number" then v else Config.Player.PickupRadius, 1)
	elseif key == "Damage" or key == "Attack" or key == "Luck" or key == "Diff" or key == "Xp" or key == "Coins" then
		return UiKit.Num(statNumber(key) * 100, 0) .. "%"
	elseif key == "CritChance" then
		return UiKit.Num(Config.Player.CritChance * 100, 1) .. "%"
	elseif key == "CritMultiplier" then
		return "x" .. UiKit.Num(Config.Player.CritMultiplier, 2)
	end
	return ""
end

-- строка «было → станет» по ключу Config.LevelUi.Lines
local function lineValue(key: string, v: number): string
	local spec = (U.Lines :: any)[key] or { key, 1 }
	local suffix = spec[3] or ""
	if suffix == "%" then
		v *= 100
	end
	return UiKit.Num(v, spec[2]) .. suffix
end

local ARROW = UiKit.Arrow()

local function lineText(line: { any }): string
	if line[1] == "Merge" then
		return tostring(line[2]) -- Сн1: имена слитых оружий, по строке на каждое
	end
	local spec = (U.Lines :: any)[line[1]] or { line[1] }
	if #line >= 3 then
		return spec[1] .. " " .. lineValue(line[1], line[2]) .. ARROW .. lineValue(line[1], line[3])
	end
	return spec[1] .. " " .. lineValue(line[1], line[2])
end

-- ---------- карточки ----------
type CardData = {
	id: string,
	kind: string,
	weapon: string?,
	item: string?, -- Пр1: предмет сундука (Config.Items.Kinds)
	stat: string?, -- Пр1: строка панели «Статы», которую он меняет
	from: number,
	to: number,
	rarity: string,
	lines: { { any } },
}
type Reel = { window: Frame, icons: { Frame }, count: number, final: number, laps: number, stop: number, speed: number }
type CardView = {
	reel: Reel?, -- Пр1: барабан слот-машины на рубашке (сундук)
	data: CardData,
	holder: Frame,
	flip: Frame, -- сжимается по ширине при перевороте
	button: TextButton,
	back: ImageLabel, -- рубашка
	face: Frame, -- лицо
	glows: { { frame: Frame, transparency: number } },
	take: TextButton,
	stroke: UIStroke,
	ready: boolean, -- карточка перевёрнута лицом, её можно выбрать
}

local offerId = 0
local cards: { CardView } = {}
local sent = false
local deadline = 0
local invRows: { [string]: Row } = {}
local newRow: Row? = nil

local function weaponTitle(id: string): string
	local cfg = (Config.Weapons :: any)[id]
	return if cfg and cfg.Title then cfg.Title else id
end

local function fillInventory(list: { { id: string, level: number } })
	UiKit.Release(inventory)
	for _, c in inventory:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	table.clear(invRows)
	for i, w in list do
		local r = makeRow(inventory, i, weaponTitle(w.id), w.id, w.level >= Config.Levels.WeaponCap)
		r.value.Text = T.LevelShort .. " " .. w.level
		invRows[w.id] = r
	end
	newRow = nil
end

local function highlight(i: number)
	local data = cards[i] and cards[i].data
	for key, r in statRows do
		setVal(r, statNow(key))
		mark(r, false)
	end
	local list = UiKit.ParseWeapons(player:GetAttribute(Config.Levels.Attr.Weapons))
	for _, w in list do
		local r = invRows[w.id]
		if r then
			r.value.Text = T.LevelShort .. " " .. w.level
			mark(r, false)
		end
	end
	if newRow then
		UiKit.Release(newRow.frame)
		newRow.frame:Destroy()
		newRow = nil
	end
	for j, c in cards do
		local on = j == i
		c.holder.Position = UDim2.fromOffset((j - 1) * (CD.Width + CD.Gap), if on then 0 else CD.HoverLift)
		c.stroke.Thickness = if on then CD.Stroke + 1 else CD.Stroke
	end
	if not data then
		return
	end
	if data.kind == "heal" then
		local r = statRows.HP
		setVal(r, lineValue("HP", data.lines[1][2]) .. ARROW .. lineValue("HP", data.lines[1][3]))
		mark(r, true)
	elseif data.kind == "item" then
		local r = data.stat and statRows[data.stat]
		if r then
			local l = data.lines[1]
			setVal(r, lineValue(l[1], l[2]) .. ARROW .. lineValue(l[1], l[3]))
			mark(r, true)
		end
	elseif data.weapon then
		local r = invRows[data.weapon]
		if r then
			r.value.Text = T.LevelShort .. " " .. data.from .. ARROW .. data.to
			mark(r, true)
		elseif data.kind == "new" then
			local nr = makeRow(inventory, #list + 1, weaponTitle(data.weapon), data.weapon)
			nr.value.Text = T.LevelShort .. " " .. data.to
			mark(nr, true)
			newRow = nr
		end
	end
end

-- персонаж не ходит, пока экран открыт: клавиши движения и прыжка «съедаются» (в этом месте нет PlayerModule,
-- поэтому через ContextActionService). Аватар и его анимации не трогаем.
local LOCK = "GrimforgeLevelUpLock"
local function lockMove(on: boolean)
	if not Config.Levels.LockMove then
		return
	end
	if on then
		ContextActionService:BindActionAtPriority(LOCK, function()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value + 100, table.unpack(MOVE_INPUTS))
	else
		ContextActionService:UnbindAction(LOCK)
	end
end

local function choose(i: number)
	local c = cards[i]
	if sent or not c or not c.ready then
		return
	end
	sent = true
	chooseRemote:FireServer(offerId, c.data.id)
end

local function pick(i: number)
	local card = cards[i]
	if not (card and card.ready) then
		return -- рубашкой вверх выбрать нельзя
	end
	highlight(i)
	for j, c in cards do
		c.take.Visible = j == i
	end
end

local function dots(parent: Frame, from: number, to: number)
	local n = Config.Levels.MaxDots
	local step = CD.Dot + 6
	local row = Instance.new("Frame")
	row.Name = "Dots"
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(0.5, 1)
	row.Position = UDim2.new(0.5, 0, 1, -CD.DotsBottom)
	row.Size = UDim2.fromOffset(n * step - 6, CD.Dot + 4)
	row.Parent = parent
	for k = 1, n do
		local d = Instance.new("Frame")
		d.Name = "Dot" .. k
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.fromOffset((k - 1) * step + CD.Dot / 2, (CD.Dot + 4) / 2)
		d.Size = UDim2.fromOffset(CD.Dot, CD.Dot)
		d.BorderSizePixel = 0
		local color = if k <= from then U.Text elseif k == to then (if k == n then U.Rarity.Legend.Glow else U.Accent) else U.Panel -- Лг1: последняя точка горит золотом
		d.BackgroundColor3 = rgb(color)
		local st = Instance.new("UIStroke")
		st.Thickness = 1.5
		st.Color = rgb(if k == n then U.Rarity.Legend.Glow else U.TextDim)
		st.Parent = d
		if k == n then
			d.Rotation = 45 -- последняя: ромб, будущая легендарка
		else
			local cr = Instance.new("UICorner")
			cr.CornerRadius = UDim.new(0.5, 0)
			cr.Parent = d
		end
		d.Parent = row
	end
end

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function shade(c: Color3, k: number): Color3
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

-- лицо карточки: цвет редкости (к низу темнее), узорная рамка, медальон, название, эффект, строки, точки
local function buildFace(data: CardData, rare: { [string]: any }, parent: Instance): Frame
	local cardColor = rgb(rare.Card)
	local pattern = rgb(rare.Pattern)
	local face = Instance.new("Frame")
	face.Name = "Face"
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.5)
	face.Size = UDim2.fromOffset(CD.Width, CD.Height) -- не сжимается при перевороте, её обрезает край карточки
	face.BackgroundColor3 = Color3.new(1, 1, 1)
	face.BorderSizePixel = 0
	face.Visible = false
	corner(face, CD.Corner)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(cardColor, shade(cardColor, CD.FaceShade))
	g.Rotation = 90
	g.Parent = face
	face.Parent = parent

	local frame = Instance.new("ImageLabel")
	frame.Name = "Frame"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	frame.Image = CD.FrameImage
	frame.ImageColor3 = pattern
	frame.Parent = face

	local tag = text("Tag", CD.DescSize, rare.Pattern, face)
	tag.Size = UDim2.new(1, 0, 0, 20)
	tag.Position = UDim2.fromOffset(0, CD.TagTop)
	tag.Text = if data.rarity == "Legend"
		then T.Legend
		elseif data.rarity == "Synergy" then T.Synergy
		elseif data.kind == "item" then (if data.rarity == "New" then T.ItemRare else T.Item) .. (if data.from > 0 then "  ·  " .. T.Owned .. data.from else "")
		elseif data.kind == "new" then T.NewWeapon
		elseif data.weapon then T.Upgrade
		else ""

	local iconBox = Instance.new("Frame")
	iconBox.Name = "IconBox"
	iconBox.BackgroundTransparency = 1
	iconBox.Size = UDim2.fromOffset(CD.Icon, CD.Icon)
	iconBox.Position = UDim2.fromOffset((CD.Width - CD.Icon) / 2, CD.IconTop)
	iconBox.Parent = face
	local iconKind = if data.item then "item:" .. data.item else data.weapon or data.kind
	if data.rarity == "Legend" and (Config.LevelUi.Icons.Models :: any)[iconKind .. "L"] then
		iconKind ..= "L" -- Сн2: на карточке «Легендарка» своя модель (канистра, кинжал)
	end
	UiKit.Medallion(iconKind, CD.Icon, iconBox, 3, pattern)

	local y = CD.IconTop + CD.Icon + 8
	local name = text("Name", CD.TitleSize, U.Text, face)
	name.FontFace = UiKit.RunFont(true)
	name.Size = UDim2.new(1, -2 * CD.TitlePad, 0, CD.TitleSize + 4)
	name.Position = UDim2.fromOffset(CD.TitlePad, y)
	name.TextScaled = false
	name.TextWrapped = false
	name.Text = if data.item
		then (Config.Items.Kinds :: any)[data.item].Title
		elseif data.weapon then weaponTitle(data.weapon)
		elseif data.kind == "heal" then T.Heal
		else T.Coins
	-- в одну строку: длинное название в широком шрифте уменьшается, а не обрезается
	name.TextSize = fitTextSize(name.Text, name.FontFace, CD.TitleSize, CD.Width - 2 * CD.TitlePad, CD.TitleMin)
	y += CD.TitleSize + 8

	local desc = text("Desc", CD.DescSize, U.Text, face)
	desc.TextTransparency = CD.DescTransparency
	desc.Position = UDim2.fromOffset(CD.TextPad, y)
	desc.TextWrapped = true
	desc.TextYAlignment = Enum.TextYAlignment.Top
	if data.item then
		desc.Text = (Config.Items.Kinds :: any)[data.item].Desc -- Пр1: эффект предмета в одну строку
	elseif data.kind == "synergy" and data.weapon then
		desc.Text = (Config.Synergies :: any)[data.weapon].Desc -- Сн1: одна строка эффекта
	elseif data.kind == "new" and data.weapon then
		desc.Text = (Config.Weapons :: any)[data.weapon].Desc or ""
	elseif data.weapon then
		desc.RichText = true
		desc.Text = T.UpgradeDesc .. " " .. data.from .. ARROW .. data.to
	elseif data.kind == "heal" then
		desc.Text = T.HealDesc
	else
		desc.Text = T.CoinsDesc
	end
	-- описание: высота по тексту, не больше DescLines строк
	local descW = CD.Width - 2 * CD.TextPad
	local plainDesc = string.gsub(desc.Text, "<[^>]+>", "")
	local descH = math.min(textHeight(plainDesc, desc.FontFace, CD.DescSize, descW), CD.DescSize * CD.DescLines + 2)
	desc.Size = UDim2.new(1, -2 * CD.TextPad, 0, descH + 2)
	y += descH + CD.DescGap

	-- строки «было → станет»: если не влезают над точками, шаг и размер уменьшаются
	local hasDots = data.weapon ~= nil and data.kind ~= "synergy"
	local bottom = CD.Height - (if hasDots then CD.DotsBottom + CD.Dot + CD.DotsGap else CD.DotsBottom)
	local n = #data.lines
	local step = CD.LineSize + 6
	if n > 0 and y + n * step > bottom then
		step = math.max((bottom - y) / n, CD.LineMin + 2)
	end
	local lineMax = math.min(CD.LineSize, step - 4)
	for k, line in data.lines do
		local l = text("Line" .. k, lineMax, U.Text, face)
		l.Size = UDim2.new(1, -2 * CD.TextPad + 16, 0, step)
		l.Position = UDim2.fromOffset(CD.TextPad - 8, y)
		l.RichText = true
		l.Text = lineText(line)
		-- длинная строка («Размер удара 110% → 120%») уменьшается, чтобы не вылезать за рамку
		local plain = string.gsub(l.Text, "<[^>]+>", "")
		l.TextSize = fitTextSize(plain, l.FontFace, lineMax, CD.Width - 2 * CD.TextPad + 16, CD.LineMin)
		y += step
	end
	if hasDots then
		dots(face, data.from, data.to)
	end
	return face
end

-- барабан слот-машины: круглое окно на рубашке, в нём лента иконок всех предметов по кругу в случайном порядке.
-- Лента крутится быстро и к моменту остановки (Config.Chests.Reel) замедляется и встаёт точно на выпавший предмет
local function buildReel(back: ImageLabel, data: CardData, rare: { [string]: any }, i: number): Reel
	local R = Config.Chests.Reel
	local order = table.clone(Config.Items.Order)
	for k = #order, 2, -1 do
		local j = math.random(k)
		order[k], order[j] = order[j], order[k]
	end
	local final = table.find(order, data.item) or 1
	local window = Instance.new("Frame")
	window.Name = "Reel"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(CD.Icon, CD.Icon)
	window.BackgroundColor3 = rgb(U.Icons.Medallion.Fill)
	window.BorderSizePixel = 0
	window.ClipsDescendants = true
	corner(window, CD.Icon)
	local st = Instance.new("UIStroke")
	st.Color = rgb(rare.Pattern)
	st.Thickness = 3
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = window
	window.Parent = back
	local icons = {}
	for k, id in order do
		local cell = Instance.new("Frame")
		cell.Name = "Cell" .. k
		cell.BackgroundTransparency = 1
		cell.Size = UDim2.fromOffset(CD.Icon, CD.Icon)
		cell.Parent = window
		UiKit.Medallion("item:" .. id, CD.Icon - 14, cell, 3)
		icons[k] = cell
	end
	local stop = R.StopFirst + (i - 1) * R.StopStep
	local speed = R.Speed
	local count = #order
	-- оборотов ленты: за время stop - Slow / 2 на скорости speed (в среднем)
	local laps = math.max(1, math.floor(speed * (stop - R.Slow / 2) / count + 0.5))
	return { window = window, icons = icons, count = count, final = final, laps = laps, stop = stop, speed = speed }
end

local function buildCard(i: number, data: CardData, chest: boolean): CardView
	local rare = (U.Rarity :: any)[data.rarity] or U.Rarity.Upgrade
	local holder = Instance.new("Frame")
	holder.Name = "Card" .. i
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(CD.Width, CD.Height + CD.TakeHeight + 10)
	holder.Position = UDim2.fromOffset((i - 1) * (CD.Width + CD.Gap), CD.HoverLift)
	holder.Parent = cardsArea

	-- flip: то, что сжимается по ширине при перевороте (свечение и сама карточка)
	local flip = Instance.new("Frame")
	flip.Name = "Flip"
	flip.BackgroundTransparency = 1
	flip.AnchorPoint = Vector2.new(0.5, 0)
	flip.Position = UDim2.new(0.5, 0, 0, CD.Flip.Rise)
	flip.Size = UDim2.fromOffset(CD.Width, CD.Height)
	flip.Parent = holder

	-- свечение: несколько слоёв цвета редкости вокруг карточки, сила по редкости (GlowPower)
	local glows = {}
	for k, tr in CD.Glow do
		local gl = Instance.new("Frame")
		gl.Name = "Glow" .. k
		gl.BorderSizePixel = 0
		gl.BackgroundColor3 = rgb(rare.Glow)
		local pad = CD.GlowStep * (#CD.Glow - k + 1)
		gl.Size = UDim2.new(1, 2 * pad, 1, 2 * pad)
		gl.Position = UDim2.fromOffset(-pad, -pad)
		corner(gl, CD.Corner + pad)
		local target = math.clamp(1 - (1 - tr) * rare.GlowPower, 0, 1)
		gl.BackgroundTransparency = 1
		gl.Parent = flip
		table.insert(glows, { frame = gl, transparency = target })
	end

	local b = Instance.new("TextButton")
	b.Name = "Button"
	b.Text = ""
	b.AutoButtonColor = false
	b.Size = UDim2.fromScale(1, 1)
	b.BackgroundColor3 = rgb(rare.Card)
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.ClipsDescendants = true
	corner(b, CD.Corner)
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Stroke"
	stroke.Color = rgb(rare.Pattern)
	stroke.Thickness = CD.Stroke
	stroke.Transparency = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	b.Parent = flip

	-- рубашка: ровный цвет редкости и узор цвета узора (картинка сжимается вместе с карточкой)
	local back = Instance.new("ImageLabel")
	back.Name = "Back"
	back.BackgroundTransparency = 1
	back.Size = UDim2.fromScale(1, 1)
	back.Image = CD.BackImage
	back.ImageColor3 = rgb(rare.Pattern)
	back.ImageTransparency = 1
	back.Parent = b

	local face = buildFace(data, rare, b)

	-- Пр1: слот-машина сундука: на рубашке окно-медальон, в нём барабан из иконок предметов, ленту мотает RenderStepped
	local reel: Reel? = nil
	if chest and data.item then
		reel = buildReel(back, data, rare, i)
	end

	local take = Instance.new("TextButton")
	take.Name = "Take"
	take.AutoButtonColor = true
	take.Size = UDim2.fromOffset(CD.Width, CD.TakeHeight)
	take.Position = UDim2.fromOffset(0, CD.Height + 10)
	panelLook(take, U.Accent, 2)
	take.FontFace = UiKit.RunFont(true)
	take.TextSize = CD.LineSize + 4
	take.TextColor3 = rgb(U.Accent)
	take.Text = CD.TakeText
	take.Visible = false
	take.Parent = holder
	take.Activated:Connect(function()
		choose(i)
	end)

	local view: CardView = {
		reel = reel,
		data = data,
		holder = holder,
		flip = flip,
		button = b,
		back = back,
		face = face,
		glows = glows,
		take = take,
		stroke = stroke,
		ready = false,
	}
	b.MouseEnter:Connect(function()
		if not sent and view.ready then
			pick(i)
			take.Visible = false
		end
	end)
	b.Activated:Connect(function(input: InputObject)
		if not view.ready then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			pick(i) -- телефон: первое касание только выделяет, берёт кнопка «Взять»
		else
			choose(i)
		end
	end)
	return view
end

-- показ: все карточки поднимаются рубашкой вверх, потом по очереди переворачиваются лицом
local showToken = 0
local function tween(obj: Instance, time: number, style: Enum.EasingStyle, dir: Enum.EasingDirection, goal: { [string]: any })
	TweenService:Create(obj, TweenInfo.new(time, style, dir), goal):Play()
end

local reelStart = 0
local function reveal(list: { CardView }, hold: number, chest: boolean)
	showToken += 1
	local token = showToken
	local F = CD.Flip
	reelStart = os.clock()
	for _, c in list do
		tween(c.flip, F.Appear, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { Position = UDim2.fromScale(0.5, 0) })
		tween(c.button, F.Appear, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { BackgroundTransparency = 0 })
		tween(c.back, F.Appear, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { ImageTransparency = 0 })
		tween(c.stroke, F.Appear, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { Transparency = 0 })
		for _, gl in c.glows do
			tween(gl.frame, F.Appear, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { BackgroundTransparency = gl.transparency })
		end
	end
	for i, c in list do
		-- Пр1: у сундука переворот после остановки барабана (слева направо), у уровня как раньше
		local R = Config.Chests.Reel
		local at = if chest and c.reel then R.StopFirst + (i - 1) * R.StopStep + R.FlipPause else F.Appear + hold + (i - 1) * F.Step
		task.delay(at, function()
			if token ~= showToken or not c.flip.Parent then
				return
			end
			-- половина переворота: сжать до нуля по ширине
			tween(c.flip, F.Half, Enum.EasingStyle.Quad, Enum.EasingDirection.In, { Size = UDim2.fromOffset(0, CD.Height) })
			task.delay(F.Half, function()
				if token ~= showToken or not c.flip.Parent then
					return
				end
				c.back.Visible = false
				c.face.Visible = true
				tween(c.flip, F.Half, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { Size = UDim2.fromOffset(CD.Width, CD.Height) })
				task.delay(F.Half, function()
					if token == showToken then
						c.ready = true
					end
				end)
			end)
		end)
	end
end

-- Config.Test.CardPreview: 4 тестовые карточки (чёрная, синяя, золотая, фиолетовая), выбор любой берёт первую настоящую
local function previewList(real: { CardData }): { CardData }
	local id = if real[1] then real[1].id else ""
	return {
		{ id = id, kind = "up", weapon = "Sword", from = 3, to = 4, rarity = "Upgrade", lines = { { "Damage", 20, 25 }, { "Size", 1.1, 1.2 } } },
		{ id = id, kind = "new", weapon = "WaterWand", from = 0, to = 1, rarity = "New", lines = { { "Damage", 8 }, { "Balls", 1 }, { "Cooldown", 1.5 } } },
		{ id = id, kind = "up", weapon = "Bow", from = 9, to = 10, rarity = "Legend", lines = { { "Damage", 30, 45 }, { "Arrows", 4, 6 } } },
		{ id = id, kind = "up", weapon = "Knives", from = 5, to = 6, rarity = "Synergy", lines = { { "Damage", 12, 15 }, { "Knives", 4, 5 } } },
	}
end

local function close()
	gui.Enabled = false
	showToken += 1
	for _, c in cards do
		UiKit.Release(c.holder)
		c.holder:Destroy()
	end
	table.clear(cards)
	lockMove(false)
end

remotes:WaitForChild("Offer").OnClientEvent:Connect(function(id: number, list: { CardData }, dl: number, kind: string?)
	local chest = kind == "chest"
	for _, c in cards do
		UiKit.Release(c.holder)
		c.holder:Destroy()
	end
	local preview = Config.Test.CardPreview == true
	if preview then
		list = previewList(list)
	end
	table.clear(cards)
	offerId = id
	sent = false
	deadline = dl
	title.Text = if chest then T.ChestTitle else T.Title .. " · " .. tostring(ReplicatedStorage:GetAttribute(Config.Xp.Attr.Level) or "")
	timer.Visible = dl > 0
	fillInventory(UiKit.ParseWeapons(player:GetAttribute(Config.Levels.Attr.Weapons)))
	for i, data in list do
		cards[i] = buildCard(i, data, chest)
	end
	cardsArea.Size = UDim2.fromOffset(#list * CD.Width + (#list - 1) * CD.Gap, CD.Height + CD.TakeHeight + 20)
	cardsArea.Position = UDim2.fromOffset((W - (#list * CD.Width + (#list - 1) * CD.Gap)) / 2, cardsTop)
	inventory.Visible = inventory.Visible and not preview -- 4 тестовые карточки шире: панели прячем
	stats.Visible = stats.Visible and not preview
	local extra: { [string]: boolean } = {}
	for _, data in list do
		if data.stat then
			extra[data.stat] = true -- строка панели «Статы» нужна карточке: видна, пока экран открыт
		end
	end
	layoutStats(extra)
	highlight(0)
	gui.Enabled = true
	lockMove(true)
	reveal(cards, if preview then CD.Flip.PreviewHold else 0, chest)
end)

remotes:WaitForChild("Closed").OnClientEvent:Connect(close)

-- ПК: клавиши 1, 2, 3
local keyIndex: { [Enum.KeyCode]: number } = {}
for i, k in U.Keys do
	keyIndex[(Enum.KeyCode :: any)[k]] = i
end
UserInputService.InputBegan:Connect(function(input)
	if gui.Enabled then
		local i = keyIndex[input.KeyCode]
		if i then
			choose(i)
		end
	end
end)

-- барабаны: положение ленты p (в иконках): быстро, а в последние Slow секунд замедляется до нуля и встаёт на выпавший предмет
RunService.RenderStepped:Connect(function()
	if not gui.Enabled then
		return
	end
	local now = os.clock() - reelStart
	local R = Config.Chests.Reel
	for _, c in cards do
		local reel = c.reel
		if reel and reel.window.Parent and c.back.Visible then
			local total = reel.final - 1 + reel.laps * reel.count -- сколько иконок пройти от старта до остановки
			local slowStart = reel.stop - R.Slow
			local v = total / (slowStart + R.Slow / 2) -- скорость до замедления
			local p
			if now >= reel.stop then
				p = total
			elseif now <= slowStart then
				p = v * now
			else
				local t = now - slowStart
				p = v * slowStart + v * (t - t * t / (2 * R.Slow))
			end
			for k, cell in reel.icons do
				local off = ((k - 1 - p + 1) % reel.count) - 1 -- в [-1, count - 1): в окне видны те, у кого |off| < 1
				cell.Position = UDim2.fromOffset(0, off * CD.Icon)
			end
		end
	end
end)

RunService.RenderStepped:Connect(function()
	if gui.Enabled and deadline > 0 then
		timer.Text = tostring(math.max(0, math.ceil(deadline - workspace:GetServerTimeNow())))
	end
end)

gui.Parent = player:WaitForChild("PlayerGui")
