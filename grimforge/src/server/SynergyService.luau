--!strict
-- Синергии на сервере (задача Сн1, Б32, Б33, Б34). Синергия это оружие, в которое слились две легендарки пары.
-- Включает её LevelService при взятии фиолетовой карточки (Enable), числа в Config.Synergies, урон считается от легендарок:
--  «Клинострел»: раз в Cooldown секунд лук стреляет мечом вместо стрелы: летит прямо сквозь всех, урон = урон лука 10-го
--     уровня × DamageMul; каждые WaveEvery студов полёта жёлтая волна радиуса WaveRadius (WaveShare урона меча-снаряда);
--  «Жезл земли»: самонаводящийся каменный конус, взрыв как у метеорита, потом Bounces отскоков к другому врагу; раз в
--     Wall.Cooldown секунд каменная стена у ближайшего врага (враги упираются в неё и обходят), через Life секунд она
--     рассыпается: двойной урон конуса вокруг и замедление;
--  «Адское пламя»: ножи и кольцо канистры живут дальше в своих сервисах (LevelService оставляет им 10-й уровень), здесь только
--     спецатака: раз в Cooldown секунд в зонах огня шипы: урон ножа × DamageMul, замедление и кровотечение.
-- Вид рисует клиент (SynergyFx) по событиям SynFx. Время идёт только в Step: на паузе (соло, экран прокачки) стоит.
-- Урон только врагам (EnemyService.Damage, общий крит Crit.Roll), игрокам никогда.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local ShotService = require(ServerScriptService:WaitForChild("ShotService"))
local Crit = require(ServerScriptService:WaitForChild("Crit"))
local BleedService = require(ServerScriptService:WaitForChild("BleedService"))
local MolotovService = require(ServerScriptService:WaitForChild("MolotovService"))
local BowService = require(ServerScriptService:WaitForChild("BowService"))
local WandService = require(ServerScriptService:WaitForChild("WandService"))
local KnifeService = require(ServerScriptService:WaitForChild("KnifeService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))

local SY = Config.Synergies
local CAP = Config.Levels.WeaponCap

type Blade = {
	id: number,
	origin: Vector3,
	dir: Vector3,
	dist: number,
	nextWave: number,
	damage: number,
	hit: { [number]: boolean },
	src: EnemyService.Src,
}
type Cone = {
	at: number,
	targetId: number,
	lastPos: Vector3,
	left: number, -- сколько отскоков ещё осталось
	hit: { [number]: boolean },
	damage: number,
	radius: number,
	mul: number, -- Пр1: множитель урона предметов стрелявшего (цепочка отскоков его же)
	src: EnemyService.Src,
}
type Wall = { obstacle: EnemyService.Obstacle, endAt: number, center: Vector3, damage: number, src: EnemyService.Src }
type Holder = { last: number, wallLast: number, armedAt: number?, thrownBase: number }

local SynergyService = {}

local holders: { [Player]: { [string]: Holder } } = {}
local blades: { Blade } = {}
local cones: { Cone } = {}
local walls: { Wall } = {}
local remotes: { [string]: RemoteEvent } = {}
local clock = 0
local nextBlade = 0
local rng = Random.new()

function SynergyService.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
end

local function fire(...: any)
	local ev = remotes.SynFx
	if ev then
		ev:FireAllClients(...)
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function liveRoot(player: Player): (BasePart?, Humanoid?)
	if player:GetAttribute("Fallen") then
		return nil, nil
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and hum and hum.Health > 0 then
		return root, hum
	end
	return nil, nil
end

local function toward(root: BasePart, e: EnemyService.Enemy): Vector3
	local d = flat(e.pos - root.Position)
	if d.Magnitude < 1e-3 then
		d = flat(root.CFrame.LookVector)
	end
	return if d.Magnitude > 1e-4 then d.Unit else Vector3.new(0, 0, -1)
end

local function enemiesIn(center: Vector3, radius: number): { number }
	local ids = {}
	local c = flat(center)
	for id, e in EnemyService.All() do
		if (flat(e.pos) - c).Magnitude <= radius + e.radius then
			table.insert(ids, id)
		end
	end
	return ids
end

-- ------------------------------------------------------------ включение

function SynergyService.Enable(player: Player, id: string)
	local list = holders[player]
	if not list then
		list = {}
		holders[player] = list
	end
	list[id] = { last = -math.huge, wallLast = clock, armedAt = nil, thrownBase = MolotovService.Thrown() }
end

function SynergyService.Has(player: Player, id: string): boolean
	local list = holders[player]
	return list ~= nil and list[id] ~= nil
end

function SynergyService.Disable(player: Player, id: string)
	local list = holders[player]
	if list then
		list[id] = nil
	end
end

-- Сн1: только для тестов в Studio: выключить все синергии игрока и убрать то, что летит и стоит
function SynergyService.DisableAll(player: Player)
	holders[player] = nil
	SynergyService.Clear()
end

-- ------------------------------------------------------------ Клинострел

local function bladeDamage(): number
	return (BowService.Stats(CAP)) * SY.SwordBow.DamageMul
end
SynergyService.BladeDamage = bladeDamage

local function shootBlade(player: Player, root: BasePart, dir: Vector3)
	local cfg = SY.SwordBow
	nextBlade += 1
	local origin = flat(root.Position) + Vector3.new(0, root.Position.Y, 0) + dir * Config.Shots.Forward
	table.insert(blades, {
		id = nextBlade,
		origin = origin,
		dir = dir,
		dist = 0,
		nextWave = cfg.WaveEvery,
		damage = bladeDamage() * ItemService.DamageMul(player), -- Пр1: предметы
		hit = {},
		src = { player = player, weapon = "SwordBow" },
	})
	fire("Blade", nextBlade, origin + Vector3.new(0, Config.Shots.Height, 0), dir, cfg.Speed, cfg.Range)
end

local function stepBlades(dt: number)
	local cfg = SY.SwordBow
	for i = #blades, 1, -1 do
		local b = blades[i]
		local prev = b.dist
		b.dist = math.min(cfg.Range, prev + cfg.Speed * dt)
		local side = Vector3.new(-b.dir.Z, 0, b.dir.X)
		local ids = {}
		for id, e in EnemyService.All() do
			if not b.hit[id] then
				local d = flat(e.pos) - flat(b.origin)
				local along = d:Dot(b.dir)
				if
					along >= prev - e.radius
					and along <= b.dist + e.radius
					and math.abs(d:Dot(side)) <= cfg.HitRadius + e.radius
				then
					table.insert(ids, id)
				end
			end
		end
		for _, id in ids do
			b.hit[id] = true
			EnemyService.Damage(id, Crit.Roll(b.damage), b.origin, nil, b.src)
		end
		-- жёлтая волна каждые WaveEvery студов полёта
		while b.nextWave <= b.dist and b.nextWave <= cfg.Range do
			local pos = b.origin + b.dir * b.nextWave
			for _, id in enemiesIn(pos, cfg.WaveRadius) do
				EnemyService.Damage(id, Crit.Roll(b.damage * cfg.WaveShare), pos, nil, b.src)
			end
			fire("Wave", pos, cfg.WaveRadius)
			b.nextWave += cfg.WaveEvery
		end
		if b.dist >= cfg.Range then
			table.remove(blades, i)
		end
	end
end

-- ------------------------------------------------------------ Жезл земли

local function coneStats(): (number, number)
	local damage, radius = WandService.Stats(CAP)
	return damage * SY.EarthWand.DamageMul, radius
end

local function sendCone(from: Vector3, target: EnemyService.Enemy, left: number, hit: { [number]: boolean }, mul: number, src: EnemyService.Src)
	local cfg = SY.EarthWand
	local damage, radius = coneStats()
	damage *= mul -- Пр1: предметы стрелявшего
	local to = target.pos + Vector3.new(0, Config.Fireball.TargetHeight, 0)
	local time = math.max(0.05, (flat(to) - flat(from)).Magnitude / cfg.Speed)
	table.insert(cones, {
		at = clock + time,
		targetId = target.id,
		lastPos = target.pos,
		left = left,
		hit = hit,
		damage = damage,
		radius = radius,
		mul = mul,
		src = src,
	})
	fire("Cone", from, to, time)
end

local function boom(c: Cone)
	local cfg = SY.EarthWand
	local e = EnemyService.Get(c.targetId)
	local center = if e then e.pos else c.lastPos
	c.hit[c.targetId] = true
	for _, id in enemiesIn(center, c.radius) do
		EnemyService.Damage(id, Crit.Roll(c.damage), center, nil, c.src)
	end
	fire("ConeBoom", center, c.radius)
	if c.left > 0 then
		local best: EnemyService.Enemy? = nil
		local bestD = cfg.Find
		for _, other in EnemyService.All() do
			if not c.hit[other.id] then
				local d = (flat(other.pos) - flat(center)).Magnitude
				if d <= bestD then
					best, bestD = other, d
				end
			end
		end
		if best then
			sendCone(center + Vector3.new(0, Config.Fireball.TargetHeight, 0), best, c.left - 1, c.hit, c.mul, c.src)
		end
	end
end

local function stepCones()
	for i = #cones, 1, -1 do
		local c = cones[i]
		if clock >= c.at then
			table.remove(cones, i)
			boom(c)
		else
			local e = EnemyService.Get(c.targetId)
			if e then
				c.lastPos = e.pos
			end
		end
	end
end

local function raiseWall(player: Player, root: BasePart, target: EnemyService.Enemy)
	local w = SY.EarthWand.Wall
	local dir = toward(root, target)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local center = Vector3.new(target.pos.X, root.Position.Y, target.pos.Z)
	local obstacle: EnemyService.Obstacle = { c = center, u = side, v = dir, hu = w.Length / 2, hv = w.Thickness / 2 }
	EnemyService.AddObstacle(obstacle)
	local damage = (coneStats()) * w.CollapseMul * ItemService.DamageMul(player) -- Пр1
	table.insert(walls, { obstacle = obstacle, endAt = clock + w.Life, center = center, damage = damage, src = { player = player, weapon = "EarthWand" } })
	fire("Wall", center, side, dir, w.Length, w.Thickness, w.Height, w.Life, w.Rise)
end

local function stepWalls()
	local w = SY.EarthWand.Wall
	for i = #walls, 1, -1 do
		local wall = walls[i]
		if clock >= wall.endAt then
			table.remove(walls, i)
			EnemyService.RemoveObstacle(wall.obstacle)
			for _, id in enemiesIn(wall.center, w.CollapseRadius) do
				EnemyService.Damage(id, Crit.Roll(wall.damage), wall.center, nil, wall.src)
				EnemyService.Slow(id, w.SlowMul, w.SlowTime)
			end
			fire("WallCollapse", wall.center, w.CollapseRadius)
		end
	end
end

-- ------------------------------------------------------------ Адское пламя

local function spikes(player: Player)
	local cfg = SY.Hellfire
	local zones = MolotovService.FireZones(player)
	if #zones == 0 then
		return false
	end
	local legend = Config.Weapons.Knives.Legend
	local knife = (KnifeService.Stats(CAP))
	local mul = ItemService.DamageMul(player) -- Пр1
	local damage = knife * cfg.DamageMul * mul
	local points: { Vector3 } = {}
	local hit: { [number]: boolean } = {}
	for id, e in EnemyService.All() do
		for _, z in zones do
			if (flat(e.pos) - flat(z.pos)).Magnitude <= z.radius + cfg.Reach + e.radius then
				hit[id] = true
				break
			end
		end
	end
	for id in hit do
		local e = EnemyService.Get(id)
		if e then
			if #points < cfg.Spikes.Max // 2 then
				table.insert(points, e.pos)
			end
			EnemyService.Damage(id, Crit.Roll(damage, legend.Crit), nil, true, { player = player, weapon = "Hellfire" })
			if EnemyService.Get(id) then
				EnemyService.Slow(id, cfg.SlowMul, cfg.SlowTime)
				BleedService.Apply(id, knife * mul * legend.BleedShare, legend.BleedTick, legend.BleedTime, { player = player, weapon = "Hellfire" })
			end
		end
	end
	-- шипы и просто в огне (не только под врагами)
	for _, z in zones do
		for _ = 1, cfg.Spikes.PerZone do
			if #points >= cfg.Spikes.Max then
				break
			end
			local a = rng:NextNumber() * math.pi * 2
			local r = z.radius * math.sqrt(rng:NextNumber())
			table.insert(points, z.pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
		end
	end
	fire("Spikes", points)
	return true
end

-- ------------------------------------------------------------ шаг

function SynergyService.Step(dt: number)
	clock += dt
	stepBlades(dt)
	stepCones()
	stepWalls()
	for player, list in holders do
		if not player.Parent then
			holders[player] = nil
			continue
		end
		local root, hum = liveRoot(player)
		if not root or not hum then
			continue
		end
		local bow = list.SwordBow
		local speed = ItemService.SpeedMul(player) -- Пр1: скорость атаки
		if bow and clock - bow.last >= SY.SwordBow.Cooldown / speed then
			local near = ShotService.EnemiesNear(root.Position, SY.SwordBow.Aim)
			if #near > 0 then
				bow.last = clock
				shootBlade(player, root, toward(root, near[1]))
			end
		end
		local earth = list.EarthWand
		if earth then
			local near = ShotService.EnemiesNear(root.Position, SY.EarthWand.Range)
			if #near > 0 then
				if clock - earth.last >= Config.Weapons.FireWand.Cooldown / speed then
					earth.last = clock
					local start = root.Position + toward(root, near[1]) * Config.Shots.Forward + Vector3.new(0, 1, 0)
					sendCone(start, near[1], SY.EarthWand.Bounces, {}, ItemService.DamageMul(player), { player = player, weapon = "EarthWand" })
				end
				if clock - earth.wallLast >= SY.EarthWand.Wall.Cooldown / speed then
					earth.wallLast = clock
					raiseWall(player, root, near[1])
				end
			end
		end
		local hell = list.Hellfire
		if hell then
			if not hell.armedAt and MolotovService.Thrown() > hell.thrownBase then
				hell.armedAt = clock + SY.Hellfire.Cooldown / speed -- с момента первого броска бутылки
			end
			local at = hell.armedAt
			if at and clock >= at and spikes(player) then
				hell.armedAt = clock + SY.Hellfire.Cooldown / speed
			end
		end
	end
end

function SynergyService.Clear()
	for _, w in walls do
		EnemyService.RemoveObstacle(w.obstacle)
	end
	table.clear(walls)
	fire("Clear")
	table.clear(blades)
	table.clear(cones)
end

Players.PlayerRemoving:Connect(function(p)
	holders[p] = nil
end)

return SynergyService
