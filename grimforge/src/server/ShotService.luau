--!strict
-- Снаряды лука, метательных ножей (задача 2.3, У2) и шары водяной палочки (У3) на сервере. Сервер решает полёт (ShotMath), попадания и урон.
-- Клиентам: ShotLaunch (вылет), ShotRetarget (новая цель стрелы), ShotEnd (снаряд кого-то задел и исчез).
-- Полёт рисует клиент (ShotView) тем же расчётом; позицию каждый кадр не шлём.
-- Попадание: снаряд бьёт первого врага на своём пути за этот шаг (отрезок от старого места до нового, по полу);
-- с пробиванием проходит сквозь и бьёт следующего. Один снаряд бьёт одного врага не больше одного раза.
-- Урон только врагам (EnemyService.Damage, общий крит Crit.Roll), игрокам никогда.
-- Чтобы не перебирать всех врагов для каждого снаряда, раз в шаг враги раскладываются по сетке Config.Shots.GridCell.
-- На паузе (соло, экран прокачки) Step не вызывается (Weapons.server): снаряды висят.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ShotMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShotMath"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local Crit = require(ServerScriptService:WaitForChild("Crit"))

local S = Config.Shots

export type Options = {
	damage: number,
	targetId: number?, -- стрела: к кому доворачивать (nil: прямо)
	turn: number, -- градусов в секунду (0: прямо)
	grow: number?, -- У3: доворот растёт на столько градусов в секунду за секунду полёта (водяной шар)
	pierce: number, -- сквозь скольких врагов пройти (0: бьёт первого и исчезает)
	-- Лг1 (легендарки): свой шанс крита, отскоки (left раз к ближайшему другому врагу в find студах, полный урон),
	-- что сделать с врагом после попадания (кровотечение ножей), кого этот снаряд уже бил (передаётся при отскоке)
	crit: number?,
	bounce: { left: number, find: number }?,
	onHit: ((number) -> ())?,
	hit: { [number]: boolean }?,
	src: EnemyService.Src?, -- К2: чей снаряд (итоги забега)
}

type Shot = {
	id: number,
	kind: string, -- "Arrow", "Knife" или "Water"
	flight: ShotMath.Flight,
	targetId: number?,
	damage: number,
	pierce: number,
	radius: number,
	hit: { [number]: boolean },
	speed: number,
	turn: number, -- как в Options (градусов в секунду)
	grow: number,
	crit: number?,
	bounce: { left: number, find: number }?,
	onHit: ((number) -> ())?,
	src: EnemyService.Src?,
}

local ShotService = {}

local shots: { [number]: Shot } = {}
local nextId = 0
local live = 0
local remotes: { [string]: RemoteEvent } = {}

function ShotService.SetRemotes(r: { [string]: RemoteEvent })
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

-- ближайший живой враг к точке по полу (nil: врагов нет)
local function nearest(from: Vector3): EnemyService.Enemy?
	local best, bestD = nil, math.huge
	local f = flat(from)
	for _, e in EnemyService.All() do
		local d = (flat(e.pos) - f).Magnitude
		if d < bestD then
			best, bestD = e, d
		end
	end
	return best
end

-- враги не дальше range от точки, от ближнего к дальнему
function ShotService.EnemiesNear(from: Vector3, range: number): { EnemyService.Enemy }
	local list = {}
	local dist: { [EnemyService.Enemy]: number } = {}
	local f = flat(from)
	for _, e in EnemyService.All() do
		local d = (flat(e.pos) - f).Magnitude
		if d <= range then
			table.insert(list, e)
			dist[e] = d
		end
	end
	table.sort(list, function(a, b)
		return dist[a] < dist[b]
	end)
	return list
end

-- вылет одного снаряда: start в воздухе, dir по полу
function ShotService.Launch(kind: string, start: Vector3, dir: Vector3, speed: number, range: number, o: Options): number
	nextId += 1
	local shot: Shot = {
		id = nextId,
		kind = kind,
		flight = ShotMath.New(start, dir, speed, range, o.turn, o.grow),
		targetId = o.targetId,
		damage = o.damage,
		pierce = o.pierce,
		radius = (S.Radius :: any)[kind] or 0.5,
		hit = if o.hit then table.clone(o.hit) else {},
		speed = speed,
		turn = o.turn,
		grow = o.grow or 0,
		crit = o.crit,
		bounce = o.bounce,
		onHit = o.onHit,
		src = o.src,
	}
	shots[shot.id] = shot
	live += 1
	fire("ShotLaunch", shot.id, kind, start, shot.flight.dir, speed, range, o.turn, o.targetId or 0, o.grow or 0)
	return shot.id
end

function ShotService.Count(): number
	return live
end

-- ---------------------------------------------------------------- сетка врагов (раз в шаг)

local cell = S.GridCell
local grid: { [number]: { EnemyService.Enemy } } = {}
local maxEnemyRadius = 0

local function key(ix: number, iz: number): number
	return (ix + 32768) * 65536 + (iz + 32768)
end

