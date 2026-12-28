# Иконки товаров магазина Hungry Hole: 512x512, всё важное внутри круга (Roblox режет пропуски в круг)
import sys, os, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
S = 1024  # рисуем вдвое крупнее, потом уменьшаем (сглаживание)
FONT = "/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf"
INK = (28, 22, 48)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def background(c1, c2):
    im = Image.new("RGB", (S, S))
    px = im.load()
    for y in range(S):
        for x in range(S):
            d = math.hypot(x - S * 0.5, y - S * 0.38) / (S * 0.75)
            px[x, y] = lerp(c1, c2, min(1, d))
    im = im.convert("RGBA")
    # лучи
    rays = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(rays)
    for i in range(16):
        a0 = i * math.tau / 16
        a1 = a0 + math.tau / 32
        cx, cy = S * 0.5, S * 0.46
        d.polygon([(cx, cy), (cx + math.cos(a0) * S, cy + math.sin(a0) * S), (cx + math.cos(a1) * S, cy + math.sin(a1) * S)], fill=(255, 255, 255, 28))
    return Image.alpha_composite(im, rays)


def outlined(draw, shape, xy, fill, w=22, **kw):
    getattr(draw, shape)(xy, fill=INK, **kw) if w == 0 else None
    if shape == "ellipse":
        x0, y0, x1, y1 = xy
        draw.ellipse((x0 - w, y0 - w, x1 + w, y1 + w), fill=INK)
        draw.ellipse(xy, fill=fill)
    elif shape == "rounded_rectangle":
        x0, y0, x1, y1 = xy
        r = kw.get("radius", 40)
        draw.rounded_rectangle((x0 - w, y0 - w, x1 + w, y1 + w), radius=r + w, fill=INK)
        draw.rounded_rectangle(xy, radius=r, fill=fill)
    elif shape == "polygon":
        draw.line(list(xy) + [xy[0]], fill=INK, width=w * 2, joint="curve")
        for p in xy:
            draw.ellipse((p[0] - w, p[1] - w, p[0] + w, p[1] + w), fill=INK)
        draw.polygon(xy, fill=fill)


def star4(cx, cy, r, k=0.28):
    pts = []
    for i in range(8):
        a = i * math.pi / 4 - math.pi / 2
        rr = r if i % 2 == 0 else r * k
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    return pts


def sparkle(d, cx, cy, r, color=(255, 230, 90)):
    outlined(d, "polygon", star4(cx, cy, r), color, w=max(8, int(r * 0.09)))
    d.polygon(star4(cx - r * 0.08, cy - r * 0.08, r * 0.45), fill=(255, 255, 230))


def hole(d, cx, cy, rx, ry, rim=(80, 200, 255)):
    outlined(d, "ellipse", (cx - rx, cy - ry, cx + rx, cy + ry), rim, w=20)
    d.ellipse((cx - rx * 0.86, cy - ry * 0.80, cx + rx * 0.86, cy + ry * 0.86), fill=(12, 10, 24))
    d.ellipse((cx - rx * 0.86, cy - ry * 0.80, cx + rx * 0.86, cy - ry * 0.1), fill=(40, 34, 70))


def arrow_up(d, cx, cy, h, w, color=(120, 255, 120)):
    pts = [(cx, cy - h / 2), (cx + w / 2, cy - h / 2 + w / 2), (cx + w / 4.5, cy - h / 2 + w / 2),
           (cx + w / 4.5, cy + h / 2), (cx - w / 4.5, cy + h / 2), (cx - w / 4.5, cy - h / 2 + w / 2), (cx - w / 2, cy - h / 2 + w / 2)]
    outlined(d, "polygon", pts, color, w=20)


def text(im, s, cy, size, color=(255, 255, 255), stroke=26, maxw=0.78):
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(FONT, size)
    while d.textlength(s, font=f) > S * maxw:
        size -= 8
        f = ImageFont.truetype(FONT, size)
    w = d.textlength(s, font=f)
    # тень
    d.text(((S - w) / 2 + 10, cy + 14), s, font=f, fill=INK, stroke_width=stroke, stroke_fill=INK, anchor="lm")
    d.text(((S - w) / 2, cy), s, font=f, fill=color, stroke_width=stroke, stroke_fill=INK, anchor="lm")


def finish(im, name):
    # глянцевый блик сверху
    g = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(g).ellipse((S * 0.12, -S * 0.42, S * 0.88, S * 0.30), fill=(255, 255, 255, 34))
    im = Image.alpha_composite(im, g.filter(ImageFilter.GaussianBlur(20)))
    im = im.resize((512, 512), Image.LANCZOS)
    im.save(os.path.join(OUT, name + ".png"))


# 1. x2 Matter
im = background((200, 120, 255), (70, 20, 140)); d = ImageDraw.Draw(im)
sparkle(d, 420, 400, 260); sparkle(d, 690, 300, 120); sparkle(d, 700, 560, 90)
text(im, "x2", 790, 300, (255, 230, 90)); finish(im, "01_x2_matter")

# 2. VIP
im = background((255, 220, 90), (200, 90, 20)); d = ImageDraw.Draw(im)
cols = [(255, 80, 80), (255, 170, 50), (255, 240, 80), (90, 220, 110), (80, 170, 255), (170, 100, 255)]
for i, c in enumerate(cols):  # радужный обод
    r = 330 - i * 22
    d.arc((512 - r, 470 - r * 0.55, 512 + r, 470 + r * 0.55), 0, 360, fill=c, width=24)
