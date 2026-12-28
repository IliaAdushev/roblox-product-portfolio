--!strict
-- Заклинания посохов. Урон магический: оружием не блокируется, только Рунным щитом и Камнем-оберегом.

export type SpellDef = {
	id: string,
	name: string,
	damage: number,
	splashDamage: number?, -- урон по области вокруг взрыва
	splashRadius: number?,
	mana: number,
	cooldown: number,
	speed: number, -- studs в секунду
	radius: number, -- толщина снаряда
	range: number, -- через сколько studs снаряд исчезает
	color: Color3,
	-- для способностей легендарного оружия
	killsRequired: number?, -- сколько убийств за жизнь нужно, чтобы открыть
	halfAngle: number?, -- ширина конуса волны (градусы от взгляда)
}

local Spells: { [string]: SpellDef } = {
	Bolt = {
		id = "Bolt",
		name = "Синяя стрела",
		damage = 20,
		mana = 20,
		cooldown = 1,
		speed = 140,
		radius = 0.6,
		range = 160,
		color = Color3.fromRGB(90, 170, 255),
	},
	Fireball = {
		id = "Fireball",
		name = "Огненный шар",
		damage = 35,
		splashDamage = 10,
		splashRadius = 6,
		mana = 45,
		cooldown = 4,
		speed = 55,
		radius = 1.1,
		range = 140,
		color = Color3.fromRGB(255, 120, 40),
	},
	-- Меч Короля Мертвых: после 2 убийств за жизнь R заряжает меч (90 маны),
	-- следующий удар выпускает волну душ вперёд. Клинок 38 + волна 65 = 103, убивает.
	SoulWave = {
		id = "SoulWave",
		name = "Волна душ",
		damage = 65,
		mana = 90,
		cooldown = 0,
		speed = 0,
		radius = 0,
		range = 25,
		color = Color3.fromRGB(120, 230, 255),
		killsRequired = 2,
		halfAngle = 35,
	},
}

return Spells
