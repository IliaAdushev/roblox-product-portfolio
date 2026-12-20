"""Модели иконок синергий и легендарок Grimforge (задача Сн2, переделка в Blender, как У4).

Запуск внутри Blender (Blender MCP):
    exec(open("<путь>/grimforge/tools/sn2_weapons_blender.py").read())   # сам подгружает u4_weapons_blender.py
    build_all()                  # коллекции GF_<Имя> с частями, треугольники
    export_all("<папка>")        # <папка>/<Имя>.glb

Всё как в У4: 1 единица Blender = 1 студ, части разделены по материалу (цвет и материал ставит Studio из Config.Palette),
текстур нет. Плоские модели (SwordBowIcon, EarthStaffIcon, KnifeLIcon): длинная ось по +Y Blender (в Studio это -Z, остриё
вперёд), лицом к зрителю +Z Blender (+Y Studio). Стоячие (CanisterIcon, HellfireIcon): вверх +Z Blender, лицом к зрителю
-Y Blender (+Z Studio). Низ модели в нуле по длинной оси.
Модели: SwordBowIcon, EarthStaffIcon, HellfireIcon, CanisterIcon, KnifeLIcon.
"""

import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

_u4 = os.path.join(os.path.dirname(os.path.abspath(__file__)), "u4_weapons_blender.py") if "__file__" in globals() else None
if "lathe" not in globals():
    _path = _u4 if _u4 and os.path.exists(_u4) else "/Users/ilka/Desktop/Roblox/.claude/worktrees/grimforge-pm-design-7fae27/grimforge/tools/u4_weapons_blender.py"
    exec(open(_path).read(), globals())

SN2_MODELS = ["SwordBowIcon", "EarthStaffIcon", "HellfireIcon", "CanisterIcon", "KnifeLIcon"]


# ---------------------------------------------------------------- общие куски


def append_bm(bm, tmp):
    me = bpy.data.meshes.new("tmp")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def xform(bm, matrix, verts=None):
    bmesh.ops.transform(bm, matrix=matrix, verts=verts if verts is not None else bm.verts)


def rbox(bm, size, matrix, bevel=0.08, seg=2):
    """Параллелепипед со скруглёнными рёбрами: size (x, y, z), matrix ставит его на место."""
    t = bmesh.new()
    bmesh.ops.create_cube(t, size=1.0)
    for v in t.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    bmesh.ops.bevel(t, geom=list(t.edges), offset=bevel, segments=seg, profile=0.5, affect="EDGES")
    xform(t, matrix)
    append_bm(bm, t)


def rock(bm, radius, loc, scale=(1, 1, 1), seed=1, rot=None, subdiv=1, jitter=0.18):
    """Грубый камень: икосфера с неровностями, граненый."""
    t = bmesh.new()
    bmesh.ops.create_icosphere(t, subdivisions=subdiv, radius=radius)
    rnd = random.Random(seed)
    for v in t.verts:
        k = 1 + rnd.uniform(-jitter, jitter)
        v.co = Vector((v.co.x * scale[0] * k, v.co.y * scale[1] * k, v.co.z * scale[2] * k))
    if rot is not None:
        xform(t, Matrix.Rotation(rot[1], 4, "Z") @ Matrix.Rotation(rot[0], 4, "X"))
    xform(t, Matrix.Translation(loc))
    append_bm(bm, t)


def cone(bm, base, direction, radius, length, sides=6, tip=0.0):
    """Конус от точки base по направлению direction."""
    t = bmesh.new()
    lathe(t, [(radius, 0.0), (radius * 0.55, length * 0.45), (tip, length)], sides=sides, axis="Z")
    d = Vector(direction).normalized()
    rot = Vector((0, 0, 1)).rotation_difference(d).to_matrix().to_4x4()
    xform(t, Matrix.Translation(base) @ rot)
    append_bm(bm, t)


def curved_blade(bm, y0, length, width, thick, bend, rows=16, asym=0.25):
    """Изогнутый клинок вдоль +Y: центр уходит в +X по параболе (на bend студов к острию), ромбовидное сечение.
    Остриё сводится в одну точку (без вилки). width(f), thick(f): функции доли длины."""
    rings = []
    for i in range(rows + 1):
        f = i / rows
        y = y0 + length * f
        cx = bend * f * f
        if i == rows:
            rings.append([bm.verts.new((cx + 0.06, y + 0.08, 0))])
            continue
        w, t = width(f), thick(f)
        rings.append([
            bm.verts.new((cx + w * (1 + asym), y, 0)),
            bm.verts.new((cx + w * 0.2, y, t)),
            bm.verts.new((cx - w * (1 - asym), y, 0)),
            bm.verts.new((cx + w * 0.2, y, -t)),
        ])
    n = 4
    for i in range(rows):
        r0, r1 = rings[i], rings[i + 1]
        if len(r1) == 1:
            for k in range(n):
                bm.faces.new((r0[k], r0[(k + 1) % n], r1[0]))
        else:
            for k in range(n):
                bm.faces.new((r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k]))
    bm.faces.new(list(reversed(rings[0])))


