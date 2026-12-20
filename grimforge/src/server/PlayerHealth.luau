--!strict
-- HP игрока, смерть и возрождение союзника (задачи 2.2, К1; Б9, Б10, Б41, Б42).
-- Своё HP на сервере: атрибуты HP и MaxHP на Player, старт Config.Player.HP. Humanoid не убиваем (иначе Roblox сам
-- перезапустит персонажа): при 0 HP тело ложится на спину и остаётся лежать (HumanoidRootPart закреплён). Это одно из двух
-- исключений из правила «аватар не трогать» (Б41): скин, одежду и аксессуары не меняем.
-- Мёртв = атрибут Fallen = true на Player (его читают оружие, враги, кристаллы, сундуки) и Dead = true на модели персонажа.
-- Живой в зоне вокруг тела заполняет круг (Config.Death.ReviveTime), вышел: убывает быстрее. Полный круг: встаёт с полным HP,
-- InvulnTime секунд неуязвим, мигает (мигание рисует клиент, DeathView). Умерли все: RunOver, экран смерти, лобби.
-- Мт2 (Б44): возрождение за Robux. Умер последний живой: Config.Donate.ReviveWindow секунд кнопка «Возродиться за 29 R$»
-- (атрибут ReplicatedStorage ReviveUntil), экран смерти ждёт; пока открыто окно покупки, ждёт ещё (до PendingTimeout).
-- В коопе лежащий может купить в любой момент. Оплата (Donate, ProcessReceipt) вызывает PlayerHealth.GrantRevive:
-- встаёт на месте тела, полное HP, 2 с неуязвим, враги вокруг отходят. Не больше ReviveMax раз за забег.
-- Тест (только Studio): манекен-союзник Config.Test.Ally, клавиши KillKey и AllyKillKey.
-- Работает только на сервере забега (запускает Enemies.server.luau). Числа: Config.Player, Config.Death.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local Donate = require(ServerScriptService:WaitForChild("Donate"))

local D = Config.Death
local DN = Config.Donate

local PlayerHealth = {}

-- состояние каждого участника: игрок или манекен-союзник (ключ: Player или модель манекена)
type Body = {
	dead: boolean,
	progress: number,
	standCF: CFrame?,
	invulnUntil: number,
}
local bodies: { [any]: Body } = {}
local ally: Model? = nil
local runOver = false
local revivesUsed = 0 -- Мт2: куплено возрождений за этот забег
local reviveWindow = false -- Мт2: идут секунды кнопки перед экраном смерти

local function body(key: any): Body
	local b = bodies[key]
	if not b then
		b = { dead = false, progress = 0, standCF = nil, invulnUntil = 0 }
		bodies[key] = b
	end
	return b :: Body
end

local function rootOf(model: Model?): BasePart?
	local r = model and model:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- все участники забега: { key, модель, игрок или nil }
local function members(): { { key: any, model: Model, player: Player? } }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, { key = p, model = p.Character, player = p })
		end
	end
	if ally and ally.Parent then
		table.insert(list, { key = ally, model = ally, player = nil })
	end
	return list
end

local function setup(player: Player)
	player:SetAttribute("MaxHP", Config.Player.HP)
	player:SetAttribute("HP", Config.Player.HP)
	player:SetAttribute("Fallen", false)
end

-- ---------- смерть ----------

-- тело ложится на спину на месте смерти; HumanoidRootPart закреплён, пока не возродят
local function layDown(model: Model, b: Body)
	local root = rootOf(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not (root and hum) then
		return
	end
	local from = model:GetPivot()
	b.standCF = from
	local floorY = root.Position.Y - (hum.HipHeight + root.Size.Y / 2)
	-- пол ищем лучом вниз от тела (точнее, чем по росту персонажа, если он ещё падает)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -20, 0), params)
	if hit then
		floorY = hit.Position.Y
	end
	model:SetAttribute("FloorY", floorY)
	local _, yaw, _ = from:ToOrientation()
	local to = CFrame.new(from.Position.X, floorY + D.LieHeight, from.Position.Z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(90), 0, 0)
	root.Anchored = true -- сервер хозяин тела: игрок его больше не двигает
	task.spawn(function()
		local t = 0
		while t < D.FallTime and model.Parent and b.dead do
			t += RunService.Heartbeat:Wait()
			local a = math.clamp(t / D.FallTime, 0, 1)
			a = a * a -- падает всё быстрее
			model:PivotTo(from:Lerp(to, a))
		end
		if model.Parent and b.dead then
			model:PivotTo(to)
		end
	end)
end

