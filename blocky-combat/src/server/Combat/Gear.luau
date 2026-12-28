--!strict
-- Снаряжение сверх основного оружия:
--   слот 2 (дальнее): лук (натяжение), арбалет (перезарядка);
--   слот 3 (сап): метательные ножи, аптечка; щит и камень-оберег работают сами (пассивно);
--   заклинания посохов (ПКМ в слоте 1).
-- Здесь же правила, кто чем блокирует снаряды:
--   стрелы и ножи блокирует только щит; магию только Рунный щит и Камень-оберег (оружие нет).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.Combat)
local ResourcesConfig = require(Shared.Config.Resources)
local GearConfig = require(Shared.Config.Gear)
local Spells = require(Shared.Config.Spells)
local Attr = require(Shared.Combat.Attr)
local Types = require(Shared.Combat.Types)
local WeaponStats = require(Shared.Combat.WeaponStats)

local CombatService = require(script.Parent.CombatService)
local Projectiles = require(script.Parent.Projectiles)

type Combatant = CombatService.Combatant
type GearDef = GearConfig.GearDef

local Gear = {}

local I = CombatService.internal

local SHOT_RECOVERY = 0.35 -- после выстрела, броска или каста

local function sync(c: Combatant)
	local m = c.model
	m:SetAttribute(Attr.Slot, c.slot)
	m:SetAttribute(Attr.Ranged, if c.ranged then c.ranged.id else "")
	m:SetAttribute(Attr.Sap, if c.sap then c.sap.id else "")
	m:SetAttribute(Attr.Ammo, c.ammo)
	m:SetAttribute(Attr.Loaded, c.loaded)
	m:SetAttribute(Attr.SapCount, c.sapCount)
	m:SetAttribute(Attr.Reflect, c.reflect)
	m:SetAttribute(Attr.SpellReadyAt, c.spellReadyAt)
end

-- Выдать снаряжение и полный запас (при появлении и при смене набора).
function Gear.setLoadout(c: Combatant, rangedId: string?, sapId: string?)
	local ranged = if rangedId then GearConfig[rangedId] else nil
	local sap = if sapId then GearConfig[sapId] else nil
	c.ranged = if ranged and ranged.category == "Ranged" then ranged else nil
	c.sap = if sap and sap.category == "Sap" then sap else nil
	c.slot = 1
	local r = c.ranged
	if r and r.kind == "Crossbow" then
		c.loaded = true
		c.ammo = (r.ammo or 0) - 1
	else
		c.loaded = false
		c.ammo = if r then r.ammo or 0 else 0
	end
	local s = c.sap
	c.sapCount = if not s then 0 elseif s.kind == "Knives" then s.ammo or 0 elseif s.kind == "Charm" then s.charges or 0 elseif s.kind == "Medkit" then 1 else 0
	c.reflect = if s and s.reflectCharges then s.reflectCharges else 0
	sync(c)
end

local function hasActiveSap(c: Combatant): boolean
	local s = c.sap
	return s ~= nil and (s.kind == "Knives" or s.kind == "Medkit")
end

function Gear.selectSlot(c: Combatant, slot: number): boolean
	if c.state ~= "Idle" or c.slot == slot then
		return false
	end
	if slot == 2 and not c.ranged then
		return false
	end
	if slot == 3 and not hasActiveSap(c) then
		return false
	end
	if slot ~= 1 and slot ~= 2 and slot ~= 3 then
		return false
	end
	c.slot = slot
	sync(c)
	return true
end

-- Откуда и куда летит снаряд: от груди по взгляду (наклон учитывается целиком).
local function launch(c: Combatant): (Vector3, Vector3)
	local aim = I.aimFrame(c, "Center")
	local origin = aim.Position + aim.LookVector * 1.5 - Vector3.new(0, 0.2, 0)
	return origin, aim.LookVector
end

local function fireGear(c: Combatant, kind: string, def: GearDef, damage: number)
	local origin, dir = launch(c)
	Projectiles.spawn(c.model, kind, origin, dir * (def.speed or 150), {
		damage = damage,
		gravity = def.gravity,
		radius = 0.25,
		range = 250,
		color = def.color,
	})
end

------------------------------------------------------------------------
-- ЛКМ в слотах 2 и 3
------------------------------------------------------------------------