def normalize(col, objs, axis="Y", center_x=True, flip_up=False):
    """Низ модели в нуле по длинной оси axis ('Y' для плоских, 'Z' для стоячих), по X и второй оси середина."""
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for v in o.data.vertices:
            lo = Vector((min(lo.x, v.co.x), min(lo.y, v.co.y), min(lo.z, v.co.z)))
            hi = Vector((max(hi.x, v.co.x), max(hi.y, v.co.y), max(hi.z, v.co.z)))
    mid = (lo + hi) / 2
    shift = Vector((-mid.x if center_x else 0, 0, 0))
    if axis == "Y":
        shift.y = -lo.y
        shift.z = -mid.z
    else:
        shift.z = -lo.z
        shift.y = -mid.y
    for o in objs:
        o.data.transform(Matrix.Translation(shift))
    return hi - lo


def put(bm, name, col, smooth=True):
    return to_object(bm, name, col, smooth=smooth)


# ---------------------------------------------------------------- меч (для Клинострела)


def sword_into(bms, scale, matrix):
    """Золотой меч как SwordBlade: клинок, гарда, рукоять, навершие; вдоль +Y, навершие в нуле, потом matrix."""
    L, W = 4.6, 0.2
    y_guard, y_blade = 1.15, 1.23
    M = matrix @ Matrix.Scale(scale, 4)
    bm = bms["Blade"]
    t = bmesh.new()
    flat_blade(t, L, lambda f: W * (1 - 0.22 * f) * (1 if f < 0.8 else (1 - f) / 0.2), lambda f: 0.06 * (1 - 0.5 * f), y0=y_blade, rows=12)
    xform(t, M)
    append_bm(bm, t)

    bm = bms["Guard"]
    t = bmesh.new()
    prof = [(0.0, -0.78), (0.07, -0.78), (0.11, -0.74), (0.105, -0.64), (0.06, -0.56), (0.055, -0.3), (0.07, 0.0),
            (0.055, 0.3), (0.06, 0.56), (0.105, 0.64), (0.11, 0.74), (0.07, 0.78), (0.0, 0.78)]
    lathe(t, prof, sides=6, axis="X", origin=Vector((0, y_guard, 0)), squash=0.7)
    lathe(t, [(0, y_guard - 0.08), (0.13, y_guard), (0.1, y_guard + 0.1), (0, y_guard + 0.16)], sides=4, axis="Y", squash=0.55)
    xform(t, M)
    append_bm(bm, t)

    bm = bms["Grip"]
    t = bmesh.new()
    prof = [(0.0, 0.18)]
    for i in range(7):
        y = 0.18 + (y_guard - 0.08 - 0.18) * i / 6
        prof.append((0.075 if i % 2 == 0 else 0.09, y))
    prof.append((0.0, y_guard - 0.08))
    lathe(t, prof, sides=8, axis="Y")
    xform(t, M)
    append_bm(bm, t)

    bm = bms["Pommel"]
    t = bmesh.new()
    lathe(t, [(0, 0.0), (0.07, 0.01), (0.13, 0.06), (0.14, 0.11), (0.11, 0.16), (0.07, 0.19), (0.075, 0.21), (0, 0.22)],
          sides=10, axis="Y", squash=0.8)
    xform(t, M)
    append_bm(bm, t)


# ---------------------------------------------------------------- Клинострел: лук с натянутой тетивой и мечом


