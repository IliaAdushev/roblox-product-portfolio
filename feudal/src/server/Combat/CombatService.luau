--!strict
-- Бой на сервере: фазы ударов, трассеры, парирование, рипост, чамбер, клэш, финт, морф, пинок,
-- урон по броне, обезоруживание. Клиент только присылает намерения (Intent) и взгляд (Aim).
-- Все числа в Shared/Config/Combat и Shared/Config/Weapons.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared.Config.Combat)
local Movement = require(Shared.Config.Movement)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local State = require(Shared.Combat.State)
local Swing = require(Shared.Combat.Swing)
local Weapons = require(Shared.Config.Weapons)

local Combatant = require(script.Parent.Combatant)
local Ragdoll = require(script.Parent.Ragdoll)

type Combatant = Combatant.Combatant

local CombatService = {}

-- (жертва, убийца или nil, зона, оружие)
CombatService.Died = Signal.new() :: Signal.Signal<Combatant, Combatant?, string?, string?>
-- Для тестовой зоны: (жертва, атакующий, урон, зона, описание)
CombatService.Hit = Signal.new() :: Signal.Signal<Combatant, Combatant?, number, string, string>
-- Выбитое оружие: (боец, id оружия, позиция)
CombatService.Disarmed = Signal.new() :: Signal.Signal<Combatant, string, Vector3>

CombatService.FriendlyFire = false

local FxEvent = Net.event("Fx")

local function now(): number
	return workspace:GetServerTimeNow()
end

local function fx(kind: string, data: { [string]: any })
	FxEvent:FireAllClients(kind, data)
end
CombatService.fx = fx

local function hostile(a: Combatant, b: Combatant): boolean
	if a == b then
		return false
	end
	if CombatService.FriendlyFire then
		return true
	end
	return a.team == "FFA" or a.team ~= b.team
end

local function angleBetween(a: Vector3, b: Vector3): number
	if a.Magnitude < 1e-6 or b.Magnitude < 1e-6 then
		return 180
	end
	return math.deg(math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1)))
end

-- ===== Стамина =====

local function spend(c: Combatant, amount: number)
	Combatant.setStamina(c, c.stamina - amount)
end

local function gain(c: Combatant, amount: number)
	Combatant.setStamina(c, c.stamina + amount)
end

-- ===== Начало действий =====

local function startAttack(c: Combatant, kind: Swing.Kind, angle: number, seq: number, t: number, combo: boolean, riposte: boolean)
	local atk = if kind == "Stab" then c.weapon.stab else c.weapon.strike
	local windup = (if combo then atk.combo else atk.windup) / 1000
	c.kind = kind
	c.angle = angle
	c.combo = combo
	c.riposte = riposte
	c.seq = seq
	c.windupStart = t
	c.hitTargets = {}
	c.hitSomething = false
	c.prevTracers = nil
	c.comboQueued = nil
	c.queued = nil
	Combatant.setPhase(c, "Windup", windup, t)
end

local function clampTime(clientTime: number?): number
	local n = now()
	if type(clientTime) ~= "number" or clientTime ~= clientTime then
		return n
	end
	return math.clamp(clientTime, n - CombatConfig.MaxClientLead, n)
end

local function sanitizeAngle(angle: any): number?
	if type(angle) ~= "number" or angle ~= angle then
		return nil
	end
	return math.clamp(angle, -Swing.MaxAngle, Swing.MaxAngle)
end

-- Комбо идёт с другой стороны (как в Mordhau). Удар сверху остаётся сверху.
local function comboAngle(prev: number, wanted: number): number
	if math.abs(wanted) < 15 then
		return wanted
	end
	if math.sign(prev) == math.sign(wanted) and math.abs(prev) >= 15 then
		return -wanted
	end
	return wanted
end

