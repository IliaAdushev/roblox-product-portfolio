"""Модели леса Grimforge на выбор (задача Ф1). Всё строится скриптом, без ручной лепки.

Запуск внутри Blender (Blender MCP):
    exec(open("<путь>/grimforge/tools/forest_blender.py").read())
    build_all()                      # каждая модель в своей коллекции F1_<имя>
    export_all("<папка>")            # <папка>/<имя>.glb

1 единица Blender = 1 студ. Низ модели по центру в начале координат.
Части моделей (имена MeshPart в Studio):
    Foliage  ветки-карточки, текстура запечена из Poly Haven fir_sapling / pine_sapling_small (вид сверху, с прозрачностью)
    Trunk    ствол, текстура Poly Haven pine_bark
    Stone    камень, текстура Poly Haven defense_wall или mossy_stone_wall
    Moss     подушки мха сверху и подтёки, текстура Poly Haven mossy_rock
    Ivy      листья плюща, без текстуры (цвет ставится в Studio)
Карточки веток и листья двусторонние: грани продублированы с обратной нормалью,
потому что в Roblox грань видна только с одной стороны.
"""

import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

TILE_STONE = 6.0  # студов на один повтор текстуры камня
TILE_MOSS = 4.0
TILE_BARK = 3.0


# ---------------------------------------------------------------- общее

def get_collection(name):
    col = bpy.data.collections.get(name)
    if not col:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    for ob in list(col.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    return col


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def new_obj(name, bm, col):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    return ob


def uv_tile(ob, tile):
    """Smart UV, потом масштаб, чтобы 1 повтор текстуры = tile студов."""
    if not ob.data.uv_layers:
        ob.data.uv_layers.new(name="UVMap")
    vl = bpy.context.view_layer
    cur = getattr(bpy.context, "object", None)
    if cur and cur.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    vl.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.002, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    me = ob.data
    uv = me.uv_layers.active.data
    a3 = sum(p.area for p in me.polygons)
    a2 = 0.0
    for p in me.polygons:
        pts = [uv[i].uv for i in p.loop_indices]
        for k in range(1, len(pts) - 1):
            a2 += abs((pts[k] - pts[0]).cross(pts[k + 1] - pts[0])) / 2
    s = math.sqrt(a3 / max(a2, 1e-9)) / tile
    for d in uv:
        d.uv = d.uv * s
    return s


def double_side(bm):
    """Дублирует все грани с обратной нормалью (и теми же UV)."""
    uvl = bm.loops.layers.uv.verify()
    faces = list(bm.faces)
    for f in faces:
        vs = [bm.verts.new(v.co) for v in reversed(f.verts)]
        uvs = [lp[uvl].uv.copy() for lp in reversed(f.loops)]
        nf = bm.faces.new(vs)
        for lp, uvv in zip(nf.loops, uvs):
            lp[uvl].uv = uvv


def face_uv(bm, verts, uvs):
    uvl = bm.loops.layers.uv.verify()
    f = bm.faces.new(verts)
    for lp, uvv in zip(f.loops, uvs):
        lp[uvl].uv = uvv
    return f


# ---------------------------------------------------------------- хвоя

def whorl(bm, center, r, rot, lift, droop, segs=9, squash=1.0, tilt=None):
    """Мутовка ветвей: зонтик из карточки «вид сверху». Центр выше края (лапы свисают)."""
    cz = center.z
    m = Matrix.Rotation(rot, 3, "Z")
    if tilt:
        m = tilt @ m
    pts_mid, pts_rim, uv_mid, uv_rim = [], [], [], []
    for k in range(segs):
        a = 2 * math.pi * k / segs
        ca, sa = math.cos(a), math.sin(a) * squash
        for frac, dz, pts, uvs in ((0.5, lift * 0.3, pts_mid, uv_mid), (1.0, -droop, pts_rim, uv_rim)):
            p = m @ Vector((ca * r * frac, sa * r * frac, dz))
            pts.append(bm.verts.new((center.x + p.x, center.y + p.y, cz + p.z)))
            uvs.append(Vector((0.5 + ca * frac * 0.49, 0.5 + (sa / max(squash, 1e-3)) * frac * 0.49)))
    c = bm.verts.new((center.x, center.y, cz + lift))
    for k in range(segs):
        k2 = (k + 1) % segs
        face_uv(bm, [c, pts_mid[k], pts_mid[k2]], [Vector((0.5, 0.5)), uv_mid[k], uv_mid[k2]])
        face_uv(bm, [pts_mid[k], pts_rim[k], pts_rim[k2], pts_mid[k2]], [uv_mid[k], uv_rim[k], uv_rim[k2], uv_mid[k2]])


def trunk(bm, path, radii, sides=8, tile=TILE_BARK):
    """Ствол по ломаной path (список Vector) с радиусами radii. UV: u вокруг, v по высоте."""
    uvl = bm.loops.layers.uv.verify()
    rings = []
    for p, r in zip(path, radii):
        rings.append([bm.verts.new((p.x + math.cos(2 * math.pi * k / sides) * r, p.y + math.sin(2 * math.pi * k / sides) * r, p.z)) for k in range(sides)])
    circ = 2 * math.pi * radii[0]
    for i in range(len(rings) - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            f = bm.faces.new([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]])
            for lp in f.loops:
                v = lp.vert
                ring = i if v in rings[i] else i + 1
                kk = rings[ring].index(v)
                u = (kk if not (kk == 0 and (k2 == 0 and v is rings[ring][k2])) else sides) / sides * circ / tile
                lp[uvl].uv = (u, path[ring].z / tile)
    top = bm.verts.new(path[-1] + Vector((0, 0, radii[-1] * 2)))
    for k in range(sides):
        bm.faces.new([rings[-1][k], rings[-1][(k + 1) % sides], top])


def build_spruce(name, H, R, seed, n_whorls=None, base=0.10, density=1.0):
    """Ель: ствол + стопка мутовок, конус от base*H до верха."""
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    bm = bmesh.new()
    n = n_whorls or int(H / 1.15 * density)
    for i in range(n):
        t = i / (n - 1)
        z = H * base + (H * 0.97 - H * base) * (t ** 0.92)
        r = (R * (1 - t) ** 1.0) * rng.uniform(0.85, 1.12) + 0.7
        whorl(bm, Vector((rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), z)), r, rng.uniform(0, 6.28),
              lift=0.22 * r + 0.15, droop=0.45 * r, squash=rng.uniform(0.85, 1.0))
    # верхушка
    whorl(bm, Vector((0, 0, H * 0.985)), 0.45, rng.uniform(0, 6.28), lift=0.6, droop=0.1, segs=6)
    double_side(bm)
    fol = new_obj("Foliage", bm, col)
    bm = bmesh.new()
    path = [Vector((0, 0, -0.3)), Vector((0, 0, H * 0.35)), Vector((0, 0, H * 0.7)), Vector((0, 0, H * 0.93))]
    rb = 0.035 * R + 0.35
    trunk(bm, path, [rb, rb * 0.7, rb * 0.45, 0.12], sides=7)
    tr = new_obj("Trunk", bm, col)
    return [fol, tr]


