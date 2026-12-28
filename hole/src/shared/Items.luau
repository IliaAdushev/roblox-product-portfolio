-- Каталог видов предметов по мирам.
-- size: насколько большой должна быть дыра, чтобы съесть (≈ ширина предмета, studs мира).
-- value (рост) и coins (Материя) считаются из size, если не заданы.
-- respawn: через сколько секунд предмет вернётся.
-- zone: где встречается (WorldGen раскладывает по зонам).

local Items = {}

-- Материя за предмет: в Городе 3·размер^0.95 (крошка 1, дом ~120), дальше миры дают больше,
-- но умеренно (множитель мира), иначе в космосе числа улетают в триллионы
local WORLD_COINS = { City = 1, Region = 4, Continent = 10, Planet = 25, SolarSystem = 60, Galaxy = 150, Universe = 400 }
local function coinsFor(world: string, size: number): number
	if world == "City" then
		return math.max(1, math.floor(3 * size ^ 0.95 + 0.5))
	end
	return math.max(1, math.floor(3 * (size * 20) ^ 0.8 * (WORLD_COINS[world] or 1) + 0.5))
end

export type Kind = {
	id: string,
	world: string,
	name: string,
	category: string,
	size: number,
	value: number,
	coins: number,
	respawn: number,
	index: number,
	move: { type: string, r: number?, speed: number? }?,
}

-- движение (см. Motion.luau)
local WALK = { type = "wander", r = 1.6, speed = 0.8 }
local CRAWL = { type = "wander", r = 1.4, speed = 0.6 }
local SLOW = { type = "wander", r = 1.2, speed = 0.15 }
local HOP = { type = "hop", r = 1.5, speed = 1.0 }
local FLY = { type = "fly", r = 1.8, speed = 1.2 }
local WIGGLE = { type = "wiggle" }
local DRIVE = { type = "drive", r = 5, speed = 1.6 }

