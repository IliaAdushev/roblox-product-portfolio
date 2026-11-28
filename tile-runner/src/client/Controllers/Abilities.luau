-- Способности из магазина в забеге:
--   Double Jump  пробел в воздухе (один раз до следующего приземления)
--   Dash         Q или Shift: рывок туда, куда идёшь (W/A/D, автобег); стоишь = куда смотришь.
--                Перезарядка Config.Shop.DashCooldown
--   Boost        F: +скорость, один за забег (тратит предмет)
-- Двигает персонажа клиент, сервер (ремоут Ability) проверяет покупку и пишет трюк в комбо.
-- Внизу слева значки способностей: клавиша, слово и полоска перезарядки (вспыхивают, когда готовы).
-- Перед дырой для рывка (плитка с атрибутом DashP, Config.DashGap) жёлтые шевроны на плитке;
-- с настройкой «Text hints» по центру ещё мигает «JUMP + DASH», а над дырой «DASH NOW!».

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Fx = require(script.Parent.Parent.Fx)
local Ui = require(script.Parent.Parent.Ui)
local WallRun = require(script.Parent.WallRun)
local JumpAssist = require(script.Parent.JumpAssist)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local Abilities = {}

local player = Players.LocalPlayer
local SH = Config.Shop
local FORWARD = Vector3.new(0, 0, -1)

local djUsed = false
local dashUntil = 0
local dashDir = FORWARD
local dashReady = 0
local boostUsed = false

local function owns(id: string): number
	return player:GetAttribute("TR_S_" .. id) or 0
end

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function canAct(): boolean
	return State.canMove() and not State.stunned() and not WallRun.isActive()
end

local function doubleJump()
	local h, root = parts()
	if not h or not root or not canAct() then
		return
	end
	if h.FloorMaterial ~= Enum.Material.Air then
		return -- на земле это обычный прыжок
	end
	if os.clock() - WallRun.lastJumpOff < 0.25 then
		return -- этот пробел был прыжком от стены
	end
	-- нажал чуть позже края или чуть раньше касания: это обычный прыжок, двойной не тратится
	if JumpAssist.tryAir() then
		return
	end
	if djUsed or owns("DoubleJump") < 1 then
		return
	end
	djUsed = true
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, SH.DoubleJumpPower, v.Z)
	Net.event("Ability"):FireServer("DoubleJump")
end

local function dash()
	if owns("Dash") < 1 or not canAct() or os.clock() < dashReady then
		return
	end
	dashUntil = os.clock() + SH.DashTime
	State.dashUntil = dashUntil
	-- направление: куда сейчас идёт персонаж (по ровной земле), иначе куда смотрит камера
	local h = parts()
	local move = if h then h.MoveDirection * Vector3.new(1, 0, 1) else Vector3.zero
	if move.Magnitude < 0.2 then
		move = workspace.CurrentCamera.CFrame.LookVector * Vector3.new(1, 0, 1)
	end
	dashDir = if move.Magnitude > 0.01 then move.Unit else FORWARD
	dashReady = os.clock() + SH.DashCooldown
	Fx.kick(10, 1)
	Sfx.play("Whoosh", { pitch = 1.25 })
	Net.event("Ability"):FireServer("Dash")
end

local function boost()
	if boostUsed or owns("Boost") < 1 or not canAct() then
		return
	end
	boostUsed = true
	Net.event("Ability"):FireServer("Boost")
end

-- во время рывка держим скорость по направлению рывка (и не падаем)
local function step()
	local h, root = parts()
	if not h or not root then
		return
	end
	if h.FloorMaterial ~= Enum.Material.Air or WallRun.isActive() then
		djUsed = false
	end
	if os.clock() < dashUntil and State.canMove() and not WallRun.isActive() then
		-- рывок по направлению движения; можно чуть подруливать (A/D), пока летишь
		local move = h.MoveDirection * Vector3.new(1, 0, 1)
		if move.Magnitude > 0.2 then
			dashDir = dashDir:Lerp(move.Unit, 0.08).Unit
		end
		root.AssemblyLinearVelocity = dashDir * (h.WalkSpeed + SH.DashSpeed)
	end
