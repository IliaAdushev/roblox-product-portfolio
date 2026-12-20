"""Свои модели оружия Grimforge по мотивам ориентиров Ильи (задача У4).

Запуск внутри Blender (Blender MCP):
    exec(open("<путь>/grimforge/tools/u4_weapons_blender.py").read())
    build_all()            # коллекции GF_<Имя> с частями
    export_all("<папка>")  # <папка>/<Имя>.glb

1 единица Blender = 1 студ. Длинная ось каждой модели идёт по +Y Blender (после glTF это -Z, остриё
вперёд, как у нынешних Arrow и Knife), бутылка стоит по +Z (вверх). Части одной модели разделены по
материалу (серебро, дерево, кожа...): в Studio каждая становится MeshPart, цвет и материал ставит Studio.
Без текстур. Гравировка тонкими полосками поверх клинка.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

MODELS = [
    "SwordBlade",
    "Arrow",
    "BowIcon",
    "Knife",
    "MolotovBottle",
    "WaterStaffIcon",
    "FireStaffIcon",
]


# ---------------------------------------------------------------- общие куски


def collection(name):
    col = bpy.data.collections.get(name)
    if col:
        for o in list(col.objects):
            bpy.data.objects.remove(o, do_unlink=True)
    else:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def to_object(bm, name, col, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = smooth
    o = bpy.data.objects.new(name, me)
    col.objects.link(o)
    return o


def ring_frames(points):
    """Опорные оси вдоль ломаной (перенос без закручивания)."""
    frames = []
    t0 = (points[1] - points[0]).normalized()
    ref = Vector((1, 0, 0)) if abs(t0.x) < 0.9 else Vector((0, 0, 1))
    n = t0.cross(ref).normalized()
    for i, p in enumerate(points):
        if i == 0:
            t = t0
        elif i == len(points) - 1:
            t = (points[i] - points[i - 1]).normalized()
        else:
            t = (points[i + 1] - points[i - 1]).normalized()
        n = (n - t * n.dot(t)).normalized()
        b = t.cross(n).normalized()
        frames.append((t, n, b))
    return frames


def sweep(bm, points, radius, sides=8, cap=True, squash=1.0, twist=0.0):
    """Трубка по точкам. radius: число или функция f(доля 0..1). squash: сплющивание по b."""
    frames = ring_frames(points)
    rings = []
    count = len(points)
    for i, p in enumerate(points):
        f = i / (count - 1)
        r = radius(f) if callable(radius) else radius
        t, n, b = frames[i]
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides + twist * f
            off = n * math.cos(a) * r + b * math.sin(a) * r * squash
            ring.append(bm.verts.new(p + off))
        rings.append(ring)
    for i in range(count - 1):
        for k in range(sides):
            a, b2 = rings[i][k], rings[i][(k + 1) % sides]
            c, d = rings[i + 1][(k + 1) % sides], rings[i + 1][k]
            bm.faces.new((a, b2, c, d))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return rings


def lathe(bm, profile, sides=12, axis="Y", origin=Vector((0, 0, 0)), squash=1.0):
    """Тело вращения: profile = [(радиус, высота)], ось axis через origin. Концы с радиусом 0 сводятся в точку."""
    rings = []
    for r, h in profile:
        ring = []
        if r <= 1e-6:
            if axis == "Y":
                v = Vector((0, h, 0))
            elif axis == "X":
                v = Vector((h, 0, 0))
            else:
                v = Vector((0, 0, h))
            ring = [bm.verts.new(origin + v)]
        else:
            for k in range(sides):
                a = 2 * math.pi * k / sides
                c, s = math.cos(a) * r, math.sin(a) * r * squash
                if axis == "Y":
                    v = Vector((c, h, s))
                elif axis == "X":
                    v = Vector((h, c, s))
                else:
                    v = Vector((c, s, h))
                ring.append(bm.verts.new(origin + v))
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        if len(r0) == 1 and len(r1) == 1:
            continue
        if len(r0) == 1:
            for k in range(sides):
                bm.faces.new((r0[0], r1[(k + 1) % sides], r1[k]))
        elif len(r1) == 1:
            for k in range(sides):
                bm.faces.new((r0[k], r0[(k + 1) % sides], r1[0]))
        else:
            for k in range(sides):
                bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))
    if len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        bm.faces.new(rings[-1])
    return rings


def flat_blade(bm, length, width, thick, y0=0.0, rows=10, ridge=True):
    """Плоский клинок вдоль +Y: сечение ромб (кромки по X, рёбра по Z). width(f), thick(f): функции доли длины."""
    rings = []
    for i in range(rows + 1):
        f = i / rows
        y = y0 + length * f
        w, t = width(f), thick(f)
        if i == rows:
            rings.append([bm.verts.new((0, y, 0))])
            continue
        if ridge:
            pts = [(w, 0), (0, t), (-w, 0), (0, -t)]
        else:
            pts = [(w, 0), (w * 0.6, t), (-w * 0.6, t), (-w, 0), (-w * 0.6, -t), (w * 0.6, -t)]
        rings.append([bm.verts.new((x, y, z)) for x, z in pts])
    n = len(rings[0])
    for i in range(rows):
        r0, r1 = rings[i], rings[i + 1]
        if len(r1) == 1:
            for k in range(n):
                bm.faces.new((r0[k], r0[(k + 1) % n], r1[0]))
        else:
            for k in range(n):
                bm.faces.new((r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k]))
    bm.faces.new(list(reversed(rings[0])))


def strip(bm, a, b, width, normal, lift=0.004):
    """Тонкая полоска (гравировка) от a до b поверх поверхности с нормалью normal."""
    d = (b - a)
    side = d.cross(normal).normalized() * (width / 2)
    up = normal * lift
    v = [bm.verts.new(a - side + up), bm.verts.new(a + side + up), bm.verts.new(b + side + up), bm.verts.new(b - side + up)]
    bm.faces.new(v)


def merge(bm, dist=1e-4):
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


# ---------------------------------------------------------------- меч


def build_sword():
    col = collection("GF_SwordBlade")
    L = 4.6  # клинок, длинный и узкий
    W = 0.17  # полуширина у гарды
    # навершие у 0, рукоять до 1.15, гарда на 1.15, клинок 1.23 .. 5.83
    y_guard = 1.15
    y_blade = y_guard + 0.08

    bm = bmesh.new()
    flat_blade(
        bm,
        L,
        lambda f: W * (1 - 0.22 * f) * (1 if f < 0.8 else (1 - f) / 0.2),
        lambda f: 0.055 * (1 - 0.5 * f),
        y0=y_blade,
        rows=15,
    )
    blade = to_object(bm, "Blade", col, smooth=False)

    # гравировка: дол по центру обеих сторон и короткие насечки-знаки вдоль него
    bm = bmesh.new()
    for s in (1, -1):
        nrm = Vector((0, 0, s))
        z = 0.056 * s
        a, b = Vector((0, y_blade + 0.15, z * 0.98)), Vector((0, y_blade + L * 0.8, z * 0.6))
        strip(bm, a, b, 0.035, nrm, lift=0.002)
        for i in range(13):
            f = 0.06 + i * 0.056
            y = y_blade + L * f
            zz = 0.055 * (1 - 0.5 * f) * s
            cx = 0.055 if i % 2 == 0 else -0.055
            strip(bm, Vector((cx, y, zz)), Vector((cx, y + 0.09, zz)), 0.018, nrm, lift=0.003)
            strip(bm, Vector((cx - 0.025, y + 0.045, zz)), Vector((cx + 0.025, y + 0.045, zz)), 0.016, nrm, lift=0.003)
    engrave = to_object(bm, "Engrave", col, smooth=False)

    # гарда: прямой брус вдоль X, к концам толще, на концах гранёные утолщения
    bm = bmesh.new()
    prof = [(0.0, -0.78), (0.07, -0.78), (0.11, -0.74), (0.105, -0.64), (0.06, -0.56), (0.055, -0.3), (0.07, 0.0),
            (0.055, 0.3), (0.06, 0.56), (0.105, 0.64), (0.11, 0.74), (0.07, 0.78), (0.0, 0.78)]
    lathe(bm, prof, sides=6, axis="X", origin=Vector((0, y_guard, 0)), squash=0.7)
    # середина гарды: ромбик-утолщение у основания клинка
    lathe(bm, [(0, y_guard - 0.08), (0.13, y_guard), (0.1, y_guard + 0.1), (0, y_guard + 0.16)], sides=4, axis="Y", squash=0.55)
    guard = to_object(bm, "Guard", col, smooth=False)

    # рукоять: чёрная обмотка (кольцами)
    bm = bmesh.new()
    prof = []
    n = 9
    for i in range(n + 1):
        y = 0.18 + (y_guard - 0.08 - 0.18) * i / n
        prof.append((0.075 if i % 2 == 0 else 0.085, y))
    lathe(bm, [(0.0, 0.18)] + prof + [(0.0, y_guard - 0.08)], sides=8, axis="Y")
    grip = to_object(bm, "Grip", col)

    # навершие: шар-капля с серебряным кольцом
    bm = bmesh.new()
    lathe(bm, [(0, 0.0), (0.07, 0.01), (0.13, 0.06), (0.14, 0.11), (0.11, 0.16), (0.07, 0.19), (0.075, 0.21), (0, 0.22)],
          sides=10, axis="Y", squash=0.8)
    lathe(bm, [(0, y_guard - 0.12), (0.1, y_guard - 0.1), (0.1, y_guard - 0.06), (0, y_guard - 0.04)], sides=8, axis="Y")
    pommel = to_object(bm, "Pommel", col)

    return col, [blade, engrave, guard, grip, pommel]


# ---------------------------------------------------------------- стрела


def build_arrow():
    col = collection("GF_Arrow")
    total = 6.15
    y0 = -total / 2
    head = 0.75
    # древко
    bm = bmesh.new()
    lathe(bm, [(0, y0 + 0.05), (0.11, y0 + 0.08), (0.12, y0 + 0.3), (0.12, y0 + total - head - 0.1), (0, y0 + total - head)],
          sides=8, axis="Y")
    shaft = to_object(bm, "Shaft", col)
    # наконечник: серебряный лист и втулка
    bm = bmesh.new()
    flat_blade(bm, head, lambda f: 0.27 * math.sin(math.pi * min(1.0, 0.15 + f * 0.95)) * (1 - f) ** 0.25 + 0.0,
               lambda f: 0.07 * (1 - f), y0=y0 + total - head, rows=6)
    lathe(bm, [(0, y0 + total - head - 0.28), (0.13, y0 + total - head - 0.26), (0.15, y0 + total - head - 0.05),
               (0.09, y0 + total - head + 0.04), (0, y0 + total - head + 0.06)], sides=8, axis="Y")
    tip = to_object(bm, "Tip", col, smooth=False)
    # серебряные кольца на древке у оперения
    bm = bmesh.new()
    for y in (y0 + 0.28, y0 + 1.55):
        lathe(bm, [(0, y - 0.05), (0.145, y - 0.04), (0.145, y + 0.04), (0, y + 0.05)], sides=8, axis="Y")
    rings = to_object(bm, "Rings", col)
    # оперение: три пера
    bm = bmesh.new()
    for k in range(3):
        a = 2 * math.pi * k / 3 + math.pi / 2
        d = Vector((math.cos(a), 0, math.sin(a)))
        pts = [(0.09, 0.3), (0.3, 0.45), (0.33, 1.0), (0.22, 1.35), (0.09, 1.4)]
        vs = [bm.verts.new(Vector((0, y0 + p[1], 0)) + d * p[0]) for p in pts]
        bm.faces.new(vs)
    fletch = to_object(bm, "Fletch", col, smooth=False)
    return col, [shaft, tip, rings, fletch]


# ---------------------------------------------------------------- нож


def build_knife():
    col = collection("GF_Knife")
    total = 4.76
    y0 = -total / 2
    # снизу: кольцо 0..0.5, рукоять 0.5..1.6, гарда 1.6..1.85, клинок 1.85..4.76
    yb = y0 + 1.85
    L = total - 1.85

    def width(f):
        # лист: шире к трети длины, затем к острию
        return 0.34 * (0.72 + 0.6 * math.sin(math.pi * min(1, f * 1.35)) ** 0.7) * (1 - f) ** 0.55

    bm = bmesh.new()
    flat_blade(bm, L, width, lambda f: 0.09 * (1 - 0.6 * f), y0=yb, rows=12)
    blade = to_object(bm, "Blade", col, smooth=False)

    # узор: сплетённые V-линии у основания и рёбро-линия к острию (обе стороны)
    bm = bmesh.new()
    for s in (1, -1):
        nrm = Vector((0, 0, s))

        def zf(f):
            return 0.09 * (1 - 0.6 * f) * s * 0.5

        for j in range(3):
            y = yb + 0.25 + j * 0.22
            f = (y - yb) / L
            w = width(f) * 0.8
            strip(bm, Vector((-w, y, zf(f))), Vector((0, y + 0.3, zf(f) * 1.6)), 0.035, nrm, lift=0.01)
            strip(bm, Vector((w, y, zf(f))), Vector((0, y + 0.3, zf(f) * 1.6)), 0.035, nrm, lift=0.01)
        strip(bm, Vector((0, yb + 1.0, zf(0.35) * 1.8)), Vector((0, yb + L * 0.9, zf(0.9) * 1.6)), 0.03, nrm, lift=0.01)
    engrave = to_object(bm, "Engrave", col, smooth=False)

    # бронза: гарда-воротник, рукоять кольцами
    bm = bmesh.new()
    lathe(bm, [(0, y0 + 1.6), (0.24, y0 + 1.6), (0.33, y0 + 1.7), (0.3, y0 + 1.82), (0.2, y0 + 1.87), (0, y0 + 1.88)],
          sides=8, axis="Y", squash=0.75)
    prof = [(0, y0 + 0.45)]
    for i in range(6):
        y = y0 + 0.5 + i * 0.18
        prof += [(0.19, y), (0.22, y + 0.03), (0.22, y + 0.13), (0.19, y + 0.16)]
    prof += [(0, y0 + 1.6)]
    lathe(bm, prof, sides=8, axis="Y")
    bronze = to_object(bm, "Grip", col)

    # кольцо на конце (светлый камень)
    bm = bmesh.new()
    pts = []
    R = 0.24
    cy = y0 + 0.26
    for k in range(17):
        a = 2 * math.pi * k / 16
        pts.append(Vector((math.cos(a) * R, cy + math.sin(a) * R, 0)))
    sweep(bm, pts, 0.07, sides=6, cap=False, squash=1.4)
    merge(bm)
    ring = to_object(bm, "Ring", col)
    return col, [blade, engrave, bronze, ring]


# ---------------------------------------------------------------- бутылка


def build_bottle():
    col = collection("GF_MolotovBottle")
    # стоит по +Z, низ в 0, высота около 1.9 (как в У3)
    bm = bmesh.new()
    prof = [(0, 0.0), (0.3, 0.0), (0.34, 0.04), (0.35, 0.1), (0.35, 0.86), (0.32, 0.98), (0.22, 1.12), (0.14, 1.26),
            (0.12, 1.5), (0.14, 1.52), (0.145, 1.6), (0.12, 1.62), (0, 1.62)]
    lathe(bm, prof, sides=16, axis="Z")
    glass = to_object(bm, "Glass", col)
    # тряпка: скомканный жгут из горлышка, свисает на бок
    bm = bmesh.new()
    pts = [Vector((0, 0, 1.45)), Vector((0.0, 0, 1.7)), Vector((0.06, 0, 1.86)), Vector((0.18, 0.02, 1.9)),
           Vector((0.28, 0.03, 1.8)), Vector((0.34, 0.02, 1.6)), Vector((0.38, 0.0, 1.38)), Vector((0.42, -0.01, 1.2))]
    sweep(bm, pts, lambda f: 0.1 * (1 - 0.35 * f), sides=6, squash=0.55, twist=2.5)
    rag = to_object(bm, "Rag", col)
    return col, [glass, rag]


# ---------------------------------------------------------------- лук (только иконка)


def build_bow():
    col = collection("GF_BowIcon")
    # дуга в плоскости XY: рукоять у y=0, плечи к +Y и -Y, изгиб к -X (тетива по x=+0.?)
    H = 3.0  # половина высоты

    def limb_point(t):  # t: -1..1
        y = H * t
        x = -0.7 * (1 - t * t) + 0.18 * (abs(t) ** 6)  # концы чуть загнуты назад
        return Vector((x, y, 0))

    bm = bmesh.new()
    for sgn in (1, -1):
        pts = [limb_point(sgn * (0.17 + 0.8 * i / 16)) for i in range(17)]
        sweep(bm, pts, lambda f: 0.11 * (1 - 0.55 * f), sides=8, squash=0.7)
    limbs = to_object(bm, "Limbs", col)

    bm = bmesh.new()
    # серебряная рукоять с кольцами (по кривой середины)
    pts = [limb_point(-0.2 + 0.4 * i / 8) for i in range(9)]
    sweep(bm, pts, lambda f: 0.15 + 0.025 * math.sin(f * math.pi * 3) ** 2, sides=8, squash=0.85)
    for t in (-0.2, -0.17, 0.17, 0.2):
        p = limb_point(t)
        lathe(bm, [(0, -0.035), (0.17, -0.03), (0.17, 0.03), (0, 0.035)], sides=8, axis="Y", origin=p)
    # наконечники плеч
    for sgn in (1, -1):
        p = limb_point(sgn * 0.97)
        q = limb_point(sgn * 1.04)
        d = (q - p).normalized()
        pts = [p - d * 0.12, p, p + d * 0.12, p + d * 0.24]
        sweep(bm, pts, lambda f: 0.1 * (1 - f * 0.9), sides=6)
    silver = to_object(bm, "Silver", col)

    bm = bmesh.new()
    a, b = limb_point(0.97), limb_point(-0.97)
    sweep(bm, [a, b], 0.022, sides=4)
    string = to_object(bm, "String", col, smooth=False)
    # ось модели: длинная ось по +Y уже, верх лука на +Y
    return col, [limbs, silver, string]


# ---------------------------------------------------------------- водяной посох (только иконка)


def build_water_staff():
    col = collection("GF_WaterStaffIcon")
    top = 5.0
    # древко: тёмно-синее, чуть волнистое, к низу тоньше
    bm = bmesh.new()
    pts = [Vector((0.05 * math.sin(i * 0.9), 0.2 + (top - 0.75) * i / 20, 0.04 * math.cos(i * 0.7))) for i in range(21)]
    sweep(bm, pts, lambda f: 0.07 + 0.05 * f, sides=8)
    shaft = to_object(bm, "Shaft", col)
    # серебро: чаша под кристаллом, кольца, нижний наконечник
    bm = bmesh.new()
    lathe(bm, [(0, top - 0.85), (0.14, top - 0.8), (0.12, top - 0.7), (0.2, top - 0.6), (0.3, top - 0.45), (0.22, top - 0.43),
               (0.12, top - 0.55), (0, top - 0.56)], sides=8, axis="Y")
    for k in range(5):  # лепестки чаши
        a = 2 * math.pi * k / 5
        d = Vector((math.cos(a), 0, math.sin(a)))
        p0 = Vector((0, top - 0.55, 0)) + d * 0.18
        sweep(bm, [p0, p0 + d * 0.12 + Vector((0, 0.18, 0)), p0 + d * 0.1 + Vector((0, 0.34, 0))],
              lambda f: 0.05 * (1 - f * 0.8), sides=4)
    lathe(bm, [(0, -0.2), (0.07, 0.0), (0.09, 0.15), (0.07, 0.25), (0, 0.3)], sides=6, axis="Y")
    for y in (0.9, 2.3):
        lathe(bm, [(0, y - 0.04), (0.13, y - 0.03), (0.13, y + 0.03), (0, y + 0.04)], sides=8, axis="Y")
    silver = to_object(bm, "Silver", col)
    # кристалл-капля
    bm = bmesh.new()
    lathe(bm, [(0, top - 0.5), (0.14, top - 0.44), (0.24, top - 0.28), (0.25, top - 0.12), (0.2, top + 0.05), (0.11, top + 0.25),
               (0.04, top + 0.42), (0, top + 0.5)], sides=12, axis="Y")
    crystal = to_object(bm, "Crystal", col)
    # ленты воды: две спирали вокруг верхней половины, плоские
    bm = bmesh.new()
    for ph in (0.0, math.pi):
        pts = []
        for i in range(29):
            f = i / 28
            y = 1.6 + (top - 1.9) * f
            a = ph + f * 4.2 * math.pi
            r = 0.2 + 0.18 * math.sin(f * math.pi)
            pts.append(Vector((math.cos(a) * r, y, math.sin(a) * r)))
        sweep(bm, pts, lambda f: 0.09 * math.sin(math.pi * min(1, 0.08 + f * 0.92)) + 0.02, sides=6, squash=0.3)
    # всплеск над чашей
    pts = [Vector((0.15, top - 0.4, 0)), Vector((0.35, top - 0.1, 0.05)), Vector((0.55, top - 0.15, 0.1)), Vector((0.7, top - 0.45, 0.12))]
    sweep(bm, pts, lambda f: 0.1 * (1 - f * 0.7), sides=6, squash=0.35)
    water = to_object(bm, "Water", col)
    return col, [shaft, silver, crystal, water]


# ---------------------------------------------------------------- огненный посох (только иконка)


def build_fire_staff():
    col = collection("GF_FireStaffIcon")
    top = 5.0
    bm = bmesh.new()
    lathe(bm, [(0, 0.35), (0.075, 0.36), (0.08, 1.0), (0.09, 3.0), (0.1, top - 0.85), (0, top - 0.84)], sides=8, axis="Y")
    wood = to_object(bm, "Wood", col)
    bm = bmesh.new()
    # золото: нижний воротник, кольца, спираль-узор, когти вокруг кристалла
    lathe(bm, [(0, 0.15), (0.06, 0.2), (0.12, 0.3), (0.1, 0.45), (0.09, 0.5), (0, 0.52)], sides=6, axis="Y")
    for y in (1.2, 2.4, top - 1.2):
        lathe(bm, [(0, y - 0.05), (0.12, y - 0.04), (0.12, y + 0.04), (0, y + 0.05)], sides=8, axis="Y")
    pts = []
    for i in range(41):
        f = i / 40
        a = f * 6 * math.pi
        pts.append(Vector((math.cos(a) * 0.1, 0.6 + (top - 1.6) * f, math.sin(a) * 0.1)))
    sweep(bm, pts, 0.022, sides=4)
    lathe(bm, [(0, top - 0.95), (0.13, top - 0.9), (0.2, top - 0.72), (0.15, top - 0.6), (0, top - 0.58)], sides=8, axis="Y")
    for k in range(4):
        a = 2 * math.pi * k / 4 + math.pi / 4
        d = Vector((math.cos(a), 0, math.sin(a)))
        p0 = Vector((0, top - 0.7, 0)) + d * 0.12
        pts = [p0, p0 + d * 0.22 + Vector((0, 0.25, 0)), p0 + d * 0.26 + Vector((0, 0.6, 0)), p0 + d * 0.12 + Vector((0, 0.92, 0))]
        sweep(bm, pts, lambda f: 0.055 * (1 - 0.8 * f), sides=5)
    gold = to_object(bm, "Gold", col)
    # кристалл: гранёный (6 граней), вытянутый
    bm = bmesh.new()
    lathe(bm, [(0, top - 0.62), (0.2, top - 0.35), (0.26, top - 0.05), (0.2, top + 0.25), (0, top + 0.55)], sides=6, axis="Y")
    crystal = to_object(bm, "Crystal", col, smooth=False)
    # нижний наконечник: тёмная сталь, четыре грани
    bm = bmesh.new()
    lathe(bm, [(0, -0.75), (0.09, 0.05), (0.06, 0.18), (0, 0.2)], sides=4, axis="Y")
    steel = to_object(bm, "Steel", col, smooth=False)
    return col, [wood, gold, crystal, steel]


BUILDERS = {
    "SwordBlade": build_sword,
    "Arrow": build_arrow,
    "BowIcon": build_bow,
    "Knife": build_knife,
    "MolotovBottle": build_bottle,
    "WaterStaffIcon": build_water_staff,
    "FireStaffIcon": build_fire_staff,
}


def build_all():
    report = {}
    for name in MODELS:
        col, objs = BUILDERS[name]()
        report[name] = {o.name: tris(o) for o in objs}
        report[name]["_total"] = sum(tris(o) for o in objs)
    return report


def export_all(folder):
    import os

    os.makedirs(folder, exist_ok=True)
    out = {}
    for name in MODELS:
        col = bpy.data.collections.get("GF_" + name)
        bpy.ops.object.select_all(action="DESELECT")
        for o in col.objects:
            o.delta_location = (0, 0, 0)  # сдвиг из preview() в файл не идёт
            o.select_set(True)
        path = os.path.join(folder, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True,
                                  export_materials="NONE", export_yup=True)
        out[name] = path
    return out


# ---------------------------------------------------------------- только для просмотра в Blender

PREVIEW = {
    "Blade": (0.8, 0.82, 0.85), "Engrave": (0.25, 0.27, 0.3), "Guard": (0.75, 0.77, 0.8), "Grip": (0.04, 0.04, 0.04),
    "Pommel": (0.75, 0.77, 0.8), "Shaft": (0.35, 0.07, 0.05), "Tip": (0.8, 0.82, 0.85), "Rings": (0.8, 0.82, 0.85),
    "Fletch": (0.9, 0.88, 0.8), "Limbs": (0.4, 0.08, 0.06), "Silver": (0.8, 0.82, 0.85), "String": (0.7, 0.7, 0.7),
    "Ring": (0.82, 0.8, 0.72), "Glass": (0.1, 0.22, 0.08), "Rag": (0.15, 0.1, 0.07), "Crystal": (0.1, 0.3, 0.95),
    "Water": (0.5, 0.9, 1.0), "Wood": (0.3, 0.17, 0.08), "Gold": (0.85, 0.62, 0.2), "Steel": (0.2, 0.2, 0.22),
}
PREVIEW_MODEL = {
    ("FireStaffIcon", "Crystal"): (1, 0.45, 0.08), ("WaterStaffIcon", "Shaft"): (0.05, 0.1, 0.35),
    ("Knife", "Grip"): (0.6, 0.35, 0.15), ("Knife", "Blade"): (0.85, 0.83, 0.75), ("Knife", "Engrave"): (0.5, 0.25, 0.12),
}


def preview(x0=1000.0, step=2.2):
    """Раздвигает модели в ряд далеко от сцены и красит временными материалами (в экспорт не идут)."""
    for i, name in enumerate(MODELS):
        for o in bpy.data.collections["GF_" + name].objects:
            o.delta_location = (x0 + i * step, 0, 0)
            base = o.name.split(".")[0]
            c = PREVIEW_MODEL.get((name, base), PREVIEW.get(base, (0.5, 0.5, 0.5)))
            key = "GFV_" + name + "_" + base
            m = bpy.data.materials.get(key) or bpy.data.materials.new(key)
            m.use_nodes = True
            b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            b.inputs["Base Color"].default_value = (*c, 1)
            b.inputs["Metallic"].default_value = 0.8 if base in ("Blade", "Guard", "Pommel", "Tip", "Rings", "Silver", "Gold", "Steel") else 0.0
            b.inputs["Roughness"].default_value = 0.3
            o.data.materials.clear()
            o.data.materials.append(m)