-- id, имя, категория, размер, [движение]
local CITY = {
	-- пикник: посуда, еда и вещи на покрывале
	{ "cheesecube", "Cheese Cube", "food", 0.25 },
	{ "salami", "Salami Slice", "food", 0.35 },
	{ "applesl", "Apple Slice", "food", 0.4 },
	{ "muffin", "Muffin", "food", 0.55 },
	{ "tartlet", "Tartlet", "food", 0.6 },
	{ "camembert", "Camembert", "food", 0.75 },
	{ "chickenleg", "Chicken Leg", "food", 0.75 },
	{ "croissant", "Croissant", "food", 0.8 },
	{ "bottle", "Lemonade Bottle", "stuff", 0.8 },
	{ "pear", "Pear", "food", 0.9 },
	{ "napkin", "Napkin", "stuff", 0.9 },
	{ "bowl_blue", "Bowl of Blueberries", "food", 0.9 },
	{ "cupstack", "Stack of Cups", "stuff", 0.7 },
	{ "jar", "Jar of Salad", "food", 1.0 },
	{ "knife", "Knife", "stuff", 1.0 },
	{ "bowl_straw", "Bowl of Strawberries", "food", 1.1 },
	{ "speaker", "Speaker", "stuff", 1.1 },
	{ "pitcher", "Pitcher of Juice", "stuff", 1.2 },
	{ "bouquet", "Bouquet", "stuff", 1.2 },
	{ "plate", "Plate", "stuff", 1.5 },
	{ "board", "Cutting Board", "stuff", 2.6 },
	{ "strawhat", "Straw Hat", "stuff", 2.8 },
	{ "rolledblanket", "Rolled Blanket", "stuff", 3.0 },
	{ "baguette", "Baguette", "food", 3.2 },
	-- пикник (0.04..0.25)
	{ "sugar", "Sugar Grain", "food", 0.04 },
	{ "crumb", "Bread Crumb", "food", 0.06 },
	{ "seed", "Sesame Seed", "food", 0.05 },
	{ "cheese", "Cheese Bit", "food", 0.1 },
	{ "sugarcube", "Sugar Cube", "food", 0.13 },
	{ "berry", "Blueberry", "food", 0.15 },
	{ "ant", "Ant", "bugs", 0.22, CRAWL },
	{ "grape", "Grape", "food", 0.2 },
	-- трава (0.3..1.2)
	{ "pebble", "Pebble", "nature", 0.3 },
	{ "ladybug", "Ladybug", "bugs", 0.35, CRAWL },
	{ "coin", "Coin", "stuff", 0.35 },
	{ "clover", "Clover", "nature", 0.4 },
	{ "tuft", "Grass Tuft", "nature", 0.6 },
	{ "cap", "Bottle Cap", "stuff", 0.4 },
	{ "candy", "Candy", "food", 0.45 },
	{ "leaf", "Leaf", "nature", 0.55 },
	{ "beetle", "Beetle", "bugs", 0.55, CRAWL },
	{ "strawberry", "Strawberry", "food", 0.5 },
	{ "snail", "Snail", "bugs", 0.7, SLOW },
	{ "mushroom", "Mushroom", "nature", 0.8 },
	{ "cookie", "Cookie", "food", 0.9 },
	{ "apple", "Apple", "food", 1.0 },
	-- парк (1.2..4)
	{ "cup", "Paper Cup", "stuff", 1.2 },
	{ "flower", "Flower", "nature", 1.3 },
	{ "duck", "Rubber Duck", "toys", 1.4 },
	{ "ball", "Ball", "toys", 1.6 },
	{ "sandwich", "Sandwich", "food", 1.5 },
	{ "book", "Book", "stuff", 1.9 },
	{ "toycar", "Toy Car", "toys", 2.0 },
	{ "shoe", "Sneaker", "stuff", 2.3 },
	{ "bucket", "Sand Bucket", "toys", 2.3 },
	{ "teddy", "Teddy Bear", "toys", 2.6 },
	{ "basket", "Picnic Basket", "stuff", 3.6 },
	{ "cat", "Cat", "animals", 3.2, WALK },
	{ "bush", "Bush", "nature", 3.8 },
	-- улица (4..13)
	{ "cone", "Traffic Cone", "street", 3.0 },
	{ "hydrant", "Hydrant", "street", 3.4 },
	{ "trash", "Trash Can", "street", 4.0 },
	{ "dog", "Dog", "animals", 4.2, WALK },
	{ "mailbox", "Mailbox", "street", 4.0 },
	{ "person", "Person", "people", 5.0, { type = "wander", r = 3, speed = 0.6 } },
	{ "lamp", "Street Lamp", "street", 4.5 },
	{ "bike", "Bicycle", "vehicles", 6.5 },
	{ "bench", "Bench", "street", 8.0 },
	{ "kiosk", "Ice Cream Cart", "street", 10 },
	-- город (13..50)
	{ "car", "Car", "vehicles", 15, DRIVE },
	{ "taxi", "Taxi", "vehicles", 15, DRIVE },
	{ "tree", "Tree", "nature", 16 },
	{ "van", "Van", "vehicles", 19, DRIVE },
	{ "fountain", "Fountain", "places", 26 },
	{ "truck", "Truck", "vehicles", 28, { type = "drive", r = 3, speed = 1.1 } },
	{ "bus", "Bus", "vehicles", 34, { type = "drive", r = 2.5, speed = 0.9 } },
	{ "playground", "Playground", "places", 36 },
	-- кварталы (50..130)
	{ "house", "House", "buildings", 48 },
	{ "shop", "Shop", "buildings", 58 },
	{ "apartment", "Apartments", "buildings", 72 },
	{ "gas", "Gas Station", "buildings", 85 },
	{ "school", "School", "buildings", 105 },
	-- окраины (130..250)
	{ "tower", "Office Tower", "buildings", 135 },
	{ "factory", "Factory", "buildings", 165 },
	{ "mall", "Mall", "buildings", 190 },
	{ "stadium", "Stadium", "buildings", 230 },
	-- новые: еда и мелочь
	{ "sprinkle", "Sprinkle", "food", 0.05 },
	{ "popcorn", "Popcorn", "food", 0.09 },
	{ "chip", "Potato Chip", "food", 0.12 },
	{ "marble", "Marble", "toys", 0.22 },
	{ "worm", "Worm", "bugs", 0.3, WIGGLE },
	{ "bee", "Bee", "bugs", 0.35, FLY },
	{ "spider", "Spider", "bugs", 0.4, CRAWL },
	{ "legobrick", "Toy Brick", "toys", 0.45 },
	{ "crayon", "Crayon", "stuff", 0.5 },
	{ "caterpillar", "Caterpillar", "bugs", 0.55, WIGGLE },
	{ "key", "Key", "stuff", 0.55 },
	{ "donut", "Donut", "food", 0.6 },
	{ "butterfly", "Butterfly", "bugs", 0.65, FLY },
	{ "lollipop", "Lollipop", "food", 0.7 },
	{ "sodacan", "Soda Can", "stuff", 0.8 },
	{ "pizza", "Pizza Slice", "food", 0.9 },
	{ "sunglasses", "Sunglasses", "stuff", 0.9 },
	{ "mouse", "Mouse", "animals", 1.0, WALK },
	{ "icecream", "Ice Cream Cone", "food", 1.0 },
	{ "burger", "Burger", "food", 1.1 },
	{ "frog", "Frog", "animals", 1.2, HOP },
	{ "banana", "Banana", "food", 1.2 },
	{ "phone", "Phone", "stuff", 1.3 },
	{ "hedgehog", "Hedgehog", "animals", 1.4, CRAWL },
	{ "sparrow", "Sparrow", "animals", 1.5, HOP },
	{ "watermelon", "Watermelon", "food", 1.7 },
	{ "squirrel", "Squirrel", "animals", 1.9, HOP },
	{ "gnome", "Garden Gnome", "stuff", 2.0 },
	{ "beachball", "Beach Ball", "toys", 2.1 },
	{ "chicken", "Chicken", "animals", 2.3, WALK },
	{ "rabbit", "Rabbit", "animals", 2.4, HOP },
	{ "flamingo", "Lawn Flamingo", "stuff", 2.6 },
	{ "guitar", "Guitar", "stuff", 3.4 },
	{ "skateboard", "Skateboard", "toys", 3.6 },
	{ "umbrella", "Beach Umbrella", "stuff", 3.8 },
	{ "noob", "Classic Noob", "people", 5.2, { type = "wander", r = 3, speed = 0.7 } },
	{ "scooter", "Scooter", "vehicles", 4.8 },
	{ "cart", "Shopping Cart", "street", 5.5 },
	{ "phonebooth", "Phone Booth", "street", 6.5 },
	{ "vending", "Vending Machine", "street", 7.0 },
	{ "busstop", "Bus Stop", "street", 11 },
	{ "police", "Police Car", "vehicles", 15.5, DRIVE },
	{ "icetruck", "Ice Cream Truck", "vehicles", 20, DRIVE },
	{ "statue", "Statue", "places", 22 },
	{ "firetruck", "Fire Truck", "vehicles", 30, { type = "drive", r = 3, speed = 1.2 } },
	{ "carousel", "Carousel", "places", 32 },
	{ "ferris", "Ferris Wheel", "places", 60 },
	{ "watertower", "Water Tower", "buildings", 75 },
}

