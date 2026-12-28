--!strict
-- Выбыл (OutService): плашка "ждём группу" и наблюдение за друзьями.
-- A/D или стрелки: переключить, за кем смотреть. Имя машины друга кладём в атрибут игрока
-- OR_Spectate (только на этом клиенте), Driving по нему ставит камеру.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "OutHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local panel = Instance.new("Frame")
-- над панелью инструментов, чтобы не закрывать кнопку "В лобби" и машину друга
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.new(0.5, 0, 1, -150)
panel.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
panel.BackgroundTransparency = 0.25
panel.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = panel
local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MaxSize = Vector2.new(560, 104)
sizeLimit.Parent = panel
panel.Size = UDim2.new(0.9, 0, 0, 104)

local function text(y: number, h: number, size: number, bold: boolean): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromOffset(16, y)
	l.Size = UDim2.new(1, -32, 0, h)
	l.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	l.TextSize = size
	l.TextColor3 = Color3.fromRGB(240, 240, 235)
	l.TextWrapped = true
	l.Parent = panel
	return l
end
local title = text(10, 30, 22, true)
local info = text(42, 22, 15, false)
local watching = text(68, 24, 15, true)
watching.TextColor3 = Color3.fromRGB(255, 200, 80)

local index = 1

-- стрелки для телефона (и мыши): другой друг
local function arrow(textValue: string, x: number): TextButton
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.fromScale(x, 0.5)
	b.Size = UDim2.fromOffset(40, 40)
	b.BackgroundColor3 = Color3.fromRGB(60, 62, 70)
	b.TextColor3 = Color3.fromRGB(240, 240, 235)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 20
	b.Text = textValue
	b.Parent = panel
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = b
	return b
end
local leftBtn = arrow("◀", 0.04)
local rightBtn = arrow("▶", 0.96)

local function friends(): { Player }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p ~= player and not p:GetAttribute("OR_Out") and typeof(p:GetAttribute("CarName")) == "string" then
			table.insert(list, p)
		end
	end
	return list
end

local function refresh()
	local reason = player:GetAttribute("OR_Out")
	if typeof(reason) ~= "string" then
		gui.Enabled = false
		player:SetAttribute("OR_Spectate", nil)
		return
	end
	gui.Enabled = true
	title.Text = "Ты выбыл: " .. reason
	local list = friends()
	if #list == 0 then
		info.Text = "Все выбыли: экспедиция провалена"
		watching.Text = ""
		player:SetAttribute("OR_Spectate", nil)
		return
	end
	info.Text = "Вернёшься, когда кто-то из группы доедет до следующего лагеря"
	index = ((index - 1) % #list) + 1
	local target = list[index]
	watching.Text = "Смотришь за: " .. target.DisplayName .. (if #list > 1 then "   (A / D: другой)" else "")
	player:SetAttribute("OR_Spectate", target:GetAttribute("CarName"))
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not gui.Enabled then
		return
	end
	local k = input.KeyCode
	if k == Enum.KeyCode.A or k == Enum.KeyCode.Left or k == Enum.KeyCode.ButtonL1 then
		index -= 1
		refresh()
	elseif k == Enum.KeyCode.D or k == Enum.KeyCode.Right or k == Enum.KeyCode.ButtonR1 then
		index += 1
		refresh()
	end
end)

leftBtn.Activated:Connect(function()
	index -= 1
	refresh()
end)
rightBtn.Activated:Connect(function()
	index += 1
	refresh()
end)

player:GetAttributeChangedSignal("OR_Out"):Connect(refresh)
Players.PlayerAdded:Connect(refresh)
Players.PlayerRemoving:Connect(function()
	task.defer(refresh)
end)
-- друзья тоже выбывают и возвращаются
task.spawn(function()
	while true do
		task.wait(1)
		if gui.Enabled then
			refresh()
		end
	end
end)
refresh()
