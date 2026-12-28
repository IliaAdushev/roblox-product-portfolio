-- Точка входа клиента: грузит все контроллеры из папки Controllers (init, потом start).

require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Net"))

local controllers = {}
for _, module in script.Parent:WaitForChild("Controllers"):GetChildren() do
	if module:IsA("ModuleScript") then
		controllers[module.Name] = require(module) :: any
	end
end

for name, c in controllers do
	if c.init then
		local ok, err = pcall(c.init, c, controllers)
		if not ok then
			warn("[Hole] init " .. name .. " failed: " .. tostring(err))
		end
	end
end

for name, c in controllers do
	if c.start then
		task.spawn(function()
			local ok, err = pcall(c.start, c)
			if not ok then
				warn("[Hole] start " .. name .. " failed: " .. tostring(err))
			end
		end)
	end
end

print("[Hole] client ready")

-- аналитика: мир загружен и показан (шаг 1 воронки новичка, см. server/Services/Metrics)
task.spawn(function()
	repeat
		task.wait(0.5)
	until not game.Players.LocalPlayer.PlayerGui:FindFirstChild("Loading")
	controllers.ClientData.action("an", "Loaded")
end)
