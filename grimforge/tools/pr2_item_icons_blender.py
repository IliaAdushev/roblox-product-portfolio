"""Модели-иконки 11 предметов Grimforge (задача Пр2), в Blender как У4, Сн2, Лг2 и сундук Пр1.

Запуск внутри Blender (Blender MCP):
    g = {}; exec(open("<путь>/grimforge/tools/pr2_item_icons_blender.py").read(), g)
    g["build_all"]()                 # коллекции GF_Item<Имя>, число треугольников по частям
    g["export_all"]("<папка>")       # <папка>/ItemXxxIcon.glb

Подгружает tools/sn2_weapons_blender.py (а он u4_weapons_blender.py): lathe, sweep, rbox, rock, put, collection.
1 единица Blender = 1 студ. Модель стоит вертикально (Z вверх, это Y в Studio), лицом к зрителю -Y Blender (+Z в Studio),
плоская (глубина 0.5-0.9), чтобы читалась силуэтом в кружке 30 пикселей. Части разделены по материалу (цвет ставит Studio),
текстур нет. Не больше 2000 треугольников на модель.
"""

import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

if "rbox" not in globals():
    _p = "/Users/ilka/Desktop/Roblox/.claude/worktrees/grimforge-pm-design-7fae27/grimforge/tools/sn2_weapons_blender.py"
    exec(open(_p).read(), globals())

PR2_MODELS = [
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


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def RX(a):
    return Matrix.Rotation(a, 4, "X")


def RY(a):
    return Matrix.Rotation(a, 4, "Y")


def RZ(a):
    return Matrix.Rotation(a, 4, "Z")


# ---------------------------------------------------------------- общие куски


def pillow(bm, pts, depth, inset=0.16, center=None, move=(0, 0)):
    """Плоская фигура с контуром pts [(x, z)] в плоскости XZ, толщина 2*depth вдоль Y, края скошены (подушка).
    Фигура должна быть звёздчатой относительно центра (сердце, молния, крыло, лист: годится)."""
    n = len(pts)
    if center is None:
        center = (sum(p[0] for p in pts) / n, sum(p[1] for p in pts) / n)
    cx, cz = center
    layers = [(1.0 - inset, -depth), (1.0, -depth * 0.45), (1.0, depth * 0.45), (1.0 - inset, depth)]
    rings = []
    for s, y in layers:
        rings.append([bm.verts.new((cx + (x - cx) * s + move[0], y, cz + (z - cz) * s + move[1])) for x, z in pts])
    for i in range(len(rings) - 1):
        for k in range(n):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % n], rings[i + 1][(k + 1) % n], rings[i + 1][k]))
    f1 = bm.faces.new(list(reversed(rings[0])))
    f2 = bm.faces.new(rings[-1])
    bmesh.ops.triangulate(bm, faces=[f1, f2])


def settle(bm):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


def sphere(bm, radius, loc, scale=(1, 1, 1), seg=10, ring=7):
    t = bmesh.new()
    bmesh.ops.create_uvsphere(t, u_segments=seg, v_segments=ring, radius=radius)
    xform(t, T(*loc) @ Matrix.Diagonal((*scale, 1.0)))
    append_bm(bm, t)


def cyl(bm, radius, length, matrix, sides=14):
    """Цилиндр вдоль Z, от -length/2 до +length/2, потом matrix."""
    t = bmesh.new()
    lathe(t, [(radius, -length / 2), (radius, length / 2)], sides=sides, axis="Z")
    xform(t, matrix)
    append_bm(bm, t)


def tube(bm, pts, r0, r1, sides=7):
    """Трубка по точкам с плавным сужением от r0 к r1, острый конец, если r1 = 0."""
    pts = [Vector(p) for p in pts]
    rings = sweep(bm, pts, lambda f: max(r0 + (r1 - r0) * f, 0.001), sides=sides, cap=True)
    return rings


