# Feudal (рабочее название): правила для Claude

Режим на Roblox по мотивам Mordhau. Отдельный Rojo-проект в папке `feudal/`.

- Документы: `docs/research.md` (как устроен Mordhau, цифры), `docs/concept.md` (что делаем и решения), `docs/architecture.md` (устройство кода), `docs/roadmap.md` (задачи, делать сверху вниз), `docs/testing.md` (тестовая зона и чеклист).
- Автор не программист, общается по-русски. Объяснять просто, после правки говорить "что изменилось" и "что проверить/подкрутить". Не использовать длинное тире.
- Код только в `feudal/src/`. Rojo (`feudal/default.project.json`, порт 34874): `src/shared` -> ReplicatedStorage.Shared, `src/server` -> ServerScriptService.Server, `src/client` -> StarterPlayerScripts.Client.
- Без Rojo-плагина: `python3 tools/devsync.py` (порт 34875, вне песочницы) и в Studio через MCP `execute_luau` (Edit): `return loadstring(game.ServerStorage.F_PullSource.Value)()`. Исходник загрузчика: `tools/pull.luau`. Файлы остаются источником правды.
- Только ModuleScript, без `_G`. `--!strict`. Все числа баланса в `src/shared/Config/*` (оружие с цифрами из Mordhau Wiki в `Weapons.luau`).
- Бой server-authoritative: клиент шлёт намерения (Intent) и взгляд (Aim), сервер считает. Каждый ремоут валидировать.
- Траектории оружия только через `Shared/Combat/Swing`: одна функция для трассеров сервера и картинки на клиентах.
- Автотесты боя: Studio-only `ServerStorage.F_DevHook` (state, log, attack, parry, feint, kick, place, brain, heal, stamina, weapon, reset). На игроке атрибуты `F_DevLook` (Vector2 yaw/pitch), `F_DevCam` (CFrame), на модели `F_DevFreeze` (секунды фазы) для скриншотов.
- Модели (ForgeGUI) делать только когда автор попросит повысить качество. Сейчас оружие и броня собраны из деталей (`WeaponModels`, `ArmorModels`), замена через `ReplicatedStorage.Assets.Weapons`.
- Перед коммитом: `selene src` без ошибок (нужен `roblox.yml`, копия из корня репо). Типы: `rojo sourcemap default.project.json -o sourcemap.json`, затем `luau-lsp analyze`.
