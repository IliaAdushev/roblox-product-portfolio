# Воксельный конструктор моделей в стиле Roblox-"blocky" (как Meowl, Spooketti Tualetti).
# Фигура = список форм в единицах-вокселях (оси Roblox: x вправо, y вверх, морда смотрит в +z).
#   add   - заполнить кубиками
#   paint - перекрасить только уже существующие кубики (глаза, пятна, нос): краска не торчит наружу
#   cut   - вырезать
# Формы: ell (эллипсоид), box, cap (капсула), cone (конус с круглым основанием).
# На выходе: меш только из видимых граней, одинаковые по цвету соседние грани склеены
# (жадное склеивание), цвет в вершинах. Формат RMSC (см. write_rmsc), высота модели = 1.
import math, struct

# Сплошной стиль (автор, 2026-11-09): по примерам у моделей большие ровные куски одного цвета.
# Разброс оттенка по кубикам (jitter) и выступающие пластинки (relief) давали рябь, поэтому выключены
# для всех моделей разом. Вернуть старый вид: SOLID = False.
SOLID = True
# размер крупных кубиков (во сколько раз крупнее мелких), если модуль не задал свой
DEFAULT_COARSE = 3
# мягкие углы (smooth.py, только в Blender): ступеньки и рёбра скругляются. Модель может выключить
# у себя: m.soft = False. Вернуть острые кубики всем: SOFT = False
SOFT = True


def _soft_mesh(model, grid, norm):
    """Мягкий меш, если включено и мы внутри Blender, иначе None (тогда старая склейка кубиков)."""
    if not SOFT or not getattr(model, "soft", True):
        return None
    try:
        import smooth
    except ImportError:
        return None
    return smooth.mesh(grid, model.palette, norm)


class Model:
    def __init__(self, palette, unit=None, res=1, jitter=0.06, relief=0.0, patch=None, coarse=None):
        if SOLID:
            jitter, relief = 0.0, 0.0
        self.unit = unit  # кубиков на 1 единицу размера; None = длинная сторона по земле = 1
        self.res = res  # во сколько раз мельче кубики (форма та же, деталей больше), можно дробное
        self.jitter = jitter  # разброс оттенка соседних кубиков (0 = ровный цвет)
        # "чешуйки": доля поверхности, где кубики выступают на один слой (как у Holy Arepa)
        self.relief = relief
        # размер пятна одного оттенка в кубиках (пятна вместо шахматки: и красивее, и меньше треугольников)
        self.patch = patch
        # два размера кубиков (как в Steal a Brainrot): крупные формы собираются из кубиков в coarse раз
        # крупнее, а тонкие детали (лапки, усы, полоски) и рисунок морды - из мелких. Крупные кубики
        # склеиваются в большие грани: меньше треугольников и "чище" вид.
        self.coarse = coarse if coarse is not None else (DEFAULT_COARSE if res >= 2 else 1)
        self.ops = []
        self.palette = palette  # имя цвета -> (r, g, b) 0..255
        # части для анимации: всё, что добавлено после part(...), принадлежит этой части.
        # pivot - точка крепления (бедро, плечо, корень крыла), вокруг неё часть качается в игре
        self.group = "body"
        self.parts = {"body": {}}

    # m.part("leg_l1", pivot=(x, y, z), anim="leg", phase=0.5, side=-1) ... m.part("body")
    # anim: leg / arm (качается вперёд-назад), wing (машет вверх-вниз), tail (виляет), head (кивает),
    #       ear (подрагивает), seg (сегмент червяка, волна вверх), antenna
    # phase: сдвиг по циклу 0..1 (лапы через одну в противофазе), side: -1 левая, 1 правая
    def part(self, name, pivot=None, anim=None, phase=0.0, side=0, amp=None):
        self.group = name
        if name != "body" or pivot is not None:
            self.parts[name] = {"pivot": pivot or (0, 0, 0), "anim": anim, "phase": phase, "side": side, "amp": amp}
        return self

    def _op(self, mode, kind, color, *args):
        self.ops.append((mode, kind, color, args, self.group))
        return self

    # формы
    def ell(self, c, r, color, mode="add"):
        return self._op(mode, "ell", color, c, r)

    def box(self, lo, hi, color, mode="add"):
        return self._op(mode, "box", color, lo, hi)

    def cap(self, a, b, r, color, mode="add", r2=None):
        return self._op(mode, "cap", color, a, b, r, r2 if r2 is not None else r)

    # цилиндр с плоскими торцами (r2 - радиус у второго конца: усечённый конус)
    def cyl(self, a, b, r, color, mode="add", r2=None):
        return self._op(mode, "cyl", color, a, b, r, r2 if r2 is not None else r)

    def cone(self, base, apex, r, color, mode="add"):
        return self._op(mode, "cap", color, base, apex, r, 0.0)

    # пиксель-арт на морде: pixels = {(i, j): цвет}, i/j в кубиках от центра (x, y) вправо/вверх.
    # Красит кубики с z в пределах [z - depth, z + depth] (проекция спереди): лицо остаётся чётким.
    def decal(self, x, y, z, pixels, depth=2.0):
        return self._op("paint", "decal", None, x, y, z, depth, pixels)

    # зеркально по x (лапы, уши, глаза)
    def sym(self, fn, *args, **kw):
        fn(*args, **kw)
        flip = lambda v: (-v[0], v[1], v[2]) if isinstance(v, tuple) and len(v) == 3 else v
        fn(*[flip(a) for a in args], **kw)
        return self


