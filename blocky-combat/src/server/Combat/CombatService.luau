--!strict
-- Серверная боевая система. Единственный источник правды по ударам, блокам и урону.
-- Игроки и манекены проходят через одни и те же функции (attack, feint, blockStart ...).
--
-- Состояния бойца:
--   Idle -> Windup (замах) -> Release (клинок активен) -> Recovery -> Idle
--   Block (держит F), Stagger (парирован / отскок / прерван), Stun (пробит блок), Dead

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.Combat)
local ResourcesConfig = require(Shared.Config.Resources)
local MovementConfig = require(Shared.Config.Movement)
local Types = require(Shared.Combat.Types)
local Attr = require(Shared.Combat.Attr)
local WeaponStats = require(Shared.Combat.WeaponStats)
local SwingPath = require(Shared.Combat.SwingPath)
local GearConfig = require(Shared.Config.Gear)
local Net = require(Shared.Net)

local Hitboxes = require(script.Parent.Hitboxes)
local HitDetection = require(script.Parent.HitDetection)
local LagCompensation = require(script.Parent.LagCompensation)
local Ragdoll = require(script.Parent.Ragdoll)

type Direction = Types.Direction
type CombatState = Types.CombatState
type DamageInfo = Types.DamageInfo
type WeaponDef = WeaponStats.WeaponDef
type GearDef = GearConfig.GearDef

export type Attack = {
	dir: Direction,
	start: number, -- начало замаха (для рипоста сдвинуто назад, к моменту парирования)
	windup: number,
	isRiposte: boolean,
	riposteTarget: Model?,
	riposteDeadline: number, -- до этого момента цель рипоста в стаггере
	unblockable: boolean, -- рипост вышел в release, пока цель ещё в стаггере
	hitTargets: { [Model]: boolean },
	bodyParams: RaycastParams?,
	prevPoints: { Vector3 },
	simTime: number,
	landed: boolean, -- удар нанёс урон (можно связать следующий без отхода)
}

export type Combatant = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	player: Player?,
	def: WeaponDef,
	immortal: boolean,

	state: CombatState,
	reason: string,
	stateStart: number,
	stateEnd: number,
	seq: number,
	dir: Direction,
	attack: Attack?,
	bufferedAttack: Direction?,

	perfectUntil: number,
	perfectHit: boolean,
	perfectCooldownUntil: number,
	riposteTarget: Model?,
	riposteUntil: number,
	parryTime: number,

	stamina: number,
	lastStaminaSpend: number,
	sentStamina: number,
	mana: number,
	sentMana: number,
	lastCombat: number,
	sprinting: boolean,

	-- снаряжение (слоты 2 и 3)
	ranged: GearDef?,
	sap: GearDef?,
	slot: number,
	ammo: number,
	loaded: boolean,
	sapCount: number,
	reflect: number,
	spellReadyAt: number,
	lifeKills: number, -- убийств за эту жизнь (для легендарки)
	charged: boolean, -- следующий удар выпустит способность оружия

	crouching: boolean,
	baseHipHeight: number,
	slideCooldownUntil: number,
	slideAttackUsed: boolean,
	kickAt: number, -- когда пинок дойдёт до цели (0 = не пинает)
	kickReadyAt: number,
	lastAttacker: Combatant?, -- кто последним нанёс урон (для засчитывания убийства)
	lastAttackTime: number,
	lastHitWith: string, -- чем последний раз ударили (для экрана смерти)
	damageFrom: { [Model]: number }, -- сколько урона за эту жизнь нанёс каждый противник

	pitch: number,
	aimHeight: number,
	hitboxes: { BasePart },
	connections: { RBXScriptConnection },
}

local CombatService = {}

local combatants: { [Model]: Combatant } = {}
local byPlayer: { [Player]: Combatant } = {}
local fxRemote = Net.combatFx()

type DeathCallback = (victim: Combatant, lastAttacker: Combatant?, lastAttackTime: number) -> ()
local deathCallbacks: { DeathCallback } = {}
local stepHooks: { (Combatant, number, number) -> () } = {}

-- Можно ли бить этого бойца (например, союзник по команде). Режимы подставляют свою проверку.
CombatService.canHurt = function(_attacker: Combatant, _target: Combatant): boolean
	return true
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function fx(payload: { [string]: any })
	fxRemote:FireAllClients(payload)
end

local function fxTo(c: Combatant, payload: { [string]: any })
	if c.player then
		fxRemote:FireClient(c.player, payload)
	end
end

local function refreshWorldFilter()
	local models: { Instance } = {}
	for model in combatants do
		table.insert(models, model)
	end
	HitDetection.setCombatantModels(models)
end

------------------------------------------------------------------------
-- Состояния
------------------------------------------------------------------------

local function setState(c: Combatant, state: CombatState, duration: number, reason: string?, t0: number?)
	local start = t0 or now()
	c.state = state
	c.reason = reason or ""
	if c.reason ~= "Kick" then
		c.kickAt = 0 -- пинок сбили (стаггер, смерть): нога не долетит
	end
	c.stateStart = start
	c.stateEnd = if duration > 0 then start + duration else math.huge
	c.seq += 1
	local m = c.model
	m:SetAttribute(Attr.State, state)
	m:SetAttribute(Attr.Reason, c.reason)
	m:SetAttribute(Attr.T0, start)
	m:SetAttribute(Attr.Dur, duration)
	m:SetAttribute(Attr.Dir, c.dir)
	m:SetAttribute(Attr.Seq, c.seq)
