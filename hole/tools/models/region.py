# Мир "Регион": фермы, деревни, озёра, горы, города. Каждый предмет это маленькая "диорама",
# её видно сверху издалека, поэтому формы крупные, цвета сплошные, мелочи мало.
# Перед смотрит в +z, y вверх, единица = кубик. Длинная сторона по земле потом станет = 1.
import math
from voxel import Model

W = (250, 248, 242)
BLK = (30, 28, 34)
BASE = {
    "white": W, "black": BLK,
    "grass": (120, 205, 85), "grass2": (95, 180, 70), "leaf": (70, 165, 70), "leaf2": (110, 190, 60),
    "trunk": (130, 85, 50), "water": (80, 170, 235), "water2": (120, 200, 245), "sand": (240, 220, 160),
    "road": (110, 110, 125), "stone": (175, 175, 185), "stone2": (140, 140, 155), "red": (215, 65, 55),
    "roof": (190, 75, 60), "wood": (170, 115, 65), "cream": (245, 232, 200), "glass": (150, 205, 240),
    "yellow": (250, 210, 70), "snow": (250, 250, 255), "rock": (150, 135, 120), "rock2": (120, 105, 95),
}
SOLID = dict(jitter=0.0, relief=0.0, coarse=3)


def M(res=1.0, **cols):
    p = dict(BASE)
    p.update(cols)
    return Model(p, None, res=res * 1.5, **SOLID)


# ---------- общие кусочки ----------
def tile(m, hx, hz, col="grass", h=2):
    m.box((-hx, 0, -hz), (hx, h, hz), col)
    return h


def tree(m, x, z, y=0, s=1.0, col="leaf"):
    m.cyl((x, y, z), (x, y + 4 * s, z), 1.2 * s, "trunk")
    m.ell((x, y + 7 * s, z), (4 * s, 4 * s, 4 * s), col)


def pine(m, x, z, y=0, s=1.0, col="leaf"):
    m.cyl((x, y, z), (x, y + 3 * s, z), 1.0 * s, "trunk")
    m.cone((x, y + 2 * s, z), (x, y + 13 * s, z), 4.2 * s, col)


def house(m, x, z, y=0, w=8, d=7, h=6, wall="cream", roof="roof", rot=False):
    if rot:
        w, d = d, w
    m.box((x - w / 2, y, z - d / 2), (x + w / 2, y + h, z + d / 2), wall)
    # крыша-призма ступеньками крупно (3 слоя), не полосками
    for i in range(3):
        if rot:
            m.box((x - w / 2 - 0.6 + i * w / 6, y + h + i * 1.6, z - d / 2 - 0.6),
                  (x + w / 2 + 0.6 - i * w / 6, y + h + (i + 1) * 1.6, z + d / 2 + 0.6), roof)
        else:
            m.box((x - w / 2 - 0.6, y + h + i * 1.6, z - d / 2 - 0.6 + i * d / 6),
                  (x + w / 2 + 0.6, y + h + (i + 1) * 1.6, z + d / 2 + 0.6 - i * d / 6), roof)
    m.box((x - 1, y, z + d / 2 - 0.5), (x + 1, y + 3.4, z + d / 2 + 0.5), "wood", mode="paint")


def block(m, x, z, w, d, h, col, top=None, y=0):
    m.box((x - w / 2, y, z - d / 2), (x + w / 2, y + h, z + d / 2), col)
    if top:
        m.box((x - w / 2, y + h - 0.01, z - d / 2), (x + w / 2, y + h + 1, z + d / 2), top)


def windows(m, x, z, w, d, y0, y1, col="glass", step=4):
    # ряды окон краской по фасаду (+z) и боку (+x): крупные полосы, без мелкой сетки
    y = y0
    while y + 1.6 <= y1:
        m.box((x - w / 2 + 1, y, z + d / 2 - 0.5), (x + w / 2 - 1, y + 1.6, z + d / 2 + 0.5), col, mode="paint")
        m.box((x + w / 2 - 0.5, y, z - d / 2 + 1), (x + w / 2 + 0.5, y + 1.6, z + d / 2 - 1), col, mode="paint")
        y += step