local function useRanged(c: Combatant): boolean
	local r = c.ranged
	if not r or c.state ~= "Idle" then
		return false
	end
	if r.kind == "Bow" then
		if c.ammo <= 0 then
			I.fxTo(c, { k = "Denied", r = "Ammo" })
			return false
		end
		I.setState(c, "Draw", 0)
		return true
	elseif r.kind == "Crossbow" then
		if c.loaded then
			c.loaded = false
			fireGear(c, "Bolt", r, r.damage or 55)
			sync(c)
			I.enterRecovery(c, "Shot")
			return true
		end
		if c.ammo <= 0 then
			I.fxTo(c, { k = "Denied", r = "Ammo" })
			return false
		end
		local cost = r.reloadStamina or 0
		if c.stamina < cost then
			I.fxTo(c, { k = "Denied", r = "Stamina" })
			return false
		end
		I.spendStamina(c, cost)
		I.setState(c, "Reload", r.reloadTime or 2.5)
		return true
	end
	return false
end

local function useSap(c: Combatant): boolean
	local s = c.sap
	if not s or c.state ~= "Idle" or c.sapCount <= 0 then
		return false
	end
	if s.kind == "Knives" then
		c.sapCount -= 1
		fireGear(c, "Knife", s, s.damage or 20)
		sync(c)
		I.setState(c, "Recovery", SHOT_RECOVERY, "Shot")
		return true
	elseif s.kind == "Medkit" then
		-- аптечка тратится сразу (1 раз за жизнь), лечит постепенно; урон прерывает лечение
		c.sapCount = 0
		sync(c)
		I.setState(c, "Cast", s.castTime or 2, "Medkit")
		return true
	end
	return false
end

CombatService.useSlot = function(c: Combatant): boolean
	if c.slot == 2 then
		return useRanged(c)
	elseif c.slot == 3 then
		return useSap(c)
	end
	return false
end

-- Отпустил ЛКМ: выстрел из лука с силой по натяжению.
function Gear.release(c: Combatant): boolean
	local r = c.ranged
	if c.state ~= "Draw" or not r then
		return false
	end
	local fraction = math.clamp((I.now() - c.stateStart) / (r.drawTime or 1), 0, 1)
	if fraction < (r.minDrawFraction or 0) then
		I.setState(c, "Idle", 0, "Cancel")
		return false
	end
	c.ammo -= 1
	fireGear(c, "Arrow", r, (r.damage or 30) * fraction)
	sync(c)
	I.setState(c, "Recovery", SHOT_RECOVERY, "Shot")
	return true
end

-- ПКМ с посохом: заклинание.
function Gear.cast(c: Combatant): boolean
	local spellId = c.def.spell
	local spell = if spellId then Spells[spellId] else nil
	if not spell or c.slot ~= 1 or c.state ~= "Idle" then
		return false
	end
	local t = I.now()
	if t < c.spellReadyAt then
		return false
	end
	if c.mana < spell.mana then
		I.fxTo(c, { k = "Denied", r = "Mana" })
		return false
	end
	c.mana -= spell.mana
	I.writeMana(c, true)
	c.spellReadyAt = t + spell.cooldown
	local origin, dir = launch(c)
	Projectiles.spawn(c.model, "Spell", origin, dir * spell.speed, {
		damage = spell.damage,
		radius = spell.radius,
		range = spell.range,
		spell = spell.id,
		splashDamage = spell.splashDamage,
		splashRadius = spell.splashRadius,
		color = spell.color,
	})
	sync(c)
	I.setState(c, "Recovery", SHOT_RECOVERY, "Cast")
	return true
end

-- R: способность легендарного оружия (волна душ). Заряжает оружие, волна выходит со следующим ударом.
function Gear.ability(c: Combatant): boolean
	local abilityId = c.def.ability
	local ability = if abilityId then Spells[abilityId] else nil
	if not ability or c.charged or c.slot ~= 1 or c.state == "Dead" then
		return false
	end
	if c.lifeKills < (ability.killsRequired or 0) then
		I.fxTo(c, { k = "Denied", r = "Kills", a = ability.killsRequired })
		return false
	end
	if c.mana < ability.mana then
		I.fxTo(c, { k = "Denied", r = "Mana" })
		return false
	end
	c.mana -= ability.mana
	I.writeMana(c, true)
	c.charged = true
	c.model:SetAttribute(Attr.Charged, true)
	I.fx({ k = "Charged", m = c.model, p = c.root.Position })
	return true
end

------------------------------------------------------------------------
-- Попадания снарядов
------------------------------------------------------------------------

-- Снаряд летит в лицо цели? (щит держат перед собой)
local function facing(target: Combatant, velocity: Vector3): boolean
	local look = target.root.CFrame.LookVector
	local incoming = -Vector3.new(velocity.X, 0, velocity.Z)
	if incoming.Magnitude < 1e-3 then
		return true
	end
	local flat = Vector3.new(look.X, 0, look.Z)
	return flat.Unit:Dot(incoming.Unit) >= math.cos(math.rad(CombatConfig.BlockHalfAngle))