def build_pine(name, H, seed, crown_from=0.62):
    """Сосна: высокий голый ствол, крона из лохматых шапок на концах веток."""
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    bend = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)).normalized() * H * 0.025
    path = [Vector((0, 0, -0.3))]
    for i in range(1, 7):
        t = i / 6
        path.append(Vector((bend.x * math.sin(t * math.pi), bend.y * math.sin(t * math.pi), H * 0.96 * t)))
    rb = 0.022 * H + 0.35
    bm = bmesh.new()
    trunk(bm, path, [rb * (1 - 0.75 * (i / 6)) for i in range(7)], sides=9)
    # ветки
    clumps = []
    nb = 12
    for i in range(nb):
        t = crown_from + (0.95 - crown_from) * i / (nb - 1)
        z = H * t
        a = rng.uniform(0, 6.28) + i * 2.4
        ln = (H * 0.16) * (1.15 - (t - crown_from) / (1 - crown_from) * 0.7) * rng.uniform(0.8, 1.15)
        base_pt = Vector((bend.x * math.sin(t * math.pi), bend.y * math.sin(t * math.pi), z))
        tip = base_pt + Vector((math.cos(a) * ln, math.sin(a) * ln, ln * rng.uniform(0.25, 0.5)))
        trunk(bm, [base_pt, (base_pt + tip) / 2 + Vector((0, 0, 0.2)), tip], [0.18, 0.12, 0.07], sides=4)
        clumps.append((tip, ln))
        clumps.append(((base_pt * 0.4 + tip * 0.6), ln * 0.7))
    tr = new_obj("Trunk", bm, col)
    bm = bmesh.new()
    for p, ln in clumps:
        r = max(2.4, ln * 0.75) * rng.uniform(0.9, 1.15)
        tilt = Matrix.Rotation(rng.uniform(-0.35, 0.35), 3, "X") @ Matrix.Rotation(rng.uniform(-0.35, 0.35), 3, "Y")
        whorl(bm, p, r, rng.uniform(0, 6.28), lift=0.35 * r, droop=0.25 * r, segs=8, tilt=tilt)
        whorl(bm, p + Vector((0, 0, 0.25 * r)), r * 0.65, rng.uniform(0, 6.28), lift=0.35 * r, droop=0.15 * r, segs=7)
    top = path[-1]
    whorl(bm, top, 3.2, 0.3, lift=1.0, droop=0.8, segs=8)
    whorl(bm, top + Vector((0, 0, 0.8)), 2.0, 1.3, lift=0.7, droop=0.5, segs=7)
    double_side(bm)
    fol = new_obj("Foliage", bm, col)
    return [fol, tr]