def disk(m, rx, rz, h, col, cx=0.0, cz=0.0):
    # плоский овал с ровными стенками (без ступенек по краю): высокий эллипсоид, срезанный сверху/снизу
    m.ell((cx, h / 2, cz), (rx, 60, rz), col)
    m.box((cx - rx - 2, h, cz - rz - 2), (cx + rx + 2, 80, cz + rz + 2), col, mode="cut")
    m.box((cx - rx - 2, -80, cz - rz - 2), (cx + rx + 2, 0, cz + rz + 2), col, mode="cut")


def top(m, rx, rz, y, col, cx=0.0, cz=0.0):
    # перекрасить верх овала (вода, песок)
    m.ell((cx, y, cz), (rx, 0.9, rz), col, mode="paint")


# ---------- предметы ----------
def rhay():
    # тюки сена: два рулона лёжа и квадратный тюк
    m = M(h=(240, 200, 90), h2=(220, 175, 70))
    m.cyl((-9, 5, -3), (1, 5, -3), 5, "h").cyl((-9.1, 5, -3), (-8.6, 5, -3), 3, "h2", mode="paint")
    m.cyl((2, 4, 6), (10, 4, 6), 4, "h").cyl((9.6, 4, 6), (10.1, 4, 6), 2.4, "h2", mode="paint")
    m.box((3, 0, -9), (11, 5, -2), "h").box((3, 2.2, -2.5), (11, 2.8, -1.8), "h2", mode="paint")
    return m


def cow(m, x, z, a=0.0):
    ca, sa = math.cos(a), math.sin(a)
    R = lambda u, w: (x + u * ca + w * sa, z - u * sa + w * ca)
    bx, bz = R(0, 0)
    m.box((bx - 2.4, 3, bz - 4), (bx + 2.4, 7, bz + 4), "white")
    m.box((bx - 2.5, 4, bz - 2), (bx + 0.5, 7.1, bz + 1), "black", mode="paint")
    hx, hz = R(0, 5)
    m.box((hx - 1.8, 5, hz - 1.6), (hx + 1.8, 8.6, hz + 1.6), "white")
    m.box((hx - 1.8, 5, hz + 1.2), (hx + 1.8, 6.6, hz + 2.2), "pink")
    m.box((hx - 2.6, 8, hz - 0.6), (hx + 2.6, 8.8, hz + 0.2), "horn")
    for u, w in ((-1.6, -3), (1.6, -3), (-1.6, 3), (1.6, 3)):
        lx, lz = R(u, w)
        m.box((lx - 0.8, 0, lz - 0.8), (lx + 0.8, 3.2, lz + 0.8), "white")


def rcow():
    m = M(pink=(250, 170, 175), horn=(235, 225, 200))
    cow(m, -6, -4)
    cow(m, 6, -2)
    cow(m, 0, 8)
    return m


def rcottage():
    m = M()
    tile(m, 16, 14)
    house(m, -3, -1, y=2, w=14, d=11, h=8)
    m.box((10.6, 2, -1), (11.4, 4, 3), "white").cone((11, 2, 1), (11, 3, 1), 0.1, "white")
    for x in range(-14, 16, 4):
        m.box((x, 2, 12.4), (x + 1, 4.4, 13.2), "white")
    m.box((-15, 3.4, 12.6), (15, 4, 13), "white")
    tree(m, 10, -7, y=2, s=1.2)
    m.box((-2, 2, 4.5), (0, 2.2, 13), "sand")
    return m


