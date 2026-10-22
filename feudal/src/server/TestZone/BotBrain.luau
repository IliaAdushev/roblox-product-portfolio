--!strict
-- Поведение манекенов и ботов. Бот пользуется тем же API боя, что и игрок (CombatService.attack/parry/...).
-- Режимы:
--   "Static"   стоит, ничего не делает
--   "Parry"    парирует каждый удар (реакция задаётся), иногда рипостит
--   "Attacker" бьёт ближайшего игрока по таймеру случайным углом
--   "Chamber"  бьёт всегда одним углом (тренировать парирование и чамбер)
--   "Walker"   ходит туда-сюда (тренировать accel/drag по движущейся цели)
--   "Duelist"  дуэлянт: подходит, бьёт, парирует, финтит, пинается. Сложность 1..3

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Swing = require(Shared.Combat.Swing)

local Combatant = require(script.Parent.Parent.Combat.Combatant)
local CombatService = require(script.Parent.Parent.Combat.CombatService)

type Combatant = Combatant.Combatant

export type Brain = {
	mode: string,
	level: number,
	home: CFrame,
	nextAction: number,
	parryChance: number,
	reaction: number, -- с, сколько бот "думает" перед парированием
	riposteChance: number,
	feintChance: number,
	kickChance: number,
	fixedAngle: number?,
	walkA: Vector3?,
	walkB: Vector3?,
	walkToB: boolean,
	leash: Vector3?, -- центр зоны, где бот активен
	leashRadius: number,
	pendingParry: { [any]: number }, -- атакующий -> время, когда парировать
	decided: { [any]: number }, -- атакующий -> seq атаки, по которой уже решили
	seq: number,
	lead: number,
	align: AlignOrientation?,
}

