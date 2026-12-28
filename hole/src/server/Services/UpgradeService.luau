-- Апгрейды за Материю: рост, скорость, притяжение, удача. Цена растёт ×UpgradeCostGrowth за уровень.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local An = require(script.Parent.Parent.Lib.Analytics)

local UpgradeService = {}

function UpgradeService.cost(name: string, level: number): number
	local u = Config.Upgrades[name]
	return math.floor(u.cost * Config.UpgradeCostGrowth ^ level + 0.5)
end

function UpgradeService.init(_, services)
	services.ActionService.on("upgrade", function(p: Player, name: any)
		local u = typeof(name) == "string" and Config.Upgrades[name]
		if not u then
			return
		end
		local lv = p:GetAttribute("Upg_" .. name) or 0
		if lv >= u.max then
			return
		end
		local cost = UpgradeService.cost(name, lv)
		local matter = p:GetAttribute("Matter") or 0
		if matter < cost then
			return
		end
		An.add(p, "Matter", -cost, "Shop", "Upgrade_" .. name)
		p:SetAttribute("Upg_" .. name, lv + 1)
		An.step(p, "Upgrade")
	end)
end

return UpgradeService
