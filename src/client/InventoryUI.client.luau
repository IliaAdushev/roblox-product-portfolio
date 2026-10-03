-- Окна "Инвентарь" и "База". Две кнопки слева над деньгами, окно одно, меняются вкладки.
-- Инвентарь:
--   Оружие      нажал "В руки", и оружие в руках; "Убрать" прячет его
--   Снаряжение  надеть или снять купленные ботинки и перчатки (бонус только пока надето)
--   ДНК         какие мензурки есть (с 3D-иконками)
-- База:
--   Мутанты     поставить на базу или снять, улучшить (с 3D-иконками)
--   Улучшения   улучшения дома текущей стадии и переход на следующую
-- Все решения (деньги, места, надетое) принимает сервер, окно только показывает и просит.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UiTheme = require(ReplicatedStorage:WaitForChild("UiTheme"))
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))
local WeaponTypes = require(ReplicatedStorage:WaitForChild("WeaponTypes"))
local BaseLevels = require(ReplicatedStorage:WaitForChild("BaseLevels"))
local WindowManager = require(ReplicatedStorage:WaitForChild("WindowManager"))
local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))
local Rarity = require(ReplicatedStorage:WaitForChild("Rarity"))
local MutantModels = require(ReplicatedStorage:WaitForChild("MutantModels"))
local BeakerModels = require(ReplicatedStorage:WaitForChild("BeakerModels"))
local MutantAbilities = require(ReplicatedStorage:WaitForChild("MutantAbilities"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local baseRemote = ReplicatedStorage:WaitForChild("BaseRemote")
local equipRemote = ReplicatedStorage:WaitForChild("EquipmentRemote")
local upgradeRemote = ReplicatedStorage:WaitForChild("BaseUpgradeRemote")
local companionRemote = ReplicatedStorage:WaitForChild("CompanionRemote")

local TEXT = Color3.fromRGB(235, 240, 250)
local DIM = Color3.fromRGB(160, 170, 190)
local GREEN = Color3.fromRGB(120, 230, 130)
local RED = Color3.fromRGB(255, 120, 100)
local ACCENT = Color3.fromRGB(150, 100, 230)
local BTN_GO = Color3.fromRGB(60, 150, 90)
local BTN_BACK = Color3.fromRGB(150, 80, 60)
local BTN_OFF = Color3.fromRGB(80, 80, 90)
local BTN_UP = Color3.fromRGB(70, 110, 200) -- тема делает её латунной

local onPhone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local gui = Instance.new("ScreenGui")
gui.Name = "InventoryGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10 -- окно поверх табличек денег и мензурок
gui.Parent = playerGui

-- Кнопка открытия слева внизу, прямо над деньгами.
-- Выше её не поднимаем: на маленьких экранах там окно чата Roblox и клик уходит в чат.
local moneyBottom = onPhone and 190 or 24
local openBtn = Instance.new("TextButton")
openBtn.Name = "OpenInventory"
openBtn.AnchorPoint = Vector2.new(0, 1)
openBtn.Position = UDim2.new(0, 24, 1, -(moneyBottom + 56 + 8))
openBtn.Size = UDim2.fromOffset(150, 48)
openBtn.Text = "Инвентарь"
openBtn.Font = Enum.Font.GothamBold
openBtn.TextSize = 18
openBtn.TextColor3 = Color3.new(1, 1, 1)
openBtn.BackgroundColor3 = ACCENT
openBtn.Parent = gui
Instance.new("UICorner", openBtn).CornerRadius = UDim.new(0, 12)

-- Кнопка "База" над "Инвентарём": мутанты и улучшения дома.
local baseBtn = openBtn:Clone()
baseBtn.Name = "OpenBase"
baseBtn.Text = "База"
baseBtn.Position = UDim2.new(0, 24, 1, -(moneyBottom + 56 + 8 + 48 + 8))
baseBtn.Parent = gui

local badge = Instance.new("TextLabel")
badge.AnchorPoint = Vector2.new(0.5, 0.5)
badge.Position = UDim2.new(1, -4, 0, 4)
badge.Size = UDim2.fromOffset(26, 26)
badge.BackgroundColor3 = Color3.fromRGB(230, 60, 80)
badge.Font = Enum.Font.GothamBold
badge.TextSize = 14
badge.TextColor3 = Color3.new(1, 1, 1)
badge.Visible = false
badge.Parent = baseBtn
Instance.new("UICorner", badge).CornerRadius = UDim.new(0.5, 0)

local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
backdrop.BackgroundTransparency = 0.5
backdrop.Visible = false
backdrop.Parent = gui

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(500, 500)
panel.BackgroundColor3 = Color3.fromRGB(30, 26, 44)
panel.Parent = backdrop
-- Стиль "дерево и латунь" для всего окна (и того, что в нём появится позже).
UiTheme.Skin(gui, panel)
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 14)
local stroke = Instance.new("UIStroke")
stroke.Thickness = 3
stroke.Color = ACCENT
stroke.Parent = panel

local uiScale = Instance.new("UIScale")
uiScale.Parent = panel
local function fit()
	local cam = workspace.CurrentCamera
	if cam then
		local vp = cam.ViewportSize
		uiScale.Scale = math.min(1, (vp.X - 32) / 500, (vp.Y - 90) / 500)
	end
end
fit()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end

local title = Instance.new("TextLabel")
title.Position = UDim2.new(0, 16, 0, 12)
title.Size = UDim2.new(1, -70, 0, 34)
title.BackgroundTransparency = 1
title.Text = "Инвентарь"
title.Font = Enum.Font.GothamBold
title.TextSize = 26
title.TextColor3 = TEXT
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -12, 0, 12)
closeBtn.Size = UDim2.fromOffset(36, 36)
closeBtn.Text = "X"
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 18
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.BackgroundColor3 = Color3.fromRGB(120, 40, 40)
closeBtn.Parent = panel
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

