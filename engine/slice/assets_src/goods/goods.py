"""Trade goods. Metres, Z up, +X front; only chest/lid is articulated.

Construction and painters follow props.py. Every cloth shell, patch, strap and
rope is closed; all variation is seeded shape or per-piece albedo, never light.
"""
import math
import random
import bmesh
from mathutils import Vector


LINEN = (0.74, 0.665, 0.515)


def plank(L, m, node, size, at, rot=(0, 0, 0), dark=False, ends=0.006):
    bm = L.plank(*size, bevel=0.008, rng=m.rng, end_jitter=ends, jitter=0.002)
    L.xform(bm, at=at, rot=L.euler(*rot))
    mat = "wood_dark" if dark else "wood"
    tone = L.shade(mat, m.rng.uniform(0.92, 1.08))
    m.add(node, bm, mat, L.wood_paint(tone, worn="wood" if dark else "wood_light",
                                    base_dark=0.10, z0=0, z1=0.25))


def solid(L, m, node, size, at, mat, bevel=0.006, rot=(0, 0, 0)):
    bm = L.box(size, bevel=bevel)
    L.xform(bm, at=at, rot=L.euler(*rot))
    m.add(node, bm, mat, L.flat(mat))


def sack(L, m, at=(0, 0, 0), rot=(0, 0, 0), length=0.62,
         width=0.45, depth=0.38, seed=1, tone=LINEN, patch=True, lying=False):
    """A broad-bottomed sewn bag with shoulder folds, pinched neck and flared hem.

    The local axis is Z. A deterministic low-frequency lobe and a bent centre
    line give each filled sack a different weight distribution. The patch is
    sampled from the shell's own rings, then raised exactly 1 cm.
    """
    if lying:
        return pillow_sack(L, m, at, rot, length, width, depth, seed, tone, patch)
    rng = random.Random(seed)
    phase = rng.uniform(-1.5, 1.5)
    lean = rng.uniform(0.025, 0.047)
    segs = 16
    profile = [(0.62, 0), (0.91, .045), (1.0, .14), (.98, .27),
               (.85, .39), (.56, .47), (.235, .515), (.23, .54),
               (.39, .585), (.46, .62)]
    rings = []
    for i, (rad, z) in enumerate(profile):
        row = []
        t = z / .62
        for j in range(segs):
            a = j * math.tau / segs
            fold = (0.045 if i < 4 else 0.13) * math.cos(4 * a + phase + t)
            k = 1 + 0.045 * math.sin(3 * a + phase) + fold
            x = width / 2 * rad * k * math.cos(a) + lean * t * t
            y = depth / 2 * rad * k * math.sin(a) - .018 * t * t
            zz = z * length / .62
            if i not in (0, 9):
                zz += .010 * math.sin(2 * a + phase) * math.sin(math.pi * t)
            if i == 9:
                zz -= .012 * (1 + math.sin(3 * a + phase))
            row.append(Vector((x, y, zz)))
        rings.append(row)
    # Keep the briefed standing footprint exact without flattening its lobes.
    xs = [p.x for row in rings for p in row]
    ys = [p.y for row in rings for p in row]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    sx, sy = width / (max(xs) - min(xs)), depth / (max(ys) - min(ys))
    for row in rings:
        for p in row:
            p.x = (p.x - cx) * sx
            p.y = (p.y - cy) * sy

    def add(bm, mat, color, smooth=65):
        L.xform(bm, at=at, rot=L.euler(*rot))
        m.add(m.root, bm, mat, L.flat(color), smooth=smooth)

    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in row] for row in rings]
    for i in range(len(vs) - 1):
        for j in range(segs):
            k = (j + 1) % segs
            bm.faces.new((vs[i][j], vs[i][k], vs[i + 1][k], vs[i + 1][j]))
    bm.faces.new(list(reversed(vs[0])))
    # A shallow closed inset makes the gathered mouth read as folded cloth.
    mouth = bm.verts.new(sum(rings[-1], Vector()) / segs - Vector((0, 0, .028)))
    for j in range(segs):
        bm.faces.new((vs[-1][j], vs[-1][(j + 1) % segs], mouth))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    add(bm, "cloth", tone)

    neck = [(rings[6][j] + rings[7][j]) / 2 for j in range(segs)]
    nc = sum(neck, Vector()) / segs
    cord = [nc + (p - nc) * 1.07 for p in neck]
    add(L.tube(cord, .0125, segs=6, closed=True), "rope", "rope")
    knot_at = cord[0] + Vector((.008, 0, 0))
    knot = L.ico(.021, subdiv=1)
    L.xform(knot, at=knot_at, scale=(1, 1.15, .8))
    add(knot, "rope", "rope")
    for sign in (-1, 1):
        points = [knot_at, knot_at + Vector((.012, sign * .025, -.027)),
                  knot_at + Vector((.006, sign * .044, -.066))]
        add(L.tube(points, .0125, segs=6), "rope", "rope")

    if patch:
        bm = bmesh.new()
        front, back = [], []
        for i in (2, 3, 4):
            front.append([bm.verts.new(rings[i][j % segs] + Vector((.010, 0, 0)))
                          for j in (-1, 0, 1)])
            back.append([bm.verts.new(rings[i][j % segs] - Vector((.004, 0, 0)))
                         for j in (-1, 0, 1)])
        for i in range(2):
            for j in range(2):
                bm.faces.new((front[i][j], front[i + 1][j], front[i + 1][j + 1], front[i][j + 1]))
                bm.faces.new((back[i][j + 1], back[i + 1][j + 1], back[i + 1][j], back[i][j]))
        border = [(0, 0), (1, 0), (2, 0), (2, 1), (2, 2), (1, 2), (0, 2), (0, 1)]
        for k, (i, j) in enumerate(border):
            a, b = border[(k + 1) % len(border)]
            bm.faces.new((front[i][j], back[i][j], back[a][b], front[a][b]))
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        add(bm, "cloth", L.shade(tone, .79))
        # Broad repair tacks: close-range silhouette details, not painted marks.
        for i in (2, 4):
            for j in (-1, 1):
                p = rings[i][j % segs] + Vector((.012, 0, 0))
                add(L.tube([p + Vector((0, -.010, -.005)),
                            p + Vector((0, .010, .005))], .005, segs=4), "rope", "rope")


