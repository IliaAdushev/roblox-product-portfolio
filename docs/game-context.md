# Контекст проекта: Roblox-игра "DNA Beakers" (рабочее название)

Этот файл собран для передачи другому ИИ-ассистенту, чтобы он мог продолжить работу над проектом без потери контекста. Ниже: исходная концепция, текущая архитектура, весь актуальный код скриптов, что уже сделано, что планируется, и известные технические нюансы.

Игра пишется на Luau в Roblox Studio. Автор (пользователь) не программист, поэтому весь код пишет ассистент, а пользователь копирует его в Studio и тестирует. Автор общается по-русски.

---

## 1. Исходная концепция (оригинальный дизайн-документ автора)

Ниже дословно то, что автор описал в самом начале как суть игрового режима:

> Суть режима
> Все игроки на одном сервере охотятся за мензурками с ДНК животных. Из них получают животных, которые приносят пассивный доход, или смешивают их и создают мутантов со способностями. Мутанты помогают охотиться за новыми мензурками. Игроки конкурируют и могут воровать мензурки друг у друга.
>
> Основной цикл
> 1. Игрок покупает оружие сдерживания: сетку или транквилизатор.
> 2. Мензурки спавнятся на карте с заданным шансом, каждую охраняет босс.
> 3. Игрок станит босса, хватает мензурку и бежит на базу, где она сохраняется.
> 4. Если босс догнал и ударил, мензурка возвращается на своё место.
> 5. Другой игрок может выстрелить в носителя, застанить его и забрать мензурку. Босс тогда бежит за новым владельцем.
>
> Использование мензурок
> - Одна мензурка даёт обычное животное, которое приносит деньги пассивно, каждую секунду.
> - Можно смешать до 3 мензурок. Пропорции задаются ползунками, в сумме 100%.
> - У каждой комбинации ДНК свой пул мутантов. У каждого мутанта есть идеальная пропорция и базовый шанс. Чем ближе микс к ней, тем выше шанс выпадения.
> - Самый редкий мутант выпадает только около 50/50, шанс примерно 1%.
> - Мутанты получают особые способности, которые помогают против боссов.
> - Мензурки при использовании и смешивании пропадают навсегда.
> - Две редкости: у самой ДНК на карте и у мутанта при смешивании.
>
> PvP
> - Мензурки общие для сервера, игроки борются за них.
> - Кража на бегу через оружие сдерживания.
> - Мензурки на базе защищены. Рейды чужих баз только за робуксы.
>
> Прокачка и траты денег
> - Улучшение базы: больше слотов для хранения мутантов и животных.
> - Покупка и улучшение оружия сдерживания.
> - Эволюция мобов: за деньги животных и мутантов можно улучшать, чтобы они приносили больше дохода и получали более сильные способности.
>
> Монетизация
> - VIP-пасс с множителем дохода.
> - Покупка внутриигровой валюты.
> - Донатное оружие сдерживания.
> - Крутка мензурок: платный шанс на случайную мензурку.
>
> Заметки
> - Донатное оружие лучше делать не строго сильнее бесплатного, а с другим стилем или косметикой, иначе PvP превратится в pay-to-win.
> - Для платной крутки Роблокс, насколько знаю, требует показывать шансы, проверь правила до релиза.
> - Лимит слотов на базе делает выбор осмысленным: слабый, но доходный или сильный, но редкий.
>
> Ещё не решено
> - Способности мутантов.
> - Частота респавна и редкость мензурок.
> - Отличия боссов друг от друга.
> - Защита от рейдов: кулдаун, щит после кражи.

**Важно:** это первоначальный замысел целиком. Реализовано пока только начало основного цикла (пункты 1-4 выше, частично 5). Мутанты, животные, пассивный доход, смешивание, прокачка базы, монетизация — всё это ещё не начато (см. раздел "Что не сделано").

---

## 2. Текущая структура карты

Карта строится процедурно скриптами при старте сервера (`for i=1,BaseCount` и т.д.), всё генерируется в коде, никаких заранее расставленных моделей в Explorer нет.

Кольца от центра наружу:
1. **Center (безопасная зона)**, радиус 0-300. Мощёная площадь в стиле старинного восточного базара: брусчатка, кирпичная рыночная площадь, кольцевая дорожка-бульвар, рыночные прилавки-повозки торговцев с полосатыми навесами, старинные фонари с подвесными лампами. В самом центре площади стоит большая декоративная ДНК-машина ("смеситель"). По кругу на радиусе 200 расположены 6 баз игроков (загоны).
2. **Zone1 (огород)**, радиус 300-552. Тематика: гигантский огород-переросток. Рельеф сделан через настоящий Terrain (волнистые холмы, не плоский), гигантские овощи (морковь, кукуруза, капуста, свёкла — часть лежит, часть торчит из земли), холмы из сена и травы, тюки сена, бочки, декоративные пугала, земля разных оттенков (грязь, трава). Здесь же обитают обычные мобы (морковь, помидор, тыква) и один босс (живое пугало).
3. Дальше зон пока нет, но архитектура на них рассчитана (см. ниже).

Дороги: от площади к границе безопасной зоны идут 6 дорог (по одной в проходе между базами), мощёные, с плавным сужением, за границей зоны превращаются в заросшую тропинку и постепенно растворяются в траве/земле следующей зоны.

---

## 3. Список скриптов и их назначение

### ServerScriptService (обычные Script)
| Скрипт | Назначение |
|---|---|
| `MapBuilder` | Строит всю карту: зоны-кольца, площадь, дороги, прилавки торговцев, таблички, базы игроков (сами платформы). Даёт глобальную функцию `_G.GetZoneAt(position)` — возвращает имя зоны по координатам. |
| `BaseManager` | Выдаёт игроку свободную базу при заходе, точку возрождения, табличку с аватаром и ником над базой. |
| `BasePen` | Строит визуал загона на каждой базе (покосившийся забор, гвозди, грязь, земля) поверх платформы, которую создал MapBuilder. |
| `GardenBuilder` | Строит зону Zone1 целиком: рельеф через Terrain, овощи, декор (холмы, тюки, бочки, пугала-декорации), траву. |
| `BossManager` | Спавнит и анимирует боссов (сейчас один вид — Пугало), поведение блуждания/погони/энрейджа/возврата на точку старта погони. |
| `MobManager` | То же самое для обычных мобов (морковь, помидор, тыква), 10 штук каждого вида. |
| `MoneyManager` | Деньги игрока, сохранение через DataStore (Money, Beakers, Weapons), API `_G.Money`. |
| `WeaponShop` | Магазин оружия у прилавка "Торговец оружия": каталог через GUI, покупка сетки, сохранение купленного оружия и повторная выдача при заходе. |
| `CombatManager` | Вся боевая логика: стан сеткой, мензурки (спавн, подбор, ношение, доставка в сейф-зону), погоня, энрейдж, поимка, начисление денег. Центральный модуль игры. |
| `MixerBuilder` | Строит декоративную ДНК-машину ("смеситель") в центре площади. Пока чистый визуал, без функций. |
| `TestSpeed` | Вспомогательный тестовый скрипт, ускоряет WalkSpeed игрока в 2 раза для быстрого тестирования. Можно выключить флагом `ENABLED = false`. |

### ReplicatedStorage
| Объект | Тип | Назначение |
|---|---|---|
| `NetModel` | ModuleScript | Строит 3D-модель сетки (верёвочная сеть с деревянными ручками и грузиками), используется и для сетки в руках, и для летящей, и для нетбилдера на мобе. |
| `FireNet` | RemoteEvent | Клиент → сервер: игрок кликнул, куда бросить сетку. Создаётся кодом в CombatManager. |
| `NetFX` | RemoteEvent | Сервер → все клиенты: сообщает, что кто-то бросил сетку (для анимации и визуала полёта). Создаётся в CombatManager. |
| `WeaponShopRemote` | RemoteEvent | Клиент ↔ сервер: открытие каталога оружия и покупка. Создаётся в WeaponShop. |

### StarterPlayerScripts (LocalScript)
| Скрипт | Назначение |
|---|---|
| `MoneyUI` | Интерфейс денег в левом нижнем углу экрана, с анимацией изменения суммы. |
| `WeaponShopUI` | GUI-окно каталога оружия у торговца (открывается по ProximityPrompt). |
| `NetAnimation` | Вся клиентская визуализация боевой системы: поза с сеткой в руках (через настоящие Roblox-анимации, KeyframeSequence + Animator), анимация броска, полёт сетки, накрытие оглушённого моба сетью. |
| `NetTool` | Ловит клик мыши/тач, когда в руках сетка, отправляет прицельную точку на сервер через FireNet. |
| `MixerAnimation` | Анимирует декоративные детали ДНК-машины на клиенте (вращение шестерёнок, спирали ДНК, поршни, мигающие лампочки, частицы). |

---

## 4. Полный код скриптов (актуальные версии)

### 4.1 MapBuilder (ServerScriptService, Script)

```lua
local Workspace = game:GetService("Workspace")

local CONFIG = {
	BaseCount = 6,
	BaseRingRadius = 200,
	BaseSize = 70,

	CityGroundRadius = 288,
	CityGroundColor = Color3.fromRGB(176, 160, 132),
	CityGroundMaterial = Enum.Material.Cobblestone,

	PlazaRadius = 80,
	PlazaBorder = 6,
	PlazaColor = Color3.fromRGB(168, 106, 80),
	PlazaMaterial = Enum.Material.Brick,
	PlazaBorderColor = Color3.fromRGB(122, 108, 92),
	PlazaAccentRadius = 58,
	PlazaAccentWidth = 4,
	PlazaAccentColor = Color3.fromRGB(208, 190, 150),
	MedallionRadius = 26,
	MedallionColor = Color3.fromRGB(110, 104, 94),

	BoulevardRadius = 122,
	BoulevardWidth = 8,
	BoulevardColor = Color3.fromRGB(140, 124, 104),

	RoadWidth = 24,
	RoadEnd = 300,
	RoadSliceLength = 4,
	RoadFlareLength = 35,
	RoadFlareExtra = 14,
	RoadTaperLength = 60,
	RoadEndWidth = 8,
	RoadShoulder = 5,
	RoadColor = Color3.fromRGB(112, 102, 92),
	RoadMaterial = Enum.Material.Cobblestone,
	RoadTailColor = Color3.fromRGB(130, 100, 60),
	SidewalkColor = Color3.fromRGB(168, 142, 104),
	SidewalkMaterial = Enum.Material.Ground,
	CurbColor = Color3.fromRGB(150, 142, 128),
	LaneMarks = false,
	LaneColor = Color3.fromRGB(236, 230, 196),

	RoadOvergrowLength = 70,
	RoadOvergrowGaps = 0.55,
	RoadWander = 6,
	TrailFadeColor = Color3.fromRGB(92, 64, 42),
	OvergrowGrassColor = Color3.fromRGB(98, 170, 72),

	PathWidth = 10,
	PathColor = Color3.fromRGB(132, 104, 74),
	PathMaterial = Enum.Material.Ground,

	Lamps = true,
	LampHeight = 11,
	LampRadii = {140, 175, 210, 245},
	PlazaLamps = 8,
	LampLights = false,
	LampWood = Color3.fromRGB(74, 52, 36),
	LampMetal = Color3.fromRGB(44, 42, 46),
	LampGlow = Color3.fromRGB(255, 214, 130),

	StationRadius = 45,
	StallWidth = 16,
	StallDepth = 10,
	StallFrontHeight = 8.4,
	StallBackHeight = 10.4,
	CanopyStripes = 8,
	CanopyCream = Color3.fromRGB(236, 224, 196),
	StallWheels = true,

	SignWidth = 5,
	SignLength = 5,
	SignTilt = 18,
	SignSide = 1,
	SignOffset = 7,

	Zones = {
		{Name = "Center", Inner = 0,   Outer = 300, Color = Color3.fromRGB(120, 104, 86), Material = Enum.Material.Cobblestone},
		{Name = "Zone1",  Inner = 300, Outer = 552, Color = Color3.fromRGB(92, 64, 42),  Material = Enum.Material.Ground},
	},

	Stations = {
		{Name = "WeaponTrader",    Label = "Торговец оружия",       Color = Color3.fromRGB(200, 70, 60),
			Goods = {Color3.fromRGB(150, 150, 158), Color3.fromRGB(120, 80, 50), Color3.fromRGB(190, 60, 50)}},
		{Name = "EquipmentTrader", Label = "Продавец экипировки",   Color = Color3.fromRGB(80, 160, 80),
			Goods = {Color3.fromRGB(140, 100, 60), Color3.fromRGB(90, 130, 70), Color3.fromRGB(200, 170, 100)}},
		{Name = "MutantTrader",    Label = "Торговец мутантов",     Color = Color3.fromRGB(140, 84, 200),
			Goods = {Color3.fromRGB(150, 90, 220), Color3.fromRGB(110, 200, 90), Color3.fromRGB(230, 120, 170)}},
		{Name = "FusionMachine",   Label = "Соединительная машина", Color = Color3.fromRGB(60, 170, 170),
			Goods = {Color3.fromRGB(70, 200, 200), Color3.fromRGB(240, 240, 250), Color3.fromRGB(120, 170, 230)}},
		{Name = "DonateShop",      Label = "Донат магазин",         Color = Color3.fromRGB(226, 180, 50),
			Goods = {Color3.fromRGB(240, 200, 60), Color3.fromRGB(250, 235, 150), Color3.fromRGB(220, 130, 40)}},
	},
}

local GROUND_Y = 0.72

local mapFolder = Instance.new("Folder")
mapFolder.Name = "Map"
mapFolder.Parent = Workspace

local function smoothstep(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function tint(color, amount)
	return Color3.new(
		math.clamp(color.R * (1 + amount), 0, 1),
		math.clamp(color.G * (1 + amount), 0, 1),
		math.clamp(color.B * (1 + amount), 0, 1)
	)
end

local function makeDisc(name, radius, y, color, material)
	local disc = Instance.new("Part")
	disc.Name = name
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.Size = Vector3.new(1, radius * 2, radius * 2)
	disc.CFrame = CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90))
	disc.Color = color
	disc.Material = material
	disc.TopSurface = Enum.SurfaceType.Smooth
	disc.Parent = mapFolder
	return disc
end

local function makeRing(name, radius, width, top, color, material)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = mapFolder

	local n = math.ceil(2 * math.pi * radius / 8)
	local dTheta = 2 * math.pi / n
	local chord = 2 * radius * math.sin(dTheta / 2)
	for i = 0, n - 1 do
		local th = (i + 0.5) * dTheta
		local pos = Vector3.new(math.cos(th) * radius, top - 0.1, math.sin(th) * radius)
		local tangent = Vector3.new(-math.sin(th), 0, math.cos(th))

		local part = Instance.new("Part")
		part.Name = "Tile"
		part.Anchored = true
		part.Size = Vector3.new(width, 0.2, chord + 0.8)
		part.CFrame = CFrame.lookAt(pos, pos + tangent)
		part.Color = color
		part.Material = material
		part.TopSurface = Enum.SurfaceType.Smooth
		part.Parent = folder
	end
end

local function makeStrip(name, angle, fromRadius, toRadius, width, y, color, material)
	local length = toRadius - fromRadius
	local mid = (fromRadius + toRadius) / 2
	local pos = Vector3.new(math.cos(angle) * mid, y, math.sin(angle) * mid)

	local strip = Instance.new("Part")
	strip.Name = name
	strip.Anchored = true
	strip.Size = Vector3.new(width, 0.2, length)
	strip.CFrame = CFrame.lookAt(pos, Vector3.new(0, y, 0))
	strip.Color = color
	strip.Material = material
	strip.TopSurface = Enum.SurfaceType.Smooth
	strip.Parent = mapFolder
	return strip
end

local function makeLamp(parent, pos, armDir)
	local h = CONFIG.LampHeight
	local model = Instance.new("Model")
	model.Name = "Lamp"
	model.Parent = parent

	local function piece(name, shape, size, cf, color, material, collide)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = collide
		p.Shape = shape
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = material
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local upright = CFrame.Angles(0, 0, math.rad(90))
	local Block, Cyl = Enum.PartType.Block, Enum.PartType.Cylinder

	piece("Foot", Cyl, Vector3.new(1.6, 2.8, 2.8), CFrame.new(pos + Vector3.new(0, 0.8, 0)) * upright,
		Color3.fromRGB(120, 112, 100), Enum.Material.Cobblestone, false)
	piece("Pole", Cyl, Vector3.new(h, 0.9, 0.9), CFrame.new(pos + Vector3.new(0, h / 2, 0)) * upright,
		CONFIG.LampWood, Enum.Material.Wood, true)

	local armY = h - 0.6
	local armStart = pos + Vector3.new(0, armY, 0)
	piece("Arm", Block, Vector3.new(0.45, 0.45, 3.6), CFrame.lookAt(armStart + armDir * 1.6, armStart + armDir * 3.6),
		CONFIG.LampMetal, Enum.Material.Metal, false)

	local tip = armStart + armDir * 3.2
	piece("Chain", Block, Vector3.new(0.15, 1.2, 0.15), CFrame.new(tip + Vector3.new(0, -0.6, 0)),
		CONFIG.LampMetal, Enum.Material.Metal, false)
	piece("LanternCap", Block, Vector3.new(2.1, 0.35, 2.1), CFrame.new(tip + Vector3.new(0, -1.35, 0)),
		CONFIG.LampMetal, Enum.Material.Metal, false)
	local glass = piece("LanternGlass", Block, Vector3.new(1.5, 2.0, 1.5), CFrame.new(tip + Vector3.new(0, -2.5, 0)),
		CONFIG.LampGlow, Enum.Material.Neon, false)
	piece("LanternBase", Block, Vector3.new(1.9, 0.3, 1.9), CFrame.new(tip + Vector3.new(0, -3.65, 0)),
		CONFIG.LampMetal, Enum.Material.Metal, false)

	if CONFIG.LampLights then
		local light = Instance.new("PointLight")
		light.Range = 40
		light.Brightness = 1.5
		light.Color = CONFIG.LampGlow
		light.Parent = glass
	end
end

local function makeStall(parent, info, index, dir)
	local rng = Random.new(700 + index)
	local W, D = CONFIG.StallWidth, CONFIG.StallDepth
	local Hf, Hb = CONFIG.StallFrontHeight, CONFIG.StallBackHeight

	local groundPos = dir * CONFIG.StationRadius + Vector3.new(0, GROUND_Y, 0)
	local base = CFrame.lookAt(groundPos, groundPos - dir)

	local model = Instance.new("Model")
	model.Name = info.Name
	model.Parent = parent

	local Block, Cyl, Ball = Enum.PartType.Block, Enum.PartType.Cylinder, Enum.PartType.Ball
	local upright = CFrame.Angles(0, 0, math.pi / 2)

	local function part(name, shape, size, localCF, color, material, collide)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = collide
		p.Shape = shape
		p.Size = size
		p.CFrame = base * localCF
		p.Color = color
		p.Material = material
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local WOOD = Color3.fromRGB(112, 78, 48)
	local WICKER = Color3.fromRGB(196, 156, 88)

	local counterZ = -D / 2 + 2.6
	local counter = part("Counter", Block, Vector3.new(W - 1, 3.2, 4.4), CFrame.new(0, 1.6, counterZ),
		tint(WOOD, -0.05), Enum.Material.Wood, true)
	model.PrimaryPart = counter
	part("CounterTop", Block, Vector3.new(W - 0.4, 0.3, 4.8), CFrame.new(0, 3.35, counterZ),
		tint(WOOD, 0.12), Enum.Material.Wood, false)
	part("Cloth", Block, Vector3.new(W - 0.6, 2.4, 0.25), CFrame.new(0, 2.0, counterZ - 2.3),
		info.Color, Enum.Material.Fabric, false)

	if CONFIG.StallWheels then
		for _, sx in ipairs({-1, 1}) do
			part("Wheel", Cyl, Vector3.new(0.5, 4, 4), CFrame.new(sx * (W / 2 + 0.1), 2, counterZ),
				tint(WOOD, -0.15), Enum.Material.Wood, false)
			part("Hub", Cyl, Vector3.new(0.8, 1.2, 1.2), CFrame.new(sx * (W / 2 + 0.4), 2, counterZ),
				CONFIG.LampMetal, Enum.Material.Metal, false)
		end
	end

	for _, sx in ipairs({-1, 1}) do
		part("PostFront", Block, Vector3.new(0.7, Hf, 0.7), CFrame.new(sx * (W / 2 - 0.5), Hf / 2, -D / 2 + 0.5),
			tint(WOOD, -0.1), Enum.Material.Wood, true)
		part("PostBack", Block, Vector3.new(0.7, Hb, 0.7), CFrame.new(sx * (W / 2 - 0.5), Hb / 2, D / 2 - 0.5),
			tint(WOOD, -0.1), Enum.Material.Wood, true)
	end

	part("Backdrop", Block, Vector3.new(W - 1.4, Hb - 3.2, 0.2), CFrame.new(0, 3 + (Hb - 3.2) / 2, D / 2 - 0.4),
		tint(info.Color, -0.35), Enum.Material.Fabric, false)

	local slope = math.atan2(Hb - Hf, D - 1)
	local len = math.sqrt((D - 1) ^ 2 + (Hb - Hf) ^ 2) + 3
	local canopyLocal = CFrame.new(0, (Hf + Hb) / 2 + 0.25, 0) * CFrame.Angles(-slope, 0, 0)
	local n = CONFIG.CanopyStripes
	local totalW = W + 3
	local sw = totalW / n
	for i = 1, n do
		local cx = -totalW / 2 + (i - 0.5) * sw
		local col = (i % 2 == 1) and info.Color or CONFIG.CanopyCream
		part("Canopy", Block, Vector3.new(sw + 0.02, 0.35, len), canopyLocal * CFrame.new(cx, 0, 0),
			col, Enum.Material.Fabric, false)
		local front = canopyLocal:PointToWorldSpace(Vector3.new(cx, 0, -len / 2))
		part("Fringe", Block, Vector3.new(sw + 0.02, 1.3, 0.2), CFrame.new(front + Vector3.new(0, -0.8, 0)),
			col, Enum.Material.Fabric, false)
	end

	local tableTop = 3.5
	for _, bx in ipairs({-4.6, 0, 4.6}) do
		part("Basket", Cyl, Vector3.new(1.6, 3.2, 3.2), CFrame.new(bx, tableTop + 0.8, counterZ) * upright,
			WICKER, Enum.Material.Wood, false)
		part("BasketRim", Cyl, Vector3.new(0.25, 3.5, 3.5), CFrame.new(bx, tableTop + 1.6, counterZ) * upright,
			tint(WICKER, -0.25), Enum.Material.Wood, false)
		for _ = 1, 5 do
			local d = rng:NextNumber(1.0, 1.5)
			local goods = info.Goods[rng:NextInteger(1, #info.Goods)]
			part("Goods", Ball, Vector3.new(d, d, d),
				CFrame.new(bx + rng:NextNumber(-0.8, 0.8), tableTop + 1.6 + d * 0.35, counterZ + rng:NextNumber(-0.8, 0.8)),
				tint(goods, rng:NextNumber(-0.1, 0.1)), Enum.Material.SmoothPlastic, false)
		end
	end

	for _, sx in ipairs({-1, 1}) do
		local cx = sx * (W / 2 + 2.8)
		part("Crate", Block, Vector3.new(3.4, 3, 3.4),
			CFrame.new(cx, 1.5, 1.5) * CFrame.Angles(0, math.rad(rng:NextNumber(-20, 20)), 0),
			tint(WOOD, rng:NextNumber(-0.1, 0.1)), Enum.Material.Wood, true)
	end
	part("Crate", Block, Vector3.new(2.4, 2.2, 2.4),
		CFrame.new(W / 2 + 2.8, 4.1, 1.5) * CFrame.Angles(0, math.rad(rng:NextNumber(-25, 25)), 0),
		tint(WOOD, 0.08), Enum.Material.Wood, true)

	part("Rug", Block, Vector3.new(W - 2, 0.12, 4.6), CFrame.new(0, 0.06, -D / 2 - 3.3),
		tint(info.Color, -0.25), Enum.Material.Fabric, false)
	part("RugInner", Block, Vector3.new(W - 3.6, 0.14, 3.2), CFrame.new(0, 0.07, -D / 2 - 3.3),
		CONFIG.CanopyCream, Enum.Material.Fabric, false)

	return model
end

local function makeRoad(name, angle)
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local perp = Vector3.new(-dir.Z, 0, dir.X)
	local rng = Random.new(math.floor(angle * 1000) + 7)
	local phase = rng:NextNumber(0, math.pi * 2)

	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = mapFolder

	local border = CONFIG.RoadEnd
	local startR = CONFIG.PlazaRadius - 6
	local endR = border + CONFIG.RoadOvergrowLength
	local taperStart = border - CONFIG.RoadTaperLength
	local dirtDone = border + 15
	local n = 0

	local function topAt(r)
		if r <= border then
			return 0.68
		end
		return 0.68 - 0.15 * smoothstep((r - border) / 30)
	end

	local function slice(sliceName, mid, lateral, len, width, top, color, material)
		local y = top - 0.1
		local pos = dir * mid + perp * lateral + Vector3.new(0, y, 0)
		local part = Instance.new("Part")
		part.Name = sliceName
		part.Anchored = true
		part.Size = Vector3.new(width, 0.2, len)
		part.CFrame = CFrame.lookAt(pos, pos - dir)
		part.Color = color
		part.Material = material
		part.TopSurface = Enum.SurfaceType.Smooth
		part.Parent = folder
	end

	local function tuft(mid, lateral, top)
		n += 1
		local size = rng:NextNumber(1.2, 3.4)
		local pos = dir * (mid + rng:NextNumber(-2, 2)) + perp * lateral
		local y = top + 0.03 + (n % 5) * 0.004
		local part = Instance.new("Part")
		part.Name = "Overgrowth"
		part.Shape = Enum.PartType.Cylinder
		part.Anchored = true
		part.CanCollide = false
		part.Size = Vector3.new(0.1, size, size)
		part.CFrame = CFrame.new(pos.X, y, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
		part.Color = CONFIG.OvergrowGrassColor:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.18))
		part.Material = Enum.Material.Grass
		part.TopSurface = Enum.SurfaceType.Smooth
		part.Parent = folder
	end

	local r = startR
	while r < endR do
		local nextR = math.min(r + CONFIG.RoadSliceLength, endR)
		local mid = (r + nextR) / 2
		local len = (nextR - r) + 0.1

		local flare = 1 - smoothstep((mid - CONFIG.PlazaRadius) / CONFIG.RoadFlareLength)
		local width = CONFIG.RoadWidth + CONFIG.RoadFlareExtra * flare
		local tailT = smoothstep((mid - taperStart) / (dirtDone - taperStart))
		width = width + (CONFIG.RoadEndWidth - width) * tailT

		local fadeT = smoothstep((mid - (border - 10)) / (endR - border + 10))
		local rag = smoothstep((mid - border) / 20)
		width = width * (1 - 0.55 * fadeT)
		width = width * (1 + rag * rng:NextNumber(-0.25, 0.25))

		local lateral = math.sin(mid * 0.07 + phase) * CONFIG.RoadWander * fadeT
			+ rng:NextNumber(-0.5, 0.5) * rag

		local top = topAt(mid)

		local roadColor = CONFIG.RoadColor:Lerp(CONFIG.RoadTailColor, tailT):Lerp(CONFIG.TrailFadeColor, fadeT)
		local shoulderColor = CONFIG.SidewalkColor:Lerp(CONFIG.RoadTailColor, tailT):Lerp(CONFIG.TrailFadeColor, fadeT)
		local material = CONFIG.RoadMaterial
		if tailT > 0.5 then material = Enum.Material.Ground end
		if fadeT > 0.6 then material = Enum.Material.Ground end
		local shoulderMaterial = (tailT < 0.35) and CONFIG.SidewalkMaterial or Enum.Material.Ground

		local gap = (mid > border + 10) and (rng:NextNumber() < fadeT * fadeT * CONFIG.RoadOvergrowGaps)

		if not gap then
			local shoulder = CONFIG.RoadShoulder * (1 - fadeT)
			slice("Shoulder", mid, lateral, len, width + shoulder * 2, top - 0.04, shoulderColor, shoulderMaterial)
			slice("Road", mid, lateral, len, width, top, roadColor, material)

			if tailT < 0.03 and mid > CONFIG.PlazaRadius + 10 then
				for _, side in ipairs({-1, 1}) do
					slice("Curb", mid, lateral + side * (width / 2 + 0.3), len, 0.6, top + 0.05,
						CONFIG.CurbColor, Enum.Material.Cobblestone)
				end
			end
		end

		if fadeT > 0.05 then
			local count = math.floor(fadeT * 3 + rng:NextNumber())
			for _ = 1, count do
				tuft(mid, lateral + rng:NextNumber(-0.5, 0.5) * (width + 2), top)
			end
		end

		r = nextR
	end

	if CONFIG.LaneMarks then
		local d = CONFIG.PlazaRadius + CONFIG.RoadFlareLength + 10
		while d < taperStart - 5 do
			slice("LaneMark", d, 0, 7, 0.8, 0.71, CONFIG.LaneColor, Enum.Material.SmoothPlastic)
			d += 14
		end
	end

	if CONFIG.Lamps then
		local off = CONFIG.RoadWidth / 2 + CONFIG.RoadShoulder * 0.6
		for _, lr in ipairs(CONFIG.LampRadii) do
			for _, side in ipairs({-1, 1}) do
				local p = dir * lr + perp * (side * off)
				makeLamp(folder, Vector3.new(p.X, 0.64, p.Z), -perp * side)
			end
		end
	end
end

for i = #CONFIG.Zones, 1, -1 do
	local zone = CONFIG.Zones[i]
	makeDisc(zone.Name, zone.Outer, 0.2 - 0.1 * i, zone.Color, zone.Material)
end

makeDisc("CityGround", CONFIG.CityGroundRadius, 0.13, CONFIG.CityGroundColor, CONFIG.CityGroundMaterial)

if CONFIG.BoulevardRadius > 0 then
	makeRing("Boulevard", CONFIG.BoulevardRadius, CONFIG.BoulevardWidth, 0.66,
		CONFIG.BoulevardColor, Enum.Material.Cobblestone)
end

makeDisc("PlazaBorder", CONFIG.PlazaRadius + CONFIG.PlazaBorder, 0.16,
	CONFIG.PlazaBorderColor, Enum.Material.Cobblestone)
makeDisc("Plaza", CONFIG.PlazaRadius, 0.22, CONFIG.PlazaColor, CONFIG.PlazaMaterial)
makeRing("PlazaAccent", CONFIG.PlazaAccentRadius, CONFIG.PlazaAccentWidth, 0.75,
	CONFIG.PlazaAccentColor, Enum.Material.Cobblestone)
makeDisc("PlazaMedallion", CONFIG.MedallionRadius, 0.25, CONFIG.MedallionColor, Enum.Material.Slate)

local step = 360 / CONFIG.BaseCount
for i = 1, CONFIG.BaseCount do
	local angle = math.rad(step * (i - 1) + step / 2)
	makeRoad("Road" .. i, angle)
end

local baseInnerEdge = CONFIG.BaseRingRadius - CONFIG.BaseSize / 2
for i = 1, CONFIG.BaseCount do
	local angle = math.rad(step * (i - 1))
	makeStrip("BasePath" .. i, angle, CONFIG.PlazaRadius, baseInnerEdge, CONFIG.PathWidth,
		0.6, CONFIG.PathColor, CONFIG.PathMaterial)
end

local spawn = Instance.new("SpawnLocation")
spawn.Name = "MainSpawn"
spawn.Anchored = true
spawn.Size = Vector3.new(16, 1, 16)
spawn.Position = Vector3.new(0, 1.25, 0)
spawn.Neutral = true
spawn.Parent = mapFolder

if CONFIG.Lamps and CONFIG.PlazaLamps > 0 then
	local lampsFolder = Instance.new("Folder")
	lampsFolder.Name = "PlazaLamps"
	lampsFolder.Parent = mapFolder

	local lampStep = 360 / CONFIG.PlazaLamps
	for i = 1, CONFIG.PlazaLamps do
		local a = math.rad(lampStep * (i - 1) + lampStep / 2)
		local r = CONFIG.PlazaRadius - 6
		makeLamp(lampsFolder, Vector3.new(math.cos(a) * r, 0.72, math.sin(a) * r),
			Vector3.new(-math.cos(a), 0, -math.sin(a)))
	end
end

local function makeAFrame(parent, info, cf)
	local model = Instance.new("Model")
	model.Name = info.Name .. "Sign"
	model.Parent = parent

	local W, L = CONFIG.SignWidth, CONFIG.SignLength
	local a = math.rad(CONFIG.SignTilt)
	local H = L * math.cos(a)
	local spread = L * math.sin(a)

	local function panel(side)
		local center = cf * CFrame.new(0, H / 2, side * spread / 2) * CFrame.Angles(-side * a, 0, 0)

		local frame = Instance.new("Part")
		frame.Name = "Frame"
		frame.Anchored = true
		frame.Size = Vector3.new(W, L, 0.3)
		frame.CFrame = center
		frame.Color = Color3.fromRGB(112, 78, 48)
		frame.Material = Enum.Material.Wood
		frame.Parent = model

		local board = Instance.new("Part")
		board.Name = "Board"
		board.Anchored = true
		board.Size = Vector3.new(W - 0.6, L - 0.6, 0.36)
		board.CFrame = center
		board.Color = Color3.fromRGB(42, 44, 42)
		board.Material = Enum.Material.SmoothPlastic
		board.Parent = model

		local gui = Instance.new("SurfaceGui")
		gui.Face = (side < 0) and Enum.NormalId.Front or Enum.NormalId.Back
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 60
		gui.Parent = board

		local text = Instance.new("TextLabel")
		text.Size = UDim2.new(1, 0, 1, 0)
		text.BackgroundTransparency = 1
		text.Text = info.Label
		text.TextScaled = true
		text.TextWrapped = true
		text.Font = Enum.Font.SourceSansBold
		text.TextColor3 = tint(info.Color, 0.35)
		text.Parent = gui

		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 14)
		padding.PaddingRight = UDim.new(0, 14)
		padding.PaddingTop = UDim.new(0, 14)
		padding.PaddingBottom = UDim.new(0, 14)
		padding.Parent = text
	end

	panel(-1)
	panel(1)

	local hinge = Instance.new("Part")
	hinge.Name = "Hinge"
	hinge.Shape = Enum.PartType.Cylinder
	hinge.Anchored = true
	hinge.CanCollide = false
	hinge.Size = Vector3.new(W + 0.4, 0.5, 0.5)
	hinge.CFrame = cf * CFrame.new(0, H + 0.05, 0)
	hinge.Color = CONFIG.LampMetal
	hinge.Material = Enum.Material.Metal
	hinge.Parent = model
end

local stationsFolder = Instance.new("Folder")
stationsFolder.Name = "Stations"
stationsFolder.Parent = mapFolder

local stationStep = 360 / #CONFIG.Stations
for i, info in ipairs(CONFIG.Stations) do
	local angle = math.rad(90 + stationStep * (i - 1))
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))

	makeStall(stationsFolder, info, i, dir)

	local groundPos = dir * CONFIG.StationRadius + Vector3.new(0, GROUND_Y, 0)
	local base = CFrame.lookAt(groundPos, groundPos - dir)
	local signCF = base
		* CFrame.new(CONFIG.SignSide * (CONFIG.StallWidth / 2 + CONFIG.SignOffset), 0, -CONFIG.StallDepth / 2 - 1)
		* CFrame.Angles(0, math.rad(8 * CONFIG.SignSide), 0)
	makeAFrame(stationsFolder, info, signCF)
end

for i = 1, CONFIG.BaseCount do
	local angle = math.rad(step * (i - 1))
	local pos = Vector3.new(math.cos(angle) * CONFIG.BaseRingRadius, 1, math.sin(angle) * CONFIG.BaseRingRadius)

	local base = Instance.new("Part")
	base.Name = "Base" .. i
	base.Anchored = true
	base.Size = Vector3.new(CONFIG.BaseSize, 1, CONFIG.BaseSize)
	base.CFrame = CFrame.lookAt(pos, Vector3.new(0, 1, 0))
	base.Color = Color3.fromRGB(70, 130, 220)
	base.Material = Enum.Material.SmoothPlastic
	base.Parent = mapFolder
end

_G.GetZoneAt = function(position)
	local dist = Vector3.new(position.X, 0, position.Z).Magnitude
	for _, zone in ipairs(CONFIG.Zones) do
		if dist >= zone.Inner and dist < zone.Outer then
			return zone.Name
		end
	end
	return nil
end
```

