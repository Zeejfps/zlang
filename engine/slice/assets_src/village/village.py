"""Redbrook yard kit. Metres, Z up, +X front; seeded, closed parts.

Only build through build_assets.sh --check engine/slice/assets_src/village.
Collision is intentionally coarse and static; fence placement pitch is 2.5 m.
"""
import math
import bmesh
from mathutils import Vector

RED = (.55, .20, .14)
WEATHERED = (.62, .30, .22)
WHITE = (.82, .79, .72)
CREAM = (.80, .74, .60)
PAPER = (.82, .78, .66)
FACES = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
         (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]


def woodpaint(L, tone, worn='wood_light', base=0):
    # Per-part tone, smooth dirt gradient, worn chamfers; no speckle or lighting.
    def paint(co, n, rng):
        c = L.mix(tone, worn, .36) if max(abs(a) for a in n) < .93 else L.col(tone)
        return L.shade(c, 1 - base * max(0, 1 - co.z / .28))
    return paint


def timber(L, m, size, at, color='wood', mat='wood', rot=None,
           bevel=.008, jitter=.002, taper=None):
    bm = L.box(size, bevel=bevel, jitter=jitter, rng=m.rng, taper=taper)
    L.xform(bm, at=at, rot=rot)
    c = L.shade(color, m.rng.uniform(.92, 1.08))
    m.add(m.root, bm, mat, woodpaint(L, c, WEATHERED if color == RED else
                                   WHITE if color == WHITE else 'wood_light', .13))


def beam(L, m, a, b, width, depth, color='wood_dark', mat='wood_dark'):
    a, b = Vector(a), Vector(b)
    d = b - a
    bm = L.plank(d.length, width, depth, bevel=.007, rng=m.rng,
                 end_jitter=.004, jitter=.001)
    L.xform(bm, at=(a + b) / 2, rot=Vector((1, 0, 0)).rotation_difference(d))
    m.add(m.root, bm, mat, woodpaint(L, L.shade(color, m.rng.uniform(.93, 1.07))))


def solid(points, faces=FACES):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in points]
    for f in faces:
        bm.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def tube(L, m, pts, rad, mat, color, segs=8, closed=False):
    m.add(m.root, L.tube(pts, rad, segs=segs, closed=closed), mat, L.flat(color), smooth=60)


def ring(L, m, radius, thick, low, high, at, mat, color, segs=12):
    # A closed rectangular-section hoop, including its inside and underside.
    bm = L.lathe([(radius-thick, low), (radius, low), (radius, high),
                  (radius-thick, high), (radius-thick, low)], segs=segs,
                 cap_bottom=False, cap_top=False)
    L.xform(bm, at=at)
    m.add(m.root, bm, mat, L.flat(color))


COLLISION = {
    'well': [((1.6, 1.6, .8), (0, 0, .4))] +
            [((.14, .14, 2.1), (0, y, 1.05)) for y in (-.70, .70)],
    'market_stall': [((.60, 2.6, .95), (.50, 0, .475))] +
                    [((.12, .12, h), (x, y, h/2))
                     for x, h in ((-.70, 2.6), (.70, 2.3)) for y in (-1.20, 1.20)],
    'notice_board': [((.30, 1.56, 2.2), (0, 0, 1.1))],
    'fence_a': [((2.5, .12, 1.15), (0, .02, .575))],
}