def sack_a(L):
    m = L.Model("sack_a", seed=102)
    sack(L, m, seed=2)
    m.bounds_vs("dynamic col_sack_a", (.42, .36, .62), (0, 0, .31))
    return m


def pillow_sack(L, m, at, rot, length, width, height, seed, tone, patch):
    """A loaded sack resting on its broad side, long axis Y, tied end -Y.

    Rounded rectangular rings bulge along the long sides, with pinched seam
    corners at mid-height. The broad bottom ring is an actual contact plane.
    The standing sack deliberately retains its approved construction.
    """
    phase = random.Random(seed).uniform(-1.5, 1.5)
    segs = 16

    def add(bm, mat, color):
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        L.xform(bm, at=at, rot=L.euler(*rot))
        m.add(m.root, bm, mat, L.flat(color), smooth=70)

    rings = []
    for scale, t in ((.70, 0), (.91, .13), (1.0, .35), (1.02, .50),
                     (.98, .70), (.79, .91), (.43, 1.0)):
        row = []
        for j in range(segs):
            a = j * math.tau / segs
            c, s = math.cos(a), math.sin(a)
            corner = math.sin(2 * a) ** 8
            ear = .15 * corner * math.exp(-((t - .50) / .13) ** 2)
            x = math.copysign(abs(c) ** .5, c) * width / 2 * (scale + ear)
            y = math.copysign(abs(s) ** .5, s) * length / 2 * (scale + ear)
            # Broad cloth slump, never vertex noise; seam ears stay thin.
            x += .010 * math.sin(a + phase) * math.sin(math.pi * t)
            y += .012 * math.sin(2 * a + phase) * math.sin(math.pi * t)
            z = height * t
            if 0 < t < 1:
                z += .012 * math.sin(a + phase) * math.sin(math.pi * t)
                z -= height * .12 * corner * (t - .5)
            row.append(Vector((x, y, z)))
        rings.append(row)

    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in row] for row in rings]
    for i in range(len(vs) - 1):
        for j in range(segs):
            k = (j + 1) % segs
            bm.faces.new((vs[i][j], vs[i][k], vs[i + 1][k], vs[i + 1][j]))
    bm.faces.new(list(reversed(vs[0])))
    bm.faces.new(vs[-1])

    # A repair panel uses the exact shell topology and averaged shell normals.
    # Its exterior is 7 mm proud; the back embeds 2 mm into the cloth. No tacks.
    if patch:
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.normal_update()
        panel = bmesh.new()
        front, back = [], []
        for i in (4, 5, 6):
            front.append([panel.verts.new(vs[i][j].co + vs[i][j].normal * .007)
                          for j in (13, 14, 15)])
            back.append([panel.verts.new(vs[i][j].co - vs[i][j].normal * .002)
                         for j in (13, 14, 15)])
        for i in range(2):
            for j in range(2):
                panel.faces.new((front[i][j], front[i + 1][j], front[i + 1][j + 1], front[i][j + 1]))
                panel.faces.new((back[i][j + 1], back[i + 1][j + 1], back[i + 1][j], back[i][j]))
        border = [(0, 0), (1, 0), (2, 0), (2, 1), (2, 2), (1, 2), (0, 2), (0, 1)]
        for n, (i, j) in enumerate(border):
            u, v = border[(n + 1) % len(border)]
            panel.faces.new((front[i][j], back[i][j], back[u][v], front[u][v]))
        add(panel, "cloth", L.shade(tone, .79))
    add(bm, "cloth", tone)

    # Folded neck emerges from the sewn end, independently of the pillow mass.
    neck = L.lathe([(.105, 0), (.070, .045), (.038, .080),
                    (.038, .100), (.064, .135), (.070, .150)],
                   segs=16, sx=1, sy=.65,
                   wobble=lambda i, j, a: 1 + .12 * math.cos(4 * a + phase))
    neck_at = Vector((.018 * math.sin(phase), -length * .44, height * .49))
    L.xform(neck, at=neck_at, rot=L.euler(x=90))
    add(neck, "cloth", tone)
    cord = [neck_at + Vector((.041 * math.cos(j * math.tau / 16), -.09,
                              .028 * math.sin(j * math.tau / 16))) for j in range(16)]
    add(L.tube(cord, .0125, segs=6, closed=True), "rope", "rope")
    knot_at = cord[0]
    knot = L.ico(.020, subdiv=1)
    L.xform(knot, at=knot_at)
    add(knot, "rope", "rope")
    for sign in (-1, 1):
        add(L.tube([knot_at, knot_at + Vector((.018, sign * .024, -.017)),
                    knot_at + Vector((.028, sign * .042, -.036))], .0125, segs=6),
            "rope", "rope")


