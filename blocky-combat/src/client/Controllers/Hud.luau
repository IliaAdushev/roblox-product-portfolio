--!strict
-- HUD в духе средневековья: только нужное.
--   Внизу по центру флакон с кровью (HP), над ним тонкая серая полоса стамины.
--   Когда стамина кончается, по краям темнеет в глазах; когда мало HP, края краснеют.
--   Подсказки по управлению справа столбиком, только первые 10 с после появления.
--
-- Цвет стрелки направления:
--   белая     следующий удар пойдёт отсюда
--   оранжевая замах, ещё можно сменить направление или сделать финт
--   красная   замах заперт (прошло 60%)
--   голубая   блок
--   алая      окно парирования (первые 0.5 с блока)
--   жёлтая    можно сделать рипост (ЛКМ)
--
-- Внешняя стрелка (дальше от прицела) показывает удар врага: с какой стороны он к тебе прилетит.
--   красная   ставь блок с этой стороны
--   зелёная   твой блок уже стоит правильно

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.Combat)
local ResourcesConfig = require(Shared.Config.Resources)
local WeaponStats = require(Shared.Combat.WeaponStats)
local GearConfig = require(Shared.Config.Gear)
local Spells = require(Shared.Config.Spells)

local Attr = require(Shared.Combat.Attr)
local Types = require(Shared.Combat.Types)

local CombatInput = require(script.Parent.CombatInput)
local UiStyle = require(script.Parent.UiStyle)

local Hud = {}

local player = Players.LocalPlayer

local COLORS = {
	inactive = Color3.fromRGB(255, 255, 255),
	active = Color3.fromRGB(255, 255, 255),
	windup = Color3.fromRGB(255, 160, 40),
	locked = Color3.fromRGB(255, 60, 50),
	block = Color3.fromRGB(80, 200, 255),
	perfect = Color3.fromRGB(255, 40, 70),
	riposte = Color3.fromRGB(255, 230, 60),
}

local THREAT_RANGE = 14 -- studs: дальше удар врага не показывается
local THREAT_COLOR = Color3.fromRGB(255, 40, 40)
local THREAT_OK_COLOR = Color3.fromRGB(70, 230, 110)

-- Книжный шрифт с засечками (общий стиль, UiStyle), жирный, чтобы читался в бою.
local FONT = UiStyle.Bold
local GOLD = Color3.fromRGB(232, 199, 122)
local IRON = Color3.fromRGB(62, 50, 40)
local HINT_TIME = 10 -- с: сколько показывать подсказки после появления
local HINTS = {
	{ "Мышь", "направление удара" },
	{ "ЛКМ", "удар" },
	{ "F", "блок" },
	{ "Q", "финт" },
	{ "E", "пинок (ломает блок)" },
	{ "Shift", "бег" },
	{ "C", "присесть, на бегу подкат" },
	{ "1 2 3", "оружие и снаряжение" },
	{ "R", "способность" },
	{ "M", "меню" },
}

local gui: ScreenGui
local threatArrows: { [string]: { Frame } } = {}
local arrows: { [string]: { Frame } } = {}
local thrustDot: Frame
local statusText: TextLabel
local messageText: TextLabel
local slotsText: TextLabel
local messageUntil = 0

-- флакон HP
local vialFrame: Frame
local vialStroke: UIStroke
local blood: Frame
local bloodTrail: Frame
local hpText: TextLabel
local trailFraction = 1
-- тонкие полоски
local staminaBack: Frame
local staminaFill: Frame
local manaBack: Frame
local manaFill: Frame
local staminaShown = 0
local staminaFullSince = 0
-- в глазах темнеет / краснеет
local vignette: { Frame } = {}
local exhaustion: ColorCorrectionEffect? = nil
-- подсказки
local hints: Frame
local hintLabels: { TextLabel } = {}
local spawnedAt = 0
local lastCharacter: Model? = nil

