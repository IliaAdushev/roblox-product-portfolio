"""Своя статуя для лобби Grimforge (задача 1.1-статуя, вариант А).

Высокая фигура в балахоне до пола, капюшон, лицо в тени, двумя руками держит
у пояса неглубокую бронзовую чашу, за головой тонкое кольцо нимба.

Запуск внутри Blender (Scripting или Blender MCP):
    exec(open("<путь>/grimforge/tools/statue_blender.py").read())
    build()                  # объекты GF_Statue_* в коллекции GF_Statue
    export("<папка>/Statue_Robed.glb")

1 единица Blender = 1 студ. Высота 9. Лицом к -Y. Низ по центру в начале координат
(на время сборки фигура стоит в ORIGIN, при экспорте сдвигается в 0).

Камень: балахон, капюшон, рукава и кисти собираются из простых форм, Voxel Remesh
сплавляет их в одну фигуру, потом вырезается проём капюшона и Decimate урезает
до бюджета. Складки: вертикальные волны на балахоне, сильнее внизу.
Чаша, нимб и тень лица отдельными частями, без текстур (цвет ставится в Studio).
UV на камне делается под повтор текстуры: 1 повтор на TILE студов.
"""

import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

COLLECTION = "GF_Statue"
ORIGIN = Vector((0, 60, 0))
VOXEL = 0.035
STONE_TRIS = 14000
TILE = 4.0  # студов на один повтор текстуры камня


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


def ellipsoid(bm, c, r, segs=16, rings=10):
    m = Matrix.Translation(ORIGIN + c) @ Matrix.Diagonal((r[0], r[1], r[2], 1))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def capsule(bm, a, b, ra, rb, step=0.22):
    a, b = ORIGIN + a, ORIGIN + b
    n = max(2, int((b - a).length / (step * min(ra, rb))))
    for i in range(n + 1):
        f = i / n
        r = ra + (rb - ra) * f
        m = Matrix.Translation(a.lerp(b, f)) @ Matrix.Diagonal((r, r, r, 1))
        bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.0, matrix=m)


def lathe(bm, center, profile, segs=24, axis_rot=None):
    rot = axis_rot or Matrix.Identity(3)
    rings = []
    for r, z in profile:
        if r < 1e-6:
            rings.append([bm.verts.new(center + rot @ Vector((0, 0, z)))])
        else:
            rings.append([bm.verts.new(center + rot @ Vector((r * math.cos(2 * math.pi * i / segs), r * math.sin(2 * math.pi * i / segs), z))) for i in range(segs)])
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1:
            continue
        for i in range(segs):
            j = (i + 1) % segs
            if len(a) == 1:
                bm.faces.new((a[0], b[i], b[j]))
            elif len(b) == 1:
                bm.faces.new((a[i], b[0], a[j]))
            else:
                bm.faces.new((a[i], b[i], b[j], a[j]))


# профиль балахона: (z, полуширина x, полуглубина y)
ROBE = [(0.0, 1.42, 1.22), (0.3, 1.38, 1.18), (1.5, 1.24, 1.03), (3.0, 1.04, 0.84), (4.2, 0.92, 0.72), (5.2, 0.98, 0.72), (6.15, 1.16, 0.74), (6.6, 1.04, 0.68), (6.95, 0.55, 0.45)]


def robe_r(z):
    for (z0, x0, y0), (z1, x1, y1) in zip(ROBE, ROBE[1:]):
        if z0 <= z <= z1:
            f = (z - z0) / (z1 - z0)
            f = f * f * (3 - 2 * f)
            return x0 + (x1 - x0) * f, y0 + (y1 - y0) * f
    return ROBE[-1][1], ROBE[-1][2]


def build_robe(bm, rng):
    N, K = 96, 70
    ph = [rng.uniform(0, 6.28) for _ in range(3)]
    rings = []
    for k in range(K + 1):
        z = ROBE[-1][0] * k / K
        rx, ry = robe_r(z)
        amp = 0.17 * max(0.0, 1 - z / 6.6) ** 0.9 + 0.025
        ring = []
        for i in range(N):
            t = 2 * math.pi * i / N
            # складки: острые гребни (|sin|), неровные по кругу и чуть уходят вбок с высотой
            w = abs(math.sin(5.5 * t + ph[0] + 0.05 * z)) * 0.7 + abs(math.sin(9 * t + ph[1] - 0.04 * z)) * 0.3
            w += 0.35 * noise.noise(Vector((math.cos(t) * 2, math.sin(t) * 2, z * 0.35 + ph[2])))
            s = 1 + amp * (w - 0.5)
            ring.append(bm.verts.new(ORIGIN + Vector((rx * s * math.cos(t), ry * s * math.sin(t), z))))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for i in range(N):
            j = (i + 1) % N
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bot = bm.verts.new(ORIGIN)
    top = bm.verts.new(ORIGIN + Vector((0, 0, ROBE[-1][0])))
    for i in range(N):
        j = (i + 1) % N
        bm.faces.new((rings[0][j], rings[0][i], bot))
        bm.faces.new((rings[-1][i], rings[-1][j], top))


