--!strict
-- Огненная палочка на сервере (задача 1.9). Сервер решает, когда выстрел, кто цель, кого задел взрыв.
-- Клиентам: Launch (вылет), Retarget (новая цель), Explode (взрыв); полёт и эффекты рисует клиент (WandView)
-- тем же расчётом (WandMath). Свои атаки игрокам урон не наносят никогда: урон идёт только врагам.
-- Числа: Config.Weapons.FireWand, Config.Fireball.
-- У1: уровень палочки у каждого игрока свой (0 = нет), ставит LevelService. Урон и радиус взрыва из уровня,
-- у выстрела запоминаются уровнем того, кто стрелял. Флаг enabled только для теста в Studio (клавиша F).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local WandMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WandMath"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local Crit = require(ServerScriptService:WaitForChild("Crit"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))

type Shot = {
	id: number,
	flight: WandMath.Flight,
	targetId: number?, -- nil: целей нет, летим в последнюю точку
	lastPoint: Vector3,
	damage: number, -- У1: из уровня палочки стрелявшего
	radius: number,
	legend: boolean, -- Лг1: метеорит
	src: EnemyService.Src, -- К2
}
-- Лг1: огненная зона на месте взрыва метеорита
type Zone = { pos: Vector3, radius: number, damage: number, endAt: number, nextTick: number, src: EnemyService.Src }

local WandService = {}

local wand = Config.Weapons.FireWand
local fb = Config.Fireball

type Holder = { enabled: boolean, level: number, lastShot: number }
local holders: { [Player]: Holder } = {}
local shots: { [number]: Shot } = {}
local nextShot = 0
local remotes: { [string]: RemoteEvent } = {}
local zones: { Zone } = {}
local zoneClock = 0 -- секунды, только пока игра не на паузе

function WandService.SetRemotes(r: { [string]: RemoteEvent })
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

local function aimPoint(e: EnemyService.Enemy): Vector3
	return e.pos + Vector3.new(0, fb.TargetHeight, 0)
end

-- ближайший живой враг к точке, не дальше maxDist (nil: любой)
local function nearest(from: Vector3, maxDist: number?): EnemyService.Enemy?
	local best, bestD = nil, maxDist or math.huge
	for _, e in EnemyService.All() do
		local d = (flat(e.pos) - flat(from)).Magnitude
		if d <= bestD then
			best, bestD = e, d
		end
	end
	return best
end

local function count(levels: { number }, level: number): number
	local n = 0
	for _, l in levels do
		if level >= l then
			n += 1
		end
	end
	return n
end

-- У1: цифры на уровне level: урон, радиус взрыва, перезарядка
function WandService.Stats(level: number): (number, number, number)
	local damage = wand.Damage + wand.DamagePerLevel * (level - 1)
	local radius = wand.ExplosionRadius * (1 + wand.RadiusBonusPerStep * count(wand.RadiusBonusLevels, level))
	if level >= Config.Levels.WeaponCap then
		radius *= 1 + wand.Legend.RadiusBonus -- Лг1: метеорит, радиус взрыва +30%
	end
	return damage, radius, wand.Cooldown
end

-- У1: строки для карточки «было → станет» (ключи подписей в Config.LevelUi.Lines)
function WandService.Lines(level: number): { { any } }
	local damage, radius, cooldown = WandService.Stats(level)
	return { { "Damage", damage }, { "Radius", radius }, { "Cooldown", cooldown } }
end

local function holder(player: Player): Holder
	local h = holders[player]
	if not h then
		h = { enabled = true, level = 0, lastShot = -math.huge }
		holders[player] = h
	end
	return h
end

-- только тест в Studio: заглушить и включить
function WandService.SetEnabled(player: Player, on: boolean)
	holder(player).enabled = on
end

-- У1: уровень палочки у игрока (0 = нет палочки)
function WandService.SetLevel(player: Player, level: number)
	holder(player).level = level
end

function WandService.IsEnabled(player: Player): boolean
	local h = holders[player]
	return h ~= nil and h.enabled
end

