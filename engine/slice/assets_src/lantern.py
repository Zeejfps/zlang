# Mara's lantern: a square storm lantern. Round iron foot, four corner posts, glass panes with
# guard wires, a pyramid cap with a brass vent, a bail handle. The player carries it at 0.55
# scale close to the camera, so edges are bevelled and the round parts have enough segments.
#
# Nodes: lantern (body, glass), flame (emissive core: the game dims or lights it), handle (the
# bail), socket_handle (an empty where the hand holds it; extras {"socket": "hand"}).
import math
from mathutils import Vector


def cage(L, m, node, at, scale, glow_node=None, glow_mat="flame", seed=0):
    """The lantern body, shared with the lamp post's hanging lamp. `at` is the foot's centre,
    `scale` multiplies every size. Returns the cap's top height (model space)."""
    s = scale
    ax, ay, az = at
    r = m.rng
    def P(x, y, z):
        return (ax + x * s, ay + y * s, az + z * s)
    # foot: round, stepped
    foot = L.lathe([(0.0, 0.0), (0.084, 0.0), (0.09, 0.006), (0.09, 0.018), (0.083, 0.026),
                    (0.078, 0.034), (0.0, 0.034)], segs=20, cap_bottom=False, cap_top=False)
    L.xform(foot, at=P(0, 0, 0), scale=(s, s, s))
    m.add(node, foot, "iron", L.gradient_z(L.shade("iron", 0.8), "iron", az, az + 0.034 * s), smooth=40)
    band = L.lathe([(0.0905, 0.008), (0.0925, 0.01), (0.0925, 0.016), (0.0905, 0.018)], segs=20,
                   cap_bottom=False, cap_top=False)
    L.xform(band, at=P(0, 0, 0), scale=(s, s, s))
    m.add(node, band, "brass", L.flat("brass"), smooth=50)
    # burner and wick
    burner = L.lathe([(0.0, 0.034), (0.022, 0.034), (0.022, 0.05), (0.012, 0.058), (0.0, 0.058)],
                     segs=10, cap_bottom=False, cap_top=False)
    L.xform(burner, at=P(0, 0, 0), scale=(s, s, s))
    m.add(node, burner, "brass", L.flat("brass"), smooth=40)
    # posts
    pz0, pz1 = 0.032, 0.218
    for sx in (-1, 1):
        for sy in (-1, 1):
            post = L.box((0.014, 0.014, pz1 - pz0), bevel=0.003)
            L.xform(post, at=P(sx * 0.068, sy * 0.068, (pz0 + pz1) / 2), scale=(s, s, s))
            m.add(node, post, "iron", L.varied("iron", 0.08))
    # square frames, bottom and top
    for z in (0.038, 0.212):
        for k in range(4):
            bar = L.box((0.15, 0.012, 0.01))
            L.xform(bar, at=(0, 0.068, z))
            L.xform(bar, rot=L.euler(z=90 * k))
            L.xform(bar, at=P(0, 0, 0), scale=(s, s, s))
            m.add(node, bar, "iron", L.varied("iron", 0.08))
    # glass panes and guard wires
    for k in range(4):
        pane = L.box((0.124, 0.003, 0.168))
        L.xform(pane, at=(0, 0.066, 0.125), rot=None)
        L.xform(pane, rot=L.euler(z=90 * k))
        L.xform(pane, at=P(0, 0, 0), scale=(s, s, s))
        m.add(node, pane, "glass", L.flat("glass"))
        for z in (0.09, 0.16):
            wire = L.tube([Vector((-0.068, 0.0755, z)), Vector((0.0, 0.079, z)), Vector((0.068, 0.0755, z))],
                          0.0022, segs=5)
            L.xform(wire, rot=L.euler(z=90 * k))
            L.xform(wire, at=P(0, 0, 0), scale=(s, s, s))
            m.add(node, wire, "iron", L.flat("iron"), smooth=60)
    # cap: a four-sided pyramid (lathe with 4 segments turned 45 degrees), then a brass vent
    cap = L.lathe([(0.0, 0.214), (0.108, 0.214), (0.108, 0.222), (0.05, 0.262), (0.028, 0.268), (0.0, 0.268)],
                  segs=4, phase=math.pi / 4, cap_bottom=False, cap_top=False)
    L.xform(cap, at=P(0, 0, 0), scale=(s, s, s))
    m.add(node, cap, "iron", L.gradient_z("iron", L.shade("iron", 1.25), az + 0.214 * s, az + 0.268 * s))
    vent = L.lathe([(0.0, 0.264), (0.026, 0.264), (0.026, 0.278), (0.033, 0.282), (0.03, 0.288), (0.012, 0.292), (0.0, 0.292)],
                   segs=16, cap_bottom=False, cap_top=False)
    L.xform(vent, at=P(0, 0, 0), scale=(s, s, s))
    m.add(node, vent, "brass", L.gradient_z(L.shade("brass", 0.75), "brass", az + 0.264 * s, az + 0.292 * s), smooth=45)
    if glow_node is not None:
        if glow_mat == "flame":
            fl = L.flame_tongue(0.075, 0.016, seed=seed, segs=10, rings=7, twist=0.8, lobes=2)
            L.xform(fl, at=P(0, 0, 0.056), scale=(s, s, s))
            m.add(glow_node, fl, "flame", L.gradient_z("flame", "flame_core", az + 0.056 * s, az + 0.1 * s), smooth=80)
        else:
            core = L.lathe([(0.0, 0.07), (0.03, 0.075), (0.042, 0.11), (0.042, 0.15), (0.03, 0.18), (0.0, 0.186)],
                           segs=16, cap_bottom=False, cap_top=False)
            L.xform(core, at=P(0, 0, 0), scale=(s, s, s))
            m.add(glow_node, core, glow_mat, L.flat(glow_mat), smooth=70)
    return az + 0.292 * s