function CombatService.attack(c: Combatant, kind: Swing.Kind, angleIn: number, seq: number, clientTime: number?): boolean
	if c.dead then
		return false
	end
	local angle = sanitizeAngle(angleIn) or 60
	local t = clampTime(clientTime)
	local n = now()
	local phase = c.phase

	-- рипост: удар сразу после успешного парирования
	if (phase == "Parry" and c.parrySuccess) or (phase == "Idle" and n < c.riposteUntil) then
		c.activeParryUntil = if phase == "Parry" then c.parryT0 + CombatConfig.ParryActive else 0
		c.riposteUntil = 0
		startAttack(c, kind, angle, seq, t, false, true)
		return true
	end

	if phase == "Idle" then
		if n < c.noAttackUntil then
			c.queued = { kind = kind, angle = angle, seq = seq, at = n }
			return false
		end
		startAttack(c, kind, angle, seq, t, false, false)
		return true
	elseif phase == "Windup" then
		-- морф: другой тип атаки во время замаха
		local elapsed = n - c.t0
		if kind ~= c.kind and not c.riposte and elapsed < c.dur - CombatConfig.MorphLockout then
			local atk = if kind == "Stab" then c.weapon.stab else c.weapon.strike
			spend(c, CombatConfig.MorphCost)
			c.kind = kind
			c.angle = angle
			c.seq = seq
			c.dur = math.max(atk.windup / 1000, elapsed + 0.3)
			Combatant.publish(c)
			fx("Morph", { model = c.model })
			return true
		end
		return false
	elseif phase == "Release" then
		if c.weapon.canCombo then
			c.comboQueued = { kind = kind, angle = comboAngle(c.angle, angle), seq = seq }
			return true
		end
		return false
	elseif phase == "Recovery" or phase == "Stun" or phase == "Feint" or phase == "ParryRecovery" then
		c.queued = { kind = kind, angle = angle, seq = seq, at = n }
		return false
	end
	return false
end

function CombatService.feint(c: Combatant): boolean
	if c.dead then
		return false
	end
	local n = now()
	if c.phase == "Windup" and not c.riposte and n - c.t0 < c.dur - CombatConfig.FeintLockout then
		spend(c, CombatConfig.FeintCost)
		c.comboQueued = nil
		Combatant.setPhase(c, "Feint", CombatConfig.FeintToIdle, n)
		fx("Feint", { model = c.model })
		return true
	elseif c.phase == "Kick" and n - c.t0 < CombatConfig.KickWindup - CombatConfig.FeintLockout then
		spend(c, CombatConfig.FeintCost)
		Combatant.setPhase(c, "Feint", CombatConfig.FeintToIdle, n)
		return true
	end
	return false
end

function CombatService.parry(c: Combatant, clientTime: number?): boolean
	if c.dead then
		return false
	end
	local n = now()
	local t = clampTime(clientTime)
	local phase = c.phase
	local ok = false
	if phase == "Idle" or phase == "Feint" then
		ok = true
	elseif phase == "Stun" then
		ok = n >= c.noParryUntil
	elseif phase == "Parry" then
		-- parry-into-parry: только после удачного парирования
		ok = c.parrySuccess
	elseif phase == "Windup" then
		if c.riposte then
			ok = true
		elseif n - c.t0 < c.dur - CombatConfig.FeintLockout then
			-- финт в парирование
			spend(c, CombatConfig.FeintCost)
			ok = true
		end
	elseif phase == "Kick" and n - c.t0 < CombatConfig.KickWindup - CombatConfig.FeintLockout then
		spend(c, CombatConfig.FeintCost)
		ok = true
	end
	if not ok then
		-- запомнить нажатие: сработает, как только станет можно
		c.parryQueuedAt = n
		return false
	end
	c.parryQueuedAt = 0
	c.comboQueued = nil
	c.queued = nil
	c.parrySuccess = false
	c.parryT0 = t
	c.parryPress += 1
	c.activeParryUntil = 0
	Combatant.setPhase(c, "Parry", CombatConfig.ParryActive, t)
	return true
end

function CombatService.kick(c: Combatant, seq: number, clientTime: number?): boolean
	if c.dead or c.phase ~= "Idle" or now() < c.noAttackUntil then
		return false
	end
	c.seq = seq
	c.kickResolved = false
	Combatant.setPhase(c, "Kick", CombatConfig.KickWindup + CombatConfig.KickRelease + CombatConfig.KickRecovery, clampTime(clientTime))
	return true
end

-- ===== Урон и смерть =====

