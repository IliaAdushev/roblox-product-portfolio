-- Тестовый крючок для Studio: ServerStorage.H_DevHook:Invoke("команда", ...).
-- Работает только в Studio. Сервисы регистрируют свои команды через DevHook.register.

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local DevHook = {}

local commands: { [string]: (...any) -> any } = {}

function DevHook.register(name: string, fn: (...any) -> any)
	commands[name] = fn
end

function DevHook.init()
	if not RunService:IsStudio() then
		return
	end
	local old = ServerStorage:FindFirstChild("H_DevHook")
	if old then
		old:Destroy()
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = "H_DevHook"
	hook.OnInvoke = function(name: string, ...)
		local fn = commands[name]
		if not fn then
			return "unknown command: " .. tostring(name)
		end
		return fn(...)
	end
	hook.Parent = ServerStorage

	DevHook.register("ping", function()
		return "pong"
	end)
end

return DevHook