def rtinycity():
    # твой бывший город: зелёный квадрат, крест дорог, кварталы, стадион, небоскрёб
    m = M(b1=(220, 120, 90), b2=(110, 170, 225), b3=(250, 210, 90), b4=(240, 240, 235))
    tile(m, 18, 18)
    m.box((-18, 2, -1.6), (18, 2.4, 1.6), "road").box((-1.6, 2, -18), (1.6, 2.4, 18), "road")
    block(m, -10, -10, 10, 10, 6, "b1", y=2)
    block(m, -7, -13, 4, 4, 14, "b2", y=2)
    block(m, 10, 10, 10, 10, 4, "b3", y=2)
    block(m, -10, 10, 10, 10, 9, "b4", y=2)
    m.cyl((10, 2, -10), (10, 5, -10), 7, "b4").cyl((10, 2, -10), (10, 5.3, -10), 4.6, "grass2", mode="cut")
    m.cyl((10, 2, -10), (10, 3, -10), 4.6, "grass2")
    windows(m, -7, -13, 4, 4, 5, 15, step=3)
    return m


def rbarn():
    m = M(barn=(200, 60, 50), broof=(110, 60, 50), silo=(205, 210, 220))
    tile(m, 17, 14)
    m.box((-9, 2, -9), (5, 12, 9), "barn")
    for i in range(3):
        m.box((-9.6 + i * 2.2, 12 + i * 2.4, -9.6), (5.6 - i * 2.2, 14.4 + i * 2.4, 9.6), "broof")
    m.box((-5, 2, 8.6), (1, 10, 9.6), "white", mode="paint").box((-4, 3, 8.6), (0, 9, 9.6), "barn", mode="paint")
    m.cyl((11, 2, -4), (11, 24, -4), 4, "silo").ell((11, 24, -4), (4, 3, 4), "broof")
    m.box((-3, 2, 9), (-1, 2.2, 14), "sand")
    return m


def rwindmill():
    m = M(tower=(245, 232, 200), cap=(200, 70, 60), sail=(250, 250, 245), sail2=(170, 115, 65))
    disk(m, 16, 16, 2, "grass")
    m.cyl((0, 2, 0), (0, 26, 0), 7, "tower", r2=5)
    m.cone((0, 25, 0), (0, 34, 0), 6.4, "cap")
    m.box((-1.6, 2, 6.2), (1.6, 7, 7.4), "sail2", mode="paint")
    m.cyl((0, 25, 4), (0, 25, 8.5), 1.6, "sail2")
    # крылья: четыре широкие сплошные доски крестом (не решётка)
    m.box((0, 28, 8), (4.5, 41, 9.6), "sail").box((-4.5, 9, 8), (0, 22, 9.6), "sail")
    m.box((-16, 25, 8), (-3, 29.5, 9.6), "sail").box((3, 20.5, 8), (16, 25, 9.6), "sail")
    m.box((-0.5, 9, 9.6), (0.5, 41, 10.4), "sail2").box((-16, 24.5, 9.6), (16, 25.5, 10.4), "sail2")
    return m


def rpond():
    m = M(pad=(90, 190, 80), reed=(110, 150, 60), duck=(255, 220, 60))
    disk(m, 16, 12, 2, "grass")
    top(m, 12.5, 9, 2, "water")
    for x, z in ((5, 3), (-6, -3), (2, -5)):
        m.cyl((x, 2, z), (x, 2.5, z), 1.6, "pad")
    for x, z in ((-11, 5), (-12, 3), (11, -5)):
        m.cyl((x, 2, z), (x, 6, z), 0.5, "reed").cap((x, 5, z), (x, 7, z), 0.7, "trunk")
    m.ell((-3, 3, 2), (1.6, 1.2, 2), "duck").ell((-3, 4.4, 3.4), (1, 1, 1), "duck")
    return m


def rgrove():
    m = M(orange=(250, 170, 60))
    disk(m, 15, 13, 2, "grass")
    for (x, z, s_, c) in ((-6, -5, 1.1, "leaf"), (5, -6, 1.0, "leaf2"), (0, 4, 1.25, "leaf"),
                          (-8, 6, 0.9, "leaf2"), (8, 5, 0.95, "orange")):
        tree(m, x, z, y=2, s=s_, col=c)
    return m


