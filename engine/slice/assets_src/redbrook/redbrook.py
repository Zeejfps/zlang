"""Redbrook's closed building kit. Metres, Z up, +X front; deterministic seeds.

Build only with build_assets.sh --check engine/slice/assets_src/redbrook.
Stages: measured solid blockout, carpentry, roof covering, restrained lived-in detail.
Collision is recorded separately in records.rec; no Interior volume.
"""
import math
import random
import bmesh
from mathutils import Vector

RED = (0.55, 0.20, 0.14)
WEATHERED = (0.62, 0.30, 0.22)
WHITE = (0.82, 0.79, 0.72)
STRAW = (0.68, 0.58, 0.36)
EAVE = (0.52, 0.43, 0.27)
DETAIL = True


def block(L, m, size, at, mat, color, bevel=0.02, node=None, rot=None, paint=None):
    bm = L.box(size, bevel=bevel)
    L.xform(bm, at=at, rot=rot)
    m.add(node or m.root, bm, mat, paint or L.flat(color))


def solid(L, m, points, faces, mat, paint):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in points]
    for f in faces:
        bm.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    m.add(m.root, bm, mat, paint)


FACES = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
         (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]


def roof_slab(L, m, barn, sign):
    run, length, ridge, pitch, thick = ((3.95, 10.9, 7.15, math.tan(math.radians(40)), .18)
                                        if barn else (3.0, 7.7, 5.95, 1.0, .30))
    pts = []
    for dz in (-thick, 0):
        for u, v in ((0, -length / 2), (run, -length / 2), (run, length / 2), (0, length / 2)):
            u = u if u else -.035  # overlap at ridge, never weld two closed slabs' edges
            pts.append((v, sign * u, ridge - u * pitch + dz) if barn else
                       (sign * u, v, ridge - u * pitch + dz))
    solid(L, m, pts, FACES, 'wood_dark' if barn else 'thatch', L.flat('wood_dark' if barn else STRAW))


def footing(L, m, depth, width):
    block(L, m, (depth + .16, width + .16, .45), (0, 0, .225), 'stone', 'rock_warm', .025)
    if DETAIL:
        masonry(L, m, depth, width)


def wall_shell(L, m, depth, width, height, barn):
    block(L, m, (depth - .09, width - .09, height), (0, 0, .45 + height / 2), 'wood', RED, 0)
    # Closed triangular attic; roof intersects its upper edge.
    half = width / 2 if barn else depth / 2
    span = depth if barn else width
    z = .45 + height
    ridge = 7.0 if barn else 5.70
    verts = []
    for along in (-span / 2, span / 2):
        for cross, zz in ((-half, z - .04), (half, z - .04), (0, ridge)):
            verts.append((along, cross, zz) if barn else (cross, along, zz))
    solid(L, m, verts, [(0, 2, 1), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], 'wood', L.flat(RED))
    if DETAIL:
        board_walls(L, m, depth, width, height, barn)


def at_face(face, along, outward, z):
    # Right-handed local frame: X normal, Y along wall, Z vertical.
    a = math.radians(face)
    return (math.cos(a) * outward - math.sin(a) * along,
            math.sin(a) * outward + math.cos(a) * along, z)


def face_block(L, m, face, along, outward, z, size, mat, color, node=None, bevel=.012, paint=None):
    block(L, m, size, at_face(face, along, outward, z), mat, color,
          bevel, node, L.euler(z=face), paint)


def step(L, m, face, plane, width=1.6):
    # Two 18 cm rises bring the approach within 9 cm of the footing-top sill.
    for centre, depth, top in ((plane + .59, 1.14, .18), (plane + .30, .58, .36)):
        face_block(L, m, face, 0, centre, top / 2, (depth, width, top), 'stone_plain', 'rock_warm', bevel=.025)
        p = at_face(face, .15, centre + .15, 1)
        m.probe('approach step %.2f' % top, p, (0, 0, -1), top)


