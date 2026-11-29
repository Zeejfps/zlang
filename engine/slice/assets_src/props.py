# Small props: crate, barrel, coin, apple, pedestal. Origins at the base, +X forward, Z up;
# sizes from content/defs/meshes.rec, collision from collision.rec.
import math
import random
from mathutils import Vector


def crate(L):
    m = L.Model("crate", seed=11)
    r = m.rng
    H, S = 0.8, 0.8
    pl_t = 0.028                       # board thickness
    face = 0.385                       # boards' outer face from the centre
    # side boards: three per side, horizontal, with gaps
    for side in range(4):
        ang = side * math.pi / 2
        rot = L.euler(z=math.degrees(ang))
        n = 3
        gap = 0.014
        h = (H - 0.02 - gap * (n - 1)) / n
        for i in range(n):
            z = 0.01 + h / 2 + i * (h + gap)
            bm = L.plank(0.74, pl_t, h, bevel=0.008, rng=r, end_jitter=0.006)
            # board lies along local X on the +Y face, rotate about Z for each side
            L.xform(bm, at=(0, 0, 0), rot=None)
            for v in bm.verts:
                v.co.y += face - pl_t / 2
                v.co.z += z
            L.xform(bm, rot=rot)
            tone = L.shade("wood", 0.9 + 0.2 * r.random())
            m.add(m.root, bm, "wood", L.wood_paint(tone, base_dark=0.15, z0=0, z1=H))
        # rim battens (top and bottom) and a diagonal brace, outside the boards
        for z in (0.045, H - 0.045):
            bm = L.plank(0.70, 0.022, 0.08, bevel=0.008, rng=r, end_jitter=0.003)
            for v in bm.verts:
                v.co.y += face + 0.011
                v.co.z += z
            L.xform(bm, rot=rot)
            m.add(m.root, bm, "wood_dark", L.wood_paint("wood_dark", worn="wood"))
        span = H - 0.17
        length = math.hypot(0.62, span)
        bm = L.plank(length, 0.02, 0.075, bevel=0.007, rng=r, end_jitter=0.0)
        tilt = math.degrees(math.atan2(span, 0.62)) * (1 if side % 2 else -1)
        L.xform(bm, rot=L.euler(y=-tilt))
        for v in bm.verts:
            v.co.y += face + 0.01
            v.co.z += H / 2
        L.xform(bm, rot=rot)
        m.add(m.root, bm, "wood_dark", L.wood_paint("wood_dark", worn="wood"))
    # corner posts
    for sx in (-1, 1):
        for sy in (-1, 1):
            bm = L.box((0.075, 0.075, H), bevel=0.01, jitter=0.003, rng=r)
            L.xform(bm, at=(sx * (face - 0.03), sy * (face - 0.03), H / 2))
            m.add(m.root, bm, "wood_dark", L.wood_paint("wood_dark", worn="wood", base_dark=0.1, z1=H))
    # top and bottom: four boards each along X, the top flush at H
    for z, zc in ((H - pl_t / 2, H), (pl_t / 2, 0.0)):
        n = 4
        gap = 0.012
        w = (0.77 - gap * (n - 1)) / n
        for i in range(n):
            y = -0.385 + w / 2 + i * (w + gap)
            bm = L.plank(0.77, w, pl_t, bevel=0.008, rng=r, end_jitter=0.006, jitter=0.0)
            L.xform(bm, at=(0, y, z))
            tone = L.shade("wood", 0.9 + 0.2 * r.random())
            m.add(m.root, bm, "wood", L.wood_paint(tone))
    m.probe("top centre", (0.1, 0.1, 1.5), (0, 0, -1), 0.8)
    m.probe("top corner", (0.33, -0.3, 1.5), (0, 0, -1), 0.8)
    m.probe("bottom", (0.1, 0.1, -1.0), (0, 0, 1), 0.0)
    m.bounds_vs("vs col_crate", (0.8, 0.8, 0.8), (0, 0, 0.4))
    return m


def _stave(L, a0, a1, profile, thick, cols=3):
    """A barrel stave between angles a0..a1, following `profile` [(r, z)], `thick` inward."""
    import bmesh
    bm = bmesh.new()
    outer, inner = [], []
    for (rr, z) in profile:
        ro, ri = [], []
        for c in range(cols):
            a = a0 + (a1 - a0) * c / (cols - 1)
            ro.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z)))
            ri.append(bm.verts.new((math.cos(a) * (rr - thick), math.sin(a) * (rr - thick), z)))
        outer.append(ro)
        inner.append(ri)
    n = len(profile)
    for i in range(n - 1):
        for c in range(cols - 1):
            bm.faces.new((outer[i][c], outer[i][c + 1], outer[i + 1][c + 1], outer[i + 1][c]))
            bm.faces.new((inner[i][c + 1], inner[i][c], inner[i + 1][c], inner[i + 1][c + 1]))
        bm.faces.new((outer[i][0], outer[i + 1][0], inner[i + 1][0], inner[i][0]))
        bm.faces.new((outer[i][-1], inner[i][-1], inner[i + 1][-1], outer[i + 1][-1]))
    for c in range(cols - 1):
        bm.faces.new((outer[0][c + 1], outer[0][c], inner[0][c], inner[0][c + 1]))
        bm.faces.new((outer[-1][c], outer[-1][c + 1], inner[-1][c + 1], inner[-1][c]))
    bm.normal_update()
    return bm