local function zoneKey(zone: string): string
	return if zone == "Head" then "head" elseif zone == "Legs" then "legs" else "torso"
end

local function tierOf(c: Combatant, zone: string): number
	local t = (c.armor :: any)[zone]
	return if type(t) == "number" then t else 0
end

local function interrupt(c: Combatant, stun: number, n: number)
	c.comboQueued = nil
	c.queued = nil
	Combatant.setPhase(c, "Stun", stun, n)
	c.noAttackUntil = n + stun
end

function CombatService.kill(c: Combatant, killer: Combatant?, zone: string?, weaponId: string?, decap: boolean)
	if c.dead then
		return
	end
	c.dead = true
	Combatant.setPhase(c, "Dead", 0)
	if c.humanoid.Health > 0 then
		c.humanoid.Health = 0
	end
	-- оружие падает на землю
	if c.weapon.id ~= "Fists" then
		CombatService.Disarmed:fire(c, c.weapon.id, c.root.Position + Vector3.new(0, 1, 0))
	end
	Ragdoll.apply(c.model)
	if decap then
		Ragdoll.decapitate(c.model)
	end
	if killer and not killer.dead then
		killer.humanoid.Health = math.min(killer.humanoid.MaxHealth, killer.humanoid.Health + CombatConfig.KillHeal)
		gain(killer, CombatConfig.KillStamina)
	end
	fx("Death", { model = c.model, decap = decap })
	CombatService.Died:fire(c, killer, zone, weaponId)
end

function CombatService.applyDamage(target: Combatant, amount: number, attacker: Combatant?, zone: string, decapable: boolean)
	if target.dead or amount <= 0 then
		return
	end
	local n = now()
	target.lastDamage = n
	if attacker then
		target.lastAttacker = attacker
		target.lastAttackerAt = n
	end
	local h = target.humanoid
	local newHealth = h.Health - amount
	if newHealth <= 0 then
		h.Health = 0
		CombatService.kill(target, attacker, zone, if attacker then attacker.weapon.id else nil, decapable and zone == "Head")
	else
		h.Health = newHealth
	end
end

-- ===== Разрешение столкновений =====

local function disarm(c: Combatant, n: number)
	local id = c.weapon.id
	if id == "Fists" then
		return
	end
	Combatant.setWeapon(c, "Fists")
	interrupt(c, CombatConfig.DisarmStun, n)
	CombatService.Disarmed:fire(c, id, c.root.Position + c.root.CFrame.LookVector * 1.5 + Vector3.new(0, 1.5, 0))
	fx("Disarm", { model = c.model })
end

-- Атаку c заблокировал d (парирование или чамбер).
local function resolveBlock(a: Combatant, d: Combatant, point: Vector3, chamber: boolean, n: number)
	local atk = Combatant.attackDef(a)
	local cost = math.max(0, atk.drain - d.weapon.negation)
	if chamber then
		cost += CombatConfig.ChamberCost
	end
	-- атакующий отлетает
	a.comboQueued = nil
	Combatant.setPhase(a, "Stun", CombatConfig.ParriedNoAttack, n)
	a.noAttackUntil = n + CombatConfig.ParriedNoAttack
	a.noParryUntil = n + CombatConfig.ParriedNoParry

	-- parry-into-parry: второе удачное парирование другим нажатием возвращает стамину
	if not chamber and d.parryPress ~= d.lastSuccessPress and n - d.lastParrySuccess < CombatConfig.ParryIntoParryWindow then
		cost -= CombatConfig.ParryIntoParryRefund
	end

	if d.stamina - cost <= 0 and cost > 0 then
		Combatant.setStamina(d, 0)
		disarm(d, n)
	else
		if cost >= 0 then
			spend(d, cost)
		else
			gain(d, -cost)
		end
	end

	if not chamber then
		d.parrySuccess = true
		d.lastParrySuccess = n
		d.lastSuccessPress = d.parryPress
		d.riposteUntil = n + CombatConfig.RiposteWindow
		d.incoming = -a.angle -- удар справа от атакующего приходит защитнику слева
		Combatant.publish(d)
	end
	fx(if chamber then "Chamber" else "Parry", { pos = point, attacker = a.model, defender = d.model })
	CombatService.Hit:fire(d, a, 0, "Parry", if chamber then "Чамбер" else "Парирование")