def rchurch():
    m = M(church=(250, 245, 235), croof=(110, 120, 150), gold=(250, 210, 70))
    tile(m, 12, 17)
    m.box((-6, 2, -12), (6, 14, 6), "church")
    for i in range(3):
        m.box((-6.6 + i * 2, 14 + i * 2, -12.6), (6.6 - i * 2, 16 + i * 2, 6.6), "croof")
    m.box((-4, 2, 6), (4, 24, 13), "church")
    m.cone((0, 24, 9.5), (0, 36, 9.5), 4.6, "croof")
    m.box((-0.3, 36, 9.2), (0.3, 40, 9.8), "gold").box((-1.4, 38, 9.2), (1.4, 38.6, 9.8), "gold")
    m.box((-1.6, 2, 12.5), (1.6, 7.5, 13.5), "wood", mode="paint")
    m.cyl((0, 18, 12.5), (0, 18, 13.5), 2, "gold", mode="paint")
    for z in (-9, -4, 1):
        m.box((5.5, 7, z - 1), (6.5, 11, z + 1), "glass", mode="paint").box((-6.5, 7, z - 1), (-5.5, 11, z + 1), "glass", mode="paint")
    return m


def rfarm():
    # ферма: три поля разного цвета, домик, амбар, загон
    m = M(f1=(235, 205, 95), f2=(150, 215, 85), f3=(200, 150, 95), barn=(200, 60, 50), broof=(110, 60, 50))
    tile(m, 24, 18)
    m.box((-23, 2, -17), (-5, 2.8, -1), "f1").box((-23, 2, 1), (-5, 2.8, 17), "f2").box((-3, 2, -17), (9, 2.8, -1), "f3")
    for x in range(-21, -5, 4):
        m.box((x, 2.8, -15), (x + 1.6, 4, -3), "f2")
    house(m, 16, -8, y=2, w=11, d=9, h=7)
    m.box((3, 2, 4), (15, 11, 15), "barn")
    for i in range(3):
        m.box((2.4 + i * 1.8, 11 + i * 2, 3.4), (15.6 - i * 1.8, 13 + i * 2, 15.6), "broof")
    for x in range(17, 24, 3):
        m.box((x, 2, 16), (x + 0.8, 4.4, 16.8), "wood")
    m.box((17, 3.6, 16.1), (23.6, 4.2, 16.7), "wood")
    return m


def rlighthouse():
    m = M(lred=(220, 60, 55), lamp=(255, 235, 140))
    m.ell((0, 0, 0), (13, 7, 12), "rock")
    m.ell((5, 0, 5), (7, 4, 6), "rock2")
    m.box((-16, -8, -16), (16, 0, 16), "rock", mode="cut")
    m.cyl((0, 4, 0), (0, 34, 0), 5.2, "white", r2=3.6)
    for y in (8, 18, 28):
        m.cyl((0, y, 0), (0, y + 4.4, 0), 6, "lred", mode="paint")
    m.cyl((0, 34, 0), (0, 35, 0), 5.4, "black")
    m.cyl((0, 35, 0), (0, 39, 0), 3.4, "lamp")
    m.cone((0, 39, 0), (0, 44, 0), 4.4, "lred")
    m.box((-1.4, 4, 4.4), (1.4, 8.4, 5.6), "wood", mode="paint")
    return m


def rbridge():
    # каменный мост дугой через речку
    m = M()
    m.box((-22, 0, -14), (22, 2, 14), "grass")
    m.box((-22, 0, -6), (22, 2.2, 6), "water")
    m.box((-22, 1.6, -5), (22, 2.4, 5), "grass", mode="cut")
    m.box((-22, 0, -5), (22, 1.6, 5), "water")
    m.box((-5, 2, -16), (5, 8, 16), "stone")
    m.cyl((-6, 0.5, 0), (6, 0.5, 0), 5.6, "water", mode="cut")
    m.box((-5, 8, -16), (5, 8.6, 16), "stone2")
    for x in (-5, 4):
        m.box((x, 8.6, -16), (x + 1, 10.6, 16), "stone2")
    m.box((-3.4, 2, -24), (3.4, 2.6, -14), "sand").box((-3.4, 2, 14), (3.4, 2.6, 24), "sand")
    return m


