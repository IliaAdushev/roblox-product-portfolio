-- Итоговые множители игрока из апгрейдов, Сингулярностей, пати и трофеев.
-- Пишутся в атрибуты (GrowthMult, SpeedMult, Magnet, CoinMult, LuckMult), их читает и клиент.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)

local StatsService = {}

local function num(p: Player, name: string): number
	return p:GetAttribute(name) or 0
end

function StatsService.refresh(p: Player)
	local U = Config.Upgrades
	local growth = (1 + num(p, "Upg_growth") * U.growth.step)
		* (1 + num(p, "Singularity") * Config.SingularityGrowth)
		* (1 + num(p, "TrophyGrowth"))
		* (if p:GetAttribute("PartyId") then Config.PartyGrowth else 1)
		* (if p:GetAttribute("BoostUntil") and os.time() < p:GetAttribute("BoostUntil") then 2 else 1)
	local speed = (1 + num(p, "Upg_speed") * U.speed.step) * (1 + num(p, "TrophySpeed"))
	local magnet = Config.MagnetBase
		* (1 + num(p, "Upg_magnet") * U.magnet.step)
		* (if p:GetAttribute("Pass_Magnet") then Config.MagnetPass else 1)
	local luck = 1 + num(p, "Upg_luck") * U.luck.step
	local coins = (if p:GetAttribute("Pass_x2Matter") then 2 else 1) * (if p:GetAttribute("VIP") then 1.15 else 1)
	p:SetAttribute("GrowthMult", growth)
	p:SetAttribute("SpeedMult", speed)
	p:SetAttribute("Magnet", magnet)
	p:SetAttribute("LuckMult", luck)
	p:SetAttribute("CoinMult", coins)
end

function StatsService.growthMult(p: Player): number
	return p:GetAttribute("GrowthMult") or 1
end
function StatsService.speedMult(p: Player): number
	return p:GetAttribute("SpeedMult") or 1
end
function StatsService.magnet(p: Player): number
	return p:GetAttribute("Magnet") or Config.MagnetBase
end
function StatsService.luck(p: Player): number
	return p:GetAttribute("LuckMult") or 1
end
function StatsService.coinMult(p: Player): number
	return p:GetAttribute("CoinMult") or 1
end

function StatsService.start()
	local watched = {
		"Upg_growth",
		"Upg_speed",
		"Upg_magnet",
		"Upg_luck",
		"Singularity",
		"TrophyGrowth",
		"TrophySpeed",
		"PartyId",
		"BoostUntil",
		"Pass_x2Matter",
		"Pass_Magnet",
		"VIP",
	}
	local function hook(p: Player)
		StatsService.refresh(p)
		for _, a in watched do
			p:GetAttributeChangedSignal(a):Connect(function()
				StatsService.refresh(p)
			end)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in Players:GetPlayers() do
		hook(p)
	end
	-- буст роста кончается сам
	while true do
		task.wait(5)
		for _, p in Players:GetPlayers() do
			if p:GetAttribute("BoostUntil") then
				StatsService.refresh(p)
			end
		end
	end
end

return StatsService