def kit_door(L, m, face, plane):
    node = m.node('door', origin=at_face(face, -.6, plane + .06, .45))
    face_block(L, m, face, 0, plane + .065, 1.525, (.12, 1.2, 2.15), 'wood_dark', 'wood_dark', node)
    for a in (-.65, .65):
        face_block(L, m, face, a, plane + .10, 1.55, (.22, .10, 2.20), 'wood', WHITE)
    face_block(L, m, face, 0, plane + .10, 2.65, (.22, 1.40, .10), 'wood', WHITE)
    if DETAIL:
        door_boards(L, m, node, face, plane, 0, 1.2, 2.15, .45, False, -1)
    step(L, m, face, plane)


def barn_doors(L, m):
    for sign, name in ((1, 'door_l'), (-1, 'door_r')):
        node = m.node(name, origin=(5.06, sign * 1.6, .45))
        block(L, m, (.13, 1.598, 3.2), (5.07, sign * .8, 2.05), 'wood', RED, node=node)
        if DETAIL:
            door_boards(L, m, node, 0, 5, sign * .8, 1.6, 3.2, .45, True, sign)
    for y in (-1.66, 1.66):
        block(L, m, (.24, .12, 3.25), (5.10, y, 2.075), 'wood', WHITE)
    block(L, m, (.24, 3.44, .12), (5.10, 0, 3.71), 'wood', WHITE)
    step(L, m, 0, 5, 3.55)


# Review 1: the tapered chimney uses a .70 m fitted box. The manager must
# carry that size into col_redbrook_house; approved content records stay untouched.
HOUSE_COLLISION = [((5.16, 7.16, 3.15), (0, 0, 1.575)),
                   ((3.40, 7.0, 1), (0, 0, 3.65)),
                   ((1.40, 7.0, 1), (0, 0, 4.65)),
                   ((.36, 7.0, .55), (0, 0, 5.425)),
                   ((.70, .70, 6.85), (-.9, -3.5, 3.425)),
                   ((1.14, 1.6, .18), (3.09, 0, .09)),
                   ((.58, 1.6, .36), (2.80, 0, .18))]
BARN_COLLISION = [((10.16, 7.16, 4.05), (0, 0, 2.025)),
                  ((10, 5.60, .70), (0, 0, 4.40)),
                  ((10, 3.90, .70), (0, 0, 5.10)),
                  ((10, 2.20, .70), (0, 0, 5.80)),
                  ((10, .55, .60), (0, 0, 6.45)),
                  ((1.14, 3.55, .18), (5.59, 0, .09)),
                  ((.58, 3.55, .36), (5.30, 0, .18)),
                  ((1.6, 1.14, .18), (0, 4.09, .09)),
                  ((1.6, .58, .36), (0, 3.80, .18))]


def finish(m, collision):
    for i, (size, at) in enumerate(collision):
        m.bounds_vs('collision box %d' % (i + 1), size, at)
    m.view('far60m', (48, -36, 4.65), (0, 0, 3), 50)
    check_closed_topology(m)


def check_closed_topology(m):
    """Catch coincident kit joints during the prescribed build, at the checker's 0.1 mm weld."""
    from collections import Counter
    edges = Counter()
    for node in m.nodes:
        bm = node.bm.copy()
        bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method='BEAUTY', ngon_method='BEAUTY')
        for f in bm.faces:
            ps = [tuple(round(c * 10000) for c in v.co + node.origin) for v in f.verts]
            for i in range(3):
                edges[tuple(sorted((ps[i], ps[(i + 1) % 3])))] += 1
        bm.free()
    bad = [e for e, count in edges.items() if count != 2]
    if bad:
        raise ValueError('%s: %d non-closed/manifold edges: %s' % (m.name, len(bad), bad[:4]))
    print('CHECK ok  %s closed topology: every welded edge has two triangles' % m.name)


def redbrook_house(L):
    m = L.Model('redbrook_house', seed=9107)
    footing(L, m, 5, 7)
    wall_shell(L, m, 5, 7, 2.7, False)
    if DETAIL:
        thatched_roof(L, m)
    else:
        for s in (-1, 1):
            roof_slab(L, m, False, s)
    fieldstone_chimney(L, m)
    kit_door(L, m, 0, 2.5)
    if DETAIL:
        house_detail(L, m)
    finish(m, HOUSE_COLLISION)
    return m


