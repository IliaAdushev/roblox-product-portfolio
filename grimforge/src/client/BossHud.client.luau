--!strict
-- В3 (Б26, Б28, дизайн-док «HUD в бою» пункт 3): экран боссов.
-- Стрелка: за Config.Bosses.Warn секунд до босса у края экрана мигает красная стрелка от своего персонажа
-- в сторону точки появления; если точка на экране, стрелка висит над ней. Без надписей.
-- Полосы HP под таймером: имя и полоса, не больше RunHud.Boss.Max (остальные ждут), исчезает со смертью босса.
-- «Лес пройден»: золотая надпись под таймером на Config.Bosses.Cleared.Show секунд.
-- Клиент только показывает. Данные: EnemyRemotes (BossWarn, BossSpawned, EnemyHit, EnemyDied, ForestCleared).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return -- только на сервере забега
end
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local H = Config.RunHud.Boss
local U = Config.LevelUi
local rgb = UiKit.Rgb
local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("EnemyRemotes")

local gui = Instance.new("ScreenGui")
gui.Name = "GrimforgeBossHud"
gui.DisplayOrder = -1 -- как RunHud: под экраном прокачки и «Ты пал»
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local function phone(): boolean
	return workspace.CurrentCamera.ViewportSize.Y < U.Compact.Below
end

-- ---------- столбик под таймером: «Лес пройден», потом полосы ----------
local column = Instance.new("Frame")
column.Name = "UnderTimer"
column.BackgroundTransparency = 1
column.AnchorPoint = Vector2.new(0.5, 0)
column.AutomaticSize = Enum.AutomaticSize.Y
column.Parent = gui
local list = Instance.new("UIListLayout")
list.FillDirection = Enum.FillDirection.Vertical
list.HorizontalAlignment = Enum.HorizontalAlignment.Center
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Padding = UDim.new(0, H.Gap)
list.Parent = column

-- под таймером RunHud (если его нет, сверху с тем же отступом)
local function placeColumn()
	local runHud = player.PlayerGui:FindFirstChild("GrimforgeRunHud")
	local timer = runHud and runHud:FindFirstChild("Timer")
	local top = Config.RunHud.Timer.Top + Config.RunHud.Timer.TextSize
	if timer and timer:IsA("GuiObject") then
		-- AbsolutePosition считается от низа полосы Roblox сверху, а Position в нашей ScreenGui
		-- (IgnoreGuiInset) от края экрана: добавляем высоту этой полосы
		top = timer.AbsolutePosition.Y + timer.AbsoluteSize.Y + GuiService:GetGuiInset().Y
	end
	column.Position = UDim2.new(0.5, 0, 0, top + H.Gap)
	column.Size = UDim2.fromOffset(if phone() then H.PhoneWidth else H.Width, 0)
end
RunService.RenderStepped:Connect(placeColumn)

-- «Лес пройден»
local CL = H.Cleared
local cleared = Instance.new("TextLabel")
cleared.Name = "ForestCleared"
cleared.LayoutOrder = 0
cleared.BackgroundTransparency = 1
cleared.AutomaticSize = Enum.AutomaticSize.XY
cleared.Size = UDim2.fromOffset(0, 0)
cleared.FontFace = UiKit.RunFont(true)
cleared.TextColor3 = rgb(CL.Color)
cleared.Text = Config.Bosses.Cleared.Text
cleared.TextTransparency = 1
cleared.Visible = false
cleared.Parent = column
local cs = Instance.new("UIStroke")
cs.Color = Color3.new(0, 0, 0)
cs.Transparency = 1
cs.Parent = cleared

remotes:WaitForChild("ForestCleared").OnClientEvent:Connect(function()
	cleared.TextSize = if phone() then CL.PhoneTextSize else CL.TextSize
	cleared.Visible = true
	local info = TweenInfo.new(CL.Fade)
	TweenService:Create(cleared, info, { TextTransparency = 0 }):Play()
	TweenService:Create(cs, info, { Transparency = 0.3 }):Play()
	task.delay(Config.Bosses.Cleared.Show, function()
		TweenService:Create(cleared, info, { TextTransparency = 1 }):Play()
		TweenService:Create(cs, info, { Transparency = 1 }):Play()
		task.wait(CL.Fade)
		cleared.Visible = false
	end)
end)

-- ---------- полосы HP ----------
type Bar = { id: number, max: number, hp: number, frame: Frame?, fill: Frame?, order: number, name: string }
local bars: { [number]: Bar } = {}
local nextOrder = 0

