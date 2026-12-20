"""Оплывшие свечи для лобби Grimforge (задача 1.1, после выбора Ильи).

Запуск внутри Blender (Scripting или Blender MCP):
    exec(open("<путь>/grimforge/tools/melted_candles_blender.py").read())
    build_all()            # три варианта в коллекции GF_MeltCandles
    export_all("<папка>")  # GLB: Candles_Melt_1.glb, _2, _3

1 единица Blender = 1 студ. Всё строится по seed, результат повторяемый.

Как устроено: тело свечи, потёки (цепочки шариков), наплывы на краю, лужи и
капли собираются в одну кучу, потом Voxel Remesh сплавляет их в один кусок
воска, лишнее (спрятанное в подставке и под полом) удаляется, и Decimate
урезает до бюджета треугольников. Подставка и фитили строятся отдельно,
сразу низкополигональными.
"""

import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

COLLECTION = "GF_MeltCandles"
WAX_RGB = (236, 220, 182)  # тёплый белый, чуть желтоватый (sRGB, такой же ставим в Roblox)
IRON_RGB = (28, 26, 24)
WICK_RGB = (20, 17, 15)
VOXEL = 0.022  # размер вокселя для сплавления воска, студы
WAX_TRIS = 3900  # бюджет воска, всего на вариант до 5000
LOG = []  # шаги сборки и число треугольников


