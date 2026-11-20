# Локальные сохранения для Studio, пока место не опубликовано на Roblox.
# Без публикации DataStore в Studio не работает, и покупки пропадают после выхода.
# Запуск:  python3 tools/devsave.py   (держать открытым, пока играешь в Studio)
# Сохранения лежат в tools/devsaves/<ключ>.json. После публикации места не нужен:
# игра сама будет сохранять в настоящий DataStore.
import http.server
import json
import os
import re

PORT = 34884
DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "devsaves")
os.makedirs(DIR, exist_ok=True)


def path_for(key):
    if not re.fullmatch(r"[A-Za-z0-9_\-]{1,64}", key or ""):
        return None
    return os.path.join(DIR, key + ".json")


class Handler(http.server.BaseHTTPRequestHandler):
    def _key(self):
        q = self.path.split("?", 1)[1] if "?" in self.path else ""
        for part in q.split("&"):
            if part.startswith("key="):
                return part[4:]
        return None

    def _send(self, code, body=b""):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path.startswith("/ping"):
            return self._send(200, b'"ok"')
        if self.path.startswith("/load"):
            p = path_for(self._key())
            if not p:
                return self._send(400)
            if not os.path.exists(p):
                return self._send(200, b"null")
            with open(p, "rb") as f:
                return self._send(200, f.read())
        self._send(404)

    def do_POST(self):
        if not self.path.startswith("/save"):
            return self._send(404)
        p = path_for(self._key())
        n = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(n)
        try:
            json.loads(body)
        except ValueError:
            return self._send(400)
        if not p:
            return self._send(400)
        tmp = p + ".tmp"
        with open(tmp, "wb") as f:
            f.write(body)
        os.replace(tmp, p)
        self._send(200, b'"ok"')

    def log_message(self, fmt, *args):
        pass


if __name__ == "__main__":
    print("devsave: http://127.0.0.1:%d  ->  %s" % (PORT, DIR))
    http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
