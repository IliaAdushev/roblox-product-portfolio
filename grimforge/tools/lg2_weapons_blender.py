"""Легендарные модели меча, лука, огненной и водяной палочки Grimforge (задача Лг2), в Blender как У4 и Сн2.

Запуск внутри Blender (Blender MCP):
    g = {}; exec(open("<путь>/grimforge/tools/lg2_weapons_blender.py").read(), g)
    g["build_all"]()                 # коллекции GF_<Имя> с частями, число треугольников
    g["export_all"]("<папка>")       # <папка>/<Имя>.glb

Подгружает tools/sn2_weapons_blender.py (а он tools/u4_weapons_blender.py): общие функции lathe, sweep, flat_blade, strip, rbox...
Те же правила: 1 единица = 1 студ, части разделены по материалу, без текстур, длинная ось по +Y Blender (остриё), лицом
к зрителю +Z. Силуэт тот же, что у обычного оружия на 1-9 уровне, но круче: больше деталей, золото.
Модели: SwordLIcon, BowLIcon, FireStaffLIcon, WaterStaffLIcon.
"""

import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

if "build_swordbow" not in globals():
    exec(open("/Users/ilka/Desktop/Roblox/.claude/worktrees/grimforge-pm-design-7fae27/grimforge/tools/sn2_weapons_blender.py").read(), globals())

LG2_MODELS = ["SwordLIcon", "BowLIcon", "FireStaffLIcon", "WaterStaffLIcon"]


def ring_disc(bm, y, r, h=0.07, bevel=0.03, sides=10):
    """Кольцо-воротник на древке: короткий цилиндр со скошенными краями."""
    lathe(bm, [(0, y - h), (r - bevel, y - h), (r, y - h + bevel), (r, y + h - bevel), (r - bevel, y + h), (0, y + h)], sides=sides, axis="Y")


# ---------------------------------------------------------------- меч


def build_sword_l():
    col = collection("GF_SwordLIcon")
    y_guard = 1.5
    y_blade = y_guard + 0.12
    L, W = 5.5, 0.3

    bm = bmesh.new()
    flat_blade(bm, L, lambda f: W * (1 - 0.2 * f) * (1 if f < 0.82 else (1 - f) / 0.18), lambda f: 0.07 * (1 - 0.5 * f), y0=y_blade, rows=14)
    blade = put(bm, "Blade", col, smooth=False)

    # дол по центру и руны вдоль него
    bm = bmesh.new()
    for s in (1, -1):
        nrm = Vector((0, 0, s))
        a = Vector((0, y_blade + 0.2, 0.07 * s))
        b = Vector((0, y_blade + L * 0.78, 0.07 * (1 - 0.5 * 0.78) * s))
        strip(bm, a, b, 0.06, nrm, lift=0.004)
        for i in range(10):
            f = 0.1 + i * 0.07
            z = 0.07 * (1 - 0.5 * f) * s
            y = y_blade + L * f
            cx = 0.12 if i % 2 == 0 else -0.12
            strip(bm, Vector((cx, y, z)), Vector((cx, y + 0.12, z)), 0.025, nrm, lift=0.005)
            strip(bm, Vector((cx - 0.04, y + 0.06, z)), Vector((cx + 0.04, y + 0.06, z)), 0.022, nrm, lift=0.005)
    fuller = put(bm, "Fuller", col, smooth=False)

    # золотая гарда с крыльями (две пары перьев) и ромбом по центру
    bm = bmesh.new()
    def leaf(f):  # плоское перо: широкое в середине, острое на конце
        return 0.3 * math.sin(math.pi * min(1.0, 0.18 + 0.82 * f)) ** 0.7 + 0.02

    for s in (1, -1):
        up = [Vector((s * 0.0, y_guard, 0)), Vector((s * 0.5, y_guard - 0.02, 0)), Vector((s * 1.0, y_guard + 0.1, 0)),
              Vector((s * 1.45, y_guard + 0.42, 0)), Vector((s * 1.65, y_guard + 0.9, 0)), Vector((s * 1.55, y_guard + 1.4, 0))]
        sweep(bm, up, leaf, sides=6, squash=0.3)
        low = [Vector((s * 0.3, y_guard - 0.05, 0)), Vector((s * 0.8, y_guard - 0.22, 0)), Vector((s * 1.25, y_guard - 0.2, 0)),
               Vector((s * 1.55, y_guard - 0.02, 0))]
        sweep(bm, low, lambda f: 0.2 * math.sin(math.pi * min(1.0, 0.2 + 0.8 * f)) ** 0.7 + 0.015, sides=6, squash=0.3)
    lathe(bm, [(0, y_guard - 0.2), (0.2, y_guard - 0.08), (0.24, y_guard + 0.06), (0.16, y_guard + 0.22), (0, y_guard + 0.3)], sides=4, axis="Y", squash=0.7)
    guard = put(bm, "Guard", col)

    # рукоять в коже
    bm = bmesh.new()
    prof = [(0, 0.3)]
    n = 10
    for i in range(n):
        y = 0.32 + (y_guard - 0.2 - 0.32) * i / (n - 1)
        prof += [(0.11, y), (0.145, y + 0.04), (0.13, y + 0.09)]
    prof.append((0, y_guard - 0.2))
    lathe(bm, prof, sides=8, axis="Y")
    grip = put(bm, "Grip", col)

    # навершие: золотая чаша и камень
    bm = bmesh.new()
    lathe(bm, [(0, 0.12), (0.12, 0.14), (0.24, 0.24), (0.26, 0.4), (0.18, 0.5), (0, 0.52)], sides=10, axis="Y")
    pommel = put(bm, "Pommel", col)
    bm = bmesh.new()
    lathe(bm, [(0, -0.2), (0.1, -0.17), (0.18, -0.08), (0.2, 0.03), (0.14, 0.12), (0, 0.16)], sides=8, axis="Y")
    gem = put(bm, "Gem", col)

    parts = [blade, fuller, guard, grip, pommel, gem]
    normalize(col, parts, "Y")
    return col, parts