end

---------------------------------------------------------------- подсказки

local hints: Frame
local gapLabel: TextLabel
local dashedOver: number? = nil -- над какой дырой (DashP) уже сделали рывок (автопилот)

-- ближайшая впереди дыра для рывка: где начинается и какой длины
local function dashGapAhead(pp: number): (number?, number)
	local track = State.track()
	if not track then
		return nil, 0
	end
	local best, len = nil, 0
	for _, t in track:GetChildren() do
		local dp = t:GetAttribute("DashP")
		if dp and dp + (t:GetAttribute("DashLen") or 0) > pp and (not best or dp < best) then
			best, len = dp, t:GetAttribute("DashLen") or 0
		end
	end
	return best, len
end

local function gapStep()
	local h, root = parts()
	if not h or not root or not State.running() or owns("Dash") < 1 then
		gapLabel.Visible = false
		return
	end
	if not State.hints() and player:GetAttribute("TR_DevAuto") ~= true then
		gapLabel.Visible = false -- без настройки: жёлтые шевроны на краю плитки
		return
	end
	local pp = State.progress()
	local dp, len = dashGapAhead(pp)
	if not dp then
		gapLabel.Visible = false
		return
	end
	local d = dp - pp
	local air = h.FloorMaterial == Enum.Material.Air
	local over = d < 0.5 and d > -len
	local blink = math.floor(os.clock() * 6) % 2 == 0 and State.hints()
	if over and air and os.clock() >= dashReady then
		gapLabel.Text = "DASH NOW!"
		gapLabel.Visible = State.hints()
	elseif d > 0 and d < 55 then
		gapLabel.Text = if State.touchMode then "JUMP + DASH »" else "JUMP + DASH (Q) »"
		gapLabel.Visible = blink
	else
		gapLabel.Visible = false
	end
	-- автопилот для тестов: рывок, как только пролетел край
	if player:GetAttribute("TR_DevAuto") == true and over and air and dashedOver ~= dp and d < -0.5 then
		dashedOver = dp
		dash()
	end
end
-- значки способностей внизу слева (28.11: вместо надписей «Q Dash ready»): клавиша крупно,
-- под ней слово, снизу полоска перезарядки. Когда способность готова (или прибавился Surge),
-- значок один раз вспыхивает. Surge (R) тоже здесь, со счётчиком
type Chip = { frame: Frame, bar: Frame, badge: TextLabel, stroke: UIStroke, scale: UIScale, ready: boolean }
local chips: { [string]: Chip } = {}
local lastSurge = 0

local function chip(id: string, order: number, key: string, word: string, color: Color3): Chip
	local f = Ui.new("Frame", {
		Name = id,
		LayoutOrder = order,
		Size = UDim2.fromOffset(58, 58),
		BackgroundColor3 = Color3.fromRGB(18, 22, 30),
		BackgroundTransparency = 0.35,
		Visible = false,
		Parent = hints,
	})
	Ui.corner(f, 10)
	local stroke = Ui.new("UIStroke", { Color = color, Thickness = 1.5, Transparency = 0.5, Parent = f })
	local scale = Ui.new("UIScale", { Parent = f })
	local k = Ui.label({
		Position = UDim2.fromOffset(0, 4),
		Size = UDim2.new(1, 0, 0, 30),
		Text = key,
		TextColor3 = color,
		Parent = f,
	})
	Ui.stroke(k, 2)
	Ui.label({
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 13),
		Font = Enum.Font.GothamBold,
		Text = word,
		TextColor3 = Ui.Colors.Text,
		Parent = f,
	})
	local track = Ui.new("Frame", {
		Position = UDim2.new(0, 8, 1, -8),
		Size = UDim2.new(1, -16, 0, 4),
		BackgroundColor3 = Color3.fromRGB(60, 64, 76),
		Parent = f,
	})
	Ui.corner(track, 2)
	local bar = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, Parent = track })
	Ui.corner(bar, 2)
	local badge = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 1),
		Size = UDim2.fromOffset(26, 14),
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = f,
	})
	Ui.stroke(badge, 1.5)
	local c = { frame = f, bar = bar, badge = badge, stroke = stroke, scale = scale, ready = true }
	chips[id] = c
	return c