def build_spruce_bush(name, seed):
    """Куст: молодая ёлочка, широкая и низкая, без видимого ствола."""
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    bm = bmesh.new()
    n = 6
    for i in range(n):
        t = i / (n - 1)
        r = 2.6 * (1 - t) ** 0.9 + 0.5
        whorl(bm, Vector((rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 0.5 + 3.3 * t)), r * rng.uniform(0.9, 1.1),
              rng.uniform(0, 6.28), lift=0.2 * r + 0.1, droop=0.38 * r, squash=rng.uniform(0.8, 1.0))
    double_side(bm)
    return [new_obj("Foliage", bm, col)]


def build_clump_bush(name, seed):
    """Куст: купол из лохматых шапок (текстура сосны), низкий и широкий."""
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    bm = bmesh.new()
    pts = [(0, 0, 2.6, 1.9)]
    for k in range(7):
        a = 2 * math.pi * k / 7 + rng.uniform(-0.2, 0.2)
        pts.append((math.cos(a) * 1.9, math.sin(a) * 1.9, rng.uniform(1.1, 1.7), rng.uniform(1.5, 1.9)))
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.6
        pts.append((math.cos(a) * 0.9, math.sin(a) * 0.9, 2.1, 1.6))
    for x, y, z, r in pts:
        out = Vector((x, y, 0))
        tilt = Matrix.Identity(3)
        if out.length > 0.1:
            ax = Vector((-y, x, 0)).normalized()
            tilt = Matrix.Rotation(0.5 * min(1, out.length / 1.9), 3, ax)
        whorl(bm, Vector((x, y, z)), r, rng.uniform(0, 6.28), lift=0.4 * r, droop=0.45 * r, segs=8, tilt=tilt)
    double_side(bm)
    return [new_obj("Foliage", bm, col)]


def build_grass(name, seed, blades=36, radius=1.1, height=1.4):
    """Мелкая трава: пучок тонких изогнутых травинок (геометрия, без текстуры)."""
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    bm = bmesh.new()
    for _ in range(blades):
        a = rng.uniform(0, 6.28)
        d = radius * math.sqrt(rng.random())
        base = Vector((math.cos(a) * d, math.sin(a) * d, -0.05))
        h = height * rng.uniform(0.5, 1.0)
        lean = Vector((math.cos(a), math.sin(a), 0)) * rng.uniform(0.15, 0.6) * h
        side = Vector((-math.sin(a + rng.uniform(-1, 1)), math.cos(a + rng.uniform(-1, 1)), 0)) * 0.07
        p0, p1 = base - side, base + side
        mid = base + lean * 0.35 + Vector((0, 0, h * 0.55))
        tip = base + lean + Vector((0, 0, h))
        m0, m1 = mid - side * 0.6, mid + side * 0.6
        v = [bm.verts.new(p) for p in (p0, p1, m1, m0, tip)]
        bm.faces.new([v[0], v[1], v[2], v[3]])
        bm.faces.new([v[3], v[2], v[4]])
    double_side(bm)
    return [new_obj("Grass", bm, col)]


# ---------------------------------------------------------------- камень