def srgb_to_lin(c):
    c = c / 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def get_mat(name, rgb, rough, sss=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bs = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Base Color"].default_value = (*[srgb_to_lin(c) for c in rgb], 1)
    bs.inputs["Roughness"].default_value = rough
    bs.inputs["Metallic"].default_value = 0.0
    return m


def get_collection():
    col = bpy.data.collections.get(COLLECTION)
    if not col:
        col = bpy.data.collections.new(COLLECTION)
        bpy.context.scene.collection.children.link(col)
    return col


def sphere(bm, c, rx, ry=None, rz=None, segs=8, rings=5):
    ry = rx if ry is None else ry
    rz = rx if rz is None else rz
    m = Matrix.Translation(c) @ Matrix.Diagonal((rx, ry, rz, 1))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def chain(bm, pts, radii, spacing=0.55):
    """Потёк: шарики вдоль ломаной, радиус меняется по точкам."""
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ra, rb = radii[i], radii[i + 1]
        seg = (b - a).length
        n = max(1, int(seg / (spacing * min(ra, rb))))
        for k in range(n):
            f = k / n
            sphere(bm, a.lerp(b, f), ra + (rb - ra) * f)
    sphere(bm, pts[-1], radii[-1])


def lathe(bm, center, profile, segs=24):
    """Тело вращения по профилю [(r, z)]; концы с r=0 стягиваются в точку."""
    rings = []
    for r, z in profile:
        if r < 1e-6:
            rings.append([bm.verts.new(center + Vector((0, 0, z)))])
        else:
            rings.append([bm.verts.new(center + Vector((r * math.cos(2 * math.pi * i / segs), r * math.sin(2 * math.pi * i / segs), z))) for i in range(segs)])
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1:
            continue
        if len(a) == 1:
            for i in range(segs):
                bm.faces.new((a[0], b[i], b[(i + 1) % segs]))
        elif len(b) == 1:
            for i in range(segs):
                bm.faces.new((a[i], b[0], a[(i + 1) % segs]))
        else:
            for i in range(segs):
                bm.faces.new((a[i], b[i], b[(i + 1) % segs], a[(i + 1) % segs]))


class Candle:
    """Одна оплывшая свеча: base это центр низа, r радиус, h высота над опорой."""

    def __init__(self, base, r, h, rng, slant=0.6, drips=7):
        self.base, self.r, self.h, self.rng = base, r, h, rng
        self.seed = rng.uniform(0, 100)
        self.th0 = rng.uniform(0, 2 * math.pi)  # сторона, куда оплыл верх
        self.slant = slant * r * rng.uniform(0.8, 1.3)
        self.crater = r * rng.uniform(0.3, 0.55)
        self.ndrips = drips

    def rad(self, th, z):
        n = noise.noise(Vector((math.cos(th) * 1.5 + self.seed, math.sin(th) * 1.5, z * 2.5)))
        return self.r * (1 + 0.06 * n)

    def top(self, th):
        s = 0.5 + 0.5 * math.cos(th - self.th0)
        n = noise.noise(Vector((math.cos(th) * 2.2 + self.seed, math.sin(th) * 2.2, 7.7)))
        return self.h - self.slant * s ** 1.6 + 0.18 * self.r * n

    def build_body(self, bm, N=28):
        b = self.base
        ths = [2 * math.pi * i / N for i in range(N)]
        tops = [self.top(t) for t in ths]
        K = max(4, int(self.h / 0.07))
        rings = []
        for k in range(K + 1):
            f = k / K
            ring = []
            for t, tp in zip(ths, tops):
                z = f * tp
                rr = self.rad(t, z) * (1 + 0.07 * max(0.0, (f - 0.85) / 0.15))  # губа у верха
                ring.append(bm.verts.new(b + Vector((rr * math.cos(t), rr * math.sin(t), z))))
            rings.append(ring)
        # кратер внутри верха
        for fr, dz in ((0.82, 0.15), (0.55, 0.65), (0.25, 0.95)):
            rings.append([bm.verts.new(b + Vector((fr * self.r * math.cos(t), fr * self.r * math.sin(t), tp - self.crater * dz))) for t, tp in zip(ths, tops)])
        self.top_center = b + Vector((0, 0, sum(tops) / N - self.crater))
        c_top = bm.verts.new(self.top_center)
        c_bot = bm.verts.new(b)
        for a, c in zip(rings, rings[1:]):
            for i in range(N):
                bm.faces.new((a[i], a[(i + 1) % N], c[(i + 1) % N], c[i]))
        last = rings[-1]
        for i in range(N):
            bm.faces.new((last[i], last[(i + 1) % N], c_top))
            bm.faces.new((rings[0][(i + 1) % N], rings[0][i], c_bot))

    def build_drips(self, bm):
        rng = self.rng
        for d in range(self.ndrips):
            # половина потёков с оплывшей стороны
            th = self.th0 + rng.gauss(0, 0.9) if d % 2 == 0 else rng.uniform(0, 2 * math.pi)
            z0 = self.top(th) - 0.01
            length = z0 * rng.uniform(0.3, 1.0)
            r0 = max(0.045, self.r * rng.uniform(0.2, 0.34))
            n = max(3, int(length / 0.05))
            pts, radii = [], []
            for i in range(n + 1):
                f = i / n
                z = z0 - f * length
                t = th + 0.14 * noise.noise(Vector((self.seed + d, f * 2.0, 3.3)))
                rr = r0 * (1.0 - 0.3 * f) * (1 + 0.25 * noise.noise(Vector((d * 3.1, f * 5.0, self.seed))))
                rad = self.rad(t, z) + rr * 0.35
                pts.append(self.base + Vector((rad * math.cos(t), rad * math.sin(t), z)))
                radii.append(rr)
            chain(bm, pts, radii)
            if length < z0 * 0.95:  # капля на конце, если не дотёк до низа
                tip = pts[-1] + Vector((0, 0, -r0 * 0.4))
                sphere(bm, tip, r0 * 1.35, r0 * 1.35, r0 * 1.6)

    def build_rim(self, bm):
        rng = self.rng
        for _ in range(rng.randint(3, 6)):
            th = self.th0 + rng.gauss(0, 1.1)
            rr = self.r * rng.uniform(0.85, 1.0)
            c = self.base + Vector((rr * math.cos(th), rr * math.sin(th), self.top(th) - 0.01))
            s = self.r * rng.uniform(0.18, 0.3)
            sphere(bm, c, s, s, s * 0.8)

    def build_pool(self, bm, z_surface):
        rng = self.rng
        for _ in range(rng.randint(4, 6)):
            a = rng.uniform(0, 2 * math.pi)
            d = self.r * rng.uniform(0.6, 1.6)
            rx = self.r * rng.uniform(0.7, 1.3)
            rz = rng.uniform(0.07, 0.12)
            c = Vector((self.base.x + d * math.cos(a), self.base.y + d * math.sin(a), z_surface + rz * 0.3))
            sphere(bm, c, rx, rx * rng.uniform(0.7, 1.0), rz, segs=12, rings=6)

    def build_wick(self, bm):
        t = self.top_center
        tilt = Matrix.Rotation(self.rng.uniform(-0.35, 0.35), 4, "X") @ Matrix.Rotation(self.rng.uniform(-0.35, 0.35), 4, "Y")
        m = Matrix.Translation(t + Vector((0, 0, 0.05))) @ tilt
        bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=0.022, radius2=0.014, depth=0.13, matrix=m)


