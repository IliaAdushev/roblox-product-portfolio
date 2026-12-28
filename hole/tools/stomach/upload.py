# Загрузить 3 слоя желудка как Image (Open Cloud). RBX_KEY_FILE=<ключ> python3 upload.py
import json, os, sys, re
src = open(os.path.join(os.path.dirname(__file__), "..", "models", "upload_parts.py")).read()
src = src[: src.index("def h(p):")].replace("folder = sys.argv[1]", "folder = '.'")
src = re.sub(r"out_path = .*\ndone = .*\n", "", src)
exec(src)
here = os.path.dirname(os.path.abspath(__file__))
ids = {}
for n in ("stomach_back", "stomach_fill", "stomach_front"):
    ids[n] = upload(os.path.join(here, n + ".png"), "HH_" + n, "Image")
    print(n, ids[n], flush=True)
json.dump(ids, open(os.path.join(here, "uploads.json"), "w"), indent=1)
