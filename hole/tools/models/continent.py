# Миры "Континент" и "Планета": куски суши, города, природа и погода, видны сверху очень издалека.
# Поэтому формы ещё крупнее, чем в Регионе, и почти без мелочи: один-два главных признака на предмет.
# Общие кусочки (дерево, ёлка, дом, овал земли) берутся из region.py.
import math
from region import M as _M, tree, pine, house, block, windows, disk, top, tile

EXTRA = {
    "wheat": (240, 205, 90), "wheat2": (220, 180, 70), "dirt": (175, 125, 80), "lava": (255, 110, 40),
    "lava2": (255, 190, 60), "ash": (90, 80, 85), "swamp": (95, 120, 70), "mud": (120, 100, 70),
    "ice": (200, 235, 250), "ice2": (160, 210, 240), "canyon": (210, 120, 80), "canyon2": (180, 95, 65),
    "desert": (240, 200, 130), "desert2": (225, 175, 105), "jungle": (40, 150, 70), "jungle2": (70, 180, 60),
    "ocean": (50, 130, 215), "ocean2": (35, 105, 195), "cloud": (250, 252, 255), "cloud2": (215, 225, 240),
    "storm": (120, 125, 145), "storm2": (90, 95, 115), "bolt": (255, 230, 80), "cactus": (90, 170, 80),
    "b1": (230, 130, 95), "b2": (120, 170, 225), "b3": (250, 215, 110), "b4": (240, 240, 235), "b5": (150, 200, 140),
    "s1": (110, 160, 220), "s2": (220, 225, 235), "s3": (80, 100, 140),
}


def M(res=1.0, **cols):
    c = dict(EXTRA)
    c.update(cols)
    return _M(res=res, **c)


def city_blocks(m, spots, y=2, step=4):
    for (x, z, w, d, h, c) in spots:
        block(m, x, z, w, d, h, c, y=y)
        windows(m, x, z, w, d, y + 3, y + h, step=step)


# ================= Континент =================
def ctown():
    m = M()
    disk(m, 18, 16, 2, "grass")
    for (x, z, wall, roof) in ((-7, -5, "cream", "roof"), (6, -6, "b4", "b2"), (-5, 7, "b3", "roof"), (7, 6, "cream", "b1")):
        house(m, x, z, y=2, w=8, d=7, h=6, wall=wall, roof=roof)
    m.box((-1.4, 2, -16), (1.4, 2.3, 16), "road")
    tree(m, 13, -1, y=2)
    return m


def cfields():
    m = M()
    tile(m, 24, 20, col="grass")
    for i, (x0, x1, col) in enumerate(((-23, -9, "wheat"), (-7, 7, "grass2"), (9, 23, "wheat2"))):
        m.box((x0, 2, -19), (x1, 3, 19), col)
    m.cyl((-16, 3, 0), (-12, 3, 0), 3, "wheat2")
    house(m, 16, -14, y=3, w=8, d=6, h=5, wall="cream", roof="roof")
    return m


def cport():
    m = M(boat=(250, 250, 245))
    m.box((-26, 0, -22), (26, 2, 4), "stone")
    m.box((-26, 0, 4), (26, 1, 22), "ocean")
    city_blocks(m, [(-16, -12, 10, 10, 14, "b1"), (-2, -14, 10, 8, 22, "b2"), (12, -12, 10, 10, 10, "b4")])
    for x in (-14, 4, 18):
        m.box((x - 2, 0.5, 4), (x + 2, 2, 16), "wood")
    m.box((-10, 1, 10), (-2, 4, 16), "boat").box((-8, 4, 11), (-4, 7, 15), "red")
    return m


def cforest():
    m = M(leaf3=(55, 135, 60))
    disk(m, 24, 20, 2, "grass2")
    for i, (x, z) in enumerate([(-14, -9), (-3, -12), (9, -10), (16, 0), (-17, 4), (-6, 1), (5, 3), (13, 11), (-10, 12), (1, 14)]):
        (pine if i % 2 else tree)(m, x, z, y=2, s=1.3, col=("leaf", "leaf3", "leaf2")[i % 3])
    return m


def clake():
    m = M()
    disk(m, 26, 20, 2, "grass")
    top(m, 22, 16, 2, "sand")
    top(m, 20, 14.5, 2, "water")
    for (x, z) in ((-21, 12), (20, -13), (19, 12)):
        pine(m, x, z, y=2, s=1.1)
    return m