end

local function flinch(target: Combatant, position: Vector3)
	local attack = target.attack
	if target.state == "Windup" and attack then
		local fraction = (I.now() - attack.start) / attack.windup
		if WeaponStats.hasHyperArmor(target.def, fraction) then
			I.fx({ k = "HyperArmor", m = target.model, p = position })
		else
			I.stagger(target, CombatConfig.FlinchStagger, "Flinch")
			I.fx({ k = "Flinch", m = target.model, p = position })
		end
	end
end

-- Блок щитом: тратит стамину, при нуле пробитие (урон проходит). Возвращает true, если урон остановлен.
local function shieldBlock(target: Combatant, shield: GearDef, extra: number, position: Vector3, by: Model): boolean
	local drain = CombatConfig.BlockCost[shield.blockCost or "Small"] + extra
	if target.stamina - drain <= 0 then
		I.spendStamina(target, target.stamina)
		I.leaveBlock(target)
		target.attack = nil
		I.setState(target, "Stun", CombatConfig.GuardBreakStun, "GuardBreak")
		I.fx({ k = "GuardBreak", m = target.model, by = by, p = position })
		return not CombatConfig.GuardBreakDamagePasses
	end
	I.spendStamina(target, drain)
	I.fx({ k = "Block", m = target.model, by = by, p = position, a = drain })
	return true
end

-- Камень-оберег поглощает магическое попадание. true = поглотил.
local function charmAbsorb(target: Combatant, position: Vector3): boolean
	local s = target.sap
	if s and s.kind == "Charm" and target.sapCount > 0 then
		target.sapCount -= 1
		sync(target)
		I.fx({ k = "Absorb", m = target.model, p = position, a = target.sapCount })
		return true
	end
	return false
end

local function reflect(target: Combatant, p: Projectiles.Projectile, position: Vector3)
	local spell = if p.spell then Spells[p.spell] else nil
	local owner = CombatService.get(p.owner)
	if not spell or not owner then
		return
	end
	target.reflect -= 1
	target.perfectHit = true
	sync(target)
	local dir = (owner.root.Position - position).Unit
	Projectiles.spawn(target.model, "Spell", position + dir * 2, dir * spell.speed, {
		damage = spell.damage,
		radius = spell.radius,
		range = spell.range,
		spell = spell.id,
		splashDamage = spell.splashDamage,
		splashRadius = spell.splashRadius,
		color = spell.color,
	})
	I.fx({ k = "Reflect", m = target.model, p = position })
end

Projectiles.onHit = function(p: Projectiles.Projectile, targetModel: Model, zone: Types.Zone, position: Vector3)
	local target = CombatService.get(targetModel)
	local owner = CombatService.get(p.owner)
	if not target or target.state == "Dead" then
		return
	end
	if owner and not CombatService.canHurt(owner, target) then
		return
	end
	local magic = p.kind == "Spell"
	local blocking = target.state == "Block" and facing(target, p.velocity)
	local shield = CombatService.activeShield(target)

	if magic then
		if charmAbsorb(target, position) then
			return
		end
		if shield and shield.blocksMagic and blocking then
			if I.now() <= target.perfectUntil and target.reflect > 0 then
				reflect(target, p, position)
				return
			end
			if shieldBlock(target, shield, 0, position, p.owner) then
				return
			end
		end
	elseif shield and blocking then
		if shieldBlock(target, shield, CombatConfig.Pressure.Small, position, p.owner) then
			return
		end
	end

	local multiplier = if magic then 1 else (CombatConfig.ZoneMultiplier[zone] or 1)
	CombatService.applyDamage(target, owner, {
		amount = p.damage * multiplier,
		type = if magic then "Magic" else "Physical",
		zone = zone,
		source = p.kind,
		position = position,
	})
	flinch(target, position)
end

