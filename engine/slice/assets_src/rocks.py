# Scatter rocks (content/terrain/scatter_defs.rec): rock_a a low boulder with a smaller one
# leaning on it, rock_b a broken slab in three pieces, rock_c a tall standing stone. Faceted,
# noise-pushed icospheres with planar cuts; moss on the up-facing faces. Each reaches below z = 0
# so it sits in sloping ground. Their tops are kept near their collision box's top, so a player
# standing on one stands on what they see.
from mathutils import Vector


def _rock(L, m, size, at, rot, seed, subdiv=3, tone="rock", moss=True):
    bm = L.faceted_rock(size, seed=seed, subdiv=subdiv, rough=0.16)
    L.xform(bm, at=at, rot=rot)
    paint = L.rock_paint(tone, moss="moss" if moss else None, moss_from=0.8, dark="rock_dark",
                         z0=-0.2, z1=at[2] + size[2] / 2, seed=seed, freq=1.3)
    m.add(m.root, bm, "rock", paint)


def rock_a(L):
    m = L.Model("rock_a", seed=81)
    # collision: box 2.4 x 1.8 x 0.9 at (0.3, 0.2, 0.3): top 0.75
    _rock(L, m, (2.3, 1.75, 1.25), (0.0, 0.0, 0.12), (0.98, 0.05, 0.12, 0.15), seed=811)
    _rock(L, m, (1.2, 1.0, 0.85), (0.95, 0.55, 0.08), (0.92, 0.2, -0.1, 0.32), seed=812, subdiv=2, tone="rock_warm")
    m.probe("top vs collision top", (0.0, 0.0, 3.0), (0, 0, -1), 0.75, tol=0.08, kind="stand-on")
    m.bounds_vs("vs rock_a_collision", (2.4, 1.8, 0.9), (0.3, 0.2, 0.3))
    return m


def rock_b(L):
    m = L.Model("rock_b", seed=82)
    # collision: box 2.4 x 1.6 x 0.8 at (0.2, 0, 0.3): top 0.7
    bm = L.faceted_rock((1.55, 1.25, 0.95), seed=821, subdiv=3, rough=0.1)
    # a slab: flatten the top into a broken plane
    for v in bm.verts:
        if v.co.z > 0.25:
            v.co.z = 0.25 + (v.co.z - 0.25) * 0.25
    bm.normal_update()
    L.xform(bm, at=(0.0, 0.0, 0.42), rot=(0.98, 0.06, 0.05, 0.2))
    m.add(m.root, bm, "rock", L.rock_paint("rock_warm", moss="moss", moss_from=0.7, dark="rock_dark", z0=-0.2, z1=0.75, seed=821, freq=1.3))
    _rock(L, m, (1.0, 0.8, 0.7), (0.9, -0.4, 0.15), (0.87, -0.15, 0.22, 0.42), seed=822, subdiv=2, tone="rock_warm")
    _rock(L, m, (0.6, 0.5, 0.42), (-0.75, 0.6, 0.05), (0.9, 0.3, 0.2, -0.25), seed=823, subdiv=2, moss=False)
    m.probe("top vs collision top", (0.0, 0.0, 3.0), (0, 0, -1), 0.7, tol=0.08, kind="stand-on")
    m.bounds_vs("vs rock_b_collision", (2.4, 1.6, 0.8), (0.2, 0.0, 0.3))
    return m


def rock_c(L):
    m = L.Model("rock_c", seed=83)
    # collision: box 1.2 x 0.95 x 1.9 at (0, 0, 0.8): top 1.75
    bm = L.faceted_rock((1.3, 1.02, 2.5), seed=831, subdiv=3, rough=0.1, cuts=11, cut_depth=(0.2, 0.34),
                         flat_bottom=-0.8)
    # broader at the foot, narrowing to the top: it stands, it doesn't balance on a point
    for v in bm.verts:
        t = min(1.0, max(0.0, (v.co.z + 1.25) / 2.5))
        k = 1.15 - 0.33 * t
        v.co.x *= k
        v.co.y *= k
    bm.normal_update()
    L.xform(bm, at=(0.0, 0.0, 0.76), rot=(0.99, 0.08, -0.06, 0.1))
    m.add(m.root, bm, "rock", L.rock_paint("rock", moss="moss", moss_from=0.7, dark="rock_dark", z0=-0.3, z1=1.8, seed=831, freq=1.1))
    m.probe("top vs collision top", (0.05, 0.0, 4.0), (0, 0, -1), 1.75, tol=0.1, kind="stand-on")
    m.bounds_vs("vs rock_c_collision", (1.2, 0.95, 1.9), (0.0, 0.0, 0.8))
    return m


MODELS = {"rock_a": rock_a, "rock_b": rock_b, "rock_c": rock_c}
