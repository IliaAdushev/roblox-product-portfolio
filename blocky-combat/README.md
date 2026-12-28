# Blocky Combat (рабочее название)

Симулятор боя на холодном оружии от первого лица в стиле Mordhau и For Honor. Мир blocky, оружие реалистичное.
Отдельный проект в этом репозитории, отдельный place в Studio. С кодом DNA Beakers не смешивается.

Документация: [docs/README.md](docs/README.md).

## Первый запуск (один раз)

1. Открыть в Roblox Studio файл `blocky-combat/BlockyCombat.rbxl` (File › Open from File). Если файла нет, собрать его:
   `rojo build blocky-combat/default.project.json -o blocky-combat/BlockyCombat.rbxl`
2. File › Save to Roblox As..., назвать "Blocky Combat". Дальше работать с этим облачным place.

## Каждый раз

1. Открыть place "Blocky Combat" в Studio.
2. В терминале в папке `blocky-combat`: `rojo serve` (порт 34873, чтобы не мешать DNA Beakers на 34872).
3. В Studio: Plugins › Rojo › в поле порта 34873 › **Connect**.
4. Play.

## Тест двумя игроками

Test › Clients and Servers: выбрать **Local Server** и **2 Players**, нажать Start. Откроются окна сервера и двух клиентов.

## Проверки

- `selene src` в папке `blocky-combat` (первый раз может понадобиться скопировать `roblox.yml` из корня Roblox).
