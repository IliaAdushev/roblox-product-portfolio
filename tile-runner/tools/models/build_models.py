"""Tile Runner props, built in Blender from code.

    blender --background --python tools/models/build_models.py -- --out tools/models/out

Writes out/tr_models.glb (every model in one file, for Studio's Import 3D),
out/manifest.json (target size of each model) and out/sheet_<name>.png renders.

Rules (the Studio side, tools/models/install.lua, relies on them):
  * units are studs, model origin = bottom centre
  * Blender: X = width, Y = front (the side facing the player / the road), Z = up
  * one mesh per colour; mesh name = <Model>__<Label>_<RRGGBB>_<RobloxMaterial>
    so Studio can restore colour and material from the name
  * the "Body" label is the one the game recolours (lockers, cars, containers)
"""
from __future__ import annotations

import argparse
import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector


def cli():
    a = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--out", required=True)
    p.add_argument("--only", default="")
    p.add_argument("--no-render", action="store_true")
    return p.parse_args(a)


# ------------------------------------------------------------------ helpers

MATS: dict[str, bpy.types.Material] = {}


def mat(label: str, hexrgb: str, rbx: str = "SmoothPlastic") -> str:
    name = f"{label}_{hexrgb}_{rbx}"
    if name not in MATS:
        m = bpy.data.materials.new(name)
        r, g, b = (int(hexrgb[i : i + 2], 16) / 255 for i in (0, 2, 4))
        lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in (r, g, b)]
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*lin, 1)
        bsdf.inputs["Roughness"].default_value = 0.5
        if rbx == "Neon":
            bsdf.inputs["Emission Color"].default_value = (*lin, 1)
            bsdf.inputs["Emission Strength"].default_value = 3.0
        if rbx == "Metal":
            bsdf.inputs["Metallic"].default_value = 0.6
        m.diffuse_color = (*lin, 1)
        MATS[name] = m
    return name


CURRENT: list[bpy.types.Object] = []


def _finish(obj, m: str, bevel: float = 0.0, segs: int = 1):
    obj.data.materials.append(MATS[m])
    if bevel > 0:
        mod = obj.modifiers.new("b", "BEVEL")
        mod.width = bevel
        mod.segments = segs
        mod.limit_method = "ANGLE"
    CURRENT.append(obj)
    return obj