def redbrook_barn(L):
    m = L.Model('redbrook_barn', seed=9108)
    footing(L, m, 10, 7)
    wall_shell(L, m, 10, 7, 3.6, True)
    for s in (-1, 1):
        roof_slab(L, m, True, s)
    barn_doors(L, m)
    kit_door(L, m, 90, 3.5)
    if DETAIL:
        barn_detail(L, m)
    finish(m, BARN_COLLISION)
    return m


MODELS = {'redbrook_house': redbrook_house, 'redbrook_barn': redbrook_barn}


def paint_red(L, tone, ztop):
    def paint(co, normal, rng):
        wear = .30 * max(0, min(1, (co.z - 1.1) / max(1, ztop - 1.1)))
        c = L.mix(tone, WEATHERED, wear)
        if max(abs(normal.x), abs(normal.y), abs(normal.z)) < .93:
            c = L.mix(c, WEATHERED, .35)
        return L.shade(c, 1 - .15 * max(0, min(1, (.72 - co.z) / .27)))
    return paint


def upright_board(L, m, face, along, plane, width, bottom, top, tone, depth=.07,
                  mat='wood', node=None, bevel=.022):
    # Only the exposed long edges need chamfers. A swept cross-section keeps the
    # closed board much cheaper than bevelling and slicing all twelve box edges.
    d, w = depth / 2, width / 2
    b = min(bevel, depth * .4, width * .2)
    section = [(-d, -w), (d - b, -w), (d, -w + b), (d, w - b), (d - b, w), (-d, w)] if b else [(-d, -w), (d, -w), (d, w), (-d, w)]
    h, bm = top - bottom, bmesh.new()
    count = math.ceil(h / (1.8 if b else 2.4))
    rings = []
    for j in range(count + 1):
        rings.append([bm.verts.new((x, y, -h / 2 + h * j / count)) for x, y in section])
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    for ra, rb in zip(rings, rings[1:]):
        for i in range(len(section)):
            j = (i + 1) % len(section)
            bm.faces.new((ra[i], ra[j], rb[j], rb[i]))
    L.xform(bm, at=at_face(face, along, plane, (bottom + top) / 2), rot=L.euler(z=face))
    m.add(node or m.root, bm, mat, paint_red(L, tone, top) if mat == 'wood' and tone != WHITE
          else L.wood_paint(tone, worn=WHITE if tone == WHITE else 'wood', base_dark=.10, z0=.45, z1=.72))


def board_walls(L, m, depth, width, height, barn):
    ztop = .45 + height
    for face, span, plane in ((0, width, depth / 2), (180, width, depth / 2),
                              (90, depth, width / 2), (270, depth, width / 2)):
        n = round(span / .25)
        w = span / n
        is_gable = (face in (0, 180)) == barn
        for i in range(n):
            a = -span / 2 + (i + .5) * w
            z1 = ztop
            if is_gable:
                z1 = (6.99 - abs(a) * math.tan(math.radians(40))) if barn else (5.70 - abs(a))
            tone = L.shade(L.mix(RED, WEATHERED, .65 if i % 7 == 2 else .10), m.rng.uniform(.92, 1.07))
            upright_board(L, m, face, a, plane - .012, w - .008, .445 + m.rng.uniform(-.012, .006), z1, tone)
            if i:
                a0 = -span / 2 + i * w
                t = ztop if not is_gable else ((6.96 - abs(a0) * math.tan(math.radians(40))) if barn else (5.67 - abs(a0)))
                # Batten face is exactly 3 cm proud of the board's face.
                upright_board(L, m, face, a0, plane + .038, .052, .45 + m.rng.uniform(-.01, .01), t,
                              L.shade(tone, .93), depth=.03, bevel=0)
        for a in (-span / 2 + .06, span / 2 - .06):
            upright_board(L, m, face, a, plane + .04, .12, .44, ztop + .02, WHITE, depth=.10)