def chills():
    m = M()
    for (x, z, r, h, c) in ((-10, -4, 14, 14, "grass"), (9, 3, 13, 18, "grass2"), (-2, 10, 10, 10, "grass")):
        m.ell((x, 0, z), (r, h, r * 0.9), c)
    m.box((-40, -40, -40), (40, 0, 40), "grass", mode="cut")
    tree(m, 9, 3, y=17, s=1.1)
    return m


def ccity():
    m = M()
    tile(m, 22, 22, col="stone")
    m.box((-22, 2, -1.6), (22, 2.4, 1.6), "road").box((-1.6, 2, -22), (1.6, 2.4, 22), "road")
    city_blocks(m, [(-11, -11, 14, 14, 18, "b1"), (11, -11, 14, 14, 30, "b2"), (-11, 11, 14, 14, 12, "b3"), (11, 11, 14, 14, 22, "b4")], step=5)
    return m


def criver():
    m = M()
    disk(m, 26, 22, 2, "grass")
    # дельта: широкая река расходится на три рукава веером к морю
    m.box((-4, 1.6, -22), (4, 2.2, -4), "water")
    for ang in (-0.55, 0, 0.55):
        for t in range(0, 20, 2):
            x, z = math.sin(ang) * t, -4 + math.cos(ang) * t
            m.box((x - 3, 1.6, z - 1.5), (x + 3, 2.2, z + 1.5), "water")
    top(m, 26, 6, 2, "sand", cz=19)
    return m


def cdesert():
    m = M()
    disk(m, 26, 22, 2, "desert")
    for (x, z, r, h) in ((-9, -6, 9, 6), (8, 5, 11, 8), (-4, 12, 7, 5)):
        m.ell((x, 2, z), (r, h, r * 0.6), "desert2")
    for (x, z) in ((12, -10), (-15, 6)):
        m.box((x - 1, 2, z - 1), (x + 1, 11, z + 1), "cactus").box((x - 4, 6, z - 0.8), (x - 1, 7.6, z + 0.8), "cactus")
        m.box((x - 4, 6, z - 0.8), (x - 2.4, 9.4, z + 0.8), "cactus")
    top(m, 4, 3, 2, "water", cx=-16, cz=-12)
    pine(m, -13, -14, y=2, s=0.8, col="cactus")
    return m


def cvolcano():
    m = M()
    disk(m, 26, 22, 2, "ash")
    m.cone((0, 0, 0), (0, 34, 0), 20, "rock2")
    m.box((-40, 26, -40), (40, 60, 40), "rock2", mode="cut")
    m.cyl((0, 22, 0), (0, 27, 0), 5, "lava", mode="cut")
    m.cyl((0, 22, 0), (0, 24, 0), 5, "lava")
    m.box((-1.8, 2, 3), (1.8, 25, 9), "lava", mode="paint")
    m.box((-40, -40, -40), (40, 0, 40), "rock2", mode="cut")
    m.ell((3, 32, -2), (5, 4, 5), "storm").ell((-2, 37, 1), (4, 3, 4), "storm2")
    return m


def cmetro():
    m = M()
    tile(m, 26, 26, col="stone")
    m.box((-26, 2, -1.6), (26, 2.4, 1.6), "road").box((-1.6, 2, -26), (1.6, 2.4, 26), "road")
    city_blocks(m, [(-13, -13, 12, 12, 44, "s1"), (13, -13, 12, 12, 30, "s2"), (-13, 13, 12, 12, 24, "b4"),
                    (13, 13, 12, 12, 56, "s3"), (-22, 0, 6, 10, 16, "b1"), (22, 0, 6, 10, 12, "b3")], step=5)
    return m


def cswamp():
    m = M()
    disk(m, 26, 22, 2, "swamp")
    for (x, z, rx, rz) in ((-10, -6, 8, 5), (8, 4, 9, 6), (-2, 12, 6, 4)):
        top(m, rx, rz, 2, "mud", cx=x, cz=z)
    for (x, z) in ((-16, 6), (14, -10), (2, -12), (18, 12)):
        m.cyl((x, 2, z), (x, 9, z), 1.2, "trunk")
        m.ell((x, 11, z), (5, 2.4, 5), "swamp")
    for (x, z) in ((-6, -2), (5, 9)):
        m.cyl((x, 2, z), (x, 2.6, z), 2, "leaf2")
    return m