end

local function setDir(c: Combatant, dir: Direction)
	c.dir = dir
	c.seq += 1
	c.model:SetAttribute(Attr.Dir, dir)
	c.model:SetAttribute(Attr.Seq, c.seq)
end

local function writeStamina(c: Combatant, force: boolean?)
	local max = ResourcesConfig.Stamina.Max
	local value = c.stamina
	if force or math.abs(value - c.sentStamina) >= 0.5 or (value >= max and c.sentStamina < max) or (value <= 0 and c.sentStamina > 0) then
		c.sentStamina = value
		c.model:SetAttribute(Attr.Stamina, math.floor(value * 10 + 0.5) / 10)
	end
end

local function writeMana(c: Combatant, force: boolean?)
	local value = c.mana
	if force or math.abs(value - c.sentMana) >= 0.5 then
		c.sentMana = value
		c.model:SetAttribute(Attr.Mana, math.floor(value * 10 + 0.5) / 10)
	end
end

local function spendStamina(c: Combatant, amount: number)
	c.stamina = math.max(0, c.stamina - amount)
	c.lastStaminaSpend = now()
	writeStamina(c, true)
end

local function gainStamina(c: Combatant, amount: number)
	c.stamina = math.min(ResourcesConfig.Stamina.Max, c.stamina + amount)
	writeStamina(c, true)
end

local function setRiposte(c: Combatant, target: Model?, untilTime: number)
	c.riposteTarget = target
	c.riposteUntil = untilTime
	c.model:SetAttribute(Attr.RiposteUntil, untilTime)
end

-- Блок закончился (отпустил F или его сбили). Если окно парирования было, но ничего не прилетело, это неудачная попытка.
local function leaveBlock(c: Combatant)
	local t = now()
	if c.perfectUntil > 0 and not c.perfectHit then
		c.perfectCooldownUntil = t + CombatConfig.PerfectBlockCooldown
		c.model:SetAttribute(Attr.PerfectCooldownUntil, c.perfectCooldownUntil)
	end
	c.perfectUntil = 0
	c.model:SetAttribute(Attr.PerfectUntil, 0)
end

local function aimFrame(c: Combatant, dir: Direction?): CFrame
	return SwingPath.aimFrame(c.root.Position, SwingPath.yawOf(c.root.CFrame), c.aimHeight, c.pitch, dir)
end

local function releasePoints(c: Combatant, attack: Attack, t: number): { Vector3 }
	local alpha = (t - c.stateStart) / (c.stateEnd - c.stateStart)
	local weaponCF = aimFrame(c, attack.dir) * SwingPath.releasePose(c.def, attack.dir, alpha)
	return SwingPath.bladePoints(c.def, weaponCF, CombatConfig.Sweep.BladeSamples)
end

local function rebuildBodyParams(c: Combatant, attack: Attack)
	local excluded: { [Model]: boolean } = { [c.model] = true }
	for model in attack.hitTargets do
		excluded[model] = true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = Hitboxes.listExcept(excluded)
	attack.bodyParams = params
end

local function startAttack(c: Combatant, dir: Direction, start: number, riposteTarget: Model?, riposteDeadline: number)
	local windup = if riposteTarget
		then WeaponStats.windup(c.def)
		else WeaponStats.windupTired(c.def, c.stamina, ResourcesConfig.Stamina.Max)
	c.attack = {
		dir = dir,
		start = start,
		windup = windup,
		isRiposte = riposteTarget ~= nil,
		riposteTarget = riposteTarget,
		riposteDeadline = riposteDeadline,
		unblockable = false,
		hitTargets = {},
		bodyParams = nil,
		prevPoints = {},
		simTime = 0,
		landed = false,
	}
	c.bufferedAttack = nil
	c.dir = dir
	setState(c, "Windup", windup, if riposteTarget then "Riposte" else nil, start)
end

-- Подставляет модуль Gear: что происходит в начале удара заряженным оружием (волна душ).
CombatService.onChargedRelease = function(_c: Combatant, _attack: Attack) end

local function enterRelease(c: Combatant, attack: Attack)
	local t0 = attack.start + attack.windup
	setState(c, "Release", WeaponStats.release(c.def), if attack.isRiposte then "Riposte" else nil, t0)
	attack.simTime = t0
	attack.prevPoints = releasePoints(c, attack, t0)
	attack.unblockable = attack.isRiposte and t0 <= attack.riposteDeadline
	rebuildBodyParams(c, attack)
	if c.charged then
		c.charged = false
		c.model:SetAttribute(Attr.Charged, false)
		CombatService.onChargedRelease(c, attack)
	end
end

local function enterRecovery(c: Combatant, reason: string?)
	c.attack = nil
	setState(c, "Recovery", WeaponStats.recovery(c.def), reason)
end

local function stagger(c: Combatant, duration: number, reason: string)
	if c.state == "Block" then
		leaveBlock(c)
	end
	c.attack = nil
	c.bufferedAttack = nil
	setState(c, "Stagger", duration, reason)