def masonry(L, m, depth, width):
    # Two low courses, deliberately different lengths and tones; quoins are cut rocks.
    for face, span, plane in ((0, width, depth / 2 + .08), (180, width, depth / 2 + .08),
                              (90, depth, width / 2 + .08), (270, depth, width / 2 + .08)):
        for row in range(2):
            start = -span / 2 + .20
            end = span / 2 - .20
            while start < end - .06:
                w = min(m.rng.uniform(.48, .78), end - start)
                half = (w - .015) / 2
                poly = [(-.05, -half), (.025, -half), (.05, -half + .025),
                        (.05, half - .025), (.025, half), (-.05, half)]
                bm = L.prism(poly, -.1065, .1065)
                centre = at_face(face, start + w / 2, plane - .03 + m.rng.uniform(-.008, .008), .114 + row * .218)
                L.xform(bm, at=centre, rot=L.euler(z=face))
                m.add(m.root, bm, 'stone', L.flat(L.shade('rock_warm', m.rng.uniform(.88, 1.09))))
                start += w
    for sx in (-1, 1):
        for sy in (-1, 1):
            for row in range(2):
                size = (.38 + m.rng.uniform(-.035, .035), .38 + m.rng.uniform(-.03, .03), .22)
                bm = L.faceted_rock(size, seed=m.rng.randrange(99999), subdiv=2, rough=.12, cuts=4)
                L.xform(bm, at=(sx * (depth / 2 - .10), sy * (width / 2 - .10), .12 + row * .215))
                m.add(m.root, bm, 'stone_plain', L.flat(L.shade('rock', m.rng.uniform(.93, 1.10))))


def beam(L, m, p, q, width, depth, mat, color, node=None):
    p, q = Vector(p), Vector(q)
    delta = q - p
    bm = L.box((depth, width, delta.length), bevel=min(.018, width * .18))
    # Cross-section local X/Y, beam axis Z.
    L.xform(bm, at=(p + q) / 2, rot=Vector((0, 0, 1)).rotation_difference(delta.normalized()))
    m.add(node or m.root, bm, mat, L.wood_paint(color, worn=color))


def ring(L, m, centre, radius, thickness, mat='iron', color='iron', face=0, node=None, segs=12):
    pts = [at_face(face, radius * math.cos(i * 2 * math.pi / segs), 0,
                   radius * math.sin(i * 2 * math.pi / segs)) for i in range(segs)]
    pts = [Vector(p) + Vector(centre) for p in pts]
    bm = L.tube(pts, thickness, segs=6, closed=True)
    m.add(node or m.root, bm, mat, L.flat(color))


def door_boards(L, m, node, face, plane, centre, width, height, sill, red, hinge):
    n = round(width / .20)
    for i in range(n):
        a = centre - width / 2 + (i + .5) * width / n
        tone = L.shade(RED if red else 'wood_dark', m.rng.uniform(.91, 1.09))
        upright_board(L, m, face, a, plane + .135, width / n - .01, sill + .012,
                      sill + height - .012, tone, mat='wood' if red else 'wood_dark', node=node)
    for z in (sill + .35, sill + height - .35):
        face_block(L, m, face, centre, plane + .185, z, (.055, width - .14, .11),
                   'wood' if red else 'iron', WHITE if red else 'iron', node, bevel=.012)
        if not red:
            face_block(L, m, face, centre + hinge * (width / 2 - .08), plane + .20, z,
                       (.08, .08, .21), 'iron', 'iron', node)
    if red:
        beam(L, m, at_face(face, centre - width / 2 + .10, plane + .19, sill + .40),
             at_face(face, centre + width / 2 - .10, plane + .19, sill + height - .40),
             .13, .065, 'wood', WHITE, node)
        for z in (sill + .35, sill + height - .35):
            face_block(L, m, face, centre + hinge * (width / 2 - .16), plane + .225, z,
                       (.06, .25, .08), 'iron', 'iron', node)
    pull = centre - hinge * (width / 2 - .20)
    face_block(L, m, face, pull, plane + .205, sill + 1.05, (.08, .10, .18), 'iron', 'iron', node)
    ring(L, m, at_face(face, pull, plane + .26, sill + 1.00), .075, .025, face=face, node=node)