def sack_pile(L):
    m = L.Model("sack_pile", seed=103)
    # The lower long sides touch; upper contact flats sit 5 cm below the crests.
    # One upper sack turns 25 degrees across its supporting groove.
    specs = [((-.405, .025, 0), (0, 0, 0), .66, .44, .31, 4, 1.04, False),
             ((0, -.025, 0), (0, 0, 180), .62, .44, .32, 8, .96, False),
             ((.405, .055, 0), (0, 0, 0), .69, .44, .30, 12, 1.0, False),
             ((-.205, .075, .265), (0, 0, 180), .64, .46, .34, 17, 1.07, False),
             ((.205, -.035, .265), (0, 0, 25), .60, .46, .35, 24, 1.0, True)]
    for k, (at, rot, ln, w, d, seed, tone, patch) in enumerate(specs):
        color = (.55, .42, .28) if k == 4 else L.shade(LINEN, tone)
        sack(L, m, at, rot, ln, w, d, seed, color, patch, lying=True)
    m.bounds_vs("col_sack_pile lower", (1.20, .63, .29), (0, .015, .145))
    m.bounds_vs("col_sack_pile upper", (.82, .61, .30), (0, .015, .44))
    return m


def chest(L):
    m = L.Model("chest", seed=104)
    lid = m.node("lid", origin=(-.275, 0, .45))
    # 3 cm carcass boards; the rim conceals end grain and the lid seam stays visible.
    for side in (-1, 1):
        for i in range(3):
            z = .079 + i * .147
            plank(L, m, m.root, (.86, .03, .139), (side * .255, 0, z), (0, 0, 90), True)
            plank(L, m, m.root, (.50, .03, .139), (0, side * .43, z), dark=True)
    for i in range(4):
        plank(L, m, m.root, (.51, .212, .03), (0, -.321 + i * .214, .015), dark=True)
    # Recessed inner lining closes the seams: a strongbox must hold small goods.
    for side in (-1, 1):
        solid(L, m, m.root, (.014, .84, .435), (side * .239, 0, .2325), "wood_dark", 0)
        solid(L, m, m.root, (.49, .014, .435), (0, side * .414, .2325), "wood_dark", 0)
    for x in (-.235, .235):
        for y in (-.409, .409):
            solid(L, m, m.root, (.055, .055, .42), (x, y, .223), "wood_dark", .008)
    # Four long lid boards form a shallow barrel arch across X.
    xs = [-.275, -.1375, 0, .1375, .275]
    zs = [.466, .565, .600, .565, .466]
    for i in range(4):
        dx, dz = xs[i + 1] - xs[i], zs[i + 1] - zs[i]
        plank(L, m, lid, (.89, math.hypot(dx, dz) - .003, .03),
              ((xs[i] + xs[i + 1]) / 2, 0, (zs[i] + zs[i + 1]) / 2),
              (-math.degrees(math.atan2(dz, dx)), 0, 90), True, ends=.003)
    # Rebated skirts cover the closing seam and move with the lid.
    for x in (-.261, .261):
        solid(L, m, lid, (.026, .88, .035), (x, 0, .45), "wood_dark", .006)
    # Closed arch-shaped end cheeks tie the four lid boards together.
    for y in (-.424, .424):
        poly = [(-.267, .449), (.267, .449), (.267, .466), (.135, .555),
                (0, .589), (-.135, .555), (-.267, .466)]
        bm = L.prism(poly, -.013, .013)
        for v in bm.verts:
            v.co = Vector((v.co.x, y - v.co.z, v.co.y))
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        m.add(lid, bm, "wood_dark", L.wood_paint("wood_dark", worn="wood"))
    for y in (-.28, .28):
        for x in (-.278, .278):
            solid(L, m, m.root, (.022, .065, .43), (x, y, .228), "iron")
        # Each broad strap follows the lid, with separate body and lid pieces.
        for i in range(4):
            dx, dz = xs[i + 1] - xs[i], zs[i + 1] - zs[i]
            solid(L, m, lid, (math.hypot(dx, dz) + .008, .065, .021),
                  ((xs[i] + xs[i + 1]) / 2, y, (zs[i] + zs[i + 1]) / 2 + .023),
                  "iron", .004, (0, -math.degrees(math.atan2(dz, dx)), 0))
        solid(L, m, m.root, (.035, .082, .052), (-.275, y, .443), "iron")
    # L-shaped corner caps, each face a closed chamfered plate.
    for x in (-1, 1):
        for y in (-1, 1):
            for z in (.054, .393):
                solid(L, m, m.root, (.023, .095, .09), (x * .27, y * .402, z), "iron")
                solid(L, m, m.root, (.09, .023, .09), (x * .237, y * .44, z), "iron")
    for side in (-1, 1):
        pts = [(-.12, side * .447, .31), (-.10, side * .483, .245),
               (0, side * .49, .225), (.10, side * .483, .245), (.12, side * .447, .31)]
        m.add(m.root, L.tube(pts, .017, segs=6, squash=.70), "leather", L.flat("leather"), smooth=60)
        for x in (-.12, .12):
            solid(L, m, m.root, (.045, .022, .058), (x, side * .449, .31), "iron")
    solid(L, m, m.root, (.022, .08, .10), (.285, 0, .37), "brass", .006)
    solid(L, m, lid, (.023, .034, .065), (.295, 0, .439), "iron", .004)
    # Dark keyway is a small iron inset, not black painted light.
    solid(L, m, m.root, (.006, .015, .027), (.299, 0, .351), "iron", .001)
    m.bounds_vs("col_chest", (.54, .88, .59), (0, 0, .295))
    return m