def rtrain():
    m = M(loco=(40, 150, 90), loco2=(220, 60, 55), car1=(250, 200, 70), car2=(90, 140, 220))
    m.box((-3, 0, -30), (3, 0.6, 30), "wood")
    m.box((-2.4, 0.6, -30), (-1.6, 1.4, 30), "stone2").box((1.6, 0.6, -30), (2.4, 1.4, 30), "stone2")

    def wheels(z0, z1):
        for z in (z0 + 2, z1 - 2):
            m.cyl((-3.2, 2.2, z), (3.2, 2.2, z), 1.8, "black")

    m.box((-3, 2, 10), (3, 8, 26), "loco").cyl((0, 7, 15), (0, 7, 26), 3, "loco")
    m.box((-3.4, 2, 9), (3.4, 12, 15), "loco2").box((-3.8, 12, 8.4), (3.8, 13, 15.6), "black")
    m.box((-3.5, 8, 10.5), (3.5, 10.5, 14), "glass", mode="paint")
    m.cyl((0, 10, 23), (0, 14, 23), 1.2, "black", r2=1.8)
    m.box((-3, 1, 25.6), (3, 3, 27.6), "loco2")
    wheels(10, 26)
    m.box((-3, 2, -8), (3, 9, 7), "car1").box((-3.5, 5, -6.5), (3.5, 7.5, 5.5), "glass", mode="paint")
    m.box((-3.4, 9, -8.4), (3.4, 10, 7.4), "loco2")
    wheels(-8, 7)
    m.box((-3, 2, -27), (3, 9, -11), "car2").box((-3.5, 5, -25.5), (3.5, 7.5, -12.5), "glass", mode="paint")
    m.box((-3.4, 9, -27.4), (3.4, 10, -10.6), "loco2")
    wheels(-27, -11)
    return m


def rcastle():
    m = M(wall=(200, 195, 185), wall2=(165, 160, 150), flag=(220, 60, 55), troof=(80, 90, 150))
    tile(m, 22, 22)
    m.box((-16, 2, -16), (16, 11, 16), "wall")
    m.box((-13.6, 4, -13.6), (13.6, 12, 13.6), "wall", mode="cut")
    m.box((-14, 2, -14), (14, 2.6, 14), "grass2")
    for i in range(-16, 16, 4):
        for (a, b) in ((i, -16), (i, 15), (-16, i), (15, i)):
            m.box((a, 11, b), (a + 2, 13, b + 1) if b in (-16, 15) else (a + 1, 13, b + 2), "wall2")
    for x in (-16, 16):
        for z in (-16, 16):
            m.cyl((x, 2, z), (x, 18, z), 4.4, "wall2")
            m.cone((x, 18, z), (x, 26, z), 5.2, "troof")
    m.box((-6, 2, -6), (6, 22, 6), "wall2")
    for i in range(3):
        m.box((-6.6 + i * 2.2, 22 + i * 2.4, -6.6 + i * 2.2), (6.6 - i * 2.2, 24.4 + i * 2.4, 6.6 - i * 2.2), "troof")
    m.box((-0.3, 29, -0.3), (0.3, 35, 0.3), "black").box((0.3, 32, -0.3), (4.5, 35, 0.3), "flag")
    m.box((-3, 2, 15.4), (3, 9, 16.6), "wood", mode="paint")
    m.box((-3, 2, 16), (3, 2.6, 22), "wood")
    return m


def rvillage():
    m = M(w2=(250, 220, 170), w3=(235, 240, 245), r2=(110, 120, 160), r3=(200, 130, 60))
    tile(m, 24, 24)
    m.cyl((0, 2, 0), (0, 2.4, 0), 9, "sand")
    m.cyl((0, 2, 0), (0, 5, 0), 2.4, "stone").cyl((0, 2, 0), (0, 5.2, 0), 1.6, "water", mode="paint")
    for (x, z, wall, roof, rot) in ((-13, -13, "cream", "roof", False), (13, -13, "w2", "r2", False),
                                    (-14, 12, "w3", "r3", True), (13, 13, "cream", "r2", True),
                                    (0, -18, "w2", "roof", False)):
        house(m, x, z, y=2, w=10, d=8, h=6, wall=wall, roof=roof, rot=rot)
    m.box((-1.6, 2, 9), (1.6, 2.4, 24), "sand").box((9, 2, -1.6), (24, 2.4, 1.6), "sand")
    for (x, z) in ((-19, 0), (20, -20), (-6, 19), (19, 5)):
        tree(m, x, z, y=2, s=1.0)
    return m


