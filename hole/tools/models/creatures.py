# Звери для Hungry Hole в воксельном стиле. Каждая функция возвращает voxel.Model.
# Морда смотрит в +z, y вверх. Единица = один кубик.
from voxel import Model

BASE = {
    "white": (250, 248, 242), "black": (25, 22, 30), "pink": (255, 135, 170),
    "eye": (250, 252, 255), "shine": (255, 255, 255), "mouth": (60, 25, 35),
    "lash": (28, 20, 34), "tooth": (255, 252, 245), "tongue": (240, 95, 120), "blush": (255, 150, 170),
}


def pal(**kw):
    p = dict(BASE)
    p.update(kw)
    return p


def eyes(m, x, y, z, w=2.2, h=2.6, iris="iris", pupil=True):
    """Большие мультяшные глаза: белок, цветная радужка, чёрный зрачок, блик. z = передняя поверхность."""
    m.sym(m.ell, (x, y, z), (w, h, 3.0), "eye", mode="paint")
    m.sym(m.ell, (x, y - 0.3, z + 0.6), (w * 0.72, h * 0.75, 3.0), iris, mode="paint")
    if pupil:
        m.sym(m.ell, (x, y - 0.4, z + 0.8), (w * 0.4, h * 0.5, 3.0), "black", mode="paint")
    m.sym(m.box, (x - w * 0.55, y + h * 0.15, z - 3), (x - w * 0.05, y + h * 0.6, z + 3), "shine", mode="paint")