def _inside(kind, args, p):
    x, y, z = p
    if kind == "ell":
        (cx, cy, cz), (rx, ry, rz) = args
        return ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 + ((z - cz) / rz) ** 2 <= 1.0
    if kind == "box":
        a, b = args
        return (min(a[0], b[0]) <= x <= max(a[0], b[0]) and min(a[1], b[1]) <= y <= max(a[1], b[1])
                and min(a[2], b[2]) <= z <= max(a[2], b[2]))
    if kind in ("cap", "cyl"):
        a, b, r1, r2 = args
        abx, aby, abz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
        L2 = abx * abx + aby * aby + abz * abz
        t = 0.0 if L2 == 0 else ((x - a[0]) * abx + (y - a[1]) * aby + (z - a[2]) * abz) / L2
        if kind == "cyl" and (t < 0 or t > 1):
            return False
        t = max(0.0, min(1.0, t))
        qx, qy, qz = a[0] + abx * t - x, a[1] + aby * t - y, a[2] + abz * t - z
        r = r1 + (r2 - r1) * t
        return qx * qx + qy * qy + qz * qz <= r * r
    raise ValueError(kind)


def _bounds(model):
    lo, hi = [1e9] * 3, [-1e9] * 3
    for mode, kind, _, args, _g in model.ops:
        if mode != "add":
            continue
        if kind == "ell":
            c, r = args
            pts = [(c[i] - r[i], c[i] + r[i]) for i in range(3)]
        elif kind == "box":
            pts = [(args[0][i], args[1][i]) for i in range(3)]
        else:
            a, b, r1, r2 = args
            r = max(r1, r2)
            pts = [(min(a[i], b[i]) - r, max(a[i], b[i]) + r) for i in range(3)]
        for i in range(3):
            lo[i] = min(lo[i], pts[i][0])
            hi[i] = max(hi[i], pts[i][1])
    return [math.floor(v) - 1 for v in lo], [math.ceil(v) + 1 for v in hi]


def _op_bounds(kind, args):
    if kind == "ell":
        c, r = args
        return [c[i] - abs(r[i]) for i in range(3)], [c[i] + abs(r[i]) for i in range(3)]
    if kind == "box":
        return [min(args[0][i], args[1][i]) for i in range(3)], [max(args[0][i], args[1][i]) for i in range(3)]
    a, b, r1, r2 = args
    r = max(abs(r1), abs(r2))
    return [min(a[i], b[i]) - r for i in range(3)], [max(a[i], b[i]) + r for i in range(3)]