def rlake():
    m = M(boat=(220, 70, 60))
    disk(m, 30, 22, 2, "grass")
    top(m, 24, 16, 2, "sand")
    top(m, 22, 14.5, 2, "water")
    disk(m, 5, 4, 3, "grass", cx=8, cz=4)
    tree(m, 8, 4, y=3, s=1.0)
    m.box((-10, 2, -3), (-4, 3.2, -1), "boat").box((-7.2, 3.2, -2.2), (-6.6, 7, -1.6), "wood")
    m.box((-6.6, 3.8, -2.2), (-4, 6.6, -1.6), "white")
    for (x, z) in ((-24, 12), (22, -14), (-20, -14)):
        pine(m, x, z, y=2, s=0.9)
    return m


def rforest():
    m = M(leaf3=(55, 135, 60))
    disk(m, 26, 22, 2, "grass2")
    pts = [(-16, -10), (-6, -14), (6, -12), (16, -8), (-20, 2), (-9, -2), (3, -1), (14, 3), (21, 6),
           (-14, 11), (-3, 10), (8, 12), (17, 14), (0, 18), (-10, 18)]
    for i, (x, z) in enumerate(pts):
        s_ = 1.0 + (i * 37 % 5) * 0.12
        col = ("leaf", "leaf3", "leaf2")[i % 3]
        if i % 2:
            pine(m, x, z, y=2, s=s_, col=col)
        else:
            tree(m, x, z, y=2, s=s_, col=col)
    return m


def rhill():
    m = M()
    m.ell((0, 0, 0), (24, 14, 20), "grass")
    m.ell((-8, 0, 7), (11, 9, 9), "grass2")
    m.box((-1.6, 0, 4), (1.6, 15, 22), "sand", mode="paint")
    m.box((-40, -40, -40), (40, 0, 40), "grass", mode="cut")
    tree(m, 2, -2, y=13, s=1.3)
    m.ell((12, 7, -8), (3, 3, 3), "rock")
    return m


def turbine(m, x, z, s=1.0, a=0.0):
    # ветряк: башня, гондола, три лопасти ровными досками (вверх, влево, вправо): по осям, без лесенки
    m.cyl((x, 2, z), (x, 26 * s, z), 1.8 * s, "white", r2=1.2 * s)
    m.box((x - 1.8 * s, 24.6 * s, z - 2), (x + 1.8 * s, 28 * s, z + 3 * s), "white")
    m.box((x - 1, 25.4 * s, z + 3 * s), (x + 1, 27.2 * s, z + 4 * s), "red")
    y, zz, L, t = 26.3 * s, z + 3.4 * s, 12 * s, 1.2 * s
    m.box((x - t, y, zz - 0.6), (x + t, y + L, zz + 0.6), "white")
    m.box((x - L, y - t, zz - 0.6), (x, y + t, zz + 0.6), "white")
    m.box((x, y - t, zz - 0.6), (x + L, y + t, zz + 0.6), "white")


def rwindfarm():
    m = M()
    tile(m, 26, 20)
    for i, (x, z) in enumerate(((-14, -8), (12, -10), (0, 9))):
        turbine(m, x, z, s=1.0, a=math.pi / 2 + i * 0.5)
    m.box((-26, 2, -1.2), (26, 2.4, 1.2), "sand")
    return m