def cjungle():
    m = M()
    disk(m, 26, 22, 2, "jungle")
    for i, (x, z) in enumerate([(-15, -9), (-4, -13), (8, -10), (17, -2), (-17, 5), (-6, 1), (6, 4), (15, 11), (-9, 13), (2, 15)]):
        s = 1.2 + (i % 3) * 0.2
        m.cyl((x, 2, z), (x, 2 + 9 * s, z), 1.1 * s, "trunk")
        m.ell((x, 2 + 10 * s, z), (5 * s, 3 * s, 5 * s), "jungle2" if i % 2 else "jungle")
    m.box((-26, 1.6, -2), (26, 2.4, 2), "water")
    return m


def cglacier():
    m = M()
    disk(m, 26, 22, 2, "ocean")
    m.ell((-4, 0, -4), (20, 14, 14), "ice")
    m.ell((10, 0, 6), (12, 10, 9), "ice2")
    m.box((-40, -40, -40), (40, 0, 40), "ice", mode="cut")
    m.box((-40, 0, 8), (40, 40, 9.5), "ice2", mode="paint")
    m.cone((-6, 10, -6), (-6, 22, -6), 6, "snow")
    return m


def ccanyon():
    m = M()
    m.box((-28, 0, -22), (28, 16, 22), "canyon")
    # извилистое ущелье с речкой на дне
    for t in range(-24, 25, 2):
        x = math.sin(t / 7) * 7
        m.box((x - 5, 2, t - 1.2), (x + 5, 17, t + 1.2), "canyon", mode="cut")
        m.box((x - 2, 2, t - 1.2), (x + 2, 2.6, t + 1.2), "water")
    for y in (5, 10):
        m.box((-28, y, -22), (28, y + 1.6, 22), "canyon2", mode="paint")
    m.box((-28, 15, -22), (28, 16, 22), "desert", mode="paint")
    return m


def cmountains():
    m = M()
    disk(m, 30, 24, 2, "grass")
    for (x, z, r, h, c) in ((-16, -4, 13, 34, "rock"), (0, 2, 15, 44, "rock2"), (16, -2, 12, 32, "rock"), (6, 14, 9, 22, "rock2")):
        m.cone((x, 0, z), (x, h, z), r, c)
    m.box((-40, 26, -40), (40, 60, 40), "snow", mode="paint")
    m.box((-40, -40, -40), (40, 0, 40), "rock", mode="cut")
    for (x, z) in ((-24, 12), (24, 14), (-6, 19)):
        pine(m, x, z, y=2, s=1.0)
    return m


def cmegacity():
    m = M()
    tile(m, 30, 30, col="stone")
    m.box((-30, 2, -1.6), (30, 2.4, 1.6), "road").box((-1.6, 2, -30), (1.6, 2.4, 30), "road")
    spots = [(-15, -15, 12, 12, 70, "s1"), (15, -15, 12, 12, 50, "s3"), (-15, 15, 12, 12, 40, "s2"), (15, 15, 12, 12, 80, "s2"),
             (-24, -4, 6, 6, 30, "b1"), (24, 4, 6, 6, 26, "b3"), (-5, -24, 6, 6, 34, "b4"), (5, 24, 6, 6, 22, "b5")]
    city_blocks(m, spots, step=6)
    m.box((14.6, 82, 14.6), (15.4, 92, 15.4), "white")
    return m


def csea():
    m = M(boat=(250, 250, 245))
    disk(m, 30, 24, 2, "sand")
    top(m, 28, 22, 2, "grass")
    top(m, 24, 18, 2, "sand")
    top(m, 22, 16.5, 2, "ocean")
    top(m, 14, 9, 2, "ocean2")
    disk(m, 4, 3, 4, "grass", cx=-8, cz=4)
    m.box((6, 2, -6), (12, 3.6, -3), "boat").box((8.8, 3.6, -5), (9.2, 8, -4.6), "wood").box((9.2, 4.4, -5), (12, 7.6, -4.8), "white")
    return m


def cplateau():
    m = M()
    disk(m, 30, 24, 2, "grass")
    m.ell((0, 11, 0), (22, 60, 17), "canyon")
    m.box((-40, 22, -40), (40, 80, 40), "canyon", mode="cut")
    m.box((-40, -80, -40), (40, 0, 40), "canyon", mode="cut")
    m.box((-40, 8, -40), (40, 9.6, 40), "canyon2", mode="paint")
    m.box((-40, 15, -40), (40, 16.6, 40), "canyon2", mode="paint")
    m.box((-40, 21, -40), (40, 22, 40), "grass2", mode="paint")
    tree(m, 4, -3, y=22, s=1.2)
    tree(m, -6, 5, y=22, s=1.0)
    return m