def ring_xz(bm, R, r, sides=18, tube_sides=6, matrix=None):
    """Кольцо (бублик) в плоскости XZ вокруг оси Y: радиус кольца R, толщина трубки r."""
    pts = []
    for i in range(sides):
        a = 2 * math.pi * i / sides
        pts.append(Vector((math.cos(a) * R, 0, math.sin(a) * R)))
    # замкнутая трубка: строим кольца вручную
    frames = []
    rings = []
    for i, p in enumerate(pts):
        a = 2 * math.pi * i / sides
        radial = Vector((math.cos(a), 0, math.sin(a)))
        up = Vector((0, 1, 0))
        ring = []
        for k in range(tube_sides):
            b = 2 * math.pi * k / tube_sides
            ring.append(bm.verts.new(p + radial * math.cos(b) * r + up * math.sin(b) * r))
        rings.append(ring)
    for i in range(sides):
        a, b = rings[i], rings[(i + 1) % sides]
        for k in range(tube_sides):
            bm.faces.new((a[k], a[(k + 1) % tube_sides], b[(k + 1) % tube_sides], b[k]))


def heart_pts(size=1.0, n=22):
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x = 16 * math.sin(t) ** 3
        z = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 17 * size, (z + 17) / 17 * size))  # остриё сердца в z = 0, лопасти вверху
    # порядок против часовой (после +17 сдвиг сохраняет направление): оставляем как есть, нормали пересчитаем
    return pts


def rot_pts(pts, ang, origin=(0, 0)):
    c, s = math.cos(ang), math.sin(ang)
    return [(origin[0] + (x - origin[0]) * c - (z - origin[1]) * s, origin[1] + (x - origin[0]) * s + (z - origin[1]) * c) for x, z in pts]


def build(name, parts, flat=()):
    """parts: {имя части: функция(bm)}. Создаёт коллекцию GF_<name>, возвращает список объектов."""
    col = collection("GF_" + name)
    objs = []
    for pname, fn in parts.items():
        bm = bmesh.new()
        fn(bm)
        settle(bm)
        objs.append(put(bm, pname, col, smooth=pname not in flat))
    return objs


# ---------------------------------------------------------------- 1. скорость атаки: песочные часы с крылышками


def build_atkspeed():
    def glass(bm):
        # две колбы: от расширения к узкому горлышку
        lathe(bm, [(0.02, 2.0), (0.9, 1.9), (1.0, 1.7), (0.85, 1.0), (0.12, 0.08), (0.12, -0.08), (0.85, -1.0), (1.0, -1.7), (0.9, -1.9), (0.02, -2.0)], sides=12, axis="Z")

    def sand(bm):
        # песок: горка внизу и струйка (в стекле, чуть меньше его)
        lathe(bm, [(0.01, -1.0), (0.55, -1.6), (0.8, -1.72), (0.01, -1.72)], sides=10, axis="Z")
        lathe(bm, [(0.5, 1.2), (0.7, 1.3), (0.02, 1.7), (0.02, 1.7)], sides=10, axis="Z")
        cyl(bm, 0.05, 1.8, T(0, 0, 0.1), sides=6)

    def frame(bm):
        for z in (2.08, -2.08):
            cyl(bm, 1.25, 0.18, T(0, 0, z), sides=16)
        for a in (0, 120, 240):
            ang = math.radians(a + 30)
            cyl(bm, 0.07, 4.0, T(math.cos(ang) * 1.05, math.sin(ang) * 1.05, 0), sides=6)

    def wings(bm):
        w = [(0.0, 0.0), (0.7, 0.55), (1.6, 0.9), (1.35, 0.55), (1.85, 0.45), (1.4, 0.2), (1.75, -0.05), (1.2, -0.1), (1.35, -0.45), (0.7, -0.3), (0.2, -0.45)]
        for side in (1, -1):
            pts = [(x * side, z) for x, z in w]
            pillow(bm, pts, 0.09, inset=0.1, center=(0.9 * side, 0.1), move=(0.8 * side, 0.95))

    return build("ItemAtkSpeedIcon", {"Glass": glass, "Sand": sand, "Frame": frame, "Wing": wings})


# ---------------------------------------------------------------- 2. макс HP: красное сердце в железной оправе


def build_maxhp():
    def heart(bm):
        pillow(bm, heart_pts(3.4), 0.55, inset=0.2, move=(0, -1.7))

    def frame(bm):
        # оправа: контур чуть больше сердца позади него и тонкий ободок
        pts = heart_pts(3.9)
        pillow(bm, pts, 0.22, inset=0.08, move=(0, -2.0))

    return build("ItemMaxHPIcon", {"Heart": heart, "Frame": frame})


