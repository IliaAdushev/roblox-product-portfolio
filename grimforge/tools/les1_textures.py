"""Лес1: мягкие неровные пятна и тропинка для земли (RGBA PNG, 256 и 512 px). Без внешних библиотек.
Запуск: python3 tools/les1_textures.py  -> assets/textures/forest_ground/*.png"""
import math, random, struct, zlib, os

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "forest_ground")

def write_png(path, w, h, px):  # px: список строк по w*(r,g,b,a)
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            raw.extend(px[y][x])
    def ch(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + ch(b"IDAT", zlib.compress(bytes(raw), 9)) + ch(b"IEND", b"")
    open(path, "wb").write(data)

def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)

def value_noise(seed, n):
    rnd = random.Random(seed)
    grid = [[rnd.random() for _ in range(n + 1)] for _ in range(n + 1)]
    def f(u, v):  # u, v в 0..1, с повтором
        x, y = u * n, v * n
        x0, y0 = int(x) % n, int(y) % n
        fx, fy = x - int(x), y - int(y)
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        a = grid[y0][x0] * (1 - fx) + grid[y0][(x0 + 1) % n] * fx
        b = grid[(y0 + 1) % n][x0] * (1 - fx) + grid[(y0 + 1) % n][(x0 + 1) % n] * fx
        return a * (1 - fy) + b * fy
    return f

def blob(path, size, seed, speckle):
    rnd = random.Random(seed)
    harm = [(k, rnd.uniform(0.05, 0.16) / (k ** 0.5), rnd.uniform(0, 6.283)) for k in range(2, 7)]
    n1, n2 = value_noise(seed + 1, 8), value_noise(seed + 2, 32)
    px = []
    for y in range(size):
        row = []
        for x in range(size):
            dx, dy = (x + 0.5) / size * 2 - 1, (y + 0.5) / size * 2 - 1
            r, th = math.hypot(dx, dy), math.atan2(dy, dx)
            R = 0.62 + sum(a * math.cos(k * th + p) for k, a, p in harm)
            R *= 0.9 + 0.2 * n1(x / size, y / size)
            a = smooth(1.0, 0.0, r / R) ** 1.3
            tone = 0.72 + 0.28 * n2(x / size, y / size)
            if speckle:
                s = n2((x * 1.7) / size % 1, (y * 1.3) / size % 1)
                a *= 0.25 + 0.9 * smooth(0.42, 0.62, s)
            c = int(255 * tone)
            row.append((c, c, c, int(255 * min(1.0, a))))
        px.append(row)
    write_png(path, size, size, px)

def trail(path, w, h, seed):
    rnd = random.Random(seed)
    n2 = value_noise(seed, 32)
    ph = rnd.uniform(0, 6.28)
    px = []
    for y in range(h):
        row = []
        for x in range(w):
            u = x / w
            cy = 0.5 + 0.17 * math.sin(u * 6.283 * 1.3 + ph) + 0.06 * math.sin(u * 6.283 * 3.1 + ph * 2)
            half = 0.16 + 0.05 * math.sin(u * 6.283 * 2.2 + ph)
            d = abs((y + 0.5) / h - cy) / half
            a = smooth(1.0, 0.25, d) * smooth(0.0, 0.18, u) * smooth(1.0, 0.82, u)
            a *= 0.55 + 0.45 * smooth(0.25, 0.7, n2(x / w, y / h))
            c = int(255 * (0.75 + 0.25 * n2(x / w * 3 % 1, y / h * 3 % 1)))
            row.append((c, c, c, int(255 * min(1.0, a))))
        px.append(row)
    write_png(path, w, h, px)

os.makedirs(OUT, exist_ok=True)
blob(os.path.join(OUT, "blob_soft_1.png"), 256, 11, False)
blob(os.path.join(OUT, "blob_soft_2.png"), 256, 23, False)
blob(os.path.join(OUT, "blob_litter_1.png"), 256, 37, True)
blob(os.path.join(OUT, "blob_litter_2.png"), 256, 51, True)
trail(os.path.join(OUT, "trail_1.png"), 512, 128, 7)
print("ok")