Примечание: `MainSpawn`, который создаёт этот скрипт, физически удаляется скриптом `MixerBuilder` (см. ниже), потому что смеситель стоит на том же месте.

### 4.2 BaseManager (ServerScriptService, Script)

```lua
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

Players.CharacterAutoLoads = false

local BASE_COUNT = 6
local SIGN_HEIGHT = 80
local AVATAR_SIZE = 180

local mapFolder = Workspace:WaitForChild("Map")

local bases = {}
for i = 1, BASE_COUNT do
	local basePart = mapFolder:WaitForChild("Base" .. i)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "BaseSpawn" .. i
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = basePart.CFrame * CFrame.new(0, 1, -(basePart.Size.X / 2 - 10))
	spawn.Color = Color3.fromRGB(240, 240, 255)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Parent = basePart

	local signPart = Instance.new("Part")
	signPart.Name = "SignAnchor"
	signPart.Anchored = true
	signPart.CanCollide = false
	signPart.Transparency = 1
	signPart.Size = Vector3.new(1, 1, 1)
	signPart.Position = basePart.Position + Vector3.new(0, SIGN_HEIGHT, 0)
	signPart.Parent = basePart

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 280, 0, AVATAR_SIZE + 80)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 600
	gui.Parent = signPart

	local avatar = Instance.new("ImageLabel")
	avatar.Name = "Avatar"
	avatar.Size = UDim2.new(0, AVATAR_SIZE, 0, AVATAR_SIZE)
	avatar.Position = UDim2.new(0.5, -AVATAR_SIZE / 2, 0, 0)
	avatar.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	avatar.BackgroundTransparency = 0.2
	avatar.Image = ""
	avatar.Visible = false
	avatar.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = avatar

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Parent = avatar

	local label = Instance.new("TextLabel")
	label.Name = "NameLabel"
	label.Size = UDim2.new(1, 0, 0, 60)
	label.Position = UDim2.new(0, 0, 0, AVATAR_SIZE + 15)
	label.BackgroundTransparency = 1
	label.Text = "Свободная база"
	label.TextScaled = true
	label.Font = Enum.Font.SourceSansBold
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.Parent = gui

	bases[i] = {Part = basePart, Spawn = spawn, Label = label, Avatar = avatar, Owner = nil}
end

local function loadAvatar(base, player)
	task.spawn(function()
		local ok, result = pcall(function()
			return Players:GetUserThumbnailAsync(
				player.UserId,
				Enum.ThumbnailType.AvatarBust,
				Enum.ThumbnailSize.Size150x150
			)
		end)

		if ok and base.Owner == player then
			base.Avatar.Image = result
			base.Avatar.Visible = true
		elseif not ok then
			warn("Не удалось загрузить аватар: " .. tostring(result))
		end
	end)
end

local function assignBase(player)
	for _, base in ipairs(bases) do
		if base.Owner == nil then
			base.Owner = player
			base.Label.Text = player.DisplayName
			base.Part:SetAttribute("OwnerUserId", player.UserId)
			player:SetAttribute("BaseName", base.Part.Name)
			loadAvatar(base, player)
			return base
		end
	end
	return nil
end

local function releaseBase(player)
	for _, base in ipairs(bases) do
		if base.Owner == player then
			base.Owner = nil
			base.Label.Text = "Свободная база"
			base.Avatar.Visible = false
			base.Avatar.Image = ""
			base.Part:SetAttribute("OwnerUserId", nil)
		end
	end
end

local function onPlayerAdded(player)
	local base = assignBase(player)
	if not base then
		player:Kick("Сервер полон: все базы заняты. Зайди на другой сервер.")
		return
	end

	player.RespawnLocation = base.Spawn

	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid")
		humanoid.Died:Connect(function()
			task.wait(Players.RespawnTime)
			if player.Parent then
				player:LoadCharacter()
			end
		end)
	end)

	player:LoadCharacter()
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(releaseBase)

for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
```

### 4.3 BasePen (ServerScriptService, Script)

```lua
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local CONFIG = {
	BaseCount = 6,
	FenceInset = 2,
	Segments = 8,

	PostBuried = 0.8,
	BrokenPostChance = 0.15,
	MissingRailChance = 0.15,
	HangingRailChance = 0.20,
	ExtraLooseBoards = 4,

	DirtClumps = 22,
	DirtMounds = true,

	NailScale = 1.4,
	NailsPerEnd = 1,
	NailBentChance = 0.25,
	NailMissingChance = 0.35,
	FloorNailChance = 0.2,
	LooseNails = 4,

	BrightenLighting = true,

	FloorColor = Color3.fromRGB(138, 102, 68),
	FloorMaterial = Enum.Material.Ground,
	WoodColor = Color3.fromRGB(176, 132, 88),
	DirtColor = Color3.fromRGB(96, 68, 44),
}

if CONFIG.BrightenLighting then
	Lighting.ClockTime = 14
	Lighting.Ambient = Color3.fromRGB(105, 105, 105)
	Lighting.OutdoorAmbient = Color3.fromRGB(135, 135, 135)
end

local mapFolder = Workspace:WaitForChild("Map")

local function tint(color, shade)
	return Color3.fromRGB(
		math.clamp(color.R * 255 + shade, 0, 255),
		math.clamp(color.G * 255 + shade, 0, 255),
		math.clamp(color.B * 255 + shade, 0, 255)
	)
end

local NAIL_COLORS = {
	Color3.fromRGB(70, 68, 66),
	Color3.fromRGB(104, 88, 76),
	Color3.fromRGB(132, 78, 46),
}

local function buildPen(basePart, seed)
	local rng = Random.new(seed)

	local old = basePart:FindFirstChild("Pen")
	if old then old:Destroy() end

	local pen = Instance.new("Folder")
	pen.Name = "Pen"
	pen.Parent = basePart

	basePart.Color = CONFIG.FloorColor
	basePart.Material = CONFIG.FloorMaterial

	local half = basePart.Size.X / 2 - CONFIG.FenceInset
	local seg = (half * 2) / CONFIG.Segments
	local topY = basePart.Size.Y / 2
	local S = CONFIG.NailScale

	local frames = {}
	for side = 0, 3 do
		frames[side] = basePart.CFrame * CFrame.Angles(0, math.rad(90 * side), 0) * CFrame.new(0, topY, -half)
	end

	local occupied = {}

	local function sample(a, b, radius, from)
		local pts = {}
		local dist = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
		local n = math.max(1, math.ceil(dist / 1.0))
		for k = math.ceil(from * n), n do
			local p = a:Lerp(b, k / n)
			pts[#pts + 1] = {x = p.X, z = p.Z, r = radius}
		end
		return pts
	end

	local function isFree(pts)
		for _, p in ipairs(pts) do
			for _, o in ipairs(occupied) do
				local dx, dz = p.x - o.x, p.z - o.z
				local rr = p.r + o.r
				if dx * dx + dz * dz < rr * rr then
					return false
				end
			end
		end
		return true
	end

	local function claim(pts)
		for _, p in ipairs(pts) do
			occupied[#occupied + 1] = p
		end
	end

	local function claimPoint(worldPos, r)
		occupied[#occupied + 1] = {x = worldPos.X, z = worldPos.Z, r = r}
	end

	local function localToWorld(lx, lz)
		return basePart.CFrame:PointToWorldSpace(Vector3.new(lx, topY, lz))
	end

	local spawnZ = -(basePart.Size.X / 2 - 10)
	for _, lx in ipairs({-5, 0, 5}) do
		claimPoint(localToWorld(lx, spawnZ), 6.5)
	end
	for _, lx in ipairs({-6, 0, 6}) do
		claimPoint(localToWorld(lx, -half + 1), 3.5)
	end

	if CONFIG.DirtMounds then
		for _, sx in ipairs({-1, 1}) do
			claimPoint(localToWorld(sx * 24, half - 6), 4.5)
		end
	end

	local function makeWood(name, size, cf)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Size = size
		part.CFrame = cf
		part.Color = tint(CONFIG.WoodColor, rng:NextInteger(-14, 14))
		part.Material = Enum.Material.Wood
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = pen
		return part
	end

	local function nailHead(pos, normal, diameter, color)
		local part = Instance.new("Part")
		part.Name = "NailHead"
		part.Shape = Enum.PartType.Cylinder
		part.Anchored = true
		part.CanCollide = false
		part.Size = Vector3.new(0.14 * S, diameter * S, diameter * S)
		part.CFrame = CFrame.lookAt(pos, pos + normal) * CFrame.Angles(0, math.rad(90), 0)
		part.Color = color
		part.Material = Enum.Material.Metal
		part.Parent = pen
	end

	local function nailShaft(a, b, color)
		local len = (b - a).Magnitude
		if len < 0.05 then return end
		local dir = (b - a).Unit
		local up = (math.abs(dir.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
		local part = Instance.new("Part")
		part.Name = "NailShaft"
		part.Anchored = true
		part.CanCollide = false
		part.Size = Vector3.new(0.12 * S, 0.12 * S, len)
		part.CFrame = CFrame.lookAt((a + b) / 2, b, up)
		part.Color = color
		part.Material = Enum.Material.Metal
		part.Parent = pen
	end

	local function addNail(surface, normal, tangent)
		if rng:NextNumber() < CONFIG.NailMissingChance then return end
		local color = NAIL_COLORS[rng:NextInteger(1, #NAIL_COLORS)]

		if rng:NextNumber() < CONFIG.NailBentChance then
			local side = (rng:NextNumber() < 0.5) and 1 or -1
			local p1 = surface + normal * rng:NextNumber(0.35, 0.7) * S
			local bend = (normal * rng:NextNumber(0.2, 0.6) + tangent * side).Unit
			local p2 = p1 + bend * rng:NextNumber(0.5, 0.8) * S
			nailShaft(surface - normal * 0.05, p1, color)
			nailShaft(p1, p2, color)
			nailHead(p2, bend, 0.3, color)
		elseif rng:NextNumber() < 0.3 then
			local lift = 0.3 * S
			nailShaft(surface - normal * 0.05, surface + normal * lift, color)
			nailHead(surface + normal * (lift + 0.07 * S), normal, 0.32, color)
		else
			nailHead(surface + normal * 0.07 * S, normal, 0.32, color)
		end
	end

	local function railBetween(name, a, b, outward, nailA, nailB)
		local len = (b - a).Magnitude
		if len < 0.5 then return end
		local part = makeWood(name, Vector3.new(0.4, 0.9, len), CFrame.lookAt((a + b) / 2, b))

		local dir = (b - a).Unit
		local right = part.CFrame.RightVector
		if right:Dot(outward) < 0 then right = -right end
		local up = part.CFrame.UpVector

		local offsets = (CONFIG.NailsPerEnd <= 1) and {0} or {-0.22, 0.22}
		for _, off in ipairs(offsets) do
			if nailA then
				addNail(a + dir * 0.35 + right * 0.2 + up * off, right, up)
			end
			if nailB then
				addNail(b - dir * 0.35 + right * 0.2 + up * off, right, up)
			end
		end
	end

	local function attachPoint(post, h, frame, zOff)
		return post.pivot:PointToWorldSpace(Vector3.new(0, h, 0))
			+ frame:VectorToWorldSpace(Vector3.new(0, 0, zOff))
	end

	local function floorPoint(frame, x, z)
		return frame:PointToWorldSpace(Vector3.new(x, 0.55, z))
	end

	local function tryFloorBoard(frame, xMin, xMax, zMin, zMax, lenMin, lenMax)
		for _ = 1, 14 do
			local len = rng:NextNumber(lenMin, lenMax)
			local x = rng:NextNumber(xMin, xMax)
			local z = rng:NextNumber(zMin, zMax)
			local angle = rng:NextNumber(0, 180)
			local dir = Vector3.new(math.sin(math.rad(angle)), 0, math.cos(math.rad(angle)))
			local center = Vector3.new(x, 0, z)
			local a = frame:PointToWorldSpace(center - dir * (len / 2))
			local b = frame:PointToWorldSpace(center + dir * (len / 2))
			local pts = sample(a, b, 0.75, 0)
			if isFree(pts) then
				claim(pts)
				local cf = frame * CFrame.new(x, 0.2, z) * CFrame.Angles(0, math.rad(angle), 0)
				makeWood("FallenBoard", Vector3.new(0.9, 0.4, len), cf)

				if rng:NextNumber() < CONFIG.FloorNailChance then
					for _ = 1, rng:NextInteger(1, 2) do
						local off = rng:NextNumber(-len / 2 + 0.7, len / 2 - 0.7)
						local basePoint = cf:PointToWorldSpace(Vector3.new(rng:NextNumber(-0.25, 0.25), 0.2, off))
						local tilt = Vector3.new(rng:NextNumber(-0.25, 0.25), 1, rng:NextNumber(-0.25, 0.25)).Unit
						local color = NAIL_COLORS[rng:NextInteger(1, #NAIL_COLORS)]
						nailShaft(basePoint - tilt * 0.1, basePoint + tilt * rng:NextNumber(0.5, 0.9) * S, color)
					end
				end
				return true
			end
		end
		return false
	end

	local RAIL_HEIGHTS = {1.8, 3.8}
	local posts = {}
	for side = 0, 3 do
		posts[side] = {}
		local frame = frames[side]
		for i = 0, CONFIG.Segments - 1 do
			local x = -half + i * seg
			local isGate = (side == 0 and math.abs(x) < 1)
			if not isGate then
				local height = rng:NextNumber(4.5, 6)
				local lean = 6
				if rng:NextNumber() < CONFIG.BrokenPostChance then
					height = rng:NextNumber(2, 3.2)
					lean = 15
				end
				local pivot = frame
					* CFrame.new(x, 0, 0)
					* CFrame.Angles(
						math.rad(rng:NextNumber(-lean, lean)),
						math.rad(rng:NextNumber(-15, 15)),
						math.rad(rng:NextNumber(-lean, lean)))
				local buried = CONFIG.PostBuried
				makeWood("Post", Vector3.new(1, height + buried, 1),
					pivot * CFrame.new(0, (height - buried) / 2, 0))
				posts[side][i] = {
					pivot = pivot,
					height = height,
					jitter = {rng:NextNumber(-0.15, 0.15), rng:NextNumber(-0.15, 0.15)},
				}
				claimPoint(pivot.Position, 1.2)
			end
		end
	end

	local function getPost(side, i)
		if i >= CONFIG.Segments then
			return posts[(side - 1) % 4][0]
		end
		return posts[side][i]
	end

	for side = 0, 3 do
		for i = 0, CONFIG.Segments - 1 do
			local pa, pb = getPost(side, i), getPost(side, i + 1)
			if pa and pb then
				claim(sample(pa.pivot.Position, pb.pivot.Position, 0.9, 0))
			end
		end
	end

	for side = 0, 3 do
		local frame = frames[side]
		local inward = (side % 2 == 0)
		local zOff = inward and 0.7 or -0.7
		local outward = frame:VectorToWorldSpace(Vector3.new(0, 0, inward and 1 or -1))

		for i = 0, CONFIG.Segments - 1 do
			local pa, pb = getPost(side, i), getPost(side, i + 1)
			if pa and pb then
				local xA = -half + i * seg
				local xB = xA + seg
				local hangingUsed = false

				for idx, railY in ipairs(RAIL_HEIGHTS) do
					local aOk = pa.height >= railY + 0.4
					local bOk = pb.height >= railY + 0.4
					local r = rng:NextNumber()

					local kind
					if aOk and bOk then
						if r < CONFIG.MissingRailChance then
							kind = "fall"
						elseif r < CONFIG.MissingRailChance + CONFIG.HangingRailChance then
							kind = "hang"
						else
							kind = "normal"
						end
					elseif aOk or bOk then
						kind = "hang"
					else
						kind = "fall"
					end

					if kind == "hang" and ((not inward) or hangingUsed) then
						kind = "fall"
					end

					if kind == "normal" then
						local a = attachPoint(pa, railY + pa.jitter[idx], frame, zOff)
						local b = attachPoint(pb, railY + pb.jitter[idx], frame, zOff)
						railBetween("Rail", a, b, outward, true, true)

					elseif kind == "hang" then
						local fromA
						if aOk and bOk then
							fromA = rng:NextNumber() < 0.5
						else
							fromA = aOk
						end
						local post = fromA and pa or pb
						local x0 = fromA and xA or xB
						local dir = fromA and 1 or -1
						local top = attachPoint(post, railY + post.jitter[idx], frame, zOff)

						local placed = false
						for _ = 1, 10 do
							local ground = floorPoint(frame,
								x0 + dir * rng:NextNumber(seg * 0.35, seg * 0.85),
								rng:NextNumber(2.6, 4.5))
							local pts = sample(top, ground, 0.6, 0.5)
							if isFree(pts) then
								claim(pts)
								railBetween("HangingRail", top, ground, outward, true, false)
								hangingUsed = true
								placed = true
								break
							end
						end
						if not placed then
							tryFloorBoard(frame, xA + 1, xB - 1, 2.6, 5.5, 3.5, 6)
						end

					else
						tryFloorBoard(frame, xA + 1, xB - 1, 2.6, 5.5, 3.5, 6)
					end
				end
			end
		end
	end

	for _ = 1, CONFIG.ExtraLooseBoards do
		tryFloorBoard(frames[rng:NextInteger(0, 3)], -half + 6, half - 6, 3, 9, 3, 6)
	end

	local function dirtLump(lx, lz, sx, sy, sz, color)
		local part = Instance.new("Part")
		part.Name = "Dirt"
		part.Anchored = true
		part.CanCollide = false
		part.Size = Vector3.new(sx, sy, sz)
		part.CFrame = basePart.CFrame
			* CFrame.new(lx, topY + sy * 0.25, lz)
			* CFrame.Angles(0, math.rad(rng:NextNumber(0, 180)), 0)
		part.Color = color
		part.Material = Enum.Material.Ground
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = pen

		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end

	local placedDirt = 0
	local dirtAttempts = 0
	while placedDirt < CONFIG.DirtClumps and dirtAttempts < 250 do
		dirtAttempts += 1
		local lx = rng:NextNumber(-half + 4, half - 4)
		local lz = rng:NextNumber(-half + 4, half - 4)
		local wp = localToWorld(lx, lz)
		local pts = {{x = wp.X, z = wp.Z, r = 2.0}}
		if isFree(pts) then
			claim(pts)
			placedDirt += 1
			local tone = tint(CONFIG.DirtColor, rng:NextInteger(-16, 14))
			dirtLump(lx, lz,
				rng:NextNumber(1.4, 2.6), rng:NextNumber(0.6, 1.1), rng:NextNumber(1.2, 2.2), tone)
			for _ = 1, rng:NextInteger(2, 4) do
				local ang = rng:NextNumber(0, math.pi * 2)
				local dist = rng:NextNumber(0.9, 1.5)
				local s = rng:NextNumber(0.4, 0.9)
				dirtLump(lx + math.cos(ang) * dist, lz + math.sin(ang) * dist,
					s, s * 0.6, s * 0.9, tint(tone, rng:NextInteger(-8, 8)))
			end
		end
	end

	if CONFIG.DirtMounds then
		for _, sx in ipairs({-1, 1}) do
			local cx, cz = sx * 24, half - 6
			dirtLump(cx, cz,
				rng:NextNumber(7, 9), rng:NextNumber(2.2, 3), rng:NextNumber(5, 6.5),
				tint(CONFIG.DirtColor, -6))
			for _ = 1, 3 do
				dirtLump(cx + rng:NextNumber(-4, 4), cz + rng:NextNumber(-3, 3),
					rng:NextNumber(2, 3.5), rng:NextNumber(1, 1.6), rng:NextNumber(2, 3),
					tint(CONFIG.DirtColor, rng:NextInteger(-10, 8)))
			end
		end
	end

	local placedNails = 0
	local nailAttempts = 0
	while placedNails < CONFIG.LooseNails and nailAttempts < 100 do
		nailAttempts += 1
		local lx = rng:NextNumber(-half + 3, half - 3)
		local lz = rng:NextNumber(-half + 3, half - 3)
		local wp = localToWorld(lx, lz)
		local pts = {{x = wp.X, z = wp.Z, r = 0.6}}
		if isFree(pts) then
			claim(pts)
			placedNails += 1
			local color = NAIL_COLORS[rng:NextInteger(1, #NAIL_COLORS)]
			local center = basePart.CFrame
				* CFrame.new(lx, topY + 0.08 * S, lz)
				* CFrame.Angles(0, math.rad(rng:NextNumber(0, 180)), 0)
			local a = center:PointToWorldSpace(Vector3.new(0, 0, -0.5 * S))
			local b = center:PointToWorldSpace(Vector3.new(0, 0, 0.5 * S))
			nailShaft(a, b, color)
			nailHead(b, (b - a).Unit, 0.3, color)
		end
	end
end

for i = 1, CONFIG.BaseCount do
	buildPen(mapFolder:WaitForChild("Base" .. i), 1000 + i)
end
```

### 4.4 GardenBuilder (ServerScriptService, Script)

