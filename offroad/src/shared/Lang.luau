--!strict
-- Перевод интерфейса (решение автора: язык-источник английский, русский наш, остальные языки
-- Roblox переводит автоматически с английского). Тексты в коде русские; AutoTranslate на клиенте
-- для игроков не с русским языком заменяет их по этому словарю:
--   1) целая фраза; 2) шаблон с числами/именами (как в string.format: %s %d %.1f %02d);
--   3) кусочки (для фраз, собранных из частей), самые длинные сначала.

local Lang = {}

-- русский -> английский
local EN: { [string]: string } = {
	-- машина и интерфейс заезда
	["W/S газ и тормоз (задний ход: держи S стоя) · A/D руль · Q пониженная · B блокировка · L дальний свет · R на колёса · мышь: камера · Alt: курсор"] = "W/S gas and brake (reverse: hold S when stopped) · A/D steer · Q low range · B diff lock · L high beam · R flip upright · mouse: camera · Alt: cursor",
	["ПЕРЕДАЧА"] = "GEAR",
	["км/ч"] = "km/h",
	["ГАЗ"] = "GAS",
	["ТОРМ"] = "BRAKE",
	["ТРОС"] = "WINCH",
	["БЛОК"] = "LOCK",
	["ФАРЫ"] = "LIGHTS",
	["ОК"] = "OK",
	["⌂ В лобби"] = "⌂ To lobby",
	["Точно? Ещё раз"] = "Sure? Press again",
	["МОТОР ЗАЛИТ ВОДОЙ · вытащи машину лебёдкой"] = "ENGINE FLOODED · pull the car out with the winch",
	["Миссия: "] = "Mission: ",
	["Метеостанция на вершине"] = "Weather station on the summit",
	["Добраться до цели"] = "Reach the goal",
	["Лагерь у леса"] = "Forest camp",
	["Лагерь над ущельем"] = "Gorge camp",
	["Последний лагерь"] = "Last camp",
	["Цель"] = "Goal",
	["Установить метеостанцию"] = "Install the weather station",
	["Установка... все на месте"] = "Installing... everyone is here",
	["Ждём всю группу: %d из %d у цели"] = "Waiting for the whole group: %d of %d at the goal",
	["Карта · нажми на открытую хижину, чтобы переместиться"] = "Map",
	["в воздухе"] = "in the air",
	["%s · вязнет (не буксуй!)"] = "%s · sinking (don't spin the wheels!)",
	["%s · сел на брюхо! Нужен трос или буксир"] = "%s · bellied out! Use the winch or a tow",
	-- поверхности
	["грунт"] = "dirt",
	["трава"] = "grass",
	["снег"] = "snow",
	["укатанный снег"] = "packed snow",
	["камень"] = "rock",
	["лёд"] = "ice",
	["грязь"] = "mud",
	["мокрый камень"] = "wet rock",
	["доски"] = "planks",
	["дерево"] = "wood",
	["песок"] = "sand",
	["вода"] = "water",
	-- погода и ивенты
	["Ясно"] = "Clear",
	["Облачно"] = "Cloudy",
	["Дождь"] = "Rain",
	["Гроза"] = "Thunderstorm",
	["Туман"] = "Fog",
	["Снегопад"] = "Snowfall",
	[" · мокро, скользко"] = " · wet, slippery",
	[" · ЗИМА"] = " · WINTER",
	[" · БУРЯ"] = " · STORM",
	[" · ПАВОДОК"] = " · FLOOD",
	["Зима"] = "Winter",
	["Буря"] = "Storm",
	["Паводок"] = "Flood",
	["Обычная погода"] = "Normal weather",
	["Прогноз на горе"] = "Mountain forecast",
	["Сейчас на горе: обычная погода"] = "On the mountain now: normal weather",
	["Сейчас на горе: %s! (ещё %d мин, +25%% монет)"] = "On the mountain now: %s! (%d more min, +25%% coins)",
	["Дальше: %s через %s"] = "Next: %s in %s",
	["%d ч %d мин"] = "%d h %d min",
	-- инструменты, трос, лавка
	["Доски"] = "Planks",
	["Якорь"] = "Anchor",
	["Домкрат"] = "Jack",
	["Ремонт"] = "Repair",
	["Клик: начало доски"] = "Click: plank start",
	["Далеко от машины"] = "Too far from the car",
	["%.1f м"] = "%.1f m",
	[" · клик: положить"] = " · click: place",
	["конец висит в воздухе"] = "an end is in the air",
	["короче 2 м"] = "shorter than 2 m",
	["слишком круто"] = "too steep",
	["Доска: "] = "Plank: ",
	["Доска: слишком далеко от машины"] = "Plank: too far from the car",
	["Доска сорвалась в пропасть"] = "The plank fell into the chasm",
	["Забрать доску"] = "Pick up plank",
	["Забрать якорь"] = "Pick up anchor",
	["Домкрат: машина поднята на %d с, подложи доски под колёса (1)"] = "Jack: car lifted for %d s, put planks under the wheels (1)",
	["Домкрат: сначала остановись"] = "Jack: stop first",
	["E держать: тянуть · F держать: отпустить трос · X: отцепить"] = "Hold E: pull · hold F: let out · X: release",
	["Тяну... · X: отцепить"] = "Pulling... · X: release",
	["Отпускаю трос... · X: отцепить"] = "Letting out... · X: release",
	["E: прицепить трос (поверни камеру, чтобы выбрать)"] = "E: attach winch (turn the camera to choose)",
	["E: зацепить трос сюда (наведи камеру)"] = "E: hook the winch here (aim the camera)",
	["G: лавка снаряжения"] = "G: gear shop",
	["Лавка снаряжения"] = "Gear shop",
	["Лавка"] = "Shop",
	["Купить · "] = "Buy · ",
	["Куплено в запасе: "] = "In stock: ",
	["По 1 штуке бесплатно на заезд · G: закрыть"] = "1 of each free per run · G: close",
	["Куплено: "] = "Bought: ",
	["Не купить: "] = "Can't buy: ",
	["не хватает монет"] = "not enough coins",
	["нет такого снаряжения"] = "no such item",
	["Лавка далеко: подъезжай к прилавку у хижины"] = "The shop is far: drive up to the counter at the cabin",
	["Быстрого перемещения нет: только своим ходом"] = "No fast travel: drive there yourself",
	["Хижина: машина отремонтирована, снаряжение пополнено"] = "Cabin: car repaired, gear refilled",
	["Переждать"] = "Wait it out",
	["Лагерь: ночь до утра или +2 часа, ясная погода"] = "Camp: night until morning or +2 hours, clear weather",
	["Ждать снова можно через %d с"] = "You can wait again in %d s",
	-- испытания (таблички)
	["Дерево на дороге! Спихни бампером или оттащи тросом (E)"] = "Tree on the road! Push it or pull it away with the winch (E)",
	["Огромное дерево! Одной машине не сдвинуть: два троса"] = "Huge tree! One car can't move it: use two winches",
	["Камни на дороге! Оттащи один тросом (E)"] = "Rocks on the road! Pull one away with the winch (E)",
	["Обвал! Оттащи тросом (E) хотя бы по камню из каждого ряда"] = "Rockfall! Pull at least one rock from each row with the winch (E)",
	["Мост провалился! Положи две доски (1) через провал, под каждую колею"] = "The bridge collapsed! Lay two planks (1) across the gap, one per wheel track",
	["Мост разрушен! Две доски (1) до опоры, забери их (Z) и положи дальше. По одному: мост хлипкий"] = "Bridge destroyed! Two planks (1) to the pillar, pick them up (Z) and lay them further. One at a time: the bridge is fragile",
	["Мост трещит! Слишком тяжело"] = "The bridge is cracking! Too heavy",
	["Мост рухнул!"] = "The bridge collapsed!",
	["Ручей через дорогу! Течение тянет к краю, езжай поперёк и держи руль"] = "Stream across the road! The current pulls to the edge, cross straight and hold the wheel",
	["Водопад! Течение сносит к обрыву, камень скользкий: трос (E) к дереву или скале за потоком"] = "Waterfall! The current pushes to the cliff and the rock is slippery: winch (E) to a tree or rock past the stream",
	["Водопад замёрз! На дороге лёд, езжай медленно"] = "The waterfall froze! Ice on the road, drive slowly",
	["Ледяной мост! Без перил, скользко: медленно, по центру"] = "Ice bridge! No railings, slippery: slowly, in the middle",
	["Узкий ледяной мост без перил! Медленно и ровно. Можно страховаться тросом"] = "Narrow ice bridge with no railings! Slow and steady. You can secure yourself with the winch",
	["Хрупкий снежный мост! По одному, плавно и без остановок"] = "Fragile snow bridge! One at a time, smoothly and without stopping",
	["Снежный мост над трещиной: не буксуй и не останавливайся"] = "Snow bridge over a crevasse: don't spin and don't stop",
	["Обход по ледяной полке: прижмись к скале, медленно"] = "Detour along the ice ledge: hug the rock wall, slowly",
	["Снежный мост рухнул! Объезд по ледяной полке"] = "The snow bridge collapsed! Detour along the ice ledge",
	["Кусок снежного моста обвалился! Перекрой провал досками (1)"] = "Part of the snow bridge collapsed! Cover the gap with planks (1)",
	["К вершине"] = "To the summit",
	["Испытание пройдено: "] = "Challenge passed: ",
	["Этап пройден: "] = "Stage passed: ",
	["Дерево"] = "Tree",
	["Глинистый подъём"] = "Clay climb",
	["Оползень"] = "Landslide",
	["Экспедиция провалена"] = "Expedition failed",
	["Ранг заезда"] = "Run rank",
	["В лобби"] = "To lobby",
	["Новый заезд!"] = "New run!",
	["Тест: в игре группа полетит на новый сервер с новой картой (в Studio телепорта нет)"] = "Test: in the live game the group flies to a new server with a new map (no teleport in Studio)",
	["Новый сервер не нашёлся, начинаем заново здесь"] = "No new server found, starting over here",
	["Не заехать? Наведи камеру на дерево или камень и жми ТРОС, держи, чтобы тянуть"] = "Can't climb? Aim the camera at a tree or rock and press WINCH, hold to pull",
	["Не заехать? Наведи камеру на дерево или камень, E: прицепить трос, держи E: тянуть, X: отцепить"] = "Can't climb? Aim at a tree or rock, E: attach winch, hold E: pull, X: release",
	["Завал"] = "Rockfall",
	["Пещера"] = "Cave",
	["Мост"] = "Bridge",
	["Водопад"] = "Waterfall",
	["Ледяной мост"] = "Ice bridge",
	["Снежный мост"] = "Snow bridge",
	[" (сложное)"] = " (hard)",
	-- выбывание
	["Ты выбыл: "] = "You are out: ",
	["машина разбита"] = "car wrecked",
	["упал с дороги"] = "fell off the road",
	["Вернёшься, когда кто-то из группы доедет до следующего лагеря"] = "You'll be back when someone in your group reaches the next camp",
	["Все выбыли: экспедиция провалена"] = "Everyone is out: the expedition failed",
	["Смотришь за: "] = "Watching: ",
	["   (A / D: другой)"] = "   (A / D: switch)",
	[" выбыл ("] = " is out (",
	["). Доедьте до лагеря, чтобы его вернуть"] = "). Reach the camp to bring them back",
	[" доехал до лагеря: ты снова в игре!"] = " reached the camp: you're back in the game!",
	["Все выбыли: группа начинает с последнего лагеря"] = "Everyone is out: the group restarts from the last camp",
	["Группа начинает с последнего лагеря"] = "The group restarts from the last camp",
	[" переждал в лагере: время прошло, небо прояснилось"] = " waited at the camp: time passed, the sky cleared",
	-- итоги
	["Вершина покорена!"] = "Summit reached!",
	["Миссия выполнена"] = "Mission complete",
	["Победа: вершина"] = "Victory: summit",
	["Время %d:%02d"] = "Time %d:%02d",
	["Пройдено %d%% пути, время %d:%02d"] = "Covered %d%% of the road, time %d:%02d",
	["Пройдено %d%% пути"] = "Covered %d%% of the road",
	["Попробовать снова %d/%d"] = "Try again %d/%d",
	["Ждём остальных %d/%d"] = "Waiting for others %d/%d",
	["Заработано: "] = "Earned: ",
	["Ни разу не выбыл"] = "Never knocked out",
	["Помог другу"] = "Helped a friend",
	["Испытание: "] = "Challenge: ",
	["Лагерь"] = "Camp",
	["Итого: "] = "Total: ",
	[" монет"] = " coins",
	["В лобби вместе"] = "Back to lobby together",
	["Покататься ещё"] = "Keep driving",
	-- обучение
	["W газ, S тормоз (держи S стоя = назад), A/D руль. Мышь крутит камеру"] = "W gas, S brake (hold S when stopped = reverse), A/D steer. The mouse turns the camera",
	["Газ и тормоз справа, руль слева. Камеру крути пальцем по экрану"] = "Gas and brake on the right, steering on the left. Drag on the screen to turn the camera",
	["Круто вверх или вязко? Q: пониженная передача, тянет сильнее. B: блокировка"] = "Steep or sticky? Q: low range, more pull. B: diff lock",
	["Круто вверх или вязко? Кнопка H/L: пониженная передача, тянет сильнее"] = "Steep or sticky? H/L button: low range, more pull",
	["Препятствие! Наведи камеру на камень или дерево, E: прицепить трос, держи E: тянуть, X: отцепить"] = "Obstacle! Aim the camera at a rock or tree, E: attach the winch, hold E: pull, X: release",
	["Препятствие! Наведи камеру на камень или дерево и жми ТРОС, держи, чтобы тянуть"] = "Obstacle! Aim the camera at a rock or tree and press WINCH, hold to pull",
	["Провал в мосту! 1: доски. Клик = начало, клик = конец, под каждую колею своя доска. Z: забрать"] = "Gap in the bridge! 1: planks. Click = start, click = end, one plank per wheel track. Z: pick up",
	["Провал в мосту! Выбери доски (ячейка 1), поставь начало и конец кнопкой ОК, под каждую колею свою"] = "Gap in the bridge! Pick planks (slot 1), set start and end with OK, one per wheel track",
	-- лобби
	["Группа %d/%d%s"] = "Group %d/%d%s",
	["Группа %s/%s%s"] = "Group %s/%s%s",
	["Группа 0/4"] = "Group 0/4",
	[" · только друзья"] = " · friends only",
	[" · старт через "] = " · start in ",
	["Старт через %d"] = "Start in %d",
	["Встань в круг"] = "Step into the circle",
	["Отправляемся..."] = "Departing...",
	["Ты хозяин группы"] = "You are the group host",
	["Мест:"] = "Seats:",
	["Только друзья: выкл"] = "Friends only: off",
	["Только друзья: "] = "Friends only: ",
	["вкл"] = "on",
	["выкл"] = "off",
	["Поехали сейчас"] = "Go now",
	["Выйди из круга, чтобы покинуть группу"] = "Step out of the circle to leave the group",
	["Едем к горе..."] = "Driving to the mountain...",
	["Этот круг полный"] = "This circle is full",
	["Этот круг только для друзей хозяина"] = "This circle is for the host's friends only",
	["Хозяин сделал круг только для друзей"] = "The host made the circle friends only",
	["В круге уже больше людей"] = "There are already more people in the circle",
	["Тест: здесь группа улетела бы на свой сервер горы (в Studio телепорт не работает)"] = "Test: the group would fly to its own mountain server here (teleport doesn't work in Studio)",
	["Не получилось отправиться, попробуйте ещё раз"] = "Couldn't depart, try again",
	["Кейс с машинами"] = "Car case",
	["Кейсы с машинами"] = "Car cases",
	["Кейсы: 500 монет"] = "Cases: 500 coins",
	["Открыть кейсы"] = "Open cases",
	["Открыть за "] = "Open for ",
	["Шансы видны заранее. Повтор = +"] = "Odds are shown in advance. Duplicate = +",
	["Крутим..."] = "Spinning...",
	["Выпала %s машина: %s! Выбери её в гараже"] = "You got a %s car: %s! Choose it in the garage",
	["%s уже есть: повтор, +%d монет"] = "%s already owned: duplicate, +%d coins",
	["%s выбил легендарную %s!"] = "%s unboxed the legendary %s!",
	["Не хватает монет: кейс стоит "] = "Not enough coins: a case costs ",
	["В твоей стране кейсы за Robux недоступны, открой за монеты"] = "Robux cases aren't available in your country, open one with coins",
	["Кейсы за Robux появятся после публикации игры"] = "Robux cases will appear after the game is published",
	["Появится после публикации игры"] = "Available after the game is published",
	["Уже куплено"] = "Already purchased",
	["Набор снаряжения в запасе!"] = "Gear bundle added to your stock!",
	["Стартер-пак: Ranger и снаряжение в запасе!"] = "Starter pack: Ranger and gear added!",
	["VIP включён: +15% монет за заезды"] = "VIP active: +15% coins per run",
	["Наборы"] = "Bundles",
	["Стартер-пак"] = "Starter pack",
	["Снаряжение"] = "Gear",
	["Ranger + снаряжение"] = "Ranger + gear",
	["+15% монет за заезды"] = "+15% coins per run",
	["5 досок, 3 якоря, 2 ремонта"] = "5 planks, 3 anchors, 2 repairs",
	["обычная"] = "common",
	["редкая"] = "rare",
	["эпическая"] = "epic",
	["легендарная"] = "legendary",
	["Рекорды горы"] = "Mountain records",
	["Вершин"] = "Summits",
	["Лучшее время"] = "Best time",
	["Монет всего"] = "Total coins",
	["Гараж: твои машины"] = "Garage: your cars",
	["Гараж и снаряжение"] = "Garage and gear",
	["Открыть гараж"] = "Open garage",
	["Выбрана"] = "Selected",
	["Нажми, чтобы выбрать"] = "Click to select",
	["Выпадает из кейсов"] = "Drops from cases",
	["Машина"] = "Car",
	["Снаряжение с собой (тратится, бесплатно по 1 в каждой миссии)"] = "Gear to bring (used up, 1 of each free every mission)",
	["Монеты: %d"] = "Coins: %d",
	["в запасе: %d"] = "in stock: %d",
	["+1 · %d монет"] = "+1 · %d coins",
	["Не вышло: "] = "Didn't work: ",
	["Этой машины у тебя нет: машины выпадают из кейсов"] = "You don't own this car: cars drop from cases",
	["Не получилось вернуться, попробуй ещё раз"] = "Couldn't return, try again",
	["Тест: здесь ты вернулся бы в лобби (в Studio телепорт не работает)"] = "Test: you would return to the lobby here (teleport doesn't work in Studio)",
	["Эта экспедиция только для своей группы"] = "This expedition is for its own group only",
	["Не удалось загрузить сохранение, зайди ещё раз"] = "Couldn't load your save, please rejoin",
	["Сохранение открыто на другом сервере, зайди ещё раз"] = "Your save is open on another server, please rejoin",
	["Гора"] = "Mountain",
	[" мин"] = " min",
	[" м · "] = " m · ",
	["длиннее %s м"] = "longer than %s m",
}