def barrel(L):
    m = L.Model("barrel", seed=12)
    r = m.rng
    H = 0.9
    def radius(z):
        return 0.262 + 0.036 * math.sin(math.pi * z / H)
    zs = [0.0, 0.1, 0.25, 0.45, 0.65, 0.8, H]
    n = 16
    gap = 0.006
    for i in range(n):
        a0 = 2 * math.pi * i / n + gap / 0.28
        a1 = 2 * math.pi * (i + 1) / n - gap / 0.28
        dz = r.uniform(-0.006, 0.0)
        prof = [(radius(z) + r.uniform(-0.002, 0.002), min(H, z + (dz if z >= H - 1e-6 else 0.0))) for z in zs]
        bm = _stave(L, a0, a1, prof, 0.03)
        tone = L.shade("wood", 0.85 + 0.25 * r.random())
        m.add(m.root, bm, "wood", L.wood_paint(tone, base_dark=0.25, z0=0.0, z1=H * 0.5), smooth=40)
    # bottom and lid: plank discs inside the staves; lid top 1.5 cm under the rim
    for z0, z1 in ((0.012, 0.04), (H - 0.045, H - 0.015)):
        rr = radius(z1) - 0.028
        n_pl = 4
        w = 2 * rr / n_pl
        for k in range(n_pl):
            ya, yb = -rr + k * w + 0.003, -rr + (k + 1) * w - 0.003
            # the strip ya..yb clipped to the circle: arc points on both ends
            poly = []
            steps = 4
            for s in range(steps + 1):
                y = ya + (yb - ya) * s / steps
                poly.append((math.sqrt(max(0.0, rr * rr - y * y)), y))
            for s in range(steps + 1):
                y = yb - (yb - ya) * s / steps
                poly.append((-math.sqrt(max(0.0, rr * rr - y * y)), y))
            bm = L.prism(poly, z0, z1)
            m.add(m.root, bm, "wood_dark", L.wood_paint(L.shade("wood_dark", 0.9 + 0.2 * r.random()), worn="wood"))
    # iron hoops
    for zc in (0.11, 0.24, 0.66, 0.79):
        h = 0.045
        rr = max(radius(zc - h / 2), radius(zc + h / 2)) + 0.006
        prof = [(rr - 0.004, zc - h / 2), (rr, zc - h / 2 + 0.006), (rr, zc + h / 2 - 0.006), (rr - 0.004, zc + h / 2)]
        bm = L.lathe(prof, segs=32, cap_bottom=False, cap_top=False)
        m.add(m.root, bm, "iron", L.varied("iron", 0.12), smooth=50)
    m.probe("rim top", (0.24, 0.048, 1.5), (0, 0, -1), 0.9)
    m.probe("lid", (0.05, 0.05, 1.5), (0, 0, -1), 0.9)
    m.probe("bottom", (0.24, 0.048, -1.0), (0, 0, 1), 0.0)
    m.bounds_vs("vs col_barrel", (0.56, 0.56, 0.9), (0, 0, 0.45))
    return m


def _coin_profile(rad, t):
    return [(0.0, 0.0), (rad * 0.96, 0.0), (rad, t * 0.2), (rad, t * 0.8), (rad * 0.96, t),
            (rad * 0.86, t), (rad * 0.83, t * 0.78), (rad * 0.45, t * 0.78), (rad * 0.40, t * 0.88),
            (rad * 0.30, t * 0.97), (rad * 0.15, t * 1.02), (0.0, t * 1.03)]


def coin(L):
    m = L.Model("coin", seed=13)
    stack = [((0.0, 0.0, 0.0), 0.045, (0, 0, 0)),
             ((0.012, 0.006, 0.012), 0.0425, (3, -2, 20)),
             ((-0.004, 0.012, 0.024), 0.04, (-4, 3, 50))]
    for at, rad, rot in stack:
        bm = L.lathe(_coin_profile(rad, 0.012), segs=24, cap_bottom=False, cap_top=False)
        # the bottom face as a fan (profile starts at r=0)
        L.xform(bm, at=at, rot=L.euler(*rot))
        m.add(m.root, bm, "brass", L.gradient_z(L.shade("brass", 0.8), "brass", at[2], at[2] + 0.012), smooth=35)
    m.probe("bottom", (0.011, 0.004, -1.0), (0, 0, 1), 0.0, tol=0.005)
    m.bounds_vs("vs col_coin", (0.1, 0.1, 0.04), (0, 0, 0.02))
    m.view("close", (0.18, -0.14, 0.12), (0.0, 0.0, 0.02), 50)
    return m