def build_swordbow():
    col = collection("GF_SwordBowIcon")
    H = 3.0

    def limb_point(t):
        return Vector((-0.75 * (1 - t * t) + 0.2 * (abs(t) ** 6), H * t, 0))

    bm = bmesh.new()
    for sgn in (1, -1):
        pts = [limb_point(sgn * (0.17 + 0.8 * i / 14)) for i in range(15)]
        sweep(bm, pts, lambda f: 0.12 * (1 - 0.5 * f), sides=6, squash=0.7)
    limbs = put(bm, "Limbs", col)

    bm = bmesh.new()
    pts = [limb_point(-0.2 + 0.4 * i / 8) for i in range(9)]
    sweep(bm, pts, lambda f: 0.16 + 0.025 * math.sin(f * math.pi * 3) ** 2, sides=8, squash=0.85)
    for t in (-0.2, 0.2):
        lathe(bm, [(0, -0.035), (0.18, -0.03), (0.18, 0.03), (0, 0.035)], sides=8, axis="Y", origin=limb_point(t))
    for sgn in (1, -1):
        p, q = limb_point(sgn * 0.97), limb_point(sgn * 1.04)
        d = (q - p).normalized()
        sweep(bm, [p - d * 0.1, p, p + d * 0.12, p + d * 0.24], lambda f: 0.1 * (1 - f * 0.9), sides=6)
    silver = put(bm, "Silver", col)

    # тетива натянута: к хвату меча
    nock = Vector((1.55, 0, 0.1))
    bm = bmesh.new()
    sweep(bm, [limb_point(0.97), nock, limb_point(-0.97)], 0.025, sides=4)
    string = put(bm, "String", col, smooth=False)

    bms = {k: bmesh.new() for k in ("Blade", "Guard", "Grip", "Pommel")}
    # навершие меча за хватом, остриё вперёд (-X), чуть над плоскостью лука
    m = Matrix.Translation((nock.x + 0.55, 0, 0.2)) @ Matrix.Rotation(math.radians(90), 4, "Z")
    sword_into(bms, 0.85, m)
    parts = [limbs, silver, string]
    for name, b in bms.items():
        parts.append(put(b, name, col, smooth=name in ("Grip", "Pommel")))
    normalize(col, parts, "Y")
    return col, parts


# ---------------------------------------------------------------- Жезл земли


def build_earthstaff():
    col = collection("GF_EarthStaffIcon")

    def c(f):  # ось древка
        return Vector((0.17 * math.sin(f * 5.5), 0.1 + 4.3 * f, 0.1 * math.cos(f * 4.3)))

    bm = bmesh.new()
    sweep(bm, [c(i / 24) for i in range(25)], lambda f: 0.15 - 0.04 * f, sides=6, squash=0.7, twist=7.0)
    wood = put(bm, "Wood", col)

    # корни: две жилы обвивают древко, пучок к земле и к кулаку
    bm = bmesh.new()
    for ph in (0.0, math.pi):
        pts = []
        for i in range(29):
            f = 0.04 + 0.94 * i / 28
            a = ph + f * 2 * math.pi * 3.2
            r = 0.2 + 0.04 * math.sin(f * 17)
            pts.append(c(f) + Vector((math.cos(a) * r, 0, math.sin(a) * r)))
        sweep(bm, pts, lambda f: 0.05 * (1 - 0.3 * f), sides=4)
    for k, a in enumerate((0.3, 2.2, 4.1)):
        d = Vector((math.cos(a), 0, math.sin(a)))
        base = c(0.03)
        sweep(bm, [base, base + d * 0.28 + Vector((0, -0.12, 0)), base + d * 0.5 + Vector((0, -0.1, 0)), base + d * 0.66 + Vector((0, 0.04, 0))],
              lambda f: 0.07 * (1 - 0.85 * f) + 0.012, sides=5)
    for k, a in enumerate((0.9, 3.4, 5.4)):
        d = Vector((math.cos(a), 0, math.sin(a)))
        base = c(0.96)
        sweep(bm, [base + d * 0.2, base + d * 0.34 + Vector((0, 0.25, 0)), base + d * 0.4 + Vector((0, 0.55, 0))],
              lambda f: 0.06 * (1 - 0.5 * f), sides=4)
    roots = put(bm, "Roots", col)

    # каменный кулак: ладонь, четыре пальца и большой палец вокруг основания кристалла
    top = c(1.0)
    cy = top.y + 0.4
    bm = bmesh.new()
    rock(bm, 0.55, (top.x, cy, top.z), scale=(1, 0.85, 0.95), seed=3)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        d = Vector((math.cos(a), 0, math.sin(a)))
        p = Vector((top.x, cy, top.z))
        pts = [p + d * 0.36 + Vector((0, -0.1, 0)), p + d * 0.56 + Vector((0, 0.28, 0)), p + d * 0.5 + Vector((0, 0.62, 0)),
               p + d * 0.24 + Vector((0, 0.84, 0))]
        sweep(bm, pts, lambda f: 0.2 - 0.03 * f, sides=6, squash=0.9)
    p = Vector((top.x, cy, top.z))
    sweep(bm, [p + Vector((-0.5, -0.12, 0.2)), p + Vector((-0.55, 0.28, 0.35)), p + Vector((-0.3, 0.55, 0.3))],
          lambda f: 0.17 - 0.03 * f, sides=6)
    stone = put(bm, "Stone", col, smooth=False)

    # кристалл с гранями, вытянут вперёд, и два осколка
    bm = bmesh.new()
    base = cy + 0.45
    lathe(bm, [(0, base - 0.15), (0.26, base + 0.1), (0.32, base + 0.5), (0.25, base + 1.0), (0, base + 1.65)], sides=6, axis="Y",
          origin=Vector((top.x, 0, top.z)))
    cone(bm, Vector((top.x + 0.3, base - 0.05, top.z + 0.05)), (0.55, 1, 0.1), 0.13, 0.85, sides=5)
    cone(bm, Vector((top.x - 0.28, base - 0.05, top.z - 0.1)), (-0.5, 1, -0.2), 0.12, 0.75, sides=5)
    crystal = put(bm, "Crystal", col, smooth=False)

    # парящие камешки
    bm = bmesh.new()
    rock(bm, 0.23, (1.0, cy + 0.2, 0.3), scale=(1, 0.8, 0.9), seed=7, rot=(0.5, 0.8))
    rock(bm, 0.19, (-0.95, cy + 0.95, -0.15), scale=(0.9, 1, 0.8), seed=11, rot=(0.2, 1.4))
    rock(bm, 0.16, (0.85, cy + 1.45, 0.35), scale=(1, 0.9, 1), seed=5, rot=(1.0, 0.3))
    pebbles = put(bm, "Pebbles", col, smooth=False)

    parts = [wood, roots, stone, crystal, pebbles]
    normalize(col, parts, "Y")
    return col, parts


