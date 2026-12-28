-- Автопилот для тестов в Studio: дыра сама едет к ближайшей съедобной еде и ест.
-- H_DevHook:Invoke("autoplay", секунды, ускорение) → таблица "время: размер".
-- Клиент следует за сервером через Correct (как телепорт каждый шаг).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Items = require(Shared.Items)

local TestService = {}

function TestService.init(_, services)
	if not RunService:IsStudio() then
		return
	end
	local HoleService, WorldService, EatService = services.HoleService, services.WorldService, services.EatService
	-- проверка анти-чита: далёкий, слишком большой и несуществующий предмет должны быть отклонены
	services.DevHook.register("cheatTest", function()
		local p = Players:GetPlayers()[1]
		local h = HoleService.get(p)
		local size = HoleService.size(p)
		local far, big
		for _, it in WorldService.data().items do
			local s = Items.list[it.k].size * it.s
			local d = math.sqrt((it.x - h.x) ^ 2 + (it.z - h.z) ^ 2)
			if not far and s < size * 0.5 and d > size * 5 and not WorldService.isEaten(p, it.id) then
				far = it
			end
			if not big and s > size and d < size * 3 then
				big = it
			end
		end
		local r1 = EatService.eat(p, { far.id })
		local r2 = if big then #EatService.eat(p, { big.id }) else -1
		local r3 = EatService.eat(p, { 999999 })
		return string.format("far %d, big %d, bogus %d (all must be 0, -1 = no big nearby)", #r1, r2, #r3)
	end)
	services.DevHook.register("autoplay", function(seconds: number, speedup: number?)
		local p = Players:GetPlayers()[1]
		if not p then
			return "no player"
		end
		local data = WorldService.data()
		local w = Growth.world(workspace:GetAttribute("H_World"))
		local log = {}
		local t0 = os.clock()
		local nextLog = 0
		local target = nil
		local hb = RunService.Heartbeat
		while os.clock() - t0 < seconds do
			local dt = hb:Wait() * (speedup or 1)
			local h = HoleService.get(p)
			local size = HoleService.size(p)
			local g = WorldService.group(p)
			if not target or g.eaten[target.id] then
				-- ближайшая съедобная (не слишком мелкая)
				local best, bd = nil, math.huge
				for _, it in data.items do
					local s = Items.list[it.k].size * it.s
					if not g.eaten[it.id] and s <= size * Config.EatFit and s >= size * 0.08 then
						local d = (it.x - h.x) ^ 2 + (it.z - h.z) ^ 2
						if d < bd then
							best, bd = it, d
						end
					end
				end
				target = best
			end
			if target then
				local dx, dz = target.x - h.x, target.z - h.z
				local d = math.sqrt(dx * dx + dz * dz)
				local step = Growth.speed(size, w) * (p:GetAttribute("SpeedMult") or 1) * dt
				if d > 1e-6 then
					local k = math.min(step / d, 1)
					HoleService.teleport(p, h.x + dx * k, h.z + dz * k)
				end
				-- съесть всё, что рядом и влезает
				local ids = {}
				h = HoleService.get(p)
				for _, it in data.items do
					if not g.eaten[it.id] then
						local s = Items.list[it.k].size * it.s
						if s <= size * Config.EatFit and math.abs(it.x - h.x) < size and math.abs(it.z - h.z) < size then
							local dist = math.sqrt((it.x - h.x) ^ 2 + (it.z - h.z) ^ 2)
							if Growth.canEat(size, s, dist, p:GetAttribute("Magnet")) then
								table.insert(ids, it.id)
							end
						end
					end
				end
				if #ids > 0 then
					EatService.eat(p, ids)
				end
			end
			local el = (os.clock() - t0) * (speedup or 1)
			if el >= nextLog then
				table.insert(log, string.format("%ds: %.3f", el, HoleService.size(p)))
				nextLog += 30
			end
		end
		table.insert(log, string.format("end: %.3f eaten %d", HoleService.size(p), p:GetAttribute("Eaten") or 0))
		return table.concat(log, " | ")
	end)
end

return TestService
