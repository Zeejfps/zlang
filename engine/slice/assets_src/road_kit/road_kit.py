"""Hand-set road markers. Build only through the brief's --check command."""
import math
import bmesh
import bpy
from mathutils import Vector


def _cut(bm, point, normal, remove=True):
    result = bmesh.ops.bisect_plane(
        bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
        plane_co=point, plane_no=normal, dist=0.000001,
        clear_outer=remove, clear_inner=False)
    if remove:
        edges = [e for e in result['geom_cut'] if isinstance(e, bmesh.types.BMEdge) and e.is_boundary]
        if edges:
            bmesh.ops.holes_fill(bm, edges=edges)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))


def _clean(bm):
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.00001)
    bmesh.ops.dissolve_limit(bm, angle_limit=0.001, verts=list(bm.verts), edges=list(bm.edges))
    # Plane cuts can leave redundant collinear corners on the cap polygon.
    straight = []
    for v in bm.verts:
        if len(v.link_edges) == 2:
            a, b = [e.other_vert(v).co - v.co for e in v.link_edges]
            if a.length > 0 and b.length > 0 and a.normalized().cross(b.normalized()).length < 0.0001:
                straight.append(v)
    if straight:
        bmesh.ops.dissolve_verts(bm, verts=straight, use_face_split=False, use_boundary_tear=False)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def _fit(bm, size, at):
    lo = Vector(tuple(min(v.co[i] for v in bm.verts) for i in range(3)))
    hi = Vector(tuple(max(v.co[i] for v in bm.verts) for i in range(3)))
    for v in bm.verts:
        v.co = Vector(tuple((v.co[i] - (lo[i] + hi[i]) / 2) * size[i] / (hi[i] - lo[i]) + at[i] for i in range(3)))
    bm.normal_update()
    return bm


def _stone(L, size, at, seed):
    bm = L.faceted_rock((1, 1, 1), seed=seed, subdiv=2, rough=0.15, cuts=7)
    _cut(bm, (0, 0, -0.30), (0, 0, -1))
    # Stacking slabs have a broad bearing plane; the upright crown keeps its natural top.
    if size[2] < max(size[0], size[1]):
        _cut(bm, (0, 0, 0.31), (0, 0, 1))
    return _fit(_clean(bm), size, at)


def _stone_paint(L, tone, moss=False):
    def paint(co, n, rng):
        c = L.mix(tone, 'rock_dark', 0.12 * max(0, 1 - co.z / 0.3))
        if moss and n.z > 0.55:
            c = L.mix(c, 'moss', 0.75)
        return c
    return paint