end

local function resolveHit(a: Combatant, d: Combatant, part: BasePart, point: Vector3, n: number)
	local zone = State.zoneOf(part.Name) or "Torso"
	local atk = Combatant.attackDef(a)
	local row = (atk :: any)[zoneKey(zone)] :: { number }
	local tier = tierOf(d, zone)
	local dmg = row[math.clamp(tier + 1, 1, 4)]
	a.hitTargets[d] = true
	a.hitSomething = true
	gain(a, CombatConfig.HitStamina)

	-- прерывание (flinch): замах защитника отменяется; в release удары меняются (trade)
	local inKickWindup = d.phase == "Kick" and n - d.t0 < CombatConfig.KickWindup
	if (d.phase == "Windup" and a.weapon.canFlinch) or inKickWindup then
		interrupt(d, CombatConfig.HitStun, n)
	elseif d.phase ~= "Release" then
		d.noAttackUntil = math.max(d.noAttackUntil, n + CombatConfig.HitStun)
	end

	local dir = (d.root.Position - a.root.Position) * Vector3.new(1, 0, 1)
	fx("Hit", {
		pos = point,
		attacker = a.model,
		target = d.model,
		zone = zone,
		dmg = dmg,
		blunt = a.weapon.blunt,
		push = (if dir.Magnitude > 0 then dir.Unit else Vector3.zero) * atk.knockback * 0.08,
	})
	local desc = string.format(
		"%s %s %s: %d (броня %d)",
		a.weapon.name,
		if a.kind == "Stab" then "укол" else "удар",
		zone,
		dmg,
		tier
	)
	CombatService.Hit:fire(d, a, dmg, zone, desc)
	CombatService.applyDamage(d, dmg, a, zone, not a.weapon.blunt and a.kind == "Strike")
end

-- Ближайшее расстояние между отрезками p1-q1 и p2-q2.
local function segmentDistance(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3): (number, Vector3)
	local d1 = q1 - p1
	local d2 = q2 - p2
	local r = p1 - p2
	local a = d1:Dot(d1)
	local e = d2:Dot(d2)
	local f = d2:Dot(r)
	local s, t
	if a <= 1e-6 and e <= 1e-6 then
		return (p1 - p2).Magnitude, p1
	end
	if a <= 1e-6 then
		s = 0
		t = math.clamp(f / e, 0, 1)
	else
		local c = d1:Dot(r)
		if e <= 1e-6 then
			t = 0
			s = math.clamp(-c / a, 0, 1)
		else
			local b = d1:Dot(d2)
			local denom = a * e - b * b
			s = if denom ~= 0 then math.clamp((b * f - c * e) / denom, 0, 1) else 0
			t = (b * s + f) / e
			if t < 0 then
				t = 0
				s = math.clamp(-c / a, 0, 1)
			elseif t > 1 then
				t = 1
				s = math.clamp((b - c) / a, 0, 1)
			end
		end
	end
	local c1 = p1 + d1 * s
	local c2 = p2 + d2 * t
	return (c1 - c2).Magnitude, (c1 + c2) / 2
end

-- Может ли d сейчас заблокировать удар a (и это чамбер?)
local function blockMode(a: Combatant, d: Combatant, n: number): (boolean, boolean)
	if d.phase == "Parry" and n < d.parryT0 + CombatConfig.ParryActive + CombatConfig.ParryGrace then
		return true, false
	end
	if n < d.activeParryUntil then
		return true, false
	end
	if
		d.phase == "Windup"
		and not d.riposte
		and n - d.windupStart < CombatConfig.ChamberWindow
		and d.windupStart > a.windupStart
		and Swing.isMirror(a.kind, a.angle, d.kind, d.angle, CombatConfig.ChamberAngle)
	then
		return true, true
	end
	return false, false
end