local function frame(parent: Instance, size: UDim2, position: UDim2, color: Color3, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = position
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function label(parent: Instance, size: UDim2, position: UDim2, textSize: number): TextLabel
	local t = Instance.new("TextLabel")
	t.Size = size
	t.Position = position
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.TextSize = textSize
	t.TextColor3 = Color3.fromRGB(245, 236, 220)
	t.TextStrokeTransparency = 0.45
	t.Text = ""
	t.Parent = parent
	return t
end

-- Стрелка-шеврон из двух полосок. rotation: 0 = вверх.
local function chevron(parent: Instance, offset: Vector2, rotation: number): { Frame }
	local holder = frame(parent, UDim2.fromOffset(22, 22), UDim2.new(0.5, offset.X, 0.5, offset.Y), Color3.new(), 1)
	holder.Rotation = rotation
	local left = frame(holder, UDim2.fromOffset(14, 4), UDim2.new(0.5, -4, 0.5, 0), COLORS.inactive)
	left.Rotation = -45
	local right = frame(holder, UDim2.fromOffset(14, 4), UDim2.new(0.5, 4, 0.5, 0), COLORS.inactive)
	right.Rotation = 45
	return { left, right }
end

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

local PILL = UDim.new(1, 0)

-- Флакон с кровью: стекло в железной оправе, пробка слева, кровь темнеет книзу.
local function buildVial()
	vialFrame = Instance.new("Frame")
	vialFrame.Name = "Vial"
	vialFrame.AnchorPoint = Vector2.new(0.5, 1)
	vialFrame.Size = UDim2.fromOffset(330, 26)
	vialFrame.Position = UDim2.new(0.5, 8, 1, -24)
	vialFrame.BackgroundColor3 = Color3.fromRGB(22, 10, 10)
	vialFrame.BackgroundTransparency = 0.25
	vialFrame.Parent = gui
	corner(vialFrame, PILL)
	vialStroke = Instance.new("UIStroke")
	vialStroke.Color = IRON
	vialStroke.Thickness = 3
	vialStroke.Parent = vialFrame

	-- след от удара: светлая кровь, догоняет медленно
	bloodTrail = Instance.new("Frame")
	bloodTrail.Position = UDim2.fromOffset(4, 4)
	bloodTrail.BackgroundColor3 = Color3.fromRGB(255, 170, 150)
	bloodTrail.BackgroundTransparency = 0.35
	bloodTrail.BorderSizePixel = 0
	bloodTrail.Parent = vialFrame
	corner(bloodTrail, PILL)

	blood = Instance.new("Frame")
	blood.Position = UDim2.fromOffset(4, 4)
	blood.BackgroundColor3 = Color3.new(1, 1, 1)
	blood.BorderSizePixel = 0
	blood.Parent = vialFrame
	corner(blood, PILL)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(214, 40, 40)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(150, 12, 20)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 0, 8)),
	})
	gradient.Parent = blood
	-- блик на поверхности крови
	local surface = Instance.new("Frame")
	surface.Size = UDim2.new(1, -10, 0, 2)
	surface.Position = UDim2.fromOffset(5, 2)
	surface.BackgroundColor3 = Color3.fromRGB(255, 130, 120)
	surface.BackgroundTransparency = 0.45
	surface.BorderSizePixel = 0
	surface.Parent = blood
	corner(surface, PILL)

	-- блик на стекле поверх всего
	local shine = Instance.new("Frame")
	shine.Size = UDim2.new(1, -30, 0, 3)
	shine.Position = UDim2.fromOffset(15, 4)
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.8
	shine.BorderSizePixel = 0
	shine.ZIndex = 3
	shine.Parent = vialFrame
	corner(shine, PILL)

	-- пробка и горлышко слева
	local neck = Instance.new("Frame")
	neck.AnchorPoint = Vector2.new(1, 0.5)
	neck.Size = UDim2.fromOffset(8, 14)
	neck.Position = UDim2.new(0, 1, 0.5, 0)
	neck.BackgroundColor3 = IRON
	neck.BorderSizePixel = 0
	neck.Parent = vialFrame
	local cork = Instance.new("Frame")
	cork.AnchorPoint = Vector2.new(1, 0.5)
	cork.Size = UDim2.fromOffset(13, 18)
	cork.Position = UDim2.new(0, -6, 0.5, 0)
	cork.BackgroundColor3 = Color3.fromRGB(132, 92, 56)
	cork.BorderSizePixel = 0
	cork.Parent = vialFrame
	corner(cork, UDim.new(0, 4))
	local corkStroke = Instance.new("UIStroke")
	corkStroke.Color = Color3.fromRGB(60, 40, 24)
	corkStroke.Thickness = 1.5
	corkStroke.Parent = cork

	hpText = label(vialFrame, UDim2.fromScale(1, 1), UDim2.new(), 17)
	hpText.ZIndex = 4
	hpText.TextStrokeTransparency = 0.25
