--!strict
-- Манекены тест зоны. Они вызывают те же функции CombatService, что и игроки,
-- поэтому блок, парирование, рипост и прерывание работают на них честно.
-- Манекена можно убить: он падает и через DummyRespawnTime секунд появляется снова на своём месте.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local TestZoneConfig = require(Shared.Config.TestZone)
local CombatConfig = require(Shared.Config.Combat)
local Types = require(Shared.Combat.Types)
local Attr = require(Shared.Combat.Attr)
local WeaponStats = require(Shared.Combat.WeaponStats)

local CombatService = require(script.Parent.Parent.Combat.CombatService)

type Direction = Types.Direction
type Combatant = CombatService.Combatant

local Dummies = {}

local function makeRig(name: string, displayName: string, shirt: Color3, cf: CFrame): Model
	local desc = Instance.new("HumanoidDescription")
	local skin = Color3.fromRGB(245, 205, 150)
	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.TorsoColor = shirt
	desc.LeftLegColor = Color3.fromRGB(60, 70, 90)
	desc.RightLegColor = Color3.fromRGB(60, 70, 90)
	local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	model.Name = name
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	if not humanoid:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = humanoid
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true
	model:SetAttribute(Attr.DisplayName, displayName)
	model.Parent = workspace
	-- ставим ногами на пол
	local height = root.Size.Y / 2 + humanoid.HipHeight
	model:PivotTo(cf * CFrame.new(0, height + 0.3, 0))
	return model
end

local function nearestPlayer(from: Vector3, range: number): BasePart?
	local best: BasePart? = nil
	local bestDist = range
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
			local dist = (root.Position - from).Magnitude
			if dist < bestDist then
				best = root
				bestDist = dist
			end
		end
	end
	return best
end

local function face(c: Combatant, target: BasePart)
	local pos = c.root.Position
	local look = Vector3.new(target.Position.X, pos.Y, target.Position.Z)
	if (look - pos).Magnitude > 0.1 then
		c.root.CFrame = CFrame.lookAt(pos, look)
	end
end

local function spawnBlocker(cf: CFrame): Model
	local model = makeRig("DummyBlocker", "Манекен-блокер", Color3.fromRGB(70, 120, 220), cf)
	local c = CombatService.register(model, { weaponId = "Longsword", immortal = false })
	if not c then
		return model
	end
	task.spawn(function()
		local index = 1
		local lastSwitch = os.clock()
		while model.Parent do
			local cycle = TestZoneConfig.DirectionCycle
			if os.clock() - lastSwitch >= TestZoneConfig.BlockerSwitchInterval then
				lastSwitch = os.clock()
				index = index % #cycle + 1
				CombatService.blockDir(c, cycle[index] :: Direction)
			end
			local target = nearestPlayer(c.root.Position, TestZoneConfig.FacingRange)
			if target then
				face(c, target)
			end
			if c.state == "Idle" then
				CombatService.blockStart(c, cycle[index] :: Direction)
			end
			task.wait(0.1)
		end
	end)
	return model
end