def puddle(bm, rng, c, size, z_surface):
    """Лужица или застывшая капля на опоре или полу."""
    for _ in range(rng.randint(1, 3)):
        o = Vector((rng.uniform(-0.4, 0.4) * size, rng.uniform(-0.4, 0.4) * size, 0))
        rx = size * rng.uniform(0.5, 1.0)
        rz = min(0.075, size * 0.4)
        sphere(bm, Vector((c.x + o.x, c.y + o.y, z_surface + rz * 0.3)), rx, rx * rng.uniform(0.6, 1.0), rz, segs=10, rings=5)


def edge_drip(bm, rng, center, R, z_top, z_rim, z_end, ang, r0, floor_z=None):
    """Потёк через край подставки: по верху к краю, через бортик и вниз сосулькой."""
    d = Vector((math.cos(ang), math.sin(ang), 0))
    side = Vector((-d.y, d.x, 0)) * rng.uniform(-0.06, 0.06)
    pts = [
        center + d * (R - 0.25) + Vector((0, 0, z_top + r0 * 0.3)),
        center + d * (R - 0.02) + Vector((0, 0, z_rim + r0 * 0.5)),
        center + d * (R + r0 * 0.55) + Vector((0, 0, z_rim - r0)),
        center + d * (R + r0 * 0.6) + side + Vector((0, 0, (z_rim + z_end) / 2)),
        center + d * (R + r0 * 0.5) + side * 1.5 + Vector((0, 0, z_end)),
    ]
    radii = [r0 * 1.3, r0 * 1.2, r0, r0 * 0.8, r0 * 0.7]
    chain(bm, pts, radii)
    tip = pts[-1]
    if floor_z is not None and z_end - floor_z < 0.05:
        puddle(bm, rng, tip, r0 * 3.0, floor_z)  # дотекло до пола
    else:
        sphere(bm, tip + Vector((0, 0, -r0 * 0.5)), r0 * 1.15, r0 * 1.15, r0 * 1.5)


