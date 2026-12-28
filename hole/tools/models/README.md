# Модели из Blender (воксельный стиль)

- `voxel.py` - конструктор: формы (шар, капсула, конус, коробка) нарезаются на кубики, краска (`mode="paint"`) перекрашивает только существующие кубики (глаза, пятна, розовое в ушах).
- Два размера кубиков: `Model(res=..., coarse=2)`. `res` задаёт мелкие кубики (детали), крупные формы строятся кубиками в `coarse` раз крупнее (по умолчанию 2 при res >= 2). Что считать тонким, конструктор решает сам по толщине формы.
- `m.decal(...)` и `big_eyes()` / `smile()` из `creatures.py` рисуют морду пиксель-артом по мелким кубикам.
- `relief` - доля поверхности с выступающими пластинками, `jitter` - разброс оттенка.
- `preview.py` - превью по одной модели (3/4 и спереди), `montage.py` - лист с подписями (можно добавить картинки-примеры):

```
/Applications/Blender.app/Contents/MacOS/Blender --background --python preview.py -- <out> city_life ant bee
<venv>/bin/python montage.py <out> 4 пример1.png
```

- `creatures.py` - звери: кот (4 окраса), собака, кролик, лягушка, курица, белка. Новый зверь = новая функция + строка в `ALL`.
- `build_sheet.py` - собирает все модели в `<out>/<имя>.bin` и лист превью `<out>/sheet.png`:

```
/Applications/Blender.app/Contents/MacOS/Blender --background --python hole/tools/models/build_sheet.py -- <out>
```

Формат `.bin` (RMSC): вершины (Roblox-оси, высота 1, морда в +Z), цвет каждой вершины, треугольники.
В Studio собирается через AssetService:CreateEditableMesh + CreateMeshPartAsync (цвет MeshPart = белый, иначе цвета темнеют).
Такой меш живёт только до закрытия Studio: для игры его нужно загрузить в Roblox (Save to Roblox или Open Cloud ключ).