local function spawnAttacker(cf: CFrame): Model
	local model = makeRig("DummyAttacker", "Манекен-атакующий", Color3.fromRGB(220, 80, 70), cf)
	local c = CombatService.register(model, { weaponId = TestZoneConfig.AttackerWeapon, immortal = false })
	if not c then
		return model
	end

	-- Кнопка смены оружия манекена (меч <-> топор), чтобы проверить гиперброню.
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Сменить оружие манекена"
	prompt.ObjectText = "Манекен-атакующий"
	prompt.KeyboardKeyCode = Enum.KeyCode.G
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = c.root
	prompt.Triggered:Connect(function()
		local nextWeapon = if c.def.id == TestZoneConfig.AttackerWeapon
			then TestZoneConfig.AttackerAltWeapon
			else TestZoneConfig.AttackerWeapon
		CombatService.setWeapon(c, nextWeapon)
		model:SetAttribute(Attr.DisplayName, "Манекен-атакующий (" .. WeaponStats.get(nextWeapon).name .. ")")
	end)
	model:SetAttribute(Attr.DisplayName, "Манекен-атакующий (" .. c.def.name .. ")")

	task.spawn(function()
		local index = 1
		local nextAttackAt = os.clock() + TestZoneConfig.AttackerInterval
		while model.Parent do
			local target = nearestPlayer(c.root.Position, TestZoneConfig.FacingRange)
			if c.state == "Idle" and target then
				face(c, target)
				local inRange = (target.Position - c.root.Position).Magnitude <= TestZoneConfig.AttackerRange
				if inRange and os.clock() >= nextAttackAt then
					local cycle = TestZoneConfig.DirectionCycle
					CombatService.attack(c, cycle[index] :: Direction)
					index = index % #cycle + 1
					nextAttackAt = math.huge -- следующий удар считаем от конца этого
				end
			end
			if c.state == "Idle" and nextAttackAt == math.huge then
				nextAttackAt = os.clock() + TestZoneConfig.AttackerInterval
			end
			task.wait(0.05)
		end
	end)
	return model
end

local function spawnPlain(cf: CFrame): Model
	local model = makeRig("DummyPlain", "Обычный манекен", Color3.fromRGB(230, 200, 70), cf)
	CombatService.register(model, { weaponId = "Longsword", immortal = false })
	return model
end

-- Сложность общая для всех жизней манекена (после смерти не сбрасывается).
local duelLevel = TestZoneConfig.DuelStartLevel

local function duelParams(): { [string]: any }
	local params: { [string]: any } = table.clone(TestZoneConfig.Duel)
	for key, value in TestZoneConfig.DuelLevels[duelLevel] do
		params[key] = value
	end
	return params
end

local function duelistName(): string
	return `Спарринг-манекен ({TestZoneConfig.DuelLevels[duelLevel].Name})`
end

