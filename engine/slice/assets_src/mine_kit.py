# The old mine (mesh_mine_kit / col_mine_kit; GAME.md, Mine kit). Origin at the mouth, floor
# collision top at z = 0, the corridor runs -X:
#   corridor: inner x -19..0, y -1.5..1.5, z 0..3
#   chamber:  inner x -29..-19, y -5..5, z 0..4 (entered through a 3 x 3 m gap in its east wall)
# Floors' visible tops at z = 0.03 (the record lifts them 3 cm off the terrain pad they'd
# z-fight with). Every surface the player can touch stays on the record's planes: floors exactly,
# rock walls and ceilings within 2 cm on average (they carry a few cm of relief), no point more
# than 5 cm into the open space. Collision is col_mine_kit, never this mesh.
#
# Built from: inward-facing rock surfaces (corridor, chamber), a rock cliff around the mouth, a
# hill over everything (a heightfield enclosing every collision box), the record's boulders as
# faceted rocks, timber sets (portal, corridor, chamber), rails and ties, an ore cart.
# Nodes: mine_kit (one mesh).
#
# The lantern's crate is not here: it is a separate prop entity in the chamber, not in the record.
import math
import random
import bmesh
from mathutils import Vector, noise

FLOOR = 0.03
WALL_AMP = 0.07          # rock relief on touchable surfaces: zero-mean noise biased into the rock (about -3.5..+6.5 cm)
GRASS_NZ = 0.72         # the hill: faces whose normal points up more than this are grass


