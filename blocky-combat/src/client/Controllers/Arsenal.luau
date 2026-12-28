--!strict
-- Арсенал: все предметы по категориям (купленные яркие, некупленные затемнены с ценой),
-- просмотр модели и статов, покупка, набор Custom (3 слота), сундуки с шансами и анимацией барабана.

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Items)
local Economy = require(Shared.Config.Economy)
local CombatConfig = require(Shared.Config.Combat)
local GearConfig = require(Shared.Config.Gear)
local Spells = require(Shared.Config.Spells)
local WeaponStats = require(Shared.Combat.WeaponStats)
local WeaponModels = require(Shared.WeaponModels)
local Net = require(Shared.Net)

local AutoScale = require(script.Parent.AutoScale)
local UiStyle = require(script.Parent.UiStyle)
local Sounds = require(script.Parent.Sounds)

local Arsenal = {}

local player = Players.LocalPlayer
local shopRemote = Net.shop()

local SIZE_WORDS: { [string]: string } = {
	VerySmall = "Очень маленький",
	Small = "Маленький",
	Medium = "Средний",
	Large = "Большой",
	VeryLarge = "Очень большой",
}
local SPEED_WORDS: { [string]: string } = {
	VeryFast = "Очень быстрый",
	Fast = "Быстрый",
	Medium = "Средний",
	Slow = "Медленный",
	VerySlow = "Очень медленный",
}

local DARK = Color3.fromRGB(24, 26, 36)
local PANEL = Color3.fromRGB(36, 39, 54)
local ACCENT = Color3.fromRGB(255, 196, 60)

local gui: ScreenGui
local root: TextButton
local tabs: { [string]: TextButton } = {}
local grid: ScrollingFrame
local detailName: TextLabel
local detailRarity: TextLabel
local detailStats: TextLabel
local viewport: ViewportFrame
local buyButton: TextButton
local robuxButton: TextButton
local slotButtons: { [string]: TextButton } = {}
local loadoutText: TextLabel
local currencyText: TextLabel
local messageText: TextLabel
local chestPanel: Frame
local chestOdds: TextLabel
local chestButton: TextButton
local reel: Frame
local reelColumn: Frame
local reelResult: TextLabel

local category = "Swords"
local selectedId: string? = nil
local spinning = false
local viewModel: Model? = nil

------------------------------------------------------------------------
-- Данные игрока (атрибуты от сервера)
------------------------------------------------------------------------

local function owned(): { [string]: boolean }
	local set: { [string]: boolean } = {}
	local raw = player:GetAttribute("Owned")
	if type(raw) == "string" then
		local ok, list = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(list) == "table" then
			for _, id in list do
				set[id] = true
			end
		end
	end
	return set
end

local function loadout(): { [string]: string }
	local raw = player:GetAttribute("Loadout")
	if type(raw) == "string" then
		local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(value) == "table" then
			return value
		end
	end
	return {}
end

local function robuxProductFor(kind: string, key: string): number?
	for productId, product in Economy.RobuxProducts do
		if product.kind == kind and (product.id == key or product.category == key) then
			return productId
		end
	end
	return nil
end