# ---------------------------------------------------------------- 3. урон: точило с клинком


def build_damage():
    def stone(bm):
        # круглый камень точила лицом к зрителю: ось вдоль Y
        lathe(bm, [(0.0, -0.45), (1.9, -0.45), (2.0, -0.3), (2.0, 0.3), (1.9, 0.45), (0.0, 0.45)], sides=18, axis="Y", origin=Vector((0, 0, 0.3)))

    def frame(bm):
        # рама: две ножки с перекладиной и ось
        for s in (-1, 1):
            rbox(bm, (0.38, 0.38, 2.2), T(s * 1.0, 0, -1.55), bevel=0.06, seg=1)
        rbox(bm, (2.8, 0.38, 0.35), T(0, 0, -2.5), bevel=0.06, seg=1)
        cyl(bm, 0.16, 1.4, T(0, 0, 0.3) @ RX(math.pi / 2), sides=8)

    def blade(bm):
        # клинок касается камня справа, остриём в камень
        pts = [(0.0, 0.0), (-0.42, -0.3), (-0.4, -2.4), (0.0, -2.9), (0.4, -2.4), (0.42, -0.3)]
        t = bmesh.new()
        pillow(t, [(x, z) for x, z in pts], 0.1, inset=0.2)
        xform(t, T(3.0, -0.75, 3.5) @ RY(math.radians(39)))
        append_bm(bm, t)
        rbox(bm, (1.2, 0.3, 0.2), T(3.0, -0.75, 3.55) @ RY(math.radians(39)), bevel=0.04, seg=1)  # гарда
        cyl(bm, 0.14, 0.9, T(3.3, -0.75, 4.2) @ RY(math.radians(39)), sides=6)  # рукоять

    def sparks(bm):
        for i, (x, z) in enumerate([(1.45, 1.1), (1.5, 0.9), (1.7, 1.2), (1.35, 1.3), (1.6, 0.7)]):
            cone(bm, (x, -0.8, z), (0.7 + i * 0.25, -0.2, 0.4 - i * 0.35), 0.17, 1.0, sides=4)

    return build("ItemDamageIcon", {"Stone": stone, "Frame": frame, "Blade": blade, "Sparks": sparks})


# ---------------------------------------------------------------- 4. скорость бега: сапог с крылом


def build_movespeed():
    def boot(bm):
        pts = [(-0.5, 2.7), (0.5, 2.7), (0.5, 1.15), (1.15, 1.0), (1.75, 0.85), (2.15, 0.5), (2.15, 0.12), (1.9, 0.0), (-0.55, 0.0)]
        t = bmesh.new()
        pillow(t, pts, 0.5, inset=0.1)
        append_bm(bm, t)
        rbox(bm, (1.3, 1.15, 0.42), T(0.0, 0, 2.5), bevel=0.1, seg=1)  # отворот голенища

    def sole(bm):
        rbox(bm, (3.0, 1.1, 0.28), T(0.8, 0, -0.1), bevel=0.06, seg=1)
        rbox(bm, (0.7, 1.1, 0.4), T(-0.4, 0, -0.18), bevel=0.06, seg=1)  # каблук

    def wing(bm):
        w = [(0.0, 0.0), (-0.7, 0.45), (-1.6, 0.95), (-1.3, 0.55), (-1.9, 0.45), (-1.4, 0.15), (-1.85, -0.1), (-1.2, -0.12), (-1.3, -0.5), (-0.7, -0.35), (-0.15, -0.5)]
        pillow(bm, w, 0.12, inset=0.1, center=(-0.9, 0.1), move=(-0.45, 1.9))

    return build("ItemMoveSpeedIcon", {"Boot": boot, "Sole": sole, "Wing": wing}, flat=("Boot",))


# ---------------------------------------------------------------- 5. радиус подбора: подкова-магнит


