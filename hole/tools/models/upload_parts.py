#!/usr/bin/env python3
"""Загрузить палитру и все GLB из папки выгрузки в Roblox (Open Cloud), без сторонних пакетов.
   RBX_KEY_FILE=<файл с ключом> python3 upload_parts.py <папка>
Результат: <папка>/uploads.json = {"palette": imageId, "models": {имя: modelId}}.
Уже загруженные (тот же хеш файла) повторно не грузятся. Ключ никуда не пишется."""
import hashlib, json, os, sys, time, urllib.request, urllib.error, uuid

USER = "2629995350"
KEY = open(os.environ["RBX_KEY_FILE"], encoding="utf-8-sig").read().strip().strip("\ufeff")
folder = sys.argv[1]
out_path = os.path.join(folder, "uploads.json")
done = json.load(open(out_path)) if os.path.exists(out_path) else {"palette": None, "models": {}, "hash": {}}


def call(req):
    for attempt in range(6):
        try:
            with urllib.request.urlopen(req, timeout=120) as r:
                return json.loads(r.read() or b"{}")
        except urllib.error.HTTPError as e:
            body = e.read().decode(errors="replace")[:300]
            if e.code in (429, 500, 502, 503) and attempt < 5:
                time.sleep(3 * (attempt + 1))
                continue
            raise SystemExit(f"HTTP {e.code}: {body}")


def upload(path, name, kind):
    ctype = "model/gltf-binary" if path.endswith(".glb") else "image/png"
    meta = {"assetType": kind, "displayName": name, "description": "Hungry Hole",
            "creationContext": {"creator": {"userId": USER}}}
    b = uuid.uuid4().hex
    data = (f"--{b}\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n{json.dumps(meta)}\r\n"
            f"--{b}\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"{os.path.basename(path)}\"\r\n"
            f"Content-Type: {ctype}\r\n\r\n").encode() + open(path, "rb").read() + f"\r\n--{b}--\r\n".encode()
    req = urllib.request.Request("https://apis.roblox.com/assets/v1/assets", data=data, method="POST",
                                 headers={"x-api-key": KEY, "Content-Type": f"multipart/form-data; boundary={b}"})
    op = call(req)
    opid = op.get("operationId") or op.get("path", "").split("/")[-1]
    for _ in range(90):
        if op.get("done"):
            break
        time.sleep(2)
        op = call(urllib.request.Request(f"https://apis.roblox.com/assets/v1/operations/{opid}",
                                         headers={"x-api-key": KEY}))
    aid = (op.get("response") or {}).get("assetId")
    if not aid:
        raise SystemExit(f"no asset id for {name}: {json.dumps(op)[:300]}")
    return str(aid)


def h(p):
    return hashlib.sha1(open(p, "rb").read()).hexdigest()


pal = os.path.join(folder, "palette.png")
if not done["palette"] or done["hash"].get("palette.png") != h(pal):
    done["palette"] = upload(pal, "HH_palette_" + os.path.basename(folder.rstrip("/")), "Image")
    done["hash"]["palette.png"] = h(pal)
    print("palette", done["palette"], flush=True)
for f in sorted(os.listdir(folder)):
    if not f.endswith(".glb"):
        continue
    p = os.path.join(folder, f)
    n = f[:-4]
    if done["models"].get(n) and done["hash"].get(f) == h(p):
        continue
    done["models"][n] = upload(p, "HH_" + n, "Model")
    done["hash"][f] = h(p)
    json.dump(done, open(out_path, "w"), indent=1)
    print(n, done["models"][n], flush=True)
json.dump(done, open(out_path, "w"), indent=1)
print("done", folder)
