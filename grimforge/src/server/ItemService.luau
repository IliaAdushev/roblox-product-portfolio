--!strict
-- Предметы игрока (задача Пр1, этап 2.6, Б35, Б36, Б56). 11 предметов складываются: каждый можно брать много раз,
-- эффект за каждую штуку (Config.Items.Kinds.*.Per). Всё считает сервер, клиенту показывается через атрибуты на игроке
-- (Config.Chests.Attr): «Items» = "Damage=3;Thorns=1", «StatDamage», «StatAttack», «StatLuck», «StatDiff», «StatPickup».
--
-- Общие множители для всего оружия живут здесь, в одном месте (оружие умножает урон и делит перезарядку при создании
-- удара или снаряда, а не считает предметы само):
--   DamageMul(player): (1 + 0.08 × Урон) × (1 + Стойка + Сундучный); синергии берут его так же, как и оружие
--   SpeedMul(player): 1 + 0.1 × Скорость атаки (перезарядка = обычная / SpeedMul)
-- Ещё: радиус подбора игрока, множитель удачи, сложность новых врагов, опыт и монеты, «Шипы» и «Ток» при ударе по игроку.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local RunPause = require(ServerScriptService:WaitForChild("RunPause"))
local PlayerData = require(ServerScriptService:WaitForChild("PlayerData"))

local I = Config.Items
local K = I.Kinds
local AT = Config.Chests.Attr
local UK = Config.Upgrades.Kinds

type State = {
	counts: { [string]: number },
	chestBonus: number, -- Сундучный: накопленный бонус урона (доля)
	still: number, -- секунд на месте (Стойка)
	last: Vector3?,
	hitAt: number, -- os.clock() прошлого срабатывания Шипов и Тока
	upHp: boolean, -- Мт1: прибавка «Макс. HP» из магазина уже применена
	coinCarry: number, -- Мт1: дробный остаток монет (чтобы +3% не терялось на мелких монетах)
}

local ItemService = {}

local states: { [Player]: State } = {}
local changed: { (Player) -> () } = {}
local remotes: { [string]: RemoteEvent } = {}

-- кто-то из сервисов хочет знать, что у игрока поменялись предметы (меч обновляет перезарядку для клиента)
function ItemService.OnChange(fn: (Player) -> ())
	table.insert(changed, fn)
end

function ItemService.SetRemotes(r: { [string]: RemoteEvent })
	remotes = r
end

local function state(player: Player): State
	local s = states[player]
	if not s then
		s = { counts = {}, chestBonus = 0, still = 0, last = nil, hitAt = -math.huge, upHp = false, coinCarry = 0 }
		states[player] = s
	end
	return s
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function ItemService.Count(player: Player, id: string): number
	local s = states[player]
	return if s then s.counts[id] or 0 else 0
end

-- сумма по всем игрокам забега (удача и сложность общие)
local function total(id: string): number
	local n = 0
	for _, s in states do
		n += s.counts[id] or 0
	end
	return n
end

-- ---------- улучшения из магазина (Мт1) ----------

-- множитель улучшения id: 1 + уровень × за уровень (опыт, монеты, урон, радиус подбора)
local function upMul(player: Player, id: string): number
	return 1 + PlayerData.UpgradeLevel(player, id) * UK[id].Per
end

-- ---------- множители ----------

-- урон от предмета «Урон» и «Сундучный» (то, что видно в панели «Статы»)
local function staticDamage(player: Player): number
	local s = states[player]
	if not s then
		return 1
	end
	return (1 + K.Damage.Per * (s.counts.Damage or 0)) * (1 + s.chestBonus) * upMul(player, "Damage")
end

-- Стойка: бонус урона от стояния на месте
local function stanceBonus(player: Player): number
	local s = states[player]
	local n = if s then s.counts.Stance or 0 else 0
	if n == 0 or not s then
		return 0
	end
	return math.min(K.Stance.Cap * n, K.Stance.Per * n * s.still)
end

-- общий множитель урона всего оружия игрока
function ItemService.DamageMul(player: Player): number
	local s = states[player]
	if not s then
		return 1
	end
	return (1 + K.Damage.Per * (s.counts.Damage or 0)) * (1 + s.chestBonus + stanceBonus(player)) * upMul(player, "Damage")
end

-- общий множитель скорости атаки: перезарядка делится на него
function ItemService.SpeedMul(player: Player): number
	return 1 + K.AtkSpeed.Per * ItemService.Count(player, "AtkSpeed")
end

function ItemService.PickupRadius(player: Player): number
	return Config.Player.PickupRadius * (1 + K.Pickup.Per * ItemService.Count(player, "Pickup")) * upMul(player, "Pickup")
end

-- множитель шанса сундука (Б36): общий на забег, по удаче всех игроков
function ItemService.ChestMul(): number
	return 1 + K.Luck.Per * total("Luck")
end

-- шанс редкой карточки для игрока
function ItemService.RareChance(player: Player): number
	return I.RareChance * (1 + K.Luck.Per * ItemService.Count(player, "Luck"))
end