def rharbor():
    m = M(ware=(200, 120, 80), ware2=(110, 150, 200), boat=(250, 250, 245), boat2=(220, 60, 55), crane=(250, 200, 60))
    m.box((-26, 0, -20), (26, 2, 2), "stone")
    m.box((-26, 0, 2), (26, 1, 20), "water")
    block(m, -18, -12, 12, 10, 8, "ware", y=2)
    block(m, -4, -12, 12, 10, 8, "ware2", y=2)
    m.box((-20, 10, -12), (-16, 10.6, -7), "white", mode="paint")
    for x in (8, 20):
        m.box((x - 2, 0.5, 2), (x + 2, 2, 14), "wood")
    m.box((-14, 1, 6), (-2, 4, 12), "boat").box((-11, 4, 7), (-5, 7, 11), "boat2").box((-14, 1, 6), (-2, 2, 12), "boat2", mode="paint")
    m.box((11, 1, 6), (17, 3, 16), "boat").box((13.6, 3, 9), (14.4, 11, 9.8), "wood").box((14.4, 4, 9.2), (14.6, 10, 15), "white")
    m.box((18, 2, -8), (20, 22, -6), "crane").box((6, 20, -8), (24, 22, -6), "crane").box((7, 12, -7.4), (7.4, 20, -6.6), "black")
    return m


def rtown():
    m = M(b1=(230, 130, 95), b2=(120, 170, 225), b3=(250, 215, 110), b4=(240, 240, 235), b5=(150, 200, 140))
    tile(m, 26, 26, col="stone")
    m.box((-26, 2, -2), (26, 2.4, 2), "road").box((-2, 2, -26), (2, 2.4, 26), "road")
    spots = [(-14, -14, 14, 10, 12, "b1"), (-17, -6, 8, 6, 20, "b4"), (14, -14, 12, 12, 26, "b2"),
             (-14, 14, 14, 12, 9, "b3"), (14, 14, 12, 12, 16, "b4"), (7, 20, 6, 6, 8, "b5"), (-21, 21, 6, 6, 7, "b5")]
    for (x, z, w, d, h, c) in spots:
        block(m, x, z, w, d, h, c, y=2)
        windows(m, x, z, w, d, 5, h, step=4)
    for (x, z) in ((-6, -22), (22, 6), (-22, 6)):
        tree(m, x, z, y=2, s=0.9)
    return m


def rairport():
    m = M(term=(235, 240, 245), plane=(250, 250, 250), tail=(60, 120, 220), tower=(200, 205, 215))
    tile(m, 30, 20)
    m.box((-30, 2, -4), (30, 2.4, 4), "road")
    for x in range(-26, 28, 8):
        m.box((x, 2.4, -0.4), (x + 4, 2.6, 0.4), "white")
    m.box((-22, 2, -18), (6, 10, -9), "term").box((-22, 7, -9.5), (6, 9, -8.5), "glass", mode="paint")
    m.box((-23, 10, -19), (7, 11, -8), "tail")
    m.cyl((16, 2, -13), (16, 20, -13), 2, "tower").cyl((16, 20, -13), (16, 24, -13), 4, "glass")
    m.cyl((16, 24, -13), (16, 25, -13), 4.6, "tail")
    m.cap((-8, 5, 0), (12, 5, 0), 2.6, "plane")
    m.box((-1, 4, -12), (5, 5, 12), "plane").box((-8, 5, -4), (-5, 5.8, 4), "plane")
    m.box((-9, 5, -0.6), (-5, 11, 0.6), "tail")
    m.box((7, 5.4, -2.7), (12, 6.6, 2.7), "glass", mode="paint")
    return m


def rdam():
    m = M(conc=(200, 200, 205), conc2=(170, 170, 178))
    m.box((-28, 0, -24), (28, 2, 24), "grass")
    m.box((-24, 0, -24), (24, 14, -2), "water")
    m.box((-24, 12, -24), (24, 14, -2), "grass", mode="cut")
    m.box((-28, 2, -24), (-24, 16, 24), "rock").box((24, 2, -24), (28, 16, 24), "rock")
    m.box((-24, 0, -2), (24, 16, 4), "conc")
    m.box((-24, 16, -2), (24, 17, 4), "conc2")
    for x in (-14, -4, 6, 16):
        m.box((x - 2, 3, 3.6), (x + 2, 14, 4.6), "water2", mode="paint")
    m.box((-6, 0, 4), (6, 2.6, 24), "water")
    m.box((-24, 2, 4), (-6, 6, 24), "rock2").box((6, 2, 4), (24, 6, 24), "rock2")
    m.box((-24, 6, 4), (-6, 6.6, 24), "grass").box((6, 6, 4), (24, 6.6, 24), "grass")
    return m


