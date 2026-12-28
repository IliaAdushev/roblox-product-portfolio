# Гайды по роадмапу: как делать удобно

Для каждого этапа из [roadmap.md](roadmap.md): как делаем, что берём готовое, где подводные камни. Собрано 23.10.2026 по документации Roblox и девфоруму.

Обозначения: **Берём** = используем готовое. **Смотрим** = читаем как пример, пишем своё. **Камень** = подводный камень.

---

## Этап 0. Подготовка

- **Несколько Rojo-проектов в одной папке:** у каждого свой файл (`lobby.project.json`, `expedition.project.json`), свой порт (`servePort`) и список разрешённых плейс (`servePlaceIds`). Последнее важно: Rojo откажется заливать код лобби в плейс карты по ошибке. [Формат проекта Rojo](https://rojo.space/docs/v7/project-format/)
- **Камень:** плейс-карты хранят террейн и модели в самом файле плейс. Их нельзя собирать командой `rojo build` и загружать: собранный файл не содержит карты и затрёт её. Код в карты заливаем только живой синхронизацией в Studio, публикуем из Studio.
- **Берём:** ProfileStore через wally ([GitHub](https://github.com/MadStudioRoblox/ProfileStore), [документация](https://madstudioroblox.github.io/ProfileStore/)).

## Этап 1. Машина

**Шасси.** Пошаговый гайд по машине на constraint ([simplified.media](https://simplified.media/guides/roblox-vehicle-physics)):
- кузов → невидимая лёгкая ступица → колесо. Перед: `CylindricalConstraint` (ход подвески + поворот руля сервоприводом), зад: `PrismaticConstraint`, на каждом `SpringConstraint`. Колесо на `HingeConstraint` с мотором;
- жёсткость пружины = масса кузова × гравитация / 4 / желаемое сжатие; демпфер ~10% жёсткости;
- колёса настоящие `Cylinder`, не меш (меш-колесо прыгает на скорости); декоративные детали `Massless`;
- у ступиц обязательно ограничения хода, иначе в прыжке колёса проваливаются;
- `MotorMaxAcceleration` 20-60, иначе газ как выключатель; у левых и правых колёс противоположный знак скорости.

**Смотрим:** [A-Chassis](https://github.com/lisphm/A-Chassis) (открытый код, лицензия MPL-2.0). Там готовые идеи для кривой момента мотора, коробки, дифференциалов и полного привода. Пишем своё, проще: у нас всегда 4x4 и H/L.

**Смотрим для сцепления:** [In Depth Scripted Car Physics](https://devforum.roblox.com/t/in-depth-scripted-car-physics/3915628) (силы, скорость в точке колеса), [Pacejka chassis](https://devforum.roblox.com/t/a-vehicle-chassis-with-the-pacejka-friction-circle-raycast-suspension-gearbox/2400821) (кривая шины). Там же **Камень:** физика ведёт себя по-разному при 30 и 240 FPS. Свои силы считаем в фиксированном шаге физики, а не в `RenderStepped`.

**Владение физикой:** при посадке сервер вызывает `SetNetworkOwner(игрок)` на кузове. При выходе возвращает серверу. Защита от читов: сервер раз в 0.5 с меряет пройденное по горизонтали; три нарушения подряд → вернуть машину назад и забрать владение. Не кикать сразу.

**Тестирование:** в Studio "Test > Clients and Servers" на 2+ игрока (соло не покажет проблемы владения), включить "Are Owners Shown" и искусственную задержку сети 0.2 с.

**Управление: Input Action System** ([документация](https://create.roblox.com/docs/input/input-action-system)). Новая система Roblox: одно действие "Газ" сразу привязано к клавише W, курку геймпада и экранной кнопке на телефоне.
- Типы: `Bool` (кнопка: лебёдка, H/L), `Direction1D` (газ, тормоз, руль с плавным значением), `Direction2D` (камера).
- Контексты: "Вождение", "Лебёдка", "Фото", "Меню". Включаем нужный, остальные выключены.
- Почему не `VehicleSeat`: он даёт только газ и руль. Нам нужны ещё H/L, лебёдка, инструменты, а Server Authority в будущем требует именно Input Action System. Сиденье обычное `Seat`.

**Камера:** своя, `CameraType = Scriptable`. Точка за машиной, плавность пружиной (как Spring-модуль Quenty), вращение мышью/стиком, зум. Не сквозь стены: луч от машины к камере, при попадании камеру ближе. **Камень** из официального гоночного шаблона: при заднем ходе камера резко разворачивается, игроки жалуются. Разворот делаем только по кнопке.

**Смотрим:** официальный [Racing Template](https://devforum.roblox.com/t/new-studio-racing-template/2805745) Roblox (багги на constraint, настройки через атрибуты, PBR-модель).

## Этап 2. Лебёдка и инструменты

**Лебёдка к дереву/якорю:** настоящий `RopeConstraint` с `WinchEnabled` ([документация](https://create.roblox.com/docs/physics/constraints/rope)).
- **Камень:** если трос прикрепить к колесу или другой не главной детали машины, Roblox молча забирает владение физикой у игрока, и машина начинает лагать ([баг на девфоруме](https://devforum.roblox.com/t/network-ownership-is-removed-after-connecting-a-mechanism-to-anchored-part-via-ropeconstraint/2693837)). Решение: трос всегда к **кузову** (главная деталь), после создания троса ещё раз `SetNetworkOwner(игрок)`.

**Трос между машинами двух игроков (буксировка):** самый большой подводный камень всего проекта.
- Если связать две машины настоящим тросом, Roblox считает их одним целым и отдаёт обе первому игроку. Второй замерзает или получает задержку. Сотрудник Roblox подтвердил: это устройство их сети, не баг ([тред](https://devforum.roblox.com/t/vehicles-connected-by-constraints-bug/3571539), [ещё тред](https://devforum.roblox.com/t/problems-with-network-ownership-and-roblox-ropes-connecting-multiple-parts-together/3599672)).
- **Решение: "виртуальный трос".** Настоящего троса между машинами нет. Длина троса хранится на сервере. Каждый клиент сам тянет **свою** машину к позиции чужой (сила как у пружины, не больше силы лебёдки класса). Обе машины тянутся друг к другу, и каждый игрок продолжает рулить своей. Видимый трос рисуется `Beam`. Так на девфоруме решили ту же проблему.
- То же для метеоритов не нужно: метеорит без владельца, к нему настоящий трос.

**Установка досок/якоря "призраком":** гайд [Starting a 3D Placement System](https://devforum.roblox.com/t/starting-a-3d-placement-system/1417860). Луч из камеры → точка и нормаль поверхности → полупрозрачная копия (Transparency 0.8, без коллизий). Для досок два луча (концы), чтобы лечь по склону. Подтверждение → сервер проверяет дистанцию → ставит настоящие.

**Панель инструментов:** вместо радиального меню оригинала (его ругают) простая панель 1-4 внизу + кнопки на телефоне.

## Этап 3. Урон, вода, следы, звук

**Урон** ([Best approach to crash damage](https://devforum.roblox.com/t/best-approach-to-crash-damage/289575)): помнить скорость прошлого кадра. Резкое падение скорости или разворот направления (скалярное произведение старого и нового направления ≈ -1) = удар. Сила удара по формуле оригинала. Так не будет ложного урона от трения о землю.

**Вода:** у Roblox есть `BuoyancySensor` ([класс](https://create.roblox.com/docs/reference/engine/classes/BuoyancySensor)) с флагами `FullySubmerged` и `TouchingSurface`. Маленькая невидимая деталь на месте воздухозаборника + датчик = "затопило ли мотор" без своих расчётов. Запасной вариант: `Terrain:ReadVoxels` в этой точке. **Камень:** лучом воду не найти (луч изнутри воды её не видит).

**Следы колёс** ([Skid marks](https://devforum.roblox.com/t/skid-marks-code-design-structure/89094), [в воздухе](https://devforum.roblox.com/t/stop-skid-marks-from-showing-in-the-air/2984249)): луч из центра каждого колеса вниз. Есть земля → кладём сегмент следа. Сегменты из пула (переиспользуем старые), цвет и текстура по материалу. Пыль и брызги `ParticleEmitter` у колеса по тому же лучу.

**Звук мотора** ([Engine audio simulation](https://devforum.roblox.com/t/engine-audio-simulation/3258147)): 3-4 зацикленных записи (холостые, низкие, средние, высокие). Для каждой "окно" оборотов: громкость по доле внутри окна, `PlaybackSpeed` чуть вверх с оборотами. Отдельный набор для сброса газа. Новый звуковой API Roblox (`AudioPlayer` + `AudioEmitter` + `AudioFader`, [объекты](https://create.roblox.com/docs/audio/objects)) удобен для миксов и фильтров, берём его.

## Этап 4. Лобби и кружки

- **Телепорт:** `ReserveServerAsync` (новое имя, старое `ReserveServer` устарело) + `TeleportAsync` (актуальный, единый метод). `TeleportToPrivateServer` и `TeleportPartyAsync` устарели, их не используем. [Гайд по телепортам](https://create.roblox.com/docs/projects/teleport)
- **Экран загрузки:** на клиенте `SetTeleportGui(экран)` перед телепортом. В плейс-карте LocalScript в `ReplicatedFirst` берёт `GetArrivingTeleportGui()`, кладёт в PlayerGui и держит, пока не загрузится машина. Выглядит как один бесшовный переход.
- **MemoryStore** для данных группы ([HashMap](https://create.roblox.com/docs/cloud-services/memory-stores/hash-map)): `SetAsync(ключ, данные, 600)`. Лимиты огромные для нас (64 КБ + 1.2 КБ на игрока, 1000 + 120 запросов в минуту на игрока).
- **Чат-группы (новое, 2026):** `TextChatService:GetChatGroupsAsync` говорит, какие игроки могут переписываться друг с другом (по проверке возраста). Для кружков не обязательно, игроки встают сами. Можно показывать значок "вы не сможете переписываться", если группа несовместима. [Анонс](https://devforum.roblox.com/t/new-chat-apis-teleport-users-who-can-chat-together/4337233)
- **Зоны кружков:** простая проверка расстояния на сервере 5 раз в секунду, пакет ZonePlus не нужен.
- **Камень:** телепорт не работает в Studio. Тестовый режим: в Studio кружок пишет "здесь был бы телепорт".

## Этап 5. Сохранения, валюта, гараж

- **Берём ProfileStore:** блокировка сессии с плавной передачей между серверами. Это ровно наш случай (игрок постоянно прыгает лобби ↔ карта). Перед телепортом завершаем сессию (`EndSession`), чтобы сервер карты быстро её подхватил.
- **Гараж:** машина на подиуме, вращение камерой вокруг. Для превью в меню `ViewportFrame`.
- Все цены в `Config`, автор правит таблицу.

## Этап 6. Карта

- **Основа рельефа скриптом:** шум (`math.noise`) нескольких масштабов → высота → `Terrain:WriteVoxels` кусками. **Камень:** не больше 4 194 304 вокселей за вызов, режем карту на квадраты. Делается один раз в Studio, сохраняется в плейс. [Пример с шумом и WriteVoxels](https://devforum.roblox.com/t/voxel-generation/338538), [горы шумом](https://devforum.roblox.com/t/perlin-noise-mountains/1923081)
- **Или импорт карты высот:** Terrain Editor → Import ([документация](https://create.roblox.com/docs/studio/terrain-editor)).
- **Картинка для карты в меню:** **берём** [RoRender](https://devforum.roblox.com/t/ro-render-v4-documentation/3439639): плагин рисует вид сверху в PNG, без ограничения размера. Туман войны поверх: сетка тёмных квадратов, открытые клетки хранятся в профиле.
- **Компас** ([тред](https://devforum.roblox.com/t/roblox-studio-compass-quest/2158349)): угол цели = `atan2` от направления на цель минус угол камеры, переводим в сдвиг по полосе.
- **Стриминг** ([документация](https://create.roblox.com/docs/workspace/streaming)): `StreamingIntegrityMode = PauseOutsideLoadedArea` (если впереди ещё не загружено, игра ждёт, а не роняет машину сквозь землю). **Камень:** при быстром перемещении к хижине и домкрате сначала `RequestStreamAroundAsync(точка)`, потом переставлять машину ([тред про провал сквозь террейн](https://devforum.roblox.com/t/players-fall-through-terrain-when-teleported-with-streaming-enabled/4762912)). Машины игроков `ModelStreamingMode = Atomic`, чтобы приезжали целиком.
- **Сборщик заезда по сиду:** см. [maps.md](maps.md).

## Этап 7. Живой мир

- **Дождь: берём** открытый [Rain Module](https://devforum.roblox.com/t/rain-module-plugin/157190) (buildthomas, сделан для Egg Hunt 2018). Частицы + брызги, не идёт под крышей, всё настраивается скриптом. Снег делаем на его основе (другие текстуры и скорость).
- **День/ночь и пресеты погоды:** пишем сами, это просто: таблица пресетов (`Lighting`, `Atmosphere`, `ColorCorrection`, `Clouds`) и плавный переход между ними. **Смотрим:** [How To: Custom Day-Night System](https://devforum.roblox.com/t/how-to-custom-day-night-system/712476). Платные паки с BuiltByBit не нужны.
- **Животные** ([Animal AI](https://devforum.roblox.com/t/animal-ai-in-roblox/2323437)): точки-узлы вокруг места появления, животное ходит между ними; машина ближе N → убегает от неё. Владелец сервер (`SetNetworkOwner(nil)`), иначе дёргаются при приближении игроков. Без PathfindingService (дорого и не нужно на природе).
- **Фото** ([Can player see a part](https://devforum.roblox.com/t/can-player-see-a-part/1161636)): `WorldToViewportPoint` (в кадре ли) + несколько лучей к разным точкам животного (не закрыто ли деревом). Один луч в центр ошибается, если животное видно наполовину.

## Этап 8. Кейсы и покупки

- **Правила:** [Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items). Шансы до покупки, сумма 100%, `PolicyService`.
- **Ролл на сервере, анимация на клиенте** ([Case system animation](https://devforum.roblox.com/t/case-system-animation-help/2844637)): сервер выбирает предмет и место остановки ленты, клиент только показывает.
- **Покупка ключей за Robux:** `MarketplaceService.ProcessReceipt`. **Камень:** Roblox может вызвать его повторно. Сначала проверяем, не выдан ли уже этот чек (id покупки храним в профиле), только потом выдаём. Не получилось сохранить → `NotProcessedYet`, Roblox повторит позже. [MarketplaceService](https://create.roblox.com/docs/reference/engine/classes/MarketplaceService)
- **Модели машин в ForgeGUI:** только в самом конце, по команде автора.

## Этап 9. Полировка и запуск

- **Аналитика** ([AnalyticsService](https://create.roblox.com/docs/reference/engine/classes/AnalyticsService)): `LogOnboardingFunnelStepEvent` (где новички бросают обучение), `LogEconomyEvent` (сколько камешков заработали и потратили), `LogCustomEvent` (застрял, перевернулся, утонул, сколько раз лебёдка). Графики сразу в кабинете Creator Hub.
- **Server Authority** ([анонс](https://devforum.roblox.com/t/full-release-ship-fair-and-competitive-games-with-server-authority/4727993)): включается одним свойством, но тянет за собой Input Action System (мы уже на нём), отложенные сигналы и стриминг. Пробуем на копии плейс.
- **Достижения:** счётчики в профиле + `BadgeService` для значков в профиле Roblox.
- **Производительность:** MicroProfiler (Ctrl+F6) на слабом телефоне, `RenderFidelity = Automatic`, меньше деталей в деревьях.

---

## Главное, что изменилось в плане после поиска

1. **Буксировка машин друг друга через "виртуальный трос"**, а не настоящий: настоящий ломает управление второму игроку.
2. **Трос лебёдки только к кузову** + повторная выдача владения, иначе тихие лаги.
3. **Управление на Input Action System** вместо VehicleSeat: сразу клавиатура, геймпад и телефон, и готовность к Server Authority.
4. **Вода через `BuoyancySensor`**, а не свои расчёты.
5. **Готовое берём:** ProfileStore, Rain Module, RoRender. Смотрим как пример: A-Chassis, Racing Template.
6. **Плейс-карты не собирать через `rojo build`**, только живая синхронизация, иначе затрём карту.
7. **Перед перемещением машины к хижине** сначала подгрузить место (`RequestStreamAroundAsync`).
