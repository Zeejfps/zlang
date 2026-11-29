# The outpost campfire: a ring of eight fire-blackened stones, an ash bed, a teepee of five logs
# over two crossed base logs, embers, and flames in three emissive layers (outer orange tongues,
# a middle ring, a pale core).
#
# Nodes: campfire (stones, ash, logs), flame (the three flame layers), glow (the embers).
import math
import random
from mathutils import Vector


def _log(L, m, p0, p1, rad, seed, char_at=Vector((0, 0, 0.1)), char_r=0.35):
    rng = random.Random(seed)
    d = p1 - p0
    pts, radii = [], []
    n = 4
    for i in range(n + 1):
        t = i / n
        bend = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.008 * math.sin(math.pi * t)
        pts.append(p0 + d * t + bend)
        radii.append(rad * (1.0 - 0.15 * t) * rng.uniform(0.95, 1.05))
    def wob(i, s):
        return 1.0 + 0.07 * math.sin(s * 2.1 + i * 1.3 + seed)
    bm = L.tube(pts, radii, segs=6, cap_start=False, cap_end=False, wobble=wob)
    def paint(co, nrm, r):
        k = min(1.0, (co - char_at).length / char_r)
        c = L.mix("ash", "bark", k ** 1.5)
        return L.shade(c, 1.0 + L.hjit(co) * 0.1)
    m.add(m.root, bm, "bark", paint, smooth=55)
    # cut ends: lighter wood, rings in vertex colour
    for p, rr, dirn in ((p0, radii[0], -d.normalized()), (p1, radii[-1], d.normalized())):
        end = L.lathe([(0.0, 0.0), (rr * 0.55, 0.0), (rr * 1.0, -0.004), (rr * 1.02, -0.012)], segs=6,
                      cap_bottom=False, cap_top=False)
        q = Vector((0, 0, 1)).rotation_difference(dirn)
        L.xform(end, at=p + dirn * 0.012, rot=q)
        ce = p.copy()
        def endpaint(co, nrm, r, ce=ce, rr=rr):
            t = (co - ce).length / rr
            c = L.mix("wood_light", "wood", min(1.0, t * 1.2))
            if 0.45 < t < 0.6:
                c = L.shade(c, 0.85)
            k = min(1.0, (co - char_at).length / char_r)
            return L.mix("ash", c, k ** 1.2)
        m.add(m.root, end, "wood", endpaint, smooth=None)


