"""Узоры карточек Grimforge (задача У4): белые линии на прозрачном фоне, цвет даёт ImageColor3 в игре.

    python3 tools/draw_card.py <папка>
        -> <папка>/card_back.png   рубашка: двойная рамка с уголками, солнце с лучами и полумесяц, звёзды
        -> <папка>/card_frame.png  лицо: та же рамка с уголками, без центра

Размер 600x1000 (карточка 0.6:1, как Config.LevelUi.Card). Рисуется в 2 раза крупнее и уменьшается (мягкие края).
"""

import math
import os
import sys

from PIL import Image, ImageDraw

W, H = 600, 1000
K = 2  # рисуем крупнее
LINE = 4 * K  # основная линия
THIN = 3 * K  # тонкая


def P(x, y):
    return (x * K, y * K)


def star(d, cx, cy, r, points=4, inner=0.28):
    pts = []
    for i in range(points * 2):
        a = math.pi * i / points - math.pi / 2
        rr = r if i % 2 == 0 else r * inner
        pts.append(P(cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    d.polygon(pts, fill=(255, 255, 255, 255))


def frame(d):
    # внешняя и внутренняя рамка
    d.rounded_rectangle([P(18, 18), P(W - 18, H - 18)], radius=18 * K, outline=(255, 255, 255, 255), width=LINE)
    d.rounded_rectangle([P(34, 34), P(W - 34, H - 34)], radius=10 * K, outline=(255, 255, 255, 230), width=THIN)
    # уголки: дуга-завиток и ромбик в каждом углу
    for sx, sy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        cx = 34 if sx == 1 else W - 34
        cy = 34 if sy == 1 else H - 34
        # четверть круга внутрь карточки
        r = 46
        box = [P(cx - r, cy - r), P(cx + r, cy + r)]
        start = {(1, 1): 0, (-1, 1): 90, (-1, -1): 180, (1, -1): 270}[(sx, sy)]
        d.arc(box, start, start + 90, fill=(255, 255, 255, 255), width=THIN)
        r2 = 30
        d.arc([P(cx - r2, cy - r2), P(cx + r2, cy + r2)], start, start + 90, fill=(255, 255, 255, 200), width=THIN)
        star(d, cx + sx * 20, cy + sy * 20, 9)
    # середины сторон: маленькие ромбики-звёзды на внутренней рамке
    for x, y in ((W / 2, 34), (W / 2, H - 34), (34, H / 2), (W - 34, H / 2)):
        star(d, x, y, 11)


def sun(d, cx, cy):
    # лучи: длинные и короткие по очереди
    for i in range(24):
        a = 2 * math.pi * i / 24
        r0 = 92
        r1 = 150 if i % 2 == 0 else 120
        d.line([P(cx + math.cos(a) * r0, cy + math.sin(a) * r0), P(cx + math.cos(a) * r1, cy + math.sin(a) * r1)],
               fill=(255, 255, 255, 255), width=THIN)
    # круги
    for r, w in ((88, LINE), (74, THIN), (165, THIN)):
        d.ellipse([P(cx - r, cy - r), P(cx + r, cy + r)], outline=(255, 255, 255, 255), width=w)
    # полумесяц внутри: большой круг минус сдвинутый
    moon = Image.new("L", (W * K, H * K), 0)
    md = ImageDraw.Draw(moon)
    r = 52
    md.ellipse([P(cx - r, cy - r), P(cx + r, cy + r)], fill=255)
    md.ellipse([P(cx - r + 24, cy - r - 10), P(cx + r + 24, cy + r - 10)], fill=0)
    return moon


def stars_around(d, cx, cy):
    for a_deg, dist, size in ((-60, 230, 14), (-120, 230, 14), (60, 240, 12), (120, 240, 12), (0, 250, 10), (180, 250, 10),
                              (-90, 290, 18), (90, 290, 18), (-30, 300, 8), (-150, 300, 8), (30, 310, 8), (150, 310, 8)):
        a = math.radians(a_deg)
        star(d, cx + math.cos(a) * dist, cy + math.sin(a) * dist, size)
    # редкие точки
    for x, y in ((120, 170), (480, 170), (110, 830), (490, 830), (200, 120), (400, 880), (90, 500), (510, 500)):
        d.ellipse([P(x - 3, y - 3), P(x + 3, y + 3)], fill=(255, 255, 255, 220))


def save(img, path):
    img = img.resize((W, H), Image.LANCZOS)
    img.save(path)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)

    back = Image.new("RGBA", (W * K, H * K), (255, 255, 255, 0))
    d = ImageDraw.Draw(back)
    frame(d)
    cx, cy = W / 2, H / 2
    moon = sun(d, cx, cy)
    back.paste((255, 255, 255, 255), (0, 0), moon)
    stars_around(d, cx, cy)
    # вертикальные линии от солнца к рамке с ромбиками
    for y0, y1 in ((cy - 175, 120), (cy + 175, H - 120)):
        d.line([P(cx, y0), P(cx, y1)], fill=(255, 255, 255, 230), width=THIN)
        star(d, cx, y1, 16)
    save(back, os.path.join(out, "card_back.png"))

    face = Image.new("RGBA", (W * K, H * K), (255, 255, 255, 0))
    frame(ImageDraw.Draw(face))
    save(face, os.path.join(out, "card_frame.png"))


main()