local tabsFrame = Instance.new("Frame")
tabsFrame.Position = UDim2.new(0, 16, 0, 56)
tabsFrame.Size = UDim2.new(1, -32, 0, 38)
tabsFrame.BackgroundTransparency = 1
tabsFrame.Parent = panel
local tabsLayout = Instance.new("UIListLayout")
tabsLayout.FillDirection = Enum.FillDirection.Horizontal
tabsLayout.Padding = UDim.new(0, 6)
tabsLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabsLayout.Parent = tabsFrame

local summary = Instance.new("TextLabel")
summary.Position = UDim2.new(0, 16, 0, 100)
summary.Size = UDim2.new(1, -32, 0, 22)
summary.BackgroundTransparency = 1
summary.Font = Enum.Font.GothamBold
summary.TextSize = 15
summary.TextColor3 = GREEN
summary.TextXAlignment = Enum.TextXAlignment.Left
summary.Text = ""
summary.Parent = panel

local content = Instance.new("ScrollingFrame")
content.Position = UDim2.new(0, 16, 0, 128)
content.Size = UDim2.new(1, -32, 1, -170)
content.BackgroundTransparency = 1
content.ScrollBarThickness = 6
content.AutomaticCanvasSize = Enum.AutomaticSize.Y
content.CanvasSize = UDim2.new()
content.Parent = panel
local contentLayout = Instance.new("UIListLayout")
contentLayout.Padding = UDim.new(0, 8)
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Parent = content

local status = Instance.new("TextLabel")
status.Position = UDim2.new(0, 16, 1, -38)
status.Size = UDim2.new(1, -32, 0, 28)
status.BackgroundTransparency = 1
status.Font = Enum.Font.GothamBold
status.TextSize = 15
status.TextWrapped = true
status.TextColor3 = DIM
status.Text = ""
status.Parent = panel

-- Данные с сервера
local mutantList, mutantSlots, mutantIncome = {}, 3, 0
local equipmentList = {}
local baseLevel = 1
local baseOwned = {} -- купленные улучшения дома текущей стадии (список id)

local currentTab = "Weapons"
local tabButtons = {}
local nextOrder = 0

local function setStatus(text, color)
	status.Text = text or ""
	status.TextColor3 = color or DIM
end

