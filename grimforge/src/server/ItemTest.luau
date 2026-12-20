--!strict
-- Замеры предметов и сундуков (задача Пр1), только для проверок в Studio (LevelTest "ItemTest", имя замера).
-- Результат строкой в атрибуте игрока ItemTestResult (и в Output). Работают на настоящих модулях забега: настоящие убийства,
-- настоящие удары по игроку (PlayerHealth.Damage), настоящее оружие. Экран прокачки на время замера не открывается.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))
local ChestService = require(ServerScriptService:WaitForChild("ChestService"))
local XpService = require(ServerScriptService:WaitForChild("XpService"))
local PlayerHealth = require(ServerScriptService:WaitForChild("PlayerHealth"))
local LevelService = require(ServerScriptService:WaitForChild("LevelService"))

local ItemTest = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function rootOf(player: Player): BasePart?
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function reset(player: Player)
	ItemService.Reset(player)
	player:SetAttribute("MaxHP", Config.Player.HP)
	player:SetAttribute("HP", Config.Player.HP)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = Config.Player.WalkSpeed
	end
end

local function give(player: Player, id: string, n: number)
	for _ = 1, n do
		ItemService.Add(player, id)
	end
end

-- враг заданного вида на расстоянии dist от игрока, с большим HP, чтобы не умер
local function dummy(root: BasePart, dist: number, angle: number): number?
	local p = flat(root.Position) + Vector3.new(math.cos(angle), 0, math.sin(angle)) * dist
	local id = EnemyService.Spawn("Zombie", Vector3.new(p.X, root.Position.Y - 3, p.Z))
	local e = id and EnemyService.Get(id)
	if e then
		e.hp = 1e6
		e.touchDamage = 0
	end
	return id
end

local function hpLost(id: number?): number
	local e = id and EnemyService.Get(id)
	return if e then 1e6 - e.hp else -1
end

local function out(player: Player, text: string)
	print("[ItemTest] " .. text)
	player:SetAttribute("ItemTestResult", text)
end

