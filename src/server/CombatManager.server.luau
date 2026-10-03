local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))
local MutantAbilities = require(ReplicatedStorage:WaitForChild("MutantAbilities"))
local BeakerModels = require(ReplicatedStorage:WaitForChild("BeakerModels"))
local WeaponTypes = require(ReplicatedStorage:WaitForChild("WeaponTypes"))

local CONFIG = {
	NetStunDuration = 2,
	PickupStunBonus = 2,
	GrabWindow = 5,
	MobBeakerCount = 1,
	BossBeakerCount = 1,
	-- Какая ДНК выпадает и шанс смешанной задаются в BeakerTypes (Drops, HybridChance).
	EjectDistanceMin = 6, -- мензурка вылетает из моба и падает на таком расстоянии
	EjectDistanceMax = 9,
	EjectTime = 0.55, -- сколько секунд летит
	EjectHeight = 5, -- высота дуги
	PlayerBaseSpeed = 32, -- обычная скорость игрока (без ботинок), как в Equipment.DefaultWalkSpeed
	-- Скорость погони относительно обычной скорости игрока.
	-- Решение автора 30.09.2026: мобы на 10% быстрее обычной скорости игрока. Убежать помогают
	-- фора после подбора (PickupStunBonus), ботинки, а позже улучшения дома и мутанты-помощники.
	MobChaseMultiplier = 1.10,
	BossChaseMultiplier = 1.20,
	EnrageSpeedMultiplier = 1.5,
	EnrageSnapRadius = 12,
	-- Злость: если оглушать моба и не подбирать мензурку, он злится.
	IrritationLimit = 3, -- столько попаданий без подбора мензурки моб терпит, на следующем бросается на игрока
	FuriousChaseMultiplier = 1.25, -- скорость злого моба относительно игрока
	FuriousTime = 12, -- столько секунд злой моб гонится, потом остывает
	KnockbackSpeed = 90, -- сила удара: насколько далеко отлетает игрок
	KnockbackUp = 45,
	-- Устойчивость к оглушению по зонам: доля, на которую короче оглушение (0.3 = на 30% короче).
	StunResist = { Zone1 = 0, Zone2 = 0.3 },
	CatchRadius = 6,
	PickupRadius = 5,
	BeakerScale = 2,
	CarryHeight = 6,
	CarrySpacing = 2.2,
	SafeZoneName = "Center",
}

local mapFolder = Workspace:WaitForChild("Map")
local terrain = Workspace.Terrain
local mobsFolder = mapFolder:WaitForChild("Mobs")
local bossesFolder = mapFolder:WaitForChild("Bosses")
local safeRadius = mapFolder:WaitForChild(CONFIG.SafeZoneName).Size.Y / 2

local remote = ReplicatedStorage:FindFirstChild("FireNet")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "FireNet"
	remote.Parent = ReplicatedStorage
end

local fx = ReplicatedStorage:FindFirstChild("NetFX")
if not fx then
	fx = Instance.new("RemoteEvent")
	fx.Name = "NetFX"
	fx.Parent = ReplicatedStorage
end

-- Визуал выстрела для ружья-сетки и транквилизатора (сетку-бросок рисует NetFX, как раньше).
local weaponFx = ReplicatedStorage:FindFirstChild("WeaponFX")
if not weaponFx then
	weaponFx = Instance.new("RemoteEvent")
	weaponFx.Name = "WeaponFX"
	weaponFx.Parent = ReplicatedStorage
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = {terrain}
local function groundAt(x, z)
	local res = Workspace:Raycast(Vector3.new(x, 260, z), Vector3.new(0, -520, 0), groundParams)
	return res and res.Position.Y or 0.5
end

local carried = {}
local groundBeakers = {}
local activeBeakers = {}

local function isBossModel(model)
	return model:GetAttribute("BossType") ~= nil
end

-- Мензурка это модель из BeakerModels: стекло (glass) + жидкость, пробка, фигурка, аура, подпись.
-- Возвращаем glass и саму модель: весь остальной код двигает и удаляет их парой (glass, liquid).
local function makeBeaker(typeId)
	local model = BeakerModels.Build(typeId, CONFIG.BeakerScale)
	model.Parent = mapFolder
	return model.PrimaryPart, model
