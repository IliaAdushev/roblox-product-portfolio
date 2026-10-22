--!strict
-- Ввод боя и движения. Клиент шлёт намерения серверу и сразу предсказывает их на экране.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Armor = require(Shared.Config.Armor)
local CombatConfig = require(Shared.Config.Combat)
local Controls = require(Shared.Config.Controls)
local Movement = require(Shared.Config.Movement)
local Net = require(Shared.Net)
local State = require(Shared.Combat.State)
local Swing = require(Shared.Combat.Swing)
local Weapons = require(Shared.Config.Weapons)

local CameraController = require(script.Parent.CameraController)
local LocalState = require(script.Parent.LocalState)

local InputController = {}

InputController.lastAngle = 60
InputController.sprinting = false
InputController.crouching = false
InputController.enabled = true -- false, пока открыто меню

local player = Players.LocalPlayer
local Intent = Net.event("Intent")
local Aim = Net.unreliable("Aim")

local function now(): number
	return workspace:GetServerTimeNow()
end

local function myChar(): Model?
	local c = player.Character
	if c and c:FindFirstChildOfClass("Humanoid") and (c:FindFirstChildOfClass("Humanoid") :: Humanoid).Health > 0 then
		return c
	end
	return nil
end

-- Угол удара, который получится, если кликнуть сейчас ("стрелка у прицела" в Mordhau):
-- задаётся последним заметным движением мыши и держится, пока мышь стоит.
InputController.aimAngle = 90

local function updateAim()
	local dx, dy = CameraController.mouseDirection()
	if dx * dx + dy * dy >= Controls.AngleMinMove * Controls.AngleMinMove then
		InputController.aimAngle = Swing.angleFromMouse(dx, -dy, InputController.aimAngle)
	end
end

function InputController.currentAngle(): number
	return InputController.aimAngle
end

local function attack(kind: Swing.Kind)
	local char = myChar()
	if not char or not InputController.enabled then
		return
	end
	updateAim()
	local angle = if kind == "Stab" then 0 else InputController.currentAngle()
	if kind == "Strike" then
		InputController.lastAngle = angle
	end
	local seq = LocalState.nextSeq()
	local t = now()
	Intent:FireServer("Attack", kind, angle, seq, t)
	-- предсказание: только из стойки (комбо, морф и рипост решает сервер)
	local snap = State.read(char)
	if snap.phase == "Idle" then
		local def = Weapons[snap.weapon] or Weapons.Fists
		local atk = if kind == "Stab" then def.stab else def.strike
		LocalState.predict({
			phase = "Windup",
			kind = kind,
			angle = angle,
			t0 = t,
			dur = atk.windup / 1000,
			seq = seq,
			combo = false,
			riposte = false,
			weapon = snap.weapon,
			pitch = snap.pitch,
			incoming = nil,
		}, "Attack")
	end
end

local function parry()
	local char = myChar()
	if not char or not InputController.enabled then
		return
	end
	local t = now()
	Intent:FireServer("Parry", t)
	local snap = LocalState.snapshot(char)
	if snap.phase == "Idle" or snap.phase == "Feint" or snap.phase == "Windup" then
		local s = table.clone(snap)
		s.phase = "Parry"
		s.t0 = t
		s.dur = CombatConfig.ParryActive
		LocalState.predict(s, "Parry")
	end
end

local function feint()
	local char = myChar()
	if not char or not InputController.enabled then
		return
	end
	Intent:FireServer("Feint")
	local snap = LocalState.snapshot(char)
	if snap.phase == "Windup" and not snap.riposte then
		local s = table.clone(snap)
		s.phase = "Feint"
		s.t0 = now()
		s.dur = CombatConfig.FeintToIdle
		LocalState.predict(s, "Feint")
	end
end

local function kick()
	local char = myChar()
	if not char or not InputController.enabled then
		return
	end
	local seq = LocalState.nextSeq()
	Intent:FireServer("Kick", seq, now())
end

