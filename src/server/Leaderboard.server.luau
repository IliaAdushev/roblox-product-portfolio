-- Таблица лидеров: встроенный список игроков Roblox (справа вверху) показывает
-- деньги, доход в секунду и лучшую редкость мутанта у каждого игрока.
-- Значения берутся из атрибутов игрока, которые ставят MoneyManager и MutantBase.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))
local Rarity = require(ReplicatedStorage:WaitForChild("Rarity"))

local function bestRarity(player)
	local best = 0
	if _G.Money then
		for _, m in ipairs(_G.Money.GetMutants(player)) do
			local info = MutantTypes.Types[m.Type]
			if info then
				best = math.max(best, Rarity.Rank(info.Rarity))
			end
		end
	end
	return best > 0 and Rarity.Get(Rarity.Order[best]).Name or "-"
end

local function onPlayer(player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"

	local cash = Instance.new("IntValue")
	cash.Name = "Деньги"
	cash.Parent = stats

	local income = Instance.new("IntValue")
	income.Name = "Доход/сек"
	income.Parent = stats

	local best = Instance.new("StringValue")
	best.Name = "Лучший мутант"
	best.Value = "-"
	best.Parent = stats

	stats.Parent = player

	local function refresh()
		cash.Value = math.floor(player:GetAttribute("Money") or 0)
		income.Value = math.floor(player:GetAttribute("IncomePerSecond") or 0)
	end
	player:GetAttributeChangedSignal("Money"):Connect(refresh)
	player:GetAttributeChangedSignal("IncomePerSecond"):Connect(refresh)
	player:GetAttributeChangedSignal("Mutants"):Connect(function()
		best.Value = bestRarity(player)
	end)
	player:GetAttributeChangedSignal("DataLoaded"):Connect(function()
		best.Value = bestRarity(player)
		refresh()
	end)
	refresh()
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, p)
end
