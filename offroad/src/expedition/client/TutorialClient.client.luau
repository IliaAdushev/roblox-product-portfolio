--!strict
-- Подсказки первого заезда по шагам (только если ShowTutorial): газ и камера, пониженная на
-- подъёме, трос у первого препятствия, доски у моста. Шаг сменяется, когда игрок сделал дело
-- (или прошло время). Доехал до первого лагеря = обучение пройдено.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local player = Players.LocalPlayer
local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local gui = Instance.new("ScreenGui")
gui.Name = "TutorialHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local box = Instance.new("TextLabel")
box.AnchorPoint = Vector2.new(0.5, 0)
box.Position = UDim2.new(0.5, 0, 0, 96)
box.Size = UDim2.fromOffset(520, 64)
box.BackgroundColor3 = Color3.fromRGB(30, 60, 90)
box.BackgroundTransparency = 0.15
box.TextColor3 = Color3.fromRGB(245, 245, 240)
box.Font = Enum.Font.GothamBold
box.TextSize = 18
box.TextWrapped = true
box.Visible = false
box.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = box
local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 12)
pad.PaddingRight = UDim.new(0, 12)
pad.Parent = box

local function show(text: string?)
	box.Visible = text ~= nil
	box.Text = text or ""
end

local function myCar(): Model?
	local name = player:GetAttribute("CarName")
	local v = workspace:FindFirstChild("Vehicles")
	local car = v and typeof(name) == "string" and v:FindFirstChild(name)
	return if car and car:IsA("Model") then car else nil
end

local function near(modelName: string, dist: number, pos: Vector3): boolean
	local map = workspace:FindFirstChild("Map")
	local static = map and map:FindFirstChild("Static")
	local m = static and static:FindFirstChild(modelName)
	if m and m:IsA("Model") then
		return (m:GetPivot().Position - pos).Magnitude < dist
	end
	return false
end

while player:GetAttribute("ShowTutorial") == nil do
	task.wait(0.5)
end
if player:GetAttribute("ShowTutorial") ~= true then
	return
end

local steps = {
	{
		text = if touch then "Газ и тормоз справа, руль слева. Камеру крути пальцем по экрану" else "W газ, S тормоз (держи S стоя = назад), A/D руль. Мышь крутит камеру",
		done = function(car: Model, t: number): boolean
			return t > 4 and (car.PrimaryPart :: BasePart).AssemblyLinearVelocity.Magnitude > 10
		end,
	},
	{
		text = if touch then "Круто вверх или вязко? Кнопка H/L: пониженная передача, тянет сильнее" else "Круто вверх или вязко? Q: пониженная передача, тянет сильнее. B: блокировка",
		done = function(_car: Model, t: number): boolean
			return t > 9
		end,
	},
	{
		text = if touch then "Не заехать? Наведи камеру на дерево или камень и жми ТРОС, держи, чтобы тянуть" else "Не заехать? Наведи камеру на дерево или камень, E: прицепить трос, держи E: тянуть, X: отцепить",
		done = function(car: Model, t: number): boolean
			local p = (car.PrimaryPart :: BasePart).Position
			return t > 12 and not near("Challenge_Clay", 90, p) and not near("Challenge_Cave", 90, p)
		end,
		wait = function(car: Model): boolean
			local p = (car.PrimaryPart :: BasePart).Position
			return near("Challenge_Clay", 90, p) or near("Challenge_Cave", 90, p)
		end,
	},
	{
		text = if touch then "Провал в мосту! Выбери доски (ячейка 1), поставь начало и конец кнопкой ОК, под каждую колею свою" else "Провал в мосту! 1: доски. Клик = начало, клик = конец, под каждую колею своя доска. Z: забрать",
		done = function(car: Model, t: number): boolean
			return t > 15 and not near("Challenge_Bridge", 100, (car.PrimaryPart :: BasePart).Position)
		end,
		wait = function(car: Model): boolean
			return near("Challenge_Bridge", 100, (car.PrimaryPart :: BasePart).Position)
		end,
	},
}

task.spawn(function()
	for _, step in steps do
		-- шаг, привязанный к месту: ждём, пока подъедем
		local waitFn = (step :: any).wait
		while waitFn do
			local car = myCar()
			if car and car.PrimaryPart and waitFn(car) then
				break
			end
			-- первый лагерь пройден: дальше без подсказок
			if (player:GetAttribute("MissionDone") or 0) >= 2 then
				show(nil)
				Net.event("TutorialDone"):FireServer()
				return
			end
			task.wait(0.5)
		end
		show(step.text)
		local started = os.clock()
		while true do
			local car = myCar()
			if car and car.PrimaryPart and step.done(car, os.clock() - started) then
				break
			end
			task.wait(0.3)
		end
		show(nil)
		task.wait(1)
	end
	Net.event("TutorialDone"):FireServer()
end)
