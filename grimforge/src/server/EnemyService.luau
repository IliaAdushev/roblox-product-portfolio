--!strict
-- Враги на сервере (задача 1.8). Сервер хранит номер, тип, HP и место каждого врага и решает,
-- куда он идёт и сколько у него HP. Моделей на сервере нет: клиент рисует их сам (EnemyView).
-- Числа: Config.Enemies (HP, скорость, радиус), Config.EnemyMove, Config.Effects.Knockback.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local WaveMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WaveMath"))

local NO_GROWTH: WaveMath.Growth = { HP = 1, Damage = 1, Speed = 1 }
local RunPause = require(script.Parent:WaitForChild("RunPause"))
local FlowGrid = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FlowGrid"))

export type Enemy = {
	id: number,
	kind: string,
	hp: number,
	pos: Vector3,
	speed: number,
	radius: number,
	knockVel: Vector3,
	knockLeft: number,
	slideSign: number, -- Ф2: в какую сторону скользить вдоль препятствия (0: пока не упёрся)
	stuckFor: number, -- Ф2: сколько секунд подряд почти не двигается вдали от игрока
	checkPos: Vector3, -- Ф2: где был при прошлой проверке застревания
	checkLeft: number, -- до следующей проверки, секунд
	holdSide: number, -- после смены стороны скольжения держать её столько секунд
	touchDamage: number, -- 2.2: урон касанием (Config.Enemies.*.TouchDamage)
	touchLeft: number, -- 2.2: через сколько секунд этот враг снова может ударить касанием
	contact: number, -- П1: сколько секунд подряд касается игрока (урон после PlayerHurt.TouchDelay)
	tier: string, -- У1: вид для опыта с кристалла: Normal, Elite, Boss (Config.Enemies.*.Tier, нет = Normal)
	elite: boolean, -- В1: элитный (Config.Elite)
	diveLeft: number, -- В1: водяной под землёй ещё столько секунд (0: на поверхности)
	dived: boolean, -- В1: уже нырял (раз за жизнь)
	shootLeft: number, -- В1: скелет, до готовности выстрела, секунд
	aimLeft: number, -- В1: скелет стоит и целится ещё столько секунд (0: не целится)
	damageMul: number, -- В2: урон стрелы скелета × это (рост по минутам и элитный, Б25)
	maxHp: number, -- В3: HP при появлении (полоса босса, яйца паука)
	heavy: boolean, -- В3: босс, мобы его не двигают (Config.Enemies.*.Heavy)
	stop: number, -- П1: на каком расстоянии от центра игрока останавливается: тело касается тела (radius + BodyRadius)
	dash: Dash?, -- В3: волк замер перед рывком или в рывке
	slowLeft: number?, -- Сн1: замедление ещё столько секунд (синергии)
	phaseNext: number?, -- Ск3: призрак, не раньше этого os.clock() снова исчезает
	slowMul: number?, -- Сн1: множитель скорости, пока идёт замедление (0.6 = минус 40%)
}

-- В3: рывок (волк): стоит hold секунд, потом летит по dir left студов со скоростью speed
export type Dash = {
	dir: Vector3,
	hold: number,
	left: number,
	speed: number,
	damage: number,
	hitRadius: number,
	pushSide: number,
	hit: boolean, -- уже задел игрока в этом рывке
}

-- Ф2: препятствие на полу в виде прямоугольника (вид сверху): центр, две оси и половины сторон
export type Obstacle = {
	c: Vector3,
	u: Vector3,
	v: Vector3,
	hu: number,
	hv: number,
}

local EnemyService = {}

local enemies: { [number]: Enemy } = {}
local count = 0
local nextId = 0
export type Src = { player: Player, weapon: string } -- К2: чей урон и каким оружием (для итогов забега)
local onDamage: { (Src, number) -> () } = {}
local killed = 0 -- В2: сколько врагов убито за всё время (журнал волн)
local frozen = false -- 1.9: только для проверок в Studio, враги стоят на месте

function EnemyService.SetFrozen(on: boolean)
	frozen = on
end

function EnemyService.IsFrozen(): boolean
	return frozen
end

-- куда сообщать клиентам; ставит Enemies.server.luau
local remotes: { [string]: RemoteEvent } = {}

function EnemyService.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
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