def _half_min(kind, args):
    """Насколько форма "толстая" (полу-толщина в единицах): тонкое собираем мелкими кубиками."""
    if kind == "ell":
        return min(abs(v) for v in args[1])
    if kind == "box":
        return min(abs(args[1][i] - args[0][i]) for i in range(3)) / 2
    return max(abs(args[2]), abs(args[3]))


def voxelize(model):
    R = getattr(model, "res", 1)
    K = max(1, int(getattr(model, "coarse", 1)))
    Rc = R / K
    grid = {}
    owner = {}  # кубик -> часть, которая его добавила (краска часть не меняет)
    model._owner = owner
    for mode, kind, color, args, group in model.ops:
        if kind == "decal":
            x0, y0, z0, dep, pixels = args
            zmax_all = max(k[2] for k in grid)
            cx, cy = math.floor(x0 * R), math.floor(y0 * R)
            zf_max = math.ceil((z0 + 1.0) * R)  # что торчит дальше вперёд (клюв, нос) - не красим
            zmin = math.floor((z0 - dep) * R)
            for (i, j), col in pixels.items():
                # первый кубик спереди в этой колонке
                front = None
                for zz in range(zmax_all, zmin - 1, -1):
                    if (cx + i, cy + j, zz) in grid:
                        front = zz
                        break
                if front is None or front > zf_max:
                    continue
                # красим колонку вглубь, чтобы боковые ступеньки тоже были цвета рисунка
                zz = front
                while zz >= front - math.ceil(dep * R) and (cx + i, cy + j, zz) in grid:
                    grid[(cx + i, cy + j, zz)] = col
                    zz -= 1
            continue
        olo, ohi = _op_bounds(kind, args)
        if K > 1 and _half_min(kind, args) * Rc >= 1.5:
            # крупная форма: решаем по центру крупной клетки и заполняем все K^3 мелких кубиков в ней
            lo = [math.floor(v * Rc) - 1 for v in olo]
            hi = [math.ceil(v * Rc) + 1 for v in ohi]
            for x in range(lo[0], hi[0] + 1):
                for y in range(lo[1], hi[1] + 1):
                    for z in range(lo[2], hi[2] + 1):
                        if not _inside(kind, args, ((x + 0.5) / Rc, (y + 0.5) / Rc, (z + 0.5) / Rc)):
                            continue
                        for i in range(K):
                            for j in range(K):
                                for l in range(K):
                                    k = (x * K + i, y * K + j, z * K + l)
                                    if mode == "add":
                                        grid[k] = color
                                        owner[k] = group
                                    elif mode == "paint":
                                        if k in grid:
                                            grid[k] = color
                                    elif mode == "cut":
                                        grid.pop(k, None)
            continue
        lo = [math.floor(v * R) - 1 for v in olo]
        hi = [math.ceil(v * R) + 1 for v in ohi]
        for x in range(lo[0], hi[0] + 1):
            for y in range(lo[1], hi[1] + 1):
                for z in range(lo[2], hi[2] + 1):
                    if not _inside(kind, args, ((x + 0.5) / R, (y + 0.5) / R, (z + 0.5) / R)):
                        continue
                    k = (x, y, z)
                    if mode == "add":
                        grid[k] = color
                        owner[k] = group
                    elif mode == "paint":
                        if k in grid:
                            grid[k] = color
                    elif mode == "cut":
                        grid.pop(k, None)
    return grid