end

------------------------------------------------------------------------
-- Урон
------------------------------------------------------------------------

-- Чем нанесён урон: название оружия или снаряжения (для экрана смерти).
local function weaponLabel(attacker: Combatant, source: string): string
	if source == "Slide" then
		return "Подкат"
	elseif source == "Kick" then
		return "Пинок"
	elseif (source == "Arrow" or source == "Bolt") and attacker.ranged then
		return attacker.ranged.name
	elseif source == "Knife" and attacker.sap then
		return attacker.sap.name
	elseif source == "Riposte" then
		return `{attacker.def.name} (рипост)`
	end
	return attacker.def.name
end

function CombatService.applyDamage(target: Combatant, attacker: Combatant?, info: DamageInfo)
	if target.state == "Dead" then
		return
	end
	local humanoid = target.humanoid
	local t = now()
	target.lastCombat = t
	if attacker then
		attacker.lastCombat = t
		target.lastAttacker = attacker
		target.lastAttackTime = t
		target.lastHitWith = weaponLabel(attacker, info.source)
		if attacker ~= target then
			local dealt = math.min(info.amount, humanoid.Health)
			target.damageFrom[attacker.model] = (target.damageFrom[attacker.model] or 0) + dealt
		end
	end
	local newHealth = math.max(0, humanoid.Health - info.amount)
	if target.immortal then
		newHealth = humanoid.MaxHealth
	end
	humanoid.Health = newHealth
	if info.zone == "Legs" and info.type == "Physical" then
		target.model:SetAttribute(Attr.LimpUntil, t + CombatConfig.LegHit.Time)
	end
	if target.state == "Cast" then
		-- лечение аптечкой прерывается уроном
		setState(target, "Idle", 0, "Interrupted")
	end
	fx({
		k = "Hit",
		m = target.model,
		by = if attacker then attacker.model else nil,
		p = info.position,
		a = info.amount,
		z = info.zone,
		s = info.source,
		t = info.type,
	})
end

local function isInFront(defender: Combatant, attacker: Combatant): boolean
	local look = defender.root.CFrame.LookVector
	local toAttacker = attacker.root.Position - defender.root.Position
	local flatLook = Vector3.new(look.X, 0, look.Z)
	local flatTo = Vector3.new(toAttacker.X, 0, toAttacker.Z)
	if flatLook.Magnitude < 1e-3 or flatTo.Magnitude < 1e-3 then
		return true
	end
	return flatLook.Unit:Dot(flatTo.Unit) >= math.cos(math.rad(CombatConfig.BlockHalfAngle))
end

-- Щит работает, если он взят, основное оружие одноручное и в руках основное оружие (слот 1).
local function activeShield(c: Combatant): GearDef?
	local sap = c.sap
	if sap and sap.kind == "Shield" and not c.def.twoHanded and c.slot == 1 then
		return sap
	end
	return nil
end
CombatService.activeShield = activeShield

-- Клинок attacker задел хитбокс target.
local function onBladeHit(attacker: Combatant, attack: Attack, target: Combatant, zone: Types.Zone, position: Vector3)
	attack.hitTargets[target.model] = true
	if target.state == "Dead" or not CombatService.canHurt(attacker, target) then
		return
	end
	local t = now()
	local damageType: Types.DamageType = attacker.def.damageType

	-- Перехват: цель только что начала такой же удар навстречу, клинки встречаются.
	local counter = target.attack
	if
		damageType == "Physical"
		and target.state == "Windup"
		and counter
		and not counter.isRiposte
		and counter.dir == attack.dir
		and t - counter.start <= CombatConfig.ChamberWindow
		and target.stamina >= CombatConfig.ChamberCost
		and isInFront(target, attacker)
	then
		spendStamina(target, CombatConfig.ChamberCost)
		stagger(attacker, CombatConfig.ParryStagger, "Chamber")
		fx({ k = "Chamber", m = target.model, by = attacker.model, p = position })
		return
	end

	local canBlock = damageType == "Physical" and not (attack.unblockable and attack.riposteTarget == target.model)
	local shield = activeShield(target)
	-- оружием блок только с той стороны, откуда удар приходит к защитнику; щитом с любой (но спереди)
	local rightDir = target.dir == Types.incomingSide(attack.dir) or shield ~= nil
	local blocked = canBlock and target.state == "Block" and rightDir and isInFront(target, attacker)

	if blocked then
		if t <= target.perfectUntil then
			-- Парирование: стамина не тратится, атакующий в стаггере, у защитника окно рипоста.
			target.perfectHit = true
			target.parryTime = t
			setRiposte(target, attacker.model, t + CombatConfig.ParryStagger)
			stagger(attacker, CombatConfig.ParryStagger, "Parry")
			fx({ k = "Parry", m = target.model, by = attacker.model, p = position })
			return
		end

		local drain = if shield and shield.blockCost
			then CombatConfig.BlockCost[shield.blockCost] + CombatConfig.Pressure[attacker.def.pressure]
			else WeaponStats.blockDrain(target.def, attacker.def)
		if target.stamina - drain <= 0 then
			-- Пробитие блока: стамина в ноль, оглушение.
			spendStamina(target, target.stamina)
			leaveBlock(target)
			target.attack = nil
			setState(target, "Stun", CombatConfig.GuardBreakStun, "GuardBreak")
			fx({ k = "GuardBreak", m = target.model, by = attacker.model, p = position })
			if not CombatConfig.GuardBreakDamagePasses then
				enterRecovery(attacker, "Blocked")
				return
			end
		else
			spendStamina(target, drain)
			fx({ k = "Block", m = target.model, by = attacker.model, p = position, a = drain })
			enterRecovery(attacker, "Blocked")
			return
		end
	end

	attack.landed = true
	gainStamina(attacker, CombatConfig.HitStaminaGain)
	local amount = WeaponStats.baseDamage(attacker.def, attack.dir) * (CombatConfig.ZoneMultiplier[zone] or 1)
	CombatService.applyDamage(target, attacker, {
		amount = amount,
		type = damageType,
		zone = zone,
		source = if attack.isRiposte then "Riposte" else "Melee",
		position = position,
	})

	-- Прерывание замаха (flinch), если у цели нет гиперброни.
	local targetAttack = target.attack
	if target.state == "Windup" and targetAttack then
		local fraction = (t - targetAttack.start) / targetAttack.windup
		if WeaponStats.hasHyperArmor(target.def, fraction) then
			fx({ k = "HyperArmor", m = target.model, p = position })
		else
			stagger(target, CombatConfig.FlinchStagger, "Flinch")
			fx({ k = "Flinch", m = target.model, p = position })
		end
	end