end

local function setBeakerCFrame(glass, liquid, cf)
	if liquid:IsA("Model") then
		liquid:PivotTo(cf)
	else
		glass.CFrame = cf
		liquid.CFrame = cf
	end
end

local function placeBeakerOnGround(glass, liquid, pos)
	local y = groundAt(pos.X, pos.Z)
	local cf = CFrame.new(pos.X, y + 1.4 * CONFIG.BeakerScale, pos.Z)
		* CFrame.Angles(0, math.random() * math.pi * 2, math.rad(90))
	glass.Anchored = true
	setBeakerCFrame(glass, liquid, cf)
end

local function removeGroundEntry(glass)
	for i = #groundBeakers, 1, -1 do
		if groundBeakers[i].glass == glass then
			table.remove(groundBeakers, i)
			break
		end
	end
end

local function pickup(entry, player)
	removeGroundEntry(entry.glass)

	entry.glass.Anchored = true
	entry.glass.CanCollide = false

	local wasBorderCatch = entry.glass:GetAttribute("FromBorderCatch") == true
	entry.glass:SetAttribute("FromBorderCatch", nil)
	entry.glass:SetAttribute("JustReturned", nil)

	carried[player] = carried[player] or {}
	table.insert(carried[player], {beaker = entry.glass, liquid = entry.liquid, model = entry.model})

	local model = entry.model
	if model and model.Parent and not model:GetAttribute("AnyGrabbed") then
		model:SetAttribute("Irritation", 0)
		model:SetAttribute("AnyGrabbed", true)
		model:SetAttribute("Angry", true)
		model:SetAttribute("ChaseUserId", player.UserId)
		local mult = isBossModel(model) and CONFIG.BossChaseMultiplier or CONFIG.MobChaseMultiplier
		local passive = MutantAbilities.Passive(player)
		-- Спутник может замедлять погоню (Грибопень).
		model:SetAttribute("ChaseSpeed", CONFIG.PlayerBaseSpeed * mult * (1 - (passive.ChaseSlow or 0)))
		-- Спутник может дать рывок в начале погони (Помидоро-морковь, Мини-пугало).
		if passive.ChaseBoost then
			local token = (player:GetAttribute("BoostToken") or 0) + 1
			player:SetAttribute("BoostToken", token)
			player:SetAttribute("TempSpeedMult", passive.ChaseBoost.Mult)
			task.delay(passive.ChaseBoost.Time, function()
				if player.Parent and player:GetAttribute("BoostToken") == token then
					player:SetAttribute("TempSpeedMult", nil)
				end
			end)
		end

		if wasBorderCatch then
			model:SetAttribute("Enraged", true)
			model:SetAttribute("EnrageSpeed", CONFIG.PlayerBaseSpeed * CONFIG.EnrageSpeedMultiplier)
			model:SetAttribute("EnrageSnap", CONFIG.EnrageSnapRadius)
		else
			model:SetAttribute("Enraged", false)
		end

		local startPos = model:GetPivot().Position
		model:SetAttribute("ChaseHomeX", startPos.X)
		model:SetAttribute("ChaseHomeY", startPos.Y)
		model:SetAttribute("ChaseHomeZ", startPos.Z)

		model:SetAttribute("StunEndsAt", Workspace:GetServerTimeNow() + CONFIG.PickupStunBonus)
		model:SetAttribute("Stunned", true)
		local stunId = (model:GetAttribute("StunId") or 0) + 1
		model:SetAttribute("StunId", stunId)
		task.delay(CONFIG.PickupStunBonus, function()
			if model.Parent and model:GetAttribute("StunId") == stunId then
				model:SetAttribute("Stunned", false)
			end
		end)
	end
end

