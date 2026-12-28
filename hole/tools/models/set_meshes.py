#!/usr/bin/env python3
"""JSON {имя: meshId} (ответ Studio) -> assets.json, затем пересобрать MeshAssets.luau"""
import json, os, sys, subprocess
HERE = os.path.dirname(os.path.abspath(__file__))
got = json.loads(sys.stdin.read())
p = os.path.join(HERE, "assets.json")
a = json.load(open(p))
for n, mid in got.items():
    if mid.isdigit():
        a[n]["mesh"] = mid
    else:
        print("no mesh for", n, mid)
json.dump(a, open(p, "w"), indent=1, sort_keys=True)
subprocess.run([sys.executable, os.path.join(HERE, "gen_meshassets.py")], check=True)
