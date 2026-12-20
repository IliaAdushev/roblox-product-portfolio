--!strict
-- HUD в бою (задача 2.3, У1, дизайн-док «HUD в бою» пункты 1 и 2): внизу по центру 5 слотов оружия
-- (медальоны с 3D иконкой и уровнем, У4) над полоской HP (PlayerHud), тонкая полоса опыта на всю ширину в самом низу,
-- уровень в кружке слева снизу, В2: таймер забега сверху по центру. Данные: атрибут Weapons на игроке (LevelService), TeamLevel, TeamXp, TeamXpNeed
-- на ReplicatedStorage (XpService). Клиент только показывает. Числа и цвета: Config.RunHud, Config.LevelUi.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return -- только на сервере забега
end
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local R = Config.RunHud
local U = Config.LevelUi
local XA = Config.Xp.Attr
local player = Players.LocalPlayer
local rgb = UiKit.Rgb

local gui = Instance.new("ScreenGui")
gui.Name = "GrimforgeRunHud"
gui.DisplayOrder = -1 -- под экраном «Ты пал» и красным краем (PlayerHud)
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

-- ---------- полоса опыта ----------
local xpBar = Instance.new("Frame")
xpBar.Name = "XpBar"
xpBar.AnchorPoint = Vector2.new(0, 1)
xpBar.Position = UDim2.fromScale(0, 1)
xpBar.Size = UDim2.new(1, 0, 0, R.Xp.Height)
xpBar.BackgroundColor3 = rgb(R.Xp.Back)
xpBar.BackgroundTransparency = R.Xp.BackTransparency
xpBar.BorderSizePixel = 0
xpBar.Parent = gui
local xpFill = Instance.new("Frame")
xpFill.Name = "Fill"
xpFill.BackgroundColor3 = rgb(R.Xp.Fill)
xpFill.BorderSizePixel = 0
xpFill.Size = UDim2.fromScale(0, 1)
xpFill.Parent = xpBar

-- ---------- кружок уровня ----------
local C = R.Circle
local circle = Instance.new("Frame")
circle.Name = "Level"
circle.AnchorPoint = Vector2.new(0, 1)
circle.Position = UDim2.new(0, C.Left, 1, -(R.Xp.Height + C.Bottom))
circle.Size = UDim2.fromOffset(C.Size, C.Size)
circle.BackgroundColor3 = rgb(U.Panel)
circle.BackgroundTransparency = U.PanelTransparency
circle.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0.5, 0)
corner.Parent = circle
local cs = Instance.new("UIStroke")
cs.Color = rgb(U.Accent)
cs.Thickness = C.Stroke
cs.Parent = circle
local levelText = Instance.new("TextLabel")
levelText.BackgroundTransparency = 1
levelText.Size = UDim2.fromScale(1, 1)
levelText.FontFace = UiKit.RunFont(true)
levelText.TextSize = C.TextSize
levelText.TextColor3 = rgb(U.Text)
levelText.Parent = circle

-- ---------- слоты оружия ----------
local S = R.Slot
local hp = Config.Hud.HpBar
local slotW = S.Size * math.sqrt(3) / 2
local row = Instance.new("Frame")
row.Name = "Slots"
row.BackgroundTransparency = 1
row.AnchorPoint = Vector2.new(0.5, 1)
row.Position = UDim2.new(0.5, 0, 1, -(hp.Bottom + hp.Height + S.AboveHp))
row.Size = UDim2.fromOffset(Config.Player.WeaponSlots * slotW + (Config.Player.WeaponSlots - 1) * S.Gap, S.Size)
row.Parent = gui

local slots: { Frame } = {}
for i = 1, Config.Player.WeaponSlots do
	local cell = Instance.new("Frame")
	cell.Name = "Slot" .. i
	cell.BackgroundTransparency = 1
	cell.Size = UDim2.fromOffset(slotW, S.Size)
	cell.Position = UDim2.fromOffset((i - 1) * (slotW + S.Gap), 0)
	cell.Parent = row
	slots[i] = cell
end