def ccountry():
    # целая страна: материк с горами, лесом, полями, озером и столицей
    m = M()
    m.ell((0, 0, 0), (30, 60, 24), "grass")
    m.box((-40, 2, -40), (40, 80, 40), "grass", mode="cut")
    m.box((-40, -80, -40), (40, 0, 40), "grass", mode="cut")
    m.box((-24, 1.9, -6), (-6, 2.6, 10), "wheat")
    top(m, 6, 4, 2, "water", cx=10, cz=10)
    for (x, z) in ((-18, -12), (-14, -15), (-10, -12)):
        m.cone((x, 2, z), (x, 14, z), 5, "rock")
    m.box((-40, 11, -40), (40, 20, 40), "snow", mode="paint")
    for (x, z) in ((16, -10), (19, -6), (13, -6)):
        pine(m, x, z, y=2, s=0.8)
    city_blocks(m, [(4, -2, 4, 4, 12, "s1"), (9, -3, 4, 4, 8, "b1"), (5, 3, 4, 4, 6, "b4")], step=3)
    m.box((0, 13, -2), (0.4, 18, -1.6), "black").box((0.4, 16, -2), (3.6, 18, -1.6), "red")
    return m


# ================= Планета =================
def pcloud():
    m = M()
    for (x, y, z, r) in ((-6, 6, 0, 7), (2, 8, -1, 8), (9, 6, 1, 6), (1, 5, 5, 6), (-2, 5, -5, 6)):
        m.ell((x, y, z), (r, r * 0.7, r), "cloud")
    m.box((-20, -10, -20), (20, 3, 20), "cloud", mode="cut")
    m.box((-20, 3, -20), (20, 4, 20), "cloud2", mode="paint")
    return m


def island(m, rx, rz, h=4, cx=0, cz=0, trees=1):
    disk(m, rx, rz, 1.4, "sand", cx=cx, cz=cz)
    m.ell((cx, 0, cz), (rx * 0.75, h, rz * 0.75), "grass")
    m.box((cx - rx - 2, -20, cz - rz - 2), (cx + rx + 2, 0, cz + rz + 2), "grass", mode="cut")
    for k in range(trees):
        a = k * 2.4
        tree(m, cx + math.cos(a) * rx * 0.3, cz + math.sin(a) * rz * 0.3, y=h - 1, s=0.9)


def palm(m, x, z, y=0, s=1.0):
    # пальма: наклонный ствол и звезда из пяти крупных листьев (сверху видно "звёздочку")
    m.cap((x, y, z), (x + 1.4 * s, y + 7 * s, z), 0.9 * s, "trunk")
    tx, ty = x + 1.4 * s, y + 7.4 * s
    for k in range(5):
        a = k * 2 * math.pi / 5 + 0.3
        m.cap((tx, ty, z), (tx + math.cos(a) * 5 * s, ty - 1.4 * s, z + math.sin(a) * 5 * s), 1.1 * s, "leaf2")
    m.ell((tx, ty, z), (1.4 * s, 1.2 * s, 1.4 * s), "leaf")


def pisland():
    # тропический остров: круглый песок, зелёный холмик и большая пальма
    m = M()
    disk(m, 13, 11, 1.6, "sand")
    m.ell((-2, 0, -1), (7, 4, 6), "grass")
    m.box((-30, -20, -30), (30, 0, 30), "grass", mode="cut")
    palm(m, -2, -1, y=3.4, s=1.3)
    m.ell((7, 1.6, 5), (1.6, 1.2, 1.6), "rock")
    return m


def piceberg():
    # айсберг: острые голубые льдины с белыми макушками, вокруг тёмная вода (не облако)
    m = M()
    disk(m, 13, 11, 0.8, "ocean2")
    for (x, z, r, h) in ((-2, 0, 9, 16), (5, 3, 7, 11), (-6, 5, 6, 9), (3, -5, 6, 10)):
        m.cone((x, 0.6, z), (x, h, z), r, "ice2")
    m.box((-30, 7, -30), (30, 30, 30), "ice", mode="paint")
    m.box((-30, 12, -30), (30, 30, 30), "snow", mode="paint")
    return m


