-- Мутанты на базе игрока (задача 7.6).
-- Игрок из окна "База" (вкладка "Мутанты") ставит мутантов на СВОЮ базу. Мест столько, сколько даёт уровень базы.
-- Выставленные мутанты бродят по загону и каждую секунду приносят деньги.
-- Пока игрок не в игре, копится OfflineShare дохода, но не больше OfflineCapHours часов.
-- Список выставленных хранится в сохранении игрока (флаг Placed у мутанта), а не в базе:
-- базы выдаются заново при каждом заходе.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))
local BaseLevels = require(ReplicatedStorage:WaitForChild("BaseLevels"))
local MutantAbilities = require(ReplicatedStorage:WaitForChild("MutantAbilities"))
local MutantModels = require(ReplicatedStorage:WaitForChild("MutantModels"))

local CONFIG = {
	-- Доход вне игры: четверть обычного и не больше чем за 4 часа.
	-- Раньше было 50% за 8 часов: за ночь набегали сотни тысяч, и прокачка проходилась за один заход.
	OfflineShare = 0.25,
	OfflineCapHours = 4,
	WalkSpeed = 4, -- скорость прогулки мутанта по загону
	BaseMargin = 11, -- отступ от края базы, чтобы не лезли в забор
	IdleMin = 1.5,
	IdleMax = 4,
	RequestCooldown = 0.3,
}

local mapFolder = Workspace:WaitForChild("Map")

local folder = Instance.new("Folder")
folder.Name = "BaseMutants"
folder.Parent = mapFolder

local remote = ReplicatedStorage:FindFirstChild("BaseRemote")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "BaseRemote"
	remote.Parent = ReplicatedStorage
end

local rng = Random.new()

-- players[player] = { walkers = {[mutantId] = walker}, lastRequest = число }
local states = {}

local function getBasePart(player)
	local baseName = player:GetAttribute("BaseName")
	return baseName and mapFolder:FindFirstChild(baseName)
end

local function placedMutants(player)
	local list = {}
	if not _G.Money then return list end
	for _, m in ipairs(_G.Money.GetMutants(player)) do
		if m.Placed then
			table.insert(list, m)
		end
	end
	return list
end

-- Сколько мутантов можно поставить: зависит от уровня базы (атрибут выставляет BaseUpgrade).
local function slotsFor(player)
	return player:GetAttribute("BaseSlots") or MutantTypes.BaseSlots
end

-- Бонусы улучшений дома (доход, часы вне игры).
local function baseBonuses(player)
	if not _G.Money then
		return { Income = 0, OfflineHours = 0 }
	end
	return BaseLevels.Bonuses(_G.Money.GetBaseLevel(player), _G.Money.GetBaseUpgrades(player))
end

-- Доход в секунду выставленных мутантов игрока с учётом бонуса дома.
local function incomeOf(list, player)
	local sum = 0
	for _, m in ipairs(list) do
		sum += MutantTypes.Income(m.Type, m.Level)
	end
	if player then
		-- Бонус дома и бонус спутника (например, Помидорчик +5%) складываются.
		local bonus = baseBonuses(player).Income + (MutantAbilities.Passive(player).Income or 0)
		sum = math.floor(sum * (1 + bonus) + 0.5)
	end
	return sum
end

-- Случайная точка внутри загона в координатах базы.
local function randomSpot(basePart)
	local half = basePart.Size.X / 2 - CONFIG.BaseMargin
	return Vector3.new(rng:NextNumber(-half, half), 0, rng:NextNumber(-half, half))
end