def build_pickup():
    R = 1.55

    def arch_pts(f0, f1, n=14):
        pts = []
        for i in range(n + 1):
            a = math.pi * (f0 + (f1 - f0) * i / n)
            pts.append(Vector((math.cos(a) * R, 0, 0.9 + math.sin(a) * R)))
        return pts

    def body(bm):
        # дуга от одного полюса к другому, лёгкая сплющенность по Y
        pts = [Vector((-R, 0, 0.0)), Vector((-R, 0, 0.9))] + arch_pts(1.0, 0.0)[1:-1] + [Vector((R, 0, 0.9)), Vector((R, 0, 0.0))]
        sweep(bm, pts, 0.52, sides=10, cap=False, squash=0.85)
        # навершие-ободки
        for z in (0.55, 0.0):
            pass

    def tips(bm):
        for s in (-1, 1):
            cyl(bm, 0.56, 0.95, T(s * R, 0, 0.2), sides=10)

    def bands(bm):
        for s in (-1, 1):
            cyl(bm, 0.6, 0.18, T(s * R, 0, 0.78), sides=10)

    return build("ItemPickupIcon", {"Body": body, "Tips": tips, "Band": bands})


# ---------------------------------------------------------------- 6. удача: четырёхлистный клевер


def build_luck():
    def leaves(bm):
        base = heart_pts(1.7)
        for k in range(4):
            ang = math.radians(45 + 90 * k)
            # остриё сердца в нуле смотрит к центру, лопасти наружу
            # остриё сердца в центре, лопасти смотрят наружу вдоль ang (у сердца «вверх» это +Z, то есть угол 90 градусов)
            pts = [(x + math.cos(ang) * 0.12, z + math.sin(ang) * 0.12) for x, z in rot_pts(base, ang - math.pi / 2)]
            pillow(bm, pts, 0.3, inset=0.22)

    def vein(bm):
        for k in range(4):
            ang = math.radians(45 + 90 * k)
            d = Vector((math.cos(ang), 0, math.sin(ang)))
            cone(bm, (d.x * 0.15, -0.34, d.z * 0.15), (d.x, -0.05, d.z), 0.07, 1.4, sides=4, tip=0.02)

    def stem(bm):
        pts = [Vector((0.0, 0, 0.0)), Vector((0.1, 0, -0.9)), Vector((-0.15, 0, -1.7)), Vector((-0.5, 0, -2.4))]
        tube(bm, pts, 0.12, 0.07, sides=6)

    return build("ItemLuckIcon", {"Leaf": leaves, "Vein": vein, "Stem": stem})


# ---------------------------------------------------------------- 7. сложность: череп с рогами


def build_difficulty():
    def skull(bm):
        sphere(bm, 1.5, (0, 0, 1.4), scale=(1.0, 0.85, 0.95), seg=14, ring=9)
        rbox(bm, (1.5, 1.05, 0.85), T(0, -0.1, -0.1), bevel=0.14, seg=2)  # челюсть
        for x in (-0.45, -0.15, 0.15, 0.45):
            rbox(bm, (0.2, 0.2, 0.36), T(x, -0.62, -0.58), bevel=0.04, seg=1)  # зубы

    def eyes(bm):
        for s in (-1, 1):
            sphere(bm, 0.42, (s * 0.62, -1.0, 1.35), scale=(1, 0.45, 1.1), seg=8, ring=5)
        cone(bm, (0, -1.05, 0.55), (0, -0.2, -1), 0.0, 0.1, sides=3)  # заглушка: нос ниже
        t = bmesh.new()
        lathe(t, [(0.3, 0.0), (0.05, 0.55)], sides=3, axis="Z")
        xform(t, T(0, -1.2, 0.5) @ RX(math.radians(115)))
        append_bm(bm, t)

    def horns(bm):
        for s in (-1, 1):
            pts = [Vector((s * 1.1, 0, 2.0)), Vector((s * 1.9, 0, 2.2)), Vector((s * 2.5, 0, 3.0)), Vector((s * 2.4, 0, 4.0)), Vector((s * 1.9, 0, 4.8))]
            tube(bm, pts, 0.5, 0.0, sides=7)

    return build("ItemDifficultyIcon", {"Bone": skull, "Eyes": eyes, "Horn": horns})


# ---------------------------------------------------------------- 8. шипы: круглый щит с шипами


