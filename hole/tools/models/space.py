# Космос: Солнечная система, Галактика, Вселенная. Видно сверху на тёмном полу, поэтому цвета яркие,
# формы крупные: шары планет и звёзд, плоские диски галактик, облака туманностей.
# Шары стоят на полу (низ на y = 0). Сглаживание (smooth.py) делает их круглыми.
import math
from voxel import Model

PAL = {
    "white": (250, 248, 242), "black": (25, 22, 30),
    "rock": (140, 130, 125), "rock2": (105, 98, 95), "crater": (95, 88, 85), "metal": (200, 205, 215),
    "metal2": (150, 155, 170), "panel": (60, 110, 210), "panel2": (40, 80, 170), "gold": (245, 200, 80),
    "ice": (210, 240, 255), "tail": (150, 210, 255), "moon": (200, 200, 205), "moon2": (160, 160, 168),
    "mercury": (175, 155, 140), "mars": (215, 95, 60), "mars2": (180, 70, 45), "venus": (240, 210, 140),
    "venus2": (220, 180, 110), "ocean": (50, 120, 220), "land": (80, 180, 80), "cloud": (250, 252, 255),
    "neptune": (60, 90, 220), "neptune2": (90, 130, 240), "uranus": (150, 225, 235), "ring": (225, 210, 170),
    "ring2": (190, 175, 140), "saturn": (235, 205, 140), "saturn2": (215, 180, 115), "jup1": (230, 200, 160),
    "jup2": (200, 145, 100), "jup3": (245, 230, 205), "spot": (200, 80, 60), "sun": (255, 210, 60),
    "sun2": (255, 160, 40), "flare": (255, 120, 40),
    "red": (240, 80, 60), "red2": (255, 140, 110), "yellow": (255, 225, 90), "blue": (110, 170, 255),
    "blue2": (190, 225, 255), "violet": (150, 100, 230), "violet2": (200, 150, 250), "pink": (250, 120, 190),
    "pink2": (255, 180, 220), "teal": (80, 210, 210), "orange": (255, 150, 50), "orange2": (255, 200, 110),
    "star": (255, 250, 220), "dark": (45, 40, 60),
}


def M(res=1.0, **cols):
    p = dict(PAL)
    p.update(cols)
    return Model(p, None, res=res * 1.5, jitter=0.0, relief=0.0, coarse=3)


def ball(m, r, col, x=0.0, z=0.0, y=None):
    m.ell((x, r if y is None else y, z), (r, r, r), col)


def band(m, r, y0, y1, col, x=0.0, z=0.0, yc=None):
    yc = r if yc is None else yc
    m.box((x - r - 1, yc + y0, z - r - 1), (x + r + 1, yc + y1, z + r + 1), col, mode="paint")


def craters(m, r, pts, col="crater", x=0.0, z=0.0):
    for (a, b, s) in pts:
        cx = x + math.cos(a) * math.cos(b) * r
        cy = r + math.sin(b) * r
        cz = z + math.sin(a) * math.cos(b) * r
        m.ell((cx, cy, cz), (s, s, s), col, mode="paint")


def flat_ring(m, r0, r1, y, col, th=0.8, tilt=0.0, x=0.0, z=0.0):
    # кольцо (диск с дырой); tilt наклоняет по оси x (кольцо Урана)
    n = int(r1 * 5)
    for k in range(n):
        a = k * 2 * math.pi / n
        for rr in (r0 + (r1 - r0) * 0.25, r0 + (r1 - r0) * 0.75):
            px, pz = math.cos(a) * rr, math.sin(a) * rr
            py = y + pz * math.sin(tilt)
            pz *= math.cos(tilt)
            w = (r1 - r0) / 3
            m.ell((x + px, py, z + pz), (w, th, w), col)


def spiral(m, arms, turns, r1, col, col2, y=1.2, th=1.2, w0=2.6):
    for arm in range(arms):
        for t in range(int(turns * 22)):
            a = arm * 2 * math.pi / arms + t * 0.28
            r = 2 + t * r1 / (turns * 22)
            w = w0 + t * 0.06
            m.ell((math.cos(a) * r, y, math.sin(a) * r), (w, th, w), col if t % 7 < 5 else col2)


