# Устройство кода

## Папки

```
feudal/
  default.project.json     Rojo, порт 34874 (+ свет Future, CharacterAutoLoads=false)
  tools/devsync.py         dev-синк без плагина Rojo (порт 34875)
  tools/pull.luau          загрузчик для Studio
  src/shared/   -> ReplicatedStorage.Shared
    Config/Weapons.luau      оружие: цифры Mordhau (урон по броне, тайминги, drain...)
    Config/Combat.luau       общие числа боя (окна парирования, стамина, пинок...)
    Config/Armor.luau        тиры брони, цена, замедление
    Config/Mercenaries.luau  готовые наёмники, бюджет 16 очков, проверка сборки
    Config/Movement.luau     скорости
    Config/Controls.luau     клавиши, чувствительность
    Config/Sounds.luau       звуки
    Combat/Swing.luau        ГЕОМЕТРИЯ УДАРОВ: стойка, замах, release, укол, парирование, трассеры
    Combat/State.luau        атрибуты состояния бойца (их читают клиенты), зоны тела
    Net.luau                 RemoteEvent'ы
    WeaponModels.luau        модели оружия из деталей (или из ReplicatedStorage.Assets.Weapons)
    ArmorModels.luau         броня из деталей
    Util/Signal.luau
  src/server/   -> ServerScriptService.Server
    Main.server.luau         порядок запуска
    Combat/Combatant.luau    боец (игрок или бот): всё состояние боя, публикация атрибутов
    Combat/CombatService.luau фазы, трассеры, парирование, чамбер, клэш, урон, пинок, сеть
    Combat/Ragdoll.luau      тело после смерти, отрубание головы
    Game/Characters.luau     спавн игроков, аватар, броня, сборка, респаун
    Game/Pickups.luau        выпавшее оружие (E: подобрать)
    Game/Feed.luau           килфид, убийства/смерти
    World/Map.luau           тренировочный лагерь: земля, частокол, дома, ели, арена, стена
    World/Lighting.luau      свет и атмосфера
    TestZone/Dummies.luau    манекены и боты, оружейная стойка
    TestZone/BotBrain.luau   поведение ботов (Static, Parry, Attacker, Chamber, Walker, Duelist)
    Dev/DevHook.luau         Studio: ServerStorage.F_DevHook для автотестов
  src/client/   -> StarterPlayerScripts.Client
    Main.client.luau
    Controllers/CameraController.luau  своя камера, turn cap, вид от 3-го лица (V)
    Controllers/InputController.luau   ввод: удар 240, укол, парирование, финт, пинок, бег
    Controllers/LocalState.luau        предсказание своих действий
    Controllers/RigAnimator.luau       оружие + IK рук и ноги для всех бойцов
    Controllers/Fx.luau                звуки, кровь, искры, цифры урона, тряска
    Controllers/Hud.luau               полоса стамины/здоровья, килфид, цель, подсказки, Tab
    Controllers/Menu.luau              снаряжение (B)
```

## Как идёт удар

1. Клиент: ЛКМ. `InputController` берёт движение мыши за последние 0.14 с и переводит в угол (0 сверху, 90 справа, -90 слева, до ±120 снизу). Шлёт `Intent("Attack", kind, angle, seq, время)`, сразу рисует предсказанный замах (`LocalState`).
2. Сервер: `CombatService.attack` проверяет фазу (стойка, рипост, морф, комбо), ставит фазу `Windup` с временем клиента (не раньше 150 мс назад). Состояние уходит атрибутами `FPhase/FKind/FAngle/FT0/FDur/FSeq` на модель.
3. Сервер, каждый кадр: `Windup` -> `Release`. В release берётся поза `Swing.release(...)` в пространстве взгляда (`Swing.aimFrame` по yaw/pitch из `Aim`, с ограничением turn cap), из неё 6 точек трассеров вдоль клинка.
4. Проверки по порядку: клэш (клинки двух атакующих близко), парирование/чамбер (точка клинка в зоне перед защитником, который смотрит на удар), попадание по телу (лучи), удар в стену.
5. Урон: таблица оружия [зона][тир брони]. Флинч, стамина, килл, кровь (`Fx` на клиенты).
6. Конец release: комбо (если нажали), иначе recovery (короче после попадания). Промах стоит стамины.

## Клиенты рисуют

`RigAnimator` для каждой модели с тегом `Combatant` создаёт локальное оружие и IKControl для кистей (и ноги для пинка). Каждый кадр: читает состояние, считает позу той же `Swing`, ставит оружие `PivotTo`. Переходы между фазами (финт, отскок, recovery) плавные, от запомненной позы.

## Как добавить

- **Оружие:** блок в `Config/Weapons.luau` + функция в `WeaponModels.luau` (или модель в `ReplicatedStorage.Assets.Weapons.<id>` с частью `Handle`).
- **Наёмника:** запись в `Config/Mercenaries.luau`.
- **Бота/манекен:** запись в `Dummies.layout()`, режим из `BotBrain`.
- **Режим игры:** новый модуль в `src/server/Game/`, слушает `CombatService.Died`, управляет `Characters.spawn`, командами (`Characters.Team`).
- **Перк:** пока нет системы; место для неё: `Config/Perks.luau` + применение в `Combatant.new` и `CombatService` (стамина за удар, прыжок и т.п.).
