--!strict
-- Погодные ивенты горы (next-plan.md раздел 8, решение автора: к запуску).
-- Общий календарь на все сервера и лобби без базы данных: время делится на окна по 2 часа,
-- ивент окна выбирается по номеру окна (одинаково везде). Заезд берёт ивент на старте и не
-- меняет его до конца. Один и тот же ивент два окна подряд не бывает.

export type Event = {
	id: string,
	name: string, -- для игрока
	chance: number, -- доля окон
	weathers: { string }?, -- какие погоды бывают в этот ивент (nil = обычные)
	startWeather: string?, -- погода в начале заезда (обычно ясно)
	wetness: number?, -- земля всё время мокрая не меньше этого
	wind: number?, -- ровный боковой ветер по всей горе, доля веса машины
	gust: number?, -- порывы сверху, доля веса
	waterfall: number?, -- множитель течения водопада (0 = замёрз)
	riverRise: number?, -- подъём воды в ущелье, стад
	fallenTrees: number?, -- сколько лишних упавших деревьев на дороге
	coinBonus: number, -- надбавка к монетам заезда
}

local Events = {}

Events.WINDOW = 2 * 60 * 60 -- секунд

Events.list = {
	normal = { id = "normal", name = "Обычная погода", chance = 0.70, coinBonus = 0 },
	winter = {
		id = "winter",
		name = "Зима",
		chance = 0.12,
		weathers = { "clear", "snow", "cloudy" },
		startWeather = "snow",
		waterfall = 0,
		coinBonus = 0.25,
	},
	storm = {
		id = "storm",
		name = "Буря",
		chance = 0.10,
		weathers = { "cloudy", "rain", "storm" },
		startWeather = "cloudy",
		wind = 0.14,
		gust = 0.2,
		fallenTrees = 3,
		coinBonus = 0.25,
	},
	flood = {
		id = "flood",
		name = "Паводок",
		chance = 0.08,
		weathers = { "cloudy", "rain" },
		startWeather = "cloudy",
		wetness = 1,
		waterfall = 1.4,
		riverRise = 14,
		coinBonus = 0.25,
	},
} :: { [string]: Event }

local ORDER = { "normal", "winter", "storm", "flood" }

local function rawPick(window: number): string
	local roll = Random.new(window * 7919 + 1013):NextNumber()
	for _, id in ORDER do
		roll -= Events.list[id].chance
		if roll <= 0 then
			return id
		end
	end
	return "normal"
end

-- ивент окна (номер окна = время / 2 часа)
function Events.forWindow(window: number): string
	local id = rawPick(window)
	if id ~= "normal" and rawPick(window - 1) == id then
		return "normal"
	end
	return id
end

-- ивент сейчас и когда закончится окно (unix-время, os.time())
function Events.at(unixTime: number): (string, number)
	local window = math.floor(unixTime / Events.WINDOW)
	return Events.forWindow(window), (window + 1) * Events.WINDOW
end

-- ближайший необычный ивент после этого окна (для прогноза в лобби): id и время начала
function Events.nextSpecial(unixTime: number): (string?, number?)
	local window = math.floor(unixTime / Events.WINDOW)
	for w = window + 1, window + 48 do
		local id = Events.forWindow(w)
		if id ~= "normal" then
			return id, w * Events.WINDOW
		end
	end
	return nil, nil
end

-- текущий ивент заезда (атрибут Workspace.Event, ставит MapLoader)
function Events.current(): Event
	local id = workspace:GetAttribute("Event")
	return Events.list[if typeof(id) == "string" then id else "normal"] or Events.list.normal
end

return Events
