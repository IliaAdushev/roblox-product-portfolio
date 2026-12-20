"""Свои текстуры огня для факела Grimforge (задача 1.3-огонь).

Нужен numpy. Удобнее всего запускать питоном, который лежит внутри Blender:
    /Applications/Blender.app/Contents/Resources/5.4/python/bin/python3.13 tools/draw_fire.py --out assets/fire

Что рисует (все PNG с прозрачностью, цвет уже внутри картинки):
    fire_flip_4x4.png   флипбук 4x4 (кадр 256 px), 16 кадров плавного цикла языков пламени
    fire_core.png       512 px, яркое жёлто-белое ядро (каплей)
    fire_tongue.png     512 px, один оранжевый язык пламени с рваным краем
    fire_glow.png       256 px, мягкий оранжевый ореол
    smoke_puff.png      256 px, клуб дыма (светло-серый, цвет задаёт эмиттер)
    spark.png           64 px, искра
    beam_soft.png       128 px, мягкая полоса для лунного луча (задача 1.4)
    dot_white.png       64 px, белая точка для частиц смерти врага (задача 1.8)

Огонь строится из шума (fBm), который едет вверх, внутри формы капли.
Цикл флипбука: кадр в момент t смешивается с тем же шумом в момент t - T,
поэтому 16-й кадр плавно переходит в 1-й. Seed фиксирован, результат повторяемый.
"""

import argparse
import os
import struct
import zlib

import numpy as np

# цвет огня: интенсивность 0..1 -> RGB (тёплый оранжевый, как у факелов в документе)
RAMP = [
    (0.00, (40, 4, 0)),
    (0.22, (150, 30, 2)),
    (0.45, (235, 95, 12)),
    (0.68, (255, 160, 40)),
    (0.86, (255, 215, 110)),
    (1.00, (255, 245, 210)),
]