def stars(m, pts, col="star", s=1.2):
    for (x, y, z) in pts:
        m.ell((x, y, z), (s, s, s), col)


def scatter(n, rx, ry, rz, seed, y0=0.0):
    out = []
    v = seed
    for _ in range(n):
        v = (v * 1103515245 + 12345) % 2147483648
        a = v / 2147483648 * 2 * math.pi
        v = (v * 1103515245 + 12345) % 2147483648
        b = (v / 2147483648 - 0.5) * math.pi
        v = (v * 1103515245 + 12345) % 2147483648
        d = (v / 2147483648) ** 0.5
        out.append((math.cos(a) * math.cos(b) * rx * d, y0 + ry + math.sin(b) * ry * d, math.sin(a) * math.cos(b) * rz * d))
    return out


# ================= Солнечная система =================
def sdebris():
    # космический мусор: гайка, обломок панели, болт, кусок трубы
    m = M()
    m.cyl((-5, 0, -2), (-5, 2, -2), 3, "metal").cyl((-5, 0, -2), (-5, 2.2, -2), 1.4, "metal", mode="cut")
    m.box((0, 0, -4), (7, 1, 2), "panel").box((0.4, 1, -3.6), (6.6, 1.2, 1.6), "panel2", mode="paint")
    m.cyl((-6, 1, 5), (2, 1, 6), 1, "metal2").cyl((2, 1, 6), (3, 1, 6.2), 1.8, "metal2")
    m.box((4, 0, 3), (7, 3, 6), "gold")
    return m


def sasteroid():
    m = M()
    m.ell((0, 5, 0), (8, 5, 6), "rock")
    m.ell((4, 5, 2), (5, 4, 4), "rock2")
    m.ell((-4, 6, -1), (4, 3.4, 4), "rock")
    m.ell((2, 9.5, 0), (2, 1.2, 2), "crater", mode="paint").ell((-5, 8, 3), (1.6, 1.4, 1.6), "crater", mode="paint")
    return m


def ssatellite():
    m = M()
    m.box((-3, 1, -3), (3, 8, 3), "gold")
    m.box((-16, 3.6, -0.6), (-3, 5.4, 0.6), "metal2").box((3, 3.6, -0.6), (16, 5.4, 0.6), "metal2")
    m.box((-16, 0, -4), (-6, 9, -0.6), "panel").box((6, 0, -4), (16, 9, -0.6), "panel")
    m.box((-16, 4, -4.1), (-6, 5, -0.5), "panel2", mode="paint").box((6, 4, -4.1), (16, 5, -0.5), "panel2", mode="paint")
    m.cone((0, 8, 0), (0, 12, 0), 3, "white").cyl((0, 12, 0), (0, 14, 0), 0.4, "metal")
    return m


def scomet():
    m = M()
    ball(m, 5, "ice", x=-10)
    m.cone((-8, 5, 0), (16, 4, 0), 6, "tail")
    m.cone((-8, 5, 0), (16, 6, 3), 3.5, "blue2")
    m.ell((-11, 7, 2), (1.6, 1.6, 1.6), "blue2", mode="paint")
    return m


def sstation():
    m = M()
    flat_ring(m, 11, 14, 3, "metal", th=1.6)
    m.cyl((0, 0, 0), (0, 6, 0), 3.4, "white").box((-11, 2.4, -0.8), (11, 3.6, 0.8), "metal2").box((-0.8, 2.4, -11), (0.8, 3.6, 11), "metal2")
    m.cyl((0, 6, 0), (0, 9, 0), 2, "metal2").box((-1, 9, -7), (1, 10, 7), "panel")
    m.box((-1.2, 9, -7), (1.2, 10.2, 7), "panel2", mode="paint")
    m.box((-1.2, 9.2, -6.6), (1.2, 10, -1), "panel", mode="paint").box((-1.2, 9.2, 1), (1.2, 10, 6.6), "panel", mode="paint")
    return m


def smoonlet():
    m = M(res=1.5)
    ball(m, 7, "moon2")
    craters(m, 7, [(0.6, 0.5, 2), (2.5, 0.2, 1.6), (4.2, 0.9, 1.8)], col="rock2")
    return m


