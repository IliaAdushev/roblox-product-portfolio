#!/usr/bin/env python3
"""Dev-синк без плагина Rojo: отдаёт все файлы src/ одним JSON по http://127.0.0.1:34875/bundle.
Studio (через MCP execute_luau) скачивает bundle и раскладывает скрипты так же, как Rojo.
Источник правды остаются файлы; это только для быстрых проверок."""
import http.server, json, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src")
MAP = {
    "shared": ["ReplicatedStorage", "Shared"],
    "server": ["ServerScriptService", "Server"],
    "client": ["StarterPlayer", "StarterPlayerScripts", "Client"],
}

def bundle():
    files = []
    for top, target in MAP.items():
        base = os.path.join(ROOT, top)
        for dirpath, _, names in os.walk(base):
            for n in sorted(names):
                if not n.endswith(".luau"):
                    continue
                rel = os.path.relpath(os.path.join(dirpath, n), base)
                parts = rel.split(os.sep)
                name = parts[-1]
                if name.endswith(".server.luau"):
                    cls, name = "Script", name[: -len(".server.luau")]
                elif name.endswith(".client.luau"):
                    cls, name = "LocalScript", name[: -len(".client.luau")]
                else:
                    cls, name = "ModuleScript", name[: -len(".luau")]
                with open(os.path.join(dirpath, n), encoding="utf-8") as f:
                    src = f.read()
                files.append({"path": target + parts[:-1] + [name], "class": cls, "source": src})
    return {"roots": list(MAP.values()), "files": files}

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = json.dumps(bundle()).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *a):
        pass

if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 34875
    http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