def small_crate(L, m, at, yaw):
    """The reference crate's boards, dark rims/posts and diagonal face braces.

    Two broad side boards and one hidden base save geometry in a three-crate
    compound; bevels and timber thickness stay full-sized, not scaled-down trim.
    """
    first = set(m.root.bm.verts)
    for side in range(4):
        q = L.euler(z=90 * side)
        for z in (.151, .449):
            bm = L.plank(.54, .028, .284, bevel=.008, rng=m.rng, end_jitter=.006, jitter=.001)
            L.xform(bm, at=(0, .274, z))
            L.xform(bm, rot=q)
            m.add(m.root, bm, "wood", L.wood_paint(L.shade("wood", m.rng.uniform(.9, 1.1)), base_dark=.12, z1=.30))
        for z in (.045, .555):
            bm = L.plank(.55, .025, .08, bevel=.008, rng=m.rng, end_jitter=.004, jitter=.001)
            L.xform(bm, at=(0, .291, z))
            L.xform(bm, rot=q)
            m.add(m.root, bm, "wood_dark", L.wood_paint(L.shade("wood_dark", m.rng.uniform(.94, 1.06)), worn="wood"))
        if side in (0, 2):
            bm = L.plank(.64, .026, .075, bevel=.008, rng=m.rng, end_jitter=.003, jitter=.001)
            L.xform(bm, at=(0, .291, .30), rot=L.euler(y=43 if side == 0 else -43))
            L.xform(bm, rot=q)
            m.add(m.root, bm, "wood_dark", L.wood_paint("wood_dark", worn="wood"))
    for x in (-.256, .256):
        for y in (-.256, .256):
            bm = L.box((.075, .075, .60), bevel=.008, taper=(.96, .98))
            L.xform(bm, at=(x, y, .30))
            m.add(m.root, bm, "wood_dark", L.wood_paint("wood_dark", worn="wood", base_dark=.10, z1=.3))
    for i in range(3):
        plank(L, m, m.root, (.574, .183, .03), (0, -.194 + i * .194, .585), ends=.004)
    solid(L, m, m.root, (.57, .57, .03), (0, 0, .015), "wood", .008)
    q = L.euler(z=yaw)
    for v in m.root.bm.verts:
        if v not in first:
            v.co = q @ v.co + Vector(at)