```lua
local Workspace = game:GetService("Workspace")

local CONFIG = {
	Seed = 2002,

	ZoneName = "Zone1",
	Inner = 300,
	Outer = 552,
	EdgeMargin = 8,

	BaseCount = 6,
	RoadClearWidth = 14,
	RoadReach = 95,

	HillHeight = 18,
	HillWavelength = 130,
	HillRamp = 100,
	EdgeFlat = 40,

	VeggieCount = 200,
	Weights = {Carrot = 35, Corn = 35, Cabbage = 15, Beet = 15},
	LyingChance = 0.45,
	Scale = 1,

	GrassTufts = 140,

	HayHills = 9,
	GrassHills = 9,
	HillBaseMin = 10,
	HillBaseMax = 18,
	HillHeightMin = 7,
	HillHeightMax = 12,
	StrawPerHill = 40,
	RoundBales = 12,
	Barrels = 5,
	Scarecrows = 4,
}

local S = CONFIG.Scale
local Y = Vector3.yAxis
local PI2 = math.pi * 2
local VOX = 4

local mapFolder = Workspace:WaitForChild("Map")
local zoneDisc = mapFolder:WaitForChild(CONFIG.ZoneName)
local GROUND = zoneDisc.Position.Y + zoneDisc.Size.X / 2
local terrain = Workspace.Terrain

zoneDisc.Transparency = 1
zoneDisc.CanCollide = false

local rng = Random.new(CONFIG.Seed)

local garden = Instance.new("Folder")
garden.Name = "Garden"
garden.Parent = mapFolder

local decor = Instance.new("Folder")
decor.Name = "Decor"
decor.Parent = garden

local COL = {
	Carrot = Color3.fromRGB(237, 122, 38),
	Leaf = Color3.fromRGB(72, 146, 58),
	Kernel = Color3.fromRGB(240, 198, 58),
	Husk = Color3.fromRGB(128, 168, 76),
	Cabbage = Color3.fromRGB(150, 198, 112),
	CabbageOuter = Color3.fromRGB(96, 158, 78),
	Beet = Color3.fromRGB(118, 30, 74),
	BeetStem = Color3.fromRGB(160, 44, 66),
	BeetLeaf = Color3.fromRGB(92, 146, 64),
	Grass = Color3.fromRGB(98, 170, 72),
	Hay = Color3.fromRGB(222, 186, 96),
	Straw = Color3.fromRGB(236, 205, 118),
	GrassHill = Color3.fromRGB(84, 150, 62),
	Wood = Color3.fromRGB(122, 88, 56),
	Metal = Color3.fromRGB(64, 64, 70),
	Twine = Color3.fromRGB(150, 112, 62),
	Shirt = Color3.fromRGB(172, 62, 52),
	Burlap = Color3.fromRGB(200, 170, 112),
	HatColor = Color3.fromRGB(96, 70, 44),
}

terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(102, 72, 48))
terrain:SetMaterialColor(Enum.Material.Mud, Color3.fromRGB(72, 50, 36))
terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(96, 150, 64))

local function smoothstep(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function tint(color, amount)
	return Color3.new(
		math.clamp(color.R * (1 + amount), 0, 1),
		math.clamp(color.G * (1 + amount), 0, 1),
		math.clamp(color.B * (1 + amount), 0, 1)
	)
end

local function newPart(parent, name, shape, size, cf, color, material, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function blob(parent, name, size, cf, color, material, collide)
	local p = newPart(parent, name, Enum.PartType.Block, size, cf, color, material, collide)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function frameAt(a, b)
	local dir = (b - a).Unit
	local up = (math.abs(dir.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
	return CFrame.lookAt(a, b, up)
end

local function rod(parent, name, a, b, diameter, color, material, collide)
	local len = (b - a).Magnitude
	if len < 0.05 then return end
	local cf = frameAt(a, b) * CFrame.new(0, 0, -len / 2) * CFrame.Angles(0, math.rad(90), 0)
	return newPart(parent, name, Enum.PartType.Cylinder, Vector3.new(len, diameter, diameter), cf, color, material, collide)
end

local function blade(parent, from, dir, length, width, color)
	local roll = rng:NextNumber(-0.7, 0.7)
	local p1 = from + dir * (length * 0.55)
	local dir2 = Vector3.new(dir.X, dir.Y - 0.9, dir.Z).Unit
	local p2 = p1 + dir2 * (length * 0.45)

	local function seg(a, b, w)
		local d = b - a
		local mid = (a + b) / 2
		local up = (math.abs(d.Unit.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
		local cf = CFrame.lookAt(mid, mid + d, up) * CFrame.Angles(0, 0, roll)
		blob(parent, "Leaf", Vector3.new(w, 0.4, d.Magnitude + w * 0.5), cf, color, Enum.Material.Grass, false)
	end

	seg(from, p1, width)
	seg(p1, p2, width * 0.7)
end

local function crownLeaves(parent, origin, count, stemMin, stemMax, bladeMin, bladeMax, bladeW, stemColor, bladeColor)
	for _ = 1, count do
		local ang = rng:NextNumber(0, PI2)
		local spread = rng:NextNumber(0.3, 1.0)
		local dir = Vector3.new(math.cos(ang) * spread, 1, math.sin(ang) * spread).Unit
		local tip = origin + dir * (rng:NextNumber(stemMin, stemMax) * S)
		rod(parent, "Stem", origin, tip, 0.5 * S, stemColor, Enum.Material.Grass, false)
		blade(parent, tip, dir, rng:NextNumber(bladeMin, bladeMax) * S, bladeW * S * rng:NextNumber(0.8, 1.2), bladeColor)
	end
end

local roadDirs = {}
for i = 1, CONFIG.BaseCount do
	local a = math.rad(360 / CONFIG.BaseCount * (i - 1) + 180 / CONFIG.BaseCount)
	roadDirs[i] = {math.cos(a), math.sin(a)}
end

local function nearRoad(x, z, extra)
	local half = CONFIG.RoadClearWidth + (extra or 0)
	for _, d in ipairs(roadDirs) do
		local along = x * d[1] + z * d[2]
		local lateral = -x * d[2] + z * d[1]
		if along > CONFIG.Inner - 20 and along < CONFIG.Inner + CONFIG.RoadReach and math.abs(lateral) < half then
			return true
		end
	end
	return false
end

local OFF = CONFIG.Seed * 0.1371 + 0.5
local FREQ = 1 / CONFIG.HillWavelength
local AMP = CONFIG.HillHeight

local function heightAt(x, z)
	local r = math.sqrt(x * x + z * z)
	local fade = smoothstep((r - CONFIG.Inner) / CONFIG.HillRamp)
		* (1 - smoothstep((r - (CONFIG.Outer - CONFIG.EdgeFlat)) / CONFIG.EdgeFlat))

	local w = math.noise(x * FREQ * 0.5 + OFF, z * FREQ * 0.5 + OFF * 1.7, 7.3) * 0.7
	local px, pz = x * FREQ + w, z * FREQ - w
	local n1 = math.noise(px + OFF, pz + OFF * 1.7, 1.3)
	local n2 = math.noise(px * 2.3 + OFF, pz * 2.3 + OFF * 1.7, 4.1)
	local n3 = math.noise(px * 5.1 + OFF, pz * 5.1 + OFF * 1.7, 9.7)
	local v = (n1 + 0.45 * n2 + 0.18 * n3) * 1.6 + 0.2
	local h = math.clamp(v, -1.1, 1.5) * AMP

	if fade <= 0 then return 0, n2 end

	local road = 0
	for _, d in ipairs(roadDirs) do
		local along = x * d[1] + z * d[2]
		if along > CONFIG.Inner - 20 then
			local lateral = -x * d[2] + z * d[1]
			local infl = (1 - smoothstep((math.abs(lateral) - CONFIG.RoadClearWidth) / 14))
				* (1 - smoothstep((along - (CONFIG.Inner + CONFIG.RoadReach - 30)) / 30))
			if infl > road then road = infl end
		end
	end

	return h * fade * (1 - road), n2
end

local bottomY = math.floor((GROUND - AMP * 1.1 - 12) / VOX) * VOX
local topY = math.ceil((GROUND + AMP * 1.5 + 4) / VOX) * VOX
local NY = (topY - bottomY) / VOX
local CH = 32

do
	local half = math.ceil(CONFIG.Outer / (VOX * CH))
	for cx = -half, half - 1 do
		for cz = -half, half - 1 do
			local minX, minZ = cx * CH * VOX, cz * CH * VOX
			local mx, mz = minX + CH * VOX / 2, minZ + CH * VOX / 2
			local d = math.sqrt(mx * mx + mz * mz)

			if d + 91 >= CONFIG.Inner - 6 and d - 91 <= CONFIG.Outer then
				local materials, occupancy = {}, {}
				for ix = 1, CH do
					materials[ix], occupancy[ix] = {}, {}
					for iy = 1, NY do
						materials[ix][iy], occupancy[ix][iy] = {}, {}
					end
				end

				for ix = 1, CH do
					local wx = minX + (ix - 0.5) * VOX
					for iz = 1, CH do
						local wz = minZ + (iz - 0.5) * VOX
						local r = math.sqrt(wx * wx + wz * wz)
						local inRing = r >= CONFIG.Inner - 6 and r <= CONFIG.Outer

						local h, n2 = 0, 0
						local mat = Enum.Material.Ground
						if inRing then
							h, n2 = heightAt(wx, wz)
							if h < -AMP * 0.35 then
								mat = Enum.Material.Mud
							elseif n2 > 0.07 then
								mat = Enum.Material.Grass
							end
						end

						for iy = 1, NY do
							local yc = bottomY + (iy - 0.5) * VOX
							local occ = 0
							if inRing then
								occ = math.clamp((GROUND + h - (yc - VOX / 2)) / VOX, 0, 1)
							end
							occupancy[ix][iy][iz] = occ
							materials[ix][iy][iz] = (occ > 0) and mat or Enum.Material.Air
						end
					end
				end

				terrain:WriteVoxels(
					Region3.new(Vector3.new(minX, bottomY, minZ), Vector3.new(minX + CH * VOX, topY, minZ + CH * VOX)),
					VOX, materials, occupancy)
			end
			task.wait()
		end
	end
end

task.wait(0.2)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = {terrain}

local function groundAt(x, z)
	local res = Workspace:Raycast(Vector3.new(x, GROUND + 200, z), Vector3.new(0, -400, 0), rayParams)
	if res then
		return res.Position.Y, res.Normal
	end
	return GROUND, Y
end

local function lowGround(x, z, rad)
	local y = groundAt(x, z)
	for _, o in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
		local yy = groundAt(x + o[1] * rad, z + o[2] * rad)
		if yy < y then y = yy end
	end
	return y
end

local occupied = {}
local function isFree(x, z, r)
	for _, o in ipairs(occupied) do
		local dx, dz = x - o.x, z - o.z
		local rr = r + o.r
		if dx * dx + dz * dz < rr * rr then
			return false
		end
	end
	return true
end

local function findSpot(radius, minN)
	for _ = 1, 60 do
		local r = rng:NextNumber(CONFIG.Inner + CONFIG.EdgeMargin + radius, CONFIG.Outer - radius - 6)
		local th = rng:NextNumber(0, PI2)
		local x, z = math.cos(th) * r, math.sin(th) * r
		if isFree(x, z, radius) and not nearRoad(x, z, radius) then
			local _, n = groundAt(x, z)
			if n.Y >= minN then
				table.insert(occupied, {x = x, z = z, r = radius})
				return x, z, lowGround(x, z, radius * 0.6)
			end
		end
	end
	return nil
end

local function buildCarrot(model, P, yaw, lying)
	local L = rng:NextNumber(16, 28) * S
	local R = rng:NextNumber(3.0, 4.6) * S
	local tipR = 0.4 * S
	local horiz = Vector3.new(math.cos(yaw), 0, math.sin(yaw))

	local pitch, T
	if lying then
		pitch = math.atan2(R - tipR, L)
		T = P + Y * tipR
	else
		pitch = math.rad(rng:NextNumber(52, 78))
		T = P - Y * (L * math.sin(pitch) * 0.3)
	end
	local axis = horiz * math.cos(pitch) + Y * math.sin(pitch)
	local C = T + axis * L

	local base = tint(COL.Carrot, rng:NextNumber(-0.1, 0.1))
	local N = 9
	for i = 0, N - 1 do
		local t0, t1 = i / N, (i + 1) / N
		local tm = (t0 + t1) / 2
		local r = tipR + (R - tipR) * (tm ^ 0.75)
		local a = T + axis * (L * t0)
		local b = T + axis * (L * t1 + 0.15)
		rod(model, "Body", a, b, r * 2, tint(base, (i % 2 == 0) and 0.05 or -0.05), Enum.Material.SmoothPlastic, true)
	end

	local d = R * 1.9
	blob(model, "Top", Vector3.new(d, d, d), CFrame.new(C), tint(base, 0.08), Enum.Material.SmoothPlastic, true)
	crownLeaves(model, C + axis * 0.3, rng:NextInteger(5, 7), 5, 9, 6, 10, 2.8, COL.Leaf, COL.Leaf)
end

local function buildCorn(model, P, yaw, lying)
	local L = rng:NextNumber(12, 20) * S
	local D = rng:NextNumber(4.2, 6.2) * S
	local horiz = Vector3.new(math.cos(yaw), 0, math.sin(yaw))

	local pitch, T
	if lying then
		pitch = math.rad(rng:NextNumber(0, 5))
		T = P + Y * (D / 2)
	else
		pitch = math.rad(rng:NextNumber(50, 80))
		T = P - Y * (L * math.sin(pitch) * 0.22)
	end
	local axis = horiz * math.cos(pitch) + Y * math.sin(pitch)
	local C = T + axis * L
	local huskEnd = T + axis * (L * 0.32)

	rod(model, "Husk", T, huskEnd, D * 1.1, tint(COL.Husk, rng:NextNumber(-0.08, 0.08)), Enum.Material.Grass, true)

	local n = 7
	for i = 0, n - 1 do
		local a = huskEnd + (C - huskEnd) * (i / n)
		local b = huskEnd + (C - huskEnd) * ((i + 1) / n) + axis * 0.1
		rod(model, "Kernels", a, b, D, tint(COL.Kernel, (i % 2 == 0) and 0.06 or -0.06), Enum.Material.SmoothPlastic, true)
	end
	blob(model, "Tip", Vector3.new(D, D, D), CFrame.new(C), tint(COL.Kernel, 0.1), Enum.Material.SmoothPlastic, true)

	for _ = 1, rng:NextInteger(3, 4) do
		local ang = rng:NextNumber(0, PI2)
		local dir = Vector3.new(math.cos(ang), rng:NextNumber(0.35, 0.9), math.sin(ang)).Unit
		blade(model, huskEnd, dir, rng:NextNumber(10, 16) * S, rng:NextNumber(2.4, 3.6) * S, COL.Leaf)
	end
end

local function buildCabbage(model, P, yaw)
	local D = rng:NextNumber(8, 13) * S
	local center = P + Y * (D * 0.18)
	blob(model, "Head", Vector3.new(D, D * 0.9, D), CFrame.new(center) * CFrame.Angles(0, yaw, 0),
		tint(COL.Cabbage, rng:NextNumber(-0.06, 0.06)), Enum.Material.Grass, true)

	for i = 1, 4 do
		local ang = i * (math.pi / 2) + rng:NextNumber(-0.4, 0.4)
		local offset = Vector3.new(math.sin(ang), 0, math.cos(ang)) * (D * 0.3)
			+ Y * (-D * 0.12 + (i % 2) * D * 0.1)
		local cf = CFrame.new(center + offset)
			* CFrame.Angles(0, ang, 0)
			* CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), 0, 0)
		blob(model, "OuterLeaf", Vector3.new(D * 0.9, D * 0.25, D * 0.85), cf,
			tint(COL.CabbageOuter, rng:NextNumber(-0.08, 0.08)), Enum.Material.Grass, true)
	end
end

local function buildBeet(model, P, yaw)
	local D = rng:NextNumber(6, 10) * S
	local center = P + Y * (D * 0.2)
	blob(model, "Root", Vector3.new(D, D * 0.95, D), CFrame.new(center) * CFrame.Angles(0, yaw, 0),
		tint(COL.Beet, rng:NextNumber(-0.1, 0.1)), Enum.Material.SmoothPlastic, true)
	crownLeaves(model, center + Y * (D * 0.4), rng:NextInteger(4, 6), 3, 6, 6, 10, 2.6, COL.BeetStem, COL.BeetLeaf)
end

local function bladeAt(parent, p, dir, h, color)
	local cf = frameAt(p, p + dir) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.new(0, h / 2, 0)
	newPart(parent, "Blade", Enum.PartType.Block, Vector3.new(0.35, h, 0.14), cf, color, Enum.Material.Grass, false)
end

local function tuftAt(parent, p, normal, count, spread)
	for _ = 1, count do
		local dir = (normal + Vector3.new(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 0.3), rng:NextNumber(-0.5, 0.5))).Unit
		local base = p + Vector3.new(rng:NextNumber(-spread, spread), 0, rng:NextNumber(-spread, spread))
		bladeAt(parent, base, dir, rng:NextNumber(2.5, 5.5), tint(COL.Grass, rng:NextNumber(-0.15, 0.15)))
	end
end

local function surfacePoint(c, R, depth)
	local y = rng:NextNumber(depth / R + 0.03, 1)
	local s = math.sqrt(math.max(0, 1 - y * y))
	local ang = rng:NextNumber(0, PI2)
	local dir = Vector3.new(math.cos(ang) * s, y, math.sin(ang) * s)
	return c + dir * R, dir
end

local function domeShape(B, H)
	local R = (B * B + H * H) / (2 * H)
	return R, R - H
end

local function hayHill(x, z, y, B, H)
	local R, depth = domeShape(B, H)
	local c = Vector3.new(x, y - depth, z)
	local model = Instance.new("Model")
	model.Name = "HayHill"
	model.Parent = decor

	newPart(model, "Mound", Enum.PartType.Ball, Vector3.new(R * 2, R * 2, R * 2), CFrame.new(c),
		tint(COL.Hay, rng:NextNumber(-0.06, 0.06)), Enum.Material.Fabric, true)

	for _ = 1, CONFIG.StrawPerHill do
		local p, dir = surfacePoint(c, R, depth)
		local jitter = Vector3.new(rng:NextNumber(-0.5, 0.5), rng:NextNumber(-0.1, 0.4), rng:NextNumber(-0.5, 0.5))
		local tip = p + (dir + jitter).Unit * rng:NextNumber(2.5, 4.5)
		rod(model, "Straw", p - dir * 0.5, tip, 0.22, tint(COL.Straw, rng:NextNumber(-0.12, 0.08)), Enum.Material.Fabric, false)
	end
end

local function grassHill(x, z, y, B, H)
	local R, depth = domeShape(B, H)
	local c = Vector3.new(x, y - depth, z)
	local model = Instance.new("Model")
	model.Name = "GrassHill"
	model.Parent = decor

	newPart(model, "Mound", Enum.PartType.Ball, Vector3.new(R * 2, R * 2, R * 2), CFrame.new(c),
		tint(COL.GrassHill, rng:NextNumber(-0.08, 0.08)), Enum.Material.Grass, true)

	for _ = 1, 8 do
		local p, dir = surfacePoint(c, R, depth)
		tuftAt(model, p, dir, 4, 0.3)
	end
end

local function roundBale(x, z, y)
	local D = rng:NextNumber(6, 8)
	local W = rng:NextNumber(4.5, 6)
	local yaw = rng:NextNumber(0, PI2)
	local upright = rng:NextNumber() < 0.3

	local cf
	if upright then
		cf = CFrame.new(x, y + W / 2 - 0.3, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, math.pi / 2)
	else
		cf = CFrame.new(x, y + D / 2 - 0.3, z) * CFrame.Angles(0, yaw, 0)
	end

	local model = Instance.new("Model")
	model.Name = "RoundBale"
	model.Parent = decor

	newPart(model, "Bale", Enum.PartType.Cylinder, Vector3.new(W, D, D), cf,
		tint(COL.Hay, rng:NextNumber(-0.1, 0.06)), Enum.Material.Fabric, true)
	for _, ox in ipairs({-W * 0.25, W * 0.25}) do
		newPart(model, "Twine", Enum.PartType.Cylinder, Vector3.new(0.3, D + 0.2, D + 0.2), cf * CFrame.new(ox, 0, 0),
			COL.Twine, Enum.Material.Fabric, false)
	end
end

local function barrel(x, z, y)
	local yaw = rng:NextNumber(0, PI2)
	local cy = y + 2.3
	local model = Instance.new("Model")
	model.Name = "Barrel"
	model.Parent = decor

	newPart(model, "Body", Enum.PartType.Cylinder, Vector3.new(5.2, 4.4, 4.4),
		CFrame.new(x, cy, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, math.pi / 2),
		tint(COL.Wood, rng:NextNumber(-0.1, 0.1)), Enum.Material.Wood, true)
	for _, oy in ipairs({-1.7, 1.7}) do
		newPart(model, "Ring", Enum.PartType.Cylinder, Vector3.new(0.4, 4.7, 4.7),
			CFrame.new(x, cy + oy, z) * CFrame.Angles(0, 0, math.pi / 2),
			COL.Metal, Enum.Material.Metal, false)
	end
end

local function scarecrow(x, z, y)
	local yaw = rng:NextNumber(0, PI2)
	local base = CFrame.new(x, y - 0.5, z) * CFrame.Angles(0, yaw, 0)
		* CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), 0, math.rad(rng:NextNumber(-8, 8)))
	local model = Instance.new("Model")
	model.Name = "Scarecrow"
	model.Parent = decor

	local wood = tint(COL.Wood, rng:NextNumber(-0.1, 0.1))
	newPart(model, "Post", Enum.PartType.Block, Vector3.new(0.9, 13, 0.9), base * CFrame.new(0, 5.5, 0), wood, Enum.Material.Wood, true)
	newPart(model, "Arms", Enum.PartType.Block, Vector3.new(10, 0.8, 0.8), base * CFrame.new(0, 8.2, 0), wood, Enum.Material.Wood, false)
	newPart(model, "Shirt", Enum.PartType.Block, Vector3.new(3.4, 4.2, 1.8), base * CFrame.new(0, 7.6, 0), COL.Shirt, Enum.Material.Fabric, false)
	newPart(model, "Head", Enum.PartType.Ball, Vector3.new(2.8, 2.8, 2.8), base * CFrame.new(0, 10.9, 0.1), COL.Burlap, Enum.Material.Fabric, false)
	newPart(model, "HatBrim", Enum.PartType.Cylinder, Vector3.new(0.35, 5, 5),
		base * CFrame.new(0, 12, 0) * CFrame.Angles(0, 0, math.pi / 2), COL.HatColor, Enum.Material.Fabric, false)
	newPart(model, "HatCrown", Enum.PartType.Cylinder, Vector3.new(1.8, 2.8, 2.8),
		base * CFrame.new(0, 12.8, 0) * CFrame.Angles(0, 0, math.pi / 2), COL.HatColor, Enum.Material.Fabric, false)

	for _, sx in ipairs({-1, 1}) do
		local hand = base:PointToWorldSpace(Vector3.new(sx * 5, 8.2, 0))
		for _ = 1, 4 do
			local tip = hand + Vector3.new(sx * rng:NextNumber(1, 2.5), rng:NextNumber(-2.5, -0.5), rng:NextNumber(-1, 1))
			rod(model, "Straw", hand, tip, 0.2, tint(COL.Straw, rng:NextNumber(-0.1, 0.06)), Enum.Material.Fabric, false)
		end
	end
end

for _ = 1, CONFIG.HayHills do
	local B = rng:NextNumber(CONFIG.HillBaseMin, CONFIG.HillBaseMax)
	local H = rng:NextNumber(CONFIG.HillHeightMin, CONFIG.HillHeightMax)
	local x, z, y = findSpot(B + 2, 0.85)
	if x then hayHill(x, z, y, B, H) end
	task.wait()
end

for _ = 1, CONFIG.GrassHills do
	local B = rng:NextNumber(CONFIG.HillBaseMin, CONFIG.HillBaseMax)
	local H = rng:NextNumber(CONFIG.HillHeightMin, CONFIG.HillHeightMax)
	local x, z, y = findSpot(B + 2, 0.85)
	if x then grassHill(x, z, y, B, H) end
	task.wait()
end

for i = 1, CONFIG.RoundBales do
	local x, z, y = findSpot(6, 0.9)
	if x then roundBale(x, z, y) end
	if i % 4 == 0 then task.wait() end
end

for _ = 1, CONFIG.Barrels do
	local x, z, y = findSpot(4, 0.9)
	if x then barrel(x, z, y) end
end

for _ = 1, CONFIG.Scarecrows do
	local x, z, y = findSpot(7, 0.9)
	if x then scarecrow(x, z, y) end
	task.wait()
end

local FOOTPRINT = {
	Carrot = {stand = 12, lying = 16},
	Corn = {stand = 10, lying = 12},
	Cabbage = {stand = 9, lying = 9},
	Beet = {stand = 8, lying = 8},
}

local KINDS = {"Carrot", "Corn", "Cabbage", "Beet"}
local function pickKind()
	local total = 0
	for _, k in ipairs(KINDS) do
		total += (CONFIG.Weights[k] or 0)
	end
	if total <= 0 then return nil end
	local roll = rng:NextNumber(0, total)
	for _, k in ipairs(KINDS) do
		roll -= (CONFIG.Weights[k] or 0)
		if roll <= 0 then return k end
	end
	return KINDS[1]
end

local placed, attempts = 0, 0
while placed < CONFIG.VeggieCount and attempts < CONFIG.VeggieCount * 30 do
	attempts += 1
	local kind = pickKind()
	if not kind then break end

	local canLie = (kind == "Carrot" or kind == "Corn")
	local lying = canLie and rng:NextNumber() < CONFIG.LyingChance
	local radius = (lying and FOOTPRINT[kind].lying or FOOTPRINT[kind].stand) * S

	local r = rng:NextNumber(CONFIG.Inner + CONFIG.EdgeMargin + radius * 0.5, CONFIG.Outer - radius - 6)
	local theta = rng:NextNumber(0, PI2)
	local x, z = math.cos(theta) * r, math.sin(theta) * r

	if isFree(x, z, radius) and not nearRoad(x, z, radius * 0.6) then
		local gy, n = groundAt(x, z)
		local okSlope = lying and (n.Y >= 0.93) or (not lying and n.Y >= 0.7)
		if okSlope then
			table.insert(occupied, {x = x, z = z, r = radius})
			placed += 1

			local P = Vector3.new(x, gy, z)
			local yaw = rng:NextNumber(0, PI2)

			local model = Instance.new("Model")
			model.Name = kind
			model.Parent = garden

			if kind == "Carrot" then
				buildCarrot(model, P, yaw, lying)
			elseif kind == "Corn" then
				buildCorn(model, P, yaw, lying)
			elseif kind == "Cabbage" then
				buildCabbage(model, P, yaw)
			else
				buildBeet(model, P, yaw)
			end

			if placed % 20 == 0 then
				task.wait()
			end
		end
	end
end

local grassFolder = Instance.new("Folder")
grassFolder.Name = "Grass"
grassFolder.Parent = garden

local grassPlaced, grassAttempts = 0, 0
while grassPlaced < CONFIG.GrassTufts and grassAttempts < CONFIG.GrassTufts * 10 do
	grassAttempts += 1
	local r = rng:NextNumber(CONFIG.Inner + CONFIG.EdgeMargin, CONFIG.Outer - 10)
	local theta = rng:NextNumber(0, PI2)
	local x, z = math.cos(theta) * r, math.sin(theta) * r

	if isFree(x, z, 2.5) and not nearRoad(x, z, 1) then
		table.insert(occupied, {x = x, z = z, r = 2.5})
		grassPlaced += 1
		tuftAt(grassFolder, Vector3.new(x, groundAt(x, z), z), Y, rng:NextInteger(4, 6), 0.8)
	end
end
```

### 4.5 BossManager (ServerScriptService, Script)