def sbigrock():
    m = M()
    m.ell((0, 8, 0), (13, 8, 10), "rock2")
    m.ell((7, 7, 4), (7, 6, 6), "rock")
    m.ell((-8, 9, -3), (6, 5, 6), "rock")
    craters(m, 8, [(0.4, 0.8, 2.6), (2.0, 0.6, 2), (3.6, 0.4, 2.4), (5.2, 0.9, 1.8)])
    return m


def smoon():
    m = M()
    ball(m, 10, "moon")
    craters(m, 10, [(0.5, 0.6, 3), (2.2, 0.3, 2.2), (3.4, 0.9, 2.6), (4.8, 0.5, 2), (1.2, 1.2, 1.8)], col="moon2")
    return m


def smercury():
    m = M()
    ball(m, 10, "mercury")
    craters(m, 10, [(0.5, 0.6, 2.6), (2.2, 0.3, 2.2), (3.4, 0.9, 2.4), (4.8, 0.5, 2.6)], col="rock2")
    return m


def smars():
    m = M()
    ball(m, 10, "mars")
    band(m, 10, 6, 8, "mars2")
    band(m, 10, -3, -1, "mars2")
    band(m, 10, 8.6, 11, "white")
    return m


def svenus():
    m = M()
    ball(m, 10, "venus")
    for (a, b) in ((-6, -4), (0, 2), (5, 7)):
        band(m, 10, a, b, "venus2")
    return m


def searth():
    m = M()
    ball(m, 10, "ocean")
    for (x, y, z, r) in ((5, 12, 6, 4.5), (-6, 9, 5, 4), (2, 6, -8, 4.2), (-7, 13, -4, 3.4), (8, 7, -3, 3)):
        m.ell((x, y, z), (r, r, r), "land", mode="paint")
    band(m, 10, 8.8, 11, "white")
    band(m, 10, -11, -8.8, "white")
    for (x, y, z) in ((0, 16, 7), (-8, 12, -4)):
        m.ell((x, y, z), (3, 1.4, 2), "cloud", mode="paint")
    return m


def sneptune():
    m = M()
    ball(m, 10, "neptune")
    band(m, 10, 1, 3, "neptune2")
    band(m, 10, -5, -4, "neptune2")
    m.ell((6, 11, 7), (2.4, 1.6, 2), "blue2", mode="paint")
    return m


def suranus():
    m = M()
    ball(m, 9, "uranus", y=11)
    flat_ring(m, 12, 15, 11, "white", th=0.7, tilt=1.25)
    return m


def ssaturn():
    m = M()
    ball(m, 9, "saturn", y=10)
    for (a, b) in ((-4, -2), (2, 3.5), (6, 7.5)):
        band(m, 9, a, b, "saturn2", yc=10)
    flat_ring(m, 12, 18, 10, "ring", th=0.8, tilt=0.35)
    flat_ring(m, 13.4, 15, 10, "ring2", th=0.9, tilt=0.35)
    return m


def sjupiter():
    m = M()
    ball(m, 11, "jup1")
    for i, (a, b) in enumerate(((-8, -6), (-4, -1.6), (1, 3.4), (5.5, 7.5))):
        band(m, 11, a, b, "jup2" if i % 2 == 0 else "jup3")
    m.ell((7, 9, 7), (3, 1.8, 2.4), "spot", mode="paint")
    return m


def ssun():
    m = M()
    ball(m, 11, "sun")
    for (x, y, z, r) in ((6, 15, 6, 3), (-7, 10, 6, 3), (2, 8, -9, 3.4), (-6, 17, -3, 2.6)):
        m.ell((x, y, z), (r, r, r), "sun2", mode="paint")
    for (a, b) in ((0.3, 0.6), (2.0, 0.2), (3.8, 0.8), (5.2, 0.1)):
        cx, cy, cz = math.cos(a) * math.cos(b) * 11.5, 11 + math.sin(b) * 11.5, math.sin(a) * math.cos(b) * 11.5
        m.ell((cx, cy, cz), (2.2, 2.2, 2.2), "flare")
    return m


# ================= Галактика =================
def glow_star(m, r, core, halo):
    ball(m, r, core, y=r + 1)
    m.ell((0, 1.2, 0), (r * 1.8, 1, r * 1.8), halo)


def grock():
    m = M(res=1.5)
    ball(m, 8, "dark")
    craters(m, 8, [(0.5, 0.6, 2.4), (2.6, 0.3, 2), (4.4, 0.8, 2.2)], col="rock2")
    return m