-- Спарринг-манекен: сам дерётся, как живой соперник.
-- Видит твой замах (с задержкой реакции) и решает: блок с нужной стороны, перехват или пропустить.
-- Отпарировав, сразу делает рипост. Сам бьёт с разных сторон, иногда финтит.
local function spawnDuelist(cf: CFrame): Model
	local duel = duelParams()
	local model = makeRig("DummyDuelist", duelistName(), Color3.fromRGB(140, 70, 200), cf)
	local c = CombatService.register(model, { weaponId = duel.Weapon, immortal = false })
	if not c then
		return model
	end
	-- кнопка смены сложности
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Сменить сложность"
	prompt.ObjectText = "Спарринг-манекен"
	prompt.KeyboardKeyCode = Enum.KeyCode.G
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = c.root
	prompt.Triggered:Connect(function()
		duelLevel = duelLevel % #TestZoneConfig.DuelLevels + 1
		model:SetAttribute(Attr.DisplayName, duelistName())
	end)
	task.spawn(function()
		local rng = Random.new()
		local reactedTo: number? = nil -- номер замаха игрока, на который уже ответили
		local reactAt = 0
		local nextAttackAt = os.clock() + 2
		local feintAt: number? = nil
		local enemyBlockSince: number? = nil
		while model.Parent and c.state ~= "Dead" do
			duel = duelParams()
			local targetRoot = nearestPlayer(c.root.Position, TestZoneConfig.FacingRange)
			local enemy = targetRoot and targetRoot.Parent
			if targetRoot and enemy then
				if c.state ~= "Release" then
					face(c, targetRoot)
				end
				local t = workspace:GetServerTimeNow()
				local dist = (targetRoot.Position - c.root.Position).Magnitude
				local enemyState = enemy:GetAttribute(Attr.State)
				local rawDir = enemy:GetAttribute(Attr.Dir)
				local enemyDir: Direction = if Types.isDirection(rawDir) then (rawDir :: any) :: Direction else "Right"
				local enemySeq = enemy:GetAttribute(Attr.Seq)
				local enemyT0 = enemy:GetAttribute(Attr.T0)

				-- отпарировал: сразу рипост
				if c.riposteTarget and t <= c.riposteUntil then
					CombatService.attack(c, "Center")
				end

				-- ответ на замах игрока
				local attacking = enemyState == "Windup" and Types.isDirection(rawDir) and type(enemyT0) == "number"
				if attacking and dist <= duel.ReactRange and enemySeq ~= reactedTo then
					if reactAt == 0 then
						reactAt = (enemyT0 :: number) + rng:NextNumber(duel.ReactionMin, duel.ReactionMax)
					end
					if t >= reactAt then
						reactedTo = if type(enemySeq) == "number" then enemySeq else nil
						reactAt = 0
						local side: Direction = Types.incomingSide(enemyDir) :: any
						local roll = rng:NextNumber()
						if roll < duel.BlockChance then
							if c.state == "Windup" then
								CombatService.feint(c)
							end
							CombatService.blockStart(c, side)
						elseif roll < duel.BlockChance + duel.ChamberChance and c.state == "Idle" then
							CombatService.attack(c, enemyDir)
						end
					end
				elseif not attacking then
					reactAt = 0
				end
				-- игрок сменил направление замаха: блок следует за ним
				if c.state == "Block" and attacking then
					CombatService.blockDir(c, Types.incomingSide(enemyDir) :: any)
				end
				-- угроза прошла: опускаем блок
				if c.state == "Block" and enemyState ~= "Windup" and enemyState ~= "Release" and not c.riposteTarget then
					CombatService.blockEnd(c)
				end

				-- игрок прячется в блоке: пинок ломает блок
				if enemyState == "Block" then
					enemyBlockSince = enemyBlockSince or os.clock()
				else
					enemyBlockSince = nil
				end
				local blockSince = enemyBlockSince
				if blockSince and os.clock() - blockSince >= duel.KickAfterBlock and c.state == "Idle"
					and dist <= CombatConfig.Kick.Range * 0.9 and CombatService.kick(c) then
					enemyBlockSince = nil
				end

				-- свои удары
				if c.state == "Idle" and not attacking and dist <= TestZoneConfig.AttackerRange and os.clock() >= nextAttackAt then
					local dir: Direction = Types.Directions[rng:NextInteger(1, #Types.Directions)] :: any
					if CombatService.attack(c, dir) and rng:NextNumber() < duel.FeintChance then
						feintAt = os.clock() + WeaponStats.windup(c.def) * 0.25
					end
					nextAttackAt = os.clock() + rng:NextNumber(duel.AttackGapMin, duel.AttackGapMax)
				end
				local feint = feintAt
				if feint and os.clock() >= feint then
					feintAt = nil
					if c.state == "Windup" and CombatService.feint(c) then
						-- после финта сразу бьёт с другой стороны
						local other: Direction = Types.Directions[rng:NextInteger(1, #Types.Directions)] :: any
						task.delay(0.12, function()
							if (c.state :: string) == "Idle" then
								CombatService.attack(c, other)
							end
						end)
					end
				end
			elseif c.state == "Block" then
				CombatService.blockEnd(c)
			end
			task.wait(0.03)
		end
	end)
	return model
end

-- Поставить манекена и возрождать его после каждой смерти.
local function keepAlive(spawnFn: (CFrame) -> Model, cf: CFrame)
	local model = spawnFn(cf)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	humanoid.Died:Connect(function()
		-- падает на землю, а не стоит столбом
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.Anchored = false
		end
		task.delay(TestZoneConfig.DummyRespawnTime, function()
			model:Destroy()
			keepAlive(spawnFn, cf)
		end)
	end)
end

function Dummies.spawn(spots: { [string]: CFrame })
	keepAlive(spawnBlocker, spots.Blocker)
	keepAlive(spawnAttacker, spots.Attacker)
	keepAlive(spawnPlain, spots.Plain)
	keepAlive(spawnDuelist, spots.Duelist)
end

return Dummies