```lua
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local CONFIG = {
	ZoneMargin = 22,

	BaseCount = 6,
	RoadClearWidth = 14,
	RoadReach = 95,

	Bosses = {
		{
			Name = "Scarecrow",
			Label = "Пугало",
			Builder = "Scarecrow",
			Zone = "Zone1",
			InnerZone = "Center",
			Count = 1,
			Scale = 1.6,
			Radius = 2.5,
			Height = 3.2,
			WalkSpeed = 9,
			TurnSpeed = 2.4,
			IdleMin = 8,
			IdleMax = 18,
			MoveMin = 25,
			MoveMax = 70,
		},
	},
}

local mapFolder = Workspace:WaitForChild("Map")
local terrain = Workspace.Terrain

local garden = mapFolder:WaitForChild("Garden")
garden:WaitForChild("Grass")
task.wait(0.5)

local bossesFolder = Instance.new("Folder")
bossesFolder.Name = "Bosses"
bossesFolder.Parent = mapFolder

local rng = Random.new()

local function tint(color, amount)
	return Color3.new(
		math.clamp(color.R * (1 + amount), 0, 1),
		math.clamp(color.G * (1 + amount), 0, 1),
		math.clamp(color.B * (1 + amount), 0, 1)
	)
end

local function angleDiff(a, b)
	return (b - a + math.pi) % (math.pi * 2) - math.pi
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = {terrain}

local function groundAt(x, z)
	local res = Workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -500, 0), groundParams)
	if res then
		return res.Position.Y, res.Normal
	end
	return nil, Vector3.yAxis
end

local obstacleParams = RaycastParams.new()
obstacleParams.FilterType = Enum.RaycastFilterType.Include
obstacleParams.FilterDescendantsInstances = {garden}
obstacleParams.RespectCanCollide = true

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include
overlapParams.FilterDescendantsInstances = {garden}
overlapParams.RespectCanCollide = true

local roadDirs = {}
for i = 1, CONFIG.BaseCount do
	local a = math.rad(360 / CONFIG.BaseCount * (i - 1) + 180 / CONFIG.BaseCount)
	roadDirs[i] = {math.cos(a), math.sin(a)}
end

local function nearRoad(x, z, extra, inner)
	local half = CONFIG.RoadClearWidth + extra
	for _, d in ipairs(roadDirs) do
		local along = x * d[1] + z * d[2]
		local lateral = -x * d[2] + z * d[1]
		if along > inner - 20 and along < inner + CONFIG.RoadReach and math.abs(lateral) < half then
			return true
		end
	end
	return false
end

local function segmentMinRadius(a, b)
	local dx, dz = b.X - a.X, b.Z - a.Z
	local len2 = dx * dx + dz * dz
	local t = 0
	if len2 > 0 then
		t = math.clamp(-(a.X * dx + a.Z * dz) / len2, 0, 1)
	end
	local px, pz = a.X + dx * t, a.Z + dz * t
	return math.sqrt(px * px + pz * pz)
end

local BUILDERS = {}

BUILDERS.Scarecrow = function(K)
	local srng = Random.new(31)
	local model = Instance.new("Model")
	model.Name = "Scarecrow"

	local Block, Ball, Cyl = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
	local Fabric = Enum.Material.Fabric
	local Plastic = Enum.Material.SmoothPlastic

	local COL = {
		Shirt = Color3.fromRGB(172, 62, 52),
		ShirtDark = Color3.fromRGB(122, 40, 36),
		Pants = Color3.fromRGB(98, 84, 66),
		Burlap = Color3.fromRGB(200, 170, 112),
		Straw = Color3.fromRGB(236, 205, 118),
		Hat = Color3.fromRGB(108, 80, 50),
		HatBand = Color3.fromRGB(150, 50, 44),
		Boot = Color3.fromRGB(56, 40, 30),
		Rope = Color3.fromRGB(156, 120, 70),
		Patch1 = Color3.fromRGB(72, 104, 140),
		Patch2 = Color3.fromRGB(222, 178, 72),
		Dark = Color3.fromRGB(30, 24, 22),
		Eye = Color3.fromRGB(255, 140, 30),
		Buckle = Color3.fromRGB(200, 170, 60),
	}

	local function S(cf)
		return CFrame.new(cf.Position * K) * (cf - cf.Position)
	end

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(2, 0.4, 2) * K
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.Parent = model
	model.PrimaryPart = root

	local function part(name, shape, size, color, material, collide)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size * K
		p.Color = color
		p.Material = material
		p.CanCollide = collide
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local function joint(p0, p1, c0, c1)
		c1 = c1 or CFrame.new()
		p1.CFrame = p0.CFrame * c0 * c1:Inverse()
		local m = Instance.new("Motor6D")
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = c0
		m.C1 = c1
		m.Parent = p0
		return m
	end

	local function attach(parent, child, cf)
		return joint(parent, child, S(cf))
	end

	local function straws(parent, at, dir, count, len, spread)
		for _ = 1, count do
			local d = (dir + Vector3.new(
				srng:NextNumber(-spread, spread),
				srng:NextNumber(-spread, spread),
				srng:NextNumber(-spread, spread))).Unit
			local l = len * srng:NextNumber(0.7, 1.15)
			local center = at + d * (l / 2)
			local up = (math.abs(d.Y) > 0.95) and Vector3.xAxis or Vector3.yAxis
			local s = part("Straw", Block, Vector3.new(0.14, 0.14, l),
				tint(COL.Straw, srng:NextNumber(-0.12, 0.08)), Fabric, false)
			attach(parent, s, CFrame.lookAt(center, center + d, up))
		end
	end

	local hips = {}
	for i, sx in ipairs({-1, 1}) do
		local leg = part("Leg", Block, Vector3.new(1.0, 2.7, 1.0), COL.Pants, Fabric, true)
		local c0 = S(CFrame.new(sx * 0.75, 2.7, 0))
		hips[i] = {joint = joint(root, leg, c0, S(CFrame.new(0, 1.35, 0))), base = c0, sx = sx}

		local boot = part("Boot", Block, Vector3.new(1.15, 0.7, 1.6), COL.Boot, Enum.Material.Leather, false)
		attach(leg, boot, CFrame.new(0, -1.15, -0.25))
		straws(leg, Vector3.new(0, -1.2, 0.35), Vector3.new(0, -1, 0.7).Unit, 5, 0.9, 0.5)

		if sx > 0 then
			local patch = part("Patch", Block, Vector3.new(0.7, 0.7, 1.06), COL.Patch2, Fabric, false)
			attach(leg, patch, CFrame.new(0, 0.4, 0))
		end
	end

	local torso = part("Torso", Block, Vector3.new(2.6, 2.8, 1.4), COL.Shirt, Fabric, true)
	local torsoBase = S(CFrame.new(0, 4.1, 0))
	local torsoJ = joint(root, torso, torsoBase)

	for _, x in ipairs({-0.8, 0, 0.8}) do
		local st = part("Plaid", Block, Vector3.new(0.22, 2.8, 1.42), COL.ShirtDark, Fabric, false)
		attach(torso, st, CFrame.new(x, 0, 0))
	end
	for _, y in ipairs({0.7, -0.4}) do
		local st = part("Plaid", Block, Vector3.new(2.62, 0.22, 1.43), COL.ShirtDark, Fabric, false)
		attach(torso, st, CFrame.new(0, y, 0))
	end
	local patch1 = part("Patch", Block, Vector3.new(0.9, 0.9, 1.46), COL.Patch1, Fabric, false)
	attach(torso, patch1, CFrame.new(0.55, 0.45, 0))

	local belt = part("Belt", Block, Vector3.new(2.72, 0.4, 1.52), COL.Rope, Fabric, false)
	attach(torso, belt, CFrame.new(0, -1.0, 0))
	local buckle = part("Buckle", Block, Vector3.new(0.5, 0.5, 0.1), COL.Buckle, Enum.Material.Metal, false)
	attach(torso, buckle, CFrame.new(0, -1.0, -0.78))

	straws(torso, Vector3.new(0, 1.35, 0), Vector3.new(0, 1, 0), 8, 1.1, 1.0)

	local head = part("Head", Ball, Vector3.new(2.6, 2.6, 2.6), COL.Burlap, Fabric, true)
	local headBase = S(CFrame.new(0, 2.5, 0))
	local headJ = joint(torso, head, headBase)

	local function onHead(x, y)
		return -math.sqrt(math.max(0.2, 1.69 - x * x - y * y))
	end

	for _, sx in ipairs({-1, 1}) do
		local zs = onHead(sx * 0.5, 0.25)
		local socket = part("EyeSocket", Ball, Vector3.new(0.85, 0.85, 0.85), COL.Dark, Plastic, false)
		attach(head, socket, CFrame.new(sx * 0.5, 0.25, zs + 0.05))
		local eye = part("Eye", Ball, Vector3.new(0.42, 0.42, 0.42), COL.Eye, Enum.Material.Neon, false)
		attach(head, eye, CFrame.new(sx * 0.5, 0.25, zs - 0.25))
	end

	local nose = part("Nose", Block, Vector3.new(0.32, 0.32, 0.5), tint(COL.Burlap, -0.12), Fabric, false)
	attach(head, nose, CFrame.new(0, -0.1, onHead(0, -0.1) - 0.18) * CFrame.Angles(0, 0, math.rad(45)))

	for i = -3, 3 do
		local x = i * 0.28
		local st = part("Stitch", Block, Vector3.new(0.09, 0.55, 0.12), COL.Dark, Plastic, false)
		local tiltZ = (i % 2 == 0) and 0.45 or -0.45
		attach(head, st, CFrame.new(x, -0.55, onHead(x, -0.55) - 0.03) * CFrame.Angles(0, 0, tiltZ))
	end

	local tilt = CFrame.Angles(math.rad(-6), 0, math.rad(9))
	local upAxis = CFrame.Angles(0, 0, math.pi / 2)
	local brim = part("HatBrim", Cyl, Vector3.new(0.25, 4.8, 4.8), COL.Hat, Fabric, false)
	attach(head, brim, CFrame.new(0, 1.1, 0) * tilt * upAxis)
	local crown = part("HatCrown", Cyl, Vector3.new(1.7, 2.8, 2.8), COL.Hat, Fabric, false)
	attach(head, crown, CFrame.new(0, 1.1, 0) * tilt * CFrame.new(0, 1.0, 0) * upAxis)
	local band = part("HatBand", Cyl, Vector3.new(0.35, 2.9, 2.9), COL.HatBand, Fabric, false)
	attach(head, band, CFrame.new(0, 1.1, 0) * tilt * CFrame.new(0, 0.45, 0) * upAxis)

	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		local c, s = math.cos(a), math.sin(a)
		straws(head, Vector3.new(c * 1.05, 0.5, s * 1.05), Vector3.new(c * 0.9, -0.5, s * 0.9).Unit, 1, 1.5, 0.15)
	end

	local arms = {}
	for _, sx in ipairs({-1, 1}) do
		local arm = part("Arm", Block, Vector3.new(0.9, 3.0, 0.9), COL.Shirt, Fabric, false)
		local c0 = S(CFrame.new(sx * 1.5, 1.15, 0) * CFrame.Angles(0, 0, sx * math.rad(72)))
		arms[#arms + 1] = {joint = joint(torso, arm, c0, S(CFrame.new(0, 1.4, 0))), base = c0, sx = sx}

		local stripe = part("Plaid", Block, Vector3.new(0.94, 0.22, 0.94), COL.ShirtDark, Fabric, false)
		attach(arm, stripe, CFrame.new(0, 0.3, 0))
		local cuff = part("Cuff", Block, Vector3.new(1.0, 0.35, 1.0), COL.Rope, Fabric, false)
		attach(arm, cuff, CFrame.new(0, -1.25, 0))
		straws(arm, Vector3.new(0, -1.4, 0), Vector3.new(0, -1, 0), 9, 1.8, 0.75)
	end

	local rig = {
		hips = hips,
		torso = {joint = torsoJ, base = torsoBase},
		head = {joint = headJ, base = headBase},
		arms = arms,
	}
	return model, rig
end

local function poseScarecrow(rig, walk, phase, t, look)
	local sw = math.sin(phase) * walk

	for _, h in ipairs(rig.hips) do
		h.joint.C0 = h.base * CFrame.Angles(sw * h.sx * 0.65, 0, 0)
	end

	rig.torso.joint.C0 = rig.torso.base
		* CFrame.Angles(-0.1 * walk, sw * 0.18, math.sin(t * 0.9) * 0.03)

	rig.head.joint.C0 = rig.head.base
		* CFrame.Angles(math.sin(t * 1.1) * 0.04 + 0.05 * walk, look - sw * 0.12, math.sin(t * 0.7) * 0.04)

	for _, a in ipairs(rig.arms) do
		local idle = math.sin(t * 1.1 + a.sx) * 0.06
		a.joint.C0 = a.base * CFrame.Angles(-sw * a.sx * 0.3 + idle, 0, math.sin(t * 0.8 + a.sx * 2) * 0.05)
	end

	return math.abs(math.sin(phase)) * walk
end

local POSERS = {Scarecrow = poseScarecrow}

local function spawnBoss(def)
	local build = BUILDERS[def.Builder]
	local pose = POSERS[def.Builder]

	local inner = mapFolder:WaitForChild(def.InnerZone).Size.Y / 2
	local outer = mapFolder:WaitForChild(def.Zone).Size.Y / 2
	local minR = inner + CONFIG.ZoneMargin
	local maxR = outer - CONFIG.ZoneMargin

	local K = def.Scale
	local bodyR = def.Radius * K
	local bodyH = def.Height * K

	local function freeSpot(x, z)
		local r = math.sqrt(x * x + z * z)
		if r < minR or r > maxR then return nil end
		if nearRoad(x, z, bodyR, inner) then return nil end
		local gy, n = groundAt(x, z)
		if not gy or n.Y < 0.8 then return nil end
		if #Workspace:GetPartBoundsInRadius(Vector3.new(x, gy + bodyH, z), bodyR, overlapParams) > 0 then
			return nil
		end
		return gy
	end

	local function pathClear(fromX, fromZ, fromY, to)
		local a = Vector3.new(fromX, fromY + bodyH, fromZ)
		local b = Vector3.new(to.X, to.Y + bodyH, to.Z)
		return Workspace:Spherecast(a, bodyR, b - a, obstacleParams) == nil
	end

	local function pickTarget(pos, y)
		for _ = 1, 30 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local dist = rng:NextNumber(def.MoveMin, def.MoveMax)
			local x, z = pos.X + math.cos(ang) * dist, pos.Z + math.sin(ang) * dist
			local gy = freeSpot(x, z)
			if gy then
				local to = Vector3.new(x, gy, z)
				if segmentMinRadius(pos, to) >= minR and pathClear(pos.X, pos.Z, y, to) then
					return to
				end
			end
		end
		return nil
	end

	local start
	for _ = 1, 300 do
		local r = rng:NextNumber(minR + 8, maxR - 8)
		local th = rng:NextNumber(0, math.pi * 2)
		local x, z = math.cos(th) * r, math.sin(th) * r
		local gy = freeSpot(x, z)
		if gy then
			start = Vector3.new(x, gy, z)
			break
		end
	end
	if not start then
		local x = (minR + maxR) / 2
		start = Vector3.new(x, groundAt(x, 0) or 0.5, 0)
		warn("Босс " .. def.Name .. ": не нашлось свободного места, ставлю в запасную точку")
	end

	local model, rig = build(K)
	model.Name = def.Name
	model:SetAttribute("BossType", def.Name)
	model:SetAttribute("Label", def.Label)
	model:SetAttribute("Zone", def.Zone)
	model:SetAttribute("State", "Idle")
	model:SetAttribute("Stunned", false)
	model:SetAttribute("Angry", false)
	model:SetAttribute("Enraged", false)

	local pos = Vector3.new(start.X, 0, start.Z)
	local y = start.Y
	local yaw = rng:NextNumber(0, math.pi * 2)

	local state = "Idle"
	local idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax) * 0.5
	local target = nil
	local walkTime, maxWalk = 0, 0
	local walk, phase, t = 0, 0, 0
	local look, lookTarget, lookTimer = 0, 0, 2
	local teleportSeen = model:GetAttribute("TeleportRequest") or 0

	model:PivotTo(CFrame.new(pos.X, y, pos.Z) * CFrame.Angles(0, yaw, 0))
	model.Parent = bossesFolder

	RunService.Heartbeat:Connect(function(dt)
		dt = math.min(dt, 0.1)
		t += dt
		local moving, turning = false, false

		local reqId = model:GetAttribute("TeleportRequest")
		if reqId and reqId ~= teleportSeen then
			teleportSeen = reqId
			local tx, ty, tz = model:GetAttribute("TeleportX"), model:GetAttribute("TeleportY"), model:GetAttribute("TeleportZ")
			if tx then
				pos = Vector3.new(tx, 0, tz)
				y = ty or y
				state = "Idle"
				idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax)
				model:SetAttribute("State", "Idle")
			end
		end

		if not model:GetAttribute("Stunned") then
			if model:GetAttribute("Angry") and _G.Combat then
				local targetPlayer = _G.Combat.GetChaseTarget(model)
				local hrp = targetPlayer and targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart")
				if hrp then
					local dx, dz = hrp.Position.X - pos.X, hrp.Position.Z - pos.Z
					local dist = math.sqrt(dx * dx + dz * dz)

					if model:GetAttribute("Enraged") then
						local snap = model:GetAttribute("EnrageSnap") or 12
						if dist <= snap then
							model:SetAttribute("Enraged", false)
						end
					end

					local desired = math.atan2(-dx, -dz)
					local diff = angleDiff(yaw, desired)
					local stepTurn = def.TurnSpeed * 1.6 * dt
					yaw += math.clamp(diff, -stepTurn, stepTurn)
					local speed = model:GetAttribute("Enraged") and (model:GetAttribute("EnrageSpeed") or def.WalkSpeed)
						or (model:GetAttribute("ChaseSpeed") or def.WalkSpeed)
					if math.abs(diff) < 0.7 then
						local move = math.min(speed * dt, dist)
						pos += Vector3.new(dx, 0, dz) / math.max(dist, 0.001) * move
						phase += move / (5 * K) * math.pi * 2
						moving = true
					else
						turning = true
						phase += dt * 3
					end
					if dist < _G.Combat.CatchRadius then
						_G.Combat.Caught(model, targetPlayer)
					end
				end
			elseif state == "Idle" then
				idleLeft -= dt
				lookTimer -= dt
				if lookTimer <= 0 then
					lookTarget = (rng:NextNumber() < 0.35) and 0 or rng:NextNumber(-0.9, 0.9)
					lookTimer = rng:NextNumber(2, 5)
				end
				if idleLeft <= 0 then
					local to = pickTarget(pos, y)
					if to then
						target = to
						state = "Walk"
						walkTime = 0
						maxWalk = (to - Vector3.new(pos.X, to.Y, pos.Z)).Magnitude / def.WalkSpeed * 3 + 4
						model:SetAttribute("State", "Walk")
					else
						idleLeft = rng:NextNumber(2, 4)
					end
				end
			else
				lookTarget = 0
				walkTime += dt
				local dx, dz = target.X - pos.X, target.Z - pos.Z
				local dist = math.sqrt(dx * dx + dz * dz)
				if dist < 1.5 or walkTime > maxWalk then
					state = "Idle"
					idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax)
					model:SetAttribute("State", "Idle")
				else
					local desired = math.atan2(-dx, -dz)
					local diff = angleDiff(yaw, desired)
					local stepTurn = def.TurnSpeed * dt
					yaw += math.clamp(diff, -stepTurn, stepTurn)
					if math.abs(diff) < 0.5 then
						local move = math.min(def.WalkSpeed * dt, dist)
						pos += Vector3.new(dx, 0, dz) / dist * move
						phase += move / (5 * K) * math.pi * 2
						moving = true
					else
						turning = true
						phase += dt * 3
					end
				end
			end
		end

		local r = math.sqrt(pos.X * pos.X + pos.Z * pos.Z)
		local isChasing = model:GetAttribute("Angry")
		if isChasing then
			if r > 0 and r < minR then
				pos = Vector3.new(pos.X / r * minR, 0, pos.Z / r * minR)
			end
		else
			if r > 0 and (r < minR or r > maxR) then
				local c = math.clamp(r, minR, maxR)
				pos = Vector3.new(pos.X / r * c, 0, pos.Z / r * c)
			end
		end

		local gy = groundAt(pos.X, pos.Z)
		if gy then
			y += (gy - y) * math.min(1, dt * 12)
		end

		local walkTarget = moving and 1 or (turning and 0.4 or 0)
		walk += (walkTarget - walk) * math.min(1, dt * 6)
		look += (lookTarget - look) * math.min(1, dt * 2.5)

		local bob = pose(rig, walk, phase, t, look)
		model:PivotTo(CFrame.new(pos.X, y + bob * 0.35 * K, pos.Z) * CFrame.Angles(0, yaw, 0))
	end)
end

for _, def in ipairs(CONFIG.Bosses) do
	for _ = 1, def.Count do
		spawnBoss(def)
		task.wait()
	end
end
```

### 4.6 MobManager (ServerScriptService, Script)