end

local TweenService = game:GetService("TweenService")
local function flash(c: Chip)
	c.stroke.Thickness = 4
	c.stroke.Transparency = 0
	c.scale.Scale = 1.25
	local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(c.stroke, info, { Thickness = 1.5, Transparency = 0.5 }):Play()
	TweenService:Create(c.scale, info, { Scale = 1 }):Play()
end

local function setChip(c: Chip, show: boolean, fill: number, badge: string?)
	c.frame.Visible = show
	if not show then
		return
	end
	c.bar.Size = UDim2.fromScale(math.clamp(fill, 0, 1), 1)
	local ready = fill >= 1
	c.frame.BackgroundTransparency = if ready then 0.35 else 0.6
	if ready and not c.ready then
		flash(c)
	end
	c.ready = ready
	c.badge.Text = badge or ""
end

local function refreshHints()
	local running = State.onTrack()
	hints.Visible = running and not State.touchMode -- на телефоне свои кнопки

	if not running then
		return
	end
	setChip(chips.DoubleJump, owns("DoubleJump") > 0, if djUsed then 0 else 1)
	local left = dashReady - os.clock()
	setChip(chips.Dash, owns("Dash") > 0, 1 - math.max(0, left) / SH.DashCooldown)
	local n = owns("Boost")
	setChip(chips.Boost, n > 0 and not boostUsed, 1, if n > 1 then "×" .. n else nil)
	local surges = player:GetAttribute("TR_Surge") or 0
	setChip(chips.Surge, surges > 0, 1, if surges > 1 then "×" .. surges else nil)
	if surges > lastSurge and surges > 0 then
		flash(chips.Surge) -- прибавился рывок после портала
	end
	lastSurge = surges
end

function Abilities.start()
	local gui = Ui.screen({
		Name = "TR_Abilities",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		Parent = player:WaitForChild("PlayerGui"),
	})
	hints = Ui.new("Frame", {
		Name = "Hints",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -24),
		Size = UDim2.fromOffset(280, 64),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Ui.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 8),
		Parent = hints,
	})
	gapLabel = Ui.label({
		Name = "DashGap",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.33),
		Size = UDim2.fromOffset(560, 54),
		Text = "",
		TextColor3 = Color3.fromRGB(80, 220, 255),
		Visible = false,
		Parent = gui,
	})
	Ui.stroke(gapLabel, 3)
	chip("Dash", 1, "Q", "DASH", Color3.fromRGB(90, 220, 255))
	chip("Surge", 2, "R", "SURGE", Color3.fromRGB(120, 235, 255))
	chip("DoubleJump", 3, "2×", "JUMP", Color3.fromRGB(110, 200, 255))
	chip("Boost", 4, "F", "BOOST", Color3.fromRGB(255, 160, 80))

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.Space or k == Enum.KeyCode.ButtonA then
			doubleJump()
		elseif k == Enum.KeyCode.Q or k == Enum.KeyCode.LeftShift or k == Enum.KeyCode.ButtonX then
			dash()
		elseif k == Enum.KeyCode.F or k == Enum.KeyCode.ButtonY then
			boost()
		end
	end)
	RunService.PreSimulation:Connect(step)
	RunService.RenderStepped:Connect(refreshHints)
	RunService.RenderStepped:Connect(gapStep)
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		if State.get() == "countdown" then
			boostUsed = false
			djUsed = false
			dashReady = 0
			dashUntil = 0
			State.dashUntil = 0
		end
	end)
end

-- для тестов через MCP (DevHook не может нажимать клавиши)
Abilities.doubleJump = doubleJump
Abilities.dash = dash
Abilities.boost = boost

return Abilities