-- Регион: внутренние размеры (на экране ×100). Дыра здесь от 2.5 до 250.
local REGION = {
	{ "rhay", "Haystack", "farm", 1.0 },
	{ "rcow", "Giant Cow Herd", "farm", 1.3 },
	{ "rcottage", "Cottage", "buildings", 1.6 },
	{ "rtinycity", "Your Old City", "special", 2.2 },
	{ "rbarn", "Barn", "farm", 2.6 },
	{ "rwindmill", "Windmill", "farm", 3.2 },
	{ "rpond", "Pond", "nature", 3.8 },
	{ "rgrove", "Grove", "nature", 4.5 },
	{ "rchurch", "Village Church", "buildings", 5.5 },
	{ "rfarm", "Farm", "farm", 7 },
	{ "rlighthouse", "Lighthouse", "buildings", 7.5 },
	{ "rbridge", "Bridge", "roads", 9 },
	{ "rtrain", "Train", "roads", 11 },
	{ "rcastle", "Castle", "buildings", 15 },
	{ "rvillage", "Village", "towns", 19 },
	{ "rlake", "Lake", "nature", 24 },
	{ "rforest", "Forest", "nature", 30 },
	{ "rhill", "Hill", "nature", 38 },
	{ "rwindfarm", "Wind Farm", "farm", 45 },
	{ "rharbor", "Harbor", "towns", 52 },
	{ "rtown", "Town", "towns", 65 },
	{ "rairport", "Airport", "towns", 80 },
	{ "rdam", "Dam", "roads", 95 },
	{ "rmountain", "Mountain", "nature", 125 },
	{ "rcity", "Big City", "towns", 170 },
	{ "rvalley", "Valley", "nature", 215 },
}