# ---------------------------------------------------------------- канистра (и Адское пламя)


def build_canister(name, spikes):
    col = collection("GF_" + name)
    W, D, H = 3.0, 1.2, 3.4
    # стоит по +Z, лицом к зрителю -Y
    bm = bmesh.new()
    rbox(bm, (W, D, H), Matrix.Translation((0, 0, H / 2)), bevel=0.2, seg=2)
    body = put(bm, "Body", col)

    # рёбра жёсткости: крест на лице и на обратной стороне, рамка по краю, вмятая планка
    bm = bmesh.new()
    ang = math.atan2(W - 0.9, H - 0.9)
    ln = math.hypot(W - 0.9, H - 0.9)
    for sy in (-1, 1):
        for s in (1, -1):
            rbox(bm, (0.2, 0.09, ln), Matrix.Translation((0, sy * (D / 2 + 0.01), H / 2)) @ Matrix.Rotation(s * ang, 4, "Y"), bevel=0.035, seg=1)
        rbox(bm, (W - 0.7, 0.07, 0.14), Matrix.Translation((0, sy * (D / 2 + 0.005), 0.3)), bevel=0.03, seg=1)
        rbox(bm, (W - 0.7, 0.07, 0.14), Matrix.Translation((0, sy * (D / 2 + 0.005), H - 0.3)), bevel=0.03, seg=1)
    ribs = put(bm, "Ribs", col)

    # ручка-дуга сверху слева и горловина справа
    bm = bmesh.new()
    cx0, cz0 = -0.62, H - 0.05
    arc = [Vector((cx0 + math.cos(math.pi - k * math.pi / 8) * 0.62, 0, cz0 + math.sin(k * math.pi / 8) * 0.62)) for k in range(9)]
    sweep(bm, arc, 0.1, sides=6)
    handle = put(bm, "Handle", col)

    bm = bmesh.new()
    nx = 0.95
    lathe(bm, [(0, H - 0.1), (0.44, H - 0.08), (0.46, H + 0.12), (0.36, H + 0.2), (0.38, H + 0.3), (0.34, H + 0.38), (0.4, H + 0.46),
               (0.4, H + 0.56), (0.26, H + 0.6), (0, H + 0.6)], sides=10, axis="Z", origin=Vector((nx, 0, 0)))
    neck = put(bm, "Neck", col)

    # горящая тряпка в горловине
    bm = bmesh.new()
    pts = [Vector((nx, 0, H + 0.4)), Vector((nx, 0, H + 0.85)), Vector((nx + 0.12, 0, H + 1.15)), Vector((nx + 0.38, 0.04, H + 1.2)),
           Vector((nx + 0.55, 0.04, H + 0.95)), Vector((nx + 0.66, 0.04, H + 0.6))]
    sweep(bm, pts, lambda f: 0.14 - 0.04 * f, sides=6, squash=0.65, twist=2.0)
    rag = put(bm, "Rag", col)

    bm = bmesh.new()
    for (fx, fz, h, r, tilt) in ((nx + 0.1, H + 0.85, 1.45, 0.32, 0.0), (nx + 0.42, H + 0.9, 1.0, 0.22, 0.45), (nx - 0.22, H + 0.8, 0.9, 0.2, -0.4)):
        t = bmesh.new()
        lathe(t, [(0, 0), (r * 0.75, h * 0.08), (r, h * 0.28), (r * 0.8, h * 0.58), (r * 0.4, h * 0.85), (0, h)], sides=8, axis="Z",
              squash=0.55)
        xform(t, Matrix.Translation((fx, 0, fz)) @ Matrix.Rotation(tilt, 4, "Y"))
        append_bm(bm, t)
    flame = put(bm, "Flame", col)

    parts = [body, ribs, handle, neck, rag, flame]
    if spikes:
        bm = bmesh.new()
        for i, z in enumerate((0.55, 1.35, 2.15, 2.9)):
            dz = 0.3 * (i - 1.5)
            cone(bm, Vector((W / 2 - 0.15, 0, z)), (1, 0, dz), 0.17, 1.75 - 0.1 * (i % 2))
            cone(bm, Vector((-W / 2 + 0.15, 0, z)), (-1, 0, dz), 0.17, 1.75 - 0.1 * ((i + 1) % 2))
        for (x, z) in ((-1.0, 0.8), (0.0, 1.3), (1.0, 0.9), (-0.5, 2.3), (0.6, 2.7), (-1.1, 2.9)):
            cone(bm, Vector((x, -D / 2 + 0.1, z)), (x * 0.55, -1, 0.3 * (z - 1.7) / 1.7), 0.16, 1.3)
        cone(bm, Vector((-1.35, 0.1, H - 0.1)), (-0.4, 0.1, 1), 0.14, 1.2)
        cone(bm, Vector((0.35, -0.2, H - 0.1)), (0.1, -0.2, 1), 0.14, 1.1)
        parts.append(put(bm, "Spikes", col, smooth=False))
    normalize(col, parts, "Z")
    return col, parts


