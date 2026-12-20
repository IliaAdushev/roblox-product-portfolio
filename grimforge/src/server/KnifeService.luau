--!strict
-- Метательные ножи на сервере (задача 2.3, У2, дизайн-док «Оружие», Б18, Б21). Раз в Cooldown секунд летят туда,
-- куда смотрит HumanoidRootPart (по полу, только читаем), даже если врагов нет. Не самонаводятся.
-- Уровни 2, 4, 6, 8: +1 нож, все разом веером симметрично вокруг взгляда (FanAngle между соседними).
-- Уровень 5: +1 пробивание (Б18), нож проходит сквозь одного врага и бьёт следующего; до 5-го бьёт первого и исчезает.
-- Полёт и попадания: ShotService. Уровень у каждого игрока свой (0 = ножей нет), ставит LevelService.
-- Перезарядка идёт только в Step (на паузе стоит). Пока игрок «пал», ножи молчат.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ShotMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShotMath"))
local ShotService = require(ServerScriptService:WaitForChild("ShotService"))
local BleedService = require(ServerScriptService:WaitForChild("BleedService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))

local knives = Config.Weapons.Knives
local S = Config.Shots

type Holder = { enabled: boolean, level: number, lastThrow: number }

local KnifeService = {}

local holders: { [Player]: Holder } = {}
local clock = 0

local function count(levels: { number }, level: number): number
	local n = 0
	for _, l in levels do
		if level >= l then
			n += 1
		end
	end
	return n
end

-- цифры на уровне level: урон ножа, ножей за бросок, пробивание, перезарядка
function KnifeService.Stats(level: number): (number, number, number, number)
	return knives.Damage + knives.DamagePerLevel * (level - 1),
		1 + count(knives.KnifeLevels, level),
		count(knives.PierceLevels, level),
		knives.Cooldown
end

function KnifeService.Lines(level: number): { { any } }
	local damage, n, pierce, cooldown = KnifeService.Stats(level)
	return { { "Damage", damage }, { "Knives", n }, { "Pierce", pierce }, { "Cooldown", cooldown } }
end

local function holder(player: Player): Holder
	local h = holders[player]
	if not h then
		h = { enabled = true, level = 0, lastThrow = -math.huge }
		holders[player] = h
	end
	return h
end

function KnifeService.SetLevel(player: Player, level: number)
	holder(player).level = level
end

-- только тест в Studio: заглушить и включить
function KnifeService.SetEnabled(player: Player, on: boolean)
	holder(player).enabled = on
end

function KnifeService.IsEnabled(player: Player): boolean
	local h = holders[player]
	return h ~= nil and h.enabled
end

local function throw(player: Player, root: BasePart, level: number)
	local look = root.CFrame.LookVector
	local dir = Vector3.new(look.X, 0, look.Z)
	if dir.Magnitude < 1e-3 then
		return
	end
	dir = dir.Unit
	local damage, n, pierce = KnifeService.Stats(level)
	damage *= ItemService.DamageMul(player) -- Пр1: предметы (кровотечение легендарки считается от этого же урона)
	-- Лг1: на 10-м уровне золотые ножи с критом 20% и кровотечением (Б30, Б31)
	local legend = if level >= Config.Levels.WeaponCap then knives.Legend else nil
	local src = { player = player, weapon = "Knives" } -- К2
	local onHit: ((number) -> ())? = nil
	if legend then
		onHit = function(id: number)
			BleedService.Apply(id, damage * legend.BleedShare, legend.BleedTick, legend.BleedTime, src)
		end
	end
	for i = 1, n do
		local d = ShotMath.Rotate(dir, (i - (n + 1) / 2) * knives.FanAngle)
		local start = root.Position + d * S.Forward + Vector3.new(0, S.Height, 0)
		ShotService.Launch(if legend then legend.Kind else "Knife", start, d, knives.Speed, knives.Range, {
			damage = damage,
			targetId = nil,
			turn = 0,
			pierce = pierce,
			crit = if legend then legend.Crit else nil,
			onHit = onHit,
			src = src,
		})
	end
end

function KnifeService.Step(dt: number)
	clock += dt
	for player, h in holders do
		if not player.Parent then
			holders[player] = nil
			continue
		end
		if h.level < 1 or not h.enabled or player:GetAttribute("Fallen") then
			continue
		end
		local _, _, _, cooldown = KnifeService.Stats(h.level)
		cooldown /= ItemService.SpeedMul(player) -- Пр1
		if clock - h.lastThrow >= cooldown then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local hum = character and character:FindFirstChildOfClass("Humanoid")
			if root and root:IsA("BasePart") and hum and hum.Health > 0 then
				h.lastThrow = clock
				throw(player, root, h.level)
			end
		end
	end
end

Players.PlayerRemoving:Connect(function(p)
	holders[p] = nil
end)

return KnifeService
