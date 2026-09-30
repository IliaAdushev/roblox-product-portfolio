-- Обучение новичка и "следующая цель" (табличка сверху экрана + светящийся луч к цели).
-- Шаг определяется по текущему состоянию игрока, поэтому ничего не нужно сохранять:
--   1. Нет оружия                   -> купи сетку у торговца оружия
--   2. Нет ни ДНК, ни мутантов      -> выйди в огород, оглуши моба, донеси мензурку в центр
--   3. ДНК есть, мутантов нет       -> смешай ДНК в ДНК-машине
--   4. Мутанты есть, дохода нет     -> поставь мутанта на базу (Инвентарь -> Мутанты)
-- Дальше табличка показывает следующую цель: ружьё-сетка, улучшение базы, транквилизатор и т.д.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))
local WeaponTypes = require(ReplicatedStorage:WaitForChild("WeaponTypes"))
local BaseLevels = require(ReplicatedStorage:WaitForChild("BaseLevels"))
local UiTheme = require(ReplicatedStorage:WaitForChild("UiTheme"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local mapFolder = Workspace:WaitForChild("Map")

local C = UiTheme.Colors
local SAFE_RADIUS = 300 -- граница безопасного центра
local GARDEN_POINT_RADIUS = 360 -- куда вести игрока в огороде

---------------------------------------------------------------- Табличка

local gui = Instance.new("ScreenGui")
gui.Name = "GoalGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.new(0.5, 0, 0, 8)
panel.Size = UDim2.fromOffset(440, 58)
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
UiTheme.Skin(gui, panel)

local header = Instance.new("TextLabel")
header.Position = UDim2.fromOffset(16, 4)
header.Size = UDim2.new(1, -32, 0, 18)
header.BackgroundTransparency = 1
header.Font = UiTheme.TitleFont
header.TextSize = 14
header.TextColor3 = C.Brass
header.TextXAlignment = Enum.TextXAlignment.Left
header:SetAttribute("NoTheme", true)
header.Parent = panel

local body = Instance.new("TextLabel")
body.Position = UDim2.fromOffset(16, 22)
body.Size = UDim2.new(1, -32, 0, 32)
body.BackgroundTransparency = 1
body.Font = UiTheme.TitleFont
body.TextSize = 16
body.TextWrapped = true
body.TextColor3 = C.Cream
body.TextXAlignment = Enum.TextXAlignment.Left
body:SetAttribute("NoTheme", true)
body.Parent = panel

-- На маленьком экране табличка уже.
local function fit()
	local cam = Workspace.CurrentCamera
	if cam then
		panel.Size = UDim2.fromOffset(math.min(440, cam.ViewportSize.X - 140), 58)
	end
end
fit()
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end

---------------------------------------------------------------- Луч к цели

local targetAttachment = Instance.new("Attachment")
targetAttachment.Name = "GoalTarget"
targetAttachment.Parent = Workspace.Terrain

local beam = Instance.new("Beam")
beam.Name = "GoalBeam"
beam.Attachment1 = targetAttachment
beam.Color = ColorSequence.new(Color3.fromRGB(255, 215, 90))
beam.LightEmission = 1
beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.6) })
beam.Width0 = 0.5
beam.Width1 = 0.5
beam.FaceCamera = true
beam.Segments = 20
beam.CurveSize0 = 6
beam.Parent = Workspace.Terrain

-- Стрелка над целью.
local marker = Instance.new("BillboardGui")
marker.Name = "GoalMarker"
marker.Size = UDim2.fromOffset(60, 60)
marker.StudsOffsetWorldSpace = Vector3.new(0, 6, 0)
marker.AlwaysOnTop = true
marker.Adornee = nil
marker.Parent = gui
local arrow = Instance.new("TextLabel")
arrow.Size = UDim2.fromScale(1, 1)
arrow.BackgroundTransparency = 1
arrow.Text = "▼"
arrow.TextScaled = true
arrow.Font = Enum.Font.GothamBold
arrow.TextColor3 = Color3.fromRGB(255, 215, 90)
arrow.TextStrokeTransparency = 0
arrow:SetAttribute("NoTheme", true)
arrow.Parent = marker
local markerPart = Instance.new("Part")
markerPart.Name = "GoalMarkerPoint"
markerPart.Anchored = true
markerPart.CanCollide = false
markerPart.CanQuery = false
markerPart.CanTouch = false
markerPart.Transparency = 1
markerPart.Size = Vector3.new(0.2, 0.2, 0.2)
markerPart.Parent = Workspace.Terrain
marker.Adornee = markerPart

---------------------------------------------------------------- Что сейчас делать

local function hasWeapon(kind)
	for _, container in ipairs({ player:FindFirstChild("Backpack"), player.Character }) do
		if container then
			for _, t in ipairs(container:GetChildren()) do
				if t:IsA("Tool") and (kind == nil and WeaponTypes.IsWeapon(t:GetAttribute("Kind")) or t:GetAttribute("Kind") == kind) then
					return true
				end
			end
		end
	end
	return false
