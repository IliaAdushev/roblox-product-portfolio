--!strict
-- Читает боевое состояние персонажа из атрибутов (их пишет сервер).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attr = require(ReplicatedStorage.Shared.Combat.Attr)
local Types = require(ReplicatedStorage.Shared.Combat.Types)

export type Snapshot = {
	state: Types.CombatState,
	reason: string,
	dir: Types.Direction,
	t0: number,
	dur: number,
	seq: number,
	weapon: string,
	pitch: number,
	aimHeight: number,
	perfectUntil: number,
	perfectCooldownUntil: number,
	riposteUntil: number,
	stamina: number,
	maxStamina: number,
	mana: number,
	maxMana: number,
	sprinting: boolean,
	slot: number,
	ranged: string,
	sap: string,
	ammo: number,
	loaded: boolean,
	sapCount: number,
	reflect: number,
	spellReadyAt: number,
	lifeKills: number,
	charged: boolean,
}

local Snapshot = {}

local function num(model: Instance, name: string, default: number): number
	local v = model:GetAttribute(name)
	return if type(v) == "number" then v else default
end

local function str(model: Instance, name: string, default: string): string
	local v = model:GetAttribute(name)
	return if type(v) == "string" then v else default
end

function Snapshot.read(model: Instance): Snapshot
	local dir = str(model, Attr.Dir, "Right")
	return {
		state = str(model, Attr.State, "Idle") :: Types.CombatState,
		reason = str(model, Attr.Reason, ""),
		dir = (if Types.isDirection(dir) then dir else "Right") :: Types.Direction,
		t0 = num(model, Attr.T0, 0),
		dur = num(model, Attr.Dur, 0),
		seq = num(model, Attr.Seq, 0),
		weapon = str(model, Attr.Weapon, "Longsword"),
		pitch = num(model, Attr.Pitch, 0),
		aimHeight = num(model, Attr.AimHeight, 1.2),
		perfectUntil = num(model, Attr.PerfectUntil, 0),
		perfectCooldownUntil = num(model, Attr.PerfectCooldownUntil, 0),
		riposteUntil = num(model, Attr.RiposteUntil, 0),
		stamina = num(model, Attr.Stamina, 100),
		maxStamina = num(model, Attr.MaxStamina, 100),
		mana = num(model, Attr.Mana, 100),
		maxMana = num(model, Attr.MaxMana, 100),
		sprinting = model:GetAttribute(Attr.Sprinting) == true,
		slot = num(model, Attr.Slot, 1),
		ranged = str(model, Attr.Ranged, ""),
		sap = str(model, Attr.Sap, ""),
		ammo = num(model, Attr.Ammo, 0),
		loaded = model:GetAttribute(Attr.Loaded) == true,
		sapCount = num(model, Attr.SapCount, 0),
		reflect = num(model, Attr.Reflect, 0),
		spellReadyAt = num(model, Attr.SpellReadyAt, 0),
		lifeKills = num(model, Attr.LifeKills, 0),
		charged = model:GetAttribute(Attr.Charged) == true,
	}
end

return Snapshot