def finish(m):
    # These source checks run inside the prescribed Blender command, even if
    # the engine-side checker cannot compile. They do not waive any engine rule.
    bm = m.root.bm.copy()
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.0001)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    assert all(len(e.link_faces) == 2 for e in bm.edges), m.name + ': unclosed/nonmanifold part'
    assert all(f.calc_area() >= 1e-10 for f in bm.faces), m.name + ': degenerate triangle'
    assert len(bm.faces) <= (4000 if m.name in ('well', 'market_stall') else 3000), m.name + ': budget'
    lo = Vector(tuple(min(v.co[i] for v in bm.verts) for i in range(3)))
    hi = Vector(tuple(max(v.co[i] for v in bm.verts) for i in range(3)))
    for size, at in COLLISION[m.name]:
        assert all(lo[i]-.0001 <= at[i]-size[i]/2 and
                   at[i]+size[i]/2 <= hi[i]+.0001 for i in range(3)), m.name + ': collision bounds'
    print('CHECK ok  %s source: closed, manifold, nondegenerate, budget, collision bounds; size %s' %
          (m.name, tuple(round(v, 4) for v in hi-lo)))
    bm.free()
    for i, (size, at) in enumerate(COLLISION[m.name]):
        m.bounds_vs('static box %d' % (i+1), size, at)
    return m


def sector(L, a0, a1, inner, outer, z0, z1, divisions=2, bevel=0):
    angles = [a0 + (a1-a0)*i/divisions for i in range(divisions+1)]
    poly = [(outer*math.cos(a), outer*math.sin(a)) for a in angles]
    poly += [(inner*math.cos(a), inner*math.sin(a)) for a in reversed(angles)]
    bm = L.prism(poly, z0, z1)
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1,
                        affect='EDGES', clamp_overlap=True)
    return bm


def well(L):
    m = L.Model('well', seed=91010)
    r = m.rng
    # Recessed masonry core seals the joints without hiding the laid courses.
    ring(L, m, .785, .280, .002, .659, (0, 0, 0), 'stone', 'rock_dark', 24)
    # Bonded courses: staggered joints and varied proud stones, no repeated noise.
    for row in range(3):
        for k in range(12):
            a = math.tau*(k + .5*(row % 2))/12
            bm = sector(L, a+.004, a+math.tau/12-.004, .50,
                        .80+r.uniform(-.005, .012), row*.22,
                        (row+1)*.22+.004, divisions=2)
            m.add(m.root, bm, 'stone', woodpaint(L, L.shade('rock_warm', r.uniform(.90, 1.08)), 'rock', .12))
    # Coping: sixteen individually chamfered, faceted cap stones, 0.8 m rim.
    for k in range(16):
        a = math.tau*k/16
        bm = sector(L, a+.003, a+math.tau/16-.003, .49, .82+r.uniform(-.008, .008),
                    .65, .80+r.uniform(-.004, .004), divisions=1, bevel=.010)
        m.add(m.root, bm, 'stone_plain', woodpaint(L, L.shade('rock', r.uniform(.93, 1.08)), 'rock_warm'))
    water = L.lathe([(.508, .177), (.508, .20)], segs=24)
    m.add(m.root, water, 'stone_plain', L.flat((.10, .13, .14)))
    for y in (-.70, .70):
        timber(L, m, (.14, .14, 2.1), (0, y, 1.05), taper=(.94, .92), jitter=0)
        beam(L, m, (-.58, y, 2.04), (.58, y, 2.04), .10, .09)
        for s in (-1, 1):
            beam(L, m, (s*.58, y, 2.04), (0, y, 2.46), .07, .075)
    # Thick shingle courses with broken ends and a 2.5 cm ridge sag.
    pitch = math.tan(math.radians(35))
    for s in (-1, 1):
        for row in range(3):
            for k in range(3):
                y = -.633 + k*.633
                u = .107 + row*.21
                sag = .025*(1-(y/.95)**2)
                bm = L.plank(.26/math.cos(math.radians(35)), .638, .045,
                             bevel=.008, rng=r, end_jitter=.010, jitter=.002)
                L.xform(bm, at=(s*u, y, 2.49-u*pitch-sag+row*.006),
                        rot=L.euler(y=s*35))
                m.add(m.root, bm, 'wood_dark', woodpaint(L, L.shade('wood_dark', r.uniform(.90, 1.10))))
    beam(L, m, (0, -.95, 2.515), (0, 0, 2.49), .095, .065)
    beam(L, m, (0, 0, 2.49), (0, .95, 2.515), .095, .065)
    tube(L, m, [(0, -.79, 1.51), (0, .84, 1.51)], .08, 'wood', 'wood', 12)
    tube(L, m, [(0, .80, 1.51), (0, .94, 1.51), (.22, .94, 1.51),
                      (.22, 1.04, 1.51)], .024, 'iron', 'iron')
    tube(L, m, [(.22, 1.02, 1.51), (.22, 1.16, 1.51)], .034, 'wood', 'wood_light')
    # Rope coil is wound around the axle; the drop and bucket bail meet.
    pts = [(.087*math.cos(i*math.tau/12), -.09+i*.18/36,
            1.51+.087*math.sin(i*math.tau/12)) for i in range(37)]
    tube(L, m, pts, .012, 'rope', 'rope', 6)
    tube(L, m, [(.087, 0, 1.51), (.10, 0, 1.34), (.10, 0, 1.235)], .013, 'rope', 'rope', 6)
    # Open bucket with a closed material shell and bottom; hanging above the rim.
    bx = .10
    bm = L.lathe([(.105, .84), (.145, 1.08), (.124, 1.08), (.086, .865)], segs=12)
    L.xform(bm, at=(bx, 0, 0))
    m.add(m.root, bm, 'wood', woodpaint(L, 'wood', 'wood_light'))
    for rad, z in ((.119, .88), (.143, 1.025)):
        ring(L, m, rad, .013, z, z+.032, (bx, 0, 0), 'iron', 'iron')
    tube(L, m, [(bx, -.135, 1.055), (bx, -.13, 1.18), (bx, 0, 1.245),
                (bx, .13, 1.18), (bx, .135, 1.055)], .014, 'iron', 'iron', 6)
    m.view('detail', (3.1, 3.7, 2.75), (0, 0, 1.15), 58)
    m.view('far30m', (24, -18, 2.1), (0, 0, 1.25), 50)
    return finish(m)


