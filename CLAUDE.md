# DNA Beakers: правила для Claude

- Полный контекст игры, бэклог и приоритеты: `docs/game-context.md` (раздел 7: текущие задачи по порядку).
- Автор не программист, общается по-русски. Объяснять просто, после правки говорить "что изменилось" и "что подкрутить". Не использовать длинное тире (—) в текстах для автора.
- Код правим только в `src/`; Rojo синхронизирует его в Studio. Раскладка: `src/server` → ServerScriptService (Script, `.server.luau`), `src/client` → StarterPlayerScripts (LocalScript, `.client.luau`), `src/shared` → ReplicatedStorage (ModuleScript, `.luau`).
- Studio MCP (`roblox-studio` в `.mcp.json`) использовать, чтобы запускать Play, читать Output и смотреть дерево объектов. Скрипты через MCP не создавать: источник правды это файлы, иначе Rojo их перезатрёт.
- Существующие скрипты общаются через `_G.Money`, `_G.Combat`, `_G.GetZoneAt` и строят карту процедурно. Новые системы лучше делать ModuleScript'ами, старые переводить постепенно, не ломая работающее.
- Перед коммитом: `selene src` без ошибок.
- Пакеты (ProfileStore, ZonePlus) подключаются через `wally.toml`, только когда реально нужны.
