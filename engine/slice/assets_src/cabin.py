# The outpost cabin (mesh_cabin / col_cabin): 6 m x 5 m, walls 2.6 m, door gap 1.2 m x 2.1 m in
# the +X wall, a 30 degree pitched roof with its ridge along X, a stone chimney.
#
# Built as a log cabin on the record's wall boxes: each wall is a stack of logs whose depth is
# the wall's 0.2 m, so the logs' inner faces touch the collision planes and never stand inside
# the room (the seams between logs recess). Logs cross past the corners by 8 cm, alternating
# courses. Plank floor with its top at z = 0.1 (the step the player walks over), board gables
# under the roof, shingles on two roof decks laid on the record's roof slabs, glass windows in
# the side walls, a timber door frame. Nodes: cabin (one mesh).
import math
import random
import bmesh
from mathutils import Vector

ROOF_T = math.tan(math.radians(30))
PITCH = 0.26                         # log course height
COURSES = 10                         # 10 x 0.26 = 2.6 m
DOOR_Y, DOOR_Z = 0.6, 2.1
WIN_X, WIN_Z = (0.25, 1.35), (1.0, 1.8)  # side-wall windows (both sides)


def roof_underside(y):
    """The record's roof slabs' underside height at |y| (centre plane through (1.4, 3.41))."""
    return 3.41 - ROOF_T * (abs(y) - 1.4) - 0.075 / math.cos(math.radians(30))


def log(L, m, p0, p1, depth_axis, seed):
    """A log between p0 and p1 (along X or Y), 0.2 deep across the wall, ~0.28 tall."""
    rng = random.Random(seed)
    d = p1 - p0
    n = 4
    pts = [p0 + d * (i / n) + Vector((0, 0, rng.uniform(-0.006, 0.006))) for i in range(n + 1)]
    radii = [0.142 * rng.uniform(0.96, 1.02) for _ in pts]
    bm = L.tube(pts, radii, segs=8, cap_start=True, cap_end=True)
    # squash the cross-section across the wall to 0.2 m: scale the depth axis about the axis line
    ax = 0 if depth_axis == "x" else 1
    c = p0[ax]
    for v in bm.verts:
        v.co[ax] = c + (v.co[ax] - c) * (0.1 / 0.142)
    bm.normal_update()
    axis = d.normalized()
    tone = L.shade("wood", 0.88 + 0.2 * rng.random())
    def paint(co, nrm, r):
        if abs(nrm.dot(axis)) > 0.8:            # end grain
            return L.shade(L.mix("wood_light", tone, 0.3), 1.0 + L.hjit(co) * 0.06)
        k = 0.82 + 0.18 * max(0.0, nrm.z)         # tops of logs lighter (worn), undersides darker
        return L.shade(tone, k + L.hjit(co) * 0.06)
    m.add(m.root, bm, "wood", paint, smooth=50)


def wall_logs(L, m, along, fixed, lo, hi, z, depth_axis, gaps, seed):
    """Logs along `along` ('x' or 'y') from lo to hi at the other coordinate `fixed`, height z,
    skipping the intervals in `gaps` (each (a, b) along the wall)."""
    segs = [(lo, hi)]
    for a, b in gaps:
        out = []
        for s0, s1 in segs:
            if b <= s0 or a >= s1:
                out.append((s0, s1))
                continue
            if a > s0:
                out.append((s0, a))
            if b < s1:
                out.append((b, s1))
        segs = out
    for i, (s0, s1) in enumerate(segs):
        if s1 - s0 < 0.05:
            continue
        if along == "x":
            p0, p1 = Vector((s0, fixed, z)), Vector((s1, fixed, z))
        else:
            p0, p1 = Vector((fixed, s0, z)), Vector((fixed, s1, z))
        log(L, m, p0, p1, depth_axis, seed * 7 + i)