local function buildGrid()
	table.clear(grid)
	maxEnemyRadius = 0
	for _, e in EnemyService.All() do
		local k = key(math.floor(e.pos.X / cell), math.floor(e.pos.Z / cell))
		local list = grid[k]
		if not list then
			list = {}
			grid[k] = list
		end
		table.insert(list, e)
		if e.radius > maxEnemyRadius then
			maxEnemyRadius = e.radius
		end
	end
end

-- доля пути t (0..1) на отрезке a-b, где ближе всего к точке p, и расстояние по полу
local function closest(a: Vector3, b: Vector3, p: Vector3): (number, number)
	local ab = flat(b - a)
	local ap = flat(p - a)
	local len2 = ab:Dot(ab)
	local t = if len2 > 1e-8 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
	return t, (ap - ab * t).Magnitude
end

type Hit = { t: number, e: EnemyService.Enemy }

-- Лг1: отскок: после попадания в врага e в точке point снаряд летит дальше к ближайшему другому врагу в find студах
-- (кого он уже бил, того не берёт). Полёт новый, дальности осталось столько же, сколько было (не меньше 1.5 find)
local function rebound(shot: Shot, point: Vector3, e: EnemyService.Enemy)
	local b = shot.bounce
	if not b or b.left <= 0 then
		return
	end
	local best: EnemyService.Enemy? = nil
	local bestD = b.find
	for _, other in EnemyService.All() do
		if not shot.hit[other.id] then
			local d = (flat(other.pos) - flat(e.pos)).Magnitude
			if d <= bestD then
				best, bestD = other, d
			end
		end
	end
	if not best then
		return
	end
	local dir = flat(best.pos - point)
	if dir.Magnitude < 1e-3 then
		dir = flat(best.pos - e.pos)
	end
	if dir.Magnitude < 1e-3 then
		return
	end
	ShotService.Launch(shot.kind, point, dir.Unit, shot.speed, math.max(shot.flight.range - shot.flight.traveled, b.find * 1.5), {
		damage = shot.damage,
		targetId = best.id,
		turn = if shot.turn > 0 then shot.turn else 150,
		grow = shot.grow,
		pierce = 0,
		crit = shot.crit,
		bounce = { left = b.left - 1, find = b.find },
		onHit = shot.onHit,
		hit = shot.hit,
		src = shot.src,
	})
end

local function hitsOnSegment(shot: Shot, a: Vector3, b: Vector3): { Hit }
	local pad = shot.radius + maxEnemyRadius
	local x0 = math.floor((math.min(a.X, b.X) - pad) / cell)
	local x1 = math.floor((math.max(a.X, b.X) + pad) / cell)
	local z0 = math.floor((math.min(a.Z, b.Z) - pad) / cell)
	local z1 = math.floor((math.max(a.Z, b.Z) + pad) / cell)
	local out: { Hit } = {}
	for ix = x0, x1 do
		for iz = z0, z1 do
			local list = grid[key(ix, iz)]
			if list then
				for _, e in list do
					if not shot.hit[e.id] then
						local t, d = closest(a, b, e.pos)
						if d <= e.radius + shot.radius then
							table.insert(out, { t = t, e = e })
						end
					end
				end
			end
		end
	end
	table.sort(out, function(p, q)
		return p.t < q.t
	end)
	return out
end

local function remove(shot: Shot)
	if shots[shot.id] then
		shots[shot.id] = nil
		live -= 1
	end
end

local rebounds: { () -> () } = {} -- Лг1: отскоки запускаются после обхода всех снарядов (таблицу при обходе не дополняем)

function ShotService.Step(dt: number)
	if live == 0 then
		return
	end
	buildGrid()
	for _, shot in shots do
		-- стрела: цель умерла, доворачиваем к врагу, ближайшему к самой стреле; врагов нет, летим прямо
		local target: Vector3? = nil
		if shot.targetId then
			local e = EnemyService.Get(shot.targetId)
			if not e then
				local other = nearest(shot.flight.pos)
				shot.targetId = other and other.id or nil
				fire("ShotRetarget", shot.id, shot.targetId or 0)
				e = other
			end
			target = e and e.pos
		end
		local from, done = ShotMath.Step(shot.flight, target, dt)
		local ended = false
		for _, h in hitsOnSegment(shot, from, shot.flight.pos) do
			local e = EnemyService.Get(h.e.id) -- мог умереть от другого снаряда в этом же шаге
			if e then
				shot.hit[e.id] = true
				EnemyService.Damage(e.id, Crit.Roll(shot.damage, shot.crit), from, nil, shot.src)
				if shot.onHit then
					shot.onHit(e.id)
				end
				if shot.pierce > 0 then
					shot.pierce -= 1
				else
					local point = from:Lerp(shot.flight.pos, h.t)
					remove(shot)
					fire("ShotEnd", shot.id, point)
					ended = true
					table.insert(rebounds, function()
						rebound(shot, point, e)
					end)
					break
				end
			end
		end
		if done and not ended then
			remove(shot) -- пролетел дальность: клиент убирает его сам по тому же расчёту
		end
	end
	for _, go in rebounds do
		go()
	end
	table.clear(rebounds)
end

function ShotService.Clear()
	table.clear(shots)
	live = 0
end

return ShotService
