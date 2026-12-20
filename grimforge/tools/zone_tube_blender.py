"""Полупрозрачная зона вокруг круга очереди (задача Л7): гладкая полая труба без граней.

Запуск внутри Blender (Scripting или Blender MCP):
    exec(open("<путь>/grimforge/tools/zone_tube_blender.py").read())
    build()                      # объект GF_QueueZone
    export("<папка>/QueueZone.glb")

Труба: SEGMENTS граней по кругу с гладкими нормалями (сглаживание), стенка из двух слоёв
(наружный и внутренний), чтобы её было видно и снаружи, и изнутри круга. Сверху и снизу
открыта (только узкое кольцо-торец). 1 единица Blender = 1 студ, ось вверх Z, низ в нуле.
"""

import math

import bmesh
import bpy

NAME = "GF_QueueZone"
SEGMENTS = 64
RADIUS = 8.0  # середина стенки: круг 16 студов
THICK = 0.1
HEIGHT = 16.0


def build():
    old = bpy.data.objects.get(NAME)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    bm = bmesh.new()
    ro, ri = RADIUS + THICK / 2, RADIUS - THICK / 2
    rings = {}
    for key, r, z in (("ob", ro, 0.0), ("ot", ro, HEIGHT), ("ib", ri, 0.0), ("it", ri, HEIGHT)):
        rings[key] = [bm.verts.new((r * math.cos(2 * math.pi * i / SEGMENTS), r * math.sin(2 * math.pi * i / SEGMENTS), z)) for i in range(SEGMENTS)]
    for i in range(SEGMENTS):
        j = (i + 1) % SEGMENTS
        bm.faces.new((rings["ob"][i], rings["ob"][j], rings["ot"][j], rings["ot"][i]))  # наружу
        bm.faces.new((rings["ib"][j], rings["ib"][i], rings["it"][i], rings["it"][j]))  # внутрь
        bm.faces.new((rings["ot"][i], rings["ot"][j], rings["it"][j], rings["it"][i]))  # верхний торец
        bm.faces.new((rings["ib"][i], rings["ib"][j], rings["ob"][j], rings["ob"][i]))  # нижний торец
    me = bpy.data.meshes.new(NAME)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(NAME, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = (0, 300, 0)
    return sum(len(p.vertices) - 2 for p in me.polygons)


def export(path):
    ob = bpy.data.objects[NAME]
    loc = ob.location.copy()
    ob.location = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True, export_yup=True, export_image_format="NONE")
    ob.location = loc
    return path
