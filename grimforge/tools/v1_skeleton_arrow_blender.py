"""Стрела скелета для Grimforge (задача В1). Своя, тёмная, не похожа на стрелу игрока
(у игрока серебряный листовой наконечник, красное древко, светлое оперение, длина 6.1).

Запуск внутри Blender (Blender MCP):
    exec(open("<путь>/grimforge/tools/u4_weapons_blender.py").read())   # общие куски: lathe, sweep, to_object...
    exec(open("<путь>/grimforge/tools/v1_skeleton_arrow_blender.py").read())
    build_skeleton_arrow()
    export_skeleton_arrow("<папка>")   # <папка>/SkeletonArrow.glb

1 единица Blender = 1 студ. Длинная ось по +Y Blender (после glTF это -Z, наконечник вперёд), центр в 0.
Части по материалу: Shaft (тёмное кривое древко), Head (чёрный зазубренный наконечник), Wrap (обмотка),
Fletch (рваное тёмное оперение). Цвет и материал ставит Studio. Без текстур.
"""

import math

import bmesh
import bpy
from mathutils import Vector


def build_skeleton_arrow():
    col = collection("GF_SkeletonArrow")
    total = 3.6
    y0 = -total / 2
    head = 0.6
    # древко: тонкое, чуть кривое
    bm = bmesh.new()
    pts = []
    for i in range(7):
        f = i / 6
        y = y0 + 0.05 + f * (total - head - 0.05)
        pts.append(Vector((0.03 * math.sin(f * 5.0), y, 0.02 * math.sin(f * 3.0 + 1))))
    sweep(bm, pts, 0.06, sides=6)
    shaft = to_object(bm, "Shaft", col)
    # наконечник: грубый трёхгранный с двумя зазубринами назад
    bm = bmesh.new()
    yb = y0 + total - head
    tip = bm.verts.new((0, y0 + total, 0))
    ring = []
    for k in range(3):
        a = 2 * math.pi * k / 3
        ring.append(bm.verts.new((0.16 * math.cos(a), yb + 0.12, 0.16 * math.sin(a))))
    back = bm.verts.new((0, yb - 0.08, 0))
    for k in range(3):
        bm.faces.new((ring[k], ring[(k + 1) % 3], tip))
        bm.faces.new((ring[(k + 1) % 3], ring[k], back))
    for s in (1, -1):  # зазубрины
        a = bm.verts.new((0.05 * s, yb + 0.15, 0))
        b = bm.verts.new((0.24 * s, yb - 0.1, 0))
        c = bm.verts.new((0.05 * s, yb + 0.02, 0.03))
        bm.faces.new((a, b, c) if s > 0 else (c, b, a))
    head_o = to_object(bm, "Head", col, smooth=False)
    # обмотка у наконечника и у оперения
    bm = bmesh.new()
    for y in (yb - 0.12, y0 + 0.95):
        lathe(bm, [(0, y - 0.07), (0.085, y - 0.06), (0.09, y + 0.06), (0, y + 0.07)], sides=6, axis="Y")
    wrap = to_object(bm, "Wrap", col)
    # оперение: два рваных пера (зубцы по краю)
    bm = bmesh.new()
    for k in range(2):
        a = math.pi * k + math.pi / 2
        d = Vector((math.cos(a), 0, math.sin(a)))
        prof = [(0.05, 0.12), (0.2, 0.22), (0.14, 0.36), (0.24, 0.5), (0.16, 0.62), (0.22, 0.78), (0.05, 0.86)]
        vs = [bm.verts.new(Vector((0, y0 + p[1], 0)) + d * p[0]) for p in prof]
        bm.faces.new(vs)
    fletch = to_object(bm, "Fletch", col, smooth=False)
    parts = [shaft, head_o, wrap, fletch]
    print("SkeletonArrow tris", sum(tris(o) for o in parts))
    return col, parts


def export_skeleton_arrow(folder):
    import os

    os.makedirs(folder, exist_ok=True)
    col = bpy.data.collections.get("GF_SkeletonArrow")
    bpy.ops.object.select_all(action="DESELECT")
    for o in col.objects:
        o.select_set(True)
    path = os.path.join(folder, "SkeletonArrow.glb")
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True,
                              export_materials="NONE", export_yup=True)
    return path
