# Картинки "желудка" для HUD (вместо круга размера). Три слоя 512x512 с прозрачностью:
#   stomach_back.png  - тёмная пустая внутренность
#   stomach_fill.png  - белая заливка с пузырьками (в игре красится ImageColor3 и обрезается по уровню)
#   stomach_front.png - толстый контур, блик и мордочка (внутри прозрачно)
# Запуск: python make_stomach.py <папка>   (нужен Pillow)
import sys, os, math
from PIL import Image, ImageDraw, ImageFilter, ImageChops

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
S = 1024  # рисуем вдвое крупнее, потом уменьшаем
INK = (30, 20, 50, 255)


def body_mask(grow=0):
    """Силуэт желудка: боб с трубкой сверху слева и хвостиком справа снизу."""
    m = Image.new("L", (S, S), 0)
    # основной мешок: наклонённый эллипс
    e = Image.new("L", (S, S), 0)
    ImageDraw.Draw(e).ellipse((150 - grow, 300 - grow, 900 + grow, 900 + grow), fill=255)
    e = e.rotate(18, center=(525, 600), resample=Image.BICUBIC)
    m = ImageChops.lighter(m, e)
    d = ImageDraw.Draw(m)
    # трубка-пищевод сверху слева
    w = 110 + grow * 2
    d.line([(330, 60), (330, 250), (380, 420)], fill=255, width=w, joint="curve")
    d.ellipse((330 - w / 2, 60 - w / 2, 330 + w / 2, 60 + w / 2), fill=255)
    # хвостик справа снизу
    w2 = 100 + grow * 2
    d.line([(760, 760), (880, 830), (900, 900)], fill=255, width=w2, joint="curve")
    d.ellipse((900 - w2 / 2, 900 - w2 / 2, 900 + w2 / 2, 900 + w2 / 2), fill=255)
    return m.filter(ImageFilter.GaussianBlur(3)).point(lambda v: 255 if v > 128 else 0)


def save(im, name):
    im.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, name))


inner = body_mask(0)
outer = body_mask(34)

# задник: тёмная внутренность
back = Image.new("RGBA", (S, S), (0, 0, 0, 0))
back.paste((60, 40, 85, 255), (0, 0), inner)
shade = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(shade).ellipse((250, 380, 860, 880), fill=(40, 25, 60, 255))
back.paste(shade, (0, 0), ImageChops.multiply(inner, shade.split()[3]))
save(back, "stomach_back.png")

# заливка: белая с лёгкими полосами и пузырьками
fill = Image.new("RGBA", (S, S), (0, 0, 0, 0))
f = Image.new("RGBA", (S, S), (255, 255, 255, 255))
fd = ImageDraw.Draw(f)
for y in range(0, S, 4):  # чуть темнее книзу
    k = int(255 - 55 * y / S)
    fd.line([(0, y), (S, y)], fill=(k, k, k, 255), width=4)
for x, y, r in [(400, 720, 20), (560, 800, 14), (680, 660, 17), (300, 600, 11), (760, 560, 10), (820, 740, 13)]:
    fd.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255, 255))
    fd.ellipse((x - r * 0.5, y - r * 0.6, x - r * 0.1, y - r * 0.2), fill=(255, 255, 255, 255))
fill.paste(f, (0, 0), inner)
save(fill, "stomach_fill.png")

# перед: контур, блик, мордочка
front = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ring = ImageChops.subtract(outer, inner)
front.paste(INK, (0, 0), ring)
d = ImageDraw.Draw(front)
# блик слева сверху на стенке
hl = Image.new("L", (S, S), 0)
ImageDraw.Draw(hl).arc((220, 370, 820, 860), 200, 250, fill=255, width=26)
front.paste((255, 255, 255, 200), (0, 0), ImageChops.multiply(hl, inner))
# глаза
for cx in (470, 650):
    d.ellipse((cx - 52, 470 - 62, cx + 52, 470 + 62), fill=(255, 255, 255, 255), outline=INK, width=14)
    d.ellipse((cx - 26, 485 - 34, cx + 26, 485 + 34), fill=INK)
    d.ellipse((cx - 14, 462 - 14, cx + 2, 462 + 2), fill=(255, 255, 255, 255))
# рот: довольная улыбка
d.arc((500, 520, 620, 620), 20, 160, fill=INK, width=16)
# щёчки
for cx in (395, 725):
    d.ellipse((cx - 34, 560 - 20, cx + 34, 560 + 20), fill=(255, 120, 150, 150))
save(front, "stomach_front.png")

# превью: собрано с заливкой на 60%
prev = Image.new("RGBA", (S, S), (90, 170, 255, 255))
prev.alpha_composite(back)
tint = Image.new("RGBA", (S, S), (255, 150, 90, 255))
fl = ImageChops.multiply(fill, tint)
cut = Image.new("L", (S, S), 0)
ImageDraw.Draw(cut).rectangle((0, int(S * 0.45), S, S), fill=255)
fl.putalpha(ImageChops.multiply(fl.split()[3], cut))
prev.alpha_composite(fl)
prev.alpha_composite(front)
save(prev, "_preview.png")
