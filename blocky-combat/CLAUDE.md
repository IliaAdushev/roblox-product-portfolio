# Blocky Combat: правила для Claude

- ТЗ автора: `docs/spec.md`. Статусы: `docs/roadmap.md` (строго P0 -> P5, следующий приоритет только после подтверждения автора). Решения: `docs/decisions.md`. Устройство кода: `docs/architecture.md`. Исследование боя: `docs/research.md`.
- Автор не программист, общается по-русски. Объяснять просто, после правки говорить "что изменилось" и "что проверить". Не использовать длинное тире.
- Код только в `blocky-combat/src/`. Rojo (`blocky-combat/default.project.json`, порт 34873): `src/shared` -> ReplicatedStorage.Shared, `src/server` -> ServerScriptService.Server, `src/client` -> StarterPlayerScripts.Client, `src/character` -> StarterCharacterScripts.
- Только ModuleScript, без `_G`. `--!strict`. Все числа баланса в `src/shared/Config/*`.
- Бой server-authoritative: клиент шлёт намерения, сервер считает. Каждый ремоут валидировать (тип, значения, rate limit).
- Траектории оружия только через `Shared/Combat/SwingPath`: одна функция для хитбокса сервера, viewmodel и вида со стороны.
- Перед коммитом: `selene src` без ошибок. Типы: `rojo sourcemap default.project.json -o sourcemap.json`, затем `luau-lsp analyze --definitions=<globalTypes.d.luau> --sourcemap=sourcemap.json src`.