function ItemTest.Run(player: Player, name: string, a: any, b: any, c: any)
	local root = rootOf(player)
	if not root then
		return
	end
	if name == "give" then
		-- a: предмет, b: штук, без сброса (для скриншота строки предметов в HUD)
		give(player, a, b or 1)
		return
	end
	if name == "swarm" then
		-- a: сколько врагов вплотную, b: секунд; игрок лечится, чтобы не умер; для замера FPS с Шипами и Током
		EnemyService.Clear()
		LevelService.TestSuppressOffers(true)
		for i = 1, a do
			local ang = i / a * 2 * math.pi
			local id = EnemyService.Spawn("Zombie", Vector3.new(root.Position.X + math.cos(ang) * 2.2, root.Position.Y - 3, root.Position.Z + math.sin(ang) * 2.2))
			local e = id and EnemyService.Get(id)
			if e then
				e.hp = 1e9
				e.touchDamage = 1
			end
		end
		local t0 = os.clock()
		while os.clock() - t0 < b do
			player:SetAttribute("HP", player:GetAttribute("MaxHP") or Config.Player.HP)
			task.wait(0.25)
		end
		EnemyService.Clear()
		LevelService.TestSuppressOffers(false)
		out(player, ("swarm %d врагов, %d с, готово"):format(a, b))
		return
	end
	LevelService.TestSuppressOffers(true)
	EnemyService.Clear()
	EnemyService.SetFrozen(true)
	local critOrig = Config.Player.CritChance
	Config.Player.CritChance = 0
	local ok, err = pcall(function()
		if name == "chest" then
			-- a: вид (Normal, Elite, Boss), b: убийств, c: штук «Удачи»
			reset(player)
			give(player, "Luck", c or 0)
			local cap = Config.Chests.MaxLying
			Config.Chests.MaxLying = 1e9
			ChestService.Clear()
			ChestService.ResetCounters()
			local kind = if a == "Boss" then "Spider" else "Zombie"
			local n = b :: number
			local done = 0
			EnemyService.SetFrozen(true)
			while done < n do
				for _ = 1, math.min(100, n - done) do
					local id = EnemyService.Spawn(kind, Vector3.new(900, 0, 900), a == "Elite")
					if id then
						EnemyService.Damage(id, 1e9)
					end
					done += 1
				end
				task.wait()
				ChestService.Clear()
				XpService.Clear()
			end
			-- Clear выше стирает лежащие, а счётчик выпавших остаётся
			Config.Chests.MaxLying = cap
			out(player, ("chest %s n=%d luck=%d dropped=%d chance=%.5f"):format(a, n, c or 0, ChestService.Dropped(), ChestService.Chance(a)))
			ChestService.ResetCounters()
			reset(player)
		elseif name == "thorns" then
			reset(player)
			give(player, "Thorns", b or 1)
			local near = { dummy(root, 4, 0), dummy(root, 6, 2), dummy(root, 7.5, 4), dummy(root, 14, 1) }
			local far = near[4]
			PlayerHealth.Damage(player, 1)
			out(player, ("thorns x%d: ближние %s %s %s, далёкий %s"):format(b or 1, hpLost(near[1]), hpLost(near[2]), hpLost(near[3]), hpLost(far)))
			reset(player)
		elseif name == "shock" then
			reset(player)
			give(player, "Shock", b or 1)
			local ids = { dummy(root, 3, 0), dummy(root, 5, 1), dummy(root, 9, 2), dummy(root, 12, 3), dummy(root, 20, 4) }
			PlayerHealth.Damage(player, 1)
			out(player, ("shock x%d: урон по врагам на 3/5/9/12/20: %s %s %s %s %s"):format(b or 1, hpLost(ids[1]), hpLost(ids[2]), hpLost(ids[3]), hpLost(ids[4]), hpLost(ids[5])))
			reset(player)
		elseif name == "stance" then
			reset(player)
			give(player, "Stance", b or 1)
			local line = {}
			for t = 0, 6 do
				table.insert(line, ("%ds=%.0f%%"):format(t, ItemService.StanceBonus(player) * 100))
				task.wait(1)
			end
			-- сдвинулся: бонус сбрасывается
			root.CFrame += Vector3.new(6, 0, 0)
			task.wait(0.3)
			table.insert(line, ("после шага=%.0f%%"):format(ItemService.StanceBonus(player) * 100))
			out(player, "stance x" .. (b or 1) .. ": " .. table.concat(line, " "))
			reset(player)
		elseif name == "chestbonus" then
			reset(player)
			give(player, "ChestBonus", b or 1)
			local before = ItemService.DamageMul(player)
			for _ = 1, 3 do
				ItemService.OnChestOpened(player)
			end
			out(player, ("chestbonus x%d: урон до %.3f, после 3 сундуков %.3f (бонус %.3f)"):format(b or 1, before, ItemService.DamageMul(player), ItemService.ChestBonusNow(player)))
			reset(player)
		elseif name == "stats" then
			-- числа предмета a (штук b): до и после
			reset(player)
			local function snap(): string
				local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				return ("maxHP=%s hp=%s speed=%.2f pickup=%.2f dmgMul=%.3f atkMul=%.3f chestMul=%.3f enemyMul=%.3f xpMul=%.3f rare=%.4f"):format(
					tostring(player:GetAttribute("MaxHP")),
					tostring(player:GetAttribute("HP")),
					if hum then hum.WalkSpeed else -1,
					ItemService.PickupRadius(player),
					ItemService.DamageMul(player),
					ItemService.SpeedMul(player),
					ItemService.ChestMul(),
					ItemService.EnemyMul(),
					ItemService.XpMul(player),
					ItemService.RareChance(player)
				)
			end
			local before = snap()
			give(player, a, b or 1)
			task.wait(0.2)
			out(player, ("%s x%d | до: %s | после: %s"):format(a, b or 1, before, snap()))
			reset(player)
		elseif name == "weapon" then
			-- a: предмет, b: штук; меч 1 уровня бьёт зомби перед игроком: урон одного удара и перезарядка в атрибуте
			reset(player)
			give(player, a, b or 0)
			LevelService.TestLoadout(player, {}, nil)
			LevelService.SetWeaponLevel(player, "Sword", 1)
			task.wait(0.3)
			local look = flat(root.CFrame.LookVector)
			local id = EnemyService.Spawn("Zombie", Vector3.new(root.Position.X, root.Position.Y - 3, root.Position.Z) + look.Unit * 3)
			local e = id and EnemyService.Get(id)
			if e then
				e.hp = 1e6
				e.touchDamage = 0
			end
			local t0 = os.clock()
			while hpLost(id) <= 0 and os.clock() - t0 < 6 do
				task.wait(0.05)
			end
			local first = hpLost(id)
			local cdAttr = player:GetAttribute(Config.Weapons.Sword.Aim.CooldownAttr)
			-- интервал между двумя ударами
			local t1 = os.clock()
			local after = first
			while hpLost(id) <= first and os.clock() - t1 < 6 do
				task.wait(0.02)
			end
			local gap = os.clock() - t1
			after = hpLost(id)
			out(player, ("weapon %s x%s: урон удара=%.2f, перезарядка (атрибут)=%s, интервал между ударами=%.2f, второй удар=%.2f"):format(a, tostring(b), first, tostring(cdAttr), gap, after - first))
			if id then
				EnemyService.Damage(id, 1e9)
			end
			LevelService.SetWeaponLevel(player, "Sword", 1)
			reset(player)
		elseif name == "pickup" then
			-- сундук на расстоянии a студов: подбирается ли без предмета и с b штуками «Радиуса подбора»
			reset(player)
			give(player, "Pickup", b or 0)
			ChestService.Clear()
			ChestService.ResetCounters()
			local look = flat(root.CFrame.LookVector)
			ChestService.Spawn(Vector3.new(root.Position.X, root.Position.Y - 3, root.Position.Z) + look.Unit * a, true)
			task.wait(0.5)
			out(player, ("pickup: сундук на %.1f, предметов Радиус подбора %d, радиус %.2f, подобран=%s"):format(a, b or 0, ItemService.PickupRadius(player), tostring(ChestService.Opened() > 0)))
			ChestService.Clear()
			reset(player)
		elseif name == "difficulty" then
			reset(player)
			give(player, "Difficulty", a or 1)
			local id = EnemyService.Spawn("Zombie", Vector3.new(900, 0, 900))
			local e = id and EnemyService.Get(id)
			out(player, ("difficulty x%d: HP зомби=%.2f касание=%.2f (без предмета %s / %s)"):format(a or 1, e and e.hp or -1, e and e.touchDamage or -1, tostring((Config.Enemies :: any).Zombie.HP), tostring((Config.Enemies :: any).Zombie.TouchDamage)))
			reset(player)
		end
	end)
	Config.Player.CritChance = critOrig
	EnemyService.SetFrozen(false)
	LevelService.TestSuppressOffers(false)
	if not ok then
		out(player, "ОШИБКА " .. tostring(err))
	end
end

return ItemTest