local function makeLabel(model, m)
	local root = model.PrimaryPart
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromOffset(160, 44)
	gui.StudsOffset = Vector3.new(0, 5.5, 0)
	gui.MaxDistance = 90
	gui.Parent = root

	local name = Instance.new("TextLabel")
	name.Size = UDim2.new(1, 0, 0.55, 0)
	name.BackgroundTransparency = 1
	local level = MutantTypes.Level(m.Level)
	name.Text = MutantTypes.DisplayName(m.Type) .. (level > 1 and (" ур. " .. level) or "")
	name.Font = Enum.Font.GothamBold
	name.TextScaled = true
	name.TextColor3 = MutantTypes.RarityColor(m.Type)
	name.TextStrokeTransparency = 0.3
	name.Parent = gui

	local income = Instance.new("TextLabel")
	income.Position = UDim2.new(0, 0, 0.55, 0)
	income.Size = UDim2.new(1, 0, 0.45, 0)
	income.BackgroundTransparency = 1
	income.Text = "+$" .. MutantTypes.Income(m.Type, m.Level) .. "/сек"
	income.Font = Enum.Font.GothamBold
	income.TextScaled = true
	income.TextColor3 = Color3.fromRGB(120, 240, 130)
	income.TextStrokeTransparency = 0.3
	income.Parent = gui
end

local function spawnWalker(player, m, basePart)
	local model = MutantModels.Build(m.Type)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("MutantId", m.Id)
	makeLabel(model, m)

	local walker = {
		model = model,
		base = basePart,
		pos = randomSpot(basePart),
		target = nil,
		idle = rng:NextNumber(0.5, 2),
		yaw = rng:NextNumber(0, math.pi * 2),
		phase = rng:NextNumber(0, 10),
	}
	model:PivotTo(basePart.CFrame * CFrame.new(walker.pos.X, basePart.Size.Y / 2, walker.pos.Z))
	model.Parent = folder
	return walker
end

-- Приводит модели на базе в соответствие с сохранением (поставили, сняли, продали).
local function syncModels(player)
	local st = states[player]
	if not st then return end
	local basePart = getBasePart(player)
	if not basePart then return end

	local wanted = {}
	for _, m in ipairs(placedMutants(player)) do
		wanted[m.Id] = m
		if not st.walkers[m.Id] then
			st.walkers[m.Id] = spawnWalker(player, m, basePart)
		end
	end
	for id, w in pairs(st.walkers) do
		if not wanted[id] then
			w.model:Destroy()
			st.walkers[id] = nil
		end
	end
end

local function sendList(player)
	if not _G.Money then return end
	local list = _G.Money.GetMutants(player)
	remote:FireClient(player, "List", list, slotsFor(player), incomeOf(placedMutants(player), player))
end

local function onDataLoaded(player)
	states[player] = { walkers = {}, lastRequest = 0 }
	syncModels(player)

	-- Доход вне игры: половина обычного, максимум за 8 часов.
	local offline = _G.Money.TakeOfflineSeconds(player)
	local capped = math.min(offline, (CONFIG.OfflineCapHours + baseBonuses(player).OfflineHours) * 3600)
	local earned = math.floor(incomeOf(placedMutants(player), player) * capped * CONFIG.OfflineShare)
	if earned > 0 then
		_G.Money.Add(player, earned)
		remote:FireClient(player, "Offline", earned, math.floor(capped / 60))
	end
	sendList(player)
end

local function watchPlayer(player)
	if player:GetAttribute("DataLoaded") then
		task.spawn(onDataLoaded, player)
	else
		local conn
		conn = player:GetAttributeChangedSignal("DataLoaded"):Connect(function()
			if player:GetAttribute("DataLoaded") then
				conn:Disconnect()
				onDataLoaded(player)
			end
		end)
	end
	-- Базу улучшили: мест стало больше, обновить окно.
	player:GetAttributeChangedSignal("BaseSlots"):Connect(function()
		if states[player] then
			sendList(player)
		end
	end)
	-- Игрок взял мутанта с собой или вернул: убрать модель с базы и обновить окно.
	player:GetAttributeChangedSignal("CompanionId"):Connect(function()
		if states[player] then
			syncModels(player)
			sendList(player)
		end
	end)
	-- Смеситель или торговец изменили число мутантов: обновить окно у игрока.
	player:GetAttributeChangedSignal("Mutants"):Connect(function()
		if states[player] then
			syncModels(player)
			sendList(player)
		end
	end)
end