def gdwarf():
    m = M(res=1.8)
    glow_star(m, 7, "red", "red2")
    return m


def gstar():
    m = M(res=1.8)
    glow_star(m, 8, "yellow", "orange2")
    return m


def gbluestar():
    m = M(res=1.8)
    glow_star(m, 8, "blue", "blue2")
    return m


def gpulsar():
    m = M(res=1.5)
    ball(m, 5, "blue2", y=8)
    m.cone((0, 12, 0), (6, 24, 0), 3, "teal").cone((0, 4, 0), (-6, 0, 0), 3, "teal")
    flat_ring(m, 7, 9, 8, "violet2", th=0.6)
    return m


def gsystem():
    m = M(res=1.5)
    ball(m, 5, "yellow", y=6)
    for (r, a, pr, col) in ((10, 0.5, 2, "mars"), (15, 2.4, 2.6, "ocean"), (20, 4.2, 3.4, "saturn")):
        flat_ring(m, r - 0.3, r + 0.3, 1, "metal2", th=0.3)
        ball(m, pr, col, x=math.cos(a) * r, z=math.sin(a) * r, y=pr + 1)
    return m


def gredgiant():
    m = M()
    ball(m, 13, "red")
    for (x, y, z, r) in ((6, 18, 7, 4), (-8, 12, 8, 4), (3, 9, -11, 4.4)):
        m.ell((x, y, z), (r, r, r), "orange", mode="paint")
    return m


def nebula(m, cols):
    blobs = ((-8, 5, -3, 9, 5, 7), (5, 6, 2, 10, 6, 8), (-2, 7, 9, 7, 4, 6), (10, 4, -8, 6, 3.6, 5), (-12, 4, 8, 5, 3, 5))
    for i, (x, y, z, rx, ry, rz) in enumerate(blobs):
        m.ell((x, y, z), (rx, ry, rz), cols[i % len(cols)])
    m.box((-40, -20, -40), (40, 0, 40), cols[0], mode="cut")
    stars(m, [(-6, 11, 0), (6, 12, 3), (0, 9, -6)], s=1.4)


def gnebula():
    m = M()
    nebula(m, ["violet", "blue", "violet2"])
    return m


def gcluster():
    m = M()
    stars(m, scatter(9, 12, 8, 12, 7), s=3.0)
    stars(m, scatter(5, 10, 7, 10, 19), col="blue2", s=2.6)
    return m


def gblackhole():
    m = M()
    flat_ring(m, 8, 17, 6, "orange", th=1.2, tilt=0.25)
    flat_ring(m, 9, 12, 6, "orange2", th=1.4, tilt=0.25)
    ball(m, 7, "black", y=6)
    return m


def gpinknebula():
    m = M()
    nebula(m, ["pink", "violet2", "pink2"])
    return m


def gglobular():
    m = M()
    ball(m, 6, "orange2", y=10)
    stars(m, scatter(16, 12, 9, 12, 3), s=2.6)
    return m


def gsupernova():
    m = M()
    ball(m, 5, "white", y=12)
    for k in range(10):
        a = k * 2 * math.pi / 10
        b = (k % 3 - 1) * 0.6
        d = (math.cos(a) * math.cos(b), math.sin(b), math.sin(a) * math.cos(b))
        m.cone((d[0] * 4, 12 + d[1] * 4, d[2] * 4), (d[0] * 16, 12 + d[1] * 12, d[2] * 16), 3, "orange" if k % 2 else "yellow")
    m.box((-40, -20, -40), (40, 0, 40), "white", mode="cut")
    return m


def garm():
    m = M()
    for t in range(40):
        a = t * 0.08
        r = 6 + t * 0.6
        m.ell((math.cos(a) * r - 12, 1.6, math.sin(a) * r - 6), (3.6, 1.4, 3.6), "violet2" if t % 6 < 4 else "blue2")
    stars(m, [(math.cos(t * 0.24) * (8 + t * 1.8) - 12, 3.4, math.sin(t * 0.24) * (8 + t * 1.8) - 6) for t in range(12)], s=1.4)
    return m