def build_thorns():
    def shield(bm):
        lathe(bm, [(0.0, -0.55), (1.5, -0.5), (1.9, -0.25), (1.9, 0.25), (0.0, 0.45)], sides=20, axis="Y")

    def rim(bm):
        ring_xz(bm, 1.9, 0.2, sides=24, tube_sides=6)
        t = bmesh.new()
        lathe(t, [(0.0, -0.9), (0.5, -0.75), (0.55, -0.4), (0.0, -0.4)], sides=10, axis="Y")
        append_bm(bm, t)

    def spikes(bm):
        for k in range(8):
            a = 2 * math.pi * k / 8
            d = Vector((math.cos(a), -0.05, math.sin(a)))
            cone(bm, (d.x * 1.95, 0, d.z * 1.95), (d.x, 0, d.z), 0.27, 1.0, sides=5)
        cone(bm, (0, -0.85, 0), (0, -1, 0), 0.3, 0.9, sides=6)
        for k in range(4):
            a = 2 * math.pi * k / 4 + math.pi / 4
            d = Vector((math.cos(a), 0, math.sin(a)))
            cone(bm, (d.x * 1.1, -0.55, d.z * 1.1), (d.x * 0.25, -1, d.z * 0.25), 0.2, 0.55, sides=4)

    return build("ItemThornsIcon", {"Shield": shield, "Rim": rim, "Spike": spikes})


# ---------------------------------------------------------------- 9. ток: молния в железном кольце


def build_shock():
    def bolt(bm):
        pts = [(0.1, 1.9), (0.95, 1.9), (0.3, 0.55), (1.0, 0.55), (-0.6, -2.0), (-0.15, -0.25), (-0.9, -0.25)]
        pillow(bm, [(x * 1.25, z * 1.25) for x, z in pts], 0.38, inset=0.14)

    def ring(bm):
        ring_xz(bm, 2.55, 0.32, sides=26, tube_sides=6)
        for k in range(4):
            a = math.pi / 2 * k + math.pi / 4
            rbox(bm, (0.5, 0.55, 0.5), T(math.cos(a) * 2.55, 0, math.sin(a) * 2.55) @ RY(-a), bevel=0.05, seg=1)

    return build("ItemShockIcon", {"Bolt": bolt, "Ring": ring})


# ---------------------------------------------------------------- 10. стойка: меч, воткнутый в камень


def build_stance():
    def stone(bm):
        rock(bm, 1.5, (0, 0, 0.1), scale=(1.5, 1.0, 0.55), seed=3, subdiv=2, jitter=0.12)

    def blade(bm):
        # остриё вниз: меч воткнут в камень, над камнем виден клинок до гарды
        pillow(bm, [(0.0, 0.2), (-0.5, 0.9), (-0.48, 3.3), (0.48, 3.3), (0.5, 0.9)], 0.1, inset=0.2)

    def guard(bm):
        rbox(bm, (2.6, 0.4, 0.34), T(0, 0, 3.4), bevel=0.07, seg=1)
        sphere(bm, 0.25, (-1.35, 0, 3.4), seg=6, ring=4)
        sphere(bm, 0.25, (1.35, 0, 3.4), seg=6, ring=4)

    def grip(bm):
        cyl(bm, 0.2, 1.3, T(0, 0, 4.2), sides=8)
        sphere(bm, 0.38, (0, 0, 4.95), seg=8, ring=5)

    return build("ItemStanceIcon", {"Stone": stone, "Blade": blade, "Guard": guard, "Grip": grip})


# ---------------------------------------------------------------- 11. сундучный бонус: сундук с монетами


def build_chestbonus():
    BW, BD, BH = 3.0, 2.0, 1.35

    def wood(bm):
        rbox(bm, (BW, BD, BH), T(0, 0, BH / 2), bevel=0.1, seg=1)
        # крышка приоткрыта: наклонённая, видна щель
        rbox(bm, (BW, BD, 0.55), T(0, 0.35, BH + 0.55) @ RX(math.radians(-18)), bevel=0.1, seg=1)

    def iron(bm):
        for x in (-1.1, 1.1):
            rbox(bm, (0.28, BD + 0.1, BH + 0.05), T(x, 0, BH / 2), bevel=0.04, seg=1)
            rbox(bm, (0.28, BD + 0.1, 0.62), T(x, 0.35, BH + 0.5) @ RX(math.radians(-18)), bevel=0.04, seg=1)

    def lock(bm):
        rbox(bm, (0.55, 0.2, 0.62), T(0, -BD / 2 - 0.05, BH - 0.15), bevel=0.05, seg=1)

    def coins(bm):
        # кучка монет, торчащая из щели, и две монеты спереди
        spots = [(-0.7, 0.1, BH + 0.2, 0.0), (0.0, 0.0, BH + 0.4, 0.3), (0.7, 0.15, BH + 0.2, -0.2), (-0.3, 0.1, BH + 0.78, 0.1), (0.35, 0.0, BH + 0.78, -0.3)]
        for x, y, z, tilt in spots:
            cyl(bm, 0.42, 0.14, T(x, y, z) @ RX(math.pi / 2 + tilt), sides=12)
        cyl(bm, 0.5, 0.15, T(1.0, -1.45, 0.28) @ RX(math.radians(80)), sides=14)
        cyl(bm, 0.5, 0.15, T(1.75, -1.2, 0.08) @ RX(math.radians(95)), sides=14)

    return build("ItemChestBonusIcon", {"Wood": wood, "Iron": iron, "Lock": lock, "Coin": coins})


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


