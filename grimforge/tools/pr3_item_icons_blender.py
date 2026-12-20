"""Модели-иконки предметов Grimforge, версия получше (задача Пр3). Продолжение tools/pr2_item_icons_blender.py.

Запуск внутри Blender (Blender MCP):
    g = {}; exec(open("<путь>/grimforge/tools/pr3_item_icons_blender.py").read(), g)
    g["build_all"]()                 # коллекции GF3_<Имя>, число треугольников по частям
    g["export_all"]("<папка>")       # <папка>/ItemXxxIcon.glb

Что нового против Пр2:
- slab(): плоская фигура любого контура (не только выпуклого) с закруглёнными краями (Bevel по кромке);
- chaikin(): сглаживание контура, чтобы форма была круглой, а не гранёной;
- sharp-рёбра по углу (аналог Shade Auto Smooth): плавные нормали на круглом, чёткие рёбра на изломах;
- перья крыла отдельными пластинами (fan), клёпки, швы, ремни, пряжки;
- больше частей по материалам: Metal, Gold, Leather, Wood, Slate, Glass, Neon (материал и цвет ставит Studio по имени части).
1 единица Blender = 1 студ. Лицом к зрителю -Y Blender, Z вверх. До 5000 треугольников на модель.
"""

import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

if "pillow" not in globals():
    _p = "/Users/ilka/Desktop/Roblox/.claude/worktrees/grimforge-pm-design-7fae27/grimforge/tools/pr2_item_icons_blender.py"
    exec(open(_p).read(), globals())

PR3_MODELS = [
    "ItemAtkSpeedIcon",
    "ItemMaxHPIcon",
    "ItemDamageIcon",
    "ItemMoveSpeedIcon",
    "ItemPickupIcon",
    "ItemLuckIcon",
    "ItemDifficultyIcon",
    "ItemThornsIcon",
    "ItemShockIcon",
    "ItemStanceIcon",
    "ItemChestBonusIcon",
]

SHARP_ANGLE = math.radians(42)


# ---------------------------------------------------------------- общие куски


def chaikin(pts, it=2):
    """Сглаживание замкнутого контура срезанием углов."""
    for _ in range(it):
        out = []
        n = len(pts)
        for i in range(n):
            a, b = pts[i], pts[(i + 1) % n]
            out.append((a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25))
            out.append((a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75))
        pts = out
    return pts


def slab(bm, pts, thick, bevel=0.05, seg=2, matrix=None, y0=0.0):
    """Плоская фигура с контуром pts [(x, z)] (любая, даже вогнутая), толщина thick вдоль Y, кромка скруглена."""
    t = bmesh.new()
    n = len(pts)
    h = thick / 2
    a = [t.verts.new((x, y0 - h, z)) for x, z in pts]
    b = [t.verts.new((x, y0 + h, z)) for x, z in pts]
    t.faces.new(a)
    t.faces.new(list(reversed(b)))
    for i in range(n):
        t.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
    rim = [e for e in t.edges if abs(e.verts[0].co.y - e.verts[1].co.y) < 1e-9]
    if bevel > 0:
        bmesh.ops.bevel(t, geom=rim, offset=bevel, segments=seg, profile=0.5, affect="EDGES", clamp_overlap=True)
    if matrix is not None:
        xform(t, matrix)
    append_bm(bm, t)


def feather_pts(length, width, tip=0.9):
    """Контур пера: от основания (0,0) вдоль +Z, вершина острая."""
    ts = [0.0, 0.08, 0.25, 0.5, 0.75, 0.92, 1.0]
    ws = [0.18, 0.55, 0.9, 1.0, 0.82, 0.45, 0.0]
    right = [(ws[i] * width / 2, ts[i] * length) for i in range(len(ts))]
    left = [(-w, z) for w, z in reversed(right[1:-1])]
    return right + left


def fan(bm, base, specs, width=0.6, thick=0.14, mirror=False, y0=0.0, ystep=0.05, bevel=0.04):
    """Крыло из отдельных перьев. specs: [(угол в градусах от +Z к -X, длина)]. base: (x, z) основание."""
    for i, (ang, length) in enumerate(specs):
        pts = chaikin(feather_pts(length, width), 1)
        pts = rot_pts(pts, math.radians(ang))
        pts = [(base[0] + x * (-1 if mirror else 1) * 1.0, base[1] + z) for x, z in pts]
        if mirror:
            pts = [(base[0] + (base[0] - x) * 0 + (x - base[0]), z) for x, z in pts]
            pts = list(reversed(pts))
        slab(bm, pts, thick, bevel=bevel, seg=2, y0=y0 - i * ystep)


