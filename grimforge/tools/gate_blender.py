"""Свои каменные ворота в башню лобби Grimforge (ворота вместо двери, Л1).

Двустворчатые, закрытые, только декор. Около 16 студов в ширину и 24 в высоту.
Арка из каменных блоков с замковым камнем, две каменные створки,
поверх железные полосы с заклёпками и кольца-ручки.

Запуск внутри Blender (Scripting или Blender MCP):
    exec(open("<путь>/grimforge/tools/gate_blender.py").read())
    build("round")    # A: полукруглая арка, 3 широкие полосы-петли
    build("gothic")   # B: стрельчатая арка, решётка из полос, заклёпки на пересечениях
    export("<папка>/Gate_A.glb")

1 единица Blender = 1 студ. Лицом к -Y, задняя сторона плоская (к стене).
Низ по центру в начале координат (во время сборки ворота стоят в ORIGIN).
Три части без текстур: Frame (камень арки), Leaves (камень створок), Iron (железо).
Камень получает UV под повтор текстуры: 1 повтор на TILE студов (материал ставится в Studio).
"""

import math
import random

import bmesh
import bpy
from mathutils import Vector

COLLECTION = "GF_Gate"
ORIGIN = Vector((0, 120, 0))
TILE = 4.0

HALF = 6.0  # половина проёма
FRAME = 2.0  # толщина арки и боковин
APEX = 22.0  # верх проёма
FRAME_FRONT, FRAME_BACK = -1.2, 1.0
LEAF_FRONT, LEAF_BACK = -0.2, 0.6
GAP = 0.07  # шов между блоками


def get_collection():
    col = bpy.data.collections.get(COLLECTION)
    if not col:
        col = bpy.data.collections.new(COLLECTION)
        bpy.context.scene.collection.children.link(col)
    return col


def mat(name, rgb, rough, metal=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bs = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    lin = [((c / 255 + 0.055) / 1.055) ** 2.4 if c / 255 > 0.04045 else c / 255 / 12.92 for c in rgb]
    bs.inputs["Base Color"].default_value = (*lin, 1)
    bs.inputs["Roughness"].default_value = rough
    bs.inputs["Metallic"].default_value = metal
    return m


# ---------------------------------------------------------------- arch shapes


def spring(style):
    """Высота пяты арки (где кончаются прямые боковины)."""
    return APEX - HALF if style == "round" else APEX - math.sqrt(3) * HALF


def arch_point(style, t, off):
    """Точка на арке, t 0 (левая пята) .. 1 (правая пята), off: отступ наружу от края проёма."""
    s = spring(style)
    if style == "round":
        a = math.pi * (1 - t)
        r = HALF + off
        return (r * math.cos(a), s + r * math.sin(a))
    # стрельчатая: две дуги радиуса 2*HALF, центры на пяте у противоположной стороны
    R = 2 * HALF + off
    if t <= 0.5:  # левая дуга, центр справа на пяте, от пяты вверх до острия (x = 0)
        a_apex = math.acos(-HALF / R)
        a = math.pi - (t / 0.5) * (math.pi - a_apex)
        return (HALF + R * math.cos(a), s + R * math.sin(a))
    a_apex = math.acos(HALF / R)  # правая дуга, центр слева, от острия вниз до пяты
    a = a_apex * (1 - (t - 0.5) / 0.5)
    return (-HALF + R * math.cos(a), s + R * math.sin(a))


def half_width(style, z):
    """Полуширина проёма на высоте z."""
    s = spring(style)
    if z <= s:
        return HALF
    if style == "round":
        dz = z - s
        return math.sqrt(max(0.0, HALF * HALF - dz * dz))
    dz = z - s
    return max(0.0, math.sqrt(max(0.0, (2 * HALF) ** 2 - dz * dz)) - HALF)


def opening_outline(style, n=48):
    s = spring(style)
    pts = [(-HALF, 0.0)]
    for i in range(n + 1):
        pts.append(arch_point(style, i / n, 0.0))
    pts.append((HALF, 0.0))
    return pts


# ---------------------------------------------------------------- geometry helpers


def prism(bm, poly, y0, y1):
    """2D многоугольник (x, z) в призму между y0 (перед) и y1 (зад)."""
    front = [bm.verts.new((x, y0, z)) for x, z in poly]
    back = [bm.verts.new((x, y1, z)) for x, z in poly]
    n = len(poly)
    # порядок обхода против часовой, если смотреть спереди (-Y)
    area = sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n))
    if area < 0:
        front.reverse()
        back.reverse()
    bm.faces.new(list(reversed(front)))
    bm.faces.new(back)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((front[i], front[j], back[j], back[i]))


