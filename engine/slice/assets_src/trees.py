# Scatter conifers (content/terrain/scatter_defs.rec): pine_a tall and slim, pine_b broad and
# dark, pine_c young. A tapering, leaning trunk with a root flare and stacked branch tiers: each
# tier a drooping star skirt (closed underneath), two or three greens, lighter at the tips.
# Collision is the trunk capsule only (pine_*_collision); the trunk stays inside it.
#
# No broadleaf: scatter_defs.rec names none.
import math
import random
import bmesh
from mathutils import Vector


def _tier(z0, z1, radius, spikes, seed, droop=0.25):
    """A branch tier from rim height z0 to apex z1: a star skirt with drooping tips."""
    rng = random.Random(seed)
    bm = bmesh.new()
    n = spikes * 2
    ph = rng.uniform(0, 6.28)
    h = z1 - z0
    def ring(frac_r, frac_z, tipdrop, jitter):
        out = []
        for s in range(n):
            a = ph + 2 * math.pi * s / n + rng.uniform(-jitter, jitter)
            tip = s % 2 == 0
            rr = radius * frac_r * (1.0 if tip else 0.72) * rng.uniform(0.9, 1.08)
            z = z0 + h * frac_z - (tipdrop * h if tip else 0.0)
            out.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z)))
        return out
    rim = ring(1.0, 0.0, droop, 0.06)
    low = ring(0.82, 0.16, droop * 0.75, 0.05)
    mid = ring(0.6, 0.4, droop * 0.35, 0.04)
    up = ring(0.32, 0.7, 0.0, 0.03)
    apex = bm.verts.new((rng.uniform(-0.03, 0.03) * radius, rng.uniform(-0.03, 0.03) * radius, z1))
    # underside: a shallow cone from the rim up to the trunk, in two rings
    inner = []
    for s in range(n):
        a = ph + 2 * math.pi * s / n
        inner.append(bm.verts.new((math.cos(a) * radius * 0.35, math.sin(a) * radius * 0.35, z0 + h * 0.1)))
    under = bm.verts.new((0.0, 0.0, z0 + h * 0.22))
    for a, b in ((rim, low), (low, mid), (mid, up), (inner, rim)):
        for s in range(n):
            t = (s + 1) % n
            bm.faces.new((a[s], a[t], b[t], b[s]))
    for s in range(n):
        t = (s + 1) % n
        bm.faces.new((up[s], up[t], apex))
        bm.faces.new((inner[t], inner[s], under))
    bm.normal_update()
    return bm


def _trunk(L, m, z0, z1, r0, r1, lean, seed):
    rng = random.Random(seed)
    pts, radii = [], []
    n = 7
    for i in range(n + 1):
        t = i / n
        p = Vector((lean[0] * t * t, lean[1] * t * t, z0 + (z1 - z0) * t))
        p += Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * 0.015 * math.sin(math.pi * t)
        pts.append(p)
        radii.append(r0 + (r1 - r0) * t)
    def wob(i, s):
        return 1.0 + 0.06 * math.sin(s * 2.4 + i)
    bm = L.tube(pts, radii, segs=8, cap_start=True, cap_end=True, wobble=wob)
    m.add(m.root, bm, "bark", L.gradient_z("bark_dark", "bark", 0.0, 2.0, jitter=0.12), smooth=60)
    # root flare: a few wedges at the base
    for k in range(5):
        a = 2 * math.pi * k / 5 + rng.uniform(-0.3, 0.3)
        root = L.tube([Vector((math.cos(a) * r0 * 0.4, math.sin(a) * r0 * 0.4, 0.35)),
                       Vector((math.cos(a) * r0 * 1.05, math.sin(a) * r0 * 1.05, 0.08)),
                       Vector((math.cos(a) * r0 * 1.6, math.sin(a) * r0 * 1.6, -0.12))],
                      [r0 * 0.35, r0 * 0.3, r0 * 0.15], segs=5)
        m.add(m.root, root, "bark", L.flat("bark_dark"), smooth=60)
    return pts


