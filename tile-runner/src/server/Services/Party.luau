-- Пати: позвать игроков с сервера и бежать вместе.
--  * в лобби окно PARTY: список игроков, кнопка INVITE; у приглашённого всплывает
--    ACCEPT / DECLINE (Config.Party.InviteSeconds секунд)
--  * лидер = тот, кто позвал первым. BEGIN жмёт только лидер: стартуют все, кто сейчас в лобби
--  * бегут по одинаковым плиткам (Runs.beginGroup), каждый по своей копии: друг другу
--    не мешают, только видят друг друга (клиент Ghosts рисует полупрозрачные фигуры)
-- Атрибут игрока TR_Party = номер пати (его видят все клиенты, по нему Ghosts ищет своих).

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local Party = {}

type PartyT = { id: number, leader: Player, members: { Player } }

local parties: { [number]: PartyT } = {}
local partyOf: { [Player]: PartyT } = {}
-- приглашения: кому -> от кого -> до какого времени
local invites: { [Player]: { [Player]: number } } = {}
local lastInvite: { [Player]: number } = {}
local nextId = 1

local Runs

local function info(p: Player)
	local party = partyOf[p]
	local out = { leader = 0, members = {}, invites = {} }
	if party then
		out.leader = party.leader.UserId
		for _, m in party.members do
			table.insert(out.members, m.UserId)
		end
	end
	local now = os.clock()
	for from, untilT in invites[p] or {} do
		if untilT > now and from.Parent then
			table.insert(out.invites, { from = from.UserId, name = from.DisplayName, left = untilT - now })
		end
	end
	Net.event("PartyInfo"):FireClient(p, out)
end

local function refresh(party: PartyT?)
	if not party then
		return
	end
	for _, m in party.members do
		m:SetAttribute("TR_Party", party.id)
		m:SetAttribute("TR_PartyLeader", party.leader == m)
		info(m)
	end
end

local function leave(p: Player)
	local party = partyOf[p]
	if not party then
		return
	end
	partyOf[p] = nil
	local i = table.find(party.members, p)
	if i then
		table.remove(party.members, i)
	end
	p:SetAttribute("TR_Party", nil)
	p:SetAttribute("TR_PartyLeader", nil)
	if #party.members <= 1 then
		-- один остался: пати больше нет
		for _, m in party.members do
			partyOf[m] = nil
			m:SetAttribute("TR_Party", nil)
			m:SetAttribute("TR_PartyLeader", nil)
			if m.Parent then
				info(m)
			end
		end
		parties[party.id] = nil
	else
		if party.leader == p then
			party.leader = party.members[1]
		end
		refresh(party)
	end
	if p.Parent then
		info(p)
	end
end

local function invite(from: Player, target: Player)
	if target == from or not target.Parent then
		return
	end
	local mine = partyOf[from]
	if mine and partyOf[target] == mine then
		return
	end
	if mine and #mine.members >= Config.Party.MaxSize then
		return
	end
	local now = os.clock()
	if now - (lastInvite[from] or 0) < 1 then
		return -- не чаще раза в секунду
	end
	lastInvite[from] = now
	invites[target] = invites[target] or {}
	invites[target][from] = now + Config.Party.InviteSeconds
	info(target)
end

local function accept(p: Player, from: Player)
	local list = invites[p]
	local untilT = list and list[from]
	if not untilT or untilT < os.clock() or not from.Parent then
		return
	end
	list[from] = nil
	local party = partyOf[from]
	if party and #party.members >= Config.Party.MaxSize then
		info(p)
		return
	end
	if partyOf[p] then
		leave(p)
	end
	if not party then
		party = { id = nextId, leader = from, members = { from } }
		nextId += 1
		parties[party.id] = party
		partyOf[from] = party
	end
	table.insert(party.members, p)
	partyOf[p] = party
	refresh(party)
end

local function playerById(id: any): Player?
	if typeof(id) ~= "number" then
		return nil
	end
	return Players:GetPlayerByUserId(id)
end

-- BEGIN в пати: лидер запускает всех, кто в лобби; остальные ждут лидера
local function onBegin(p: Player): boolean
	local party = partyOf[p]
	if not party then
		return false
	end
	if party.leader ~= p then
		return true
	end
	local ready = {}
	for _, m in party.members do
		if m:GetAttribute("TR_State") == "lobby" then
			table.insert(ready, m)
		end
	end
	Runs.beginGroup(ready)
	return true
end

function Party.init(_, services)
	Runs = services.Runs
end

function Party.start()
	Runs.partyHook = onBegin
	Net.event("Party").OnServerEvent:Connect(function(p, action, id)
		if action == "invite" then
			local t = playerById(id)
			if t then
				invite(p, t)
			end
		elseif action == "accept" then
			local f = playerById(id)
			if f then
				accept(p, f)
			end
		elseif action == "decline" then
			local f = playerById(id)
			if f and invites[p] then
				invites[p][f] = nil
			end
			info(p)
		elseif action == "leave" then
			leave(p)
		elseif action == "kick" then
			local party = partyOf[p]
			local t = playerById(id)
			if party and party.leader == p and t and partyOf[t] == party then
				leave(t)
			end
		elseif action == "get" then
			info(p)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		leave(p)
		invites[p] = nil
		lastInvite[p] = nil
		for _, list in invites do
			list[p] = nil
		end
	end)
end

-- для тестов
Party.leave = leave
Party.onBegin = onBegin
function Party.partyOf(p: Player)
	return partyOf[p]
end

return Party