end

local function bounce(c: Combatant, hit: HitDetection.Hit)
	stagger(c, CombatConfig.BounceStagger, "Bounce")
	fx({ k = "Bounce", m = c.model, p = hit.position, n = hit.normal, mat = hit.material.Name })
end

local function stepRelease(c: Combatant, attack: Attack, t: number)
	local endTime = math.min(t, c.stateEnd)
	local simTime = attack.simTime
	while simTime < endTime - 1e-4 do
		local nextTime = math.min(endTime, simTime + CombatConfig.Sweep.MaxStep)
		local cur = releasePoints(c, attack, nextTime)
		-- компенсация пинга: цели там, где их видел атакующий
		local shifts = LagCompensation.shifts(c.model, c.player, nextTime)
		local hit = HitDetection.trace(attack.prevPoints, cur, attack.bodyParams :: RaycastParams, shifts)
		attack.prevPoints = cur
		attack.simTime = nextTime
		simTime = nextTime
		if hit then
			if hit.kind == "World" then
				bounce(c, hit)
				return
			end
			local targetModel = hit.target
			local target = if targetModel then combatants[targetModel] else nil
			if target and hit.zone then
				onBladeHit(c, attack, target, hit.zone, hit.position)
			elseif targetModel then
				attack.hitTargets[targetModel] = true
			end
			if c.state ~= "Release" or c.attack ~= attack then
				return
			end
			rebuildBodyParams(c, attack)
		end
	end
	if t >= c.stateEnd and c.state == "Release" then
		local combo = attack.landed and CombatConfig.ComboEnabled
		if next(attack.hitTargets) == nil then
			-- промах: махнул впустую
			spendStamina(c, math.min(c.stamina, CombatConfig.MissCost))
		end
		enterRecovery(c, if combo then "Combo" else nil)
		-- удар попал и следующий уже нажат: связка без отхода
		local buffered = c.bufferedAttack
		if combo and buffered then
			c.bufferedAttack = nil
			CombatService.attack(c, buffered :: Direction)
		end
	end
end

------------------------------------------------------------------------
-- Действия (вызываются из PlayerCombat и манекенов)
------------------------------------------------------------------------

local function canAct(c: Combatant): boolean
	return c.state ~= "Dead" and c.state ~= "Stagger" and c.state ~= "Stun" and c.state ~= "Knockdown"
end

local function hasLineOfSight(from: Vector3, to: Vector3): boolean
	return HitDetection.worldBlocked(from, to) == nil
end

-- Удар в скольжении: по кругу на уровне ног, всегда в ноги, сбивает с ног. Блокируется блоком в центр.
local function slideAttack(c: Combatant): boolean
	if c.slideAttackUsed then
		return false
	end
	c.slideAttackUsed = true
	local slide = MovementConfig.Slide
	local origin = c.root.Position
	fx({ k = "SlideSweep", m = c.model, p = origin })
	for model, target in combatants do
		if target ~= c and target.state ~= "Dead" and CombatService.canHurt(c, target) then
			local offset = target.root.Position - origin
			local flat = Vector3.new(offset.X, 0, offset.Z).Magnitude
			if flat <= slide.Radius and math.abs(offset.Y) <= 4 and hasLineOfSight(origin, target.root.Position) then
				local legs = target.root.Position - Vector3.new(0, 1.5, 0)
				if target.state == "Block" and target.dir == "Center" and isInFront(target, c) then
					local drain = WeaponStats.blockDrain(target.def, c.def)
					spendStamina(target, math.min(drain, target.stamina))
					fx({ k = "Block", m = model, by = c.model, p = legs, a = drain })
				else
					CombatService.applyDamage(target, c, {
						amount = slide.Damage,
						type = "Physical",
						zone = "Legs",
						source = "Slide",
						position = legs,
					})
					if (target.state :: string) ~= "Dead" then
						if target.state == "Block" then
							leaveBlock(target)
						end
						target.attack = nil
						target.bufferedAttack = nil
						setState(target, "Knockdown", slide.KnockdownTime, "Slide")
					end
				end
			end
		end
	end
	return true
