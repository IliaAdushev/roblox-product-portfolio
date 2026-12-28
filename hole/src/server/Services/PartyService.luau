-- Пати до 4 человек: общий набор еды (что съел один, пропадает у всех) и рост ×2.
-- Приглашение: Party("invite", userId) → цель получает ("invited", fromUserId) → Party("accept", fromUserId).
-- Выход: Party("leave"). Состояние: атрибут игрока PartyId (= UserId основателя).

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local PartyService = {}

local WorldService
local invites: { [Player]: { [number]: number } } = {} -- цель → {отправитель → когда}

local function members(partyId: number): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("PartyId") == partyId then
			table.insert(out, p)
		end
	end
	return out
end

-- после смены группы: прислать игроку полный список съеденного его группой
local function resync(p: Player)
	Net.event("Party"):FireClient(p, "sync", WorldService.snapshot(p))
end

local function join(p: Player, partyId: number)
	local oldKey = WorldService.groupKey(p)
	p:SetAttribute("PartyId", partyId)
	local newKey = WorldService.groupKey(p)
	WorldService.merge(oldKey, newKey)
	for _, m in members(partyId) do
		resync(m)
	end
end

function PartyService.leave(p: Player)
	local id = p:GetAttribute("PartyId")
	if not id then
		return
	end
	local key = WorldService.groupKey(p)
	p:SetAttribute("PartyId", nil)
	WorldService.copy(key, WorldService.groupKey(p))
	local rest = members(id)
	if #rest == 1 then
		-- остался один: пати распадается
		local last = rest[1]
		local k = WorldService.groupKey(last)
		last:SetAttribute("PartyId", nil)
		WorldService.copy(k, WorldService.groupKey(last))
	end
end

function PartyService.init(_, services)
	WorldService = services.WorldService
end

function PartyService.start()
	local remote = Net.event("Party")
	remote.OnServerEvent:Connect(function(p, kind, arg)
		if kind == "invite" and typeof(arg) == "number" then
			local target = Players:GetPlayerByUserId(arg)
			if not target or target == p then
				return
			end
			local myParty = p:GetAttribute("PartyId")
			if myParty and #members(myParty) >= Config.PartyMax then
				return
			end
			invites[target] = invites[target] or {}
			invites[target][p.UserId] = os.clock()
			remote:FireClient(target, "invited", p.UserId)
		elseif kind == "accept" and typeof(arg) == "number" then
			local from = Players:GetPlayerByUserId(arg)
			local inv = invites[p]
			if not from or not inv or not inv[arg] or os.clock() - inv[arg] > 60 then
				return
			end
			inv[arg] = nil
			local partyId = from:GetAttribute("PartyId")
			if not partyId then
				partyId = from.UserId
				join(from, partyId)
			end
			if #members(partyId) >= Config.PartyMax then
				return
			end
			if p:GetAttribute("PartyId") then
				PartyService.leave(p)
			end
			join(p, partyId)
			for _, m in members(partyId) do
				Net.event("Notify"):FireClient(m, "Party: food is shared, growth x2", {}, Color3.fromRGB(120, 220, 120))
			end
		elseif kind == "leave" then
			PartyService.leave(p)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		PartyService.leave(p)
		invites[p] = nil
	end)
end

return PartyService
