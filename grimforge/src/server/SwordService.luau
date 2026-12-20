--!strict
-- Меч на сервере (задача 2.2, Б11). Бьёт раз в Cooldown секунд: все враги, у кого центр в дуге Arc градусов
-- и ближе Range студов (плюс радиус врага). HumanoidRootPart только читаем.
-- П1: направление удара присылает клиент игрока в момент удара на своём экране (SwordAim: единичный вектор по полу),
-- так удар идёт туда, куда аватар смотрит у игрока, даже после быстрого разворота (поворот доходит до сервера позже).
-- Сервер проверяет вектор и перезарядку (Config.Weapons.Sword.Aim). Клиент молчит дольше перезарядки на Grace:
-- сервер бьёт сам туда, куда смотрит HumanoidRootPart. Атрибуты игрока Aim.CooldownAttr и Aim.SizeAttr: клиенту
-- знать, когда бить и какой серп рисовать.
-- Урон через EnemyService.Damage: вспышка, отлёт от игрока, цифра, смерть и кристалл как от палочки.
-- Свои атаки игрокам урон не наносят: урон идёт только врагам. Клиентам: Swing (игрок, направление, размер),
-- серп рисует SwordView. Числа: Config.Weapons.Sword, крит общий (Crit, Config.Player).
-- Лг1: на 10-м уровне (легендарка, Б30) удар ещё пускает волну вперёд по направлению удара: WaveShare урона удара,
-- ширина как у серпа, летит WaveLength студов со скоростью WaveSpeed, проходит сквозь всех, каждого бьёт один раз.
-- Волну рисует клиент (SwordView) по сигналу SwordWave. Время волн идёт только в Step (на паузе стоит).
-- У1: уровень меча у каждого игрока свой (0 = меча нет), ставит LevelService по карточкам. Флаг enabled только для
-- теста в Studio (клавиша H глушит меч, который уже есть).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local Crit = require(ServerScriptService:WaitForChild("Crit"))
local RunPause = require(ServerScriptService:WaitForChild("RunPause"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))

local sword = Config.Weapons.Sword
local aim = sword.Aim

-- pending: направление от клиента, пришло чуть раньше конца перезарядки (ждёт её)
type Holder = { enabled: boolean, level: number, lastSwing: number, pending: Vector3? }
type Wave = { src: EnemyService.Src, origin: Vector3, dir: Vector3, dist: number, length: number, speed: number, half: number, damage: number, hit: { [number]: boolean } }

local SwordService = {}

local holders: { [Player]: Holder } = {}
local remotes: { [string]: RemoteEvent } = {}
local waves: { Wave } = {}

function SwordService.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
end


local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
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

-- цифры удара на уровне level: урон, размер (1 = обычный), перезарядка
function SwordService.Stats(level: number): (number, number, number)
	local damage = sword.Damage + sword.DamagePerLevel * (level - 1)
	local size = 1 + sword.SizeBonusPerStep * count(sword.SizeBonusLevels, level)
	local cooldown = sword.Cooldown * (1 - sword.CooldownBonusPerStep * count(sword.CooldownBonusLevels, level))
	return damage, size, cooldown
end

-- Лг1: на 10-м уровне и выше
local function isLegend(level: number): boolean
	return level >= Config.Levels.WeaponCap
end

-- У1: строки для карточки «было → станет» (ключи подписей в Config.LevelUi.Lines)
function SwordService.Lines(level: number): { { any } }
	local damage, size, cooldown = SwordService.Stats(level)
	return { { "Damage", damage }, { "Size", size }, { "Cooldown", cooldown } }
end

local function holder(player: Player): Holder
	local h = holders[player]
	if not h then
		h = { enabled = true, level = 0, lastSwing = -math.huge }
		holders[player] = h
	end
	return h
end

-- П1: клиенту видно, есть ли меч, его перезарядка и размер удара
local function publish(player: Player, h: Holder)
	if h.level >= 1 and h.enabled then
		local _, size, cooldown = SwordService.Stats(h.level)
		cooldown /= ItemService.SpeedMul(player) -- Пр1: скорость атаки
		player:SetAttribute(aim.CooldownAttr, cooldown)
		player:SetAttribute(aim.SizeAttr, size)
		player:SetAttribute(aim.LegendAttr, if isLegend(h.level) then true else nil) -- Лг1: золотистый серп на своём экране
	else
		player:SetAttribute(aim.CooldownAttr, nil)
		player:SetAttribute(aim.SizeAttr, nil)
		player:SetAttribute(aim.LegendAttr, nil)
	end
end

ItemService.OnChange(function(player: Player)
	local h = holders[player]
	if h then
		publish(player, h) -- Пр1: перезарядка для клиента с учётом скорости атаки
	end
end)

-- только тест в Studio: заглушить и включить
function SwordService.SetEnabled(player: Player, on: boolean)
	local h = holder(player)
	h.enabled = on
	publish(player, h)
end

function SwordService.IsEnabled(player: Player): boolean
	local h = holders[player]
	return h ~= nil and h.enabled
end

-- У1: уровень меча у игрока (0 = нет меча)
function SwordService.SetLevel(player: Player, level: number)
	local h = holder(player)
	h.level = level
	publish(player, h)