def build_hellfire():
    return build_canister("HellfireIcon", True)


def build_canister_plain():
    return build_canister("CanisterIcon", False)


# ---------------------------------------------------------------- легендарный кинжал


def build_knife_legend():
    col = collection("GF_KnifeLIcon")
    yb, L, bend = 2.25, 3.95, 1.05

    def width(f):
        return 0.5 * (1 - 0.25 * f) * (1 if f < 0.7 else ((1 - f) / 0.3) ** 0.75)

    bm = bmesh.new()
    curved_blade(bm, yb, L, width, lambda f: 0.075 * (1 - 0.45 * f), bend, rows=16)
    blade = put(bm, "Blade", col, smooth=False)

    # дол по центру (тёмная полоска поверх клинка с двух сторон)
    bm = bmesh.new()
    for s in (1, -1):
        for i in range(8):
            f0, f1 = 0.06 + i * 0.1, 0.06 + (i + 1) * 0.1
            z0, z1 = 0.075 * (1 - 0.45 * f0) * s * 1.02, 0.075 * (1 - 0.45 * f1) * s * 1.02
            a = Vector((bend * f0 * f0 + width(f0) * 0.2, yb + L * f0, z0))
            b = Vector((bend * f1 * f1 + width(f1) * 0.2, yb + L * f1, z1))
            strip(bm, a, b, 0.05, Vector((0, 0, s)), lift=0.004)
    fuller = put(bm, "Fuller", col, smooth=False)

    # золотая гарда с завитками, ромбовидный воротник, кольцо навершия и камень
    bm = bmesh.new()
    gy = yb - 0.2
    for s in (1, -1):
        pts = [Vector((s * 0.0, gy, 0)), Vector((s * 0.5, gy - 0.03, 0)), Vector((s * 0.98, gy + 0.02, 0)), Vector((s * 1.24, gy + 0.16, 0)),
               Vector((s * 1.28, gy + 0.38, 0)), Vector((s * 1.12, gy + 0.5, 0)), Vector((s * 0.96, gy + 0.42, 0)),
               Vector((s * 0.99, gy + 0.3, 0))]
        sweep(bm, pts, lambda f: 0.12 - 0.05 * f, sides=6, squash=0.9)
    lathe(bm, [(0, gy - 0.35), (0.2, gy - 0.3), (0.26, gy - 0.1), (0.3, gy + 0.05), (0.24, gy + 0.2), (0.12, gy + 0.36), (0, gy + 0.4)],
          sides=8, axis="Y", squash=0.85)
    guard = put(bm, "Guard", col)

    bm = bmesh.new()
    lathe(bm, [(0, 0.05), (0.2, 0.06), (0.3, 0.18), (0.32, 0.35), (0.26, 0.5), (0.2, 0.56), (0, 0.58)], sides=10, axis="Y")
    pommel = put(bm, "Pommel", col)

    bm = bmesh.new()
    lathe(bm, [(0, -0.28), (0.1, -0.26), (0.2, -0.17), (0.24, -0.04), (0.2, 0.08), (0.12, 0.14), (0, 0.16)], sides=8, axis="Y")
    gem = put(bm, "Gem", col)

    # рукоять в коже: витки
    bm = bmesh.new()
    prof = [(0, 0.55)]
    n = 10
    for i in range(n):
        y = 0.58 + (gy - 0.4 - 0.58) * i / (n - 1)
        prof += [(0.17, y), (0.215, y + 0.045), (0.2, y + 0.1)]
    prof.append((0, gy - 0.38))
    lathe(bm, prof, sides=8, axis="Y")
    grip = put(bm, "Grip", col)

    parts = [blade, fuller, guard, pommel, gem, grip]
    normalize(col, parts, "Y")
    return col, parts


