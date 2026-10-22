--!strict
-- Килфид ("убийца [оружие] жертва") и счёт убийств/смертей в таблице игроков.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local State = require(Shared.Combat.State)
local Weapons = require(Shared.Config.Weapons)

local CombatService = require(script.Parent.Parent.Combat.CombatService)

local Feed = {}

local function stats(player: Player): (IntValue?, IntValue?)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		return nil, nil
	end
	return ls:FindFirstChild("Убийства") :: IntValue?, ls:FindFirstChild("Смерти") :: IntValue?
end

function Feed.start()
	Players.PlayerAdded:Connect(function(player)
		local ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		local k = Instance.new("IntValue")
		k.Name = "Убийства"
		k.Parent = ls
		local d = Instance.new("IntValue")
		d.Name = "Смерти"
		d.Parent = ls
		ls.Parent = player
	end)
	local feed = Net.event("Feed")
	CombatService.Died:connect(function(victim, killer, zone, weaponId)
		local vName = victim.model:GetAttribute(State.Attr.Name) or victim.model.Name
		local kName = if killer then killer.model:GetAttribute(State.Attr.Name) or killer.model.Name else nil
		local w = if weaponId then Weapons[weaponId] else nil
		feed:FireAllClients({
			killer = kName,
			victim = vName,
			weapon = if w then w.name else nil,
			head = zone == "Head",
			killerTeam = if killer then killer.team else nil,
			victimTeam = victim.team,
			victimUserId = if victim.player then victim.player.UserId else nil,
			killerUserId = if killer and killer.player then killer.player.UserId else nil,
		})
		if victim.player then
			local _, deaths = stats(victim.player)
			if deaths then
				deaths.Value += 1
			end
		end
		if killer and killer.player and killer ~= victim then
			local kills = stats(killer.player)
			if kills then
				kills.Value += 1
			end
		end
	end)
end

return Feed
