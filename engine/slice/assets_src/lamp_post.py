# A path lamp post: a hewn timber post on a stone foot, an arm with a knee brace, and a small
# storm lantern (lantern.cage at 1.15 scale) hanging from a hook at x = 0.42. The record's light
# sits at (0.42, 0, 2.2), inside the lamp's glow core.
#
# Nodes: lamp_post (post, foot, arm, lamp body), glow (the lamp's emissive core).
import math
from mathutils import Vector
import lantern


def lamp_post(L):
    m = L.Model("lamp_post", seed=41)
    r = m.rng
    # stone foot: four chunky stones round the post's base
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.4
        st = L.faceted_rock((0.2 + r.uniform(0, 0.06), 0.16 + r.uniform(0, 0.05), 0.16 + r.uniform(0, 0.05)),
                            seed=400 + k, subdiv=1, rough=0.12)
        L.xform(st, at=(math.cos(a) * 0.13, math.sin(a) * 0.13, 0.05), rot=L.euler(z=math.degrees(a)))
        m.add(m.root, st, "rock", L.rock_paint("rock", moss="moss", moss_from=0.6, z0=-0.05, z1=0.15, seed=k))
    # post: hewn timber, slightly tapered, chamfered
    post = L.box((0.14, 0.14, 2.64), bevel=0.018, jitter=0.006, rng=r, taper=(0.9, 0.9))
    L.xform(post, at=(0, 0, 1.3), rot=L.euler(z=4))
    m.add(m.root, post, "wood_dark", L.wood_paint("wood_dark", worn="wood", base_dark=0.3, z0=0.0, z1=1.2))
    # post cap
    cap = L.box((0.17, 0.17, 0.04), bevel=0.01, taper=(0.75, 0.75))
    L.xform(cap, at=(0, 0, 2.64))
    m.add(m.root, cap, "wood_dark", L.wood_paint("wood_dark", worn="wood"))
    # arm and brace
    arm = L.plank(0.56, 0.085, 0.085, bevel=0.012, rng=r, end_jitter=0.01)
    L.xform(arm, at=(0.22, 0, 2.55))
    m.add(m.root, arm, "wood_dark", L.wood_paint("wood_dark", worn="wood"))
    p0, p1 = Vector((0.06, 0, 2.22)), Vector((0.3, 0, 2.51))
    d = p1 - p0
    brace = L.plank(d.length + 0.04, 0.06, 0.06, bevel=0.01, rng=r, end_jitter=0.0)
    L.xform(brace, at=(p0 + p1) / 2, rot=L.euler(y=-math.degrees(math.atan2(d.z, d.x))))
    m.add(m.root, brace, "wood_dark", L.wood_paint("wood_dark", worn="wood"))
    # iron strap round the arm-post joint and a hook under the arm's end
    strap = L.box((0.155, 0.16, 0.03))
    L.xform(strap, at=(0.0, 0, 2.55))
    m.add(m.root, strap, "iron", L.flat("iron"))
    hook = L.tube([Vector((0.42, 0, 2.51)), Vector((0.42, 0, 2.47)), Vector((0.425, 0, 2.445)), Vector((0.44, 0, 2.43))],
                  0.006, segs=6)
    m.add(m.root, hook, "iron", L.flat("iron"), smooth=60)
    ring = L.tube([Vector((0.42 + math.cos(2 * math.pi * i / 10) * 0.018, 0, 2.43 + math.sin(2 * math.pi * i / 10) * 0.018))
                   for i in range(10)], 0.004, segs=5, closed=True)
    m.add(m.root, ring, "iron", L.flat("iron"), smooth=60)
    # the lamp
    glow = m.node("glow", origin=(0.42, 0.0, 2.2))
    lantern.cage(L, m, m.root, (0.42, 0.0, 2.075), 1.15, glow_node=glow, glow_mat="glow_warm")
    m.bounds_vs("whole model vs col_lamp_post (the post)", (0.2, 0.2, 2.6), (0, 0, 1.3))
    return m


MODELS = {"lamp_post": lamp_post}
