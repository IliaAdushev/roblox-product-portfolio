"""Модель сундука Grimforge (задача Пр1), в Blender как У4, Сн2 и Лг2.

Запуск внутри Blender (Blender MCP):
    g = {}; exec(open("<путь>/grimforge/tools/pr1_chest_blender.py").read(), g)
    g["build_all"]()                 # коллекция GF_Chest с частями, число треугольников
    g["export_all"]("<папка>")       # <папка>/Chest.glb

Подгружает tools/u4_weapons_blender.py (lathe, collection...) и tools/sn2_weapons_blender.py (rbox, put).
1 единица Blender = 1 студ. Части разделены по материалу (цвет и материал ставит Studio из Config.Palette), текстур нет.
Низ сундука в Z = 0, центр по X и Y в нуле, лицом к зрителю -Y Blender (в Studio это +Z).
Старый деревянный сундук с выпуклой крышкой, железными полосами по краям, замком и заклёпками.
Части: Wood (доски), Iron (полосы, углы, заклёпки), Lock (замок и накладка).
"""

import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

if "build_swordbow" not in globals():
    exec(open("/Users/ilka/Desktop/Roblox/.claude/worktrees/grimforge-pm-design-7fae27/grimforge/tools/sn2_weapons_blender.py").read(), globals())

PR1_MODELS = ["Chest"]

W, D, H = 3.0, 2.0, 1.15  # ширина (X), глубина (Y), высота корпуса (Z)
LID_R = D / 2  # радиус крышки: полуцилиндр на корпусе, ось вдоль X
ARC = 9  # отрезков дуги крышки


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def arc_pts(r, grow=0.0):
    """Точки дуги крышки (y, z) от передней кромки через верх к задней, радиус r+grow, центр на высоте H."""
    pts = []
    for i in range(ARC + 1):
        a = math.pi * i / ARC  # 0 .. pi
        pts.append((-math.cos(a) * (r + grow), H + math.sin(a) * (r * 0.62 + grow)))  # чуть приплюснутая дуга
    return pts


def band_arc(bm, x0, x1, grow, inner=0.0):
    """Полоса по дуге крышки между x0 и x1: тонкая оболочка толщиной grow над крышкой."""
    outer = arc_pts(LID_R, grow)
    base = arc_pts(LID_R, inner)
    rows = []
    for (yo, zo), (yb, zb) in zip(outer, base):
        rows.append(
            [bm.verts.new((x0, yo, zo)), bm.verts.new((x1, yo, zo)), bm.verts.new((x1, yb, zb)), bm.verts.new((x0, yb, zb))]
        )
    for i in range(len(rows) - 1):
        a, b = rows[i], rows[i + 1]
        for k in range(4):
            bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])


def build_chest():
    col = collection("GF_Chest")

    # ---- дерево: корпус из досок и крышка-полуцилиндр
    bm = bmesh.new()
    rbox(bm, (W, D, H), T(0, 0, H / 2), bevel=0.07, seg=1)
    # лёгкие швы между досками на корпусе: тонкие выступающие планки спереди и сзади
    for k in (-1, 0, 1):
        z = H / 2 + k * 0.3
        for side in (-1, 1):
            rbox(bm, (W - 0.1, 0.03, 0.06), T(0, side * (D / 2 + 0.008), z), bevel=0.01, seg=1)
    # крышка: оболочка по дуге
    outer = arc_pts(LID_R, 0.0)
    inner = arc_pts(LID_R, -0.12)
    xl, xr = -W / 2, W / 2
    rows = []
    for (yo, zo), (yi, zi) in zip(outer, inner):
        rows.append([bm.verts.new((xl, yo, zo)), bm.verts.new((xr, yo, zo)), bm.verts.new((xr, yi, zi)), bm.verts.new((xl, yi, zi))])
    for i in range(len(rows) - 1):
        a, b = rows[i], rows[i + 1]
        for k in range(4):
            bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]))
    # низ и перёд/зад крышки закрывает корпус; щель между ними не видна
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    wood = put(bm, "Wood", col, smooth=False)

    # ---- железо: полосы на корпусе и крышке, угловые накладки, ножки, заклёпки
    bm = bmesh.new()
    for x in (-W / 2 + 0.28, W / 2 - 0.28):
        rbox(bm, (0.3, D + 0.1, H + 0.05), T(x, 0, H / 2), bevel=0.03, seg=1)
        band_arc(bm, x - 0.15, x + 0.15, 0.1, 0.0)
    # нижняя окантовка и верхний обруч по корпусу
    rbox(bm, (W + 0.1, D + 0.1, 0.16), T(0, 0, 0.08), bevel=0.03, seg=1)
    rbox(bm, (W + 0.08, D + 0.08, 0.1), T(0, 0, H - 0.05), bevel=0.02, seg=1)
    # угловые уголки сверху корпуса
    for sx in (-1, 1):
        for sy in (-1, 1):
            rbox(bm, (0.34, 0.34, 0.5), T(sx * (W / 2 - 0.02), sy * (D / 2 - 0.02), 0.28), bevel=0.04, seg=1)
    # заклёпки по полосам спереди и сзади
    for x in (-W / 2 + 0.28, W / 2 - 0.28):
        for sy in (-1, 1):
            for z in (0.3, 0.62, 0.95):
                rbox(bm, (0.1, 0.07, 0.1), T(x, sy * (D / 2 + 0.07), z), bevel=0.02, seg=1)
    iron = put(bm, "Iron", col, smooth=False)

    # ---- замок: накладка и корпус замка спереди по центру, дужка
    bm = bmesh.new()
    rbox(bm, (0.62, 0.1, 0.78), T(0, -(D / 2 + 0.07), H - 0.1), bevel=0.04, seg=1)  # накладка
    rbox(bm, (0.42, 0.2, 0.42), T(0, -(D / 2 + 0.2), H - 0.28), bevel=0.04, seg=1)  # корпус замка
    # дужка: маленькое кольцо
    lathe(bm, [(0.0, -0.05), (0.09, -0.05), (0.09, 0.05), (0.0, 0.05)], sides=6, axis="Y", origin=Vector((0, -(D / 2 + 0.34), H - 0.12)))
    lock = put(bm, "Lock", col, smooth=False)
    return [wood, iron, lock]


def build_all():
    objs = build_chest()
    out = {}
    for o in objs:
        out[o.name] = tris(o)
    out["TOTAL"] = sum(tris(o) for o in objs)
    # низ в нуле, центр по X и Y
    return out


def export_all(folder):
    os.makedirs(folder, exist_ok=True)
    col = bpy.data.collections.get("GF_Chest")
    bpy.ops.object.select_all(action="DESELECT")
    for o in col.objects:
        o.delta_location = (0, 0, 0)
        o.select_set(True)
    path = os.path.join(folder, "Chest.glb")
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True, export_materials="NONE", export_yup=True)
    return {"Chest": path}


PREVIEW3 = {"Wood": (0.3, 0.2, 0.12), "Iron": (0.18, 0.19, 0.21), "Lock": (0.5, 0.42, 0.25)}


def preview3(x0=3000.0):
    """Цветные материалы на части и копия на видном месте, чтобы снять look."""
    col = bpy.data.collections["GF_Chest"]
    for o in col.objects:
        base = o.name.split(".")[0]
        mat = bpy.data.materials.new("pv_" + base)
        mat.diffuse_color = PREVIEW3[base] + (1.0,)
        mat.use_nodes = True
        for n in mat.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                n.inputs["Base Color"].default_value = PREVIEW3[base] + (1.0,)
        o.data.materials.clear()
        o.data.materials.append(mat)
        o.location = (x0, 0, 0)
