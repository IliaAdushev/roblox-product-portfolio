--!strict
-- Урон машины (как в over the hill, research.md 2.2). Здоровье 0..100.
-- Удар медленнее minImpact м/с не ранит, дальше base + perMps за каждый м/с, но не больше max.
-- После weakFrom% урона машина слабеет: при 0 здоровья скорость x0.5, момент x0.8.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Tools = require(ReplicatedStorage:WaitForChild("Shared").Config.Tools)

local D = Tools.damage

local Damage = {}

function Damage.fromImpact(impactMps: number, damageMul: number?): number
	if impactMps <= D.minImpact then
		return 0
	end
	local dmg = D.base + (impactMps - D.minImpact) * D.perMps
	return math.min(dmg, D.max) * (damageMul or 1)
end

-- Множители скорости и момента от здоровья
function Damage.modifiers(health: number): (number, number)
	local weakHealth = 100 - D.weakFrom -- 30
	if health >= weakHealth then
		return 1, 1
	end
	local t = math.clamp((weakHealth - health) / weakHealth, 0, 1)
	return 1 - (1 - D.fullDamageSpeed) * t, 1 - (1 - D.fullDamageTorque) * t
end

return Damage
