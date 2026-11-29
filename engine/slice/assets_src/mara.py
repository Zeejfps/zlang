"""Warden Mara: metre-scale, +X forward, vertex-colour game character.

Only the head node turns in dialogue. All parts are authored in model space;
the shared library converts them to node-local coordinates on insertion.
"""
import math

import bmesh
from mathutils import Vector


NECK_Z = 1.50


def _loft(rings, segments=24, ripple=0.0, hem=0.0):
    """Closed elliptical dress/head sections: (z, x radius, y radius, x centre)."""
    bm = bmesh.new()
    rows = []
    for j, (z, rx, ry, cx) in enumerate(rings):
        row = []
        for i in range(segments):
            a = 2 * math.pi * i / segments
            k = 1 + ripple * math.cos(7 * a + 0.3) * (1 - j / len(rings))
            dz = hem * (math.sin(3 * a + 0.4) + 0.35 * math.sin(5 * a)) if j == 0 else 0
            row.append(bm.verts.new((cx + rx * math.cos(a) * k, ry * math.sin(a) * k, z + dz)))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(segments):
            k = (i + 1) % segments
            bm.faces.new((a[i], a[k], b[k], b[i]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def _ribbon(points, width, thickness=0.008, axis=(1, 0, 0)):
    """Solid cloth/leather strip, with width perpendicular to its centreline."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    normal = Vector(axis).normalized()
    rows = []
    for i, p in enumerate(pts):
        tangent = (pts[min(i + 1, len(pts) - 1)] - pts[max(0, i - 1)]).normalized()
        side = tangent.cross(normal).normalized() * width / 2
        rows.append([bm.verts.new(p + side * s + normal * thickness * d / 2)
                     for s, d in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    for a, b in zip(rows, rows[1:]):
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def mara(L):
    m = L.Model("mara", seed=417)
    body = m.root
    head = m.node("head", origin=(0, 0, NECK_Z))
    arm_side = 0

    def add(bm, tone, mat="cloth", node=body, smooth=60, paint=None):
        if arm_side:
            # Keep the relaxed arms near the capsule without widening the shoulders.
            for v in bm.verts:
                v.co.y -= arm_side * .035
        m.add(node, bm, mat, paint or L.varied(tone, 0.025), smooth=smooth)

    def orb(at, scale, tone, mat="cloth", node=body, segs=12, rings=8, rot=None):
        facial = node is head and mat == "skin" and max(scale) > .028
        tiny = max(scale) < .020
        bm = L.uvsphere(segs=min(segs, 12 if facial else 8 if tiny else 10),
                        rings=min(rings, 8 if facial else 4 if tiny else 6))
        L.xform(bm, at=at, scale=scale, rot=rot)
        add(bm, tone, mat, node)

    def block(at, size, tone, mat="leather", bevel=0.01, rot=None, node=body):
        bm = L.box(size, bevel=bevel, segs=1)
        L.xform(bm, at=at, rot=rot)
        add(bm, tone, mat, node, smooth=35)

    def cord(points, radii, tone, mat="cloth", node=body, segs=10, squash=1):
        add(L.tube(points, radii, segs=min(segs, 10), squash=squash), tone, mat, node)

    # Weight rests a little more on the left leg; both broad soles meet z=0.
    for s in (-1, 1):
        y = s * 0.115
        dx = 0.019 if s == -1 else -0.008
        leg = _loft([(0.23, .064, .067, 0), (.39, .067, .069, -.008),
                     (.52, .073, .076, -.015), (.68, .085, .088, -.018),
                     (.84, .091, .093, -.012)], segments=12)
        L.xform(leg, at=(dx, y, 0))
        add(leg, "trousers")
        boot = _loft([(.035, .110, .080, .033), (.065, .126, .081, .043),
                      (.105, .126, .080, .043), (.155, .100, .075, .015),
                      (.21, .072, .071, -.009), (.32, .072, .074, -.013),
                      (.365, .079, .078, -.014)], segments=16)
        L.xform(boot, at=(dx, y, 0))
        add(boot, "leather", "leather")
        sole = _loft([(0, .140, .084, .040), (.013, .136, .084, .040),
                      (.04, .128, .083, .040), (.05, .117, .079, .037)], segments=16)
        L.xform(sole, at=(dx, y, 0))
        add(sole, "leather_dark", "leather", smooth=30)
        cuff = L.lathe([(.083, .326), (.087, .333), (.087, .371), (.083, .377)],
                       segs=16, sx=.99, cap_top=False, cap_bottom=False)
        L.xform(cuff, at=(dx - .014, y, 0))
        add(cuff, "leather_dark", "leather")
        block((dx + .064, y, .277), (.015, .095, .025), "leather_dark", bevel=.006)
        block((dx + .075, y - .025, .277), (.009, .022, .026), "brass", "brass", bevel=.003)

    # Continuous tailored coat: broad shoulders, a cinched waist, seven soft skirt folds.
    coat_rings = [(.635, .229, .307, -.012), (.69, .227, .298, -.011),
                  (.80, .207, .274, -.011), (.94, .176, .233, -.007),
                  (1.065, .142, .197, 0), (1.13, .147, .204, 0),
                  (1.25, .167, .228, -.008), (1.35, .163, .239, -.014),
                  (1.407, .133, .225, -.012), (1.449, .085, .120, -.006)]
    add(_loft(coat_rings, 32, ripple=.028, hem=.012), "coat")
    # Raised overlapping front placket follows the changing coat profile.
    placket = [(.224, -.015, .645), (.219, -.015, .70), (.200, -.015, .81),
               (.174, -.015, .94), (.147, -.015, 1.06), (.151, -.015, 1.13),
               (.165, -.015, 1.25), (.151, -.015, 1.36), (.098, -.015, 1.43)]
    add(_ribbon([(x + .004, y, z) for x, y, z in placket], .037, .009), "coat_dark", smooth=35)
    for z, x in ((.76, .216), (.90, .189), (1.17, .167), (1.29, .174), (1.37, .151)):
        orb((x, -.015, z), (.009, .012, .012), "brass", "brass", segs=12, rings=6)
    # Slanted welt pockets sit on the skirt surface, without painted-in shadows.
    for s in (-1, 1):
        add(_ribbon([(.143, s * .143, .956), (.127, s * .197, .925),
                     (.108, s * .224, .903)], .025, .009), "coat_dark", smooth=35)

    # The sleeves have elbows and narrowing cuffs; hands curl gently inward.
    for s in (-1, 1):
        arm_side = s
        cord([(-.015, s * .170, 1.355), (-.012, s * .235, 1.330),
              (.002, s * .283, 1.235), (.012, s * .307, 1.13),
              (.029, s * .321, 1.035), (.043, s * .323, .975)],
             [.070, .087, .078, .069, .060, .055], "coat", segs=16)
        cord([(.038, s * .323, 1.002), (.050, s * .323, .954)],
             [.064, .060], "coat_dark", segs=16)
        orb((.049, s * .324, .903), (.044, .043, .073), "skin", "skin", rot=L.euler(y=-8))
        # A single mitten-like finger group with subtle knuckle divisions.
        for j in range(3):
            orb((.062, s * (.300 + j * .018), .861 + j * .003),
                (.027, .013, .027), "skin", "skin", segs=10, rings=6)
        cord([(.077, s * .296, .929), (.089, s * .285, .903), (.085, s * .286, .885)],
             [.020, .018, .013], "skin", "skin", segs=10)
    arm_side = 0

    belt = L.lathe([(.147, 1.049), (.151, 1.055), (.151, 1.103), (.147, 1.108)],
                   segs=32, sy=1.37, cap_bottom=False, cap_top=False)
    add(belt, "leather_dark", "leather", smooth=35)
    # Open brass buckle frame with leather visible inside it.
    for yy in (-.033, .033):
        block((.159, yy, 1.079), (.013, .009, .055), "brass", "brass", .003)
    for zz in (1.055, 1.103):
        block((.159, 0, zz), (.013, .065, .009), "brass", "brass", .003)
    block((.166, 0, 1.079), (.011, .047, .006), "brass", "brass", .002)

    # Satchel on +Y, slightly behind the hip; diagonal strap from the other shoulder.
    block((-.067, .271, .908), (.179, .110, .235), "leather", bevel=.028, rot=L.euler(x=-6))
    block((-.064, .327, .963), (.185, .019, .128), "leather_dark", bevel=.018, rot=L.euler(x=-6))
    block((-.045, .343, .931), (.029, .011, .089), "leather", bevel=.005)
    orb((-.045, .352, .916), (.011, .006, .012), "brass", "brass", segs=12, rings=6)
    strap_front = [(.025, -.180, 1.424), (.113, -.154, 1.394), (.154, -.112, 1.327),
                   (.174, -.055, 1.251), (.170, .007, 1.175), (.153, .072, 1.105),
                   (.134, .133, 1.036), (.104, .197, .980), (.029, .270, .982)]
    add(_ribbon(strap_front, .037, .009), "leather", "leather", smooth=35)
    strap_back = [(.025, -.180, 1.424), (-.084, -.171, 1.409), (-.153, -.120, 1.338),
                  (-.184, -.040, 1.242), (-.167, .047, 1.141), (-.145, .130, 1.048),
                  (-.139, .229, .989)]
    add(_ribbon(strap_back, .037, .009, axis=(-1, 0, 0)), "leather", "leather", smooth=35)
    for yy, zz in ((-.111, 1.326), (-.094, 1.301)):
        block((.166, yy, zz), (.010, .044, .008), "brass", "brass", .002, rot=L.euler(x=38))

    # Neck, standing collar, soft overlapping scarf and a weighted folded tail.
    cord([(0, 0, 1.421), (.005, 0, 1.529)], [.069, .063], "skin", "skin", segs=20)
    collar = L.lathe([(.095, 1.410), (.100, 1.452), (.090, 1.482)], segs=24, sy=1.18,
                     cap_top=False, cap_bottom=False)
    add(collar, "coat_dark")
    scarf = L.lathe([(.088, 1.443), (.103, 1.457), (.101, 1.480), (.084, 1.500)],
                    segs=28, sy=1.15, wobble=lambda i, s, a: 1 + .035 * math.sin(3 * a + i * .6))
    add(scarf, "scarf")
    orb((.100, .038, 1.448), (.037, .044, .035), "scarf", rot=L.euler(x=-20))
    tail = [(.110, .044, 1.444), (.148, .050, 1.397), (.181, .058, 1.344),
            (.184, .069, 1.273), (.176, .086, 1.218)]
    add(_ribbon(tail, .068, .019), "scarf")
    for j in range(5):
        cord([(.176, .061 + j * .012, 1.225), (.175, .066 + j * .012, 1.204 + .003 * (j % 2))],
             [.003, .002], "scarf", segs=6)

    # Face cross-sections shape a chin, fuller cheekbones, and a sloping forehead.
    face_sections = [(1.493, .035, .046, .012), (1.513, .068, .071, .020),
                     (1.535, .091, .096, .022), (1.559, .109, .115, .014),
                     (1.589, .121, .128, .006), (1.619, .128, .134, 0),
                     (1.650, .130, .133, -.002), (1.681, .127, .130, -.006),
                     (1.711, .119, .122, -.010), (1.742, .103, .108, -.014),
                     (1.770, .076, .085, -.018), (1.790, .032, .037, -.020)]

    def face_x(y, z):
        for a, b in zip(face_sections, face_sections[1:]):
            if a[0] <= z <= b[0]:
                t = (z - a[0]) / (b[0] - a[0])
                rx, ry, cx = [a[i] * (1 - t) + b[i] * t for i in (1, 2, 3)]
                return cx + rx * math.sqrt(max(.01, 1 - (y / ry) ** 2))
        return .10

    def skin_paint(co, n, rng):
        blush = math.exp(-((abs(co.y) - .083) / .036) ** 2 - ((co.z - 1.591) / .030) ** 2)
        blush *= max(0, min(1, (co.x - .035) / .06))
        return L.mix("skin", "cheek", .64 * blush)

    add(_loft(face_sections, 32), "skin", "skin", head, paint=skin_paint)
    for s in (-1, 1):
        orb((-.008, s * .132, 1.623), (.035, .023, .049), "skin", "skin", head)
        orb((.015, s * .146, 1.625), (.013, .008, .028), L.mix("skin", "cheek", .65), "skin", head,
            segs=12, rings=8)
        # Almond whites, small irises, warm lids, and a tiny catchlight.
        y, z = s * .058, 1.652
        x = face_x(y, z)
        orb((x + .001, y, z), (.012, .032, .018), "eye_white", "skin", head, segs=20, rings=10)
        orb((x + .012, y - s * .002, z), (.007, .0125, .0145), "eye", "skin", head, segs=16, rings=8)
        orb((x + .0182, y - .004, z + .005), (.0022, .0033, .0033), "eye_white", "skin", head,
            segs=8, rings=6)
        upper, lower, brow = [], [], []
        for i in range(7):
            t = i / 6
            yy = y + (2 * t - 1) * .032
            zz = z + .017 * math.sin(math.pi * t)
            upper.append((face_x(yy, zz) + .007, yy, zz))
            zl = z - .0135 * math.sin(math.pi * t)
            lower.append((face_x(yy, zl) + .005, yy, zl))
            zb = 1.687 + .008 * math.sin(math.pi * t) - s * (t - .5) * .008
            brow.append((face_x(yy, zb) + .007, yy, zb))
        cord(upper, [.003, .004, .0045, .0045, .004, .003, .002], "hair", "hair", head, segs=6)
        cord(lower, .003, "skin", "skin", head, segs=6)
        cord(brow, [.003, .006, .007, .007, .006, .004, .002], "hair", "hair", head, segs=8)

    # A tapered bridge and softly rounded nose, integrated into the face silhouette.
    orb((.126, 0, 1.632), (.019, .018, .039), "skin", "skin", head, segs=16, rings=10)
    orb((.144, 0, 1.608), (.023, .025, .019), L.mix("skin", "cheek", .14), "skin", head,
        segs=16, rings=10)
    for s in (-1, 1):
        orb((.139, s * .020, 1.603), (.013, .012, .010), "skin", "skin", head, segs=12, rings=6)
    smile = []
    for i in range(13):
        t = (i - 6) / 6
        y = .043 * t
        z = 1.557 + .012 * t * t
        smile.append((face_x(y, z) + .0038, y, z))
    cord(smile, [.0018] + [.0032] * 11 + [.0018], "lip", "skin", head, segs=8)
    lower_lip = [(face_x(.031 * t, 1.552 + .006 * t * t) + .003,
                  .031 * t, 1.552 + .006 * t * t) for t in (-1, -.66, -.33, 0, .33, .66, 1)]
    cord(lower_lip, [.001, .003, .004, .0045, .004, .003, .001], L.mix("skin", "lip", .35), "skin", head, segs=8)

    # A fitted hair shell covers only the back and temples, with a swept fringe.
    hair = _loft([(1.575, .115, .123, -.020), (1.62, .133, .143, -.014),
                  (1.69, .137, .144, -.012), (1.745, .120, .127, -.015),
                  (1.785, .081, .091, -.019)], 32)
    # Remove the forward half below the brow, rather than placing a whole sphere over the face.
    bmesh.ops.delete(hair, geom=[f for f in hair.faces if f.calc_center_median().x > .025], context='FACES')
    add(hair, "hair", "hair", head)
    # Scalp beneath the brim closes the small sky gaps between the swept locks.
    add(_loft([(1.742, .101, .108, -.015), (1.772, .114, .121, -.015),
               (1.789, .112, .120, -.018)], 24), "hair", "hair", head)
    for s in (-1, 1):
        cord([(.039, s * .113, 1.750), (.048, s * .128, 1.708),
              (.028, s * .135, 1.671), (.010, s * .128, 1.651)],
             [.025, .023, .016, .009], "hair", "hair", head, segs=12, squash=.65)
    for i in range(4):
        cord([(.054, -.090 + i * .039, 1.760), (.092, -.071 + i * .035, 1.747),
              (.112, -.043 + i * .033, 1.724 + i * .008)],
             [.025, .023, .009], L.shade("hair", 1 + .035 * i), "hair", head, segs=12, squash=.55)
    # Low auburn bun with crossing locks and a little leather tie.
    orb((-.154, .020, 1.598), (.056, .070, .065), "hair", "hair", head, segs=20, rings=12)
    for j in range(3):
        cord([(-.177, -.028 + j * .020, 1.635), (-.205, -.013 + j * .020, 1.609),
              (-.200, .012 + j * .020, 1.574)], [.009, .012, .007],
             L.shade("hair", 1.08), "hair", head, segs=8)

    # Ranger hat: rolled irregular brim, pinched crown, real leather band.
    brim = L.lathe([(.133, 1.769), (.207, 1.761), (.281, 1.761), (.290, 1.769),
                    (.281, 1.781), (.211, 1.785), (.137, 1.791)],
                   segs=32, sy=1.08, cap_top=False, cap_bottom=False,
                   wobble=lambda i, s, a: 1 + .018 * math.sin(3 * a + .5))
    for v in brim.verts:
        a = math.atan2(v.co.y, v.co.x)
        v.co.z += .020 * math.sin(a) ** 2 + .007 * math.cos(a + .4)
    add(brim, "hat", "cloth", head)
    crown = _loft([(1.783, .143, .151, -.009), (1.805, .143, .148, -.012),
                   (1.855, .134, .140, -.017), (1.906, .117, .127, -.021),
                   (1.933, .085, .108, -.026), (1.938, .030, .083, -.027)], 24)
    for v in crown.verts:
        if v.co.z > 1.87:
            v.co.x -= .010 * math.exp(-(v.co.y / .05) ** 2)
            v.co.z -= .010 * math.exp(-(v.co.y / .045) ** 2)
    add(crown, "hat", "cloth", head)
    band = _loft([(1.793, .145, .153, -.010), (1.801, .147, .153, -.012),
                  (1.829, .142, .149, -.014), (1.835, .139, .146, -.015)], 24)
    add(band, "leather_dark", "leather", head, smooth=35)
    # Small brass warden pin on the front of the band.
    orb((.133, -.033, 1.814), (.007, .018, .018), "brass", "brass", head, segs=12, rings=6)

    m.view("face", (1.15, -0.35, 1.66), (0.0, 0.0, 1.62), 85)
    m.view("front", (3.2, 0.0, 1.0), (0.0, 0.0, 0.95), 50)
    m.view("back", (-2.6, 1.4, 1.2), (0.0, 0.0, 0.95), 50)
    m.bounds_vs("vs col_mara", (0.6, 0.6, 1.8), (0, 0, 0.9))
    # Downward ray grazes the forward, flat outsole edge, clear of the boot upper.
    m.probe("feet on ground", (.198, -.115, .5), (0, 0, -1), 0.0)
    triangles = sum(len(f.verts) - 2 for n in m.nodes for f in n.bm.faces)
    assert 6000 <= triangles <= 10000, f"Mara triangle budget: {triangles}"
    return m


MODELS = {"mara": mara}