def box(bm, c, size, rot=(0, 0, 0), bevel=0.07):
    """Блок камня со скошенными рёбрами. c = центр, size = (x, y, z)."""
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0)
    bmesh.ops.scale(tmp, vec=Vector(size), verts=tmp.verts)
    if bevel > 0:
        bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=min(bevel, min(size) * 0.3), segments=1, affect="EDGES", profile=0.5)
    m = Matrix.Translation(Vector(c)) @ (Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X"))
    bmesh.ops.transform(tmp, matrix=m, verts=tmp.verts)
    me = bpy.data.meshes.new("tmp")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def cylinder(bm, c, r, h, sides=14, top_jag=0.0, rng=None, rot=None, r_top=None):
    """Цилиндр (барабан колонны). top_jag > 0: обломанный неровный верх."""
    r_top = r if r_top is None else r_top
    bot = [Vector((math.cos(2 * math.pi * k / sides) * r, math.sin(2 * math.pi * k / sides) * r, 0)) for k in range(sides)]
    top = []
    for k in range(sides):
        jz = (rng.uniform(-top_jag, top_jag * 0.4) if top_jag else 0)
        top.append(Vector((math.cos(2 * math.pi * k / sides) * r_top, math.sin(2 * math.pi * k / sides) * r_top, h + jz)))
    m = Matrix.Translation(Vector(c)) @ (rot or Matrix.Identity(4))
    vb = [bm.verts.new(m @ p) for p in bot]
    vt = [bm.verts.new(m @ p) for p in top]
    for k in range(sides):
        k2 = (k + 1) % sides
        bm.faces.new([vb[k], vb[k2], vt[k2], vt[k]])
    bm.faces.new(list(reversed(vb)))
    if top_jag:
        cz = sum(p.z for p in top) / sides - top_jag * 0.5
        ct = bm.verts.new(m @ Vector((0, 0, cz)))
        for k in range(sides):
            bm.faces.new([vt[k], vt[(k + 1) % sides], ct])
    else:
        bm.faces.new(vt)


def moss_pad(bm, rng, c, sx, sy, th=0.12, n=9):
    """Подушка мха на горизонтальной поверхности: неровный многоугольник толщиной th."""
    ring_b, ring_t = [], []
    for k in range(n):
        a = 2 * math.pi * k / n
        rr = rng.uniform(0.75, 1.05)
        p = Vector((c.x + math.cos(a) * sx * rr, c.y + math.sin(a) * sy * rr, c.z))
        ring_b.append(bm.verts.new(p - Vector((0, 0, 0.02))))
        ring_t.append(bm.verts.new(p + Vector((0, 0, th * rng.uniform(0.5, 1.0)))))
    ct = bm.verts.new(c + Vector((0, 0, th * 1.3)))
    for k in range(n):
        k2 = (k + 1) % n
        bm.faces.new([ring_t[k], ring_t[k2], ct])
        bm.faces.new([ring_b[k], ring_b[k2], ring_t[k2], ring_t[k]])


def moss_drape(bm, rng, top_c, width, depth_dir, length):
    """Подтёк мха вниз по вертикальной грани от верхнего ребра top_c. depth_dir: наружу от стены."""
    n = 5
    side = Vector((-depth_dir.y, depth_dir.x, 0))
    top, bot = [], []
    for k in range(n + 1):
        t = k / n - 0.5
        p = top_c + side * (t * width) + depth_dir * 0.05
        top.append(bm.verts.new(p))
        ln = length * rng.uniform(0.3, 1.0) * (1 - abs(t) * 1.2)
        bot.append(bm.verts.new(p - Vector((0, 0, max(0.1, ln)))))
    for k in range(n):
        bm.faces.new([top[k], top[k + 1], bot[k + 1], bot[k]] if depth_dir.y < 0 or depth_dir.x > 0 else [top[k + 1], top[k], bot[k], bot[k + 1]])


def ivy(bm, rng, start, out_dir, length, ground=0.0, leaf=0.32):
    """Плющ: стебель вниз по стене с листьями-ромбиками, смотрящими наружу (out_dir)."""
    side = Vector((-out_dir.y, out_dir.x, 0))
    p = start.copy()
    s = 0.0
    phase = rng.uniform(0, 6.28)
    while s < length and p.z > ground + 0.2:
        step = 0.28
        p = p + Vector((0, 0, -step)) + side * math.sin(phase + s * 1.3) * 0.12
        s += step
        for _ in range(2):
            c = p + side * rng.uniform(-0.35, 0.35) + out_dir * rng.uniform(0.04, 0.14) + Vector((0, 0, rng.uniform(-0.1, 0.1)))
            sz = leaf * rng.uniform(0.7, 1.2)
            a = rng.uniform(0, 6.28)
            u = (side * math.cos(a) + Vector((0, 0, 1)) * math.sin(a)) * sz
            w = (side * -math.sin(a) + Vector((0, 0, 1)) * math.cos(a)) * sz * 0.75
            tilt = out_dir * sz * 0.35
            v = [bm.verts.new(c + u), bm.verts.new(c + w + tilt), bm.verts.new(c - u), bm.verts.new(c - w + tilt)]
            bm.faces.new(v)


def finish_stone(col, bm_stone, bm_moss, bm_ivy, tile=TILE_STONE):
    out = []
    st = new_obj("Stone", bm_stone, col)
    uv_tile(st, tile)
    out.append(st)
    if bm_moss is not None and len(bm_moss.verts):
        mo = new_obj("Moss", bm_moss, col)
        uv_tile(mo, TILE_MOSS)
        out.append(mo)
    if bm_ivy is not None and len(bm_ivy.verts):
        double_side(bm_ivy)
        out.append(new_obj("Ivy", bm_ivy, col))
    return out


def build_wall_blocks(name, seed):
    """Руина стены из отдельных блоков: неровный обломанный верх, косая трещина, упавшие блоки."""
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    st, mo, iv = bmesh.new(), bmesh.new(), bmesh.new()
    L, D, RH = 18.0, 2.2, 1.15

    def top_h(x):  # высота руины по длине
        t = x / L
        return 2.5 + 6.5 * max(0, 1 - abs(t - 0.18) * 2.4) ** 1.2 + 3.0 * max(0, 1 - abs(t - 0.85) * 4) + rng.uniform(-0.6, 0.6)

    crack_x0, crack_x1 = L * 0.52, L * 0.42  # трещина идёт снизу вверх наискосок
    tops = {}
    row = 0
    while row * RH < 10:
        z0 = row * RH
        x = -rng.uniform(0, 1.2) if row % 2 else 0.0
        while x < L:
            ln = rng.uniform(1.6, 2.8)
            x1 = min(L, x + ln)
            xc = (max(0, x) + x1) / 2
            if top_h(xc) > z0 + RH * 0.5 and x1 - max(0, x) > 0.5:
                cx = crack_x0 + (crack_x1 - crack_x0) * (z0 / 10)
                dx, ry, dz = 0.0, 0.0, 0.0
                if max(0, x) < cx < x1:  # блок на трещине: раскалываем на две половинки со щелью
                    for a0, a1, sgn in ((max(0, x), cx - 0.09, -1), (cx + 0.09, x1, 1)):
                        if a1 - a0 > 0.25:
                            box(st, ((a0 + a1) / 2 - L / 2 + sgn * 0.05, rng.uniform(-0.06, 0.06), z0 + RH / 2 - (0.06 if sgn > 0 else 0)),
                                (a1 - a0 - 0.05, D * rng.uniform(0.94, 1.0), RH - 0.05), (0, rng.uniform(-0.03, 0.03), 0))
                else:
                    box(st, (xc - L / 2 + dx, rng.uniform(-0.08, 0.08), z0 + RH / 2 + dz),
                        (x1 - max(0, x) - 0.05, D * rng.uniform(0.92, 1.0), RH - 0.05), (0, ry, rng.uniform(-0.02, 0.02)))
                tops[(round(xc, 2))] = (xc - L / 2, z0 + RH, x1 - max(0, x))
            x = x1
        row += 1
    # верхние блоки каждой колонки: мох сверху и подтёки
    cols = {}
    for xc, (xx, zt, ln) in tops.items():
        key = round(xx / 1.5)
        if key not in cols or cols[key][1] < zt:
            cols[key] = (xx, zt, ln)
    for xx, zt, ln in cols.values():
        if rng.random() < 0.8:
            moss_pad(mo, rng, Vector((xx, rng.uniform(-0.2, 0.2), zt - 0.02)), ln * 0.55, D * 0.55)
        if rng.random() < 0.45:
            moss_drape(mo, rng, Vector((xx, -D / 2, zt)), ln * 0.8, Vector((0, -1, 0)), rng.uniform(0.6, 1.8))
    # упавшие блоки
    for _ in range(5):
        box(st, (rng.uniform(-L / 2 + 2, L / 2 - 2), rng.uniform(-3.5, -1.8), 0.5), (rng.uniform(1.2, 2.2), rng.uniform(1.0, 1.6), 1.0),
            (rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), rng.uniform(0, 3.14)))
    # плющ с высоких мест
    for xx, zt, ln in sorted(cols.values(), key=lambda c: -c[1])[:4]:
        ivy(iv, rng, Vector((xx + rng.uniform(-0.4, 0.4), -D / 2 - 0.02, zt)), Vector((0, -1, 0)), zt * rng.uniform(0.6, 0.95))
    return finish_stone(col, st, mo, iv)


