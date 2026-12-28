-- Ненавязчивые подсказки новичку (автор 2026-11-15: "не весь экран в подсказках").
-- Одна строка внизу по центру, только если игрок сам не догадался:
--   стоит на месте 3 секунды с захода > "как двигаться"; пропадает, как только поехал.
-- Опытный игрок едет сразу и подсказки не видит вообще.

local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Lang = require(Shared.Lang)
local UiKit = require(script.Parent.Parent.Ui.UiKit)

local Hints = {}

local Hole
local WAIT_BEFORE = 3 -- секунд стоять на месте, прежде чем подсказать

local function pill(text: string): TextLabel
	local l = UiKit.label(UiKit.screen(), text, 24)
	-- под дырой, выше счётчиков внизу экрана
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, 0.64)
	l.Size = UDim2.fromOffset(0, 40)
	l.AutomaticSize = Enum.AutomaticSize.X
	l.BackgroundColor3 = Color3.fromRGB(28, 22, 50)
	l.BackgroundTransparency = 0.25
	UiKit.corner(l, 20)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 18)
	pad.PaddingRight = UDim.new(0, 18)
	pad.Parent = l
	return l
end

local function fadeOut(l: TextLabel)
	local stroke = l:FindFirstChildOfClass("UIStroke")
	TweenService:Create(l, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
	if stroke then
		TweenService:Create(stroke, TweenInfo.new(0.4), { Transparency = 1 }):Play()
	end
	task.delay(0.4, function()
		l:Destroy()
	end)
end

function Hints.init(_, controllers)
	Hole = controllers.HoleController
end

function Hints.start()
	-- ждём, пока уйдёт экран загрузки
	local gui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	repeat
		task.wait(0.5)
	until not gui:FindFirstChild("Loading")

	local still = 0
	while not Hole.moving do
		task.wait(0.25)
		still += 0.25
		if still >= WAIT_BEFORE then
			break
		end
	end
	if Hole.moving then
		return
	end
	local text = if UiKit.isTouch() then "Hold your finger where you want to go" else "Hold the mouse where you want to go, or use WASD"
	local l = pill(Lang.t(text))
	repeat
		task.wait(0.1)
	until Hole.moving
	task.wait(0.6)
	fadeOut(l)
end

return Hints
