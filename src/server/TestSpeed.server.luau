-- Для тестов: ускоряет игрока. Выключить: ENABLED = false.
-- Сам скорость не ставит, а задаёт базовую скорость игрока (атрибут BaseWalkSpeed).
-- Итоговую скорость (с учётом ботинок) выставляет Equipment.

local Players = game:GetService("Players")

local ENABLED = false -- 32 теперь обычная скорость (Equipment.DefaultWalkSpeed), ускорение не нужно
local TEST_SPEED = 32

local function onPlayer(player)
	if ENABLED then
		player:SetAttribute("BaseWalkSpeed", TEST_SPEED)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, player)
end
