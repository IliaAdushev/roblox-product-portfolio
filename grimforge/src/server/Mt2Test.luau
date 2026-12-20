--!strict
-- Проверки покупок за Robux (задача Мт2), только Studio (LevelTest "Mt2Test", имя проверки). Настоящих товаров ещё нет, поэтому
-- на время проверки в Config.Donate.Products ставятся временные id, а чеки подаются прямо в Donate.Process (как делает Roblox).
-- Результат строкой в атрибуте игрока Mt1TestResult (тот же, что у Мт1) и в Output.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Donate = require(ServerScriptService:WaitForChild("Donate"))
local PlayerData = require(ServerScriptService:WaitForChild("PlayerData"))
local PlayerHealth = require(ServerScriptService:WaitForChild("PlayerHealth"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))

local DN = Config.Donate
local Mt2Test = {}

local function out(player: Player, text: string)
	print("[Mt2Test] " .. text)
	player:SetAttribute("Mt1TestResult", text)
end

local function fakeIds()
	local P = DN.Products
	if P.Revive ~= 0 then
		return -- настоящие товары уже вписаны, подмена не нужна
	end
	P.Revive = 9001
	P.WeaponPool = 9002
	P.WeaponStart = 9003
	for t = 1, 5 do
		P.Upgrade[t] = 9010 + t
	end
end

local function receipt(player: Player, id: string, product: number)
	return { PlayerId = player.UserId, PurchaseId = id, ProductId = product, CurrencySpent = 0 }
end

local function decision(d: Enum.ProductPurchaseDecision): string
	return if d == Enum.ProductPurchaseDecision.PurchaseGranted then "Granted" else "NotYet"
end

function Mt2Test.Run(player: Player, name: string, a: any, _b: any)
	if name ~= "revivefight" then
		EnemyService.Clear()
		EnemyService.SetFrozen(true)
	end
	fakeIds()
	local ok, err = pcall(function()
		local tag = tostring(os.clock())
		if name == "upgrade" then
			-- покупка улучшения, повтор того же чека, второй настоящий чек
			local id = "Damage"
			if typeof(a) == "string" then
				id = a
			end
			local l0 = PlayerData.UpgradeLevel(player, id)
			Donate.TestPending(player, "Upgrade", id, DN.Products.Upgrade[l0 + 1])
			local d1 = Donate.Process(receipt(player, "t" .. tag, DN.Products.Upgrade[l0 + 1]))
			local l1 = PlayerData.UpgradeLevel(player, id)
			local d2 = Donate.Process(receipt(player, "t" .. tag, DN.Products.Upgrade[l0 + 1]))
			local l2 = PlayerData.UpgradeLevel(player, id)
			out(player, ("upgrade %s: уровень %d -> %d, повтор чека -> %s, уровень %d, чеков %d"):format(id, l0, l1, decision(d2), l2, (PlayerData.ReceiptStats(player))) .. " первый=" .. decision(d1))
		elseif name == "weapon" then
			local id = if typeof(a) == "string" then a else "Dagger"
			local start = _b == true
			local kind = if start then "WeaponStart" else "WeaponPool"
			local pid = if start then DN.Products.WeaponStart else DN.Products.WeaponPool
			local before = PlayerData.Owns(player, id)
			Donate.TestPending(player, kind, id, pid)
			local d1 = Donate.Process(receipt(player, "w" .. tag, pid))
			local d2 = Donate.Process(receipt(player, "w" .. tag, pid))
			out(player, ("%s %s: было %s, стало %s, старт=%s, второй вызов %s, первый %s"):format(kind, id, tostring(before), tostring(PlayerData.Owns(player, id)), PlayerData.StartWeapon(player), decision(d2), decision(d1)))
		elseif name == "lost" then
			-- оплата пришла, а ожидания нет
			local _, l0 = PlayerData.ReceiptStats(player)
			local u0 = PlayerData.UpgradeLevel(player, "Damage")
			local d = Donate.Process(receipt(player, "l" .. tag, DN.Products.Upgrade[1]))
			local _, l1 = PlayerData.ReceiptStats(player)
			out(player, ("lost: ответ %s, lost %d -> %d, уровень Damage %d -> %d"):format(decision(d), l0, l1, u0, PlayerData.UpgradeLevel(player, "Damage")))
		elseif name == "unknown" then
			local d = Donate.Process(receipt(player, "x" .. tag, 123456))
			out(player, "неизвестный товар: " .. decision(d))
		elseif name == "kill" then
			PlayerHealth.Damage(player, 100000)
			out(player, "убит")
		elseif name == "revive" then
			-- платное возрождение через чек; a = номер чека (одинаковый номер = повтор)
			local rid = "r" .. tostring(a or tag)
			Donate.TestPending(player, "Revive", "revive", DN.Products.Revive)
			local d = Donate.Process(receipt(player, rid, DN.Products.Revive))
			local used = ReplicatedStorage:GetAttribute(DN.Attr.Used)
			out(player, ("revive %s: %s, Fallen=%s, HP=%s/%s, использовано %s"):format(rid, decision(d), tostring(player:GetAttribute("Fallen")), tostring(player:GetAttribute("HP")), tostring(player:GetAttribute("MaxHP")), tostring(used)))
		elseif name == "unown" then
			-- только для скриншота магазина: очистить купленное оружие и поставить Damage 2
			local pr = PlayerData.Debug(player)
			pr.data.bought = {}
			pr.data.start = "FireWand"
			PlayerData.TestSetUpgrade(player, "Damage", 2)
			out(player, "оружие в пуле очищено (тест)")
		elseif name == "revivefight" then
			-- возрождение при живых врагах рядом: дальность до ближайшего врага до и после, остаток неуязвимости
			local function nearest(): number
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				local best = math.huge
				if root and root:IsA("BasePart") then
					for _, e in EnemyService.All() do
						best = math.min(best, (Vector3.new(e.pos.X, root.Position.Y, e.pos.Z) - root.Position).Magnitude)
					end
				end
				return best
			end
			-- враги вплотную: ставим всех в кольцо 3 клетки вокруг лежащего игрока
			do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					local k = 0
					for _, e in EnemyService.All() do
						k += 1
						local ang = k * 2.4
						e.pos = Vector3.new(root.Position.X + math.cos(ang) * 3, e.pos.Y, root.Position.Z + math.sin(ang) * 3)
					end
				end
			end
			local before = nearest()
			local peak = 0
			local conn = game:GetService("RunService").Heartbeat:Connect(function()
				local n = nearest()
				if n < math.huge and n > peak then
					peak = n
				end
			end)
			Donate.TestPending(player, "Revive", "revive", DN.Products.Revive)
			local d = Donate.Process(receipt(player, "f" .. tag, DN.Products.Revive))
			conn:Disconnect()
			local m = player.Character
			local inv = if m then ((m:GetAttribute("InvulnUntil") or 0) :: number) - workspace:GetServerTimeNow() else -1
			out(player, ("revivefight: %s, ближайший враг %.1f -> пик %.1f -> сейчас %.1f, неуязвимость ещё %.2f с, Fallen=%s"):format(decision(d), before, peak, nearest(), inv, tostring(player:GetAttribute("Fallen"))))
		elseif name == "reset" then
			ReplicatedStorage:SetAttribute(DN.Attr.Used, 0)
			out(player, "сброс")
		end
	end)
	if not ok then
		out(player, "ОШИБКА " .. tostring(err))
	end
end

return Mt2Test

