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
    p.add_argument("--glb", default="tr_models.glb")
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


def _volcano_surface(a: float, z: float) -> float:
    """radius of the volcano slope at angle a and height z (concave stratovolcano)"""
    t = min(1.0, max(0.0, z / 72.0))
    r = 12.0 + 34.0 * (1.0 - t) ** 1.55
    # broad lumps, then gullies every 72 degrees where the lava runs
    r *= 1 + 0.06 * math.sin(3 * a + 1.3) + 0.035 * math.sin(7 * a + z * 0.06)
    r -= 1.6 * max(0.0, math.cos(5 * a)) ** 6 * (0.3 + t)
    return r


def _grid(bm, rings, segs, rnd, amp):
    """rings = [(z, radius_fn)] bottom to top -> quad band between rings"""
    rows = []
    for k, (z, rf) in enumerate(rings):
        row = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            r = rf(a) + (rnd.uniform(-amp, amp) if 0 < k < len(rings) - 1 else 0)
            zz = (z(a) if callable(z) else z) + (rnd.uniform(-amp, amp) * 0.5 if 0 < k < len(rings) - 1 else 0)
            row.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, zz)))
        rows.append(row)
    for k in range(len(rows) - 1):
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((rows[k][i], rows[k][j], rows[k + 1][j], rows[k + 1][i]))
    return rows


def _bm_object(bm, m):
    me = bpy.data.meshes.new("vm")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("vm", me)
    bpy.context.scene.collection.objects.link(o)
    return _finish(o, m)


def _strip_on_surface(m, ang, z0, z1, w0, w1, lift, seed, steps=14, wiggle=0.07):
    """a glowing lava flow lying on the slope, from z0 down to z1"""
    rnd = random.Random(seed)
    bm = bmesh.new()
    rows = []
    phase = rnd.uniform(0, 6)
    for i in range(steps + 1):
        t = i / steps
        z = z0 + (z1 - z0) * t
        a = ang + wiggle * math.sin(z * 0.13 + phase)
        r = _volcano_surface(a, z) + lift
        w = (w0 + (w1 - w0) * t) / r
        rows.append([bm.verts.new((math.cos(a + s_) * r, math.sin(a + s_) * r, z)) for s_ in (-w, 0, w)])
    for i in range(steps):
        for c in range(2):
            bm.faces.new((rows[i][c], rows[i][c + 1], rows[i + 1][c + 1], rows[i + 1][c]))
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.5)
    return _bm_object(bm, m)


def volcano():
    """stratovolcano 90 x 80 x 90: concave slopes, gullies, jagged crater rim with a
    lava lake, five lava flows running down the gullies into pools at the base,
    a small side cone and boulders around the foot"""
    rock = mat("Rock", "3A2A24", "Basalt")
    ash = mat("Ash", "1C1614", "Slate")
    lava = mat("Lava", "FF6E14", "Neon")
    hot = mat("Hot", "FFC23C", "Neon")
    rnd = random.Random(11)
    segs = 44

    def ring(z):
        return (z, lambda a, z=z: _volcano_surface(a, z))

    # lower slopes (warm rock) and the ashy top, as two meshes sharing the z=40 ring
    lower = bmesh.new()
    _grid(lower, [ring(z) for z in (0, 4, 9, 15, 22, 30, 40)], segs, rnd, 0.9)
    _bm_object(lower, rock)
    rnd2 = random.Random(12)

    def rim_z(a):
        return 72 + 3.5 + 3.5 * math.sin(4 * a + 0.7) + 1.5 * math.sin(9 * a)

    upper = bmesh.new()
    _grid(
        upper,
        [ring(z) for z in (40, 50, 60, 68)]
        + [(rim_z, lambda a: 12.5 + 0.8 * math.sin(6 * a)),  # jagged rim
           (lambda a: rim_z(a) - 2.5, lambda a: 10.0),  # inner wall
           (68.5, lambda a: 7.5)],  # crater floor edge
        segs, rnd2, 0.7,
    )
    _bm_object(upper, ash)
    # lava lake in the crater, with a hotter core
    cyl(lava, 8.2, 1.0, (0, 0, 69.0), verts=24)
    cyl(hot, 4.0, 1.1, (0.8, -0.6, 69.1), verts=16)
    # lava flows down the five gullies (cos(5a) peaks), each with a hot core line
    for k in range(5):
        a = 2 * math.pi * k / 5
        z_end = 4 + 10 * ((k * 7) % 3)
        _strip_on_surface(lava, a, 74, z_end, 1.2, 4.2, 0.35, 40 + k)
        _strip_on_surface(hot, a, 72, z_end + 12, 0.35, 0.9, 0.55, 40 + k, wiggle=0.07)
        # pool where the flow ends
        r = _volcano_surface(a, z_end) + 2.5
        o = cyl(lava, 4.5 + k % 2 * 1.5, 0.6, (math.cos(a) * r, math.sin(a) * r, max(0.3, z_end - 1.2)), verts=14, r2=3.5)
        jitter(o, 0.5, 70 + k, keep_bottom=False)
    # small side cone with its own glow
    sa, sr = 2.6, 37
    sc = cyl(rock, 12, 16, (math.cos(sa) * sr, math.sin(sa) * sr, 8), verts=14, r2=4)
    jitter(sc, 0.8, 90)
    cyl(lava, 3.2, 0.6, (math.cos(sa) * sr, math.sin(sa) * sr, 16.0), verts=12)
    # glowing cracks on the upper slopes
    for k in range(9):
        a = rnd.uniform(0, 2 * math.pi)
        z = rnd.uniform(30, 64)
        _strip_on_surface(lava, a, z + rnd.uniform(4, 8), z, 0.25, 0.4, 0.3, 120 + k, steps=4, wiggle=0.2)
    # boulders around the foot
    for k in range(10):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(43, 50)
        size = rnd.uniform(2.0, 4.5)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=size, location=(math.cos(a) * r, math.sin(a) * r, size * 0.45))
        b = bpy.context.active_object
        b.scale = (1, rnd.uniform(0.7, 1.2), rnd.uniform(0.6, 0.9))
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        jitter(b, size * 0.18, 200 + k, keep_bottom=False)
        _finish(b, rock)
    collect("Volcano", [104, 80, 104])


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


