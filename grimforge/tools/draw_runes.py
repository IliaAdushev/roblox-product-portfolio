"""Draw the queue-circle rune picture for Grimforge (task 1.5).

Pure Python (only the standard library), so it runs anywhere:
    python3 tools/draw_runes.py --variant 1 --out assets/runes/queue_circle2_v1.png

Every glyph is generated here from strokes on a small grid (no reference images).
The picture is 1024x1024 with a transparent background: a ring of runes and a
compass with 8 rays from the centre, each ray ending in its own sign.
Lines are a little uneven (wobble + width changes + small chips), like cuts in stone.
"""

import argparse
import math
import random
import struct
import zlib

SIZE = 1024
C = SIZE / 2

# colours (r, g, b): bright ember core fading to a deeper glow at the edges
CORE = (255, 176, 86)
EDGE = (214, 86, 24)


class Canvas:
    def __init__(self, size):
        self.size = size
        self.core = [0.0] * (size * size)  # line coverage 0..1
        self.glow = [0.0] * (size * size)  # soft halo 0..1

    def segment(self, ax, ay, bx, by, w0, w1, glow_px):
        """Stamp one segment with a width that goes from w0 to w1."""
        size = self.size
        pad = max(w0, w1) / 2 + glow_px + 2
        x0 = max(0, int(min(ax, bx) - pad))
        x1 = min(size - 1, int(max(ax, bx) + pad) + 1)
        y0 = max(0, int(min(ay, by) - pad))
        y1 = min(size - 1, int(max(ay, by) + pad) + 1)
        dx, dy = bx - ax, by - ay
        ll = dx * dx + dy * dy or 1e-9
        core, glow = self.core, self.glow
        for y in range(y0, y1 + 1):
            py = y + 0.5 - ay
            row = y * size
            for x in range(x0, x1 + 1):
                px = x + 0.5 - ax
                t = (px * dx + py * dy) / ll
                if t < 0:
                    t = 0.0
                elif t > 1:
                    t = 1.0
                ex, ey = px - t * dx, py - t * dy
                d = math.sqrt(ex * ex + ey * ey)
                half = (w0 + (w1 - w0) * t) / 2
                c = half - d + 0.5
                i = row + x
                if c > 0:
                    if c > 1:
                        c = 1.0
                    if c > core[i]:
                        core[i] = c
                if glow_px > 0:
                    g = 1 - (d - half) / glow_px
                    if g > 0:
                        if g > 1:
                            g = 1.0
                        g = g * g
                        if g > glow[i]:
                            glow[i] = g

    def png(self, path, glow_alpha=0.38):
        size = self.size
        raw = bytearray()
        core, glow = self.core, self.glow
        for y in range(size):
            raw.append(0)
            row = y * size
            for x in range(size):
                c = core[row + x]
                g = glow[row + x] * glow_alpha
                a = c if c > g else g
                if a <= 0:
                    raw += b"\x00\x00\x00\x00"
                    continue
                k = c  # core share decides the colour
                raw.append(int(EDGE[0] + (CORE[0] - EDGE[0]) * k))
                raw.append(int(EDGE[1] + (CORE[1] - EDGE[1]) * k))
                raw.append(int(EDGE[2] + (CORE[2] - EDGE[2]) * k))
                raw.append(int(a * 255 + 0.5))

        def chunk(tag, data):
            return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

        with open(path, "wb") as f:
            f.write(b"\x89PNG\r\n\x1a\n")
            f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)))
            f.write(chunk(b"IDAT", zlib.compress(bytes(raw), 9)))
            f.write(chunk(b"IEND", b""))

    def png_white_layers(self, base, glow_alpha=0.38):
        """Тот же рисунок белым в два слоя, цвет задаёт игра (ImageColor3):
        base_edge.png: вся линия с ореолом (сюда насыщенный цвет кромки),
        base_core.png: середина линии (сверху, сюда светлый цвет ядра).
        Слой ядра поверх слоя кромки даёт тот же переход цвета, что и png()."""
        size = self.size
        core, glow = self.core, self.glow
        edge_raw, core_raw = bytearray(), bytearray()
        for y in range(size):
            edge_raw.append(0)
            core_raw.append(0)
            row = y * size
            for x in range(size):
                c = core[row + x]
                g = glow[row + x] * glow_alpha
                a = c if c > g else g
                edge_raw += bytes((255, 255, 255, int(a * 255 + 0.5))) if a > 0 else b"\x00\x00\x00\x00"
                core_raw += bytes((255, 255, 255, int(c * 255 + 0.5))) if c > 0 else b"\x00\x00\x00\x00"

        def chunk(tag, data):
            return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

        for suffix, raw in (("_edge.png", edge_raw), ("_core.png", core_raw)):
            with open(base + suffix, "wb") as f:
                f.write(b"\x89PNG\r\n\x1a\n")
                f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)))
                f.write(chunk(b"IDAT", zlib.compress(bytes(raw), 9)))
                f.write(chunk(b"IEND", b""))


