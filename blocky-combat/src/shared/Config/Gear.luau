--!strict
-- Дальнее оружие (слот 2) и сап-предметы (слот 3).

export type GearDef = {
	id: string,
	name: string,
	category: string, -- Ranged / Sap
	rarity: string,
	kind: string, -- Bow / Crossbow / Shield / Knives / Medkit / Charm
	-- дальнее
	damage: number?, -- лук: урон при полном натяжении
	drawTime: number?, -- лук: время полного натяжения
	drawStaminaPerSecond: number?, -- лук: трата стамины, пока держишь натяжение
	minDrawFraction: number?, -- лук: меньше этого натяжения выстрела нет
	reloadTime: number?, -- арбалет
	reloadStamina: number?, -- арбалет
	ammo: number?, -- стрелы, болты, ножи
	speed: number?, -- скорость снаряда
	gravity: number?, -- падение снаряда (studs/с²)
	-- сап
	blocksMagic: boolean?, -- рунный щит
	blockCost: string?, -- щит: слово шкалы стамины блока
	reflectCharges: number?, -- рунный щит: отражений магии за жизнь
	heal: number?, -- аптечка
	castTime: number?, -- аптечка
	charges: number?, -- камень-оберег
	color: Color3,
}

local Gear: { [string]: GearDef } = {
	Bow = {
		id = "Bow",
		name = "Лук",
		category = "Ranged",
		rarity = "Common",
		kind = "Bow",
		damage = 30,
		drawTime = 1,
		drawStaminaPerSecond = 5,
		minDrawFraction = 0.2,
		ammo = 15,
		speed = 160,
		gravity = 30,
		color = Color3.fromRGB(140, 95, 50),
	},
	Crossbow = {
		id = "Crossbow",
		name = "Арбалет",
		category = "Ranged",
		rarity = "Rare",
		kind = "Crossbow",
		damage = 55,
		reloadTime = 2.5,
		reloadStamina = 10,
		ammo = 10,
		speed = 220,
		gravity = 20,
		color = Color3.fromRGB(90, 70, 50),
	},
	WoodenShield = {
		id = "WoodenShield",
		name = "Деревянный щит",
		category = "Sap",
		rarity = "Common",
		kind = "Shield",
		blocksMagic = false,
		blockCost = "Small",
		color = Color3.fromRGB(170, 120, 70),
	},
	RuneShield = {
		id = "RuneShield",
		name = "Рунный щит",
		category = "Sap",
		rarity = "Epic",
		kind = "Shield",
		blocksMagic = true,
		blockCost = "Small",
		reflectCharges = 3,
		color = Color3.fromRGB(110, 90, 200),
	},
	ThrowingKnives = {
		id = "ThrowingKnives",
		name = "Метательные ножи",
		category = "Sap",
		rarity = "Common",
		kind = "Knives",
		damage = 20,
		ammo = 3,
		speed = 130,
		gravity = 25,
		color = Color3.fromRGB(190, 190, 200),
	},
	Medkit = {
		id = "Medkit",
		name = "Аптечка",
		category = "Sap",
		rarity = "Common",
		kind = "Medkit",
		heal = 40,
		castTime = 2,
		color = Color3.fromRGB(220, 60, 60),
	},
	CharmStone = {
		id = "CharmStone",
		name = "Камень-оберег",
		category = "Sap",
		rarity = "Rare",
		kind = "Charm",
		charges = 5,
		color = Color3.fromRGB(120, 230, 200),
	},
}

return Gear