-- Ф2: препятствия карты и границы (ставит RunDirector после сборки леса)
local cellSize = Config.EnemyMove.ObstacleCell
local obstacleCells: { [number]: { Obstacle } } = {}
local bounds: { number }? = nil -- minX, maxX, minZ, maxZ
local maxStuck = 0
local recycled = 0
local respawner: ((Enemy) -> Vector3?)? = nil
-- 2.2: кого и на сколько ударить касанием (ставит Enemies.server.luau: урон в PlayerHealth); true = удар засчитан
local toucher: ((Player, number) -> boolean)? = nil
-- У1: кто узнаёт о смерти врага (XpService кладёт кристалл)
local difficulty: (() -> number)? = nil -- Пр1: предмет «Сложность»: множитель HP и урона новых врагов
local onDeath: { (Enemy) -> () } = {} -- В3: несколько слушателей (опыт, боссы)
-- В1: выстрел скелета (EnemyShots): кто стреляет и куда (где игрок в момент выстрела)
local shooter: ((Enemy, Vector3) -> ())? = nil
-- П1: удары рывка волка: попадание засчитано при касании, урон через PlayerHurt.TouchDelay (картинка догоняет)
local lateHits: { { player: Player, damage: number, left: number } } = {}

local function cellKey(ix: number, iz: number): number
	return (ix + 1000) * 4096 + (iz + 1000)
end

local obstacleMargin = 0

local function addObstacle(o: Obstacle, margin: number)
	-- описанный квадрат прямоугольника плюс запас на радиус врага
	local ex = math.abs(o.u.X) * o.hu + math.abs(o.v.X) * o.hv + margin
	local ez = math.abs(o.u.Z) * o.hu + math.abs(o.v.Z) * o.hv + margin
	for ix = math.floor((o.c.X - ex) / cellSize), math.floor((o.c.X + ex) / cellSize) do
		for iz = math.floor((o.c.Z - ez) / cellSize), math.floor((o.c.Z + ez) / cellSize) do
			local k = cellKey(ix, iz)
			local cell = obstacleCells[k]
			if not cell then
				cell = {}
				obstacleCells[k] = cell
			end
			table.insert(cell, o)
		end
	end
end

function EnemyService.SetObstacles(list: { Obstacle }, margin: number)
	obstacleCells = {}
	obstacleMargin = margin
	for _, o in list do
		addObstacle(o, margin)
	end
end

-- Сн1: временная стена синергии «Жезл земли»: враги упираются и обходят её, как камень
function EnemyService.AddObstacle(o: Obstacle)
	addObstacle(o, obstacleMargin)
end

function EnemyService.RemoveObstacle(o: Obstacle)
	for _, cell in obstacleCells do
		local i = table.find(cell, o)
		while i do
			table.remove(cell, i)
			i = table.find(cell, o)
		end
	end
end

-- Сн1: замедление врага на seconds секунд: скорость × mul (не слабее уже идущего)
function EnemyService.Slow(id: number, mul: number, seconds: number)
	local e = enemies[id]
	if e then
		if e.slowLeft and e.slowLeft > 0 and (e.slowMul or 1) < mul then
			e.slowLeft = math.max(e.slowLeft, seconds)
		else
			e.slowMul = mul
			e.slowLeft = seconds
		end
	end
end

-- П2: дворы руин: центр, радиус кольца стен и входы (направление от центра, полуширина створа)
type Yard = { c: Vector3, r: number, s: number, gates: { { dir: Vector3, half: number } } } -- s: радиус статуи с постаментом
local yards: { Yard } = {}

function EnemyService.SetYards(list: { Yard }?)
	yards = list or {}
end