class Pen:
    """Draws polylines with stone-cut unevenness."""

    def __init__(self, canvas, rng, width, wobble, glow_px, chip=0.03):
        self.cv = canvas
        self.rng = rng
        self.width = width
        self.wobble = wobble
        self.glow_px = glow_px
        self.chip = chip  # how often the cut gets a small chip (wider spot)

    def line(self, pts, width=None, step=6.0, closed=False):
        width = width or self.width
        if closed:
            pts = list(pts) + [pts[0]]
        # resample into short pieces
        dense = []
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            n = max(1, int(math.hypot(bx - ax, by - ay) / step))
            for k in range(n):
                t = k / n
                dense.append((ax + (bx - ax) * t, ay + (by - ay) * t))
        dense.append(pts[-1])
        # smooth random wobble across the line + width drift + rare chips
        rng = self.rng
        off, woff = 0.0, 0.0
        out = []
        for i, (x, y) in enumerate(dense):
            j = min(i + 1, len(dense) - 1)
            k = max(i - 1, 0)
            tx, ty = dense[j][0] - dense[k][0], dense[j][1] - dense[k][1]
            tl = math.hypot(tx, ty) or 1
            nx, ny = -ty / tl, tx / tl
            off = off * 0.75 + rng.uniform(-1, 1) * self.wobble * 0.5
            woff = woff * 0.8 + rng.uniform(-1, 1) * 0.35
            w = width * (1 + woff * 0.35)
            if rng.random() < self.chip:  # small chip in the cut
                w *= rng.uniform(1.25, 1.5)
            out.append((x + nx * off, y + ny * off, max(1.5, w)))
        for (ax, ay, aw), (bx, by, bw) in zip(out, out[1:]):
            self.cv.segment(ax, ay, bx, by, aw, bw, self.glow_px)

    def circle(self, cx, cy, r, width=None, a0=0.0, a1=math.tau):
        n = max(12, int(abs(a1 - a0) * r / 6))
        pts = [(cx + r * math.cos(a0 + (a1 - a0) * i / n), cy + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]
        self.line(pts, width)


# ---------------------------------------------------------------- glyphs
# A glyph is a list of strokes in local units (x right, y up), about 1 unit tall.

GRID = [(x, y) for y in (0.5, 0.17, -0.17, -0.5) for x in (-0.3, 0.0, 0.3)]


def make_rune(rng, curvy=False):
    strokes = []
    stave = rng.random() < 0.75
    if stave:
        sx = rng.choice((-0.3, 0.0, 0.0, 0.3))
        strokes.append([(sx, 0.5), (sx, -0.5)])
    used = set()
    extra = rng.randint(2, 3) if stave else rng.randint(3, 4)
    tries = 0
    while len(used) < extra and tries < 40:
        tries += 1
        a, b = rng.sample(range(len(GRID)), 2)
        pa, pb = GRID[a], GRID[b]
        dist = math.hypot(pa[0] - pb[0], pa[1] - pb[1])
        if dist < 0.3 or dist > 0.8 or (a, b) in used or (b, a) in used:
            continue
        if stave and abs(pa[0] - pb[0]) < 1e-6 and abs(pa[0] - strokes[0][0][0]) < 1e-6:
            continue  # would lie on the stave
        used.add((a, b))
        if curvy and rng.random() < 0.45:
            mx, my = (pa[0] + pb[0]) / 2, (pa[1] + pb[1]) / 2
            nx, ny = -(pb[1] - pa[1]), pb[0] - pa[0]
            bend = rng.choice((-0.45, 0.45))
            ctrl = (mx + nx * bend, my + ny * bend)
            pts = []
            for i in range(9):
                t = i / 8
                pts.append(((1 - t) ** 2 * pa[0] + 2 * (1 - t) * t * ctrl[0] + t * t * pb[0],
                            (1 - t) ** 2 * pa[1] + 2 * (1 - t) * t * ctrl[1] + t * t * pb[1]))
            strokes.append(pts)
        else:
            strokes.append([pa, pb])
    return strokes


def make_runes(rng, count, curvy=False):
    seen, runes = set(), []
    while len(runes) < count:
        r = make_rune(rng, curvy)
        key = tuple(sorted(tuple(round(v, 2) for p in s for v in p) for s in r))
        if key in seen:
            continue
        seen.add(key)
        runes.append(r)
    return runes


def circle_pts(cx, cy, r, n=16, a0=0.0, a1=math.tau):
    return [(cx + r * math.cos(a0 + (a1 - a0) * i / n), cy + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def ray_signs():
    """8 distinct signs for the ray ends, built from simple shapes (local units)."""
    tri = [(0, 0.5), (-0.43, -0.25), (0.43, -0.25), (0, 0.5)]
    return [
        [circle_pts(0, 0, 0.42, 20), [(0, 0.42), (0, -0.42)]],                       # circle split by a line
        [tri, [(0, -0.25), (0, -0.55)]],                                             # triangle on a stem
        [[(-0.4, 0.4), (0.4, -0.4)], [(-0.4, -0.4), (0.4, 0.4)], circle_pts(0, 0, 0.18, 12)],  # cross with eye
        [circle_pts(0, 0, 0.45, 20, math.radians(-120), math.radians(120)), [(0.1, 0.3), (0.1, -0.3)]],  # crescent + bar
        [[(-0.4, -0.45), (0, 0.45), (0.4, -0.45)], [(-0.25, -0.1), (0.25, -0.1)]],   # arrow tent
        [[(0, 0.5), (0.4, 0), (0, -0.5), (-0.4, 0), (0, 0.5)], [(-0.4, 0), (0.4, 0)]],  # diamond split
        [[(-0.35, 0.45), (0.35, 0.45)], [(0, 0.45), (0, -0.5)], [(-0.3, -0.2), (0, -0.5), (0.3, -0.2)]],  # anchor-like
        [circle_pts(0, 0.18, 0.25, 14), [(0, -0.07), (0, -0.5)], [(-0.3, -0.3), (0.3, -0.3)]],  # ring on a cross
    ]


def place(strokes, cx, cy, scale, angle):
    """Local glyph -> image coordinates. angle: direction of the glyph's 'up' in image space."""
    ux, uy = math.cos(angle), math.sin(angle)       # up
    rx, ry = -uy, ux                                # right
    out = []
    for s in strokes:
        out.append([(cx + (p[0] * rx + p[1] * ux) * scale, cy + (p[0] * ry + p[1] * uy) * scale) for p in s])
    return out


def draw(variant, seed, out, white=False):
    rng = random.Random(seed)
    cv = Canvas(SIZE)
    if variant == 1:
        # Angular runes, plain double ring, 4 long + 4 short rays.
        pen = Pen(cv, rng, width=6.5, wobble=2.2, glow_px=9)
        pen.circle(C, C, 486)
        pen.circle(C, C, 420)
        runes = make_runes(random.Random(seed + 1), 24)
        for i, g in enumerate(runes):
            a = -math.pi / 2 + i * math.tau / 24
            for s in place(g, C + 453 * math.cos(a), C + 453 * math.sin(a), 44, a):
                pen.line(s, width=5.5)
        pen.circle(C, C, 62)
        pen.circle(C, C, 26, width=5)
        signs = ray_signs()
        for k in range(8):
            a = -math.pi / 2 + k * math.tau / 8
            r_end = 330 if k % 2 == 0 else 250
            pen.line([(C + 62 * math.cos(a), C + 62 * math.sin(a)), (C + r_end * math.cos(a), C + r_end * math.sin(a))], width=7)
            sr = r_end + 42
            for s in place(signs[k], C + sr * math.cos(a), C + sr * math.sin(a), 64, a):
                pen.line(s, width=5.5)
    elif variant == 2:
        # Runes separated by ticks, star-shaped compass of kite rays, signs inside small circles.
        pen = Pen(cv, rng, width=6.0, wobble=2.0, glow_px=10)
        pen.circle(C, C, 490)
        pen.circle(C, C, 476, width=3.5)
        pen.circle(C, C, 404)
        runes = make_runes(random.Random(seed + 1), 20)
        for i, g in enumerate(runes):
            a = -math.pi / 2 + i * math.tau / 20
            for s in place(g, C + 440 * math.cos(a), C + 440 * math.sin(a), 42, a):
                pen.line(s, width=5.5)
            t = a + math.tau / 40
            pen.line([(C + 404 * math.cos(t), C + 404 * math.sin(t)), (C + 476 * math.cos(t), C + 476 * math.sin(t))], width=3.5)
        signs = ray_signs()
        rng2 = random.Random(seed + 2)
        order = list(range(8))
        rng2.shuffle(order)
        for k in range(8):
            a = -math.pi / 2 + k * math.tau / 8
            side = math.radians(9 if k % 2 == 0 else 6)
            tip = 300 if k % 2 == 0 else 240
            p_in = (C + 40 * math.cos(a), C + 40 * math.sin(a))
            p_l = (C + 110 * math.cos(a - side * 2.2), C + 110 * math.sin(a - side * 2.2))
            p_r = (C + 110 * math.cos(a + side * 2.2), C + 110 * math.sin(a + side * 2.2))
            p_tip = (C + tip * math.cos(a), C + tip * math.sin(a))
            pen.line([p_in, p_l, p_tip, p_r, p_in], width=5.5)
            pen.line([p_in, p_tip], width=3)
            sr = tip + 48
            scx, scy = C + sr * math.cos(a), C + sr * math.sin(a)
            pen.circle(scx, scy, 40, width=4.5)
            for s in place(signs[order[k]], scx, scy, 46, a):
                pen.line(s, width=4.5)
        pen.circle(C, C, 40, width=5)
    else:
        # Curved runes, ring of dots, double-line rays, signs inside triangles.
        pen = Pen(cv, rng, width=6.0, wobble=2.6, glow_px=9)
        pen.circle(C, C, 488)
        pen.circle(C, C, 408)
        for i in range(48):
            a = i * math.tau / 48
            pen.circle(C + 498 * math.cos(a), C + 498 * math.sin(a), 3.5, width=5)
        runes = make_runes(random.Random(seed + 1), 22, curvy=True)
        for i, g in enumerate(runes):
            a = -math.pi / 2 + i * math.tau / 22
            for s in place(g, C + 448 * math.cos(a), C + 448 * math.sin(a), 46, a):
                pen.line(s, width=5.5)
        pen.circle(C, C, 92, width=5)
        pen.circle(C, C, 74, width=3.5)
        signs = ray_signs()
        rng2 = random.Random(seed + 3)
        order = list(range(8))
        rng2.shuffle(order)
        for k in range(8):
            a = -math.pi / 2 + k * math.tau / 8 + math.tau / 16
            tip = 300
            for d in (-7, 7):
                nx, ny = -math.sin(a) * d, math.cos(a) * d
                pen.line([(C + 92 * math.cos(a) + nx, C + 92 * math.sin(a) + ny), (C + tip * math.cos(a) + nx, C + tip * math.sin(a) + ny)], width=4)
            sr = tip + 50
            scx, scy = C + sr * math.cos(a), C + sr * math.sin(a)
            tri = place([[(0, 0.62), (-0.58, -0.42), (0.58, -0.42), (0, 0.62)]], scx, scy, 78, a)
            pen.line(tri[0], width=4.5)
            for s in place(signs[order[k]], scx, scy - 0, 34, a):
                pen.line(s, width=4.5)
        # centre: small rune
        for s in place(make_runes(random.Random(seed + 9), 1, curvy=True)[0], C, C, 60, -math.pi / 2):
            pen.line(s, width=5.5)
    if white:
        cv.png_white_layers(out)
    else:
        cv.png(out)


# ---------------------------------------------------------------- circles for 1, 3 and 4 players (task L2)
# Same hand as variant 2 "star": runes between rims with ticks, kite-shaped rays.
# The more players, the busier the picture. All of the same size (the circle is 16 studs in the game).


def polar(r, a):
    return (C + r * math.cos(a), C + r * math.sin(a))


def rune_band(pen, seed, r_in, r_out, count, scale, ticks=True, rim=True, dots=False, offset=0.0, curvy=False):
    """Ring of runes between two circles. rim: thin second line just inside the outer circle."""
    pen.circle(C, C, r_out)
    top = r_out
    if rim:
        top = r_out - 14
        pen.circle(C, C, top, width=3.5)
    pen.circle(C, C, r_in)
    mid = (r_in + top) / 2
    runes = make_runes(random.Random(seed), count, curvy)
    for i, g in enumerate(runes):
        a = -math.pi / 2 + (i + offset) * math.tau / count
        for st in place(g, *polar(mid, a), scale, a):
            pen.line(st, width=5.5 if scale >= 38 else 4.5)
        t = a + math.tau / (2 * count)
        if ticks:
            pen.line([polar(r_in, t), polar(top, t)], width=3.5)
        if dots:
            pen.circle(*polar(mid, t), 4, width=5)


def kite(pen, a, r_base, r_side, tip, side_deg, width=5.5, spine=True):
    side = math.radians(side_deg)
    p_in = polar(r_base, a)
    p_l = polar(r_side, a - side)
    p_r = polar(r_side, a + side)
    p_tip = polar(tip, a)
    pen.line([p_in, p_l, p_tip, p_r, p_in], width=width)
    if spine:
        pen.line([p_in, p_tip], width=3)


def star_compass(pen, seed, long_tip, short_tip, signs_r=None, sign_circle=32):
    """8 kite rays like variant 2; signs in small circles at the ray ends when signs_r is given."""
    signs = ray_signs()
    order = list(range(8))
    random.Random(seed).shuffle(order)
    for k in range(8):
        a = -math.pi / 2 + k * math.tau / 8
        tip = long_tip if k % 2 == 0 else short_tip
        kite(pen, a, 40, 110, tip, 20 if k % 2 == 0 else 13)
        if signs_r:
            sc = polar(tip + signs_r, a)
            pen.circle(*sc, sign_circle, width=4.5)
            for st in place(signs[order[k]], *sc, sign_circle * 1.15, a):
                pen.line(st, width=4)
    pen.circle(C, C, 40, width=5)


def crack(pen, rng, a, r0, length, width=4.0, branch=True):
    """Jagged crack from radius r0 inwards: short straight pieces with sharp turns, getting thinner."""
    x, y = polar(r0, a)
    heading = a + math.pi + rng.uniform(-0.5, 0.5)  # roughly towards the centre
    pts = [(x, y)]
    walked = 0.0
    while walked < length:
        step = rng.uniform(12, 26)
        heading += rng.uniform(-0.6, 0.6)
        x += math.cos(heading) * step
        y += math.sin(heading) * step
        pts.append((x, y))
        walked += step
    n = len(pts)
    thirds = [pts[: n // 3 + 1], pts[n // 3 : 2 * n // 3 + 1], pts[2 * n // 3 :]]
    for part, w in zip(thirds, (width, width * 0.7, width * 0.45)):
        if len(part) >= 2:
            pen.line(part, width=w, step=4.0)
    if branch and n > 4:
        bx, by = pts[n // 2]
        ba = math.atan2(by - C, bx - C)
        rb = math.hypot(bx - C, by - C)
        crack(pen, rng, ba + rng.choice((-1, 1)) * 0.04, rb, length * 0.4, width * 0.6, branch=False)


def snake(pen, rng, r_mid, head_a, max_w=34, min_w=6, wave=0.0, waves=9, scales="chevron"):
    """Ouroboros around the circle: body from the tail tip (inside the mouth) round to the head.
    Drawn on its own canvas so the game can turn it slowly (separate image)."""
    gap = math.radians(14)  # head length along the circle
    a0 = head_a + math.radians(0.5)  # the tail goes into the open jaws
    span = math.tau - gap - math.radians(0.5)
    n = 260

    def body(t):  # t 0 tail .. 1 neck
        a = a0 + span * t
        r = r_mid + wave * math.sin(waves * (a - a0))
        w = min_w + (max_w - min_w) * (t ** 0.55)
        return a, r, w

    outer, inner = [], []
    for i in range(n + 1):
        a, r, w = body(i / n)
        outer.append(polar(r + w / 2, a))
        inner.append(polar(r - w / 2, a))
    tail_tip = polar(body(0)[1], a0 - math.radians(3.0))  # tip inside the mouth
    pen.line([tail_tip] + outer, width=5)
    pen.line([tail_tip] + inner, width=5)
    # scales along the body
    count = 70
    for i in range(1, count):
        t = i / count
        a, r, w = body(t)
        if scales == "chevron":
            back = math.radians(1.6) * (w / max_w + 0.4)
            pen.line([polar(r + w * 0.32, a - back), polar(r, a), polar(r - w * 0.32, a - back)], width=3)
        else:  # diamond: crossing lines make a net of diamonds
            a2, r2, w2 = body(min(1.0, t + 1 / count))
            pen.line([polar(r + w * 0.38, a), polar(r2 - w2 * 0.38, a2)], width=2.6)
            pen.line([polar(r - w * 0.38, a), polar(r2 + w2 * 0.38, a2)], width=2.6)
    # head: from the neck forward to the jaws, the jaws open around the tail
    an, rn, wn = body(1.0)
    ha = an + gap * 0.55
    hr = r_mid + wave * math.sin(waves * (ha - a0))
    head_w = max_w * 1.35
    snout = head_a + math.radians(1.5)
    top = [polar(rn + wn / 2, an), polar(hr + head_w / 2, ha), polar(r_mid + max_w * 0.55, snout + math.radians(1.0))]
    bottom = [polar(rn - wn / 2, an), polar(hr - head_w / 2, ha), polar(r_mid - max_w * 0.55, snout + math.radians(1.0))]
    pen.line(top, width=5)
    pen.line(bottom, width=5)
    # jaw tips curl in a little over the tail
    pen.line([top[-1], polar(r_mid + max_w * 0.3, head_a - math.radians(0.5))], width=4)
    pen.line([bottom[-1], polar(r_mid - max_w * 0.3, head_a - math.radians(0.5))], width=4)
    # eye and brow
    eye_a = ha + math.radians(1.2)
    pen.circle(*polar(hr + head_w * 0.18, eye_a), 5, width=4.5)
    pen.line([polar(hr + head_w * 0.36, ha - math.radians(1.2)), polar(hr + head_w * 0.3, eye_a + math.radians(2.2))], width=3)


def draw_players(players, option, seed, out, white=False):
    rng = random.Random(seed)
    cv = Canvas(SIZE)
    snake_cv = None
    if players == 1:
        pen = Pen(cv, rng, width=6.0, wobble=2.0, glow_px=10)
        if option == "A":
            # one ring of runes with ticks, like the outer ring of variant 2; inside empty
            rune_band(pen, seed + 1, 404, 490, 20, 42)
        else:
            # one ring of larger runes, dots instead of ticks, no second rim; inside empty
            rune_band(pen, seed + 1, 412, 488, 16, 48, ticks=False, rim=False, dots=True)
    elif players == 3:
        # stone-cut: bigger wobble and more chips, plus cracks across the rings
        pen = Pen(cv, rng, width=6.0, wobble=3.4, glow_px=10, chip=0.08)
        if option == "A":
            rune_band(pen, seed + 1, 410, 492, 22, 40)
            rune_band(pen, seed + 2, 300, 372, 16, 34, ticks=False, rim=False, dots=True, offset=0.5)
            star_compass(pen, seed + 3, 268, 212)
            pen.circle(C, C, 150, width=3.5)
            for k in range(8):  # thin rays between the kites, each with a dot
                a = -math.pi / 2 + (k + 0.5) * math.tau / 8
                pen.line([polar(64, a), polar(178, a)], width=3)
                pen.circle(*polar(190, a), 6, width=4)
            pen.circle(C, C, 64, width=3.5)
            cracks = [(-0.3, 230), (1.1, 170), (2.2, 260), (3.6, 150), (4.9, 210)]
        else:
            rune_band(pen, seed + 1, 404, 490, 20, 42)
            rune_band(pen, seed + 4, 296, 362, 12, 36, ticks=True, rim=True, curvy=True)
            # 12-ray star: 4 long kites, 4 medium kites, 4 double lines between them
            for k in range(4):
                a = -math.pi / 2 + k * math.tau / 4
                kite(pen, a, 72, 130, 272, 18)
                kite(pen, a + math.tau / 8, 72, 120, 222, 12)
                for d in (-6, 6):
                    b = a + math.tau / 16
                    nx, ny = -math.sin(b) * d, math.cos(b) * d
                    (x0, y0), (x1, y1) = polar(76, b), polar(186, b)
                    pen.line([(x0 + nx, y0 + ny), (x1 + nx, y1 + ny)], width=3)
                b = a - math.tau / 16
                for d in (-6, 6):
                    nx, ny = -math.sin(b) * d, math.cos(b) * d
                    (x0, y0), (x1, y1) = polar(76, b), polar(186, b)
                    pen.line([(x0 + nx, y0 + ny), (x1 + nx, y1 + ny)], width=3)
            # hexagram in the centre
            pen.circle(C, C, 72, width=5)
            for rot in (-math.pi / 2, math.pi / 2):
                pen.line([polar(64, rot + i * math.tau / 3) for i in range(4)], width=4)
            pen.circle(C, C, 22, width=4)
            cracks = [(0.4, 280), (1.9, 200), (3.0, 300), (4.4, 180), (5.5, 240), (2.6, 90)]
        crng = random.Random(seed + 7)
        for a, length in cracks:
            crack(pen, crng, a, 505, length)
    else:
        pen = Pen(cv, rng, width=6.0, wobble=2.0, glow_px=10)
        snake_cv = Canvas(SIZE)
        spen = Pen(snake_cv, random.Random(seed + 5), width=5.0, wobble=1.2, glow_px=10)
        if option == "A":
            rune_band(pen, seed + 1, 360, 440, 18, 38)
            star_compass(pen, seed + 3, 262, 212, signs_r=40, sign_circle=30)
            snake(spen, random.Random(seed + 6), 476, -math.pi / 2, scales="chevron")
        else:
            rune_band(pen, seed + 1, 356, 436, 20, 36, ticks=False, dots=True)
            # 16-point star: 8 long and 8 short kites
            for k in range(16):
                a = -math.pi / 2 + k * math.tau / 16
                if k % 2 == 0:
                    kite(pen, a, 44, 120, 300, 14 if k % 4 == 0 else 10)
                else:
                    kite(pen, a, 44, 100, 200, 9, spine=False)
            pen.circle(C, C, 44, width=5)
            pen.circle(C, C, 120, width=3)
            pen.circle(C, C, 318, width=3)
            snake(spen, random.Random(seed + 6), 474, -math.pi / 2, max_w=30, wave=9, waves=11, scales="diamond")
    if white:
        cv.png_white_layers(out)
        if snake_cv:
            snake_cv.png_white_layers(out + "_snake")
    else:
        cv.png(out + ".png")
        if snake_cv:
            snake_cv.png(out + "_snake.png")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--variant", type=int, choices=(1, 2, 3), help="узор круга на 2 (задача 1.5)")
    ap.add_argument("--players", type=int, choices=(1, 3, 4), help="узор круга на 1, 3 или 4 игрока (задача Л2)")
    ap.add_argument("--option", choices=("A", "B"), default="A", help="вариант узора для --players")
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--out", required=True, help="файл PNG; с --white или --players это начало имени")
    ap.add_argument("--white", action="store_true", help="белые слои _edge и _core, цвет задаёт игра")
    ap.add_argument("--blue", action="store_true", help="цветной PNG в синих цветах игры (для просмотра вариантов)")
    args = ap.parse_args()
    if args.blue:
        EDGE = (40, 95, 255)  # Config.QueueCircle.EdgeColor
        CORE = (205, 225, 255)  # Config.QueueCircle.CoreColor
    if args.players:
        seed = args.seed or (2000 + args.players * 31 + (0 if args.option == "A" else 7))
        draw_players(args.players, args.option, seed, args.out, args.white)
    elif args.variant:
        draw(args.variant, args.seed or (1000 + args.variant * 17), args.out, args.white)
    else:
        ap.error("нужен --variant или --players")
    print("wrote", args.out)
