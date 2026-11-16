-- Точка входа клиента: грузит все контроллеры из папки Controllers (init, потом start).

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
			warn("[TR] client init " .. name .. " failed: " .. tostring(err))
		end
	end
end

for name, c in controllers do
	if c.start then
		task.spawn(function()
			local ok, err = pcall(c.start, c)
			if not ok then
				warn("[TR] client start " .. name .. " failed: " .. tostring(err))
			end
		end)
	end
end

require(game:GetService("ReplicatedStorage").Shared.Net).event("An"):FireServer("Loaded")