-- куда идти врагу в точке p, если цель goal по другую сторону кольца двора (nil: двора на пути нет).
-- Второе значение true: враг у самого входа (в очереди в створ), это не застревание
local function yardAim(p: Vector3, goal: Vector3): (Vector3?, boolean)
	local Y = Config.EnemyMove.Yard
	for _, y in yards do
		local rp, rg = p - y.c, goal - y.c
		local de, dg = rp.Magnitude, rg.Magnitude
		if de > y.r + Y.Reach then
			continue
		end
		local inE, inG = de < y.r, dg < y.r
		if inE and inG then
			continue
		end
		if not inE and not inG then
			-- оба снаружи, но двор между ними: обойти кольцо по дуге в сторону цели
			local seg = rg - rp
			local t = math.clamp(-rp:Dot(seg) / math.max(seg:Dot(seg), 1e-6), 0, 1)
			if (rp + seg * t).Magnitude > y.r + 1 then
				continue
			end
			local myA, gA = math.atan2(rp.Z, rp.X), math.atan2(rg.Z, rg.X)
			local dd = (gA - myA + math.pi) % (2 * math.pi) - math.pi
			local a = myA + math.sign(dd) * math.min(math.abs(dd), Y.OrbitStep)
			return y.c + Vector3.new(math.cos(a), 0, math.sin(a)) * math.max(de, y.r + Y.Orbit),
				false
		end
		-- вход с самым коротким путём враг -> вход -> цель
		local best, bestCost = nil, math.huge
		for _, g in y.gates do
			local m = y.c + g.dir * y.r
			local cost = (p - m).Magnitude + (m - goal).Magnitude
			if cost < bestCost then
				best, bestCost = g, cost
			end
		end
		if not best then
			return nil, false
		end
		local gd = best.dir
		local along = rp:Dot(gd)
		local lateral = (rp - gd * along).Magnitude
		local inThroat = along > 0 and lateral < best.half
		local nearGate = (p - (y.c + gd * y.r)).Magnitude < Y.Queue
		local myAng = math.atan2(rp.Z, rp.X)
		local gAng = math.atan2(gd.Z, gd.X)
		local diff = (gAng - myAng + math.pi) % (2 * math.pi) - math.pi
		local function arc(step: number, rr: number): Vector3
			local a = myAng + math.sign(diff) * math.min(math.abs(diff), step)
			return y.c + Vector3.new(math.cos(a), 0, math.sin(a)) * rr
		end
		if inE then
			-- изнутри: в створе наружу; вход за статуей: обойти её по кругу; иначе к внутренней точке входа
			if inThroat and along > y.r - Y.Lead - 1 then
				return y.c + gd * (y.r + Y.Orbit), nearGate
			end
			if math.abs(diff) > Y.InnerStep then
				return arc(Y.InnerStep, math.clamp(de, y.s + Y.StatueGap, y.r - Y.Lead)), nearGate
			end
			return y.c + gd * (y.r - Y.Lead), nearGate
		end
		-- снаружи: в створе внутрь
		if inThroat and along < y.r + Y.Orbit + 1 then
			return y.c + gd * (y.r - Y.Lead), true
		end
		-- иначе по дуге в стороне от стен к точке перед входом (у стены не трётся и не упирается в ножку арки)
		local far = math.abs(diff) > Y.OrbitStep
		return arc(Y.OrbitStep, if far then math.max(de, y.r + Y.Orbit) else y.r + Y.Orbit),
			nearGate
	end
	return nil, false
end

function EnemyService.SetBounds(minX: number, maxX: number, minZ: number, maxZ: number)
	bounds = { minX, maxX, minZ, maxZ }
end

-- Ск2 (Б58): карта направлений вокруг стен (склеп). nil = как раньше: враг идёт прямо и скользит вдоль препятствия.
-- Одна общая карта на всех врагов, пересчёт раз в interval секунд от живых игроков; direct: ближе этого к игроку
-- и без стены между ними враг идёт прямо; spawnMax: враг появляется, только если путь до игрока не длиннее
local flow: FlowGrid.Grid? = nil
local flowInterval = 0.3
local flowDirect = 8
local flowSpawnMax = math.huge
local flowLeft = 0
local flowMs = 0 -- сколько мс заняли пересчёты (для замера)
local flowRuns = 0

function EnemyService.SetFlow(grid: FlowGrid.Grid?, interval: number?, direct: number?, spawnMax: number?)
	flow = grid
	flowInterval = interval or 0.3
	flowDirect = direct or 8
	flowSpawnMax = spawnMax or math.huge
	flowLeft = 0
end

-- замер пересчётов карты направлений: сколько раз и сколько мс всего (сброс по желанию)
function EnemyService.FlowStats(reset: boolean?): (number, number)
	local r, ms = flowRuns, flowMs
	if reset then
		flowRuns, flowMs = 0, 0
	end
	return r, ms
end

