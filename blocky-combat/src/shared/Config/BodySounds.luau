--!strict
-- Шаги и дыхание. Шаг звучит каждые Stride студов пройденного пути, звук зависит от материала под ногами.
-- Чужие шаги слышно в радиусе HearDistance: врага можно услышать до того, как увидишь.
-- Для дерева и камня пока те же записи, что и для травы, но с другим тоном (pitch). Свои звуки: вписать id.

local function asset(id: number): string
	return "rbxassetid://" .. id
end

export type StepSet = { ids: { string }, volume: number, pitch: number }

local GRASS = { asset(135037154891351), asset(110522236020035), asset(129956418693357) } -- "footstep grass 1/3/4"

return {
	Stride = 5.2, -- студов между шагами при ходьбе
	SprintStride = 7, -- при беге шаги длиннее
	MinSpeed = 2, -- медленнее этого шагов не слышно
	HearDistance = 70,
	OwnVolume = 0.55, -- свои шаги тише чужих, чтобы не надоедали
	SprintVolume = 1.35, -- бег громче
	LandVolume = 1.6, -- приземление после прыжка
	HeavyPitch = 0.12, -- тяжёлое оружие: шаг ниже на столько (при весе 1)

	Sets = {
		Soft = { ids = GRASS, volume = 0.5, pitch = 1 } :: StepSet, -- трава, земля, песок, ткань
		Wood = { ids = GRASS, volume = 0.6, pitch = 0.7 } :: StepSet, -- доски, дерево
		Hard = { ids = GRASS, volume = 0.55, pitch = 1.35 } :: StepSet, -- камень, металл, пластик
	},
	-- материал -> набор (чего нет в списке, звучит как Hard)
	Materials = {
		Grass = "Soft",
		LeafyGrass = "Soft",
		Ground = "Soft",
		Mud = "Soft",
		Sand = "Soft",
		Snow = "Soft",
		Fabric = "Soft",
		Wood = "Wood",
		WoodPlanks = "Wood",
	} :: { [string]: string },

	-- дыхание, когда выдохся (слышно и своё, и чужое рядом)
	Breath = {
		id = asset(134436716666898), -- "male_outofbreath_03"
		Below = 0.3, -- начинается, когда стамины меньше 30%
		Volume = 0.6,
		HearDistance = 30,
		FadeSpeed = 2, -- насколько быстро нарастает и стихает (в секунду)
	},
}
