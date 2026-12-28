-- Переводы. Исходный текст английский, русский показывается, если язык игрока русский.
-- Lang.t("Level %d!", 7) → "Уровень 7!"

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalizationService = game:GetService("LocalizationService")

local Lang = {}

local RU = {
	["Level %d!"] = "Уровень %d!",
	["Now you can eat: %s"] = "Теперь по зубам: %s",
	["Hold your finger where you want to go"] = "Держи палец там, куда ехать",
	["Hold the mouse where you want to go, or use WASD"] = "Зажми мышь там, куда ехать, или жми WASD",
	["Daily gift, day %d: +%d Matter! Tomorrow: +%d"] = "Подарок дня %d: +%d Материи! Завтра: +%d",
	["studs"] = "studs",
	["mm"] = "мм",
	["cm"] = "см",
	["m"] = "м",
	["km"] = "км",
	["AU"] = "а.е.",
	["ly"] = "св. лет",
	["Matter"] = "Материя",
	["Singularities"] = "Сингулярности",
	["Top"] = "Топ",
	["Gift"] = "Подарок",
	["Shop"] = "Магазин",
	["Collection"] = "Коллекция",
	["Trophies"] = "Трофеи",
	["Upgrades"] = "Апгрейды",
	["Boards"] = "Рейтинги",
	["Settings"] = "Настройки",
	["Party"] = "Пати",
	["Team"] = "Тима",
	["PvP"] = "PvP",
	["PvP: ON"] = "PvP: ВКЛ",
	["PvP: OFF"] = "PvP: ВЫКЛ",
	["PvP off in %d"] = "PvP выкл через %d",
	["Collapse"] = "Схлопнуться",
	["Next world"] = "В следующий мир",
	["You ate the whole %s!"] = "Ты съел весь %s!",
	["Eaten by %s"] = "Тебя съел %s",
	["Respawn in %d"] = "Возрождение через %d",
	["You ate %s!"] = "Ты съел %s!",
	["Close"] = "Закрыть",
	["Buy"] = "Купить",
	["Max"] = "Макс",
	["Level"] = "Уровень",
	["Growth"] = "Рост",
	["Speed"] = "Скорость",
	["Magnet"] = "Притяжение",
	["Luck"] = "Удача",
	["grow faster"] = "растёшь быстрее",
	["move faster"] = "ездишь быстрее",
	["pull small things from further"] = "мелочь тянется издалека",
	["golden items more often"] = "золотые предметы чаще",
	["Spend Matter to grow faster. Collapsing keeps upgrades and Matter."] = "Трать Материю, чтобы расти быстрее. При Схлопывании апгрейды и Материя остаются.",
	["%d / %d found"] = "найдено %d / %d",
	["Claim"] = "Забрать",
	["need size %s"] = "нужен размер %s",
	["eaten %d"] = "съедено %d",
	["Reward at %d%%"] = "Награда за %d%%",
	["Shadows"] = "Тени",
	["Performance mode"] = "Режим производительности",
	["Hide other players"] = "Скрыть других игроков",
	["Sounds"] = "Звуки",
	["Music"] = "Музыка",
	["On"] = "Вкл",
	["Off"] = "Выкл",
	["Equip"] = "Надеть",
	["Unequip"] = "Снять",
	["Sell"] = "Продать",
	["Equipped %d / %d"] = "Надето %d / %d",
	["A golden %s appeared near %s! Need size %s"] = "Золотой %s появился у %s! Нужен размер %s",
	["%s ate the golden %s!"] = "%s съел золотой предмет: %s!",
	["the park"] = "парка",
	["the houses"] = "домов",
	["the shops"] = "магазинов",
	["the outskirts"] = "окраин",
	["the start"] = "старта",
	["the middle"] = "середины",
	["the edge"] = "края",
	["Trophy: %s +%d%% %s"] = "Трофей: %s +%d%% %s",
	["growth"] = "к росту",
	["speed"] = "к скорости",
	["Lock"] = "Замок",
	["Golden items give trophies. Wear up to %d."] = "Золотые предметы дают трофеи. Носить можно до %d.",
	["Coming soon (after publishing)"] = "Скоро (после публикации)",
	["Growth x2 for 15 min"] = "Рост ×2 на 15 минут",
	["x2 Matter forever"] = "×2 Материи навсегда",
	["Growth x2 for 1 hour"] = "Рост ×2 на 1 час",
	["Instant grow"] = "Мгновенный рост",
	["Matter pack"] = "Пачка Материи",
	["Starter Pack: Matter, Sparks trail, growth boost"] = "Стартовый набор: Материя, след Искры, буст роста",
	["Magnet: pulls small items in"] = "Магнит: притягивает мелочь",
	["Thanks for your purchase!"] = "Спасибо за покупку!",
	["VIP: +15% Matter, rainbow rim"] = "VIP: +15% Материи, радужный обод",
	["Code accepted!"] = "Код принят!",
	["Wrong or used code"] = "Неверный или уже использованный код",
	["Day %d"] = "День %d",
	["Biggest ever"] = "Самый большой",
	["Most Singularities"] = "Больше всех Сингулярностей",
	["Most kinds eaten"] = "Больше всех видов съедено",
	["Boost: x2 growth"] = "Буст: рост ×2",
	["Invite"] = "Позвать",
	["Leave party"] = "Выйти из тимы",
	["%s invites you to a party"] = "%s зовёт тебя в тиму",
	["Accept"] = "Принять",
	["Decline"] = "Отказаться",
	["Party: food is shared, growth x2"] = "Тима: еда общая, рост ×2 (до 4 игроков)",
	["Biggest"] = "Самые большие",
	["Furthest"] = "Дальше всех",
	["Collectors"] = "Коллекционеры",
	["Daily gift"] = "Ежедневный подарок",
	["Gifts"] = "Подарки",
	["Come back tomorrow"] = "Приходи завтра",
	["Enter code"] = "Введи код",
	["Redeem"] = "Активировать",
	["Skins"] = "Скины",
	["Trails"] = "Следы",
	["Passes"] = "Пропуски",
	["Boosts"] = "Бусты",
	["Codes"] = "Коды",
	["Owned"] = "Есть",
	["Wear"] = "Надеть",
	["Wearing"] = "Надет",
	["Collapse now? Size resets, you get %d Singularities (+%d%% growth forever)."] = "Схлопнуться? Размер обнулится, получишь %d Сингулярностей (+%d%% роста навсегда).",
	["Yes"] = "Да",
	["No"] = "Нет",
	["Loading..."] = "Загрузка...",
	["tip: small things are pulled into the hole from a bit further away"] = "совет: мелочь затягивает в дыру чуть издалека",
	["tip: invite a friend to a party to grow twice as fast"] = "совет: позови друга в пати и растите в 2 раза быстрее",
	["tip: golden items give a trophy with a bonus"] = "совет: золотые предметы дают трофей с бонусом",
	["tip: eat the whole city to go to the next world"] = "совет: съешь весь город, чтобы попасть в следующий мир",
}

local isRu: boolean? = nil

local function detect(): boolean
	if isRu ~= nil then
		return isRu
	end
	local id = ""
	if RunService:IsClient() then
		local ok, res = pcall(function()
			return LocalizationService.RobloxLocaleId
		end)
		id = if ok then res else ""
		local p = Players.LocalPlayer
		if p and p:GetAttribute("H_ForceLang") then
			id = p:GetAttribute("H_ForceLang")
		end
	end
	isRu = string.sub(string.lower(id), 1, 2) == "ru"
	return isRu
end

function Lang.t(text: string, ...): string
	local s = text
	if detect() and RU[text] then
		s = RU[text]
	end
	if select("#", ...) > 0 then
		return string.format(s, ...)
	end
	return s
end

function Lang.ru(): boolean
	return detect()
end

return Lang
