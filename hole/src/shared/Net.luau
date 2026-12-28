-- Все ремоуты игры в одном месте. Сервер создаёт, клиент ждёт.
-- Новый ремоут обязательно добавить в список, иначе клиент повиснет на WaitForChild.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EVENTS = {
	-- надёжные
	"Eat", -- клиент → сервер: пачка id съеденных предметов
	"Eaten", -- сервер → группа: предметы съедены
	"Restore", -- сервер → один: отказ, вернуть предметы
	"Correct", -- сервер → один: поправка позиции дыры
	"ItemBack", -- сервер → группа: предметы вернулись
	"Party", -- приглашения в пати
	"Action", -- кнопки: апгрейд, схлопывание, PvP, переход в мир
	"Notify", -- сервер → клиент(ы): баннер (ключ перевода, аргументы, цвет)
	"Data", -- сервер → клиент: данные профиля для окон (коллекция, трофеи, настройки, скины)
	"Fx", -- сервер → клиент(ы): разовые события (уровень мира, съели дыру, награда)
}

local UNRELIABLE = {
	"HolePos", -- клиент → сервер: позиция своей дыры
	"HoleSnapshot", -- сервер → все: позиции всех дыр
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
	for _, name in UNRELIABLE do
		if not folder:FindFirstChild(name) then
			local r = Instance.new("UnreliableRemoteEvent")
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

function Net.unreliable(name: string): UnreliableRemoteEvent
	return folder:WaitForChild(name) :: UnreliableRemoteEvent
end

return Net