def awning(L, m):
    # One watertight slab, 5 cm thick. Shared stripe boundaries carry sharp
    # corner colours (not duplicate overlapping surfaces). Four cm catenary sag.
    nx, ny = 6, 11
    bm = bmesh.new()
    layers = []
    for dz in (0, .05):
        rows = []
        for i in range(nx+1):
            t = i/nx
            x = -.88+1.76*t
            rows.append([bm.verts.new((x, -1.375+j*.25,
                         2.63-.30*t-.04*math.sin(math.pi*t)+dz)) for j in range(ny+1)])
        layers.append(rows)
    for k in (0, 1):
        for i in range(nx):
            for j in range(ny):
                bm.faces.new((layers[k][i][j], layers[k][i+1][j],
                              layers[k][i+1][j+1], layers[k][i][j+1]))
    for j in range(ny):
        for i in (0, nx):
            bm.faces.new((layers[0][i][j], layers[0][i][j+1], layers[1][i][j+1], layers[1][i][j]))
    for i in range(nx):
        for j in (0, ny):
            bm.faces.new((layers[0][i][j], layers[0][i+1][j], layers[1][i+1][j], layers[1][i][j]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    previous = set(m.root.bm.faces)
    m.add(m.root, bm, 'cloth', L.flat(CREAM), smooth=65)
    for f in m.root.bm.faces:
        if f in previous:
            continue
        stripe = min(10, int((f.calc_center_median().y+1.375)/.25))
        color = L.lin(L.shade(CREAM if stripe%2 == 0 else RED, .97+.012*(stripe%3)))
        for loop in f.loops:
            loop[m.root.col] = (*color, 1)
    # Each scallop is a closed cloth prism; tops penetrate the main slab.
    for j in range(11):
        y = -1.375+j*.25
        poly = [(y, 2.355), (y, 2.24)]
        poly += [(y+.25*t, 2.24-.085*math.sin(math.pi*t)) for t in (.2, .4, .6, .8, 1)]
        poly += [(y+.25, 2.355)]
        bm = L.prism(poly, .846, .892)
        for v in bm.verts:
            v.co = Vector((v.co.z, v.co.x, v.co.y))
        # Avoid coincident side edges between closed, neighbouring scallops.
        for v in bm.verts:
            v.co.y = y+.125+(v.co.y-y-.125)*.988
        m.add(m.root, bm, 'cloth', L.flat(CREAM if j%2 == 0 else RED), smooth=65)


def basket(L, m, y, seed):
    at = (.48, y, .95)
    # Rounded vessel + broad interleaved bands; no sub-centimetre wicker mesh.
    bm = L.lathe([(.12, 0), (.17, .05), (.20, .19), (.18, .23),
                  (.158, .23), (.17, .18), (.145, .055), (.10, .025)], segs=10)
    L.xform(bm, at=at)
    m.add(m.root, bm, 'wood', L.flat(L.shade('wood_light', .91+.03*seed)))
    for z, radius in ((.065, .179), (.12, .191), (.20, .201)):
        ring(L, m, radius, .018, z, z+.025, at, 'wood', 'wood_light', 10)
    for k in range(6):
        a = math.tau*k/6
        pts = [(at[0]+rad*math.cos(a), y+rad*math.sin(a), .95+z)
               for rad, z in ((.122, .018), (.174, .075), (.19, .19), (.178, .23))]
        tube(L, m, pts, .013, 'wood', L.shade('wood_light', .85 if k%2 else 1.02), 4)


def market_stall(L):
    m = L.Model('market_stall', seed=9109)
    # Grounded corner posts lean/taper without losing their support joints.
    for x, h in ((-.70, 2.6), (.70, 2.3)):
        for y in (-1.20, 1.20):
            timber(L, m, (.12, .12, h), (x, y, h/2), 'wood_dark', 'wood_dark', jitter=0, taper=(.94, .94))
    for x, z in ((-.70, 2.55), (.70, 2.27)):
        beam(L, m, (x, -1.33, z), (x, 1.33, z), .10, .12)
    for y in (-1.20, 1.20):
        beam(L, m, (-.80, y, 2.55), (.84, y, 2.25), .09, .10)
    for s in (-1, 1):
        beam(L, m, (.70, s*1.20, 1.97), (.70, s*.91, 2.28), .07, .07)
    for y in (-1.22, 1.22):
        timber(L, m, (.11, .11, .92), (.28, y, .46), jitter=0)
    for k in range(12):
        y = -1.19+k*.216
        timber(L, m, (.04, .207, .85), (.765, y, .44), RED, jitter=.002)
    for z in (.10, .86):
        timber(L, m, (.08, 2.60, .08), (.75, 0, z), WHITE)
    for i in range(3):
        timber(L, m, (.205, 2.60, .06), (.29+i*.205, 0, .92), jitter=.001)
    for y in (-1.22, 1.22):
        beam(L, m, (.24, y, .86), (.77, y, .86), .08, .08, 'wood', 'wood')
    awning(L, m)
    for i, y in enumerate((-.95, -.46)):
        basket(L, m, y, i)
    for k, y in enumerate((.12, .48, .84)):
        h = (.32, .36, .30)[k]
        bm = L.lathe([(.105, 0), (.14, .055), (.145, .15), (.12, h*.75),
                      (.043, h*.88), (.035, h*.94), (.06, h+.026), (0, h+.006)], segs=8,
                     wobble=lambda i, s, a: 1+(.055 if i < 4 else .16)*math.sin(3*a+k))
        for v in bm.verts:
            v.co.x += .025*(v.co.z/h)**2
            if v.co.z > h:
                v.co.z += .009*math.sin(math.atan2(v.co.y, v.co.x)*3+k)
        L.xform(bm, at=(.46, y, .95), scale=(1, 1.05, 1))
        m.add(m.root, bm, 'cloth', L.flat(L.shade((.74, .67, .52), .94+.04*k)), smooth=65)
        ring(L, m, .049, .017, .95+h*.88, .95+h*.94, (.48, y, 0), 'rope', 'rope', 8)
    for i in range(6):
        bm = L.ico(.04, subdiv=1)
        L.xform(bm, at=(.70, -.07+i*.132, .987))
        m.add(m.root, bm, 'fruit', L.flat(L.shade(RED, .96+.025*(i%3))), smooth=65)
    m.probe('counter top', (.31, -.10, 1.6), (0, 0, -1), .95)
    m.view('far20m', (16, -12, 2.0), (0, 0, 1.35), 50)
    return finish(m)


def notice(L, m, y, z, width, height, tilt, index):
    # A closed 1 cm sheet. Writing is face-corner albedo on a small front grid,
    # never raised strokes or letters. Transform the whole sheet, including ink.
    bm = bmesh.new()
    ys = [-width/2, -width*.35, width*.22, width*.36, width/2]
    zs = [-height/2, -height*.31, -height*.24, -height*.08,
          0, height*.15, height*.23, height*.36, height/2]
    layers = [[[bm.verts.new((x, yy, zz)) for yy in ys] for zz in zs] for x in (-.005, .005)]
    for k in (0, 1):
        for i in range(len(zs)-1):
            for j in range(len(ys)-1):
                f = bm.faces.new((layers[k][i][j], layers[k][i][j+1],
                                  layers[k][i+1][j+1], layers[k][i+1][j]))
                f.material_index = 1 if k == 1 and i in (1, 3, 5) and j in ((1, 2) if (i+index)%2 else (1,)) else 0
    for i in range(len(zs)-1):
        for j in (0, len(ys)-1):
            bm.faces.new((layers[0][i][j], layers[1][i][j], layers[1][i+1][j], layers[0][i+1][j]))
    for j in range(len(ys)-1):
        for i in (0, len(zs)-1):
            bm.faces.new((layers[0][i][j], layers[0][i][j+1], layers[1][i][j+1], layers[1][i][j]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    L.xform(bm, at=(.054, y, z), rot=L.euler(x=tilt))
    # Preserve the ink marker across lib.add, which assigns one shared material.
    ink_centres = [f.calc_center_median().copy() for f in bm.faces if f.material_index == 1]
    previous = set(m.root.bm.faces)
    m.add(m.root, bm, 'cloth', L.flat(L.shade(PAPER, .96+.007*index)))
    for f in m.root.bm.faces:
        if f not in previous and any((f.calc_center_median()-c).length < .0001 for c in ink_centres):
            for loop in f.loops:
                loop[m.root.col] = (*L.lin((.30, .27, .21)), 1)
    bm = L.ico(.012, subdiv=1)
    L.xform(bm, at=(.061, y-math.sin(math.radians(tilt))*height*.37,
                    z+math.cos(math.radians(tilt))*height*.37), scale=(.5, 1, 1))
    m.add(m.root, bm, 'iron', L.flat('iron'))


def notice_board(L):
    m = L.Model('notice_board', seed=91012)
    for y in (-.72, .72):
        timber(L, m, (.12, .12, 2.20), (0, y, 1.10), 'wood_dark', 'wood_dark', jitter=0, taper=(.94, .94))
        for k in range(4):
            a = math.tau*k/4+.35
            bm = L.faceted_rock((.22, .18, .17), seed=91012+k+int(y*10), subdiv=1, rough=.12)
            L.xform(bm, at=(.09*math.cos(a), y+.09*math.sin(a), .085), rot=L.euler(z=k*63))
            m.add(m.root, bm, 'stone_plain', L.flat(L.shade('rock_warm', .91+.045*k)))
    for k in range(6):
        timber(L, m, (.10, .213, .90), (0, -.542+k*.217, 1.45), jitter=.001)
    for y in (-.665, .665):
        timber(L, m, (.14, .075, .99), (.012, y, 1.45), WHITE)
    for z in (1, 1.9):
        timber(L, m, (.14, 1.40, .08), (.013, 0, z), WHITE)
    # Two stout roof boards, one on each side of the gable; irregular ridge.
    for s in (-1, 1):
        bm = L.plank(1.72, .28, .045, bevel=.008, rng=m.rng, end_jitter=.01, jitter=.002)
        L.xform(bm, at=(s*.12, 0, 2.16), rot=L.euler(x=s*22, z=90))
        for v in bm.verts:
            v.co.z -= .02*(1-(v.co.y/.86)**2)
        m.add(m.root, bm, 'wood_dark', woodpaint(L, 'wood_dark'))
    for index, (y, z, w, h, a) in enumerate(((-.40, 1.66, .22, .25, -6),
            (-.04, 1.65, .23, .20, 4), (.37, 1.64, .21, .24, -4),
            (-.36, 1.28, .24, .20, 5), (.02, 1.30, .19, .25, -7), (.40, 1.28, .21, .22, 3))):
        notice(L, m, y, z, w, h, a, index)
    m.view('paper3m', (3, -.5, 1.7), (0, 0, 1.5), 52)
    return finish(m)


def fence_a(L):
    m = L.Model('fence_a', seed=91011)
    # One post at the start. Rail ends are scarfed/butted at x=1.30; the next
    # rail starts at -1.20, so a +2.5 m copy has no gap or volume overlap.
    bm = L.box((.11, .11, 1.15), bevel=.007, taper=(.95, .95))
    for v in bm.verts:
        if v.co.z > 0:
            v.co.z += .20*v.co.x
    # Extra edge rings confine the remaining white paint and ground wear to
    # narrow bands rather than interpolating their colours down the whole post.
    for z in (-.30, .49, .53):
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                              dist=.00001, plane_co=(0, 0, z), plane_no=(0, 0, 1))
    L.xform(bm, at=(-1.25, 0, .575))
    def postpaint(co, n, rng):
        c = WHITE if co.z > 1.075 and (n.z > .5 or co.z > 1.13) else 'wood_grey'
        return woodpaint(L, c, WHITE if c == WHITE else 'wood_light', .14)(co, n, rng)
    m.add(m.root, bm, 'wood', postpaint)
    for i, z in enumerate((.45, .95)):
        # Closed chamfered octagonal cross-section, with centre rings for sag.
        cross = [(-.020, -.037), (-.012, -.045), (.012, -.045), (.020, -.037),
                 (.020, .037), (.012, .045), (-.012, .045), (-.020, .037)]
        rings = []
        for x in (-1.20, -.575, .05, .675, 1.30):
            sag = .02*math.sin(math.pi*(x+1.20)/2.5) if i == 1 else .004*math.sin(math.pi*(x+1.20)/2.5)
            rings.append([(x + dz*.10, .072+dy, z+dz-sag) for dy, dz in cross])
        # Both successive joins in a three-section run share this exact end
        # profile: neither a gap nor a duplicate length of rail at the joint.
        for a, b in zip(rings[0], rings[-1]):
            assert (Vector(a)+Vector((2.5, 0, 0))-Vector(b)).length < 1e-6
        pts = [p for row in rings for p in row]
        faces = [tuple(reversed(range(8))), tuple(range(32, 40))]
        for j in range(4):
            for k in range(8):
                faces.append((j*8+k, j*8+(k+1)%8, (j+1)*8+(k+1)%8, (j+1)*8+k))
        m.add(m.root, solid(pts, faces), 'wood', woodpaint(L, L.shade('wood_grey', .94+i*.10)))
    print('CHECK ok  fence_a: rail profiles meet exactly at 2.5 m placement pitch')
    return finish(m)


MODELS = {'well': well, 'market_stall': market_stall,
          'notice_board': notice_board, 'fence_a': fence_a}
