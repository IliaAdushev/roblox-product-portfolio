# Путь моделей в Grimforge

Проверено в задаче 0.4 (2 декабря 2026). Три пути: Creator Store, Poly Haven, Blender. Всё делается из чата через Studio MCP, Blender MCP и терминал, без кликов в окнах.

## Главное про масштаб

- **Blender → GLB → Roblox: 1 единица (метр) Blender = 1 студ.** Колонну высотой 12 в Blender экспортировали в GLB без масштаба (scale 1), в Studio она пришла ровно 12.0000 студа. Ничего пересчитывать не надо, просто моделируй сразу в студах.
- Аватар R15 по умолчанию примерно 5.2 студа ростом (проверено рядом с колонной). Это ориентир для размеров.
- FBX не проверяли. По документации Roblox он часто приходит в 1 см = 1 студ (в 28 раз больше), поэтому пользуемся GLB.

## 1. Модель из Creator Store

1. Поиск: Studio MCP `search_asset`, `scope: creator_store`, `assetType: Model`, `priceFilter: free`.
2. Вставка: `insert_asset` с `parentPath`. Сначала в `ServerStorage` или в тестовую папку, не в игру.
3. **Сразу, до Play**, удалить все скрипты на любой глубине (правило 8):
   ```lua
   for _, d in ipairs(model:GetDescendants()) do
       if d:IsA("LuaSourceContainer") then d:Destroy() end -- Script, LocalScript, ModuleScript
   end
   ```
   Потом пересчитать: должно быть 0.
4. Все части `Anchored = true`. Поставить низом на пол по габаритам (`GetBoundingBox`).
5. Треугольники: у `UnionOperation` и `MeshPart` есть свойство `TriangleCount` (читается из MCP через `d["TriangleCount"]` в `pcall`, у MeshPart в этой версии Studio не читается). У простых Part (куб, цилиндр) счёта нет, это несколько десятков треугольников.
6. Модели из магазина могут прийти как пакет (`PackageLink`). Тогда правки живут только в этой копии.

## 2. Текстура из Poly Haven

1. В Blender (MCP `search_assets` + `import_asset`) взять текстуру в **1k**. Карты: Diffuse (цвет), nor_gl (нормаль, формат OpenGL, Roblox нужен именно он), Rough (шероховатость). Displacement Roblox не нужен.
2. Сохранить карты в `grimforge/assets/textures/<имя>/` через `execute_blender_code` (`image.copy()`, `save()`). Важно: Poly Haven отдаёт JPG, Blender сохраняет те же байты, поэтому файлам ставим `.jpg`.
3. Проверить размер каждой: `sips -g pixelWidth -g pixelHeight файл`. Не больше 1024.
4. Загрузить каждую как **Image** через Open Cloud (раздел 4 ниже).
5. На обычный Part (стену, пол) текстуру ставим через **MaterialVariant** в `MaterialService`: `BaseMaterial`, `ColorMap`, `NormalMap`, `RoughnessMap` = `rbxassetid://<id>`, `StudsPerTile` = на сколько студов один повтор. У Part: `Material` = тот же BaseMaterial, `MaterialVariant` = имя варианта. `SurfaceAppearance` на Part не работает, только на MeshPart.
6. Только что загруженная картинка в Studio иногда видна не сразу (первый скриншот был белым, через ~20 секунд текстура появилась). `ContentProvider:PreloadAsync` из MCP пишет Failure даже для рабочих id, ему не верить; проверка, что картинка доступна: `AssetService:CreateEditableImageAsync(Content.fromUri(id))` вернул 1024x1024.

## 3. Модель из Blender

1. Строить скриптом (`execute_blender_code`) в отдельной коллекции с префиксом `GF_`, чужое в сцене не трогать.
2. **Точка опоры (origin) внизу по центру**, низ модели на Z = 0. Размер сразу в студах (1 единица = 1 студ).
3. Посчитать треугольники: `mesh.calc_loop_triangles(); len(mesh.loop_triangles)`. Лимит игры 20 000.
4. Экспорт GLB (объект на время экспорта поставить в 0,0,0):
   ```python
   bpy.ops.export_scene.gltf(filepath=".../grimforge/assets/models/<Имя>.glb", export_format='GLB',
       use_selection=True, export_apply=True, export_yup=True,
       export_cameras=False, export_lights=False, export_animations=False)
   ```
5. Загрузить как **Model** через Open Cloud (раздел 4).
6. Вставить `insert_asset`. Что чинить после вставки (так было с колонной):
   - **цвет теряется** (приходит серый 0.64). Взять Base Color из Blender (он линейный) и перевести в sRGB: `c <= 0.0031308 ? 12.92c : 1.055*c^(1/2.4) - 0.055`, поставить в `MeshPart.Color`;
   - **части не закреплены**: `Anchored = true`;
   - **поворот случайный** вокруг вертикали и место случайное: поставить `CFrame` самому;
   - модель приходит как пакет (`PackageLink`) с вложенной моделью `<Имя>_Node`.
7. Высоту мерить по углам частей в мировых координатах (а не `GetBoundingBox`).

## 4. Загрузка через Open Cloud

- Ключ лежит только в `~/.grimforge_opencloud_key` (положил Илья). Ключ не печатать, не копировать в проект и в отчёты.
- Скрипт загрузки (временный, в папке scratchpad dev-чата) читает ключ из файла и шлёт заголовок `x-api-key`. Хост `apis.roblox.com`.
- Проверка ключа: `POST /api-keys/v1/introspect` с телом `{"apiKey": ...}`. У ключа Grimforge: права asset read/write, `authorizedUserId` 2629995350 (тот же аккаунт, что вошёл в Studio).
- Загрузка: `POST /assets/v1/assets`, multipart: поле `request` = `{"assetType":"Image" или "Model","displayName":...,"description":...,"creationContext":{"creator":{"userId":"2629995350"}}}`, поле `fileContent` = файл (`image/jpeg`, `image/png`, `model/gltf-binary`).
- Ответ это операция. Опрашивать `GET /assets/v1/operations/<id>` раз в 3 секунды до `done: true`, потом читать `assetId` и `moderationResult.moderationState` (`Approved` можно ставить).
- Загруженное удалить через API нельзя, только в Creator Dashboard. Повторно одно и то же не грузить.
- Из песочницы чата сеть закрыта: команде нужно разрешить хост `apis.roblox.com`.

## 5. Модель в игре

- Готовую модель класть в `ReplicatedStorage/Models/<Lobby|Enemies|Effects>`, имя уникальное (правило 5).
- PrimaryPart внизу по центру: невидимая часть `Root` (0.2 студа, `Transparency 1`, `CanCollide/CanQuery/CanTouch false`, `Anchored`) центром в точке низ-центр модели, `model.PrimaryPart = Root`, `model.WorldPivot = Root.CFrame`.
- Код находит модель по имени: `ReplicatedStorage.Models:FindFirstChild("<Имя>", true)`, клонирует и ставит `copy:PivotTo(CFrame.new(x, floorY, z))`. Так низ модели сразу на полу.

## Что получилось в 0.4 (id для справки)

| Что | id | Примечание |
| --- | --- | --- |
| Факел Creator Store «Flickering Torch» (cornholio234) | 394461696 | был 1 Script, удалён |
| Dark Rock, цвет 1k | 122970336622557 | Image, Approved |
| Dark Rock, нормаль 1k | 97339976127461 | Image, Approved |
| Dark Rock, шероховатость 1k | 115859659077564 | Image, Approved |
| Колонна из Blender (GLB) | 103045514053657 | Model, Approved, 264 треугольника, импорт создал меш 119493720711049 |