end

local halfArcCos = math.cos(math.rad(sword.Arc / 2))

-- look: единичный по полу (от клиента или из root); auto = сервер ударил сам (клиент рисует серп по этому сигналу)
local function swing(player: Player, root: BasePart, h: Holder, look: Vector3, auto: boolean)
	local damage, size = SwordService.Stats(h.level)
	damage *= ItemService.DamageMul(player) -- Пр1: предметы (волна легендарки считается от этого же урона)
	local range = sword.Range * size
	local from = flat(root.Position)
	local hit = {}
	for id, e in EnemyService.All() do
		local d = flat(e.pos) - from
		local dist = d.Magnitude
		if dist <= range + e.radius and (dist < 1e-3 or d.Unit:Dot(look) >= halfArcCos) then
			table.insert(hit, id)
		end
	end
	for _, id in hit do
		EnemyService.Damage(id, Crit.Roll(damage), root.Position, nil, { player = player, weapon = "Sword" })
	end
	local legend = isLegend(h.level)
	local ev = remotes.Swing
	if ev then
		ev:FireAllClients(player, look, size, auto, legend)
	end
	if legend then
		-- Лг1: волна вперёд. Ширина как у серпа: хорда дуги (половина: Range * size * sin(Arc / 2))
		local L = sword.Legend
		local half = range * math.sin(math.rad(sword.Arc / 2)) * L.WaveWidthShare
		table.insert(waves, {
			src = { player = player, weapon = "Sword" },
			origin = from,
			dir = look,
			dist = 0,
			length = L.WaveLength,
			speed = L.WaveSpeed,
			half = half,
			damage = damage * L.WaveShare,
			hit = {},
		})
		local wev = remotes.SwordWave
		if wev then
			wev:FireAllClients(from + Vector3.new(0, root.Position.Y - from.Y, 0), look, L.WaveLength, L.WaveSpeed, half)
		end
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function canSwing(player: Player, h: Holder): boolean
	return h.level >= 1 and h.enabled and not player:GetAttribute("Fallen") and not RunPause.Is()
end

-- П1: клиент просит удар в направлении dir (то, куда аватар смотрит на его экране). Проверка: вектор по полу
-- единичный, меч есть, перезарядка почти прошла (Aim.Early); раньше: просьба пропадает
function SwordService.Request(player: Player, dir: any)
	if typeof(dir) ~= "Vector3" then
		return
	end
	local d = flat(dir)
	local m = d.Magnitude
	if m ~= m or m < 0.9 or m > 1.1 or math.abs(dir.Y) > 0.1 then
		return
	end
	local h = holders[player]
	if not h or not canSwing(player, h) then
		return
	end
	local _, _, cooldown = SwordService.Stats(h.level)
	cooldown /= ItemService.SpeedMul(player)
	local since = os.clock() - h.lastSwing
	if since >= cooldown then
		local root = rootOf(player)
		if root then
			h.lastSwing = os.clock()
			h.pending = nil
			swing(player, root, h, d.Unit, false)
		end
	elseif since >= cooldown * (1 - aim.Early) then
		h.pending = d.Unit
	end
end

local function stepWaves(dt: number)
	for i = #waves, 1, -1 do
		local w = waves[i]
		local prev = w.dist
		w.dist = math.min(w.length, prev + w.speed * dt)
		local side = Vector3.new(-w.dir.Z, 0, w.dir.X)
		local hit = {}
		for id, e in EnemyService.All() do
			if not w.hit[id] then
				local d = flat(e.pos) - w.origin
				local along = d:Dot(w.dir)
				if along >= prev - e.radius and along <= w.dist + e.radius and math.abs(d:Dot(side)) <= w.half + e.radius then
					table.insert(hit, id)
				end
			end
		end
		for _, id in hit do
			w.hit[id] = true
			EnemyService.Damage(id, Crit.Roll(w.damage), w.origin, nil, w.src)
		end
		if w.dist >= w.length then
			table.remove(waves, i)
		end
	end
end

function SwordService.Step(dt: number)
	stepWaves(dt)
	local now = os.clock()
	for player, h in holders do
		if not player.Parent then
			holders[player] = nil
			continue
		end
		if h.level < 1 then
			continue
		end
		local _, _, cooldown = SwordService.Stats(h.level)
		cooldown /= ItemService.SpeedMul(player)
		if not canSwing(player, h) then
			h.pending = nil
			continue
		end
		local since = now - h.lastSwing
		local pending = h.pending
		local root = rootOf(player)
		if not root then
			continue
		end
		if pending and since >= cooldown then
			-- просьба клиента пришла чуть раньше: бьём, как только прошла перезарядка
			h.lastSwing = now
			h.pending = nil
			swing(player, root, h, pending, false)
		elseif since >= cooldown + aim.Grace then
			-- клиент молчит: бьём сами туда, куда смотрит root
			local look = flat(root.CFrame.LookVector)
			if look.Magnitude > 1e-3 then
				h.lastSwing = now
				swing(player, root, h, look.Unit, true)
			end
		end
	end
end

Players.PlayerRemoving:Connect(function(p)
	holders[p] = nil
end)

return SwordService
