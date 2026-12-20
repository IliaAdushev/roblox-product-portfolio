--!strict
-- Самонаводящееся оружие на сервере: лук (У2) и водяная палочка (У3). Одинаковое правило из дизайн-дока: раз в
-- Cooldown секунд, если есть враг ближе Range, снаряд летит в ближайшего к игроку и доворачивает к нему
-- (ShotService, ShotMath, TurnRate; у водяного шара ещё TurnGrow и время жизни Life). Цель умерла: снаряд берёт
-- ближайшего к себе (это делает ShotService). На уровнях из списка (лук ArrowLevels, палочка BallLevels) +1 снаряд.
-- Куда летят лишние (Б22, MultiMode в Config.Weapons.<оружие>):
--   "Spread": каждый в своего врага по очереди через SpreadDelay (первый в ближайшего, второй во второго...),
--             врагов меньше, чем снарядов: лишние в ближайшего;
--   "Fan": все разом веером в сторону ближайшего, FanAngle между соседними (FanHoming: доворачивают ли).
-- Уровень у каждого игрока свой (0 = оружия нет), ставит LevelService. Время перезарядки и залпа идёт только
-- в Step: на паузе (соло, экран прокачки) Step не вызывается, перезарядка стоит. Пока игрок «пал», оружие молчит.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ShotMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShotMath"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local ShotService = require(ServerScriptService:WaitForChild("ShotService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))

local S = Config.Shots

export type Spec = {
	cfg: any, -- Config.Weapons.Bow или WaterWand
	weapon: string, -- К2: id оружия для итогов ("Bow", "WaterWand")
	kind: string, -- вид снаряда для ShotService и клиента: "Arrow", "Water"
	levelsKey: string, -- ключ списка уровней «+1 снаряд» в cfg
	lineKey: string, -- подпись числа снарядов на карточке (Config.LevelUi.Lines)
}

local HomingWeapon = {}

local function count(levels: { number }, level: number): number
	local n = 0
	for _, l in levels do
		if level >= l then
			n += 1
		end
	end
	return n
end

local function liveRoot(player: Player): BasePart?
	if player:GetAttribute("Fallen") then
		return nil
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and hum and hum.Health > 0 then
		return root
	end
	return nil
end

-- направление по полу от игрока на врага, длина 1 (враг в самом игроке: куда смотрит игрок)
local function toward(root: BasePart, e: EnemyService.Enemy): Vector3
	local d = e.pos - root.Position
	local f = Vector3.new(d.X, 0, d.Z)
	if f.Magnitude < 1e-3 then
		local look = root.CFrame.LookVector
		f = Vector3.new(look.X, 0, look.Z)
	end
	return if f.Magnitude > 1e-4 then f.Unit else Vector3.new(0, 0, -1)
end

function HomingWeapon.New(spec: Spec)
	local cfg = spec.cfg
	-- дальность полёта: у водяного шара время жизни × скорость, у стрелы Range
	local flightRange = if cfg.Life then cfg.Speed * cfg.Life else cfg.Range

	type Holder = { enabled: boolean, level: number, lastShot: number }
	type Queued = { at: number, player: Player, targetId: number }

	local self = {}
	local holders: { [Player]: Holder } = {}
	local queue: { Queued } = {} -- Spread: снаряды залпа, которые ещё ждут своей очереди
	local clock = 0 -- секунды, только пока игра не на паузе

	-- цифры на уровне level: урон, снарядов за залп, перезарядка
	function self.Stats(level: number): (number, number, number)
		return cfg.Damage + cfg.DamagePerLevel * (level - 1), 1 + count(cfg[spec.levelsKey], level), cfg.Cooldown
	end

	-- строки для карточки «было → станет» (ключи подписей в Config.LevelUi.Lines)
	function self.Lines(level: number): { { any } }
		local damage, n, cooldown = self.Stats(level)
		return { { "Damage", damage }, { spec.lineKey, n }, { "Cooldown", cooldown } }
	end

	local function holder(player: Player): Holder
		local h = holders[player]
		if not h then
			h = { enabled = true, level = 0, lastShot = -math.huge }
			holders[player] = h
		end
		return h
	end

	function self.SetLevel(player: Player, level: number)
		holder(player).level = level
	end

	-- только тест в Studio: заглушить и включить
	function self.SetEnabled(player: Player, on: boolean)
		holder(player).enabled = on
	end

	function self.IsEnabled(player: Player): boolean
		local h = holders[player]
		return h ~= nil and h.enabled
	end

	local function shoot(player: Player, root: BasePart, dir: Vector3, targetId: number?)
		local level = holder(player).level
		local damage = self.Stats(level)
		damage *= ItemService.DamageMul(player) -- Пр1: предметы
		local start = root.Position + dir * S.Forward + Vector3.new(0, S.Height, 0)
		-- Лг1: на 10-м уровне другой вид снаряда (золотая стрела, пузырь) и отскоки
		local legend = if level >= Config.Levels.WeaponCap then cfg.Legend else nil
		ShotService.Launch(if legend then legend.Kind else spec.kind, start, dir, cfg.Speed, flightRange, {
			damage = damage,
			targetId = targetId,
			turn = if targetId then cfg.TurnRate else 0,
			grow = if targetId then cfg.TurnGrow else 0,
			pierce = 0,
			bounce = if legend then { left = legend.Bounces, find = legend.Find } else nil,
			src = { player = player, weapon = spec.weapon },
		})
	end

	-- один снаряд во врага (Spread); враг уже умер: в ближайшего сейчас; никого в дальности: не стреляем
	local function shootAt(player: Player, targetId: number)
		local root = liveRoot(player)
		if not root then
			return
		end
		local e = EnemyService.Get(targetId)
		if not e then
			e = ShotService.EnemiesNear(root.Position, cfg.Range)[1]
		end
		if e then
			shoot(player, root, toward(root, e), e.id)
		end
	end

	local function volley(player: Player, root: BasePart, list: { EnemyService.Enemy }, n: number)
		if cfg.MultiMode == "Fan" then
			local main = list[1]
			local dir = toward(root, main)
			for i = 1, n do
				local d = ShotMath.Rotate(dir, (i - (n + 1) / 2) * cfg.FanAngle)
				shoot(player, root, d, if cfg.FanHoming then main.id else nil)
			end
			return
		end
		-- Spread: первый сразу, остальные по очереди
		for i = 1, n do
			local e = list[i] or list[1]
			if i == 1 then
				shoot(player, root, toward(root, e), e.id)
			else
				table.insert(queue, { at = clock + (i - 1) * cfg.SpreadDelay, player = player, targetId = e.id })
			end
		end
	end

	function self.Step(dt: number)
		clock += dt
		for i = #queue, 1, -1 do
			local q = queue[i]
			if clock >= q.at then
				table.remove(queue, i)
				if q.player.Parent then
					shootAt(q.player, q.targetId)
				end
			end
		end
		for player, h in holders do
			if not player.Parent then
				holders[player] = nil
				continue
			end
			if h.level < 1 or not h.enabled then
				continue
			end
			local _, n, cooldown = self.Stats(h.level)
			cooldown /= ItemService.SpeedMul(player) -- Пр1: скорость атаки
			if clock - h.lastShot >= cooldown then
				local root = liveRoot(player)
				if root then
					local list = ShotService.EnemiesNear(root.Position, cfg.Range)
					if #list > 0 then
						h.lastShot = clock
						volley(player, root, list, n)
					end
				end
			end
		end
	end

	Players.PlayerRemoving:Connect(function(p)
		holders[p] = nil
	end)

	return self
end

return HomingWeapon
