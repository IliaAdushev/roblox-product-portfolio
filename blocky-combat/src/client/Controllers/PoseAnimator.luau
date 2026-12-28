--!strict
-- Превращает боевое состояние в позу оружия (в пространстве замаха) с плавными переходами.
-- Используется и для своего вида от первого лица, и для чужих персонажей.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SwingPath = require(ReplicatedStorage.Shared.Combat.SwingPath)
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)
local Types = require(ReplicatedStorage.Shared.Combat.Types)

type WeaponDef = WeaponStats.WeaponDef
type Direction = Types.Direction

-- Минимум полей, нужный для позы.
export type PoseInput = {
	state: Types.CombatState,
	reason: string,
	dir: Direction,
	t0: number,
	dur: number,
	seq: number,
}

export type Anim = {
	seq: number,
	state: string,
	dir: Direction,
	from: CFrame,
	blendStart: number,
	blendTime: number,
	current: CFrame,
	-- остановка удара в момент попадания (hit-stop): поза замирает, потом удар идёт дальше с задержкой
	freezeUntil: number,
	frozen: CFrame,
	shift: number,
}

local PoseAnimator = {}

function PoseAnimator.new(def: WeaponDef): Anim
	local idle = SwingPath.idlePose(def)
	return {
		seq = -1,
		state = "Idle",
		dir = "Right",
		from = idle,
		blendStart = 0,
		blendTime = 0,
		current = idle,
		freezeUntil = 0,
		frozen = idle,
		shift = 0,
	}
end

-- Стойка в покое: между "несёт на марше" (ready = 0) и боевой стойкой (ready = 1).
local function restPose(def: WeaponDef, ready: number): CFrame
	if ready >= 0.999 then
		return SwingPath.idlePose(def)
	end
	return SwingPath.carryPose(def):Lerp(SwingPath.idlePose(def), SwingPath.easeInOut(ready))
end

local KICK_BRACE = CFrame.new(0.3, 0.2, 0.45) * CFrame.Angles(math.rad(12), math.rad(-8), 0)

local function targetPose(def: WeaponDef, input: PoseInput, now: number, ready: number): CFrame
	local alpha = if input.dur > 0 then math.clamp((now - input.t0) / input.dur, 0, 1) else 0
	local state = input.state
	if state == "Windup" then
		return SwingPath.idlePose(def):Lerp(SwingPath.windupPose(def, input.dir), SwingPath.easeOut(alpha))
	elseif state == "Release" then
		return SwingPath.releasePose(def, input.dir, alpha)
	elseif state == "Recovery" then
		if input.reason == "Blocked" then
			return SwingPath.idlePose(def)
		elseif input.reason == "Kick" or input.reason == "KickMiss" then
			-- пинок: руки с оружием уходят назад и в сторону для равновесия
			return SwingPath.idlePose(def) * KICK_BRACE
		end
		return SwingPath.releasePose(def, input.dir, 1):Lerp(SwingPath.idlePose(def), SwingPath.easeInOut(alpha))
	elseif state == "Block" then
		return SwingPath.blockPose(def, input.dir)
	elseif state == "Stun" or state == "Dead" then
		return SwingPath.stunPose(def)
	end
	-- Idle и Stagger: лёгкое "дыхание"
	return CFrame.new(0, math.sin(now * 2) * 0.02, 0) * restPose(def, ready)
end

-- Толчок оружия в начале стаггера (отскок, парирование, прерывание).
local function kick(reason: string, dir: Direction): CFrame
	if reason == "Bounce" then
		return SwingPath.bounceOffset(dir)
	elseif reason == "Parry" or reason == "Chamber" then
		return CFrame.Angles(math.rad(25), 0, 0) * SwingPath.bounceOffset(dir)
	elseif reason == "Flinch" then
		return CFrame.new(0, 0, 0.35) * CFrame.Angles(math.rad(15), 0, 0)
	end
	return CFrame.identity
end

local function blendTimeFor(input: PoseInput, morph: boolean): number
	local state = input.state
	if morph then
		return 0.15
	elseif state == "Release" then
		return 0.03
	elseif state == "Windup" then
		return 0.1
	elseif state == "Recovery" then
		if input.reason == "Kick" or input.reason == "KickMiss" then
			return 0.14
		end
		return if input.reason == "Blocked" then math.max(input.dur * 0.9, 0.1) else 0.05
	elseif state == "Block" then
		return 0.1
	elseif state == "Stagger" then
		return math.max(input.dur * 0.9, 0.1)
	elseif state == "Stun" then
		return 0.2
	end
	return 0.18
end

-- Замереть на duration секунд (попадание, блок): удар чувствуется тяжёлым.
function PoseAnimator.hitStop(anim: Anim, duration: number)
	local clock = os.clock()
	if clock < anim.freezeUntil then
		return
	end
	anim.freezeUntil = clock + duration
	anim.frozen = anim.current
	anim.shift += duration
end

-- Только для проверки в Studio: атрибут BC_DevPose = "Windup:Right:0.5" на игроке или модели
-- замораживает позу в этом состоянии, направлении и доле времени (чтобы разглядеть руки и оружие).
function PoseAnimator.devOverride(holder: Instance, input: PoseInput, now: number)
	if not RunService:IsStudio() then
		return
	end
	local value = holder:GetAttribute("BC_DevPose")
	if type(value) ~= "string" then
		return
	end
	local state, dir, alpha = string.match(value, "^(%a+):(%a+):([%d%.]+)$")
	if not state or not dir or not Types.isDirection(dir) then
		return
	end
	input.state = state :: Types.CombatState
	input.dir = dir :: Direction
	input.reason = ""
	input.dur = 1
	input.t0 = now - (tonumber(alpha) or 0)
	input.seq = -12345
end

-- Возвращает позу оружия и где держит вторая рука (nil = одноручное, рука свободна).
-- ready: боевая готовность 0..1 (Readiness), вне боя оружие несут одной рукой.
function PoseAnimator.update(anim: Anim, def: WeaponDef, input: PoseInput, now: number, ready: number?): (CFrame, number?)
	local readiness = ready or 1
	local offHand = SwingPath.offHandY(def, if input.state == "Block" then input.dir else nil)
	if os.clock() < anim.freezeUntil then
		return anim.frozen, offHand
	end
	if input.seq ~= anim.seq or input.state ~= anim.state then
		anim.shift = 0
		local morph = input.state == "Windup" and anim.state == "Windup" and input.dir ~= anim.dir
		local from = anim.current
		if input.state == "Stagger" then
			-- направление удара, который отскочил/отпарирован, это прошлое направление
			from = kick(input.reason, anim.dir) * from
		end
		anim.from = from
		anim.blendStart = now
		anim.blendTime = blendTimeFor(input, morph)
		anim.seq = input.seq
		anim.state = input.state
		anim.dir = input.dir
	end

	-- после остановки удар идёт дальше с того же места (время сдвинуто на длину остановки)
	now -= anim.shift
	local target = targetPose(def, input, now, readiness)
	local blendAlpha = if anim.blendTime > 0 then math.clamp((now - anim.blendStart) / anim.blendTime, 0, 1) else 1
	local pose = if blendAlpha >= 1 then target else anim.from:Lerp(target, SwingPath.easeOut(blendAlpha))
	anim.current = pose

	local offY = offHand
	if input.state == "Idle" and readiness < 0.5 then
		offY = nil -- на марше вторая рука свободна
	end
	return pose, offY
end

return PoseAnimator