def campfire(L):
    m = L.Model("campfire", seed=51)
    r = m.rng
    flame = m.node("flame", origin=(0, 0, 0.05))
    glow = m.node("glow", origin=(0, 0, 0.03))
    # stones (record positions: radius 0.55, every 45 degrees)
    sizes = [(0.26, 0.2, 0.17), (0.22, 0.22, 0.16), (0.24, 0.2, 0.18), (0.25, 0.21, 0.15),
             (0.26, 0.2, 0.17), (0.22, 0.23, 0.16), (0.24, 0.2, 0.17), (0.23, 0.22, 0.18)]
    for k in range(8):
        a = 2 * math.pi * k / 8
        sz = sizes[k]
        st = L.faceted_rock(sz, seed=500 + k, subdiv=2, rough=0.14, flat_bottom=-0.04)
        L.xform(st, at=(math.cos(a) * 0.55, math.sin(a) * 0.55, 0.055), rot=L.euler(z=math.degrees(a) + 90 + r.uniform(-15, 15)))
        cen = Vector((0, 0, 0.05))
        def paint(co, n, rr, cen=cen, k=k):
            base = L.rock_paint("rock_warm", dark="rock_dark", moss=None, z0=0.0, z1=0.16, seed=k, freq=6.0)(co, n, rr)
            inward = max(0.0, -(n.x * co.x + n.y * co.y) / max(1e-6, math.hypot(co.x, co.y)))
            return L.mix(base, "ash", 0.65 * inward)
        m.add(m.root, st, "rock", paint)
    # filler pebbles between the stones
    for k in range(6):
        a = 2 * math.pi * (k + 0.5) / 6 + r.uniform(-0.1, 0.1)
        st = L.faceted_rock((0.11, 0.09, 0.07), seed=520 + k, subdiv=1, rough=0.15)
        L.xform(st, at=(math.cos(a) * 0.6, math.sin(a) * 0.6, 0.02))
        m.add(m.root, st, "rock", L.rock_paint("rock_dark", z0=0.0, z1=0.08, seed=k + 9))
    # ash bed
    def ash_wob(i, s, a):
        return 1.0 + 0.08 * math.sin(3 * a + 1.0) + 0.05 * math.sin(7 * a)
    ash = L.lathe([(0.0, 0.035), (0.2, 0.03), (0.36, 0.018), (0.46, 0.004), (0.48, -0.01)], segs=16,
                  cap_bottom=False, cap_top=False, wobble=ash_wob)
    m.add(m.root, ash, "rock", L.gradient_z("ash", L.shade("ash", 0.55), -0.01, 0.035, jitter=0.2), smooth=40)
    # base logs crossed, then a teepee of five leaning in
    _log(L, m, Vector((-0.42, -0.1, 0.07)), Vector((0.42, 0.12, 0.08)), 0.06, seed=1)
    _log(L, m, Vector((-0.1, -0.42, 0.12)), Vector((0.08, 0.42, 0.13)), 0.055, seed=2)
    tip = Vector((0.0, 0.0, 0.52))
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.3
        foot = Vector((math.cos(a) * 0.4, math.sin(a) * 0.4, 0.04))
        top = tip + Vector((math.cos(a) * 0.05, math.sin(a) * 0.05, -r.uniform(0.0, 0.08)))
        _log(L, m, foot, top + (top - foot).normalized() * 0.06, 0.045 + r.uniform(0, 0.012), seed=10 + k)
    # embers in the ash
    for k in range(10):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(0.04, 0.3)
        e = L.faceted_rock((0.07, 0.05, 0.04), seed=540 + k, subdiv=0, rough=0.2)
        L.xform(e, at=(math.cos(a) * d, math.sin(a) * d, 0.035), rot=L.euler(z=r.uniform(0, 360)))
        m.add(glow, e, "flame", L.varied("ember", 0.2))
    # flames: outer tongues, a middle ring, a pale core
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.2
        h = r.uniform(0.45, 0.62)
        f = L.flame_tongue(h, 0.12, seed=60 + k, segs=7, rings=6, twist=1.4, lobes=3,
                           lean=(-math.cos(a) * 0.08, -math.sin(a) * 0.08))
        L.xform(f, at=(math.cos(a) * 0.13, math.sin(a) * 0.13, 0.05))
        m.add(flame, f, "flame", L.gradient_z("flame", "flame_core", 0.05, 0.6), smooth=70)
    for k in range(3):
        a = 2 * math.pi * k / 3 + 1.0
        f = L.flame_tongue(0.8, 0.08, seed=70 + k, segs=7, rings=6, twist=2.0, lobes=2,
                           lean=(-math.cos(a) * 0.04, -math.sin(a) * 0.04))
        L.xform(f, at=(math.cos(a) * 0.05, math.sin(a) * 0.05, 0.06))
        m.add(flame, f, "flame", L.gradient_z("flame", "flame_core", 0.05, 0.75), smooth=70)
    core = L.flame_tongue(0.5, 0.06, seed=80, segs=8, rings=6, twist=1.0, lobes=2)
    L.xform(core, at=(0, 0, 0.06))
    m.add(flame, core, "glow_warm", L.flat("flame_core"), smooth=70)
    m.bounds_vs("stones+logs vs col_campfire", (1.3, 1.3, 0.6), (0, 0, 0.3), nodes=["campfire"])
    return m


MODELS = {"campfire": campfire}