TRAIN_W = 5.4  # across the rails (Blender Y)
TRAIN_H = 21.5  # from the rails up: asphalt -12.5 to 9 above the car roofs, too tall to jump


def _bogies(length):
    for sx in (-1, 1):
        for x in (-length / 2 + 3.2, length / 2 - 3.2):
            box(DARK(), (4.4, TRAIN_W - 0.6, 1.0), (x, 0, 1.5))
            for dx in (-1.2, 1.2):
                cyl(RUBBER(), 1.0, 0.3, (x + dx, sx * (TRAIN_W / 2 - 0.35), 1.0), axis="Y", verts=12)
                cyl(CHROME(), 0.45, 0.32, (x + dx, sx * (TRAIN_W / 2 - 0.33), 1.0), axis="Y", verts=8)


def train_loco():
    """big freight locomotive 24 x 21.5 x 5.4, LENGTH ALONG X, nose (cab) at +X"""
    body = mat("Body", "B4281E", "Metal")
    stripe = mat("Stripe", "F5C21E")
    grille = mat("Grille", "3A3E44", "Metal")
    glass = mat("Glass", "19202A", "Glass")
    L, W = 24, TRAIN_W
    _bogies(L)
    box(DARK(), (L, W, 1.2), (0, 0, 2.6))  # underframe
    box(DARK(), (9, W - 1.2, 2.4), (0, 0, 1.4))  # fuel tank
    # long hood
    box(body, (15, W - 0.8, 14.5), (-4.0, 0, 3.2 + 7.25), bevel=0.3, segs=2)
    for k in range(6):
        for sy in (-1, 1):
            box(grille, (1.6, 0.1, 9), (-10 + k * 2.4, sy * (W / 2 - 0.36), 9.5))
    # cab, full width and taller, windows on the front and sides
    box(body, (6.4, W, 17.4), (6.7, 0, 3.2 + 8.7), bevel=0.25, segs=2)
    box(body, (6.8, W + 0.2, 0.8), (6.7, 0, 20.9), bevel=0.2)  # roof lip
    for sy in (-1, 1):
        box(glass, (3.8, 0.1, 3.0), (6.7, sy * (W / 2 + 0.02), 16.0))
    box(glass, (0.1, W - 1.2, 3.2), (9.92, 0, 16.0))
    # short nose below the windscreen
    nose = box(body, (2.6, W - 0.6, 9.5), (11.0, 0, 3.2 + 4.75))
    for v in nose.data.vertices:
        if v.co.z > 0 and v.co.x > 0:
            v.co.x -= 1.2
    box(stripe, (L + 0.1, W + 0.1, 0.9), (0, 0, 4.4))  # safety stripe
    box(stripe, (0.15, W - 1.0, 0.6), (12.05, 0, 3.4))
    box(mat("Head", "FFFAD2", "Neon"), (0.2, 1.6, 0.9), (11.85, 0, 10.0))
    for sy in (-1, 1):
        box(mat("Head", "FFFAD2", "Neon"), (0.2, 0.8, 0.8), (12.15, sy * 1.8, 4.2))
    # roof gear: fans, exhaust stack, horn
    for x in (-9, -5.5):
        cyl(grille, 1.3, 0.5, (x, 0, 17.95), verts=14)
    box(DARK(), (1.4, 1.0, 3.8), (-2.2, 0, 19.6))  # stack
    cyl(CHROME(), 0.3, 1.4, (8.6, 0, 21.9), axis="X", verts=8)
    # walkway handrails along the hood
    for sy in (-1, 1):
        box(CHROME(), (15.5, 0.12, 0.12), (-4.0, sy * (W / 2 - 0.1), 5.6))
    collect("TrainLoco", [24, TRAIN_H, W])


def train_wagon():
    """well car with two stacked containers, 24 x 21.5 x 5.4, length along X.
    The lower container is "Body" (the game paints it), the upper one keeps its colour."""
    L, W = 24, TRAIN_W
    _bogies(L)
    box(DARK(), (L, W, 1.4), (0, 0, 2.7))
    for sy in (-1, 1):
        box(mat("Rail", "6E7378", "Metal"), (L, 0.25, 0.5), (0, sy * (W / 2 - 0.1), 3.2))

    def container(m, z0, h):
        box(m, (21, W - 0.2, h), (0, 0, z0 + h / 2), bevel=0.06)
        for k in range(15):
            box(mat("Rib", "2A3038", "Metal"), (0.2, W, h - 0.6), (-9.8 + k * 1.4, 0, z0 + h / 2))
        for sx in (-1, 1):  # corner posts and door bars on the ends
            box(DARK(), (0.3, W + 0.05, h), (sx * 10.45, 0, z0 + h / 2))
        for dy in (-1.0, 1.0):
            box(CHROME(), (0.15, 0.15, h - 1), (10.65, dy, z0 + h / 2))

    container(mat("Body", "46505A", "Metal"), 3.4, 9.0)
    container(mat("Cont", "E6E2D6", "Metal"), 12.5, 9.0)
    collect("TrainWagon", [24, TRAIN_H, W])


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
        filepath=str(out / a.glb), export_format="GLB", export_apply=True, export_yup=True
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