def write_png(path, rgba):
    """rgba: uint8 массив HxWx4."""
    h, w, _ = rgba.shape
    raw = b"".join(b"\x00" + rgba[y].tobytes() for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


class Noise:
    """Гладкий value noise в 3D на решётке с периодом P (тайлится), плюс fBm."""

    def __init__(self, seed, P=64):
        self.P = P
        self.g = np.random.default_rng(seed).random((P, P, P)).astype(np.float32)

    def __call__(self, x, y, z):
        P = self.P
        xi, yi, zi = np.floor(x).astype(int), np.floor(y).astype(int), np.floor(z).astype(int)
        fx, fy, fz = x - xi, y - yi, z - zi
        sx, sy, sz = (f * f * f * (f * (f * 6 - 15) + 10) for f in (fx, fy, fz))
        out = 0
        for dx in (0, 1):
            wx = sx if dx else 1 - sx
            for dy in (0, 1):
                wy = sy if dy else 1 - sy
                for dz in (0, 1):
                    wz = sz if dz else 1 - sz
                    out = out + wx * wy * wz * self.g[(xi + dx) % P, (yi + dy) % P, (zi + dz) % P]
        return out

    def fbm(self, x, y, z, octaves=5):
        s, a, tot = 0.0, 0.5, 0.0
        for o in range(octaves):
            s = s + a * self(x * 2**o + o * 17.1, y * 2**o + o * 3.7, z * 2**o + o * 9.3)
            tot += a
            a *= 0.5
        return s / tot


def ramp(i):
    i = np.clip(i, 0, 1)
    out = np.zeros(i.shape + (3,), np.float32)
    for (a, ca), (b, cb) in zip(RAMP, RAMP[1:]):
        m = (i >= a) & (i <= b)
        f = ((i - a) / (b - a))[m][:, None]
        out[m] = np.array(ca, np.float32) * (1 - f) + np.array(cb, np.float32) * f
    return out


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def to_rgba(intensity, alpha_lo=0.04, alpha_hi=0.4):
    rgb = ramp(intensity)
    a = smoothstep(alpha_lo, alpha_hi, intensity) * 255
    return np.dstack([rgb, a]).clip(0, 255).astype(np.uint8)


def flame_field(nz, size, t, speed=1.6, width=0.5, tongues=1.0):
    """Интенсивность огня в кадре size x size в момент t (0..1 по циклу)."""
    lin = (np.arange(size) + 0.5) / size
    u = (lin[None, :] - 0.5) * 2  # -1..1
    v = 1 - lin[:, None]  # 0 низ, 1 верх
    u, v = np.broadcast_to(u, (size, size)), np.broadcast_to(v, (size, size))
    # покачивание: чем выше, тем сильнее
    sway = (nz.fbm(v * 1.2 - t * speed * 0.5, 3.3 + 0 * u, 0.7, 3) - 0.5) * 0.9 * v**1.4
    # вихри: горизонтальный сдвиг шумом, сильнее вверху
    wu = (nz.fbm(u * 2.0 + 7.0, v * 2.2 - t * speed * 1.2, 21.0, 3) - 0.5) * 0.55 * (0.15 + v)
    w = width * (1 - v) ** 0.5 + 0.06
    d = np.abs(u - sway - wu) / w
    n = nz.fbm(u * 2.6 * tongues, v * 2.4 - t * speed, 5.0, 5)
    n2 = nz.fbm(u * 6.0, v * 5.5 - t * speed * 1.8, 11.0, 4)
    # основа: светло в центре и внизу; шум рвёт верх на языки
    i = (1 - d) * 1.25 - v * 0.8 + (n - 0.5) * 1.9 * (0.25 + v) + (n2 - 0.5) * 0.5
    i = i * smoothstep(0.0, 0.1, v)  # мягкий низ, без резкой линии
    i = i * smoothstep(1.0, 0.8, v)  # ничего не упирается в верх кадра
    return np.clip(i * 1.3, 0, 1) ** 1.15


def flipbook(nz, grid=4, size=256, T=1.0):
    frames = grid * grid
    sheet = np.zeros((size * grid, size * grid, 4), np.uint8)
    for k in range(frames):
        t = k / frames * T
        a = flame_field(nz, size, t)
        b = flame_field(nz, size, t - T)
        f = t / T
        i = a * (1 - f) + b * f
        r, c = divmod(k, grid)
        sheet[r * size:(r + 1) * size, c * size:(c + 1) * size] = to_rgba(i)
    return sheet


def core(size=512):
    lin = (np.arange(size) + 0.5) / size
    u = (lin[None, :] - 0.5) * 2
    v = 1 - lin[:, None]
    w = 0.42 * np.clip(1 - v, 0, 1) ** 0.6 * smoothstep(0.0, 0.25, v) + 1e-3
    i = np.exp(-((u / w) ** 2) * 2.2) * smoothstep(0.02, 0.3, v) * smoothstep(0.98, 0.55, v)
    i = 0.6 + 0.4 * i
    a = (np.exp(-((u / w) ** 2) * 2.2) * smoothstep(0.02, 0.3, v) * smoothstep(0.98, 0.55, v))
    rgb = ramp(0.7 + 0.3 * i) * np.ones_like(i)[..., None]
    return np.dstack([rgb, smoothstep(0.03, 0.6, a) * 255]).clip(0, 255).astype(np.uint8)


def tongue(nz, size=512):
    i = flame_field(nz, size, 0.37, width=0.42, tongues=0.7)
    return to_rgba(i * 1.1, 0.05, 0.35)


def glow(size=256):
    lin = (np.arange(size) + 0.5) / size
    u = (lin[None, :] - 0.5) * 2
    v = (lin[:, None] - 0.5) * 2
    r = np.sqrt(u * u + (v * 0.85) ** 2)
    a = np.clip(1 - r, 0, 1) ** 2.2
    rgb = np.broadcast_to(np.array((255, 120, 30), np.float32), (size, size, 3))
    return np.dstack([rgb, a * 200]).clip(0, 255).astype(np.uint8)


def smoke(nz, size=256):
    lin = (np.arange(size) + 0.5) / size
    u = (lin[None, :] - 0.5) * 2
    v = (lin[:, None] - 0.5) * 2
    r = np.sqrt(u * u + v * v)
    n = nz.fbm(u * 2.0 + 40, v * 2.0 + 40, 2.0, 5)
    d = np.clip(1 - r * (0.9 + 0.5 * (n - 0.5) * 2), 0, 1) ** 1.6 * (0.55 + 0.9 * n)
    g = (205 + 40 * n)[..., None] * np.ones((1, 1, 3))
    return np.dstack([g, np.clip(d, 0, 1) * 235]).clip(0, 255).astype(np.uint8)


def spark(size=64):
    lin = (np.arange(size) + 0.5) / size
    u = (lin[None, :] - 0.5) * 2
    v = (lin[:, None] - 0.5) * 2
    r = np.sqrt(u * u + v * v)
    a = np.clip(1 - r, 0, 1) ** 2.5
    rgb = ramp(0.8 + 0.2 * a)
    return np.dstack([rgb, a * 255]).clip(0, 255).astype(np.uint8)


def beam_soft(w=128, h=128):
    """Текстура лунного луча: белая полоса, к левому и правому краю плавно прозрачная."""
    x = (np.arange(w) + 0.5) / w * 2 - 1  # -1..1 поперёк луча
    # середина плотная (до 0.4 ширины), к краям плавный спад до нуля
    a = smoothstep(1.0, 0.4, np.abs(x))
    a = np.broadcast_to(a[None, :], (h, w))
    rgb = np.full((h, w, 3), 255, np.float32)
    return np.dstack([rgb, a * 255]).clip(0, 255).astype(np.uint8)


def dot_white(size=64):
    """Мягкая белая точка: частицы при смерти врага (задача 1.8)."""
    lin = (np.arange(size) + 0.5) / size
    u = (lin[None, :] - 0.5) * 2
    v = (lin[:, None] - 0.5) * 2
    r = np.sqrt(u * u + v * v)
    a = np.clip(1 - r, 0, 1) ** 1.6
    rgb = np.full((size, size, 3), 255, np.float32)
    return np.dstack([rgb, a * 255]).clip(0, 255).astype(np.uint8)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="assets/fire")
    ap.add_argument("--seed", type=int, default=7)
    ap.add_argument("--preview", default="", help="папка для превью на тёмном фоне")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    nz = Noise(a.seed)
    jobs = {
        "fire_flip_4x4.png": lambda: flipbook(nz),
        "fire_core.png": core,
        "fire_tongue.png": lambda: tongue(Noise(a.seed + 1)),
        "fire_glow.png": glow,
        "smoke_puff.png": lambda: smoke(Noise(a.seed + 2)),
        "spark.png": spark,
        "beam_soft.png": beam_soft,
        "dot_white.png": dot_white,
    }
    for name, fn in jobs.items():
        img = fn()
        if not name.startswith("smoke"):
            # огонь рисуется сложением цвета (LightEmission 1): там, где прозрачно,
            # цвет должен быть чёрным, иначе вокруг частицы виден квадрат
            al = img[..., 3:4].astype(np.float32) / 255
            img = np.dstack([(img[..., :3] * al).astype(np.uint8), img[..., 3]])
        write_png(os.path.join(a.out, name), img)
        print(name, img.shape)
        if a.preview:  # то же на тёмном фоне, чтобы посмотреть глазами
            al = img[..., 3:4].astype(np.float32) / 255
            bg = np.array((22, 20, 18), np.float32)
            pv = (img[..., :3] * al + bg * (1 - al)).astype(np.uint8)
            os.makedirs(a.preview, exist_ok=True)
            write_png(os.path.join(a.preview, "preview_" + name), np.dstack([pv, np.full(pv.shape[:2], 255, np.uint8)]))


if __name__ == "__main__":
    main()
