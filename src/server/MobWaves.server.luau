-- Волны мобов: раз в WaveInterval секунд все спокойные мобы и боссы заменяются новыми.
-- Пойманный моб не возвращается до следующей волны, поэтому ловля превращается в гонку.
-- Сам спавн делают MobManager и BossManager (у каждого моба свой шанс появиться, SpawnChance).
-- Клиенту время следующей волны видно через атрибут ReplicatedStorage.NextMobWave (время сервера).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local CONFIG = {
	WaveInterval = 300, -- секунд между волнами (5 минут)
}

local event = Instance.new("BindableEvent")
event.Name = "MobWave"
event.Parent = ServerStorage

task.spawn(function()
	while true do
		ReplicatedStorage:SetAttribute("NextMobWave", Workspace:GetServerTimeNow() + CONFIG.WaveInterval)
		task.wait(CONFIG.WaveInterval)
		event:Fire()
	end
end)
