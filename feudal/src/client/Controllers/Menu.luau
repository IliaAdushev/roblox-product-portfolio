--!strict
-- Меню снаряжения (B): готовые наёмники или своя сборка (оружие + броня по зонам) за очки.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Armor = require(Shared.Config.Armor)
local Controls = require(Shared.Config.Controls)
local Mercenaries = require(Shared.Config.Mercenaries)
local Net = require(Shared.Net)
local Weapons = require(Shared.Config.Weapons)

local CameraController = require(script.Parent.CameraController)
local InputController = require(script.Parent.InputController)

local Menu = {}

local player = Players.LocalPlayer
local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local PANEL = Color3.fromRGB(28, 24, 20)
local BUTTON = Color3.fromRGB(70, 56, 40)
local ACCENT = Color3.fromRGB(196, 150, 70)

local gui: ScreenGui
local panel: Frame
local costLabel: TextLabel
local current: Mercenaries.Loadout = {
	primary = "Longsword",
	armor = { Head = 0, Torso = 0, Legs = 1 },
}
local refreshers: { () -> () } = {}

local order = 0
local function make<T>(className: string, props: { [string]: any }, parent: Instance?): T
	local inst = Instance.new(className)
	order += 1
	if inst:IsA("GuiObject") then
		inst.LayoutOrder = order
	end
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst :: any
end

local function button(textStr: string, parent: Instance, onClick: () -> ()): TextButton
	local b = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = BUTTON,
		BorderSizePixel = 0,
		Text = textStr,
		FontFace = FONT,
		TextSize = 15,
		TextColor3 = Color3.fromRGB(240, 230, 210),
		AutoButtonColor = true,
	}, parent) :: TextButton
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, b)
	b.Activated:Connect(onClick)
	return b
end

local function refresh()
	local cost = Mercenaries.cost(current)
	costLabel.Text = string.format("Очки: %d / %d%s", cost, Mercenaries.Budget, if cost > Mercenaries.Budget then "  (сверх бюджета: только тестовая зона)" else "")
	costLabel.TextColor3 = if cost > Mercenaries.Budget then Color3.fromRGB(240, 140, 110) else Color3.fromRGB(220, 210, 180)
	for _, r in refreshers do
		r()
	end
end

local function build()
	gui = make("ScreenGui", { Name = "FeudalMenu", ResetOnSpawn = false, Enabled = false, IgnoreGuiInset = true }, player:WaitForChild("PlayerGui")) :: ScreenGui
	panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(720, 460), BackgroundColor3 = PANEL, BackgroundTransparency = 0.08, BorderSizePixel = 0 }, gui) :: Frame
	make("UIStroke", { Color = ACCENT, Thickness = 2 }, panel)
	local scale = make("UIScale", {}, panel) :: UIScale
	local function fit()
		local v = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.min(1, (v.X - 20) / 720, (v.Y - 20) / 460)
	end
	fit()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	make("TextLabel", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, Text = "Снаряжение наёмника", FontFace = FONT, TextSize = 24, TextColor3 = ACCENT }, panel)

	-- готовые наёмники
	local presets = make("Frame", { Position = UDim2.fromOffset(16, 50), Size = UDim2.fromOffset(220, 340), BackgroundTransparency = 1 }, panel) :: Frame
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, presets)
	make("TextLabel", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Text = "Готовые", FontFace = FONT, TextSize = 16, TextColor3 = Color3.fromRGB(220, 210, 180) }, presets)
	for _, p in Mercenaries.Presets do
		local b = button(p.name, presets, function()
			current = { primary = p.loadout.primary, armor = table.clone(p.loadout.armor) :: any }
			refresh()
		end)
		b.Size = UDim2.new(1, 0, 0, 44)
		b.TextWrapped = true
		b.Text = p.name .. "\n" .. p.description
		b.TextSize = 12
	end

	-- оружие
	local weapons = make("Frame", { Position = UDim2.fromOffset(252, 50), Size = UDim2.fromOffset(210, 340), BackgroundTransparency = 1 }, panel) :: Frame
	make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, weapons)
	make("TextLabel", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Text = "Оружие", FontFace = FONT, TextSize = 16, TextColor3 = Color3.fromRGB(220, 210, 180) }, weapons)
	local list = {}
	for id, def in Weapons do
		if id ~= "Fists" then
			table.insert(list, def)
		end
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	for _, def in list do
		local b = button(string.format("%s (%d)", def.name, def.points), weapons, function()
			current.primary = def.id
			refresh()
		end)
		table.insert(refreshers, function()
			b.BackgroundColor3 = if current.primary == def.id then ACCENT else BUTTON
		end)
	end

	-- броня
	local armorCol = make("Frame", { Position = UDim2.fromOffset(478, 50), Size = UDim2.fromOffset(226, 340), BackgroundTransparency = 1 }, panel) :: Frame
	make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, armorCol)
	make("TextLabel", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Text = "Броня", FontFace = FONT, TextSize = 16, TextColor3 = Color3.fromRGB(220, 210, 180) }, armorCol)
	local zoneNames = { Head = "Голова", Torso = "Тело", Legs = "Ноги" }
	for _, zone in Armor.Zones do
		make("TextLabel", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Text = zoneNames[zone], FontFace = FONT, TextSize = 14, TextColor3 = Color3.fromRGB(200, 190, 160) }, armorCol)
		local row = make("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1 }, armorCol) :: Frame
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4) }, row)
		for tier = 0, 3 do
			local b = button(tostring(tier), row, function()
				(current.armor :: any)[zone] = tier
				refresh()
			end)
			b.Size = UDim2.fromOffset(52, 30)
			table.insert(refreshers, function()
				b.BackgroundColor3 = if (current.armor :: any)[zone] == tier then ACCENT else BUTTON
			end)
		end
	end
	make("TextLabel", { Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1, TextWrapped = true, Text = "0 без брони, 1 стёганка, 2 кольчуга, 3 латы. Тяжелее = медленнее.", FontFace = FONT, TextSize = 12, TextColor3 = Color3.fromRGB(180, 170, 150) }, armorCol)

	costLabel = make("TextLabel", { Position = UDim2.new(0, 16, 1, -60), Size = UDim2.new(0, 420, 0, 24), BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, FontFace = FONT, TextSize = 16 }, panel) :: TextLabel
	local apply = button("Применить (возрождение)", panel, function()
		Net.event("Loadout"):FireServer(current)
		Menu.toggle(false)
	end)
	apply.Position = UDim2.new(1, -236, 1, -56)
	apply.Size = UDim2.fromOffset(220, 40)
	apply.BackgroundColor3 = Color3.fromRGB(120, 40, 30)
	refresh()
end

function Menu.toggle(open: boolean?)
	local v = if open == nil then not gui.Enabled else open
	gui.Enabled = v
	CameraController.locked = not v
	InputController.enabled = not v
end

function Menu.start()
	build()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Controls.Loadout then
			Menu.toggle()
		end
	end)
end

return Menu