-- выталкивает круг (pos, r) из препятствий своей клетки; возвращает новое место и препятствие, в которое упёрся
local function resolve(pos: Vector3, r: number): (Vector3, Obstacle?, Vector3?)
	local hitO: Obstacle? = nil
	local hitN: Vector3? = nil
	local cell = obstacleCells[cellKey(math.floor(pos.X / cellSize), math.floor(pos.Z / cellSize))]
	if cell then
		for _, o in cell do
			local d = flat(pos - o.c)
			local lu, lv = d:Dot(o.u), d:Dot(o.v)
			local qu, qv = math.clamp(lu, -o.hu, o.hu), math.clamp(lv, -o.hv, o.hv)
			if qu == lu and qv == lv then
				-- центр внутри: на ближнюю сторону
				local pu, pv = o.hu - math.abs(lu), o.hv - math.abs(lv)
				local n = if pu < pv
					then o.u * (if lu >= 0 then 1 else -1)
					else o.v * (if lv >= 0 then 1 else -1)
				pos += n * ((if pu < pv then pu else pv) + r)
				hitO, hitN = o, n
			else
				local off = o.u * (lu - qu) + o.v * (lv - qv)
				local dist = off.Magnitude
				if dist < r then
					local n = off / dist
					pos += n * (r - dist)
					hitO, hitN = o, n
				end
			end
		end
	end
	local b = bounds
	if b then
		pos = Vector3.new(
			math.clamp(pos.X, b[1] + r, b[2] - r),
			pos.Y,
			math.clamp(pos.Z, b[3] + r, b[4] - r)
		)
	end
	return pos, hitO, hitN
end

-- точка свободна от препятствий (для появления врагов)
function EnemyService.IsFree(pos: Vector3, r: number): boolean
	local p2, o = resolve(pos, r)
	if not (o == nil and (p2 - pos).Magnitude < 1e-3) then
		return false
	end
	-- склеп: точка должна быть на полу, откуда есть путь до игрока не длиннее flowSpawnMax
	local f = flow
	if f and f.Ready() then
		local c = f.Cost(pos.X, pos.Z)
		return c ~= nil and c <= flowSpawnMax
	end
	return true
end

-- путь от точки до ближайшего живого игрока по карте направлений, студов (nil: нет карты или не дойти)
function EnemyService.PathLength(pos: Vector3): number?
	local f = flow
	return if f then f.Cost(pos.X, pos.Z) else nil
end

-- самое долгое «застревание» врага с прошлого сброса (секунды)
function EnemyService.MaxStuck(reset: boolean?): number
	local m = maxStuck
	if reset then
		maxStuck = 0
	end
	return m
end

-- Ф2: сколько раз застрявший враг перенесён на новую точку (с прошлого сброса)
function EnemyService.Recycled(reset: boolean?): number
	local n = recycled
	if reset then
		recycled = 0
	end
	return n
end

-- Ф2: где поставить застрявшего врага заново (RunDirector даёт точку на кольце у ближнего игрока)
function EnemyService.SetRespawner(fn: (Enemy) -> Vector3?)
	respawner = fn
end

-- 2.2: удар касанием (Б10). fn(player, damage) возвращает true, если урон прошёл (игрок не «пал»)
function EnemyService.SetToucher(fn: (Player, number) -> boolean)
	toucher = fn
end

-- У1: смерть врага (после того как он убран из списка)
function EnemyService.SetDifficulty(fn: () -> number)
	difficulty = fn
end

function EnemyService.SetOnDamage(fn: (Src, number) -> ())
	table.insert(onDamage, fn)
end

function EnemyService.SetOnDeath(fn: (Enemy) -> ())
	table.insert(onDeath, fn)
end

-- В1: выстрел скелета (ставит Enemies.server.luau: стрела в EnemyShots)
function EnemyService.SetShooter(fn: (Enemy, Vector3) -> ())
	shooter = fn
end

-- В1: точка в препятствии или за границей карты (стрела скелета останавливается)
function EnemyService.Blocked(pos: Vector3): boolean
	if flow then
		-- склеп (Б58): вражеские выстрелы летят сквозь стены, останавливает только край карты
		local b = bounds
		return b ~= nil and (pos.X < b[1] or pos.X > b[2] or pos.Z < b[3] or pos.Z > b[4])
	end
	return not EnemyService.IsFree(pos, 0.05)
end

-- 2.2: после возрождения враги ближе radius к точке отходят ровно на radius (в ту же сторону)
function EnemyService.PushAway(center: Vector3, radius: number)
	for _, e in enemies do
		local d = flat(e.pos - center)
		if d.Magnitude < radius then
			local dir = if d.Magnitude > 1e-3 then d.Unit else Vector3.new(1, 0, 0)
			e.pos = resolve(Vector3.new(center.X, e.pos.Y, center.Z) + dir * radius, e.radius)
			e.knockLeft = 0
		end
	end
