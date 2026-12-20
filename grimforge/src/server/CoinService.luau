--!strict
-- Монеты с врагов (задача Мт1, этап 2.8, Б47). Враг умер: с шансом Config.Coins.Drop (по виду врага) на месте смерти
-- лежит монета. Подбирает живой игрок радиусом подбора (как кристаллы опыта, с предметом «Радиус подбора» и улучшением).
-- Б47: подобрал кто-то один, монету получают ВСЕ игроки забега, и упавшие тоже. Монеты идут в RunCoins (Config.Levels.Attr.Coins),
-- оттуда в монеты аккаунта (PlayerData) и в «Монеты за забег» итогов. У каждого свои множители («Сложность», «Монеты»).
-- Босс монетами не роняет: ему Config.Boss.KillCoins (BossService).
-- Клиенту (ReplicatedStorage/CoinRemotes): CoinSpawned (id, место, стоимость), CoinChanged (id, стоимость),
-- CoinPicked (id, игрок), CoinsCleared. Рисует монету клиент (CoinView).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))
local RunPause = require(ServerScriptService:WaitForChild("RunPause"))

local C = Config.Coins

type Coin = { id: number, pos: Vector3, value: number }

local CoinService = {}

local coins: { [number]: Coin } = {}
local count = 0
local nextId = 0
local remotes: { [string]: RemoteEvent } = {}
local dropped = 0 -- выпало монет за забег (для замеров)
local picked = 0

local function fire(name: string, ...: any)
	local ev = remotes[name]
	if ev then
		ev:FireAllClients(...)
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- шанс монеты с врага вида tier (Normal, Elite, Boss)
function CoinService.Chance(tier: string): number
	local forced = Config.Test.CoinChance
	if typeof(forced) == "number" and RunService:IsStudio() then
		return forced
	end
	return (C.Drop :: any)[tier] or C.Drop.Normal
end

-- положить монету в точку; если лежит уже MaxLying, стоимость прибавляется к ближайшей
function CoinService.Spawn(pos: Vector3, value: number)
	dropped += 1
	if count >= C.MaxLying then
		local best: Coin? = nil
		local bestD = math.huge
		for _, c in coins do
			local d = (flat(c.pos) - flat(pos)).Magnitude
			if d < bestD then
				best, bestD = c, d
			end
		end
		if best then
			best.value += value
			fire("CoinChanged", best.id, best.value)
			return
		end
	end
	nextId += 1
	coins[nextId] = { id = nextId, pos = pos, value = value }
	count += 1
	fire("CoinSpawned", nextId, pos, value)
end

-- всем игрокам забега (живым и упавшим) +value монет с их множителями
function CoinService.Share(value: number)
	local attr = Config.Levels.Attr.Coins
	for _, p in Players:GetPlayers() do
		local c = p:GetAttribute(attr)
		p:SetAttribute(attr, (if typeof(c) == "number" then c else 0) + ItemService.Coins(p, value))
	end
end

function CoinService.Count(): number
	return count
end

function CoinService.Dropped(): number
	return dropped
end

function CoinService.Picked(): number
	return picked
end

function CoinService.ResetCounters()
	dropped = 0
	picked = 0
end

function CoinService.Clear()
	coins = {}
	count = 0
	fire("CoinsCleared")
end

function CoinService.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
end

-- подбор: каждый кадр, кроме паузы. Монету берёт ближайший, у кого она в радиусе подбора
function CoinService.Step()
	if RunPause.Is() or count == 0 then
		return
	end
	local roots: { { player: Player, pos: Vector3, radius: number } } = {}
	for _, p in Players:GetPlayers() do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and not p:GetAttribute("Fallen") then
			table.insert(roots, { player = p, pos = flat(root.Position), radius = ItemService.PickupRadius(p) })
		end
	end
	if #roots == 0 then
		return
	end
	local got: { { id: number, player: Player, value: number } } = {}
	for id, c in coins do
		local at = flat(c.pos)
		local best: Player? = nil
		local bestD = math.huge
		for _, r in roots do
			local d = (r.pos - at).Magnitude
			if d <= r.radius and d < bestD then
				best, bestD = r.player, d
			end
		end
		if best then
			table.insert(got, { id = id, player = best, value = c.value })
		end
	end
	for _, g in got do
		coins[g.id] = nil
		count -= 1
		picked += 1
		fire("CoinPicked", g.id, g.player)
		CoinService.Share(g.value)
	end
end

function CoinService.Start()
	local folder = Instance.new("Folder")
	folder.Name = C.Remotes
	for _, name in { "CoinSpawned", "CoinChanged", "CoinPicked", "CoinsCleared" } do
		local ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = folder
		remotes[name] = ev
	end
	folder.Parent = ReplicatedStorage
	EnemyService.SetOnDeath(function(e)
		if math.random() < CoinService.Chance(e.tier) then
			CoinService.Spawn(e.pos, C.Value)
		end
	end)
	Players.PlayerAdded:Connect(function(p)
		for id, c in coins do
			remotes.CoinSpawned:FireClient(p, id, c.pos, c.value)
		end
	end)
end

return CoinService