def window(L, m, face, along, plane, width=.7, height=.9, sill=1.45):
    # The pane sits 5 cm in front of the curtain; both remain in front of the closed wall.
    for a, z, sz in ((along - width / 2 - .05, sill + height / 2, (.22, .10, height + .2)),
                      (along + width / 2 + .05, sill + height / 2, (.22, .10, height + .2)),
                      (along, sill - .05, (.22, width + .04, .10)),
                      (along, sill + height + .05, (.22, width + .04, .10))):
        face_block(L, m, face, a, plane + .12, z, sz, 'wood', WHITE)
    for i in range(4):
        a = along - width / 2 + (i + .5) * width / 4
        face_block(L, m, face, a, plane + .065, sill + height / 2,
                   (.045, width / 4 + .006, height + .02), 'cloth',
                   L.shade((.68, .67, .49), 1 + .035 * (i % 2)), bevel=.012)
    face_block(L, m, face, along, plane + .115, sill + height / 2,
               (.025, width, height), 'glass', 'glass', bevel=0)
    for size in ((.08, .055, height), (.08, width, .055)):
        face_block(L, m, face, along, plane + .18, sill + height / 2, size, 'wood', WHITE)
    face_block(L, m, face, along, plane + .17, sill - .09, (.34, width + .32, .08), 'wood', WHITE)
    for sign in (-1, 1):
        centre = along + sign * (width * .75 + .14)
        for j in (-1, 1):
            upright_board(L, m, face, centre + j * width / 8, plane + .07, width / 4 - .008,
                          sill - .02, sill + height + .02, L.shade('wood_dark', 1.04 + j * .06),
                          mat='wood_dark', depth=.08, bevel=.015)
        for z in (sill + .15, sill + height - .15):
            face_block(L, m, face, centre, plane + .125, z, (.05, width / 2, .065), 'wood_dark', 'wood_dark')