local BotBrain = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function pick(values: { number }, level: number): number
	return values[math.clamp(level, 1, #values)]
end

function BotBrain.new(mode: string, home: CFrame, level: number?): Brain
	local lvl = level or 2
	return {
		mode = mode,
		level = lvl,
		home = home,
		nextAction = now() + 2,
		parryChance = if mode == "Parry" then 1 else pick({ 0.35, 0.65, 0.88 }, lvl),
		reaction = if mode == "Parry" then 0.12 else pick({ 0.32, 0.24, 0.16 }, lvl),
		riposteChance = if mode == "Parry" then 0 else pick({ 0.2, 0.5, 0.8 }, lvl),
		feintChance = pick({ 0.05, 0.15, 0.3 }, lvl),
		kickChance = pick({ 0.03, 0.08, 0.15 }, lvl),
		fixedAngle = nil,
		walkA = nil,
		walkB = nil,
		walkToB = true,
		leash = nil,
		leashRadius = 30,
		pendingParry = {},
		decided = {},
		seq = 0,
		lead = 0.22,
		align = nil,
	}
end

-- Повернуть бота лицом к точке (через AlignOrientation, чтобы физика не дёргалась).
local function face(c: Combatant, b: Brain, pos: Vector3)
	local flat = (pos - c.root.Position) * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.1 then
		return
	end
	local yaw = Swing.yawOf(flat.Unit)
	c.targetYaw = yaw
	local toChest = (pos + Vector3.new(0, 0.6, 0)) - (c.root.Position + Vector3.new(0, Swing.AimHeight, 0))
	c.targetPitch = math.clamp(Swing.pitchOf(toChest.Unit), -0.6, 0.6)
	if not b.align then
		local att = c.root:FindFirstChild("F_BotAtt") :: Attachment?
		if not att then
			att = Instance.new("Attachment")
			att.Name = "F_BotAtt"
			att.Parent = c.root
		end
		local al = Instance.new("AlignOrientation")
		al.Mode = Enum.OrientationAlignmentMode.OneAttachment
		al.Attachment0 = att
		al.Responsiveness = 25
		al.MaxTorque = 1e6
		al.Parent = c.root
		b.align = al
		c.humanoid.AutoRotate = false
	end
	(b.align :: AlignOrientation).CFrame = CFrame.Angles(0, c.yaw, 0)
end

-- Ближайший враг (игрок или бот другой команды) в радиусе.
local function nearestEnemy(c: Combatant, range: number): Combatant?
	local best: Combatant? = nil
	local bestD = range
	for _, o in Combatant.all() do
		if o ~= c and not o.dead and o.team ~= c.team then
			local d = (o.root.Position - c.root.Position).Magnitude
			if d < bestD then
				best = o
				bestD = d
			end
		end
	end
	return best
end

local function randomAngle(): number
	local options = { 0, 30, 60, 90, 110, -30, -60, -90, -110 }
	return options[math.random(1, #options)]
end

-- Решить, парировать ли удары по себе.
local function defend(c: Combatant, b: Brain, n: number): boolean
	for _, a in Combatant.all() do
		if a ~= c and not a.dead and a.team ~= c.team and (a.phase == "Windup" or a.phase == "Release") then
			local dist = (a.root.Position - c.root.Position).Magnitude
			local reach = Swing.studs(a.weapon.length) + 3.5
			if dist < reach + 1.5 then
				local key = a
				if a.phase == "Windup" and b.decided[key] ~= a.seq then
					-- решаем один раз на атаку: парировать или нет
					b.decided[key] = a.seq
					b.pendingParry[key] = if math.random() < b.parryChance then 0 else nil
					-- парирующий манекен решается раньше: его можно обмануть поздним финтом или драгом
					b.lead = if b.mode == "Parry" then 0.27 + math.random() * 0.06 else 0.2 + math.random() * 0.08
				end
				-- момент касания предсказываем по текущему взгляду атакующего: драг и финт обманывают
				local at = b.pendingParry[key]
				local contact = if at then CombatService.predictContact(a, c) else nil
				if at and contact and n >= contact - b.lead + (b.reaction - 0.12) then
					b.pendingParry[key] = nil
					if a.phase == "Windup" or a.phase == "Release" then
						if CombatService.parry(c) then
							return true
						end
					end
				end
			end
		else
			b.pendingParry[a] = nil
		end
	end
	return false
end

local function attack(c: Combatant, b: Brain, angle: number?)
	b.seq += 1
	local kind: Swing.Kind = if math.random() < 0.2 and b.mode == "Duelist" then "Stab" else "Strike"
	CombatService.attack(c, kind, angle or randomAngle(), b.seq, nil)
end

local function moveTo(c: Combatant, pos: Vector3)
	c.humanoid:MoveTo(pos)
end

-- Ближайший ли этот дуэлянт к врагу среди живых дуэлянтов.
function BotBrain.isClosestDuelist(c: Combatant, enemy: Combatant): boolean
	local mine = (c.root.Position - enemy.root.Position).Magnitude
	for _, o in Combatant.all() do
		if o ~= c and not o.dead and o.ai and o.ai.mode == "Duelist" then
			if (o.root.Position - enemy.root.Position).Magnitude < mine - 0.5 then
				return false
			end
		end
	end
	return true
end

function BotBrain.step(c: Combatant, b: Brain)
	if c.dead then
		return
	end
	local n = now()
	local mode = b.mode
	if mode == "Static" then
		return
	end

	if mode == "Walker" then
		if b.walkA and b.walkB then
			local target = if b.walkToB then b.walkB else b.walkA
			if ((c.root.Position - (target :: Vector3)) * Vector3.new(1, 0, 1)).Magnitude < 1.5 then
				b.walkToB = not b.walkToB
			end
			moveTo(c, target :: Vector3)
		end
		return
	end

	local enemy = nearestEnemy(c, if mode == "Duelist" then 40 else 14)
	if b.leash and enemy and (enemy.root.Position - b.leash).Magnitude > b.leashRadius then
		enemy = nil
	end
	if not enemy then
		-- вернуться на место
		if (c.root.Position - b.home.Position).Magnitude > 3 then
			moveTo(c, b.home.Position)
		end
		face(c, b, c.root.Position + b.home.LookVector * 10)
		return
	end
	face(c, b, enemy.root.Position)

	-- дуэль по очереди: с врагом дерётся ближайший дуэлянт, остальные ждут в стороне
	if mode == "Duelist" and not BotBrain.isClosestDuelist(c, enemy) then
		local away = (c.root.Position - enemy.root.Position) * Vector3.new(1, 0, 1)
		if away.Magnitude < 9 then
			moveTo(c, enemy.root.Position + (if away.Magnitude > 0.1 then away.Unit else Vector3.new(1, 0, 0)) * 10)
		end
		defend(c, b, n)
		return
	end

	-- защита
	if defend(c, b, n) then
		return
	end

	-- рипост после удачного парирования
	if c.phase == "Parry" and c.parrySuccess and math.random() < b.riposteChance then
		attack(c, b, nil)
		return
	end

	if mode == "Parry" then
		return
	end

	local dist = (enemy.root.Position - c.root.Position).Magnitude
	local reach = Swing.studs(c.weapon.length) + 2.2

	if mode == "Duelist" then
		-- держать дистанцию удара
		if dist > reach then
			moveTo(c, enemy.root.Position)
		elseif dist < reach * 0.55 then
			moveTo(c, c.root.Position - (enemy.root.Position - c.root.Position).Unit * 3)
		else
			-- шаг вбок
			local side = c.root.CFrame.RightVector * (if math.floor(n) % 2 == 0 then 1 else -1)
			moveTo(c, c.root.Position + side * 2)
		end
		-- финт во время своего замаха
		if c.phase == "Windup" and not c.riposte and n - c.t0 < c.dur * 0.5 and n - c.t0 > c.dur * 0.3 then
			if b.decided[c] ~= c.seq then
				b.decided[c] = c.seq
				if math.random() < b.feintChance then
					CombatService.feint(c)
				end
			end
		end
	end

	if c.phase ~= "Idle" or n < b.nextAction then
		return
	end
	if dist > reach + 0.5 then
		return
	end

	if mode == "Attacker" then
		attack(c, b, nil)
		b.nextAction = n + 2.2
	elseif mode == "Chamber" then
		attack(c, b, b.fixedAngle or 0)
		b.nextAction = n + 2.6
	elseif mode == "Duelist" then
		if dist < 3.6 and math.random() < b.kickChance then
			b.seq += 1
			CombatService.kick(c, b.seq, nil)
		else
			attack(c, b, nil)
		end
		b.nextAction = n + pick({ 1.8, 1.1, 0.7 }, b.level) + math.random() * 0.6
	end
end

return BotBrain
