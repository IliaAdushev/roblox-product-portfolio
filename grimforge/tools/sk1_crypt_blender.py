"""Ск1: модели врагов склепа Grimforge (этап 1: Mummy, Ghost, Lich). Делается целиком в Blender, без нейросетей.

Запуск (без окна, не трогает открытую сцену):
    /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/sk1_crypt_blender.py -- \
        --models Mummy,Ghost,Lich --out assets/models/sk1 --preview <папка для картинок>

Что делает для каждой модели:
1. Строит форму руками из плавных труб (loft), шаров и лент: тело, голова, рваная ткань, посох.
   1 единица Blender = 1 студ, лицом к -Y Blender, низ на Z = 0, центр по X и Y около 0.
2. Раскладывает развёртку (Smart UV Project) и запекает цвет в одну текстуру 1024 на 1024:
   цвет частей + шум + бинты + затенение углублений (AO). Цвета берутся из Config.Palette (см. PAL ниже).
3. Один MeshPart на модель (один материал), считает треугольники, пишет GLB и картинки для проверки.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

TEX = 1024
SHARP = math.radians(50)

# Цвета (sRGB 0-255). Первые 4 есть в Config.Palette, остальные добавлены туда же с пометкой Ск1.
PAL = {
    "Bone": (104, 96, 80),
    "DarkEarth": (58, 48, 38),
    "OldWood": (104, 82, 60),
    "Steel": (52, 56, 62),
    "SteelDark": (30, 33, 38),
    "Bandage": (118, 106, 82),
    "BandageDark": (84, 72, 54),
    "Void": (16, 14, 14),
    "GhostCloth": (84, 104, 98),
    "GhostMist": (118, 138, 130),
    "GhostVoid": (12, 18, 18),
    "LichRobe": (46, 40, 54),
    "LichRobeDark": (28, 24, 34),
    "LichOrb": (62, 40, 92),
}


def lin(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


# ---------------------------------------------------------------- набор инструментов


class B:
    """Одна модель: bmesh с цветом по граням (в альфе: 1 = рисовать бинты)."""

    def __init__(self):
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.color.new("Col")

    def mark(self):
        self.bm.faces.ensure_lookup_table()
        return len(self.bm.faces)

    def paint(self, start, color, pat=0.0):
        self.bm.faces.ensure_lookup_table()
        c = PAL[color] if isinstance(color, str) else color
        rgba = (lin(c[0]), lin(c[1]), lin(c[2]), pat)
        for f in self.bm.faces[start:]:
            for lp in f.loops:
                lp[self.col] = rgba


def frame(t):
    t = t.normalized()
    up = Vector((0, 0, 1)) if abs(t.z) < 0.95 else Vector((0, 1, 0))
    s = t.cross(up).normalized()
    n = s.cross(t).normalized()
    return s, n


def catmull(pts, count):
    """Плавная кривая через ключевые точки, count точек."""
    n = len(pts)
    out = []
    for j in range(count):
        u = (n - 1) * j / (count - 1)
        i = min(int(u), n - 2)
        f = u - i
        p0 = pts[max(i - 1, 0)]
        p1, p2 = pts[i], pts[i + 1]
        p3 = pts[min(i + 2, n - 1)]
        out.append(0.5 * ((2 * p1) + (-p0 + p2) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (-p0 + 3 * p1 - 3 * p2 + p3) * f**3))
    return out


def lerp_list(vals, count):
    n = len(vals)
    out = []
    for j in range(count):
        u = (n - 1) * j / (count - 1)
        i = min(int(u), n - 2)
        f = u - i
        out.append(vals[i] * (1 - f) + vals[i + 1] * f)
    return out


def loft(b, pts, ra, rb, color, sides=10, pat=0.0, caps=(0.5, 0.5), jag=None, roll=0.0, bump=0.0, capcolor=None):
    """Труба через точки pts с овальным сечением (ra по ширине, rb по толщине).
    caps: (начало, конец) насколько выпуклая крышка, 0 = плоская, отрицательное = вдавленная, None = без крышки."""
    bm = b.bm
    start = b.mark()
    pts = [Vector(p) for p in pts]
    n = len(pts)
    rings = []
    tans = []
    for i, p in enumerate(pts):
        t = pts[1] - pts[0] if i == 0 else (pts[-1] - pts[-2] if i == n - 1 else pts[i + 1] - pts[i - 1])
        tans.append(t.normalized())
        s, nn = frame(t)
        if roll:
            c, sn = math.cos(roll), math.sin(roll)
            s, nn = s * c + nn * sn, nn * c - s * sn
        k_bump = 1.0 + (bump if i % 2 else 0.0)
        a = max(ra[i], 0.012) * k_bump
        bb = max(rb[i], 0.012) * k_bump
        ring = []
        for k in range(sides):
            th = 2 * math.pi * k / sides
            v = p + s * (a * math.cos(th)) + nn * (bb * math.sin(th))
            if jag is not None and i == 0:
                v = v + Vector((0, 0, jag(k)))
            ring.append(bm.verts.new(v))
        rings.append(ring)
    for i in range(n - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    mid = b.mark()
    for end, cap in ((0, caps[0]), (n - 1, caps[1])):
        if cap is None:
            continue
        sgn = -1.0 if end == 0 else 1.0
        c = pts[end] + tans[end] * sgn * cap * min(ra[end], rb[end])
        if jag is not None and end == 0:
            c = c + Vector((0, 0, sum(jag(k) for k in range(sides)) / sides))
        cv = bm.verts.new(c)
        ring = rings[end]
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((cv, ring[k2], ring[k]))
    b.paint(start, color, pat)
    if capcolor is not None:
        b.paint(mid, capcolor, 0.0)
    return start


def limb(b, keys, count, color, sides=8, pat=0.0, **kw):
    """keys: [((x, y, z), ra, rb)], плавная труба через них."""
    pts = catmull([Vector(k[0]) for k in keys], count)
    ra = lerp_list([k[1] for k in keys], count)
    rb = lerp_list([k[2] for k in keys], count)
    return loft(b, pts, ra, rb, color, sides=sides, pat=pat, **kw)


def blob(b, c, r, color, pat=0.0, u=10, v=7, rot=None):
    bm = b.bm
    start = b.mark()
    m = Matrix.Translation(c)
    if rot is not None:
        m = m @ rot.to_4x4()
    m = m @ Matrix.Diagonal((r[0], r[1], r[2], 1.0))
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1.0, matrix=m)
    b.paint(start, color, pat)
    return start


def ribbon(b, start_p, drop, width, color, sway=0.3, roll=0.0, rings=5, thick=0.03, pat=0.0, dx=0.0):
    """Рваный конец ткани: узкая лента вниз с заострённым концом."""
    p0 = Vector(start_p)
    pts = []
    for i in range(rings):
        f = i / (rings - 1)
        pts.append(p0 + Vector((dx * f + sway * math.sin(f * 2.4) * f, sway * 0.6 * f * f, -drop * f)))
    ra = [width * (1.0 - 0.8 * (i / (rings - 1)) ** 1.4) for i in range(rings)]
    rb = [thick] * rings
    return loft(b, pts, ra, rb, color, sides=4, pat=pat, caps=(0.0, 0.0), roll=roll)


def region_faces(b, start, test):
    bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
    b.bm.normal_update()
    b.bm.faces.ensure_lookup_table()
    return [f for f in b.bm.faces[start:] if test(f.calc_center_median(), f.normal)]


# ---------------------------------------------------------------- Мумия


def build_mummy():
    b = B()
    rnd = random.Random(11)
    BAND, BDK = "Bandage", "BandageDark"

    # ноги: колени вперёд, стопы с носком
    for sx in (-1, 1):
        x = 0.46 * sx
        lean = 0.18 * sx
        limb(
            b,
            [((x, 0.12, 2.75), 0.47, 0.45), ((x + 0.05 * sx, -0.30 - lean, 1.7), 0.38, 0.38), ((x, -0.22 + lean, 0.95), 0.34, 0.34), ((x, 0.12, 0.42), 0.27, 0.27)],
            6, BAND, sides=8, pat=1.0, bump=0.07, caps=(0.2, 0.5),
        )
        blob(b, (x, -0.28, 0.22), (0.34, 0.68, 0.22), BDK, pat=1.0, u=9, v=6)
    # таз и туловище, сутулое
    blob(b, (0, 0.15, 2.75), (0.88, 0.58, 0.52), BAND, pat=1.0, u=12, v=7)
    limb(
        b,
        [((0, 0.22, 2.8), 0.86, 0.56), ((0, 0.12, 3.5), 0.9, 0.6), ((0, -0.22, 4.25), 1.0, 0.64), ((0, -0.72, 4.82), 0.8, 0.54)],
        8, BAND, sides=10, pat=1.0, bump=0.045, caps=(0.2, 0.3),
    )
    # горб на спине
    blob(b, (0, 0.55, 4.45), (0.7, 0.45, 0.5), BDK, pat=1.0, u=8, v=5)
    # голова вперёд и вниз, лицо замотано
    blob(b, (0, -1.22, 5.0), (0.52, 0.58, 0.64), BAND, pat=1.0, u=11, v=7)
    blob(b, (0, -1.3, 4.78), (0.4, 0.44, 0.3), BDK, pat=1.0, u=10, v=5)  # подбородок
    # провалы глаз
    for sx in (-1, 1):
        blob(b, (0.2 * sx, -1.7, 5.14), (0.16, 0.07, 0.1), "Void", u=8, v=5)
    blob(b, (0, -1.73, 4.86), (0.07, 0.06, 0.12), BDK, pat=1.0, u=6, v=4)  # нос под бинтом
    # плечи и руки вперёд
    for sx in (-1, 1):
        blob(b, (1.02 * sx, -0.45, 4.5), (0.44, 0.4, 0.38), BAND, pat=1.0, u=9, v=5)
        limb(
            b,
            [((1.02 * sx, -0.45, 4.48), 0.36, 0.34), ((1.12 * sx, -1.4, 4.05), 0.3, 0.29), ((0.96 * sx, -2.3, 3.9), 0.24, 0.23)],
            6, BAND, sides=7, pat=1.0, bump=0.08, caps=(0.3, 0.4),
        )
        blob(b, (0.94 * sx, -2.68, 3.82), (0.27, 0.4, 0.17), BAND, pat=1.0, u=8, v=5)
        for fx, ln in ((-0.13, 0.55), (0.0, 0.66), (0.13, 0.52)):
            x0 = 0.94 * sx + fx
            limb(
                b,
                [((x0, -3.0, 3.82), 0.075, 0.07), ((x0, -3.0 - ln * 0.6, 3.74), 0.06, 0.055), ((x0, -3.0 - ln, 3.55), 0.04, 0.04)],
                3, BDK, sides=4, pat=1.0, caps=(0.3, 0.6),
            )
    # свисающие концы бинтов
    ends = [
        ((-1.1, -1.55, 3.82), 2.0, 0.3, 0.3, 0.0),
        ((1.18, -1.5, 3.85), 2.4, 0.28, -0.3, 0.2),
        ((-0.96, -2.45, 3.7), 1.4, 0.24, 0.15, 0.0),
        ((0.98, -2.4, 3.68), 1.7, 0.26, -0.2, 0.0),
        ((0.25, 0.72, 4.6), 2.6, 0.34, 0.35, 0.0),
        ((-0.7, 0.45, 3.2), 1.8, 0.3, -0.3, 0.0),
    ]
    for p, drop, w, sway, roll in ends:
        ribbon(b, p, drop, w, BAND if rnd.random() < 0.6 else BDK, sway=sway, roll=roll, pat=1.0, thick=0.045, rings=4)
    return b


# ---------------------------------------------------------------- Призрак


def build_ghost():
    b = B()
    rnd = random.Random(5)
    CL, MIST, VOID = "GhostCloth", "GhostMist", "GhostVoid"
    sides = 18
    teeth = [rnd.uniform(0.0, 0.95) if k % 2 else rnd.uniform(0.0, 0.25) for k in range(sides)]

    # балахон: низ рваный, ног нет
    keys = [
        ((0, 0.0, 0.25), 1.75, 1.45),
        ((0, 0.0, 1.35), 1.5, 1.2),
        ((0, -0.1, 2.5), 1.0, 0.82),
        ((0, -0.25, 3.5), 0.88, 0.72),
        ((0, -0.45, 4.35), 1.08, 0.74),
        ((0, -0.62, 4.85), 0.7, 0.6),
    ]
    limb(b, keys, 12, CL, sides=sides, jag=lambda k: teeth[k], caps=(-0.4, 0.3), capcolor=VOID)
    # капюшон: накидка выше плеч, макушка клонится назад
    h0 = b.mark()
    limb(
        b,
        [((0, -0.62, 4.7), 0.82, 0.76), ((0, -0.78, 5.25), 0.8, 0.84), ((0, -0.8, 5.8), 0.66, 0.76), ((0, -0.68, 6.2), 0.42, 0.52), ((0, -0.4, 6.42), 0.2, 0.3), ((0, 0.05, 6.4), 0.1, 0.18)],
        12, CL, sides=14, caps=(0.2, 1.0),
    )
    # впадина лица: передние грани капюшона вдавливаем и красим в чёрный
    for f in region_faces(b, h0, lambda c, n: c.y < -1.0 and 5.0 < c.z < 5.9 and abs(c.x) < 0.5 and n.y < -0.35):
        for v in f.verts:
            v.co.y += 0.34
            v.co.x *= 0.92
        for lp in f.loops:
            lp[b.col] = (lin(PAL[VOID][0]), lin(PAL[VOID][1]), lin(PAL[VOID][2]), 0.0)
    # едва заметные бледные щели глаз
    for sx in (-1, 1):
        blob(b, (0.2 * sx, -1.28, 5.42), (0.09, 0.05, 0.05), (96, 124, 112), u=6, v=4)
    # рукава вперёд, рваные
    for sx in (-1, 1):
        sl = limb(
            b,
            [((0.95 * sx, -0.5, 4.3), 0.4, 0.4), ((1.15 * sx, -1.45, 3.85), 0.46, 0.46), ((1.05 * sx, -2.35, 3.35), 0.58, 0.58)],
            7, CL, sides=10, caps=(0.3, -0.5), capcolor=VOID,
            jag=None,
        )
        # три когтя из рукава
        for fx, fl in ((-0.14, 0.5), (0.0, 0.62), (0.14, 0.46)):
            x0 = 1.05 * sx + fx
            limb(b, [((x0, -2.5, 3.2), 0.06, 0.055), ((x0, -2.5 - fl * 0.6, 3.05), 0.05, 0.045), ((x0, -2.5 - fl, 2.72), 0.02, 0.02)], 4, MIST, sides=5, caps=(0.2, 0.8))
    # лохмотья по подолу и рукавам
    for k in range(9):
        ang = rnd.uniform(0, 2 * math.pi)
        r = 1.45 if rnd.random() < 0.7 else 1.25
        ribbon(b, (r * math.cos(ang) * 0.92, r * math.sin(ang) * 0.8, 1.6 + rnd.uniform(-0.1, 0.5)), rnd.uniform(0.7, 1.2), rnd.uniform(0.2, 0.3), CL if k % 2 else MIST, sway=rnd.uniform(-0.3, 0.3), roll=ang)
    for sx in (-1, 1):
        for q in range(2):
            ribbon(b, (1.0 * sx + 0.25 * q * sx, -2.2 + 0.3 * q, 3.3), rnd.uniform(0.9, 1.4), 0.17, CL, sway=0.2 * sx, roll=1.0)
    return b


# ---------------------------------------------------------------- Лич


def build_lich():
    b = B()
    rnd = random.Random(23)
    BONE, ROBE, RD = "Bone", "LichRobe", "LichRobeDark"
    sides = 20
    teeth = [rnd.uniform(0.0, 0.2) if k % 2 == 0 else rnd.uniform(0.2, 0.8) for k in range(sides)]

    # длинная мантия до земли, внизу рваная
    limb(
        b,
        [((0, 0.1, 0.2), 1.6, 1.35), ((0, 0.12, 1.3), 1.35, 1.1), ((0, 0.15, 2.6), 1.0, 0.8), ((0, 0.15, 3.6), 0.85, 0.65)],
        10, ROBE, sides=sides, jag=lambda k: teeth[k], caps=(-0.5, 0.2), capcolor=RD,
    )
    # тёмное нутро груди (видно через разрез спереди)
    limb(b, [((0, 0.12, 3.5), 0.62, 0.42), ((0, 0.1, 4.6), 0.55, 0.36), ((0, 0.04, 5.6), 0.5, 0.34), ((0, -0.02, 6.1), 0.4, 0.3)], 7, "Void", sides=14, caps=(0.2, 0.2))
    # верх мантии: плечи и капюшон-воротник, спереди разрез
    up = b.mark()
    limb(
        b,
        [((0, 0.1, 3.5), 0.9, 0.7), ((0, 0.05, 4.5), 0.98, 0.72), ((0, -0.05, 5.5), 1.12, 0.72), ((0, -0.12, 6.0), 0.78, 0.58)],
        8, ROBE, sides=sides, caps=(0.2, 0.2),
    )
    cut = region_faces(b, up, lambda c, n: c.y < -0.28 and 3.9 < c.z < 5.9 and abs(c.x) < 0.62 and n.y < -0.2)
    bmesh.ops.delete(b.bm, geom=cut, context="FACES")
    # рёбра: дуги из-за спины через разрез спереди
    for k in range(6):
        z = 4.05 + k * 0.34
        sc = 1.0 - 0.05 * abs(k - 2)
        for sx in (-1, 1):
            pts = []
            for q in range(7):
                th = math.radians(20 + q * 22)
                pts.append((sx * math.sin(th) * 0.64 * sc, 0.06 + math.cos(th) * 0.58 * sc, z - 0.05 * q))
            limb(b, [(p, 0.075, 0.075) for p in pts], 7, BONE, sides=5, caps=(0.4, 0.6))
    # череп
    limb(b, [((0, 0.0, 6.0), 0.2, 0.2), ((0, -0.2, 6.5), 0.17, 0.17)], 3, BONE, sides=6, caps=(0.3, 0.3))  # шея
    blob(b, (0, -0.55, 7.0), (0.62, 0.7, 0.74), BONE, u=14, v=9)
    blob(b, (0, -0.8, 6.4), (0.4, 0.5, 0.36), BONE, u=10, v=6)  # челюсть
    blob(b, (0, -0.95, 6.66), (0.5, 0.34, 0.17), BONE, u=10, v=5)  # скулы
    for sx in (-1, 1):
        blob(b, (0.26 * sx, -1.15, 7.05), (0.18, 0.14, 0.2), "Void", u=8, v=6)  # глазницы
    blob(b, (0, -1.28, 6.8), (0.09, 0.09, 0.16), "Void", u=6, v=4)  # нос
    for k in range(-3, 4):
        blob(b, (0.1 * k, -1.22, 6.3), (0.06, 0.05, 0.12), (120, 112, 92), u=5, v=4)  # зубы
    # тёмная корона
    limb(b, [((0, -0.5, 7.62), 0.72, 0.72), ((0, -0.5, 7.95), 0.68, 0.68)], 2, "SteelDark", sides=18, caps=(0.0, 0.0))
    for k in range(7):
        th = 2 * math.pi * k / 7
        x, y = 0.7 * math.cos(th), -0.5 + 0.7 * math.sin(th)
        h = 0.62 if k % 2 == 0 else 0.45
        limb(b, [((x, y, 7.9), 0.11, 0.11), ((x, y, 7.9 + h * 0.6), 0.08, 0.08), ((x, y, 7.9 + h), 0.012, 0.012)], 3, "Steel", sides=5, caps=(0.0, 0.5))
    # плечи (рваные наплечья), руки
    for sx in (-1, 1):
        blob(b, (1.05 * sx, 0.0, 5.85), (0.55, 0.46, 0.26), ROBE, u=10, v=6)
        
    # правая рука держит посох, левая вытянута вперёд раскрытой ладонью
    arm_r = [((1.2, 0.0, 5.75), 0.14, 0.14), ((1.55, -0.55, 4.9), 0.11, 0.11), ((1.62, -1.05, 4.3), 0.1, 0.1)]
    arm_l = [((-1.2, 0.0, 5.75), 0.14, 0.14), ((-1.55, -0.8, 5.3), 0.11, 0.11), ((-1.3, -1.7, 5.2), 0.1, 0.1)]
    for keys, hand, sx in ((arm_r, (1.62, -1.15, 4.25), 1), (arm_l, (-1.3, -1.85, 5.2), -1)):
        limb(b, keys, 7, BONE, sides=6, bump=0.12, caps=(0.4, 0.4))
        # рукав, широкий и рваный
        limb(
            b,
            [(keys[0][0], 0.38, 0.38), (keys[1][0], 0.46, 0.46), (Vector(keys[1][0]) * 0.4 + Vector(keys[2][0]) * 0.6, 0.58, 0.58)],
            6, ROBE, sides=12, caps=(0.2, -0.3), capcolor=RD, jag=None,
        )
        blob(b, hand, (0.14, 0.2, 0.08), BONE, u=7, v=5)
        for fi, fx in enumerate((-0.12, -0.04, 0.04, 0.12)):
            ln = 0.5 - abs(fi - 1.5) * 0.06
            x0 = hand[0] + fx
            if sx == 1:
                limb(b, [((x0, hand[1] - 0.1, hand[2] - 0.05), 0.04, 0.04), ((x0, hand[1] - 0.12 - ln * 0.4, hand[2] - ln * 0.4), 0.032, 0.032), ((x0, hand[1] - 0.1 - ln * 0.5, hand[2] - ln * 0.9), 0.02, 0.02)], 3, BONE, sides=5, caps=(0.3, 0.6))
            else:
                limb(b, [((x0, hand[1] - 0.15, hand[2]), 0.04, 0.04), ((x0, hand[1] - 0.15 - ln * 0.7, hand[2] + 0.1), 0.032, 0.032), ((x0, hand[1] - 0.15 - ln, hand[2] + 0.04), 0.02, 0.02)], 3, BONE, sides=5, caps=(0.3, 0.6))
    # посох: тёмное дерево, наверху когти держат тёмный шар
    sx0, sy0 = 1.68, -1.12
    limb(b, [((sx0, sy0, 0.0), 0.15, 0.15), ((sx0, sy0, 2.5), 0.14, 0.14), ((sx0 + 0.05, sy0, 5.0), 0.15, 0.15), ((sx0, sy0, 7.6), 0.16, 0.16), ((sx0, sy0, 8.5), 0.18, 0.18)], 14, "OldWood", sides=8, bump=0.1, caps=(0.2, 0.3))
    for k in range(4):
        th = math.pi / 2 * k + 0.4
        cx, cy = math.cos(th), math.sin(th)
        limb(
            b,
            [((sx0 + cx * 0.1, sy0 + cy * 0.1, 8.4), 0.1, 0.1), ((sx0 + cx * 0.42, sy0 + cy * 0.42, 8.8), 0.07, 0.07), ((sx0 + cx * 0.5, sy0 + cy * 0.5, 9.3), 0.05, 0.05), ((sx0 + cx * 0.28, sy0 + cy * 0.28, 9.65), 0.015, 0.015)],
            6, "OldWood", sides=5, caps=(0.2, 0.6),
        )
    blob(b, (sx0, sy0, 9.1), (0.36, 0.36, 0.36), "LichOrb", u=12, v=8)
    # лохмотья
    for k in range(10):
        ang = rnd.uniform(0, 2 * math.pi)
        r = 1.3
        ribbon(b, (r * math.cos(ang), 0.1 + r * math.sin(ang) * 0.85, 1.2 + rnd.uniform(0, 0.6)), rnd.uniform(1.0, 1.7), rnd.uniform(0.15, 0.25), ROBE if k % 2 else RD, sway=rnd.uniform(-0.3, 0.3), roll=ang)
    for sx in (-1, 1):
        ribbon(b, (1.6 * sx, -0.7, 5.0), 1.5, 0.2, RD, sway=0.3 * sx, roll=1.0)
    return b


BUILDERS = {"Mummy": build_mummy, "Ghost": build_ghost, "Lich": build_lich}
# рисунок поверхности: размер шума, насколько тёмные щели бинтов, насколько темнеет низ
STYLE = {
    "Mummy": dict(noise=5.0, grain=45.0, band=7.0, band_dark=0.7, stain=0.5, gain=3.6, zgrad=(0.0, 1.0, 1.0), ao=0.5),
    "Ghost": dict(noise=2.2, grain=18.0, stain=0.25, gain=4.4, band=0.0, band_dark=0.0, zgrad=(0.2, 3.5, 0.4), ao=0.6),
    "Lich": dict(noise=4.0, grain=40.0, stain=0.3, gain=3.6, band=0.0, band_dark=0.0, zgrad=(0.0, 1.0, 1.0), ao=0.55),
}


# ---------------------------------------------------------------- материал, развёртка, запекание


def finish_mesh(b, name):
    bm = b.bm
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for e in bm.edges:
        e.smooth = (len(e.link_faces) != 2) or e.calc_face_angle(0.0) < SHARP
    for f in bm.faces:
        f.smooth = True
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def nodes_bake_material(obj, st):
    mat = bpy.data.materials.new(obj.name + "_bake")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    N = nt.nodes
    L = nt.links
    vc = N.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    tc = N.new("ShaderNodeTexCoord")

    def noise(scale, detail=6.0, rough=0.55):
        n = N.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        L.new(tc.outputs["Object"], n.inputs["Vector"])
        return n

    def maprange(src, lo, hi, fmin=0.0, fmax=1.0):
        m = N.new("ShaderNodeMapRange")
        m.clamp = True
        m.inputs["From Min"].default_value = fmin
        m.inputs["From Max"].default_value = fmax
        m.inputs["To Min"].default_value = lo
        m.inputs["To Max"].default_value = hi
        L.new(src, m.inputs["Value"])
        return m.outputs["Result"]

    def mix(blend, a, bsock, fac=1.0):
        m = N.new("ShaderNodeMixRGB")
        m.blend_type = blend
        m.inputs["Fac"].default_value = fac
        if hasattr(a, "bl_idname"):
            L.new(a, m.inputs["Color1"])
        if hasattr(bsock, "bl_idname"):
            L.new(bsock, m.inputs["Color2"])
        return m

    n1 = noise(st["noise"])
    n2 = noise(st["grain"], 4.0, 0.6)
    big = maprange(n1.outputs["Fac"], 0.62, 1.25)
    fine = maprange(n2.outputs["Fac"], 0.8, 1.12)
    c = mix("MULTIPLY", vc.outputs["Color"], big)
    c = mix("MULTIPLY", c.outputs["Color"], fine)
    if st.get("stain", 0) > 0:  # грязные пятна и тёмные разводы
        n3 = noise(st["noise"] * 0.7, 5.0, 0.6)
        stain = maprange(n3.outputs["Fac"], 1.0 - st["stain"], 1.0, 0.42, 0.62)
        c = mix("MULTIPLY", c.outputs["Color"], stain)
    # бинты: диагональные полосы с тёмными стыками, только там, где альфа цвета = 1
    if st["band"] > 0:
        w = N.new("ShaderNodeTexWave")
        w.wave_type = "BANDS"
        w.bands_direction = "DIAGONAL"
        w.wave_profile = "SAW"
        w.inputs["Scale"].default_value = st["band"]
        w.inputs["Distortion"].default_value = 1.6
        w.inputs["Detail"].default_value = 1.0
        w.inputs["Detail Scale"].default_value = 2.0
        L.new(tc.outputs["Object"], w.inputs["Vector"])
        band = maprange(w.outputs["Fac"], 1.0 - st["band_dark"], 1.05)
        wm = mix("MIX", None, band, 1.0)
        wm.inputs["Color1"].default_value = (1, 1, 1, 1)
        L.new(vc.outputs["Alpha"], wm.inputs["Fac"])
        c = mix("MULTIPLY", c.outputs["Color"], wm.outputs["Color"])
    # градиент по высоте (призрак темнее и туманнее у подола)
    z0, z1, lowv = st["zgrad"]
    if z1 != 1.0 or lowv != 1.0:
        sep = N.new("ShaderNodeSeparateXYZ")
        L.new(tc.outputs["Object"], sep.inputs["Vector"])
        mr = N.new("ShaderNodeMapRange")
        mr.clamp = True
        mr.inputs["From Min"].default_value = z0
        mr.inputs["From Max"].default_value = z1
        mr.inputs["To Min"].default_value = lowv
        mr.inputs["To Max"].default_value = 1.0
        L.new(sep.outputs["Z"], mr.inputs["Value"])
        c = mix("MULTIPLY", c.outputs["Color"], mr.outputs["Result"])
    gain = mix("MULTIPLY", c.outputs["Color"], None)
    gain.inputs["Color2"].default_value = (st["gain"],) * 3 + (1,)
    c = gain
    # затенение углублений
    ao = N.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.7
    ao.samples = 24
    aom = maprange(ao.outputs["AO"], st["ao"], 1.0)
    c = mix("MULTIPLY", c.outputs["Color"], aom)
    em = N.new("ShaderNodeEmission")
    L.new(c.outputs["Color"], em.inputs["Color"])
    out = N.new("ShaderNodeOutputMaterial")
    L.new(em.outputs["Emission"], out.inputs["Surface"])
    tex = N.new("ShaderNodeTexImage")
    img = bpy.data.images.new(obj.name + "_color", TEX, TEX)
    tex.image = img
    nt.nodes.active = tex
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return img


def unwrap(obj):
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=0.004, area_weight=0.6)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(obj, img):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    sc.render.bake.margin = 8
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.bake(type="EMIT")


def final_material(obj, img, path_png):
    img.filepath_raw = path_png
    img.file_format = "PNG"
    img.save()
    mat = bpy.data.materials.new(obj.name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.92
    obj.data.materials.clear()
    obj.data.materials.append(mat)


def tri_count(obj):
    me = obj.data
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def bbox(obj):
    vs = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return lo, hi


def export_glb(obj, path):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
        export_cameras=False, export_lights=False, export_animations=False, export_image_format="AUTO",
    )


def preview(obj, folder, name):
    """Картинки для проверки: спереди, 3/4 и боевой вид сверху. Workbench с текстурой."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    sc.cycles.use_denoising = False
    sc.render.film_transparent = False
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.03, 0.032, 0.035, 1)
    bg.inputs["Strength"].default_value = 4.0
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 11.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
    sc.collection.objects.link(sun)
    fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
    fill.data.energy = 6.0
    fill.rotation_euler = (math.radians(70), 0, math.radians(140))
    sc.collection.objects.link(fill)
    sc.render.resolution_x = 700
    sc.render.resolution_y = 700
    lo, hi = bbox(obj)
    mid = Vector((0, 0, (lo.z + hi.z) / 2))
    h = hi.z - lo.z
    cam_d = bpy.data.cameras.new("c")
    cam = bpy.data.objects.new("c", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam_d.lens = 50
    cam_d.clip_end = 500
    views = {
        "front": Vector((0.0, -1.0, 0.15)),
        "side34": Vector((-0.7, -0.7, 0.25)),
        "back34": Vector((0.7, 0.8, 0.3)),
        "combat": Vector((0.0, -0.55, 0.85)),
    }
    for vn, d in views.items():
        d = d.normalized()
        dist = h * (1.9 if vn != "combat" else 3.2)
        cam.location = mid + d * dist
        direction = mid - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(folder, f"{name}_{vn}.png")
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    opts = {"--models": "Mummy,Ghost,Lich", "--out": None, "--preview": None}
    for i in range(0, len(argv) - 1, 2):
        opts[argv[i]] = argv[i + 1]
    out = opts["--out"]
    prev = opts["--preview"]
    os.makedirs(out, exist_ok=True)
    if prev:
        os.makedirs(prev, exist_ok=True)
    report = []
    for name in opts["--models"].split(","):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        b = BUILDERS[name]()
        obj = finish_mesh(b, name)
        obj.name = name
        lo, hi = bbox(obj)
        # низ ровно на Z = 0; X и Y остаются как построены (тело у нуля), Root ставится в Studio
        for v in obj.data.vertices:
            v.co.z -= lo.z
        hi.z -= lo.z
        lo.z = 0.0
        unwrap(obj)
        img = nodes_bake_material(obj, STYLE[name])
        bake(obj, img)
        import numpy as np

        full = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
        # правило палитры: ни один канал светлее MaxLight (200, 195, 180); внутренние грани после запекания бывают белыми
        cap = np.array([lin(200), lin(195), lin(180)], dtype=np.float32)
        full[:, :3] = np.minimum(full[:, :3], cap)
        img.pixels = full.ravel().tolist()
        arr = full[:, :3]
        arr = arr[arr.sum(axis=1) > 0.03]
        enc = lambda v: [int(round(255 * (12.92 * x if x <= 0.0031308 else 1.055 * x ** (1 / 2.4) - 0.055))) for x in v]
        print(name, "texture sRGB mean", enc(arr.mean(axis=0)), "max", enc(arr.max(axis=0)), "p99.9", enc(np.percentile(arr, 99.9, axis=0)))
        png = os.path.join(prev or out, f"{name}_color.png")
        final_material(obj, img, png)
        tris = tri_count(obj)
        export_glb(obj, os.path.join(out, f"{name}.glb"))
        if prev:
            preview(obj, prev, name)
        report.append(f"{name}: tris {tris}, size {tuple(round(x, 2) for x in (hi - lo))}, bbox lo {tuple(round(x, 2) for x in lo)}")
    print("SK1 REPORT\n" + "\n".join(report))


if __name__ == "__main__":
    main()