def greedy_mesh(grid):
    """Видимые грани, склеенные в прямоугольники одного цвета. -> [(4 угла, цвет)]"""
    quads = []
    if not grid:
        return quads
    xs = [k[0] for k in grid]; ys = [k[1] for k in grid]; zs = [k[2] for k in grid]
    lo = (min(xs), min(ys), min(zs)); hi = (max(xs), max(ys), max(zs))
    for d in range(3):
        u, v = (d + 1) % 3, (d + 2) % 3
        for sgn in (1, -1):
            for s in range(lo[d], hi[d] + 1):
                mask = {}
                for k, col in grid.items():
                    if k[d] != s:
                        continue
                    n = list(k); n[d] += sgn
                    if tuple(n) in grid:
                        continue
                    mask[(k[u], k[v])] = col
                used = set()
                for (a, b) in sorted(mask):
                    if (a, b) in used:
                        continue
                    col = mask[(a, b)]
                    w = 1
                    while (a + w, b) in mask and (a + w, b) not in used and mask[(a + w, b)] == col:
                        w += 1
                    h = 1
                    while all((a + i, b + h) in mask and (a + i, b + h) not in used and mask[(a + i, b + h)] == col for i in range(w)):
                        h += 1
                    for i in range(w):
                        for j in range(h):
                            used.add((a + i, b + j))
                    plane = s + (1 if sgn > 0 else 0)
                    def P(pu, pv):
                        p = [0, 0, 0]; p[d] = plane; p[u] = pu; p[v] = pv
                        return tuple(p)
                    c = [P(a, b), P(a + w, b), P(a + w, b + h), P(a, b + h)]
                    if sgn < 0:
                        c = c[::-1]
                    quads.append((c, col))
    return quads


# цвета лиц и бликов не "шумим": глаза должны оставаться чёткими
CLEAN = {"eye", "shine", "black", "iris", "iris2", "mouth", "pupil", "white", "lash", "tooth", "tongue", "blush"}


def _h(x, y, z, salt=0):
    return ((x * 73856093) ^ (y * 19349663) ^ (z * 83492791) ^ (salt * 2654435761)) & 0xffffffff


def _clean(col):
    return col.split("~")[0] in CLEAN


