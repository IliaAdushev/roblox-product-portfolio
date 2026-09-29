-- Служебный хук для тестов. Работает ТОЛЬКО в Studio, в настоящей игре не создаётся.
-- Командная строка Studio не видит _G игровых скриптов, поэтому тесты вызывают этот хук:
--   game.ServerStorage.DevHook:Invoke("AddBeakers", "Garden", 3)
--   game.ServerStorage.DevHook:Invoke("AddMoney", 1000)
--   game.ServerStorage.DevHook:Invoke("State")
-- Всё действует на первого игрока на сервере.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local HttpService = game:GetService("HttpService")

if not RunService:IsStudio() then
	return
end

local hook = Instance.new("BindableFunction")
hook.Name = "DevHook"
hook.Parent = ServerStorage

local actions = {}

function actions.AddBeakers(player, typeId, n)
	return _G.Money.AddBeakers(player, n or 1, typeId)
end

function actions.AddMoney(player, n)
	return _G.Money.Add(player, n or 100)
end

function actions.AddMutant(player, typeId, golden)
	return _G.Money.AddMutant(player, typeId, golden)
end

-- Краткое состояние игрока в виде JSON для Output.
function actions.State(player)
	return HttpService:JSONEncode({
		Money = _G.Money.Get(player),
		Beakers = _G.Money.GetBeakerInventory(player),
		Mutants = _G.Money.GetMutants(player),
		Weapons = _G.Money.GetOwnedWeapons(player),
		Equipment = _G.Money.GetOwnedEquipment(player),
		Walk = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			and player.Character:FindFirstChildOfClass("Humanoid").WalkSpeed,
		Cooldown = player:GetAttribute("CooldownMultiplier"),
		Income = player:GetAttribute("IncomePerSecond"),
	})
end

-- Телепорт игрока в точку (для проверки прилавков и зон).
function actions.Teleport(player, x, y, z)
	local char = player.Character
	if char then
		char:PivotTo(CFrame.new(x, y, z))
		return true
	end
	return false
end

-- Оглушить ближайшего к игроку моба или босса, как будто попали сеткой.
function actions.StunNearest(player, bossOnly)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return "no character" end
	local best, bestDist
	local map = workspace:FindFirstChild("Map")
	for _, folderName in ipairs(bossOnly and { "Bosses" } or { "Mobs", "Bosses" }) do
		local f = map and map:FindFirstChild(folderName)
		if f then
			for _, m in ipairs(f:GetChildren()) do
				local d = (m:GetPivot().Position - root.Position).Magnitude
				if not bestDist or d < bestDist then
					best, bestDist = m, d
				end
			end
		end
	end
	if not best then return "no mobs" end
	_G.Combat.Stun(best, 3)
	return best.Name .. " at " .. math.floor(bestDist)
end

hook.OnInvoke = function(action, ...)
	local player = Players:GetPlayers()[1]
	if not player or not _G.Money then
		return "no player or Money"
	end
	local fn = actions[action]
	if not fn then
		return "unknown action"
	end
	return fn(player, ...)
end