local function anyAlive(): boolean
	for _, m in members() do
		if not bodies[m.key] or not (bodies[m.key] :: Body).dead then
			return true
		end
	end
	return false
end

-- забег кончился: тёмный экран с фразой (клиент), потом лобби (до К2 просто возвращаем всех в лобби)
local function endRun()
	if runOver then
		return
	end
	runOver = true
	local phrases = D.Screen.Phrases
	ReplicatedStorage:SetAttribute("DeathPhrase", phrases[math.random(#phrases)])
	ReplicatedStorage:SetAttribute("RunOver", true)
	task.delay(D.Screen.Time, function()
		-- К2: после экрана смерти зал итогов (RunResults), оттуда кнопки «Ещё раз» и «В лобби»
		local extra = {}
		if ally and ally.Parent then
			table.insert(extra, ally)
		end
		require(ServerScriptService:WaitForChild("RunResults")).Begin(extra)
	end)
end

-- Мт2: все легли. Если возрождения за Robux ещё есть и лежит настоящий игрок: окно с кнопкой, потом экран смерти
local function beginEnd()
	if runOver or reviveWindow then
		return
	end
	local anyPlayer = false
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("Fallen") == true then
			anyPlayer = true
		end
	end
	if revivesUsed >= DN.ReviveMax or not anyPlayer then
		endRun()
		return
	end
	reviveWindow = true
	local t0 = os.clock()
	ReplicatedStorage:SetAttribute(DN.Attr.Until, workspace:GetServerTimeNow() + DN.ReviveWindow)
	task.spawn(function()
		while not runOver and not anyAlive() and revivesUsed < DN.ReviveMax do
			local elapsed = os.clock() - t0
			if elapsed >= DN.ReviveWindow and (not Donate.HasPendingRevive() or elapsed >= DN.ReviveWindow + DN.PendingTimeout) then
				break
			end
			task.wait(0.1)
		end
		reviveWindow = false
		ReplicatedStorage:SetAttribute(DN.Attr.Until, 0)
		if not runOver and not anyAlive() then
			endRun()
		end
	end)
end

local function kill(key: any, model: Model)
	local b = body(key)
	if b.dead then
		return
	end
	b.dead = true
	b.progress = 0
	b.invulnUntil = 0
	model:SetAttribute("Dead", true)
	model:SetAttribute("Revive", 0)
	model:SetAttribute("InvulnUntil", 0)
	if typeof(key) == "Instance" and key:IsA("Player") then
		key:SetAttribute("HP", 0)
		key:SetAttribute("Fallen", true)
	end
	layDown(model, b)
	if not anyAlive() then
		beginEnd()
	end
end

local function revive(key: any, model: Model)
	local b = body(key)
	if not b.dead then
		return
	end
	b.dead = false
	b.progress = 0
	local root = rootOf(model)
	if b.standCF then
		model:PivotTo(b.standCF)
	end
	if root then
		root.Anchored = false
	end
	b.invulnUntil = workspace:GetServerTimeNow() + D.InvulnTime
	model:SetAttribute("Dead", false)
	model:SetAttribute("Revive", 0)
	model:SetAttribute("InvulnUntil", b.invulnUntil)
	if typeof(key) == "Instance" and key:IsA("Player") then
		key:SetAttribute("HP", key:GetAttribute("MaxHP") or Config.Player.HP)
		key:SetAttribute("Fallen", false)
	end
end

-- Мт2: оплаченное возрождение (зовёт Donate после чека); false, если выдать нельзя (игрок уже стоит, забег кончился, лимит)
function PlayerHealth.GrantRevive(player: Player): boolean
	local b = bodies[player]
	if runOver or not (b and b.dead) or revivesUsed >= DN.ReviveMax or not player.Character then
		return false
	end
	revivesUsed += 1
	ReplicatedStorage:SetAttribute(DN.Attr.Used, revivesUsed)
	revive(player, player.Character)
	local root = rootOf(player.Character)
	if root then
		EnemyService.PushAway(root.Position, DN.PushRadius) -- иначе его сразу убьют
	end
	return true
end

-- ---------- зона возрождения ----------

local function stepRevive(dt: number)
	if runOver then
		return
	end
	local list = members()
	for _, dead in list do
		local b = bodies[dead.key]
		if not (b and b.dead) then
			continue
		end
		local root = rootOf(dead.model)
		if not root then
			continue
		end
		local inside = false
		for _, other in list do
			local ob = bodies[other.key]
			if other ~= dead and not (ob and ob.dead) then
				local r = rootOf(other.model)
				if r and (flat(r.Position) - flat(root.Position)).Magnitude <= D.Radius then
					inside = true
					break
				end
			end
		end
		local before = b.progress
		if inside then
			b.progress = math.min(1, b.progress + dt / D.ReviveTime)
		else
			b.progress = math.max(0, b.progress - dt / D.DrainTime)
		end
		if b.progress >= 1 then
			revive(dead.key, dead.model)
		elseif b.progress ~= before then
			local shown = math.floor(b.progress * 1000 + 0.5) / 1000
			if dead.model:GetAttribute("Revive") ~= shown then
				dead.model:SetAttribute("Revive", shown)
			end
		end
	end
end

-- ---------- урон ----------

-- урон игроку; false, если урон не прошёл (игрок лежит, неуязвим после возрождения или выбирает карточку)
function PlayerHealth.Damage(player: Player, amount: number): boolean
	local b = body(player)
	if b.dead or player:GetAttribute(Config.Levels.Attr.Choosing) then
		return false -- У1 (Б13): пока открыт экран прокачки, игрок неуязвим
	end
	if b.invulnUntil > workspace:GetServerTimeNow() then
		return false -- К1: 2 секунды после возрождения урон не проходит
	end
	local hp = player:GetAttribute("HP")
	if typeof(hp) ~= "number" then
		return false
	end
	hp = math.max(0, hp - amount)
	player:SetAttribute("HP", hp)
	if hp <= 0 and player.Character then
		kill(player, player.Character)
	end
	ItemService.OnHurt(player) -- Пр1: Шипы и Ток срабатывают на каждый полученный удар
	return true
end

-- У1: «Лечение»: +amount HP, не выше MaxHP
function PlayerHealth.Heal(player: Player, amount: number)
	local hp, max = player:GetAttribute("HP"), player:GetAttribute("MaxHP")
	if typeof(hp) == "number" and typeof(max) == "number" and not player:GetAttribute("Fallen") then
		player:SetAttribute("HP", math.min(max, hp + amount))
	end
end

function PlayerHealth.IsFallen(player: Player): boolean
	return player:GetAttribute("Fallen") == true
end

-- ---------- тест в Studio ----------

local function makeAlly(first: Player)
	local cfg = Config.Test.Ally
	if not cfg then
		return
	end
	task.spawn(function()
		local character = first.Character or first.CharacterAdded:Wait()
		local root = character:WaitForChild("HumanoidRootPart") :: BasePart
		task.wait(1.5) -- пусть игрок встанет на место
		local ok, m = pcall(function()
			return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
		end)
		if not ok then
			warn("[Смерть] не удалось собрать манекен-союзник: " .. tostring(m))
			return
		end
		local model = m :: Model
		model.Name = "TestAlly"
		local off = cfg.Offset
		model:PivotTo(root.CFrame * CFrame.new(off[1], 0, off[2]))
		local r = model:WaitForChild("HumanoidRootPart") :: BasePart
		r.Anchored = true
		model:SetAttribute("Dead", false)
		CollectionService:AddTag(model, "GrimforgeDummy")
		model.Parent = workspace
		ally = model
	end)
end

local function setupRemote()
	local ev = Instance.new("RemoteEvent")
	ev.Name = "DeathTest"
	ev.Parent = ReplicatedStorage
	ev.OnServerEvent:Connect(function(player, action)
		if not RunService:IsStudio() then
			return
		end
		if action == "Kill" and player.Character then
			kill(player, player.Character)
		elseif action == "KillAlly" and ally then
			kill(ally, ally)
		end
	end)
end

function PlayerHealth.Start()
	ReplicatedStorage:SetAttribute("RunOver", false)
	ReplicatedStorage:SetAttribute(DN.Attr.Until, 0)
	ReplicatedStorage:SetAttribute(DN.Attr.Used, 0)
	Donate.SetReviveHandler(PlayerHealth.GrantRevive)
	for _, p in Players:GetPlayers() do
		setup(p)
	end
	Players.PlayerAdded:Connect(setup)
	Players.PlayerRemoving:Connect(function(p)
		bodies[p] = nil
		task.defer(function()
			if not runOver and #Players:GetPlayers() > 0 and not anyAlive() then
				endRun()
			end
		end)
	end)
	RunService.Heartbeat:Connect(stepRevive)
	setupRemote()
	local first = Players:GetPlayers()[1]
	if RunService:IsStudio() and Config.Test.Ally then
		if first then
			makeAlly(first)
		else
			local c
			c = Players.PlayerAdded:Connect(function(p)
				c:Disconnect()
				makeAlly(p)
			end)
		end
	end
end

return PlayerHealth
