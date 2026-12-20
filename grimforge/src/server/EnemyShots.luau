--!strict
-- В1 (Б29): стрелы скелетов на сервере. Летят прямо (без доворота), бьют первого игрока, которого коснутся,
-- врагов не трогают. Останавливаются о деревья и камни (те же препятствия, что у врагов) и границу карты.
-- Сервер считает полёт и попадание, клиент рисует (EnemyShotView) по точке вылета, направлению и скорости.
-- Клиентам: EnemyShot (вылет), EnemyShotEnd (стрела исчезла: попала, упёрлась или долетела).
-- На паузе (соло, экран прокачки) стрелы висят: Step ничего не делает. Числа в Config.Enemies.Skeleton.Shoot.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local RunPause = require(ServerScriptService:WaitForChild("RunPause"))

type Arrow = {
	id: number,
	pos: Vector3,
	dir: Vector3, -- по полу, единичный
	speed: number,
	left: number, -- сколько студов ещё может пролететь
	damage: number,
	hitRadius: number,
}

local EnemyShots = {}

local arrows: { [number]: Arrow } = {}
local nextId = 0
local remotes: { [string]: RemoteEvent } = {}
local hurt: ((Player, number) -> boolean)? = nil

function EnemyShots.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
end

-- куда урон игроку (PlayerHealth.Damage): красный край экрана и неуязвимость на экране прокачки там же
function EnemyShots.SetHurt(fn: (Player, number) -> boolean)
	hurt = fn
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

-- скелет e стреляет в точку target (где игрок сейчас)
function EnemyShots.Fire(e: EnemyService.Enemy, target: Vector3)
	local sh = (Config.Enemies :: any)[e.kind].Shoot
	if not sh then
		return
	end
	local d = flat(target - e.pos)
	if d.Magnitude < 1e-3 then
		return
	end
	nextId += 1
	local a: Arrow = {
		id = nextId,
		pos = Vector3.new(e.pos.X, e.pos.Y + sh.Height, e.pos.Z),
		dir = d.Unit,
		speed = sh.Speed,
		left = sh.MaxDistance,
		damage = sh.Damage * e.damageMul, -- В2: рост по минутам и элитный
		hitRadius = sh.ArrowRadius + Config.PlayerHurt.BodyRadius, -- П1: стрела касается тела
	}
	arrows[a.id] = a
	fire("EnemyShot", a.id, a.pos, a.dir, a.speed, a.left)
end

function EnemyShots.Count(): number
	local n = 0
	for _ in arrows do
		n += 1
	end
	return n
end

function EnemyShots.Clear()
	table.clear(arrows)
	fire("EnemyShotsCleared")
end

-- расстояние по полу от точки p до отрезка a-b
local function segDist(a: Vector3, b: Vector3, p: Vector3): number
	local ab = flat(b - a)
	local ap = flat(p - a)
	local len2 = ab:Dot(ab)
	local t = if len2 > 1e-8 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
	return (ap - ab * t).Magnitude
end

function EnemyShots.Step(dt: number)
	if RunPause.Is() or next(arrows) == nil then
		return
	end
	local players = Players:GetPlayers()
	for id, a in arrows do
		local step = math.min(a.speed * dt, a.left)
		local from = a.pos
		local to = from + a.dir * step
		a.left -= step
		local done = false
		-- первый игрок на пути за этот шаг
		for _, p in players do
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and segDist(from, to, root.Position) <= a.hitRadius then
				if hurt and hurt(p, a.damage) then
					done = true
					break
				end
			end
		end
		-- дерево, камень, граница карты: стрела останавливается
		if not done and EnemyService.Blocked(to) then
			done = true
		end
		a.pos = to
		if done or a.left <= 0 then
			arrows[id] = nil
			fire("EnemyShotEnd", id, to)
		end
	end
end

return EnemyShots