def thatched_roof(L, m):
    # Isolate revision randomness, then replay the approved roof's draws below.
    # Door, windows and firewood must keep their exact original geometry/paint.
    approved_rng = m.rng
    m.rng = random.Random(19107)
    rt = math.sqrt(.5)

    def wave(y, row):
        return .020 * math.sin(y * 3.2 + row * .8)

    def centre(u, y):
        return 5.75 - u - .035 * math.cos(y * math.pi / 7.7)

    def point(sign, u, y, normal):
        return (sign * (u + normal * rt), y, centre(u, y) + normal * rt)

    # Four full, overlapping coats of straw. Thickness is measured normal to
    # the 45-degree slope: .28 m, rising to .315 at the 3.5 cm course lip.
    for sign in (-1, 1):
        for row in range(4):
            # Broad bundles retain the approved hand-laid straw rhythm; their
            # ends overlap inside adjacent bundles, so every piece is closed.
            for bundle in range(14):
                pts, rings = [], []
                y0 = -3.76 + 7.52 * bundle / 14
                y1 = -3.76 + 7.52 * (bundle + 1) / 14
                for j, y in enumerate((y0 - .005, (y0 + y1) / 2, y1 + .005)):
                    bulge = .004 if j == 1 else -.004
                    u0 = -.065 if row == 0 else row * .7125 - .095 + wave(y, row - 1)
                    u1 = (row + 1) * .7125 + wave(y, row)
                    section = [(u0, .14 + bulge), ((u0 + u1) / 2, .166 + bulge),
                               (u1, .175 + bulge)]
                    if row == 3:
                        # A semicircular 30 cm toe, tangent to the surface.
                        section = [(u0, .14 + bulge), ((u0 + u1) / 2, .153 + bulge)]
                        for k in range(9):
                            a = math.pi * k / 8
                            section.append((u1 + .15 * math.sin(a) * rt,
                                            .15 * math.cos(a)))
                    else:
                        section += [(u1 + .012, .153 + bulge), (u1 + .008, -.14)]
                    section += [(u0, -.14)]
                    ring = []
                    for u, normal in section:
                        ring.append(len(pts))
                        pts.append(point(sign, u, y, normal))
                    rings.append(ring)
                fs = [list(reversed(rings[0])), rings[-1]]
                for ra, rb in zip(rings, rings[1:]):
                    for i in range(len(ra)):
                        k = (i + 1) % len(ra)
                        fs.append((ra[i], ra[k], rb[k], rb[i]))
                bm = bmesh.new()
                vs = [bm.verts.new(p) for p in pts]
                for f in fs:
                    bm.faces.new([vs[i] for i in f])
                bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
                tone = L.shade(STRAW, (1.015, .985, 1.025, .98)[row] * m.rng.uniform(.97, 1.03))
                m.add(m.root, bm, 'thatch', L.gradient_z(EAVE, tone, 2.7, 5.8, jitter=0), smooth=55)
        # Soft rolled verges cover the cut ends of all four coats. The rolls
        # remain embedded, with a .30 m diameter and gently uneven silhouette.
        for side in (-1, 1):
            pts = []
            for j in range(17):
                u = -.035 + 2.92 * j / 16
                y = side * (3.72 + .012 * math.sin(u * 5.2))
                pts.append((sign * u, y, centre(u, y)))
            m.add(m.root, L.tube(pts, .15, segs=12), 'thatch',
                  L.gradient_z(EAVE, STRAW, 2.7, 5.8, jitter=0), smooth=55)
    # Keep the approved darker, gently sagging ridge roll.
    pts = [(0, y, 5.90 - .04 * math.cos(y * math.pi / 7.7)) for y in (-3.89, -2.6, -1.3, 0, 1.3, 2.6, 3.89)]
    m.add(m.root, L.tube(pts, .20, segs=10, squash=1.25), 'thatch', L.flat(L.shade(STRAW, .82)), smooth=55)
    roof_trim(L, m, False)
    m.rng = approved_rng
    for _ in range(44):
        m.rng.uniform(.95, 1.05)
        m.rng.randrange(1 << 30)
    for _ in range(7):  # ridge plus six unchanged white trim pieces
        m.rng.randrange(1 << 30)
    m.bounds_vs('revised thatch envelope', (6, 7.78, 3.55), (0, 0, 4.375), material='thatch')


def fieldstone_chimney(L, m):
    approved_rng = m.rng
    m.rng = random.Random(29107)
    # One tapered masonry shaft: the shared fieldstone detail supplies stones,
    # without modelled brick joints. Top remains at the approved 6.85 m.
    bm = L.box((.80, .80, 6.73), bevel=.022, taper=(.875, .875))
    L.xform(bm, at=(-.9, -3.5, 3.365))
    m.add(m.root, bm, 'stone', L.gradient_z(L.shade('rock_warm', .93), 'rock_warm', 0, 6.73, jitter=0))
    block(L, m, (.80, .80, .12), (-.9, -3.5, 6.79), 'stone_plain', 'rock', .022)
    # A handful of large, irregular corner stones, never repeating courses.
    for i, (z, sx, sy) in enumerate(((.65, -1, -1), (1.80, 1, -1),
                                    (3.18, -1, -1), (4.65, 1, -1),
                                    (5.68, -1, -1), (6.30, 1, 1))):
        size = (.28 + .025 * (i % 3), .31 - .018 * (i % 2), .32 + .035 * (i % 3))
        half = .4 - .05 * z / 6.73
        bm = L.faceted_rock(size, seed=39107 + i, subdiv=2, rough=.13, cuts=5)
        # Seat the broad faces at the corner, then dress them back to a
        # 2.5 cm projection. This exposes stones, rather than tiny rock tips.
        for v in bm.verts:
            v.co.x = sx * min(sx * v.co.x + half - .055, half + .025)
            v.co.y = sy * min(sy * v.co.y + half - .060, half + .025)
        L.xform(bm, at=(-.9, -3.5, z))
        m.add(m.root, bm, 'stone_plain', L.flat(L.shade('rock_warm', .92 + .035 * (i % 4))))
    m.rng = approved_rng
    for _ in range(2):  # approved shaft and cap additions
        m.rng.randrange(1 << 30)


