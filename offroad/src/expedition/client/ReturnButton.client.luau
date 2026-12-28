--!strict
-- Кнопка "В лобби" (сверху справа). Нужно нажать два раза, чтобы не уйти случайно.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "ReturnButton"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local button = Instance.new("TextButton")
button.AnchorPoint = Vector2.new(1, 0)
button.Position = UDim2.new(1, -16, 0, 60)
button.Size = UDim2.fromOffset(120, 34)
button.BackgroundColor3 = Color3.fromRGB(28, 30, 34)
button.BackgroundTransparency = 0.25
button.TextColor3 = Color3.fromRGB(245, 240, 228)
button.Font = Enum.Font.GothamBold
button.TextSize = 15
button.Text = "⌂ В лобби"
button.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = button

local armedUntil = 0
button.Activated:Connect(function()
	if os.clock() < armedUntil then
		armedUntil = 0
		button.Text = "⌂ В лобби"
		Net.event("ReturnToLobby"):FireServer()
	else
		armedUntil = os.clock() + 3
		button.Text = "Точно? Ещё раз"
		task.delay(3, function()
			if os.clock() >= armedUntil then
				button.Text = "⌂ В лобби"
			end
		end)
	end
end)
