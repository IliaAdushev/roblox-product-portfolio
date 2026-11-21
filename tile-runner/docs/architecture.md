# Tile Runner: как устроен код

| Папка | Куда в Studio | Что |
|---|---|---|
| `src/shared` | ReplicatedStorage.Shared | Config (все числа), Rules (туман, множитель, ранг, деньги), TrackGen (генератор плиток), Net (ремоуты), Models (модели из Blender) |
| `src/server` | ServerScriptService | `Main.server` грузит все `Services/*`; `Lib/Analytics` общий модуль аналитики; `Lib/Locations` как выглядят локации |
| `src/client` | StarterPlayerScripts | `Main.client` грузит все `Controllers/*`; State, Ui (`Ui.screen` = экран под 1280×720) и Sfx это помощники |

## Сервер (`Services`)
- **Runs**: забег целиком. Решает, когда ставить портал и в какую локацию (`Config.Locations`). Строит плитки впереди, удаляет за туманом, проверяет смерть (бездна, туман),
  засчитывает прыжки (ремоут `Landed`), считает итог и шлёт `Result`.
  Комбо: `Runs.addAction(player, "Wall Run")`, сброс при стане: `Runs.resetCombo(player)`.
- **PlayerData**: DataStore (деньги, рекорды, настройки, покупки), атрибуты `TR_Money`, `TR_BestTime`, `TR_BestDist`, `TR_AutoRun`, leaderstats. Место опубликовано (placeId 109143355564907), сохраняет в DataStore и в Studio. Запасной путь: если PlaceId 0 (неопубликованная копия) и это Studio, сохраняет в локальный `tools/devsave.py` (порт 34884, файлы `tools/devsaves/`). Shop сохраняет сразу после покупки.
- **Lobby**: строит лобби (летающий остров со скалой снизу: углы школы, ада и парковки, киоск SHOP, табло, кадки, мост к порталу, облака; модели из TR_Models, если есть), `Lobby.teleport(player)`. Вход в портал зовёт `Lobby.onEnter` (Runs ставит туда старт, как кнопка BEGIN); упал с острова = обратно на точку появления.
- **Shop**: покупки за деньги (ремоут `Buy`), Revive за Robux (`ProcessReceipt`), `Shop.has/take/passive` для забега.
- **Leaderboard**: рекорды по времени в OrderedDataStore, глобальная и друзья, ремоут `Board`.
- **Metrics**: аналитика (воронка новичка, экономика Money).
- **DevHook**: только Studio, `ServerStorage.TR_Dev:Invoke(cmd, arg)` для тестов через MCP (`kind` = какая опасность в школе, `ghost` = призрак самого себя).
- **Party**: пати (ремоуты `Party`, `PartyInfo`), атрибуты `TR_Party`, `TR_PartyLeader`; BEGIN лидера = `Runs.beginGroup` (общий источник плиток `Source` в Runs).

## Клиент (`Controllers`)
- **Camera**: первое лицо в забеге, показывает кисти и ноги, угол обзора растёт со скоростью.
- **Movement**: автобег, определение приземления на плитку, автопилот для тестов.
- **Fog**: цунами (позиция по той же формуле, что на сервере: подножие волны = `Rules.fogP`), детали двигает `BulkMoveTo`. На отсчёте вступление: камера смотрит назад на волну и разворачивается вперёд (подмена камеры после всех эффектов, снимается до модуля камеры Roblox).
- **RaceBar**: полоска игроков справа сверху (аватарки на высоте `TR_Dist`, своё цунами, рекорд).
- **Abilities**: Double Jump, Dash (по `Humanoid.MoveDirection`), Speed Boost в забеге и подсказки клавиш (ремоут `Ability`). Перед дырой для рывка (атрибут `DashP`) надпись JUMP + DASH.
- **LeaderboardUi**: табло на стенде LEADERBOARD в лобби (вкладки GLOBAL / FRIENDS).
- **TouchControls**: кнопки телефона (◀ ▶ JUMP DASH BOOST), `State.touchMode`, `State.touchStrafe`.
- **SpeedFx**: линии скорости и размытие дали.
- **Audio**: ветер, портал, стан, монеты, клики (звуки через модуль `Sfx`, список в `Config.Sounds`).
- **Tutorial**: подсказки обучения (один раз каждая, список в `TR_Hints`, сервер помнит через `Setting "Hint"`).
- **ShopUi**: окно магазина (вкладки ABILITIES / UPGRADES / ITEMS, карточки) и вопрос «Revive?» после смерти (ремоут `Revive`).
- **Moves**: скольжение (C), удар (ЛКМ/E, разбивает стекло через `Scenery.punchShatter`, ветер от кулака `windFx`, попадание в момент `Pose.PUNCH_HIT`), рывок (R, ремоут `Ability "Surge"`).
- **Pose**: свои позы бега, прыжка, скольжения, удара (Transform суставов R15 после Animator), `Pose.phase` = фаза шага.
- **CameraFx**: качание, пружины просадки и кивка, тряска по `Fx.trauma`, крен при стрейфе, камера скольжения, частицы ветра. Толчки дают через модуль `Fx` (client/Fx). Сдвиг снимается перед камерой Roblox (иначе копится).
- **SurgeFx**: эффект рывка на экране и подсказки «PUNCH THE GLASS» / «SURGE».
- **PartyUi**: окно PARTY, приглашения, текст кнопки BEGIN в пати.
- **Ghosts**: копии друзей по пати на своей дорожке (позиция друга - его начало + твоё начало).
- **Hazards**: опасности (шкафчик, лампа, огонь, поезд, стена Smash, демон) по атрибутам плитки и времени `HazT0` (стену видно и без него), проверка «задел», откидывание, стан, надпись-предупреждение сверху экрана. Поезд двигается сам по кадрам (`trainStep`): скорость подстраивается под то, когда игрок добежит. `Hazards.target()` говорит, по чему сейчас попадёт удар, `Hazards.punch(e)` разбивает (Moves шлёт серверу номер опасности, сервер пишет трюк Smash / Demon Punch).
- **WallRun**: бег по стене у пропасти (прилипание, наклон камеры, прыжок от стены, поза рук и ног), сообщает серверу `WallRun`.
- **FarView**: дальний мир дальше построенной дорожки до портала (стены и потолок школы с торцом, лава и горы ада, дома и машины парковки, силуэты плиток), только у себя на клиенте.
- **Scenery**: свет и дымка локаций, осколки стекла портала, замедление, крупное название локации.
- **Hud**: время, метры, скорость, комбо, ранг, отсчёт, красные края при близком тумане.
- **LobbyUi**: кнопка BEGIN, деньги и рекорды, автобег, окно настроек (`TR_Set_*`), экран итогов.