end

-- Подставляет модуль Gear: что делает ЛКМ в слотах 2 и 3.
CombatService.useSlot = function(_c: Combatant): boolean
	return false
end

function CombatService.attack(c: Combatant, dir: Direction): boolean
	if c.state == "Slide" then
		return slideAttack(c)
	end
	if c.slot ~= 1 then
		return CombatService.useSlot(c)
	end
	if not canAct(c) then
		return false
	end
	local t = now()

	-- Рипост: укол во время стаггера того, кого мы отпарировали.
	local riposteModel = c.riposteTarget
	if riposteModel and t <= c.riposteUntil and (c.state == "Block" or c.state == "Idle") then
		local target = combatants[riposteModel]
		if target and target.state == "Stagger" and target.reason == "Parry" then
			local cost = WeaponStats.attackCost(c.def)
			if c.stamina < cost then
				fxTo(c, { k = "Denied", r = "Stamina" })
				return false
			end
			if c.state == "Block" then
				leaveBlock(c)
			end
			spendStamina(c, cost)
			setRiposte(c, nil, 0)
			local windup = WeaponStats.windup(c.def)
			local remaining = math.max(windup - (t - c.parryTime), CombatConfig.RiposteMinWindup)
			c.dir = "Center"
			startAttack(c, "Center", t + remaining - windup, riposteModel, target.stateEnd)
			return true
		end
	end

	-- нажал удар, пока свой ещё летит и уже попал: запоминаем, свяжем сразу после
	local current = c.attack
	if c.state == "Release" and current and current.landed and CombatConfig.ComboEnabled then
		c.bufferedAttack = dir
		return true
	end
	if c.state == "Recovery" then
		if c.kickAt > 0 then
			return false
		end
		if c.reason ~= "Combo" then
			if c.stateEnd - t <= CombatConfig.AttackBufferWindow then
				c.bufferedAttack = dir
				return true
			end
			return false
		end
		-- после попадания отход можно прервать новым ударом
	elseif c.state ~= "Idle" and c.state ~= "Block" then
		return false
	end
	local cost = WeaponStats.attackCost(c.def)
	if c.stamina < cost then
		fxTo(c, { k = "Denied", r = "Stamina" })
		return false
	end
	if c.state == "Block" then
		-- удар прямо из блока (как из стойки в For Honor): блок опускается, сразу замах
		leaveBlock(c)
	end
	spendStamina(c, cost)
	startAttack(c, dir, t, nil, 0)
	return true
end

local function windupFraction(attack: Attack): number
	return (now() - attack.start) / attack.windup
end

function CombatService.feint(c: Combatant): boolean
	local attack = c.attack
	if c.state ~= "Windup" or not attack then
		return false
	end
	if windupFraction(attack) > CombatConfig.ChangeWindowFraction then
		fxTo(c, { k = "Denied", r = "Late" })
		return false
	end
	local cost = WeaponStats.feintCost(c.def)
	if c.stamina < cost then
		fxTo(c, { k = "Denied", r = "Stamina" })
		return false
	end
	spendStamina(c, cost)
	c.attack = nil
	setState(c, "Idle", 0, "Feint")
	return true
end

function CombatService.morph(c: Combatant, dir: Direction): boolean
	local attack = c.attack
	if c.state ~= "Windup" or not attack or attack.isRiposte or attack.dir == dir then
		return false
	end
	if windupFraction(attack) > CombatConfig.ChangeWindowFraction then
		return false
	end
	if c.stamina < CombatConfig.MorphCost then
		fxTo(c, { k = "Denied", r = "Stamina" })
		return false
	end
	spendStamina(c, CombatConfig.MorphCost)
	attack.dir = dir
	setDir(c, dir)
	return true
end

local KICK = CombatConfig.Kick

-- Пинок: нога доходит до цели через KICK.Windup, всё это время боец занят (Recovery "Kick").
function CombatService.kick(c: Combatant): boolean
	local t = now()
	if c.state ~= "Idle" and c.state ~= "Block" then
		return false
	end
	if c.crouching or t < c.kickReadyAt then
		return false
	end
	if c.stamina < KICK.Cost then
		fxTo(c, { k = "Denied", r = "Stamina" })
		return false
	end
	if c.state == "Block" then
		leaveBlock(c)
	end
	spendStamina(c, KICK.Cost)
	c.attack = nil
	c.bufferedAttack = nil
	c.kickAt = t + KICK.Windup
	c.kickReadyAt = t + KICK.Cooldown
	c.lastCombat = t
	setState(c, "Recovery", KICK.Windup + KICK.Recovery, "Kick")
	return true
end

