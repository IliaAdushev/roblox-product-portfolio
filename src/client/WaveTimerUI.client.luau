-- Таймер волны мобов сверху экрана: "Новые мобы через 3:12".
-- Время следующей волны сервер кладёт в атрибут ReplicatedStorage.NextMobWave (скрипт MobWaves).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UiTheme = require(ReplicatedStorage:WaitForChild("UiTheme"))

local player = Players.LocalPlayer
local C = UiTheme.Colors

local gui = Instance.new("ScreenGui")
gui.Name = "WaveTimerGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 4
gui.Parent = player:WaitForChild("PlayerGui")

local plate = Instance.new("TextLabel")
plate.AnchorPoint = Vector2.new(0.5, 0)
plate.Position = UDim2.new(0.5, 0, 0, 8)
plate.Size = UDim2.fromOffset(230, 30)
plate.BackgroundColor3 = C.WoodDark
plate.Font = UiTheme.TitleFont
plate.TextSize = 16
plate.TextColor3 = C.Cream
plate.Text = ""
plate:SetAttribute("NoTheme", true)
plate.Parent = gui
Instance.new("UICorner", plate).CornerRadius = UDim.new(0, 10)
local stroke = Instance.new("UIStroke")
stroke.Color = C.Brass
stroke.Thickness = 2
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
stroke.Parent = plate

local flashUntil = 0
ReplicatedStorage:GetAttributeChangedSignal("NextMobWave"):Connect(function()
	-- Новая волна пришла (не считая первого значения при заходе).
	if os.clock() > 5 then
		flashUntil = os.clock() + 4
		plate.BackgroundColor3 = C.Go
		TweenService:Create(plate, TweenInfo.new(4), { BackgroundColor3 = C.WoodDark }):Play()
	end
end)

while true do
	local nextWave = ReplicatedStorage:GetAttribute("NextMobWave")
	if os.clock() < flashUntil then
		plate.Text = "Новые мобы появились!"
		plate.TextColor3 = C.Cream
	elseif nextWave then
		local left = math.max(0, math.floor(nextWave - Workspace:GetServerTimeNow()))
		plate.Text = string.format("Новые мобы через %d:%02d", left // 60, left % 60)
		plate.TextColor3 = left <= 30 and C.Brass or C.Cream
	else
		plate.Text = ""
	end
	plate.Visible = plate.Text ~= ""
	task.wait(0.5)
end