local function launch(player: Player, root: BasePart, target: EnemyService.Enemy, level: number)
	nextShot += 1
	local o = fb.SpawnOffset
	local start = (root.CFrame * CFrame.new(o[1], o[2], -o[3])).Position
	local point = aimPoint(target)
	local damage, radius = WandService.Stats(level)
	damage *= ItemService.DamageMul(player) -- Пр1: предметы (огонь метеорита считается от этого же урона)
	local shot: Shot = {
		id = nextShot,
		flight = WandMath.New(start, point),
		targetId = target.id,
		lastPoint = point,
		damage = damage,
		radius = radius,
		legend = level >= Config.Levels.WeaponCap,
		src = { player = player, weapon = "FireWand" },
	}
	shots[shot.id] = shot
	fire("Launch", shot.id, start, target.id, shot.flight.arc, shot.legend)
end

local function explode(shot: Shot)
	local center = shot.flight.pos
	shots[shot.id] = nil
	-- урон всем врагам в радиусе (А15), по полу от точки взрыва
	local hit = {}
	for id, e in EnemyService.All() do
		if (flat(e.pos) - flat(center)).Magnitude <= shot.radius then
			table.insert(hit, id)
		end
	end
	for _, id in hit do
		EnemyService.Damage(id, Crit.Roll(shot.damage), center, nil, shot.src) -- М1b: крит общий, у каждого задетого свой бросок
	end
	local zoneTime = 0
	if shot.legend then
		-- Лг1: после взрыва огненная зона того же радиуса: ZoneShare урона метеорита за тик раз в ZoneTick секунд
		local L = wand.Legend
		zoneTime = L.ZoneTime
		table.insert(zones, {
			pos = center,
			radius = shot.radius,
			damage = shot.damage * L.ZoneShare,
			endAt = zoneClock + L.ZoneTime,
			nextTick = zoneClock + L.ZoneTick,
			src = shot.src,
		})
	end
	fire("Explode", shot.id, center, #hit, shot.radius, shot.legend, zoneTime)
end

local function stepZones(dt: number)
	zoneClock += dt
	for i = #zones, 1, -1 do
		local z = zones[i]
		while zoneClock >= z.nextTick and z.nextTick <= z.endAt + 1e-6 do
			z.nextTick += wand.Legend.ZoneTick
			local list = {}
			for id, e in EnemyService.All() do
				if (flat(e.pos) - flat(z.pos)).Magnitude <= z.radius then
					table.insert(list, id)
				end
			end
			for _, id in list do
				EnemyService.Damage(id, Crit.Roll(z.damage), nil, true, z.src) -- огонь на земле не расталкивает толпу
			end
		end
		if zoneClock >= z.endAt then
			table.remove(zones, i)
		end
	end
end

function WandService.Step(dt: number)
	stepZones(dt)
	local now = os.clock()
	-- выстрелы: каждые Cooldown секунд, если есть живой враг ближе Range (А13, А20)
	for player, h in holders do
		if not player.Parent then
			holders[player] = nil
			continue
		end
		-- М1b: пока игрок «пал» (Fallen), палочка не стреляет, как и меч
		if h.level >= 1 and h.enabled and now - h.lastShot >= wand.Cooldown / ItemService.SpeedMul(player) and not player:GetAttribute("Fallen") then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local hum = character and character:FindFirstChildOfClass("Humanoid")
			if root and root:IsA("BasePart") and hum and hum.Health > 0 then
				local target = nearest(root.Position, wand.Range)
				if target then
					h.lastShot = now
					launch(player, root, target, h.level)
				end
			end
		end
	end
	-- полёт: цель умерла, берём врага, ближайшего к самому фаерболу; врагов нет, летим в последнюю точку
	for _, shot in shots do
		local target = shot.targetId and EnemyService.Get(shot.targetId)
		if shot.targetId and not target then
			local other = nearest(shot.flight.pos)
			shot.targetId = other and other.id or nil
			fire("Retarget", shot.id, shot.targetId or 0, shot.lastPoint)
			target = other
		end
		if target then
			shot.lastPoint = aimPoint(target)
		end
		if WandMath.Step(shot.flight, shot.lastPoint, dt) then
			explode(shot)
		end
	end
end

Players.PlayerRemoving:Connect(function(p)
	holders[p] = nil
end)

return WandService