-- Кого пинок задевает: ближайший живой противник спереди в радиусе.
local function kickTarget(c: Combatant): Combatant?
	local best: Combatant? = nil
	local bestDist = KICK.Range
	local look = c.root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 1e-3 then
		return nil
	end
	local cosLimit = math.cos(math.rad(KICK.HalfAngle))
	for _, other in combatants do
		if other ~= c and other.state ~= "Dead" and CombatService.canHurt(c, other) then
			local offset = other.root.Position - c.root.Position
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local dist = flat.Magnitude
			if dist < bestDist and math.abs(offset.Y) < 3.5 and (dist < 0.5 or flatLook.Unit:Dot(flat.Unit) >= cosLimit) then
				if hasLineOfSight(c.root.Position, other.root.Position) then
					best = other
					bestDist = dist
				end
			end
		end
	end
	return best
end

local function resolveKick(c: Combatant)
	c.kickAt = 0
	local target = kickTarget(c)
	if not target or target.state == "Release" then
		-- мимо (или цель уже бьёт: удар в полёте пинком не остановить)
		setState(c, "Recovery", KICK.MissRecovery, "KickMiss")
		return
	end
	local wasBlocking = target.state == "Block"
	target.stamina = math.max(0, target.stamina - KICK.StaminaDrain)
	target.lastStaminaSpend = now()
	writeStamina(target, true)
	stagger(target, KICK.Stagger, "Kick")
	local away = target.root.Position - c.root.Position
	away = Vector3.new(away.X, 0, away.Z)
	local dir = if away.Magnitude > 1e-3 then away.Unit else c.root.CFrame.LookVector
	CombatService.applyDamage(target, c, {
		amount = KICK.Damage,
		type = "Physical",
		zone = "Body",
		source = "Kick",
		position = target.root.Position,
	})
	fx({ k = "Kick", m = target.model, by = c.model, p = target.root.Position, b = wasBlocking, d = dir * KICK.Push })
	-- манекены и чужие на сервере: толкаем здесь, игрока толкает его клиент (у него физика персонажа)
	if not target.player and not target.root.Anchored then
		target.root.AssemblyLinearVelocity += dir * KICK.Push
	end
end

function CombatService.blockStart(c: Combatant, dir: Direction): boolean
	if c.slot ~= 1 then
		return false
	end
	local attack = c.attack
	if c.state == "Windup" and attack then
		-- блок из замаха (как в Mordhau): удар отменяется, как финтом, и стоит столько же
		if attack.isRiposte or windupFraction(attack) > CombatConfig.ChangeWindowFraction then
			return false
		end
		local cost = WeaponStats.feintCost(c.def)
		if c.stamina < cost then
			fxTo(c, { k = "Denied", r = "Stamina" })
			return false
		end
		spendStamina(c, cost)
	elseif (c.state ~= "Idle" and c.state ~= "Recovery") or c.kickAt > 0 or string.sub(c.reason, 1, 4) == "Kick" then
		return false
	end
	local t = now()
	c.attack = nil
	c.bufferedAttack = nil
	c.dir = dir
	c.perfectHit = false
	if t >= c.perfectCooldownUntil then
		c.perfectUntil = t + CombatConfig.PerfectBlockWindow
	else
		c.perfectUntil = 0
	end
	c.model:SetAttribute(Attr.PerfectUntil, c.perfectUntil)
	setState(c, "Block", 0)
	return true
end

function CombatService.blockEnd(c: Combatant): boolean
	if c.state ~= "Block" then
		return false
	end
	leaveBlock(c)
	setState(c, "Idle", 0)
	return true
end

function CombatService.blockDir(c: Combatant, dir: Direction): boolean
	if c.state ~= "Block" or c.dir == dir then
		return false
	end
	setDir(c, dir)
	return true
end

function CombatService.setSprint(c: Combatant, on: boolean)
	local value = on and c.stamina > 0
	if c.sprinting ~= value then
		c.sprinting = value
		c.model:SetAttribute(Attr.Sprinting, value)
	end
end

local function applyCrouch(c: Combatant, on: boolean)
	if c.crouching == on then
		return
	end
	c.crouching = on
	c.model:SetAttribute(Attr.Crouching, on)
	if c.player then
		c.humanoid.HipHeight = if on then MovementConfig.CrouchHipHeight else c.baseHipHeight
	end
end

function CombatService.setCrouch(c: Combatant, on: boolean)
	if c.state == "Slide" or c.state == "Dead" then
		return
	end
	applyCrouch(c, on)
end

-- Скольжение: присед во время бега. Сам рывок делает клиент (он управляет физикой своего персонажа),
-- сервер решает, можно ли, тратит стамину и держит состояние.
function CombatService.slideStart(c: Combatant): boolean
	local slide = MovementConfig.Slide
	local t = now()
	if c.state ~= "Idle" or not c.sprinting or t < c.slideCooldownUntil or c.stamina < slide.StaminaCost then
		return false
	end
	spendStamina(c, slide.StaminaCost)
	c.slideCooldownUntil = t + slide.Cooldown
	c.slideAttackUsed = false
	c.model:SetAttribute(Attr.SlideCooldownUntil, c.slideCooldownUntil)
	CombatService.setSprint(c, false)
	applyCrouch(c, true)
	setState(c, "Slide", slide.Duration)
	return true
end