local function returnBeakersOnLeave(model, player)
	local list = carried[player]
	if not list then return end
	for i = #list, 1, -1 do
		local item = list[i]
		if item.model == model then
			local mp = model.Parent and model:GetPivot().Position or Vector3.new(0, 0, 0)
			local ang = math.random() * math.pi * 2
			local pos = Vector3.new(mp.X + math.cos(ang) * 3, mp.Y, mp.Z + math.sin(ang) * 3)
			placeBeakerOnGround(item.beaker, item.liquid, pos)

			item.beaker:SetAttribute("JustReturned", true)
			local entry = {glass = item.beaker, liquid = item.liquid, model = model}
			table.insert(groundBeakers, entry)
			local list2 = activeBeakers[model]
			if list2 then table.insert(list2, entry) end

			table.remove(list, i)
		end
	end
end

local function releaseAll(player)
	local list = carried[player]
	if not list then return end
	local models = {}
	for _, item in ipairs(list) do
		models[item.model] = true
	end
	for model in pairs(models) do
		returnBeakersOnLeave(model, player)
	end
	carried[player] = nil
end

-- "Zzz" над уснувшим от транквилизатора мобом: буквы покачиваются и исчезают, когда он проснётся.
local function showSleepZ(model, duration)
	-- Неподвижная точка над мобом: спящий моб падает на бок, а "Zzz" остаётся на месте.
	local cf, size = model:GetBoundingBox()
	local anchor = Instance.new("Attachment")
	anchor.Name = "SleepZ"
	anchor.WorldPosition = cf.Position + Vector3.new(0, size.Y / 2 + 2, 0)
	anchor.Parent = Workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(90, 60)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 120
	gui.Parent = anchor
	for i, info in ipairs({ { 0.05, 0.55, 26 }, { 0.35, 0.3, 20 }, { 0.6, 0.05, 15 } }) do
		local z = Instance.new("TextLabel")
		z.BackgroundTransparency = 1
		z.Position = UDim2.fromScale(info[1], info[2])
		z.Size = UDim2.fromOffset(info[3] + 6, info[3] + 6)
		z.Font = Enum.Font.FredokaOne
		z.TextSize = info[3]
		z.Text = "Z"
		z.TextColor3 = Color3.fromRGB(190, 220, 255)
		z.TextStrokeTransparency = 0.2
		z.Parent = gui
		TweenService:Create(z, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, i * 0.25),
			{ Position = UDim2.fromScale(info[1] + 0.05, info[2] - 0.12) }):Play()
	end
	task.delay(duration, function()
		anchor:Destroy()
	end)
end

-- Удар злого моба: сервер просит клиента отбросить своего персонажа (персонажем управляет клиент).
local knockRemote = ReplicatedStorage:FindFirstChild("Knockback")
if not knockRemote then
	knockRemote = Instance.new("RemoteEvent")
	knockRemote.Name = "Knockback"
	knockRemote.Parent = ReplicatedStorage
end

