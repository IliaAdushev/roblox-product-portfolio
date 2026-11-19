-- Управление с телефона (сенсорный экран без клавиатуры).
-- В забеге стандартный джойстик Roblox прячем: бег вперёд всегда сам (автобег),
-- слева кнопки ◀ ▶ (держать = стрейф), справа JUMP (в воздухе = двойной прыжок или прыжок от стены),
-- DASH и BOOST, если куплены. В лобби обычное управление Roblox.
-- Проверить на ПК: атрибут игрока TR_DevTouch = true (ставит DevHook "touch").

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
local Abilities = require(script.Parent.Abilities)
local WallRun = require(script.Parent.WallRun)
local Moves = require(script.Parent.Moves)

local TouchControls = {}

local player = Players.LocalPlayer
local C = Ui.Colors

local root: Frame
local dashButton: TextButton
local boostButton: TextButton
local surgeButton: TextButton

local function isTouch(): boolean
	return (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
		or player:GetAttribute("TR_DevTouch") == true
end

local function roundButton(text: string, size: number, pos: UDim2, color: Color3): TextButton
	local b = Ui.new("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.25,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = Color3.fromRGB(25, 25, 30),
		Text = text,
		AutoButtonColor = true,
		Parent = root,
	})
	Ui.corner(b, size / 2)
	Ui.stroke(b, 3)
	Ui.new("UIPadding", {
		PaddingTop = UDim.new(0.28, 0),
		PaddingBottom = UDim.new(0.28, 0),
		PaddingLeft = UDim.new(0.12, 0),
		PaddingRight = UDim.new(0.12, 0),
		Parent = b,
	})
	return b
end

-- кнопка, которую держат: пока палец на ней, value включено
local function holdButton(b: TextButton, onDown: () -> (), onUp: () -> ())
	b.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			onDown()
		end
	end)
	b.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			onUp()
		end
	end)
end

local function jump()
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if not h or not State.running() then
		return
	end
	if WallRun.isActive() then
		WallRun.jumpOff()
	elseif h.FloorMaterial ~= Enum.Material.Air then
		h.Jump = true
	else
		Abilities.doubleJump()
	end
end

local function build()
	root = Ui.screen({
		Name = "TR_Touch",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 4,
		Parent = player:WaitForChild("PlayerGui"),
	})
	root.Visible = false
	local left = roundButton("◀", 130, UDim2.new(0, 110, 1, -120), C.Text)
	local right = roundButton("▶", 130, UDim2.new(0, 260, 1, -120), C.Text)
	holdButton(left, function()
		State.touchStrafe = -1
	end, function()
		if State.touchStrafe == -1 then
			State.touchStrafe = 0
		end
	end)
	holdButton(right, function()
		State.touchStrafe = 1
	end, function()
		if State.touchStrafe == 1 then
			State.touchStrafe = 0
		end
	end)
	local jumpButton = roundButton("JUMP", 160, UDim2.new(1, -130, 1, -130), C.Gold)
	holdButton(jumpButton, jump, function() end)
	dashButton =
		roundButton("DASH", 105, UDim2.new(1, -300, 1, -110), Color3.fromRGB(110, 200, 255))
	holdButton(dashButton, Abilities.dash, function() end)
	boostButton = roundButton("BOOST", 105, UDim2.new(1, -150, 1, -300), C.Green)
	holdButton(boostButton, Abilities.boost, function() end)
	-- скольжение, удар, рывок после портала
	local slideButton = roundButton("SLIDE", 110, UDim2.new(1, -300, 1, -240), Color3.fromRGB(200, 160, 255))
	holdButton(slideButton, Moves.slide, function() end)
	local punchButton = roundButton("PUNCH", 110, UDim2.new(1, -300, 1, -370), Color3.fromRGB(255, 150, 110))
	holdButton(punchButton, Moves.punch, function() end)
	surgeButton = roundButton("SURGE", 120, UDim2.new(0.5, 0, 1, -110), Color3.fromRGB(120, 230, 255))
	holdButton(surgeButton, Moves.surge, function() end)
end

local lastShown: boolean? = nil

local function refresh()
	local touch = isTouch()
	State.touchMode = touch
	local show = touch and State.onTrack()
	root.Visible = show
	if show ~= lastShown then
		lastShown = show
		-- стандартный джойстик и кнопку прыжка Roblox прячем только в забеге
		if touch then
			GuiService.TouchControlsEnabled = not show
		end
		if not show then
			State.touchStrafe = 0
		end
	end
	if show then
		dashButton.Visible = (player:GetAttribute("TR_S_Dash") or 0) > 0
		boostButton.Visible = (player:GetAttribute("TR_S_Boost") or 0) > 0
		local n = player:GetAttribute("TR_Surge") or 0
		surgeButton.Visible = n > 0
		surgeButton.Text = if n > 1 then "SURGE x" .. n else "SURGE"
	end
end

function TouchControls.start()
	build()
	RunService.RenderStepped:Connect(refresh)
end

return TouchControls
