"""Иконки карт для выбора уровня в лобби Grimforge (задача Л4): лес, склеп, болото и замок.

Белый рисунок линиями на прозрачном фоне, цвет задаёт игра (ImageColor3).
Тем же пером, что и руны (tools/draw_runes.py): линии чуть неровные, как выбитые.
    python3 tools/draw_icons.py --out assets/icons
Пишет map_forest.png, map_crypt.png, map_swamp.png, lock.png (по 256 x 256).
"""

import argparse
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import draw_runes as dr  # noqa: E402

S = 256


def pen_for(seed):
    cv = dr.Canvas(S)
    return cv, dr.Pen(cv, random.Random(seed), width=9.0, wobble=1.0, glow_px=7)


def tree(pen, cx, base, h, w):
    """Ель из трёх ярусов и ствола."""
    tiers = 3
    for i in range(tiers):
        top = base - h + i * h * 0.26
        bottom = base - h * 0.2 - (tiers - 1 - i) * h * 0.2
        half = w * (0.45 + 0.27 * i) / 2
        pen.line([(cx - half, bottom), (cx, top), (cx + half, bottom), (cx - half, bottom)])
    pen.line([(cx, base - h * 0.2), (cx, base)], width=8)


def forest(out):
    cv, pen = pen_for(11)
    tree(pen, 92, 214, 168, 120)
    tree(pen, 172, 214, 130, 96)
    pen.line([(28, 216), (228, 216)], width=7)
    cv.png(out)


def crypt(out):
    """Склеп: надгробие с черепом (без креста и других религиозных знаков)."""
    cv, pen = pen_for(12)
    # надгробная плита со скруглённым верхом
    pts = [(66, 214), (66, 104)]
    for i in range(1, 16):
        a = math.pi - math.pi * i / 16
        pts.append((128 + 62 * math.cos(a), 104 - 62 * math.sin(a)))
    pts += [(190, 104), (190, 214)]
    pen.line(pts)
    # череп: свод, скулы, челюсть
    skull = []
    for i in range(0, 15):
        a = math.pi * 1.1 - math.pi * 1.2 * i / 14
        skull.append((128 + 34 * math.cos(a), 112 - 34 * math.sin(a)))
    pen.line(skull, width=8)
    pen.line([skull[-1], (150, 140), (142, 152), (114, 152), (106, 140), skull[0]], width=8)
    pen.circle(114, 112, 9, width=8)  # глазницы
    pen.circle(142, 112, 9, width=8)
    pen.line([(128, 124), (122, 134), (134, 134), (128, 124)], width=6)  # нос
    for x in (118, 128, 138):  # зубы
        pen.line([(x, 146), (x, 156)], width=5)
    # трещина на плите и земля
    pen.line([(170, 176), (160, 188), (168, 198), (158, 212)], width=5)
    pen.line([(36, 218), (220, 218)], width=7)
    cv.png(out)


def swamp(out):
    cv, pen = pen_for(13)
    # камыши с головками
    for x, top, lean in ((70, 60, -8), (104, 40, 4), (150, 70, 10), (186, 52, -4)):
        pen.line([(x, 176), (x + lean, top + 30)], width=7)
        # головка камыша: вытянутый початок вдоль стебля
        dx = lean / (176 - top - 30)
        pen.line([(x + lean + dx * 2, top + 32), (x + lean - dx * 26, top + 2)], width=16)
    # вода: волны
    for y, x0, x1 in ((182, 30, 226), (206, 54, 202), (228, 82, 174)):
        pts = []
        for i in range(25):
            t = i / 24
            x = x0 + (x1 - x0) * t
            pts.append((x, y + 5 * math.sin(t * math.pi * 4)))
        pen.line(pts, width=7)
    cv.png(out)


def lock(out):
    cv, pen = pen_for(14)
    pts = []
    for i in range(17):
        a = math.pi + math.pi * i / 16
        pts.append((128 + 44 * math.cos(a), 112 + 50 * math.sin(a)))
    pen.line([(84, 130)] + pts + [(172, 130)], width=11)
    pen.line([(60, 128), (196, 128), (196, 224), (60, 224), (60, 128)], width=10)
    pen.circle(128, 166, 12, width=9)
    pen.line([(128, 176), (128, 200)], width=9)
    cv.png(out)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True, help="папка для PNG")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    dr.EDGE = (255, 255, 255)
    dr.CORE = (255, 255, 255)
    for name, fn in (("map_forest", forest), ("map_crypt", crypt), ("map_swamp", swamp), ("lock", lock)):
        fn(os.path.join(args.out, name + ".png"))
        print("wrote", name)