```lua
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local CONFIG = {
	ZoneMargin = 14,

	BaseCount = 6,
	RoadClearWidth = 14,
	RoadReach = 95,

	Mobs = {
		{
			Name = "AngryCarrot",
			Label = "Морковь",
			Builder = "Carrot",
			Zone = "Zone1",
			InnerZone = "Center",
			Count = 10,
			Scale = 1.5,
			Radius = 2.0,
			Height = 2.6,
			WalkSpeed = 11,
			TurnSpeed = 4,
			IdleMin = 3,
			IdleMax = 8,
			MoveMin = 12,
			MoveMax = 35,
			Loot = "Low",
		},
		{
			Name = "AngryTomato",
			Label = "Помидор",
			Builder = "Tomato",
			Zone = "Zone1",
			InnerZone = "Center",
			Count = 10,
			Scale = 1.5,
			Radius = 2.1,
			Height = 2.6,
			WalkSpeed = 9,
			TurnSpeed = 3.6,
			IdleMin = 3,
			IdleMax = 8,
			MoveMin = 12,
			MoveMax = 35,
			Loot = "Low",
		},
		{
			Name = "Pumpkin",
			Label = "Тыква",
			Builder = "Pumpkin",
			Zone = "Zone1",
			InnerZone = "Center",
			Count = 10,
			Scale = 1.6,
			Radius = 2.6,
			Height = 2.8,
			WalkSpeed = 7,
			TurnSpeed = 3,
			IdleMin = 4,
			IdleMax = 10,
			MoveMin = 10,
			MoveMax = 28,
			Loot = "Low",
		},
	},
}

local mapFolder = Workspace:WaitForChild("Map")
local terrain = Workspace.Terrain

local garden = mapFolder:WaitForChild("Garden")
garden:WaitForChild("Grass")
task.wait(0.5)

local mobsFolder = Instance.new("Folder")
mobsFolder.Name = "Mobs"
mobsFolder.Parent = mapFolder

local rng = Random.new()

local function tint(color, amount)
	return Color3.new(
		math.clamp(color.R * (1 + amount), 0, 1),
		math.clamp(color.G * (1 + amount), 0, 1),
		math.clamp(color.B * (1 + amount), 0, 1)
	)
end

local function angleDiff(a, b)
	return (b - a + math.pi) % (math.pi * 2) - math.pi
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = {terrain}

local function groundAt(x, z)
	local res = Workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -500, 0), groundParams)
	if res then
		return res.Position.Y, res.Normal
	end
	return nil, Vector3.yAxis
end

local obstacleParams = RaycastParams.new()
obstacleParams.FilterType = Enum.RaycastFilterType.Include
obstacleParams.FilterDescendantsInstances = {garden}
obstacleParams.RespectCanCollide = true

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include
overlapParams.FilterDescendantsInstances = {garden, mobsFolder}
overlapParams.RespectCanCollide = true

local roadDirs = {}
for i = 1, CONFIG.BaseCount do
	local a = math.rad(360 / CONFIG.BaseCount * (i - 1) + 180 / CONFIG.BaseCount)
	roadDirs[i] = {math.cos(a), math.sin(a)}
end

local function nearRoad(x, z, extra, inner)
	local half = CONFIG.RoadClearWidth + extra
	for _, d in ipairs(roadDirs) do
		local along = x * d[1] + z * d[2]
		local lateral = -x * d[2] + z * d[1]
		if along > inner - 20 and along < inner + CONFIG.RoadReach and math.abs(lateral) < half then
			return true
		end
	end
	return false
end

local function segmentMinRadius(a, b)
	local dx, dz = b.X - a.X, b.Z - a.Z
	local len2 = dx * dx + dz * dz
	local t = 0
	if len2 > 0 then
		t = math.clamp(-(a.X * dx + a.Z * dz) / len2, 0, 1)
	end
	local px, pz = a.X + dx * t, a.Z + dz * t
	return math.sqrt(px * px + pz * pz)
end

local function onBall(R, x, y)
	return -math.sqrt(math.max(0.05 * R, R * R - x * x - y * y))
end

local function legsAndArms(model, root, legLen, hipGap, shoulderY, armLen, bodyColor, bootColor, K, jointList)
	local Ball = Enum.PartType.Ball

	local function part(name, size, color, material, collide)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = Ball
		p.Size = size
		p.Color = color
		p.Material = material
		p.CanCollide = collide or false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local function joint(p0, p1, c0, c1)
		c1 = c1 or CFrame.new()
		p1.CFrame = p0.CFrame * c0 * c1:Inverse()
		local m = Instance.new("Motor6D")
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = c0
		m.C1 = c1
		m.Parent = p0
		return m
	end

	local legDia = 0.62 * K
	local footR = 0.55 * K

	local legs = {}
	for i, sx in ipairs({-1, 1}) do
		local leg = part("Leg", Vector3.new(legDia, legLen, legDia), tint(bodyColor, -0.04), Enum.Material.SmoothPlastic)
		local c0 = CFrame.new(sx * hipGap / 2, legLen, 0)
		local c1 = CFrame.new(0, legLen / 2, 0)
		legs[i] = {joint = joint(root, leg, c0, c1), base = c0, sx = sx}

		local foot = part("Foot", Vector3.new(footR * 1.7, footR, footR * 1.9), bootColor, Enum.Material.Leather)
		joint(leg, foot, CFrame.new(0, -legLen / 2, 0.12 * K), CFrame.new(0, 0, -0.1 * K))
	end

	local armDia = 0.5 * K
	local handR = 0.42 * K

	local arms = {}
	for _, sx in ipairs({-1, 1}) do
		local arm = part("Arm", Vector3.new(armDia, armLen, armDia), bodyColor, Enum.Material.SmoothPlastic)
		local c0 = CFrame.new(sx * (hipGap / 2 + 0.15 * K), shoulderY, 0) * CFrame.Angles(0, 0, sx * math.rad(18))
		local c1 = CFrame.new(0, armLen / 2, 0)
		arms[#arms + 1] = {joint = joint(root, arm, c0, c1), base = c0, sx = sx}

		local hand = part("Hand", Vector3.new(handR, handR, handR), bodyColor, Enum.Material.SmoothPlastic)
		joint(arm, hand, CFrame.new(0, -armLen / 2, 0), CFrame.new())

		local shoulder = part("Shoulder", Vector3.new(armDia * 1.2, armDia * 1.2, armDia * 1.2), bodyColor, Enum.Material.SmoothPlastic)
		joint(root, shoulder, c0, CFrame.new())
	end

	jointList.legs = legs
	jointList.arms = arms
end

local function poseSimple(rig, walk, phase, t)
	local sw = math.sin(phase) * walk
	for _, l in ipairs(rig.legs) do
		l.joint.C0 = l.base * CFrame.Angles(sw * l.sx * 0.7, 0, 0)
	end
	for _, a in ipairs(rig.arms) do
		local idle = math.sin(t * 1.3 + a.sx) * 0.1
		a.joint.C0 = a.base * CFrame.Angles(-sw * a.sx * 0.5 + idle, 0, 0)
	end
	return math.abs(math.sin(phase)) * walk
end

local BUILDERS = {}

BUILDERS.Carrot = function(K)
	local model = Instance.new("Model")
	model.Name = "AngryCarrot"

	local ORANGE = Color3.fromRGB(232, 118, 40)
	local LEAF = Color3.fromRGB(70, 142, 56)
	local BOOT = Color3.fromRGB(70, 48, 30)
	local DARK = Color3.fromRGB(35, 25, 15)

	local legLen = 1.5 * K
	local bodyLen = 2.6 * K
	local topR = 0.95 * K
	local tipR = 0.18 * K

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.5, 0.2, 0.5)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.Parent = model
	model.PrimaryPart = root

	local base = legLen

	local function rod(a, b, dTop, dBot, color)
		local d = b - a
		local len = d.Magnitude
		local mid = (a + b) / 2
		local up = (math.abs(d.Unit.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
		local p = Instance.new("Part")
		p.Name = "Body"
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(len, (dTop + dBot), (dTop + dBot))
		p.CFrame = CFrame.lookAt(mid, mid + d, up) * CFrame.Angles(0, math.rad(90), 0)
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local N = 6
	for i = 0, N - 1 do
		local t0, t1 = i / N, (i + 1) / N
		local r0 = tipR + (topR - tipR) * (t0 ^ 0.7)
		local r1 = tipR + (topR - tipR) * (t1 ^ 0.7)
		local a = Vector3.new(0, base + bodyLen * t0, 0)
		local b = Vector3.new(0, base + bodyLen * t1 + 0.05 * K, 0)
		rod(a, b, r1, r0, tint(ORANGE, (i % 2 == 0) and 0.04 or -0.04))
	end

	local topY = base + bodyLen
	local crown = Instance.new("Part")
	crown.Name = "Crown"
	crown.Shape = Enum.PartType.Ball
	crown.Size = Vector3.new(topR * 2.1, topR * 2.1, topR * 2.1)
	crown.CFrame = CFrame.new(0, topY, 0)
	crown.Color = tint(ORANGE, 0.06)
	crown.Material = Enum.Material.SmoothPlastic
	crown.Anchored = true
	crown.CanCollide = true
	crown.Parent = model

	for i = 1, 5 do
		local ang = i * (math.pi * 2 / 5) + rng:NextNumber(-0.15, 0.15)
		local leaf = Instance.new("Part")
		leaf.Name = "Leaf"
		leaf.Shape = Enum.PartType.Ball
		leaf.Size = Vector3.new(0.32, 0.32, 2.1) * K
		leaf.Color = LEAF
		leaf.Material = Enum.Material.Grass
		leaf.Anchored = true
		leaf.CanCollide = false
		leaf.CFrame = CFrame.new(math.cos(ang) * 0.25 * K, topY + 0.35 * K, math.sin(ang) * 0.25 * K)
			* CFrame.Angles(math.rad(rng:NextNumber(50, 65)), ang, 0)
		leaf.Parent = model
	end

	local faceY = topY - 0.1 * K
	local R = topR * 1.05
	for _, sx in ipairs({-1, 1}) do
		local ex, ey = sx * 0.4 * K, -0.05 * K
		local eye = Instance.new("Part")
		eye.Name = "Eye"
		eye.Shape = Enum.PartType.Ball
		eye.Size = Vector3.new(0.34, 0.34, 0.2) * K
		eye.Color = DARK
		eye.Material = Enum.Material.SmoothPlastic
		eye.Anchored = true
		eye.CanCollide = false
		eye.CFrame = CFrame.new(ex, faceY + ey, onBall(R, ex, ey) - 0.03 * K)
			* CFrame.Angles(0, 0, sx * math.rad(10))
		eye.Parent = model

		local brow = Instance.new("Part")
		brow.Name = "Brow"
		brow.Shape = Enum.PartType.Ball
		brow.Size = Vector3.new(0.5, 0.14, 0.16) * K
		brow.Color = DARK
		brow.Material = Enum.Material.SmoothPlastic
		brow.Anchored = true
		brow.CanCollide = false
		brow.CFrame = CFrame.new(ex, faceY + ey + 0.28 * K, onBall(R, ex, ey + 0.2 * K) - 0.02 * K)
			* CFrame.Angles(0, 0, sx * math.rad(28))
		brow.Parent = model
	end

	local mouth = Instance.new("Part")
	mouth.Name = "Mouth"
	mouth.Shape = Enum.PartType.Ball
	mouth.Size = Vector3.new(0.55, 0.16, 0.16) * K
	mouth.Color = DARK
	mouth.Material = Enum.Material.SmoothPlastic
	mouth.Anchored = true
	mouth.CanCollide = false
	mouth.CFrame = CFrame.new(0, faceY - 0.4 * K, onBall(R, 0, -0.4 * K) - 0.02 * K)
		* CFrame.Angles(0, 0, math.rad(180))
	mouth.Parent = model

	local jointList = {}
	legsAndArms(model, root, legLen, 0.8 * K, base + bodyLen * 0.28, 1.3 * K, ORANGE, BOOT, K, jointList)

	return model, jointList
end

BUILDERS.Tomato = function(K)
	local model = Instance.new("Model")
	model.Name = "AngryTomato"

	local RED = Color3.fromRGB(214, 48, 42)
	local LEAF = Color3.fromRGB(70, 142, 56)
	local BOOT = Color3.fromRGB(60, 40, 30)
	local DARK = Color3.fromRGB(35, 25, 15)

	local legLen = 1.4 * K
	local R = 1.15 * K

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.5, 0.2, 0.5)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.Parent = model
	model.PrimaryPart = root

	local bodyY = legLen + R * 0.9
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(R * 2, R * 1.9, R * 2)
	body.Color = RED
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = true
	body.CFrame = CFrame.new(0, bodyY, 0)
	body.Parent = model

	local shine = Instance.new("Part")
	shine.Name = "Shine"
	shine.Shape = Enum.PartType.Ball
	shine.Size = Vector3.new(0.45, 0.3, 0.1) * K
	shine.Color = tint(RED, 0.35)
	shine.Material = Enum.Material.SmoothPlastic
	shine.Anchored = true
	shine.CanCollide = false
	shine.CFrame = CFrame.new(-0.5 * K, bodyY + 0.5 * K, onBall(R, -0.5 * K, 0.5 * K) - 0.04 * K)
	shine.Parent = model

	for i = 1, 5 do
		local ang = i * (math.pi * 2 / 5)
		local leaf = Instance.new("Part")
		leaf.Name = "Leaf"
		leaf.Shape = Enum.PartType.Ball
		leaf.Size = Vector3.new(0.3, 0.24, 1.0) * K
		leaf.Color = LEAF
		leaf.Material = Enum.Material.Grass
		leaf.Anchored = true
		leaf.CanCollide = false
		leaf.CFrame = CFrame.new(math.cos(ang) * 0.3 * K, bodyY + R * 0.98, math.sin(ang) * 0.3 * K)
			* CFrame.Angles(math.rad(60), ang, 0)
		leaf.Parent = model
	end
	local stem = Instance.new("Part")
	stem.Name = "Stem"
	stem.Shape = Enum.PartType.Ball
	stem.Size = Vector3.new(0.22, 0.45, 0.22) * K
	stem.Color = LEAF
	stem.Material = Enum.Material.Grass
	stem.Anchored = true
	stem.CanCollide = false
	stem.CFrame = CFrame.new(0, bodyY + R * 1.05, 0)
	stem.Parent = model

	local faceY = bodyY - 0.15 * K
	for _, sx in ipairs({-1, 1}) do
		local ex, ey = sx * 0.42 * K, 0.1 * K
		local eye = Instance.new("Part")
		eye.Name = "Eye"
		eye.Shape = Enum.PartType.Ball
		eye.Size = Vector3.new(0.36, 0.36, 0.2) * K
		eye.Color = DARK
		eye.Material = Enum.Material.SmoothPlastic
		eye.Anchored = true
		eye.CanCollide = false
		eye.CFrame = CFrame.new(ex, faceY + ey, onBall(R, ex, ey - (faceY - bodyY)) - 0.03 * K)
		eye.Parent = model

		local brow = Instance.new("Part")
		brow.Name = "Brow"
		brow.Shape = Enum.PartType.Ball
		brow.Size = Vector3.new(0.5, 0.14, 0.16) * K
		brow.Color = DARK
		brow.Material = Enum.Material.SmoothPlastic
		brow.Anchored = true
		brow.CanCollide = false
		brow.CFrame = CFrame.new(ex, faceY + ey + 0.32 * K, onBall(R, ex, ey + 0.32 * K - (faceY - bodyY)) - 0.02 * K)
			* CFrame.Angles(0, 0, sx * math.rad(30))
		brow.Parent = model
	end

	local mouth = Instance.new("Part")
	mouth.Name = "Mouth"
	mouth.Shape = Enum.PartType.Ball
	mouth.Size = Vector3.new(0.6, 0.18, 0.16) * K
	mouth.Color = DARK
	mouth.Material = Enum.Material.SmoothPlastic
	mouth.Anchored = true
	mouth.CanCollide = false
	local my = -0.35 * K
	mouth.CFrame = CFrame.new(0, faceY + my, onBall(R, 0, my - (faceY - bodyY)) - 0.02 * K)
		* CFrame.Angles(0, 0, math.rad(180))
	mouth.Parent = model

	local jointList = {}
	legsAndArms(model, root, legLen, 0.85 * K, bodyY - R * 0.2, 1.25 * K, RED, BOOT, K, jointList)

	return model, jointList
end

BUILDERS.Pumpkin = function(K)
	local model = Instance.new("Model")
	model.Name = "Pumpkin"

	local ORANGE = Color3.fromRGB(222, 120, 34)
	local STEM = Color3.fromRGB(96, 126, 60)
	local BOOT = Color3.fromRGB(60, 44, 30)
	local GLOW = Color3.fromRGB(255, 200, 60)

	local legLen = 1.4 * K
	local Rx, Ry = 1.35 * K, 1.15 * K

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.5, 0.2, 0.5)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.Parent = model
	model.PrimaryPart = root

	local bodyY = legLen + Ry * 0.95
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(Rx * 2, Ry * 2, Rx * 2)
	body.Color = ORANGE
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = true
	body.CFrame = CFrame.new(0, bodyY, 0)
	body.Parent = model

	for i = 1, 8 do
		local ang = i * (math.pi / 4)
		local rib = Instance.new("Part")
		rib.Name = "Rib"
		rib.Shape = Enum.PartType.Ball
		rib.Size = Vector3.new(0.14, Ry * 1.9, 0.55) * K
		rib.Color = tint(ORANGE, -0.1)
		rib.Material = Enum.Material.SmoothPlastic
		rib.Anchored = true
		rib.CanCollide = false
		rib.CFrame = CFrame.new(0, bodyY, 0) * CFrame.Angles(0, ang, 0) * CFrame.new(Rx * 0.94, 0, 0)
		rib.Parent = model
	end

	local stemA = Instance.new("Part")
	stemA.Name = "Stem"
	stemA.Shape = Enum.PartType.Ball
	stemA.Size = Vector3.new(0.4, 0.7, 0.4) * K
	stemA.Color = STEM
	stemA.Material = Enum.Material.Grass
	stemA.Anchored = true
	stemA.CanCollide = false
	stemA.CFrame = CFrame.new(0, bodyY + Ry * 0.95, 0)
	stemA.Parent = model
	local stemB = Instance.new("Part")
	stemB.Name = "Stem"
	stemB.Shape = Enum.PartType.Ball
	stemB.Size = Vector3.new(0.32, 0.5, 0.32) * K
	stemB.Color = STEM
	stemB.Material = Enum.Material.Grass
	stemB.Anchored = true
	stemB.CanCollide = false
	stemB.CFrame = CFrame.new(0.2 * K, bodyY + Ry * 1.3, 0) * CFrame.Angles(0, 0, math.rad(35))
	stemB.Parent = model

	local R = Rx
	for _, sx in ipairs({-1, 1}) do
		local ex, ey = sx * 0.46 * K, 0.15 * K
		local eye = Instance.new("Part")
		eye.Name = "Eye"
		eye.Shape = Enum.PartType.Ball
		eye.Size = Vector3.new(0.44, 0.44, 0.2) * K
		eye.Color = GLOW
		eye.Material = Enum.Material.Neon
		eye.Anchored = true
		eye.CanCollide = false
		eye.CFrame = CFrame.new(ex, bodyY + ey, onBall(R, ex, ey) - 0.05 * K)
			* CFrame.Angles(0, 0, sx * math.rad(20))
		eye.Parent = model
	end
	local mouth = Instance.new("Part")
	mouth.Name = "Mouth"
	mouth.Shape = Enum.PartType.Ball
	mouth.Size = Vector3.new(0.9, 0.3, 0.2) * K
	mouth.Color = GLOW
	mouth.Material = Enum.Material.Neon
	mouth.Anchored = true
	mouth.CanCollide = false
	local my = -0.4 * K
	mouth.CFrame = CFrame.new(0, bodyY + my, onBall(R, 0, my) - 0.05 * K)
	mouth.Parent = model
	for _, sx in ipairs({-1.6, -0.55, 0.55, 1.6}) do
		local tx = sx * 0.13 * K
		local tooth = Instance.new("Part")
		tooth.Name = "Tooth"
		tooth.Shape = Enum.PartType.Ball
		tooth.Size = Vector3.new(0.14, 0.18, 0.12) * K
		tooth.Color = ORANGE
		tooth.Material = Enum.Material.SmoothPlastic
		tooth.Anchored = true
		tooth.CanCollide = false
		tooth.CFrame = CFrame.new(tx, bodyY + my - 0.02 * K, onBall(R, tx, my) - 0.07 * K)
		tooth.Parent = model
	end

	local jointList = {}
	legsAndArms(model, root, legLen, 0.9 * K, bodyY - Ry * 0.15, 1.25 * K, ORANGE, BOOT, K, jointList)

	return model, jointList
end

local POSERS = {Carrot = poseSimple, Tomato = poseSimple, Pumpkin = poseSimple}

local function spawnMob(def)
	local build = BUILDERS[def.Builder]
	local pose = POSERS[def.Builder]

	local inner = mapFolder:WaitForChild(def.InnerZone).Size.Y / 2
	local outer = mapFolder:WaitForChild(def.Zone).Size.Y / 2
	local minR = inner + CONFIG.ZoneMargin
	local maxR = outer - CONFIG.ZoneMargin

	local K = def.Scale
	local bodyR = def.Radius
	local bodyH = def.Height

	local function freeSpot(x, z)
		local r = math.sqrt(x * x + z * z)
		if r < minR or r > maxR then return nil end
		if nearRoad(x, z, bodyR, inner) then return nil end
		local gy, n = groundAt(x, z)
		if not gy or n.Y < 0.75 then return nil end
		if #Workspace:GetPartBoundsInRadius(Vector3.new(x, gy + bodyH, z), bodyR, overlapParams) > 0 then
			return nil
		end
		return gy
	end

	local function pathClear(fromX, fromZ, fromY, to)
		local a = Vector3.new(fromX, fromY + bodyH, fromZ)
		local b = Vector3.new(to.X, to.Y + bodyH, to.Z)
		return Workspace:Spherecast(a, bodyR, b - a, obstacleParams) == nil
	end

	local function pickTarget(pos, y)
		for _ = 1, 20 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local dist = rng:NextNumber(def.MoveMin, def.MoveMax)
			local x, z = pos.X + math.cos(ang) * dist, pos.Z + math.sin(ang) * dist
			local gy = freeSpot(x, z)
			if gy then
				local to = Vector3.new(x, gy, z)
				if segmentMinRadius(pos, to) >= minR and pathClear(pos.X, pos.Z, y, to) then
					return to
				end
			end
		end
		return nil
	end

	local start
	for _ = 1, 200 do
		local r = rng:NextNumber(minR + 4, maxR - 4)
		local th = rng:NextNumber(0, math.pi * 2)
		local x, z = math.cos(th) * r, math.sin(th) * r
		local gy = freeSpot(x, z)
		if gy then
			start = Vector3.new(x, gy, z)
			break
		end
	end
	if not start then
		local x = (minR + maxR) / 2
		start = Vector3.new(x, groundAt(x, 0) or 0.5, 0)
	end

	local model, rig = build(K)
	model.Name = def.Name
	model:SetAttribute("MobType", def.Name)
	model:SetAttribute("Label", def.Label)
	model:SetAttribute("Zone", def.Zone)
	model:SetAttribute("Loot", def.Loot)
	model:SetAttribute("State", "Idle")
	model:SetAttribute("Stunned", false)
	model:SetAttribute("Angry", false)
	model:SetAttribute("Enraged", false)

	local pos = Vector3.new(start.X, 0, start.Z)
	local y = start.Y
	local yaw = rng:NextNumber(0, math.pi * 2)

	local state = "Idle"
	local idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax) * 0.5
	local target = nil
	local walkTime, maxWalk = 0, 0
	local walk, phase, t = 0, 0, 0
	local teleportSeen = model:GetAttribute("TeleportRequest") or 0

	model:PivotTo(CFrame.new(pos.X, y, pos.Z) * CFrame.Angles(0, yaw, 0))
	model.Parent = mobsFolder

	RunService.Heartbeat:Connect(function(dt)
		dt = math.min(dt, 0.1)
		t += dt
		local moving, turning = false, false

		local reqId = model:GetAttribute("TeleportRequest")
		if reqId and reqId ~= teleportSeen then
			teleportSeen = reqId
			local tx, ty, tz = model:GetAttribute("TeleportX"), model:GetAttribute("TeleportY"), model:GetAttribute("TeleportZ")
			if tx then
				pos = Vector3.new(tx, 0, tz)
				y = ty or y
				state = "Idle"
				idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax)
				model:SetAttribute("State", "Idle")
			end
		end

		if not model:GetAttribute("Stunned") then
			if model:GetAttribute("Angry") and _G.Combat then
				local targetPlayer = _G.Combat.GetChaseTarget(model)
				local hrp = targetPlayer and targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart")
				if hrp then
					local dx, dz = hrp.Position.X - pos.X, hrp.Position.Z - pos.Z
					local dist = math.sqrt(dx * dx + dz * dz)

					if model:GetAttribute("Enraged") then
						local snap = model:GetAttribute("EnrageSnap") or 12
						if dist <= snap then
							model:SetAttribute("Enraged", false)
						end
					end

					local desired = math.atan2(-dx, -dz)
					local diff = angleDiff(yaw, desired)
					local stepTurn = def.TurnSpeed * 1.6 * dt
					yaw += math.clamp(diff, -stepTurn, stepTurn)
					local speed = model:GetAttribute("Enraged") and (model:GetAttribute("EnrageSpeed") or def.WalkSpeed)
						or (model:GetAttribute("ChaseSpeed") or def.WalkSpeed)
					if math.abs(diff) < 0.7 then
						local move = math.min(speed * dt, dist)
						pos += Vector3.new(dx, 0, dz) / math.max(dist, 0.001) * move
						phase += move / (2.4 * K) * math.pi * 2
						moving = true
					else
						turning = true
						phase += dt * 4
					end
					if dist < _G.Combat.CatchRadius then
						_G.Combat.Caught(model, targetPlayer)
					end
				end
			elseif state == "Idle" then
				idleLeft -= dt
				if idleLeft <= 0 then
					local to = pickTarget(pos, y)
					if to then
						target = to
						state = "Walk"
						walkTime = 0
						maxWalk = (to - Vector3.new(pos.X, to.Y, pos.Z)).Magnitude / def.WalkSpeed * 3 + 3
						model:SetAttribute("State", "Walk")
					else
						idleLeft = rng:NextNumber(1.5, 3)
					end
				end
			else
				walkTime += dt
				local dx, dz = target.X - pos.X, target.Z - pos.Z
				local dist = math.sqrt(dx * dx + dz * dz)
				if dist < 1.2 or walkTime > maxWalk then
					state = "Idle"
					idleLeft = rng:NextNumber(def.IdleMin, def.IdleMax)
					model:SetAttribute("State", "Idle")
				else
					local desired = math.atan2(-dx, -dz)
					local diff = angleDiff(yaw, desired)
					local stepTurn = def.TurnSpeed * dt
					yaw += math.clamp(diff, -stepTurn, stepTurn)
					if math.abs(diff) < 0.6 then
						local move = math.min(def.WalkSpeed * dt, dist)
						pos += Vector3.new(dx, 0, dz) / dist * move
						phase += move / (2.2 * K) * math.pi * 2
						moving = true
					else
						turning = true
						phase += dt * 4
					end
				end
			end
		end

		local r = math.sqrt(pos.X * pos.X + pos.Z * pos.Z)
		local isChasing = model:GetAttribute("Angry")
		if isChasing then
			if r > 0 and r < minR then
				pos = Vector3.new(pos.X / r * minR, 0, pos.Z / r * minR)
			end
		else
			if r > 0 and (r < minR or r > maxR) then
				local c = math.clamp(r, minR, maxR)
				pos = Vector3.new(pos.X / r * c, 0, pos.Z / r * c)
			end
		end

		local gy = groundAt(pos.X, pos.Z)
		if gy then
			y += (gy - y) * math.min(1, dt * 12)
		end

		local walkTarget = moving and 1 or (turning and 0.4 or 0)
		walk += (walkTarget - walk) * math.min(1, dt * 7)

		local bob = pose(rig, walk, phase, t)
		model:PivotTo(CFrame.new(pos.X, y + bob * 0.2 * K, pos.Z) * CFrame.Angles(0, yaw, 0))
	end)
end

for _, def in ipairs(CONFIG.Mobs) do
	for _ = 1, def.Count do
		spawnMob(def)
		task.wait()
	end
end
```

### 4.7 MoneyManager (ServerScriptService, Script)

```lua
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

local CONFIG = {
	StartMoney = 100,
	StoreName = "PlayerData_v1",
	AutoSaveSeconds = 60,
	LoadAttempts = 3,
}

local store = DataStoreService:GetDataStore(CONFIG.StoreName)

local sessions = {}

local function keyFor(player)
	return "Player_" .. player.UserId
end

local function newData()
	return {Money = CONFIG.StartMoney, Beakers = 0, Weapons = {}}
end

local function saveData(player)
	local s = sessions[player]
	if not s or not s.Loaded then
		return true
	end
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(player), function()
			return s.Data
		end)
	end)
	if ok then
		s.Dirty = false
	else
		warn("Не удалось сохранить данные игрока " .. player.Name .. ": " .. tostring(err))
	end
	return ok
end

local function onPlayerAdded(player)
	local session = {Data = nil, Loaded = false, Dirty = false}
	sessions[player] = session

	local ok, result
	for attempt = 1, CONFIG.LoadAttempts do
		ok, result = pcall(function()
			return store:GetAsync(keyFor(player))
		end)
		if ok then break end
		warn("Загрузка данных, попытка " .. attempt .. " не удалась: " .. tostring(result))
		task.wait(1)
	end

	if not player.Parent then
		sessions[player] = nil
		return
	end

	if ok then
		if result == nil then
			session.Data = newData()
			session.Loaded = true
			saveData(player)
		else
			session.Data = result
			session.Loaded = true
			if type(session.Data.Money) ~= "number" then
				session.Data.Money = CONFIG.StartMoney
			end
			if type(session.Data.Beakers) ~= "number" then
				session.Data.Beakers = 0
			end
			if type(session.Data.Weapons) ~= "table" then
				session.Data.Weapons = {}
			end
		end
	else
		session.Data = newData()
		warn("DataStore недоступен. Прогресс этого игрока в этой сессии сохранён не будет. "
			.. "Проверь: игра сохранена в Roblox и включён Studio Access to API Services (Game Settings, Security).")
	end

	player:SetAttribute("Money", session.Data.Money)
	player:SetAttribute("Beakers", session.Data.Beakers)
end

local function onPlayerRemoving(player)
	saveData(player)
	sessions[player] = nil
end

local function getMoney(player)
	local s = sessions[player]
	return s and s.Data and s.Data.Money or 0
end

local function setMoney(player, amount)
	local s = sessions[player]
	if not s or not s.Data then return false end
	amount = math.max(0, math.floor(amount))
	s.Data.Money = amount
	s.Dirty = true
	player:SetAttribute("Money", amount)
	return true
end

local function validAmount(amount)
	return type(amount) == "number" and amount == amount and amount >= 0
end

local function getBeakers(player)
	local s = sessions[player]
	return s and s.Data and s.Data.Beakers or 0
end

local function addBeakers(player, amount)
	local s = sessions[player]
	if not s or not s.Data then return false end
	s.Data.Beakers = math.max(0, (s.Data.Beakers or 0) + amount)
	s.Dirty = true
	player:SetAttribute("Beakers", s.Data.Beakers)
	return true
end

local function getOwnedWeapons(player)
	local s = sessions[player]
	if not s or not s.Data or not s.Data.Weapons then return {} end
	return s.Data.Weapons
end

local function addOwnedWeapon(player, weaponId)
	local s = sessions[player]
	if not s or not s.Data then return false end
	s.Data.Weapons = s.Data.Weapons or {}
	for _, id in ipairs(s.Data.Weapons) do
		if id == weaponId then return true end
	end
	table.insert(s.Data.Weapons, weaponId)
	s.Dirty = true
	return true
end

_G.Money = {
	Get = getMoney,
	Set = setMoney,
	Add = function(player, amount)
		if not validAmount(amount) then return false end
		return setMoney(player, getMoney(player) + amount)
	end,
	Spend = function(player, amount)
		if not validAmount(amount) then return false end
		if getMoney(player) < amount then return false end
		return setMoney(player, getMoney(player) - amount)
	end,
	GetBeakers = getBeakers,
	AddBeakers = addBeakers,
	GetOwnedWeapons = getOwnedWeapons,
	AddOwnedWeapon = addOwnedWeapon,
}

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

task.spawn(function()
	while true do
		task.wait(CONFIG.AutoSaveSeconds)
		for player, s in pairs(sessions) do
			if s.Dirty then
				saveData(player)
			end
		end
	end
end)

game:BindToClose(function()
	for player, s in pairs(sessions) do
		if s.Dirty then
			saveData(player)
		end
	end
end)
```

### 4.8 MoneyUI (StarterPlayerScripts, LocalScript)

```lua
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GREEN = Color3.fromRGB(120, 230, 130)
local RED = Color3.fromRGB(255, 110, 100)

local onPhone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local bottomOffset = onPhone and 190 or 24

local gui = Instance.new("ScreenGui")
gui.Name = "MoneyGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Name = "MoneyPanel"
panel.AnchorPoint = Vector2.new(0, 1)
panel.Position = UDim2.new(0, 24, 1, -bottomOffset)
panel.Size = UDim2.fromOffset(210, 56)
panel.BackgroundColor3 = Color3.fromRGB(24, 26, 32)
panel.BackgroundTransparency = 0.12
panel.Parent = gui

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 14)
panelCorner.Parent = panel

local panelStroke = Instance.new("UIStroke")
panelStroke.Thickness = 2
panelStroke.Color = Color3.fromRGB(90, 200, 110)
panelStroke.Parent = panel

local scale = Instance.new("UIScale")
scale.Parent = panel

local coin = Instance.new("Frame")
coin.AnchorPoint = Vector2.new(0, 0.5)
coin.Position = UDim2.new(0, 10, 0.5, 0)
coin.Size = UDim2.fromOffset(38, 38)
coin.BackgroundColor3 = Color3.fromRGB(246, 196, 60)
coin.Parent = panel

local coinCorner = Instance.new("UICorner")
coinCorner.CornerRadius = UDim.new(0.5, 0)
coinCorner.Parent = coin

local coinStroke = Instance.new("UIStroke")
coinStroke.Thickness = 2
coinStroke.Color = Color3.fromRGB(170, 120, 20)
coinStroke.Parent = coin

local coinText = Instance.new("TextLabel")
coinText.Size = UDim2.new(1, 0, 1, 0)
coinText.BackgroundTransparency = 1
coinText.Text = "$"
coinText.Font = Enum.Font.GothamBold
coinText.TextSize = 24
coinText.TextColor3 = Color3.fromRGB(120, 78, 10)
coinText.Parent = coin

local label = Instance.new("TextLabel")
label.Position = UDim2.new(0, 58, 0, 0)
label.Size = UDim2.new(1, -68, 1, 0)
label.BackgroundTransparency = 1
label.Text = "..."
label.Font = Enum.Font.GothamBold
label.TextSize = 28
label.TextColor3 = GREEN
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextTruncate = Enum.TextTruncate.AtEnd
label.Parent = panel

local function format(n)
	local s = tostring(math.floor(n))
	local withCommas = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	withCommas = withCommas:gsub("^,", "")
	return "$" .. withCommas
end

local shown = Instance.new("NumberValue")
shown.Parent = gui
shown.Changed:Connect(function(v)
	label.Text = format(v + 0.5)
end)

local current = nil

local function onMoneyChanged()
	local value = player:GetAttribute("Money")
	if value == nil then return end

	if current == nil then
		current = value
		shown.Value = value
		label.Text = format(value)
		return
	end

	local diff = value - current
	current = value
	if diff == 0 then return end

	TweenService:Create(shown, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Value = value}):Play()

	local up = diff > 0
	scale.Scale = 1.12
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
	label.TextColor3 = up and Color3.fromRGB(200, 255, 205) or RED
	TweenService:Create(label, TweenInfo.new(0.6), {TextColor3 = GREEN}):Play()

	local pop = Instance.new("TextLabel")
	pop.AnchorPoint = Vector2.new(0, 1)
	pop.Position = UDim2.new(0, 62, 0, -2)
	pop.Size = UDim2.fromOffset(150, 28)
	pop.BackgroundTransparency = 1
	pop.Text = (up and "+" or "-") .. format(math.abs(diff))
	pop.Font = Enum.Font.GothamBold
	pop.TextSize = 22
	pop.TextColor3 = up and GREEN or RED
	pop.TextStrokeTransparency = 0.5
	pop.TextXAlignment = Enum.TextXAlignment.Left
	pop.Parent = panel

	local tween = TweenService:Create(pop, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 62, 0, -30),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	tween.Completed:Connect(function()
		pop:Destroy()
	end)
	tween:Play()
end

player:GetAttributeChangedSignal("Money"):Connect(onMoneyChanged)
onMoneyChanged()
```

### 4.9 WeaponShop (ServerScriptService, Script)

```lua
local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local CONFIG = {
	Weapons = {
		{Id = "Net", Name = "Сетка", Price = 25, Description = "Оглушает цель на короткое время"},
	},
}

local mapFolder = Workspace:WaitForChild("Map")
local stations = mapFolder:WaitForChild("Stations")
local stall = stations:WaitForChild("WeaponTrader")
local counter = stall:WaitForChild("Counter")

local remote = ReplicatedStorage:FindFirstChild("WeaponShopRemote")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "WeaponShopRemote"
	remote.Parent = ReplicatedStorage
end

-- Инструмент без Handle: сетку и позу рисует клиентский скрипт NetAnimation
local function buildNetTool()
	local tool = Instance.new("Tool")
	tool.Name = "Net"
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.ToolTip = "Сетка"
	tool:SetAttribute("Kind", "Net")
	return tool
end

local templates = {
	Net = buildNetTool(),
}
for _, t in pairs(templates) do
	t.Parent = ServerStorage
end

local function giveTool(player, id)
	local backpack = player:FindFirstChild("Backpack")
	local char = player.Character
	if not backpack then return end
	if backpack:FindFirstChild(id) or (char and char:FindFirstChild(id)) then return end
	local template = templates[id]
	if not template then return end
	local tool = template:Clone()
	tool.Parent = backpack
end

remote.OnServerEvent:Connect(function(player, action, weaponId)
	if action == "RequestCatalog" then
		remote:FireClient(player, "Catalog", CONFIG.Weapons)
	elseif action == "Buy" then
		local info
		for _, w in ipairs(CONFIG.Weapons) do
			if w.Id == weaponId then info = w break end
		end
		if not info then return end

		local backpack = player:FindFirstChild("Backpack")
		local char = player.Character
		if not backpack then return end

		local already = backpack:FindFirstChild(info.Id) or (char and char:FindFirstChild(info.Id))
		if already then
			remote:FireClient(player, "BuyResult", false, "Уже куплено")
			return
		end

		if not _G.Money or not _G.Money.Spend(player, info.Price) then
			remote:FireClient(player, "BuyResult", false, "Недостаточно денег")
			return
		end

		giveTool(player, info.Id)

		if _G.Money.AddOwnedWeapon then
			_G.Money.AddOwnedWeapon(player, info.Id)
		end

		remote:FireClient(player, "BuyResult", true, info.Name)
	end
end)

local function onPlayerAdded(player)
	player.CharacterAdded:Connect(function()
		task.wait(1)
		if _G.Money and _G.Money.GetOwnedWeapons then
			for _, id in ipairs(_G.Money.GetOwnedWeapons(player)) do
				giveTool(player, id)
			end
		end
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

local prompt = Instance.new("ProximityPrompt")
prompt.ActionText = "Открыть прилавок"
prompt.ObjectText = "Торговец оружия"
prompt.HoldDuration = 0.2
prompt.MaxActivationDistance = 12
prompt.RequiresLineOfSight = false
prompt.Parent = counter

prompt.Triggered:Connect(function(player)
	remote:FireClient(player, "Open")
end)
```

