--!strict
-- Панель итогов забега (задача К2, Б43). Сервер (RunResults) ставит команду в зал и присылает цифры этого игрока:
-- слева панель в стиле экрана прокачки (Config.LevelUi), внизу «Ещё раз» и «В лобби» и таймер.
-- Клиент только показывает и шлёт выбор. Камеру зала ставит CombatCamera (атрибуты ResultsCam* на ReplicatedStorage).
-- Числа: Config.Results.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return
end
local UiKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiKit"))

local P = Config.Results.Panel
local T = Config.Results.Texts
local L = Config.LevelUi
local me = Players.LocalPlayer

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function label(parent: Instance, text: string, size: number, color: Color3, bold: boolean?, align: Enum.TextXAlignment?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = UiKit.RunFont(bold)
	t.Text = text
	t.TextSize = size
	t.TextColor3 = color
	t.TextXAlignment = align or Enum.TextXAlignment.Left
	t.Parent = parent
	return t
end

local function fmtTime(sec: number): string
	sec = math.floor(sec)
	return string.format("%d:%02d", sec // 60, sec % 60)
end

local function show(data: any)
	-- на экране только итоги: остальной интерфейс забега прячем
	local pg = me:WaitForChild("PlayerGui")
	for _, g in pg:GetChildren() do
		if g:IsA("ScreenGui") then
			g.Enabled = false
		end
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "GrimforgeResults"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- всё внутри корня, который уменьшается под размер экрана (макет под высоту Design[2])
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = root
	local function rescale()
		local v = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(v.Y / L.Design[2], L.MinScale, 1.4)
		root.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	local text, dim, accent = rgb(L.Text), rgb(L.TextDim), rgb(L.Accent)
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.BackgroundColor3 = rgb(L.Panel)
	panel.BackgroundTransparency = P.Transparency
	panel.BorderSizePixel = 0
	panel.Position = UDim2.fromOffset(P.Margin, P.Margin)
	panel.Size = UDim2.new(0, P.Width, 1, -2 * P.Margin)
	panel.Parent = root
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = panel
	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(L.Rarity.Upgrade.Pattern)
	stroke.Thickness = 2
	stroke.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 20), UDim.new(0, 20)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 16), UDim.new(0, 16)
	pad.Parent = panel

	-- верх: заголовок и четыре строки
	local top = Instance.new("Frame")
	top.BackgroundTransparency = 1
	top.Size = UDim2.fromScale(1, 0)
	top.AutomaticSize = Enum.AutomaticSize.Y
	top.Parent = panel
	local topList = Instance.new("UIListLayout")
	topList.Padding = UDim.new(0, 6)
	topList.SortOrder = Enum.SortOrder.LayoutOrder
	topList.Parent = top
	local title = label(top, T.Title, P.TitleSize, accent, true, Enum.TextXAlignment.Center)
	title.Size = UDim2.new(1, 0, 0, P.TitleSize + 8)
	title.LayoutOrder = 0
	local function info(order: number, name: string, value: string)
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.Size = UDim2.new(1, 0, 0, P.RowSize + 6)
		row.LayoutOrder = order
		row.Parent = top
		local a = label(row, name, P.RowSize, dim)
		a.Size = UDim2.fromScale(0.6, 1)
		local b = label(row, value, P.RowSize, text, true, Enum.TextXAlignment.Right)
		b.Size = UDim2.fromScale(1, 1)
	end
	info(1, T.Map, data.map)
	info(2, T.Time, fmtTime(data.time))
	info(3, T.Level, tostring(data.level))
	info(4, T.Kills, tostring(data.kills))

	-- середина: урон по оружию, синергии, предметы (прокрутка, если много)
	local coinsH = P.CoinsSize + P.RowSize + 24
	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Position = UDim2.fromOffset(0, P.TitleSize + 4 * (P.RowSize + 12) + 24)
	list.Size = UDim2.new(1, 0, 1, -(P.TitleSize + 4 * (P.RowSize + 12) + 24 + coinsH))
	list.Parent = panel
	local ll = Instance.new("UIListLayout")
	ll.Padding = UDim.new(0, P.Gap)
	ll.SortOrder = Enum.SortOrder.LayoutOrder
	ll.Parent = list
	local order = 0
	local function header(name: string)
		order += 1
		local h = label(list, name, P.RowSize, accent, true)
		h.Size = UDim2.new(1, 0, 0, P.RowSize + 8)
		h.LayoutOrder = order
	end
	local best = 1
	for _, g in { data.weapons, data.synergies, data.items } do
		for _, row in g do
			best = math.max(best, row.damage)
		end
	end
	local function rows(group: any, kindPrefix: string)
		for i, row in group do
			if i > P.MaxWeapons then
				break
			end
			order += 1
			local f = Instance.new("Frame")
			f.BackgroundTransparency = 1
			f.Size = UDim2.new(1, -8, 0, P.RowHeight)
			f.LayoutOrder = order
			f.Parent = list
			local icon = Instance.new("Frame")
			icon.BackgroundTransparency = 1
			icon.Size = UDim2.fromOffset(P.Icon, P.Icon)
			icon.Position = UDim2.fromOffset(0, (P.RowHeight - P.Icon) / 2 - 2)
			icon.Parent = f
			UiKit.Medallion(kindPrefix .. row.id, P.Icon, icon, 3, nil, row.legend)
			local name = label(f, row.title, P.RowSize - 2, text)
			name.Position = UDim2.fromOffset(P.Icon + 12, 0)
			name.Size = UDim2.new(1, -(P.Icon + 12 + 110), 0, P.RowHeight - P.BarHeight - 6)
			local num = label(f, tostring(row.damage), P.RowSize, accent, true, Enum.TextXAlignment.Right)
			num.Size = UDim2.new(1, 0, 0, P.RowHeight - P.BarHeight - 6)
			local back = Instance.new("Frame")
			back.BackgroundColor3 = rgb(L.TextDim)
			back.BackgroundTransparency = 0.7
			back.BorderSizePixel = 0
			back.Position = UDim2.new(0, P.Icon + 12, 1, -P.BarHeight - 2)
			back.Size = UDim2.new(1, -(P.Icon + 12), 0, P.BarHeight)
			back.Parent = f
			local fill = Instance.new("Frame")
			fill.BackgroundColor3 = accent
			fill.BorderSizePixel = 0
			fill.Size = UDim2.fromScale(math.clamp(row.damage / best, 0.02, 1), 1)
			fill.Parent = back
		end
	end
	header(T.Damage)
	if #data.weapons == 0 then
		order += 1
		local none = label(list, "0", P.RowSize, dim)
		none.Size = UDim2.new(1, 0, 0, P.RowSize + 6)
		none.LayoutOrder = order
	end
	rows(data.weapons, "")
	if #data.synergies > 0 then
		header(T.Synergy)
		rows(data.synergies, "")
	end
	if #data.items > 0 then
		header(T.Items)
		rows(data.items, "")
	end

	-- низ: монеты за забег крупно
	local coins = Instance.new("Frame")
	coins.BackgroundTransparency = 1
	coins.AnchorPoint = Vector2.new(0, 1)
	coins.Position = UDim2.fromScale(0, 1)
	coins.Size = UDim2.new(1, 0, 0, coinsH - 10)
	coins.Parent = panel
	local line = Instance.new("Frame")
	line.BackgroundColor3 = accent
	line.BackgroundTransparency = 0.5
	line.BorderSizePixel = 0
	line.Size = UDim2.new(1, 0, 0, 2)
	line.Parent = coins
	local cap = label(coins, T.Coins, P.RowSize, dim, false, Enum.TextXAlignment.Center)
	cap.Position = UDim2.fromOffset(0, 8)
	cap.Size = UDim2.new(1, 0, 0, P.RowSize + 4)
	local big = label(coins, "+" .. tostring(data.coins), P.CoinsSize, rgb(P.CoinColor), true, Enum.TextXAlignment.Center)
	big.Position = UDim2.fromOffset(0, P.RowSize + 12)
	big.Size = UDim2.new(1, 0, 0, P.CoinsSize + 4)

	-- кнопки и таймер справа от панели, под командой
	local B = P.Button
	local box = Instance.new("Frame")
	box.Name = "Buttons"
	box.BackgroundTransparency = 1
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Size = UDim2.fromOffset(2 * B.Width + B.Gap, B.Height + P.TimerSize + 16)
	box.Parent = root
	local function place()
		local v = workspace.CurrentCamera.ViewportSize / scale.Scale
		local left = P.Margin + P.Width
		box.Position = UDim2.fromOffset(left + (v.X - left) / 2, v.Y - B.Bottom)
	end
	scale:GetPropertyChangedSignal("Scale"):Connect(place)
	place()
	local timer = label(box, "", P.TimerSize, text, true, Enum.TextXAlignment.Center)
	timer.Size = UDim2.new(1, 0, 0, P.TimerSize + 6)
	local chosen: string? = nil
	local buttons: { [string]: TextButton } = {}
	local function button(id: string, caption: string, x: number, fillColor: Color3)
		local b = Instance.new("TextButton")
		b.Name = id
		b.AutoButtonColor = true
		b.BackgroundColor3 = fillColor
		b.BackgroundTransparency = 0.05
		b.BorderSizePixel = 0
		b.FontFace = UiKit.RunFont(true)
		b.Text = caption
		b.TextSize = B.TextSize
		b.TextColor3 = text
		b.Position = UDim2.new(0, x, 1, 0)
		b.AnchorPoint = Vector2.new(0, 1)
		b.Size = UDim2.fromOffset(B.Width, B.Height)
		b.Parent = box
		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(0, 10)
		bc.Parent = b
		local bs = Instance.new("UIStroke")
		bs.Color = accent
		bs.Thickness = 2
		bs.Parent = b
		buttons[id] = b
		b.Activated:Connect(function()
			if chosen then
				return
			end
			chosen = id
			local remote = ReplicatedStorage:WaitForChild("ResultsRemotes"):WaitForChild("Choice") :: RemoteEvent
			remote:FireServer(if id == "again" then "again" else "lobby")
			for other, ob in buttons do
				ob.Active = false
				ob.BackgroundTransparency = if other == id then 0.05 else 0.6
			end
		end)
	end
	button("again", T.Again, 0, rgb(L.Rarity.New.Card))
	button("lobby", T.Lobby, B.Width + B.Gap, rgb(L.Rarity.Upgrade.Card))
	gui.Parent = pg

	RunService.RenderStepped:Connect(function()
		local left = math.max(0, data.deadline - workspace:GetServerTimeNow())
		if chosen == "lobby" then
			timer.Text = T.LeavingLobby
		elseif chosen == "again" then
			timer.Text = T.Waiting .. " " .. math.ceil(left)
		else
			timer.Text = T.NextRun .. " " .. math.ceil(left)
		end
	end)
end

local remote = ReplicatedStorage:WaitForChild("ResultsRemotes"):WaitForChild("Show") :: RemoteEvent
remote.OnClientEvent:Connect(show)