def roof_trim(L, m, barn):
    if barn:
        for s in (-1, 1):
            block(L, m, (10.94, .15, .18), (0, s * 3.90, 3.75), 'wood', WHITE, .025)
        for x in (-5.43, 5.43):
            for s in (-1, 1):
                beam(L, m, (x, 0, 7.00), (x, s * 3.98, 3.66), .17, .13, 'wood', WHITE)
    else:
        for s in (-1, 1):
            block(L, m, (.14, 7.72, .14), (s * 2.85, 0, 2.69), 'wood', WHITE, .025)
        for y in (-3.79, 3.79):
            for s in (-1, 1):
                beam(L, m, (0, y, 5.64), (s * 2.89, y, 2.75), .17, .12, 'wood', WHITE)


def shingles(L, m):
    pitch = math.tan(math.radians(40))
    for sign in (-1, 1):
        for row in range(14):
            u0 = row * 3.95 / 14 if row else -.04
            u1 = (row + 1) * 3.95 / 14 + .055
            points, rings = [], []
            # A visible row is a closed continuous strip with a hand-cut lower edge.
            for i in range(17):
                x = -5.45 + i * 10.9 / 16
                jag = m.rng.uniform(-.025, .025)
                v = u1 + jag
                sag = -.035 * math.cos(x * math.pi / 10.9)
                rings.append(list(range(len(points), len(points) + 4)))
                for u, lift in ((u0, .015), (v, .015), (v, .085), (u0, .025)):
                    points.append((x, sign * u, 7.15 - pitch * u + lift + sag))
            fs = [list(reversed(rings[0])), rings[-1]]
            for a, b in zip(rings, rings[1:]):
                for k in range(4):
                    j = (k + 1) % 4
                    fs.append((a[k], a[j], b[j], b[k]))
            tone = L.shade(L.mix('wood_dark', 'wood_grey', .28), m.rng.uniform(.90, 1.10))
            solid(L, m, points, fs, 'wood_dark', L.flat(tone))
    roof_trim(L, m, True)
    # Short joined ridge pieces sag through the centre by 3.5 cm.
    for i in range(8):
        x = -5.48 + (i + .5) * 10.96 / 8
        block(L, m, (1.40, .28, .17), (x, 0, 7.15 - .035 * math.cos(x * math.pi / 10.96)),
              'wood_dark', L.shade('wood_dark', m.rng.uniform(.96, 1.08)), .025)


def house_detail(L, m):
    for a in (-1.86, 1.86):
        window(L, m, 0, a, 2.5)
    window(L, m, 270, 1.08, 3.5)
    window(L, m, 90, 0, 3.5)
    # Preserve the approved firewood RNG state after removing 42 brick blocks:
    # each old block jittered eight corners, selected a tone, then called add.
    for _ in range(42):
        for _ in range(24):
            m.rng.uniform(-1, 1)
        m.rng.uniform(.88, 1.10)
        m.rng.randrange(1 << 30)
    # Exactly two extras: a bench beside the entrance and stacked split firewood at +Y.
    for y in (1.27, 2.45):
        for x in (2.69, 3.03):
            block(L, m, (.11, .13, .48), (x, y, .24), 'wood', 'wood_dark', .02)
    for x in (2.67, 2.87, 3.07):
        block(L, m, (.19, 1.55, .10), (x, 1.86, .49), 'wood', L.shade('wood', 1 + (x - 2.8) * .2), .02)
    for y in (1.27, 2.45):
        block(L, m, (.46, .10, .13), (2.87, y, .22), 'wood', 'wood_dark')
    for row in range(3):
        for col in range(6 - row):
            x = -1.5 + col * .29 + row * .145
            z = .15 + row * .25
            end = 4.18 + m.rng.uniform(-.04, .04)
            bm = L.tube([(x, 3.48, z), (x + .02, end, z)],
                        [.155, .145], segs=7)
            m.add(m.root, bm, 'wood_dark', L.flat(L.shade('wood_dark', m.rng.uniform(.87, 1.13))))
            bm = L.tube([(x + .02, end - .008, z), (x + .02, end + .018, z)], .125, segs=7)
            m.add(m.root, bm, 'wood', L.flat(L.shade('wood', m.rng.uniform(.94, 1.10))))
    m.view('rear', (-12, 14, 8), (0, 0, 2.5), 48)