local function onBegan(input: InputObject, processed: boolean)
	if processed then
		return
	end
	local t = input.UserInputType
	local k = input.KeyCode
	if t == Controls.Strike then
		attack("Strike")
	elseif t == Controls.Parry then
		parry()
	elseif t == Controls.StabButton or k == Controls.StabKey then
		attack("Stab")
	elseif k == Controls.FlipSide then
		InputController.aimAngle = -InputController.aimAngle
	elseif k == Controls.Feint then
		feint()
	elseif k == Controls.Kick then
		kick()
	elseif k == Controls.Sprint then
		InputController.sprinting = true
	elseif k == Controls.Crouch or k == Controls.CrouchAlt then
		InputController.crouching = not InputController.crouching
		Intent:FireServer("Crouch", InputController.crouching)
	end
end

local function onEnded(input: InputObject)
	if input.KeyCode == Controls.Sprint then
		InputController.sprinting = false
	end
end

local wheelCooldown = 0
local function onWheel(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Change and os.clock() > wheelCooldown then
		wheelCooldown = os.clock() + 0.15
		attack("Stab")
	end
	return Enum.ContextActionResult.Sink
end

-- Скорость: бег, присед, броня, замедление во время атаки, погоня.
local lastAimSent = 0
local wasRelease = false

local function step(_dt: number)
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	updateAim()
	local snap = LocalState.snapshot(char)
	local tiers = {
		Head = (char:GetAttribute(State.Attr.ArmorHead) or 0) :: number,
		Torso = (char:GetAttribute(State.Attr.ArmorTorso) or 0) :: number,
		Legs = (char:GetAttribute(State.Attr.ArmorLegs) or 0) :: number,
	}
	local armorFactor = Armor.speedFactor(tiers)
	local speed = Movement.Walk
	local moveDir = humanoid.MoveDirection
	local forward = root.CFrame.LookVector
	local movingForward = moveDir.Magnitude > 0.1 and moveDir:Dot(forward) > 0.3
	if InputController.crouching then
		speed = Movement.Crouch
	elseif InputController.sprinting and movingForward then
		speed = Movement.Sprint
		-- погоня: бежишь прямо на врага
		for _, m in CollectionService:GetTagged(State.Tag) do
			if m:IsA("Model") and m ~= char then
				local r = m:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r then
					local v = r.Position - root.Position
					if v.Magnitude < Movement.ChaseRange and v.Unit:Dot(CameraController.look()) > math.cos(math.rad(Movement.ChaseAngle)) then
						speed *= Movement.ChaseBonus
						break
					end
				end
			end
		end
	end
	if moveDir.Magnitude > 0.1 and moveDir:Dot(forward) < -0.3 then
		speed *= Movement.BackwardFactor
	end
	local phase = snap.phase
	if phase == "Windup" or phase == "Release" or phase == "Kick" then
		speed = math.min(speed, Movement.AttackSpeedCap)
	elseif phase == "Stun" then
		speed = math.min(speed, Movement.Walk * 0.6)
	end
	humanoid.WalkSpeed = speed * armorFactor

	-- прыжок стоит стамины
	local stamina = (char:GetAttribute(State.Attr.Stamina) or 100) :: number
	humanoid.UseJumpPower = true
	humanoid.JumpPower = if stamina >= CombatConfig.JumpStamina then Movement.JumpPower else 0

	-- рывок при начале удара на ходу
	local isRelease = phase == "Release"
	if isRelease and not wasRelease and movingForward then
		root.AssemblyLinearVelocity += forward * CombatConfig.LungeSpeed
	end
	wasRelease = isRelease

	-- взгляд на сервер
	local t = os.clock()
	if t - lastAimSent > 1 / CombatConfig.AimSendRate then
		lastAimSent = t
		Aim:FireServer(CameraController.yaw, CameraController.pitch)
	end
end

function InputController.start()
	UserInputService.InputBegan:Connect(onBegan)
	UserInputService.InputEnded:Connect(onEnded)
	RunService:BindToRenderStep("FeudalInput", Enum.RenderPriority.Input.Value, step)
	-- прыжок: сообщить серверу (стамина)
	player.CharacterAdded:Connect(function(char)
		local humanoid = char:WaitForChild("Humanoid") :: Humanoid
		humanoid.StateChanged:Connect(function(_, new)
			if new == Enum.HumanoidStateType.Jumping then
				Intent:FireServer("Jump")
			end
		end)
		InputController.crouching = false
		LocalState.clear()
	end)
	-- колёсико = укол (и не зумит камеру)
	ContextActionService:BindActionAtPriority("FeudalStabWheel", onWheel, false, 3000, Enum.UserInputType.MouseWheel)
end

return InputController
