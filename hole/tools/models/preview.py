# Blender: крупное превью моделей по одной (3/4 спереди, светлый фон), чтобы сравнивать с примерами.
#   blender --background --python preview.py -- <outdir> <модуль> [имена...]
# Пишет <outdir>/<имя>.png и печатает кубики/треугольники. Склейка в лист: montage.py.
import bpy, sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, voxel
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
out = argv[0]
mod = importlib.import_module(argv[1])
names = argv[2:] or list(mod.ALL)
os.makedirs(out, exist_ok=True)
for name in names:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    m = mod.ALL[name]()
    verts, cols, tris, nvox = voxel.build(m)
    xs = [v[0] for v in verts]; ys = [v[1] for v in verts]; zs = [v[2] for v in verts]
    print(f"{name} cubes_h={m._height} voxels={nvox} tris={len(tris)} colors={len(set(cols))}")
    me = bpy.data.meshes.new(name)
    me.from_pydata([Vector((p[0], -p[2], p[1])) for p in verts], [], tris)
    a = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    for j, c in enumerate(cols):
        a.data[j].color = (c[0] / 255, c[1] / 255, c[2] / 255, 1)
    ob = bpy.data.objects.new(name, me); scn.collection.objects.link(ob)
    scn.render.engine = "BLENDER_WORKBENCH"
    sh = scn.display.shading
    sh.color_type = "VERTEX"; sh.light = "FLAT"
    sh.background_type = "VIEWPORT"; sh.background_color = (0.86, 0.88, 0.9)
    sh.show_cavity = True; sh.cavity_type = "WORLD"; sh.cavity_ridge_factor = 1.0; sh.cavity_valley_factor = 1.0
    sh.curvature_ridge_factor = 1.0; sh.curvature_valley_factor = 1.0; sh.cavity_type = "BOTH"
    sh.show_shadows = False
    sh.show_backface_culling = True  # как в Roblox: вывернутые грани не видны
    scn.view_settings.view_transform = "Standard"
    scn.render.resolution_x = scn.render.resolution_y = 520
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); scn.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    c = Vector(((max(xs) + min(xs)) / 2, -(max(zs) + min(zs)) / 2, (max(ys) + min(ys)) / 2))
    ext = max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    cam.data.ortho_scale = ext * 1.12
    scn.camera = cam
    for tag, ang, el in (("", 35, 0.45), ("_front", 0, 0.2)):
        d = Vector((math.sin(math.radians(ang)), -math.cos(math.radians(ang)), el)).normalized() * 10
        cam.location = c + d
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        scn.render.filepath = os.path.join(out, name + tag + ".png")
        bpy.ops.render.render(write_still=True)