-- Континент, Планета, Солнечная система, Галактика, Вселенная (внутренние размеры, дыра 2.5 → 250)
local CONTINENT = {
	{ "ctown", "Town", "towns", 1.6 },
	{ "cfields", "Wheat Fields", "land", 2.4 },
	{ "cport", "Port City", "towns", 3.2 },
	{ "cforest", "Big Forest", "nature", 4.2 },
	{ "clake", "Great Lake", "water", 5.5 },
	{ "chills", "Green Hills", "land", 7 },
	{ "ccity", "City", "towns", 9 },
	{ "criver", "River Delta", "water", 12 },
	{ "cdesert", "Desert", "land", 15 },
	{ "cvolcano", "Volcano", "nature", 19 },
	{ "cmetro", "Metropolis", "towns", 24 },
	{ "cswamp", "Swamp", "nature", 30 },
	{ "cjungle", "Jungle", "nature", 38 },
	{ "cglacier", "Glacier", "nature", 48 },
	{ "ccanyon", "Great Canyon", "land", 60 },
	{ "cmountains", "Mountain Range", "land", 78 },
	{ "cmegacity", "Megacity", "towns", 100 },
	{ "csea", "Inland Sea", "water", 130 },
	{ "cplateau", "Plateau", "land", 165 },
	{ "ccountry", "Whole Country", "towns", 210 },
}
local PLANET = {
	{ "pcloud", "Cloud", "sky", 1.6 },
	{ "pisland", "Island", "land", 2.4 },
	{ "piceberg", "Iceberg", "ice", 3.2 },
	{ "pstorm", "Storm", "sky", 4.5 },
	{ "patoll", "Atoll", "land", 6 },
	{ "ppeninsula", "Peninsula", "land", 8.5 },
	{ "pbigisland", "Big Island", "land", 12 },
	{ "phurricane", "Hurricane", "sky", 16 },
	{ "parchipelago", "Archipelago", "land", 22 },
	{ "pdesert", "Great Desert", "land", 30 },
	{ "prainforest", "Rainforest", "land", 40 },
	{ "pice", "Ice Sheet", "ice", 52 },
	{ "prange", "Mountain Chain", "land", 68 },
	{ "psmallcont", "Small Continent", "land", 90 },
	{ "pcontinent", "Continent", "land", 125 },
	{ "pocean", "Ocean", "water", 170 },
	{ "psupercont", "Supercontinent", "land", 215 },
}
local SOLAR = {
	{ "sdebris", "Space Junk", "space", 1.2 },
	{ "sasteroid", "Asteroid", "space", 2.0 },
	{ "ssatellite", "Satellite", "space", 2.6 },
	{ "scomet", "Comet", "space", 3.4 },
	{ "sstation", "Space Station", "space", 4.5 },
	{ "smoonlet", "Moonlet", "moons", 6 },
	{ "sbigrock", "Huge Asteroid", "space", 8 },
	{ "smoon", "Moon", "moons", 11 },
	{ "smercury", "Mercury", "planets", 15 },
	{ "smars", "Mars", "planets", 20 },
	{ "svenus", "Venus", "planets", 26 },
	{ "searth", "Earth", "planets", 30 },
	{ "sneptune", "Neptune", "planets", 50 },
	{ "suranus", "Uranus", "planets", 60 },
	{ "ssaturn", "Saturn", "planets", 100 },
	{ "sjupiter", "Jupiter", "planets", 130 },
	{ "ssun", "The Sun", "stars", 210 },
}
local GALAXY = {
	{ "grock", "Rogue Planet", "planets", 1.4 },
	{ "gdwarf", "Red Dwarf", "stars", 2.2 },
	{ "gstar", "Yellow Star", "stars", 3.2 },
	{ "gbluestar", "Blue Star", "stars", 4.5 },
	{ "gpulsar", "Pulsar", "stars", 6 },
	{ "gsystem", "Star System", "stars", 8.5 },
	{ "gredgiant", "Red Giant", "stars", 12 },
	{ "gnebula", "Nebula", "clouds", 17 },
	{ "gcluster", "Star Cluster", "stars", 23 },
	{ "gblackhole", "Black Hole", "stars", 32 },
	{ "gpinknebula", "Pink Nebula", "clouds", 44 },
	{ "gglobular", "Globular Cluster", "stars", 60 },
	{ "gsupernova", "Supernova", "stars", 80 },
	{ "garm", "Spiral Arm", "galaxy", 120 },
	{ "gcore", "Galactic Core", "galaxy", 190 },
}
local UNIVERSE = {
	{ "udwarfgal", "Dwarf Galaxy", "galaxies", 1.6 },
	{ "uspiral", "Spiral Galaxy", "galaxies", 3 },
	{ "uelliptical", "Elliptical Galaxy", "galaxies", 5 },
	{ "uquasar", "Quasar", "galaxies", 8 },
	{ "uring", "Ring Galaxy", "galaxies", 12 },
	{ "ugroup", "Galaxy Group", "clusters", 18 },
	{ "ucluster", "Galaxy Cluster", "clusters", 28 },
	{ "ufilament", "Cosmic Filament", "web", 45 },
	{ "usuper", "Supercluster", "clusters", 70 },
	{ "uwall", "Great Wall", "web", 110 },
	{ "uweb", "Cosmic Web", "web", 170 },
	{ "uvoid", "The Great Void", "web", 260 },
	{ "ubigbang", "Echo of the Beginning", "web", 400 },
}

