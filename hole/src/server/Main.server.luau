-- Точка входа сервера: грузит все сервисы из папки Services.
-- У сервиса могут быть init() (подготовка) и start() (запуск); сначала у всех init, потом start.

local Players = game:GetService("Players")

Players.CharacterAutoLoads = false -- игрок это дыра, аватар не нужен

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
			warn("[Hole] init " .. name .. " failed: " .. tostring(err))
		end
	end
end

for name, service in services do
	if service.start then
		task.spawn(function()
			local ok, err = pcall(service.start, service)
			if not ok then
				warn("[Hole] start " .. name .. " failed: " .. tostring(err))
			end
		end)
	end
end

print("[Hole] server ready")
