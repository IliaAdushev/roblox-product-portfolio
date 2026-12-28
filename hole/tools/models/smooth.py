# Мягкие углы (автор, 2026-11-09: "модели чуть менее квадратные, сгладить углы").
# Вместо склейки кубиков в большие грани (greedy) модель собирается из граней отдельных кубиков с общими
# вершинами, вершины несколько раз тянутся к среднему соседей (ступеньки и углы скругляются), потом
# почти ровные куски ОДНОГО цвета склеиваются обратно в крупные грани. Рисунок (глаза, окна) не плывёт:
# границы цветов не склеиваются. Треугольников примерно столько же, сколько было.
# Работает только внутри Blender (нужен bmesh). Вне Blender voxel.build берёт старый путь.
import bmesh
from mathutils import Vector

# сколько проходов сглаживания (0 = старые острые кубики). Больше = круглее, но тонкие детали худеют
SMOOTH = 10
# угол (радианы), до которого соседние грани одного цвета склеиваются: больше = меньше треугольников,
# грани крупнее ("лоу-поли"), меньше = мягче, но тяжелее
FLAT = 0.45
# насколько далеко может уйти вершина, в долях толщины детали (меньше 0.5, иначе тонкое схлопнется)
LIMIT = 0.4

_DIRS = (
    ((1, 0, 0), ((1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1))),
    ((-1, 0, 0), ((0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0))),
    ((0, 1, 0), ((0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0))),
    ((0, -1, 0), ((0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1))),
    ((0, 0, 1), ((0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1))),
    ((0, 0, -1), ((0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0))),
)


def mesh(grid, palette, norm, smooth=None, flat=None):
    """grid {(x,y,z): цвет} -> verts, cols, tris (как voxel.build: наши оси, y вверх, грани наружу).
    norm = (H, cx, cz, y0): деление на высоту и центр, общие для всей модели."""
    H, cx, cz, y0 = norm
    smooth = SMOOTH if smooth is None else smooth
    flat = FLAT if flat is None else flat
    bm = bmesh.new()
    vmap = {}
    names = []
    nidx = {}

    def V(p):
        v = vmap.get(p)
        if v is None:
            v = bm.verts.new(Vector(p))
            vmap[p] = v
        return v

    for (x, y, z), col in grid.items():
        if col not in nidx:
            nidx[col] = len(names)
            names.append(col)
        for (dx, dy, dz), corners in _DIRS:
            if (x + dx, y + dy, z + dz) in grid:
                continue
            try:
                f = bm.faces.new([V((x + a, y + b, z + c)) for (a, b, c) in corners])
            except ValueError:
                continue
            f.material_index = nidx[col]
    # Тонкое не должно схлопнуться: вершина уходит от места не дальше LIMIT * толщины кубиков рядом
    # (толщина = сколько кубиков подряд по самой узкой оси). Пластинка в 1 кубик: стороны двигаются
    # на 0.4 навстречу и не пересекаются (иначе грани выворачиваются и в Roblox пропадают: очки, нож).
    run = {}
    for (x, y, z) in grid:
        t = 99
        for d in ((1, 0, 0), (0, 1, 0), (0, 0, 1)):
            n = 1
            for sgn in (1, -1):
                k = 1
                while (x + d[0] * k * sgn, y + d[1] * k * sgn, z + d[2] * k * sgn) in grid and k < 8:
                    k += 1
                n += k - 1
            t = min(t, n)
        run[(x, y, z)] = t
    lim = {}
    for p_, v in vmap.items():
        t = min((run[c] for c in ((p_[0] - a, p_[1] - b, p_[2] - c_) for a in (0, 1) for b in (0, 1) for c_ in (0, 1))
                 if c in run), default=1)
        lim[v] = LIMIT * t
    home = {v: v.co.copy() for v in bm.verts}
    for _ in range(smooth):
        bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v in bm.verts:
            d = v.co - home[v]
            L = lim.get(v, LIMIT)
            if d.length > L:
                v.co = home[v] + d * (L / d.length)
    if flat > 0:
        bmesh.ops.dissolve_limit(bm, angle_limit=flat, use_dissolve_boundaries=False,
                                 verts=bm.verts[:], edges=bm.edges[:], delimit={"MATERIAL"})
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    verts, cols, tris = [], [], []
    for f in bm.faces:
        rgb = palette[names[f.material_index]]
        base = len(verts)
        for v in f.verts:
            verts.append(((v.co.x - cx) / H, (v.co.y - y0) / H, (v.co.z - cz) / H))
            cols.append(rgb)
        tris.append((base, base + 1, base + 2))
    bm.free()
    return verts, cols, tris
