--!strict
-- Запуск очереди в порталы (задача Л4): канал выбора карты и сама очередь (QueueService).

require(game:GetService("ServerScriptService"):WaitForChild("BootLog")) -- Р3: журнал забега начинается с первого запущенного скрипта

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local QueueService = require(ServerScriptService:WaitForChild("QueueService"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if not ServerMode.IsLobby() then
	return -- Р1: очередь только в лобби
end

-- Р3: одна запись при старте лобби (DataStore Config.BootLog.TeleportStore, ключ с «_lobby»): видно,
-- что в живой игре работает новый код и какая версия места опубликована
do
	local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
	local BootLog = require(ServerScriptService:WaitForChild("BootLog"))
	local log = BootLog.New(Config.BootLog.TeleportStore, "lobby", "лобби", 0)
	log:Step(string.format("лобби запущено: место %d, версия места %d, JobId %s", game.PlaceId, game.PlaceVersion, game.JobId))
	log:Flush()
end

local folder = Instance.new("Folder")
folder.Name = "QueueRemotes"
local choose = Instance.new("RemoteEvent")
choose.Name = "ChooseMap"
choose.Parent = folder
-- Р1: строки про телепорт игроку в консоль клиента (F9)
local status = Instance.new("RemoteEvent")
status.Name = "Status"
status.Parent = folder
folder.Parent = ReplicatedStorage
QueueService.SetRemotes({ Status = status })

-- клиент только просит «эту карту», сервер сам проверяет, может ли он выбирать и открыта ли карта
choose.OnServerEvent:Connect(function(player, mapId)
	QueueService.ChooseMap(player, mapId)
end)

-- круги собирает LobbyTest.server; если лобби строится позже, QueueService подхватит их по тегу
QueueService.Start()
