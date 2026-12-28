--!strict
-- Управление боем своего персонажа:
--   мышь -> направление (индикатор), ЛКМ удар, Q финт, F блок (удержание), Shift бег.
-- Клиент только сообщает намерения. Сервер решает, что произошло, и пишет состояние в атрибуты.
-- Чтобы удар ощущался сразу, замах начинает анимироваться локально, не дожидаясь ответа сервера.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.Combat)
local MovementConfig = require(Shared.Config.Movement)
local Types = require(Shared.Combat.Types)
local Attr = require(Shared.Combat.Attr)
local WeaponStats = require(Shared.Combat.WeaponStats)
local Net = require(Shared.Net)

local Snapshot = require(script.Parent.Snapshot)
local PoseAnimator = require(script.Parent.PoseAnimator)

type Direction = Types.Direction

local CombatInput = {}

local player = Players.LocalPlayer
local intentRemote = Net.combatIntent()
local aimRemote = Net.aim()

CombatInput.inputDir = "Right" :: Direction
CombatInput.blockHeld = false
CombatInput.sprintHeld = false
CombatInput.crouchHeld = false
-- множитель чувствительности мыши: во время удара тяжёлым оружием поворот медленнее (читает Settings)
CombatInput.turnScale = 1

local predicted: PoseAnimator.PoseInput? = nil
local predictedBaseSeq = -1
local predictedExpires = 0
local predictCounter = 0

local mouseAccum = Vector2.zero
local lastBlockSend = 0
local lastPitchSent = 0
local lastPitchTime = 0
local sprintSent = false
local wasSliding = false
local slideDir = Vector3.new(0, 0, -1)
local slideStart = 0
local wasKnocked = false
-- инерция и вес оружия
local currentSpeed = 0
local lastMoveDir = Vector3.zero
local lungeSeq = -1

-- Тяжесть оружия в руках: 0 = лёгкое, 1 = самое тяжёлое (по скорости удара).
function CombatInput.weight(weaponId: string): number
	local def = WeaponStats.get(weaponId)
	return MovementConfig.Weight.BySpeed[def.speed] or 0.5
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function send(action: string, arg: any?)
	intentRemote:FireServer(action, arg)
end

function CombatInput.character(): Model?
	local character = player.Character
	if character and character:GetAttribute("BC_Combatant") then
		return character
	end
	return nil
end

-- Состояние, которое показываем: предсказанное (если сервер ещё не ответил) или серверное.
function CombatInput.display(): (PoseAnimator.PoseInput?, Snapshot.Snapshot?)
	local character = CombatInput.character()
	if not character then
		return nil, nil
	end
	local snap = Snapshot.read(character)
	local p = predicted
	if p then
		if snap.seq ~= predictedBaseSeq or now() > predictedExpires then
			predicted = nil
		else
			return p, snap
		end
	end
	return snap, snap
end

local function windupFraction(input: PoseAnimator.PoseInput): number
	if input.dur <= 0 then
		return 1
	end
	return (now() - input.t0) / input.dur
end

-- Показать состояние сразу, не дожидаясь ответа сервера (блок поднят / опущен).
-- Как только сервер пришлёт новое состояние (или через 0.4 с), снова верим серверу.
local function predictState(state: Types.CombatState, snap: Snapshot.Snapshot, reason: string?, dur: number?)
	predictCounter += 1
	predicted = {
		state = state,
		reason = reason or "",
		dir = CombatInput.inputDir :: Direction,
		t0 = now(),
		dur = dur or 0,
		seq = -1000 * predictCounter,
	}
	predictedBaseSeq = snap.seq
	predictedExpires = now() + 0.4
end

local function onDirection(dir: Direction)
	if dir == CombatInput.inputDir then
		return
	end
	CombatInput.inputDir = dir
	local display, snap = CombatInput.display()
	if not display or not snap then
		return
	end
	if display.state == "Windup" and display.reason ~= "Riposte" then
		if windupFraction(display) <= CombatConfig.ChangeWindowFraction and display.dir ~= dir then
			send("Morph", dir)
			local p = predicted
			if p then
				p.dir = dir
				p.seq -= 1
			elseif snap.stamina >= CombatConfig.MorphCost then
				-- замах уже подтверждён сервером: показываем новое направление сразу, не дожидаясь ответа
				predictCounter += 1
				predicted = {
					state = "Windup",
					reason = snap.reason,
					dir = dir,
					t0 = snap.t0,
					dur = snap.dur,
					seq = -1000 * predictCounter,
				}
				predictedBaseSeq = snap.seq
				predictedExpires = now() + 0.4
			end
		end
	elseif snap.state == "Block" or display.state == "Block" then
		send("BlockDir", dir)
		local p = predicted
		if p and p.state == "Block" then
			p.dir = dir
		elseif snap.state == "Block" then
			predictState("Block", snap) -- сторона блока меняется на экране сразу
		end
	end