def box(m, size, loc, bevel=0.0, rot=(0, 0, 0), segs=1, taper=None):
    """size/loc in studs; loc = centre. taper=(sx, sy) scales the top face."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if taper:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        for v in bm.verts:
            if v.co.z > 0:
                v.co.x *= taper[0]
                v.co.y *= taper[1]
        bm.to_mesh(o.data)
        bm.free()
    return _finish(o, m, bevel, segs)


def cyl(m, r, depth, loc, axis="Z", verts=16, bevel=0.0, r2=None):
    rot = {"Z": (0, 0, 0), "X": (0, math.pi / 2, 0), "Y": (math.pi / 2, 0, 0)}[axis]
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(
            vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot
        )
    o = bpy.context.active_object
    return _finish(o, m, bevel)


def jitter(obj, amount, seed, keep_bottom=True):
    rnd = random.Random(seed)
    for v in obj.data.vertices:
        if keep_bottom and v.co.z <= 0.01:
            continue
        v.co += Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.5, 0.5))) * amount


def collect(model: str, target: list[float]):
    """join CURRENT by material, parent under an empty named after the model"""
    global CURRENT
    for o in CURRENT:
        for mod in list(o.modifiers):
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=mod.name)
    by_mat: dict[str, list] = {}
    for o in CURRENT:
        by_mat.setdefault(o.data.materials[0].name, []).append(o)
    root = bpy.data.objects.new(model, None)
    bpy.context.scene.collection.objects.link(root)
    for mname, objs in by_mat.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        j = bpy.context.active_object
        j.name = f"{model}__{mname}"
        j.data.name = j.name
        # weld, flat-shade, triangulate-safe normals
        bm = bmesh.new()
        bm.from_mesh(j.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(j.data)
        bm.free()
        for poly in j.data.polygons:
            poly.use_smooth = False
        j.parent = root
    CURRENT = []
    MANIFEST[model] = {"size": target}
    return root


MANIFEST: dict[str, dict] = {}

# palette
DARK = lambda: mat("Dark", "16181E")  # noqa: E731
CHROME = lambda: mat("Chrome", "C8CACF", "Metal")  # noqa: E731
RUBBER = lambda: mat("Tire", "141416")  # noqa: E731


# ------------------------------------------------------------------ models


def locker_bank():
    """4 school lockers in a row, 12 x 1.4 x 9, doors face +Y"""
    body = mat("Body", "3458A0", "Metal")
    frame = mat("Frame", "1E2846", "Metal")
    box(frame, (12, 1.4, 9), (0, 0, 4.5), bevel=0.04)
    for k in range(4):
        x = -4.5 + 3 * k
        box(body, (2.78, 0.12, 8.5), (x, 0.72, 4.5), bevel=0.05)
        for z in (7.7, 8.0, 8.3, 0.7, 1.0):
            box(DARK(), (1.7, 0.05, 0.12), (x, 0.79, z))
        box(CHROME(), (0.16, 0.2, 1.1), (x + 1.0, 0.86, 4.6), bevel=0.04)
        cyl(CHROME(), 0.16, 0.12, (x + 1.0, 0.82, 5.5), axis="Y", verts=10)
        box(mat("Plate", "D9D2B8"), (0.7, 0.05, 0.32), (x, 0.79, 6.9))
    box(DARK(), (12, 1.5, 0.25), (0, 0.05, 0.125))
    collect("LockerBank", [12, 9, 1.4])


def class_door():
    """classroom door in a frame, 7.6 x 0.8 x 13, faces +Y"""
    wood = mat("Wood", "7A4E2C", "Wood")
    frame = mat("Frame", "3C3E44", "Metal")
    box(frame, (0.6, 0.8, 12.6), (-3.5, 0, 6.3), bevel=0.05)
    box(frame, (0.6, 0.8, 12.6), (3.5, 0, 6.3), bevel=0.05)
    box(frame, (7.6, 0.8, 0.6), (0, 0, 12.6), bevel=0.05)
    box(wood, (6.4, 0.3, 12.0), (0, 0.1, 6.0), bevel=0.04)
    box(frame, (2.6, 0.36, 3.6), (-1.4, 0.1, 8.6))
    box(mat("Glass", "AAD2E6", "Glass"), (2.2, 0.4, 3.2), (-1.4, 0.1, 8.6))
    box(CHROME(), (6.0, 0.36, 1.2), (0, 0.1, 0.7))
    box(CHROME(), (0.9, 0.5, 0.25), (2.4, 0.3, 5.6), bevel=0.06)
    cyl(CHROME(), 0.3, 0.3, (2.6, 0.3, 5.6), axis="Y", verts=12)
    box(mat("Sign", "1E6E3C"), (3.4, 0.3, 1.2), (0, 0.3, 13.6), bevel=0.05)
    box(mat("SignText", "F0F0F0"), (2.4, 0.33, 0.35), (0, 0.32, 13.6))
    collect("ClassDoor", [7.6, 14.2, 0.8])


def volcano():
    """big rock cone with a glowing crater, 90 x 80 x 90"""
    rock = mat("Rock", "2C2220", "Basalt")
    lava = mat("Lava", "FF6E14", "Neon")
    c = cyl(rock, 45, 80, (0, 0, 40), verts=20, r2=11)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.subdivide(number_cuts=3)
    bpy.ops.object.mode_set(mode="OBJECT")
    jitter(c, 1.4, 7)
    for v in c.data.vertices:
        if v.co.z > 39.5:  # crater: push the top centre down
            d = math.hypot(v.co.x, v.co.y)
            if d < 9:
                v.co.z -= (9 - d) * 0.8
    cyl(lava, 9.5, 1, (0, 0, 73.5), verts=16)
    # lava streams: strips lying on the cone surface, from the crater rim down
    for k, ang in enumerate((0.4, 2.1, 3.9, 5.2)):
        bm = bmesh.new()
        rnd = random.Random(50 + k)
        steps, z0, z1 = 8, 78, 78 - (40 + 12 * (k % 2))
        rows = []
        for i in range(steps + 1):
            t = i / steps
            z = z0 + (z1 - z0) * t
            r = 11 + (45 - 11) * (80 - z) / 80 + 2.0
            a = ang + rnd.uniform(-0.04, 0.04)
            w = (1.2 + 2.2 * t) / r  # angular half width
            rows.append([bm.verts.new((math.cos(a + s_) * r, math.sin(a + s_) * r, z)) for s_ in (-w, w)])
        for i in range(steps):
            bm.faces.new((rows[i][0], rows[i][1], rows[i + 1][1], rows[i + 1][0]))
        bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.6)
        me = bpy.data.meshes.new("stream")
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("stream", me)
        bpy.context.scene.collection.objects.link(o)
        _finish(o, lava)
    collect("Volcano", [90, 80, 90])


def lava_rock():
    """spiky rock cluster sticking out of lava, 16 x 20 x 14"""
    rock = mat("Rock", "3A2C28", "Basalt")
    lava = mat("Lava", "FF7A1E", "Neon")
    for k, (x, y, h, r) in enumerate(((0, 0, 20, 5), (-5, 2, 12, 3.6), (4.5, -2.5, 14, 3.4), (2, 4, 8, 2.6))):
        o = cyl(rock, r, h, (x, y, h / 2), verts=7, r2=r * 0.12)
        jitter(o, 0.7, 30 + k)
    box(lava, (12, 9, 0.6), (0, 0.5, 0.3), bevel=0.3, segs=2)
    collect("LavaRock", [16, 20, 14])


def sedan():
    """parked car, 7 x 6.6 x 14, front +Y"""
    body = mat("Body", "C42828", "Metal")
    glass = mat("Glass", "19202A", "Glass")
    box(body, (7, 14, 2.4), (0, 0, 2.1), bevel=0.45, segs=2)
    box(glass, (6.3, 7.4, 2.4), (0, -0.6, 4.4), bevel=0.2, taper=(0.86, 0.72))
    box(body, (5.6, 5.0, 0.3), (0, -0.6, 5.7), bevel=0.15)
    box(DARK(), (7.2, 0.6, 0.8), (0, 7.0, 1.2), bevel=0.2)
    box(DARK(), (7.2, 0.6, 0.8), (0, -7.0, 1.2), bevel=0.2)
    for sx in (-1, 1):
        box(mat("Head", "FFF6D8", "Neon"), (1.6, 0.2, 0.6), (sx * 2.5, 7.0, 2.4))
        box(mat("Tail", "FF2E28", "Neon"), (1.6, 0.2, 0.6), (sx * 2.5, -7.0, 2.4))
        for sy in (-1, 1):
            cyl(RUBBER(), 1.35, 1.0, (sx * 3.05, sy * 4.4, 1.35), axis="X", verts=14)
            cyl(CHROME(), 0.75, 1.06, (sx * 3.05, sy * 4.4, 1.35), axis="X", verts=10)
        box(CHROME(), (0.2, 0.5, 0.2), (sx * 3.55, 1.9, 3.4))
    collect("Sedan", [7.2, 6.6, 14.6])


def street_lamp():
    """street lamp 34 tall, the arm reaches towards +Y"""
    metal = mat("Pole", "464850", "Metal")
    box(metal, (1.6, 1.6, 2), (0, 0, 1), bevel=0.2)
    cyl(metal, 0.45, 32, (0, 0, 18), verts=10, r2=0.3)
    box(metal, (0.5, 6, 0.5), (0, 3, 33.6))
    box(metal, (1.8, 2.8, 0.6), (0, 5.8, 33.5), bevel=0.2)
    box(mat("Light", "FFDC96", "Neon"), (1.3, 2.2, 0.2), (0, 5.8, 33.15))
    collect("StreetLamp", [1.8, 34, 7.2])


def traffic_light():
    """traffic light 20 + head, lamps face +Y"""
    pole = mat("Pole", "28282C", "Metal")
    box(pole, (1.2, 1.2, 1), (0, 0, 0.5))
    cyl(pole, 0.35, 20, (0, 0, 10), verts=10)
    box(DARK(), (1.6, 1.4, 5), (0, 0, 22), bevel=0.15)
    box(mat("Back", "F0C81E"), (2.2, 0.2, 5.6), (0, -0.75, 22), bevel=0.1)
    for k, (lbl, hx) in enumerate((("Red", "FF2A1E"), ("Yellow", "FFBE1E"), ("Green", "28E65A"))):
        z = 23.5 - 1.5 * k
        cyl(mat(lbl, hx, "Neon"), 0.5, 0.2, (0, 0.72, z), axis="Y", verts=12)
        box(DARK(), (1.2, 0.5, 0.12), (0, 0.95, z + 0.6))
    collect("TrafficLight", [2.2, 24.8, 1.9])


def rail_crossing():
    """rail crossing sign: white pole, crossbuck, two red lights facing +Y"""
    white = mat("White", "EBEBEB")
    red = mat("RedEdge", "C81E1E")
    cyl(white, 0.3, 14.5, (0, 0, 7.25), verts=10)
    for a in (35, -35):
        o = box(white, (7, 0.2, 0.9), (0, 0.35, 13), rot=(0, math.radians(a), 0))
        o = box(red, (7.1, 0.16, 1.05), (0, 0.27, 13), rot=(0, math.radians(a), 0))
    box(DARK(), (4, 0.3, 1.6), (0, 0.3, 10.2), bevel=0.1)
    for dx in (-1.3, 1.3):
        cyl(DARK(), 0.75, 0.3, (dx, 0.35, 10.2), axis="Y", verts=14)
        cyl(mat("Light", "FF2A1E", "Neon"), 0.55, 0.2, (dx, 0.55, 10.2), axis="Y", verts=12)
        box(DARK(), (1.4, 0.7, 0.12), (dx, 0.75, 10.95))
    collect("RailCrossing", [7.4, 14.5, 1.1])


def _bogies(length):
    for sx in (-1, 1):
        for x in (-length / 2 + 2.4, length / 2 - 2.4):
            box(DARK(), (3.2, 3.6, 0.7), (x, 0, 0.85))
            for dx in (-0.8, 0.8):
                cyl(RUBBER(), 0.55, 0.25, (x + dx, sx * 1.95, 0.55), axis="Y", verts=10)


def train_loco():
    """low locomotive 14 x 3.4 x 4.4, LENGTH ALONG X, nose at +X"""
    body = mat("Body", "AA281E", "Metal")
    _bogies(14)
    box(DARK(), (14, 4.4, 0.5), (0, 0, 1.45))
    box(body, (10.4, 4.2, 1.7), (-1.7, 0, 2.55), bevel=0.25)
    nose = box(body, (3.4, 4.2, 1.7), (5.2, 0, 2.55))
    for v in nose.data.vertices:  # slope the front: top front edge moves back
        if v.co.z > 0 and v.co.x > 0:
            v.co.x -= 1.7
    for sy in (-1, 1):
        box(mat("Glass", "19202A", "Glass"), (2.4, 0.1, 0.8), (2.4, sy * 2.12, 2.7))
        box(mat("Grille", "5A1610", "Metal"), (7.0, 0.1, 0.9), (-3.6, sy * 2.12, 2.5))
    box(mat("Stripe", "F5C21E"), (14.05, 4.45, 0.3), (0, 0, 1.75))
    box(mat("Head", "FFFAD2", "Neon"), (0.2, 1.4, 0.5), (7.0, 0, 2.0))
    box(CHROME(), (0.5, 0.5, 0.4), (-6.8, 0, 3.0))
    collect("TrainLoco", [14, 3.4, 4.45])


def train_wagon():
    """flat wagon with a container, 16 x 3.4 x 4.4, length along X"""
    _bogies(16)
    box(DARK(), (16, 4.4, 0.5), (0, 0, 1.45))
    body = mat("Body", "46505A", "Metal")
    box(body, (14.6, 4.1, 1.7), (0, 0, 2.55), bevel=0.08)
    for k in range(13):
        box(mat("Rib", "323A42", "Metal"), (0.18, 4.2, 1.6), (-6.6 + k * 1.1, 0, 2.55))
    box(mat("Rail", "6E7378", "Metal"), (16, 0.2, 0.3), (0, 2.2, 1.4))
    box(mat("Rail", "6E7378", "Metal"), (16, 0.2, 0.3), (0, -2.2, 1.4))
    collect("TrainWagon", [16, 3.4, 4.4])


BUILDERS = {
    "LockerBank": locker_bank,
    "ClassDoor": class_door,
    "Volcano": volcano,
    "LavaRock": lava_rock,
    "Sedan": sedan,
    "StreetLamp": street_lamp,
    "TrafficLight": traffic_light,
    "RailCrossing": rail_crossing,
    "TrainLoco": train_loco,
    "TrainWagon": train_wagon,
}


# ------------------------------------------------------------------ blobs for Studio

def write_blobs(roots, out: Path):
    """models.bin + models.json: flat-shaded triangles per mesh, for building
    EditableMesh parts in Studio without an upload (session-only preview).
    Positions in Roblox axes (x, z, -y), relative to the model origin and to the
    mesh's own bbox centre, which is where CreateMeshPartAsync puts the part."""
    import struct

    blob = bytearray()
    index = {}
    for n, r in roots.items():
        parts = []
        for c in r.children:
            me = c.data
            me.calc_loop_triangles()
            pts = []
            for t in me.loop_triangles:
                for vi in t.vertices:
                    v = c.matrix_local @ me.vertices[vi].co
                    pts.append((v.x, v.z, -v.y))
            lo = [min(p[i] for p in pts) for i in range(3)]
            hi = [max(p[i] for p in pts) for i in range(3)]
            ctr = [(lo[i] + hi[i]) / 2 for i in range(3)]
            off = len(blob)
            for p_ in pts:
                blob += struct.pack("<3f", *(p_[i] - ctr[i] for i in range(3)))
            label = c.name.split("__", 1)[1]
            parts.append({"name": label, "offset": off, "tris": len(pts) // 3,
                          "centre": [round(x, 4) for x in ctr],
                          "size": [round(hi[i] - lo[i], 4) for i in range(3)]})
        index[n] = parts
    (out / "models.bin").write_bytes(blob)
    (out / "models.json").write_text(json.dumps(index))
    print("[blobs]", len(blob), "bytes")