def build_wall_slab(name, seed):
    """Руина стены одной плитой с текстурой кладки: зубчатый обломанный верх и сквозная трещина."""
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    st, mo, iv = bmesh.new(), bmesh.new(), bmesh.new()
    L, D = 16.0, 2.0
    xs = [i * L / 24 for i in range(25)]
    hs = []
    for x in xs:
        t = x / L
        h = 3.0 + 6.0 * max(0, 1 - abs(t - 0.7) * 2.2) + 1.2 * max(0, 1 - abs(t - 0.1) * 5)
        hs.append(h + rng.uniform(-0.5, 0.5) * (1 if 0 < t < 1 else 0))
    def h_at(x):
        i = min(len(xs) - 2, max(0, int(x / (L / 24))))
        t = (x - xs[i]) / (xs[i + 1] - xs[i])
        return hs[i] * (1 - t) + hs[i + 1] * t

    x0c, gap = L * 0.4, 0.2
    crack = []
    z = 0.0
    while True:
        cx = x0c + 0.16 * z + (rng.uniform(-0.18, 0.18) if z > 0 else 0)
        if z >= h_at(cx) - 0.05:
            break
        crack.append((cx, z))
        z += 0.75
    ctop = crack[-1]
    left = [Vector((0, 0, 0))] + [Vector((x, 0, h)) for x, h in zip(xs, hs) if x < ctop[0] - 0.1]
    left += [Vector((cx, 0, cz)) for cx, cz in reversed(crack)]
    right = [Vector((cx + gap, 0, cz)) for cx, cz in crack]
    right += [Vector((x, 0, h)) for x, h in zip(xs, hs) if x > ctop[0] + gap + 0.1] + [Vector((L, 0, 0))]

    for poly in (left, list(reversed(right))):
        if len(poly) < 3:
            continue
        vs_f = [st.verts.new((p.x - L / 2, -D / 2, p.z)) for p in poly]
        vs_b = [st.verts.new((p.x - L / 2, D / 2, p.z)) for p in poly]
        try:
            st.faces.new(vs_f)
            st.faces.new(list(reversed(vs_b)))
        except ValueError:
            pass
        n = len(poly)
        for k in range(n):
            k2 = (k + 1) % n
            st.faces.new([vs_f[k2], vs_f[k], vs_b[k], vs_b[k2]])
    bmesh.ops.recalc_face_normals(st, faces=st.faces)
    bmesh.ops.triangulate(st, faces=[f for f in st.faces if len(f.verts) > 4])
    # мох по верху и плющ
    for x, h in zip(xs[1:-1:2], hs[1:-1:2]):
        if rng.random() < 0.7:
            moss_pad(mo, rng, Vector((x - L / 2, 0, h - 0.05)), 0.8, D * 0.55)
        if rng.random() < 0.35:
            moss_drape(mo, rng, Vector((x - L / 2, -D / 2, h)), 1.2, Vector((0, -1, 0)), rng.uniform(0.6, 2.0))
    for x, h in sorted(zip(xs, hs), key=lambda p: -p[1])[:3]:
        ivy(iv, rng, Vector((x - L / 2 + rng.uniform(-0.3, 0.3), -D / 2 - 0.02, h - 0.2)), Vector((0, -1, 0)), h * rng.uniform(0.6, 0.9))
    for _ in range(4):
        box(st, (rng.uniform(-L / 2 + 1, L / 2 - 1), rng.uniform(-3.2, -1.6), 0.45), (rng.uniform(1.0, 1.8), rng.uniform(0.9, 1.4), 0.9),
            (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0, 3.14)))
    return finish_stone(col, st, mo, iv, tile=5.0)


