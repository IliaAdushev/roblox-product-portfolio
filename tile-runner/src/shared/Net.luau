-- Все ремоуты игры в одном месте. Сервер создаёт, клиент ждёт.
-- Новый ремоут обязательно добавить в список, иначе клиент повиснет на WaitForChild.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EVENTS = {
	"Begin", -- клиент → сервер: нажал Begin в лобби
	"Landed", -- клиент → сервер: приземлился на плитку с номером n
	"Result", -- сервер → клиент: итог забега (время, дистанция, деньги)
	"Setting", -- клиент → сервер: поменял настройку (автобег)
	"WallRun", -- клиент → сервер: пробежал по стене у пропасти после плитки n
	"Hit", -- клиент → сервер: задел опасность на плитке n (стан)
	"Buy", -- клиент → сервер: купить в магазине (id)
	"Ability", -- клиент → сервер: сделал Double Jump / Dash / Boost
	"Revive", -- клиент → сервер: ответ на предложение возродиться ("use" / "buy" / "no")
	"Board", -- сервер → клиент: таблицы лидеров (глобальная и друзья)
	"Portal", -- сервер → клиент: пролетел стеклянный портал (новая локация, замедление)
	"An", -- клиент → сервер: шаг аналитики, который видит только клиент
	"Party", -- клиент → сервер: пати ("invite", userId) / ("accept", userId) / ("decline", userId) / ("leave") / ("kick", userId)
	"PartyInfo", -- сервер → клиент: состав пати и входящие приглашения
	"Pose", -- клиент → сервер: начал скольжение ("slide", секунд) / стена ("wall", -1|0|1) / удар ("punch"), чтобы другие видели позу
}

local Net = {}

local folder: Folder
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("Remotes") :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	for _, name in EVENTS do
		if not folder:FindFirstChild(name) then
			local r = Instance.new("RemoteEvent")
			r.Name = name
			r.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Net.event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return Net