-- Волна душ: конус вперёд, магический урон. Блокируют только Рунный щит и Камень-оберег.
CombatService.onChargedRelease = function(c: Combatant, attack)
	local abilityId = c.def.ability
	local wave = if abilityId then Spells[abilityId] else nil
	if not wave then
		return
	end
	local aim = I.aimFrame(c, attack.dir)
	local origin = c.root.Position
	local look = Vector3.new(aim.LookVector.X, 0, aim.LookVector.Z).Unit
	I.fx({ k = "SoulWave", m = c.model, p = origin, d = look, r = wave.range })
	for _, target in CombatService.all() do
		if target ~= c and target.state ~= "Dead" and CombatService.canHurt(c, target) then
			local offset = target.root.Position - origin
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local distance = flat.Magnitude
			local inCone = distance > 0.1 and look:Dot(flat.Unit) >= math.cos(math.rad(wave.halfAngle or 35))
			if distance <= wave.range and inCone and math.abs(offset.Y) < 6 then
				local position = target.root.Position
				if not charmAbsorb(target, position) then
					local shield = CombatService.activeShield(target)
					local blocking = target.state == "Block" and facing(target, flat)
					if not (shield and shield.blocksMagic and blocking and shieldBlock(target, shield, 0, position, c.model)) then
						CombatService.applyDamage(target, c, {
							amount = wave.damage,
							type = "Magic",
							zone = "Body",
							source = "SoulWave",
							position = position,
						})
						flinch(target, position)
					end
				end
			end
		end
	end
end

-- Огненный шар: урон по области всем рядом, кроме прямой цели и самого мага.
Projectiles.onImpact = function(p: Projectiles.Projectile, position: Vector3, direct: Model?)
	local radius = p.splashRadius
	local damage = p.splashDamage
	if not radius or not damage then
		return
	end
	I.fx({ k = "Explosion", p = position, r = radius })
	local owner = CombatService.get(p.owner)
	for model, target in CombatService.all() do
		if model ~= direct and model ~= p.owner and target.state ~= "Dead" then
			if (target.root.Position - position).Magnitude <= radius and (not owner or CombatService.canHurt(owner, target)) then
				if not charmAbsorb(target, position) then
					CombatService.applyDamage(target, owner, {
						amount = damage,
						type = "Magic",
						zone = "Body",
						source = "Splash",
						position = target.root.Position,
					})
				end
			end
		end
	end
end

------------------------------------------------------------------------
-- Каждый кадр: натяжение лука, перезарядка, лечение
------------------------------------------------------------------------

local function step(c: Combatant, dt: number, t: number)
	local state = c.state
	if state == "Draw" then
		local r = c.ranged
		local cost = if r then r.drawStaminaPerSecond or 0 else 0
		c.stamina = math.max(0, c.stamina - cost * dt)
		c.lastStaminaSpend = t
		if c.stamina <= 0 then
			Gear.release(c) -- нет сил держать: стреляем как есть
		end
	elseif state == "Reload" then
		if t >= c.stateEnd then
			c.ammo -= 1
			c.loaded = true
			sync(c)
			I.setState(c, "Idle", 0, "Reloaded")
		end
	elseif state == "Cast" then
		local s = c.sap
		local heal = if s then s.heal or 0 else 0
		local time = if s then s.castTime or 2 else 2
		local humanoid = c.humanoid
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + heal / time * dt)
		if t >= c.stateEnd then
			I.setState(c, "Idle", 0, "Healed")
		end
	end
end

------------------------------------------------------------------------
-- Камень-оберег выпадает при смерти
------------------------------------------------------------------------

local function dropCharm(victim: Combatant)
	local s = victim.sap
	if not s or s.kind ~= "Charm" then
		return
	end
	local stone = Instance.new("Part")
	stone.Name = "CharmStonePickup"
	stone.Shape = Enum.PartType.Ball
	stone.Size = Vector3.new(1.2, 1.2, 1.2)
	stone.Material = Enum.Material.Neon
	stone.Color = s.color
	stone.Anchored = true
	stone.CanCollide = false
	stone.CanQuery = false
	stone.CFrame = CFrame.new(victim.root.Position - Vector3.new(0, 1.5, 0))
	stone.Parent = Workspace
	local taken = false
	stone.Touched:Connect(function(hit)
		if taken then
			return
		end
		local model = hit:FindFirstAncestorOfClass("Model")
		local c = if model then CombatService.get(model) else nil
		local charm = if c then c.sap else nil
		if c and c.state ~= "Dead" and charm and charm.kind == "Charm" then
			taken = true
			c.sapCount = charm.charges or 5
			sync(c)
			I.fx({ k = "Absorb", m = c.model, p = stone.Position, a = c.sapCount })
			stone:Destroy()
		end
	end)
	task.delay(30, function()
		if stone.Parent then
			stone:Destroy()
		end
	end)
end

function Gear.start()
	CombatService.onStep(step)
	CombatService.onDeath(function(victim)
		dropCharm(victim)
	end)
	Projectiles.start()
	-- мана восстанавливается в CombatService (Config/Resources), здесь проверка, что она включена
	if not ResourcesConfig.Mana.Enabled then
		warn("[Gear] Мана выключена в Config/Resources, заклинания не сработают")
	end
end

return Gear