def gcore():
    m = M()
    spiral(m, 2, 1.4, 22, "violet", "blue", w0=3.4)
    m.ell((0, 4, 0), (9, 5, 9), "orange2")
    m.ell((0, 5, 0), (5, 4.6, 5), "yellow")
    return m


# ================= Вселенная =================
def udwarfgal():
    # карликовая галактика: светлое голубое облачко неровной формы, в нём яркие звёздочки
    m = M()
    for (x, z, r) in ((-4, -1, 6), (3, 2, 5.5), (0, -4, 4.5), (6, -3, 3.5)):
        m.ell((x, 1.6, z), (r, 1.6, r * 0.8), "blue2")
    m.box((-20, -10, -20), (20, 0, 20), "blue2", mode="cut")
    stars(m, [(-5, 3, -1), (2, 3.2, 3), (0, 3.4, -4), (6, 3, -3), (-1, 3.6, 0)], col="white", s=1.6)
    return m


def uspiral():
    # спиральная галактика: яркое жёлто-белое ядро и два толстых голубых рукава
    m = M()
    for arm in range(2):
        pts = []
        for t in range(16):
            a = arm * math.pi + t * 0.36
            r = 3 + t * 1.05
            pts.append((math.cos(a) * r, math.sin(a) * r))
        for i, (a, b) in enumerate(zip(pts, pts[1:])):
            w = 2.6 - i * 0.07
            m.cap((a[0], 1.4, a[1]), (b[0], 1.4, b[1]), w, "blue" if i > 4 else "violet2")
    m.ell((0, 1.2, 0), (7, 1.2, 7), "blue2")
    ball(m, 3.6, "yellow", y=2.4)
    m.ell((0, 4.4, 0), (2, 1.6, 2), "white", mode="paint")
    return m


def uelliptical():
    # эллиптическая галактика: светящийся овал, слоями от белого центра к оранжевому краю
    m = M()
    m.ell((0, 1, 0), (16, 1, 11), "orange")
    m.ell((0, 3, 0), (12, 3, 8), "orange2")
    m.ell((0, 5, 0), (7, 4, 5), "yellow")
    m.ell((0, 8, 0), (3, 2, 2.4), "white", mode="paint")
    m.box((-30, -10, -30), (30, 0, 30), "orange", mode="cut")
    return m


def uquasar():
    # квазар: яркая звезда в огненном диске и два голубых луча в разные стороны (лежат на полу, видно сверху)
    m = M(res=1.5)
    m.ell((0, 1.6, 0), (11, 1.4, 11), "orange")
    m.ell((0, 2.4, 0), (7, 1.6, 7), "yellow")
    ball(m, 4, "white", y=4)
    for sgn in (1, -1):
        m.cone((sgn * 4, 3, 0), (sgn * 24, 3, 0), 4.4, "teal")
        m.cone((sgn * 4, 4.6, 0), (sgn * 16, 4.6, 0), 2.2, "blue2", mode="paint")
    return m


def uring():
    m = M()
    flat_ring(m, 11, 16, 2, "blue", th=1.6)
    flat_ring(m, 12.5, 14.5, 2.4, "blue2", th=1.8)
    m.ell((0, 3, 0), (4, 3, 4), "orange2")
    return m


def mini_gal(m, x, z, r, col, col2, kind=0):
    if kind == 0:
        m.ell((x, 2, z), (r, 1.6, r * 0.7), col)
        m.ell((x, 2.6, z), (r * 0.35, 1.6, r * 0.3), col2)
    elif kind == 1:
        m.ell((x, r * 0.5, z), (r, r * 0.5, r * 0.7), col)
    else:
        for k in range(10):
            a = k * 0.6
            rr = 1 + k * r / 10
            m.ell((x + math.cos(a) * rr, 1.6, z + math.sin(a) * rr), (r * 0.3, 1.2, r * 0.3), col if k % 3 else col2)


def ugroup():
    m = M()
    mini_gal(m, -9, -4, 8, "blue", "star", 2)
    mini_gal(m, 9, 3, 6, "orange2", "yellow", 1)
    mini_gal(m, -2, 10, 5, "violet2", "star", 0)
    return m


