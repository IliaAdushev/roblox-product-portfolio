# Blender: собрать все модели из creatures.py, записать <name>.bin и общий лист превью sheet.png
# blender --background --python build_sheet.py -- <outdir> [имена...]
import bpy, sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, voxel
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
out = argv[0]
creatures = importlib.import_module(argv[1] if len(argv) > 1 else "creatures")
names = argv[2:] or list(creatures.ALL)
os.makedirs(out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene
cols_n = 3 if len(names) <= 9 else 8
for i, name in enumerate(names):
    m = creatures.ALL[name]()
    verts, cols, tris, nvox = voxel.build(m)
    voxel.write_rmsc(os.path.join(out, name + ".bin"), verts, cols, tris)
    print(name, "voxels", nvox, "tris", len(tris))
    ext = max(max(v[i] for v in verts) - min(v[i] for v in verts) for i in range(3))
    verts = [(v[0] / ext, v[1] / ext, v[2] / ext) for v in verts]
    me = bpy.data.meshes.new(name)
    gx, gy = (i % cols_n) * 1.4, -(i // cols_n) * 1.4
    me.from_pydata([Vector((p[0] + gx, -p[2] + gy, p[1])) for p in verts], [], tris)
    a = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    for j, c in enumerate(cols): a.data[j].color = (c[0] / 255, c[1] / 255, c[2] / 255, 1)
    ob = bpy.data.objects.new(name, me); scn.collection.objects.link(ob)
scn.render.engine = "BLENDER_WORKBENCH"
scn.display.shading.color_type = "VERTEX"
scn.display.shading.light = "STUDIO"
scn.view_settings.view_transform = "Standard"
rows = math.ceil(len(names) / cols_n)
scn.render.resolution_x = 200 * cols_n if cols_n > 3 else 1200; scn.render.resolution_y = int((200 if cols_n > 3 else 400) * rows * 0.8)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); scn.collection.objects.link(cam)
cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.4 * cols_n + 0.4
cx = (cols_n - 1) * 0.7; cy = -(rows - 1) * 0.7
d = Vector((0.6, -1.6, 1.6)).normalized() * 30
cam.location = Vector((cx, cy, 0.4)) + d
cam.rotation_euler = (Vector((cx, cy, 0.4)) - cam.location).to_track_quat("-Z", "Y").to_euler()
scn.camera = cam
scn.render.filepath = os.path.join(out, "sheet.png")
bpy.ops.render.render(write_still=True)