def box(bm, x0, x1, z0, z1, y0, y1):
    prism(bm, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], y0, y1)


def dome(bm, x, z, y, r):
    """Заклёпка: низкий купол на плоскости y, выпуклостью к -Y."""
    segs, rings = 8, 2
    top = bm.verts.new((x, y - r * 0.8, z))
    ringv = []
    for k in range(1, rings + 1):
        a = (math.pi / 2) * k / rings
        rr, dy = r * math.sin(a), r * 0.8 * math.cos(a)
        ringv.append([bm.verts.new((x + rr * math.cos(2 * math.pi * i / segs), y - dy, z + rr * math.sin(2 * math.pi * i / segs))) for i in range(segs)])
    for i in range(segs):
        j = (i + 1) % segs
        bm.faces.new((top, ringv[0][j], ringv[0][i]))
    for k in range(rings - 1):
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((ringv[k][i], ringv[k][j], ringv[k + 1][j], ringv[k + 1][i]))


def ring(bm, x, z, y, R, r, segs=16, rsegs=6):
    """Кольцо-ручка, висит в плоскости XZ."""
    verts = []
    for i in range(segs):
        a = 2 * math.pi * i / segs
        c = Vector((x + R * math.cos(a), y, z + R * math.sin(a)))
        out = Vector((math.cos(a), 0, math.sin(a)))
        row = []
        for k in range(rsegs):
            b = 2 * math.pi * k / rsegs
            row.append(bm.verts.new(c + out * (r * math.cos(b)) + Vector((0, r * math.sin(b), 0))))
        verts.append(row)
    for i in range(segs):
        for k in range(rsegs):
            i2, k2 = (i + 1) % segs, (k + 1) % rsegs
            bm.faces.new((verts[i][k], verts[i2][k], verts[i2][k2], verts[i][k2]))


def cylinder_y(bm, x, z, y0, y1, r, segs=10):
    poly = [(x + r * math.cos(2 * math.pi * i / segs), z + r * math.sin(2 * math.pi * i / segs)) for i in range(segs)]
    prism(bm, poly, y0, y1)


def new_obj(name, bm, col, material):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)  # все грани наружу
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(material)
    col.objects.link(ob)
    ob.location = ORIGIN
    return ob


def bevel(ob, width):
    m = ob.modifiers.new("Bevel", "BEVEL")
    m.width = width
    m.segments = 1
    m.limit_method = "ANGLE"
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
        bpy.ops.object.modifier_apply(modifier=m.name)


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def uv_tile(ob):
    """Smart UV, потом масштаб, чтобы 1 повтор текстуры = TILE студов."""
    if not ob.data.uv_layers:
        ob.data.uv_layers.new(name="UVMap")
    vl = bpy.context.view_layer
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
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
    s = math.sqrt(a3 / max(a2, 1e-9)) / TILE
    for d in uv:
        d.uv = d.uv * s


# ---------------------------------------------------------------- parts