# ---------------------------------------------------------------- лук


def build_bow_l():
    col = collection("GF_BowLIcon")
    H = 3.2

    def limb_point(t):
        a = abs(t)
        x = -0.8 * (1 - t * t)
        if a > 0.8:  # рекурс: концы загнуты назад к цели
            k = (a - 0.8) / 0.25
            x += -0.25 * k * k + 0.55 * k * 0.6
        return Vector((x, H * t, 0))

    bm = bmesh.new()
    for sgn in (1, -1):
        pts = [limb_point(sgn * (0.17 + 1.08 * i / 22)) for i in range(23)]
        sweep(bm, pts, lambda f: 0.13 * (1 - 0.55 * f) + 0.025, sides=6, squash=0.7)
    limbs = put(bm, "Limbs", col)

    # золото: рукоять, накладки на плечах, наконечники
    bm = bmesh.new()
    pts = [limb_point(-0.2 + 0.4 * i / 8) for i in range(9)]
    sweep(bm, pts, lambda f: 0.19 + 0.03 * math.sin(f * math.pi * 3) ** 2, sides=8, squash=0.85)
    for t in (-0.24, 0.24):
        lathe(bm, [(0, -0.04), (0.23, -0.035), (0.23, 0.035), (0, 0.04)], sides=8, axis="Y", origin=limb_point(t))
    for sgn in (1, -1):
        for t0 in (0.42, 0.62):
            q = [limb_point(sgn * (t0 + 0.04 * i)) for i in range(4)]
            sweep(bm, q, 0.2 - 0.0, sides=6, squash=0.75, cap=True)
        tip = [limb_point(sgn * 1.2), limb_point(sgn * 1.25)]
        p, q2 = tip
        d = (q2 - p).normalized()
        sweep(bm, [p - d * 0.14, p, p + d * 0.1, p + d * 0.22], lambda f: 0.1 * (1 - f * 0.85), sides=6)
    gold = put(bm, "Gold", col)

    bm = bmesh.new()
    a, b = limb_point(1.22), limb_point(-1.22)
    sweep(bm, [a, Vector((0.3, 0, 0)), b], 0.024, sides=4)
    string = put(bm, "String", col, smooth=False)

    # обмотка рукояти кожей
    bm = bmesh.new()
    for i in range(6):
        t = -0.16 + 0.064 * i
        lathe(bm, [(0, -0.03), (0.215, -0.025), (0.215, 0.025), (0, 0.03)], sides=8, axis="Y", origin=limb_point(t))
    grip = put(bm, "Grip", col)

    parts = [limbs, gold, string, grip]
    normalize(col, parts, "Y")
    return col, parts