------------------------------------------------------------------------
-- UI помощники
------------------------------------------------------------------------

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(parent: Instance, value: string, size: number, font: Enum.Font?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = UiStyle.from(font or Enum.Font.GothamBold)
	t.TextSize = size
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextWrapped = true
	t.Text = value
	t.Parent = parent
	return t
end

local function button(parent: Instance, value: string, color: Color3, size: UDim2, position: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = position
	b.BackgroundColor3 = color
	b.FontFace = UiStyle.from(Enum.Font.GothamBlack)
	b.TextSize = 16
	b.TextColor3 = Color3.new(1, 1, 1)
	b.TextWrapped = true
	b.Text = value
	b.Parent = parent
	corner(b, 8)
	return b
end

local function message(value: string)
	messageText.Text = value
	task.delay(3, function()
		if messageText.Text == value then
			messageText.Text = ""
		end
	end)
end

------------------------------------------------------------------------
-- Статы
------------------------------------------------------------------------

local function statsText(id: string): string
	local lines = {}
	if WeaponStats.exists(id) then
		local def = WeaponStats.get(id)
		table.insert(lines, `Рубящий урон: {def.slash}`)
		table.insert(lines, `Колющий урон: {def.thrust}`)
		table.insert(lines, `Замах: {SPEED_WORDS[def.speed]} ({WeaponStats.windup(def)} с)`)
		table.insert(lines, `Стамина за удар: {SIZE_WORDS[def.attackCost]} ({CombatConfig.AttackCost[def.attackCost]})`)
		table.insert(lines, `Стамина в блоке: {SIZE_WORDS[def.blockCost]} ({CombatConfig.BlockCost[def.blockCost]})`)
		table.insert(lines, `Давление на блок: {SIZE_WORDS[def.pressure]} (+{CombatConfig.Pressure[def.pressure]})`)
		table.insert(lines, if def.twoHanded then "Двуручное" else "Одноручное (можно со щитом)")
		if def.hyperArmorFrom then
			table.insert(lines, `Гиперброня с {math.floor(def.hyperArmorFrom * 100)}% замаха`)
		end
		local spell = if def.spell then Spells[def.spell] else nil
		if spell then
			local splash = if spell.splashDamage then ` + {spell.splashDamage} по области` else ""
			table.insert(lines, `ПКМ: {spell.name}, {spell.damage}{splash} маг. урона, мана {spell.mana}, перезарядка {spell.cooldown} с`)
		end
		local ability = if def.ability then Spells[def.ability] else nil
		if ability then
			table.insert(lines, `R: {ability.name} после {ability.killsRequired} убийств за жизнь, {ability.damage} маг. урона, мана {ability.mana}`)
		end
		return table.concat(lines, "\n")
	end
	local def = GearConfig[id]
	if not def then
		return ""
	end
	if def.kind == "Bow" then
		table.insert(lines, `Урон до {def.damage} (по натяжению)`)
		table.insert(lines, `Натяжение {def.drawTime} с, стамина {def.drawStaminaPerSecond}/с`)
		table.insert(lines, `Стрел: {def.ammo}`)
	elseif def.kind == "Crossbow" then
		table.insert(lines, `Урон {def.damage}`)
		table.insert(lines, `Перезарядка {def.reloadTime} с, стамина {def.reloadStamina}`)
		table.insert(lines, `Болтов: {def.ammo}`)
	elseif def.kind == "Shield" then
		table.insert(lines, "Блокирует физ. урон с любого направления и стрелы")
		table.insert(lines, `Стамина в блоке: {SIZE_WORDS[def.blockCost or "Small"]}`)
		table.insert(lines, "Только с одноручным оружием")
		if def.blocksMagic then
			table.insert(lines, `Блокирует магию, парирование отражает её ({def.reflectCharges} заряда)`)
		end
	elseif def.kind == "Knives" then
		table.insert(lines, `{def.ammo} ножа по {def.damage} урона, блокирует только щит`)
	elseif def.kind == "Medkit" then
		table.insert(lines, `+{def.heal} HP за {def.castTime} с, 1 раз за жизнь`)
		table.insert(lines, "Урон прерывает лечение")
	elseif def.kind == "Charm" then
		table.insert(lines, `Поглощает {def.charges} магических попаданий`)
		table.insert(lines, "Выпадает при смерти, можно подобрать")
	end
	return table.concat(lines, "\n")
end

------------------------------------------------------------------------
-- Просмотр модели
------------------------------------------------------------------------

local function showModel(id: string)
	if viewModel then
		viewModel:Destroy()
		viewModel = nil
	end
	local gear = GearConfig[id]
	local visual = if WeaponStats.exists(id) then WeaponModels.create(WeaponStats.get(id)) elseif gear then WeaponModels.createGear(gear) else nil
	if not visual then
		return
	end
	visual.model.Parent = viewport
	viewModel = visual.model
	local length = if WeaponStats.exists(id) then WeaponStats.get(id).bladeEnd else 2.5
	-- в ViewportFrame нет физики, сварка не работает: двигаем всю модель целиком
	visual.model:PivotTo(CFrame.new(0, -length / 2, 0) * visual.weaponToRoot)
	local camera = viewport.CurrentCamera or Instance.new("Camera")
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.3, length * 1.25 + 2), Vector3.zero)
end