-- Красные "!!" над злым мобом.
local function showFuryMark(model, duration)
	local root = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	if not root then return end
	local _, size = model:GetBoundingBox()
	local gui = Instance.new("BillboardGui")
	gui.Name = "FuryMark"
	gui.Size = UDim2.fromOffset(60, 50)
	gui.StudsOffsetWorldSpace = Vector3.new(0, size.Y * 0.6 + 1.5, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 150
	gui.Parent = root
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = "!!"
	t.TextColor3 = Color3.fromRGB(255, 60, 50)
	t.TextStrokeTransparency = 0
	t.Parent = gui
	task.delay(duration, function()
		gui:Destroy()
	end)
end

-- Моб устал от оглушений без подбора: бросается на того, кто его оглушал.
local function goFurious(model, player)
	local char = player and player.Character
	if not char or not model.Parent then return end
	model:SetAttribute("Irritation", 0)
	model:SetAttribute("Stunned", false)
	model:SetAttribute("StunId", (model:GetAttribute("StunId") or 0) + 1)
	model:SetAttribute("Furious", true)
	model:SetAttribute("Angry", true)
	model:SetAttribute("Enraged", false)
	model:SetAttribute("ChaseUserId", player.UserId)
	model:SetAttribute("ChaseSpeed", CONFIG.PlayerBaseSpeed * CONFIG.FuriousChaseMultiplier
		* (1 - (MutantAbilities.Passive(player).ChaseSlow or 0)))
	local furyId = (model:GetAttribute("FuryId") or 0) + 1
	model:SetAttribute("FuryId", furyId)
	showFuryMark(model, CONFIG.FuriousTime)
	task.delay(CONFIG.FuriousTime, function()
		if model.Parent and model:GetAttribute("Furious") and model:GetAttribute("FuryId") == furyId then
			model:SetAttribute("Furious", false)
			model:SetAttribute("Angry", false)
		end
	end)
end

local Combat = {}
Combat.CatchRadius = CONFIG.CatchRadius

function Combat.GetChaseTarget(model)
	local id = model:GetAttribute("ChaseUserId")
	return id and Players:GetPlayerByUserId(id)
end

-- duration: сколько секунд цель оглушена (у каждого оружия своё). По умолчанию как у сетки.
-- kind: каким оружием ("Net", "NetGun", "Tranq"). От транквилизатора моб засыпает, а не накрывается сеткой.
-- player: кто оглушил (на него бросится злой моб).
function Combat.Stun(model, duration, kind, player)
	duration = duration or CONFIG.NetStunDuration
	if not model.Parent then return end
	if model:GetAttribute("Angry") then return end

	-- Каждое попадание без подбора мензурки злит моба (даже по уже оглушённому).
	-- Подобрал мензурку, и злость сбрасывается (см. pickup).
	if player then
		local irritation = (model:GetAttribute("Irritation") or 0) + 1
		model:SetAttribute("Irritation", irritation)
		if irritation > CONFIG.IrritationLimit + (MutantAbilities.Passive(player).IrritationExtra or 0) then
			goFurious(model, player)
			return
		end
	end
	if model:GetAttribute("Stunned") then return end

	-- Во второй зоне и дальше мобы выбираются из оглушения быстрее.
	duration *= 1 - (CONFIG.StunResist[model:GetAttribute("Zone")] or 0)
	-- Спутник может удлинять оглушение (Грибочек, Мини-леший).
	local passive = MutantAbilities.Passive(player)
	duration = duration * (1 + (passive.StunMult or 0)) + (passive.StunBonus or 0)
	model:SetAttribute("StunEndsAt", Workspace:GetServerTimeNow() + duration)

	local stunId = (model:GetAttribute("StunId") or 0) + 1
	model:SetAttribute("StunId", stunId)
	model:SetAttribute("AnyGrabbed", false)
	model:SetAttribute("StunKind", kind or "Net")
	model:SetAttribute("Stunned", true)
	if kind == "Tranq" then
		showSleepZ(model, duration)
	end

	local mp = model:GetPivot().Position

	local prevSpawned = activeBeakers[model]
	if prevSpawned then
		for _, e in ipairs(prevSpawned) do
			if not e.glass:GetAttribute("JustReturned") and e.glass.Parent then
				removeGroundEntry(e.glass)
				e.glass:Destroy()
				if e.liquid.Parent then e.liquid:Destroy() end
			end
		end
	end

	local count = isBossModel(model) and CONFIG.BossBeakerCount or CONFIG.MobBeakerCount
	local spawned = {}

	local mobName = model:GetAttribute("MobType") or model:GetAttribute("BossType")

	for i = 1, count do
		-- Вид ДНК зависит от моба: морковь роняет ДНК моркови, иногда смешанную.
		-- Вид ДНК решается один раз на всю жизнь моба: сколько его ни оглушай, выпадет та же.
		local typeId = model:GetAttribute("DnaType")
		if not BeakerTypes.IsValid(typeId) then
			typeId = BeakerTypes.RollForMob(mobName, isBossModel(model))
			model:SetAttribute("DnaType", typeId)
		end
		local glass, liquid = makeBeaker(typeId)
		local entry = {glass = glass, liquid = liquid, model = model}
		table.insert(spawned, entry)

		-- Мензурка вылетает из моба дугой и падает в нескольких шагах от него.
		-- Поднять её можно только когда приземлится.
		local ang = (i - 1) * (math.pi * 2 / count) + math.random() * math.pi * 2
		local dist = CONFIG.EjectDistanceMin + math.random() * (CONFIG.EjectDistanceMax - CONFIG.EjectDistanceMin)
		local landX, landZ = mp.X + math.cos(ang) * dist, mp.Z + math.sin(ang) * dist
		local landY = groundAt(landX, landZ) + 1.4 * CONFIG.BeakerScale
		local from = mp + Vector3.new(0, 3, 0)
		local to = Vector3.new(landX, landY, landZ)
		local spin = math.random() * math.pi * 2
		task.spawn(function()
			local t0 = os.clock()
			while true do
				local a = math.clamp((os.clock() - t0) / CONFIG.EjectTime, 0, 1)
				if not glass.Parent then return end
				local pos = from:Lerp(to, a) + Vector3.new(0, math.sin(a * math.pi) * CONFIG.EjectHeight, 0)
				setBeakerCFrame(glass, liquid, CFrame.new(pos) * CFrame.Angles(0, spin + a * 6, math.rad(90) + (1 - a) * 2))
				if a >= 1 then break end
				RunService.Heartbeat:Wait()
			end
			placeBeakerOnGround(glass, liquid, to)
			table.insert(groundBeakers, entry)
		end)
	end

	activeBeakers[model] = spawned

	task.delay(CONFIG.GrabWindow, function()
		if model:GetAttribute("StunId") ~= stunId then return end
		if model:GetAttribute("AnyGrabbed") then return end
		for _, e in ipairs(spawned) do
			removeGroundEntry(e.glass)
			if e.glass.Parent then e.glass:Destroy() end
			if e.liquid.Parent then e.liquid:Destroy() end
		end
	end)

	task.delay(duration, function()
		if model.Parent and model:GetAttribute("StunId") == stunId then
			model:SetAttribute("Stunned", false)
		end
	end)
end

function Combat.Caught(model, player)
	if not model:GetAttribute("Angry") then return end

	-- Злой моб бьёт: игрок отлетает, моб успокаивается.
	if model:GetAttribute("Furious") then
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp then
			local away = hrp.Position - model:GetPivot().Position
			away = Vector3.new(away.X, 0, away.Z)
			away = away.Magnitude > 0.1 and away.Unit or hrp.CFrame.LookVector * -1
			knockRemote:FireClient(player, away * CONFIG.KnockbackSpeed + Vector3.new(0, CONFIG.KnockbackUp, 0))
		end
		model:SetAttribute("Furious", false)
		model:SetAttribute("Angry", false)
		local gui = model:FindFirstChild("FuryMark", true)
		if gui then gui:Destroy() end
		return
	end

	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local catchPos = hrp and hrp.Position or model:GetPivot().Position

	local zoneAtCatch = _G.GetZoneAt and _G.GetZoneAt(catchPos) or nil
	if zoneAtCatch == CONFIG.SafeZoneName then
		return
	end

	-- Спутник Пугало-страж: раз в Guard секунд отпугивает догнавшего моба, мензурка остаётся у игрока.
	local guard = MutantAbilities.Passive(player).Guard
	local now = Workspace:GetServerTimeNow()
	if guard and (player:GetAttribute("GuardReadyAt") or 0) <= now then
		player:SetAttribute("GuardReadyAt", now + guard)
		local homeX = model:GetAttribute("ChaseHomeX")
		if homeX then
			model:SetAttribute("TeleportX", homeX)
			model:SetAttribute("TeleportY", model:GetAttribute("ChaseHomeY"))
			model:SetAttribute("TeleportZ", model:GetAttribute("ChaseHomeZ"))
			model:SetAttribute("TeleportRequest", (model:GetAttribute("TeleportRequest") or 0) + 1)
		end
		model:SetAttribute("Angry", false)
		model:SetAttribute("Enraged", false)
		local companionRemote = ReplicatedStorage:FindFirstChild("CompanionRemote")
		if companionRemote then
			companionRemote:FireClient(player, "Result", true, "Пугало-страж отпугнул моба! Неси мензурку в центр")
		end
		return
	end

	local habitatZone = model:GetAttribute("Zone")
	local insideHabitat = (zoneAtCatch == habitatZone)

	local list = carried[player]
	if list then
		for i = #list, 1, -1 do
			local item = list[i]
			if item.model == model then
				if insideHabitat then
					item.beaker:Destroy()
					item.liquid:Destroy()
				else
					local bx, bz = item.beaker.Position.X, item.beaker.Position.Z
					placeBeakerOnGround(item.beaker, item.liquid, Vector3.new(bx, 0, bz))
					item.beaker:SetAttribute("JustReturned", true)
					item.beaker:SetAttribute("FromBorderCatch", true)

					local entry = {glass = item.beaker, liquid = item.liquid, model = model}
					table.insert(groundBeakers, entry)
					local list2 = activeBeakers[model]
					if list2 then table.insert(list2, entry) end
				end
				table.remove(list, i)
			end
		end
	end

	local homeX = model:GetAttribute("ChaseHomeX")
	if homeX then
		model:SetAttribute("TeleportX", homeX)
		model:SetAttribute("TeleportY", model:GetAttribute("ChaseHomeY"))
		model:SetAttribute("TeleportZ", model:GetAttribute("ChaseHomeZ"))
		model:SetAttribute("TeleportRequest", (model:GetAttribute("TeleportRequest") or 0) + 1)
	end

	model:SetAttribute("Angry", false)
	model:SetAttribute("Enraged", false)
	model:SetAttribute("AnyGrabbed", false)

	-- Моб догнал и ударил: игрок отлетает (как от злого моба).
	if hrp then
		local away = hrp.Position - model:GetPivot().Position
		away = Vector3.new(away.X, 0, away.Z)
		away = away.Magnitude > 0.1 and away.Unit or hrp.CFrame.LookVector * -1
		knockRemote:FireClient(player, away * CONFIG.KnockbackSpeed + Vector3.new(0, CONFIG.KnockbackUp, 0))
	end

	local stunId = (model:GetAttribute("StunId") or 0) + 1
	model:SetAttribute("StunId", stunId)

	local spawned = activeBeakers[model]
	if spawned then
		task.delay(CONFIG.GrabWindow, function()
			if model:GetAttribute("StunId") ~= stunId then return end
			if model:GetAttribute("AnyGrabbed") then return end
			for _, e in ipairs(spawned) do
				if not e.glass:GetAttribute("JustReturned") then
					removeGroundEntry(e.glass)
					if e.glass.Parent then e.glass:Destroy() end
					if e.liquid.Parent then e.liquid:Destroy() end
				end
			end
		end)
	end
end

_G.Combat = Combat

task.spawn(function()
	while true do
		task.wait(0.15)
		if #groundBeakers > 0 then
			for _, player in ipairs(Players:GetPlayers()) do
				local char = player.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				if hrp then
					for i = #groundBeakers, 1, -1 do
						local entry = groundBeakers[i]
						if entry.glass.Parent then
							local dist = (entry.glass.Position - hrp.Position).Magnitude
							if dist <= CONFIG.PickupRadius then
								pickup(entry, player)
							end
						else
							table.remove(groundBeakers, i)
						end
					end
				end
			end
		end
	end
end)

RunService.Heartbeat:Connect(function()
	for player, list in pairs(carried) do
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp then
			for i, item in ipairs(list) do
				local offsetY = CONFIG.CarryHeight + (i - 1) * CONFIG.CarrySpacing
				local bob = math.sin(os.clock() * 3 + i) * 0.2
				local cf = hrp.CFrame * CFrame.new(0, offsetY + bob, 0)
					* CFrame.Angles(0, os.clock() * 1.2, math.rad(90))
				setBeakerCFrame(item.beaker, item.liquid, cf)
			end
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(0.3)
		for player, list in pairs(carried) do
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp and Vector3.new(hrp.Position.X, 0, hrp.Position.Z).Magnitude < safeRadius then
				for i = #list, 1, -1 do
					local item = list[i]
					-- Мензурка уходит в постоянный инвентарь игрока. Денег за доставку больше нет:
					-- ценность мензурки раскрывается через смеситель и торговца.
					local typeId = item.beaker:GetAttribute("BeakerType") or BeakerTypes.Default
					item.beaker:Destroy()
					item.liquid:Destroy()
					if item.model.Parent then
						item.model:Destroy()
						activeBeakers[item.model] = nil
					end
					if _G.Money then
						-- Спутник Тыквомидор: шанс получить сразу 2 ДНК.
						local double = math.random() < (MutantAbilities.Passive(player).DoubleDna or 0)
						_G.Money.AddBeakers(player, double and 2 or 1, typeId)
					end
					table.remove(list, i)
				end
			end
		end
	end
end)

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Include
castParams.FilterDescendantsInstances = {mobsFolder, bossesFolder}

remote.OnServerEvent:Connect(function(player, aimPoint)
	if typeof(aimPoint) ~= "Vector3" then return end
	-- Отсекаем "битые" числа (NaN, бесконечность), которыми читер может уронить обработчик.
	if aimPoint.X ~= aimPoint.X or aimPoint.Y ~= aimPoint.Y or aimPoint.Z ~= aimPoint.Z then return end
	if aimPoint.Magnitude > 1e5 then return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local tool = char:FindFirstChildWhichIsA("Tool")
	local kind = tool and tool:GetAttribute("Kind")
	if not WeaponTypes.IsWeapon(kind) then return end
	local weapon = WeaponTypes.Types[kind]

	-- Перезарядка считается на сервере. Перчатки дают множитель меньше 1.
	local now = os.clock()
	if (player:GetAttribute("NetReady") or 0) > now then return end
	local cdMult = player:GetAttribute("CooldownMultiplier") or 1
	player:SetAttribute("NetReady", now + weapon.Cooldown * math.clamp(cdMult, 0.5, 1))

	local origin = hrp.Position
	local dir = aimPoint - origin
	if dir.Magnitude < 0.1 then return end
	dir = dir.Unit * weapon.Range

	local result = Workspace:Spherecast(origin, weapon.Radius, dir, castParams)
	local endPos = origin + dir
	local hitModel

	if result then
		endPos = result.Position
		local anc = result.Instance
		while anc and anc ~= Workspace do
			if anc:GetAttribute("MobType") or anc:GetAttribute("BossType") then
				hitModel = anc
				break
			end
			anc = anc.Parent
		end
	end

	local flightTime = math.max(0.12, (endPos - origin).Magnitude / weapon.FlightSpeed)
	if kind == "Net" then
		fx:FireAllClients(player.UserId, endPos, weapon.ReleaseDelay, flightTime, hitModel)
	else
		weaponFx:FireAllClients(player.UserId, kind, endPos, weapon.ReleaseDelay, flightTime, hitModel)
	end

	if hitModel then
		task.delay(weapon.ReleaseDelay + flightTime, function()
			if hitModel.Parent then
				Combat.Stun(hitModel, weapon.StunDuration, kind, player)
			end
		end)
	end
end)

local function watchNet(char)
	local function update()
		local held = false
		for _, c in ipairs(char:GetChildren()) do
			if c:IsA("Tool") and c:GetAttribute("Kind") == "Net" then
				held = true
				break
			end
		end
		char:SetAttribute("NetHeld", held)
	end
	char.ChildAdded:Connect(update)
	char.ChildRemoved:Connect(update)
	update()
end

local function hookPlayer(player)
	player.CharacterAdded:Connect(function(char)
		watchNet(char)
		local hum = char:WaitForChild("Humanoid")
		hum.Died:Connect(function()
			releaseAll(player)
		end)
	end)
	if player.Character then
		watchNet(player.Character)
	end
end

Players.PlayerAdded:Connect(hookPlayer)
Players.PlayerRemoving:Connect(releaseAll)
for _, player in ipairs(Players:GetPlayers()) do
	hookPlayer(player)
end