### 4.10 WeaponShopUI (StarterPlayerScripts, LocalScript)

```lua
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remote = ReplicatedStorage:WaitForChild("WeaponShopRemote")

local gui = Instance.new("ScreenGui")
gui.Name = "WeaponShopGui"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = playerGui

local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
backdrop.BackgroundTransparency = 0.5
backdrop.Parent = gui

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(420, 420)
panel.BackgroundColor3 = Color3.fromRGB(40, 32, 24)
panel.Parent = backdrop

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 14)
corner.Parent = panel

local stroke = Instance.new("UIStroke")
stroke.Thickness = 2
stroke.Color = Color3.fromRGB(180, 140, 90)
stroke.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -20, 0, 50)
title.Position = UDim2.new(0, 10, 0, 10)
title.BackgroundTransparency = 1
title.Text = "Торговец оружия"
title.Font = Enum.Font.GothamBold
title.TextSize = 26
title.TextColor3 = Color3.fromRGB(240, 220, 190)
title.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -10, 0, 10)
closeBtn.Size = UDim2.fromOffset(34, 34)
closeBtn.Text = "X"
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 18
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.BackgroundColor3 = Color3.fromRGB(120, 40, 40)
closeBtn.Parent = panel
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.new(0, 10, 0, 70)
list.Size = UDim2.new(1, -20, 1, -80)
list.BackgroundTransparency = 1
list.ScrollBarThickness = 6
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new(0, 0, 0, 0)
list.Parent = panel

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 10)
layout.Parent = list

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -20, 0, 24)
statusLabel.Position = UDim2.new(0, 10, 1, -30)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = ""
statusLabel.Font = Enum.Font.GothamBold
statusLabel.TextSize = 16
statusLabel.TextColor3 = Color3.fromRGB(120, 230, 130)
statusLabel.Parent = panel

local function closeShop()
	gui.Enabled = false
end
closeBtn.MouseButton1Click:Connect(closeShop)

local function buildCard(info)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 90)
	card.BackgroundColor3 = Color3.fromRGB(58, 46, 34)
	card.Parent = list
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)

	local name = Instance.new("TextLabel")
	name.Position = UDim2.new(0, 14, 0, 10)
	name.Size = UDim2.new(1, -140, 0, 26)
	name.BackgroundTransparency = 1
	name.Text = info.Name
	name.Font = Enum.Font.GothamBold
	name.TextSize = 20
	name.TextColor3 = Color3.fromRGB(240, 220, 190)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Parent = card

	local desc = Instance.new("TextLabel")
	desc.Position = UDim2.new(0, 14, 0, 38)
	desc.Size = UDim2.new(1, -140, 0, 40)
	desc.BackgroundTransparency = 1
	desc.Text = info.Description or ""
	desc.Font = Enum.Font.Gotham
	desc.TextSize = 14
	desc.TextWrapped = true
	desc.TextColor3 = Color3.fromRGB(200, 190, 175)
	desc.TextXAlignment = Enum.TextXAlignment.Left
	desc.TextYAlignment = Enum.TextYAlignment.Top
	desc.Parent = card

	local buyBtn = Instance.new("TextButton")
	buyBtn.AnchorPoint = Vector2.new(1, 0.5)
	buyBtn.Position = UDim2.new(1, -14, 0.5, 0)
	buyBtn.Size = UDim2.fromOffset(100, 44)
	buyBtn.Text = "$" .. info.Price
	buyBtn.Font = Enum.Font.GothamBold
	buyBtn.TextSize = 18
	buyBtn.TextColor3 = Color3.new(1, 1, 1)
	buyBtn.BackgroundColor3 = Color3.fromRGB(70, 140, 70)
	buyBtn.Parent = card
	Instance.new("UICorner", buyBtn).CornerRadius = UDim.new(0, 8)

	buyBtn.MouseButton1Click:Connect(function()
		remote:FireServer("Buy", info.Id)
	end)
end

remote.OnClientEvent:Connect(function(action, a, b)
	if action == "Open" then
		gui.Enabled = true
		statusLabel.Text = ""
		remote:FireServer("RequestCatalog")
	elseif action == "Catalog" then
		for _, child in ipairs(list:GetChildren()) do
			if child:IsA("Frame") then child:Destroy() end
		end
		for _, info in ipairs(a) do
			buildCard(info)
		end
	elseif action == "BuyResult" then
		local ok, msg = a, b
		statusLabel.Text = msg
		statusLabel.TextColor3 = ok and Color3.fromRGB(120, 230, 130) or Color3.fromRGB(255, 110, 100)
	end
end)
```

### 4.11 CombatManager (ServerScriptService, Script) — центральный игровой модуль

```lua
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CONFIG = {
	NetStunDuration = 2,
	PickupStunBonus = 2,
	GrabWindow = 5,
	MobBeakerCount = 1,
	BossBeakerCount = 1,
	PlayerBaseSpeed = 16,
	MobChaseMultiplier = 1.1,
	BossChaseMultiplier = 1.4,
	EnrageSpeedMultiplier = 2.0,
	EnrageSnapRadius = 12,
	CatchRadius = 6,
	PickupRadius = 5,
	DeliverReward = 15,
	BeakerScale = 2,
	CarryHeight = 6,
	CarrySpacing = 2.2,
	NetRange = 45,
	NetRadius = 3.5,
	NetCooldown = 1.2,
	NetReleaseDelay = 0.22,
	NetFlightSpeed = 80,
	SafeZoneName = "Center",
}

local mapFolder = Workspace:WaitForChild("Map")
local terrain = Workspace.Terrain
local mobsFolder = mapFolder:WaitForChild("Mobs")
local bossesFolder = mapFolder:WaitForChild("Bosses")
local safeRadius = mapFolder:WaitForChild(CONFIG.SafeZoneName).Size.Y / 2

local remote = ReplicatedStorage:FindFirstChild("FireNet")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "FireNet"
	remote.Parent = ReplicatedStorage
end

local fx = ReplicatedStorage:FindFirstChild("NetFX")
if not fx then
	fx = Instance.new("RemoteEvent")
	fx.Name = "NetFX"
	fx.Parent = ReplicatedStorage
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = {terrain}
local function groundAt(x, z)
	local res = Workspace:Raycast(Vector3.new(x, 260, z), Vector3.new(0, -520, 0), groundParams)
	return res and res.Position.Y or 0.5
end

local carried = {}
local groundBeakers = {}
local activeBeakers = {}

local function isBossModel(model)
	return model:GetAttribute("BossType") ~= nil
end

local function makeBeaker()
	local S = CONFIG.BeakerScale

	local glass = Instance.new("Part")
	glass.Name = "Mensurka"
	glass.Shape = Enum.PartType.Cylinder
	glass.Size = Vector3.new(1.5, 1.0, 1.0) * S
	glass.Color = Color3.fromRGB(205, 230, 222)
	glass.Material = Enum.Material.Glass
	glass.Transparency = 0.35
	glass.CanCollide = false
	glass.CanTouch = false
	glass.Anchored = true
	glass.Parent = mapFolder

	local liquid = Instance.new("Part")
	liquid.Name = "Liquid"
	liquid.Shape = Enum.PartType.Cylinder
	liquid.Size = Vector3.new(0.9, 0.6, 0.6) * S
	liquid.Color = Color3.fromRGB(90, 230, 120)
	liquid.Material = Enum.Material.Neon
	liquid.CanCollide = false
	liquid.CanTouch = false
	liquid.Anchored = true
	liquid.Parent = mapFolder

	return glass, liquid
end

local function setBeakerCFrame(glass, liquid, cf)
	glass.CFrame = cf
	liquid.CFrame = cf
end

local function placeBeakerOnGround(glass, liquid, pos)
	local y = groundAt(pos.X, pos.Z)
	local cf = CFrame.new(pos.X, y + 1.4 * CONFIG.BeakerScale, pos.Z)
		* CFrame.Angles(0, math.random() * math.pi * 2, math.rad(90))
	glass.Anchored = true
	setBeakerCFrame(glass, liquid, cf)
end

local function removeGroundEntry(glass)
	for i = #groundBeakers, 1, -1 do
		if groundBeakers[i].glass == glass then
			table.remove(groundBeakers, i)
			break
		end
	end
end

local function pickup(entry, player)
	removeGroundEntry(entry.glass)

	entry.glass.Anchored = true
	entry.glass.CanCollide = false

	local wasBorderCatch = entry.glass:GetAttribute("FromBorderCatch") == true
	entry.glass:SetAttribute("FromBorderCatch", nil)
	entry.glass:SetAttribute("JustReturned", nil)

	carried[player] = carried[player] or {}
	table.insert(carried[player], {beaker = entry.glass, liquid = entry.liquid, model = entry.model})

	local model = entry.model
	if model and model.Parent and not model:GetAttribute("AnyGrabbed") then
		model:SetAttribute("AnyGrabbed", true)
		model:SetAttribute("Angry", true)
		model:SetAttribute("ChaseUserId", player.UserId)
		local mult = isBossModel(model) and CONFIG.BossChaseMultiplier or CONFIG.MobChaseMultiplier
		model:SetAttribute("ChaseSpeed", CONFIG.PlayerBaseSpeed * mult)

		if wasBorderCatch then
			model:SetAttribute("Enraged", true)
			model:SetAttribute("EnrageSpeed", CONFIG.PlayerBaseSpeed * CONFIG.EnrageSpeedMultiplier)
			model:SetAttribute("EnrageSnap", CONFIG.EnrageSnapRadius)
		else
			model:SetAttribute("Enraged", false)
		end

		local startPos = model:GetPivot().Position
		model:SetAttribute("ChaseHomeX", startPos.X)
		model:SetAttribute("ChaseHomeY", startPos.Y)
		model:SetAttribute("ChaseHomeZ", startPos.Z)

		model:SetAttribute("Stunned", true)
		local stunId = (model:GetAttribute("StunId") or 0) + 1
		model:SetAttribute("StunId", stunId)
		task.delay(CONFIG.PickupStunBonus, function()
			if model.Parent and model:GetAttribute("StunId") == stunId then
				model:SetAttribute("Stunned", false)
			end
		end)
	end
end

local function returnBeakersOnLeave(model, player)
	local list = carried[player]
	if not list then return end
	for i = #list, 1, -1 do
		local item = list[i]
		if item.model == model then
			local mp = model.Parent and model:GetPivot().Position or Vector3.new(0, 0, 0)
			local ang = math.random() * math.pi * 2
			local pos = Vector3.new(mp.X + math.cos(ang) * 3, mp.Y, mp.Z + math.sin(ang) * 3)
			placeBeakerOnGround(item.beaker, item.liquid, pos)

			item.beaker:SetAttribute("JustReturned", true)
			local entry = {glass = item.beaker, liquid = item.liquid, model = model}
			table.insert(groundBeakers, entry)
			local list2 = activeBeakers[model]
			if list2 then table.insert(list2, entry) end

			table.remove(list, i)
		end
	end
end

local function releaseAll(player)
	local list = carried[player]
	if not list then return end
	local models = {}
	for _, item in ipairs(list) do
		models[item.model] = true
	end
	for model in pairs(models) do
		returnBeakersOnLeave(model, player)
	end
	carried[player] = nil
end

local Combat = {}
Combat.CatchRadius = CONFIG.CatchRadius

function Combat.GetChaseTarget(model)
	local id = model:GetAttribute("ChaseUserId")
	return id and Players:GetPlayerByUserId(id)
end

function Combat.Stun(model)
	if not model.Parent then return end
	if model:GetAttribute("Angry") then return end
	if model:GetAttribute("Stunned") then return end

	local stunId = (model:GetAttribute("StunId") or 0) + 1
	model:SetAttribute("StunId", stunId)
	model:SetAttribute("AnyGrabbed", false)
	model:SetAttribute("Stunned", true)

	local mp = model:GetPivot().Position

	local prevSpawned = activeBeakers[model]
	if prevSpawned then
		for _, e in ipairs(prevSpawned) do
			if not e.glass:GetAttribute("JustReturned") and e.glass.Parent then
				removeGroundEntry(e.glass)
				e.glass:Destroy()
				if e.liquid.Parent then e.liquid:Destroy() end
			end
		end
	end

	local count = isBossModel(model) and CONFIG.BossBeakerCount or CONFIG.MobBeakerCount
	local spawned = {}

	for i = 1, count do
		local glass, liquid = makeBeaker()
		local ang = (i - 1) * (math.pi * 2 / count) + math.random()
		placeBeakerOnGround(glass, liquid, Vector3.new(mp.X + math.cos(ang) * 3, mp.Y, mp.Z + math.sin(ang) * 3))

		local entry = {glass = glass, liquid = liquid, model = model}
		table.insert(groundBeakers, entry)
		table.insert(spawned, entry)
	end

	activeBeakers[model] = spawned

	task.delay(CONFIG.GrabWindow, function()
		if model:GetAttribute("StunId") ~= stunId then return end
		if model:GetAttribute("AnyGrabbed") then return end
		for _, e in ipairs(spawned) do
			removeGroundEntry(e.glass)
			if e.glass.Parent then e.glass:Destroy() end
			if e.liquid.Parent then e.liquid:Destroy() end
		end
	end)

	task.delay(CONFIG.NetStunDuration, function()
		if model.Parent and model:GetAttribute("StunId") == stunId then
			model:SetAttribute("Stunned", false)
		end
	end)
end

function Combat.Caught(model, player)
	if not model:GetAttribute("Angry") then return end

	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local catchPos = hrp and hrp.Position or model:GetPivot().Position

	local zoneAtCatch = _G.GetZoneAt and _G.GetZoneAt(catchPos) or nil
	if zoneAtCatch == CONFIG.SafeZoneName then
		return
	end

	local habitatZone = model:GetAttribute("Zone")
	local insideHabitat = (zoneAtCatch == habitatZone)

	local list = carried[player]
	if list then
		for i = #list, 1, -1 do
			local item = list[i]
			if item.model == model then
				if insideHabitat then
					item.beaker:Destroy()
					item.liquid:Destroy()
				else
					local bx, bz = item.beaker.Position.X, item.beaker.Position.Z
					placeBeakerOnGround(item.beaker, item.liquid, Vector3.new(bx, 0, bz))
					item.beaker:SetAttribute("JustReturned", true)
					item.beaker:SetAttribute("FromBorderCatch", true)

					local entry = {glass = item.beaker, liquid = item.liquid, model = model}
					table.insert(groundBeakers, entry)
					local list2 = activeBeakers[model]
					if list2 then table.insert(list2, entry) end
				end
				table.remove(list, i)
			end
		end
	end

	local homeX = model:GetAttribute("ChaseHomeX")
	if homeX then
		model:SetAttribute("TeleportX", homeX)
		model:SetAttribute("TeleportY", model:GetAttribute("ChaseHomeY"))
		model:SetAttribute("TeleportZ", model:GetAttribute("ChaseHomeZ"))
		model:SetAttribute("TeleportRequest", (model:GetAttribute("TeleportRequest") or 0) + 1)
	end

	model:SetAttribute("Angry", false)
	model:SetAttribute("Enraged", false)
	model:SetAttribute("AnyGrabbed", false)

	local stunId = (model:GetAttribute("StunId") or 0) + 1
	model:SetAttribute("StunId", stunId)

	local spawned = activeBeakers[model]
	if spawned then
		task.delay(CONFIG.GrabWindow, function()
			if model:GetAttribute("StunId") ~= stunId then return end
			if model:GetAttribute("AnyGrabbed") then return end
			for _, e in ipairs(spawned) do
				if not e.glass:GetAttribute("JustReturned") then
					removeGroundEntry(e.glass)
					if e.glass.Parent then e.glass:Destroy() end
					if e.liquid.Parent then e.liquid:Destroy() end
				end
			end
		end)
	end
end

_G.Combat = Combat

task.spawn(function()
	while true do
		task.wait(0.15)
		if #groundBeakers > 0 then
			for _, player in ipairs(Players:GetPlayers()) do
				local char = player.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				if hrp then
					for i = #groundBeakers, 1, -1 do
						local entry = groundBeakers[i]
						if entry.glass.Parent then
							local dist = (entry.glass.Position - hrp.Position).Magnitude
							if dist <= CONFIG.PickupRadius then
								pickup(entry, player)
							end
						else
							table.remove(groundBeakers, i)
						end
					end
				end
			end
		end
	end
end)

RunService.Heartbeat:Connect(function()
	for player, list in pairs(carried) do
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp then
			for i, item in ipairs(list) do
				local offsetY = CONFIG.CarryHeight + (i - 1) * CONFIG.CarrySpacing
				local bob = math.sin(os.clock() * 3 + i) * 0.2
				local cf = hrp.CFrame * CFrame.new(0, offsetY + bob, 0)
					* CFrame.Angles(0, os.clock() * 1.2, math.rad(90))
				setBeakerCFrame(item.beaker, item.liquid, cf)
			end
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(0.3)
		for player, list in pairs(carried) do
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp and Vector3.new(hrp.Position.X, 0, hrp.Position.Z).Magnitude < safeRadius then
				for i = #list, 1, -1 do
					local item = list[i]
					item.beaker:Destroy()
					item.liquid:Destroy()
					if item.model.Parent then
						item.model:Destroy()
						activeBeakers[item.model] = nil
					end
					if _G.Money then
						_G.Money.AddBeakers(player, 1)
						_G.Money.Add(player, CONFIG.DeliverReward)
					end
					table.remove(list, i)
				end
			end
		end
	end
end)

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Include
castParams.FilterDescendantsInstances = {mobsFolder, bossesFolder}

remote.OnServerEvent:Connect(function(player, aimPoint)
	if typeof(aimPoint) ~= "Vector3" then return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local tool = char:FindFirstChildWhichIsA("Tool")
	if not tool or tool:GetAttribute("Kind") ~= "Net" then return end

	local now = os.clock()
	if (player:GetAttribute("NetReady") or 0) > now then return end
	player:SetAttribute("NetReady", now + CONFIG.NetCooldown)

	local origin = hrp.Position
	local dir = aimPoint - origin
	if dir.Magnitude < 0.1 then return end
	dir = dir.Unit * CONFIG.NetRange

	local result = Workspace:Spherecast(origin, CONFIG.NetRadius, dir, castParams)
	local endPos = origin + dir
	local hitModel

	if result then
		endPos = result.Position
		local anc = result.Instance
		while anc and anc ~= Workspace do
			if anc:GetAttribute("MobType") or anc:GetAttribute("BossType") then
				hitModel = anc
				break
			end
			anc = anc.Parent
		end
	end

	local flightTime = math.max(0.15, (endPos - origin).Magnitude / CONFIG.NetFlightSpeed)
	fx:FireAllClients(player.UserId, endPos, CONFIG.NetReleaseDelay, flightTime, hitModel)

	if hitModel then
		task.delay(CONFIG.NetReleaseDelay + flightTime, function()
			if hitModel.Parent then
				Combat.Stun(hitModel)
			end
		end)
	end
end)

local function watchNet(char)
	local function update()
		local held = false
		for _, c in ipairs(char:GetChildren()) do
			if c:IsA("Tool") and c:GetAttribute("Kind") == "Net" then
				held = true
				break
			end
		end
		char:SetAttribute("NetHeld", held)
	end
	char.ChildAdded:Connect(update)
	char.ChildRemoved:Connect(update)
	update()
end

local function hookPlayer(player)
	player.CharacterAdded:Connect(function(char)
		watchNet(char)
		local hum = char:WaitForChild("Humanoid")
		hum.Died:Connect(function()
			releaseAll(player)
		end)
	end)
	if player.Character then
		watchNet(player.Character)
	end
end

Players.PlayerAdded:Connect(hookPlayer)
Players.PlayerRemoving:Connect(releaseAll)
for _, player in ipairs(Players:GetPlayers()) do
	hookPlayer(player)
end
```

### 4.12 NetModel (ReplicatedStorage, ModuleScript)

```lua
local NetModel = {}

NetModel.Width = 3
NetModel.Height = 3

local ROPE = Color3.fromRGB(226, 210, 168)
local WOOD = Color3.fromRGB(120, 84, 52)
local IRON = Color3.fromRGB(70, 72, 78)

local function make(parent, name, shape, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function NetModel.build()
	local W, H = NetModel.Width, NetModel.Height
	local Block, Ball, Cyl = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
	local Fabric = Enum.Material.Fabric

	local model = Instance.new("Model")
	model.Name = "NetVisual"

	local root = make(model, "Root", Block, Vector3.new(0.2, 0.2, 0.2), CFrame.new(), ROPE, Fabric)
	root.Transparency = 1
	model.PrimaryPart = root

	local cols, rows = 7, 6

	for r = 0, rows - 1 do
		local y = H / 2 - r * H / (rows - 1)
		make(model, "RopeH", Block, Vector3.new(W, 0.07, 0.07), CFrame.new(0, y, 0), ROPE, Fabric)
	end
	for c = 0, cols - 1 do
		local x = -W / 2 + c * W / (cols - 1)
		make(model, "RopeV", Block, Vector3.new(0.07, H, 0.07), CFrame.new(x, 0, 0), ROPE, Fabric)
	end

	for r = 0, rows - 1 do
		local y = H / 2 - r * H / (rows - 1)
		for c = 0, cols - 1 do
			local x = -W / 2 + c * W / (cols - 1)
			make(model, "Knot", Ball, Vector3.new(0.16, 0.16, 0.16), CFrame.new(x, y, 0), ROPE, Fabric)
		end
	end

	make(model, "TopRope", Block, Vector3.new(W + 0.3, 0.14, 0.14), CFrame.new(0, H / 2, 0), ROPE, Fabric)
	for _, sx in ipairs({-1, 1}) do
		make(model, "Grip", Cyl, Vector3.new(1.0, 0.3, 0.3),
			CFrame.new(sx * W / 2, H / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), WOOD, Enum.Material.Wood)
	end

	for c = 0, cols - 1 do
		local x = -W / 2 + c * W / (cols - 1)
		make(model, "Weight", Ball, Vector3.new(0.34, 0.34, 0.34), CFrame.new(x, -H / 2 - 0.1, 0), IRON, Enum.Material.Metal)
	end

	return model
end

return NetModel
```

### 4.13 NetAnimation (StarterPlayerScripts, LocalScript) — актуальная версия, использует настоящие Roblox-анимации

