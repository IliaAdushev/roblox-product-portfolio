--!strict
-- Раунды: режимы "Стенка на стенку" (TDM) и "Король горы" (FFA) по очереди.
-- Цикл: игра (5 минут или лимит убийств) -> экран счёта и награды (15 с) -> голосование за карту (15 с).
-- Состояние раунда лежит атрибутами на ReplicatedStorage.RoundState, клиенты рисуют его в HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Teams = game:GetService("Teams")

local Shared = ReplicatedStorage.Shared
local RoundsConfig = require(Shared.Config.Rounds)
local EconomyConfig = require(Shared.Config.Economy)
local Attr = require(Shared.Combat.Attr)
local Net = require(Shared.Net)

local CombatService = require(script.Parent.Parent.Combat.CombatService)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local MapService = require(script.Parent.Parent.Maps.MapService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

local RoundService = {}

local state: Folder
local teams: { Team } = {}
local roundActive = false
local mode = RoundsConfig.Modes[1]
local mapId = RoundsConfig.Maps[1]

-- Кто играл в этом раунде (для награды) и сколько убил.
local participants: { [Player]: boolean } = {}
local roundKills: { [Player]: number } = {}
local votes: { [Player]: string } = {}
local voteLimiter = RateLimiter.new(4, 6)

-- Подставляется из Main: заново поставить всех игроков матча (начало раунда).
RoundService.respawnAll = function() end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function inMatch(player: Player?): boolean
	return player ~= nil and player:GetAttribute(Attr.Mode) == "Match"
end

local function teamId(team: Team): string
	return tostring(team:GetAttribute("Id"))
end

local function scoreKey(team: Team): string
	return "Score_" .. teamId(team)
end

local function stats(player: Player): (IntValue?, IntValue?)
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		return nil, nil
	end
	return folder:FindFirstChild("Убийства") :: IntValue?, folder:FindFirstChild("Смерти") :: IntValue?
end

local function makeLeaderstats(player: Player)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local kills = Instance.new("IntValue")
	kills.Name = "Убийства"
	kills.Parent = folder
	local deaths = Instance.new("IntValue")
	deaths.Name = "Смерти"
	deaths.Parent = folder
	folder.Parent = player
end

-- "1 убийство", "3 убийства", "5 убийств"
local function killsWord(n: number): string
	local mod10, mod100 = n % 10, n % 100
	if mod10 == 1 and mod100 ~= 11 then
		return `{n} убийство`
	elseif mod10 >= 2 and mod10 <= 4 and (mod100 < 12 or mod100 > 14) then
		return `{n} убийства`
	end
	return `{n} убийств`
end
RoundService.killsWord = killsWord

------------------------------------------------------------------------
-- Команды и появление
------------------------------------------------------------------------

-- В команду, где меньше игроков (только в TDM). В FFA команд нет.
function RoundService.assignTeam(player: Player)
	participants[player] = true
	if mode ~= "TDM" then
		(player :: any).Team = nil
		player.Neutral = true
		return
	end
	local best: Team? = nil
	local bestCount = math.huge
	for _, team in teams do
		local count = 0
		for _, p in team:GetPlayers() do
			if p ~= player and inMatch(p) then
				count += 1
			end
		end
		if count < bestCount then
			best = team
			bestCount = count
		end
	end
	(player :: any).Team = best
	player.Neutral = false
end

function RoundService.removeFromTeam(player: Player)
	(player :: any).Team = nil
	player.Neutral = true
end

-- Точка появления подальше от врагов.
function RoundService.spawnPoint(player: Player): CFrame
	local map = MapService.current()
	if not map then
		return CFrame.new(0, 2, 0)
	end
	local team = player.Team
	local list: { CFrame }? = if mode == "TDM" and team then map.spawns[teamId(team)] else map.ffa
	if not list or #list == 0 then
		return CFrame.new(0, 2, 0)
	end
	local best = list[math.random(1, #list)]
	local bestScore = -math.huge
	for _, cf in list do
		local nearest = math.huge
		for _, other in Players:GetPlayers() do
			local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
			local enemy = other ~= player and (mode == "FFA" or (other.Team :: any) ~= team)
			if enemy and root and root:IsA("BasePart") then
				nearest = math.min(nearest, (root.Position - cf.Position).Magnitude)
			end
		end
		local score = nearest + math.random() * 5
		if score > bestScore then
			best = cf
			bestScore = score
		end
	end
	return best
end

local function sameTeam(a: Player?, b: Player?): boolean
	if a == nil or b == nil or mode ~= "TDM" then
		return false
	end
	local teamA: Team? = a.Team
	return teamA ~= nil and teamA == b.Team
end

local function canHurt(attacker: CombatService.Combatant, target: CombatService.Combatant): boolean
	if RoundsConfig.FriendlyFire then
		return true
	end
	local a, b = attacker.player, target.player
	if inMatch(a) and inMatch(b) and sameTeam(a, b) then
		return false
	end
	return true
end

------------------------------------------------------------------------
-- Убийства и счёт
------------------------------------------------------------------------

local function refreshLeader()
	local bestName, bestKills = "", 0
	for player, kills in roundKills do
		if kills > bestKills and player.Parent then
			bestName, bestKills = player.DisplayName, kills
		end
	end
	state:SetAttribute("LeaderName", bestName)
	state:SetAttribute("LeaderKills", bestKills)
end

local function onDeath(victim: CombatService.Combatant, lastAttacker: CombatService.Combatant?, lastAttackTime: number)
	local victimPlayer = victim.player
	if not victimPlayer or not inMatch(victimPlayer) then
		return
	end
	local _, deaths = stats(victimPlayer)
	if deaths then
		deaths.Value += 1
	end
	local killer: Player? = nil
	if lastAttacker and now() - lastAttackTime <= RoundsConfig.KillCreditWindow then
		local p = lastAttacker.player
		if p and p ~= victimPlayer and inMatch(p) and not sameTeam(p, victimPlayer) then
			killer = p
		end
	end
	if killer and roundActive then
		local kills = stats(killer)
		if kills then
			kills.Value += 1
		end
		roundKills[killer] = (roundKills[killer] or 0) + 1
		killer:SetAttribute("RoundKills", roundKills[killer])
		local team = killer.Team
		if mode == "TDM" and team then
			state:SetAttribute(scoreKey(team), ((state:GetAttribute(scoreKey(team)) :: number?) or 0) + 1)
		end
		refreshLeader()
	end
	Net.combatFx():FireAllClients({
		k = "Kill",
		killer = if killer then killer.DisplayName else nil,
		killerTeam = if killer and killer.Team and mode == "TDM" then killer.Team.Name else nil,
		victim = victimPlayer.DisplayName,
		victimTeam = if victimPlayer.Team and mode == "TDM" then victimPlayer.Team.Name else nil,
	})
end

local function teamLeader(): (Team?, number, boolean)
	local best: Team? = nil
	local bestScore = -1
	local tie = false
	for _, team in teams do
		local score = (state:GetAttribute(scoreKey(team)) :: number?) or 0
		if score > bestScore then
			best = team
			bestScore = score
			tie = false
		elseif score == bestScore then
			tie = true
		end
	end
	return best, bestScore, tie
end

local function topKills(): number
	local best = 0
	for _, kills in roundKills do
		best = math.max(best, kills)
	end
	return best
end

local function limitReached(): boolean
	if mode == "TDM" then
		local _, score = teamLeader()
		return score >= RoundsConfig.TDMKillLimit
	end
	return topKills() >= RoundsConfig.FFAKillLimit
end

------------------------------------------------------------------------
-- Фазы раунда
------------------------------------------------------------------------

local function setupMatchPlayers()
	for _, player in Players:GetPlayers() do
		player:SetAttribute("RoundKills", 0)
		local kills, deaths = stats(player)
		if kills then
			kills.Value = 0
		end
		if deaths then
			deaths.Value = 0
		end
		if inMatch(player) then
			RoundService.assignTeam(player)
		end
	end
end

local function playPhase()
	table.clear(participants)
	table.clear(roundKills)
	for _, team in teams do
		state:SetAttribute(scoreKey(team), 0)
	end
	state:SetAttribute("Mode", mode)
	state:SetAttribute("Map", mapId)
	state:SetAttribute("KillLimit", if mode == "TDM" then RoundsConfig.TDMKillLimit else RoundsConfig.FFAKillLimit)
	state:SetAttribute("Winner", "")
	refreshLeader()
	setupMatchPlayers()
	state:SetAttribute("State", "Playing")
	state:SetAttribute("EndsAt", now() + RoundsConfig.RoundTime)
	roundActive = true
	RoundService.respawnAll()

	while not limitReached() and now() < ((state:GetAttribute("EndsAt") :: number?) or 0) do
		task.wait(0.25)
	end
	roundActive = false
end

-- Кто победил: в TDM команда, в FFA первое место (при равенстве все лидеры). Ничья = никто.
local function winners(): ({ [Player]: boolean }, string)
	local won: { [Player]: boolean } = {}
	if mode == "TDM" then
		local team, _, tie = teamLeader()
		if tie or not team then
			return won, "Ничья"
		end
		for player in participants do
			if player.Team == team then
				won[player] = true
			end
		end
		return won, team.Name
	end
	local best = topKills()
	if best == 0 then
		return won, "Ничья"
	end
	local names = {}
	for player, kills in roundKills do
		if kills == best and player.Parent then
			won[player] = true
			table.insert(names, player.DisplayName)
		end
	end
	return won, table.concat(names, ", ")
end

local function resultsPhase()
	local won, winnerName = winners()
	state:SetAttribute("Winner", winnerName)

	-- таблица счёта для всех
	local rows = {}
	for player in participants do
		if player.Parent then
			local _, deaths = stats(player)
			table.insert(rows, {
				name = player.DisplayName,
				team = if mode == "TDM" and player.Team then player.Team.Name else nil,
				kills = roundKills[player] or 0,
				deaths = if deaths then deaths.Value else 0,
				won = won[player] == true,
			})
		end
	end
	table.sort(rows, function(a, b)
		return a.kills > b.kills
	end)

	-- награда: (убийства * 5 + бонус) * множитель
	for player in participants do
		if player.Parent then
			local kills = roundKills[player] or 0
			local isWin = won[player] == true
			local killPart = kills * EconomyConfig.KillReward
			local bonus = if isWin then EconomyConfig.WinBonus else EconomyConfig.LossBonus
			local mult = if isWin then EconomyConfig.WinMultiplier else EconomyConfig.LossMultiplier
			local total = (killPart + bonus) * mult
			PlayerData.addCurrency(player, total)
			Net.roundResults():FireClient(player, {
				mode = mode,
				winner = winnerName,
				rows = rows,
				reward = {
					kills = kills,
					won = isWin,
					total = total,
					text = `{killPart} ({killsWord(kills)}) + {bonus} ({if isWin then "победа" else "поражение"}) x{mult} = {total}`,
				},
			})
		end
	end
	-- зрители (меню, тест зона) тоже видят счёт, без награды
	for _, player in Players:GetPlayers() do
		if not participants[player] then
			Net.roundResults():FireClient(player, { mode = mode, winner = winnerName, rows = rows })
		end
	end

	state:SetAttribute("State", "Results")
	state:SetAttribute("EndsAt", now() + RoundsConfig.ResultsTime)
	task.wait(RoundsConfig.ResultsTime)
end

local function votePhase(): string
	table.clear(votes)
	for _, id in RoundsConfig.Maps do
		state:SetAttribute("Votes_" .. id, 0)
	end
	state:SetAttribute("State", "Vote")
	state:SetAttribute("EndsAt", now() + RoundsConfig.VoteTime)
	task.wait(RoundsConfig.VoteTime)

	local counts: { [string]: number } = {}
	for player, id in votes do
		if player.Parent then
			counts[id] = (counts[id] or 0) + 1
		end
	end
	local best = -1
	local leaders = {}
	for _, id in RoundsConfig.Maps do
		local count = counts[id] or 0
		if count > best then
			best = count
			leaders = { id }
		elseif count == best then
			table.insert(leaders, id)
		end
	end
	return leaders[math.random(1, #leaders)]
end

local function onVote(player: Player, id: any)
	if not voteLimiter:allow(player) or state:GetAttribute("State") ~= "Vote" then
		return
	end
	if type(id) ~= "string" or not MapService.exists(id) or not table.find(RoundsConfig.Maps, id) then
		return
	end
	votes[player] = id
	for _, mapName in RoundsConfig.Maps do
		local count = 0
		for _, chosen in votes do
			if chosen == mapName then
				count += 1
			end
		end
		state:SetAttribute("Votes_" .. mapName, count)
	end
end

function RoundService.start()
	state = Instance.new("Folder")
	state.Name = "RoundState"
	state:SetAttribute("Mode", mode)
	state:SetAttribute("Map", mapId)
	state:SetAttribute("State", "Playing")
	state:SetAttribute("EndsAt", 0)
	state.Parent = ReplicatedStorage

	for _, def in RoundsConfig.Teams do
		local team = Instance.new("Team")
		team.Name = def.name
		team.TeamColor = def.color
		team.AutoAssignable = false
		team:SetAttribute("Id", def.id)
		team.Parent = Teams
		table.insert(teams, team)
		state:SetAttribute(scoreKey(team), 0)
	end

	CombatService.canHurt = canHurt
	CombatService.onDeath(onDeath)
	Net.vote().OnServerEvent:Connect(onVote)

	Players.PlayerAdded:Connect(makeLeaderstats)
	for _, player in Players:GetPlayers() do
		makeLeaderstats(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		participants[player] = nil
		roundKills[player] = nil
		votes[player] = nil
		voteLimiter:forget(player)
	end)

	MapService.load(mapId)
	task.spawn(function()
		local modeIndex = 1
		while true do
			MapService.load(mapId)
			playPhase()
			resultsPhase()
			mapId = votePhase()
			modeIndex = modeIndex % #RoundsConfig.Modes + 1
			mode = RoundsConfig.Modes[modeIndex]
		end
	end)
end

-- Для автотестов в Studio: закончить текущую фазу игры сейчас.
function RoundService.endNow()
	state:SetAttribute("EndsAt", now())
end

-- Для автотестов: засчитать убийство игроку (как будто он кого-то убил).
function RoundService.debugCreditKill(player: Player)
	roundKills[player] = (roundKills[player] or 0) + 1
	player:SetAttribute("RoundKills", roundKills[player])
	local team = player.Team
	if mode == "TDM" and team then
		state:SetAttribute(scoreKey(team), ((state:GetAttribute(scoreKey(team)) :: number?) or 0) + 1)
	end
	refreshLeader()
end

return RoundService