def smooth01(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def surface(origin, U, V, nu, nv, room_normal, amp, seed, hole=None, fade=0.45):
    """A rectangle origin + s*U^ + t*V^ (s in 0..|U|, t in 0..|V|), split nu x nv, facing
    `room_normal`, pushed by zero-mean noise along it (biased into the rock). `hole` (s0, s1,
    t0, t1) in metres is left open. Relief fades to zero at the rectangle's and the hole's edges
    so neighbouring surfaces meet without cracks."""
    o, U, V, n = Vector(origin), Vector(U), Vector(V), Vector(room_normal).normalized()
    lu, lv = U.length, V.length
    uh, vh = U.normalized(), V.normalized()
    off = Vector((seed * 7.3, seed * 3.1, seed * 1.7))
    bm = bmesh.new()
    grid = []
    for j in range(nv + 1):
        row = []
        for i in range(nu + 1):
            s, t = lu * i / nu, lv * j / nv
            p = o + uh * s + vh * t
            dist = min(s, lu - s, t, lv - t)
            if hole:
                h0, h1, k0, k1 = hole
                dx = max(h0 - s, 0.0, s - h1)
                dy = max(k0 - t, 0.0, t - k1)
                dist = min(dist, math.hypot(dx, dy))
            f = smooth01(dist / fade)
            d = amp * (noise.noise(p * 1.6 + off) * 0.6 + noise.noise(p * 4.5 + off) * 0.4 + 0.2) * f
            row.append(bm.verts.new(p - n * d))
        grid.append(row)
    for j in range(nv):
        for i in range(nu):
            if hole:
                sc, tc = lu * (i + 0.5) / nu, lv * (j + 0.5) / nv
                h0, h1, k0, k1 = hole
                if h0 < sc < h1 and k0 < tc < k1:
                    continue
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    if bm.faces and bm.faces[0].normal.dot(n) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.normal_update()
    return bm


def mine_kit(L):
    m = L.Model("mine_kit", seed=91)
    r = m.rng
    rock_in = L.rock_paint("rock", dark="rock_dark", z0=0.0, z1=4.0, seed=1, freq=1.3)
    def floor_paint(co, n, rr):
        k = noise.noise(co * 0.7 + Vector((3.0, 1.0, 0.0)))
        c = L.mix(L.shade("rock_dark", 0.75), L.mix("wood_dark", "rock_dark", 0.5), 0.5 + 0.5 * k)
        return L.shade(c, 1.0 + L.hjit(co) * 0.12)
    def wall_paint(co, n, rr):
        c = rock_in(co, n, rr)
        # strata: gently wavy bands of warmer and cooler rock
        band = math.sin(co.z * 4.2 + noise.noise(co * 0.35) * 2.5)
        c = L.mix(c, L.shade("rock_warm", 0.62), 0.35 * max(0.0, band))
        c = L.shade(c, 1.0 - 0.12 * max(0.0, -band))
        # cracks: thin dark seams where a ridged noise peaks
        crack = 1.0 - abs(noise.noise(Vector((co.x * 0.9, co.y * 0.9, co.z * 0.5)) + Vector((4.0, 2.0, 7.0))))
        if crack > 0.96:
            c = L.shade(c, 0.72)
        if co.z < 0.6:                              # dust and grime at the foot of the walls
            c = L.mix(c, L.shade("rock_dark", 0.7), 0.5 * (1 - co.z / 0.6))
        return c
    def add(bm, mat="rock", paint=None):
        m.add(m.root, bm, mat, paint or wall_paint)

    # ---- corridor (x -19..0): floor, walls, ceiling
    add(surface((-19, -1.5, FLOOR), (19, 0, 0), (0, 3, 0), 19, 3, (0, 0, 1), 0.0, 1), mat="gravel", paint=floor_paint)
    add(surface((-19, 1.5, 0), (19, 0, 0), (0, 0, 3), 63, 10, (0, -1, 0), WALL_AMP, 2))
    add(surface((-19, -1.5, 0), (19, 0, 0), (0, 0, 3), 63, 10, (0, 1, 0), WALL_AMP, 3))
    add(surface((-19, -1.5, 3), (19, 0, 0), (0, 3, 0), 48, 8, (0, 0, -1), WALL_AMP, 4))
    # ---- chamber (x -29..-19, y -5..5)
    add(surface((-29, -5, FLOOR), (10, 0, 0), (0, 10, 0), 10, 10, (0, 0, 1), 0.0, 5), mat="gravel", paint=floor_paint)
    add(surface((-29, -5, 0), (0, 10, 0), (0, 0, 4), 30, 12, (1, 0, 0), WALL_AMP, 6))
    add(surface((-29, 5, 0), (10, 0, 0), (0, 0, 4), 30, 12, (0, -1, 0), WALL_AMP, 7))
    add(surface((-29, -5, 0), (10, 0, 0), (0, 0, 4), 30, 12, (0, 1, 0), WALL_AMP, 8))
    add(surface((-19, -5, 0), (0, 10, 0), (0, 0, 4), 20, 12, (-1, 0, 0), WALL_AMP, 9, hole=(3.5, 6.5, 0.0, 3.0)))
    add(surface((-29, -5, 4), (10, 0, 0), (0, 10, 0), 20, 20, (0, 0, -1), WALL_AMP, 10))
    # floors' front lip at the mouth, down into the terrain
    lip = surface((0, -1.5, -0.25), (0, 3, 0), (0, 0, 0.25 + FLOOR), 3, 1, (1, 0, 0), 0.0, 11)
    add(lip, mat="gravel", paint=floor_paint)
    # rubble: low stones half sunk into the foot of the walls (at most ~11 cm into the corridor,
    # 12 cm tall: walked through like grass), heaps in the chamber's corners round the posts
    rub = random.Random(77)
    def stone(size, at, seed):
        bm = L.faceted_rock(size, seed=seed, subdiv=1, rough=0.2, cuts=3)
        L.xform(bm, at=at, rot=L.euler(z=rub.uniform(0, 360)))
        m.add(m.root, bm, "rock", L.rock_paint("rock_dark", dark=L.shade("rock_dark", 0.6), z0=0.0, z1=0.3, seed=seed, freq=3.0))
    x = -18.6
    k = 0
    while x < -0.6:
        for sy in (-1, 1):
            if min(abs(x - px) for px in (-0.4, -6.0, -12.0)) > 0.35 and rub.random() < 0.55:
                sx, syz = rub.uniform(0.2, 0.42), rub.uniform(0.14, 0.22)
                stone((sx, syz, rub.uniform(0.08, 0.14)), (x, sy * 1.5, FLOOR + 0.02), 1000 + k)
                k += 1
        x += rub.uniform(0.6, 1.4)
    for cx, cy in ((-28.3, 4.3), (-28.3, -4.3), (-19.7, 4.3), (-19.7, -4.3)):
        for j in range(6):
            a = rub.uniform(0, 2 * math.pi)
            d = rub.uniform(0.0, 0.5)
            s = rub.uniform(0.25, 0.6)
            stone((s, s * rub.uniform(0.7, 1.0), s * rub.uniform(0.4, 0.7)),
                  (cx + math.cos(a) * d, cy + math.sin(a) * d, FLOOR + 0.05), 1100 + k)
            k += 1

    # ---- the hill: a heightfield over every collision box, a cliff face at x = 0 round the mouth
    def hill_h(x, y):
        foot_x0, foot_y = -31.3, 7.95
        out = max(0.0, foot_x0 - x, abs(y) - foot_y)
        back = smooth01((-x - 2.0) / 22.0)
        bump = max(0.0, noise.noise(Vector((x * 0.13, y * 0.17, 0.5)))) * 1.6 + noise.noise(Vector((x * 0.4, y * 0.4, 2.0))) * 0.25
        dome = 1.8 * (1.0 - min(1.0, abs(y) / foot_y) ** 2)
        h_in = 6.85 + 3.2 * back + dome + max(-0.1, bump)
        return h_in - out * 1.8 if out > 0 else h_in
    xs = [-38.0 + i * 0.95 for i in range(40)] + [0.0]
    ys = [-14.0 + j * 0.875 for j in range(33)]
    bm = bmesh.new()
    vg = []
    for j, y in enumerate(ys):
        row = []
        for i, x in enumerate(xs):
            jx = 0.0 if i in (0, len(xs) - 1) else (L.hjit(Vector((x, y, 1.0))) * 0.3)
            jy = 0.0 if j in (0, len(ys) - 1) else (L.hjit(Vector((y, x, 2.0))) * 0.3)
            if x == 0.0:
                jx = 0.0
            xx, yy = x + jx, y + jy
            z = max(-0.6, hill_h(xx, yy))
            row.append(bm.verts.new((xx, yy, z)))
        vg.append(row)
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            bm.faces.new((vg[j][i], vg[j][i + 1], vg[j + 1][i + 1], vg[j + 1][i]))
    bm.normal_update()
    # Up-facing faces (normal z > GRASS_NZ) are grass, the material `grass`, every one: the noise
    # gaps the hill had showed its light rock as pale patches in the grass (in the game they read
    # as snow), and on `rock` the grass took the rock detail's strata. The rest is rock.
    rock_hill = L.rock_paint("rock", dark="rock_dark", z0=0.0, z1=9.0, seed=12, freq=0.35)
    def grass_paint(co, n, rr):
        g = noise.noise(co * 0.25 + Vector((1.0, 9.0, 3.0)))
        return L.shade(L.mix("moss", "leaf_mid", 0.4 + 0.2 * g), 1.0 + L.hjit(co) * 0.05)
    def add_hill(bm):
        """`bm` split by face: grass faces on `grass`, the rest on `rock`."""
        bm.normal_update()
        grass = bm.copy()
        bmesh.ops.delete(grass, geom=[f for f in grass.faces if f.normal.z <= GRASS_NZ], context="FACES")
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z > GRASS_NZ], context="FACES")
        if len(grass.faces) > 0:
            m.add(m.root, grass, "grass", grass_paint)
        else:
            grass.free()
        m.add(m.root, bm, "rock", rock_hill)
    add_hill(bm)
    # cliff: columns along y at x = 0, from below the terrain up to the hill's edge, the mouth open
    ycols = [-14.0 + 0.5 * k for k in range(57)]
    bm = bmesh.new()
    rows = [-0.4] + [0.5 * k for k in range(1, 19)]
    cols = []
    off = Vector((5.0, 2.0, 1.0))
    for y in ycols:
        top = max(-0.6, hill_h(0.0, y))
        col = []
        for z in rows:
            zz = min(z, top)
            inside_mouth_edge = abs(y) <= 1.5 and zz <= 3.0
            dist = min(abs(abs(y) - 1.5) if zz <= 3.0 else 9.0, abs(zz - 3.0) if abs(y) <= 1.5 else 9.0,
                       max(0.0, top - zz), zz + 0.4)
            f = smooth01(dist / 0.45)
            d = WALL_AMP * 1.4 * (noise.noise(Vector((0.0, y, zz)) * 0.8 + off) * 0.7 + 0.25) * f
            col.append(bm.verts.new((-d, y, zz)))
        col.append(bm.verts.new((0.0, y, top)))
        cols.append(col)
    for k in range(len(ycols) - 1):
        for q in range(len(rows)):
            yc = (ycols[k] + ycols[k + 1]) / 2
            zc = (rows[q] + (rows[q + 1] if q + 1 < len(rows) else rows[q])) / 2
            if abs(yc) < 1.5 and zc < 3.0 and q + 1 < len(rows):
                continue
            a, b = cols[k][q], cols[k + 1][q]
            c, d = cols[k + 1][q + 1], cols[k][q + 1]
            if (a.co - d.co).length < 1e-4 and (b.co - c.co).length < 1e-4:
                continue
            try:
                bm.faces.new((a, b, c, d))
            except ValueError:
                pass
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    if bm.faces[0].normal.x < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    # merge the degenerate (collapsed) tops
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
    bm.normal_update()
    m.add(m.root, bm, "rock", L.rock_paint("rock", dark="rock_dark", z0=0.0, z1=7.0, seed=13, freq=0.5))

    # ---- boulders (the record's dressing spheres and slabs, at their places and sizes)
    near = [((2.4, 3.2, 4.2), (0.1, 5.4, 1.6)), ((2.4, 3.2, 4.2), (0.1, -5.6, 1.5)),
            ((2.0, 2.6, 2.6), (0.3, 3.3, 0.6)), ((2.0, 2.6, 2.4), (0.3, -3.4, 0.5)),
            ((2.8, 3.2, 6.4), (-0.4, 7.3, 3.2)), ((2.8, 3.2, 6.4), (-0.4, -7.3, 3.0)),
            ((2.4, 4.2, 3.4), (0.1, 4.7, 4.3)), ((2.4, 4.2, 3.4), (0.1, -4.8, 4.2)),
            ((2.6, 7.0, 3.2), (-1.0, 0.4, 6.0))]
    far = [((6.0, 4.2, 3.6), (-3.0, 6.6, 6.2)), ((6.0, 4.2, 3.6), (-3.0, -6.6, 6.0)),
           ((9.0, 9.0, 4.0), (-6.0, 3.0, 6.2)), ((9.0, 8.0, 4.5), (-7.0, -3.5, 6.0)),
           ((10.0, 10.0, 5.0), (-14.0, 0.5, 7.4)), ((10.0, 9.0, 6.0), (-22.0, -2.5, 8.6)),
           ((10.0, 10.0, 7.0), (-28.0, 3.0, 9.6)), ((8.0, 12.0, 6.0), (-33.0, 0.0, 10.4)),
           ((9.0, 4.0, 5.5), (-6.0, 7.6, 2.4)), ((9.0, 4.0, 5.5), (-6.5, -7.6, 2.2)),
           ((12.0, 4.5, 7.0), (-16.0, 7.8, 3.2)), ((12.0, 4.5, 7.0), (-16.5, -7.8, 3.0)),
           ((12.0, 5.0, 8.0), (-26.0, 8.4, 3.8)), ((12.0, 5.0, 8.0), (-26.0, -8.4, 3.6))]
    for k, (size, at) in enumerate(near):
        # the boulders right of and left of the mouth stay out of |y| < 1.5 (the way in)
        bm = L.faceted_rock(size, seed=900 + k, subdiv=3, rough=0.14, cuts=8)
        L.xform(bm, at=at, rot=L.euler(z=r.uniform(-20, 20)))
        m.add(m.root, bm, "rock", L.rock_paint(["rock", "rock_warm", "rock"][k % 3], moss="moss", moss_from=0.75,
                                               dark="rock_dark", z0=0.0, z1=at[2] + size[2] / 2, seed=k, freq=0.6))
    for k, (size, at) in enumerate(far):
        bm = L.faceted_rock(size, seed=950 + k, subdiv=2, rough=0.12, cuts=7)
        L.xform(bm, at=at, rot=L.euler(z=r.uniform(-25, 25)))
        add_hill(bm)
    for k, (size, at, rot) in enumerate([((1.2, 5.0, 1.0), (-0.2, -3.5, 4.8), (0.9945, 0.1045, 0.0, 0.0)),
                                         ((6.0, 3.0, 1.2), (-10.0, -1.0, 8.0), (0.9848, 0.0, 0.1736, 0.0)),
                                         ((5.0, 4.0, 1.4), (-20.0, 3.0, 10.4), (0.9763, 0.1305, 0.0, 0.1719))]):
        bm = L.faceted_rock(size, seed=980 + k, subdiv=2, rough=0.08, cuts=10, cut_depth=(0.3, 0.42))
        L.xform(bm, at=at, rot=rot)
        add_hill(bm)

    # ---- timber
    timber = L.mix("wood", "wood_dark", 0.45)
    tp = L.wood_paint(timber, worn="wood", base_dark=0.35, z0=0.0, z1=1.5)
    def beam(size, at, rot=None, tone=None):
        bm = L.box(size, bevel=0.025, jitter=0.006, rng=r)
        L.xform(bm, at=at, rot=rot)
        m.add(m.root, bm, "wood", L.wood_paint(tone or timber, worn="wood", base_dark=0.35, z0=0.0, z1=1.5))
    # portal: posts, lintel, knee braces, sign board with carved lines
    beam((0.35, 0.35, 3.45), (0.2, 1.75, 1.725))
    beam((0.35, 0.35, 3.45), (0.2, -1.75, 1.725))
    beam((0.45, 4.6, 0.42), (0.22, 0.0, 3.27))
    beam((0.18, 0.18, 0.9), (0.2, 2.17, 2.78), rot=(0.937, -0.349, 0.0, 0.0))
    beam((0.18, 0.18, 0.9), (0.2, -2.17, 2.78), rot=(0.937, 0.349, 0.0, 0.0))
    sign = L.plank(1.7, 0.07, 0.5, bevel=0.012, rng=r, end_jitter=0.03)
    L.xform(sign, rot=L.euler(z=90))
    L.xform(sign, at=(0.48, 0.0, 3.72), rot=L.euler(x=2))
    m.add(m.root, sign, "wood", L.wood_paint("wood_grey", worn="wood_light"))
    for sz, z in (((0.02, 1.36, 0.08), 3.78), ((0.02, 0.9, 0.06), 3.62)):
        b = L.box(sz)
        L.xform(b, at=(0.512, 0.0, z))
        m.add(m.root, b, "wood_dark", L.flat(L.shade("wood_dark", 0.55)))
    for sy in (-1, 1):                               # nails / iron plates holding the sign
        b = L.box((0.03, 0.08, 0.6))
        L.xform(b, at=(0.5, sy * 0.72, 3.62))
        m.add(m.root, b, "iron", L.flat("iron"))
    # corridor sets (posts within |y| 1.225..1.475, caps under the ceiling)
    for x in (-0.4, -6.0, -12.0):
        beam((0.25, 0.25, 2.9), (x, 1.35, 1.45))
        beam((0.25, 0.25, 2.9), (x, -1.35, 1.45))
        beam((0.25 if x != -0.4 else 0.3, 3.0, 0.25), (x, 0.0, 2.875))
        # lagging boards on the ceiling either side of the cap
        for k in range(5):
            y = -1.2 + k * 0.6
            pl = L.plank(1.3, 0.5, 0.04, bevel=0.008, rng=r, end_jitter=0.05)
            L.xform(pl, at=(x - 0.75, y, 2.975))
            m.add(m.root, pl, "wood", L.wood_paint(L.shade(timber, 0.85 + 0.2 * r.random()), worn="wood"))
    # chamber posts and the beam
    for x in (-20.0, -28.0):
        for sy in (-1, 1):
            beam((0.3, 0.3, 4.0), (x, sy * 4.6, 2.0))
            # a knee brace to the wall plate
    for sy in (-1, 1):
        beam((8.6, 0.28, 0.28), (-24.0, sy * 4.6, 3.86))
    beam((0.3, 9.5, 0.3), (-24.0, 0.0, 3.8))

    # ---- rails and ties (4-8 cm, walked over)
    for k, x in enumerate((0.8, 1.8, 2.8, 3.8)):
        tie = L.plank(0.22, 1.8, 0.05, bevel=0.01, rng=r, end_jitter=0.04)
        L.xform(tie, rot=L.euler(z=r.uniform(-3, 3)))
        L.xform(tie, at=(x, 0.0, 0.025))
        m.add(m.root, tie, "wood_dark", L.wood_paint(L.shade("wood_dark", 0.9 + 0.2 * r.random()), worn="wood"))
    for k, x in enumerate((-1.5, -3.0, -4.5, -6.0)):
        tie = L.plank(0.22, 1.8, 0.05, bevel=0.01, rng=r, end_jitter=0.04)
        L.xform(tie, rot=L.euler(z=r.uniform(-3, 3)))
        L.xform(tie, at=(x, 0.0, 0.055))
        m.add(m.root, tie, "wood_dark", L.wood_paint(L.shade("wood_dark", 0.9 + 0.2 * r.random()), worn="wood"))
    for sy in (-1, 1):
        prof = [(-0.03, 0.05), (0.03, 0.05), (0.03, 0.06), (0.008, 0.065), (0.008, 0.095), (0.02, 0.1),
                (0.02, 0.11), (-0.02, 0.11), (-0.02, 0.1), (-0.008, 0.095), (-0.008, 0.065), (-0.03, 0.06)]
        bm = bmesh.new()
        a = [bm.verts.new((-8.2, sy * 0.55 + py, pz)) for py, pz in prof]
        b = [bm.verts.new((4.2, sy * 0.55 + py, pz)) for py, pz in prof]
        n = len(prof)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
        bm.faces.new(list(reversed(a)))
        bm.faces.new(b)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        m.add(m.root, bm, "iron", L.gradient_z(L.shade("iron", 0.8), L.mix("iron", "white", 0.25), 0.05, 0.11))

    # ---- ore cart (col box 1.4 x 0.95 x 0.95 at (2.3, -2.9, 0.475))
    cx, cy = 2.3, -2.9
    tub = L.box((1.3, 0.85, 0.55), bevel=0.03, taper=(1.06, 1.08))
    L.xform(tub, at=(cx, cy, 0.62))
    m.add(m.root, tub, "wood_dark", L.wood_paint("wood_dark", worn="wood"))
    for k in range(4):                                # plank lines as dark strips on the sides
        for sy in (-1, 1):
            st = L.box((1.34, 0.012, 0.015))
            L.xform(st, at=(cx, cy + sy * 0.444, 0.43 + k * 0.13))
            m.add(m.root, st, "wood_dark", L.flat(L.shade("wood_dark", 0.6)))
    rim = L.box((1.42, 0.95, 0.06), bevel=0.01)
    L.xform(rim, at=(cx, cy, 0.9))
    m.add(m.root, rim, "iron", L.flat("iron"))
    for sx in (-1, 1):
        for sy in (-1, 1):
            strap = L.box((0.06, 0.06, 0.56))
            L.xform(strap, at=(cx + sx * 0.66, cy + sy * 0.44, 0.62))
            m.add(m.root, strap, "iron", L.flat("iron"))
    ore = L.faceted_rock((1.1, 0.7, 0.32), seed=990, subdiv=2, rough=0.25, cuts=3)
    L.xform(ore, at=(cx, cy, 0.9))
    m.add(m.root, ore, "rock", L.rock_paint("rock_dark", dark=L.shade("rock_dark", 0.6), z0=0.8, z1=1.05, seed=4, freq=4.0))
    for k in range(5):                                # a few lumps of brassy ore
        lump = L.faceted_rock((0.12, 0.1, 0.08), seed=991 + k, subdiv=1, rough=0.2)
        L.xform(lump, at=(cx + r.uniform(-0.35, 0.35), cy + r.uniform(-0.2, 0.2), 0.99))
        m.add(m.root, lump, "brass", L.flat(L.shade("brass", 0.8)))
    for wx in (1.88, 2.72):
        for wy in (-2.44, -3.36):
            wh = L.lathe([(0.0, -0.04), (0.17, -0.04), (0.18, -0.025), (0.18, 0.025), (0.17, 0.04), (0.0, 0.04)],
                         segs=14, cap_bottom=False, cap_top=False)
            L.xform(wh, at=(wx, wy, 0.18), rot=L.euler(x=90))
            m.add(m.root, wh, "iron", L.flat("iron"), smooth=40)
        ax = L.box((0.05, 0.98, 0.05))
        L.xform(ax, at=(wx, cy, 0.18))
        m.add(m.root, ax, "iron", L.flat(L.shade("iron", 0.8)))

    # ---- fit checks against col_mine_kit
    for p in ((-2.2, 0.2), (-9.0, 0.9), (-17.5, -0.8), (-18.5, 0.3)):
        m.probe(f"corridor floor at {p}", (p[0], p[1], 1.0), (0, 0, -1), FLOOR)
    for p in ((-24.0, 0.3), (-27.5, 4.0), (-20.5, -4.2), (-28.5, -4.6)):
        m.probe(f"chamber floor at {p}", (p[0], p[1], 2.0), (0, 0, -1), FLOOR)
    A = m.probe_area
    A("corridor +Y wall", (-18.0, 0.0, 0.2), (5.5, 0, 0), (0, 0, 2.4), 10, 6, (0, 1, 0), 1.5)
    A("corridor +Y wall (inner)", (-11.5, 0.0, 0.2), (5.0, 0, 0), (0, 0, 2.4), 8, 6, (0, 1, 0), 1.5)
    A("corridor -Y wall", (-11.5, 0.0, 0.2), (5.0, 0, 0), (0, 0, 2.4), 8, 6, (0, -1, 0), -1.5)
    A("corridor ceiling", (-11.5, -1.0, 1.5), (5.0, 0, 0), (0, 2.0, 0), 8, 4, (0, 0, 1), 3.0)
    A("chamber west wall", (-24.0, -4.0, 0.2), (0, 8.0, 0), (0, 0, 3.4), 8, 6, (-1, 0, 0), -29.0)
    A("chamber north wall", (-27.5, 0.0, 0.2), (7.0, 0, 0), (0, 0, 3.4), 8, 6, (0, 1, 0), 5.0)
    A("chamber south wall", (-27.5, 0.0, 0.2), (7.0, 0, 0), (0, 0, 3.4), 8, 6, (0, -1, 0), -5.0)
    A("chamber east wall (+Y of the gap)", (-24.0, 1.8, 0.2), (0, 2.4, 0), (0, 0, 3.4), 5, 6, (1, 0, 0), -19.0)
    A("chamber east wall (-Y of the gap)", (-24.0, -4.2, 0.2), (0, 2.4, 0), (0, 0, 3.4), 5, 6, (1, 0, 0), -19.0)
    A("chamber ceiling", (-27.5, -3.5, 2.0), (7.0, 0, 0), (0, 3.0, 0), 8, 6, (0, 0, 1), 4.0)
    lamp = (1.0, 0.75, 0.45)
    m.view("mouth", (9.0, 0.6, 1.8), (0.0, 0.0, 1.6), 30)
    m.view("corridor", (-0.8, 0.5, 1.6), (-19.0, -0.3, 1.2), 30,
           lights=[((-2.0, 0.3, 1.5), 60.0, lamp), ((-10.0, -0.4, 1.5), 60.0, lamp)])
    m.view("chamber", (-19.6, -1.0, 1.7), (-28.5, 3.0, 1.0), 20,
           lights=[((-24.0, 0.0, 2.2), 250.0, (0.5, 0.72, 1.0)), ((-20.5, -1.0, 1.4), 40.0, lamp)])
    for y, z in ((0.0, 0.2), (1.0, 2.6), (-1.0, 2.6), (0.0, 1.7)):
        m.probe(f"way in clear to the chamber's west wall (y={y}, z={z})", (6.0, y, z), (-1, 0, 0), -29.0, tol=0.06, kind="clear path")
    return m


MODELS = {"mine_kit": mine_kit}
