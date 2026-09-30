-- Таймер над оглушённым мобом или боссом: сколько секунд он ещё будет в оглушении.
-- Сервер (CombatManager) ставит мобу атрибуты Stunned и StunEndsAt (время сервера).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UiTheme = require(ReplicatedStorage:WaitForChild("UiTheme"))

local timers = {} -- [моб] = { gui, label }

-- Таймер висит в неподвижной точке над мобом (оглушённый моб стоит на месте),
-- поэтому не падает вместе с ним, когда тот засыпает от транквилизатора.
local TIMER_HEIGHT = 6 -- на сколько выше макушки моба

local function makeTimer(mob)
	local cf, size = mob:GetBoundingBox()
	local anchor = Instance.new("Attachment")
	anchor.Name = "StunTimerAnchor"
	anchor.WorldPosition = Vector3.new(cf.Position.X, cf.Position.Y + size.Y / 2 + TIMER_HEIGHT, cf.Position.Z)
	anchor.Parent = Workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "StunTimer"
	gui.Size = UDim2.fromOffset(110, 52)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 180
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = UiTheme.TitleFont
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeColor3 = Color3.fromRGB(30, 20, 10)
	label.TextStrokeTransparency = 0
	label.Parent = gui
	return { gui = anchor, label = label }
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
			removeTimer(mob)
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
					t.label.TextColor3 = left < 1 and Color3.fromRGB(255, 90, 70) or Color3.new(1, 1, 1)
				end
			elseif timers[mob] then
				removeTimer(mob)
			end
		end
	end
end)