end

local function trackMouse(dt: number)
	local cfg = CombatConfig.DirectionInput
	local delta = UserInputService:GetMouseDelta()
	mouseAccum = mouseAccum * (cfg.Decay ^ (dt * 60)) + delta
	local display = CombatInput.display()
	local inWindup = display ~= nil and display.state == "Windup"
	local threshold = cfg.Threshold * (if inWindup then cfg.WindupThresholdMultiplier else 1)
	if mouseAccum.Magnitude < threshold then
		return
	end
	local ax, ay = math.abs(mouseAccum.X), math.abs(mouseAccum.Y)
	local dir: Direction? = nil
	if ax >= ay * cfg.Dominance then
		dir = if mouseAccum.X > 0 then "Right" else "Left"
	elseif ay >= ax * cfg.Dominance then
		dir = if mouseAccum.Y < 0 then "Top" else "Center"
	end
	if dir then
		mouseAccum = Vector2.zero
		onDirection(dir)
	end
end

local function onAttack()
	local display, snap = CombatInput.display()
	if not display or not snap then
		return
	end
	local canRiposte = snap.riposteUntil > now()
	local fromBlock = snap.state == "Block" and not canRiposte
	if (snap.state ~= "Idle" and not fromBlock) or predicted or snap.slot ~= 1 then
		-- блок (возможен рипост), буфер в конце recovery и т.п. решает сервер
		send("Attack", CombatInput.inputDir)
		return
	end
	local def = WeaponStats.get(snap.weapon)
	if snap.stamina < WeaponStats.attackCost(def) then
		send("Attack", CombatInput.inputDir) -- сервер ответит "не хватает стамины"
		return
	end
	predictCounter += 1
	predicted = {
		state = "Windup",
		reason = "",
		dir = CombatInput.inputDir :: Direction,
		t0 = now(),
		dur = WeaponStats.windupTired(def, snap.stamina - WeaponStats.attackCost(def), snap.maxStamina),
		seq = -1000 * predictCounter,
	}
	predictedBaseSeq = snap.seq
	predictedExpires = now() + 0.5
	send("Attack", CombatInput.inputDir)
end

local function updateAim()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local pitch = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
	local t = os.clock()
	if math.abs(pitch - lastPitchSent) > 0.015 and t - lastPitchTime >= 0.05 then
		lastPitchSent = pitch
		lastPitchTime = t
		aimRemote:FireServer(pitch)
	end
end