end

-- В3: волк: замереть на hold секунд, потом рывок по dir (направление берётся сейчас, от рывка можно отойти)
function EnemyService.StartDash(id: number, dash: Dash)
	local e = enemies[id]
	if e then
		e.dash = dash
		e.knockLeft = 0
	end
end

-- В3: удар лешего: мобы ближе radius отлетают на push от center (не боссы, не за край карты и не в деревья)
function EnemyService.Shove(center: Vector3, radius: number, push: number)
	for _, e in enemies do
		local d = flat(e.pos - center)
		if not e.heavy and d.Magnitude < radius then
			local dir = if d.Magnitude > 1e-3 then d.Unit else Vector3.new(1, 0, 0)
			e.pos = resolve(e.pos + dir * push, e.radius)
			e.knockLeft = 0
		end
	end
end

-- elite (В1): элитный, если этому виду можно (Config.Enemies.*.CanBeElite), иначе обычный
-- growth: В2 (Б25) рост силы по минуте забега (WaveMath.Growth); нет = как на 0-й минуте
function EnemyService.Spawn(
	kind: string,
	pos: Vector3,
	elite: boolean?,
	growth: WaveMath.Growth?
): number?
	local cfg = (Config.Enemies :: any)[kind]
	if not cfg or count >= Config.EnemyMove.MaxEnemies then
		return nil
	end
	local isElite = elite == true and cfg.CanBeElite == true
	local E = Config.Elite
	local g = growth or NO_GROWTH
	local diff = if difficulty then difficulty() else 1 -- Пр1
	local dmg = (if isElite then E.DamageMul else 1) * g.Damage * diff
	nextId += 1
	local e: Enemy = {
		id = nextId,
		kind = kind,
		hp = cfg.HP * (if isElite then E.HPMul else 1) * g.HP * diff,
		pos = pos,
		speed = cfg.Speed * (if isElite then E.SpeedMul else 1) * g.Speed,
		radius = cfg.Radius * (if isElite then E.Scale else 1),
		knockVel = Vector3.zero,
		knockLeft = 0,
		slideSign = 0,
		stuckFor = 0,
		checkPos = pos,
		checkLeft = Config.EnemyMove.Unstick.Every,
		holdSide = 0,
		touchDamage = (cfg.TouchDamage or 0) * dmg,
		touchLeft = 0,
		contact = 0,
		tier = if isElite then "Elite" else cfg.Tier or "Normal",
		elite = isElite,
		diveLeft = 0,
		dived = false,
		shootLeft = 0,
		aimLeft = 0,
		damageMul = dmg,
		maxHp = 0,
		heavy = cfg.Heavy == true,
		stop = 0,
		dash = nil,
	}
	e.maxHp = e.hp
	e.stop = e.radius + Config.PlayerHurt.BodyRadius
	enemies[e.id] = e
	count += 1
	fire("EnemySpawned", e.id, kind, pos, isElite)
	return e.id
end

-- В1: одна запись таблицы волн. У стайных (Config.Enemies.*.Flock, мыши) это стая вокруг pos, у остальных один враг.
-- Элитная стая: элитная только первая мышь (Config.Elite.WholeFlock = true: все)
function EnemyService.SpawnPack(
	kind: string,
	pos: Vector3,
	elite: boolean?,
	growth: WaveMath.Growth?
): { number }
	local cfg = (Config.Enemies :: any)[kind]
	local n = if cfg and cfg.Flock then cfg.Flock else 1
	local ids = {}
	for i = 1, n do
		local p = pos
		if n > 1 then
			local a = (i / n + math.random() * 0.2) * 2 * math.pi
			p = resolve(
				pos + Vector3.new(math.cos(a), 0, math.sin(a)) * cfg.FlockSpread,
				cfg.Radius
			)
		end
		local id = EnemyService.Spawn(
			kind,
			p,
			elite == true and (i == 1 or Config.Elite.WholeFlock),
			growth
		)
		if id then
			table.insert(ids, id)
		end
	end
	return ids
end

function EnemyService.Get(id: number): Enemy?
	return enemies[id]
end

function EnemyService.All(): { [number]: Enemy }
	return enemies
end

function EnemyService.Count(): number
	return count
end

