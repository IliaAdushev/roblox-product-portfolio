--!strict
-- Время суток и погода в экспедиции (research.md 2.13). Сервер (WorldService) ведёт время и погоду,
-- клиент (WeatherClient) рисует небо, туман, дождь, молнии; Driving берёт мокрость для сцепления.

export type Weather = {
	id: string,
	name: string, -- для подсказки игроку
	rain: number, -- 0..1 сила дождя (капли, звук, намокание земли)
	fog: number, -- 0..1 туман (Atmosphere.Density)
	clouds: number, -- 0..1 облачность
	lightning: boolean, -- гроза: молнии с громом
	gloom: number, -- 0..1 насколько темнее и серее мир
	snow: number?, -- 0..1 снегопад (ивент "Зима")
	weight: number, -- вес при выборе следующей погоды
}

local World = {}

-- Сутки за 24 реальные минуты (1 игровой час = 1 минута): за миссию 15-25 минут виден закат или рассвет
World.daySeconds = 24 * 60
-- Заезд всегда начинается нормальным днём (решение автора), дальше смена суток
World.startHours = { 8, 9, 10, 11 }
-- Ночь: фары включены
World.lightsBefore = 6.8
World.lightsAfter = 18.6

World.weathers = {
	clear = { id = "clear", name = "Ясно", rain = 0, fog = 0.05, clouds = 0.25, lightning = false, gloom = 0, weight = 4 },
	cloudy = { id = "cloudy", name = "Облачно", rain = 0, fog = 0.12, clouds = 0.7, lightning = false, gloom = 0.25, weight = 3 },
	rain = { id = "rain", name = "Дождь", rain = 0.7, fog = 0.25, clouds = 0.9, lightning = false, gloom = 0.5, weight = 2 },
	storm = { id = "storm", name = "Гроза", rain = 1, fog = 0.35, clouds = 1, lightning = true, gloom = 0.75, weight = 1 },
	fog = { id = "fog", name = "Туман", rain = 0, fog = 0.75, clouds = 0.8, lightning = false, gloom = 0.4, weight = 1 },
	snow = { id = "snow", name = "Снегопад", rain = 0, fog = 0.4, clouds = 0.9, lightning = false, gloom = 0.3, snow = 1, weight = 3 },
} :: { [string]: Weather }

-- Из какой погоды в какую можно перейти (только соседние, как в оригинале)
World.next = {
	clear = { "clear", "cloudy", "snow" },
	cloudy = { "clear", "cloudy", "rain", "fog", "snow" },
	snow = { "snow", "cloudy", "clear" },
	rain = { "cloudy", "rain", "storm" },
	storm = { "rain" },
	fog = { "cloudy", "clear" },
} :: { [string]: { string } }

-- Как часто меняется погода, секунды
World.weatherMin = 150
World.weatherMax = 300

-- Мокрость земли: в дождь растёт, без дождя сохнет
World.wetRate = 1 / 60 -- в полный дождь земля мокрая насквозь за минуту
World.dryRate = 1 / 180 -- сохнет за три минуты

return World
