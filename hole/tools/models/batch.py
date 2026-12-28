#!/usr/bin/env python3
"""Пачка моделей: Blender -> GLB + палитра -> загрузка в Roblox (Open Cloud).
   python3 batch.py <модуль>            (ключ в файле, путь в RBX_KEY_FILE)
Результат дописывается в assets.json: {имя: {"model": id, "palette": id}}.
Меш-id (MeshId) потом достаёт Studio (resolve.lua) и пишет gen_meshassets.py."""
import json, os, subprocess, sys, hashlib
HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER = "/Applications/Blender.app/Contents/MacOS/Blender"
UPLOAD = os.path.expanduser("~/.claude/skills/roblox-3d-model/scripts/upload_asset.py")
PY = os.environ.get("PYEXE", sys.executable)
mod = sys.argv[1]
out = os.path.join(os.environ.get("TMPDIR", "/tmp"), "m3d", "batch_" + mod)
subprocess.run([BLENDER, "--background", "--python", os.path.join(HERE, "export_glb.py"), "--", out, mod],
               check=True, capture_output=True)
assets_path = os.path.join(HERE, "assets.json")
assets = json.load(open(assets_path)) if os.path.exists(assets_path) else {}
env = dict(os.environ, ROBLOX_API_KEY=open(os.environ["RBX_KEY_FILE"]).read().strip(), ROBLOX_USER_ID="2629995350")

def up(path, name, kind):
    r = subprocess.run([PY, UPLOAD, "--file", path, "--name", name, "--asset-type", kind], env=env, capture_output=True, text=True)
    for line in r.stdout.splitlines() + r.stderr.splitlines():
        if "assetId=" in line:
            return line.split("assetId=")[1].split()[0]
    raise SystemExit("upload failed " + name + "\n" + r.stdout[-500:] + r.stderr[-500:])

def digest(path):
    return hashlib.sha1(open(path, "rb").read()).hexdigest()

pal_hash = digest(os.path.join(out, "palette.png"))
pal_id = next((a["palette"] for a in assets.values() if a.get("palette_hash") == pal_hash), None)
names = [f[:-4] for f in sorted(os.listdir(out)) if f.endswith(".glb")]
todo = [n for n in names if assets.get(n, {}).get("hash") != digest(os.path.join(out, n + ".glb")) or assets[n].get("palette_hash") != pal_hash]
if todo and not pal_id:
    pal_id = up(os.path.join(out, "palette.png"), "HH_palette_" + mod, "Image")
for n in todo:
    mid = up(os.path.join(out, n + ".glb"), "HH_" + n, "Model")
    assets[n] = {"model": mid, "palette": pal_id, "palette_hash": pal_hash, "hash": digest(os.path.join(out, n + ".glb")), "mesh": None}
    print(n, mid, flush=True)
json.dump(assets, open(assets_path, "w"), indent=1, sort_keys=True)
print("done", len(todo), "uploaded")