local function makeBar(b: Bar)
	local f = Instance.new("Frame")
	f.Name = "Boss" .. b.id
	f.LayoutOrder = b.order
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 0)
	f.AutomaticSize = Enum.AutomaticSize.Y
	local l = Instance.new("UIListLayout")
	l.HorizontalAlignment = Enum.HorizontalAlignment.Center
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, 2)
	l.Parent = f
	local name = Instance.new("TextLabel")
	name.LayoutOrder = 1
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, if phone() then H.PhoneNameSize else H.NameSize)
	name.FontFace = UiKit.RunFont(true)
	name.TextSize = if phone() then H.PhoneNameSize else H.NameSize
	name.TextColor3 = rgb(U.Text)
	name.Text = b.name
	name.Parent = f
	local ns = Instance.new("UIStroke")
	ns.Color = Color3.new(0, 0, 0)
	ns.Transparency = 0.4
	ns.Parent = name
	local back = Instance.new("Frame")
	back.LayoutOrder = 2
	back.Size = UDim2.new(1, 0, 0, H.BarHeight)
	back.BackgroundColor3 = rgb(U.Panel)
	back.BackgroundTransparency = U.PanelTransparency
	back.BorderSizePixel = 0
	back.Parent = f
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, H.BarHeight // 2)
	bc.Parent = back
	local st = Instance.new("UIStroke")
	st.Color = rgb(U.Accent)
	st.Thickness = 1
	st.Parent = back
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = rgb(H.Fill)
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(math.clamp(b.hp / b.max, 0, 1), 1)
	fill.Parent = back
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(0, H.BarHeight // 2)
	fc.Parent = fill
	f.Parent = column
	b.frame = f
	b.fill = fill
end

-- показаны первые Max живых по порядку появления, остальные ждут
local function layoutBars()
	local all = {}
	for _, b in bars do
		table.insert(all, b)
	end
	table.sort(all, function(a, c)
		return a.order < c.order
	end)
	for i, b in all do
		if i <= H.Max and not b.frame then
			makeBar(b)
		end
	end
end

remotes:WaitForChild("BossSpawned").OnClientEvent:Connect(function(id: number, kind: string, maxHp: number, hp: number)
	if bars[id] then
		return
	end
	nextOrder += 1
	local cfg = (Config.Bosses.Kinds :: any)[kind]
	bars[id] = { id = id, max = maxHp, hp = hp, order = nextOrder, name = cfg and cfg.Name or kind }
	layoutBars()
end)

remotes:WaitForChild("EnemyHit").OnClientEvent:Connect(function(id: number, _amount: number, hp: number)
	local b = bars[id]
	if b then
		b.hp = hp
		if b.fill then
			b.fill.Size = UDim2.fromScale(math.clamp(hp / b.max, 0, 1), 1)
		end
	end
end)

local function removeBar(id: number)
	local b = bars[id]
	if b then
		bars[id] = nil
		if b.frame then
			b.frame:Destroy()
		end
		layoutBars()
	end
end
remotes:WaitForChild("EnemyDied").OnClientEvent:Connect(removeBar)
remotes:WaitForChild("EnemiesCleared").OnClientEvent:Connect(function()
	for id in bars do
		removeBar(id)
	end
end)

-- ---------- стрелка-предупреждение ----------
local A = H.Arrow
-- стрелка вправо из трёх рамок (древко и две половины наконечника) в CanvasGroup, чтобы целиком поворачивать
local arrow = Instance.new("CanvasGroup")
arrow.Name = "BossArrow"
arrow.AnchorPoint = Vector2.new(0.5, 0.5)
arrow.Size = UDim2.fromOffset(A.Size, A.Size)
arrow.BackgroundTransparency = 1
arrow.Visible = false
arrow.Parent = gui
local function bar(cx: number, cy: number, w: number, h: number, rot: number)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(cx, cy)
	f.Size = UDim2.fromScale(w, h)
	f.Rotation = rot
	f.BackgroundColor3 = rgb(A.Color)
	f.BorderSizePixel = 0
	f.Parent = arrow
	local s = Instance.new("UIStroke")
	s.Color = Color3.new(0, 0, 0)
	s.Transparency = 0.5
	s.Thickness = 1.5
	s.Parent = f
end
bar(0.36, 0.5, 0.56, 0.2, 0) -- древко
local L, a = 0.42, math.rad(40) -- половины наконечника сходятся в точке (0.86, 0.5)
bar(0.86 - L / 2 * math.cos(a), 0.5 - L / 2 * math.sin(a), L, 0.2, 40)
bar(0.86 - L / 2 * math.cos(a), 0.5 + L / 2 * math.sin(a), L, 0.2, -40)

local warnPos: Vector3? = nil
local warnUntil = 0

remotes:WaitForChild("BossWarn").OnClientEvent:Connect(function(pos: Vector3, seconds: number)
	warnPos = pos
	warnUntil = os.clock() + seconds
end)

RunService.RenderStepped:Connect(function()
	local pos = warnPos
	if not pos or os.clock() > warnUntil then
		arrow.Visible = false
		warnPos = nil
		return
	end
	local cam = workspace.CurrentCamera
	local vp = cam.ViewportSize
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local origin = vp / 2
	if root and root:IsA("BasePart") then
		local o = cam:WorldToViewportPoint(root.Position)
		origin = Vector2.new(o.X, o.Y)
	end
	arrow.Visible = true
	arrow.GroupTransparency = if math.sin(os.clock() * A.Blink * 2 * math.pi) > -0.3 then 0 else 0.85
	local above = cam:WorldToViewportPoint(pos + Vector3.new(0, A.Above, 0))
	local s = Vector2.new(above.X, above.Y)
	local inset = A.Edge
	local onScreen = above.Z > 0 and s.X > inset and s.X < vp.X - inset and s.Y > inset and s.Y < vp.Y - inset
	if onScreen then
		-- точка видна: стрелка над ней, остриём вниз
		arrow.Position = UDim2.fromOffset(s.X, s.Y)
		arrow.Rotation = 90
		return
	end
	-- точка за краем или за камерой: направление от персонажа на точку, стрелка у края экрана
	local p = cam:WorldToViewportPoint(pos)
	local d = Vector2.new(p.X, p.Y) - origin
	if p.Z < 0 then
		d = -d -- за камерой экранная точка зеркальна
	end
	if d.Magnitude < 1e-3 then
		d = Vector2.new(0, -1)
	end
	local half = Vector2.new(vp.X / 2 - inset, vp.Y / 2 - inset)
	local k = math.min(half.X / math.max(math.abs(d.X), 1e-3), half.Y / math.max(math.abs(d.Y), 1e-3))
	local at = vp / 2 + d * k
	arrow.Position = UDim2.fromOffset(at.X, at.Y)
	arrow.Rotation = math.deg(math.atan2(d.Y, d.X))
end)