local function clearContent()
	nextOrder = 0
	for _, c in ipairs(content:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

-- Строка списка: цветная точка, название, пояснение и кнопка справа.
local function makeRow(color, titleText, subText, buttonText, buttonColor, onClick, highlight)
	nextOrder += 1
	local row = Instance.new("Frame")
	row.LayoutOrder = nextOrder
	row.Size = UDim2.new(1, -8, 0, 64)
	row.BackgroundColor3 = highlight and Color3.fromRGB(46, 70, 52) or Color3.fromRGB(48, 42, 66)
	row.Parent = content
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 10)

	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(0, 12, 0.5, 0)
	dot.Size = UDim2.fromOffset(26, 26)
	dot.BackgroundColor3 = color
	dot.Parent = row
	Instance.new("UICorner", dot).CornerRadius = UDim.new(0.5, 0)

	local name = Instance.new("TextLabel")
	name.Position = UDim2.new(0, 48, 0, 8)
	name.Size = UDim2.new(1, -180, 0, 24)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.TextSize = 16
	name.TextColor3 = TEXT
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Text = titleText
	name.Parent = row

	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.new(0, 48, 0, 32)
	sub.Size = UDim2.new(1, -180, 0, 22)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.Gotham
	sub.TextSize = 13
	sub.TextColor3 = DIM
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	sub.Text = subText
	sub.Parent = row

	if buttonText then
		local btn = Instance.new("TextButton")
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.Position = UDim2.new(1, -10, 0.5, 0)
		btn.Size = UDim2.fromOffset(116, 42)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 15
		btn.TextColor3 = Color3.new(1, 1, 1)
		btn.Text = buttonText
		btn.BackgroundColor3 = buttonColor
		btn.AutoButtonColor = onClick ~= nil
		btn.Parent = row
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
		if onClick then
			btn.MouseButton1Click:Connect(onClick)
		end
	end
	return row
end

-- 3D-иконка вместо цветной точки: мутант или мензурка в маленьком окошке.
local function setIcon(row, model)
	for _, c in ipairs(row:GetChildren()) do
		if c:IsA("Frame") and c.Size.X.Offset <= 26 then
			c:Destroy()
		end
	end
	local vf = Instance.new("ViewportFrame")
	vf.AnchorPoint = Vector2.new(0, 0.5)
	vf.Position = UDim2.new(0, 6, 0.5, 0)
	vf.Size = UDim2.fromOffset(52, 52)
	vf.BackgroundColor3 = UiTheme.Colors.WoodDark
	vf.Ambient = Color3.fromRGB(200, 200, 200)
	vf.LightColor = Color3.fromRGB(255, 245, 225)
	vf.Parent = row
	Instance.new("UICorner", vf).CornerRadius = UDim.new(0, 8)
	model.Parent = vf
	local cam = Instance.new("Camera")
	local cf, size = model:GetBoundingBox()
	local dist = math.max(size.X, size.Y, size.Z) * 1.5
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist * 0.35, dist * 0.2, -dist), cf.Position)
	cam.FieldOfView = 40
	cam.Parent = vf
	vf.CurrentCamera = cam
	for _, label in ipairs(row:GetChildren()) do
		if label:IsA("TextLabel") then
			label.Position = UDim2.new(0, 66, 0, label.Position.Y.Offset)
			label.Size = UDim2.new(1, label.Size.X.Offset - 18, 0, label.Size.Y.Offset)
		end
	end
end

local function mutantModel(typeId)
	return MutantModels.Build(typeId)
end

local function beakerModel(typeId)
	local model = BeakerModels.Build(typeId, 1, { Aura = false, Label = false })
	model:PivotTo(CFrame.Angles(0, 0, math.rad(90)))
	return model
end

local function note(text)
	nextOrder += 1
	local label = Instance.new("TextLabel")
	label.LayoutOrder = nextOrder
	label.Size = UDim2.new(1, -8, 0, 54)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextSize = 15
	label.TextWrapped = true
	label.TextColor3 = DIM
	label.Text = text
	label.Parent = content
end

---------------------------------------------------------------- Оружие

local function heldTool()
	local char = player.Character
	return char and char:FindFirstChildWhichIsA("Tool")
end

local function ownedWeapons()
	local list = {}
	local function scan(container)
		if not container then return end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") and WeaponTypes.IsWeapon(t:GetAttribute("Kind")) then
				table.insert(list, t)
			end
		end
	end
	scan(player:FindFirstChild("Backpack"))
	scan(player.Character)
	table.sort(list, function(a, b)
		return (table.find(WeaponTypes.Order, a:GetAttribute("Kind")) or 99) < (table.find(WeaponTypes.Order, b:GetAttribute("Kind")) or 99)
	end)
	return list
