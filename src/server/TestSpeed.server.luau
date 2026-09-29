local Players = game:GetService("Players")

local ENABLED = true
local TEST_SPEED = 32

local function onCharacter(char)
	local humanoid = char:WaitForChild("Humanoid")
	if ENABLED then
		humanoid.WalkSpeed = TEST_SPEED
	end
end

local function onPlayer(player)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, player)
end