end

-- Тонкая полоска над флаконом (стамина, мана).
local function thinBar(yOffset: number, width: number, color: Color3): (Frame, Frame)
	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Size = UDim2.fromOffset(width, 3)
	back.Position = UDim2.new(0.5, 8, 1, yOffset)
	back.BackgroundColor3 = Color3.fromRGB(15, 12, 10)
	back.BackgroundTransparency = 0.5
	back.BorderSizePixel = 0
	back.Parent = gui
	corner(back, PILL)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back
	corner(fill, PILL)
	return back, fill
end

-- Тёмные края экрана (в глазах темнеет). Сила задаётся прозрачностью фона рамок.
local function buildVignette()
	local sides = {
		{ size = UDim2.fromScale(1, 0.3), position = UDim2.fromScale(0, 0), rotation = 90 },
		{ size = UDim2.fromScale(1, 0.3), position = UDim2.fromScale(0, 0.7), rotation = -90 },
		{ size = UDim2.fromScale(0.25, 1), position = UDim2.fromScale(0, 0), rotation = 0 },
		{ size = UDim2.fromScale(0.25, 1), position = UDim2.fromScale(0.75, 0), rotation = 180 },
	}
	for _, side in sides do
		local f = Instance.new("Frame")
		f.Size = side.size
		f.Position = side.position
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.ZIndex = 0
		f.Parent = gui
		local g = Instance.new("UIGradient")
		g.Rotation = side.rotation
		g.Transparency = NumberSequence.new(0, 1)
		g.Parent = f
		table.insert(vignette, f)
	end
end

-- Подсказки по управлению: столбик справа.
local function buildHints()
	hints = Instance.new("Frame")
	hints.AnchorPoint = Vector2.new(1, 0.5)
	hints.Size = UDim2.fromOffset(300, #HINTS * 26)
	hints.Position = UDim2.new(1, -28, 0.5, 0)
	hints.BackgroundTransparency = 1
	hints.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 2)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = hints
	for i, hint in HINTS do
		local line = label(hints, UDim2.new(1, 0, 0, 24), UDim2.new(), 18)
		line.LayoutOrder = i
		line.RichText = true
		line.TextXAlignment = Enum.TextXAlignment.Right
		line.Text = `{hint[2]}   <font color="#E8C77A">{hint[1]}</font>`
		table.insert(hintLabels, line)
	end
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "BC_Hud"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	frame(gui, UDim2.fromOffset(4, 4), UDim2.fromScale(0.5, 0.5), Color3.new(1, 1, 1), 0.1)
	arrows.Top = chevron(gui, Vector2.new(0, -30), 0)
	arrows.Right = chevron(gui, Vector2.new(30, 0), 90)
	arrows.Left = chevron(gui, Vector2.new(-30, 0), -90)
	thrustDot = frame(gui, UDim2.fromOffset(10, 10), UDim2.new(0.5, 0, 0.5, 30), COLORS.inactive)
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = thrustDot

	-- стрелки удара врага (снаружи от своих)
	threatArrows.Top = chevron(gui, Vector2.new(0, -62), 0)
	threatArrows.Right = chevron(gui, Vector2.new(62, 0), 90)
	threatArrows.Left = chevron(gui, Vector2.new(-62, 0), -90)
	local threatDot = frame(gui, UDim2.fromOffset(16, 16), UDim2.new(0.5, 0, 0.5, 62), THREAT_COLOR)
	local threatCorner = Instance.new("UICorner")
	threatCorner.CornerRadius = UDim.new(1, 0)
	threatCorner.Parent = threatDot
	threatArrows.Center = { threatDot }
	for _, parts in threatArrows do
		for _, part in parts do
			part.Size = UDim2.fromOffset(part.Size.X.Offset * 1.5, part.Size.Y.Offset * 1.5)
			part.Visible = false
		end
	end

	statusText = label(gui, UDim2.fromOffset(400, 24), UDim2.new(0.5, -200, 0.5, 48), 19)
	statusText.TextColor3 = GOLD
	messageText = label(gui, UDim2.fromOffset(500, 26), UDim2.new(0.5, -250, 0.5, 76), 19)
	messageText.TextColor3 = Color3.fromRGB(255, 120, 100)

	buildVignette()
	buildVial()
	staminaBack, staminaFill = thinBar(-58, 250, Color3.fromRGB(205, 205, 200))
	manaBack, manaFill = thinBar(-66, 250, Color3.fromRGB(90, 140, 255))

	-- оружие и снаряжение: маленькая строка над полосками, только если есть что-то кроме оружия
	slotsText = label(gui, UDim2.fromOffset(700, 22), UDim2.new(0.5, -342, 1, -94), 17)
	slotsText.RichText = true

	buildHints()
	-- на телефоне внизу кнопки боя: флакон и полоски переезжают наверх влево, подсказки по клавишам не нужны
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		hints.Visible = false
		vialFrame.AnchorPoint = Vector2.new(0, 0)
		vialFrame.Size = UDim2.fromOffset(240, 22)
		vialFrame.Position = UDim2.fromOffset(44, 58)
		for i, back in { staminaBack, manaBack } do
			back.AnchorPoint = Vector2.new(0, 0)
			back.Size = UDim2.fromOffset(200, 3)
			back.Position = UDim2.fromOffset(44, 86 + (i - 1) * 7)
		end
		slotsText.TextXAlignment = Enum.TextXAlignment.Left
		slotsText.Position = UDim2.fromOffset(40, 100)
	end