# ---------------------------------------------------------------- огненная палочка


def build_fire_staff_l():
    col = collection("GF_FireStaffLIcon")
    top = 4.6

    bm = bmesh.new()
    pts = [Vector((0.03 * math.sin(i * 0.8), 0.3 + (top - 0.3) * i / 16, 0.03 * math.cos(i * 0.6))) for i in range(17)]
    sweep(bm, pts, lambda f: 0.085 + 0.025 * f, sides=8)
    wood = put(bm, "Wood", col)

    bm = bmesh.new()
    # золотые кольца, спираль-проволока, чаша и зубцы-корона
    for y in (0.9, 1.9, 2.9, 3.7):
        ring_disc(bm, y, 0.17)
    pts = []
    for i in range(41):
        f = i / 40
        a = f * 7 * math.pi
        pts.append(Vector((math.cos(a) * 0.13, 1.05 + 2.55 * f, math.sin(a) * 0.13)))
    sweep(bm, pts, 0.025, sides=4)
    lathe(bm, [(0, top - 0.2), (0.12, top - 0.18), (0.18, top - 0.05), (0.34, top + 0.12), (0.3, top + 0.18), (0.16, top + 0.05), (0, top + 0.02)],
          sides=8, axis="Y")
    prongs = 6
    for k in range(prongs):
        a = 2 * math.pi * k / prongs
        d = Vector((math.cos(a), 0, math.sin(a)))
        p0 = Vector((0, top + 0.12, 0)) + d * 0.3
        pts = [p0, p0 + d * 0.16 + Vector((0, 0.35, 0)), p0 + d * 0.2 + Vector((0, 0.85, 0)), p0 + d * 0.08 + Vector((0, 1.35, 0)),
               p0 + d * -0.04 + Vector((0, 1.62, 0))]
        sweep(bm, pts, lambda f: 0.075 * (1 - f) + 0.012, sides=5)
    gold = put(bm, "Gold", col)

    # крупный гранёный огненный кристалл
    bm = bmesh.new()
    lathe(bm, [(0, top + 0.1), (0.24, top + 0.32), (0.4, top + 0.75), (0.36, top + 1.15), (0.2, top + 1.45), (0, top + 1.75)], sides=6, axis="Y")
    crystal = put(bm, "Crystal", col, smooth=False)

    # нижний наконечник: тёмная сталь
    bm = bmesh.new()
    lathe(bm, [(0, -0.6), (0.09, 0.15), (0.07, 0.35), (0, 0.4)], sides=4, axis="Y")
    steel = put(bm, "Steel", col, smooth=False)

    parts = [wood, gold, crystal, steel]
    normalize(col, parts, "Y")
    return col, parts


# ---------------------------------------------------------------- водяная палочка