def build_arch(name, seed):
    """Арка: два столба из блоков и полукруглый свод из клиньев, один клин просел, мох и плющ."""
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    st, mo, iv = bmesh.new(), bmesh.new(), bmesh.new()
    span, pw, D, ph = 6.4, 2.4, 2.4, 7.2
    for side in (-1, 1):
        cx = side * (span / 2 + pw / 2)
        z = 0.0
        box(st, (cx, 0, 0.35), (pw + 0.6, D + 0.6, 0.7))  # цоколь
        z = 0.7
        while z < ph - 0.1:
            h = min(rng.uniform(1.0, 1.4), ph - z)
            box(st, (cx + rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), z + h / 2), (pw - 0.04, D - 0.04, h - 0.04), (0, 0, rng.uniform(-0.03, 0.03)))
            z += h
        box(st, (cx, 0, ph + 0.25), (pw + 0.35, D + 0.35, 0.5))  # импост
    ri, ro, n = span / 2, span / 2 + 1.6, 11
    cz = ph + 0.5
    for k in range(n):
        a0, a1 = math.pi * k / n, math.pi * (k + 1) / n
        sag = -0.28 if k == 6 else 0.0  # просевший клин = трещина
        tmp = []
        for a in (a0 + 0.012, a1 - 0.012):
            for r in (ri, ro + (0.25 if k == n // 2 else 0)):
                tmp.append((math.cos(a) * r, math.sin(a) * r + sag))
        vf = [st.verts.new((x, -D / 2, cz + z)) for x, z in tmp]
        vb = [st.verts.new((x, D / 2, cz + z)) for x, z in tmp]
        q = [0, 1, 3, 2]
        st.faces.new([vf[i] for i in q])
        st.faces.new([vb[i] for i in reversed(q)])
        for i in range(4):
            a, b = q[i], q[(i + 1) % 4]
            st.faces.new([vf[b], vf[a], vb[a], vb[b]])
    bmesh.ops.recalc_face_normals(st, faces=st.faces)
    # верх над сводом (кладка-перемычка)
    box(st, (0, 0, cz + ro + 0.45), (span + 2 * pw * 0.7, D, 0.9), (0, 0.02, 0))
    top = cz + ro + 0.9
    moss_pad(mo, rng, Vector((-1.5, 0, top - 0.03)), 2.4, D * 0.55)
    moss_pad(mo, rng, Vector((2.2, 0, top - 0.03)), 1.8, D * 0.5)
    for side in (-1, 1):
        moss_pad(mo, rng, Vector((side * (span / 2 + pw / 2), 0, 0.68)), pw * 0.7, D * 0.7)
        moss_drape(mo, rng, Vector((side * (span / 2 + pw / 2), -D / 2, ph + 0.5)), pw * 0.8, Vector((0, -1, 0)), 2.5)
    moss_drape(mo, rng, Vector((-1.0, -D / 2, top)), 3.0, Vector((0, -1, 0)), 1.6)
    ivy(iv, rng, Vector((-span / 2 - pw * 0.7, -D / 2 - 0.02, top)), Vector((0, -1, 0)), 11)
    ivy(iv, rng, Vector((span / 2 + 0.5, -D / 2 - 0.02, top - 0.3)), Vector((0, -1, 0)), 6)
    ivy(iv, rng, Vector((span / 2 + pw * 0.6, D / 2 + 0.02, top)), Vector((0, 1, 0)), 9)
    for _ in range(3):
        box(st, (rng.uniform(-4, 4), rng.uniform(-3.2, -2.0), 0.4), (rng.uniform(0.9, 1.5), rng.uniform(0.8, 1.2), 0.8),
            (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0, 3.14)))
    return finish_stone(col, st, mo, iv)


def column_parts(st, mo, iv, rng, at, r=1.0, height=8.0, broken=True, capital=False, drums=4, ivy_len=None):
    x, y = at
    box(st, (x, y, 0.4), (r * 3.0, r * 3.0, 0.8))
    cylinder(st, (x, y, 0.8), r * 1.25, 0.45, sides=16)
    z = 1.25
    dh = (height - 1.25) / drums
    for i in range(drums):
        last = i == drums - 1
        off = (rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06))
        rot = Matrix.Rotation(rng.uniform(-0.02, 0.02), 4, "X")
        cylinder(st, (x + off[0], y + off[1], z + 0.02), r * (1 - 0.06 * i / drums), dh - 0.04, sides=16,
                 top_jag=(0.7 if (broken and last) else 0), rng=rng, rot=rot, r_top=r * (1 - 0.06 * (i + 1) / drums))
        z += dh
    if capital and not broken:
        cylinder(st, (x, y, z), r * 0.95, 0.35, sides=16, r_top=r * 1.3)
        box(st, (x, y, z + 0.6), (r * 2.9, r * 2.9, 0.55))
        z += 0.88
        moss_pad(mo, rng, Vector((x, y, z - 0.03)), r * 1.3, r * 1.3)
        moss_drape(mo, rng, Vector((x, y - r * 1.45, z)), r * 2.0, Vector((0, -1, 0)), 1.2)
    else:
        moss_pad(mo, rng, Vector((x, y, z - 0.4)), r * 0.85, r * 0.85, th=0.2)
    moss_pad(mo, rng, Vector((x + r * 0.9, y - r * 0.6, 0.78)), r * 0.7, r * 0.6)
    if ivy_len:
        ivy(iv, rng, Vector((x - r * 0.2, y - r - 0.02, z - 0.3)), Vector((0, -1, 0)), ivy_len)
        ivy(iv, rng, Vector((x + r * 0.95, y - 0.2, z - 0.6)), Vector((1, 0, 0)), ivy_len * 0.7)
    return z