## Координаты дорожки
Бежим в сторону -Z. `p` = сколько stud от начала дорожки (`TR_OriginZ - Z`), `x` = сдвиг вбок.
Верх плиток на `Config.Track.Y` (200). Туман: `Rules.fogP(t, delay)`; `TR_FogDelay` нужен для
возрождения (туман встаёт на время).

## Атрибуты игрока (сервер → клиент)
`TR_State` (lobby / countdown / run / revive), `TR_OriginX/Y/Z`, `TR_T0`, `TR_FogDelay`, `TR_Speed`, `TR_Jumps`,
`TR_Actions`, `TR_Mult`, `TR_Chain`, `TR_Loc` (School / Hell / Parking), `TR_StunUntil`,
`TR_ReviveUntil`, `TR_ReviveReason`, магазин `TR_S_<id>`.

## Локации (`Lib/Locations`)
Каждая плитка строится вместе с декором на отрезке до следующей плитки (стены, лава, асфальт, машины).
Декор лежит внутри плитки и удаляется вместе с ней. Новая локация: функция-строитель в `BUILDERS`
и настройки плиток в `Config.Locations`. Портал: у плитки `portal = true`, на ней `PortalGlass`
с атрибутом `P`; когда игрок пробегает `P`, сервер шлёт клиенту ремоут `Portal`.
Пропасть со стеной: у плитки перед ней `wallSide`/`wallX`, на Part атрибуты `WallSide`, `WallX`, `WallP0`, `WallP1`
(координаты дорожки), стена `RunWall` строится в стиле локации.
Опасность: у плитки `hazard` (Locker / Fire / Train), на Part атрибуты `HazKind`, `HazP`, `HazX`, `HazW`, `HazSide`,
`HazSafeP`. Runs ставит `HazT0`, когда игрок близко; клиент шлёт `Hit`, сервер делает `Runs.resetCombo` и `TR_StunUntil`.
Дыра для рывка: Runs (`dashGapFor`) передаёт генератору `opts.dashLen`, у плитки `dashGap = true`, на Part атрибуты
`DashGap`, `DashP` (край), `DashLen`; следующая плитка широкая и прямо напротив.
Парковка: каждая плитка = фура (`semiTruck`: крыша = плитка, кабина под передним краем), у обочины те же фуры в режиме lite.

## Модели из Blender (`Shared/Models`)
Модели строит код `tools/models/build_models.py` (Blender в фоне) в `tools/models/out/tr_models.glb`
(+ картинки `sheet_*.png`). В Studio: File › Import → этот glb → Import, потом в Edit запустить
`tools/models/install.luau` (Claude раздаёт его через порт 34882). Скрипт собирает шаблоны в
`ReplicatedStorage.TR_Models` (Rojo их не трогает, они живут в самом месте, место надо сохранить).
Import 3D разворачивает модели на 180° вокруг Y, install.luau это возвращает.
Правила шаблона: pivot = низ по центру, перед смотрит в -Z (поезд носом в +X), атрибут `Size`,
детали `Body_*` перекрашиваются. `Models.place(name, cf, parent, {size, scale, color})` вернёт nil,
если модели нет, и тогда `Lib/Locations` и `Hazards` строят старые блоки.
