# Общие ассеты (текстуры и модели)

Решение автора 29.10.2026: текстуры и модели делаем так, чтобы их можно было взять в другие режимы.

## Где лежит

- Код: `src/shared/Assets.luau`. Файл самодостаточный, его можно скопировать в `ReplicatedStorage` любого режима.
  - `Assets.applyTerrain()` (сервер, один раз при старте): включает наши текстуры земли и камня на рельефе.
  - `Assets.pine(parent, pos, scale, rng, snowy)`: ель (ствол + 4 яруса хвои, снег на ярусах зимой).
- Картинки-исходники: `offroad/assets/textures/` (`*_tile.png` бесшовные, их и загружали в Roblox).
- Сделаны в ForgeGUI, опубликованы на аккаунт автора (@MR_REDFOX142), поэтому работают в любой его игре.

## Список

| Что | Roblox id | Файл | Повтор, стад |
|---|---|---|---|
| Камень (скала, лишайник) | 80532000292574 | `rock_a_tile.png` | 16 |
| Земля (утоптанная, камешки) | 139185930071603 | `ground_a_tile.png` | 12 |
| Ель | модели нет: 3D в Forge закрыто на текущем тарифе, пока ель из деталей (`Assets.pine`) | | |

## Как подключить в другом режиме

1. Скопировать `src/shared/Assets.luau` в shared-папку режима и папку `src/materials` (материалы-файлы), в `*.project.json` режима добавить `"MaterialService": { "$className": "MaterialService", "SharedMaterials": { "$path": "src/materials" } }`. Материалы создаёт только Rojo/Studio: скрипт игры их создать не может.
2. В серверном скрипте: `require(ReplicatedStorage.Shared.Assets).applyTerrain()`.
3. Деревья: `Assets.pine(workspace, позиция, 1, Random.new())`.

## Как сделать новую текстуру

1. ForgeGUI: картинка "seamless tileable top-down texture ...", тип `mixed`.
2. Обрезать рамку и сделать бесшовной: `python3 tools/seamless_texture.py вход.png выход_tile.png` (нужны pillow и numpy).
3. Загрузить в Forge и опубликовать как Image на аккаунт автора, id вписать в `Assets.terrain`.
