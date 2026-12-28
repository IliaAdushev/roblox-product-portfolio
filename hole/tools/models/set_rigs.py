#!/usr/bin/env python3
"""Загруженные модели из частей -> rigs.json, затем пересобрать MeshAssets.luau.
   python3 set_rigs.py <папка выгрузки> <id палитры> < ответ_studio.json
Ответ Studio: {модель: {часть: meshId}}. Центры, опоры и вид движения берутся из <папка>/parts.json
(его пишет export_parts.py)."""
import json, os, sys, subprocess
HERE = os.path.dirname(os.path.abspath(__file__))
folder, pal = sys.argv[1], sys.argv[2]
got = json.loads(sys.stdin.read())
info = json.load(open(os.path.join(folder, "parts.json")))
p = os.path.join(HERE, "rigs.json")
rigs = json.load(open(p)) if os.path.exists(p) else {}
for name, meshes in got.items():
    parts = {}
    for part, spec in info[name].items():
        mid = meshes.get(part)
        if not mid:
            print("no mesh for", name, part)
            continue
        parts[part] = dict(spec, mesh=mid)
    rigs[name] = {"palette": pal, "parts": parts}
json.dump(rigs, open(p, "w"), indent=1, sort_keys=True)
subprocess.run([sys.executable, os.path.join(HERE, "gen_meshassets.py")], check=True)