def crate_bundle(L):
    m = L.Model("crate_bundle", seed=105)
    small_crate(L, m, (-.307, 0, 0), 0)
    small_crate(L, m, (.307, 0, 0), 0)
    small_crate(L, m, (0, 0, .599), 6)
    # Two tensioned loops follow the stack's convex envelope. The upper crate's
    # six-degree yaw determines each contact point, so the lashings touch it.
    for y in (-.185, .185):
        a = math.radians(6)
        left = (-.294 - y * math.sin(a)) / math.cos(a)
        right = (.294 - y * math.sin(a)) / math.cos(a)
        pts = [(-.604, y, .025), (.604, y, .025), (.615, y, .055),
               (.615, y, .548), (.601, y, .581), (right, y, 1.177),
               (right - .024, y, 1.207), (left + .024, y, 1.207),
               (left, y, 1.177), (-.601, y, .581), (-.615, y, .548),
               (-.615, y, .055)]
        m.add(m.root, L.tube(pts, .014, segs=6, closed=True), "rope", L.flat("rope"), smooth=65)
    # One overhand knot and short ends on the top, joined to the forward band.
    pts = [(-.055, -.185, 1.207), (-.028, -.21, 1.218),
           (.015, -.165, 1.229), (.043, -.19, 1.216), (0, -.205, 1.209)]
    m.add(m.root, L.tube(pts, .014, segs=6), "rope", L.flat("rope"), smooth=65)
    for sign in (-1, 1):
        m.add(m.root, L.tube([(sign * .023, -.19, 1.215),
                             (sign * .07, -.235, 1.211),
                             (sign * .095, -.27, 1.20)], .014, segs=6),
              "rope", L.flat("rope"), smooth=65)
    m.bounds_vs("col_crate_bundle lower", (1.20, .59, .60), (0, 0, .30))
    m.bounds_vs("col_crate_bundle upper", (.63, .63, .60), (0, 0, .90))
    return m


MODELS = {"sack_a": sack_a, "sack_pile": sack_pile,
          "chest": chest, "crate_bundle": crate_bundle}