def pstorm():
    # гроза: тёмная туча, сверху на ней большая жёлтая молния (видно сверху)
    m = M()
    for (x, y, z, r) in ((-6, 6, 0, 8), (3, 7, -1, 9), (10, 6, 2, 7), (0, 5, 6, 7)):
        m.ell((x, y, z), (r, r * 0.55, r), "storm")
    m.box((-25, -10, -25), (25, 2, 25), "storm", mode="cut")
    m.box((-25, 2, -25), (25, 3.4, 25), "storm2", mode="paint")
    # молния зигзагом лежит на верху тучи и торчит за край
    for (a, b) in (((-10, -8), (2, -2)), ((2, -2), (-3, 2)), ((-3, 2), (9, 10))):
        m.cap((a[0], 8, a[1]), (b[0], 8, b[1]), 1.6, "bolt")
        for y in (10, 11.5, 13):
            m.cap((a[0], y, a[1]), (b[0], y, b[1]), 1.9, "bolt", mode="paint")
    return m


def patoll():
    m = M()
    disk(m, 16, 14, 1.4, "sand")
    m.cyl((0, 0, 0), (0, 2, 0), 10, "sand", mode="cut")
    m.cyl((0, 0, 0), (0, 1.3, 0), 10.5, "water2")
    for a in (0.4, 2.2, 3.9, 5.3):
        tree(m, math.cos(a) * 13, math.sin(a) * 11.5, y=1.4, s=0.6)
    return m


def ppeninsula():
    m = M()
    island(m, 18, 12, h=5, cx=-6, trees=2)
    m.ell((12, 0, 4), (12, 4, 5), "grass")
    m.box((-40, -20, -40), (40, 0, 40), "grass", mode="cut")
    m.box((-24, 0, -14), (-14, 4, 14), "grass2")
    house(m, -14, -3, y=4, w=6, d=5, h=4)
    return m


def pbigisland():
    m = M()
    island(m, 22, 17, h=7, trees=3)
    m.cone((-6, 4, -4), (-6, 18, -4), 7, "rock")
    m.box((-40, 15, -40), (40, 20, 40), "snow", mode="paint")
    return m


def phurricane():
    # ураган: спираль облаков с глазом в центре, вид сверху
    m = M()
    for arm in range(3):
        for t in range(26):
            a = arm * 2 * math.pi / 3 + t * 0.22
            r = 3 + t * 0.85
            m.ell((math.cos(a) * r, 4, math.sin(a) * r), (3.2 + t * 0.08, 2.4, 3.2 + t * 0.08), "cloud" if t % 9 < 6 else "cloud2")
    m.cyl((0, -5, 0), (0, 12, 0), 2.6, "cloud", mode="cut")
    m.box((-40, -10, -40), (40, 2, 40), "cloud", mode="cut")
    return m


def parchipelago():
    m = M()
    for (x, z, rx, rz, t) in ((-12, -8, 9, 7, 1), (8, -10, 7, 6, 1), (12, 8, 9, 7, 2), (-8, 10, 6, 5, 0), (0, 0, 4, 3, 0)):
        island(m, rx, rz, h=3, cx=x, cz=z, trees=t)
    return m


def pdesert():
    m = M()
    disk(m, 28, 22, 3, "desert")
    m.box((-40, -20, -40), (40, 0, 40), "desert", mode="cut")
    for (x, z, r) in ((-10, -6, 10), (9, 6, 12), (-4, 13, 7), (14, -11, 6)):
        m.ell((x, 3, z), (r, r * 0.5, r * 0.55), "desert2")
    top(m, 3, 2.2, 3, "water", cx=-17, cz=8)
    tree(m, -14, 8, y=3, s=0.7, col="cactus")
    return m


def prainforest():
    m = M()
    disk(m, 28, 22, 2, "jungle")
    for i in range(16):
        a, r = i * 2.4, 4 + (i * 7 % 17)
        x, z = math.cos(a) * r, math.sin(a) * r * 0.8
        m.ell((x, 6, z), (6, 4.5, 6), "jungle2" if i % 3 else "jungle")
    m.box((-40, -20, -40), (40, 0, 40), "jungle", mode="cut")
    m.box((-30, 1.6, -2), (30, 3, 2), "water", mode="paint")
    return m


def pice():
    m = M()
    disk(m, 28, 22, 4, "ice")
    for (x, z, r, h) in ((-8, -4, 10, 10), (9, 5, 9, 8), (0, 10, 6, 6)):
        m.ell((x, 4, z), (r, h, r * 0.8), "snow")
    m.box((-40, -20, -40), (40, 0, 40), "ice", mode="cut")
    m.box((-30, 3, 4), (30, 4.4, 5), "ice2", mode="paint").box((6, 3, -30), (7, 4.4, 30), "ice2", mode="paint")
    return m


