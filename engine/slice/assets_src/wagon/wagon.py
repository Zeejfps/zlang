"""Caravan wagon. Model-space metres, +X forward; four independent Y-axis wheels."""
import math
import bmesh
from mathutils import Vector


def solid_grid(front, back, cyclic=False):
    """A thick cloth grid, with all perimeter edges sewn closed geometrically."""
    bm = bmesh.new()
    layers = [[[bm.verts.new(p) for p in row] for row in grid]
              for grid in (front, back)]
    rows, cols = len(front), len(front[0])
    for layer in layers:
        for i in range(rows - 1):
            for j in range(cols if cyclic else cols - 1):
                k = (j + 1) % cols
                bm.faces.new((layer[i][j], layer[i][k], layer[i+1][k], layer[i+1][j]))
    for i in (0, rows - 1):
        for j in range(cols if cyclic else cols - 1):
            k = (j + 1) % cols
            bm.faces.new((layers[0][i][j], layers[1][i][j], layers[1][i][k], layers[0][i][k]))
    if not cyclic:
        for j in (0, cols - 1):
            for i in range(rows - 1):
                bm.faces.new((layers[0][i][j], layers[0][i+1][j], layers[1][i+1][j], layers[1][i][j]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def ring(L, radius, inner, width, segments=16):
    # Revolved rectangular section, welded seam; unlike a capped lathe this has a hole.
    bm = L.lathe([(inner, -width/2), (radius, -width/2),
                  (radius, width/2), (inner, width/2), (inner, -width/2)],
                 segs=segments, cap_bottom=False, cap_top=False)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.00001)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def wagon(L):
    m = L.Model("wagon", seed=9101)
    r = m.rng
    body = m.node("bed")
    canopy = m.node("canopy")
    cargo = m.node("cargo")
    brake = m.node("brake")
    linen = (0.72, 0.65, 0.50)
    # Rain/dirt at the hem, not painted lighting; no per-vertex noise.
    linen_paint = L.gradient_z(L.shade(linen, 0.88), linen, 1.36, 1.66, jitter=0)

    def timber(node, size, at, mat="wood", rot=None, tone=None, wear=0.0, irregular=True):
        bm = L.plank(*size, bevel=0, rng=r,
                     end_jitter=0.009 if irregular else 0,
                     jitter=0.0015 if irregular else 0)
        # Long-edge chamfers retain the worn carpentry silhouette without tiny corner fans.
        edges = [e for e in bm.edges if abs((e.verts[1].co-e.verts[0].co).x) > size[0]*0.5]
        bmesh.ops.bevel(bm, geom=edges, offset=min(0.009, size[1]*0.3, size[2]*0.3),
                        segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
        L.xform(bm, at=at, rot=rot)
        c = tone or L.shade(mat, r.uniform(0.91, 1.09))
        m.add(node, bm, mat, L.wood_paint(c, base_dark=wear, z0=0.94, z1=1.20))

    def tube(node, points, radius, mat, color=None, segs=6, closed=False):
        m.add(node, L.tube(points, radius, segs=segs, closed=closed), mat,
              L.flat(color or mat), smooth=60 if mat in ("rope", "cloth") else None)

    # Iron axles, tall wooden bolsters, and two longitudinal chassis rails.
    for x, z in ((1.05, 0.45), (-1.05, 0.55)):
        tube(body, [(x, -0.88, z), (x, 0.88, z)], 0.045, "iron", segs=8)
        timber(body, (0.20, 1.30, 0.14), (x, 0, z+0.06), "wood_dark")
        for y in (-0.43, 0.43):
            timber(body, (0.18, 0.14, 0.85-z), (x, y, (0.97+z)/2), "wood_dark")
    for y in (-0.43, 0.43):
        timber(body, (3.0, 0.11, 0.16), (-0.05, y, 0.83), "wood_dark")
    for j in range(6):
        timber(body, (2.99, 0.207, 0.04), (-0.05, -0.535+j*0.214, 0.93))
    for side in (-1, 1):
        for row in range(3):
            timber(body, (3.0, 0.03, 0.142), (-0.05, side*0.635, 1.025+row*0.15), wear=0.17)
        for x in (-1.45, -0.75, -0.05, 0.65, 1.35):
            timber(body, (0.075, 0.055, 0.47), (x, side*0.65, 1.17), "wood_dark")
    # Rear gate and front bulkhead leave the driver and rear cargo visible.
    for x in (-1.53, 1.42):
        for row in range(3 if x < 0 else 2):
            timber(body, (1.27, 0.03, 0.142), (x, 0, 1.025+row*0.15),
                   rot=L.euler(z=90), wear=0.17)

    # Ten evenly spaced, individually toned spokes; closed wooden felloes and iron tyres.
    for front, x, rad in ((True, 1.05, 0.45), (False, -1.05, 0.55)):
        for side, suffix in ((1, "l"), (-1, "r")):
            hub = Vector((x, side*0.78, rad))
            n = m.node("wheel_" + ("f" if front else "r") + suffix, origin=hub)
            for outer, inner, width, mat in ((rad-0.012, rad-0.083, 0.09, "wood"),
                                            (rad, rad-0.022, 0.105, "iron")):
                bm = ring(L, outer, inner, width)
                L.xform(bm, at=hub, rot=L.euler(x=90))
                if mat == "iron":
                    paint = L.gradient_z(L.shade("iron", 0.64), "iron", 0.0, 0.14, jitter=0)
                else:
                    paint = L.wood_paint(L.shade("wood", 0.94), worn="wood_light")
                m.add(n, bm, mat, paint)
            for k in range(10):
                a = 2*math.pi*k/10
                d = Vector((math.sin(a), 0, math.cos(a)))
                tube(n, [hub+d*0.055, hub+d*(rad-0.064)], 0.025,
                     "wood", L.shade("wood", r.uniform(0.90, 1.10)))
            bm = L.lathe([(0.068, -0.135), (0.10, -0.065),
                          (0.10, 0.065), (0.068, 0.135)], segs=12)
            L.xform(bm, at=hub, rot=L.euler(x=90))
            m.add(n, bm, "wood_dark", L.wood_paint("wood_dark", worn="wood"))

    # Driver's seat has two worn planks, supports and an attached low footboard.
    for x in (1.15, 1.34):
        timber(body, (1.27, 0.18, 0.05), (x, 0, 1.395), rot=L.euler(z=90))
    for y in (-0.47, 0.47):
        timber(body, (0.10, 0.10, 0.44), (1.24, y, 1.17), "wood_dark")
        timber(body, (0.48, 0.075, 0.09), (1.49, y, 0.94), "wood_dark")
    timber(body, (1.26, 0.27, 0.045), (1.63, 0, 0.9775), rot=L.euler(z=90))
    tube(brake, [(0.99, -0.67, 0.80), (1.11, -0.71, 1.53)], 0.024, "iron")
    tube(brake, [(1.09, -0.71, 1.43), (1.13, -0.71, 1.64)], 0.033, "wood_dark")

    # Unhitched tongue: rectangular carpentry joins the axle and ends on the road.
    p0, p1 = Vector((1.04, 0, 0.45)), Vector((3.30, 0, 0.0493))
    d = p1-p0
    timber(m.root, (d.length, 0.095, 0.10), (p0+p1)/2,
           rot=Vector((1, 0, 0)).rotation_difference(d.normalized()), irregular=False)
    timber(m.root, (0.70, 0.075, 0.07), (3.10, 0, 0.093), rot=L.euler(z=90), irregular=False)
    m.node("socket_hitch", origin=p1, empty=True, props={"socket": "hitch"})

    # Four unchanged wooden hoops beneath a closed, 25 mm canvas shell.
    xs = [-1.48, -0.60, 0.28, 1.16]
    for x in xs:
        pts = [(x, 0.65*math.cos(j*math.pi/12), 1.38+1.15*math.sin(j*math.pi/12))
               for j in range(13)]
        tube(canopy, pts, 0.02, "wood_dark", segs=4)

    def cloth_point(x, a, inner=False):
        t = min(3.0, max(0.0, (x-xs[0])/0.88))
        # Rounded 9 cm-wide ridges stand 2.5 cm proud over the hoops.
        # Another 2.5 cm of broad bay sag gives a 5 cm crown-to-valley drop.
        distance = min(abs(x-hoop) for hoop in xs)
        rib = 0.025 * math.cos(math.pi*min(1.0, distance/0.045)/2)**2
        rib *= min(1.0, 4*max(0.0, math.sin(a)))  # settle onto the bed at the hem
        sag = 0.025 * math.sin(math.pi*t)**2
        thick = 0.025 if inner else 0
        return (x, (0.68+rib-thick)*math.cos(a),
                1.38 + (1.18+rib-thick)*math.sin(a) - sag*(0.25+0.75*math.sin(a)))
    # Spend the extra sections at the rounded ribs, keeping broad bays economical.
    xx = sorted([x+offset for x in xs for offset in (-0.045, -0.0225, 0, 0.0225, 0.045)]
                + [x+offset for x in xs[:-1] for offset in (0.22, 0.44, 0.66)])
    grids = [[[cloth_point(x, j*math.pi/12, inner) for j in range(13)] for x in xx]
             for inner in (False, True)]
    m.add(canopy, solid_grid(*grids), "cloth", linen_paint, smooth=65)

    # One darker repair patch follows the same sagging fabric surface.
    patch = []
    for inset in (-0.020, 0.005):
        grid = []
        for x in (0.34, 0.50, 0.66):
            row = []
            for a in (math.pi/6, math.pi/4, math.pi/3):
                p = Vector(cloth_point(x, a))
                p += Vector((0, math.cos(a), math.sin(a)))*inset
                row.append(p)
            grid.append(row)
        patch.append(grid)
    m.add(canopy, solid_grid(*patch), "cloth", L.flat((0.62, 0.55, 0.42)), smooth=65)

    # Puckered rear panel, with a broad oval opening into the load.
    outer, inner = [], []
    for layer in range(3):
        u = layer/2
        ro, ri = [], []
        for k in range(24):
            a = 2*math.pi*k/24
            oy, oz = 0.68*math.cos(a), 1.38+1.18*max(0, math.sin(a))
            if 0 <= a <= math.pi:
                _, oy, oz = cloth_point(xs[0], a)
            iy, iz = 0.43*math.cos(a), 1.87+0.40*math.sin(a)
            fold = 0.025*math.cos(8*a)*math.sin(u*math.pi/2)
            # Overlap the shell by 5 mm: coincident closed edges would weld non-manifold.
            x = -1.485-0.07*u+fold
            ro.append((x, oy*(1-u)+iy*u, oz*(1-u)+iz*u))
            ri.append((x+0.025, oy*(1-u)+iy*u, oz*(1-u)+iz*u))
        outer.append(ro)
        inner.append(ri)
    m.add(canopy, solid_grid(outer, inner, cyclic=True), "cloth", linen_paint, smooth=65)
    # Rope runs directly along the gathered edge, tied at its bottom.
    rim = outer[-1]
    tube(canopy, rim, 0.012, "rope", closed=True)
    tube(canopy, [(-1.57, 0.0, 1.47), (-1.58, -0.05, 1.39), (-1.55, -0.12, 1.28)], 0.013, "rope")
    tube(canopy, [(-1.57, 0.0, 1.47), (-1.59, 0.05, 1.40), (-1.55, 0.10, 1.31)], 0.013, "rope")

    # Two soft sacks standing on the floor. Neck folds and a rope tie are large enough to read.
    for x, y, h, tone in ((-1.06, 0.25, 0.86, (0.72, 0.65, 0.50)),
                           (-0.91, -0.23, 0.73, (0.68, 0.60, 0.45))):
        prof = [(0.0, 0), (0.17, 0), (0.235, 0.12), (0.22, h*0.62),
                (0.13, h*0.84), (0.055, h*0.90), (0.08, h), (0.0, h+0.015)]
        bm = L.lathe(prof, segs=10, cap_bottom=False, cap_top=False,
                     wobble=lambda i, s, a: 1+0.065*math.cos(5*a+0.6*i))
        L.xform(bm, at=(x, y, 0.95), scale=(1, 0.90, 1))
        m.add(cargo, bm, "cloth", L.flat(tone), smooth=65)
        tie = [(x+0.062*math.cos(k*math.pi/4), y+0.058*math.sin(k*math.pi/4), 0.95+h*0.91)
               for k in range(8)]
        tube(cargo, tie, 0.012, "rope", closed=True)
    # Small cargo crate, with separate boards and darker corner battens.
    for side in (-1, 1):
        for z in (1.055, 1.265):
            timber(cargo, (0.55, 0.03, 0.20), (0.0, side*0.235, z))
            timber(cargo, (0.45, 0.03, 0.20), (side*0.27, 0, z), rot=L.euler(z=90))
        for y in (-0.23, 0.23):
            timber(cargo, (0.06, 0.06, 0.42), (side*0.25, y, 1.16), "wood_dark")
    for y in (-0.16, 0, 0.16):
        timber(cargo, (0.54, 0.15, 0.03), (0, y, 1.375))

    # Extra 1: spare spokes carried beneath the left side, lashed to the bed frame.
    for y, z in ((0.70, 0.77), (0.74, 0.78), (0.72, 0.82)):
        tube(body, [(-0.48, y, z), (0.18, y+0.015, z+0.025)], 0.025,
             "wood", L.shade("wood", r.uniform(0.9, 1.1)))
    for x in (-0.36, 0.08):
        tube(body, [(x, 0.64, 0.96), (x, 0.78, 0.84), (x, 0.77, 0.73),
                    (x, 0.64, 0.75)], 0.014, "rope", closed=True)

    # Extra 2: a small coopered water barrel and two leather cradle straps.
    from props import _stave
    bx, by, bz = -0.30, -0.78, 0.99
    profile = [(0.15, 0), (0.175, 0.12), (0.175, 0.27), (0.15, 0.39)]
    for k in range(12):
        bm = _stave(L, k*math.tau/12+0.009, (k+1)*math.tau/12-0.009, profile, 0.025, cols=2)
        L.xform(bm, at=(bx, by, bz))
        m.add(body, bm, "wood", L.wood_paint(L.shade("wood", r.uniform(0.9, 1.1))))
    for z, rad in ((0.045, 0.163), (0.335, 0.168)):
        bm = ring(L, rad+0.009, rad-0.010, 0.035, segments=12)
        L.xform(bm, at=(bx, by, bz+z))
        m.add(body, bm, "iron", L.flat("iron"))
    bm = L.lathe([(0.145, bz+0.355), (0.145, bz+0.385)], segs=12)
    L.xform(bm, at=(bx, by, 0))
    m.add(body, bm, "wood_dark", L.wood_paint("wood_dark", worn="wood"))
    for x in (bx-0.10, bx+0.10):
        tube(body, [(x, -0.64, 1.38), (x, -0.88, 1.36), (x, -0.94, 1.17),
                    (x, -0.86, 0.98), (x, -0.63, 0.96)], 0.022, "leather")

    wheel_names = ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]
    m.bounds_vs("bed and wheels / col_wagon lower", (3.37, 1.874, 1.45), (0.085, -0.022, 0.725),
                nodes=["bed"]+wheel_names)
    m.bounds_vs("canopy / col_wagon upper (rope tails extend below)", (2.78, 1.36, 1.18), (-0.21, 0, 1.97), nodes=["canopy"])
    m.bounds_vs("declared asset size", (4.909, 1.874, 2.56), (0.8545, -0.022, 1.28))
    m.view("rear_left", (-6.2, 3.8, 3.9), (-0.25, 0, 1.30), 52)
    return m


MODELS = {"wagon": wagon}