-- шаблоны (фразы с %s %d ...) -> Lua-шаблон поиска и английский формат
type Rule = { pattern: string, en: string, specs: { string } }
local rules: { Rule } = {}
local pieces: { { ru: string, en: string } } = {}

local function escapePattern(s: string): string
	return (string.gsub(s, "[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0"))
end

for ru, en in EN do
	if string.find(ru, "%%[%d%.]*[sdf]") then
		local specs = {}
		-- разбить на куски вокруг спецификаторов
		local pattern = "^"
		local pos = 1
		while true do
			local a, b, spec = string.find(ru, "%%([%d%.]*[sdf])", pos)
			if not a then
				pattern ..= escapePattern(string.gsub(string.sub(ru, pos), "%%%%", "%%"))
				break
			end
			pattern ..= escapePattern((string.gsub(string.sub(ru, pos, a - 1), "%%%%", "%%"))) .. "(.-)"
			table.insert(specs, spec)
			pos = b + 1
		end
		pattern ..= "$"
		table.insert(rules, { pattern = pattern, en = en, specs = specs })
	else
		table.insert(pieces, { ru = ru, en = en })
	end
end
-- кусочки: длинные первыми, чтобы короткие не портили длинные фразы
table.sort(pieces, function(a, b)
	return #a.ru > #b.ru
end)

local cache: { [string]: string } = {}

-- русский текст -> английский (что не нашлось, остаётся как есть)
function Lang.toEnglish(text: string): string
	if text == "" or not string.find(text, "[\208\209]") then
		return text -- нет кириллицы
	end
	local hit = cache[text]
	if hit then
		return hit
	end
	local out = EN[text]
	if not out then
		for _, r in rules do
			local caps = { string.match(text, r.pattern) }
			if #caps > 0 then
				-- подставляем захваченное как строки (переводим и их: имена погоды и т.п.)
				local i = 0
				out = string.gsub(r.en, "%%[%d%.]*[sdf]", function()
					i += 1
					return Lang.toEnglish(caps[i] or "")
				end)
				out = string.gsub(out :: string, "%%%%", "%%")
				break
			end
		end
	end
	if not out then
		local s = text
		for _, p in pieces do
			if string.find(s, p.ru, 1, true) then
				s = string.gsub(s, escapePattern(p.ru), (string.gsub(p.en, "%%", "%%%%")))
			end
		end
		out = s
	end
	cache[text] = out :: string
	return out :: string
end

return Lang