-- сложность: множитель HP и урона для новых врагов
function ItemService.EnemyMul(): number
	return 1 + K.Difficulty.Per * total("Difficulty")
end

-- опыт с кристаллов и монеты забега
-- «Сложность» (+2% за штуку) и улучшение «Опыт» из магазина
function ItemService.XpMul(player: Player): number
	return (1 + K.Difficulty.XpPer * ItemService.Count(player, "Difficulty")) * upMul(player, "Xp")
end

-- «Сложность» и улучшение «Монеты»
function ItemService.CoinMul(player: Player): number
	return (1 + K.Difficulty.XpPer * ItemService.Count(player, "Difficulty")) * upMul(player, "Coins")
end

-- монеты игроку с множителями; дробная часть копится и добавляется позже (одна монета ×1.03 не пропадает)
function ItemService.Coins(player: Player, amount: number): number
	local s = state(player)
	local exact = amount * ItemService.CoinMul(player) + s.coinCarry
	local whole = math.floor(exact + 1e-9)
	s.coinCarry = exact - whole
	return whole
end

-- ---------- публикация клиенту ----------

local function baseSpeed(): number
	return Config.Player.WalkSpeed
end

local function applySpeed(player: Player)
	local n = ItemService.Count(player, "MoveSpeed")
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum and n > 0 then
		hum.WalkSpeed = baseSpeed() * (1 + K.MoveSpeed.Per * n)
	end
end

local function publish(player: Player)
	local s = states[player]
	if not s then
		return
	end
	local parts = {}
	for _, id in I.Order do
		local n = s.counts[id]
		if n and n > 0 then
			table.insert(parts, id .. "=" .. n)
		end
	end
	player:SetAttribute(AT.Items, table.concat(parts, ";"))
	player:SetAttribute(AT.Damage, staticDamage(player))
	player:SetAttribute(AT.Attack, ItemService.SpeedMul(player))
	player:SetAttribute(AT.Luck, K.Luck.Per * (s.counts.Luck or 0))
	player:SetAttribute(AT.Diff, K.Difficulty.Per * (s.counts.Difficulty or 0))
	player:SetAttribute(AT.Pickup, ItemService.PickupRadius(player))
	player:SetAttribute(AT.Xp, ItemService.XpMul(player) - 1) -- Мт1: итог «Опыт» и «Монеты» для панели «Статы»
	player:SetAttribute(AT.Coins, ItemService.CoinMul(player) - 1)
	for _, fn in changed do
		fn(player)
	end
end

-- «Макс. HP» из магазина: один раз при входе в забег (данные игрока уже загружены), столько же HP сразу
function ItemService.ApplyUpgrades(player: Player)
	local s = state(player)
	if s.upHp then
		return
	end
	for _ = 1, 40 do -- HP игрока ставит PlayerHealth: ждём, пока появится
		if typeof(player:GetAttribute("MaxHP")) == "number" or not player.Parent then
			break
		end
		task.wait(0.05)
	end
	local bonus = PlayerData.UpgradeLevel(player, "MaxHP") * UK.MaxHP.Per
	s.upHp = true
	if bonus > 0 then
		local max, hp = player:GetAttribute("MaxHP"), player:GetAttribute("HP")
		if typeof(max) == "number" then
			player:SetAttribute("MaxHP", max + bonus)
		end
		if typeof(hp) == "number" then
			player:SetAttribute("HP", hp + bonus)
		end
	end
	publish(player)
end

-- ---------- карточка предмета ----------

local STAT = { AtkSpeed = "Attack", MaxHP = "MaxHP", Damage = "Damage", MoveSpeed = "WalkSpeed", Pickup = "Pickup", Luck = "Luck", Difficulty = "Diff" }

-- карточка предмета id для игрока (Card из LevelService): строка «было → станет», у тебя x
function ItemService.Card(player: Player, id: string): { [string]: any }
	local k = (K :: any)[id]
	local c = ItemService.Count(player, id)
	local before, after
	if id == "AtkSpeed" then
		before, after = 1 + k.Per * c, 1 + k.Per * (c + 1)
	elseif id == "MaxHP" then
		local max = player:GetAttribute("MaxHP")
		local m = if typeof(max) == "number" then max else Config.Player.HP
		before, after = m, m + k.Per
	elseif id == "Damage" then
		local bonus = 1 + (states[player] and states[player].chestBonus or 0)
		local um = upMul(player, "Damage")
		before, after = (1 + k.Per * c) * bonus * um, (1 + k.Per * (c + 1)) * bonus * um
	elseif id == "MoveSpeed" then
		before, after = baseSpeed() * (1 + k.Per * c), baseSpeed() * (1 + k.Per * (c + 1))
	elseif id == "Pickup" then
		local um = upMul(player, "Pickup")
		before, after = Config.Player.PickupRadius * (1 + k.Per * c) * um, Config.Player.PickupRadius * (1 + k.Per * (c + 1)) * um
	elseif id == "Stance" then
		before, after = k.Cap * c, k.Cap * (c + 1)
	else -- Luck, Difficulty, Thorns, Shock, ChestBonus: просто за штуку
		before, after = k.Per * c, k.Per * (c + 1)
	end
	return {
		id = "item:" .. id,
		kind = "item",
		item = id,
		stat = (STAT :: any)[id],
		from = c,
		to = c + 1,
		rarity = if k.Rare then "New" else "Upgrade", -- редкий синий, обычный чёрный
		lines = { { k.Line, before, after } },
	}
