# Blender: выгрузить модели из creatures.py в GLB для загрузки в Roblox.
# Цвета не в вершинах, а на общей картинке-палитре: каждая грань берёт UV в центре своего квадратика.
#   blender --background --python export_glb.py -- <outdir> <модуль> [имена...]
# Пишет <outdir>/<имя>.glb, <outdir>/palette.png и <outdir>/manifest.json
# Размер: самая длинная горизонтальная сторона = 1 (как у моделей ItemModels), низ на y=0.
import bpy, sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, voxel
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
out = argv[0]
mod = importlib.import_module(argv[1] if len(argv) > 1 else "creatures")
only = set(argv[2:])
os.makedirs(out, exist_ok=True)

built = {}
colors = []
for name, fn in mod.ALL.items():
    if only and name not in only:
        continue
    model = fn()
    verts, cols, tris, _ = voxel.build(model)
    if model.unit:
        # build() нормирует на высоту в кубиках: вернуть кубики и поделить на unit
        H = model._height
        u = model.unit * getattr(model, "res", 1)
        verts = [(x * H / u, y * H / u, z * H / u) for (x, y, z) in verts]
    built[name] = (verts, cols, tris, model.unit is not None)
    for c in cols:
        if c not in colors:
            colors.append(c)

# палитра: сетка N x N квадратиков по 8 px
N = math.ceil(math.sqrt(len(colors)))
CELL = 8
size = N * CELL
img = bpy.data.images.new("palette", size, size, alpha=False)
px = [0.0] * (size * size * 4)
for i, c in enumerate(colors):
    gx, gy = i % N, i // N
    for yy in range(gy * CELL, gy * CELL + CELL):
        for xx in range(gx * CELL, gx * CELL + CELL):
            o = (yy * size + xx) * 4
            # байтовая картинка Blender хранит sRGB как есть: без гамма-поправки
            px[o:o + 4] = [v / 255 for v in c] + [1.0]
img.pixels = px
img.filepath_raw = os.path.join(out, "palette.png")
img.file_format = "PNG"
img.save()

def uv_of(c):
    i = colors.index(c)
    gx, gy = i % N, i // N
    return ((gx + 0.5) / N, (gy + 0.5) / N)

manifest = {}
for name, (verts, cols, tris, fixed) in built.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    xs = [v[0] for v in verts]; zs = [v[2] for v in verts]
    k = 1.0 if fixed else 1 / max(max(xs) - min(xs), max(zs) - min(zs))
    me = bpy.data.meshes.new(name)
    # наши оси = Roblox/glTF (y вверх); Blender z вверх: (x, y, z) -> (x, -z, y), экспорт вернёт обратно
    me.from_pydata([Vector((v[0] * k, -v[2] * k, v[1] * k)) for v in verts], [], tris)
    uv = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            uv.data[li].uv = uv_of(cols[vi])
    mat = bpy.data.materials.new(name + "_mat")
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    path = os.path.join(out, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=False,
                              export_materials="PLACEHOLDER", export_yup=True)
    manifest[name] = {"tris": len(tris), "height": round(max(v[1] for v in verts) * k, 4)}
    print(name, "tris", len(tris), "height", manifest[name]["height"])

with open(os.path.join(out, "manifest.json"), "w") as f:
    json.dump({"palette_cells": N, "models": manifest}, f, indent=1)
print("colors", len(colors), "palette", size)