function CombatService.setPitch(c: Combatant, pitch: number)
	c.pitch = math.clamp(pitch, -CombatConfig.MaxPitch, CombatConfig.MaxPitch)
	c.model:SetAttribute(Attr.Pitch, math.floor(c.pitch * 100 + 0.5) / 100)
end

function CombatService.setWeapon(c: Combatant, weaponId: string): boolean
	if not WeaponStats.exists(weaponId) or c.state == "Dead" then
		return false
	end
	if c.state == "Block" then
		leaveBlock(c)
	end
	c.def = WeaponStats.get(weaponId)
	c.attack = nil
	c.bufferedAttack = nil
	c.model:SetAttribute(Attr.Weapon, weaponId)
	setState(c, "Idle", 0)
	return true
end

------------------------------------------------------------------------
-- Регистрация бойцов
------------------------------------------------------------------------

export type RegisterOptions = {
	player: Player?,
	weaponId: string?,
	immortal: boolean?,
}

function CombatService.get(model: Model): Combatant?
	return combatants[model]
end

function CombatService.getByPlayer(player: Player): Combatant?
	return byPlayer[player]
end

function CombatService.unregister(model: Model)
	local c = combatants[model]
	if not c then
		return
	end
	combatants[model] = nil
	if c.player and byPlayer[c.player] == c then
		byPlayer[c.player] = nil
	end
	for _, conn in c.connections do
		conn:Disconnect()
	end
	Hitboxes.remove(c.hitboxes)
	LagCompensation.untrack(model)
	refreshWorldFilter()
end

function CombatService.register(model: Model, options: RegisterOptions): Combatant?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	local head = model:FindFirstChild("Head")
	if not humanoid or not root or not root:IsA("BasePart") or not head or not head:IsA("BasePart") then
		warn(`[Combat] {model:GetFullName()} без Humanoid/HumanoidRootPart/Head`)
		return nil
	end
	CombatService.unregister(model)

	local t = now()
	local def = WeaponStats.get(options.weaponId)
	local aimHeight = root.CFrame:PointToObjectSpace(head.Position).Y - 0.35

	humanoid.MaxHealth = ResourcesConfig.Health.Max
	humanoid.Health = ResourcesConfig.Health.Max

	local c: Combatant = {
		model = model,
		humanoid = humanoid,
		root = root,
		player = options.player,
		def = def,
		immortal = options.immortal == true,

		state = "Idle",
		reason = "",
		stateStart = t,
		stateEnd = math.huge,
		seq = 0,
		dir = "Right",
		attack = nil,
		bufferedAttack = nil,

		perfectUntil = 0,
		perfectHit = false,
		perfectCooldownUntil = 0,
		riposteTarget = nil,
		riposteUntil = 0,
		parryTime = 0,

		stamina = ResourcesConfig.Stamina.Max,
		lastStaminaSpend = 0,
		sentStamina = -1,
		mana = ResourcesConfig.Mana.Max,
		sentMana = -1,
		lastCombat = 0,
		sprinting = false,

		ranged = nil,
		sap = nil,
		slot = 1,
		ammo = 0,
		loaded = false,
		sapCount = 0,
		reflect = 0,
		spellReadyAt = 0,
		lifeKills = 0,
		charged = false,

		crouching = false,
		baseHipHeight = humanoid.HipHeight,
		slideCooldownUntil = 0,
		slideAttackUsed = false,
		kickAt = 0,
		kickReadyAt = 0,
		lastAttacker = nil,
		lastAttackTime = 0,
		lastHitWith = "",
		damageFrom = {},

		pitch = 0,
		aimHeight = aimHeight,
		hitboxes = Hitboxes.create(model),
		connections = {},
	}

	model:SetAttribute(Attr.Combatant, true)
	CollectionService:AddTag(model, Attr.Combatant)
	model:SetAttribute(Attr.Weapon, def.id)
	model:SetAttribute(Attr.AimHeight, aimHeight)
	model:SetAttribute(Attr.Pitch, 0)
	model:SetAttribute(Attr.PerfectUntil, 0)
	model:SetAttribute(Attr.PerfectCooldownUntil, 0)
	model:SetAttribute(Attr.RiposteUntil, 0)
	model:SetAttribute(Attr.MaxStamina, ResourcesConfig.Stamina.Max)
	model:SetAttribute(Attr.MaxMana, ResourcesConfig.Mana.Max)
	model:SetAttribute(Attr.Sprinting, false)
	model:SetAttribute(Attr.Crouching, false)
	model:SetAttribute(Attr.Slot, 1)
	model:SetAttribute(Attr.Ranged, "")
	model:SetAttribute(Attr.Sap, "")
	model:SetAttribute(Attr.SpellReadyAt, 0)
	model:SetAttribute(Attr.LifeKills, 0)
	model:SetAttribute(Attr.Charged, false)
	model:SetAttribute(Attr.SlideCooldownUntil, 0)
	writeStamina(c, true)
	writeMana(c, true)
	setState(c, "Idle", 0)

	combatants[model] = c
	if options.player then
		byPlayer[options.player] = c
	end
	LagCompensation.track(model, c.root)
	Ragdoll.prepare(humanoid)

	table.insert(
		c.connections,
		humanoid.Died:Connect(function()
			if c.state == "Block" then
				leaveBlock(c)
			end
			c.attack = nil
			setState(c, "Dead", 0)
			Ragdoll.apply(model)
			-- убийство за жизнь тому, кто последним бил (для способности легендарки)
			local killer = c.lastAttacker
			if killer and killer ~= c and killer.state ~= "Dead" and now() - c.lastAttackTime <= 10 then
				killer.lifeKills += 1
				killer.model:SetAttribute(Attr.LifeKills, killer.lifeKills)
			end
			-- экран смерти: кто убил, чем, и сколько урона нанесли друг другу
			if c.player and killer and killer ~= c and now() - c.lastAttackTime <= 10 then
				fxTo(c, {
					k = "Death",
					killer = killer.model,
					name = if killer.player
						then killer.player.DisplayName
						else tostring(killer.model:GetAttribute(Attr.DisplayName) or killer.model.Name),
					weapon = c.lastHitWith,
					dealt = math.floor((c.damageFrom[killer.model] or 0) + 0.5),
					taken = math.floor((killer.damageFrom[c.model] or 0) + 0.5),
				})
			end
			for _, callback in deathCallbacks do
				task.spawn(callback, c, c.lastAttacker, c.lastAttackTime)
			end
		end)
	)
	table.insert(
		c.connections,
		model.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				CombatService.unregister(model)
			end
		end)
	)

	refreshWorldFilter()
	return c