def build_frame(bm, style, rng):
    s = spring(style)
    # боковины: камни разной высоты, через один шире наружу (как кладка углов)
    for side in (-1, 1):
        z = 0.0
        k = 0
        while z < s - 0.3:
            h = rng.uniform(1.7, 2.3) if k > 0 else 1.3
            h = min(h, s - z)
            outer = HALF + FRAME + (0.0 if k % 2 == 0 else -0.5)
            if k == 0:
                outer = HALF + FRAME  # цоколь
            front = FRAME_FRONT - (0.25 if k == 0 else rng.uniform(0.0, 0.12))
            x0, x1 = (HALF, outer) if side > 0 else (-outer, -HALF)
            box(bm, x0 + GAP / 2, x1 - GAP / 2, z + GAP / 2, z + h - GAP / 2, front, FRAME_BACK)
            z += h
            k += 1
    # арка: клинчатые камни между краем проёма и внешним краем
    n = 11 if style == "round" else 12
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        pts = []
        steps = 4
        for k in range(steps + 1):
            pts.append(arch_point(style, t0 + (t1 - t0) * k / steps, 0.0))
        outer_off = FRAME + rng.uniform(-0.15, 0.1)
        for k in range(steps, -1, -1):
            pts.append(arch_point(style, t0 + (t1 - t0) * k / steps, outer_off))
        # шов: сжать камень к его середине
        cx = sum(p[0] for p in pts) / len(pts)
        cz = sum(p[1] for p in pts) / len(pts)
        pts = [(cx + (x - cx) * 0.985, cz + (z - cz) * 0.985) for x, z in pts]
        prism(bm, pts, FRAME_FRONT - rng.uniform(0.0, 0.12), FRAME_BACK)
    # замковый камень: шире, выше края арки и выступает вперёд
    top = arch_point(style, 0.5, 0.0)
    w0, w1 = 0.9, 1.35
    z0 = top[1] - 0.3
    z1 = top[1] + FRAME + 0.6
    prism(bm, [(-w0, z0), (w0, z0), (w1, z1), (-w1, z1)], FRAME_FRONT - 0.4, FRAME_BACK)
    # порог
    box(bm, -HALF, HALF, 0.0, 0.25, FRAME_FRONT + 0.2, FRAME_BACK)


def leaf_outline(style, side):
    """Контур одной створки: side -1 левая, 1 правая. Между створками зазор."""
    pts = opening_outline(style)
    out = []
    mid = 0.05 * side
    if side < 0:
        for x, z in pts:
            out.append((min(x, -0.05), z))
    else:
        for x, z in pts:
            out.append((max(x, 0.05), z))
    # убрать повторы у середины
    clean = []
    for p in out:
        if not clean or (abs(clean[-1][0] - p[0]) > 1e-4 or abs(clean[-1][1] - p[1]) > 1e-4):
            clean.append(p)
    _ = mid
    return clean


def build_leaves(bm, style):
    for side in (-1, 1):
        prism(bm, leaf_outline(style, side), LEAF_FRONT, LEAF_BACK)


def band(bm, style, z, h, side, y, tip=True):
    """Железная полоса поперёк створки на высоте z (низ), от внешнего края к середине."""
    hw = min(half_width(style, z), half_width(style, z + h)) - 0.15
    if hw < 1.0:
        return None
    inner = 0.35
    if side < 0:
        x_out, x_in = -hw, -inner
    else:
        x_out, x_in = hw, inner
    poly = [(x_out, z), (x_in, z), (x_in, z + h), (x_out, z + h)]
    if tip:  # наконечник-стрелка у середины
        d = 0.5 * side
        poly = [(x_out, z), (x_in - d, z), (x_in, z + h / 2), (x_in - d, z + h), (x_out, z + h)]
    prism(bm, poly, y - 0.13, y)
    return (x_out, x_in)