end

local function renderWeapons()
	local tools = ownedWeapons()
	local held = heldTool()
	summary.Text = "В руках: " .. (held and WeaponTypes.Types[held:GetAttribute("Kind")] and WeaponTypes.Types[held:GetAttribute("Kind")].Name or "ничего")
	if #tools == 0 then
		note("Оружия пока нет. Купи сетку у торговца оружия на площади.")
		return
	end
	for _, tool in ipairs(tools) do
		local info = WeaponTypes.Types[tool:GetAttribute("Kind")]
		local inHand = tool == held
		local sub = "Дальность " .. info.Range .. " · стан " .. info.StunDuration .. " с · перезарядка " .. info.Cooldown .. " с"
		makeRow(Color3.fromRGB(200, 170, 110), info.Name, sub, inHand and "Убрать" or "В руки", inHand and BTN_BACK or BTN_GO, function()
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if not hum then return end
			if inHand then
				hum:UnequipTools()
			else
				hum:EquipTool(tool)
			end
		end, inHand)
	end
end

---------------------------------------------------------------- Снаряжение

local function renderEquipment()
	local worn = {}
	for _, item in ipairs(equipmentList) do
		if item.Equipped then
			table.insert(worn, item.Name)
		end
	end
	summary.Text = "Надето: " .. (#worn > 0 and table.concat(worn, ", ") or "ничего")
	for _, item in ipairs(equipmentList) do
		if item.Owned then
			makeRow(Color3.fromRGB(140, 110, 70), item.Name, item.Description .. (item.Equipped and " · надето" or ""),
				item.Equipped and "Снять" or "Надеть", item.Equipped and BTN_BACK or BTN_GO, function()
					equipRemote:FireServer(item.Equipped and "Unequip" or "Equip", item.Id)
				end, item.Equipped)
		else
			makeRow(Color3.fromRGB(90, 90, 100), item.Name, item.Description .. " · $" .. item.Price, "Не куплено", BTN_OFF, nil)
		end
	end
	note("Новое снаряжение продаёт продавец экипировки на площади.")
end

---------------------------------------------------------------- Мутанты

local function renderMutants()
	local placed = 0
	for _, m in ipairs(mutantList) do
		if m.Placed then
			placed += 1
		end
	end
	local companionId = player:GetAttribute("CompanionId")
	local companionType = player:GetAttribute("CompanionType")
	summary.Text = "На базе: " .. placed .. " / " .. mutantSlots .. "   Доход: $" .. mutantIncome .. "/сек"
		.. (companionType and ("   С тобой: " .. MutantTypes.DisplayName(companionType)) or "")
	if #mutantList == 0 then
		note("Пока пусто. Принеси мензурки и смешай их в ДНК-машине в центре.")
		return
	end
	-- Порядок не зависит от того, стоит ли мутант на базе: иначе после нажатия строки
	-- переезжают и под курсором оказывается кнопка другого мутанта.
	local sorted = table.clone(mutantList)
	table.sort(sorted, function(a, b)
		local ia, ib = MutantTypes.Income(a.Type, a.Level), MutantTypes.Income(b.Type, b.Level)
		if ia ~= ib then
			return ia > ib
		end
		return a.Id < b.Id
	end)
	for _, m in ipairs(sorted) do
		local info = MutantTypes.Types[m.Type]
		if info then
			local level = MutantTypes.Level(m.Level)
			local isCompanion = m.Id == companionId
			local where = isCompanion and " · с тобой" or (m.Placed and " · на базе" or "")
			local sub = MutantTypes.RarityName(m.Type) .. " · ур. " .. level .. " · $" .. MutantTypes.Income(m.Type, m.Level) .. "/сек" .. where
			local row = makeRow(info.Color, MutantTypes.DisplayName(m.Type), sub,
				m.Placed and "Снять" or "На базу", (m.Placed and BTN_BACK) or (isCompanion and BTN_OFF) or BTN_GO, function()
					baseRemote:FireServer(m.Placed and "Unplace" or "Place", m.Id)
				end, m.Placed or isCompanion)
			-- Имя мутанта цветом его редкости.
			local name = row:FindFirstChildWhichIsA("TextLabel")
			if name then
				name.TextColor3 = MutantTypes.RarityColor(m.Type)
			end
			-- Эволюция: кнопка улучшения слева от "На базу", текст строки ужимается.
			for _, label in ipairs(row:GetChildren()) do
				if label:IsA("TextLabel") then
					label.Size = UDim2.new(1, -262, 0, label.Size.Y.Offset)
				end
			end
			local price = MutantTypes.UpgradePrice(m.Type, m.Level)
			local up = Instance.new("TextButton")
			up.AnchorPoint = Vector2.new(1, 0.5)
			up.Position = UDim2.new(1, -132, 0.5, 0)
			up.Size = UDim2.fromOffset(78, 42)
			up.Font = Enum.Font.GothamBold
			up.TextSize = 13
			up.TextWrapped = true
			up.TextColor3 = Color3.new(1, 1, 1)
			up.Text = price and ("Ур. " .. (level + 1) .. "\n$" .. price) or "Макс."
			up.BackgroundColor3 = (price and (player:GetAttribute("Money") or 0) >= price) and BTN_UP or BTN_OFF
			up.AutoButtonColor = price ~= nil
			up.Parent = row
			Instance.new("UICorner", up).CornerRadius = UDim.new(0, 8)
			if price then
				up.MouseButton1Click:Connect(function()
					baseRemote:FireServer("Upgrade", m.Id)
				end)
			end
			setIcon(row, mutantModel(m.Type))

			-- Спутник: строка выше, третья строчка со способностью, кнопка "С собой" под "На базу".
			row.Size = UDim2.new(1, -8, 0, 86)
			local ability = MutantAbilities.Get(m.Type)
			local abilityLabel = Instance.new("TextLabel")
			abilityLabel.Position = UDim2.new(0, 66, 0, 56)
			abilityLabel.Size = UDim2.new(1, -280, 0, 24)
			abilityLabel.BackgroundTransparency = 1
			abilityLabel.Font = Enum.Font.Gotham
			abilityLabel.TextSize = 12
			abilityLabel.TextWrapped = true
			abilityLabel.TextXAlignment = Enum.TextXAlignment.Left
			abilityLabel.TextYAlignment = Enum.TextYAlignment.Top
			abilityLabel.TextColor3 = (ability and ability.Active) and Color3.fromRGB(255, 210, 90) or Color3.fromRGB(150, 210, 255)
			abilityLabel.Text = ability and ability.Text or ""
			abilityLabel.Parent = row
			for _, c in ipairs(row:GetChildren()) do
				if c:IsA("TextButton") and c ~= up then
					c.AnchorPoint = Vector2.new(1, 0)
					c.Position = UDim2.new(1, -10, 0, 8)
					c.Size = UDim2.fromOffset(116, 34)
				end
			end
			up.Size = UDim2.fromOffset(78, 70)
			local take = Instance.new("TextButton")
			take.AnchorPoint = Vector2.new(1, 1)
			take.Position = UDim2.new(1, -10, 1, -8)
			take.Size = UDim2.fromOffset(116, 30)
			take.Font = Enum.Font.GothamBold
			take.TextSize = 14
			take.TextColor3 = Color3.new(1, 1, 1)
			take.Text = isCompanion and "Оставить" or "С собой"
			take.BackgroundColor3 = isCompanion and BTN_BACK or BTN_UP
			take.Parent = row
			Instance.new("UICorner", take).CornerRadius = UDim.new(0, 8)
			take.MouseButton1Click:Connect(function()
				setStatus("...", DIM)
				companionRemote:FireServer(isCompanion and "Release" or "Take", m.Id)
			end)
		end
	end
end

---------------------------------------------------------------- ДНК

local function renderDna()
	local total = 0
	for _, id in ipairs(BeakerTypes.Order) do
		local count = player:GetAttribute(BeakerTypes.AttributeName(id)) or 0
		if count > 0 then
			total += count
			local info = BeakerTypes.Types[id]
			local rarity = Rarity.Get(info.Rarity)
			local sub = rarity.Name .. " · " .. (BeakerTypes.CollectionNames[info.Collection] or "") .. " · x" .. count
			local row = makeRow(info.LiquidColor, info.Name, sub, nil, nil, nil)
			-- Название цветом редкости, у смешанной ДНК вторая точка второго цвета.
			local name = row:FindFirstChildWhichIsA("TextLabel")
			if name then
				name.TextColor3 = rarity.Color
			end
			setIcon(row, beakerModel(id))
		end
	end
	summary.Text = "Мензурок с ДНК: " .. total
	if total == 0 then
		note("Пока пусто. Оглуши моба, схвати выпавшую мензурку и донеси её в безопасную зону.")
	else
		note("Смешивай ДНК в ДНК-машине в центре. Лишнее можно продать торговцу мутантов.")
	end
end

---------------------------------------------------------------- База

local function renderBase()
	local cur = BaseLevels.Get(baseLevel)
	local owned = {}
	for _, id in ipairs(baseOwned) do
		owned[id] = true
	end
	local bonus = BaseLevels.Bonuses(baseLevel, owned)
	summary.Text = "Стадия " .. baseLevel .. " из " .. BaseLevels.Max .. ": " .. cur.Name .. " · мест: " .. bonus.Slots
		.. " · доход +" .. math.floor(bonus.Income * 100 + 0.5) .. "%"
	local cash = player:GetAttribute("Money") or 0
	for _, up in ipairs(cur.Upgrades) do
		local sub = up.Desc .. " · " .. BaseLevels.BonusText(up.Bonus)
		if owned[up.Id] then
			makeRow(Color3.fromRGB(120, 200, 120), up.Name, sub, "Есть", BTN_OFF, nil, true)
		else
			makeRow(Color3.fromRGB(255, 200, 60), up.Name, sub, "$" .. up.Price, cash >= up.Price and BTN_GO or BTN_OFF, function()
				setStatus("Строим...", DIM)
				upgradeRemote:FireServer("Buy", up.Id)
			end)
		end
	end
	if baseLevel >= BaseLevels.Max then
		note("Это последняя стадия. Дом готов!")
		return
	end
	local nextInfo = BaseLevels.Get(baseLevel + 1)
	local count = BaseLevels.OwnedCount(baseLevel, owned)
	local total = #cur.Upgrades
	local sub = "Новое здание · мест: " .. nextInfo.Slots .. (count < total and (" · нужны все улучшения (" .. count .. "/" .. total .. ")") or "")
	local ready = count >= total
	makeRow(Color3.fromRGB(255, 150, 60), "Стадия " .. (baseLevel + 1) .. ": " .. nextInfo.Name, sub,
		ready and ("$" .. nextInfo.Price) or "Закрыто", (ready and cash >= nextInfo.Price) and BTN_GO or BTN_OFF, ready and function()
			setStatus("Строим...", DIM)
			upgradeRemote:FireServer("Upgrade")
		end or nil)
end

---------------------------------------------------------------- Общее

local function render()
	clearContent()
	for id, btn in pairs(tabButtons) do
		btn.BackgroundColor3 = (id == currentTab) and ACCENT or Color3.fromRGB(64, 56, 88)
	end
	if currentTab == "Weapons" then
		renderWeapons()
	elseif currentTab == "Equipment" then
		renderEquipment()
	elseif currentTab == "Dna" then
		renderDna()
	elseif currentTab == "Mutants" then
		renderMutants()
	else
		renderBase()
	end
end

local function refreshIfOpen(tab)
	if backdrop.Visible and (tab == nil or tab == currentTab) then
		render()
	end
end

-- Вкладки каждого окна.
local MODES = {
	Inventory = { Title = "Инвентарь", Tabs = { { "Weapons", "Оружие" }, { "Equipment", "Снаряжение" }, { "Dna", "ДНК" } } },
	Base = { Title = "База", Tabs = { { "Mutants", "Мутанты" }, { "Base", "Улучшения" } } },
}
local currentMode = "Inventory"

local function buildTabs()
	for _, btn in pairs(tabButtons) do
		btn:Destroy()
	end
	tabButtons = {}
	local tabs = MODES[currentMode].Tabs
	title.Text = MODES[currentMode].Title
	for i, tab in ipairs(tabs) do
		local btn = Instance.new("TextButton")
		btn.LayoutOrder = i
		btn.Size = UDim2.new(1 / #tabs, -5, 1, 0)
		btn.Text = tab[2]
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 14
		btn.TextColor3 = Color3.new(1, 1, 1)
		btn.Parent = tabsFrame
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
		tabButtons[tab[1]] = btn
		btn.MouseButton1Click:Connect(function()
			currentTab = tab[1]
			setStatus("")
			render()
		end)
	end
end

local function closeWindow()
	backdrop.Visible = false
	WindowManager.Closed("Inventory")
end

local function openWindow(mode)
	if backdrop.Visible and currentMode == mode then
		closeWindow()
		return
	end
	if currentMode ~= mode or not backdrop.Visible then
		currentMode = mode
		currentTab = MODES[mode].Tabs[1][1]
		buildTabs()
	end
	backdrop.Visible = true
	WindowManager.Opened("Inventory", function()
		backdrop.Visible = false
	end)
	setStatus("")
	render()
	baseRemote:FireServer("RequestList")
	task.delay(0.3, function()
		equipRemote:FireServer("RequestCatalog")
	end)
	task.delay(0.6, function()
		upgradeRemote:FireServer("RequestInfo")
	end)
end
openBtn.MouseButton1Click:Connect(function()
	openWindow("Inventory")
end)
baseBtn.MouseButton1Click:Connect(function()
	openWindow("Base")
end)
closeBtn.MouseButton1Click:Connect(closeWindow)

-- Количество мензурок поменялось: обновить вкладку ДНК.
for _, id in ipairs(BeakerTypes.Order) do
	player:GetAttributeChangedSignal(BeakerTypes.AttributeName(id)):Connect(function()
		refreshIfOpen("Dna")
	end)
end

-- Оружие в руках поменялось: обновить вкладку.
local function watchTools(container)
	container.ChildAdded:Connect(function()
		refreshIfOpen("Weapons")
	end)
	container.ChildRemoved:Connect(function()
		refreshIfOpen("Weapons")
	end)
end
watchTools(player:WaitForChild("Backpack"))
player.CharacterAdded:Connect(function(char)
	watchTools(char)
	watchTools(player:WaitForChild("Backpack"))
end)
if player.Character then
	watchTools(player.Character)
end

-- Всплывающее сообщение сверху экрана (например, про доход вне игры).
local function toast(text, color)
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 80)
	label.Size = UDim2.fromOffset(520, 50)
	label.BackgroundColor3 = Color3.fromRGB(24, 26, 32)
	label.BackgroundTransparency = 0.1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextWrapped = true
	label.TextColor3 = color or GREEN
	label.Text = text
	label.Parent = gui
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 12)
	task.delay(4, function()
		local t = TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 1, BackgroundTransparency = 1 })
		t.Completed:Connect(function()
			label:Destroy()
		end)
		t:Play()
	end)