def to_obj3(bm, name, col):
    """Как to_object, но нормали по углу: плавно на круглом, чётко на изломах (аналог Shade Auto Smooth)."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for e in bm.edges:
        if len(e.link_faces) == 2:
            e.smooth = e.calc_face_angle(0.0) < SHARP_ANGLE
        else:
            e.smooth = True
    for f in bm.faces:
        f.smooth = True
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    col.objects.link(o)
    return o


def build3(name, parts):
    col = collection("GF3_" + name)
    objs = []
    for pname, fn in parts.items():
        bm = bmesh.new()
        fn(bm)
        objs.append(to_obj3(bm, pname, col))
    return objs


def rivet(bm, x, y, z, r=0.07):
    sphere(bm, r, (x, y, z), scale=(1, 0.6, 1), seg=8, ring=5)


# ---------------------------------------------------------------- Скорость бега: сапог с крылом


def build_movespeed():
    def boot(bm):
        key = [(-0.65, 3.0), (0.6, 3.0), (0.62, 1.45), (1.15, 1.2), (1.9, 1.05), (2.3, 0.72), (2.36, 0.3), (2.1, 0.08), (-0.7, 0.08), (-0.78, 0.5)]
        slab(bm, chaikin(key, 2), 1.0, bevel=0.17, seg=3)
        rbox(bm, (1.5, 1.2, 0.55), T(-0.02, 0, 2.85), bevel=0.24, seg=4)  # отворот голенища

    def sole(bm):
        key = [(-0.9, 0.22), (2.45, 0.22), (2.6, 0.0), (2.4, -0.22), (-0.45, -0.22), (-0.95, 0.0)]
        slab(bm, chaikin(key, 1), 1.18, bevel=0.07, seg=2)
        rbox(bm, (0.95, 1.12, 0.34), T(-0.38, 0, -0.33), bevel=0.07, seg=2)  # каблук

    def strap(bm):
        for z in (2.2, 1.72):
            rbox(bm, (1.42, 1.1, 0.2), T(-0.02, 0, z), bevel=0.06, seg=2)
        rbox(bm, (0.5, 1.1, 0.5), T(1.45, 0, 1.05) @ RY(math.radians(18)), bevel=0.08, seg=2)  # язычок на подъёме

    def gold(bm):
        for z in (2.2, 1.72):
            rbox(bm, (0.36, 0.1, 0.34), T(0.28, -0.6, z), bevel=0.04, seg=2)  # пряжка
            rbox(bm, (0.08, 0.12, 0.42), T(0.28, -0.64, z), bevel=0.02, seg=1)
        rbox(bm, (1.58, 1.28, 0.1), T(-0.02, 0, 2.58), bevel=0.04, seg=2)  # кайма отворота
        rbox(bm, (1.58, 1.28, 0.1), T(-0.02, 0, 3.12), bevel=0.04, seg=2)
        # корень крыла
        slab(bm, chaikin([(-0.2, 1.7), (-0.5, 2.05), (-0.85, 1.9), (-0.9, 1.5), (-0.55, 1.35)], 2), 0.16, bevel=0.05, seg=2, y0=-0.62)

    def metal(bm):
        sphere(bm, 1.0, (2.0, 0.0, 0.52), scale=(0.62, 0.58, 0.42), seg=16, ring=9)  # носок
        for x, z in [(-0.5, 2.2), (0.55, 2.2), (-0.5, 1.72), (0.55, 1.72)]:
            rivet(bm, x, -0.58, z, 0.07)
        for x in (1.6, 1.95, 2.3):
            rivet(bm, x, -0.52, 0.3 + (x - 1.6) * 0.25, 0.06)

    def stitch(bm):
        for i in range(8):
            x = -0.45 + i * 0.33
            rbox(bm, (0.17, 0.05, 0.05), T(x, -0.5, 0.34), bevel=0.01, seg=1)

    def wing(bm):
        fan(bm, (-0.62, 1.7), [(28, 1.7), (48, 2.0), (68, 2.3), (88, 2.4), (108, 2.1)], width=0.62, y0=-0.05, ystep=0.05)

    def glow(bm):
        sphere(bm, 0.17, (-0.55, -0.73, 1.7), scale=(1, 0.6, 1), seg=10, ring=6)

    return build3("ItemMoveSpeedIcon", {"Boot": boot, "Sole": sole, "Strap": strap, "Gold": gold, "Metal": metal, "Stitch": stitch, "Wing": wing, "Glow": glow})


# ---------------------------------------------------------------- Скорость атаки: песочные часы с крыльями


def build_atkspeed():
    def glass(bm):
        half = [(0.02, 1.95), (0.55, 1.93), (0.95, 1.8), (1.12, 1.5), (1.05, 1.1), (0.7, 0.65), (0.4, 0.3), (0.16, 0.1), (0.12, 0.0)]
        prof = half + [(r, -z) for r, z in reversed(half[:-1])]
        lathe(bm, prof, sides=20, axis="Z")

    def sand(bm):
        # куча внизу, оставшийся песок вверху (воронка) и струйка
        lathe(bm, [(0.01, -1.1), (0.5, -1.5), (0.82, -1.72), (0.7, -1.78), (0.01, -1.78)], sides=18, axis="Z")
        lathe(bm, [(0.01, 1.62), (0.7, 1.55), (0.62, 1.2), (0.3, 0.7), (0.01, 0.55)], sides=18, axis="Z")
        cyl(bm, 0.04, 1.5, T(0, 0, -0.35), sides=6)

    def frame(bm):
        for s in (1, -1):
            # плита: ободок и диск
            lathe(bm, [(0.0, 2.0 * s), (1.35, 2.0 * s), (1.5, 2.06 * s), (1.5, 2.2 * s), (1.35, 2.3 * s), (0.0, 2.3 * s)], sides=24, axis="Z")
            lathe(bm, [(0.0, 2.3 * s), (0.7, 2.3 * s), (0.78, 2.38 * s), (0.5, 2.5 * s), (0.0, 2.52 * s)], sides=18, axis="Z")  # колпачок
        for k in range(4):
            a = math.radians(45 + 90 * k)
            x, y = math.cos(a) * 1.18, math.sin(a) * 1.18
            cyl(bm, 0.12, 4.4, T(x, y, 0), sides=10)
            for z in (1.2, -1.2):
                cyl(bm, 0.18, 0.12, T(x, y, z), sides=10)  # кольца на стойках

    def gold(bm):
        for s in (1, -1):
            lathe(bm, [(1.5, 2.08 * s), (1.58, 2.14 * s), (1.5, 2.2 * s)], sides=24, axis="Z")  # кайма плиты
        for side in (1, -1):  # корень крыла на стойке
            slab(bm, chaikin([(side * 0.95, 0.9), (side * 1.45, 0.75), (side * 1.55, 0.1), (side * 1.15, -0.2), (side * 0.9, 0.2)], 2), 0.26, bevel=0.07, seg=1, y0=-0.05)
        sphere(bm, 0.2, (0, 0, 2.6), seg=10, ring=6)
        sphere(bm, 0.2, (0, 0, -2.6), seg=10, ring=6)
        for k in range(4):
            a = math.radians(45 + 90 * k)
            for s in (1, -1):
                sphere(bm, 0.11, (math.cos(a) * 1.18, math.sin(a) * 1.18, 2.36 * s), seg=6, ring=4)

    def wing(bm):
        for side in (1, -1):
            specs = [(22, 2.35), (52, 2.3), (82, 1.95), (110, 1.4)]
            for i, (ang, length) in enumerate(specs):
                pts = chaikin(feather_pts(length, 0.66), 1)
                pts = rot_pts(pts, math.radians(ang))
                pts = [((1.3 - x) if side == 1 else (-1.3 + x), 0.3 + z) for x, z in pts]
                slab(bm, pts, 0.16, bevel=0.04, seg=1, y0=0.0 - i * 0.04)

    def glow(bm):
        for z in (1.0, -0.2, -1.3):
            sphere(bm, 0.07, (0.0, 0.0, z), seg=6, ring=4)
        cyl(bm, 0.03, 0.9, T(0, 0, 0.2), sides=6)

    return build3("ItemAtkSpeedIcon", {"Glass": glass, "Sand": sand, "Frame": frame, "Gold": gold, "Wing": wing, "Glow": glow})


# ---------------------------------------------------------------- Урон: точило с клинком


def build_damage():
    Z0 = 0.3

    def stone(bm):
        prof = [(0.0, -0.5), (0.36, -0.5), (0.4, -0.45), (0.85, -0.45), (0.9, -0.5), (1.1, -0.5), (1.15, -0.45), (1.5, -0.45), (1.55, -0.5), (1.75, -0.5), (1.88, -0.42), (1.94, -0.28), (1.94, 0.28), (1.88, 0.42), (1.75, 0.5), (0.0, 0.5)]
        lathe(bm, prof, sides=30, axis="Y", origin=Vector((0, 0, Z0)))

    def wood(bm):
        # A-образные ножки позади камня, перекладины, корыто и ручка-рукоять кривошипа
        for s in (-1, 1):
            rbox(bm, (0.7, 0.62, 4.2), T(s * 2.0, 0.78, -0.75) @ RY(-s * math.radians(17)), bevel=0.12, seg=2)
        rbox(bm, (4.3, 0.6, 0.42), T(0, 0.78, -2.35), bevel=0.08, seg=2)  # нижняя перекладина
        rbox(bm, (2.9, 0.6, 0.45), T(0, 0.78, Z0 + 0.55), bevel=0.08, seg=2)  # верхняя
        rbox(bm, (3.4, 1.5, 0.75), T(0, 0.1, -2.05), bevel=0.14, seg=3)  # корыто с водой
        cyl(bm, 0.2, 0.7, T(1.25, -1.15, -0.42) @ RX(math.pi / 2), sides=12)  # ручка

    def metal(bm):
        lathe(bm, [(0.0, -0.62), (0.46, -0.62), (0.52, -0.55), (0.52, -0.5), (0.0, -0.5)], sides=18, axis="Y", origin=Vector((0, 0, Z0)))  # ступица
        cyl(bm, 0.16, 2.4, T(0, 0.1, Z0) @ RX(math.pi / 2), sides=10)  # ось
        # кривошип
        rbox(bm, (1.5, 0.2, 0.24), T(0.6, -0.78, Z0 - 0.4) @ RY(math.radians(35)), bevel=0.05, seg=2)
        # железные скобы на ножках
        for s in (-1, 1):
            rbox(bm, (0.66, 0.68, 0.18), T(s * 1.62, 0.78, 0.05) @ RY(-s * math.radians(14)), bevel=0.04, seg=2)
            rbox(bm, (0.66, 0.68, 0.18), T(s * 2.1, 0.78, -1.7) @ RY(-s * math.radians(14)), bevel=0.04, seg=2)
        for x, z in [(-1.62, 0.05), (1.62, 0.05), (-2.1, -1.7), (2.1, -1.7), (0.0, -2.1)]:
            rivet(bm, x, 0.46, z + (0 if abs(x) < 1 else 0), 0.07)

    def blade(bm):
        ang = math.radians(55)
        M = T(1.38, -0.74, Z0 + 1.0) @ RY(ang)  # остриё на краю камня, клинок вверх-вправо
        t = bmesh.new()
        slab(t, chaikin([(0.0, 0.0), (0.4, 0.6), (0.44, 3.1), (-0.44, 3.1), (-0.4, 0.6)], 1), 0.12, bevel=0.03, seg=2)
        xform(t, M)
        append_bm(bm, t)

    def guard(bm):
        ang = math.radians(55)
        M = T(1.38, -0.74, Z0 + 1.0) @ RY(ang)
        t = bmesh.new()
        rbox(t, (1.5, 0.24, 0.22), T(0, 0, 3.2), bevel=0.05, seg=2)
        sphere(t, 0.2, (-0.7, 0, 3.2), seg=8, ring=5)
        sphere(t, 0.2, (0.7, 0, 3.2), seg=8, ring=5)
        sphere(t, 0.3, (0, 0, 4.55), seg=10, ring=6)
        xform(t, M)
        append_bm(bm, t)

    def grip(bm):
        ang = math.radians(55)
        M = T(1.38, -0.74, Z0 + 1.0) @ RY(ang)
        t = bmesh.new()
        cyl(t, 0.15, 1.1, T(0, 0, 3.85), sides=10)
        for z in (3.5, 3.85, 4.2):
            cyl(t, 0.17, 0.07, T(0, 0, z), sides=10)
        xform(t, M)
        append_bm(bm, t)

    def sparks(bm):
        P = Vector((1.38, -0.86, Z0 + 1.0))
        dirs = [(-0.4, 1.0), (-0.9, 0.9), (0.1, 1.0), (-1.2, 0.5), (-0.65, 1.1), (0.4, 0.9)]
        for i, (dx, dz) in enumerate(dirs):
            d = Vector((dx, -0.1, dz)).normalized()
            cone(bm, P + d * (0.25 + 0.2 * i), d, 0.15 + 0.03 * (i % 2), 0.9 + 0.25 * (i % 3), sides=4)

    return build3("ItemDamageIcon", {"Stone": stone, "Wood": wood, "Metal": metal, "Blade": blade, "Gold": guard, "Grip": grip, "Sparks": sparks})


# ---------------------------------------------------------------- Макс. здоровье: сердце в железной оправе


def build_maxhp():
    S = 2.6
    H = heart_pts(S, 30)
    FH = heart_pts(S * 1.16, 30)

    def heart(bm):
        slab(bm, H, 1.15, bevel=0.34, seg=4, matrix=T(0, 0, 0.0))

    def frame(bm):
        slab(bm, FH, 0.5, bevel=0.1, seg=2, matrix=T(0, 0.6, -0.12))

    def gold(bm):
        for i in range(0, 30, 3):
            x, z = FH[i]
            if z > 0.35:
                sphere(bm, 0.13, (x * 0.97, 0.3, z * 0.97 - 0.1), scale=(1, 0.6, 1), seg=8, ring=5)
        # корона-насечка сверху между долями
        rbox(bm, (0.5, 0.3, 0.5), T(0, -0.1, 3.9), bevel=0.08, seg=2)

    def shine(bm):
        sphere(bm, 0.5, (-1.35, -0.62, 3.65), scale=(1.0, 0.28, 0.6), seg=10, ring=6)
        sphere(bm, 0.16, (-0.65, -0.6, 4.05), scale=(1.0, 0.3, 0.8), seg=8, ring=5)

    def glow(bm):
        sphere(bm, 0.22, (0, -0.66, 3.0), scale=(1, 0.35, 1.2), seg=8, ring=6)

    return build3("ItemMaxHPIcon", {"Heart": heart, "Frame": frame, "Gold": gold, "Shine": shine, "Glow": glow})


# ---------------------------------------------------------------- Радиус подбора: подкова-магнит


def build_pickup():
    R = 1.55

    def body(bm):
        pts = [Vector((-R, 0, -0.3)), Vector((-R, 0, 0.9))]
        n = 22
        for i in range(1, n):
            a = math.pi * (1.0 - i / n)
            pts.append(Vector((math.cos(a) * R, 0, 0.9 + math.sin(a) * R)))
        pts += [Vector((R, 0, 0.9)), Vector((R, 0, -0.3))]
        sweep(bm, pts, 0.52, sides=14, cap=True, squash=0.85)

    def tips(bm):
        for s in (-1, 1):
            lathe(bm, [(0.0, -1.25), (0.52, -1.25), (0.62, -1.15), (0.62, -0.1), (0.0, -0.1)], sides=16, axis="Z", origin=Vector((s * R, 0, 0.0)), squash=0.85)

    def band(bm):
        for s in (-1, 1):
            for z in (-0.12, 0.14):
                lathe(bm, [(0.0, z - 0.07), (0.62, z - 0.07), (0.66, z - 0.03), (0.66, z + 0.03), (0.62, z + 0.07), (0.0, z + 0.07)], sides=16, axis="Z", origin=Vector((s * R, 0, 0.0)), squash=0.85)

    def stripe(bm):
        # светлая полоса вдоль дуги (блик)
        pts = []
        n = 18
        for i in range(n + 1):
            a = math.pi * (0.1 + 0.8 * i / n)
            pts.append(Vector((math.cos(a) * R, -0.42, 0.9 + math.sin(a) * R * 1.0)))
        sweep(bm, pts, 0.08, sides=6, cap=True)

    def glow(bm):
        for x, z in [(-0.55, -1.6), (0.0, -1.85), (0.55, -1.6), (-0.25, -1.4), (0.3, -1.45)]:
            sphere(bm, 0.14, (x, -0.1, z), scale=(0.7, 0.7, 1.4), seg=6, ring=4)

    return build3("ItemPickupIcon", {"Body": body, "Tips": tips, "Band": band, "Stripe": stripe, "Glow": glow})


# ---------------------------------------------------------------- Удача: клевер-четырёхлистник


def build_luck():
    base = heart_pts(1.5, 28)

    def leaves(bm):
        for k in range(4):
            ang = math.radians(45 + 90 * k)
            pts = [(x + math.cos(ang) * 0.12, z + math.sin(ang) * 0.12) for x, z in rot_pts(base, ang - math.pi / 2)]
            slab(bm, pts, 0.5, bevel=0.2, seg=3)

    def vein(bm):
        for k in range(4):
            ang = math.radians(45 + 90 * k)
            d = Vector((math.cos(ang), 0, math.sin(ang)))
            cone(bm, (d.x * 0.3, -0.27, d.z * 0.3), (d.x, -0.04, d.z), 0.09, 1.0, sides=5, tip=0.03)

    def stem(bm):
        pts = [Vector((0.0, 0, 0.0)), Vector((0.12, 0, -0.9)), Vector((-0.15, 0, -1.7)), Vector((-0.55, 0, -2.4)), Vector((-1.0, 0, -2.7))]
        tube(bm, pts, 0.16, 0.07, sides=8)

    def dew(bm):
        sphere(bm, 0.2, (1.05, -0.35, 1.3), scale=(1, 0.6, 1.2), seg=10, ring=6)

    def glow(bm):
        for x, z, r in [(-2.2, 1.9, 0.16), (2.3, -0.6, 0.12), (-1.0, 2.6, 0.1), (0.9, 2.4, 0.13)]:
            sphere(bm, r, (x, -0.3, z), scale=(0.55, 0.55, 1.5), seg=6, ring=4)
            sphere(bm, r, (x, -0.3, z), scale=(1.5, 0.55, 0.55), seg=6, ring=4)

    return build3("ItemLuckIcon", {"Leaf": leaves, "Vein": vein, "Stem": stem, "Dew": dew, "Glow": glow})


# ---------------------------------------------------------------- Сложность: череп с рогами


def build_difficulty():
    def bone(bm):
        sphere(bm, 1.5, (0, 0, 1.4), scale=(1.0, 0.85, 0.95), seg=20, ring=12)
        rbox(bm, (1.5, 1.05, 0.85), T(0, -0.1, -0.1), bevel=0.2, seg=3)  # челюсть
        for s in (-1, 1):
            sphere(bm, 0.42, (s * 1.0, -0.55, 0.55), scale=(1, 0.8, 0.8), seg=10, ring=6)  # скулы
        for x in (-0.48, -0.16, 0.16, 0.48):
            rbox(bm, (0.26, 0.2, 0.42), T(x, -0.62, -0.62), bevel=0.05, seg=2)  # зубы

    def eyes(bm):
        for s in (-1, 1):
            sphere(bm, 0.46, (s * 0.62, -0.98, 1.35), scale=(1, 0.5, 1.15), seg=10, ring=6)
        t = bmesh.new()
        lathe(t, [(0.3, 0.0), (0.04, 0.55)], sides=3, axis="Z")
        xform(t, T(0, -1.18, 0.55) @ RX(math.radians(115)))
        append_bm(bm, t)

    def horn(bm):
        for s in (-1, 1):
            pts = [Vector((s * 1.1, 0, 2.0)), Vector((s * 1.8, 0, 2.15)), Vector((s * 2.4, 0, 2.8)), Vector((s * 2.55, 0, 3.7)), Vector((s * 2.2, 0, 4.6)), Vector((s * 1.8, 0, 5.1))]
            tube(bm, pts, 0.62, 0.0, sides=12)

    def gold(bm):
        for s in (-1, 1):
            sphere(bm, 0.58, (s * 1.18, 0, 2.05), scale=(1, 0.95, 0.85), seg=10, ring=6)  # колпачок рога

    def glow(bm):
        for s in (-1, 1):
            sphere(bm, 0.24, (s * 0.62, -1.18, 1.35), scale=(1, 0.4, 1.1), seg=8, ring=5)

    return build3("ItemDifficultyIcon", {"Bone": bone, "Eyes": eyes, "Horn": horn, "Gold": gold, "Glow": glow})


# ---------------------------------------------------------------- Шипы: круглый щит с шипами


def build_thorns():
    def shield(bm):
        lathe(bm, [(0.0, -0.62), (0.5, -0.62), (0.7, -0.5), (1.5, -0.46), (1.8, -0.34), (1.9, -0.1), (1.9, 0.3), (0.0, 0.4)], sides=30, axis="Y")

    def rim(bm):
        ring_xz(bm, 1.92, 0.24, sides=32, tube_sides=8)

    def strap(bm):
        for a in (0, 90):
            rbox(bm, (0.34, 0.16, 3.7), T(0, -0.56, 0) @ RY(math.radians(a)), bevel=0.05, seg=2)
        for a in (45, 135):
            rbox(bm, (0.26, 0.12, 2.6), T(0, -0.53, 0) @ RY(math.radians(a)), bevel=0.04, seg=2)

    def spike(bm):
        for k in range(8):
            a = 2 * math.pi * k / 8
            d = Vector((math.cos(a), -0.05, math.sin(a)))
            cone(bm, (d.x * 1.95, 0, d.z * 1.95), (d.x, 0, d.z), 0.3, 1.15, sides=8)
        cone(bm, (0, -0.85, 0), (0, -1, 0), 0.34, 1.0, sides=10)
        for k in range(4):
            a = 2 * math.pi * k / 4 + math.pi / 4
            d = Vector((math.cos(a), 0, math.sin(a)))
            cone(bm, (d.x * 1.15, -0.58, d.z * 1.15), (d.x * 0.25, -1, d.z * 0.25), 0.2, 0.6, sides=6)

    def gold(bm):
        lathe(bm, [(0.0, -0.9), (0.62, -0.75), (0.66, -0.6), (0.0, -0.58)], sides=18, axis="Y")  # бляха в центре
        for k in range(12):
            a = 2 * math.pi * k / 12
            sphere(bm, 0.1, (math.cos(a) * 1.5, -0.5, math.sin(a) * 1.5), scale=(1, 0.6, 1), seg=6, ring=4)

    def glow(bm):
        for k in range(8):
            a = 2 * math.pi * k / 8
            d = Vector((math.cos(a), 0, math.sin(a)))
            sphere(bm, 0.1, d * 2.95 + Vector((0, -0.04, 0)), seg=6, ring=4)

    return build3("ItemThornsIcon", {"Shield": shield, "Rim": rim, "Strap": strap, "Spike": spike, "Gold": gold, "Glow": glow})


# ---------------------------------------------------------------- Ток: молния в железном кольце


def build_shock():
    BOLT = [(0.1, 1.9), (0.95, 1.9), (0.3, 0.55), (1.0, 0.55), (-0.6, -2.0), (-0.15, -0.25), (-0.9, -0.25)]

    def bolt(bm):
        slab(bm, [(x * 1.2, z * 1.2) for x, z in BOLT], 0.9, bevel=0.2, seg=3, y0=-0.3)

    def core(bm):
        # светлая сердцевина: тот же контур, но меньше, чуть ближе к зрителю
        cx, cz = 0.1, -0.1
        slab(bm, [(cx + (x * 1.2 - cx) * 0.5, cz + (z * 1.2 - cz) * 0.5) for x, z in BOLT], 0.9, bevel=0.1, seg=2, y0=-0.34)

    def ring(bm):
        ring_xz(bm, 2.55, 0.34, sides=34, tube_sides=10)

    def gold(bm):
        for k in range(4):
            a = math.pi / 2 * k + math.pi / 4
            rbox(bm, (0.6, 0.62, 0.6), T(math.cos(a) * 2.55, 0, math.sin(a) * 2.55) @ RY(-a), bevel=0.08, seg=2)
            rivet(bm, math.cos(a) * 2.55, -0.34, math.sin(a) * 2.55, 0.09)
        for k in range(12):
            a = 2 * math.pi * k / 12
            rivet(bm, math.cos(a) * 2.55, -0.33, math.sin(a) * 2.55, 0.06)

    def back(bm):
        lathe(bm, [(0.0, 0.35), (2.35, 0.35), (2.45, 0.28), (2.45, 0.1), (0.0, 0.1)], sides=34, axis="Y")

    def spark(bm):
        for k in range(8):
            a = 2 * math.pi * k / 8 + 0.2
            d = Vector((math.cos(a), -0.1, math.sin(a)))
            cone(bm, d * 2.2, d, 0.07, 0.35, sides=4)

    return build3("ItemShockIcon", {"Bolt": bolt, "Core": core, "Ring": ring, "Gold": gold, "Back": back, "Spark": spark})


# ---------------------------------------------------------------- Стойка: меч в камне


def build_stance():
    def stone(bm):
        rock(bm, 1.55, (0, 0, 0.15), scale=(1.55, 1.0, 0.6), seed=3, subdiv=3, jitter=0.1)
        rock(bm, 0.7, (-1.5, -0.35, 0.05), scale=(1.0, 0.8, 0.6), seed=7, subdiv=2, jitter=0.12)
        rock(bm, 0.55, (1.55, -0.3, 0.0), scale=(1.0, 0.8, 0.55), seed=11, subdiv=2, jitter=0.12)

    def moss(bm):
        for x, y, z, r in [(-0.7, -0.55, 0.85, 0.3), (0.5, -0.6, 0.9, 0.24), (-1.1, -0.5, 0.6, 0.2)]:
            sphere(bm, r, (x, y, z), scale=(1.3, 0.5, 0.7), seg=8, ring=5)

    def blade(bm):
        slab(bm, [(0.0, 0.25), (-0.5, 0.9), (-0.5, 3.4), (0.0, 3.6), (0.5, 3.4), (0.5, 0.9)], 0.2, bevel=0.05, seg=2)

    def fuller(bm):
        slab(bm, [(0.0, 1.0), (-0.1, 1.2), (-0.1, 3.2), (0.1, 3.2), (0.1, 1.2)], 0.3, bevel=0.03, seg=1)

    def guard(bm):
        rbox(bm, (2.6, 0.42, 0.36), T(0, 0, 3.7), bevel=0.09, seg=2)
        for s in (-1, 1):
            sphere(bm, 0.26, (s * 1.4, 0, 3.7), seg=8, ring=5)
            cone(bm, (s * 1.2, 0, 3.7), (s * 0.5, 0, -1), 0.14, 0.5, sides=6)
        rbox(bm, (0.7, 0.5, 0.5), T(0, 0, 3.7), bevel=0.1, seg=2)
        sphere(bm, 0.4, (0, 0, 5.45), seg=10, ring=6)  # навершие

    def grip(bm):
        lathe(bm, [(0.0, 3.95), (0.2, 3.95), (0.22, 4.1), (0.2, 4.2), (0.22, 4.35), (0.2, 4.45), (0.22, 4.6), (0.2, 4.7), (0.22, 4.85), (0.2, 4.95), (0.0, 5.05)], sides=10, axis="Z")

    def rune(bm):
        sphere(bm, 0.12, (0.0, -0.58, 0.45), scale=(1, 0.4, 1.6), seg=6, ring=4)
        for x, z in [(-0.9, 0.35), (0.95, 0.3)]:
            sphere(bm, 0.1, (x, -0.56, z), scale=(1.5, 0.4, 0.9), seg=6, ring=4)
        sphere(bm, 0.2, (0, -0.2, 5.45 - 0.25), scale=(0.5, 0.3, 0.5), seg=6, ring=4)

    return build3("ItemStanceIcon", {"Stone": stone, "Moss": moss, "Blade": blade, "Fuller": fuller, "Gold": guard, "Grip": grip, "Rune": rune})


# ---------------------------------------------------------------- Сундучный бонус: сундук с монетами


def build_chestbonus():
    BW, BD, BH = 3.0, 2.0, 1.4
    LID = math.radians(-32)

    def lid_m(extra=None):
        return T(0, BD / 2, BH) @ RX(LID) @ T(0, -BD / 2, 0.0)

    def wood(bm):
        rbox(bm, (BW, BD, BH), T(0, 0, BH / 2), bevel=0.12, seg=3)
        t = bmesh.new()
        lathe(t, [(0.0, -BW / 2), (0.98, -BW / 2), (0.98, BW / 2), (0.0, BW / 2)], sides=20, axis="X", origin=Vector((0, BD / 2 - BD / 2, 0.0)))
        xform(t, lid_m() @ T(0, BD / 2, 0.02))
        append_bm(bm, t)

    def iron(bm):
        for x in (-1.0, 1.0):
            rbox(bm, (0.3, BD + 0.1, BH + 0.06), T(x, 0, BH / 2), bevel=0.05, seg=2)
            t = bmesh.new()
            lathe(t, [(0.0, -0.15), (1.04, -0.15), (1.04, 0.15), (0.0, 0.15)], sides=20, axis="X", origin=Vector((x, 0, 0)))
            xform(t, lid_m() @ T(0, BD / 2, 0.02))
            append_bm(bm, t)
        for sx in (-1, 1):
            for sy in (-1, 1):
                rbox(bm, (0.5, 0.5, 0.5), T(sx * (BW / 2 - 0.1), sy * (BD / 2 - 0.1), 0.18), bevel=0.06, seg=1)

    def lock(bm):
        rbox(bm, (0.62, 0.2, 0.72), T(0, -BD / 2 - 0.06, BH - 0.2), bevel=0.06, seg=2)
        sphere(bm, 0.12, (0, -BD / 2 - 0.2, BH - 0.12), scale=(1, 0.5, 1), seg=8, ring=5)

    def coin(bm):
        def c(x, y, z, rx, rz=0.0, r=0.42):
            t = bmesh.new()
            lathe(t, [(0.0, -0.08), (r - 0.06, -0.08), (r, -0.04), (r, 0.04), (r - 0.06, 0.08), (0.0, 0.08)], sides=14, axis="Y")
            xform(t, T(x, y, z) @ RX(rx) @ RZ(rz))
            append_bm(bm, t)
        # куча в проёме
        sphere(bm, 1.0, (0.0, 0.05, BH + 0.05), scale=(1.15, 0.7, 0.42), seg=12, ring=7)
        c(-0.6, 0.0, BH + 0.4, math.radians(75), 0.3)
        c(0.1, -0.1, BH + 0.55, math.radians(90), -0.2)
        c(0.7, 0.05, BH + 0.38, math.radians(70), 0.1)
        c(-0.2, 0.1, BH + 0.78, math.radians(80), 0.5)
        c(0.4, 0.05, BH + 0.78, math.radians(100), -0.4)
        # монеты, упавшие впереди
        c(1.05, -1.55, 0.1, math.radians(88), 0.3, 0.48)
        c(1.8, -1.3, 0.08, math.radians(95), -0.4, 0.48)
        c(-1.7, -1.45, 0.1, math.radians(85), 0.2, 0.48)

    def glow(bm):
        for x, y, z in [(-0.3, -0.5, BH + 1.1), (0.8, -0.4, BH + 1.0), (-1.0, -0.4, BH + 0.9), (0.1, -0.5, BH + 1.45)]:
            sphere(bm, 0.12, (x, y, z), scale=(0.5, 0.5, 1.6), seg=6, ring=4)
            sphere(bm, 0.12, (x, y, z), scale=(1.6, 0.5, 0.5), seg=6, ring=4)

    return build3("ItemChestBonusIcon", {"Wood": wood, "Iron": iron, "Lock": lock, "Coin": coin, "Glow": glow})


BUILD3 = {
    "ItemAtkSpeedIcon": build_atkspeed,
    "ItemMaxHPIcon": build_maxhp,
    "ItemDamageIcon": build_damage,
    "ItemMoveSpeedIcon": build_movespeed,
    "ItemPickupIcon": build_pickup,
    "ItemLuckIcon": build_luck,
    "ItemDifficultyIcon": build_difficulty,
    "ItemThornsIcon": build_thorns,
    "ItemShockIcon": build_shock,
    "ItemStanceIcon": build_stance,
    "ItemChestBonusIcon": build_chestbonus,
}


def build_all(names=None):
    report = {}
    for name in names or list(BUILD3):
        objs = BUILD3[name]()
        d = {o.name: tris(o) for o in objs}
        d["_total"] = sum(tris(o) for o in objs)
        report[name] = d
    return report


def export_all(folder, names=None):
    os.makedirs(folder, exist_ok=True)
    out = {}
    for name in names or list(BUILD3):
        col = bpy.data.collections.get("GF3_" + name)
        bpy.ops.object.select_all(action="DESELECT")
        for o in col.objects:
            o.delta_location = (0, 0, 0)
            o.select_set(True)
        path = os.path.join(folder, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True, export_materials="NONE", export_yup=True)
        out[name] = path
    return out


# ---------------------------------------------------------------- просмотр в Blender (в экспорт не идёт)

PREVIEW5 = {
    "Boot": (0.45, 0.25, 0.12, 0.55, 0.0), "Sole": (0.12, 0.08, 0.06, 0.6, 0.0), "Strap": (0.25, 0.13, 0.07, 0.55, 0.0), "Gold": (0.9, 0.65, 0.2, 0.25, 1.0),
    "Metal": (0.7, 0.72, 0.78, 0.25, 1.0), "Stitch": (0.8, 0.7, 0.5, 0.8, 0.0), "Wing": (0.92, 0.9, 0.82, 0.7, 0.0), "Glow": (0.3, 0.9, 1.0, 0.3, 0.0),
    "Glass": (0.7, 0.85, 0.9, 0.05, 0.0), "Sand": (0.9, 0.7, 0.25, 0.7, 0.0), "Frame": (0.3, 0.3, 0.34, 0.35, 1.0),
    "Stone": (0.5, 0.5, 0.47, 0.9, 0.0), "Wood": (0.4, 0.25, 0.12, 0.7, 0.0), "Blade": (0.75, 0.78, 0.84, 0.2, 1.0), "Grip": (0.2, 0.1, 0.06, 0.6, 0.0),
    "Sparks": (1.0, 0.5, 0.1, 0.3, 0.0), "Heart": (0.75, 0.08, 0.1, 0.25, 0.0), "Shine": (1.0, 0.8, 0.8, 0.3, 0.0), "Tips": (0.75, 0.78, 0.82, 0.25, 1.0),
    "Band": (0.9, 0.65, 0.2, 0.25, 1.0), "Body": (0.7, 0.1, 0.1, 0.3, 0.0), "Stripe": (1.0, 0.6, 0.6, 0.3, 0.0), "Leaf": (0.15, 0.6, 0.2, 0.4, 0.0),
    "Vein": (0.1, 0.4, 0.15, 0.4, 0.0), "Stem": (0.1, 0.35, 0.12, 0.4, 0.0), "Dew": (0.7, 0.9, 1.0, 0.05, 0.0), "Bone": (0.85, 0.82, 0.7, 0.6, 0.0),
    "Eyes": (0.03, 0.02, 0.02, 0.8, 0.0), "Horn": (0.45, 0.32, 0.22, 0.5, 0.0), "Shield": (0.4, 0.24, 0.12, 0.7, 0.0), "Rim": (0.45, 0.47, 0.52, 0.3, 1.0),
    "Spike": (0.75, 0.77, 0.82, 0.25, 1.0), "Bolt": (0.3, 0.7, 1.0, 0.3, 0.0), "Core": (0.9, 1.0, 1.0, 0.3, 0.0), "Ring": (0.35, 0.37, 0.42, 0.3, 1.0),
    "Back": (0.12, 0.12, 0.16, 0.8, 0.0), "Spark": (0.5, 0.9, 1.0, 0.3, 0.0), "Moss": (0.2, 0.45, 0.15, 0.8, 0.0), "Fuller": (0.45, 0.48, 0.54, 0.3, 1.0),
    "Rune": (0.4, 0.9, 1.0, 0.3, 0.0), "Iron": (0.25, 0.26, 0.3, 0.35, 1.0), "Lock": (0.9, 0.65, 0.2, 0.25, 1.0), "Coin": (0.95, 0.75, 0.15, 0.25, 1.0),
    "Strap": (0.25, 0.13, 0.07, 0.55, 0.0),
}


def preview5(x0=6000.0, step=9.0, names=None):
    for i, name in enumerate(names or list(BUILD3)):
        for o in bpy.data.collections["GF3_" + name].objects:
            o.delta_location = (x0 + i * step, 0, 0)
            base = o.name.split(".")[0]
            c = PREVIEW5.get(base, (0.5, 0.5, 0.5, 0.5, 0.0))
            key = "GFV5_" + base
            m = bpy.data.materials.get(key) or bpy.data.materials.new(key)
            m.use_nodes = True
            b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            b.inputs["Base Color"].default_value = (c[0], c[1], c[2], 1)
            b.inputs["Roughness"].default_value = c[3]
            b.inputs["Metallic"].default_value = c[4]
            if base in ("Glow", "Sparks", "Core", "Bolt", "Spark", "Rune"):
                try:
                    b.inputs["Emission Color"].default_value = (c[0], c[1], c[2], 1)
                    b.inputs["Emission Strength"].default_value = 3.0
                except KeyError:
                    pass
            o.data.materials.clear()
            o.data.materials.append(m)