def build_iron(bm, style, rng):
    y = LEAF_FRONT
    s = spring(style)
    if style == "round":
        heights = [2.2, 8.0, 13.8]
        bh = 1.0
        for side in (-1, 1):
            for z in heights:
                span = band(bm, style, z, bh, side, y)
                if not span:
                    continue
                x_out, x_in = span
                n = int(abs(x_in - x_out) / 0.9)
                for k in range(n + 1):
                    x = x_out + (x_in - x_out) * (k / max(n, 1)) * 0.92
                    dome(bm, x, z + bh / 2, y - 0.13, 0.16)
                # петля у внешнего края, в шве с аркой
                cylinder_y(bm, x_out + 0.05 * side, z + bh / 2, y - 0.35, y + 0.2, 0.32)
            # полоса вдоль середины створки
            x0 = 0.12 * side
            x1 = 0.55 * side
            top = s + 0.4 * HALF
            box(bm, min(x0, x1), max(x0, x1), 0.4, top, y - 0.1, y)
            for z in [0.9 + 1.1 * k for k in range(int((top - 1.2) / 1.1) + 1)]:
                dome(bm, (x0 + x1) / 2, z, y - 0.1, 0.13)
            # кольцо-ручка на круглой накладке
            rx = 1.6 * side
            cylinder_y(bm, rx, 11.2, y - 0.18, y, 0.5, 12)
            ring(bm, rx, 10.3, y - 0.3, 0.85, 0.12)
        # железные скобы на арке у пят
    else:
        bh = 0.6
        rows = [1.6, 4.9, 8.2, 11.5, 14.8]
        cols = [1.4, 3.2, 5.0]
        for side in (-1, 1):
            for z in rows:
                band(bm, style, z, bh, side, y, tip=False)
            for c in cols:
                x0 = c * side - bh / 2
                x1 = c * side + bh / 2
                zmax = 0.0
                # полоса вверх, пока створка достаточно широкая
                zz = 0.3
                while zz < APEX and half_width(style, zz + 0.6) > c + 0.6:
                    zz += 0.2
                zmax = zz
                box(bm, min(x0, x1), max(x0, x1), 0.3, zmax, y - 0.26, y - 0.13)
                for z in rows:
                    if z + bh / 2 < zmax:
                        dome(bm, c * side, z + bh / 2, y - 0.26, 0.2)
            # оковка края створки у середины
            box(bm, min(0.1 * side, 0.45 * side), max(0.1 * side, 0.45 * side), 0.3, APEX - 0.6, y - 0.13, y)
            ring(bm, 0.95 * side, 9.6, y - 0.4, 0.7, 0.11)
            cylinder_y(bm, 0.95 * side, 10.3, y - 0.3, y, 0.32, 10)
        # железные пластины на пятах арки
    _ = rng


def build(style="round"):
    rng = random.Random(7 if style == "round" else 11)
    col = get_collection()
    for ob in list(col.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    stone = mat("GF_Gate_Stone", (58, 55, 52), 0.9)
    stone2 = mat("GF_Gate_LeafStone", (44, 42, 40), 0.9)
    iron = mat("GF_Gate_Iron", (38, 38, 40), 0.55, 1.0)

    bm = bmesh.new()
    build_frame(bm, style, rng)
    frame = new_obj("Frame", bm, col, stone)
    bevel(frame, 0.06)

    bm = bmesh.new()
    build_leaves(bm, style)
    leaves = new_obj("Leaves", bm, col, stone2)
    bevel(leaves, 0.05)

    bm = bmesh.new()
    build_iron(bm, style, rng)
    iron_ob = new_obj("Iron", bm, col, iron)

    for ob in (frame, leaves):
        uv_tile(ob)
    for ob in (frame, leaves, iron_ob):
        for p in ob.data.polygons:
            p.use_smooth = False
    return [(o.name, tris(o)) for o in col.objects]


def export(path):
    col = get_collection()
    objs = list(col.objects)
    for o in objs:
        o.location -= ORIGIN
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True, export_yup=True, export_image_format="NONE")
    for o in objs:
        o.location += ORIGIN
    return path
