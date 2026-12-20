--!strict
-- Коктейль Молотова на сервере (задача 2.3, У3, дизайн-док «Оружие», Б21). Раз в Cooldown секунд все бутылки уровня
-- падают в свои случайные точки не дальше ThrowRadius от игрока (не ближе MinSpacing друг к другу), даже если
-- врагов нет. Бутылка летит Flight секунд (полёт рисует только клиент, MolotovView), потом ровно в этой точке
-- загорается зона на Life секунд: тик в момент падения и дальше каждые Tick секунд. Каждый тик все враги, у кого
-- центр ближе радиуса зоны плюс радиус врага, получают урон через EnemyService.Damage и Crit.Roll, без отлёта
-- (точку удара не передаём). Решение PM: перекрытые зоны не удваивают урон, один враг получает урон Молотова не
-- чаще одного раза за Tick. Игроков зоны не трогают. Уровни 3, 5, 7, 9: +1 бутылка; 2 и 6: зона +15%.
-- Время своё (clock), растёт только в Step: на паузе (соло, экран прокачки) бутылки висят, зоны не тикают и не гаснут.
-- Лг1: на 10-м уровне (канистра, Б30) вокруг игрока всё время горит огненное кольцо радиуса RingRadius и едет за ним:
-- тик как у бутылок (урон за тик по уровню, раз в Tick, общий lastHit, чтобы в бутылке и в кольце сразу урон не удваивался).
-- Бутылки падают дальше. Клиенту: атрибут игрока RingAttr (радиус кольца, нет = нет кольца).
-- Клиентам: MolotovThrow(id, откуда, куда, время полёта, радиус, время горения).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local Crit = require(ServerScriptService:WaitForChild("Crit"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))

local M = Config.Weapons.Molotov

type Holder = { enabled: boolean, level: number, lastThrow: number, nextRing: number }
type Zone = { pos: Vector3, radius: number, damage: number, landAt: number, endAt: number, nextTick: number, src: EnemyService.Src }

local MolotovService = {}

local holders: { [Player]: Holder } = {}
local zones: { Zone } = {} -- и летящие бутылки (landAt ещё впереди), и горящие зоны
local lastHit: { [number]: number } = {} -- враг: когда последний раз получил урон Молотова
local clock = 0
local nextId = 0
local thrownTotal = 0 -- Сн1: сколько бросков бутылок было всего
local remote: RemoteEvent? = nil
local rng = Random.new()

function MolotovService.SetRemote(ev: RemoteEvent)
	remote = ev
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

-- цифры на уровне level: урон за тик, бутылок за бросок, радиус зоны, перезарядка
function MolotovService.Stats(level: number): (number, number, number, number)
	return M.Damage + M.DamagePerLevel * (level - 1),
		1 + count(M.BottleLevels, level),
		M.Radius * (1 + M.AreaPerStep * count(M.AreaLevels, level)),
		M.Cooldown
end

function MolotovService.Lines(level: number): { { any } }
	local damage, bottles, radius, cooldown = MolotovService.Stats(level)
	return { { "Damage", damage }, { "Bottles", bottles }, { "Fire", radius }, { "Cooldown", cooldown } }
end

local function holder(player: Player): Holder
	local h = holders[player]
	if not h then
		h = { enabled = true, level = 0, lastThrow = -math.huge, nextRing = 0 }
		holders[player] = h
	end
	return h
end

-- Лг1: клиенту видно, горит ли кольцо канистры
local function publishRing(player: Player, h: Holder)
	local on = h.level >= Config.Levels.WeaponCap and h.enabled
	player:SetAttribute(M.RingAttr, if on then M.Legend.RingRadius else nil)
end

function MolotovService.SetLevel(player: Player, level: number)
	local h = holder(player)
	h.level = level
	publishRing(player, h)
end

function MolotovService.SetEnabled(player: Player, on: boolean)
	local h = holder(player)
	h.enabled = on
	publishRing(player, h)
end

function MolotovService.IsEnabled(player: Player): boolean
	local h = holders[player]
	return h ~= nil and h.enabled
end

local function liveBody(player: Player): (BasePart?, Humanoid?)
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

-- n случайных точек по полу в круге радиуса ThrowRadius вокруг center, не ближе MinSpacing друг к другу
-- (если за 30 попыток места не нашлось, берётся последняя попытка)
local function points(center: Vector3, n: number): { Vector3 }
	local out: { Vector3 } = {}
	for _ = 1, n do
		local p = center
		for _ = 1, 30 do
			local a = rng:NextNumber() * math.pi * 2
			local r = M.ThrowRadius * math.sqrt(rng:NextNumber())
			p = center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			local ok = true
			for _, q in out do
				if (q - p).Magnitude < M.MinSpacing then
					ok = false
					break
				end
			end
			if ok then
				break
			end
		end
		table.insert(out, p)
	end
	return out