```lua
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local KFSProvider = game:GetService("KeyframeSequenceProvider")

local NetModel = require(ReplicatedStorage:WaitForChild("NetModel"))
local localPlayer = Players.LocalPlayer

local CFG = {
	Recoil = 10,
	ReloadTime = 0.85,
	FlightScaleEnd = 1.5,
	CoverDropTime = 0.22,
	CoverFadeTime = 0.35,
}

local folder = Instance.new("Folder")
folder.Name = "NetFXLocal"
folder.Parent = Workspace

local KEYS = {
	{t = 0.00, sx = 82,  sp = 12, el = 28, ln = 0,   ny = 1.1, nz = -2.0, tl = 18},
	{t = 0.14, sx = 45,  sp = 8,  el = 90, ln = -8,  ny = 0.7, nz = -1.0, tl = 35},
	{t = 0.26, sx = 104, sp = 10, el = 0,  ln = 24,  ny = 1.4, nz = -2.7, tl = -5},
	{t = 0.42, sx = 96,  sp = 12, el = 8,  ln = 12,  ny = 1.4, nz = -2.7, tl = -5},
	{t = 0.70, sx = 82,  sp = 12, el = 28, ln = 0,   ny = 1.1, nz = -2.0, tl = 18},
}
local HOLD = KEYS[1]
local DURATION = KEYS[#KEYS].t

local function smooth(a)
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

local function sample(tt)
	local prev, nxt = KEYS[1], KEYS[#KEYS]
	for i = 1, #KEYS - 1 do
		if tt >= KEYS[i].t and tt <= KEYS[i + 1].t then
			prev, nxt = KEYS[i], KEYS[i + 1]
			break
		end
	end
	local a = (nxt.t == prev.t) and 1 or smooth((tt - prev.t) / (nxt.t - prev.t))
	local function L(k)
		return prev[k] + (nxt[k] - prev[k]) * a
	end
	return {sx = L("sx"), sp = L("sp"), el = L("el"), ln = L("ln"), ny = L("ny"), nz = L("nz"), tl = L("tl")}
end

local function fadeModel(model, t)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			TweenService:Create(d, TweenInfo.new(t), {Transparency = 1}):Play()
		end
	end
	Debris:AddItem(model, t + 0.1)
end

local function addPose(parent, name, cf, weight)
	local p = Instance.new("Pose")
	p.Name = name
	p.CFrame = cf
	p.Weight = weight
	p.EasingStyle = Enum.PoseEasingStyle.Cubic
	p.EasingDirection = Enum.PoseEasingDirection.InOut
	p.Parent = parent
	return p
end

local function addKeyframe(seq, time, k, withTorso)
	local kf = Instance.new("Keyframe")
	kf.Time = time
	local sh, el, sp = math.rad(k.sx), math.rad(k.el), math.rad(k.sp)

	local root = addPose(kf, "HumanoidRootPart", CFrame.new(), 0)
	local lower = addPose(root, "LowerTorso", CFrame.new(), 0)
	local upper = addPose(lower, "UpperTorso",
		withTorso and CFrame.Angles(-math.rad(k.ln), 0, 0) or CFrame.new(), withTorso and 1 or 0)

	local rUp = addPose(upper, "RightUpperArm", CFrame.Angles(0, -sp, 0) * CFrame.Angles(sh, 0, 0), 1)
	addPose(rUp, "RightLowerArm", CFrame.Angles(el, 0, 0), 1)
	local lUp = addPose(upper, "LeftUpperArm", CFrame.Angles(0, sp, 0) * CFrame.Angles(sh, 0, 0), 1)
	addPose(lUp, "LeftLowerArm", CFrame.Angles(el, 0, 0), 1)

	kf.Parent = seq
end

local function registerSequence(seq)
	local ok, id = pcall(function()
		return KFSProvider:RegisterKeyframeSequence(seq)
	end)
	if not ok then
		warn("[NetAnimation] Не удалось зарегистрировать анимацию: " .. tostring(id))
		return nil
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	return anim
end

local holdAnim, throwAnim

do
	local hold = Instance.new("KeyframeSequence")
	hold.Name = "NetHold"
	hold.Loop = true
	hold.Priority = Enum.AnimationPriority.Action4
	addKeyframe(hold, 0, HOLD, false)
	addKeyframe(hold, 1, HOLD, false)
	holdAnim = registerSequence(hold)

	local throw = Instance.new("KeyframeSequence")
	throw.Name = "NetThrow"
	throw.Loop = false
	throw.Priority = Enum.AnimationPriority.Action4
	for _, k in ipairs(KEYS) do
		addKeyframe(throw, k.t, k, true)
	end
	throwAnim = registerSequence(throw)
end

local states = {}
local flights = {}
local warnedRig = false

local function newState(char)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local torso = char:FindFirstChild("UpperTorso")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not (hum and torso and animator) then
		if hum and not torso and not warnedRig then
			warnedRig = true
			warn("[NetAnimation] Нужен R15-аватар (нет UpperTorso). Поставь Avatar Type = R15 в Game Settings.")
		end
		return nil
	end

	local holdTrack, throwTrack
	if holdAnim then
		holdTrack = animator:LoadAnimation(holdAnim)
		holdTrack.Priority = Enum.AnimationPriority.Action4
		holdTrack.Looped = true
	end
	if throwAnim then
		throwTrack = animator:LoadAnimation(throwAnim)
		throwTrack.Priority = Enum.AnimationPriority.Action4
		throwTrack.Looped = false
	end
	if holdTrack then
		holdTrack:Play(0.15, 1, 1)
	end

	local net = NetModel.build()
	net.Parent = folder
	return {
		char = char, torso = torso, net = net, netShown = true,
		holdTrack = holdTrack, throwTrack = throwTrack,
		leaving = false, throwAt = nil, released = false,
		release = 0.22, reloadAt = 0, pending = nil,
	}
end

local function destroyState(st)
	if st.holdTrack then st.holdTrack:Stop(0.2) end
	if st.throwTrack then st.throwTrack:Stop(0.1) end
	st.net:Destroy()
end

local function netCF(st, p)
	return st.torso.CFrame * CFrame.new(0, p.ny, p.nz) * CFrame.Angles(-math.rad(p.tl), 0, 0)
		* CFrame.new(0, -NetModel.Height / 2, 0)
end

local function launch(st, p)
	local pend = st.pending
	if not pend then return end
	st.pending = nil
	st.reloadAt = os.clock() + CFG.ReloadTime

	local cf0 = netCF(st, p)

	if st.char == localPlayer.Character and CFG.Recoil > 0 then
		local hrp = st.char:FindFirstChild("HumanoidRootPart")
		if hrp then
			local look = hrp.CFrame.LookVector * Vector3.new(1, 0, 1)
			if look.Magnitude > 0.01 then
				hrp.AssemblyLinearVelocity += -look.Unit * CFG.Recoil
			end
		end
	end

	local target = pend.endPos
	local hit = false
	if pend.hitModel and pend.hitModel.Parent then
		local bcf, bsize = pend.hitModel:GetBoundingBox()
		target = bcf.Position + Vector3.new(0, bsize.Y * 0.25, 0)
		hit = true
	end

	local from = cf0.Position
	local flat = Vector3.new(target.X - from.X, 0, target.Z - from.Z)
	if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
	local flatRot = CFrame.lookAt(Vector3.zero, Vector3.new(0, -1, 0), flat.Unit)

	local model = NetModel.build()
	model.Parent = folder

	table.insert(flights, {
		model = model, phase = "fly", t0 = os.clock(), dur = pend.flightTime,
		from = from, to = target, rot0 = cf0 - cf0.Position, flatRot = flatRot,
		arc = math.clamp((target - from).Magnitude * 0.12, 1, 6), hit = hit,
	})
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function updateFlights(now)
	for i = #flights, 1, -1 do
		local f = flights[i]
		if f.phase == "fly" then
			local a = math.clamp((now - f.t0) / f.dur, 0, 1)
			local pos = f.from:Lerp(f.to, a) + Vector3.new(0, math.sin(a * math.pi) * f.arc, 0)
			local rot = f.rot0:Lerp(f.flatRot, smooth(a))
			f.model:ScaleTo(1 + (CFG.FlightScaleEnd - 1) * smooth(a * 1.6))
			f.model:PivotTo(CFrame.new(pos) * rot * CFrame.Angles(0, 0, a * 2.2))
			if a >= 1 then
				f.phase = "land"
				f.t1 = now
				f.landPos = pos
				f.landCF = CFrame.new(pos) * rot * CFrame.Angles(0, 0, 2.2)
				if not f.hit then
					rayParams.FilterDescendantsInstances = {folder, localPlayer.Character}
					local res = Workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -80, 0), rayParams)
					f.ground = res and (res.Position + Vector3.new(0, 0.25, 0)) or pos
				end
			end
		else
			local e2 = now - f.t1
			if f.hit then
				if e2 > 0.25 then
					f.model:Destroy()
					table.remove(flights, i)
				end
			else
				local a = smooth(e2 / 0.25)
				local pos = f.landPos:Lerp(f.ground, a)
				f.model:PivotTo((f.landCF - f.landCF.Position) + pos)
				if e2 > 1.4 then
					fadeModel(f.model, 0.5)
					table.remove(flights, i)
				end
			end
		end
	end
end

local covers = {}

local function buildCover(mob)
	local bcf, size = mob:GetBoundingBox()
	local A = size.X * 0.55 + 0.4
	local H = size.Y * 0.55 + 0.3
	local B = size.Z * 0.55 + 0.4
	local phiMax = math.rad(125)

	local model = Instance.new("Model")
	model.Name = "NetCover"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Transparency = 1
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root

	local function P(theta, phi)
		return Vector3.new(A * math.sin(phi) * math.cos(theta), H * math.cos(phi), B * math.sin(phi) * math.sin(theta))
	end

	local function rope(a, b)
		local len = (b - a).Magnitude
		if len < 0.05 then return end
		local p = Instance.new("Part")
		p.Name = "Rope"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.Size = Vector3.new(0.16, 0.16, len + 0.06)
		p.CFrame = CFrame.lookAt((a + b) / 2, b)
		p.Color = Color3.fromRGB(226, 210, 168)
		p.Material = Enum.Material.Fabric
		p.Parent = model
	end

	local M, S = 10, 6
	for m = 0, M - 1 do
		local theta = m / M * math.pi * 2
		local prev = P(theta, 0.001)
		for s = 1, S do
			local cur = P(theta, s / S * phiMax)
			rope(prev, cur)
			prev = cur
		end
		local w = Instance.new("Part")
		w.Name = "Weight"
		w.Shape = Enum.PartType.Ball
		w.Anchored = true
		w.CanCollide = false
		w.CanQuery = false
		w.CanTouch = false
		w.Size = Vector3.new(0.5, 0.5, 0.5)
		w.CFrame = CFrame.new(prev)
		w.Color = Color3.fromRGB(70, 72, 78)
		w.Material = Enum.Material.Metal
		w.Parent = model
	end

	for _, f in ipairs({0.3, 0.5, 0.7, 0.85, 1.0}) do
		local N = 16
		local prev = P(0, phiMax * f)
		for n = 1, N do
			local cur = P(n / N * math.pi * 2, phiMax * f)
			rope(prev, cur)
			prev = cur
		end
	end

	model.Parent = folder
	return model, bcf
end

local function addCover(mob)
	if covers[mob] then return end
	local ok, model, bcf = pcall(buildCover, mob)
	if not ok then
		warn("[NetAnimation] Не удалось построить сеть на мобе: " .. tostring(model))
		return
	end
	covers[mob] = {
		model = model, mob = mob, t0 = os.clock(),
		rel = mob:GetPivot():ToObjectSpace(bcf),
	}
end

local function removeCover(mob, instant)
	local c = covers[mob]
	if not c then return end
	covers[mob] = nil
	if instant then
		c.model:Destroy()
	else
		fadeModel(c.model, CFG.CoverFadeTime)
	end
end

local function updateCovers(now)
	for mob, c in pairs(covers) do
		if not mob.Parent then
			c.model:Destroy()
			covers[mob] = nil
		else
			local a = math.clamp((now - c.t0) / CFG.CoverDropTime, 0, 1)
			local ease = 1 - (1 - a) ^ 3
			if a < 1 then
				c.model:ScaleTo(1.4 - 0.4 * ease)
			end
			c.model:PivotTo((mob:GetPivot() * c.rel) + Vector3.new(0, 6 * (1 - ease), 0))
		end
	end
end

local function watchMob(mob)
	if not mob:IsA("Model") then return end
	if not (mob:GetAttribute("MobType") or mob:GetAttribute("BossType")) then return end
	local function refresh()
		if mob:GetAttribute("Stunned") then
			addCover(mob)
		else
			removeCover(mob, false)
		end
	end
	mob:GetAttributeChangedSignal("Stunned"):Connect(refresh)
	mob.Destroying:Connect(function()
		removeCover(mob, true)
	end)
	refresh()
end

local function watchFolder(name)
	task.spawn(function()
		local f = Workspace:WaitForChild("Map"):WaitForChild(name)
		for _, m in ipairs(f:GetChildren()) do
			watchMob(m)
		end
		f.ChildAdded:Connect(watchMob)
	end)
end
watchFolder("Mobs")
watchFolder("Bosses")

local function trackCharacter(char)
	local function refresh()
		local held = char:GetAttribute("NetHeld")
		local st = states[char]
		if held then
			if st then
				st.leaving = false
				if st.holdTrack and not st.holdTrack.IsPlaying then
					st.holdTrack:Play(0.15, 1, 1)
				end
			else
				local ns = newState(char)
				if ns then
					states[char] = ns
				else
					task.delay(1, refresh)
				end
			end
		elseif st then
			st.leaving = true
			if st.holdTrack then st.holdTrack:Stop(0.2) end
		end
	end
	char:GetAttributeChangedSignal("NetHeld"):Connect(refresh)
	refresh()
end

local function trackPlayer(p)
	p.CharacterAdded:Connect(trackCharacter)
	if p.Character then trackCharacter(p.Character) end
end
Players.PlayerAdded:Connect(trackPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	trackPlayer(p)
end

task.spawn(function()
	local fxEvt = ReplicatedStorage:WaitForChild("NetFX", 15)
	if not fxEvt then
		warn("[NetAnimation] Нет события NetFX в ReplicatedStorage. Замени CombatManager на новую версию.")
		return
	end
	fxEvt.OnClientEvent:Connect(function(userId, endPos, releaseDelay, flightTime, hitModel)
		local plr = Players:GetPlayerByUserId(userId)
		local char = plr and plr.Character
		local st = char and states[char]
		if not st or st.leaving then return end
		st.throwAt = os.clock()
		st.released = false
		st.release = releaseDelay
		st.pending = {endPos = endPos, flightTime = flightTime, hitModel = hitModel}
		if st.throwTrack then
			st.throwTrack:Play(0.05, 10, 1)
		end
	end)
end)

local warnedFrame = false

RunService.RenderStepped:Connect(function()
	local now = os.clock()

	for char, st in pairs(states) do
		if not char.Parent or not st.torso.Parent then
			destroyState(st)
			states[char] = nil
		else
			local ok, err = pcall(function()
				local p = HOLD
				if st.throwAt then
					local tt = now - st.throwAt
					if tt >= DURATION then
						st.throwAt = nil
					else
						p = sample(tt)
						if not st.released and tt >= st.release then
							st.released = true
							launch(st, p)
						end
					end
				end

				local show = (not st.leaving) and now >= st.reloadAt
				if show ~= st.netShown then
					st.net.Parent = show and folder or nil
					st.netShown = show
				end
				if show then
					st.net:PivotTo(netCF(st, p))
				end

				if st.leaving then
					destroyState(st)
					states[char] = nil
				end
			end)
			if not ok and not warnedFrame then
				warnedFrame = true
				warn("[NetAnimation] Ошибка в кадре: " .. tostring(err))
			end
		end
	end

	updateFlights(now)
	updateCovers(now)
end)
```

**Важно про этот скрипт:** он требует R15-аватар (Game Settings → Avatar → Avatar Type = R15). На R6 позы рук не будет, только сама сетка и её полёт.

### 4.14 NetTool (StarterPlayerScripts, LocalScript)

```lua
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local remote = ReplicatedStorage:WaitForChild("FireNet")

local equipped = false

local function fire()
	if not equipped then return end
	remote:FireServer(mouse.Hit.Position)
end

local function hook(tool)
	if tool:GetAttribute("Kind") ~= "Net" then return end
	tool.Equipped:Connect(function() equipped = true end)
	tool.Unequipped:Connect(function() equipped = false end)
end

local function watch(container)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("Tool") then hook(child) end
	end
	container.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then hook(child) end
	end)
end

watch(player:WaitForChild("Backpack"))
player.CharacterAdded:Connect(watch)
if player.Character then watch(player.Character) end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		fire()
	end
end)
```

### 4.15 MixerBuilder (ServerScriptService, Script)

```lua
local Workspace = game:GetService("Workspace")

local CONFIG = {
	RemoveMainSpawn = true,
	Lights = true,
	Particles = true,
}

local mapFolder = Workspace:WaitForChild("Map")
mapFolder:WaitForChild("Base6")
local medallion = mapFolder:WaitForChild("PlazaMedallion")

if CONFIG.RemoveMainSpawn then
	local sp = mapFolder:FindFirstChild("MainSpawn")
	if sp then sp:Destroy() end
end

local G = medallion.Position.Y + medallion.Size.X / 2
local D = G + 3.0
local C = Vector3.new(0, D, 0)

local Block, Ball, Cyl = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local Mat = Enum.Material
local PI2 = math.pi * 2

local COPPER = Color3.fromRGB(176, 108, 62)
local BRASS = Color3.fromRGB(198, 160, 72)
local IRON = Color3.fromRGB(58, 60, 66)
local STEEL = Color3.fromRGB(132, 136, 146)
local PATINA = Color3.fromRGB(88, 150, 132)
local GLASS = Color3.fromRGB(196, 232, 224)
local WHITE = Color3.fromRGB(240, 244, 250)
local RED = Color3.fromRGB(200, 50, 45)
local PINK = Color3.fromRGB(255, 90, 160)
local CYAN = Color3.fromRGB(90, 220, 255)
local YELLOW = Color3.fromRGB(255, 220, 70)

local mixer = Instance.new("Model")
mixer.Name = "DnaMixer"

local function part(parent, name, shape, size, cf, color, material, collide, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide or false
	p.CanTouch = false
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function tube(parent, name, base, radius, height, color, material, collide, transparency)
	return part(parent, name, Cyl, Vector3.new(height, radius * 2, radius * 2),
		CFrame.new(base + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		color, material, collide, transparency)
end

local function ball(parent, name, pos, dia, color, material)
	return part(parent, name, Ball, Vector3.new(dia, dia, dia), CFrame.new(pos), color, material, false)
end

local function blob(parent, name, size, cf, color, material, collide)
	local p = part(parent, name, Block, size, cf, color, material, collide)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function rod(parent, name, a, b, dia, color, material, collide)
	local len = (b - a).Magnitude
	if len < 0.05 then return nil end
	local dir = (b - a).Unit
	local up = (math.abs(dir.Y) > 0.98) and Vector3.xAxis or Vector3.yAxis
	local cf = CFrame.lookAt(a, b, up) * CFrame.new(0, 0, -len / 2) * CFrame.Angles(0, math.rad(90), 0)
	return part(parent, name, Cyl, Vector3.new(len, dia, dia), cf, color, material, collide)
end

local function at(deg, r, y)
	local a = math.rad(deg)
	return Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
end

local function V(x, y, z)
	return Vector3.new(x, y, z)
end

local function invisible(name, pos, size)
	return part(mixer, name, Block, size, CFrame.new(pos), WHITE, Mat.SmoothPlastic, false, 1)
end

local function addLight(parent, color, range, brightness)
	if not CONFIG.Lights then return end
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = parent
end

local function addBubbles(pos, width, color, rate, speed, size, life)
	if not CONFIG.Particles then return end
	local p = invisible("Bubbles", pos, V(width, 0.2, width))
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = 0.8
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(1, size)})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.7, 0.5), NumberSequenceKeypoint.new(1, 1)})
	pe.Lifetime = NumberRange.new(life * 0.8, life * 1.2)
	pe.Rate = rate
	pe.Speed = NumberRange.new(speed * 0.8, speed * 1.2)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(6, 6)
	pe.Parent = p
end

local function addSmoke(pos, color, rate, size0, size1, speed, life, light)
	if not CONFIG.Particles then return end
	local p = invisible("Smoke", pos, V(1, 0.2, 1))
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = light or 0
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, size0), NumberSequenceKeypoint.new(1, size1)})
	pe.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1)})
	pe.Lifetime = NumberRange.new(life * 0.8, life * 1.2)
	pe.Rate = rate
	pe.Speed = NumberRange.new(speed * 0.8, speed * 1.2)
	pe.RotSpeed = NumberRange.new(-20, 20)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(12, 12)
	pe.Parent = p
end

local function addFire(pos)
	if not CONFIG.Particles then return end
	local p = invisible("Fire", pos, V(1.6, 0.2, 1.6))
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/fire_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 190, 60), Color3.fromRGB(255, 60, 20))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0.3)})
	pe.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1)})
	pe.Lifetime = NumberRange.new(0.5, 0.9)
	pe.Rate = 18
	pe.Speed = NumberRange.new(2, 3)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(10, 10)
	pe.Parent = p
end

local function makeGear(cf, radius, teeth, thick, color, speed)
	local g = Instance.new("Model")
	g.Name = "Gear"
	local disc = part(g, "Disc", Cyl, V(thick, radius * 2, radius * 2), cf, color, Mat.Metal, false)
	g.PrimaryPart = disc
	for k = 0, teeth - 1 do
		local th = k / teeth * PI2
		part(g, "Tooth", Block, V(thick, 0.9, radius * PI2 / teeth * 0.5),
			cf * CFrame.Angles(th, 0, 0) * CFrame.new(0, radius + 0.3, 0), color, Mat.Metal, false)
	end
	part(g, "Hub", Cyl, V(thick + 0.4, radius * 0.6, radius * 0.6), cf, IRON, Mat.Metal, false)
	g:SetAttribute("SpinSpeed", speed)
	g:SetAttribute("SpinAxis", Vector3.new(1, 0, 0))
	g.Parent = mixer
end

local function cable(a, b, sag, segs)
	local prev = a
	for i = 1, segs do
		local t = i / segs
		local p = a:Lerp(b, t) - V(0, sag * 4 * t * (1 - t), 0)
		rod(mixer, "Cable", prev, p, 0.35, Color3.fromRGB(30, 30, 34), Mat.SmoothPlastic, false)
		prev = p
	end
end

tube(mixer, "Plinth1", V(0, G, 0), 22, 1.2, Color3.fromRGB(62, 64, 70), Mat.Concrete, true)
tube(mixer, "Plinth2", V(0, G + 1.2, 0), 19.5, 1.2, Color3.fromRGB(92, 94, 102), Mat.Metal, true)
tube(mixer, "Deck", V(0, G + 2.4, 0), 18, 0.6, Color3.fromRGB(78, 80, 88), Mat.DiamondPlate, true)

for i = 0, 27 do
	local th = (i + 0.5) / 28 * PI2
	local pos = V(math.cos(th) * 20.8, G + 1.28, math.sin(th) * 20.8)
	local tangent = V(-math.sin(th), 0, math.cos(th))
	part(mixer, "Stripe", Block, V(1.8, 0.16, 4.4), CFrame.lookAt(pos, pos + tangent),
		(i % 2 == 0) and Color3.fromRGB(240, 200, 40) or Color3.fromRGB(30, 30, 32), Mat.SmoothPlastic, false)
	local th2 = i / 28 * PI2
	ball(mixer, "Rivet", V(math.cos(th2) * 19.55, G + 1.8, math.sin(th2) * 19.55), 0.8, BRASS, Mat.Metal)
end

tube(mixer, "TankBase", C, 7.5, 2, COPPER, Mat.Metal, true)
tube(mixer, "TankBaseRing", C + V(0, 2, 0), 7.9, 0.5, BRASS, Mat.Metal, false)
tube(mixer, "TankGlass", C + V(0, 2.5, 0), 6, 21, GLASS, Mat.Glass, true, 0.6)
local liquid = tube(mixer, "TankLiquid", C + V(0, 3, 0), 5.5, 17, Color3.fromRGB(90, 255, 130), Mat.Neon, false, 0.3)
addLight(liquid, Color3.fromRGB(90, 255, 130), 45, 1.5)

for _, h in ipairs({5, 10, 15, 20}) do
	tube(mixer, "Band", C + V(0, h, 0), 6.35, 0.7, BRASS, Mat.Metal, false)
end
for i = 0, 5 do
	local th = math.rad(i * 60 + 30)
	part(mixer, "Rib", Block, V(0.7, 21, 0.7),
		CFrame.new(math.cos(th) * 6.15, D + 13, math.sin(th) * 6.15), STEEL, Mat.Metal, false)
end

tube(mixer, "TankCap", C + V(0, 23.5, 0), 7, 2.5, COPPER, Mat.Metal, true)
tube(mixer, "TankCapRing", C + V(0, 26, 0), 6, 0.6, PATINA, Mat.Metal, false)
blob(mixer, "TankDome", V(9, 5, 9), CFrame.new(C + V(0, 27.4, 0)), COPPER, Mat.Metal, false)
rod(mixer, "Mast", C + V(0, 29, 0), C + V(0, 37, 0), 0.9, STEEL, Mat.Metal, false)
local topBall = ball(mixer, "MastBall", C + V(0, 37.4, 0), 2.4, Color3.fromRGB(150, 255, 255), Mat.Neon)
addLight(topBall, CYAN, 40, 2)

addBubbles(C + V(0, 3.5, 0), 8, Color3.fromRGB(150, 255, 170), 22, 4.5, 0.8, 3.2)

do
	local helix = Instance.new("Model")
	helix.Name = "Helix"
	local core = part(helix, "Core", Block, V(0.5, 0.5, 0.5), CFrame.new(C + V(0, 12, 0)), WHITE, Mat.SmoothPlastic, false, 1)
	helix.PrimaryPart = core
	helix:SetAttribute("SpinSpeed", 1.4)
	helix:SetAttribute("SpinAxis", Vector3.new(0, 1, 0))
	local N, H, R = 36, 14, 2.3
	for i = 0, N - 1 do
		local t = i / (N - 1)
		local y = 12 - H / 2 + t * H
		local a = i * 0.55
		local p1 = C + V(math.cos(a) * R, y, math.sin(a) * R)
		local p2 = C + V(-math.cos(a) * R, y, -math.sin(a) * R)
		ball(helix, "StrandA", p1, 1.0, PINK, Mat.Neon)
		ball(helix, "StrandB", p2, 1.0, CYAN, Mat.Neon)
		if i % 2 == 0 then
			rod(helix, "Rung", p1, p2, 0.28, Color3.fromRGB(220, 240, 255), Mat.Neon, false)
		end
	end
	helix.Parent = mixer
end

do
	local orb = Instance.new("Model")
	orb.Name = "Orbiter"
	local center = C + V(0, 33, 0)
	local core = part(orb, "Core", Block, V(0.5, 0.5, 0.5), CFrame.new(center), BRASS, Mat.Metal, false, 1)
	orb.PrimaryPart = core
	orb:SetAttribute("SpinSpeed", 2.2)
	orb:SetAttribute("SpinAxis", Vector3.new(0, 1, 0))
	local cols = {CYAN, PINK, YELLOW}
	local yoff = {-1.2, 0, 1.2}
	for i = 1, 3 do
		local a = (i - 1) * PI2 / 3
		local tip = center + V(math.cos(a) * 6, yoff[i], math.sin(a) * 6)
		rod(orb, "Arm", center, tip, 0.35, STEEL, Mat.Metal, false)
		ball(orb, "Orb", tip, 1.8, cols[i], Mat.Neon)
	end
	orb.Parent = mixer
end

local tankAngles = {90, 210, 330}
local tankColors = {Color3.fromRGB(180, 100, 255), Color3.fromRGB(255, 150, 50), Color3.fromRGB(70, 220, 255)}
for i, deg in ipairs(tankAngles) do
	local p = at(deg, 13.5, D)
	local u = V(p.X, 0, p.Z).Unit

	tube(mixer, "SideBase", p, 3.6, 1.1, COPPER, Mat.Metal, true)
	tube(mixer, "SideBaseRing", p + V(0, 1.1, 0), 3.9, 0.4, BRASS, Mat.Metal, false)
	tube(mixer, "SideGlass", p + V(0, 1.5, 0), 2.8, 12, GLASS, Mat.Glass, true, 0.6)
	tube(mixer, "SideLiquid", p + V(0, 1.9, 0), 2.4, 9.5, tankColors[i], Mat.Neon, false, 0.3)
	tube(mixer, "SideCap", p + V(0, 13.5, 0), 3.3, 1.2, COPPER, Mat.Metal, true)
	blob(mixer, "SideDome", V(4, 2.4, 4), CFrame.new(p + V(0, 15, 0)), PATINA, Mat.Metal, false)
	addBubbles(p + V(0, 2.2, 0), 3.6, tankColors[i], 10, 2.6, 0.5, 3)

	local A = p + V(0, 16, 0)
	local B = p + V(0, 19.5, 0)
	local E = V(u.X * 6.2, D + 19.5, u.Z * 6.2)
	rod(mixer, "PipeUp", A, B, 1.4, BRASS, Mat.Metal, false)
	ball(mixer, "Elbow", B, 2.0, COPPER, Mat.Metal)
	rod(mixer, "PipeAcross", B, E, 1.4, BRASS, Mat.Metal, false)
	rod(mixer, "Flange", V(u.X * 7, D + 19.5, u.Z * 7), V(u.X * 7.6, D + 19.5, u.Z * 7.6), 2.4, COPPER, Mat.Metal, false)
	rod(mixer, "Flange", V(u.X * 10.5, D + 19.5, u.Z * 10.5), V(u.X * 11.1, D + 19.5, u.Z * 11.1), 2.2, COPPER, Mat.Metal, false)

	rod(mixer, "PipeLow", V(u.X * 10, D + 1.4, u.Z * 10), V(u.X * 7.3, D + 1.4, u.Z * 7.3), 1.3, BRASS, Mat.Metal, false)
	local mid = V(u.X * 8.7, D + 1.4, u.Z * 8.7)
	rod(mixer, "ValveStem", mid, mid + V(0, 1.8, 0), 0.3, STEEL, Mat.Metal, false)
	tube(mixer, "ValveWheel", mid + V(0, 3.2 - 1.4, 0), 1.1, 0.3, RED, Mat.SmoothPlastic, false)
	part(mixer, "ValveSpoke", Block, V(2.2, 0.2, 0.25), CFrame.new(mid + V(0, 3.6 - 1.4, 0)), RED, Mat.SmoothPlastic, false)
	part(mixer, "ValveSpoke", Block, V(0.25, 0.2, 2.2), CFrame.new(mid + V(0, 3.6 - 1.4, 0)), RED, Mat.SmoothPlastic, false)
end

local cp = at(30, 13.5, D)
local u2 = V(math.cos(math.rad(30)), 0, math.sin(math.rad(30)))
local t2 = V(-u2.Z, 0, u2.X)

tube(mixer, "Furnace", cp, 3.8, 3.2, Color3.fromRGB(120, 72, 62), Mat.Brick, true)
tube(mixer, "FurnaceRing", cp + V(0, 3.0, 0), 4.1, 0.4, IRON, Mat.Metal, false)

local doorPos = cp + u2 * 3.5 + V(0, 1.4, 0)
local doorCF = CFrame.lookAt(doorPos, doorPos + u2)
part(mixer, "DoorFrame", Block, V(3.4, 2.6, 0.6), doorCF * CFrame.new(0, 0, -0.15), IRON, Mat.Metal, false)
local glow = part(mixer, "DoorGlow", Block, V(2.2, 1.4, 0.3), doorCF * CFrame.new(0, -0.1, -0.5),
	Color3.fromRGB(255, 120, 30), Mat.Neon, false)
addLight(glow, Color3.fromRGB(255, 140, 50), 28, 2)
addFire(cp + u2 * 4.1 + V(0, 0.4, 0))

blob(mixer, "Cauldron", V(8.8, 6, 8.8), CFrame.new(cp + V(0, 5.8, 0)), Color3.fromRGB(50, 50, 56), Mat.Metal, true)
tube(mixer, "CauldronRim", cp + V(0, 8.4, 0), 4.1, 0.7, IRON, Mat.Metal, false)
tube(mixer, "CauldronBrew", cp + V(0, 8.8, 0), 3.5, 0.5, Color3.fromRGB(140, 255, 60), Mat.Neon, false)
ball(mixer, "Handle", cp + t2 * 4.6 + V(0, 7.4, 0), 1.2, IRON, Mat.Metal)
ball(mixer, "Handle", cp - t2 * 4.6 + V(0, 7.4, 0), 1.2, IRON, Mat.Metal)
addBubbles(cp + V(0, 9.4, 0), 5, Color3.fromRGB(150, 255, 90), 14, 1.6, 0.9, 1.4)
addSmoke(cp + V(0, 9.6, 0), Color3.fromRGB(150, 255, 120), 5, 3, 8, 3, 4, 0.3)

rod(mixer, "Spindle", cp + V(0, 9, 0), cp + V(0, 16.2, 0), 0.8, STEEL, Mat.Metal, false)
blob(mixer, "Gearbox", V(2.2, 2, 2.2), CFrame.new(cp + V(0, 16.4, 0)), BRASS, Mat.Metal, false)
do
	local st = Instance.new("Model")
	st.Name = "Stirrer"
	local coreY = D + 9.6
	local core = part(st, "Core", Block, V(0.4, 0.4, 0.4), CFrame.new(cp.X, coreY, cp.Z), IRON, Mat.Metal, false, 1)
	st.PrimaryPart = core
	st:SetAttribute("SpinSpeed", 0.9)
	st:SetAttribute("SpinAxis", Vector3.new(0, 1, 0))
	local topArm = V(cp.X, coreY + 5, cp.Z)
	local outArm = V(cp.X + 1.8, coreY + 5, cp.Z)
	rod(st, "Arm", topArm, outArm, 0.5, IRON, Mat.Metal, false)
	rod(st, "Pole", outArm, V(cp.X + 1.8, coreY - 1.6, cp.Z), 0.5, IRON, Mat.Metal, false)
	part(st, "Paddle", Block, V(1.6, 0.3, 1.2), CFrame.new(cp.X + 1.8, coreY - 1.6, cp.Z), STEEL, Mat.Metal, false)
	st.Parent = mixer
end

local chp = at(55, 16, D)
tube(mixer, "Chimney", chp, 1.4, 22, Color3.fromRGB(110, 70, 62), Mat.Brick, true)
for _, h in ipairs({5, 11, 17}) do
	tube(mixer, "ChimneyBand", chp + V(0, h, 0), 1.65, 0.5, IRON, Mat.Metal, false)
end
tube(mixer, "ChimneyTop", chp + V(0, 22, 0), 2.0, 1.2, IRON, Mat.Metal, false)
do
	local dv = V(chp.X - cp.X, 0, chp.Z - cp.Z).Unit
	rod(mixer, "FluePipe", V(cp.X, D + 2.2, cp.Z) + dv * 3.6, V(chp.X, D + 2.2, chp.Z) - dv * 0.9, 1.7, IRON, Mat.Metal, false)
end
addSmoke(chp + V(0, 23.3, 0), Color3.fromRGB(70, 70, 74), 8, 3, 10, 5, 5, 0)

local cpos = at(270, 13.5, D)
local cb = CFrame.lookAt(cpos, V(0, D, 0))
local function LC(x, y, z) return cb * CFrame.new(x, y, z) end
local function L(x, y, z) return cb:PointToWorldSpace(V(x, y, z)) end

part(mixer, "ConsoleFoot", Block, V(11, 0.8, 6), LC(0, 0.4, 0), IRON, Mat.DiamondPlate, true)
part(mixer, "Console", Block, V(10, 9, 5), LC(0, 4.5, 0), Color3.fromRGB(64, 88, 80), Mat.Metal, true)
part(mixer, "ConsoleTop", Block, V(10.6, 0.6, 5.6), LC(0, 9.3, 0), IRON, Mat.Metal, true)
part(mixer, "Panel", Block, V(8.6, 4.2, 0.3), LC(0, 6.6, -2.6), Color3.fromRGB(40, 44, 46), Mat.Metal, false)

local needleAngles = {-50, 20, 70}
for i, x in ipairs({-2.8, 0, 2.8}) do
	part(mixer, "GaugeRim", Cyl, V(0.4, 2.7, 2.7), LC(x, 7.2, -2.8) * CFrame.Angles(0, math.pi / 2, 0), BRASS, Mat.Metal, false)
	part(mixer, "GaugeFace", Cyl, V(0.3, 2.4, 2.4), LC(x, 7.2, -2.88) * CFrame.Angles(0, math.pi / 2, 0),
		Color3.fromRGB(240, 232, 200), Mat.SmoothPlastic, false)
	part(mixer, "Needle", Block, V(0.14, 1.0, 0.12),
		LC(x, 7.2, -3.05) * CFrame.Angles(0, 0, math.rad(needleAngles[i])) * CFrame.new(0, 0.4, 0),
		RED, Mat.SmoothPlastic, false)
end

local lampColors = {RED, Color3.fromRGB(90, 255, 110), YELLOW, RED, Color3.fromRGB(90, 255, 110)}
for i, x in ipairs({-3.2, -1.6, 0, 1.6, 3.2}) do
	local lamp = ball(mixer, "Lamp", L(x, 5.0, -2.85), 0.8, lampColors[i], Mat.Neon)
	lamp:SetAttribute("BlinkPeriod", 0.6 + 0.25 * i)
	lamp:SetAttribute("BlinkPhase", i * 1.3)
end
for _, x in ipairs({-2, 2}) do
	part(mixer, "Knob", Cyl, V(0.5, 0.9, 0.9), LC(x, 3.6, -2.75) * CFrame.Angles(0, math.pi / 2, 0), STEEL, Mat.Metal, false)
end
for _, x in ipairs({-3, 0, 3}) do
	part(mixer, "Vent", Block, V(1.8, 0.8, 0.3), LC(x, 9.9, -1.6), IRON, Mat.Metal, false)
end
rod(mixer, "Antenna", L(3.5, 9.6, 1.5), L(3.5, 13.5, 1.5), 0.25, STEEL, Mat.Metal, false)
local beacon = ball(mixer, "Beacon", L(3.5, 13.8, 1.5), 0.9, RED, Mat.Neon)
beacon:SetAttribute("BlinkPeriod", 1.2)
beacon:SetAttribute("BlinkPhase", 0)

part(mixer, "LeverBase", Block, V(0.8, 1.8, 1.4), LC(5.3, 6, 0), IRON, Mat.Metal, false)
rod(mixer, "Lever", L(5.7, 5.5, 0), L(6.9, 8.6, 0), 0.4, STEEL, Mat.Metal, false)
ball(mixer, "LeverKnob", L(6.9, 8.6, 0), 1.1, RED, Mat.SmoothPlastic)

part(mixer, "GearPlate", Block, V(0.4, 6.5, 9.5), LC(-5.2, 6.3, 1.25), IRON, Mat.Metal, false)
makeGear(cb * CFrame.new(-5.9, 6.3, -0.9), 2.2, 10, 0.8, BRASS, 1.0)
makeGear(cb * CFrame.new(-5.9, 6.3, 3.4), 1.5, 7, 0.8, COPPER, -1.47)

cable(L(-3, 9.6, 0), C + V(-3.4, 25, -6.0), 3, 8)
cable(L(0, 9.6, 0), C + V(0, 25.5, -6.6), 3.5, 8)
cable(L(3, 9.6, 0), C + V(3.4, 25, -6.0), 3, 8)

local ppos = at(150, 13.5, D)
local pb = CFrame.lookAt(ppos, V(0, D, 0))
part(mixer, "PistonSlab", Block, V(10, 0.8, 4.4), pb * CFrame.new(0, 0.4, 0), IRON, Mat.DiamondPlate, true)
for i, x in ipairs({-3, 0, 3}) do
	local hp = pb:PointToWorldSpace(V(x, 0.8, 0))
	tube(mixer, "PistonHousing", hp, 1.2, 5, COPPER, Mat.Metal, true)
	tube(mixer, "PistonRing", hp + V(0, 4.6, 0), 1.45, 0.5, BRASS, Mat.Metal, false)
	local pm = Instance.new("Model")
	pm.Name = "Piston"
	local core = part(pm, "Core", Block, V(0.4, 0.4, 0.4), CFrame.new(hp + V(0, 3, 0)), STEEL, Mat.Metal, false, 1)
	pm.PrimaryPart = core
	tube(pm, "Rod", hp + V(0, 1.5, 0), 0.6, 7, STEEL, Mat.Metal, false)
	ball(pm, "Cap", hp + V(0, 8.8, 0), 1.8, BRASS, Mat.Metal)
	pm:SetAttribute("BobAmp", 2.2)
	pm:SetAttribute("BobSpeed", 2.4)
	pm:SetAttribute("BobPhase", i * 1.7)
	pm.Parent = mixer
end

for i, deg in ipairs({182, 192}) do
	local bp = at(deg, 16.6, D)
	tube(mixer, "Barrel", bp, 1.3, 3.4, Color3.fromRGB(70, 84, 70), Mat.CorrodedMetal, true)
	tube(mixer, "BarrelBand", bp + V(0, 0.4, 0), 1.38, 0.3, IRON, Mat.Metal, false)
	tube(mixer, "BarrelGlowBand", bp + V(0, 1.5, 0), 1.38, 0.45, Color3.fromRGB(120, 255, 90), Mat.Neon, false)
	tube(mixer, "BarrelBand", bp + V(0, 3.0, 0), 1.38, 0.3, IRON, Mat.Metal, false)
	tube(mixer, "BarrelLid", bp + V(0, 3.4, 0), 1.15, 0.2, STEEL, Mat.Metal, false)
	if i == 2 then
		tube(mixer, "Puddle", at(200, 16.4, D), 2.2, 0.08, Color3.fromRGB(120, 255, 90), Mat.Neon, false, 0.25)
	end
end

mixer.Parent = mapFolder
```

