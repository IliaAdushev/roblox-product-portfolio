# Как устроен код

```
blocky-combat/src/
  shared/  -> ReplicatedStorage.Shared
    Config/Weapons     все статы оружия (словами: Medium, Large...)
    Config/Combat      тайминги, шкалы стамины, окна, sweep, управление мышью
    Config/Movement    скорости
    Config/Resources   HP, стамина, мана
    Config/TestZone    манекены
    Config/Classes     классы
    Config/Rounds      раунды, режимы, карты, команды
    Config/Economy     награды и цены
    Config/Settings    границы настроек
    Config/Gear        дальнее и сап
    Config/Spells      заклинания и способность легендарки
    Combat/Types       направления, состояния, DamageInfo (с типом урона физ./маг.)
    Combat/Attr        имена атрибутов на персонаже
    Combat/WeaponStats слова -> числа
    Combat/SwingPath   траектории оружия (одна на сервер и клиент), стиль по виду оружия из Config/SwingStyles
    Net                ремоуты
    WeaponModels       модель из Assets/Weapons или заглушка
    Items              каталог Арсенала: оружие + снаряжение, шансы сундуков
  server/  -> ServerScriptService.Server
    Main               запуск
    Combat/CombatService  состояния бойцов, удары, блок, парирование, урон, регенерация
    Combat/HitDetection   sweep клинка лучами: мир (отскок) или хитбокс (попадание)
    Combat/Hitboxes       невидимые хитбоксы голова / тело / ноги
    Combat/PlayerCombat   игроки + проверка ремоутов, набор игрока
    Combat/Gear           слоты 2 и 3, лук, арбалет, ножи, аптечка, щиты, оберег, заклинания
    Combat/Projectiles    полёт снарядов на сервере
    Combat/MoveGuard      защита от спидхака (возврат назад при слишком быстром движении)
    Combat/LagCompensation компенсация пинга: история позиций бойцов, откат целей при ударе
    Combat/Ragdoll тело после смерти обмякает (шарниры вместо суставов)
    World/Graphics        свет, дымка, эффекты, поле травы (числа в Config/Graphics)
    Game/Lobby            меню, выбор класса, появление и респаун
    Game/RoundService     раунды: TDM и FFA, счёт, награда, голосование
    Data/PlayerData       сохранения DataStore (валюта, настройки, оружие, набор, чеки Robux)
    Game/Shop             Арсенал: покупки, сундуки, набор Custom, ProcessReceipt
    Maps/MapService       загрузка карты раунда
    Maps/Playground, Maps/Beach  карты
    TestZone/Arena        тест зона (x = 600)
    TestZone/Dummies      манекены
    Util/RateLimiter
    Dev/DevHook         тестовый вход для автопроверок (только Studio)
  client/  -> StarterPlayerScripts.Client
    Main
    Controllers/CombatInput      мышь, клавиши, предсказание замаха, бег
    Controllers/ViewModel        оружие и руки от первого лица
    Controllers/CharacterVisuals оружие и руки у других (IKControl), красные глаза, таблички манекенов
    Controllers/PoseAnimator     состояние -> поза оружия с плавными переходами
    Controllers/Hud, Fx, Sounds (звуки из Config/Sounds), MobileControls (кнопки для телефона, вызывают CombatInput.press), Spectate (камера за убийцей и карточка после смерти), UiStyle (общий шрифт и цвета интерфейса), Readiness (боевая стойка или марш), BodySounds (шаги по материалу и дыхание)
    Controllers/Menu             выбор класса, камера над картой
    Controllers/RoundHud         счёт, таймер, лента убийств, панель смерти, результаты, голосование
    Controllers/Settings         настройки (панель и применение)
    Controllers/GearPose         позы снаряжения в руках
    Controllers/Arsenal          Арсенал и барабан сундука
    Controllers/AutoScale        масштаб интерфейса под экран
  character/ -> StarterCharacterScripts (пустой Health отключает стандартную регенерацию)
```

## Поток удара
1. Клиент: ЛКМ -> `CombatIntent("Attack", dir)`, сразу начинает анимацию замаха.
2. Сервер (`CombatService.attack`): проверяет состояние и стамину, ставит Windup, пишет атрибуты на персонажа.
3. Каждый Heartbeat в Release сервер считает позу клинка через `SwingPath`, кидает лучи от прошлых точек клинка к новым. Первое, во что попал луч: стена (отскок) или хитбокс (блок / парирование / урон).
4. Все клиенты читают атрибуты каждый кадр и рисуют оружие по той же `SwingPath`. Эффекты приходят через `CombatFx`.

## Манекены
Вызывают те же `CombatService.attack / blockStart / blockDir`, что и ремоуты игроков.