def _relief(model, grid):
    """Выступающие пластинки на боках и сверху (не рядом с лицом): целая крупная клетка выступает
    на один крупный кубик. Решение одно на пятно из 2x2 клеток, чтобы были "плиты", а не шум."""
    rel = getattr(model, "relief", 0)
    if not rel:
        return grid
    K = max(1, int(getattr(model, "coarse", 1)))
    p = 2 if K > 1 else max(2, round(getattr(model, "res", 1) * 1.5))
    near_clean = set()
    for (x, y, z), col in grid.items():
        if _clean(col):
            for dx in range(-2, 3):
                for dy in range(-2, 3):
                    for dz in range(-2, 3):
                        near_clean.add(((x + dx * K) // K, (y + dy * K) // K, (z + dz * K) // K))
    occ = {(x // K, y // K, z // K) for (x, y, z) in grid}
    add = {}
    done = set()
    dirs = ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, 0, 1), (0, 0, -1))
    for (x, y, z), col in grid.items():
        c = (x // K, y // K, z // K)
        if _clean(col) or c in near_clean:
            continue
        for d in dirs:
            n = (c[0] + d[0], c[1] + d[1], c[2] + d[2])
            if n in occ or n in done:
                continue
            fn = (x + d[0], y + d[1], z + d[2])
            if fn in grid or (fn[0] // K, fn[1] // K, fn[2] // K) != n:
                continue
            cell = (n[0] // p + 7 * d[0], n[1] // p + 7 * d[1], n[2] // p + 7 * d[2])
            if (_h(*cell, salt=3) % 1000) / 1000 < rel:
                done.add(n)
                for i in range(K):
                    for j in range(K):
                        for l in range(K):
                            add[(n[0] * K + i, n[1] * K + j, n[2] * K + l)] = col
    out = dict(grid)
    for k, v in add.items():
        out.setdefault(k, v)
    return out


def _jitter(model, grid):
    j = getattr(model, "jitter", 0)
    if not j:
        return grid
    p = getattr(model, "patch", None) or max(1, round(getattr(model, "res", 1)))
    K = max(1, int(getattr(model, "coarse", 1)))
    out = {}
    for (x, y, z), col in grid.items():
        if col in CLEAN:
            out[(x, y, z)] = col
            continue
        # пятна размером p (сдвинутые по осям, чтобы не было видно сетки) + редкие одиночные кубики
        if K > 1:
            # каждый крупный кубик целиком одного оттенка (иначе он развалится на мелкие грани)
            h = _h(x // K, y // K, z // K)
        else:
            h = _h((x + (y // p) % 2) // p, (y + (z // p) % 2) // p, (z + (x // p) % 2) // p)
            if _h(x, y, z, salt=1) % 7 == 0:
                h = _h(x, y, z, salt=2)
        v = (h % 5) - 2  # -2..2
        if v == 0:
            out[(x, y, z)] = col
            continue
        name = f"{col}~{v}"
        if name not in model.palette:
            r, g, b = model.palette[col]
            k = 1 + v * j
            model.palette[name] = tuple(max(0, min(255, int(c * k))) for c in (r, g, b))
        out[(x, y, z)] = name
    return out


def build(model):
    grid = _jitter(model, _relief(model, voxelize(model)))
    quads = greedy_mesh(grid)
    ys = [k[1] for k in grid]
    xs = [k[0] for k in grid]; zs = [k[2] for k in grid]
    y0, H = min(ys), max(ys) + 1 - min(ys)
    model._height = H
    cx = (min(xs) + max(xs) + 1) / 2; cz = (min(zs) + max(zs) + 1) / 2
    soft = _soft_mesh(model, grid, (H, cx, cz, y0))
    if soft:
        return soft[0], soft[1], soft[2], len(grid)
    verts, cols, tris = [], [], []
    for corners, col in quads:
        base = len(verts)
        for (x, y, z) in corners:
            verts.append(((x - cx) / H, (y - y0) / H, (z - cz) / H))
            cols.append(model.palette[col])
        tris.append((base, base + 1, base + 2))
        tris.append((base, base + 2, base + 3))
    return verts, cols, tris, len(grid)


def build_parts(model):
    """Как build, но меш на каждую часть отдельно, в общих координатах модели.
    -> {часть: (verts, cols, tris)}, {часть: опора в тех же координатах}"""
    grid = _jitter(model, _relief(model, voxelize(model)))
    owner = model._owner
    groups = {}
    for k, col in grid.items():
        g = owner.get(k)
        if g is None:
            # пластинка рельефа: чей ближайший кубик
            K = max(1, int(getattr(model, "coarse", 1)))
            best = None
            for dx in range(-2 * K, 2 * K + 1):
                for dy in range(-2 * K, 2 * K + 1):
                    for dz in range(-2 * K, 2 * K + 1):
                        o = owner.get((k[0] + dx, k[1] + dy, k[2] + dz))
                        if o is not None:
                            dd = dx * dx + dy * dy + dz * dz
                            if best is None or dd < best[0]:
                                best = (dd, o)
            g = best[1] if best else None
        groups.setdefault(g or "body", {})[k] = col
    ys = [k[1] for k in grid]
    xs = [k[0] for k in grid]; zs = [k[2] for k in grid]
    y0, H = min(ys), max(ys) + 1 - min(ys)
    model._height = H
    cx = (min(xs) + max(xs) + 1) / 2; cz = (min(zs) + max(zs) + 1) / 2
    R = getattr(model, "res", 1)
    out, pivots = {}, {}
    for g, sub in groups.items():
        soft = _soft_mesh(model, sub, (H, cx, cz, y0))
        verts, cols, tris = soft if soft else ([], [], [])
        for corners, col in ([] if soft else greedy_mesh(sub)):
            base = len(verts)
            for (x, y, z) in corners:
                verts.append(((x - cx) / H, (y - y0) / H, (z - cz) / H))
                cols.append(model.palette[col])
            tris.append((base, base + 1, base + 2))
            tris.append((base, base + 2, base + 3))
        out[g] = (verts, cols, tris)
        pv = model.parts.get(g, {}).get("pivot", (0, 0, 0))
        pivots[g] = ((pv[0] * R - cx) / H, (pv[1] * R - y0) / H, (pv[2] * R - cz) / H)
    return out, pivots


def write_rmsc(path, verts, cols, tris):
    with open(path, "wb") as f:
        f.write(b"RMSC"); f.write(struct.pack("<III", 1, len(verts), len(tris)))
        for p in verts: f.write(struct.pack("<fff", *p))
        for c in cols: f.write(struct.pack("<BBBx", *c))
        for t in tris: f.write(struct.pack("<III", *t))