BUILD2 = {
    "SwordBowIcon": build_swordbow,
    "EarthStaffIcon": build_earthstaff,
    "HellfireIcon": build_hellfire,
    "CanisterIcon": build_canister_plain,
    "KnifeLIcon": build_knife_legend,
}


def build_all():
    report = {}
    for name in SN2_MODELS:
        col, objs = BUILD2[name]()
        report[name] = {o.name: tris(o) for o in objs}
        report[name]["_total"] = sum(tris(o) for o in objs)
    return report


def export_all(folder):
    os.makedirs(folder, exist_ok=True)
    out = {}
    for name in SN2_MODELS:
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


# ---------------------------------------------------------------- просмотр в Blender (в экспорт не идёт)

PREVIEW2 = {
    "Limbs": (0.25, 0.15, 0.08), "Silver": (0.6, 0.62, 0.65), "String": (0.7, 0.7, 0.65), "Blade": (0.85, 0.65, 0.2),
    "Guard": (0.85, 0.65, 0.2), "Grip": (0.2, 0.1, 0.06), "Pommel": (0.85, 0.65, 0.2),
    "Wood": (0.22, 0.14, 0.08), "Roots": (0.3, 0.22, 0.1), "Stone": (0.5, 0.5, 0.47), "Crystal": (0.25, 0.6, 0.38),
    "Pebbles": (0.4, 0.38, 0.34), "Body": (0.5, 0.1, 0.07), "Ribs": (0.35, 0.07, 0.05), "Handle": (0.12, 0.12, 0.13),
    "Neck": (0.12, 0.12, 0.13), "Rag": (0.35, 0.3, 0.2), "Flame": (1.0, 0.45, 0.08), "Spikes": (0.05, 0.05, 0.06),
    "Fuller": (0.4, 0.42, 0.46), "Gem": (0.4, 0.03, 0.05),
}
PREVIEW2_MODEL = {("KnifeLIcon", "Blade"): (0.65, 0.68, 0.74), ("EarthStaffIcon", "Crystal"): (0.28, 0.5, 0.35)}


def preview2(x0=2000.0, step=7.0):
    for i, name in enumerate(SN2_MODELS):
        for o in bpy.data.collections["GF_" + name].objects:
            o.delta_location = (x0 + i * step, 0, 0)
            base = o.name.split(".")[0]
            c = PREVIEW2_MODEL.get((name, base), PREVIEW2.get(base, (0.5, 0.5, 0.5)))
            key = "GFV2_" + name + "_" + base
            m = bpy.data.materials.get(key) or bpy.data.materials.new(key)
            m.use_nodes = True
            b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            b.inputs["Base Color"].default_value = (*c, 1)
            b.inputs["Roughness"].default_value = 0.4
            o.data.materials.clear()
            o.data.materials.append(m)
