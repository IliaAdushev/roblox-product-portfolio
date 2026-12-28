--!strict
-- Стили ударов: у каждого вида оружия своя дуга, наклон, вынос и стойка.
-- Стиль меняет и анимацию, и то, где проходит хитбокс (всё идёт через SwingPath), поэтому
-- что видно, то и бьёт. Углы в градусах.
--
--   gripRadius:   насколько руки вынесены от центра замаха (больше = шире и дальше удар)
--   slashRoll:    наклон бокового удара (0 = горизонтально, больше = сильнее сверху вниз)
--   slashFrom/To: откуда и докуда идёт удар справа (удар слева зеркальный)
--   topFrom/To:   удар сверху: откуда (больше = сильнее замах за голову) и докуда.
--                 Больше 125 нельзя: клинок цепляет стены за спиной и отскакивает
--   thrustFrom/To: укол: рукоять отведена назад / выброшена вперёд (studs)
--   idlePosition / idleBlade / idleEdge: боевая стойка (где хват, куда смотрит клинок и лезвие)
--
-- Carry: как оружие несут, когда боя рядом нет (одной рукой). Позы как у настоящего оружия:
--   длинное (меч, двуручный топор, молот, копьё, алебарда) лежит на правом плече,
--   катана в опущенной руке остриём вперёд-вниз, одноручный топор и булава висят головой вниз,
--   посох держат стоймя, как дорожный.

export type Style = {
	gripRadius: number,
	slashRoll: number,
	slashFrom: number,
	slashTo: number,
	topFrom: number,
	topTo: number,
	thrustFrom: number,
	thrustTo: number,
	idlePosition: Vector3,
	idleBlade: Vector3,
	idleEdge: Vector3,
}

local Styles: { [string]: Style } = {
	-- Меч: универсал, диагональные удары, стойка клинком вперёд-вверх
	Sword = {
		gripRadius = 1.0,
		slashRoll = 25,
		slashFrom = 100,
		slashTo = -75,
		topFrom = 125,
		topTo = -30,
		thrustFrom = -0.3,
		thrustTo = 1.5,
		idlePosition = Vector3.new(0.55, -0.6, -0.95),
		idleBlade = Vector3.new(0.05, 0.9, -0.45),
		idleEdge = Vector3.new(0, 0, -1),
	},
	-- Катана: почти горизонтальные быстрые разрезы, стойка двумя руками по центру, остриё к врагу
	Katana = {
		gripRadius = 0.95,
		slashRoll = 12,
		slashFrom = 90,
		slashTo = -80,
		topFrom = 120,
		topTo = -40,
		thrustFrom = -0.2,
		thrustTo = 1.6,
		idlePosition = Vector3.new(0.3, -0.55, -1.0),
		idleBlade = Vector3.new(0.1, 0.8, -0.6),
		idleEdge = Vector3.new(0, 1, 0),
	},
	-- Топор: рубка наискосок, широкий вынос, в бою двумя руками перед собой
	Axe = {
		gripRadius = 1.1,
		slashRoll = 35,
		slashFrom = 115,
		slashTo = -70,
		topFrom = 125,
		topTo = -35,
		thrustFrom = -0.25,
		thrustTo = 1.3,
		idlePosition = Vector3.new(0.45, -0.7, -0.85),
		idleBlade = Vector3.new(0.12, 0.8, -0.5),
		idleEdge = Vector3.new(0, 0, -1),
	},
	-- Дробящее: тяжёлые диагональные удары, оружие поднято вертикально
	Blunt = {
		gripRadius = 1.05,
		slashRoll = 30,
		slashFrom = 110,
		slashTo = -70,
		topFrom = 125,
		topTo = -25,
		thrustFrom = -0.25,
		thrustTo = 1.35,
		idlePosition = Vector3.new(0.6, -0.5, -0.8),
		idleBlade = Vector3.new(0.1, 1, -0.05),
		idleEdge = Vector3.new(0, 0, -1),
	},
	-- Древковое: длинный выпад, плоские широкие махи, остриё направлено на врага снизу
	Spear = {
		gripRadius = 0.9,
		slashRoll = 15,
		slashFrom = 85,
		slashTo = -65,
		topFrom = 115,
		topTo = -25,
		thrustFrom = -0.6,
		thrustTo = 1.9,
		idlePosition = Vector3.new(0.45, -0.85, -0.55),
		idleBlade = Vector3.new(0.05, 0.4, -1),
		idleEdge = Vector3.new(0, 1, 0),
	},
	-- Посох: как дробящее, но держится ровно перед собой
	Staff = {
		gripRadius = 1.0,
		slashRoll = 25,
		slashFrom = 105,
		slashTo = -70,
		topFrom = 122,
		topTo = -25,
		thrustFrom = -0.3,
		thrustTo = 1.5,
		idlePosition = Vector3.new(0.55, -0.6, -0.9),
		idleBlade = Vector3.new(0.05, 1, -0.15),
		idleEdge = Vector3.new(0, 0, -1),
	},
}

export type Carry = { position: Vector3, blade: Vector3, edge: Vector3 }

-- на плече: рука перед грудью, древко уходит назад через плечо
local SHOULDER: Carry = {
	position = Vector3.new(0.55, -0.6, -0.45),
	blade = Vector3.new(0.18, 0.75, 0.65),
	edge = Vector3.new(0, 0.6, 1),
}
-- висит в опущенной руке головой вниз
local HANG: Carry = {
	position = Vector3.new(0.85, -1.55, -0.1),
	blade = Vector3.new(0.05, -1, -0.25),
	edge = Vector3.new(0, 0, -1),
}

local Carry: { [string]: Carry } = {
	Sword = SHOULDER,
	Axe = SHOULDER,
	Blunt = SHOULDER,
	Spear = SHOULDER,
	-- катана: опущена, остриё вперёд-вниз, лезвие вниз
	Katana = {
		position = Vector3.new(0.6, -1.4, -0.3),
		blade = Vector3.new(0.12, -0.35, -1),
		edge = Vector3.new(0, -1, 0),
	},
	-- посох: стоймя у правого бока, как дорожный
	Staff = {
		position = Vector3.new(0.75, -0.95, -0.45),
		blade = Vector3.new(0.04, 1, -0.06),
		edge = Vector3.new(0, 0, -1),
	},
}

-- Одноручное короткое оружие несут в опущенной руке.
local CarryById: { [string]: Carry } = {
	BeardedAxe = HANG,
	Mace = HANG,
}

-- Какой стиль у оружия: сначала по id, потом по категории.
local ById: { [string]: string } = {
	Katana = "Katana",
}

local ByCategory: { [string]: string } = {
	Swords = "Sword",
	Axes = "Axe",
	Blunt = "Blunt",
	Spears = "Spear",
	Magic = "Staff",
}

return {
	Styles = Styles,
	Carry = Carry,
	CarryById = CarryById,
	ById = ById,
	ByCategory = ByCategory,
	Default = "Sword",
}
