-- Точка входа сервера: грузит все сервисы из папки Services.
-- У сервиса могут быть init(services) (подготовка) и start() (запуск); сначала у всех init, потом start.

require(game:GetService("ReplicatedStorage").Shared.Net) -- создаёт ремоуты

local services = {}
for _, module in script.Parent:WaitForChild("Services"):GetChildren() do
	if module:IsA("ModuleScript") then
		services[module.Name] = require(module) :: any
	end
end

for name, service in services do
	if service.init then
		local ok, err = pcall(service.init, service, services)
		if not ok then
			warn("[TR] init " .. name .. " failed: " .. tostring(err))
		end
	end
end

for name, service in services do
	if service.start then
		task.spawn(function()
			local ok, err = pcall(service.start, service)
			if not ok then
				warn("[TR] start " .. name .. " failed: " .. tostring(err))
			end
		end)
	end
end

print("[TR] server ready")
