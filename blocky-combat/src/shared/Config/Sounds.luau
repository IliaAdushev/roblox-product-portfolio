--!strict
-- Звуки. Боевые взяты из библиотеки Roblox (Creator Store, бесплатные), остальные встроенные
-- (rbxasset://sounds/...). Чтобы поставить свой: загрузить в Creator Hub и вписать "rbxassetid://<id>".
-- volume 0..1, pitch: 1 = как есть, больше = выше и быстрее.

export type SoundDef = { id: string, volume: number, pitch: number }

local S = "rbxasset://sounds/"
local function asset(id: number): string
	return "rbxassetid://" .. id
end

local Sounds: { [string]: SoundDef } = {
	-- взмахи
	Slash = { id = asset(134671877618939), volume = 0.7, pitch = 1 }, -- "Sword Swing Sound"
	SlashHeavy = { id = asset(6241709963), volume = 0.8, pitch = 0.9 }, -- "Sword Swing Metal Heavy" (топоры, дробящее)
	Thrust = { id = asset(7118966662), volume = 0.6, pitch = 1.2 }, -- короткий свист укола
	-- попадания
	Hit = { id = asset(113727224185057), volume = 0.9, pitch = 1 }, -- глухой удар по телу
	Block = { id = asset(9119747138), volume = 0.6, pitch = 1.1 }, -- металл о металл (Pro Sound Effects)
	Parry = { id = asset(9116511364), volume = 0.7, pitch = 1.35 }, -- звонкий удар с эхом (Pro Sound Effects)
	Kick = { id = asset(113727224185057), volume = 1, pitch = 0.65 }, -- тот же глухой удар, ниже тоном
	GuardBreak = { id = asset(9113224751), volume = 0.9, pitch = 0.9 }, -- тяжёлый лязг (Pro Sound Effects)
	-- отскок от разных материалов
	BounceStone = { id = S .. "collide.wav", volume = 0.8, pitch = 1.4 },
	BounceWood = { id = asset(9120888980), volume = 0.9, pitch = 1 }, -- доска о столб (Pro Sound Effects)
	BounceMetal = { id = asset(9116653976), volume = 0.7, pitch = 1.1 }, -- удары по металлу (Pro Sound Effects)
	BounceSoft = { id = S .. "splat.wav", volume = 0.7, pitch = 0.6 },
	-- дальнее и магия
	Bow = { id = asset(609350494), volume = 0.7, pitch = 1 }, -- свист стрелы
	Crossbow = { id = asset(609350494), volume = 0.9, pitch = 0.75 },
	Knife = { id = asset(7118966662), volume = 0.5, pitch = 1.6 },
	Bolt = { id = S .. "electronicpingshort.wav", volume = 0.6, pitch = 0.8 },
	Fireball = { id = asset(9114157694), volume = 0.5, pitch = 1.3 }, -- огненный "вжух" (Pro Sound Effects)
	Explosion = { id = asset(138533090376585), volume = 0.8, pitch = 1 },
	Magic = { id = S .. "electronicpingshort.wav", volume = 0.6, pitch = 1.3 },
	SoulWave = { id = S .. "HalloweenGhost.wav", volume = 0.5, pitch = 1.4 },
	-- разное
	Death = { id = S .. "uuhhh.mp3", volume = 0.8, pitch = 1 },
	Victory = { id = S .. "victory.wav", volume = 0.6, pitch = 1 },
	ReelTick = { id = S .. "clickfast.wav", volume = 0.4, pitch = 1.2 },
	ReelStop = { id = S .. "flashbulb.wav", volume = 0.7, pitch = 1 },
}

return Sounds
