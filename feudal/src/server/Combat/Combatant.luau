--!strict
-- Боец на сервере: игрок или бот. Всё состояние боя живёт здесь, наружу уходит через атрибуты (Shared/Combat/State).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Armor = require(Shared.Config.Armor)
local CombatConfig = require(Shared.Config.Combat)
local State = require(Shared.Combat.State)
local Swing = require(Shared.Combat.Swing)
local Weapons = require(Shared.Config.Weapons)

export type Combatant = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	player: Player?,
	isBot: boolean,
	team: string,
	weapon: Weapons.WeaponDef,
	primary: string, -- что вернуть после подбора/респауна
	armor: Armor.Tiers,
	stamina: number,

	phase: State.Phase,
	t0: number,
	dur: number,
	kind: Swing.Kind,
	angle: number,
	seq: number,
	combo: boolean,
	riposte: boolean,
	incoming: number?,
	windupStart: number, -- когда начался замах текущей атаки (для чамбера)

	queued: { kind: Swing.Kind, angle: number, seq: number, at: number }?,
	comboQueued: { kind: Swing.Kind, angle: number, seq: number }?,
	hitTargets: { [any]: boolean },
	hitSomething: boolean,
	prevTracers: { Vector3 }?,
	kickResolved: boolean,

	parryT0: number,
	parrySuccess: boolean,
	lastParrySuccess: number,
	parryPress: number, -- номер нажатия парирования (для parry-into-parry)
	parryQueuedAt: number, -- ПКМ нажата, когда парировать было нельзя (буфер)
	lastSuccessPress: number,
	riposteUntil: number,
	activeParryUntil: number, -- парирование продолжает действовать во время рипоста
	noAttackUntil: number,
	noParryUntil: number,

	lastStaminaUse: number,
	lastDamage: number,
	lastAttacker: any,
	lastAttackerAt: number,

	yaw: number,
	pitch: number,
	targetYaw: number,
	targetPitch: number,

	dead: boolean,
	connections: { RBXScriptConnection },
	ai: any, -- состояние бота
}

local Combatant = {}

local registry: { [Model]: Combatant } = {}

function Combatant.get(model: Instance?): Combatant?
	if not model then
		return nil
	end
	return registry[model :: Model]
end

function Combatant.all(): { [Model]: Combatant }
	return registry
end

function Combatant.forPlayer(player: Player): Combatant?
	local char = player.Character
	return if char then registry[char] else nil
end

-- Аксессуары и броня не должны ловить трассеры: бьём только по частям тела.
local function makeQueryable(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local inAccessory = d.Parent ~= nil and d.Parent:IsA("Accessory")
			d.CanQuery = State.zoneOf(d.Name) ~= nil and not inAccessory
		end
	end
end
Combatant.makeQueryable = makeQueryable

function Combatant.new(model: Model, opts: { player: Player?, team: string, weapon: string, armor: Armor.Tiers }): Combatant
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local def = Weapons[opts.weapon] or Weapons.Fists
	local now = workspace:GetServerTimeNow()
	local look = root.CFrame.LookVector
	local c: Combatant = {
		model = model,
		humanoid = humanoid,
		root = root,
		player = opts.player,
		isBot = opts.player == nil,
		team = opts.team,
		weapon = def,
		primary = def.id,
		armor = opts.armor,
		stamina = CombatConfig.MaxStamina,

		phase = "Idle",
		t0 = now,
		dur = 0,
		kind = "Strike",
		angle = 60,
		seq = 0,
		combo = false,
		riposte = false,
		incoming = nil,
		windupStart = 0,

		queued = nil,
		comboQueued = nil,
		hitTargets = {},
		hitSomething = false,
		prevTracers = nil,
		kickResolved = false,

		parryT0 = -1,
		parrySuccess = false,
		lastParrySuccess = -10,
		parryPress = 0,
		parryQueuedAt = 0,
		lastSuccessPress = -1,
		riposteUntil = 0,
		activeParryUntil = 0,
		noAttackUntil = 0,
		noParryUntil = 0,

		lastStaminaUse = 0,
		lastDamage = 0,
		lastAttacker = nil,
		lastAttackerAt = 0,

		yaw = Swing.yawOf(look),
		pitch = 0,
		targetYaw = Swing.yawOf(look),
		targetPitch = 0,

		dead = false,
		connections = {},
		ai = nil,
	}
	humanoid.MaxHealth = CombatConfig.MaxHealth
	humanoid.Health = CombatConfig.MaxHealth
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false

	model:SetAttribute(State.Attr.Weapon, def.id)
	model:SetAttribute(State.Attr.Stamina, c.stamina)
	model:SetAttribute(State.Attr.ArmorHead, opts.armor.Head)
	model:SetAttribute(State.Attr.ArmorTorso, opts.armor.Torso)
	model:SetAttribute(State.Attr.ArmorLegs, opts.armor.Legs)
	model:SetAttribute(State.Attr.Team, opts.team)
	model:SetAttribute(State.Attr.Name, if opts.player then opts.player.DisplayName else model.Name)
	model:SetAttribute(State.Attr.Pitch, 0)
	makeQueryable(model)
	Combatant.publish(c)
	registry[model] = c
	CollectionService:AddTag(model, State.Tag)
	return c
end

function Combatant.remove(c: Combatant)
	registry[c.model] = nil
	for _, conn in c.connections do
		conn:Disconnect()
	end
	table.clear(c.connections)
end

-- Записать состояние в атрибуты.
function Combatant.publish(c: Combatant)
	State.write(c.model, {
		phase = c.phase,
		kind = c.kind,
		angle = c.angle,
		t0 = c.t0,
		dur = c.dur,
		seq = c.seq,
		combo = c.combo,
		riposte = c.riposte,
		weapon = c.weapon.id,
		pitch = c.pitch,
		incoming = c.incoming,
	})
end

function Combatant.setPhase(c: Combatant, phase: State.Phase, dur: number, t0: number?)
	c.phase = phase
	c.t0 = t0 or workspace:GetServerTimeNow()
	c.dur = dur
	if phase ~= "Parry" then
		c.incoming = nil
	end
	Combatant.publish(c)
end

function Combatant.setStamina(c: Combatant, value: number)
	local v = math.clamp(value, 0, CombatConfig.MaxStamina)
	if v < c.stamina then
		c.lastStaminaUse = workspace:GetServerTimeNow()
	end
	c.stamina = v
	c.model:SetAttribute(State.Attr.Stamina, math.floor(v * 10 + 0.5) / 10)
end

function Combatant.setWeapon(c: Combatant, id: string)
	local def = Weapons[id] or Weapons.Fists
	c.weapon = def
	c.model:SetAttribute(State.Attr.Weapon, def.id)
end

function Combatant.attackDef(c: Combatant): Weapons.Attack
	return if c.kind == "Stab" then c.weapon.stab else c.weapon.strike
end

-- Мировые позиции для проверок.
function Combatant.eye(c: Combatant): Vector3
	return c.root.Position + Vector3.new(0, Swing.EyeHeight, 0)
end

function Combatant.chest(c: Combatant): Vector3
	return c.root.Position + Vector3.new(0, Swing.AimHeight - 0.2, 0)
end

function Combatant.look(c: Combatant): Vector3
	return (CFrame.Angles(0, c.yaw, 0) * CFrame.Angles(c.pitch, 0, 0)).LookVector
end

function Combatant.aimFrame(c: Combatant): CFrame
	return Swing.aimFrame(c.root.Position, c.yaw, c.pitch, c.kind)
end

return Combatant