def finish_wax(name, bm, supports, col, target_tris):
    """Сплавить воск, убрать спрятанное, урезать до бюджета."""
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    mod = ob.modifiers.new("Remesh", "REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = VOXEL
    mod.adaptivity = 0.0
    _apply(ob, mod)
    LOG.append((name, "remesh", tris_of(ob)))
    # сначала урезать (с запасом на спрятанное), потом удалить спрятанное:
    # тонкие лужи с открытым краем Decimate съедает, поэтому режем закрытый кусок
    dec = ob.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = min(1.0, target_tris * 1.6 / max(1, tris_of(ob)))
    dec.use_collapse_triangulate = True
    _apply(ob, dec)
    LOG.append((name, "decimate", tris_of(ob)))
    # удалить грани, которые целиком внутри подставки или под полом
    bm2 = bmesh.new()
    bm2.from_mesh(ob.data)

    def hidden(v):
        p = v.co
        if p.z < 0.004:
            return True
        for cx, cy, r, z0, z1, r_in in supports:  # r_in > 0 это кольцо (бортик), а не диск
            d2 = (p.x - cx) ** 2 + (p.y - cy) ** 2
            if z0 <= p.z <= z1 and r_in * r_in <= d2 <= r * r:
                return True
        return False

    dead = [f for f in bm2.faces if all(hidden(v) for v in f.verts)]
    bmesh.ops.delete(bm2, geom=dead, context="FACES")
    bm2.to_mesh(ob.data)
    bm2.free()
    LOG.append((name, "hidden removed", tris_of(ob)))
    if tris_of(ob) > target_tris:
        dec = ob.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = target_tris / tris_of(ob)
        dec.use_collapse_triangulate = True
        _apply(ob, dec)
        LOG.append((name, "decimate 2", tris_of(ob)))
    for p in ob.data.polygons:
        p.use_smooth = True
    ob.data.materials.append(get_mat("GF_Wax", WAX_RGB, 0.55))
    return ob


def _apply(ob, mod):
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def finish_dark(name, bm, col, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(35))  # гладко, но с чёткими краями
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    ob.data.materials.append(mat)
    return ob


def tris_of(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


# ---------------------------------------------------------------- варианты


def variant_1(origin, col):
    """Железный поднос, 6 свечей, лужа на весь поднос, потёки через край до пола."""
    rng = random.Random(101)
    wax, dark = bmesh.new(), bmesh.new()
    R, z_top, z_rim = 1.45, 0.22, 0.34
    lathe(dark, origin, [(0, 0.0), (1.0, 0.0), (1.0, 0.12), (1.38, 0.12), (1.47, 0.2), (1.47, 0.34), (1.38, 0.34), (1.34, 0.22), (0, 0.22)], segs=32)
    specs = [(-0.2, 0.15, 0.30, 1.9), (0.5, -0.2, 0.26, 1.35), (-0.6, -0.4, 0.24, 0.95), (0.3, 0.62, 0.22, 0.62), (-0.72, 0.5, 0.2, 0.42), (0.82, 0.42, 0.18, 0.32)]
    for x, y, r, h in specs:
        c = Candle(origin + Vector((x, y, z_top)), r, h, rng, slant=0.8, drips=8 if h > 0.8 else 5)
        c.build_body(wax)
        c.build_drips(wax)
        c.build_rim(wax)
        c.build_pool(wax, z_top)
        c.build_wick(dark)
    for a in (0.4, 2.2, 3.5, 5.1):  # общая лужа на подносе
        d = rng.uniform(0.5, 0.9)
        puddle(wax, rng, origin + Vector((d * math.cos(a), d * math.sin(a), 0)), 0.45, z_top)
    for a, z_end in ((0.3, 0.0), (2.0, 0.08), (3.9, 0.0)):
        edge_drip(wax, rng, origin, R, z_top, z_rim, z_end, a, 0.06, floor_z=0.0)
    for a, d in ((1.2, 1.9), (4.6, 1.75)):  # застывшие капли на полу
        puddle(wax, rng, origin + Vector((d * math.cos(a), d * math.sin(a), 0)), 0.12, 0.0)
    supports = [(origin.x, origin.y, 1.36, 0.0, z_top - 0.006, 0.0), (origin.x, origin.y, 1.46, 0.0, z_rim - 0.006, 1.37)]
    return finish_wax("GF_Melt1_Wax", wax, supports, col, WAX_TRIS), finish_dark("GF_Melt1_Iron", dark, col, get_mat("GF_Iron", IRON_RGB, 0.6))


def variant_2(origin, col):
    """Без подставки: 8 свечей разной высоты на общей горе воска, как на референсе Ильи."""
    rng = random.Random(202)
    wax, dark = bmesh.new(), bmesh.new()
    mound = 0.16
    for _ in range(9):  # гора застывшего воска
        a, d = rng.uniform(0, 2 * math.pi), rng.uniform(0, 0.7)
        rx = rng.uniform(0.45, 0.75)
        sphere(wax, origin + Vector((d * math.cos(a), d * math.sin(a), 0.02)), rx, rx * rng.uniform(0.7, 1.0), rng.uniform(0.1, 0.2), segs=12, rings=6)
    specs = [(-0.15, 0.1, 0.24, 2.35), (0.45, 0.25, 0.2, 1.6), (-0.6, -0.2, 0.22, 1.25), (0.25, -0.5, 0.2, 0.95), (-0.35, 0.65, 0.17, 0.7), (0.75, -0.15, 0.17, 0.55), (-0.85, 0.35, 0.15, 0.4), (0.2, 0.8, 0.15, 0.3)]
    for x, y, r, h in specs:
        c = Candle(origin + Vector((x, y, mound)), r, h, rng, slant=0.9, drips=9 if h > 0.8 else 5)
        c.build_body(wax)
        c.build_drips(wax)
        c.build_rim(wax)
        c.build_pool(wax, mound)
        c.build_wick(dark)
    for a in (0.7, 2.4, 4.0, 5.5):  # ручьи воска от горы по полу
        for k in range(3):
            d = 0.9 + k * 0.22
            puddle(wax, rng, origin + Vector((d * math.cos(a + k * 0.1), d * math.sin(a + k * 0.1), 0)), 0.22 - k * 0.05, 0.0)
    for a, d in ((1.6, 1.75), (3.2, 1.6), (5.0, 1.9)):
        puddle(wax, rng, origin + Vector((d * math.cos(a), d * math.sin(a), 0)), 0.1, 0.0)
    return finish_wax("GF_Melt2_Wax", wax, [], col, WAX_TRIS), finish_dark("GF_Melt2_Wicks", dark, col, get_mat("GF_Wick", WICK_RGB, 0.9))


def variant_3(origin, col):
    """Чаша на ножке: 5 свечей, длинные сосульки воска с края, лужа на ножке и капли на полу."""
    rng = random.Random(303)
    wax, dark = bmesh.new(), bmesh.new()
    R, z_top, z_rim, z_bot = 1.12, 1.1, 1.2, 0.98
    lathe(dark, origin, [(0, 0.0), (0.75, 0.0), (0.75, 0.06), (0.62, 0.11), (0.2, 0.14), (0.09, 0.24), (0.09, 0.52), (0.16, 0.6), (0.09, 0.68), (0.09, 0.9), (0.32, z_bot), (1.04, 1.02), (1.14, 1.1), (1.15, z_rim), (1.08, z_rim), (1.04, z_top), (0, z_top)], segs=28)
    specs = [(-0.1, 0.05, 0.28, 1.6), (0.48, -0.22, 0.24, 1.05), (-0.5, -0.38, 0.22, 0.7), (0.2, 0.55, 0.2, 0.45), (-0.55, 0.42, 0.19, 0.95)]
    for x, y, r, h in specs:
        c = Candle(origin + Vector((x, y, z_top)), r, h, rng, slant=0.8, drips=8 if h > 0.8 else 5)
        c.build_body(wax)
        c.build_drips(wax)
        c.build_rim(wax)
        c.build_pool(wax, z_top)
        c.build_wick(dark)
    for a in (0.3, 1.9, 3.3, 4.8):
        d = rng.uniform(0.45, 0.75)
        puddle(wax, rng, origin + Vector((d * math.cos(a), d * math.sin(a), 0)), 0.4, z_top)
    for a, z_end in ((0.2, 0.45), (0.9, 0.7), (2.5, 0.3), (3.6, 0.6), (5.2, 0.5)):
        edge_drip(wax, rng, origin, R, z_top, z_rim, z_end, a, 0.055)
    for a, d in ((0.25, 1.2), (3.5, 1.25), (2.2, 1.55)):  # капли, упавшие на пол
        puddle(wax, rng, origin + Vector((d * math.cos(a), d * math.sin(a), 0)), 0.13, 0.0)
    puddle(wax, rng, origin + Vector((0.45, 0.2, 0)), 0.18, 0.14)  # капля на ножке
    supports = [(origin.x, origin.y, 1.03, z_bot, z_top - 0.006, 0.0), (origin.x, origin.y, 1.14, 1.0, z_rim - 0.006, 1.09), (origin.x, origin.y, 0.6, 0.0, 0.13, 0.0)]
    return finish_wax("GF_Melt3_Wax", wax, supports, col, WAX_TRIS), finish_dark("GF_Melt3_Iron", dark, col, get_mat("GF_Iron", IRON_RGB, 0.6))


ORIGINS = {1: Vector((0, -40, 0)), 2: Vector((5, -40, 0)), 3: Vector((10, -40, 0))}
BUILDERS = {1: variant_1, 2: variant_2, 3: variant_3}


def build_all(which=(1, 2, 3)):
    col = get_collection()
    res = {}
    for v in which:
        for ob in [o for o in col.objects if o.name.startswith(f"GF_Melt{v}_")]:
            bpy.data.objects.remove(ob, do_unlink=True)
        objs = BUILDERS[v](ORIGINS[v], col)
        res[v] = [(o.name, tris_of(o)) for o in objs]
    return res


def export_all(folder, which=(1, 2, 3)):
    import os

    col = get_collection()
    out = []
    for v in which:
        objs = [o for o in col.objects if o.name.startswith(f"GF_Melt{v}_")]
        o0 = ORIGINS[v]
        for o in objs:  # на время экспорта в начало координат
            o.location -= o0
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        path = os.path.join(folder, f"Candles_Melt_{v}.glb")
        bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True, export_yup=True)
        for o in objs:
            o.location += o0
        out.append(path)
    return out
