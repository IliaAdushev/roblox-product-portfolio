-- Коллекция: каждый вид предмета это карточка. Первый раз съел вид: бонус Материи.
-- Награды за 25/50/75/100% собранного (по миру): Материя, на 100% скин обода.

local Shared = game:GetService("ReplicatedStorage").Shared
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local An = require(script.Parent.Parent.Lib.Analytics)

local AlbumService = {}

AlbumService.MILESTONES = { 25, 50, 75, 100 }
local REWARD = { [25] = 500, [50] = 2500, [75] = 10000, [100] = 50000 }

local PlayerData

local function percent(data, world: string): number
	local kinds = Items.forWorld(world)
	local found = 0
	for _, k in kinds do
		if (data.Album[k.id] or 0) > 0 then
			found += 1
		end
	end
	return math.floor(found / #kinds * 100)
end

function AlbumService.init(_, services)
	PlayerData = services.PlayerData
	local pending: { [Player]: boolean } = {}

	services.EatService.onEat(function(p: Player, it)
		local d = PlayerData.get(p)
		if not d then
			return
		end
		local kind = Items.list[it.k]
		local n = (d.Album[kind.id] or 0) + 1
		d.Album[kind.id] = n
		if n == 1 then
			local bonus = kind.coins * 10
			An.add(p, "Matter", bonus, "Gameplay", "Album")
			Net.event("Fx"):FireClient(p, "newKind", kind.id, bonus)
		end
		-- копим изменения и шлём пачкой
		if not pending[p] then
			pending[p] = true
			task.delay(1, function()
				pending[p] = nil
				if p.Parent then
					PlayerData.push(p, "Album")
				end
			end)
		end
	end)

	services.ActionService.on("claimAlbum", function(p: Player, pct: any)
		local d = PlayerData.get(p)
		if not d or typeof(pct) ~= "number" or not REWARD[pct] then
			return
		end
		local key = tostring(pct)
		if d.AlbumClaims[key] or percent(d, d.World) < pct then
			return
		end
		d.AlbumClaims[key] = true
		An.add(p, "Matter", REWARD[pct], "Gameplay", "AlbumReward")
		if pct == 100 then
			d.Skins.owned.collector = true
			PlayerData.push(p, "Skins")
		end
		PlayerData.push(p, "AlbumClaims")
		Net.event("Fx"):FireClient(p, "reward", REWARD[pct])
	end)
end

AlbumService.REWARD = REWARD

return AlbumService