------------------------------------------------------------------------
-- Список и детали
------------------------------------------------------------------------

local refresh: () -> ()

local function selectItem(id: string)
	selectedId = id
	local item = Items.get(id)
	if not item then
		return
	end
	detailName.Text = item.name
	detailRarity.Text = Items.RarityNames[item.rarity] or item.rarity
	detailRarity.TextColor3 = Items.RarityColors[item.rarity] or Color3.new(1, 1, 1)
	detailStats.Text = statsText(id)
	showModel(id)
	refresh()
end

refresh = function()
	local have = owned()
	currencyText.Text = `{player:GetAttribute("Currency") or 0} $`
	for name, tab in tabs do
		tab.BackgroundColor3 = if name == category then ACCENT else PANEL
		tab.TextColor3 = if name == category then DARK else Color3.new(1, 1, 1)
	end
	-- карточки
	for _, child in grid:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	for i, item in Items.byCategory(category) do
		local isOwned = have[item.id] == true
		local card = button(grid, "", PANEL, UDim2.fromOffset(150, 90), UDim2.new())
		card.LayoutOrder = i
		card.AutoButtonColor = true
		local strip = Instance.new("Frame")
		strip.Size = UDim2.new(1, 0, 0, 6)
		strip.BackgroundColor3 = Items.RarityColors[item.rarity] or Color3.new(1, 1, 1)
		strip.BorderSizePixel = 0
		strip.Parent = card
		local name = text(card, item.name, 16)
		name.Size = UDim2.new(1, -10, 0, 44)
		name.Position = UDim2.fromOffset(5, 10)
		local priceText = if isOwned then "Куплено" elseif item.price then `{item.price} $` else "Сундук"
		local price = text(card, priceText, 14, Enum.Font.GothamMedium)
		price.Size = UDim2.new(1, -10, 0, 24)
		price.Position = UDim2.fromOffset(5, 58)
		price.TextColor3 = if isOwned then Color3.fromRGB(120, 220, 120) else ACCENT
		if not isOwned then
			card.BackgroundTransparency = 0.45
			name.TextTransparency = 0.4
		end
		if selectedId == item.id then
			local stroke = Instance.new("UIStroke")
			stroke.Color = ACCENT
			stroke.Thickness = 3
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = card
		end
		card.Activated:Connect(function()
			selectItem(item.id)
		end)
	end

	-- кнопки деталей
	local id = selectedId
	local item = if id then Items.get(id) else nil
	if item and id then
		local isOwned = have[id] == true
		buyButton.Visible = true
		if isOwned then
			buyButton.Text = "Куплено"
			buyButton.BackgroundColor3 = PANEL
		elseif item.price then
			buyButton.Text = `Купить за {item.price} $`
			buyButton.BackgroundColor3 = Color3.fromRGB(60, 170, 90)
		else
			buyButton.Text = "Только из сундука"
			buyButton.BackgroundColor3 = PANEL
		end
		robuxButton.Visible = not isOwned and robuxProductFor("Item", id) ~= nil
		local slot = if item.isWeapon then "primary" elseif item.category == "Ranged" then "ranged" else "sap"
		for key, b in slotButtons do
			b.Visible = isOwned and key == slot
		end
	else
		buyButton.Visible = false
		robuxButton.Visible = false
		for _, b in slotButtons do
			b.Visible = false
		end
	end

	-- набор Custom
	local current = loadout()
	local function nameOf(x: string?): string
		local it = if x then Items.get(x) else nil
		return if it then it.name else "пусто"
	end
	loadoutText.Text = `Набор Custom:  1) {nameOf(current.primary)}   2) {nameOf(current.ranged)}   3) {nameOf(current.sap)}`

	-- сундук категории
	chestPanel.Visible = category ~= "Sap"
	if chestPanel.Visible then
		local odds = Items.chestOdds(category)
		local parts = {}
		for _, rarity in Items.RarityOrder do
			if odds[rarity] then
				table.insert(parts, `{Items.RarityNames[rarity]} {string.format("%.1f", odds[rarity])}%`)
			end
		end
		chestOdds.Text = `Шансы: {table.concat(parts, ", ")}`
		chestButton.Text = `Открыть сундук ({Items.CategoryNames[category]}) за {Economy.ChestPrice} $`
	end
