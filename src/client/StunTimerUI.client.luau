-- Таймер над оглушённым мобом или боссом: сколько секунд он ещё будет в оглушении.
-- Сервер (CombatManager) ставит мобу атрибуты Stunned и StunEndsAt (время сервера).
-- Над злым мобом показываем, сколько ещё попаданий он стерпит (атрибут Irritation).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UiTheme = require(ReplicatedStorage:WaitForChild("UiTheme"))
local C = UiTheme.Colors

local timers = {} -- [моб] = { gui, label }

local function makeTimer(mob)
	local root = mob.PrimaryPart or mob:FindFirstChildWhichIsA("BasePart")
	if not root then return nil end
	local _, size = mob:GetBoundingBox()
	local gui = Instance.new("BillboardGui")
	gui.Name = "StunTimer"
	gui.Size = UDim2.fromOffset(64, 30)
	gui.StudsOffsetWorldSpace = Vector3.new(0, size.Y * 0.5 + 3.5, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 160
	gui.Adornee = root
	gui.Parent = mob
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = C.WoodDark
	label.BackgroundTransparency = 0.15
	label.Font = UiTheme.TitleFont
	label.TextScaled = true
	label.TextColor3 = C.Cream
	label.Parent = gui
	Instance.new("UICorner", label).CornerRadius = UDim.new(0.5, 0)
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.Brass
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = label
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 3)
	pad.PaddingBottom = UDim.new(0, 3)
	pad.Parent = label
	return { gui = gui, label = label }
end

local function removeTimer(mob)
	local t = timers[mob]
	if t then
		t.gui:Destroy()
		timers[mob] = nil
	end
end

local function watchFolder(name)
	local folder = Workspace:WaitForChild("Map"):WaitForChild(name)
	local function watch(mob)
		if not mob:IsA("Model") then return end
		mob.Destroying:Connect(function()
			timers[mob] = nil
		end)
	end
	for _, m in ipairs(folder:GetChildren()) do
		watch(m)
	end
	folder.ChildAdded:Connect(watch)
	return folder
end

local folders = {}
task.spawn(function()
	table.insert(folders, watchFolder("Mobs"))
end)
task.spawn(function()
	table.insert(folders, watchFolder("Bosses"))
end)

local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < 0.1 then return end
	elapsed = 0
	local now = Workspace:GetServerTimeNow()
	for _, folder in ipairs(folders) do
		for _, mob in ipairs(folder:GetChildren()) do
			local endsAt = mob:GetAttribute("StunEndsAt")
			if mob:GetAttribute("Stunned") and endsAt and endsAt > now then
				local t = timers[mob] or makeTimer(mob)
				if t then
					timers[mob] = t
					local left = endsAt - now
					t.label.Text = string.format("%.1f", left)
					-- Последняя секунда: красный, моб вот-вот очнётся.
					t.label.TextColor3 = left < 1 and Color3.fromRGB(255, 110, 90) or C.Cream
				end
			elseif timers[mob] then
				removeTimer(mob)
			end
		end
	end
end)
