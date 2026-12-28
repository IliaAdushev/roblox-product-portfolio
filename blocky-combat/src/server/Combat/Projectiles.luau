--!strict
-- Снаряды (стрелы, болты, ножи, заклинания) считает сервер.
-- Каждый кадр снаряд пролетает отрезок: луч по миру и "толстый" луч по хитбоксам, кто раньше, то и попадание.
-- Клиенты рисуют полёт сами по стартовой точке, скорости и гравитации (событие Proj), конец по ProjEnd.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Combat.Types)
local Net = require(ReplicatedStorage.Shared.Net)
local Hitboxes = require(script.Parent.Hitboxes)
local HitDetection = require(script.Parent.HitDetection)

export type Projectile = {
	id: number,
	owner: Model,
	kind: string, -- Arrow / Bolt / Knife / Spell
	spell: string?, -- id заклинания для Spell
	damage: number,
	splashDamage: number?,
	splashRadius: number?,
	position: Vector3,
	velocity: Vector3,
	gravity: number,
	radius: number,
	travelled: number,
	range: number,
}

-- Попадание в бойца: (снаряд, модель цели, зона, точка). Подставляет модуль Gear.
type HitHandler = (Projectile, Model, Types.Zone, Vector3) -> ()
-- Взрыв или удар о мир (для урона по области): (снаряд, точка, модель прямой цели или nil).
type ImpactHandler = (Projectile, Vector3, Model?) -> ()

local Projectiles = {}

Projectiles.onHit = function(_p: Projectile, _target: Model, _zone: Types.Zone, _position: Vector3) end :: HitHandler
Projectiles.onImpact = function(_p: Projectile, _position: Vector3, _direct: Model?) end :: ImpactHandler

local active: { Projectile } = {}
local nextId = 0
local fxRemote = Net.combatFx()

function Projectiles.spawn(
	owner: Model,
	kind: string,
	origin: Vector3,
	velocity: Vector3,
	options: {
		damage: number,
		gravity: number?,
		radius: number?,
		range: number?,
		spell: string?,
		splashDamage: number?,
		splashRadius: number?,
		color: Color3?,
	}
): Projectile
	nextId += 1
	local p: Projectile = {
		id = nextId,
		owner = owner,
		kind = kind,
		spell = options.spell,
		damage = options.damage,
		splashDamage = options.splashDamage,
		splashRadius = options.splashRadius,
		position = origin,
		velocity = velocity,
		gravity = options.gravity or 0,
		radius = options.radius or 0.2,
		travelled = 0,
		range = options.range or 200,
	}
	table.insert(active, p)
	fxRemote:FireAllClients({
		k = "Proj",
		id = p.id,
		kind = kind,
		spell = options.spell,
		p = origin,
		v = velocity,
		g = p.gravity,
		r = p.radius,
		c = options.color,
	})
	return p
end

local function finish(p: Projectile, position: Vector3)
	fxRemote:FireAllClients({ k = "ProjEnd", id = p.id, kind = p.kind, spell = p.spell, p = position })
end

-- Пролететь шаг. Возвращает true, если снаряд закончил полёт.
local function advance(p: Projectile, dt: number): boolean
	local velocity = p.velocity - Vector3.new(0, p.gravity * dt, 0)
	local delta = (p.velocity + velocity) * 0.5 * dt
	p.velocity = velocity
	local from = p.position
	local length = delta.Magnitude
	if length < 1e-4 then
		return false
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = Hitboxes.listExcept({ [p.owner] = true })
	local body = workspace:Spherecast(from, p.radius, delta, params)
	local world = HitDetection.worldBlocked(from, from + delta)

	local bodyDistance = if body then body.Distance else math.huge
	local worldDistance = if world then world.Distance else math.huge
	if body and bodyDistance <= worldDistance then
		local target, zone = Hitboxes.owner(body.Instance :: BasePart)
		local point = body.Position
		if target and zone then
			Projectiles.onHit(p, target, zone :: Types.Zone, point)
			Projectiles.onImpact(p, point, target)
		end
		finish(p, point)
		return true
	elseif world then
		Projectiles.onImpact(p, world.Position, nil)
		finish(p, world.Position)
		return true
	end

	p.position = from + delta
	p.travelled += length
	if p.travelled >= p.range then
		finish(p, p.position)
		return true
	end
	return false
end

-- Убрать снаряд без попадания (например, его отразили).
function Projectiles.remove(p: Projectile)
	local index = table.find(active, p)
	if index then
		table.remove(active, index)
		finish(p, p.position)
	end
end

function Projectiles.start()
	RunService.Heartbeat:Connect(function(dt)
		local i = 1
		while i <= #active do
			local p = active[i]
			-- длинные кадры режем на шаги, чтобы быстрые стрелы не пролетали сквозь цель
			local remaining = dt
			local done = false
			while remaining > 1e-4 and not done do
				local step = math.min(remaining, 1 / 60)
				remaining -= step
				done = advance(p, step)
			end
			if done then
				table.remove(active, i)
			else
				i += 1
			end
		end
	end)
end

return Projectiles
