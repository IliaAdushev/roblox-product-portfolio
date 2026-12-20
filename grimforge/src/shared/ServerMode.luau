--!strict
-- Режим сервера (задача Р1): «Lobby» или «Run».
-- Зарезервированный сервер (так туда телепортирует круг очереди) это забег: только карта и бой.
-- Обычный (публичный) сервер это лобби: только зал, врагов и боевых систем нет совсем.
-- В Studio режим можно задать вручную: Config.Test.ForceMode = "Lobby" или "Run".
-- Сервер определяет режим и кладёт его в атрибут ReplicatedStorage.ServerMode, клиенты читают оттуда.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ATTR = "ServerMode"

local ServerMode = {}

local cached: string? = nil

function ServerMode.Get(): string
	if cached then
		return cached
	end
	if RunService:IsServer() then
		local forced = if RunService:IsStudio() then Config.Test.ForceMode else nil
		local reserved = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
		local mode = forced or (if reserved then "Run" else "Lobby")
		ReplicatedStorage:SetAttribute(ATTR, mode)
		cached = mode
		return mode
	end
	local mode = ReplicatedStorage:GetAttribute(ATTR)
	while typeof(mode) ~= "string" do
		ReplicatedStorage:GetAttributeChangedSignal(ATTR):Wait()
		mode = ReplicatedStorage:GetAttribute(ATTR)
	end
	cached = mode :: string
	return mode :: string
end

function ServerMode.IsRun(): boolean
	return ServerMode.Get() == "Run"
end

-- Р3: сервер забега в безопасном режиме (Config.Run.SafeMode): наш код ничего не строит и не запускает
function ServerMode.IsSafe(): boolean
	return Config.Run.SafeMode == true and ServerMode.IsRun()
end

function ServerMode.IsLobby(): boolean
	return ServerMode.Get() == "Lobby"
end

return ServerMode
