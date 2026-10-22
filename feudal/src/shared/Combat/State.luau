--!strict
-- Состояние бойца, которое видят все клиенты. Сервер пишет его атрибутами на модель персонажа,
-- клиенты читают и рисуют оружие и руки. Модель бойца помечена тегом "Combatant".

local Shared = script.Parent.Parent
local Swing = require(script.Parent.Swing)
local Weapons = require(Shared.Config.Weapons)

export type Phase =
	"Idle"
	| "Windup"
	| "Release"
	| "Recovery"
	| "Parry"
	| "ParryRecovery"
	| "Stun"
	| "Feint"
	| "Kick"
	| "Dead"

export type Snapshot = {
	phase: Phase,
	kind: Swing.Kind,
	angle: number,
	t0: number, -- серверное время начала фазы (workspace:GetServerTimeNow())
	dur: number, -- длительность фазы, с
	seq: number, -- номер действия (клиент сверяет предсказание)
	combo: boolean,
	riposte: boolean,
	weapon: string,
	pitch: number,
	incoming: number?, -- угол удара, который парируем (для позы)
}

local State = {}

State.Tag = "Combatant"

State.Attr = {
	Phase = "FPhase",
	Kind = "FKind",
	Angle = "FAngle",
	T0 = "FT0",
	Dur = "FDur",
	Seq = "FSeq",
	Combo = "FCombo",
	Riposte = "FRiposte",
	Weapon = "FWeapon",
	Pitch = "FPitch",
	Incoming = "FIncoming",
	Stamina = "FStamina",
	ArmorHead = "FArmorHead",
	ArmorTorso = "FArmorTorso",
	ArmorLegs = "FArmorLegs",
	Crouch = "FCrouch",
	Name = "FName",
	Team = "FTeam",
	Dummy = "FDummy", -- текст над манекеном в тестовой зоне
}

local A = State.Attr

function State.read(model: Instance): Snapshot
	local weapon = model:GetAttribute(A.Weapon)
	return {
		phase = (model:GetAttribute(A.Phase) or "Idle") :: any,
		kind = (model:GetAttribute(A.Kind) or "Strike") :: any,
		angle = (model:GetAttribute(A.Angle) or 60) :: number,
		t0 = (model:GetAttribute(A.T0) or 0) :: number,
		dur = (model:GetAttribute(A.Dur) or 0) :: number,
		seq = (model:GetAttribute(A.Seq) or 0) :: number,
		combo = model:GetAttribute(A.Combo) == true,
		riposte = model:GetAttribute(A.Riposte) == true,
		weapon = if type(weapon) == "string" and Weapons[weapon] then weapon else "Fists",
		pitch = (model:GetAttribute(A.Pitch) or 0) :: number,
		incoming = model:GetAttribute(A.Incoming) :: number?,
	}
end

function State.write(model: Instance, s: Snapshot)
	model:SetAttribute(A.Phase, s.phase)
	model:SetAttribute(A.Kind, s.kind)
	model:SetAttribute(A.Angle, s.angle)
	model:SetAttribute(A.T0, s.t0)
	model:SetAttribute(A.Dur, s.dur)
	model:SetAttribute(A.Seq, s.seq)
	model:SetAttribute(A.Combo, s.combo)
	model:SetAttribute(A.Riposte, s.riposte)
	model:SetAttribute(A.Incoming, s.incoming)
end

-- Какая зона тела у части персонажа.
local ZONE: { [string]: string } = {
	Head = "Head",
	UpperTorso = "Torso",
	LowerTorso = "Torso",
	Torso = "Torso",
	LeftUpperArm = "Torso",
	LeftLowerArm = "Torso",
	LeftHand = "Torso",
	RightUpperArm = "Torso",
	RightLowerArm = "Torso",
	RightHand = "Torso",
	["Left Arm"] = "Torso",
	["Right Arm"] = "Torso",
	LeftUpperLeg = "Legs",
	LeftLowerLeg = "Legs",
	LeftFoot = "Legs",
	RightUpperLeg = "Legs",
	RightLowerLeg = "Legs",
	RightFoot = "Legs",
	["Left Leg"] = "Legs",
	["Right Leg"] = "Legs",
}

function State.zoneOf(partName: string): string?
	return ZONE[partName]
end

return State