end

-- ---------- взять предмет ----------

function ItemService.Add(player: Player, id: string)
	local k = (K :: any)[id]
	if not k then
		return
	end
	local s = state(player)
	s.counts[id] = (s.counts[id] or 0) + 1
	if id == "MaxHP" then
		local max, hp = player:GetAttribute("MaxHP"), player:GetAttribute("HP")
		if typeof(max) == "number" then
			player:SetAttribute("MaxHP", max + k.Per)
		end
		if typeof(hp) == "number" then
			player:SetAttribute("HP", hp + k.Per)
		end
	elseif id == "MoveSpeed" then
		applySpeed(player)
	end
	publish(player)
end

-- сундук открыт: Сундучный даёт +Per за штуку, что есть сейчас
function ItemService.OnChestOpened(player: Player)
	local s = state(player)
	local n = s.counts.ChestBonus or 0
	if n > 0 then
		s.chestBonus += K.ChestBonus.Per * n
		publish(player)
	end
end

-- ---------- Шипы и Ток: когда игрока ударили ----------

function ItemService.OnHurt(player: Player)
	local s = states[player]
	if not s then
		return
	end
	local thorns, shock = s.counts.Thorns or 0, s.counts.Shock or 0
	if thorns == 0 and shock == 0 then
		return
	end
	local now = os.clock()
	if I.HitCooldown > 0 and now - s.hitAt < I.HitCooldown then
		return
	end
	s.hitAt = now
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local at = flat(root.Position)
	if thorns > 0 then
		local radius, dmg = K.Thorns.Radius, K.Thorns.Per * thorns
		local ids = {}
		for id, e in EnemyService.All() do
			if (flat(e.pos) - at).Magnitude <= radius + e.radius then
				table.insert(ids, id)
			end
		end
		for _, id in ids do
			EnemyService.Damage(id, dmg, nil, true, { player = player, weapon = "Thorns" }) -- без отлёта: враги остаются рядом
		end
		if remotes.ItemFx then
			remotes.ItemFx:FireAllClients("Thorns", root.Position, radius)
		end
	end
	if shock > 0 then
		local dmg, n = K.Shock.Per * shock, K.Shock.Targets
		local best: { { id: number, d: number, pos: Vector3 } } = {}
		for id, e in EnemyService.All() do
			local d = (flat(e.pos) - at).Magnitude
			if #best < n or d < best[#best].d then
				table.insert(best, { id = id, d = d, pos = e.pos })
				table.sort(best, function(a, b)
					return a.d < b.d
				end)
				if #best > n then
					table.remove(best)
				end
			end
		end
		local targets = {}
		for _, b in best do
			table.insert(targets, b.pos)
			EnemyService.Damage(b.id, dmg, nil, true, { player = player, weapon = "Shock" })
		end
		if #targets > 0 and remotes.ItemFx then
			remotes.ItemFx:FireAllClients("Shock", root.Position, targets)
		end
	end
end

-- ---------- Стойка: шаг ----------

function ItemService.Step(dt: number)
	if RunPause.Is() or dt <= 0 then
		return
	end
	for player, s in states do
		if (s.counts.Stance or 0) > 0 then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local pos = flat(root.Position)
				local last = s.last
				if last and (pos - last).Magnitude / dt > K.Stance.MoveEps then
					s.still = 0
				else
					s.still += dt
				end
				s.last = pos
			end
		end
	end
end

-- для замеров: сколько стоит бонус Стойки сейчас
function ItemService.StanceBonus(player: Player): number
	return stanceBonus(player)
end

function ItemService.ChestBonusNow(player: Player): number
	local s = states[player]
	return if s then s.chestBonus else 0
end

-- тест (Studio): сбросить всё
function ItemService.Reset(player: Player)
	states[player] = nil
	local s = state(player)
	s.still = 0
	publish(player)
end

-- ---------- запуск ----------

local function join(player: Player)
	local s = state(player)
	publish(player)
	player.CharacterAdded:Connect(function()
		task.defer(applySpeed, player)
	end)
	task.defer(applySpeed, player)
	-- Config.Test.GiveItems: предметы при входе (только Studio)
	local give = Config.Test.GiveItems
	if typeof(give) == "table" and RunService:IsStudio() then
		task.spawn(function()
			local t0 = os.clock()
			while typeof(player:GetAttribute("MaxHP")) ~= "number" and os.clock() - t0 < 10 and player.Parent do
				task.wait(0.1)
			end
			for id, n in give :: any do
				for _ = 1, n do
					ItemService.Add(player, id)
				end
			end
		end)
	end
	return s
end

function ItemService.Start()
	for _, p in Players:GetPlayers() do
		join(p)
	end
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(function(p)
		states[p] = nil
	end)
end

return ItemService