# ------------------------------------------------------------------ render


def render(root, path: Path):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"  # CPU: EEVEE needs a GPU, which headless runs may not have
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.render.resolution_x, scene.render.resolution_y = 900, 600
    world = bpy.data.worlds.new("w") if not scene.world else scene.world
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.68, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    for o in scene.objects:
        o.hide_render = not (o == root or o.parent == root or o.type in {"CAMERA", "LIGHT"})
    pts = [c.matrix_world @ Vector(v) for c in root.children for v in c.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    centre, size = (lo + hi) / 2, (hi - lo).length
    cam = scene.camera
    d = Vector((0.9, 1.3, 0.75)).normalized() * size * 1.7
    cam.location = centre + d
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.clip_end = size * 10
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def main():
    a = cli()
    out = Path(a.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    names = [n for n in BUILDERS if not a.only or n in a.only.split(",")]
    roots = {}
    for i, n in enumerate(names):
        BUILDERS[n]()
        r = bpy.data.objects[n]
        r.location.x = i * 120  # keep them apart in the file; Studio re-centres
        roots[n] = r
    report = {}
    for n, r in roots.items():
        tris = 0
        for c in r.children:
            c.data.calc_loop_triangles()
            tris += len(c.data.loop_triangles)
        report[n] = {"parts": len(r.children), "tris": tris}
        MANIFEST[n].update(report[n])
    print(json.dumps(report, indent=1))
    bpy.ops.export_scene.gltf(
        filepath=str(out / "tr_models.glb"), export_format="GLB", export_apply=True, export_yup=True
    )
    (out / "manifest.json").write_text(json.dumps(MANIFEST, indent=1))
    write_blobs(roots, out)
    if not a.no_render:
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        bpy.context.scene.collection.objects.link(cam)
        bpy.context.scene.camera = cam
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = 3.5
        sun.rotation_euler = (math.radians(40), math.radians(15), math.radians(30))
        bpy.context.scene.collection.objects.link(sun)
        for n, r in roots.items():
            render(r, out / f"sheet_{n}.png")
    return 0


if __name__ == "__main__":
    sys.exit(main())