def build_all():
    report = {}
    for name in PR2_MODELS:
        objs = BUILD3[name]()
        d = {o.name: tris(o) for o in objs}
        d["_total"] = sum(tris(o) for o in objs)
        report[name] = d
    return report


def export_all(folder):
    os.makedirs(folder, exist_ok=True)
    out = {}
    for name in PR2_MODELS:
        col = bpy.data.collections.get("GF_" + name)
        bpy.ops.object.select_all(action="DESELECT")
        for o in col.objects:
            o.delta_location = (0, 0, 0)
            o.select_set(True)
        path = os.path.join(folder, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True, export_materials="NONE", export_yup=True)
        out[name] = path
    return out


# ---------------------------------------------------------------- просмотр в Blender (в экспорт не идёт)

PREVIEW4 = {
    "Glass": (0.7, 0.85, 0.9), "Sand": (0.9, 0.7, 0.25), "Frame": (0.25, 0.26, 0.3), "Wing": (0.9, 0.9, 0.8),
    "Heart": (0.75, 0.08, 0.1), "Stone": (0.5, 0.5, 0.47), "Blade": (0.7, 0.72, 0.78), "Sparks": (1.0, 0.5, 0.1),
    "Boot": (0.45, 0.25, 0.12), "Sole": (0.15, 0.1, 0.08), "Body": (0.7, 0.1, 0.1), "Tips": (0.8, 0.82, 0.85),
    "Band": (0.3, 0.3, 0.35), "Leaf": (0.15, 0.6, 0.2), "Vein": (0.1, 0.4, 0.15), "Stem": (0.1, 0.35, 0.12),
    "Bone": (0.85, 0.82, 0.7), "Eyes": (0.05, 0.03, 0.03), "Horn": (0.5, 0.4, 0.3), "Shield": (0.35, 0.2, 0.1),
    "Rim": (0.4, 0.42, 0.46), "Spike": (0.6, 0.62, 0.66), "Bolt": (0.5, 0.8, 1.0), "Ring": (0.3, 0.32, 0.36),
    "Guard": (0.8, 0.6, 0.2), "Grip": (0.25, 0.12, 0.06), "Wood": (0.4, 0.25, 0.12), "Iron": (0.25, 0.26, 0.3),
    "Lock": (0.8, 0.65, 0.2), "Coin": (0.95, 0.75, 0.15),
}
PREVIEW4_MODEL = {("ItemStanceIcon", "Blade"): (0.75, 0.78, 0.84), ("ItemDamageIcon", "Frame"): (0.35, 0.22, 0.1)}


def preview4(x0=4000.0, step=8.0):
    for i, name in enumerate(PR2_MODELS):
        for o in bpy.data.collections["GF_" + name].objects:
            o.delta_location = (x0 + i * step, 0, 0)
            base = o.name.split(".")[0]
            c = PREVIEW4_MODEL.get((name, base), PREVIEW4.get(base, (0.5, 0.5, 0.5)))
            key = "GFV4_" + name + "_" + base
            m = bpy.data.materials.get(key) or bpy.data.materials.new(key)
            m.use_nodes = True
            b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            b.inputs["Base Color"].default_value = (*c, 1)
            b.inputs["Roughness"].default_value = 0.4
            o.data.materials.clear()
            o.data.materials.append(m)