end

local function setArrowColor(dir: string, color: Color3, transparency: number)
	if dir == "Center" then
		thrustDot.BackgroundColor3 = color
		thrustDot.BackgroundTransparency = transparency
		return
	end
	for _, part in arrows[dir] do
		part.BackgroundColor3 = color
		part.BackgroundTransparency = transparency
	end
end

-- Ближайший враг, который замахивается на тебя: с какой стороны прилетит его удар.
local function incomingThreat(): Types.Direction?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local best: Types.Direction? = nil
	local bestDistance = THREAT_RANGE
	for _, model in CollectionService:GetTagged(Attr.Combatant) do
		if model ~= character and model:IsA("Model") then
			local state = model:GetAttribute(Attr.State)
			local dir = model:GetAttribute(Attr.Dir)
			local theirRoot = model:FindFirstChild("HumanoidRootPart")
			if (state == "Windup" or state == "Release") and Types.isDirection(dir) and theirRoot and theirRoot:IsA("BasePart") then
				local offset = root.Position - theirRoot.Position
				local flat = Vector3.new(offset.X, 0, offset.Z)
				local look = theirRoot.CFrame.LookVector
				local facing = flat.Magnitude > 1e-3 and Vector3.new(look.X, 0, look.Z).Unit:Dot(flat.Unit) > 0.5
				if facing and flat.Magnitude < bestDistance then
					bestDistance = flat.Magnitude
					best = Types.incomingSide(dir :: Types.Direction)
				end
			end
		end
	end
	return best
end

function Hud.message(text: string)
	messageText.Text = text
	messageUntil = os.clock() + 1.5
end