def ucluster():
    m = M()
    pts = [(-14, -8, 6, 0), (0, -12, 5, 1), (12, -6, 7, 2), (-10, 8, 5, 1), (4, 4, 8, 2), (14, 12, 5, 0), (-2, 16, 4, 1)]
    cols = [("blue", "star"), ("orange2", "yellow"), ("violet2", "star"), ("pink2", "white")]
    for i, (x, z, r, k) in enumerate(pts):
        c = cols[i % 4]
        mini_gal(m, x, z, r, c[0], c[1], k)
    return m


def chain(m, pts, col, col2, w=4):
    for (a, b) in zip(pts, pts[1:]):
        m.cap((a[0], 2, a[1]), (b[0], 2, b[1]), w * 0.45, col)
    for (x, z) in pts:
        m.ell((x, 3, z), (w, 3, w), col2)


def ufilament():
    m = M()
    chain(m, [(-24, -8), (-12, -2), (-2, -6), (10, 2), (22, 8)], "violet", "blue2")
    return m


def usuper():
    m = M()
    for (x, z, s) in ((-12, -8, 0), (10, -10, 1), (2, 10, 2), (-14, 12, 3)):
        c = [("blue", "star"), ("orange2", "yellow"), ("violet2", "white"), ("pink2", "star")][s]
        for k in range(4):
            a = k * 1.7 + s
            mini_gal(m, x + math.cos(a) * 4, z + math.sin(a) * 4, 3.4, c[0], c[1], k % 3)
    return m


def uwall():
    m = M()
    for i in range(12):
        x = -30 + i * 5.4
        z = math.sin(i * 0.7) * 4
        m.ell((x, 4, z), (4, 4 + (i % 3), 4), ("violet", "blue", "violet2")[i % 3])
    m.box((-50, -20, -40), (50, 0, 40), "violet", mode="cut")
    stars(m, [(-20, 9, 0), (-4, 10, 2), (12, 9, -2), (24, 8, 1)], s=1.4)
    return m


def uweb():
    m = M()
    nodes = [(-20, -14), (2, -18), (20, -8), (-14, 4), (6, 2), (22, 14), (-6, 18), (-24, 16)]
    for (a, b) in ((0, 1), (1, 2), (0, 3), (3, 4), (1, 4), (2, 5), (4, 5), (4, 6), (3, 7), (6, 7)):
        m.cap((nodes[a][0], 2, nodes[a][1]), (nodes[b][0], 2, nodes[b][1]), 1.4, "violet")
    for i, (x, z) in enumerate(nodes):
        m.ell((x, 3, z), (3.4, 3, 3.4), "blue2" if i % 2 else "pink2")
    return m


def uvoid():
    m = M()
    n = 14
    for k in range(n):
        a, b = k * 2 * math.pi / n, (k + 1) * 2 * math.pi / n
        r = 22 + (k % 3) * 2
        m.cap((math.cos(a) * r, 2, math.sin(a) * r), (math.cos(b) * r, 2, math.sin(b) * r), 1.6, "violet")
        m.ell((math.cos(a) * r, 3, math.sin(a) * r), (3, 3, 3), "blue2" if k % 2 else "violet2")
    m.ell((0, 1, 0), (6, 1, 6), "dark")
    return m


def ubigbang():
    m = M(res=1.5)
    ball(m, 10, "white", y=12)
    m.ell((0, 12, 0), (6, 6, 6), "yellow", mode="paint")
    flat_ring(m, 13, 16, 12, "orange", th=1, tilt=0.4)
    flat_ring(m, 18, 21, 12, "pink", th=1, tilt=-0.5)
    m.box((-40, -20, -40), (40, 0, 40), "white", mode="cut")
    return m


ALL = {n: globals()[n] for n in [
    "sdebris", "sasteroid", "ssatellite", "scomet", "sstation", "smoonlet", "sbigrock", "smoon", "smercury", "smars",
    "svenus", "searth", "sneptune", "suranus", "ssaturn", "sjupiter", "ssun",
    "grock", "gdwarf", "gstar", "gbluestar", "gpulsar", "gsystem", "gredgiant", "gnebula", "gcluster", "gblackhole",
    "gpinknebula", "gglobular", "gsupernova", "garm", "gcore",
    "udwarfgal", "uspiral", "uelliptical", "uquasar", "uring", "ugroup", "ucluster", "ufilament", "usuper", "uwall",
    "uweb", "uvoid", "ubigbang"]}
KINDS = {n: [n] for n in ALL}
LOD = {}