def build_water_staff_l():
    col = collection("GF_WaterStaffLIcon")
    top = 4.2
    C = Vector((0, top + 0.85, 0))

    bm = bmesh.new()
    pts = [Vector((0.035 * math.sin(i * 0.7), 0.3 + (top - 0.3) * i / 18, 0.03 * math.cos(i * 0.9))) for i in range(19)]
    sweep(bm, pts, lambda f: 0.085 + 0.03 * f, sides=8, squash=0.9, twist=3.0)
    shaft = put(bm, "Shaft", col)

    bm = bmesh.new()
    for y in (0.9, 1.8, 2.7, 3.5):
        ring_disc(bm, y, 0.17)
    lathe(bm, [(0, -0.5), (0.08, 0.05), (0.1, 0.25), (0.07, 0.42), (0, 0.46)], sides=6, axis="Y")
    lathe(bm, [(0, top - 0.25), (0.16, top - 0.2), (0.12, top - 0.05), (0.2, top + 0.08), (0, top + 0.1)], sides=8, axis="Y")
    silver = put(bm, "Silver", col)

    # завитки-волны: две спирали с двух сторон от древка охватывают сферу
    bm = bmesh.new()
    for sgn, turns in ((1, 2.2), (-1, 0.9)):
        pts = []
        for i in range(27):
            f = i / 26
            th = -math.pi / 2 - sgn * f * turns * math.pi
            r = 0.95 - 0.42 * f
            pts.append(C + Vector((math.cos(th) * r, math.sin(th) * r, 0.02 * math.sin(f * 6))))
        sweep(bm, pts, lambda f: 0.11 * (1 - 0.6 * f) + 0.015, sides=6, squash=0.7)
    wave = put(bm, "Wave", col)

    bm = bmesh.new()
    lathe(bm, [(0, -0.46), (0.2, -0.4), (0.36, -0.22), (0.44, 0.0), (0.36, 0.22), (0.2, 0.4), (0, 0.46)], sides=12, axis="Y", origin=C)
    orb = put(bm, "Orb", col)

    parts = [shaft, silver, wave, orb]
    normalize(col, parts, "Y")
    return col, parts


BUILD3 = {
    "SwordLIcon": build_sword_l,
    "BowLIcon": build_bow_l,
    "FireStaffLIcon": build_fire_staff_l,
    "WaterStaffLIcon": build_water_staff_l,
}


def build_all():
    report = {}
    for name in LG2_MODELS:
        col, objs = BUILD3[name]()
        report[name] = {o.name: tris(o) for o in objs}
        report[name]["_total"] = sum(tris(o) for o in objs)
    return report


def export_all(folder):
    os.makedirs(folder, exist_ok=True)
    out = {}
    for name in LG2_MODELS:
        col = bpy.data.collections.get("GF_" + name)
        bpy.ops.object.select_all(action="DESELECT")
        for o in col.objects:
            o.delta_location = (0, 0, 0)
            o.select_set(True)
        path = os.path.join(folder, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True,
                                  export_materials="NONE", export_yup=True)
        out[name] = path
    return out


PREVIEW3 = {
    "Blade": (0.75, 0.78, 0.84), "Fuller": (0.35, 0.37, 0.42), "Guard": (0.85, 0.65, 0.2), "Grip": (0.25, 0.12, 0.07),
    "Pommel": (0.85, 0.65, 0.2), "Gem": (0.4, 0.03, 0.05), "Limbs": (0.2, 0.12, 0.07), "Gold": (0.85, 0.65, 0.2),
    "String": (0.15, 0.15, 0.15), "Wood": (0.15, 0.1, 0.07), "Crystal": (1.0, 0.4, 0.1), "Steel": (0.2, 0.2, 0.22),
    "Shaft": (0.1, 0.15, 0.3), "Silver": (0.7, 0.72, 0.75), "Wave": (0.5, 0.75, 0.95), "Orb": (0.2, 0.5, 0.95),
}


def preview3(x0=3000.0, step=8.0):
    for i, name in enumerate(LG2_MODELS):
        for o in bpy.data.collections["GF_" + name].objects:
            o.delta_location = (x0 + i * step, 0, 0)
            base = o.name.split(".")[0]
            key = "GFV3_" + name + "_" + base
            m = bpy.data.materials.get(key) or bpy.data.materials.new(key)
            m.use_nodes = True
            b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            b.inputs["Base Color"].default_value = (*PREVIEW3.get(base, (0.5, 0.5, 0.5)), 1)
            b.inputs["Roughness"].default_value = 0.4
            o.data.materials.clear()
            o.data.materials.append(m)