def build_column_broken(name, seed):
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    st, mo, iv = bmesh.new(), bmesh.new(), bmesh.new()
    column_parts(st, mo, iv, rng, (0, 0), r=1.0, height=7.5, broken=True, drums=4, ivy_len=5)
    # упавший барабан рядом
    cylinder(st, (1.6, -1.4, 0.95), 0.95, 2.2, sides=16, top_jag=0.4, rng=rng,
             rot=Matrix.Rotation(math.radians(90), 4, "Y") @ Matrix.Rotation(0.4, 4, "X"))
    for _ in range(3):
        box(st, (rng.uniform(-2, 2.5), rng.uniform(-2.6, -1.6), 0.25), (rng.uniform(0.5, 0.9), rng.uniform(0.4, 0.7), 0.5), (rng.uniform(0, 1), rng.uniform(0, 1), rng.uniform(0, 3)))
    return finish_stone(col, st, mo, iv)


def build_column_tall(name, seed):
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    st, mo, iv = bmesh.new(), bmesh.new(), bmesh.new()
    column_parts(st, mo, iv, rng, (0, 0), r=0.95, height=11.0, broken=False, capital=True, drums=5, ivy_len=9)
    return finish_stone(col, st, mo, iv)


def build_pedestal(st, mo, rng, w=3.4, h=3.0):
    box(st, (0, 0, 0.3), (w + 0.8, w + 0.8, 0.6))
    box(st, (0, 0, 0.6 + (h - 1.0) / 2), (w, w, h - 1.0))
    box(st, (0, 0, h - 0.2), (w + 0.4, w + 0.4, 0.4))
    moss_pad(mo, rng, Vector((w * 0.3, -w * 0.25, 0.58)), w * 0.35, w * 0.3)
    moss_pad(mo, rng, Vector((-w * 0.35, w * 0.3, 0.58)), w * 0.3, w * 0.3)
    moss_drape(mo, rng, Vector((0.4, -(w + 0.4) / 2, h)), w * 0.6, Vector((0, -1, 0)), 1.4)
    return h


def build_pedestal_only(name, seed):
    """Постамент (камень, мох); статуя ставится сверху в Studio."""
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    st, mo = bmesh.new(), bmesh.new()
    build_pedestal(st, mo, rng)
    return finish_stone(col, st, mo, None)


