--!strict
-- Кристаллы опыта и общий уровень забега (задача 2.3, У1, Б16, Б17).
-- Враг умер: на месте смерти лежит кристалл (опыт по виду врага, Config.Xp.CrystalValue), пока его не подберут.
-- Подбирает живой игрок (не «пал») ближе Config.Player.PickupRadius; если таких несколько, ближайший.
-- Опыт общий на весь забег: атрибуты TeamLevel, TeamXp, TeamXpNeed на ReplicatedStorage (Config.Xp.Attr).
-- До следующего уровня NeedBase + NeedPerLevel × (уровень - 1), × CoopMultiplier по числу игроков в момент
-- начала уровня. Кристаллов на карте не больше MaxCrystals: опыт лишнего прибавляется к ближайшему лежащему.
-- Клиенту: CrystalSpawned (id, место, опыт), CrystalChanged (id, опыт), CrystalPicked (id, игрок), CrystalsCleared.
-- Рисует и анимирует кристаллы клиент (EnemyView).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local RunPause = require(ServerScriptService:WaitForChild("RunPause"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))

local X = Config.Xp
local A = X.Attr

type Crystal = { id: number, pos: Vector3, value: number }

local XpService = {}

local crystals: { [number]: Crystal } = {}
local count = 0
local nextId = 0
local remotes: { [string]: RemoteEvent } = {}
local onLevelUp: ((number) -> ())? = nil
local leveled = false -- первый уровень уже взят (до него нужный опыт пересчитывается, пока заходят игроки)

local function fire(name: string, ...: any)
	local ev = remotes[name]
	if ev then
		ev:FireAllClients(...)
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Б17: множитель по числу игроков в забеге
function XpService.Multiplier(players: number): number
	local m = X.CoopMultiplier
	return m[math.clamp(players, 1, #m)]
end

-- Б16, Б17: сколько опыта нужно с уровня level до следующего при таком числе игроков
function XpService.Need(level: number, players: number): number
	return math.ceil((X.NeedBase + X.NeedPerLevel * (level - 1)) * XpService.Multiplier(players))
end

local function setNeed()
	local level = ReplicatedStorage:GetAttribute(A.Level) :: number
	ReplicatedStorage:SetAttribute(A.Need, XpService.Need(level, RunPause.PlayerCount()))
end

-- опыт в общий котёл; если хватило на несколько уровней, каждый уровень отдельно (LevelService ставит их в очередь)
local totalXp = 0 -- В2: опыта получено за весь забег (журнал волн)

-- В2: всего опыта за забег
function XpService.Total(): number
	return totalXp
end

function XpService.Add(amount: number)
	totalXp += amount
	local xp = (ReplicatedStorage:GetAttribute(A.Xp) :: number) + amount
	local level = ReplicatedStorage:GetAttribute(A.Level) :: number
	local need = ReplicatedStorage:GetAttribute(A.Need) :: number
	while xp >= need do
		xp -= need
		level += 1
		leveled = true
		need = XpService.Need(level, RunPause.PlayerCount()) -- число игроков в момент начала нового уровня
		ReplicatedStorage:SetAttribute(A.Level, level)
		ReplicatedStorage:SetAttribute(A.Need, need)
		if onLevelUp then
			onLevelUp(level)
		end
	end
	ReplicatedStorage:SetAttribute(A.Xp, xp)
end

function XpService.SetOnLevelUp(fn: (number) -> ())
	onLevelUp = fn
end

function XpService.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
end

-- кристалл в точке; если на карте уже MaxCrystals, опыт уходит ближайшему лежащему (игрок ничего не теряет)
function XpService.Drop(pos: Vector3, value: number)
	if count >= X.MaxCrystals then
		local best, bestD = nil, math.huge
		for _, c in crystals do
			local d = (flat(c.pos) - flat(pos)).Magnitude
			if d < bestD then
				best, bestD = c, d
			end
		end
		if best then
			best.value += value
			fire("CrystalChanged", best.id, best.value)
			return
		end
	end
	nextId += 1
	local c: Crystal = { id = nextId, pos = pos, value = value }
	crystals[c.id] = c
	count += 1
	fire("CrystalSpawned", c.id, pos, value)
end

function XpService.Count(): number
	return count
end

-- лежащий опыт целиком (для проверок)
function XpService.Lying(): number
	local sum = 0
	for _, c in crystals do
		sum += c.value
	end
	return sum
end

function XpService.Clear()
	crystals = {}
	count = 0
	fire("CrystalsCleared")
end

-- подбор: каждый кадр, кроме паузы
function XpService.Step()
	if RunPause.Is() or count == 0 then
		return
	end
	local roots: { { player: Player, pos: Vector3, radius: number } } = {}
	for _, p in Players:GetPlayers() do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and not p:GetAttribute("Fallen") then
			table.insert(roots, { player = p, pos = flat(root.Position), radius = ItemService.PickupRadius(p) }) -- Пр1: радиус подбора игрока
		end
	end
	if #roots == 0 then
		return
	end
	local picked = {}
	for id, c in crystals do
		local at = flat(c.pos)
		local best, bestD = nil, math.huge
		for _, r in roots do
			local d = (r.pos - at).Magnitude
			if d <= r.radius and d < bestD then
				best, bestD = r.player, d
			end
		end
		if best then
			table.insert(picked, { id = id, player = best, value = c.value })
		end
	end
	if #picked == 0 then
		return
	end
	local total = 0
	for _, p in picked do
		crystals[p.id] = nil
		count -= 1
		total += p.value * ItemService.XpMul(p.player) -- Пр1: «Сложность» даёт больше опыта
		fire("CrystalPicked", p.id, p.player)
	end
	XpService.Add(total)
end

function XpService.Start()
	ReplicatedStorage:SetAttribute(A.Level, 1)
	ReplicatedStorage:SetAttribute(A.Xp, 0)
	setNeed()
	-- до первого уровня игроки ещё заходят на сервер: нужный опыт первого уровня по их числу сейчас
	local function recount()
		if not leveled then
			setNeed()
		end
	end
	Players.PlayerAdded:Connect(function(p)
		recount()
		for id, c in crystals do
			remotes.CrystalSpawned:FireClient(p, id, c.pos, c.value)
		end
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(recount)
	end)
	EnemyService.SetOnDeath(function(e)
		XpService.Drop(e.pos, (X.CrystalValue :: any)[e.tier] or X.CrystalValue.Normal)
	end)
end

return XpService