def _difference(bm, cutter):
    """Temporary Blender objects; no files, and no objects survive the operation."""
    meshes, objects = [], []
    for name, src in (('carved_stone', bm), ('carving_tool', cutter)):
        mesh = bpy.data.meshes.new(name)
        src.to_mesh(mesh)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        meshes.append(mesh)
        objects.append(obj)
    bpy.context.view_layer.objects.active = objects[0]
    modifier = objects[0].modifiers.new('recess', 'BOOLEAN')
    modifier.operation = 'DIFFERENCE'
    modifier.solver = 'EXACT'
    modifier.object = objects[1]
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    result = bmesh.new()
    result.from_mesh(objects[0].data)
    actual_meshes = [o.data for o in objects]
    for obj in objects:
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in set(meshes + actual_meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    bm.free()
    cutter.free()
    return _clean(result)


def waystone(L):
    m = L.Model('waystone', seed=91014)
    # One noise-pushed icosphere, with eight deliberate quarry planes. Keep the
    # curved shoulder of the source rock instead of cropping it into a rectangle.
    bm = L.faceted_rock((0.95, 1.0, 3.6), seed=9140, subdiv=3, rough=0.13, cuts=0)
    for point, normal in (
        ((0.20, 0, 0), (1, 0, 0)),
        ((-0.20, 0, 0), (-1, 0, 0)),
        ((0, 0.46, 0), (0.08, 1, 0.025)),
        ((0, -0.46, 0), (-0.06, -1, -0.018)),
        ((0, 0, -1.10), (0, 0, -1)),
        ((0, 0, 1.64), (0.14, 0.32, 1)),
        ((0, 0.31, 1.38), (0.12, 0.74, 0.67)),
        ((0, -0.34, 1.46), (-0.08, -0.65, 0.76)),
    ):
        _cut(bm, point, normal)
    _fit(_clean(bm), (0.44, 0.90, 2.64), (0, 0, 1.28))
    # Broad, gently convex facets. These splits become changes in the outline,
    # not merely extra vertices on long straight edges. No rectangular neck.
    for z in (0.30, 0.65, 1.0, 1.40, 1.475, 1.54, 1.60, 1.66, 1.725, 2.0, 2.3, 2.5):
        _cut(bm, (0, 0, z), (0, 0, 1), remove=False)
    for y in (-0.24, 0, 0.23):
        _cut(bm, (0, y, 0), (0, 1, 0), remove=False)

    def weathered(p):
        x, y, z = p
        # Slight convexity across the two broad faces, irregular gentle taper.
        x += (1 if x >= 0 else -1) * (0.012 * math.sin(math.pi * max(0, z) / 2.6)
                                                     - 0.018 * (y / 0.45) ** 2)
        shoulder = min(1, max(0, (z - 1.7) / 0.6))
        y *= 1.025 - 0.065 * max(0, z) / 2.6 + 0.030 * math.sin(z * 5.1) + 0.28 * shoulder
        y += 0.012 * math.sin(z * 6.3)
        x += 0.006 * math.sin(z * 5.4)
        return Vector((x, y, z))

    # Solve the slab thickness around a true 3-degree centre-line lean. Packing
    # stones remain inside this same 0.55 x 0.90 footprint; height is exactly 2.6.
    outline = [weathered(v.co) for v in bm.verts]
    slope = math.tan(math.radians(3))
    low, high = 0.1, 2.0
    for _ in range(40):
        scale_x = (low + high) / 2
        xs = [p.x * scale_x + slope * p.z for p in outline]
        if max(xs) - min(xs) > 0.55:
            high = scale_x
        else:
            low = scale_x
    offset_x = -(max(xs) + min(xs)) / 2
    ylo, yhi = min(p.y for p in outline), max(p.y for p in outline)
    scale_y = 0.90 / (yhi - ylo)
    offset_y = -(yhi + ylo) * scale_y / 2

    def placed(p):
        q = weathered(p)
        return Vector((q.x * scale_x + slope * q.z + offset_x,
                       q.y * scale_y + offset_y, q.z))

    # 25 cm band: a shallow concave carving, deepest at its centre. No square
    # ledges or flat neck between blocks. Its edges meander with the stone.
    for v in bm.verts:
        if 1.475 < v.co.z < 1.725:
            depth = 0.035 * (1 - ((v.co.z - 1.60) / 0.125) ** 2)
            v.co.x *= (0.22 - depth / scale_x) / 0.22
            v.co.y *= (0.45 - depth / scale_y) / 0.45
        if 1.47 < v.co.z < 1.73:
            v.co.z += 0.014 * math.sin(v.co.y * 8 + v.co.x * 5)
    # Retain the approved 40 cm ring-and-cross design, now centred at 1.20 m.
    # The carved floor and four uncut quadrants all follow the convex front.
    floor = 0.22 - 0.03 / scale_x
    ring = L.lathe([(0.20, floor), (0.20, 0.36)], segs=24)
    for v in ring.verts:
        v.co = Vector((v.co.z, v.co.x, v.co.y + 1.20))
    bm = _difference(bm, ring)
    # Boolean cleanup dissolves the still-planar splits: restore them before
    # bending the broad faces, so the stone has facets rather than a giant n-gon.
    for z in (0.30, 0.65, 1.0, 1.40, 2.0, 2.3, 2.5):
        _cut(bm, (0, 0, z), (0, 0, 1), remove=False)
    for y in (-0.24, 0, 0.23):
        _cut(bm, (0, y, 0), (0, 1, 0), remove=False)
    # Islands overlap the recessed floor by 1 cm, never float or z-fight.
    islands = []
    for quadrant in range(4):
        start = quadrant * math.pi / 2
        points = [(0.027, 0.027)]
        a0 = math.asin(0.027 / 0.15)
        points += [(0.15 * math.cos(a0 + (math.pi / 2 - 2 * a0) * i / 5),
                    0.15 * math.sin(a0 + (math.pi / 2 - 2 * a0) * i / 5)) for i in range(6)]
        poly = [(y * math.cos(start) - z * math.sin(start), y * math.sin(start) + z * math.cos(start)) for y, z in points]
        island = L.prism(poly, floor - 0.01, 0.22)
        for v in island.verts:
            v.co = Vector((v.co.z, v.co.x, v.co.y + 1.20))
        islands.append(island)

    from mathutils import noise
    lichen = (0.45, 0.47, 0.38)
    def paint(co, n, rng):
        c = L.mix('rock_warm', 'rock_dark', 0.13 * max(0, 1 - co.z / 0.30))
        # Lichen is muted grey-green, in irregular coherent patches on the
        # crown, lower stone and weather side (-Y); no flat bright moss cap.
        patch = noise.noise(co * 5.0 + Vector((3.8, 1.7, 6.2)))
        weather = n.z > 0.40 or n.y < -0.35 or co.z < 0.30
        if weather:
            amount = max(0, min(1, (patch + 0.12) * 3.5))
            c = L.mix(c, lichen, amount)
        return c
    for part in [bm] + islands:
        # Triangulate while the cut facets are still planar; deforming a large
        # concave n-gon before triangulating can fold its edge at the carving.
        bmesh.ops.triangulate(part, faces=list(part.faces))
        for v in part.verts:
            v.co = placed(v.co)
        part.normal_update()
        m.add(m.root, part, 'stone_plain', paint)
    for k in range(6):
        a = 2 * math.pi * k / 6 + 0.17
        size = (0.23 + 0.01 * (k % 3), 0.23 + 0.025 * (k % 2), 0.10)
        part = _stone(L, size, (math.cos(a) * 0.145, math.sin(a) * 0.325, 0), 9141 + k)
        m.add(m.root, part, 'stone_plain', paint)
    m.bounds_vs('vs col_waystone', (0.50, 0.80, 2.50), (0, 0, 1.25))
    for label, y, z, depth in (('cross recess', 0, 1.20, floor),
                                ('ring recess', 0.178, 1.20, floor),
                                ('uncut island', 0.08, 1.28, 0.22),
                                ('front facet', 0.24, 1.20, 0.22),
                                ('band recess', 0, 1.60, 0.22 - 0.035 / scale_x)):
        target = placed(Vector((depth, y, z)))
        m.probe(label, target + Vector((1, 0, 0)), (-1, 0, 0), target.x, tol=0.008, kind='carving')
    m.view('carving', (4.2, -1.5, 2.3), (0.0, 0, 1.40), 65)
    m.view('road_10m', (10, -1, 1.65), (0.05, 0, 1.30), 50)
    m.view('road_100m', (100, -5, 1.65), (0.05, 0, 1.30), 50)
    return m


def signpost(L):
    m = L.Model('signpost', seed=91013)
    lean = L.euler(y=1.2, x=-0.6)
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.4
        part = _stone(L, (0.23 + 0.02 * (k % 2), 0.21, 0.18),
                      (math.cos(a) * 0.14, math.sin(a) * 0.14, 0.04), 9130 + k)
        m.add(m.root, part, 'stone_plain', _stone_paint(L, 'rock', k % 2 == 0))
    post = L.box((0.14, 0.14, 2.60), bevel=0.01, jitter=0.003, rng=m.rng, taper=(0.92, 0.94))
    L.xform(post, at=(0, 0, 1.30))
    L.xform(post, rot=lean)
    m.add(m.root, post, 'wood_dark', L.wood_paint('wood_dark', worn='wood', base_dark=0.15, z1=0.3))
    cap = L.plank(0.22, 0.20, 0.045, bevel=0.009, rng=m.rng, end_jitter=0.007, jitter=0.001)
    L.xform(cap, at=(0, 0, 2.61))
    L.xform(cap, rot=lean)
    m.add(m.root, cap, 'wood_dark', L.wood_paint('wood_dark', worn='wood'))
    for k, (angle, z, length) in enumerate(((0, 2.25, 1.05), (120, 2.0, 0.93), (215, 1.75, 0.87))):
        # Arrow outline in the board's X/Z plane, with hand-cut unequal corners.
        poly = [(-0.10, -0.086), (length - 0.25, -0.091), (length - 0.10, -0.008),
                (length - 0.255, 0.089), (-0.108, 0.083)]
        arm = L.prism(poly, -0.02, 0.02)
        for v in arm.verts:
            v.co = Vector((v.co.x, -v.co.z, v.co.y))
        bmesh.ops.bevel(arm, geom=list(arm.edges), offset=0.008, segments=1, affect='EDGES')
        # Split existing broad faces for painted strokes, with no raised lettering.
        strokes = [(0.16, 0.28 - k * 0.01), (0.33, 0.48 + k * 0.006), (0.54, 0.66 - k * 0.01)]
        for a, b in strokes:
            for x in (a, b):
                _cut(arm, (x, 0, 0), (1, 0, 0), remove=False)
        for h in (-0.025, 0.022):
            _cut(arm, (0, 0, h), (0, 0, 1), remove=False)
        rot = L.euler(z=angle)
        shift = lean @ Vector((0, 0, z))
        L.xform(arm, at=shift, rot=rot)
        before = set(m.root.bm.faces)
        m.add(m.root, arm, 'wood', L.wood_paint(L.shade('wood', (1.06, 0.94, 1.0)[k])))
        for f in set(m.root.bm.faces) - before:
            p = rot.inverted() @ (f.calc_center_median() - shift)
            if abs(p.y) > 0.019 and -0.0251 < p.z < 0.0221 and any(a < p.x < b for a, b in strokes):
                for loop in f.loops:
                    loop[m.root.col] = (*L.lin(L.col('wood_dark')), 1)
        for side in (-1, 1):
            for h in (-0.045, 0.045):
                nail = L.ico(radius=0.01, subdiv=1)
                L.xform(nail, at=(0.105, side * 0.021, h), scale=(1, 0.65, 1))
                L.xform(nail, at=shift, rot=rot)
                m.add(m.root, nail, 'iron', L.flat('iron'))
    m.bounds_vs('vs col_signpost (post only)', (0.20, 0.20, 2.60), (0, 0, 1.30))
    m.view('road_20m', (18, -8.718, 1.65), (0, 0, 1.30), 50)
    return m


def cairn(L):
    m = L.Model('cairn', seed=91015)
    stones = [
        ((0.50, 0.49, 0.25), (-0.20, -0.20, 0.085)),
        ((0.48, 0.50, 0.25), (0.20, -0.20, 0.085)),
        ((0.49, 0.50, 0.25), (-0.20, 0.20, 0.085)),
        ((0.50, 0.48, 0.25), (0.20, 0.20, 0.085)),
        ((0.50, 0.66, 0.24), (-0.14, 0.01, 0.30)),
        ((0.49, 0.61, 0.23), (0.16, -0.02, 0.305)),
        ((0.57, 0.53, 0.25), (0.015, 0.005, 0.525)),
        ((0.24, 0.26, 0.48), (-0.015, 0.015, 0.86)),
    ]
    for k, (size, at) in enumerate(stones):
        part = _stone(L, size, at, 9150 + k)
        tone = L.shade(L.mix('rock', 'rock_warm', (k % 3) / 2), (0.96, 1.06, 0.92, 1.0)[k % 4])
        m.add(m.root, part, 'stone_plain', _stone_paint(L, tone, k in (1, 3, 6)))
    m.bounds_vs('vs col_cairn', (0.80, 0.80, 1.0), (0, 0, 0.50))
    return m


MODELS = {'waystone': waystone, 'signpost': signpost, 'cairn': cairn}
