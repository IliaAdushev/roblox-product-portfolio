-- Данные профиля, которые сервер присылает для окон (коллекция, трофеи, настройки, скины...).
-- ClientData.get("Album"), ClientData.changed:Connect(function(key) end)

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Net)

local ClientData = {}

local store = {}
local changed = Instance.new("BindableEvent")
ClientData.changed = changed.Event

function ClientData.get(key: string)
	return store[key]
end

function ClientData.init()
	Net.event("Data").OnClientEvent:Connect(function(key, value)
		store[key] = value
		changed:Fire(key)
	end)
end

-- отправить действие на сервер
function ClientData.action(name: string, ...)
	Net.event("Action"):FireServer(name, ...)
end

return ClientData