end

local function beakerCount()
	local total = 0
	for _, id in ipairs(BeakerTypes.Order) do
		total += player:GetAttribute(BeakerTypes.AttributeName(id)) or 0
	end
	return total
end

-- Несёт ли игрок мензурку (она висит у него над головой).
local function carryingBeaker(root)
	for _, m in ipairs(mapFolder:GetChildren()) do
		if m.Name == "Beaker" and m:IsA("Model") then
			local p = m:GetPivot().Position
			if (p - root.Position).Magnitude < 12 and p.Y > root.Position.Y + 3 then
				return true
			end
		end
	end
	return false
end

local function part(path)
	local obj = mapFolder
	for _, name in ipairs(path) do
		obj = obj and obj:FindFirstChild(name)
	end
	return obj
end

local function money(n)
	local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return "$" .. s:gsub("^ ", "")
end

-- Возвращает: заголовок, текст, точка цели (Vector3 или nil).
local function currentGoal(root)
	local cash = player:GetAttribute("Money") or 0
	local mutants = player:GetAttribute("Mutants") or 0
	local income = player:GetAttribute("IncomePerSecond") or 0
	local dist = Vector3.new(root.Position.X, 0, root.Position.Z).Magnitude

	if not hasWeapon(nil) then
		local counter = part({ "Stations", "WeaponTrader", "Counter" })
		return "Обучение 1/4", "Купи сетку у торговца оружия (подойди к прилавку)", counter and counter.Position
	end
	if beakerCount() == 0 and mutants == 0 then
		if carryingBeaker(root) then
			return "Обучение 2/4", "Отлично! Беги с мензуркой в безопасный центр, моб гонится!", Vector3.new(0, root.Position.Y, 0)
		end
		if dist < SAFE_RADIUS then
			local dir = Vector3.new(root.Position.X, 0, root.Position.Z)
			dir = dir.Magnitude > 1 and dir.Unit or Vector3.new(1, 0, 0)
			return "Обучение 2/4", "Выйди в огород, возьми сетку в руки и кликни по мобу", dir * GARDEN_POINT_RADIUS + Vector3.new(0, 8, 0)
		end
		return "Обучение 2/4", "Оглуши моба сеткой, подбери выпавшую мензурку и неси её в центр", nil
	end
	if mutants == 0 then
		local anchor = part({ "DnaMixer", "MixerPromptAnchor" })
		return "Обучение 3/4", "Смешай ДНК в ДНК-машине в центре площади", anchor and anchor.Position
	end
	if income == 0 then
		local base = player:GetAttribute("BaseName") and mapFolder:FindFirstChild(player:GetAttribute("BaseName"))
		return "Обучение 4/4", "Открой Инвентарь, вкладка Мутанты, и поставь мутанта на базу", base and base.Position + Vector3.new(0, 4, 0)
	end

	-- Обучение пройдено: дальше цели по порядку.
	local level = player:GetAttribute("BaseLevel") or 1
	local function goalWithPrice(text, price, target)
		return "Цель", text .. "   " .. money(math.min(cash, price)) .. " / " .. money(price), target
	end
	local weaponCounter = part({ "Stations", "WeaponTrader", "Counter" })
	if not hasWeapon("NetGun") then
		return goalWithPrice("Купи ружьё-сетку", WeaponTypes.Types.NetGun.Price, cash >= WeaponTypes.Types.NetGun.Price and weaponCounter and weaponCounter.Position or nil)
	end
	if level < 2 then
		return goalWithPrice("Улучши базу до ур. 2 (Инвентарь, База)", BaseLevels.Get(2).Price, nil)
	end
	if not hasWeapon("Tranq") then
		return goalWithPrice("Купи транквилизатор", WeaponTypes.Types.Tranq.Price, cash >= WeaponTypes.Types.Tranq.Price and weaponCounter and weaponCounter.Position or nil)
	end
	if level < BaseLevels.Max then
		return goalWithPrice("Улучши базу до ур. " .. (level + 1), BaseLevels.Get(level + 1).Price, nil)
	end
	return "Цель", "Собери легендарного мутанта: Золотой урожай или Древень", nil
end

---------------------------------------------------------------- Обновление

local lastText = ""
local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < 0.3 then return end
	elapsed = 0
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		beam.Enabled = false
		marker.Enabled = false
		return
	end
	local title, text, target = currentGoal(root)
	header.Text = title
	if text ~= lastText then
		body.Text = text
		lastText = text
	end
	-- Луч и стрелка только если цель есть и она не рядом.
	local show = target ~= nil and (target - root.Position).Magnitude > 18
	beam.Enabled = show
	marker.Enabled = show
	if show then
		targetAttachment.WorldPosition = target
		markerPart.Position = target
		local att = root:FindFirstChild("GoalFrom")
		if not att then
			att = Instance.new("Attachment")
			att.Name = "GoalFrom"
			att.Position = Vector3.new(0, -1, 0)
			att.Parent = root
		end
		beam.Attachment0 = att
	end
end)