local function updateMovement(snap: Snapshot.Snapshot?, dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local weightCfg = MovementConfig.Weight
	local weight = if snap and snap.slot == 1 then CombatInput.weight(snap.weapon) else 0.2
	local speed = MovementConfig.WalkSpeed * (1 - weightCfg.WalkPenalty * weight)
	local wantSprint = CombatInput.sprintHeld and not CombatInput.crouchHeld and humanoid.MoveDirection.Magnitude > 0.1
	-- назад и вбок шагаешь медленнее, чем вперёд
	local root = character:FindFirstChild("HumanoidRootPart")
	local moveDir = humanoid.MoveDirection
	if root and root:IsA("BasePart") and moveDir.Magnitude > 0.1 then
		local look = root.CFrame.LookVector
		local forward = Vector3.new(look.X, 0, look.Z)
		local along = if forward.Magnitude > 1e-3 then moveDir.Unit:Dot(forward.Unit) else 1
		if along < -0.3 then
			speed *= MovementConfig.BackwardFactor
		elseif along < 0.5 then
			speed *= MovementConfig.StrafeFactor
		end
	end
	-- поворот во время удара: тяжёлое оружие не развернёшь мгновенно
	local turn = 1
	if snap and snap.slot == 1 then
		if snap.state == "Windup" then
			turn = 1 - (1 - weightCfg.TurnWindupHeavy) * weight
		elseif snap.state == "Release" then
			turn = 1 - (1 - weightCfg.TurnReleaseHeavy) * weight
		end
	end
	CombatInput.turnScale += (turn - CombatInput.turnScale) * math.clamp(dt * 12, 0, 1)
	if snap then
		if snap.state == "Knockdown" then
			speed = 0
			wantSprint = false
		elseif snap.state == "Slide" then
			wantSprint = false
		elseif CombatInput.crouchHeld then
			speed = MovementConfig.CrouchSpeed
			wantSprint = false
		elseif snap.state == "Block" then
			speed = MovementConfig.BlockSpeed
			wantSprint = false
		elseif snap.state == "Stun" then
			speed = MovementConfig.StunSpeed
			wantSprint = false
		elseif snap.state == "Stagger" then
			speed = MovementConfig.StaggerSpeed
			wantSprint = false
		elseif wantSprint and snap.stamina > 0 then
			speed = MovementConfig.SprintSpeed * (1 - weightCfg.SprintPenalty * weight)
		end
		if snap.state == "Windup" then
			-- на замахе тяжёлым оружием почти останавливаешься
			speed *= weightCfg.WindupSlow + (weightCfg.WindupSlowHeavy - weightCfg.WindupSlow) * weight
		end
		if snap.stamina <= 0 then
			wantSprint = false
		end
	end
	-- выдохся: ноги тяжёлые
	if snap and snap.maxStamina > 0 and snap.stamina / snap.maxStamina < CombatConfig.Exhausted.Below then
		speed *= CombatConfig.Exhausted.MoveFactor
	end
	-- ударили по ногам: хромаешь (и бежишь тоже медленнее)
	local limpUntil = character:GetAttribute(Attr.LimpUntil)
	if type(limpUntil) == "number" and now() < limpUntil then
		speed *= CombatConfig.LegHit.SlowFactor
	end
	-- инерция: разгон постепенный (с тяжёлым оружием медленнее), на резком развороте теряешь скорость
	if moveDir.Magnitude < 0.1 then
		currentSpeed = 0
	else
		if lastMoveDir.Magnitude > 0.1 and moveDir:Dot(lastMoveDir) < 0.3 then
			currentSpeed *= weightCfg.TurnKeep
		end
		local accel = weightCfg.AccelLight + (weightCfg.AccelHeavy - weightCfg.AccelLight) * weight
		if currentSpeed < speed then
			currentSpeed = math.min(speed, currentSpeed + accel * dt)
		else
			currentSpeed = math.max(speed, currentSpeed - 80 * dt)
		end
		lastMoveDir = moveDir
	end
	-- с места сразу хотя бы шаг, чтобы управление не казалось вязким
	humanoid.WalkSpeed = if speed <= 0 then 0 else math.max(currentSpeed, math.min(speed, 4))
	if wantSprint ~= sprintSent then
		sprintSent = wantSprint
		send("Sprint", wantSprint)
	end
end

-- Скольжение (рывок делает клиент, потому что он управляет физикой своего персонажа)
-- и падение после удара в скольжении.
local function updateBody(snap: Snapshot.Snapshot?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") or not snap then
		return
	end
	local slide = MovementConfig.Slide
	local sliding = snap.state == "Slide"
	if sliding then
		if not wasSliding then
			local look = root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			slideDir = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
			slideStart = os.clock()
		end
		local alpha = math.clamp((os.clock() - slideStart) / slide.Duration, 0, 1)
		local speed = slide.Speed + (slide.EndSpeed - slide.Speed) * alpha
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(slideDir.X * speed, v.Y, slideDir.Z * speed)
	elseif wasSliding then
		send("Crouch", CombatInput.crouchHeld)
	end
	wasSliding = sliding

	-- рывок за ударом: тяжёлое оружие тащит вперёд сильнее. Скорость держит LinearVelocity
	-- (просто задать скорость нельзя: Humanoid сразу тормозит персонажа).
	if snap.state == "Release" and snap.slot == 1 and snap.seq ~= lungeSeq and not sliding then
		lungeSeq = snap.seq
		local weightCfg = MovementConfig.Weight
		local weight = CombatInput.weight(snap.weapon)
		local look = root.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		local attachment = root:FindFirstChild("RootAttachment")
		if flat.Magnitude > 1e-3 and attachment and attachment:IsA("Attachment") then
			local push = Instance.new("LinearVelocity")
			push.Name = "BC_Lunge"
			push.Attachment0 = attachment
			push.RelativeTo = Enum.ActuatorRelativeTo.World
			push.ForceLimitMode = Enum.ForceLimitMode.PerAxis
			push.MaxAxesForce = Vector3.new(4e4, 0, 4e4) -- только по горизонтали, падать не мешает
			push.VectorVelocity = flat.Unit * (weightCfg.LungeLight + (weightCfg.LungeHeavy - weightCfg.LungeLight) * weight)
			push.Parent = root
			Debris:AddItem(push, weightCfg.LungeTime)
		end
	end

	local knocked = snap.state == "Knockdown"
	if knocked and not wasKnocked then
		humanoid.PlatformStand = true
		root.AssemblyAngularVelocity = root.CFrame.RightVector * 8
	elseif not knocked and wasKnocked then
		humanoid.PlatformStand = false
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	wasKnocked = knocked
end

local function onCrouchKey(down: boolean)
	if down then
		CombatInput.crouchHeld = true
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if sprintSent and humanoid and humanoid.MoveDirection.Magnitude > 0.1 then
			send("Slide")
		end
		send("Crouch", true)
	else
		CombatInput.crouchHeld = false
		send("Crouch", false)
	end
end

local blockRetrySeq = -1

-- Из этого состояния сервер разрешит поднять блок (во время пинка нельзя).
local function canBlockFrom(snap: Snapshot.Snapshot): boolean
	return snap.state == "Idle" or (snap.state == "Recovery" and string.sub(snap.reason, 1, 4) ~= "Kick")
end

local function step(dt: number)
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		trackMouse(dt)
	end
	local _, snap = CombatInput.display()
	updateBody(snap)
	-- F держится, а блок ещё не стоит (например, закончился стаггер): ставим блок, как только можно.
	-- Сразу при смене состояния (без ожидания), дальше повтор раз в 0.25 с, если сервер не принял.
	if CombatInput.blockHeld and snap and canBlockFrom(snap) and predicted == nil then
		if snap.seq ~= blockRetrySeq or os.clock() - lastBlockSend > 0.25 then
			blockRetrySeq = snap.seq
			lastBlockSend = os.clock()
			send("BlockStart", CombatInput.inputDir)
			if snap.slot == 1 then
				predictState("Block", snap)
			end
		end
	end
	updateAim()
	updateMovement(snap, dt)
end

-- Действия по имени: их вызывают и клавиши, и кнопки на экране телефона (MobileControls).
-- down = true при нажатии, false при отпускании (для удерживаемых действий).
local lastKick = -math.huge

function CombatInput.press(action: string, down: boolean)
	if action == "Attack" then
		if down then
			onAttack()
		else
			send("Release") -- лук: выстрел; в остальных случаях сервер ничего не делает
		end
	elseif action == "Block" then
		CombatInput.blockHeld = down
		local shown, snap = CombatInput.display()
		if down then
			-- блок прямо из замаха (как в Mordhau): удар отменяется, как финтом, и стоит столько же
			local cancelWindup = shown ~= nil and shown.state == "Windup" and shown.reason ~= "Riposte"
				and windupFraction(shown) <= CombatConfig.ChangeWindowFraction
			predicted = nil
			lastBlockSend = os.clock()
			send("BlockStart", CombatInput.inputDir)
			if snap and snap.slot == 1 and (canBlockFrom(snap) or cancelWindup) then
				predictState("Block", snap)
			end
		else
			send("BlockEnd")
			if snap and snap.state == "Block" then
				predictState("Idle", snap)
			elseif predicted and predicted.state == "Block" then
				predicted = nil
			end
		end
	elseif action == "Sprint" then
		CombatInput.sprintHeld = down
	elseif action == "Crouch" then
		onCrouchKey(down)
	elseif not down then
		return
	elseif action == "Cast" then
		send("Cast")
	elseif action == "Slot1" or action == "Slot2" or action == "Slot3" then
		send("Slot", tonumber(string.sub(action, 5)))
	elseif action == "Ability" then
		send("Ability")
	elseif action == "Kick" then
		send("Kick")
		local _, snap = CombatInput.display()
		local kick = CombatConfig.Kick
		if snap and (snap.state == "Idle" or snap.state == "Block") and snap.stamina >= kick.Cost and os.clock() - lastKick >= kick.Cooldown then
			lastKick = os.clock()
			predictState("Recovery", snap, "Kick", kick.Windup + kick.Recovery)
		end
	elseif action == "Feint" then
		send("Feint")
		local p = predicted
		if p and windupFraction(p) <= CombatConfig.ChangeWindowFraction then
			predicted = nil
		end
	end
end

-- Выбрать направление удара и блока (на телефоне кнопками, на компьютере мышью).
function CombatInput.setDirection(dir: Direction)
	onDirection(dir)
end

local KEYS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.One] = "Slot1",
	[Enum.KeyCode.Two] = "Slot2",
	[Enum.KeyCode.Three] = "Slot3",
	[Enum.KeyCode.R] = "Ability",
	[Enum.KeyCode.F] = "Block",
	[Enum.KeyCode.Q] = "Feint",
	[Enum.KeyCode.E] = "Kick",
	[Enum.KeyCode.LeftShift] = "Sprint",
	[Enum.KeyCode.C] = "Crouch",
	[Enum.KeyCode.LeftControl] = "Crouch",
}

local function actionOf(input: InputObject): string?
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		return "Attack"
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		return "Cast"
	end
	return KEYS[input.KeyCode]
end

function CombatInput.start()
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		local action = actionOf(input)
		if action then
			CombatInput.press(action, true)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local action = actionOf(input)
		if action then
			CombatInput.press(action, false)
		end
	end)
	player.CharacterAdded:Connect(function()
		predicted = nil
		sprintSent = false
		wasSliding = false
		wasKnocked = false
		CombatInput.crouchHeld = false
	end)
	RunService:BindToRenderStep("BC_CombatInput", Enum.RenderPriority.Input.Value + 1, step)
end

return CombatInput