def eye_pixels(W, H, iris="iris", lash=True, look=0, shine=None):
    """Глаз пиксель-артом W x H кубиков: обводка, белок узкой каймой, радужка (снизу светлее),
    зрачок, блик 2x2 (3x3 у крупных) сверху слева и точка снизу справа. look: -1..1 взгляд по x."""
    px = {}
    sh = shine or (3 if W >= 10 else 2 if W >= 5 else 1)
    for i in range(W):
        for j in range(H):
            u = (i + 0.5) / W * 2 - 1
            v = (j + 0.5) / H * 2 - 1
            d = u * u + v * v
            if d > 1:
                continue
            col = "eye"
            iu, iv = u - look * 0.15, v + 0.05
            di = (iu / 0.8) ** 2 + (iv / 0.86) ** 2
            if di <= 1:
                col = "iris2" if iv < -0.35 else iris
                if (iu / 0.38) ** 2 + (iv / 0.44) ** 2 <= 1:
                    col = "black"
            px[(i, j)] = col
    if lash:  # обводка ровно в один кубик
        edge = [k for k in px if any((k[0] + a, k[1] + b) not in px for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
        for k in edge:
            px[k] = "lash"
    # блики по кубикам (одинаково в обоих глазах: свет с одной стороны)
    ci, cj = int(W * (0.5 + look * 0.07)), int(H * 0.52)
    for i in range(sh):
        for j in range(sh):
            k = (ci - sh + i - (1 if W >= 7 else 0), cj + j)
            if k in px:
                px[k] = "shine"
    k = (ci + max(1, W // 5), cj - max(1, H // 4))
    if k in px and W >= 5:
        px[k] = "shine"
    return {(i - W // 2, j - H // 2): c for (i, j), c in px.items()}


def big_eyes(m, x, y, z, w=3.0, h=3.4, iris="iris", look=0.3, lash=True, depth=2.0):
    """Пара больших глаз пиксель-артом. x - центр правого глаза (левый зеркально), w/h - полуразмеры,
    z - передняя поверхность головы."""
    pal = m.palette
    if "iris2" not in pal:
        r, g, b = pal[iris]
        pal["iris2"] = (min(255, int(r * 1.35 + 45)), min(255, int(g * 1.35 + 45)), min(255, int(b * 1.35 + 45)))
    W = max(3, round(2 * w * m.res))
    H = max(3, round(2 * h * m.res))
    m.decal(x, y, z, eye_pixels(W, H, iris, lash, look=-look), depth)
    m.decal(-x, y, z, eye_pixels(W, H, iris, lash, look=look), depth)


def smile(m, x, y, z, w=1.0, color="mouth", depth=1.5, open_=False):
    """Улыбка пиксель-артом шириной 2w (в единицах): уголки вверх; open_ - открытый рот с языком."""
    W = max(3, round(2 * w * m.res))
    px = {}
    for i in range(W):
        px[(i, 0)] = color
    px[(-1, 1)] = color
    px[(W, 1)] = color
    if open_ and W >= 4:
        for i in range(1, W - 1):
            px[(i, -1)] = color
        for i in range(2, W - 2):
            px[(i, -2)] = "tongue"
        px[(1, -2)] = color; px[(W - 2, -2)] = color
        for i in range(2, W - 2):
            px[(i, -3)] = color
    m.decal(x, y, z, {(i - W // 2, j): c for (i, j), c in px.items()}, depth)


# ---------------- кот ----------------
CAT_COATS = {
    "ginger": pal(main=(255, 150, 55), dark=(225, 105, 30), light=(255, 245, 230), iris=(90, 200, 90)),
    "gray": pal(main=(150, 155, 170), dark=(105, 110, 125), light=(240, 240, 245), iris=(240, 200, 60)),
    "tux": pal(main=(45, 42, 52), dark=(30, 28, 36), light=(250, 250, 250), iris=(120, 210, 120)),
    "calico": pal(main=(250, 248, 240), dark=(240, 140, 50), light=(250, 248, 240), iris=(110, 180, 240), patch2=(60, 55, 60)),
}


def cat(coat="ginger"):
    m = Model(dict(CAT_COATS[coat]), res=2.6, relief=0.1)
    # лапы (по диагонали вместе: левая передняя с правой задней)
    for x in (-4.5, 4.5):
        for z in (6, -7):
            m.part(f"leg_{x}_{z}", pivot=(x, 9, z), anim="leg", side=1 if x > 0 else -1, phase=0 if (x > 0) == (z > 0) else 0.5)
            m.cap((x, 1.5, z), (x, 8, z), 2.6, "main")
            m.box((x - 3, 0, z - 3), (x + 3, 2.6, z + 3), "light", mode="paint")
            m.box((x - 1.6, 0, z + 2.4), (x + 1.6, 1.2, z + 3.2), "pink", mode="paint") if z > 0 else None
    m.part("body")
    # тело и белое брюшко/грудка
    m.ell((0, 10, -0.5), (6.8, 5.8, 10), "main")
    m.ell((0, 8, 4), (4.6, 4.6, 6.5), "light", mode="paint")
    # голова (крупная, круглая) и белая мордочка
    m.ell((0, 17.5, 8), (8.6, 7.4, 7.2), "main")
    m.ell((0, 14.8, 13.5), (4.2, 3.0, 3.0), "light", mode="paint")
    # уши: конусы, розовое только внутри уха (краска)
    for s in (-1, 1):
        m.cone((s * 5.2, 22.5, 7.5), (s * 6.6, 29.5, 8), 3.3, "main")
        m.cone((s * 5.2, 22.5, 9.4), (s * 6.4, 27.8, 9.4), 1.7, "pink", mode="paint")
    # глаза, нос, рот
    big_eyes(m, 3.6, 18.4, 14.2, w=2.8, h=3.2)
    m.ell((0, 16.1, 14.8), (1.1, 0.8, 2), "pink", mode="paint")
    m.box((-1.6, 14.4, 12), (1.6, 14.9, 17), "mouth", mode="paint")
    m.box((-0.3, 14.4, 12), (0.3, 15.8, 17), "mouth", mode="paint")
    # усы: тонкие белые/тёмные штрихи в стороны от мордочки
    whisk = "light" if coat in ("tux", "gray") else "dark"
    for s_ in (-1, 1):
        for k in (-1, 0, 1):
            m.cyl((s_ * 3.2, 15.2 + k * 0.7, 13.6), (s_ * 9.5, 15.6 + k * 1.6, 12.6), 0.22, whisk)
    # полоски
    for z in (-6, -2, 2):
        m.box((-8, 13, z - 0.8), (8, 18, z + 0.8), "dark", mode="paint")
    m.box((-1, 23, 4), (1, 27, 12), "dark", mode="paint")
    if coat == "calico":
        m.ell((-4, 13, -4), (4, 4, 4.5), "dark", mode="paint")
        m.ell((5, 20, 7), (4, 4, 4), "patch2", mode="paint")
    # хвост дугой вверх и белый кончик
    pts = [(0, 11, -10), (0, 13, -14), (0, 17, -16), (0, 21, -15.5), (0, 24, -14)]
    m.part("tail", pivot=pts[0], anim="tail")
    for a, b in zip(pts, pts[1:]):
        m.cap(a, b, 1.9, "main")
    m.ell((0, 24.5, -13.8), (2.2, 2.2, 2.2), "light")
    m.part("body")
    return m


# ---------------- собака ----------------
def dog():
    m = Model(res=2.6, relief=0.1, palette=pal(main=(205, 150, 95), dark=(140, 90, 55), light=(250, 235, 210), iris=(110, 70, 40)))
    for x in (-4.5, 4.5):
        for z in (6, -6):
            m.part(f"leg_{x}_{z}", pivot=(x, 9, z), anim="leg", side=1 if x > 0 else -1, phase=0 if (x > 0) == (z > 0) else 0.5)
            m.cap((x, 1.5, z), (x, 8, z), 2.8, "main")
            m.box((x - 3, 0, z - 3), (x + 3, 2.4, z + 3), "light", mode="paint")
    m.part("body")
    m.ell((0, 10.5, 0), (7, 6, 10.5), "main")
    m.ell((0, 8.5, 5), (4.6, 4.5, 6), "light", mode="paint")
    m.ell((0, 18, 8.5), (8, 7.2, 7), "main")
    m.ell((0, 15, 14), (4.6, 3.6, 4.2), "light")  # выступающая морда
    m.ell((0, 16.8, 18), (1.8, 1.4, 1.2), "black")  # нос
    for s in (-1, 1):  # висячие уши
        m.part(f"ear_{s}", pivot=(s * 7.5, 22, 8), anim="ear", side=s)
        m.cap((s * 7.5, 22, 8), (s * 9, 14, 8), 2.6, "dark")
    m.part("body")
    big_eyes(m, 3.3, 19.8, 14.6, w=2.3, h=2.7, iris="iris")
    m.box((-1.8, 13, 16), (1.8, 13.6, 19), "mouth", mode="paint")
    m.ell((0, 12.5, 16.5), (1.2, 1.2, 2), "pink")  # язык
    m.ell((3, 12, -4), (3.5, 3.5, 4), "dark", mode="paint")  # пятно
    pts = [(0, 12, -10), (0, 15, -13), (0, 18, -13)]
    m.part("tail", pivot=pts[0], anim="tail", amp=0.6)
    for a, b in zip(pts, pts[1:]):
        m.cap(a, b, 1.7, "main")
    m.part("body")
    return m


# ---------------- кролик ----------------
def rabbit():
    m = Model(res=2.6, relief=0.1, palette=pal(main=(245, 242, 240), dark=(220, 215, 215), light=(255, 255, 255), iris=(90, 160, 240)))
    for x in (-4, 4):
        m.part(f"leg_{x}_f", pivot=(x, 5, 6.5), anim="hopf", side=1 if x > 0 else -1)
        m.ell((x, 2.5, 6.5), (2.2, 2.5, 2.8), "main")      # передние лапки
        m.part(f"leg_{x}_b", pivot=(x, 5, -2), anim="hopb", side=1 if x > 0 else -1)
        m.ell((x, 2.5, -4), (3, 2.6, 5), "main")           # задние лапы
    m.part("body")
    m.ell((0, 8.5, 0), (6.5, 7, 7.5), "main")
    m.ell((0, 16, 4.5), (6.5, 6, 6), "main")
    for s in (-1, 1):
        m.part(f"ear_{s}", pivot=(s * 2.6, 20, 3.5), anim="ear", side=s)
        m.cap((s * 2.6, 20, 3.5), (s * 3.8, 30, 2.5), 1.9, "main")
        m.cap((s * 2.6, 21, 5.2), (s * 3.7, 29, 4.4), 0.9, "pink", mode="paint")
    m.part("body")
    big_eyes(m, 2.8, 16.8, 9.8, w=1.9, h=2.3)
    m.ell((0, 14.6, 10.4), (1, 0.8, 2), "pink", mode="paint")
    m.box((-0.9, 12.2, 9), (0.9, 13.4, 12), "white", mode="paint")  # зубки
    m.ell((0, 8, -7.5), (2.8, 2.8, 2.5), "light")  # хвостик
    return m


# ---------------- лягушка ----------------
def frog():
    m = Model(res=2.6, relief=0.1, palette=pal(main=(95, 205, 85), dark=(60, 160, 60), light=(215, 240, 150), iris=(245, 200, 60)))
    m.ell((0, 6, 0), (9, 6, 8.5), "main")
    m.ell((0, 4.5, 4), (7, 4, 5), "light", mode="paint")
    for s in (-1, 1):
        m.ell((s * 4.2, 12, 4), (3.3, 3.3, 3.3), "main")  # глаза-бугры сверху
        m.part(f"leg_{s}_b", pivot=(s * 6, 4, 0), anim="hopb", side=s)
        m.ell((s * 8.5, 2, -3), (3, 2.2, 5), "main")       # задние лапы
        m.part(f"leg_{s}_f", pivot=(s * 5, 4, 5), anim="hopf", side=s)
        m.ell((s * 5.5, 1.5, 6.5), (1.8, 1.5, 2.2), "main")  # передние
        m.part("body")
        m.ell((s * 5, 7, -3), (2, 1.5, 2), "dark", mode="paint")
    big_eyes(m, 4.2, 12.3, 7.0, w=2.1, h=2.4)
    m.box((-6, 5.4, 6), (6, 6.1, 11), "mouth", mode="paint")  # широкая улыбка
    m.ell((0, 9.5, -2), (2.4, 1.2, 2.4), "dark", mode="paint")
    return m


# ---------------- курица ----------------
def chicken():
    m = Model(res=2.6, relief=0.1, palette=pal(main=(252, 250, 245), dark=(230, 225, 215), light=(255, 255, 255), iris=(70, 50, 40),
                  red=(235, 55, 55), beak=(255, 175, 40)))
    for x in (-2.5, 2.5):
        m.part(f"leg_{x}", pivot=(x, 6, 0), anim="leg", side=1 if x > 0 else -1, phase=0 if x > 0 else 0.5)
        m.cap((x, 0.5, 0), (x, 6, 0), 0.9, "beak")
        m.box((x - 1.5, 0, -0.5), (x + 1.5, 0.8, 2.5), "beak")
    m.part("body")
    m.ell((0, 10, -1), (6, 6, 7.5), "main")
    m.ell((0, 17, 3), (4.4, 5, 4.4), "main")
    for s in (-1, 1):
        m.part(f"wing_{s}", pivot=(s * 5.4, 13.5, -1.5), anim="wing", side=s, amp=0.25)
        m.ell((s * 6, 10.5, -1.5), (1.4, 3.6, 5), "dark")  # крылья
    m.part("body")
    m.box((-1.5, 20.5, 0.5), (1.5, 24, 5), "red")          # гребешок
    m.ell((0, 22.5, 2), (1.5, 2.2, 3.2), "red")
    m.cone((0, 16.8, 6.5), (0, 16.3, 10.5), 1.8, "beak")    # клюв
    m.ell((0, 14.4, 6.6), (1, 1.6, 1), "red")              # бородка
    big_eyes(m, 2.6, 18.4, 7.0, w=1.6, h=1.9)
    m.part("tail", pivot=(0, 11, -7.5), anim="tailup")
    m.cone((0, 11, -7.5), (0, 16, -10), 3.2, "main")       # хвост
    m.part("body")
    return m


# ---------------- белка ----------------
def squirrel():
    m = Model(res=2.6, relief=0.1, palette=pal(main=(220, 120, 55), dark=(170, 85, 40), light=(255, 230, 195), iris=(80, 45, 25)))
    for x in (-3, 3):
        m.part(f"leg_{x}_f", pivot=(x, 4, 3.5), anim="hopf", side=1 if x > 0 else -1)
        m.ell((x, 2, 3.5), (1.8, 2, 2.6), "main")
        m.part(f"leg_{x}_b", pivot=(x, 5, -1), anim="hopb", side=1 if x > 0 else -1)
        m.ell((x, 2.5, -2), (2.5, 2.5, 4), "main")
    m.part("body")
    m.ell((0, 8, 0.5), (5, 6.5, 5), "main")
    m.ell((0, 7.5, 3.5), (3.2, 4.5, 2.5), "light", mode="paint")
    m.ell((0, 15.5, 2.5), (5.2, 4.8, 5), "main")
    for s in (-1, 1):
        m.cone((s * 3.2, 19, 1.5), (s * 4, 23.5, 1.5), 1.6, "main")
    big_eyes(m, 2.4, 16.3, 7.1, w=1.7, h=2.0)
    m.ell((0, 14.2, 7.6), (0.9, 0.7, 2), "black", mode="paint")
    m.ell((0, 9, 6), (1.8, 1.8, 1.6), "dark")  # орешек в лапках
    # пышный хвост вверх
    m.part("tail", pivot=(0, 6, -5), anim="tail", amp=0.25)
    m.ell((0, 8, -7), (3.8, 4, 4), "main")
    m.ell((0, 14, -9), (4.2, 5.5, 4), "main")
    m.ell((0, 20, -7), (4, 3.6, 3.6), "main")
    m.ell((0, 15, -9), (2.5, 7, 2.5), "dark", mode="paint")
    m.part("body")
    return m


ALL = {
    "cat_ginger": lambda: cat("ginger"),
    "cat_gray": lambda: cat("gray"),
    "cat_tux": lambda: cat("tux"),
    "cat_calico": lambda: cat("calico"),
    "dog": dog,
    "rabbit": rabbit,
    "frog": frog,
    "chicken": chicken,
    "squirrel": squirrel,
}

# вид предмета в игре -> варианты моделей; цвет дальнего упрощения (LOD)
KINDS = {
    "cat": ["cat_ginger", "cat_gray", "cat_tux", "cat_calico"],
    "dog": ["dog"], "rabbit": ["rabbit"], "frog": ["frog"], "chicken": ["chicken"], "squirrel": ["squirrel"],
}
LOD = {
    "cat_ginger": (255, 150, 55), "cat_gray": (150, 155, 170), "cat_tux": (45, 42, 52), "cat_calico": (250, 248, 240),
    "dog": (205, 150, 95), "rabbit": (245, 242, 240), "frog": (95, 205, 85), "chicken": (252, 250, 245), "squirrel": (220, 120, 55),
}
