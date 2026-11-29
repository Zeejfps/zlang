# The sentinel: a hovering orb construct. A glow_cool core inside an iron cage of six ribs,
# brass pole caps and two tilted gyro rings. Origin at the base; the orb's centre at z = 0.25
# (col_sentinel: a 0.5 m sphere there).
#
# Nodes: sentinel (an empty root), core (the glowing orb: dull while dormant), shell (cage and
# rings).
import math
from mathutils import Vector

C = Vector((0.0, 0.0, 0.25))


def sentinel(L):
    m = L.Model("sentinel", seed=31)
    m.root.empty = True
    core = m.node("core", origin=tuple(C))
    shell = m.node("shell", origin=tuple(C))
    # core: a faceted orb, pale centre tone (the dull look when dormant is this albedo)
    orb = L.ico(0.155, subdiv=3)
    L.xform(orb, at=C)
    m.add(core, orb, "glow_cool", L.gradient_z(L.shade("glow_cool", 0.8), L.mix("glow_cool", "white", 0.5),
                                                C.z - 0.15, C.z + 0.15), smooth=35)
    # cage ribs: six meridians, flattened bands bulging out
    for k in range(6):
        a = math.pi * k / 6 * 2
        pts = []
        for i in range(9):
            t = -math.pi / 2 + math.pi * i / 8
            r = 0.205
            pts.append(Vector((math.cos(t) * r * math.cos(a), math.cos(t) * r * math.sin(a), math.sin(t) * r)) + C)
        rib = L.tube(pts, 0.011, segs=5, squash=0.45)
        m.add(shell, rib, "iron", L.gradient_z(L.shade("iron", 0.85), L.shade("iron", 1.2), C.z - 0.2, C.z + 0.2),
              smooth=50)
    # pole caps: brass, top and bottom, with a short spike
    for sz in (1, -1):
        cap = L.lathe([(0.0, 0.0), (0.06, 0.0), (0.058, 0.02), (0.035, 0.035), (0.012, 0.05), (0.0, 0.075)],
                      segs=12, cap_bottom=True, cap_top=False)
        L.xform(cap, at=(0, 0, 0.19 * sz), rot=L.euler(x=0 if sz > 0 else 180))
        L.xform(cap, at=C)
        m.add(shell, cap, "brass", L.gradient_z(L.shade("brass", 0.75), "brass", C.z - 0.25, C.z + 0.25), smooth=40)
    # equator band: a brass ring with six studs at the ribs
    band = L.tube([Vector((math.cos(2 * math.pi * i / 24) * 0.212, math.sin(2 * math.pi * i / 24) * 0.212, 0.0)) for i in range(24)],
                  0.011, segs=5, closed=True, squash=1.5)
    L.xform(band, at=C)
    m.add(shell, band, "brass", L.flat("brass"), smooth=50)
    for k in range(6):
        a = math.pi * k / 3
        stud = L.ico(0.018, subdiv=1)
        L.xform(stud, at=C + Vector((math.cos(a) * 0.226, math.sin(a) * 0.226, 0.0)))
        m.add(shell, stud, "iron", L.flat("iron"))
    # two gyro rings, tilted, around the cage (record: 0.62 m wide)
    for tilt, spin in ((22, 0), (-22, 90)):
        pts = [Vector((math.cos(2 * math.pi * i / 32) * 0.29, math.sin(2 * math.pi * i / 32) * 0.29, 0.0)) for i in range(32)]
        ring = L.tube(pts, 0.0085, segs=6, closed=True, squash=1.4)
        L.xform(ring, rot=L.euler(x=tilt, z=spin))
        L.xform(ring, at=C)
        m.add(shell, ring, "iron", L.varied(L.shade("iron", 1.1), 0.06), smooth=50)
    m.bounds_vs("vs col_sentinel", (0.5, 0.5, 0.5), tuple(C))
    m.view("close", (0.9, -0.6, 0.5), tuple(C), 50)
    return m


MODELS = {"sentinel": sentinel}