end

------------------------------------------------------------------------
-- Сундук: барабан с названиями, замедляется и останавливается на выпавшем предмете
------------------------------------------------------------------------

local function spinReel(result: { [string]: any })
	local pool = Items.byCategory(category)
	local finalItem = Items.get(result.item)
	if not finalItem or #pool == 0 then
		return
	end
	for _, child in reelColumn:GetChildren() do
		child:Destroy()
	end
	local rowHeight = 50
	local count = 40
	for i = 1, count do
		local item = if i == count - 2 then finalItem else pool[math.random(1, #pool)]
		local row = text(reelColumn, item.name, 26, Enum.Font.GothamBlack)
		row.Size = UDim2.new(1, 0, 0, rowHeight)
		row.Position = UDim2.fromOffset(0, (i - 1) * rowHeight)
		row.TextColor3 = Items.RarityColors[item.rarity] or Color3.new(1, 1, 1)
	end
	reelColumn.Size = UDim2.new(1, 0, 0, count * rowHeight)
	reelColumn.Position = UDim2.fromOffset(0, 0)
	reelResult.Text = ""
	reel.Visible = true
	-- окно барабана показывает 3 строки, выпавшая останавливается в середине
	local target = -((count - 3) * rowHeight) + rowHeight
	local tween = TweenService:Create(
		reelColumn,
		TweenInfo.new(3.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		{ Position = UDim2.fromOffset(0, target) }
	)
	tween:Play()
	-- щелчок на каждой строке, которая проезжает мимо окна
	local lastRow = 0
	while tween.PlaybackState == Enum.PlaybackState.Playing do
		local row = math.floor(-reelColumn.Position.Y.Offset / rowHeight)
		if row ~= lastRow then
			lastRow = row
			Sounds.play("ReelTick")
		end
		RunService.Heartbeat:Wait()
	end
	Sounds.play("ReelStop")
	local rarity = Items.RarityNames[finalItem.rarity] or finalItem.rarity
	if result.duplicate then
		reelResult.Text = `{finalItem.name} ({rarity})\nУже есть: возврат +{result.refund} $`
	else
		reelResult.Text = `{finalItem.name} ({rarity})\nНовое оружие!`
	end
	reelResult.TextColor3 = Items.RarityColors[finalItem.rarity] or Color3.new(1, 1, 1)
	selectItem(finalItem.id)
	task.wait(2.5)
	reel.Visible = false
end

local function openChest()
	if spinning then
		return
	end
	spinning = true
	local ok, result = pcall(function()
		return shopRemote:InvokeServer("OpenChest", category)
	end)
	if ok and type(result) == "table" and result.ok then
		spinReel(result)
	elseif ok and type(result) == "table" then
		message(tostring(result.message))
	end
	spinning = false
	refresh()
end

------------------------------------------------------------------------
-- Построение
------------------------------------------------------------------------

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "BC_Arsenal"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 15
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	root = Instance.new("TextButton")
	root.Text = ""
	root.AutoButtonColor = false
	root.Modal = true
	-- окно рисуется под 1180x760 и сжимается на маленьких экранах (AutoScale)
	root.Size = UDim2.fromOffset(1180, 760)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundColor3 = DARK
	root.Parent = gui
	corner(root, 14)

	local title = text(root, "Арсенал", 30, Enum.Font.GothamBlack)
	title.Size = UDim2.fromOffset(240, 44)
	title.Position = UDim2.fromOffset(20, 10)
	title.TextXAlignment = Enum.TextXAlignment.Left
	currencyText = text(root, "", 24, Enum.Font.GothamBlack)
	currencyText.Size = UDim2.fromOffset(200, 44)
	currencyText.Position = UDim2.new(1, -330, 0, 10)
	currencyText.TextColor3 = ACCENT
	local close = button(root, "Закрыть", Color3.fromRGB(150, 60, 60), UDim2.fromOffset(110, 40), UDim2.new(1, -130, 0, 12))
	close.Activated:Connect(function()
		gui.Enabled = false
	end)

	-- вкладки категорий
	for i, cat in Items.Categories do
		local tab = button(root, Items.CategoryNames[cat], PANEL, UDim2.fromOffset(110, 36), UDim2.fromOffset(20 + (i - 1) * 118, 62))
		tabs[cat] = tab
		tab.Activated:Connect(function()
			category = cat
			selectedId = nil
			refresh()
		end)
	end

	-- сетка предметов
	grid = Instance.new("ScrollingFrame")
	grid.Size = UDim2.new(0.55, -30, 1, -250)
	grid.Position = UDim2.fromOffset(20, 110)
	grid.BackgroundColor3 = PANEL
	grid.BackgroundTransparency = 0.5
	grid.BorderSizePixel = 0
	grid.ScrollBarThickness = 6
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.Parent = root
	corner(grid, 10)
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(150, 90)
	layout.CellPadding = UDim2.fromOffset(10, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 10)
	pad.PaddingLeft = UDim.new(0, 10)
	pad.Parent = grid

	-- детали
	local details = Instance.new("Frame")
	details.Size = UDim2.new(0.45, -30, 1, -250)
	details.Position = UDim2.new(0.55, 10, 0, 110)
	details.BackgroundColor3 = PANEL
	details.Parent = root
	corner(details, 10)
	viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.new(1, -20, 0.42, 0)
	viewport.Position = UDim2.fromOffset(10, 10)
	viewport.BackgroundColor3 = Color3.fromRGB(50, 54, 72)
	viewport.Ambient = Color3.fromRGB(180, 180, 190)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.Parent = details
	corner(viewport, 8)
	detailName = text(details, "Выбери предмет", 24, Enum.Font.GothamBlack)
	detailName.Size = UDim2.new(1, -20, 0, 32)
	detailName.Position = UDim2.new(0, 10, 0.42, 16)
	detailRarity = text(details, "", 18)
	detailRarity.Size = UDim2.new(1, -20, 0, 22)
	detailRarity.Position = UDim2.new(0, 10, 0.42, 48)
	detailStats = text(details, "", 15, Enum.Font.GothamMedium)
	detailStats.Size = UDim2.new(1, -20, 0.58, -150)
	detailStats.Position = UDim2.new(0, 10, 0.42, 74)
	detailStats.TextXAlignment = Enum.TextXAlignment.Left
	detailStats.TextYAlignment = Enum.TextYAlignment.Top
	buyButton = button(details, "", Color3.fromRGB(60, 170, 90), UDim2.new(0.5, -15, 0, 44), UDim2.new(0, 10, 1, -54))
	robuxButton = button(details, "Купить за Robux", Color3.fromRGB(40, 160, 70), UDim2.new(0.5, -15, 0, 44), UDim2.new(0.5, 5, 1, -54))
	buyButton.Activated:Connect(function()
		local id = selectedId
		if not id then
			return
		end
		local ok, result = pcall(function()
			return shopRemote:InvokeServer("Buy", id)
		end)
		if ok and type(result) == "table" then
			message(if result.ok then "Куплено!" else tostring(result.message))
		end
		task.wait(0.2)
		refresh()
	end)
	robuxButton.Activated:Connect(function()
		local id = selectedId
		local productId = if id then robuxProductFor("Item", id) else nil
		if productId then
			MarketplaceService:PromptProductPurchase(player, productId)
		end
	end)
	for _, key in { "primary", "ranged", "sap" } do
		local label = if key == "primary" then "В набор: слот 1" elseif key == "ranged" then "В набор: слот 2" else "В набор: слот 3"
		local b = button(details, label, Color3.fromRGB(70, 110, 200), UDim2.new(0.5, -15, 0, 44), UDim2.new(0.5, 5, 1, -54))
		b.Visible = false
		slotButtons[key] = b
		b.Activated:Connect(function()
			local id = selectedId
			if not id then
				return
			end
			local current = loadout()
			current[key] = id
			local ok, result = pcall(function()
				return shopRemote:InvokeServer("SetLoadout", current)
			end)
			if ok and type(result) == "table" then
				message(if result.ok then "Набор сохранён" else tostring(result.message))
			end
			task.wait(0.2)
			refresh()
		end)
	end

	-- низ: набор Custom и сундук
	loadoutText = text(root, "", 18)
	loadoutText.Size = UDim2.new(1, -40, 0, 26)
	loadoutText.Position = UDim2.new(0, 20, 1, -128)
	loadoutText.TextXAlignment = Enum.TextXAlignment.Left
	local clear = button(root, "Очистить слоты 2 и 3", PANEL, UDim2.fromOffset(200, 30), UDim2.new(1, -220, 1, -130))
	clear.Activated:Connect(function()
		local current = loadout()
		local ok, result = pcall(function()
			return shopRemote:InvokeServer("SetLoadout", { primary = current.primary or "Longsword" })
		end)
		if ok and type(result) == "table" then
			message(if result.ok then "Слоты 2 и 3 очищены" else tostring(result.message))
		end
		task.wait(0.2)
		refresh()
	end)

	chestPanel = Instance.new("Frame")
	chestPanel.Size = UDim2.new(1, -40, 0, 80)
	chestPanel.Position = UDim2.new(0, 20, 1, -96)
	chestPanel.BackgroundColor3 = PANEL
	chestPanel.Parent = root
	corner(chestPanel, 10)
	chestButton = button(chestPanel, "", Color3.fromRGB(200, 140, 40), UDim2.fromOffset(360, 56), UDim2.fromOffset(12, 12))
	chestOdds = text(chestPanel, "", 16, Enum.Font.GothamMedium)
	chestOdds.Size = UDim2.new(1, -400, 1, 0)
	chestOdds.Position = UDim2.fromOffset(388, 0)
	chestOdds.TextXAlignment = Enum.TextXAlignment.Left
	chestButton.Activated:Connect(openChest)

	messageText = text(root, "", 18)
	messageText.Size = UDim2.fromOffset(500, 30)
	messageText.Position = UDim2.new(0.5, -250, 0, 14)
	messageText.TextColor3 = Color3.fromRGB(255, 140, 120)

	-- барабан сундука
	reel = Instance.new("Frame")
	reel.Size = UDim2.fromOffset(440, 260)
	reel.Position = UDim2.fromScale(0.5, 0.5)
	reel.AnchorPoint = Vector2.new(0.5, 0.5)
	reel.BackgroundColor3 = DARK
	reel.Visible = false
	reel.ZIndex = 5
	reel.Parent = root
	corner(reel, 14)
	local stroke = Instance.new("UIStroke")
	stroke.Color = ACCENT
	stroke.Thickness = 3
	stroke.Parent = reel
	local window = Instance.new("Frame")
	window.Size = UDim2.new(1, -40, 0, 150)
	window.Position = UDim2.fromOffset(20, 16)
	window.BackgroundColor3 = Color3.fromRGB(14, 15, 22)
	window.ClipsDescendants = true
	window.Parent = reel
	corner(window, 8)
	local marker = Instance.new("Frame")
	marker.Size = UDim2.new(1, 0, 0, 50)
	marker.Position = UDim2.fromOffset(0, 50)
	marker.BackgroundColor3 = ACCENT
	marker.BackgroundTransparency = 0.85
	marker.ZIndex = 6
	marker.Parent = window
	reelColumn = Instance.new("Frame")
	reelColumn.BackgroundTransparency = 1
	reelColumn.Parent = window
	reelResult = text(reel, "", 22, Enum.Font.GothamBlack)
	reelResult.Size = UDim2.new(1, -20, 0, 70)
	reelResult.Position = UDim2.new(0, 10, 1, -84)

	buyButton.Visible = false
	robuxButton.Visible = false
	AutoScale.attach(gui, 1180, 760)
end

function Arsenal.open()
	gui.Enabled = true
	refresh()
end

function Arsenal.isOpen(): boolean
	return gui.Enabled
end

function Arsenal.start()
	build()
	for _, name in { "Owned", "Loadout", "Currency" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if gui.Enabled and not spinning then
				refresh()
			end
		end)
	end
	-- сундук, купленный за Robux: результат приходит отдельно
	Net.shopResult().OnClientEvent:Connect(function(result)
		if type(result) == "table" and result.ok and gui.Enabled then
			task.spawn(spinReel, result)
		end
	end)
	-- медленно вращаем модель в окне просмотра
	RunService.RenderStepped:Connect(function(dt: number)
		local m = viewModel
		if m and gui.Enabled then
			m:PivotTo(CFrame.Angles(0, dt * 0.8, 0) * m:GetPivot())
		end
	end)
end

return Arsenal
