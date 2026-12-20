--!strict
-- Сундуки на карте (задача Пр1, этап 2.6, Б35, Б36). Враг умер: с шансом Config.Chests.Drop (по виду врага, × удача)
-- на месте смерти появляется сундук. Подбирает живой игрок радиусом подбора (как кристаллы опыта, с предметом «Радиус
-- подбора»). Сундук исчезает, и у каждого игрока забега открывается свой экран сундука (LevelService.OnChest, Б35).
-- Клиенту: ChestSpawned (id, место), ChestPicked (id, игрок), ChestsCleared. Рисует сундук клиент (ChestView).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))
local RunPause = require(ServerScriptService:WaitForChild("RunPause"))

local C = Config.Chests

type Chest = { id: number, pos: Vector3 }

local ChestService = {}

local chests: { [number]: Chest } = {}
local count = 0
local nextId = 0
local remotes: { [string]: RemoteEvent } = {}
local onOpen: ((Player) -> ())? = nil
local dropped = 0 -- всего выпало за забег (для замеров)
local opened = 0

function ChestService.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
end

-- вызывается, когда сундук подобран: игрок, который подобрал
function ChestService.SetOnOpen(fn: (Player) -> ())
	onOpen = fn
end

local function fire(name: string, ...: any)
	local ev = remotes[name]
	if ev then
		ev:FireAllClients(...)
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- шанс сундука с врага вида tier (Normal, Elite, Boss) с учётом удачи (Б36: шанс × (1 + 0.05 × штук))
function ChestService.Chance(tier: string): number
	local forced = Config.Test.ChestChance
	local base = (C.Drop :: any)[tier] or C.Drop.Normal
	if typeof(forced) == "number" and RunService:IsStudio() then
		base = forced
	end
	return math.min(1, base * ItemService.ChestMul())
end

-- положить сундук в точку (выпадение и тест)
function ChestService.Spawn(pos: Vector3, force: boolean?): number?
	if count >= C.MaxLying and not force then
		return nil
	end
	nextId += 1
	chests[nextId] = { id = nextId, pos = pos }
	count += 1
	dropped += 1
	fire("ChestSpawned", nextId, pos)
	return nextId
end

function ChestService.Count(): number
	return count
end

function ChestService.Dropped(): number
	return dropped
end

function ChestService.Opened(): number
	return opened
end

function ChestService.ResetCounters()
	dropped = 0
	opened = 0
end

function ChestService.Clear()
	chests = {}
	count = 0
	fire("ChestsCleared")
end

-- подбор: каждый кадр, кроме паузы. Сундук берёт ближайший из тех, у кого он в радиусе подбора
function ChestService.Step()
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
	local picked: { { id: number, player: Player } } = {}
	for id, c in chests do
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
			table.insert(picked, { id = id, player = best })
		end
	end
	for _, p in picked do
		chests[p.id] = nil
		count -= 1
		opened += 1
		fire("ChestPicked", p.id, p.player)
		if onOpen then
			onOpen(p.player)
		end
	end
end

function ChestService.Start()
	EnemyService.SetOnDeath(function(e)
		if math.random() < ChestService.Chance(e.tier) then
			ChestService.Spawn(e.pos, e.tier == "Boss")
		end
	end)
	Players.PlayerAdded:Connect(function(p)
		for id, c in chests do
			if remotes.ChestSpawned then
				remotes.ChestSpawned:FireClient(p, id, c.pos)
			end
		end
	end)
end

return ChestService