def rmountain():
    m = M()
    disk(m, 26, 22, 2, "grass")
    m.cone((0, 0, 0), (2, 46, -2), 22, "rock")
    m.cone((-14, 0, 8), (-12, 26, 8), 13, "rock2")
    m.cone((13, 0, 10), (12, 22, 9), 11, "rock")
    m.box((-30, 30, -30), (30, 50, 30), "snow", mode="paint")
    m.box((-30, 19, -30), (-2, 30, 30), "snow", mode="paint")
    m.box((-30, 19, -30), (-2, 21, 30), "rock2", mode="paint")
    m.box((-2, 19, -30), (30, 30, 30), "rock", mode="paint")
    m.box((-40, -40, -40), (40, 0, 40), "rock", mode="cut")
    for (x, z) in ((-20, -10), (18, -12), (20, 14), (-4, 19)):
        pine(m, x, z, y=2, s=0.9)
    return m


def rcity():
    m = M(s1=(110, 160, 220), s2=(220, 225, 235), s3=(80, 100, 140), s4=(240, 200, 120), s5=(230, 130, 100))
    tile(m, 28, 28, col="stone")
    m.box((-28, 2, -2), (28, 2.4, 2), "road").box((-2, 2, -28), (2, 2.4, 28), "road")
    spots = [(-12, -12, 12, 12, 52, "s1"), (-20, -22, 8, 8, 24, "s2"), (13, -13, 12, 10, 40, "s3"),
             (22, -22, 6, 6, 18, "s4"), (-13, 13, 12, 12, 30, "s2"), (14, 14, 10, 10, 60, "s2"),
             (22, 22, 6, 6, 14, "s5"), (-22, 22, 6, 6, 20, "s4"), (6, 22, 6, 6, 22, "s5")]
    for (x, z, w, d, h, c) in spots:
        block(m, x, z, w, d, h, c, y=2)
        windows(m, x, z, w, d, 6, h, col="glass", step=5)
    m.box((13.6, 62, 13.6), (14.4, 70, 14.4), "white")
    m.box((-16, 54, -16), (-8, 56, -8), "s3")
    return m


def rvalley():
    m = M()
    m.box((-30, 0, -24), (30, 2, 24), "grass")
    m.ell((-26, 0, 0), (16, 22, 30), "grass2").ell((26, 0, 0), (16, 18, 30), "grass2")
    m.box((-40, -30, -30), (40, 0, 30), "grass", mode="cut")
    m.box((-40, 0, -40), (40, 40, -24), "grass", mode="cut").box((-40, 0, 24), (40, 40, 40), "grass", mode="cut")
    m.ell((-26, 14, 0), (8, 8, 12), "rock", mode="paint")
    m.box((-4, 1.5, -24), (4, 2.4, 24), "water")
    m.box((-4, 1.8, -24), (4, 2.6, 24), "water", mode="paint")
    for (x, z) in ((-8, -14), (9, -6), (-9, 10), (8, 16)):
        tree(m, x, z, y=2, s=0.9)
    for (x, z) in ((-18, -12), (20, 8), (-17, 14)):
        pine(m, x, z, y=11, s=0.9)
    house(m, 9, 4, y=2, w=6, d=5, h=4)
    return m


ALL = {n: globals()[n] for n in ["rhay", "rcow", "rcottage", "rtinycity", "rbarn", "rwindmill", "rpond", "rgrove",
                                  "rchurch", "rfarm", "rlighthouse", "rbridge", "rtrain", "rcastle", "rvillage",
                                  "rlake", "rforest", "rhill", "rwindfarm", "rharbor", "rtown", "rairport", "rdam",
                                  "rmountain", "rcity", "rvalley"]}
KINDS = {n: [n] for n in ALL}
LOD = {}
