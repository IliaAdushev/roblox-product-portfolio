--!strict
-- Замеры монет, улучшений и наград за время (задача Мт1), только для проверок в Studio (LevelTest "Mt1Test", имя замера).
-- Результат строкой в атрибуте игрока Mt1TestResult (и в Output). Работает на настоящих модулях забега.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))
local CoinService = require(ServerScriptService:WaitForChild("CoinService"))
local XpService = require(ServerScriptService:WaitForChild("XpService"))
local PlayerData = require(ServerScriptService:WaitForChild("PlayerData"))

local Mt1Test = {}

local function out(player: Player, text: string)
	print("[Mt1Test] " .. text)
	player:SetAttribute("Mt1TestResult", text)
end

local function rootOf(player: Player): BasePart?
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function runCoins(player: Player): number
	local v = player:GetAttribute(Config.Levels.Attr.Coins)
	return if typeof(v) == "number" then v else 0
end

function Mt1Test.Run(player: Player, name: string, a: any, b: any)
	-- чистая площадка: врагов нет и они стоят, игрок на ногах
	if name ~= "drop" then
		EnemyService.Clear()
		EnemyService.SetFrozen(true)
		player:SetAttribute("Fallen", false)
		player:SetAttribute("HP", player:GetAttribute("MaxHP"))
	end
	local ok, err = pcall(function()
		if name == "drop" then
			-- a: вид (Normal, Elite, Boss), b: убийств
			local cap = Config.Coins.MaxLying
			Config.Coins.MaxLying = 1e9
			CoinService.Clear()
			CoinService.ResetCounters()
			EnemyService.Clear()
			EnemyService.SetFrozen(true)
			local kind = if a == "Boss" then "Spider" else "Zombie"
			local n = b :: number
			local done = 0
			while done < n do
				for _ = 1, math.min(100, n - done) do
					local id = EnemyService.Spawn(kind, Vector3.new(900, 0, 900), a == "Elite")
					if id then
						EnemyService.Damage(id, 1e9)
					end
					done += 1
				end
				task.wait()
				CoinService.Clear()
				XpService.Clear()
			end
			Config.Coins.MaxLying = cap
			out(player, ("drop %s n=%d dropped=%d (%.1f%%)"):format(a, n, CoinService.Dropped(), CoinService.Dropped() / n * 100))
			CoinService.ResetCounters()
			EnemyService.SetFrozen(false)
		elseif name == "share" then
			-- монета подобрана; игрок «упал»: монеты всё равно приходят (Б47)
			local before = runCoins(player)
			player:SetAttribute("Fallen", true)
			CoinService.Share(1)
			CoinService.Share(1)
			player:SetAttribute("Fallen", false)
			out(player, ("share: RunCoins %d -> %d (упавший игрок получил +2 без подбора)"):format(before, runCoins(player)))
		elseif name == "pickup" then
			-- a: расстояние монеты от игрока. Результат: подобрана ли, +RunCoins
			local root = rootOf(player)
			if not root then
				return
			end
			local look = root.CFrame.LookVector
			local before = runCoins(player)
			local pickedBefore = CoinService.Picked()
			CoinService.Spawn(Vector3.new(root.Position.X, root.Position.Y - 3, root.Position.Z) + Vector3.new(look.X, 0, look.Z).Unit * a, 1)
			task.wait(0.5)
			out(player, ("pickup d=%.1f радиус=%.2f подобрана=%s RunCoins %d -> %d"):format(
				a, ItemService.PickupRadius(player), tostring(CoinService.Picked() > pickedBefore), before, runCoins(player)))
			CoinService.Clear()
		elseif name == "ring" then
			-- a: монет, лежащих кольцом перед игроком дальше радиуса подбора (для скриншота)
			local root = rootOf(player)
			if not root then
				return
			end
			local look = root.CFrame.LookVector
			local fwd = Vector3.new(look.X, 0, look.Z).Unit
			for i = 1, a do
				local ang = (i / a - 0.5) * math.pi * 0.9
				local dir = CFrame.Angles(0, ang, 0) * fwd
				local d = 11 + (i % 3) * 2.5
				CoinService.Spawn(Vector3.new(root.Position.X, root.Position.Y - 3, root.Position.Z) + dir * d, 1)
			end
			out(player, ("ring: %d монет, лежит %d"):format(a, CoinService.Count()))
		elseif name == "coins" then
			-- a: монет по 1, сколько RunCoins в итоге (замер множителя «Монеты»)
			local before = runCoins(player)
			for _ = 1, a do
				CoinService.Share(1)
			end
			out(player, ("coins x%d: RunCoins %d -> %d (+%d)"):format(a, before, runCoins(player), runCoins(player) - before))
		elseif name == "xp" then
			local before = XpService.Total()
			local root = rootOf(player)
			if root then
				XpService.Drop(Vector3.new(root.Position.X, root.Position.Y - 3, root.Position.Z), if typeof(a) == "number" then a else 100)
			end
			task.wait(0.6)
			out(player, ("xp: кристалл %d -> опыта получено %.2f (множитель %.3f)"):format(if typeof(a) == "number" then a else 100, XpService.Total() - before, ItemService.XpMul(player)))
		elseif name == "stats" then
			out(player, ("stats: MaxHP=%s урон x%.3f подбор %.2f XpMul %.3f CoinMul %.3f"):format(
				tostring(player:GetAttribute("MaxHP")), ItemService.DamageMul(player), ItemService.PickupRadius(player), ItemService.XpMul(player), ItemService.CoinMul(player)))
		elseif name == "setup" then
			-- a: id улучшения, b: уровень (только Studio, в записи игрока); MaxHP сразу пересчитывается
			PlayerData.TestSetUpgrade(player, a, b)
			ItemService.Reset(player)
			player:SetAttribute("MaxHP", Config.Player.HP)
			player:SetAttribute("HP", Config.Player.HP)
			ItemService.ApplyUpgrades(player)
			out(player, ("setup %s=%d: %s"):format(a, b, tostring(player:GetAttribute(Config.Upgrades.Attr))))
		elseif name == "buy" then
			local ok2, code = PlayerData.BuyUpgrade(player, a)
			out(player, ("buy %s: %s %s, монет %s, улучшения %s"):format(a, tostring(ok2), code, tostring(player:GetAttribute(Config.Shop.Attr.Coins)), tostring(player:GetAttribute(Config.Upgrades.Attr))))
		elseif name == "session" then
			-- a: минут вперёд (Config.Test.SessionMinutes), nil = выключить
			Config.Test.SessionMinutes = a
			task.wait(2.5)
			out(player, ("session +%s мин: монет %s, до следующей %s с (%s монет)"):format(
				tostring(a), tostring(player:GetAttribute(Config.Shop.Attr.Coins)), tostring(player:GetAttribute(Config.Session.Attr.Left)), tostring(player:GetAttribute(Config.Session.Attr.Next))))
		end
	end)
	if not ok then
		out(player, "ОШИБКА: " .. tostring(err))
	end
end

return Mt1Test
