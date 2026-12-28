"""Ск1: загружает GLB из assets/models/sk1/ в Roblox как Model через Open Cloud и печатает assetId.
Ключ читается только из ~/.grimforge_opencloud_key и нигде не печатается.
    python3 tools/sk1_upload.py Mummy Ghost Lich
Нужен доступ к apis.roblox.com. Загруженное удалить через API нельзя, поэтому зря не гоняй.
"""
import json
import os
import sys
import time
import urllib.request
import uuid

KEY = open(os.path.expanduser("~/.grimforge_opencloud_key")).read().strip()
USER = "2629995350"  # аккаунт Ильи (тот же, что в Studio)
HERE = os.path.dirname(os.path.abspath(__file__))
H = {"x-api-key": KEY}


def call(url, data=None, headers=None):
    req = urllib.request.Request(url, data=data, headers={**H, **(headers or {})})
    with urllib.request.urlopen(req) as r:
        return json.loads(r.read())


def upload(name):
    path = os.path.join(HERE, "..", "assets", "models", "sk1", name + ".glb")
    meta = json.dumps({"assetType": "Model", "displayName": "SK1_" + name, "description": "Grimforge SK1", "creationContext": {"creator": {"userId": USER}}})
    boundary = uuid.uuid4().hex
    body = b""
    body += f'--{boundary}\r\nContent-Disposition: form-data; name="request"\r\n\r\n{meta}\r\n'.encode()
    body += f'--{boundary}\r\nContent-Disposition: form-data; name="fileContent"; filename="{name}.glb"\r\nContent-Type: model/gltf-binary\r\n\r\n'.encode()
    body += open(path, "rb").read() + f"\r\n--{boundary}--\r\n".encode()
    op = call("https://apis.roblox.com/assets/v1/assets", body, {"Content-Type": "multipart/form-data; boundary=" + boundary})
    oid = op["path"].split("/")[-1]
    for _ in range(60):
        time.sleep(3)
        res = call("https://apis.roblox.com/assets/v1/operations/" + oid)
        if res.get("done"):
            r = res["response"]
            return r["assetId"], r.get("moderationResult", {}).get("moderationState")
    raise RuntimeError("не дождался " + name)


for n in sys.argv[1:]:
    print(n, *upload(n))
