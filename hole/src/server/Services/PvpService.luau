-- PvP по желанию. Есть друг друга могут только дыры с включённым PvP (атрибут Pvp).
-- Больший съедает меньшего, если больше в PvpRatio раз и центр жертвы внутри него.
-- Съевший получает долю массы, жертва теряет долю размера, ждёт PvpRespawn секунд,
-- появляется в случайном месте с защитой PvpProtect секунд.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Net = require(Shared.Net)

local PvpService = {}

local HoleService, PlayerData

local function world()
	return Growth.world(workspace:GetAttribute("H_World"))
end

local function canFight(p: Player): boolean
	if not p:GetAttribute("Pvp") or p:GetAttribute("Dead") then
		return false
	end
	local prot = p:GetAttribute("ProtectedUntil")
	return not (prot and os.clock() < prot)
end

local function eatHole(eater: Player, victim: Player)
	local w = world()
	local a, b = HoleService.size(eater), HoleService.size(victim)
	HoleService.setSize(eater, math.min(math.sqrt(a * a + b * b * Config.PvpGain), w.maxSize))
	HoleService.setSize(victim, math.max(b * (1 - Config.PvpLoss), w.startSize))
	victim:SetAttribute("Dead", true)
	local d = PlayerData.get(eater)
	if d then
		d.Stats.pvpEats += 1
	end
	Net.event("Fx"):FireAllClients("ateHole", eater.UserId, victim.UserId)
	Net.event("Fx"):FireClient(victim, "eatenBy", eater.DisplayName, Config.PvpRespawn)
	task.delay(Config.PvpRespawn, function()
		if not victim.Parent then
			return
		end
		local h = Config.WorldHalf * 0.8
		HoleService.teleport(victim, math.random(-h, h), math.random(-h, h))
		victim:SetAttribute("Dead", nil)
		victim:SetAttribute("ProtectedUntil", os.clock() + Config.PvpProtect)
	end)
end

function PvpService.init(_, services)
	HoleService = services.HoleService
	PlayerData = services.PlayerData
	services.ActionService.on("pvp", function(p: Player, on: any)
		if on == true then
			p:SetAttribute("Pvp", true)
			p:SetAttribute("PvpOffAt", nil)
		elseif on == false and p:GetAttribute("Pvp") and not p:GetAttribute("PvpOffAt") then
			p:SetAttribute("PvpOffAt", os.time() + Config.PvpOffDelay)
		end
	end)
	services.DevHook.register("pvpTest", function()
		-- два игрока: включить обоим PvP, поставить рядом, большой съедает маленького
		local ps = Players:GetPlayers()
		if #ps < 2 then
			return "need 2 players (Test > Clients)"
		end
		local a, b = ps[1], ps[2]
		a:SetAttribute("Pvp", true)
		b:SetAttribute("Pvp", true)
		HoleService.setSize(a, 10)
		HoleService.setSize(b, 5)
		HoleService.teleport(a, 0, 0)
		HoleService.teleport(b, 1, 1)
		task.wait(1)
		return string.format("a %.2f b %.2f bDead %s", HoleService.size(a), HoleService.size(b), tostring(b:GetAttribute("Dead")))
	end)
end

function PvpService.start()
	while true do
		task.wait(0.2)
		local list = Players:GetPlayers()
		for _, p in list do
			local off = p:GetAttribute("PvpOffAt")
			if off and os.time() >= off then
				p:SetAttribute("Pvp", nil)
				p:SetAttribute("PvpOffAt", nil)
			end
		end
		for _, a in list do
			if not canFight(a) then
				continue
			end
			local ha = HoleService.get(a)
			for _, b in list do
				if a == b or not canFight(b) or not ha then
					continue
				end
				local hb = HoleService.get(b)
				local sa, sb = HoleService.size(a), HoleService.size(b)
				if hb and sa >= sb * Config.PvpRatio then
					local d = math.sqrt((ha.x - hb.x) ^ 2 + (ha.z - hb.z) ^ 2)
					if d < sa / 2 then
						eatHole(a, b)
					end
				end
			end
		end
	end
end

return PvpService
