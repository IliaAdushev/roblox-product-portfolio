#!/usr/bin/env python3
"""Модель из частей -> JSON для проверки анимации в Studio без загрузки (EditableMesh).
   python3 rig_json.py <модуль> <имя> <выход.json>
Вершины каждой части относительно её центра и развёрнуты на 180° (как после импорта Roblox),
чтобы проверять тот же код RigAnimator, что работает с загруженными мешами."""
import sys, json, importlib
import voxel
mod = importlib.import_module(sys.argv[1])
m = mod.ALL[sys.argv[2]]()
parts, pivots = voxel.build_parts(m)
allv = [v for (vs, _, _) in parts.values() for v in vs]
xs = [v[0] for v in allv]; zs = [v[2] for v in allv]
k = 1 / max(max(xs) - min(xs), max(zs) - min(zs))
out = {}
for g, (vs, cols, tris) in parts.items():
    if not tris:
        continue
    lo = [min(v[i] for v in vs) * k for i in range(3)]
    hi = [max(v[i] for v in vs) * k for i in range(3)]
    c = [(lo[i] + hi[i]) / 2 for i in range(3)]
    spec = m.parts.get(g, {})
    out[g] = {
        "v": [round(x, 5) for v in vs for x in (-(v[0] * k - c[0]), v[1] * k - c[1], -(v[2] * k - c[2]))],
        "c": ["%02x%02x%02x" % tuple(col) for col in cols[::4]],  # цвет на квад (4 вершины)
        "t": [i for t in tris for i in t],
        "center": c, "pivot": [p * k for p in pivots[g]],
        "anim": spec.get("anim"), "phase": spec.get("phase", 0), "side": spec.get("side", 0), "amp": spec.get("amp"),
    }
json.dump(out, open(sys.argv[3], "w"))
print(sys.argv[2], len(out), "parts", sum(len(p["t"]) // 3 for p in out.values()), "tris")