-- ПК: кружок уровня в левом нижнем углу. Телефон: слева от ряда слотов (в углу джойстик)
local function placeCircle()
	local phone = workspace.CurrentCamera.ViewportSize.Y < U.Compact.Below
	if phone then
		circle.AnchorPoint = Vector2.new(1, 0.5)
		circle.Position = UDim2.new(0.5, -row.Size.X.Offset / 2 - C.PhoneGap, 1, -(hp.Bottom + hp.Height + S.AboveHp + S.Size / 2))
	else
		circle.AnchorPoint = Vector2.new(0, 1)
		circle.Position = UDim2.new(0, C.Left, 1, -(R.Xp.Height + C.Bottom))
	end
end
placeCircle()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeCircle)

local shown: string? = nil
local function drawSlots()
	local raw = player:GetAttribute(Config.Levels.Attr.Weapons)
	local key = if typeof(raw) == "string" then raw else ""
	if key == shown then
		return
	end
	shown = key
	local list = UiKit.ParseWeapons(raw)
	for i, cell in slots do
		UiKit.Release(cell) -- У4: медальоны с моделями не пересоздаются, а берутся из запаса
		cell:ClearAllChildren()
		local w = list[i]
		local host: Instance = cell
		if not w then
			-- пустой слот: бледный пустой медальон (прозрачность целиком)
			local g = Instance.new("CanvasGroup")
			g.BackgroundTransparency = 1
			g.Size = UDim2.fromScale(1, 1)
			g.GroupTransparency = R.EmptyTransparency
			g.Parent = cell
			host = g
		end
		UiKit.Medallion(if w then w.id else "", S.Size, host, 3, if w then nil else rgb(U.TextDim), w ~= nil and w.level >= Config.Levels.WeaponCap) -- Лг1: золотая рамка на 10-м уровне
		if w then
			-- уровень на тёмной плашке у нижнего края медальона
			local lv = Instance.new("TextLabel")
			lv.Name = "LevelNum"
			lv.AnchorPoint = Vector2.new(0.5, 0.5)
			lv.Position = UDim2.new(0.5, 0, 1, -R.SlotLevelSize * 0.35)
			lv.Size = UDim2.fromOffset(R.SlotLevelSize * 1.4, R.SlotLevelSize * 1.1)
			lv.BackgroundColor3 = rgb(U.Panel)
			lv.BorderSizePixel = 0
			lv.FontFace = UiKit.RunFont()
			lv.TextSize = R.SlotLevelSize
			lv.TextColor3 = rgb(U.Text)
			lv.Text = tostring(w.level)
			lv.ZIndex = 5
			local lc = Instance.new("UICorner")
			lc.CornerRadius = UDim.new(0.3, 0)
			lc.Parent = lv
			local ls = Instance.new("UIStroke")
			ls.Color = rgb(U.Accent)
			ls.Thickness = 1
			ls.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			ls.Parent = lv
			lv.Parent = cell
		end
	end
end

-- ---------- Пр1: ряд предметов справа от слотов оружия: маленькие медальоны со счётчиками (x2, x3) ----------
local IH = Config.Items.Hud
local itemRow = Instance.new("Frame")
itemRow.Name = "Items"
itemRow.BackgroundTransparency = 1
itemRow.AnchorPoint = Vector2.new(0, 1)
itemRow.Position = UDim2.new(0.5, row.Size.X.Offset / 2 + IH.Side, 1, -(hp.Bottom + hp.Height + S.AboveHp))
itemRow.Size = UDim2.fromOffset(IH.Columns * (IH.Size + IH.Gap), 2 * (IH.Size + IH.Gap))
itemRow.Parent = gui