end

player:GetAttributeChangedSignal("CompanionId"):Connect(function()
	refreshIfOpen("Mutants")
end)
companionRemote.OnClientEvent:Connect(function(action, ok, message)
	if action == "Result" then
		setStatus(message, ok and GREEN or RED)
	end
end)

baseRemote.OnClientEvent:Connect(function(action, a, b, c)
	if action == "List" then
		mutantList, mutantSlots, mutantIncome = a, b, c
		badge.Text = tostring(#a)
		badge.Visible = #a > 0
		refreshIfOpen("Mutants")
	elseif action == "Notice" then
		setStatus(a, RED)
	elseif action == "Upgraded" then
		setStatus(a, GREEN)
	elseif action == "Offline" then
		toast("Пока тебя не было " .. b .. " мин, мутанты заработали $" .. a, GREEN)
	end
end)

equipRemote.OnClientEvent:Connect(function(action, a)
	if action == "Catalog" then
		equipmentList = a
		refreshIfOpen("Equipment")
	end
end)

upgradeRemote.OnClientEvent:Connect(function(action, a, b)
	if action == "Info" then
		baseLevel = a
		baseOwned = b or {}
		refreshIfOpen("Base")
	elseif action == "Result" then
		setStatus(b, a and GREEN or RED)
	end
end)
