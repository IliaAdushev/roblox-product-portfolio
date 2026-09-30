-- Удар злого моба: персонаж отлетает и на секунду валится с ног.
-- Сервер (CombatManager) присылает скорость отброса через RemoteEvent "Knockback".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FALL_TIME = 0.9 -- сколько секунд персонаж лежит после удара

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Knockback")

local busy = false
remote.OnClientEvent:Connect(function(velocity)
	if busy or typeof(velocity) ~= "Vector3" then return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum then return end
	busy = true
	hum.PlatformStand = true
	hrp.AssemblyLinearVelocity = velocity
	hrp.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), 0, math.random(-6, 6))
	task.delay(FALL_TIME, function()
		if hum.Parent then
			hum.PlatformStand = false
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
		busy = false
	end)
end)
