# Превью со сглаженными углами (smooth.py): blender --background --python preview_smooth.py -- <out> <модуль> [имена...]
import bpy, sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, voxel, smooth
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
out, mod = argv[0], importlib.import_module(argv[1])
names = argv[2:] or list(mod.ALL)
bev = float(os.environ.get("BEVEL", smooth.BEVEL))
os.makedirs(out, exist_ok=True)
for name in names:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    m = mod.ALL[name]()
    grid = voxel._jitter(m, voxel._relief(m, voxel.voxelize(m)))
    bm, colors, H = smooth.build_bmesh(grid, m.palette, bevel=bev, smooth=int(os.environ.get("SMOOTH", 0)), flat=float(os.environ.get("FLAT", 0.09)))
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for c in colors:
        mat = bpy.data.materials.new("c"); mat.diffuse_color = (*(pow(v / 255, 2.2) for v in c), 1); me.materials.append(mat)
    print(name, "tris", len(me.polygons))
    ob = bpy.data.objects.new(name, me); scn.collection.objects.link(ob)
    if os.environ.get("MAXTRIS"):
        print(name, "decimated", smooth.decimate(ob, int(os.environ["MAXTRIS"])))
        me = ob.data
    scn.render.engine = "BLENDER_WORKBENCH"
    sh = scn.display.shading
    sh.color_type = "MATERIAL"; sh.light = "STUDIO"
    sh.background_type = "VIEWPORT"; sh.background_color = (0.86, 0.88, 0.9)
    scn.view_settings.view_transform = "Standard"
    scn.render.resolution_x = scn.render.resolution_y = 520
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); scn.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    xs = [v.co.x for v in me.vertices]; ys = [v.co.y for v in me.vertices]; zs = [v.co.z for v in me.vertices]
    c = Vector(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, (max(zs) + min(zs)) / 2))
    cam.data.ortho_scale = max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)) * 1.12
    scn.camera = cam
    d = Vector((math.sin(math.radians(35)), -math.cos(math.radians(35)), 0.45)).normalized() * 10
    cam.location = c + d
    cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
    scn.render.filepath = os.path.join(out, name + os.environ.get("TAG", "") + ".png")
    bpy.ops.render.render(write_still=True)