def board_x(x0, x1, y0, y1, z0, ztop0, ztop1):
    """A board in a gable (x0..x1 thick), y0..y1 wide, from z0 up to a sloped top."""
    bm = bmesh.new()
    pts = [(y0, z0), (y1, z0), (y1, ztop1), (y0, ztop0)]
    lo = [bm.verts.new((x0, y, z)) for y, z in pts]
    hi = [bm.verts.new((x1, y, z)) for y, z in pts]
    bm.faces.new(list(reversed(lo)))
    bm.faces.new(hi)
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def cabin(L):
    m = L.Model("cabin", seed=61)
    r = m.rng
    wp = lambda c, **k: L.wood_paint(c, **k)
    # ---- floor: planks along X, tops exactly at 0.1
    n = 20
    w = 5.0 / n
    for i in range(n):
        y = -2.5 + w / 2 + i * w
        bm = L.plank(5.96, w - 0.008, 0.1, bevel=0.01, rng=r, end_jitter=0.0, jitter=0.0)
        L.xform(bm, at=(0.0, y, 0.05))
        m.add(m.root, bm, "wood", wp(L.shade(L.mix("wood", "wood_dark", 0.35), 0.85 + 0.25 * r.random())))
    # ---- walls: courses of logs; side walls (along X) at z = (i + 0.5) * PITCH, end walls
    # offset half a course so the corners interlock
    over = 0.08
    for i in range(COURSES):
        z = (i + 0.5) * PITCH
        for sy in (-1, 1):
            gaps = []
            if z + 0.13 > WIN_Z[0] and z - 0.13 < WIN_Z[1]:
                gaps = [WIN_X]
            wall_logs(L, m, "x", sy * 2.4, -3.0 - over, 3.0 + over, z, "y", gaps, seed=100 + i * 2 + (sy > 0))
    for i in range(COURSES):
        z = i * PITCH + PITCH if i < COURSES - 1 else None
        if z is None:
            continue
        # back wall (x = -2.9)
        wall_logs(L, m, "y", -2.9, -2.5 - over, 2.5 + over, z, "x", [], seed=300 + i)
        # front wall (x = 2.9) with the door gap below the lintel
        gaps = [(-DOOR_Y, DOOR_Y)] if z - 0.13 < DOOR_Z else []
        wall_logs(L, m, "y", 2.9, -2.5 - over, 2.5 + over, z, "x", gaps, seed=400 + i)
    # bottom sill logs on the end walls (half course) and the top plate on the end walls
    for xw in (-2.9, 2.9):
        gaps = [(-DOOR_Y, DOOR_Y)] if xw > 0 else []
        for s0, s1 in ((-2.5, 2.5),):
            pass
        sill = L.box((0.2, 5.0, 0.13), bevel=0.02)
        if xw > 0:
            for ya, yb in ((-2.5, -DOOR_Y), (DOOR_Y, 2.5)):
                b = L.box((0.2, yb - ya, 0.13), bevel=0.02)
                L.xform(b, at=(xw, (ya + yb) / 2, 0.065))
                m.add(m.root, b, "wood_dark", wp("wood_dark", worn="wood"))
        else:
            L.xform(sill, at=(xw, 0.0, 0.065))
            m.add(m.root, sill, "wood_dark", wp("wood_dark", worn="wood"))
        plate = L.box((0.2, 5.0, 0.13), bevel=0.02)
        L.xform(plate, at=(xw, 0.0, 2.6 - 0.065))
        m.add(m.root, plate, "wood_dark", wp("wood_dark", worn="wood"))
    # ---- door frame (record: posts 0.26 x 0.12 x 2.2 at y = +-0.66, lintel at z = 2.16)
    for sy in (-1, 1):
        post = L.box((0.26, 0.12, 2.2), bevel=0.015, jitter=0.004, rng=r)
        L.xform(post, at=(3.0, sy * 0.66, 1.1))
        m.add(m.root, post, "wood_dark", wp("wood_dark", worn="wood", base_dark=0.2, z1=1.0))
    lintel = L.box((0.26, 1.44, 0.12), bevel=0.015, jitter=0.004, rng=r)
    L.xform(lintel, at=(3.0, 0.0, 2.16))
    m.add(m.root, lintel, "wood_dark", wp("wood_dark", worn="wood"))
    # threshold board, flush with the floor
    th = L.plank(0.26, 1.2, 0.1, bevel=0.01, rng=r, end_jitter=0.0, jitter=0.0)
    L.xform(th, at=(2.9, 0.0, 0.05))
    m.add(m.root, th, "wood_dark", wp("wood_dark", worn="wood"))
    # ---- windows: frame, cross, sill and two glass panes per side
    for sy in (-1, 1):
        x0, x1 = WIN_X
        z0, z1 = WIN_Z
        xc, zc = (x0 + x1) / 2, (z0 + z1) / 2
        for (sx, sz, px, pz) in ((x1 - x0, 0.1, xc, z0 + 0.05), (x1 - x0, 0.1, xc, z1 - 0.05),
                                 (0.1, z1 - z0, x0 + 0.05, zc), (0.1, z1 - z0, x1 - 0.05, zc),
                                 (0.05, z1 - z0 - 0.2, xc, zc), (x1 - x0 - 0.2, 0.05, xc, zc)):
            b = L.box((sx, 0.2, sz), bevel=0.012)
            L.xform(b, at=(px, sy * 2.4, pz))
            m.add(m.root, b, "wood_dark", wp("wood_dark", worn="wood"))
        sill = L.box((x1 - x0 + 0.2, 0.3, 0.06), bevel=0.012)
        L.xform(sill, at=(xc, sy * 2.42, z0 - 0.03))
        m.add(m.root, sill, "wood_dark", wp("wood_dark", worn="wood"))
        glass = L.box((x1 - x0 - 0.2, 0.012, z1 - z0 - 0.2))
        L.xform(glass, at=(xc, sy * 2.4, zc))
        m.add(m.root, glass, "glass", L.flat("glass"))
    # ---- gables: vertical boards from the wall top to the roof's underside
    for xw in (-2.9, 2.9):
        nb = 22
        bw = 5.0 / nb
        for i in range(nb):
            y0 = -2.5 + i * bw + 0.001
            y1 = y0 + bw - 0.002
            t0, t1 = roof_underside(y0), roof_underside(y1)
            if (y0 < 0 < y1):
                t0 = t1 = roof_underside(0.0)
            bm = board_x(xw - 0.09, xw + 0.09, y0, y1, 2.6, t0 - 0.01, t1 - 0.01)
            m.add(m.root, bm, "wood", wp(L.shade(L.mix("wood", "wood_grey", 0.4), 0.8 + 0.25 * r.random()), worn="wood_light"))
        # a batten along each roof edge on the gable
        for sy in (-1, 1):
            yb, ya = 2.55, 0.0
            p0 = Vector((xw + 0.04 * (1 if xw > 0 else -1), sy * yb, roof_underside(yb) - 0.04))
            p1 = Vector((xw + 0.04 * (1 if xw > 0 else -1), sy * 0.02, roof_underside(0.0) - 0.04))
            dv = p1 - p0
            bt = L.plank(dv.length, 0.12, 0.05, bevel=0.01, rng=r, end_jitter=0.0)
            ang = math.degrees(math.atan2(dv.z, abs(dv.y)))
            L.xform(bt, rot=L.euler(z=90))
            L.xform(bt, rot=L.euler(x=ang * (-1 if sy > 0 else 1)))
            L.xform(bt, at=(p0 + p1) / 2)
            m.add(m.root, bt, "wood_dark", wp("wood_dark", worn="wood"))
    # ---- roof: the record's two slabs as decks, shingle rows on top, a ridge beam
    for sy in (-1, 1):
        q = L.quat((0.9659, -0.2588 * sy, 0.0, 0.0))
        deck = L.box((6.6, 3.3, 0.15), bevel=0.02)
        L.xform(deck, at=(0.0, 1.4 * sy, 3.41), rot=q)
        m.add(m.root, deck, "wood_dark", wp("wood_dark", worn="wood_dark"))
        # shingles: rows from the eave (local y = +1.65 * sy) up to the ridge, overlapping
        rows = 10
        expo = 3.3 / rows
        for row in range(rows):
            ly = (1.65 - expo * (row + 0.5)) * sy
            x = -3.3
            k = 0
            while x < 3.3 - 0.05:
                wdt = min(3.3 - x, r.uniform(0.3, 0.45))
                sh = L.box((wdt - 0.02, expo + 0.1, 0.035), jitter=0.006, rng=r)
                L.xform(sh, at=(x + wdt / 2, ly - 0.03 * sy, 0.075 + 0.02 + 0.01 * (row % 2)),
                        rot=L.quat((0.9986, 0.0523 * sy, 0.0, 0.0)))
                L.xform(sh, at=(0.0, 1.4 * sy, 3.41), rot=q)
                tone = L.shade(L.mix("wood_dark", "wood_grey", 0.35), 0.8 + 0.35 * r.random())
                m.add(m.root, sh, "wood_dark", L.varied(tone, 0.05))
                x += wdt
                k += 1
    ridge = L.box((6.7, 0.24, 0.22), bevel=0.03, jitter=0.01, rng=r)
    L.xform(ridge, at=(0.0, 0.0, 4.28))
    m.add(m.root, ridge, "wood_dark", wp("wood_dark", worn="wood"))
    # ---- chimney: coursed stones round the record's 0.5 x 0.5 stack, with a cap stone
    # The stack starts on the roof deck, never below it: inside, a stack hanging under the roof
    # read as a block floating in the attic (seen in the game). The first course is two stones
    # split across the slope, each from the deck's underside at its uphill edge (so none pokes
    # into the room) to a level course above the deck's top.
    cx, cy = -2.2, 1.3
    zc = roof_underside(cy - 0.25) + 0.175 + 0.03
    for py in (cy - 0.125, cy + 0.125):
        z0 = roof_underside(py - 0.125)
        st = L.box((0.52, 0.25, zc - z0), bevel=0.025, jitter=0.015, rng=r)
        L.xform(st, at=(cx, py, (z0 + zc) / 2))
        m.add(m.root, st, "rock", L.rock_paint("rock_warm", dark="rock_dark", z0=2.8, z1=4.9, seed=99, freq=5.0))
    course = 1
    while zc < 4.85:
        h = r.uniform(0.17, 0.22)
        if course % 2 == 0:
            parts = [((0.52, 0.25), (cx, cy - 0.125)), ((0.52, 0.25), (cx, cy + 0.125))]
        else:
            parts = [((0.25, 0.52), (cx - 0.125, cy)), ((0.25, 0.52), (cx + 0.125, cy))]
        for (sx, syy), (px, py) in parts:
            st = L.box((sx, syy, h), bevel=0.025, jitter=0.015, rng=r)
            L.xform(st, at=(px, py, zc + h / 2))
            m.add(m.root, st, "rock", L.rock_paint("rock_warm", dark="rock_dark", z0=2.8, z1=4.9, seed=course, freq=5.0))
        zc += h
        course += 1
    capst = L.box((0.62, 0.62, 0.08), bevel=0.02, jitter=0.01, rng=r)
    L.xform(capst, at=(cx, cy, zc + 0.04))
    m.add(m.root, capst, "rock", L.flat(L.shade("rock_dark", 0.8)))
    # ---- checks against col_cabin
    for p in ((0.0, 0.1), (-2.0, 1.38), (2.0, -1.8), (2.5, 0.12)):
        m.probe(f"floor top at {p}", (p[0], p[1], 1.0), (0, 0, -1), 0.1)
    zl = 5.5 * PITCH                             # a side-wall log centre
    ze = 5 * PITCH                               # an end-wall log centre
    m.probe("back wall inner face", (0.0, -1.0, ze), (-1, 0, 0), -2.8, tol=0.02, kind="wall")
    m.probe("+Y wall inner face", (-1.5, 0.0, zl), (0, 1, 0), 2.3, tol=0.02, kind="wall")
    m.probe("-Y wall inner face", (-1.5, 0.0, zl), (0, -1, 0), -2.3, tol=0.02, kind="wall")
    m.probe("front wall inner face beside the door", (0.0, -1.5, ze), (1, 0, 0), 2.8, tol=0.02, kind="wall")
    for y, z in ((0.0, 1.0), (0.5, 2.0), (-0.5, 2.0), (0.55, 0.2), (-0.55, 0.2)):
        m.probe(f"doorway clear at y={y} z={z}", (2.0, y, z), (1, 0, 0), None)
    m.probe("roof underside", (0.0, 1.4, 2.0), (0, 0, 1), roof_underside(1.4), tol=0.02, kind="roof")
    m.bounds_vs("vs col_cabin", (6.6, 5.0, 4.35), (0, 0, 2.175))
    m.view("interior", (-2.3, -1.7, 1.6), (2.9, 0.6, 1.1), 22)
    m.view("door", (7.0, 2.5, 1.8), (2.9, 0.0, 1.2), 35)
    return m


MODELS = {"cabin": cabin}