def pine(L, name, seed, trunk, tiers, greens, lean, spikes=13, droop=0.25):
    """trunk: (z_top, r_base, r_top); tiers: [(z_rim, z_apex, radius), ...] bottom up."""
    m = L.Model(name, seed=seed)
    rng = m.rng
    _trunk(L, m, -0.4, trunk[0], trunk[1], trunk[2], lean, seed + 1)
    nt = len(tiers)
    for i, (z0, z1, rad) in enumerate(tiers):
        t = i / max(1, nt - 1)
        off = Vector((lean[0] * (z0 / trunk[0]) ** 2, lean[1] * (z0 / trunk[0]) ** 2, 0.0))
        bm = _tier(z0, z1, rad, spikes, seed * 31 + i, droop=droop)
        L.xform(bm, at=off)
        base = greens[i % len(greens)]
        def paint(co, n, r, z0=z0, z1=z1, rad=rad, base=base, off=off):
            radial = min(1.0, Vector((co.x - off.x, co.y - off.y, 0)).length / rad)
            c = L.mix(L.shade(base, 0.72), L.mix(base, "leaf_light", 0.35), radial ** 1.5)
            if n.z < -0.2:                         # underside: darker
                c = L.shade(c, 0.7)
            return L.shade(c, 1.0 + L.hjit(co) * 0.1)
        m.add(m.root, bm, "leaves", paint, smooth=70)
    return m


def pine_a(L):
    # record: cones 3.0/3.4 at 3.1, 2.4/3.0 at 4.6, 1.6/2.6 at 6.0 (top 7.3); trunk 0.34
    m = pine(L, "pine_a", 71, (5.6, 0.18, 0.06),
             [(1.35, 2.9, 1.5), (2.3, 3.8, 1.3), (3.2, 4.7, 1.1), (4.1, 5.5, 0.9), (4.95, 6.3, 0.68), (5.8, 7.3, 0.45)],
             ["leaf_dark", "leaf_mid", "leaf_dark"], lean=(0.12, 0.05))
    m.bounds_vs("trunk vs pine_a_collision (capsule)", (0.4, 0.4, 3.2), (0, 0, 1.6), material="bark")
    return m


def pine_b(L):
    # record: cones 4.0/3.2 at 2.5 (rim 0.9) up to 1.3/1.8 at 6.0 (top 6.9); trunk 0.42
    m = pine(L, "pine_b", 72, (5.2, 0.22, 0.07),
             [(0.9, 2.5, 2.0), (1.8, 3.3, 1.75), (2.7, 4.1, 1.45), (3.6, 4.9, 1.15), (4.5, 5.8, 0.85), (5.4, 6.9, 0.55)],
             ["leaf_dark", L.shade("leaf_dark", 0.85), "leaf_mid"], lean=(-0.08, 0.1), spikes=14, droop=0.3)
    m.bounds_vs("trunk vs pine_b_collision (capsule)", (0.5, 0.5, 2.6), (0, 0, 1.3), material="bark")
    return m


def pine_c(L):
    # record: cones 2.0/2.2 at 1.6 (rim 0.5), 1.4/1.9 at 2.6 (top 3.55); trunk 0.22
    m = pine(L, "pine_c", 73, (2.6, 0.11, 0.04),
             [(0.45, 1.5, 1.0), (1.15, 2.25, 0.8), (1.85, 2.95, 0.58), (2.55, 3.55, 0.36)],
             ["leaf_mid", "leaf_light", "leaf_mid"], lean=(0.05, -0.06), spikes=11, droop=0.2)
    m.bounds_vs("trunk vs pine_c_collision (capsule)", (0.3, 0.3, 1.6), (0, 0, 0.8), material="bark")
    return m


MODELS = {"pine_a": pine_a, "pine_b": pine_b, "pine_c": pine_c}