Players.PlayerAdded:Connect(watchPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	watchPlayer(p)
end

Players.PlayerRemoving:Connect(function(player)
	local st = states[player]
	if st then
		for _, w in pairs(st.walkers) do
			w.model:Destroy()
		end
	end
	states[player] = nil
end)

remote.OnServerEvent:Connect(function(player, action, mutantId)
	local st = states[player]
	if not st or not _G.Money then return end
	local now = os.clock()
	if now - st.lastRequest < CONFIG.RequestCooldown then return end
	st.lastRequest = now

	if action == "RequestList" then
		sendList(player)
		return
	end
	if type(mutantId) ~= "string" or #mutantId > 64 then return end

	local mutant
	for _, m in ipairs(_G.Money.GetMutants(player)) do
		if m.Id == mutantId then
			mutant = m
			break
		end
	end
	if not mutant then return end

	if action == "Place" then
		if mutant.Placed then return end
		if player:GetAttribute("CompanionId") == mutant.Id then
			remote:FireClient(player, "Notice", "Этот мутант сейчас с тобой. Сначала нажми \"Оставить\".")
			return
		end
		local slots = slotsFor(player)
		if #placedMutants(player) >= slots then
			remote:FireClient(player, "Notice", "На базе все места заняты (" .. slots .. "). Улучши базу, сними кого-нибудь или продай.")
			return
		end
		_G.Money.SetMutantPlaced(player, mutantId, true)
	elseif action == "Unplace" then
		if not mutant.Placed then return end
		_G.Money.SetMutantPlaced(player, mutantId, false)
	elseif action == "Upgrade" then
		local price = MutantTypes.UpgradePrice(mutant.Type, mutant.Level)
		if not price then
			remote:FireClient(player, "Notice", "Этот мутант уже максимального уровня")
			return
		end
		if not _G.Money.Spend(player, price) then
			remote:FireClient(player, "Notice", "Не хватает денег: нужно $" .. price)
			return
		end
		local newLevel = MutantTypes.Level(mutant.Level) + 1
		_G.Money.SetMutantLevel(player, mutantId, newLevel)
		-- Модель на базе пересоздаётся, чтобы обновилась табличка с уровнем и доходом.
		local w = st.walkers[mutantId]
		if w then
			w.model:Destroy()
			st.walkers[mutantId] = nil
		end
		remote:FireClient(player, "Upgraded", MutantTypes.DisplayName(mutant.Type) .. " теперь ур. " .. newLevel .. ": $" .. MutantTypes.Income(mutant.Type, newLevel) .. "/сек")
	else
		return
	end
	syncModels(player)
	sendList(player)
end)

-- Доход: раз в секунду каждому игроку сумма дохода его выставленных мутантов.
task.spawn(function()
	while true do
		task.wait(1)
		for player in pairs(states) do
			local income = incomeOf(placedMutants(player), player)
			player:SetAttribute("IncomePerSecond", income)
			if income > 0 then
				_G.Money.Add(player, income)
			end
		end
	end
end)

-- Прогулка по загону: мутант стоит, потом идёт в случайную точку, подпрыгивая на ходу.
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.1)
	for _, st in pairs(states) do
		for _, w in pairs(st.walkers) do
			if w.base.Parent and w.model.Parent then
				local moving = false
				if w.target then
					local d = w.target - w.pos
					local dist = d.Magnitude
					if dist < 0.5 then
						w.target = nil
						w.idle = rng:NextNumber(CONFIG.IdleMin, CONFIG.IdleMax)
					else
						local step = math.min(CONFIG.WalkSpeed * dt, dist)
						w.pos += d.Unit * step
						local desired = math.atan2(-d.X, -d.Z)
						local diff = (desired - w.yaw + math.pi) % (math.pi * 2) - math.pi
						w.yaw += math.clamp(diff, -4 * dt, 4 * dt)
						moving = true
					end
				else
					w.idle -= dt
					if w.idle <= 0 then
						w.target = randomSpot(w.base)
					end
				end
				w.phase += dt * (moving and 9 or 2)
				local hop = moving and math.abs(math.sin(w.phase)) * 0.45 or math.sin(w.phase) * 0.05
				w.model:PivotTo(w.base.CFrame * CFrame.new(w.pos.X, w.base.Size.Y / 2 + hop, w.pos.Z) * CFrame.Angles(0, w.yaw, 0))
			end
		end
	end
end)