def apple(L):
    m = L.Model("apple", seed=14)
    # profile bottom to top: dimpled base, round body, dimpled top
    R, H = 0.045, 0.085
    prof = [(0.0, 0.006), (0.010, 0.003), (0.022, 0.002), (0.033, 0.008), (0.041, 0.020), (0.045, 0.036),
            (0.045, 0.050), (0.042, 0.064), (0.035, 0.076), (0.024, 0.083), (0.012, 0.081), (0.0, 0.074)]
    def wob(i, s, a):
        return 1.0 + 0.025 * math.sin(5 * a + 0.4) * (1.0 if 2 < i < 10 else 0.3)
    bm = L.lathe(prof, segs=18, cap_bottom=False, cap_top=False, wobble=wob)
    def paint(co, n, rng):
        # red with an orange-yellow blush on the -Y side and toward the top dimple
        side = max(0.0, -n.y) * 0.5 + max(0.0, (co.z - 0.07) / 0.02) * 0.2
        c = L.mix("apple", "apple_light", min(0.6, side))
        return L.shade(c, 1.0 + L.hjit(co) * 0.08)
    m.add(m.root, bm, "fruit", paint, smooth=70)
    stem = L.tube([Vector((0, 0, 0.074)), Vector((0.002, 0.001, 0.088)), Vector((0.007, 0.002, 0.1))],
                  [0.0028, 0.0024, 0.002], segs=6)
    m.add(m.root, stem, "wood_dark", L.flat("stem"), smooth=60)
    # leaf: a lens shape off the stem
    leaf = L.lathe([(0.0, -0.006), (0.004, -0.0045), (0.0055, 0.0), (0.004, 0.0045), (0.0, 0.006)], segs=8,
                   sx=1.0, sy=1.0, cap_bottom=False, cap_top=False)
    for v in leaf.verts:
        v.co = Vector((v.co.z * 2.6 + 0.017, v.co.y * 0.9, v.co.x * 0.25))
    L.xform(leaf, at=(0.004, 0.0, 0.094), rot=L.euler(y=-18, z=10))
    m.add(m.root, leaf, "leaves", L.gradient_z("leaf_mid", "leaf_light", 0.09, 0.1), smooth=60)
    m.probe("bottom", (0.02, 0.0, -1.0), (0, 0, 1), 0.0, tol=0.005)
    m.bounds_vs("vs col_apple", (0.08, 0.08, 0.08), (0, 0, 0.04))
    return m


def pedestal(L):
    m = L.Model("pedestal", seed=15)
    r = m.rng
    paint = lambda z0, z1: L.rock_paint("rock_warm", dark="rock_dark", moss="moss", moss_from=0.8, z0=z0, z1=z1, seed=3, freq=4.0)
    # plinth slab, two shaft courses, cap slab; top exactly at 1.0
    bm = L.box((0.80, 0.80, 0.12), bevel=0.025, jitter=0.006, rng=r)
    L.xform(bm, at=(0, 0, 0.06))
    m.add(m.root, bm, "rock", paint(0.0, 0.3))
    courses = [(0.12, 0.50, 0.56), (0.50, 0.90, 0.53)]
    for z0, z1, w in courses:
        bm = L.box((w, w, z1 - z0 - 0.008), bevel=0.03, jitter=0.008, rng=r, taper=(0.97, 0.97))
        L.xform(bm, at=(0, 0, (z0 + z1) / 2), rot=L.euler(z=r.uniform(-3, 3)))
        m.add(m.root, bm, "rock", paint(0.0, 1.0))
    # cap: bevel only the edges, keep the top face flat at 1.0
    bm = L.box((0.75, 0.75, 0.10), bevel=0.022, rng=r)
    L.xform(bm, at=(0, 0, 0.95))
    m.add(m.root, bm, "rock", paint(0.3, 1.0))
    # a brass inlay ring on the top, flush (raised 2 mm)
    ring = L.lathe([(0.15, 1.0), (0.16, 1.002), (0.18, 1.002), (0.19, 1.0)], segs=32, cap_bottom=False, cap_top=False)
    m.add(m.root, ring, "brass", L.flat("brass"), smooth=60)
    m.probe("top centre", (0.0, 0.05, 2.0), (0, 0, -1), 1.0)
    m.probe("top edge", (0.3, -0.3, 2.0), (0, 0, -1), 1.0)
    m.bounds_vs("vs col_pedestal", (0.75, 0.75, 1.0), (0, 0, 0.5))
    return m


MODELS = {"crate": crate, "barrel": barrel, "coin": coin, "apple": apple, "pedestal": pedestal}