-- урон: HP уменьшает только сервер; отлёт от точки удара.
-- overTime (В1): урон со временем (огонь Молотова). Он проходит и по нырнувшему водяному, прямой нет
function EnemyService.Damage(id: number, amount: number, fromPos: Vector3?, overTime: boolean?, src: Src?)
	local e = enemies[id]
	if not e then
		return
	end
	if e.diveLeft > 0 and not overTime then
		return -- В1: водяной под землёй, прямой урон не достаёт
	end
	if src then
		local dealt = math.min(amount, e.hp) -- К2: считаем настоящий урон, не лишний сверх HP
		for _, fn in onDamage do
			fn(src, dealt)
		end
	end
	e.hp -= amount
	if e.hp <= 0 then
		enemies[id] = nil
		count -= 1
		killed += 1
		fire("EnemyDied", id, e.pos, amount)
		for _, fn in onDeath do
			fn(e)
		end
		return
	end
	-- Ск3: призрак после урона исчезает (рисует клиент), не чаще Cooldown. Урон по невидимому проходит: проверки нет
	local phase = (Config.Enemies :: any)[e.kind].Phase
	if phase and os.clock() >= (e.phaseNext or 0) then
		e.phaseNext = os.clock() + phase.Cooldown
		fire("EnemyPhase", id)
	end
	-- В1: водяной после первого урона ныряет (раз за жизнь)
	local dive = (Config.Enemies :: any)[e.kind].Dive
	if dive and not e.dived then
		e.dived = true
		e.diveLeft = dive.Time
		e.knockLeft = 0
		fire("EnemyHit", id, amount, e.hp)
		fire("EnemyDive", id, dive.Time)
		return
	end
	local kb = Config.Effects.Knockback
	if fromPos and not (Config.Enemies :: any)[e.kind].NoKnockback then -- В3: боссов оружие не отталкивает
		local away = flat(e.pos - fromPos)
		if away.Magnitude > 1e-3 then
			e.knockVel = away.Unit * (kb.Distance / kb.Time)
			e.knockLeft = kb.Time
		end
	end
	fire("EnemyHit", id, amount, e.hp)
end

-- В2: всего убито (для журнала волн)
function EnemyService.Killed(): number
	return killed
end

function EnemyService.Clear()
	enemies = {}
	count = 0
	table.clear(lateHits)
	fire("EnemiesCleared")
end

local function playerRoots(): { BasePart }
	local list = {}
	for _, p in Players:GetPlayers() do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and not p:GetAttribute("Fallen") then -- К1: лежащих не замечаем
			table.insert(list, root)
		end
	end
	return list
end

function EnemyService.Nearest(pos: Vector3): Enemy?
	local best, bestD = nil, math.huge
	for _, e in enemies do
		local d = (flat(e.pos) - flat(pos)).Magnitude
		if d < bestD then
			best, bestD = e, d
		end
	end
	return best
end