local function step(dt: number)
	local mode = player:GetAttribute(Attr.Mode)
	local aliveHumanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	-- после смерти прицел и полоски не нужны: экран занимает режим наблюдателя
	gui.Enabled = (mode == "Match" or mode == "TestZone") and aliveHumanoid ~= nil and aliveHumanoid.Health > 0
	if not gui.Enabled then
		local cc = exhaustion
		if cc then
			cc.Brightness, cc.Saturation, cc.Contrast = 0, 0, 0
		end
		return
	end
	local input, snap = CombatInput.display()
	local t = workspace:GetServerTimeNow()

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")

	-- флакон с кровью
	local hpFraction = 1
	if humanoid then
		hpFraction = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
		hpText.Text = tostring(math.ceil(humanoid.Health))
	end
	local function fillSize(fraction: number): UDim2
		return UDim2.new(fraction, -8 * fraction, 1, -8)
	end
	blood.Size = fillSize(hpFraction)
	-- след догоняет кровь с задержкой, а при лечении сразу
	trailFraction = if hpFraction > trailFraction then hpFraction else trailFraction + (hpFraction - trailFraction) * math.clamp(dt * 2.5, 0, 1)
	bloodTrail.Size = fillSize(trailFraction)
	-- мало крови: оправа пульсирует красным
	local danger = hpFraction <= 0.3
	local pulse = if danger then (math.sin(os.clock() * 6) + 1) / 2 else 0
	vialStroke.Color = IRON:Lerp(Color3.fromRGB(170, 20, 20), pulse)

	local exhausted = 0
	if snap then
		-- стамина: видна, пока не полная (и ещё секунду после)
		local staminaFraction = math.clamp(snap.stamina / snap.maxStamina, 0, 1)
		staminaFill.Size = UDim2.fromScale(staminaFraction, 1)
		if staminaFraction < 0.999 then
			staminaFullSince = os.clock()
		end
		local wantShown = if os.clock() - staminaFullSince < 1 then 1 else 0
		staminaShown += (wantShown - staminaShown) * math.clamp(dt * 6, 0, 1)
		staminaBack.BackgroundTransparency = 1 - 0.5 * staminaShown
		staminaFill.BackgroundTransparency = 1 - 0.9 * staminaShown
		exhausted = math.clamp((0.35 - staminaFraction) / 0.35, 0, 1)

		-- мана: только у посохов и легендарки
		local def = WeaponStats.get(snap.weapon)
		local usesMana = ResourcesConfig.Mana.Enabled and (def.spell ~= nil or def.ability ~= nil)
		manaBack.Visible = usesMana
		manaFill.Size = UDim2.fromScale(math.clamp(snap.mana / snap.maxMana, 0, 1), 1)

		-- слоты: показываем, только если есть снаряжение, заклинание или способность
		local function slotLabel(n: number, text: string): string
			return if snap.slot == n then `<font color="#E8C77A">[{n}] {text}</font>` else `[{n}] {text}`
		end
		local parts = {}
		local ability = if def.ability then Spells[def.ability] else nil
		if ability then
			local need = ability.killsRequired or 0
			table.insert(
				parts,
				if snap.charged
					then `<font color="#78E6FF">R {ability.name}: заряжено, бей!</font>`
					elseif snap.lifeKills >= need then `R {ability.name}: готово`
					else `R {ability.name}: убийств {snap.lifeKills}/{need}`
			)
		end
		local spell = if def.spell then Spells[def.spell] else nil
		if spell then
			local cooldown = snap.spellReadyAt - t
			table.insert(parts, if cooldown > 0 then `ПКМ {spell.name} {string.format("%.1f", cooldown)}` else `ПКМ {spell.name}`)
		end
		local ranged = GearConfig[snap.ranged]
		local sap = GearConfig[snap.sap]
		if ranged or (sap and (sap.kind == "Knives" or sap.kind == "Medkit")) then
			table.insert(parts, 1, slotLabel(1, def.name))
		end
		if ranged then
			local ammo = if ranged.kind == "Crossbow" then snap.ammo + (if snap.loaded then 1 else 0) else snap.ammo
			table.insert(parts, slotLabel(2, `{ranged.name} {ammo}`))
		end
		if sap then
			if sap.kind == "Knives" then
				table.insert(parts, slotLabel(3, `{sap.name} {snap.sapCount}`))
			elseif sap.kind == "Medkit" then
				table.insert(parts, slotLabel(3, if snap.sapCount > 0 then sap.name else `{sap.name} (пусто)`))
			elseif sap.kind == "Charm" then
				table.insert(parts, `{sap.name}: {snap.sapCount}`)
			elseif sap.kind == "Shield" then
				local note = if def.twoHanded then " (нужно одноручное)" else ""
				table.insert(parts, if sap.reflectCharges then `{sap.name}{note}, отражений {snap.reflect}` else `{sap.name}{note}`)
			end
		end
		slotsText.Text = table.concat(parts, "    ")
	end

	-- в глазах темнеет от усталости, края краснеют от потери крови
	local bleeding = if danger then 0.35 + 0.15 * pulse else 0
	local strength = math.max(exhausted * 0.8, bleeding)
	local edgeColor = if exhausted * 0.8 >= bleeding then Color3.new(0, 0, 0) else Color3.fromRGB(90, 0, 0)
	for _, f in vignette do
		f.BackgroundTransparency = 1 - strength
		f.BackgroundColor3 = edgeColor
	end
	local cc = exhaustion
	if cc then
		cc.Brightness = -0.15 * exhausted
		cc.Saturation = -0.55 * exhausted
		cc.Contrast = 0.08 * exhausted
	end

	-- подсказки: первые HINT_TIME секунд после появления, потом плавно гаснут
	if character ~= lastCharacter then
		lastCharacter = character
		spawnedAt = os.clock()
	end
	local age = os.clock() - spawnedAt
	local hintAlpha = math.clamp((HINT_TIME - age) / 1.5, 0, 1)
	hints.Visible = hintAlpha > 0 and not (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
	for _, line in hintLabels do
		line.TextTransparency = 1 - 0.9 * hintAlpha
		line.TextStrokeTransparency = 1 - 0.6 * hintAlpha
	end

	-- индикатор направления
	local shownDir: string = CombatInput.inputDir
	local color = COLORS.active
	local status = ""
	if input and snap then
		if input.state == "Windup" or input.state == "Release" then
			shownDir = input.dir
			local fraction = if input.dur > 0 then (t - input.t0) / input.dur else 1
			color = if input.state == "Windup" and fraction <= CombatConfig.ChangeWindowFraction then COLORS.windup else COLORS.locked
		elseif snap.state == "Block" then
			shownDir = snap.dir
			color = if t <= snap.perfectUntil then COLORS.perfect else COLORS.block
		end
		if snap.riposteUntil > t then
			status = "РИПОСТ! Жми ЛКМ"
		elseif snap.state == "Stagger" then
			status = if snap.reason == "Parry"
				then "Тебя отпарировали"
				elseif snap.reason == "Chamber" then "Удар перехвачен"
				elseif snap.reason == "Bounce" then "Отскок"
				elseif snap.reason == "Kick" then "Тебя пнули"
				else "Прерван"
		elseif snap.state == "Stun" then
			status = "Блок пробит"
		elseif snap.state == "Knockdown" then
			status = "Сбит с ног"
		elseif snap.state == "Draw" then
			local ranged = GearConfig[snap.ranged]
			local fraction = math.clamp((t - snap.t0) / ((ranged and ranged.drawTime) or 1), 0, 1)
			status = `Натяжение {math.floor(fraction * 100)}%`
		elseif snap.state == "Reload" then
			status = "Перезарядка..."
		elseif snap.state == "Cast" then
			status = "Лечение..."
		elseif snap.perfectCooldownUntil > t then
			status = string.format("Парирование через %.1f", snap.perfectCooldownUntil - t)
		end
	end
	for _, dir in { "Top", "Right", "Left", "Center" } do
		if dir == shownDir then
			setArrowColor(dir, color, 0)
		else
			setArrowColor(dir, COLORS.inactive, 0.75)
		end
	end
	if snap and snap.riposteUntil > t then
		setArrowColor("Center", COLORS.riposte, 0)
	end
	statusText.Text = status

	-- удар врага
	local threat = incomingThreat()
	local blockOk = threat ~= nil and snap ~= nil and snap.state == "Block" and snap.dir == threat
	for dir, parts in threatArrows do
		for _, part in parts do
			part.Visible = dir == threat
			part.BackgroundColor3 = if blockOk then THREAT_OK_COLOR else THREAT_COLOR
		end
	end

	if os.clock() > messageUntil then
		messageText.Text = ""
	end
	-- курсор виден только когда мышь свободна (открыта панель с кнопками)
	UserInputService.MouseIconEnabled = UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter
end

function Hud.start()
	build()
	-- затемнение и обесцвечивание при усталости (эффект только у этого игрока)
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "BC_Exhaustion"
	cc.Parent = workspace.CurrentCamera
	exhaustion = cc
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		if workspace.CurrentCamera then
			cc.Parent = workspace.CurrentCamera
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return Hud