def build_stone(bm, rng):
    build_robe(bm, rng)
    # капюшон: голова, острый задний конец, накидка на плечи
    ellipsoid(bm, Vector((0, 0.05, 7.62)), (0.72, 0.8, 0.95))
    ellipsoid(bm, Vector((0, -0.42, 7.98)), (0.5, 0.34, 0.42))  # козырёк капюшона над лицом
    ellipsoid(bm, Vector((0, 0.38, 8.08)), (0.42, 0.5, 0.62))
    ellipsoid(bm, Vector((0, 0.1, 6.62)), (1.22, 0.86, 0.36))
    # ткань капюшона спадает по бокам лица
    ellipsoid(bm, Vector((0.52, -0.2, 7.2)), (0.28, 0.45, 0.7))
    ellipsoid(bm, Vector((-0.52, -0.2, 7.2)), (0.28, 0.45, 0.7))
    for sx in (1, -1):
        # рукав: плечо, локоть, широкий раструб у запястья
        capsule(bm, Vector((1.02 * sx, 0.0, 6.2)), Vector((1.0 * sx, -0.15, 4.95)), 0.33, 0.37)
        capsule(bm, Vector((1.0 * sx, -0.15, 4.95)), Vector((0.62 * sx, -0.82, 4.72)), 0.37, 0.45)
        # кисть держит край чаши
        ellipsoid(bm, Vector((0.47 * sx, -1.02, 4.7)), (0.13, 0.2, 0.12), segs=12, rings=8)
        ellipsoid(bm, Vector((0.42 * sx, -1.12, 4.76)), (0.09, 0.14, 0.07), segs=10, rings=6)  # пальцы на кромке


def apply_mod(ob, mod):
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def new_obj(name, bm, col):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    return ob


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
    return s


def build():
    rng = random.Random(9)
    col = get_collection()
    for ob in list(col.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    log = []
    # камень
    bm = bmesh.new()
    build_stone(bm, rng)
    stone = new_obj("GF_Statue_Stone", bm, col)
    r = stone.modifiers.new("Remesh", "REMESH")
    r.mode, r.voxel_size, r.adaptivity = "VOXEL", VOXEL, 0.0
    apply_mod(stone, r)
    log.append(("remesh", tris(stone)))
    # проём капюшона
    bm = bmesh.new()
    ellipsoid(bm, Vector((0, -0.7, 7.45)), (0.46, 0.66, 0.68), segs=24, rings=14)
    cut = new_obj("GF_Statue_Cut", bm, col)
    b = stone.modifiers.new("Cut", "BOOLEAN")
    b.operation, b.object, b.solver = "DIFFERENCE", cut, "EXACT"
    apply_mod(stone, b)
    bpy.data.objects.remove(cut, do_unlink=True)
    log.append(("hood cut", tris(stone)))
    # низ под полом убрать
    bm = bmesh.new()
    bm.from_mesh(stone.data)
    dead = [f for f in bm.faces if all(v.co.z < ORIGIN.z + 0.003 for v in f.verts)]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(stone.data)
    bm.free()
    d = stone.modifiers.new("Decimate", "DECIMATE")
    d.ratio, d.use_collapse_triangulate = STONE_TRIS / tris(stone), True
    apply_mod(stone, d)
    log.append(("decimate", tris(stone)))
    for p in stone.data.polygons:
        p.use_smooth = True
    log.append(("uv scale", round(uv_tile(stone), 3)))
    stone.data.materials.append(mat("GF_StatueStone", (70, 66, 62), 0.9))

    # тень лица: тёмный ком внутри капюшона
    bm = bmesh.new()
    ellipsoid(bm, Vector((0, 0.13, 7.45)), (0.39, 0.3, 0.49), segs=14, rings=9)  # утоплена вглубь капюшона
    face = new_obj("GF_Statue_FaceShadow", bm, col)
    face.data.materials.append(mat("GF_StatueShadow", (12, 11, 10), 1.0))

    # чаша
    bm = bmesh.new()
    lathe(bm, ORIGIN + Vector((0, -1.12, 4.66)), [(0, -0.13), (0.18, -0.13), (0.22, -0.1), (0.42, -0.04), (0.54, 0.06), (0.57, 0.09), (0.53, 0.09), (0.44, 0.02), (0.22, -0.05), (0, -0.06)], segs=28)
    bowl = new_obj("GF_Statue_Bowl", bm, col)
    bowl.data.materials.append(mat("GF_StatueBronze", (120, 82, 44), 0.45, 1.0))

    # нимб: тонкое кольцо за головой и две короткие спицы к капюшону
    bm = bmesh.new()
    c = ORIGIN + Vector((0, 0.98, 7.82))
    R, rr, N, M = 1.07, 0.058, 40, 8  # нимб шире капюшона, чтобы был виден спереди
    ring = []
    for i in range(N):
        a = 2 * math.pi * i / N
        ca = Vector((R * math.cos(a), 0, R * math.sin(a)))
        ring.append([bm.verts.new(c + ca + (ca.normalized() * math.cos(2 * math.pi * j / M) + Vector((0, 1, 0)) * math.sin(2 * math.pi * j / M)) * rr) for j in range(M)])
    for i in range(N):
        for j in range(M):
            bm.faces.new((ring[i][j], ring[(i + 1) % N][j], ring[(i + 1) % N][(j + 1) % M], ring[i][(j + 1) % M]))
    for sx in (1, -1):
        a = ORIGIN + Vector((0.3 * sx, 0.72, 7.35))
        e = c + Vector((R * math.cos(math.radians(-90 + 45 * sx)), 0, R * math.sin(math.radians(-90 + 45 * sx))))
        dvec = e - a
        rot = dvec.to_track_quat("Z", "Y").to_matrix().to_4x4()
        m = Matrix.Translation((a + e) / 2) @ rot
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.025, radius2=0.025, depth=dvec.length, matrix=m)
    halo = new_obj("GF_Statue_Halo", bm, col)
    halo.data.materials.append(mat("GF_StatueGold", (170, 130, 60), 0.35, 1.0))
    for o in (bowl, halo, face):
        for p in o.data.polygons:
            p.use_smooth = True
    log.append(("parts", [(o.name, tris(o)) for o in col.objects]))
    return log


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