-- шаг движения: прямо к ближайшему игроку, остановка рядом, отлёт от удара, расталкивание
function EnemyService.Step(dt: number)
	if RunPause.Is() then
		return -- У1: соло, открыт экран прокачки: враги стоят и не бьют
	end
	local roots = playerRoots()
	local U = Config.EnemyMove.Unstick
	local fl = flow
	if fl then
		flowLeft -= dt
		if flowLeft <= 0 and #roots > 0 then
			flowLeft = flowInterval
			local t0 = os.clock()
			local sources = {}
			for _, r in roots do
				table.insert(sources, { r.Position.X, r.Position.Z })
			end
			fl.Update(sources)
			flowMs += (os.clock() - t0) * 1000
			flowRuns += 1
		end
	end
	for _, e in enemies do
		if frozen then
			continue
		end
		if e.diveLeft > 0 then
			e.diveLeft -= dt
		end
		local slow = 1
		local sl = e.slowLeft
		if sl and sl > 0 then
			e.slowLeft = sl - dt
			slow = e.slowMul or 1
		end
		if e.shootLeft > 0 then
			e.shootLeft -= dt
		end
		-- В1 (Б29): скелет стоит и целится; время вышло: стреляет туда, где ближний игрок сейчас
		if e.aimLeft > 0 then
			e.aimLeft -= dt
			if e.aimLeft <= 0 and shooter then
				local aim, aimD = nil, math.huge
				for _, r in roots do
					local d = (flat(r.Position) - flat(e.pos)).Magnitude
					if d < aimD then
						aim, aimD = r, d
					end
				end
				if aim then
					shooter(e, aim.Position)
				end
			end
			continue
		end
		-- В3: волк замер (hold), потом рывок по прямой: мобов на пути вбок, игрока задевает один раз,
		-- о дерево или камень рывок кончается
		local dash = e.dash
		if dash then
			if dash.hold > 0 then
				dash.hold -= dt
				continue
			end
			local step = math.min(dash.speed * dt, dash.left)
			local pos, o = resolve(e.pos + dash.dir * step, e.radius)
			e.pos = pos
			dash.left = if o then 0 else dash.left - step
			local side = Vector3.new(-dash.dir.Z, 0, dash.dir.X)
			for _, other in enemies do
				if other ~= e and not other.heavy then
					local d = flat(other.pos - e.pos)
					local need = e.radius + other.radius
					if d.Magnitude < need then
						local sgn = if d:Dot(side) >= 0 then 1 else -1
						other.pos = resolve(
							e.pos
								+ dash.dir * d:Dot(dash.dir)
								+ side * (sgn * (need + dash.pushSide)),
							other.radius
						)
						other.knockLeft = 0
					end
				end
			end
			if not dash.hit and toucher then
				for _, r in roots do
					local p = Players:GetPlayerFromCharacter(r.Parent)
					if p and (flat(r.Position) - flat(e.pos)).Magnitude <= dash.hitRadius then
						table.insert(lateHits, {
							player = p,
							damage = dash.damage,
							left = Config.PlayerHurt.TouchDelay,
						})
						dash.hit = true
						break
					end
				end
			end
			if dash.left <= 0 then
				e.dash = nil
			end
			continue
		end
		if e.knockLeft > 0 then
			local t = math.min(dt, e.knockLeft)
			e.pos += e.knockVel * t
			e.knockLeft -= t
		else
			local target, bestD = nil, math.huge
			for _, r in roots do
				local d = (flat(r.Position) - flat(e.pos)).Magnitude
				if d < bestD then
					target, bestD = r, d
				end
			end
			local sh = (Config.Enemies :: any)[e.kind].Shoot
			if sh and target and e.shootLeft <= 0 and bestD < sh.Range then
				e.aimLeft = sh.Windup
				e.shootLeft = sh.Cooldown
				continue
			end
			if target and bestD > e.stop then
				local goal = flat(target.Position)
				local aim, queued = nil, false
				if #yards > 0 then
					aim, queued = yardAim(flat(e.pos), goal) -- П2: через вход двора
				end
				local dir = ((aim or goal) - flat(e.pos)).Unit
				-- склеп: идём по карте направлений; прямо только вблизи игрока и без стены между ними
				if fl and not aim and fl.Ready() then
					local direct = bestD < flowDirect and fl.Clear(e.pos.X, e.pos.Z, goal.X, goal.Z)
					if not direct then
						local fx, fz = fl.Dir(e.pos.X, e.pos.Z)
						if fx and fz then
							dir = Vector3.new(fx, 0, fz)
						end
					end
				end
				local dive = (Config.Enemies :: any)[e.kind].Dive
				local speed = if e.diveLeft > 0 and dive
					then e.speed * (1 - dive.SpeedCut) * slow
					else e.speed * slow
				local step = math.min(speed * dt, bestD - e.stop)
				local start = e.pos
				local pos, o, n = resolve(e.pos + dir * step, e.radius)
				-- Б5: упёрся лбом (вдоль препятствия почти не продвинулся): идём вбок к ближнему краю
				if o and n and (pos - start):Dot(dir) < step * Config.EnemyMove.Slide then
					local t = Vector3.new(-n.Z, 0, n.X)
					if e.slideSign == 0 then
						local side = flat(start - o.c):Dot(t)
						e.slideSign = if math.abs(side) > 0.1
							then math.sign(side)
							else (if e.id % 2 == 0 then 1 else -1)
					end
					pos = resolve(pos + t * (e.slideSign * step), e.radius)
				elseif not o and e.holdSide <= 0 then
					e.slideSign = 0
				end
				e.pos = pos
				e.holdSide -= dt
				-- застревание: раз в U.Every смотрим, сколько прошёл. Далеко от игрока (в толпе у игрока стоять
				-- нормально) и почти не сдвинулся: скользить в другую сторону; не помогло за U.Recycle: перенести
				e.checkLeft -= dt
				if e.checkLeft <= 0 then
					e.checkLeft += U.Every
					local moved = flat(e.pos - e.checkPos).Magnitude
					e.checkPos = e.pos
					if bestD > Config.EnemyMove.StuckFar and moved < U.MinMove and not queued then
						e.stuckFor += U.Every
						e.slideSign = if e.slideSign == 0
							then (if e.id % 2 == 0 then 1 else -1)
							else -e.slideSign
						e.holdSide = U.HoldSide
						if e.stuckFor > maxStuck then
							maxStuck = e.stuckFor
						end
						local again = if e.stuckFor >= U.Recycle and respawner
							then respawner(e)
							else nil
						if again then
							e.pos = again
							e.checkPos = again
							e.stuckFor = 0
							e.slideSign = 0
							recycled += 1
						end
					else
						e.stuckFor = 0
					end
				end
			end
		end
	end
	-- расталкивание: если два врага ближе суммы радиусов, каждый отходит на половину нахлёста
	local list = {}
	for _, e in enemies do
		table.insert(list, e)
	end
	for i = 1, #list do
		local a = list[i]
		for j = i + 1, #list do
			local b = list[j]
			local d = flat(b.pos - a.pos)
			local need = a.radius + b.radius
			local dist = d.Magnitude
			if dist < need then
				local unit = dist > 1e-3 and d.Unit or Vector3.new(1, 0, 0)
				-- В3: босс (heavy) не сдвигается от мобов, моб отходит на весь нахлёст
				local wa = if a.heavy == b.heavy then 0.5 elseif a.heavy then 0 else 1
				a.pos -= unit * ((need - dist) * wa)
				b.pos += unit * ((need - dist) * (1 - wa))
			end
		end
	end
	-- расталкивание и отлёт не должны загонять врагов в деревья и за стену
	for _, e in list do
		e.pos = resolve(e.pos, e.radius)
	end
	-- 2.2 (Б10): касание. Враг вплотную к игроку бьёт раз в TouchInterval, у каждого свой таймер, общей неуязвимости нет.
	-- Игрока не двигаем и не толкаем (Б9): урон только числом в PlayerHealth
	local hurt = Config.PlayerHurt
	local players = {}
	for _, p in Players:GetPlayers() do
		if not p:GetAttribute("Fallen") then -- К1: лежащего не бьют
			table.insert(players, p)
		end
	end
	for i = #lateHits, 1, -1 do
		local h = lateHits[i]
		h.left -= dt
		if h.left <= 0 then
			table.remove(lateHits, i)
			if h.player.Parent and toucher then
				toucher(h.player, h.damage)
			end
		end
	end
	for _, e in list do
		local reach = e.stop + hurt.TouchMargin -- П1: тело врага касается тела аватара (плюс маленький запас)
		if e.touchLeft > 0 then
			e.touchLeft -= dt
		end
		if e.touchDamage <= 0 or not toucher then
			continue
		end
		-- П1: кого касается сейчас; урон, только если касается подряд TouchDelay (картинка успевает догнать сервер)
		local first: Player? = nil
		local many = false
		for _, p in players do
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if
				root
				and root:IsA("BasePart")
				and (flat(root.Position) - flat(e.pos)).Magnitude <= reach
			then
				if first then
					many = true
					break
				end
				first = p
			end
		end
		e.contact = if first then e.contact + dt else 0
		if first and e.touchLeft <= 0 and e.contact >= hurt.TouchDelay then
			if toucher(first, e.touchDamage) then
				e.touchLeft = hurt.TouchInterval
			elseif many then
				-- первый не принял урон (пал или неуязвим): следующий из касающихся
				for _, p in players do
					local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
					if
						p ~= first
						and root
						and root:IsA("BasePart")
						and (flat(root.Position) - flat(e.pos)).Magnitude <= reach
					then
						if toucher(p, e.touchDamage) then
							e.touchLeft = hurt.TouchInterval
							break
						end
					end
				end
			end
		end
	end
end

-- положения всех врагов одним плоским списком: id, x, z, id, x, z...
function EnemyService.Snapshot(): { number }
	local out = {}
	for id, e in enemies do
		table.insert(out, id)
		table.insert(out, math.round(e.pos.X * 100) / 100)
		table.insert(out, math.round(e.pos.Z * 100) / 100)
	end
	return out
end

return EnemyService