def barn_detail(L, m):
    shingles(L, m)
    for face in (90, 270):
        for a in (-2.8, 2.8):
            window(L, m, face, a, 3.5, .6, .6, 2.45)
    # Shut loft hatch, framed and braced in the same kit.
    for i in range(6):
        upright_board(L, m, 0, -.5 + i * .2, 5.10, .19, 4.5, 5.7,
                      L.shade(RED, m.rng.uniform(.94, 1.08)))
    for y in (-.65, .65):
        block(L, m, (.23, .10, 1.40), (5.12, y, 5.10), 'wood', WHITE)
    for z in (4.45, 5.75):
        block(L, m, (.23, 1.24, .10), (5.12, 0, z), 'wood', WHITE)
    beam(L, m, (5.17, -.52, 4.62), (5.17, .52, 5.58), .10, .06, 'wood', WHITE)
    block(L, m, (1.12, .20, .22), (5.24, 0, 7.00), 'wood_dark', 'wood_dark', .025)
    beam(L, m, (5.03, 0, 6.25), (5.68, 0, 6.94), .13, .13, 'wood_dark', 'wood_dark')
    # Pulley wheel in the XZ plane, hung on two chunky iron cheeks.
    for y in (-.09, .09):
        block(L, m, (.10, .055, .34), (5.68, y, 6.79), 'iron', 'iron', .012)
    ring(L, m, (5.68, 0, 6.65), .14, .045, face=90, segs=12)
    bm = L.tube([(5.81, 0, 6.66), (5.83, 0, 6.22), (5.80, .02, 5.78), (5.76, .03, 5.38)], .034, segs=8)
    m.add(m.root, bm, 'rope', L.flat('rope'))
    # Exactly two extras: chunky loft hay and one leaning wheel.
    for i in range(7):
        y = -.5 + i * .16 + m.rng.uniform(-.025, .025)
        end = (m.rng.uniform(5.32, 5.52), y + m.rng.uniform(-.05, .05), m.rng.uniform(4.27, 4.46))
        bm = L.tube([(5.04, y, 4.55), (5.23, y + .02, 4.57), end],
                    [m.rng.uniform(.09, .12), .09, .045], segs=6)
        m.add(m.root, bm, 'thatch', L.flat(L.shade(STRAW, m.rng.uniform(.93, 1.08))))
    wheel(L, m)
    m.view('rear', (-16, 14, 9), (0, 0, 3), 48)


def wheel(L, m):
    centre = Vector((3.45, -3.72, .57))
    # Lean the top into the barn; lowest rim point is at ground level.
    rot = L.euler(x=-16)
    def pt(v):
        return centre + rot @ Vector(v)
    for radius, thick, material, tone in ((.49, .075, 'wood', 'wood'), (.55, .035, 'iron', 'iron')):
        pts = [pt((radius * math.cos(i * math.pi / 8), 0, radius * math.sin(i * math.pi / 8))) for i in range(16)]
        m.add(m.root, L.tube(pts, thick, segs=6, closed=True), material, L.flat(tone))
    m.add(m.root, L.tube([pt((0, -.14, 0)), pt((0, .14, 0))], .12, segs=10), 'wood_dark', L.flat('wood_dark'))
    for i in range(10):
        a = i * math.pi / 5
        beam(L, m, pt((.06 * math.cos(a), 0, .06 * math.sin(a))), pt((.49 * math.cos(a), 0, .49 * math.sin(a))),
             .065, .07, 'wood', L.shade('wood', .92 + .02 * i))
