# Blender: выгрузить анимируемые модели (с частями m.part(...)) в GLB для Roblox.
# Одна GLB на модель, внутри отдельный объект на каждую часть (тело, лапы, крылья...), все в общих
# координатах модели. Roblox при загрузке делает из каждого объекта свой MeshPart с тем же именем.
#   blender --background --python export_parts.py -- <outdir> <модуль> [имена...] [--pose]
# Пишет <outdir>/<имя>.glb, <outdir>/palette.png, <outdir>/parts.json (центры, опоры, анимация)
# и с --pose ещё <outdir>/<имя>_pose.png: лапы и крылья повёрнуты, чтобы проверить точки крепления.
import bpy, sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, voxel
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
pose = "--pose" in argv
argv = [a for a in argv if a != "--pose"]
out = argv[0]
mod = importlib.import_module(argv[1])
only = set(argv[2:])
os.makedirs(out, exist_ok=True)

built = {}
colors = []
for name, fn in mod.ALL.items():
    if only and name not in only:
        continue
    model = fn()
    if len(model.parts) < 2:
        continue
    parts, pivots = voxel.build_parts(model)
    allv = [v for (vs, _, _) in parts.values() for v in vs]
    if model.unit:
        H = model._height
        u = model.unit * getattr(model, "res", 1)
        k = H / u
    else:
        xs = [v[0] for v in allv]; zs = [v[2] for v in allv]
        k = 1 / max(max(xs) - min(xs), max(zs) - min(zs))
    built[name] = (model, parts, pivots, k)
    for (_, cols, _) in parts.values():
        for c in cols:
            if c not in colors:
                colors.append(c)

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
            px[o:o + 4] = [v / 255 for v in c] + [1.0]
img.pixels = px
img.filepath_raw = os.path.join(out, "palette.png")
img.file_format = "PNG"
img.save()

def uv_of(c):
    i = colors.index(c)
    gx, gy = i % N, i // N
    return ((gx + 0.5) / N, (gy + 0.5) / N)

# наши оси (y вверх, морда +z) -> Blender (z вверх)
def B(v, k):
    return Vector((v[0] * k, -v[2] * k, v[1] * k))

info = {}
for name, (model, parts, pivots, k) in built.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    entry = {}
    objs = {}
    for g, (verts, cols, tris) in parts.items():
        if not tris:
            continue
        me = bpy.data.meshes.new(g)
        me.from_pydata([B(v, k) for v in verts], [], tris)
        uv = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            for li in poly.loop_indices:
                uv.data[li].uv = uv_of(cols[me.loops[li].vertex_index])
        mat = bpy.data.materials.new(g + "_mat")
        me.materials.append(mat)
        ob = bpy.data.objects.new(g, me)
        scn.collection.objects.link(ob)
        objs[g] = (ob, verts, cols)
        lo = [min(v[i] for v in verts) * k for i in range(3)]
        hi = [max(v[i] for v in verts) * k for i in range(3)]
        spec = model.parts.get(g, {})
        entry[g] = {
            "center": [round((lo[i] + hi[i]) / 2, 5) for i in range(3)],
            "size": [round(hi[i] - lo[i], 5) for i in range(3)],
            "pivot": [round(pivots[g][i] * k, 5) for i in range(3)],
            "anim": spec.get("anim"),
            "phase": spec.get("phase", 0),
            "side": spec.get("side", 0),
            "amp": spec.get("amp"),
            "tris": len(tris),
        }
    path = os.path.join(out, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=False,
                              export_materials="PLACEHOLDER", export_yup=True)
    info[name] = entry
    print(name, "parts", len(entry), "tris", sum(e["tris"] for e in entry.values()))

    if pose:
        # повернуть части как в игре на пике шага / взмаха
        for g, (ob, verts, cols) in objs.items():
            e = entry[g]
            a = e["anim"]
            if not a:
                continue
            p = Vector((e["pivot"][0], -e["pivot"][2], e["pivot"][1]))
            sgn = 1 if e["phase"] < 0.25 else -1
            if a in ("leg", "arm"):
                R = Matrix.Rotation(math.radians(30 * sgn), 4, "X")
            elif a == "wing":
                R = Matrix.Rotation(math.radians(40 * (e["side"] or 1)), 4, "Y")
            elif a == "tail":
                R = Matrix.Rotation(math.radians(25), 4, "Z")
            else:
                R = Matrix.Rotation(math.radians(15), 4, "X")
            ob.matrix_world = Matrix.Translation(p) @ R @ Matrix.Translation(-p)
            col = ob.data.color_attributes.new("Col", "BYTE_COLOR", "POINT")
            for j, c in enumerate(cols):
                col.data[j].color = (c[0] / 255, c[1] / 255, c[2] / 255, 1)
        for g, (ob, verts, cols) in objs.items():
            if not ob.data.color_attributes:
                col = ob.data.color_attributes.new("Col", "BYTE_COLOR", "POINT")
                for j, c in enumerate(cols):
                    col.data[j].color = (c[0] / 255, c[1] / 255, c[2] / 255, 1)
        scn.render.engine = "BLENDER_WORKBENCH"
        sh = scn.display.shading
        sh.color_type = "VERTEX"; sh.light = "FLAT"
        sh.background_type = "VIEWPORT"; sh.background_color = (0.86, 0.88, 0.9)
        sh.show_cavity = True; sh.cavity_type = "BOTH"
        scn.view_settings.view_transform = "Standard"
        scn.render.resolution_x = scn.render.resolution_y = 520
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); scn.collection.objects.link(cam)
        cam.data.type = "ORTHO"
        allv = [B(v, k) for (_, vs, _) in objs.values() for v in vs]
        c = Vector((sum(v.x for v in allv) / len(allv), sum(v.y for v in allv) / len(allv), sum(v.z for v in allv) / len(allv)))
        ext = max(max(v[i] for v in allv) - min(v[i] for v in allv) for i in range(3))
        cam.data.ortho_scale = ext * 1.3
        scn.camera = cam
        d = Vector((math.sin(math.radians(60)), -math.cos(math.radians(60)), 0.5)).normalized() * 10
        cam.location = c + d
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        scn.render.filepath = os.path.join(out, name + "_pose.png")
        bpy.ops.render.render(write_still=True)

with open(os.path.join(out, "parts.json"), "w") as f:
    json.dump(info, f, indent=1)
print("colors", len(colors), "palette", size)