end

------------------------------------------------------------------------
-- Каждый кадр
------------------------------------------------------------------------

local function stepResources(c: Combatant, dt: number, t: number)
	if c.state == "Dead" then
		return
	end
	local stamina = ResourcesConfig.Stamina
	if c.sprinting then
		local v = c.root.AssemblyLinearVelocity
		local moving = Vector3.new(v.X, 0, v.Z).Magnitude > MovementConfig.WalkSpeed * 0.5
		if c.state == "Block" or c.stamina <= 0 then
			CombatService.setSprint(c, false)
		elseif moving then
			c.stamina = math.max(0, c.stamina - MovementConfig.SprintStaminaPerSecond * dt)
			c.lastStaminaSpend = t
			if c.stamina <= 0 then
				CombatService.setSprint(c, false)
			end
		end
	end
	if t - c.lastStaminaSpend >= stamina.Delay and c.stamina < stamina.Max then
		c.stamina = math.min(stamina.Max, c.stamina + stamina.Regen * dt)
	end
	writeStamina(c)

	local health = ResourcesConfig.Health
	local humanoid = c.humanoid
	if t - c.lastCombat >= health.Delay and humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + health.Regen * dt)
	end

	local mana = ResourcesConfig.Mana
	if mana.Enabled and t - c.lastCombat >= mana.Delay and c.mana < mana.Max then
		c.mana = math.min(mana.Max, c.mana + mana.Regen * dt)
		writeMana(c)
	end
end

local function step(dt: number)
	local t = now()
	for _, c in combatants do
		local state = c.state
		local attack = c.attack
		if state == "Windup" and attack then
			if t >= attack.start + attack.windup then
				enterRelease(c, attack)
				stepRelease(c, attack, t)
			end
		elseif state == "Release" and attack then
			stepRelease(c, attack, t)
		elseif state == "Recovery" then
			if c.kickAt > 0 and t >= c.kickAt then
				resolveKick(c)
			elseif t >= c.stateEnd then
				local buffered = c.bufferedAttack
				c.bufferedAttack = nil
				setState(c, "Idle", 0)
				if buffered then
					CombatService.attack(c, buffered :: Direction)
				end
			end
		elseif state == "Stagger" or state == "Stun" or state == "Knockdown" or state == "Slide" then
			if t >= c.stateEnd then
				setState(c, "Idle", 0)
			end
		elseif state == "Block" then
			if c.perfectUntil > 0 and t > c.perfectUntil and not c.perfectHit then
				-- окно парирования прошло впустую
				leaveBlock(c)
			end
		end
		if c.riposteTarget and t > c.riposteUntil then
			setRiposte(c, nil, 0)
		end
		for _, hook in stepHooks do
			hook(c, dt, t)
		end
		stepResources(c, dt, t)
	end
end

-- Вызывается, когда боец умер: (жертва, кто последним бил, когда).
function CombatService.onDeath(callback: DeathCallback)
	table.insert(deathCallbacks, callback)
end

function CombatService.all(): { [Model]: Combatant }
	return combatants
end

-- Модули снаряжения добавляют свою логику в каждый кадр.
function CombatService.onStep(hook: (Combatant, number, number) -> ())
	table.insert(stepHooks, hook)
end

-- Внутренние функции для модулей снаряжения (Gear, Projectiles). Снаружи боевой системы не использовать.
CombatService.internal = {
	now = now,
	fx = fx,
	fxTo = fxTo,
	setState = setState,
	stagger = stagger,
	leaveBlock = leaveBlock,
	isInFront = isInFront,
	spendStamina = spendStamina,
	writeMana = writeMana,
	enterRecovery = enterRecovery,
	aimFrame = aimFrame,
}

function CombatService.start()
	LagCompensation.start()
	RunService.Heartbeat:Connect(step)
end

return CombatService