### 4.16 MixerAnimation (StarterPlayerScripts, LocalScript)

```lua
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local mapFolder = Workspace:WaitForChild("Map")
local mixer = mapFolder:WaitForChild("DnaMixer")

local movers = {}
local blinkers = {}

local function register(inst)
	if inst:IsA("Model") then
		local spin = inst:GetAttribute("SpinSpeed")
		local bob = inst:GetAttribute("BobAmp")
		if spin or bob then
			local axis = inst:GetAttribute("SpinAxis") or Vector3.new(0, 1, 0)
			table.insert(movers, {
				model = inst,
				spin = spin,
				axis = axis.Unit,
				bob = bob,
				bobSpeed = inst:GetAttribute("BobSpeed") or 2,
				phase = inst:GetAttribute("BobPhase") or 0,
			})
		end
	elseif inst:IsA("BasePart") then
		local period = inst:GetAttribute("BlinkPeriod")
		if period then
			table.insert(blinkers, {
				part = inst,
				period = period,
				phase = inst:GetAttribute("BlinkPhase") or 0,
			})
		end
	end
end

for _, d in ipairs(mixer:GetDescendants()) do
	register(d)
end
mixer.DescendantAdded:Connect(register)

RunService.RenderStepped:Connect(function()
	local t = os.clock()

	for _, m in ipairs(movers) do
		local model = m.model
		if model.Parent and model.PrimaryPart then
			if not m.orig then
				m.orig = model:GetPivot()
			end
			local cf = m.orig
			if m.spin then
				cf = cf * CFrame.fromAxisAngle(m.axis, m.spin * t)
			end
			if m.bob then
				cf = cf * CFrame.new(0, math.sin(t * m.bobSpeed + m.phase) * m.bob, 0)
			end
			model:PivotTo(cf)
		end
	end

	for _, b in ipairs(blinkers) do
		if b.part.Parent then
			local on = math.sin(t * math.pi * 2 / b.period + b.phase) > 0
			b.part.Transparency = on and 0 or 0.7
		end
	end
end)
```

### 4.17 TestSpeed (ServerScriptService, Script) — вспомогательный, необязательный

```lua
local Players = game:GetService("Players")

local ENABLED = true
local TEST_SPEED = 32

local function onCharacter(char)
	local humanoid = char:WaitForChild("Humanoid")
	if ENABLED then
		humanoid.WalkSpeed = TEST_SPEED
	end
end

local function onPlayer(player)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, player)
end
```

Перед релизом этот скрипт нужно отключить (`ENABLED = false`) или удалить.

---

## 5. Боевой цикл целиком (как это работает сейчас)

1. Игрок покупает сетку у торговца оружия за 25 монет (GUI-каталог, ProximityPrompt).
2. Игрок кликает по мобу/боссу — сервер бросает луч (`Spherecast`), проверяет попадание.
3. Если попал: моб/босс замирает (`Stunned = true`) на 2 секунды (`NetStunDuration`), на нём визуально появляется наброшенная сетка (клиентский эффект в `NetAnimation`).
4. Одновременно с ним спавнится мензурка рядом (лежит на земле).
5. Если никто не подобрал мензурку за 5 секунд (`GrabWindow`), она исчезает, моб успокаивается.
6. Как только игрок подходит и подбирает мензурку (проверка по расстоянию каждые 0.15с), она "приклеивается" над головой игрока (без физической связи, просто пересчёт CFrame каждый кадр в Heartbeat). Стан моба продлевается ещё на 2 секунды (`PickupStunBonus`) — это честная фора на отбег. Моб становится злым (`Angry = true`) и начинает погоню со скоростью, привязанной не к его собственной, а к базовой скорости игрока (`PlayerBaseSpeed * MobChaseMultiplier` или `* BossChaseMultiplier`).
7. Во время погони моб физически может выходить за пределы своей "родной" зоны обитания (кроме безопасной зоны, туда нельзя никогда), но вне погони строго заперт в своей зоне.
8. Если моб догоняет игрока (`CatchRadius`):
   - Если поимка случилась **внутри родной зоны моба** — мензурка полностью пропадает, моб телепортируется на точку начала этой конкретной погони.
   - Если поимка случилась **за пределами родной зоны** — мензурка остаётся лежать именно там, где случилась поимка (не исчезает), моб всё равно телепортируется домой. Если кто-то подбирает эту мензурку заново, моб становится "энрейджд" — получает скорость `PlayerBaseSpeed * EnrageSpeedMultiplier` (сейчас x2), пока не приблизится к игроку на `EnrageSnapRadius` (12 studs), после чего откатывается на обычную скорость погони.
9. Если игрок с мензуркой пересекает границу безопасной зоны (Center) — моб/босс умирает (`model:Destroy()`), мензурка удаляется, игрок получает 15 монет и +1 к счётчику мензурок (сохраняется в DataStore).
10. Если игрок умирает или выходит с сервера, неся мензурку — она возвращается на землю рядом с текущей позицией моба (это не "доставка", деньги не начисляются).

---

## 6. Что уже сделано (по разделам)

- Полностью процедурная генерация карты (без единой заранее расставленной модели).
- Безопасная зона в стиле старинного рынка с прилавками, фонарями, дорогами.
- Зона-огород с настоящим Terrain-рельефом, овощами, декором.
- Система баз: выдача, точки возрождения, таблички с аватарами.
- Визуал загонов на базах (заборы, грязь, гвозди), процедурно генерируется.
- Деньги: система с DataStore, интерфейс, начисление/списание API.
- Магазин оружия: каталог-GUI, покупка, сохранение купленного между сессиями.
- Один вид оружия сдерживания: сетка. Полноценная 3D-модель, анимация ношения и броска через настоящие Roblox-анимации (KeyframeSequence), полёт сетки, накрытие моба сеткой при стане.
- 3 вида обычных мобов (морковь, помидор, тыква) и 1 босс (пугало), с процедурными 3D-моделями, анимацией ходьбы, блуждания.
- Полный боевой цикл: стан → мензурка → подбор → погоня → поимка/доставка, с системой "родной зоны", энрейджем, телепортом на точку старта погони.
- Одна мензурка одного типа (без разновидностей).
- Декоративная ДНК-машина (смеситель) в центре, чисто визуальная, без функций.

## 7. Текущий приоритет: что делать в первую очередь

Это прямое указание автора на следующую сессию работы. Делать в этом порядке, раньше общего бэклога из раздела 8.

### 7.1 Мензурка становится постоянным предметом инвентаря, а не сразу деньгами

Сейчас (см. `CombatManager`, блок "ДОСТАВКА В БЕЗОПАСНУЮ ЗОНУ" в разделе 4.11) донесённая мензурка удаляется и сразу превращается в деньги (`_G.Money.Add(player, CONFIG.DeliverReward)`), а поле `Beakers` в DataStore это просто счётчик, не настоящий инвентарь с игровыми последствиями.

Нужно:
- Когда игрок доносит мензурку до безопасной зоны, она должна попадать в его постоянный инвентарь (сохраняется через DataStore, как уже сохраняются `Money`, `Beakers`, `Weapons` в `MoneyManager`).
- С этого момента мензурка принадлежит игроку насовсем: её нельзя отобрать (моб/босс больше не может её вернуть, это уже не тот объект, что участвует в погоне), она переживает выход с сервера и повторный заход.
- Обсудить с автором, остаются ли деньги `DeliverReward` за доставку как отдельный бонус, или теперь награда это сама мензурка (и ценность её раскрывается только через смешивание).
- Пока у нас один вид ДНК (из огорода), инвентарь может оставаться просто числом "сколько мензурок этого вида у игрока", как уже сделано в `MoneyManager.Beakers`/`AddBeakers`. Когда появятся другие виды ДНК (другие зоны, см. 7.10), это должно стать таблицей `{[вид_ДНК] = количество}`.

### 7.2 Функциональный смеситель (ДНК-машина в центре)

Сейчас `MixerBuilder` (раздел 4.15) строит только визуал. Нужно добавить логику, по образцу того, как сделан `WeaponShop`/`WeaponShopUI` (ProximityPrompt на смесителе или рядом, GUI-интерфейс, RemoteEvent для запроса и подтверждения):
- Игрок выбирает от 1 до 3 мензурок из своего инвентаря для смешивания.
- Пока у нас только один вид ДНК, результат зависит просто от **количества** вложенных мензурок:
  - 1 мензурка → мутант "Помидор" (дружелюбная версия)
  - 2 мензурки → мутант "Морковь" (дружелюбная версия)
  - 3 мензурки → мутант "Мини-пугало" (дружелюбная версия босса)
- Мензурки при использовании пропадают из инвентаря навсегда (как и задумано в исходном дизайн-документе, раздел 1).
- **Решено, куда девается мутант после создания:** он появляется в инвентаре игрока. Игрок может поставить его только на своей базе, где он будет ходить и приносить пассивный доход (см. раздел 7.6). Продать его можно у торговца мутантов (см. раздел 7.7). На чужую базу поставить нельзя.

### 7.3 Дизайн мутантов: дружелюбные версии, узнаваемо свои

Автор явно попросил, чтобы мутанты отличались от злых версий мобов в огороде (`AngryTomato`, `AngryCarrot`, `Scarecrow`-босс в разделах 4.5-4.6), чтобы сразу было понятно "это мой союзник, а не враг". Требования:
- Не копировать 1:1 модели злых мобов. Форма (помидор, морковь, пугало) может остаться узнаваемой, но поменять минимум: выражение лица (не злое), цветовую гамму или добавить отличительный элемент (свечение, аксессуар, более светлые/дружелюбные тона вместо тёмных углей-глаз у злых версий).
- Должно читаться с первого взгляда, издалека, как "не враг".

### 7.4 Система редкости (спроектировать концепцию, не обязательно сразу всё реализовать)

По аналогии с исходным дизайн-документом (раздел 1):
- У самой ДНК (мензурки) есть редкость, зависящая от источника. Пока один вид ("с огорода").
- У мутанта редкость при смешивании зависит от того, насколько комбинация близка к "идеальной" для этого мутанта. Пока комбинация это просто количество мензурок (не пропорции разных типов), так что три фиксированных результата 1/2/3 уже задают базовую редкость мутантов друг относительно друга.
- На будущее, когда появятся несколько видов ДНК, редкость мутанта должна зависеть от того, насколько пропорция микса близка к идеальной для него, как в исходном документе ("самый редкий мутант выпадает только около 50/50, шанс примерно 1%").

### 7.5 Шанс выпадения мензурки (сейчас гарантированный, нужно сделать вероятностным)

Сейчас `Combat.Stun` в `CombatManager` **всегда** создаёт `CONFIG.MobBeakerCount`/`CONFIG.BossBeakerCount` мензурок при оглушении. Нужно ввести шанс:
- С обычных мобов (морковь, помидор, тыква) шанс выпадения должен быть **низким**.
- С босса (пугало) шанс должен быть **выше**, чем с обычных мобов.
- Если мензурка не выпала, стан всё равно происходит как обычно, просто рядом ничего не появляется — это нормальный исход, не баг.
- Конкретные числа шансов автор не называл, нужно предложить разумные значения или уточнить.
- Этот пункт также открывает следующий шаг на будущее: добавление новых видов мензурок (для новых зон, см. 7.10), с разными базовыми шансами и редкостью по зоне.

### 7.6 Размещение мутантов на базе и пассивный доход

- Мутант, полученный в смесителе (7.2), появляется в инвентаре игрока. Игрок может выставить его **только на своей собственной базе** (см. `BaseManager`, раздел 4.2, и `BasePen`, раздел 4.3, для устройства базы).
- Выставленный мутант ходит по территории базы (аналог блуждания у мобов в `MobManager`/`BossManager`, но без агрессии и без выхода за пределы базы) и генерирует деньги игроку пассивно, по тику.
- Ставки дохода на первой локации (огород):
  - Помидор: 1 монета в секунду
  - Морковь: 3 монеты в секунду
  - Мини-пугало: 5 монет в секунду
- **Лимит мутантов на базе первого уровня: 3 штуки.** Это соответствует пункту "прокачка базы" из общего бэклога (раздел 8): лимит выше 3 потребует апгрейда базы, который пока не реализован, так что на данном этапе лимит жёстко фиксирован на 3 и не растёт.
- Нужно решить техническую сторону: где хранится список выставленных мутантов игрока (видимо в тех же данных `MoneyManager`, привязанных к игроку, а не к конкретной базе, так как базы выдаются заново при каждом заходе через `BaseManager`), и как считать доход, когда игрок офлайн (доход идёт только пока игрок в игре, или накапливается и выплачивается при следующем заходе — решить с автором, если не очевидно).

### 7.7 Функциональный торговец мутантов (`MutantTrader`)

Сейчас это просто декоративный прилавок (раздел 4.1). Сделать по образцу `WeaponShop`/`WeaponShopUI` (ProximityPrompt открывает GUI), но с тремя разделами внутри одного меню:
- **Продажа мензурок** — игрок продаёт мензурки из своего инвентаря (7.1) за деньги.
- **Продажа мутантов** — игрок продаёт мутантов из своего инвентаря или снятых с базы за деньги.
- **Донатный раздел** — пока просто плейсхолдер "Coming soon", без функций, задел под будущую монетизацию (см. раздел 8).
- Нужно определить цены продажи мензурок и мутантов (не заданы автором, предложить разумные значения или уточнить), и учесть, что мутант, стоящий на базе и приносящий доход, при продаже должен корректно сниматься оттуда (не может одновременно стоять на базе и быть продан).

### 7.8 Новое оружие сдерживания у торговца оружия

Расширить `WeaponShop`/`CombatManager` (сейчас там только `Net`, единственный уровень, разделы 4.9 и 4.11):
- **Ружьё, стреляющее сеткой** — усиленная версия базовой сетки: стреляет дальше (`NetRange`), станит сильнее/дольше (`NetStunDuration`), возможно быстрее летит (`NetFlightSpeed`) или с меньшим `NetCooldown`. По сути апгрейд текущей механики, а не новый тип.
- **Транквилизатор** — новый тип оружия, тоже станит при попадании, но:
  - Визуально это трубка (духовое ружьё): игрок дует в неё, вылетает дротик/капля снадобья.
  - Нужна отдельная 3D-модель (аналог `NetModel`) и отдельная логика полёта снаряда и анимация (аналог `NetAnimation`, но не замах-бросок, а "вдох-выдох").
  - Рекомендация: обобщить существующую систему `CombatManager.Stun`/`FireNet`/`NetFX` под несколько видов оружия с общим интерфейсом (любое попадание → `Combat.Stun(model)`), а не дублировать всю боевую логику с нуля для каждого оружия.

### 7.9 Функциональный продавец экипировки

Прилавок `EquipmentTrader` сейчас декорация (раздел 4.1). Сделать по образцу `WeaponShop`/`WeaponShopUI` (каталог, ProximityPrompt, покупка, сохранение купленного в DataStore, повторная выдача эффекта при заходе):
- **Ботинки** — дают +5% к скорости передвижения (`Humanoid.WalkSpeed`).
- **Перчатки/рукавицы** — ускоряют перезарядку оружия на 5% (уменьшают `NetCooldown` или аналогичный параметр других видов оружия).
- Защитить от повторной покупки того же предмета, как уже сделано для оружия в `WeaponShop`.

### 7.10 Новая зона: густой лес

Третье кольцо карты, после `Center` и `Zone1` (огород). Требования:
- Тематика: густой лес, много деревьев, ощущение тесноты (в противовес открытому огороду).
- По архитектуре — то же самое, что `GardenBuilder` делал для Zone1 (раздел 4.4): рельеф (возможно тоже через Terrain), декор, дорога из безопасной зоны должна логично дотягиваться и досюда. Уточнить у автора топологию: зоны идут строго одна за другой по радиусу (тогда дорога проходит через огород в лес) или как-то иначе.
- Нужны свои мобы и, вероятно, свой босс для этой зоны.
- Реализация: новая строка в `CONFIG.Zones` в `MapBuilder` (например `Zone2`), новый скрипт по аналогии с `GardenBuilder`, новые записи в `MobManager`/`BossManager` с этой зоной. Вероятно понадобится новый вид ДНК/мензурки для леса (см. 7.5).



## 8. Общий бэклог (после текущего приоритета)

Пункты, которые не входят в фокус раздела 7, но упоминались в разговоре с автором и стоит держать в уме:
- **Модельки мобов/босса нуждаются в доработке.** Автор прямо сказал, что хочет отдельно позаниматься визуалом мобов (сделаны "на скорую руку"), возможно в отдельной сессии.
- **`DonateShop`** пока остаётся чисто декоративным прилавком без функций за пределами плейсхолдера "Coming soon" внутри меню торговца мутантов (см. 7.10). Отдельный полноценный донат-магазин с товарами всё ещё не начат.
- **Животные и пассивный доход** как отдельная система — неясно, полностью ли покрывается мутантами из 7.2, или "обычное животное" от одной мензурки без смешивания это отдельная механика, как в исходном документе. Уточнить у автора.
- **Прокачка базы** (больше слотов для хранения мутантов/животных) — анонсирована автором заранее ("я потом сделаю чтоб у юзера была возможность прокачать дом"), не реализована.
- **PvP между игроками** (кража мензурки у другого игрока, а не только у моба) — из исходного замысла, не реализовано.
- **Защита базы, рейды за робуксы** — открытый вопрос из исходного документа.
- **Монетизация** (VIP-пасс, крутка мензурок за донат) — `DonateShop` визуально есть, функций нет.
- **Дополнительные зоны и боссы сверх леса** — автор упоминал план "4 разных вида боссов на зону"; неясно, входит ли это уже в задачу 7.10 или это отдельный следующий шаг после леса.
- **DataStore-сохранение оружия и экипировки** — механизм уже есть и работает для оружия (`Weapons` в данных игрока), нужно убедиться, что тот же подход корректно расширяется на экипировку из 7.9.

## 9. Известные технические особенности и нюансы

- **Требуется R15-аватар.** Game Settings → Avatar → Avatar Type = R15. Без этого не будет работать поза рук с сеткой (`NetAnimation` явно проверяет наличие `UpperTorso` и суставов R15, при отсутствии просто не включает позу и пишет предупреждение в Output, а не падает).
- **DataStore нужно включить в Studio для тестирования:** Game Settings → Security → Enable Studio Access to API Services. Без этого деньги/мензурки/оружие не сохраняются между тестовыми запусками (Play/Stop), хотя игра работает.
- **Порядок построения важен.** `MapBuilder` строит папку `Map` и функцию `_G.GetZoneAt`, от неё зависят почти все остальные скрипты через `WaitForChild`. Если `MapBuilder` падает с синтаксической ошибкой, все остальные скрипты зависают на `WaitForChild` без явной ошибки — это уже случалось (пропущенная закрывающая скобка `}` у таблицы `Zones`), из-за чего игра "не грузилась".
- **`GardenBuilder` строит настоящий Terrain**, поэтому его выполнение занимает несколько секунд (voxel-запись по кускам с `task.wait()` между ними, чтобы не подвешивать Studio). `BossManager` и `MobManager` ждут окончания через `garden:WaitForChild("Grass")` (папка "Grass" создаётся в самом конце `GardenBuilder`).
- **`_G.Combat` и `_G.Money` и `_G.GetZoneAt`** — это общие глобальные API-таблицы, через которые скрипты обращаются друг к другу без прямых ссылок. Порядок создания скриптов в Explorer не важен, потому что везде используется `WaitForChild`/проверка на `nil` (`if _G.Combat then ...`).
- **Мензурки и все динамические объекты боя лежат в папке `Map`** (`mapFolder`), не в отдельной папке — это сделано просто по ходу разработки, а не по архитектурному решению; при желании можно вынести в свою папку.
- **Автор тестировал ускорение персонажа в 2 раза** (`TestSpeed`) для удобства ручного тестирования; при этом важно помнить, что `CombatManager.PlayerBaseSpeed = 16` — эта константа используется для расчёта скорости погони мобов относительно **обычной**, не ускоренной скорости игрока. Если тестируешь с `TestSpeed` включённым, мобы будут казаться медленными, это не баг.
- **Копирайт-цитата в файле** — раздел 1 этого документа дословно воспроизводит собственный текст автора (не сторонний контент), это нормально и не нарушает никаких ограничений.

## 10. Попытка подключить Roblox Studio MCP (текущий статус, отдельная от игры проблема)

Автор пытается подключить Roblox Studio MCP-сервер к Claude Desktop, чтобы ассистент мог напрямую редактировать скрипты в Studio, запускать Play и читать Output, без ручного копирования кода. Официальный сервер встроен в Studio (Assistant → … → Manage MCP Servers → Enable Studio as MCP server → Quick connect → Claude Desktop).

**Текущая проблема:** MCP-сервер запускается и сразу падает. В логе Claude Desktop видны ошибки командной строки Windows вида `"else" не является внутренней или внешней командой` и `"))" не является внутренней или внешней командой` — то есть `%LOCALAPPDATA%\Roblox\mcp.bat` некорректно разбирается `cmd.exe`. Предполагаемая причина: имя пользователя Windows на кириллице (`C:\Users\Илья\...`), из-за чего батник, возможно, ломается. Точная причина не подтверждена, автор ещё не прислал содержимое `mcp.bat` на анализ.

**Предложенные обходные пути (не проверены):**
1. Открыть `mcp.bat` в Блокноте и прислать содержимое для анализа.
2. Обойти батник, прописав в конфиге Claude Desktop прямой путь к `StudioMCP.exe` внутри `%LOCALAPPDATA%\Roblox\Versions\version-XXXXXXXX\`.
3. Крайний вариант — завести в Windows второго пользователя с латинским именем.

Если другой ИИ подключается через тот же MCP и видит эту проблему, стоит начать именно с диагностики `mcp.bat` и, если там действительно проблема с кодировкой/путём, попробовать способ 2.

---

## 11. Как продолжать работу

Правила, которых придерживался ассистент при работе над этим проектом (стоит знать, чтобы не удивляться стилю кода):
- Весь код на Luau, без внешних зависимостей, кроме встроенных сервисов Roblox.
- Автор не программист: код всегда сопровождается инструкциями "куда вставить" (какой сервис, Script или LocalScript), а не просто дампом кода.
- Изменения обычно даются как полная замена скрипта целиком (реже — точечные `Ctrl+F`-правки конкретного куска), чтобы не было риска рассинхронизации.
- Стиль ассистента: подробные комментарии в коде на русском, объяснение "что изменилось" и "что подкрутить" после каждой правки.
- Автор просил не использовать тире (—) в тексте.
- Автор ценит, чтобы декоративные детали (заборы, овощи, рынок, ДНК-машина) выглядели "как будто их сделал сумасшедший изобретатель/фермер", то есть с нарочитой избыточностью и характером, не голым минимализмом.
