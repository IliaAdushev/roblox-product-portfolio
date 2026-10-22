--!strict
-- Звуки. Боевые из библиотеки Roblox (Creator Store, бесплатные; проверены в прошлом проекте),
-- остальные встроенные (rbxasset://sounds/...). Чтобы поставить свой: вписать "rbxassetid://<id>".

export type SoundDef = { id: string, volume: number, pitch: number }

local S = "rbxasset://sounds/"
local function asset(id: number): string
	return "rbxassetid://" .. id
end

local Sounds: { [string]: SoundDef } = {
	Swing = { id = asset(134671877618939), volume = 0.6, pitch = 1 },
	SwingHeavy = { id = asset(6241709963), volume = 0.7, pitch = 0.9 },
	Stab = { id = asset(7118966662), volume = 0.55, pitch = 1.2 },
	Hit = { id = asset(113727224185057), volume = 0.9, pitch = 1 },
	HitBlunt = { id = asset(113727224185057), volume = 1, pitch = 0.75 },
	Parry = { id = asset(9116511364), volume = 0.75, pitch = 1.3 },
	Chamber = { id = asset(9119747138), volume = 0.8, pitch = 1.0 },
	Clash = { id = asset(9113224751), volume = 0.8, pitch = 1.1 },
	Bounce = { id = asset(9116653976), volume = 0.7, pitch = 1.0 },
	Kick = { id = asset(113727224185057), volume = 1, pitch = 0.6 },
	Disarm = { id = asset(9113224751), volume = 0.9, pitch = 0.8 },
	Death = { id = S .. "uuhhh.mp3", volume = 0.7, pitch = 1 },
	Feint = { id = S .. "swordlunge.wav", volume = 0.25, pitch = 1.4 },
}

return Sounds