d.ellipse((512 - 190, 470 - 100, 512 + 190, 470 + 100), fill=(12, 10, 24))
crown = [(300, 380), (320, 170), (420, 280), (512, 120), (604, 280), (704, 170), (724, 380)]
outlined(d, "polygon", crown, (255, 215, 60))
for x, y in [(320, 170), (512, 120), (704, 170)]:
    outlined(d, "ellipse", (x - 30, y - 30, x + 30, y + 30), (255, 90, 120), w=14)
text(im, "VIP", 800, 260, (255, 245, 200)); finish(im, "02_vip")

# 3. Starter Pack
im = background((120, 230, 160), (20, 120, 90)); d = ImageDraw.Draw(im)
outlined(d, "rounded_rectangle", (270, 420, 754, 720), (255, 90, 120), radius=30)
outlined(d, "rounded_rectangle", (240, 330, 784, 440), (255, 120, 150), radius=30)
d.rectangle((472, 330, 552, 720), fill=(255, 225, 80)); d.line((472, 330, 472, 720), fill=INK, width=12); d.line((552, 330, 552, 720), fill=INK, width=12)
outlined(d, "ellipse", (360, 210, 500, 340), (255, 225, 80), w=18); outlined(d, "ellipse", (524, 210, 664, 340), (255, 225, 80), w=18)
outlined(d, "ellipse", (470, 270, 554, 350), (255, 200, 60), w=14)
sparkle(d, 800, 230, 90); sparkle(d, 220, 260, 70)
text(im, "STARTER", 820, 170, maxw=0.64); finish(im, "03_starter_pack")

# 4. Magnet
im = background((255, 140, 140), (150, 20, 50)); d = ImageDraw.Draw(im)
cx, cy = 512, 460
d.arc((cx - 290, cy - 290, cx + 290, cy + 290), 180, 360, fill=INK, width=230)
d.arc((cx - 270, cy - 270, cx + 270, cy + 270), 180, 360, fill=(235, 50, 60), width=190)
for sx in (-1, 1):
    x0 = cx + sx * 280
    outlined(d, "rounded_rectangle", (min(x0, x0 - sx * 190), cy - 5, max(x0, x0 - sx * 190), cy + 170), (235, 50, 60), radius=8)
    outlined(d, "rounded_rectangle", (min(x0, x0 - sx * 190), cy + 170, max(x0, x0 - sx * 190), cy + 290), (230, 230, 240), radius=8)
for i, (x, y, r) in enumerate([(512, 720, 46), (420, 800, 30), (610, 790, 34)]):
    sparkle(d, x, y, r * 1.6)
finish(im, "04_magnet")


# 5-7. рост
def growth(name, label, c1, c2, rim):
    im = background(c1, c2); d = ImageDraw.Draw(im)
    hole(d, 512, 560, 330, 150, rim)
    arrow_up(d, 512, 380, 400, 300)
    text(im, label, 840, 230, (255, 245, 160)); finish(im, name)


growth("05_x2_growth_15m", "x2 15m", (110, 200, 255), (20, 70, 170), (80, 200, 255))
growth("06_x2_growth_1h", "x2 1h", (255, 170, 90), (170, 60, 20), (255, 200, 60))

im = background((255, 240, 110), (220, 120, 0)); d = ImageDraw.Draw(im)
hole(d, 512, 600, 360, 170, (80, 200, 255))
bolt = [(560, 120), (330, 470), (490, 470), (420, 760), (700, 360), (540, 360), (640, 120)]
outlined(d, "polygon", bolt, (255, 250, 120))
text(im, "GROW!", 850, 220, (255, 255, 255)); finish(im, "07_instant_grow")


# 8-10. пачки Материи
def gem(d, cx, cy, r, c):
    pts = [(cx, cy - r), (cx + r * 0.8, cy - r * 0.25), (cx + r * 0.5, cy + r), (cx - r * 0.5, cy + r), (cx - r * 0.8, cy - r * 0.25)]
    outlined(d, "polygon", pts, c, w=max(10, int(r * 0.09)))
    d.polygon([(cx, cy - r * 0.85), (cx + r * 0.55, cy - r * 0.25), (cx, cy + r * 0.1), (cx - r * 0.55, cy - r * 0.25)], fill=lerp(c, (255, 255, 255), 0.45))


def pack(name, label, gems, c1, c2):
    im = background(c1, c2); d = ImageDraw.Draw(im)
    for (x, y, r) in gems:
        gem(d, x, y, r, (200, 120, 255))
    sparkle(d, 790, 230, 80); sparkle(d, 230, 300, 60)
    text(im, label, 850, 230, (255, 230, 90)); finish(im, name)


pack("08_matter_s", "2K", [(512, 480, 230)], (150, 210, 255), (40, 70, 160))
pack("09_matter_m", "10K", [(380, 530, 170), (650, 530, 170), (512, 370, 190)], (190, 150, 255), (70, 30, 160))
pack("10_matter_l", "40K", [(300, 600, 140), (724, 600, 140), (512, 600, 150), (400, 400, 150), (624, 400, 150), (512, 230, 140)], (255, 200, 120), (170, 60, 140))