def lantern(L):
    m = L.Model("lantern", seed=21)
    flame = m.node("flame", origin=(0, 0, 0.056))
    top = cage(L, m, m.root, (0, 0, 0), 1.0, glow_node=flame, glow_mat="flame", seed=5)
    # bail handle: pivots on the vent's sides, an arc over the top with a rolled grip
    handle = m.node("handle", origin=(0, 0, 0.27))
    pts = []
    for i in range(13):
        a = math.pi * i / 12
        pts.append(Vector((0.0, math.cos(a) * 0.058, 0.27 + math.sin(a) * 0.045)))
    h = L.tube(pts, 0.0035, segs=8)
    m.add(handle, h, "iron", L.flat("iron"), smooth=60)
    for sy in (-1, 1):
        lug = L.lathe([(0.0, -0.004), (0.009, -0.004), (0.009, 0.004), (0.0, 0.004)], segs=10, cap_bottom=False, cap_top=False)
        L.xform(lug, at=(0, sy * 0.058, 0.27), rot=L.euler(x=90))
        m.add(handle, lug, "brass", L.flat("brass"), smooth=50)
    grip = L.tube([Vector((0, -0.018, 0.315)), Vector((0, 0.018, 0.315))], 0.0065, segs=8)
    m.add(handle, grip, "wood_dark", L.flat("wood_dark"), smooth=60)
    m.node("socket_handle", origin=(0, 0, 0.315), parent=handle, empty=True,
           props={"socket": "hand"})
    m.probe("foot", (0.03, 0.02, -1.0), (0, 0, 1), 0.0)
    m.bounds_vs("vs col_lantern", (0.18, 0.18, 0.32), (0, 0, 0.16))
    m.view("close", (0.42, -0.26, 0.26), (0.0, 0.0, 0.15), 50)
    return m


MODELS = {"lantern": lantern}
