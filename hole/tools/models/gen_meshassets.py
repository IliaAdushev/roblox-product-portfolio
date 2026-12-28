#!/usr/bin/env python3
"""assets.json + KINDS из модулей -> src/shared/MeshAssets.luau"""
import json, os, importlib, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
MODULES = ["creatures", "city_small", "picnic", "city_life", "city_street", "city_big", "city_cars", "region", "nature_extra", "continent", "space"]
assets = json.load(open(os.path.join(HERE, "assets.json")))
kinds, lods = {}, {}
for m in MODULES:
    try:
        mod = importlib.import_module(m)
    except ModuleNotFoundError:
        continue
    kinds.update(getattr(mod, "KINDS", {}))
    lods.update(getattr(mod, "LOD", {}))
    import voxel
    from collections import Counter
    for n, fn in mod.ALL.items():
        if n not in lods:
            model = fn()
            top = Counter(voxel.voxelize(model).values()).most_common(1)[0][0]
            lods[n] = model.palette[top]
L = ["-- СГЕНЕРИРОВАНО hole/tools/models/gen_meshassets.py, руками не править.",
     "-- Меши из Blender (воксельный стиль), загруженные в Roblox. kinds: вид предмета -> варианты.",
     "", "local MeshAssets = {}", "", "MeshAssets.meshes = {"]
for n in sorted(assets):
    a = assets[n]
    if not a.get("mesh"):
        continue
    c = lods.get(n, (200, 200, 200))
    L.append(f'\t{n} = {{ mesh = "rbxassetid://{a["mesh"]}", tex = "rbxassetid://{a["palette"]}", lod = Color3.fromRGB({c[0]}, {c[1]}, {c[2]}) }},')
L += ["}", "", "-- модели из частей (анимация): c центр части, p точка крепления (единичный размер модели)",
      "MeshAssets.rigs = {"]
rp = os.path.join(HERE, "rigs.json")
rigs = json.load(open(rp)) if os.path.exists(rp) else {}
def v3(v):
    return "Vector3.new(" + ", ".join(f"{x:.5g}" for x in v) + ")"
for n in sorted(rigs):
    r = rigs[n]
    c = lods.get(n, (200, 200, 200))
    L.append(f'\t{n} = {{ tex = "rbxassetid://{r["palette"]}", lod = Color3.fromRGB({c[0]}, {c[1]}, {c[2]}), parts = {{')
    for part in sorted(r["parts"]):
        q = r["parts"][part]
        anim = f'"{q["anim"]}"' if q.get("anim") else "nil"
        amp = q["amp"] if q.get("amp") is not None else "nil"
        L.append(f'\t\t{{ name = "{part}", mesh = "rbxassetid://{q["mesh"]}", c = {v3(q["center"])}, p = {v3(q["pivot"])}, '
                 f'anim = {anim}, phase = {q.get("phase", 0)}, side = {q.get("side", 0)}, amp = {amp} }},')
    L.append("\t} },")
L += ["}", "", "MeshAssets.kinds = {"]
for k in sorted(kinds):
    vs = [v for v in kinds[k] if assets.get(v, {}).get("mesh") or v in rigs]
    if vs:
        L.append(f'\t{k} = {{ ' + ", ".join(f'"{v}"' for v in vs) + " },")
L += ["}", "", "return MeshAssets", ""]
open(os.path.join(HERE, "..", "..", "src", "shared", "MeshAssets.luau"), "w").write("\n".join(L))
print("written")
