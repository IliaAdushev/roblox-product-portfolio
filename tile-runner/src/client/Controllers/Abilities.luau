-- Способности из магазина в забеге:
--   Double Jump  пробел в воздухе (один раз до следующего приземления)
--   Dash         Q или Shift: рывок вперёд, перезарядка Config.Shop.DashCooldown
--   Boost        F: +скорость, один за забег (тратит предмет)
-- Двигает персонажа клиент, сервер (ремоут Ability) проверяет покупку и пишет трюк в комбо.
-- Внизу слева подсказки: какие клавиши есть и готов ли рывок.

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

-- во время рывка держим скорость вперёд (и не падаем)
local function step()
	local h, root = parts()
	if not h or not root then
		return
	end
	if h.FloorMaterial ~= Enum.Material.Air or WallRun.isActive() then
		djUsed = false
	end
	if os.clock() < dashUntil and State.running() and not WallRun.isActive() then
		local v = root.AssemblyLinearVelocity
		local side = Vector3.new(v.X, 0, 0) * 0.5
		root.AssemblyLinearVelocity = FORWARD * (h.WalkSpeed + SH.DashSpeed) + side
	end
end

---------------------------------------------------------------- подсказки

local hints: Frame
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
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		if State.get() == "countdown" then
			boostUsed = false
			djUsed = false
			dashReady = 0
			dashUntil = 0
		end
	end)
end

-- для тестов через MCP (DevHook не может нажимать клавиши)
Abilities.doubleJump = doubleJump
Abilities.dash = dash
Abilities.boost = boost

return Abilities