Items.list = {} :: { Kind }
Items.byId = {} :: { [string]: Kind }

local function respawnFor(size: number): number
	-- мелочь быстро, дома долго
	return math.clamp(20 + math.sqrt(size) * 10, 20, 180)
end

local function add(world: string, row)
	local id, name, category, size, move = row[1], row[2], row[3], row[4], row[5]
	local kind: Kind = {
		id = id,
		world = world,
		name = name,
		category = category,
		size = size,
		value = size * size,
		coins = coinsFor(world, size),
		respawn = respawnFor(size),
		index = #Items.list + 1,
		move = move,
	}
	table.insert(Items.list, kind)
	Items.byId[id] = kind
end

for _, row in CITY do
	add("City", row)
end
for _, row in REGION do
	add("Region", row)
end
for world, rows in { Continent = CONTINENT, Planet = PLANET, SolarSystem = SOLAR, Galaxy = GALAXY, Universe = UNIVERSE } do
	for _, row in rows do
		add(world, row)
	end
end
-- порядок list должен быть одинаковым на сервере и клиенте: сортируем по миру и размеру
table.sort(Items.list, function(a, b)
	if a.world ~= b.world then
		return a.world < b.world
	end
	if a.size ~= b.size then
		return a.size < b.size
	end
	return a.id < b.id
end)
for i, k in Items.list do
	k.index = i
