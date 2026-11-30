"""Loaded, resting pack mule. Static: no quadruped skeleton in RIG.md.

Metres, +X forward. Only the upper neck and head turn; all geometry is closed.
Lofts and solid ribbons follow mara.py; shared primitives/export remain in lib.
"""
import math

import bmesh
from mathutils import Vector, Matrix
from mara import _loft


COAT = (.40, .35, .30)
PALE = (.70, .62, .52)
MUZZLE = (.66, .60, .52)
INNER_EAR = (.25, .20, .17)
DARK = (.22, .17, .13)
HOOF = (.20, .16, .12)
RED = (.55, .20, .14)
TACK = (.28, .19, .12)
PIVOT = Vector((.55, 0, 1.35))


def barrel(sections, segments=24):
    """Closed X-axis sections: x, centre Z, half width, half height."""
    bm = bmesh.new()
    rows = []
    for x, z, ry, rz in sections:
        rows.append([bm.verts.new((x, ry * math.sin(a * math.tau / segments),
                                  z + rz * math.cos(a * math.tau / segments)))
                     for a in range(segments)])
    for a, b in zip(rows, rows[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def ribbon(points, width, thickness=.012, across=(1, 0, 0), closed=False):
    """A solid strap with welded closure, including its thin edge faces."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    w = Vector(across).normalized()
    rows = []
    for i, p in enumerate(pts):
        prev = pts[(i - 1) % len(pts)] if closed else pts[max(0, i - 1)]
        nxt = pts[(i + 1) % len(pts)] if closed else pts[min(len(pts) - 1, i + 1)]
        tangent = (nxt - prev).normalized()
        side = (w - tangent * w.dot(tangent)).normalized()
        normal = tangent.cross(side).normalized()
        rows.append([bm.verts.new(p + side * width * s / 2 + normal * thickness * d / 2)
                     for s, d in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    for i in range(len(rows) if closed else len(rows) - 1):
        a, b = rows[i], rows[(i + 1) % len(rows)]
        for j in range(4):
            k = (j + 1) % 4
            bm.faces.new((a[j], a[k], b[k], b[j]))
    if not closed:
        bm.faces.new(list(reversed(rows[0])))
        bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def mule(L):
    m = L.Model("mule", seed=9106)
    root = m.root
    head = m.node("head", origin=PIVOT)
    turn = Matrix.Rotation(math.radians(10), 3, 'Z')

    def add(bm, tone, mat="hair", node=root, smooth=60, paint=None):
        # Colour variation is per piece, never random speckle or baked lighting.
        if node is head:
            for v in bm.verts:
                v.co = PIVOT + turn @ (v.co - PIVOT)
        m.add(node, bm, mat, paint or L.flat(tone), smooth=smooth)

    def orb(at, size, tone=COAT, mat="hair", node=root, segs=16, rings=10):
        bm = L.uvsphere(segs=segs, rings=rings)
        L.xform(bm, at=at, scale=size)
        add(bm, tone, mat, node)

    def cord(points, radii, tone=DARK, mat="hair", node=root, segs=8, closed=False):
        add(L.tube(points, radii, segs=segs, closed=closed), tone, mat, node)

    def strap(points, width=.045, tone=TACK, node=root, across=(1, 0, 0), closed=False,
              mat="leather", thickness=.012):
        add(ribbon(points, width, thickness, across, closed), tone, mat, node, 35)

    def block(at, size, tone, mat="leather", bevel=.008, rot=None, node=root):
        bm = L.box(size, bevel=bevel, segs=1)
        L.xform(bm, at=at, rot=rot)
        add(bm, tone, mat, node, None,
            L.wood_paint(tone, worn=(.53, .38, .23)) if mat == "wood_dark" else None)

    def beam(a, b, thick=.055, tone=(.36, .24, .14)):
        a, b = Vector(a), Vector(b)
        block((a + b) / 2, (thick, thick, (b - a).length), tone, "wood_dark",
              rot=(b - a).to_track_quat('Z', 'Y'))

    # Rounded croup, long barrel, broad shoulder and a slightly raised wither.
    sections = [(-.80, 1.04, .075, .10), (-.74, 1.04, .19, .22),
                (-.61, 1.025, .25, .275), (-.40, 1.0, .271, .30),
                (-.15, 1.0, .275, .30), (.10, 1.025, .265, .295),
                (.30, 1.07, .245, .30), (.43, 1.11, .205, .29),
                (.53, 1.09, .15, .23), (.57, 1.075, .08, .135)]

    def coat_paint(p, n, rng):
        # A pale ventral coat marking; the colour does not depend on lighting.
        t = max(0, min(1, (.85 - p.z) / .13))
        return L.mix(COAT, PALE, t)

    add(barrel(sections), COAT, paint=coat_paint)

    # About 35% broader than round 1, with separate front-knee/hind-hock profiles.
    # Broad forearms/gaskins blend into the barrel; cannons remain visibly slimmer.
    for front in (False, True):
        for s in (-1, 1):
            x = .43 if front else -.48
            y = s * .185
            resting = not front and s == -1
            dx = .10 if resting else 0
            rings = [(.095, .050, .049, x + dx + .012),
                     (.17, .071, .069, x + dx - .008),
                     (.26, .053, .055, x + dx - .018)]
            if front:
                rings += [(.37, .052, .055, x - .020),
                          (.415, .071, .070, x - .014),
                          (.45, .081, .074, x - .008),
                          (.49, .073, .070, x - .018),
                          (.56, .071, .072, x - .024),
                          (.76, .097, .101, x + .014)]
            else:
                # The hock projects backwards; the gaskin slopes forwards above it.
                rings += [(.43, .052, .055, x - .070),
                          (.50, .073, .071, x - .105),
                          (.55, .081, .075, x - .110),
                          (.60, .072, .071, x - .088),
                          (.70, .088, .089, x - .020),
                          (.80, .112, .110, x + .026)]
            rings += [(.92, .135, .134, x + (.005 if front else -.035)),
                      (1.04, .142, .128, x + (.005 if front else -.055)),
                      (1.15, .105, .085, x + (-.035 if front else -.055)),
                      (1.20, .075, .060, x - .035)]
            leg = _loft(rings, segments=12)
            for v in leg.verts:
                v.co.y += y - s * .035 * max(0, min(1, (v.co.z - .80) / .35))
            add(leg, COAT)
            # Eight-sided horn: 12 cm sole, 9 cm crown, 8.5 cm high.
            hoof = L.lathe([(.060, 0), (.045, .085)], segs=8)
            L.xform(hoof, rot=L.euler(y=22 if resting else 0))
            bottom = min(v.co.z for v in hoof.verts)
            L.xform(hoof, at=(x + dx + .017, y, -bottom))
            add(hoof, HOOF, "leather", smooth=30)
            coronet = L.lathe([(.046, .078), (.053, .092), (.051, .114)], segs=12)
            L.xform(coronet, rot=L.euler(y=22 if resting else 0),
                    at=(x + dx + .017, y, -bottom))
            add(coronet, (.58, .53, .46))

    # Neck overlaps deeply at the turning seam so dialogue yaw never opens a hole.
    add(_loft([(.94, .15, .14, .42), (1.10, .19, .165, .45),
               (1.24, .18, .145, .49), (1.36, .15, .12, .55)], 24), COAT)
    add(_loft([(1.17, .17, .14, .50), (1.29, .165, .13, .55),
               (1.40, .14, .115, .62), (1.46, .09, .085, .66)], 24), COAT, node=head)

    # Large wedge-shaped head slopes down to a broad pale muzzle (55 cm long).
    add(barrel([(.59, 1.38, .075, .09), (.65, 1.385, .125, .145),
                (.73, 1.365, .135, .155), (.81, 1.30, .115, .14),
                (.92, 1.21, .09, .113), (1.025, 1.125, .10, .10),
                (1.11, 1.09, .09, .075)], 24), COAT, node=head)
    add(barrel([(1.00, 1.115, .093, .091), (1.055, 1.09, .114, .097),
                (1.12, 1.08, .115, .09), (1.15, 1.08, .08, .064)], 20), MUZZLE, node=head)
    for s in (-1, 1):
        # A 14-degree included splay and a recessed, dark inner face with coat rims.
        ear_rings = [(1.465, .027, .038, .66), (1.51, .034, .048, .65),
                     (1.60, .029, .044, .64), (1.69, .022, .030, .645),
                     (1.755, .008, .011, .655)]
        ear = _loft(ear_rings, 12)
        for v in ear.verts:
            z, rx, ry, cx = min(ear_rings, key=lambda r: abs(r[0] - v.co.z))
            if 1.50 < z < 1.70 and v.co.x > cx and abs(v.co.y) < .1 * ry:
                v.co.x = cx + rx * .40
            v.co.y += s * (.082 + (v.co.z - 1.465) * math.tan(math.radians(7)))
        def ear_paint(p, n, rng):
            local = PIVOT + turn.transposed() @ (p - PIVOT)
            z, rx, ry, cx = min(ear_rings, key=lambda r: abs(r[0] - local.z))
            cy = s * (.082 + (z - 1.465) * math.tan(math.radians(7)))
            inner = (1.50 < z < 1.70 and local.x > cx and abs(local.y - cy) < .55 * ry)
            return INNER_EAR if inner else COAT
        add(ear, COAT, node=head, paint=ear_paint)
        orb((.754, s * .125, 1.397), (.025, .013, .019), (.10, .10, .10), node=head,
            segs=10, rings=6)
        orb((1.105, s * .105, 1.105), (.022, .012, .014), DARK, node=head, segs=10, rings=6)
        # Relaxed mouth line, inset into the pale muzzle's side.
        cord([(1.073, s * .108, 1.044), (1.12, s * .096, 1.037),
              (1.138, s * .074, 1.044)], .0045, DARK, node=head, segs=6)

    # Dorsal stripe stays narrow; the neck carries a distinct upright brush.
    strap([(-.72, 0, 1.245), (-.60, 0, 1.30), (-.40, 0, 1.304),
           (-.15, 0, 1.304), (.10, 0, 1.324), (.30, 0, 1.374), (.43, 0, 1.404)],
          .045, DARK, across=(0, 1, 0), mat="hair", thickness=.012)
    # Six overlapping chunky tufts: embedded roots, 6-8 cm exposed bristles.
    crest = [(.30, 1.375, .068), (.37, 1.395, .076), (.44, 1.402, .070),
             (.51, 1.420, .078), (.58, 1.460, .066), (.65, 1.532, .072)]
    for i, (x, z, height) in enumerate(crest):
        tuft = _loft([(z - .080, .056, .032, x),
                      (z + height - .018, .043, .030, x + .002),
                      (z + height, .035, .025, x + .008)], 8)
        add(tuft, L.shade(DARK, 1 + (i % 3 - 1) * .035), node=head)
    # The final small forelock grows between the ears and tips onto the forehead.
    add(_loft([(1.49, .050, .043, .71), (1.55, .046, .035, .73),
               (1.58, .029, .025, .74)], 8), DARK, node=head)
    cord([(-.72, .01, 1.16), (-.84, .02, 1.08), (-.90, .03, .91),
          (-.94, .035, .71), (-.99, .045, .53)], [.035, .03, .024, .022, .027])
    cord([(-.965, .04, .62), (-1.0, .045, .52), (-1.005, .045, .41),
          (-.99, .045, .365)], [.028, .049, .044, .012], segs=12)

    # Red saddle blanket, a single closed draped slab with a darker woven border.
    def blanket_arc(x, zoff=0):
        return [(x, .295 * math.sin(a), 1.007 + .315 * math.cos(a) + zoff)
                for a in [-1.90 + i * 3.80 / 20 for i in range(21)]]
    strap(blanket_arc(-.12), .96, RED, mat="cloth", thickness=.026)
    for x in (-.55, .30):
        strap(blanket_arc(x, .014), .045, (.36, .12, .09), mat="cloth", thickness=.008)

    # Wide girth follows the barrel; ends disappear beneath the saddle pads.
    strap([(.02, .274 * math.sin(a), 1.012 + .306 * math.cos(a))
           for a in [i * math.tau / 24 for i in range(24)]], .075, closed=True)

    # Sawbuck: two authentic crossed frames, carried by longitudinal saddle bars.
    for s in (-1, 1):
        beam((-.49, s * .185, 1.265), (.29, s * .185, 1.29), .073)
    for x in (-.41, .22):
        for s in (-1, 1):
            beam((x, -s * .25, 1.25), (x + .008, s * .19, 1.54), .055,
                 (.36 + .018 * s, .24 + .013 * s, .14 + .008 * s))
        orb((x + .031, 0, 1.413), (.014, .022, .022), (.30, .29, .28), "iron", segs=10, rings=6)

    # Two filled panniers: rounded bottom corners, bulging canvas and folded lids.
    for s in (-1, 1):
        x = -.11 + s * .015
        y = s * .365
        bag = _loft([(.775, .22, .085, x), (.81, .29, .124, x - .01),
                     (.90, .33, .141, x), (1.045, .325, .145, x + .014),
                     (1.17, .30, .125, x), (1.205, .255, .095, x - .012)], 16,
                    ripple=.025)
        L.xform(bag, at=(0, y, 0))
        tone = (.73 + s * .025, .66 + s * .022, .51 + s * .018)
        add(bag, tone, "cloth")
        flap = ribbon([(x, s * .27, 1.193), (x, s * .37, 1.226),
                       (x, s * .475, 1.18), (x, s * .507, 1.08)], .55, .025)
        add(flap, (.68, .60, .45), "cloth")
        for xx in (x - .20, x + .20):
            strap([(xx, s * .16, 1.31), (xx, s * .27, 1.24),
                   (xx, s * .38, 1.235), (xx, s * .485, 1.18),
                   (xx, s * .512, 1.06), (xx, s * .502, .96)], .036)
            block((xx, s * .516, 1.082), (.053, .014, .041), (.30, .29, .28), "iron", .004)
            block((xx, s * .526, 1.082), (.025, .008, .019), TACK, bevel=.002)

    # Rolled canvas bedroll lies across the top, visibly bound by two rope loops.
    roll = L.lathe([(.10, -.34), (.14, -.31), (.145, -.20), (.14, 0),
                    (.148, .19), (.14, .30), (.112, .34)], segs=20,
                   wobble=lambda i, s, a: 1 + .025 * math.sin(3 * a + i * .2))
    L.xform(roll, at=(-.095, 0, 1.485), rot=L.euler(x=90))
    add(roll, (.68, .60, .45), "cloth")
    for y in (-.22, .22):
        cord([(-.095 + .151 * math.sin(a), y, 1.485 + .151 * math.cos(a))
              for a in [i * math.tau / 20 for i in range(20)]], .011, "rope", "rope", closed=True,
             segs=6)
        cord([(-.22, y, 1.40), (-.30, y, 1.32), (-.40, y, 1.29)], .011, "rope", "rope", segs=8)
    # A broad folded spiral at each end reads as rolled fabric, not a barrel.
    for s in (-1, 1):
        cord([(-.095 + (.018 + i * .0054) * math.cos(i * .50), s * .341,
               1.485 + (.018 + i * .0054) * math.sin(i * .50)) for i in range(20)],
             .012, (.56, .48, .35), "cloth", segs=6)

    # Breast collar and breeching follow the shoulder and haunches closely.
    strap([(.26, -.21, 1.20), (.40, -.205, 1.12), (.50, -.16, 1.02),
           (.565, -.08, .98), (.575, 0, .97), (.565, .08, .98),
           (.50, .16, 1.02), (.40, .205, 1.12), (.26, .21, 1.20)],
          .055, across=(0, 0, 1))
    strap([(-.45, -.25, 1.13), (-.62, -.24, 1.06), (-.74, -.17, .99),
           (-.80, -.07, .97), (-.81, 0, .97), (-.80, .07, .97),
           (-.74, .17, .99), (-.62, .24, 1.06), (-.45, .25, 1.13)],
          .05, across=(0, 0, 1))

    # Halter: noseband, cheek pieces, poll strap, and restrained iron rings.
    strap([(1.026, .105 * math.sin(a), 1.117 + .100 * math.cos(a))
           for a in [i * math.tau / 20 for i in range(20)]], .031, node=head, closed=True)
    strap([(.66, .13 * math.sin(a), 1.38 + .15 * math.cos(a))
           for a in [i * math.tau / 24 for i in range(24)]], .028, node=head, closed=True)
    for s in (-1, 1):
        strap([(.66, s * .127, 1.39), (.79, s * .119, 1.31),
               (.91, s * .10, 1.22), (1.027, s * .105, 1.118)],
              .027, node=head, across=(0, 0, 1))
        cord([(1.023 + .022 * math.cos(a), s * .116, 1.105 + .022 * math.sin(a))
              for a in [i * math.tau / 12 for i in range(12)]], .006, (.30, .29, .28),
             "iron", head, segs=6, closed=True)
    cord([(1.02, -.12, 1.10), (.97, -.15, .96), (.86, -.17, .83),
          (.73, -.18, .80), (.63, -.18, .87), (.54, -.18, .99)],
         .012, "rope", "rope", head, segs=8)

    m.bounds_vs("declared size", (2.204, 1.060, 1.755), (.053, .0, .8775))
    m.bounds_vs("body collision", (1.60, .90, 1.30), (-.02, 0, .65))
    m.bounds_vs("neck/head collision", (.60, .40, .80), (.81, .04, 1.14), nodes=["head"])
    m.view("profile", (0, -5.8, 1.10), (.06, 0, .88), lens=58)
    return m


MODELS = {"mule": mule}
