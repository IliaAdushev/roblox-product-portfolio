-- Способности из магазина в забеге:
--   Double Jump  пробел в воздухе (один раз до следующего приземления)
--   Dash         Q или Shift: рывок туда, куда идёшь (W/A/D, автобег); стоишь = куда смотришь.
--                Перезарядка Config.Shop.DashCooldown
--   Boost        F: +скорость, один за забег (тратит предмет)
-- Двигает персонажа клиент, сервер (ремоут Ability) проверяет покупку и пишет трюк в комбо.
-- Внизу слева подсказки: какие клавиши есть и готов ли рывок.
-- Перед дырой для рывка (плитка с атрибутом DashP, Config.DashGap) по центру мигает
-- «JUMP + DASH», а в воздухе над дырой «DASH NOW!».

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Ui = require(script.Parent.Parent.Ui)
local WallRun = require(script.Parent.WallRun)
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
	return State.running() and not State.stunned() and not WallRun.isActive()
end

local function doubleJump()
	local h, root = parts()
	if not h or not root or djUsed or owns("DoubleJump") < 1 or not canAct() then
		return
	end
	if h.FloorMaterial ~= Enum.Material.Air then
		return -- на земле это обычный прыжок
	end
	if os.clock() - WallRun.lastJumpOff < 0.25 then
		return -- этот пробел был прыжком от стены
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
	if os.clock() < dashUntil and State.running() and not WallRun.isActive() then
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
	local pp = State.progress()
	local dp, len = dashGapAhead(pp)
	if not dp then
		gapLabel.Visible = false
		return
	end
	local d = dp - pp
	local air = h.FloorMaterial == Enum.Material.Air
	local over = d < 0.5 and d > -len
	local blink = math.floor(os.clock() * 6) % 2 == 0
	if over and air and os.clock() >= dashReady then
		gapLabel.Text = "DASH NOW!"
		gapLabel.Visible = true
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
local dashLabel: TextLabel
local djLabel: TextLabel
local boostLabel: TextLabel

local function hint(order: number): TextLabel
	local l = Ui.label({
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = order,
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = hints,
	})
	Ui.stroke(l, 2)
	return l
end

local function refreshHints()
	local running = State.onTrack()
	hints.Visible = running and not State.touchMode -- на телефоне свои кнопки

	if not running then
		return
	end
	djLabel.Visible = owns("DoubleJump") > 0
	djLabel.Text = "Space ×2  Double Jump"
	dashLabel.Visible = owns("Dash") > 0
	local left = dashReady - os.clock()
	dashLabel.Text = if left > 0 then string.format("Q  Dash  %.1f", left) else "Q  Dash  ready"
	dashLabel.TextColor3 = if left > 0 then Ui.Colors.Dim else Ui.Colors.Green
	local n = owns("Boost")
	boostLabel.Visible = n > 0 and not boostUsed
	boostLabel.Text = string.format("F  Speed Boost  (%d)", n)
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
		Position = UDim2.new(0, 24, 1, -120),
		Size = UDim2.fromOffset(280, 90),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Ui.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 4),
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
	djLabel = hint(1)
	dashLabel = hint(2)
	boostLabel = hint(3)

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
