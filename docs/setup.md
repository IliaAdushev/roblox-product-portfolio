# DNA Beakers (рабочее название)

Roblox-игра: охота за мензурками с ДНК, мутанты, PvP-кража. Вся документация: [docs/README.md](README.md) (концепт, план работ, устройство кода).

## Как это устроено

Код живёт в файлах в `src/`, а в Roblox Studio его заливает **Rojo**. Claude правит файлы, Rojo сразу синхронизирует их в открытый Studio. Копировать код руками больше не нужно.

| Папка | Куда попадает в Studio | Тип |
|---|---|---|
| `src/server/*.server.luau` | ServerScriptService | Script |
| `src/client/*.client.luau` | StarterPlayer › StarterPlayerScripts | LocalScript |
| `src/shared/*.luau` | ReplicatedStorage | ModuleScript |

## Запуск (каждый раз)

1. Открыть Roblox Studio и свой place.
2. В терминале в этой папке: `rojo serve`
3. В Studio: вкладка Plugins › Rojo › **Connect**.

Код хранится на GitHub: `git@github.com:IliaAdushev/roblox-product-portfolio.git`.

## Первая настройка (один раз)

1. Тулчейн уже установлен через Rokit (`rokit.toml`). На другом компьютере: `rokit install`.
2. Установить плагин Rojo в Studio: `rojo plugin install`.
3. В Studio удалить старые скрипты, вставленные вручную (они теперь в `src/`), иначе всё запустится дважды.
4. Game Settings › Avatar › **R15**; Game Settings › Security › **Enable Studio Access to API Services**.
5. Studio MCP: Assistant › ⋯ › Manage MCP Servers › **Enable Studio as MCP server**. Конфиг для Claude Code уже лежит в `.mcp.json`.

## Проверки

- Линтер: `selene src`
- Форматирование: `stylua src`

## Обновить ветки игр на GitHub

После коммита в локальной ветке: `tools/publish-games.sh push`. Скрипт обновляет главную страницу и ветки игр, сам убирает чужие картинки и личную почту, локальные ветки не меняет.