-- Точка клинка в зоне парирования защитника? Чем ближе к телу, тем шире конус.
local function inParryZone(d: Combatant, p: Vector3): boolean
	local v = p - Combatant.eye(d)
	local dist = (p - Combatant.chest(d)).Magnitude
	if dist > CombatConfig.ParryRadius + Swing.studs(d.weapon.length) * 0.35 then
		return false
	end
	local closeness = 1 - math.clamp(dist / CombatConfig.ParryRadius, 0, 1)
	local tolerance = CombatConfig.ParryViewTolerance + 35 * closeness
	return angleBetween(Combatant.look(d), v) <= tolerance
end

-- Когда клинок a дойдёт до зоны парирования d, если a не повернёт взгляд (для ботов).
-- Возвращает серверное время касания или nil.
function CombatService.predictContact(a: Combatant, d: Combatant): number?
	if a.phase ~= "Windup" and a.phase ~= "Release" then
		return nil
	end
	local atk = Combatant.attackDef(a)
	local releaseStart = if a.phase == "Windup" then a.t0 + a.dur else a.t0
	local rel = if a.phase == "Release" then a.dur else atk.release / 1000
	local n = now()
	local fromAlpha = if a.phase == "Release" then math.clamp((n - a.t0) / rel, 0, 1) else 0
	local aim = Combatant.aimFrame(a)
	local alpha = fromAlpha
	while alpha <= 1 do
		local grip = aim * Swing.release(a.weapon, a.kind, a.angle, alpha)
		local points = Swing.tracers(a.weapon, a.kind, grip)
		for _, p in points do
			if inParryZone(d, p) then
				return releaseStart + alpha * rel
			end
		end
		alpha += 0.04
	end
	return nil
end

local othersScratch: { Instance } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.IgnoreWater = true

local function modelOfPart(part: Instance): Model?
	local m = part:FindFirstAncestorOfClass("Model")
	while m and not Combatant.get(m) do
		m = m.Parent and m.Parent:FindFirstAncestorOfClass("Model")
	end
	return m
end

local function endRelease(c: Combatant, at: number)
	local atk = Combatant.attackDef(c)
	if not c.hitSomething then
		spend(c, atk.missCost)
	end
	local q = c.comboQueued
	if q and c.weapon.canCombo then
		startAttack(c, q.kind, q.angle, q.seq, at, true, false)
		return
	end
	local rec = atk.recovery / 1000
	if c.hitSomething then
		rec *= CombatConfig.HitRecoveryFactor
	end
	Combatant.setPhase(c, "Recovery", rec, at)
end

