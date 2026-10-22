--!strict
-- Все RemoteEvent'ы в одном месте. Сервер создаёт, клиент ждёт.
--
-- Клиент -> сервер:
--   Intent(action, ...)   намерение игрока: "Attack", "Feint", "Parry", "Kick", "Morph", "Jump"
--   Aim(yaw, pitch)       взгляд, ~30 раз в секунду (ненадёжный канал)
--   Loadout(table)        выбор наёмника
--   Dev(cmd, ...)         команды тестовой зоны
-- Сервер -> клиент:
--   Fx(kind, data)        попадания, парирования, искры, кровь, звуки
--   Feed(data)            килфид
--   Notice(text)          подсказка на экране

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = {}

local RELIABLE = { "Intent", "Loadout", "Dev", "Fx", "Feed", "Notice" }
local UNRELIABLE = { "Aim" }

local folder: Folder
if RunService:IsServer() then
	local f = ReplicatedStorage:FindFirstChild("Remotes")
	if not f then
		f = Instance.new("Folder")
		f.Name = "Remotes"
		f.Parent = ReplicatedStorage
	end
	folder = f :: Folder
	for _, name in RELIABLE do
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