def prange():
    m = M()
    disk(m, 30, 18, 2, "grass")
    for i in range(6):
        x = -24 + i * 9.6
        h = 20 + (i * 37 % 5) * 6
        m.cone((x, 0, math.sin(i) * 4), (x, h, math.sin(i) * 4), 9, "rock" if i % 2 else "rock2")
    m.box((-40, 26, -40), (40, 60, 40), "snow", mode="paint")
    m.box((-40, -40, -40), (40, 0, 40), "rock", mode="cut")
    return m


def landmass(m, blobs, h=4):
    for (x, z, rx, rz) in blobs:
        m.ell((x, 0, z), (rx + 2, h * 0.6, rz + 2), "sand")
    for (x, z, rx, rz) in blobs:
        m.ell((x, 0, z), (rx, h, rz), "grass")
    m.box((-60, -40, -60), (60, 0, 60), "grass", mode="cut")


def psmallcont():
    m = M()
    landmass(m, [(-6, -4, 14, 10), (8, 4, 12, 9), (-2, 10, 7, 5)])
    m.ell((6, 0, -2), (7, 6.5, 5), "desert", mode="paint")
    m.cone((-8, 2, -4), (-8, 12, -4), 5, "rock")
    pine(m, 2, 8, y=3, s=0.8)
    return m


def pcontinent():
    m = M()
    landmass(m, [(-8, -6, 16, 11), (10, 2, 14, 12), (0, 14, 9, 6), (-16, 10, 6, 5)], h=5)
    m.ell((12, 0, 2), (9, 6, 8), "desert", mode="paint")
    for (x, z) in ((-12, -8), (-8, -10), (-4, -8)):
        m.cone((x, 2, z), (x, 13, z), 4.5, "rock2")
    m.box((-60, 9, -60), (60, 20, 60), "snow", mode="paint")
    for (x, z) in ((-2, 10), (2, 12)):
        pine(m, x, z, y=3, s=0.8)
    return m


def pocean():
    # океан: глубокая вода с волнами, островок, кит и кораблик
    m = M(whale=(70, 90, 150), boat=(250, 250, 245))
    disk(m, 30, 24, 2, "ocean")
    top(m, 18, 13, 2, "ocean2")
    for (x, z) in ((-14, -10), (10, -14), (16, 8), (-18, 9)):
        m.box((x - 3, 2, z - 0.6), (x + 3, 2.6, z + 0.6), "white")
    island(m, 5, 4, h=3, cx=-6, cz=6, trees=1)
    m.ell((8, 2, 4), (6, 2.2, 3), "whale").box((13, 2, 3), (16, 4, 5), "whale")
    m.box((-2, 2, -12), (4, 3.6, -9), "boat").box((0.8, 3.6, -11), (1.2, 8, -10.6), "wood")
    return m


def psupercont():
    m = M()
    landmass(m, [(-12, -8, 18, 12), (10, -4, 16, 13), (-4, 12, 14, 8), (16, 14, 8, 6)], h=6)
    m.ell((10, 0, -4), (10, 7, 9), "desert", mode="paint")
    m.ell((-14, 0, 10), (8, 7, 5), "jungle", mode="paint")
    for (x, z) in ((-16, -10), (-12, -13), (-8, -10), (-4, -13)):
        m.cone((x, 2, z), (x, 15, z), 4.5, "rock2")
    m.box((-60, 11, -60), (60, 20, 60), "snow", mode="paint")
    disk(m, 3, 2.4, 4.5, "ice", cx=20, cz=-18)
    return m


ALL = {n: globals()[n] for n in [
    "ctown", "cfields", "cport", "cforest", "clake", "chills", "ccity", "criver", "cdesert", "cvolcano", "cmetro", "cswamp",
    "cjungle", "cglacier", "ccanyon", "cmountains", "cmegacity", "csea", "cplateau", "ccountry",
    "pcloud", "pisland", "piceberg", "pstorm", "patoll", "ppeninsula", "pbigisland", "phurricane", "parchipelago",
    "pdesert", "prainforest", "pice", "prange", "psmallcont", "pcontinent", "pocean", "psupercont"]}
KINDS = {n: [n] for n in ALL}
LOD = {}