end

local RU = {
	sugar = "Крупинка сахара", crumb = "Хлебная крошка", seed = "Кунжут", cheese = "Кусочек сыра",
	sugarcube = "Кубик сахара", berry = "Черника", ant = "Муравей", grape = "Виноградина",
	pebble = "Камешек", ladybug = "Божья коровка", coin = "Монетка", clover = "Клевер", tuft = "Пучок травы", cap = "Крышка",
	candy = "Конфета", leaf = "Листик", beetle = "Жук", strawberry = "Клубника", snail = "Улитка",
	mushroom = "Мухомор", cookie = "Печенье", apple = "Яблоко", cup = "Стаканчик", flower = "Цветок",
	duck = "Резиновая уточка", ball = "Мяч", sandwich = "Бутерброд", book = "Книга", toycar = "Машинка",
	shoe = "Кроссовок", bucket = "Ведёрко", teddy = "Плюшевый мишка", basket = "Корзинка для пикника",
	cat = "Кот", bush = "Куст", cone = "Конус", hydrant = "Гидрант", trash = "Урна", dog = "Собака",
	mailbox = "Почтовый ящик", person = "Человек", lamp = "Фонарь", bike = "Велосипед", bench = "Скамейка",
	kiosk = "Тележка с мороженым", car = "Машина", taxi = "Такси", tree = "Дерево", van = "Фургон",
	fountain = "Фонтан", truck = "Грузовик", bus = "Автобус", playground = "Детская площадка",
	house = "Дом", shop = "Магазин", apartment = "Многоэтажка", gas = "Заправка", school = "Школа",
	cheesecube = "Кубик сыра", salami = "Кружок колбасы", applesl = "Долька яблока", muffin = "Кекс",
	tartlet = "Тарталетка", camembert = "Камамбер", chickenleg = "Куриная ножка", croissant = "Круассан",
	bottle = "Бутылка лимонада", pear = "Груша", napkin = "Салфетка", bowl_blue = "Миска черники",
	cupstack = "Стопка стаканчиков", jar = "Банка салата", knife = "Нож", bowl_straw = "Миска клубники",
	speaker = "Колонка", pitcher = "Графин морса", bouquet = "Букет", plate = "Тарелка", board = "Разделочная доска",
	strawhat = "Соломенная шляпа", rolledblanket = "Свёрнутый плед", baguette = "Багет",
	tower = "Офисная башня", factory = "Завод", mall = "Торговый центр", stadium = "Стадион",
	sprinkle = "Посыпка", popcorn = "Попкорн", chip = "Чипс", marble = "Стеклянный шарик", worm = "Червяк",
	bee = "Пчела", spider = "Паучок", legobrick = "Кубик конструктора", crayon = "Мелок", caterpillar = "Гусеница",
	key = "Ключ", donut = "Пончик", butterfly = "Бабочка", lollipop = "Леденец", sodacan = "Банка газировки",
	pizza = "Кусок пиццы", sunglasses = "Солнечные очки", mouse = "Мышка", icecream = "Мороженое",
	burger = "Бургер", frog = "Лягушка", banana = "Банан", phone = "Телефон", hedgehog = "Ёжик",
	sparrow = "Воробей", watermelon = "Арбуз", squirrel = "Белка", gnome = "Садовый гном", beachball = "Пляжный мяч",
	chicken = "Курица", rabbit = "Кролик", flamingo = "Садовый фламинго", guitar = "Гитара", skateboard = "Скейтборд",
	umbrella = "Пляжный зонт", noob = "Классический нуб", scooter = "Самокат", cart = "Тележка из магазина",
	phonebooth = "Телефонная будка", vending = "Автомат с напитками", busstop = "Остановка", police = "Полицейская машина",
	icetruck = "Фургон мороженого", statue = "Статуя", firetruck = "Пожарная машина", carousel = "Карусель",
	ferris = "Колесо обозрения", watertower = "Водонапорная башня",
	rhay = "Стог сена", rcow = "Стадо великанских коров", rcottage = "Домик", rtinycity = "Твой бывший город",
	rbarn = "Амбар", rwindmill = "Мельница", rpond = "Пруд", rgrove = "Роща", rchurch = "Сельская церковь",
	rfarm = "Ферма", rlighthouse = "Маяк", rbridge = "Мост", rtrain = "Поезд", rcastle = "Замок",
	rvillage = "Деревня", rlake = "Озеро", rforest = "Лес", rhill = "Холм", rwindfarm = "Ветряки",
	rharbor = "Гавань", rtown = "Городок", rairport = "Аэропорт", rdam = "Плотина", rmountain = "Гора",
	rcity = "Большой город", rvalley = "Долина",
	ctown = "Город", cfields = "Пшеничные поля", cport = "Портовый город", cforest = "Большой лес",
	clake = "Великое озеро", chills = "Зелёные холмы", ccity = "Большой город", criver = "Дельта реки",
	cdesert = "Пустыня", cvolcano = "Вулкан", cmetro = "Мегаполис", cswamp = "Болото", cjungle = "Джунгли",
	cglacier = "Ледник", ccanyon = "Великий каньон", cmountains = "Горный хребет", cmegacity = "Гигаполис",
	csea = "Внутреннее море", cplateau = "Плато", ccountry = "Целая страна",
	pcloud = "Облако", pisland = "Остров", piceberg = "Айсберг", pstorm = "Гроза", patoll = "Атолл",
	ppeninsula = "Полуостров", pbigisland = "Большой остров", phurricane = "Ураган", parchipelago = "Архипелаг",
	pdesert = "Великая пустыня", prainforest = "Тропический лес", pice = "Ледяной щит", prange = "Горная цепь",
	psmallcont = "Маленький материк", pcontinent = "Материк", pocean = "Океан", psupercont = "Суперматерик",
	sdebris = "Космический мусор", sasteroid = "Астероид", ssatellite = "Спутник", scomet = "Комета",
	sstation = "Космическая станция", smoonlet = "Маленькая луна", sbigrock = "Огромный астероид", smoon = "Луна",
	smercury = "Меркурий", smars = "Марс", svenus = "Венера", searth = "Земля", sneptune = "Нептун",
	suranus = "Уран", ssaturn = "Сатурн", sjupiter = "Юпитер", ssun = "Солнце",
	grock = "Блуждающая планета", gdwarf = "Красный карлик", gstar = "Жёлтая звезда", gbluestar = "Голубая звезда",
	gpulsar = "Пульсар", gsystem = "Звёздная система", gredgiant = "Красный гигант", gnebula = "Туманность",
	gcluster = "Звёздное скопление", gblackhole = "Чёрная дыра", gpinknebula = "Розовая туманность",
	gglobular = "Шаровое скопление", gsupernova = "Сверхновая", garm = "Спиральный рукав", gcore = "Ядро галактики",
	udwarfgal = "Карликовая галактика", uspiral = "Спиральная галактика", uelliptical = "Эллиптическая галактика",
	uquasar = "Квазар", uring = "Кольцевая галактика", ugroup = "Группа галактик", ucluster = "Скопление галактик",
	ufilament = "Космическая нить", usuper = "Сверхскопление", uwall = "Великая стена", uweb = "Космическая паутина",
	uvoid = "Великая пустота", ubigbang = "Эхо начала",
}

function Items.displayName(kind: Kind): string
	local Lang = require(script.Parent.Lang)
	if Lang.ru() and RU[kind.id] then
		return RU[kind.id]
	end
	return kind.name
end

function Items.forWorld(world: string): { Kind }
	local out = {}
	for _, k in Items.list do
		if k.world == world then
			table.insert(out, k)
		end
	end
	return out
end

return Items