end

local function throw(player: Player, root: BasePart, hum: Humanoid, level: number)
	local damage, bottles, radius = MolotovService.Stats(level)
	damage *= ItemService.DamageMul(player) -- Пр1: предметы
	-- пол ровный (правило 7): уровень ног игрока
	local feet = root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0)
	local from = root.Position + Vector3.new(0, 1, 0)
	thrownTotal += 1
	for _, p in points(feet, bottles) do
		nextId += 1
		table.insert(zones, {
			pos = p,
			radius = radius,
			damage = damage,
			landAt = clock + M.Flight,
			endAt = clock + M.Flight + M.Life,
			nextTick = clock + M.Flight,
			src = { player = player, weapon = "Molotov" },
		})
		if remote then
			remote:FireAllClients(nextId, from, p, M.Flight, radius, M.Life)
		end
	end
end

-- тик зоны в момент t (время тика по своему расписанию зоны, а не кадра: так и при пропущенных кадрах
-- соседние зоны одного броска делят один тик)
local function burn(z: Zone, t: number)
	local tickGap = M.Tick - 1e-3
	for _, e in EnemyService.All() do
		local d = Vector3.new(e.pos.X - z.pos.X, 0, e.pos.Z - z.pos.Z).Magnitude
		if d <= z.radius + e.radius then
			local last = lastHit[e.id]
			if not last or t - last >= tickGap then
				lastHit[e.id] = t
				EnemyService.Damage(e.id, Crit.Roll(z.damage), nil, true, z.src) -- без точки удара: огонь не расталкивает толпу; В1: урон со временем
			end
		end
	end
end

function MolotovService.Step(dt: number)
	clock += dt
	for player, h in holders do
		if not player.Parent then
			holders[player] = nil
			continue
		end
		if h.level < 1 or not h.enabled then
			continue
		end
		local root, hum = liveBody(player)
		if clock - h.lastThrow >= M.Cooldown / ItemService.SpeedMul(player) then -- Пр1: скорость атаки
			if root and hum then
				h.lastThrow = clock
				throw(player, root, hum, h.level)
			end
		end
		-- Лг1: кольцо канистры: тик, пока игрок жив; на земле под ногами, едет за игроком
		if h.level >= Config.Levels.WeaponCap and root and hum then
			if h.nextRing < clock - M.Tick then
				h.nextRing = clock -- кольцо только что зажглось или игрок вставал: без пропущенных тиков
			end
			while clock >= h.nextRing do
				local feet = root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0)
				burn({ pos = feet, radius = M.Legend.RingRadius, damage = (MolotovService.Stats(h.level)) * ItemService.DamageMul(player), landAt = 0, endAt = 0, nextTick = 0 }, h.nextRing)
				h.nextRing += M.Tick
			end
		end
	end
	for i = #zones, 1, -1 do
		local z = zones[i]
		while clock >= z.nextTick and z.nextTick < z.endAt - 1e-6 do
			burn(z, z.nextTick)
			z.nextTick += M.Tick
		end
		if clock >= z.endAt then
			table.remove(zones, i)
		end
	end
	if #zones == 0 and next(lastHit) then
		table.clear(lastHit)
	end
end

-- Сн1: где сейчас горит огонь игрока (горящие бутылки и кольцо канистры): для шипов «Адского пламени».
-- Бутылки общие на всех (зоны не помнят хозяина), кольцо у каждого своё; кольцо только у player
function MolotovService.FireZones(player: Player): { { pos: Vector3, radius: number } }
	local out = {}
	for _, z in zones do
		if clock >= z.landAt and clock < z.endAt then
			table.insert(out, { pos = z.pos, radius = z.radius })
		end
	end
	local h = holders[player]
	if h and h.level >= Config.Levels.WeaponCap then
		local root, hum = liveBody(player)
		if root and hum then
			local feet = root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0)
			table.insert(out, { pos = feet, radius = M.Legend.RingRadius })
		end
	end
	return out
end

-- Сн1: была ли у игрока хоть одна брошенная бутылка (запуск таймера шипов)
function MolotovService.Thrown(): number
	return thrownTotal
end

-- сколько зон горит сейчас (для замеров)
function MolotovService.Count(): number
	local n = 0
	for _, z in zones do
		if clock >= z.landAt then
			n += 1
		end
	end
	return n
end

Players.PlayerRemoving:Connect(function(p)
	holders[p] = nil
end)

return MolotovService