def build_temple(name, seed):
    """Кусок храма: ступенчатая площадка, ряд колонн (две держат обломок архитрава, одна сломана, одна пень), обломки."""
    rng = random.Random(seed)
    col = get_collection("F1_" + name)
    st, mo, iv = bmesh.new(), bmesh.new(), bmesh.new()
    W, Dp = 17.0, 11.0
    # ступени из плит
    for lvl, (w, d, z) in enumerate(((W, Dp, 0.0), (W - 1.6, Dp - 1.6, 0.6), (W - 3.2, Dp - 3.2, 1.2))):
        nx = int(w / 2.6)
        for i in range(nx):
            x0 = -w / 2 + i * w / nx
            if lvl == 0 and i == nx - 1 and rng.random() < 1:  # выбитая плита в углу
                box(st, (x0 + w / nx / 2 + 0.3, -d / 2 + 1.0, z + 0.25), (w / nx - 0.1, 1.9, 0.5), (0.12, 0.05, 0.2))
                continue
            box(st, (x0 + w / nx / 2, 0, z + 0.3), (w / nx - 0.06, d - 0.06 * (i % 2), 0.6))
    floor = 1.8
    xs = [-5.4, -1.8, 1.8, 5.4]
    hs = [9.5, 9.5, 5.0, 2.2]
    tops = []
    for x, h, kind in zip(xs, hs, ("full", "full", "broken", "stump")):
        st_tmp, mo_tmp, iv_tmp = st, mo, iv
        # колонны стоят на площадке: сдвигаем вверх через временный bmesh
        tb, tm, ti = bmesh.new(), bmesh.new(), bmesh.new()
        ztop = column_parts(tb, tm, ti, rng, (x, 2.2), r=0.8, height=h, broken=(kind != "full"), capital=(kind == "full"),
                            drums=max(1, int(h / 2.2)), ivy_len=(h * 0.7 if kind != "stump" else None))
        for b, dst in ((tb, st_tmp), (tm, mo_tmp), (ti, iv_tmp)):
            bmesh.ops.translate(b, vec=Vector((0, 0, floor)), verts=b.verts)
            me = bpy.data.meshes.new("tmp")
            b.to_mesh(me)
            b.free()
            dst.from_mesh(me)
            bpy.data.meshes.remove(me)
        tops.append(ztop + floor)
    # архитрав на двух целых колоннах, отломан справа
    zt = tops[0]
    box(st, (-3.6, 2.2, zt + 0.55), (5.6, 2.0, 1.1), (0, 0.0, 0))
    box(st, (-0.2, 2.2, zt + 0.45), (1.6, 1.9, 0.9), (0, -0.12, 0.05))
    moss_pad(mo, rng, Vector((-4.2, 2.2, zt + 1.08)), 2.0, 0.9)
    moss_drape(mo, rng, Vector((-3.0, 2.2 - 1.0, zt + 1.1)), 3.0, Vector((0, -1, 0)), 1.0)
    ivy(iv, rng, Vector((-5.9, 2.2 - 1.02, zt + 1.0)), Vector((0, -1, 0)), 7)
    # упавший кусок архитрава и барабаны на площадке
    box(st, (3.6, -1.2, floor + 0.5), (3.6, 1.8, 1.0), (0, 0.1, 0.35))
    cylinder(st, (-2.5, -2.2, floor + 0.8), 0.78, 1.8, sides=16, rot=Matrix.Rotation(math.radians(90), 4, "Y") @ Matrix.Rotation(1.1, 4, "X"))
    for _ in range(5):
        box(st, (rng.uniform(-W / 2, W / 2), rng.uniform(-Dp / 2 - 1.8, -Dp / 2 - 0.4), 0.3), (rng.uniform(0.6, 1.2), rng.uniform(0.5, 0.9), 0.6),
            (rng.uniform(0, 1), rng.uniform(0, 1), rng.uniform(0, 3)))
    for _ in range(6):
        moss_pad(mo, rng, Vector((rng.uniform(-W / 2 + 1, W / 2 - 1), rng.uniform(-Dp / 2 + 0.6, -Dp / 2 + 1.4), 0.6)), rng.uniform(0.6, 1.2), 0.5)
    return finish_stone(col, st, mo, iv)


# ---------------------------------------------------------------- всё вместе

MODELS = {
    "SpruceA": lambda: build_spruce("SpruceA", 40, 7.5, 3),
    "SpruceB": lambda: build_spruce("SpruceB", 46, 6.0, 5, base=0.18, density=0.85),
    "PineA": lambda: build_pine("PineA", 44, 7),
    "PineB": lambda: build_pine("PineB", 38, 19, crown_from=0.5),
    "BushSpruce": lambda: build_spruce_bush("BushSpruce", 11),
    "BushClump": lambda: build_clump_bush("BushClump", 12),
    "GrassTuft": lambda: build_grass("GrassTuft", 13),
    "WallBlocks": lambda: build_wall_blocks("WallBlocks", 21),
    "WallSlab": lambda: build_wall_slab("WallSlab", 22),
    "ArchA": lambda: build_arch("ArchA", 23),
    "ColumnBroken": lambda: build_column_broken("ColumnBroken", 24),
    "ColumnTall": lambda: build_column_tall("ColumnTall", 25),
    "Pedestal": lambda: build_pedestal_only("Pedestal", 26),
    "TempleA": lambda: build_temple("TempleA", 27),
}


def build_all(names=None):
    log = {}
    for n, fn in MODELS.items():
        if names and n not in names:
            continue
        objs = fn()
        for o in objs:
            for p in o.data.polygons:
                p.use_smooth = o.name.startswith(("Trunk", "Moss"))
        log[n] = [(o.name, tris(o)) for o in objs]
    return log


def export(name, path):
    col = bpy.data.collections["F1_" + name]
    bpy.ops.object.select_all(action="DESELECT")
    for o in col.objects:
        o.hide_set(False)
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True, export_yup=True, export_image_format="NONE")
    return path


def export_all(folder, names=None):
    out = []
    for n in MODELS:
        if names and n not in names:
            continue
        out.append(export(n, f"{folder}/{n}.glb"))
    return out