-- Один шаг трассеров атакующего a на момент времени t.
local function sweep(a: Combatant, t: number, all: { Combatant }, bodies: { Instance }, n: number): boolean
	local alpha = math.clamp((t - a.t0) / a.dur, 0, 1)
	local grip = Combatant.aimFrame(a) * Swing.release(a.weapon, a.kind, a.angle, alpha)
	local points = Swing.tracers(a.weapon, a.kind, grip)
	local prev = a.prevTracers
	a.prevTracers = points
	if not prev then
		return false
	end
	local tip = points[#points]
	local base = points[1]

	-- 1. Клэш: клинки двух атакующих встретились
	for _, b in all do
		if b ~= a and b.phase == "Release" and b.prevTracers and hostile(a, b) and not b.hitSomething and not a.hitSomething then
			local bp = b.prevTracers :: { Vector3 }
			local dist, mid = segmentDistance(base, tip, bp[1], bp[#bp])
			if dist < CombatConfig.ClashDistance then
				for _, x in { a, b } do
					x.comboQueued = nil
					Combatant.setPhase(x, "Stun", CombatConfig.ClashStun, n)
					x.noAttackUntil = n + CombatConfig.ClashStun
				end
				fx("Clash", { pos = mid })
				return true
			end
		end
	end

	-- 2. Парирование и чамбер
	for _, d in all do
		if d ~= a and not d.dead and not a.hitTargets[d] and hostile(a, d) then
			local can, chamber = blockMode(a, d, n)
			if can then
				for i = 1, #points do
					if inParryZone(d, points[i]) then
						resolveBlock(a, d, points[i], chamber, n)
						return true
					end
				end
			end
		end
	end

	-- 3. Попадания по телам (своё тело не мешает лучам)
	if #bodies > 0 then
		table.clear(othersScratch)
		for _, m in bodies do
			if m ~= a.model then
				table.insert(othersScratch, m)
			end
		end
		rayParams.FilterDescendantsInstances = othersScratch
		local function tryRay(from: Vector3, to: Vector3): boolean
			local dir = to - from
			if dir.Magnitude < 1e-3 then
				return false
			end
			local res = workspace:Raycast(from, dir, rayParams)
			if not res then
				return false
			end
			local m = modelOfPart(res.Instance)
			local d = Combatant.get(m)
			if not d or d == a or d.dead or a.hitTargets[d] or not hostile(a, d) then
				return false
			end
			-- защитник парирует и стоит лицом к атакующему: блок, даже если клинок зашёл сбоку
			local can, chamber = blockMode(a, d, n)
			if can then
				local toAttacker = (a.root.Position - d.root.Position) * Vector3.new(1, 0, 1)
				local look = Combatant.look(d) * Vector3.new(1, 0, 1)
				if angleBetween(look, toAttacker) <= CombatConfig.ParryFrontAngle then
					resolveBlock(a, d, res.Position, chamber, n)
					return true
				end
			end
			resolveHit(a, d, res.Instance :: BasePart, res.Position, n)
			if a.weapon.stopOnHit then
				return true
			end
			return false
		end
		-- клинок целиком в текущем положении, от рукояти: так ловится и укол вплотную,
		-- когда остриё уже внутри цели (луч изнутри детали её не видит)
		if tryRay(grip.Position, tip) then
			return true
		end
		for i = 1, #points do
			if tryRay(prev[i], points[i]) then
				return true
			end
		end
	end

	-- 4. Удар в стену: оружие отскакивает
	if not a.hitSomething and alpha < 0.55 and a.kind == "Strike" then
		local half = math.ceil(#points / 2)
		for i = half, #points do
			local res = workspace:Raycast(prev[i], points[i] - prev[i], worldParams)
			local hitPart = res and res.Instance
			local inCharacter = hitPart and hitPart:FindFirstAncestorWhichIsA("Model")
			if inCharacter and inCharacter:FindFirstChildOfClass("Humanoid") then
				continue
			end
			if
				res
				and hitPart
				and hitPart:IsA("BasePart")
				and hitPart.CanCollide
				and math.abs(res.Normal.Y) < 0.55
				and not hitPart:GetAttribute("NoBounce")
			then
				a.comboQueued = nil
				Combatant.setPhase(a, "Stun", CombatConfig.WallBounceStun, n)
				a.noAttackUntil = n + CombatConfig.WallBounceStun
				fx("Bounce", { pos = res.Position, material = res.Material.Name })
				return true
			end
		end
	end
	return false
end

local function resolveKick(c: Combatant, all: { Combatant }, n: number)
	c.kickResolved = true
	local look = Combatant.look(c) * Vector3.new(1, 0, 1)
	local best: Combatant? = nil
	local bestDist = math.huge
	for _, d in all do
		if d ~= c and not d.dead and hostile(c, d) then
			local v = (d.root.Position - c.root.Position)
			local flat = v * Vector3.new(1, 0, 1)
			if flat.Magnitude < CombatConfig.KickRange and math.abs(v.Y) < 3 and angleBetween(look, flat) < CombatConfig.KickAngle then
				if flat.Magnitude < bestDist then
					best = d
					bestDist = flat.Magnitude
				end
			end
		end
	end
	if not best then
		spend(c, CombatConfig.KickMissCost)
		fx("KickMiss", { model = c.model })
		return
	end
	local d = best
	gain(c, CombatConfig.KickStaminaGain)
	spend(d, CombatConfig.KickStaminaDrain)
	interrupt(d, CombatConfig.KickStun, n)
	d.noParryUntil = n + CombatConfig.KickStun * 0.55
	local dir = ((d.root.Position - c.root.Position) * Vector3.new(1, 0, 1))
	dir = if dir.Magnitude > 0 then dir.Unit else look.Unit
	fx("Kick", { pos = d.root.Position, attacker = c.model, target = d.model, push = dir * CombatConfig.KickPush })
	if d.isBot then
		d.root.AssemblyLinearVelocity += dir * CombatConfig.KickPush
	end
	CombatService.Hit:fire(d, c, CombatConfig.KickDamage, "Kick", "Пинок")
	CombatService.applyDamage(d, CombatConfig.KickDamage, c, "Torso", false)
end

-- ===== Переходы фаз =====

local function transition(c: Combatant, at: number, all: { Combatant })
	local phase = c.phase
	if phase == "Windup" then
		local atk = Combatant.attackDef(c)
		c.prevTracers = nil
		Combatant.setPhase(c, "Release", atk.release / 1000, at)
		if c.isBot then
			-- рывок вперёд на ходу (у игроков делает клиент)
			local move = c.humanoid.MoveDirection
			if move.Magnitude > 0.1 and move:Dot(c.root.CFrame.LookVector) > 0.5 then
				c.root.AssemblyLinearVelocity += c.root.CFrame.LookVector * CombatConfig.LungeSpeed
			end
		end
	elseif phase == "Release" then
		endRelease(c, at)
	elseif phase == "Parry" then
		if c.parrySuccess then
			Combatant.setPhase(c, "Idle", 0, at)
		else
			Combatant.setPhase(c, "ParryRecovery", CombatConfig.ParryRecoveryMiss, at)
		end
	elseif phase == "Kick" then
		if not c.kickResolved then
			resolveKick(c, all, at)
		end
		Combatant.setPhase(c, "Idle", 0, at)
	elseif phase == "Recovery" or phase == "Stun" or phase == "Feint" or phase == "ParryRecovery" then
		Combatant.setPhase(c, "Idle", 0, at)
	end
	-- буфер нажатия: удар, нажатый чуть раньше конца фазы
	if c.phase == "Idle" and c.queued then
		local q = c.queued
		c.queued = nil
		if now() - q.at < 0.3 and now() >= c.noAttackUntil then
			startAttack(c, q.kind, q.angle, q.seq, at, false, false)
		end
	end
end

-- ===== Главный цикл =====

local list: { Combatant } = {}
local bodies: { Instance } = {}
local worldIgnore: { Instance } = {}
local worldScratch: { Instance } = {}

local function stepAim(c: Combatant, dt: number)
	if c.phase == "Release" then
		local atk = Combatant.attackDef(c)
		local maxX = math.rad(atk.turnCapX) * dt
		local maxY = math.rad(atk.turnCapY) * dt
		local dy = (c.targetYaw - c.yaw + math.pi) % (2 * math.pi) - math.pi
		c.yaw += math.clamp(dy, -maxX, maxX)
		c.pitch += math.clamp(c.targetPitch - c.pitch, -maxY, maxY)
	else
		c.yaw = c.targetYaw
		c.pitch = c.targetPitch
	end
end

local function regen(c: Combatant, dt: number, n: number)
	if n - c.lastStaminaUse > CombatConfig.StaminaRegenDelay and c.stamina < CombatConfig.MaxStamina then
		local speed = (c.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		if speed < Movement.Walk * 1.15 then
			Combatant.setStamina(c, c.stamina + CombatConfig.StaminaRegenRate * dt)
		end
	end
	local h = c.humanoid
	if n - c.lastDamage > CombatConfig.HealthRegenDelay and h.Health < h.MaxHealth and h.Health > 0 then
		h.Health = math.min(h.MaxHealth, h.Health + CombatConfig.HealthRegenRate * dt)
	end
end

local function update(dt: number)
	local n = now()
	table.clear(list)
	table.clear(bodies)
	for _, c in Combatant.all() do
		if c.model.Parent and not c.dead then
			table.insert(list, c)
			table.insert(bodies, c.model)
		end
	end
	table.move(worldIgnore, 1, #worldIgnore, #bodies + 1, worldScratch)
	table.move(bodies, 1, #bodies, 1, worldScratch)
	worldParams.FilterDescendantsInstances = worldScratch
	table.clear(worldScratch)
	for _, c in list do
		stepAim(c, dt)
		if c.phase == "Release" then
			local endT = c.t0 + c.dur
			local t = math.min(n, endT)
			local stopped = sweep(c, t, list, bodies, n)
			if not stopped and c.phase == "Release" and c.hitSomething and c.weapon.stopOnHit then
				endRelease(c, n)
			end
		end
		if c.phase == "Kick" and not c.kickResolved and n >= c.t0 + CombatConfig.KickWindup then
			resolveKick(c, list, n)
		end
		-- переходы (несколько за кадр, если кадр длинный)
		local guard = 0
		while c.phase ~= "Idle" and c.phase ~= "Dead" and n >= c.t0 + c.dur and guard < 4 do
			guard += 1
			transition(c, c.t0 + c.dur, list)
		end
		if c.parryQueuedAt > 0 and (c.phase == "Idle" or c.phase == "Feint" or (c.phase == "Stun" and n >= c.noParryUntil)) then
			local at = c.parryQueuedAt
			c.parryQueuedAt = 0
			if n - at < CombatConfig.ParryBuffer then
				CombatService.parry(c, nil)
			end
		end
		if c.phase == "Idle" and c.queued and n >= c.noAttackUntil then
			local q = c.queued
			c.queued = nil
			if n - q.at < 0.3 then
				startAttack(c, q.kind, q.angle, q.seq, n, false, false)
			end
		end
		regen(c, dt, n)
	end
end

-- ===== Сеть =====

local intentBudget: { [Player]: { tokens: number, last: number } } = {}

local function allow(player: Player): boolean
	local n = os.clock()
	local b = intentBudget[player]
	if not b then
		b = { tokens = 20, last = n }
		intentBudget[player] = b
	end
	b.tokens = math.min(20, b.tokens + (n - b.last) * 20)
	b.last = n
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

local function onIntent(player: Player, action: any, a1: any, a2: any, a3: any, a4: any)
	if type(action) ~= "string" or not allow(player) then
		return
	end
	local c = Combatant.forPlayer(player)
	if not c then
		return
	end
	if action == "Attack" then
		local kind: Swing.Kind = if a1 == "Stab" then "Stab" else "Strike"
		local angle = sanitizeAngle(a2) or 60
		local seq = if type(a3) == "number" then a3 else 0
		CombatService.attack(c, kind, angle, seq, a4)
	elseif action == "Feint" then
		CombatService.feint(c)
	elseif action == "Parry" then
		CombatService.parry(c, a1)
	elseif action == "Kick" then
		CombatService.kick(c, if type(a1) == "number" then a1 else 0, a2)
	elseif action == "Jump" then
		if c.stamina >= CombatConfig.JumpStamina then
			spend(c, CombatConfig.JumpStamina)
		end
	elseif action == "Crouch" then
		c.model:SetAttribute(State.Attr.Crouch, a1 == true)
	end
end

local lastPitchSent: { [Combatant]: number } = {}

local function onAim(player: Player, yaw: any, pitch: any)
	if type(yaw) ~= "number" or type(pitch) ~= "number" or yaw ~= yaw or pitch ~= pitch then
		return
	end
	local c = Combatant.forPlayer(player)
	if not c then
		return
	end
	c.targetYaw = yaw
	c.targetPitch = math.clamp(pitch, -math.rad(85), math.rad(85))
	local last = lastPitchSent[c] or -1
	if math.abs(last - c.targetPitch) > 0.02 then
		lastPitchSent[c] = c.targetPitch
		c.model:SetAttribute(State.Attr.Pitch, math.floor(c.targetPitch * 1000) / 1000)
	end
end

function CombatService.register(c: Combatant)
	table.insert(
		c.connections,
		c.humanoid.Died:Connect(function()
			if not c.dead then
				local killer = if c.lastAttacker and now() - c.lastAttackerAt < 10 then c.lastAttacker else nil
				CombatService.kill(c, killer, nil, nil, false)
			end
		end)
	)
end

function CombatService.start()
	Net.event("Intent").OnServerEvent:Connect(onIntent)
	Net.unreliable("Aim").OnServerEvent:Connect(onAim)
	Players.PlayerRemoving:Connect(function(p)
		intentBudget[p] = nil
	end)
	RunService.Heartbeat:Connect(update)
end

-- Исключить из проверки стен (эффекты, выпавшее оружие и т.п.)
function CombatService.ignoreForWalls(inst: Instance)
	table.insert(worldIgnore, inst)
end

CombatService.Weapons = Weapons

return CombatService