local shownItems: string? = nil
local function drawItems()
	local raw = player:GetAttribute(Config.Chests.Attr.Items)
	local key = if typeof(raw) == "string" then raw else ""
	if key == shownItems then
		return
	end
	shownItems = key
	UiKit.Release(itemRow)
	itemRow:ClearAllChildren()
	local list: { { id: string, n: number } } = {}
	for id, n in string.gmatch(key, "(%w+)=(%d+)") do
		table.insert(list, { id = id, n = tonumber(n) or 0 })
	end
	local cols = IH.Columns
	for i, it in list do
		local cell = Instance.new("Frame")
		cell.Name = it.id
		cell.BackgroundTransparency = 1
		cell.Size = UDim2.fromOffset(IH.Size, IH.Size)
		local r, c = (i - 1) // cols, (i - 1) % cols
		cell.Position = UDim2.fromOffset(c * (IH.Size + IH.Gap), -(r * (IH.Size + IH.Gap)) + itemRow.Size.Y.Offset - IH.Size)
		cell.Parent = itemRow
		UiKit.Medallion("item:" .. it.id, IH.Size, cell, 3)
		if it.n > 1 then
			local t = Instance.new("TextLabel")
			t.Name = "Count"
			t.BackgroundTransparency = 1
			t.AnchorPoint = Vector2.new(1, 1)
			t.Position = UDim2.fromScale(1.05, 1.1)
			t.Size = UDim2.fromOffset(IH.CountSize * 2, IH.CountSize)
			t.FontFace = UiKit.RunFont(true)
			t.TextSize = IH.CountSize
			t.TextColor3 = rgb(U.Text)
			t.TextStrokeTransparency = 0.2
			t.Text = "x" .. it.n
			t.ZIndex = 6
			t.Parent = cell
		end
	end
end
player:GetAttributeChangedSignal(Config.Chests.Attr.Items):Connect(drawItems)
drawItems()

local function drawXp()
	local level = ReplicatedStorage:GetAttribute(XA.Level)
	local xp = ReplicatedStorage:GetAttribute(XA.Xp)
	local need = ReplicatedStorage:GetAttribute(XA.Need)
	levelText.Text = if typeof(level) == "number" then tostring(level) else ""
	if typeof(xp) == "number" and typeof(need) == "number" and need > 0 then
		xpFill.Size = UDim2.fromScale(math.clamp(xp / need, 0, 1), 1)
	end
end

-- ---------- В2: таймер забега мм:сс сверху по центру ----------
local T = R.Timer
local timer = Instance.new("TextLabel")
timer.Name = "Timer"
timer.AnchorPoint = Vector2.new(0.5, 0)
timer.Position = UDim2.new(0.5, 0, 0, T.Top)
timer.AutomaticSize = Enum.AutomaticSize.XY
timer.Size = UDim2.fromOffset(0, 0)
timer.BackgroundColor3 = rgb(T.Back)
timer.BackgroundTransparency = T.BackTransparency
timer.FontFace = UiKit.RunFont(true)
timer.TextColor3 = rgb(U.Text)
timer.Text = "00:00"
timer.Parent = gui
local tc = Instance.new("UICorner")
tc.CornerRadius = UDim.new(0, T.Corner)
tc.Parent = timer
local tp = Instance.new("UIPadding")
tp.PaddingLeft = UDim.new(0, T.PadX)
tp.PaddingRight = UDim.new(0, T.PadX)
tp.PaddingTop = UDim.new(0, T.PadY)
tp.PaddingBottom = UDim.new(0, T.PadY)
tp.Parent = timer
local ts = Instance.new("UIStroke")
ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
ts.Color = Color3.new(0, 0, 0)
ts.Transparency = T.StrokeTransparency
ts.Parent = timer

local function sizeTimer()
	local phone = workspace.CurrentCamera.ViewportSize.Y < U.Compact.Below
	timer.TextSize = if phone then T.PhoneTextSize else T.TextSize
end
local function drawTimer()
	local t = ReplicatedStorage:GetAttribute(Config.Waves.TimeAttr)
	local sec = if typeof(t) == "number" then math.max(0, math.floor(t)) else 0
	timer.Text = string.format("%02d:%02d", sec // 60, sec % 60)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(sizeTimer)
ReplicatedStorage:GetAttributeChangedSignal(Config.Waves.TimeAttr):Connect(drawTimer)
sizeTimer()
drawTimer()

player:GetAttributeChangedSignal(Config.Levels.Attr.Weapons):Connect(drawSlots)
for _, a in { XA.Level, XA.Xp, XA.Need } do
	ReplicatedStorage:GetAttributeChangedSignal(a):Connect(drawXp)
end
drawSlots()
drawXp()
gui.Parent = player:WaitForChild("PlayerGui")
