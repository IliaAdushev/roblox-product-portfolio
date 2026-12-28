-- Кнопки игрока (апгрейды, коллекция, PvP, схлопывание...) идут через один RemoteEvent "Action".
-- Сервисы регистрируют обработчики: ActionService.on("upgrade", function(player, ...) end).
-- Защита: не чаще 12 действий в секунду, ошибки обработчика не роняют сервер.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)

local ActionService = {}

local handlers: { [string]: (Player, ...any) -> () } = {}
local tokens: { [Player]: number } = {}

function ActionService.on(name: string, fn: (Player, ...any) -> ())
	handlers[name] = fn
end

function ActionService.start()
	Net.event("Action").OnServerEvent:Connect(function(p, name, ...)
		if typeof(name) ~= "string" then
			return
		end
		local fn = handlers[name]
		if not fn then
			return
		end
		local t = tokens[p] or 12
		if t <= 0 then
			return
		end
		tokens[p] = t - 1
		local ok, err = pcall(fn, p, ...)
		if not ok then
			warn("[Hole] action " .. name .. " failed: " .. tostring(err))
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		tokens[p] = nil
	end)
	while true do
		task.wait(1)
		for _, p in Players:GetPlayers() do
			tokens[p] = 12
		end
	end
end

return ActionService
