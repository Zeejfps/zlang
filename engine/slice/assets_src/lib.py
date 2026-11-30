# The Lost Lantern's asset library: palette, shared materials, mesh helpers, checks, GLB export
# and preview renders. Every model script builds a `Model` from these; build.py drives one model
# per Blender run. Blender 5.2, run headless; engine axes are Blender's (Z up, +X forward, metres).
#
# Geometry is built as bmesh parts in model space. Each part goes into a node (a glTF node) with
# one material, a painter (vertex colour per corner) and a shading rule (flat or smooth up to an
# angle). Colour is albedo in COLOR_0; the material carries roughness, metallic, emission, alpha.
import bpy
import bmesh
import math
import os
import json
import struct
import random
from mathutils import Vector, Matrix, Quaternion, noise
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
SLICE = os.path.dirname(HERE)
MODELS_DIR = os.path.join(SLICE, "content", "models")
PREVIEW_DIR = os.path.join(SLICE, "out", "assets")

# ---------------------------------------------------------------------------------------------
# Palette (sRGB 0..1). One palette for the whole set: warm woods, cool greys, muted greens, a few
# saturated accents (Mara's scarf, brass, flame).

PALETTE = {
    "wood":         (0.60, 0.43, 0.26),
    "wood_light":   (0.70, 0.53, 0.33),
    "wood_dark":    (0.36, 0.24, 0.14),
    "wood_grey":    (0.50, 0.44, 0.37),   # weathered boards
    "bark":         (0.33, 0.24, 0.17),
    "bark_dark":    (0.24, 0.17, 0.12),
    "leaf_dark":    (0.11, 0.24, 0.15),
    "leaf_mid":     (0.17, 0.33, 0.18),
    "leaf_light":   (0.30, 0.45, 0.22),
    "moss":         (0.33, 0.39, 0.22),
    "rock":         (0.47, 0.45, 0.42),
    "rock_dark":    (0.33, 0.31, 0.29),
    "rock_warm":    (0.50, 0.45, 0.39),
    "iron":         (0.30, 0.29, 0.28),
    "brass":        (0.86, 0.66, 0.30),
    "coat":         (0.22, 0.34, 0.27),
    "coat_dark":    (0.15, 0.24, 0.19),
    "scarf":        (0.68, 0.17, 0.13),
    "trousers":     (0.30, 0.25, 0.20),
    "leather":      (0.45, 0.29, 0.16),
    "leather_dark": (0.26, 0.17, 0.10),
    "skin":         (0.86, 0.66, 0.53),
    "cheek":        (0.90, 0.56, 0.48),
    "lip":          (0.62, 0.32, 0.28),
    "eye":          (0.10, 0.08, 0.07),
    "eye_white":    (0.95, 0.94, 0.90),
    "hair":         (0.45, 0.22, 0.11),
    "hat":          (0.40, 0.29, 0.18),
    "rope":         (0.66, 0.55, 0.36),
    "flame":        (1.00, 0.42, 0.08),
    "flame_core":   (1.00, 0.86, 0.48),
    "ember":        (0.95, 0.32, 0.06),
    "ash":          (0.28, 0.26, 0.25),
    "glow_warm":    (1.00, 0.82, 0.52),
    "glow_cool":    (0.50, 0.78, 1.00),
    "glass":        (0.80, 0.90, 0.92),
    "apple":        (0.74, 0.12, 0.09),
    "apple_light":  (0.86, 0.48, 0.18),
    "stem":         (0.35, 0.22, 0.10),
    "thatch":       (0.68, 0.58, 0.36),
    "white":        (1.0, 1.0, 1.0),
}

def lin(c):
    """sRGB 0..1 to linear (vertex colours and glTF factors are linear)."""
    def f(x):
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    return (f(c[0]), f(c[1]), f(c[2]))

def col(name_or_rgb):
    return PALETTE[name_or_rgb] if isinstance(name_or_rgb, str) else name_or_rgb

def mix(a, b, t):
    a, b = col(a), col(b)
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

def shade(c, k):
    c = col(c)
    return tuple(min(1.0, max(0.0, x * k)) for x in c)

# ---------------------------------------------------------------------------------------------
# Materials: few, shared, by name (the game maps names to its material records). Base colour
# factor is white (albedo lives in COLOR_0) except glass's alpha. Emission colour is sRGB here and
# written linear; strength > 1 goes out as KHR_materials_emissive_strength.

MATERIALS = {
    #  name        roughness metallic emission(sRGB)        strength alpha  double_sided
    "wood":      dict(rough=0.80, metal=0.0),
    "wood_dark": dict(rough=0.85, metal=0.0),
    "bark":      dict(rough=0.92, metal=0.0),
    "leaves":    dict(rough=0.80, metal=0.0),
    "rock":      dict(rough=0.90, metal=0.0),
    "grass":     dict(rough=0.95, metal=0.0),   # the mine kit's hill (detail: the grass set)
    "gravel":    dict(rough=0.95, metal=0.0),   # the mine's floors (detail: the gravel set)
    "stone":     dict(rough=0.90, metal=0.0),   # laid fieldstone masonry: fireplaces, chimneys (detail: the fieldstone set)
    "stone_plain": dict(rough=0.88, metal=0.0), # single modelled stones in masonry (no detail: one stone, not a texture of many)
    "iron":      dict(rough=0.60, metal=0.70),
    "brass":     dict(rough=0.35, metal=1.0),
    "cloth":     dict(rough=0.95, metal=0.0),
    "leather":   dict(rough=0.65, metal=0.0),
    "skin":      dict(rough=0.55, metal=0.0),
    "hair":      dict(rough=0.60, metal=0.0),
    "fruit":     dict(rough=0.45, metal=0.0),
    "rope":      dict(rough=0.95, metal=0.0),
    "thatch":    dict(rough=0.95, metal=0.0),
    "glass":     dict(rough=0.05, metal=0.0, alpha=0.30, double_sided=True),
    "flame":     dict(rough=1.00, metal=0.0, emit="flame", strength=3.0),
    "glow_warm": dict(rough=1.00, metal=0.0, emit="glow_warm", strength=4.0),
    "glow_cool": dict(rough=1.00, metal=0.0, emit="glow_cool", strength=3.0),
}

COLOR_ATTR = "Col"
_mat_cache = {}

def material(name):
    if name in _mat_cache:
        return _mat_cache[name]
    spec = MATERIALS[name]
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = COLOR_ATTR
    attr.location = (-300, 200)
    # The exporter doesn't follow this link and writes the socket's own value as
    # baseColorFactor: white, so COLOR_0 is the albedo.
    bsdf.inputs["Base Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = spec["rough"]
    bsdf.inputs["Metallic"].default_value = spec["metal"]
    if "emit" in spec:
        e = lin(col(spec["emit"]))
        bsdf.inputs["Emission Color"].default_value = (e[0], e[1], e[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = spec["strength"]
    if "alpha" in spec:
        bsdf.inputs["Alpha"].default_value = spec["alpha"]
        m.surface_render_method = "BLENDED"
    m.use_backface_culling = not spec.get("double_sided", False)
    _mat_cache[name] = m
    return m

# ---------------------------------------------------------------------------------------------
# Painters: f(co, normal, rng) -> sRGB colour. `co` and `normal` are model space. Jitter comes
# from the position (hjit), not the rng, so corners sharing a vertex share a colour and smooth
# surfaces stay smooth.

def hjit(co):
    """A deterministic value in [-0.5, 0.5) from a position."""
    x = math.sin(co.x * 127.1 + co.y * 311.7 + co.z * 74.7) * 43758.5453
    return (x - math.floor(x)) - 0.5

def prism(poly, z0, z1):
    """Extrude a convex 2D polygon [(x, y), ...] (counter-clockwise) from z0 to z1."""
    bm = bmesh.new()
    lo = [bm.verts.new((x, y, z0)) for x, y in poly]
    hi = [bm.verts.new((x, y, z1)) for x, y in poly]
    n = len(poly)
    bm.faces.new(list(reversed(lo)))
    bm.faces.new(hi)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bm.normal_update()
    return bm

def flat(c):
    c = col(c)
    return lambda co, n, r: c

def varied(c, amount=0.06):
    """One tone per part with a small per-corner jitter."""
    c = col(c)
    return lambda co, n, r: shade(c, 1.0 + hjit(co) * amount)

def wood_paint(c, worn="wood_light", base_dark=0.0, z0=0.0, z1=1.0):
    """Albedo with lighter worn edges (bevel faces) and an optional darker base."""
    c, w = col(c), col(worn)
    def f(co, n, r):
        a = abs(n.x), abs(n.y), abs(n.z)
        out = c
        if max(a) < 0.93:                     # a bevel face: catches light, worn lighter
            out = mix(c, w, 0.45)
        if base_dark > 0.0:
            t = min(1.0, max(0.0, (co.z - z0) / max(1e-6, z1 - z0)))
            out = shade(out, 1.0 - base_dark * (1.0 - t))
        return shade(out, 1.0 + hjit(co) * 0.05)
    return f

def rock_paint(c, moss=None, moss_from=0.55, dark=None, z0=0.0, z1=1.0, seed=0, freq=1.7):
    """Rock tone mottled by noise, darker toward z0, moss on up-facing faces."""
    c = col(c)
    d = col(dark) if dark else shade(c, 0.72)
    def f(co, n, r):
        t = min(1.0, max(0.0, (co.z - z0) / max(1e-6, z1 - z0)))
        k = noise.noise(co * freq + Vector((seed * 3.1, seed * 1.3, 0.0))) + 0.5 * noise.noise(co * freq * 3.3 + Vector((seed, 2.0, 1.0)))
        out = mix(d, c, 0.55 + 0.45 * t)
        out = shade(out, 1.0 + 0.12 * k)
        if moss and n.z > moss_from:
            m = noise.noise(co * 0.9 + Vector((seed, 0.0, 5.0)))
            if m > -0.15:
                out = mix(out, moss, min(1.0, (n.z - moss_from) / (1.0 - moss_from) + 0.3))
        return shade(out, 1.0 + hjit(co) * 0.04)
    return f

def gradient_z(c0, c1, z0, z1, jitter=0.04):
    def f(co, n, r):
        t = min(1.0, max(0.0, (co.z - z0) / max(1e-6, z1 - z0)))
        return shade(mix(c0, c1, t), 1.0 + hjit(co) * jitter)
    return f

# ---------------------------------------------------------------------------------------------
# Primitive bmeshes, built at the origin; `place` moves them.

def quat(wxyz):
    return Quaternion(wxyz)

def xform(bm, at=(0, 0, 0), rot=None, scale=None):
    m = Matrix.Translation(Vector(at))
    if rot is not None:
        q = rot if isinstance(rot, Quaternion) else (Quaternion(rot) if len(rot) == 4 else None)
        if q is None:
            from mathutils import Euler
            q = Euler([math.radians(a) for a in rot]).to_quaternion()
        m = m @ q.to_matrix().to_4x4()
    if scale is not None:
        m = m @ Matrix.Diagonal(Vector((scale[0], scale[1], scale[2], 1.0)))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return bm

def euler(x=0.0, y=0.0, z=0.0):
    from mathutils import Euler
    return Euler((math.radians(x), math.radians(y), math.radians(z))).to_quaternion()

def box(size, bevel=0.0, segs=1, jitter=0.0, rng=None, taper=None):
    """A box of full extents `size`, centred. `jitter` moves each corner (before bevelling) by up
    to that much for an irregular, hand-cut look; `taper` (sx, sy) scales the top face."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if taper and v.co.z > 0:
            v.co.x *= taper[0]
            v.co.y *= taper[1]
        if jitter and rng:
            v.co += Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * jitter
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segs, profile=0.5,
                        affect="EDGES", clamp_overlap=True)
    return bm

def plank(length, width, thick, bevel=0.012, rng=None, end_jitter=0.02, jitter=0.004):
    """A board along X: uneven ends, slightly irregular faces, chamfered edges."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        x = v.co.x * length
        if rng:
            x += rng.uniform(-end_jitter, end_jitter) * (1 if v.co.x > 0 else 1)
        v.co = Vector((x, v.co.y * width, v.co.z * thick))
        if rng:
            v.co.y += rng.uniform(-jitter, jitter)
            v.co.z += rng.uniform(-jitter, jitter)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, thick * 0.4, width * 0.4),
                        segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
    return bm

def lathe(profile, segs=16, cap_bottom=True, cap_top=True, sx=1.0, sy=1.0, wobble=None, phase=0.0):
    """Revolve [(radius, z), ...] (bottom to top) about Z. Radius 0 at an end makes a point.
    `wobble(ring, seg, angle) -> radius factor` roughens the silhouette."""
    bm = bmesh.new()
    rings = []
    for i, (r, z) in enumerate(profile):
        ring = []
        if r <= 1e-6:
            ring = [bm.verts.new((0.0, 0.0, z))]
        else:
            for s in range(segs):
                a = phase + 2 * math.pi * s / segs
                k = wobble(i, s, a) if wobble else 1.0
                ring.append(bm.verts.new((math.cos(a) * r * k * sx, math.sin(a) * r * k * sy, z)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        if len(a) == 1 and len(b) == 1:
            continue
        if len(a) == 1:
            for s in range(segs):
                bm.faces.new((a[0], b[(s + 1) % segs], b[s]))
        elif len(b) == 1:
            for s in range(segs):
                bm.faces.new((a[s], a[(s + 1) % segs], b[0]))
        else:
            for s in range(segs):
                bm.faces.new((a[s], a[(s + 1) % segs], b[(s + 1) % segs], b[s]))
    if cap_bottom and len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if cap_top and len(rings[-1]) > 1:
        bm.faces.new(rings[-1])
    bm.normal_update()
    return bm

def _frames(points):
    """Parallel-transport frames (tangent, normal, binormal) along a polyline."""
    ts = []
    n = len(points)
    for i in range(n):
        a = points[max(0, i - 1)]
        b = points[min(n - 1, i + 1)]
        ts.append((b - a).normalized())
    up = Vector((0, 0, 1)) if abs(ts[0].z) < 0.9 else Vector((1, 0, 0))
    nrm = ts[0].cross(up).normalized()
    out = []
    for i, t in enumerate(ts):
        if i > 0:
            nrm = (nrm - t * nrm.dot(t)).normalized()
        out.append((t, nrm, t.cross(nrm).normalized()))
    return out

def tube(points, radii, segs=8, cap_start=True, cap_end=True, closed=False, squash=1.0,
         wobble=None):
    """Sweep a circle along `points` (Vectors) with per-point radius. `closed` joins the ends
    (a ring). `squash` scales the cross-section along the binormal."""
    pts = [Vector(p) for p in points]
    if isinstance(radii, (int, float)):
        radii = [radii] * len(pts)
    fr = _frames(pts + ([pts[0], pts[1]] if closed else []))[: len(pts)]
    if closed:
        # tangents at the seam from neighbours across it
        n = len(pts)
        fixed = []
        for i in range(n):
            t = (pts[(i + 1) % n] - pts[i - 1]).normalized()
            nr = fr[i][1]
            nr = (nr - t * nr.dot(t)).normalized()
            fixed.append((t, nr, t.cross(nr).normalized()))
        fr = fixed
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(pts):
        t, nr, bn = fr[i]
        ring = []
        for s in range(segs):
            a = 2 * math.pi * s / segs
            k = wobble(i, s) if wobble else 1.0
            off = nr * math.cos(a) * radii[i] * k + bn * math.sin(a) * radii[i] * squash * k
            ring.append(bm.verts.new(p + off))
        rings.append(ring)
    count = len(rings) if closed else len(rings) - 1
    for i in range(count):
        a, b = rings[i], rings[(i + 1) % len(rings)]
        for s in range(segs):
            bm.faces.new((a[s], a[(s + 1) % segs], b[(s + 1) % segs], b[s]))
    if not closed:
        if cap_start:
            bm.faces.new(list(reversed(rings[0])))
        if cap_end:
            bm.faces.new(rings[-1])
    bm.normal_update()
    # make outward: if the first face points inward, flip all
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm

def ico(radius=1.0, subdiv=2):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    return bm

def uvsphere(radius=1.0, segs=12, rings=8):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    return bm

def faceted_rock(size, seed, subdiv=2, rough=0.18, flat_bottom=None, scale_noise=1.4, cuts=7, cut_depth=(0.27, 0.4)):
    """An icosphere pushed by seeded noise, then cut by `cuts` random planes so it reads as a
    broken, faceted stone (not a blob), then scaled so its bounds are `size` (full extents)."""
    rng = random.Random(seed)
    bm = ico(0.5, subdiv)
    off = Vector((rng.uniform(-50, 50), rng.uniform(-50, 50), rng.uniform(-50, 50)))
    for v in bm.verts:
        d = v.co.normalized()
        k = 1.0 + rough * noise.noise(d * scale_noise + off) + rough * 0.5 * noise.noise(d * 3.1 + off)
        v.co = d * 0.5 * k
    for _ in range(cuts):
        pn = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.6, 1))).normalized()
        lim = rng.uniform(*cut_depth)
        for v in bm.verts:
            d = v.co.dot(pn)
            if d > lim:
                v.co -= pn * (d - lim)
    lo = Vector((min(v.co.x for v in bm.verts), min(v.co.y for v in bm.verts), min(v.co.z for v in bm.verts)))
    hi = Vector((max(v.co.x for v in bm.verts), max(v.co.y for v in bm.verts), max(v.co.z for v in bm.verts)))
    c = (lo + hi) / 2
    ext = hi - lo
    for v in bm.verts:
        p = v.co - c
        v.co = Vector((p.x / ext.x * size[0], p.y / ext.y * size[1], p.z / ext.z * size[2]))
        if flat_bottom is not None and v.co.z < flat_bottom:
            v.co.z = flat_bottom + (v.co.z - flat_bottom) * 0.15
    bm.normal_update()
    return bm

def grid(nx, ny, sx, sy):
    """A plane in XY, centred, facing +Z, nx by ny quads."""
    bm = bmesh.new()
    vs = []
    for j in range(ny + 1):
        row = []
        for i in range(nx + 1):
            row.append(bm.verts.new(((i / nx - 0.5) * sx, (j / ny - 0.5) * sy, 0.0)))
        vs.append(row)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new((vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i]))
    return bm

def flame_tongue(height, radius, seed, segs=10, rings=7, twist=1.2, lobes=3, lean=(0.0, 0.0)):
    """A flame: a teardrop lathe, lobed and twisted, its tip pulled sideways by `lean`."""
    rng = random.Random(seed)
    ph = rng.uniform(0, 6.28)
    prof = [(0.0, 0.0)]
    for i in range(1, rings):
        t = i / rings
        r = radius * (math.sin(math.pi * min(1.0, t * 1.6)) if t < 0.32 else (1.0 - (t - 0.32) / 0.68) ** 1.25)
        prof.append((max(r, radius * 0.06), height * t))
    prof.append((0.0, height))
    def wob(i, s, a):
        t = i / rings
        return 1.0 + 0.28 * t * math.sin(lobes * (a + twist * t) + ph)
    bm = lathe(prof, segs=segs, cap_bottom=False, cap_top=False, wobble=wob)
    for v in bm.verts:
        t = v.co.z / height
        v.co.x += lean[0] * t * t
        v.co.y += lean[1] * t * t
    bm.normal_update()
    return bm

def displace(bm, fn):
    for v in bm.verts:
        v.co = fn(v.co.copy())
    bm.normal_update()
    return bm

def merge_parts(*bms):
    """Concatenate bmeshes into the first (geometry only)."""
    out = bms[0]
    for b in bms[1:]:
        mp = {}
        for v in b.verts:
            mp[v] = out.verts.new(v.co)
        for f in b.faces:
            out.faces.new([mp[v] for v in f.verts])
        b.free()
    out.normal_update()
    return out

# ---------------------------------------------------------------------------------------------
# Model: nodes of accumulated parts; finalise into objects; checks; export; previews.

class Node:
    def __init__(self, model, name, origin, parent):
        self.model, self.name, self.origin, self.parent = model, name, Vector(origin), parent
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new(COLOR_ATTR)
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.mats = []
        self.props = {}
        self.empty = False
        self.obj = None

class Model:
    def __init__(self, name, seed=1):
        self.name = name
        self.rng = random.Random(seed)
        self.nodes = []
        self.root = self.node(name)
        self.probes = []
        self.area_probes = []
        self.view_lights = {}
        self.bounds_checks = []
        self.views = []          # (label, cam_location, target, lens)
        self.failures = []

    def node(self, name, origin=(0, 0, 0), parent=None, empty=False, props=None):
        n = Node(self, name, origin, parent if parent is not None else (self.root if self.nodes else None))
        n.empty = empty
        n.props = props or {}
        self.nodes.append(n)
        return n

    def add(self, node, bm, mat, paint, smooth=None, seed=None):
        """Append `bm` (model space) to `node`. `smooth`: None = flat facets; an angle in degrees
        = smooth shading, split where faces meet sharper than it."""
        rng = random.Random(seed if seed is not None else self.rng.randrange(1 << 30))
        if mat not in node.mats:
            node.mats.append(mat)
        mi = node.mats.index(mat)
        bm.normal_update()
        upright = is_upright(bm)
        nb = node.bm
        mp = {}
        for v in bm.verts:
            mp[v] = nb.verts.new(v.co - node.origin)
        for f in bm.faces:
            try:
                nf = nb.faces.new([mp[v] for v in f.verts])
            except ValueError:
                continue
            nf.material_index = mi
            nf.smooth = smooth is not None
            for l_src, l_dst in zip(f.loops, nf.loops):
                l_dst[node.uv].uv = part_uv(l_src.vert.co, f.normal, upright)
                c = paint(l_src.vert.co, f.normal, rng)
                c = lin(c)
                l_dst[node.col] = (c[0], c[1], c[2], 1.0)
        # sharp edges, decided on the source part's dihedral angles
        lim = math.radians(smooth) if smooth is not None else -1.0
        for e in bm.edges:
            sharp = True
            if smooth is not None and len(e.link_faces) == 2:
                sharp = e.calc_face_angle(0.0) > lim
            ne = nb.edges.get((mp[e.verts[0]], mp[e.verts[1]]))
            if ne is not None:
                ne.smooth = not sharp
        bm.free()

    # ---- checks
    def probe(self, label, origin, direction, expect, tol=0.02, kind="walkable"):
        """Ray from `origin` along `direction`: the hit's coordinate on the ray's main axis must
        be `expect` (within `tol`). expect=None: nothing may be hit within 50 m (an opening)."""
        self.probes.append((label, Vector(origin), Vector(direction).normalized(), expect, tol, kind))

    def probe_area(self, label, corner, du, dv, nu, nv, direction, expect, tol_mean=0.02, tol_in=0.05):
        """A grid of rays (nu x nv from `corner` along du, dv) toward a surface the record puts at
        `expect` on the ray's main axis: the surface's mean must be within `tol_mean` of it, and no
        point may stand more than `tol_in` in front of it (into the walkable space)."""
        c, du, dv = Vector(corner), Vector(du), Vector(dv)
        origins = [c + du * ((i + 0.5) / nu) + dv * ((j + 0.5) / nv) for i in range(nu) for j in range(nv)]
        self.area_probes.append((label, origins, Vector(direction).normalized(), expect, tol_mean, tol_in))

    def bounds_vs(self, label, size, at, nodes=None, material=None):
        """Print how the model's bounds differ from a record box (full `size` centred `at`)."""
        self.bounds_checks.append((label, Vector(size), Vector(at), nodes, material))

    def view(self, label, cam, target, lens=50.0, lights=None):
        """An extra preview. `lights`: [(position, watts, (r, g, b)), ...] point lights for this
        render only (interiors: stand-ins for the game's lantern and sentinel lights)."""
        self.views.append((label, Vector(cam), Vector(target), lens))
        self.view_lights[label] = lights or []

# ---- finalise

def is_upright(bm):
    """Whether a part is taller than it is wide (its bounds' z extent the largest): a post, a
    stave, a trunk."""
    if len(bm.verts) == 0:
        return False
    lo = Vector((min(v.co.x for v in bm.verts), min(v.co.y for v in bm.verts), min(v.co.z for v in bm.verts)))
    hi = Vector((max(v.co.x for v in bm.verts), max(v.co.y for v in bm.verts), max(v.co.z for v in bm.verts)))
    d = hi - lo
    return d.z > d.x and d.z > d.y

def part_uv(p, n, upright):
    """Box projection in model space, 1 UV unit = 1 m, by the face's normal. u runs along X or Y,
    so a texture's grain (planks, strata) runs level, except on the side faces of an upright part,
    where u runs up Z: grain along a post or a stave, not across it (in the game, level grain on
    posts read as stacked bricks)."""
    a = abs(n.x), abs(n.y), abs(n.z)
    if a[2] >= a[0] and a[2] >= a[1]:
        return (p.x, p.y)
    side = p.y if a[0] >= a[1] else p.x
    return (p.z, side) if upright else (side, p.z)

def finalize(model):
    for n in model.nodes:
        if n.empty or len(n.bm.faces) == 0:
            obj = bpy.data.objects.new(n.name, None)
            obj.empty_display_size = 0.05
        else:
            bm = n.bm
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5) if False else None
            bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="BEAUTY")
            bm.normal_update()
            me = bpy.data.meshes.new(n.name)
            bm.to_mesh(me)
            for m in n.mats:
                me.materials.append(material(m))
            ca = me.color_attributes.get(COLOR_ATTR)
            me.color_attributes.active_color = ca
            me.color_attributes.render_color_index = me.color_attributes.find(COLOR_ATTR)
            obj = bpy.data.objects.new(n.name, me)
        for k, v in n.props.items():
            obj[k] = v
        bpy.context.scene.collection.objects.link(obj)
        n.obj = obj
    for n in model.nodes:
        if n.parent is not None:
            n.obj.parent = n.parent.obj
            n.obj.location = n.origin - n.parent.origin
        else:
            n.obj.location = n.origin
    bpy.context.view_layer.update()

def triangles(model):
    t = 0
    for n in model.nodes:
        if n.obj and n.obj.type == "MESH":
            t += len(n.obj.data.polygons)
    return t

def _world_tris(model, nodes=None, material=None):
    verts, polys = [], []
    for n in model.nodes:
        if nodes and n.name not in nodes:
            continue
        o = n.obj
        if not o or o.type != "MESH":
            continue
        mw = o.matrix_world
        base = len(verts)
        mats = [s.material.name if s.material else "" for s in o.material_slots]
        polys_here = [p for p in o.data.polygons if material is None or mats[p.material_index] == material]
        used = sorted({i for p in polys_here for i in p.vertices})
        remap = {i: base + k for k, i in enumerate(used)}
        verts.extend([mw @ o.data.vertices[i].co for i in used])
        polys.extend([[remap[i] for i in p.vertices] for p in polys_here])
    return verts, polys

def run_checks(model):
    verts, polys = _world_tris(model)
    bvh = BVHTree.FromPolygons(verts, polys)
    ok = True
    for label, origin, d, expect, tol, kind in model.probes:
        hit = bvh.ray_cast(origin, d, 50.0)
        axis = max(range(3), key=lambda i: abs(d[i]))
        if expect is None:
            if hit[0] is not None:
                print(f"CHECK FAIL {model.name} {label}: opening blocked at {tuple(round(x, 3) for x in hit[0])}")
                ok = False
            else:
                print(f"CHECK ok   {model.name} {label}: clear")
            continue
        if hit[0] is None:
            print(f"CHECK FAIL {model.name} {label}: no surface (expected {expect})")
            ok = False
            continue
        got = hit[0][axis]
        diff = got - expect
        bad = abs(diff) > tol
        print(f"CHECK {'FAIL' if bad else 'ok  '} {model.name} {kind} {label}: {got:.4f} vs {expect:.4f} (diff {diff * 100:+.1f} cm, tol {tol * 100:.0f} cm)")
        ok = ok and not bad
    for label, origins, d, expect, tol_mean, tol_in in model.area_probes:
        diffs = []
        missed = 0
        axis = max(range(3), key=lambda i: abs(d[i]))
        for o in origins:
            hit = bvh.ray_cast(o, d, 50.0)
            if hit[0] is None:
                missed += 1
                continue
            # positive = the surface stands in front of the record's plane (into the open space)
            diffs.append((expect - hit[0][axis]) * (1 if d[axis] > 0 else -1))
        if not diffs:
            print(f"CHECK FAIL {model.name} surface {label}: no hits")
            ok = False
            continue
        mean = sum(diffs) / len(diffs)
        worst = max(diffs)
        bad = abs(mean) > tol_mean or worst > tol_in or missed > 0
        print(f"CHECK {'FAIL' if bad else 'ok  '} {model.name} surface {label}: mean {mean * 100:+.1f} cm (tol {tol_mean * 100:.0f}),"
              f" most into the open {worst * 100:+.1f} cm (tol {tol_in * 100:.0f}), deepest {min(diffs) * 100:+.1f} cm,"
              f" {len(diffs)} rays{f', {missed} MISSED' if missed else ''}")
        ok = ok and not bad
    for label, size, at, nodes, material in model.bounds_checks:
        vs, _ = _world_tris(model, nodes, material)
        lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
        hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
        rlo, rhi = at - size / 2, at + size / 2
        dl, dh = lo - rlo, hi - rhi
        print(f"BOUNDS {model.name} {label}: mesh {tuple(round(x, 3) for x in lo)}..{tuple(round(x, 3) for x in hi)}"
              f" record {tuple(round(x, 3) for x in rlo)}..{tuple(round(x, 3) for x in rhi)}"
              f" diff min {tuple(round(x * 100, 1) for x in dl)} cm max {tuple(round(x * 100, 1) for x in dh)} cm")
    return ok

# ---- export

# engine/gltf/README.md, "Exporting from Blender (5.2)", word for word, plus use_selection (the
# preview scene's camera, lights and ground stay out). The models carry no images, so the
# README's UriOnlyImages hook has nothing to do; inspect_glb fails on any image.
EXPORT_OPTIONS = dict(
    export_format="GLB", export_keep_originals=True, export_image_format="AUTO",
    export_texcoords=True, export_normals=True, export_tangents=True, export_materials="EXPORT",
    export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_attributes=False,
    export_extras=True, export_yup=True, export_apply=False, export_cameras=False, export_lights=False,
    export_animations=False, export_skins=False, export_morph=False,
    export_draco_mesh_compression_enable=False, export_meshopt_compression_enable=False,
    export_use_gltfpack=False, export_gpu_instances=False,
    use_selection=True,
)


def _patch_exporter_vertex_colors():
    """Blender 5.2's exporter (primitive_extract.py, manage_material_info) records, for the second
    and later materials sharing a mesh's vertex colour, the colour's *key* ("Col") instead of its
    glTF name ("COLOR_0"); the colour pass then fills those primitives' COLOR_0 with white. Map such
    keys back to their names just before that pass reads them. Runtime only: Blender's files are
    untouched; inspect_glb fails any all-white COLOR_0 if this stops working."""
    from io_scene_gltf2.blender.exp import primitive_extract as pe
    cls = pe.PrimitiveCreator
    if getattr(cls, "_lantern_patched", False):
        return
    orig = cls._PrimitiveCreator__manage_color_attributes
    def fixed(self, *a, **k):
        names = {(vc["color"] or "") + (vc["alpha"] or ""): vc["gltf_name"] for vc in self.vc_infos}
        names.update({(vc["color"] or ""): vc["gltf_name"] for vc in self.vc_infos})
        for idx, v in list(self.material_idxs_using_vc.items()):
            if not str(v).startswith("COLOR_") and v in names:
                self.material_idxs_using_vc[idx] = names[v]
        return orig(self, *a, **k)
    cls._PrimitiveCreator__manage_color_attributes = fixed
    cls._lantern_patched = True
def export(model, path):
    _patch_exporter_vertex_colors()
    bpy.ops.object.select_all(action="DESELECT")
    for n in model.nodes:
        n.obj.select_set(True)
    bpy.context.view_layer.objects.active = model.root.obj
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, **EXPORT_OPTIONS)
    return inspect_glb(path)

def read_glb_json(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, ver, length = struct.unpack_from("<III", data, 0)
    assert magic == 0x46546C67 and ver == 2, "not a GLB 2.0"
    clen, ctype = struct.unpack_from("<II", data, 12)
    return json.loads(data[20:20 + clen].decode("utf-8")), len(data)

def inspect_glb(path):
    """Summarise the GLB (triangles, nodes, materials) and fail on anything outside the subset."""
    j, size = read_glb_json(path)
    with open(path, "rb") as f:
        data = f.read()
    bin_off = 20 + struct.unpack_from("<I", data, 12)[0] + 8
    problems = []
    for key in ("images", "textures", "skins", "animations", "samplers"):
        if j.get(key):
            problems.append(f"has {key}")
    tris = 0
    for m in j.get("meshes", []):
        for p in m["primitives"]:
            if p.get("mode", 4) != 4:
                problems.append(f"mesh {m.get('name')} primitive mode {p.get('mode')}")
            if "targets" in p:
                problems.append(f"mesh {m.get('name')} has morph targets")
            attrs = set(p["attributes"])
            extra = attrs - {"POSITION", "NORMAL", "TANGENT", "TEXCOORD_0", "COLOR_0"}
            if extra:
                problems.append(f"mesh {m.get('name')} attributes {sorted(extra)}")
            if "COLOR_0" not in attrs:
                problems.append(f"mesh {m.get('name')} lacks COLOR_0")
            else:
                # every albedo in the palette is below white: an all-white COLOR_0 is a fill
                a = j["accessors"][p["attributes"]["COLOR_0"]]
                if a["componentType"] == 5126 and a.get("max") is None:
                    bv = j["bufferViews"][a["bufferView"]]
                    n = {"VEC3": 3, "VEC4": 4}[a["type"]]
                    off = bin_off + bv.get("byteOffset", 0) + a.get("byteOffset", 0)
                    vals = struct.unpack_from(f"<{a['count'] * n}f", data, off)
                    rgb = [v for i, v in enumerate(vals) if i % n < 3]
                    if min(rgb) > 0.999:
                        mat = j["materials"][p["material"]]["name"] if "material" in p else "?"
                        problems.append(f"mesh {m.get('name')} primitive ({mat}) has an all-white COLOR_0")
            tris += j["accessors"][p["indices"]]["count"] // 3
    mats = [m.get("name") for m in j.get("materials", [])]
    for m in mats:
        if m not in MATERIALS:
            problems.append(f"material {m} not in the shared set")
    for m in j.get("materials", []):
        f = m.get("pbrMetallicRoughness", {}).get("baseColorFactor", [1, 1, 1, 1])
        if any(abs(x - 1.0) > 1e-4 for x in f[:3]):
            problems.append(f"material {m.get('name')} baseColorFactor {f[:3]} is not white")
        spec = MATERIALS.get(m.get("name"), {})
        want_blend = "alpha" in spec
        if want_blend != (m.get("alphaMode") == "BLEND"):
            problems.append(f"material {m.get('name')} alphaMode {m.get('alphaMode', 'OPAQUE')}")
        if spec.get("double_sided", False) != m.get("doubleSided", False):
            problems.append(f"material {m.get('name')} doubleSided {m.get('doubleSided', False)}")
    nodes = [n.get("name") for n in j.get("nodes", [])]
    return dict(tris=tris, size=size, nodes=nodes, materials=mats,
                extensions=j.get("extensionsUsed", []), problems=problems)

# ---- previews

def _look_at(obj, target):
    d = Vector(target) - obj.location
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()

def setup_preview_scene(ground=True, ground_z=0.0, ground_size=200.0):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    try:
        sc.eevee.taa_render_samples = 48
        sc.eevee.use_shadows = True
    except Exception:
        pass
    try:
        sc.eevee.use_raytracing = True
    except Exception:
        pass
    sc.view_settings.view_transform = "Standard"
    try:
        sc.view_settings.look = "None"
    except Exception:
        pass
    sc.render.film_transparent = False
    w = bpy.data.worlds.new("sky")
    sc.world = w
    try:
        w.use_nodes = True
    except Exception:
        pass
    bg = w.node_tree.nodes.get("Background")
    sky = w.node_tree.nodes.new("ShaderNodeTexGradient") if False else None
    bg.inputs["Color"].default_value = (0.42, 0.55, 0.75, 1.0)
    bg.inputs["Strength"].default_value = 0.9
    sun_d = bpy.data.lights.new("sun", "SUN")
    sun_d.energy = 3.2
    sun_d.angle = math.radians(3.0)
    sun_d.color = (1.0, 0.95, 0.86)
    sun = bpy.data.objects.new("sun", sun_d)
    sun.rotation_euler = (math.radians(45), math.radians(0), math.radians(140))
    sc.collection.objects.link(sun)
    if ground:
        gm = bpy.data.materials.new("preview_ground")
        try:
            gm.use_nodes = True
        except Exception:
            pass
        b = next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (0.20, 0.19, 0.17, 1.0)
        b.inputs["Roughness"].default_value = 1.0
        me = bpy.data.meshes.new("preview_ground")
        s = ground_size / 2
        me.from_pydata([(-s, -s, ground_z), (s, -s, ground_z), (s, s, ground_z), (-s, s, ground_z)], [], [(0, 1, 2, 3)])
        me.materials.append(gm)
        g = bpy.data.objects.new("preview_ground", me)
        sc.collection.objects.link(g)

def model_bounds(objs):
    vs = []
    for o in objs:
        if o.type != "MESH":
            continue
        vs.extend([o.matrix_world @ v.co for v in o.data.vertices])
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return lo, hi

def three_quarter(lo, hi, lens=50.0, direction=(1.0, -0.85, 0.55)):
    c = (lo + hi) / 2
    r = (hi - lo).length / 2
    fov = 2 * math.atan(18.0 / lens)
    dist = r / math.sin(fov / 2) * 1.02
    d = Vector(direction).normalized()
    return c + d * dist, c

def render(path, cam_loc, target, lens=50.0, res=(900, 900), clip_end=500.0, lights=None, ortho=None):
    """`ortho`: an orthographic camera this many metres across (front, side and top views)."""
    sc = bpy.context.scene
    cd = bpy.data.cameras.new("cam")
    cd.lens = lens
    if ortho is not None:
        cd.type = "ORTHO"
        cd.ortho_scale = ortho
    cd.clip_start = 0.01
    cd.clip_end = clip_end
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    cam.location = cam_loc
    _look_at(cam, target)
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    temp = []
    for k, (pos, watts, color) in enumerate(lights or []):
        ld = bpy.data.lights.new(f"preview_light_{k}", "POINT")
        ld.energy = watts
        ld.color = color
        ld.shadow_soft_size = 0.1
        lo = bpy.data.objects.new(f"preview_light_{k}", ld)
        lo.location = pos
        sc.collection.objects.link(lo)
        temp.append(lo)
    bpy.ops.render.render(write_still=True)
    for lo in temp:
        bpy.data.objects.remove(lo)
    bpy.data.objects.remove(cam)

# ---- the modeller's views (PIPELINE.md, Asset folders): front, side and top, orthographic, and a
# 3/4 view beside the player's capsule (1.8 m tall, r 0.35: entities.rec's player), to judge scale.

CAPSULE_HEIGHT = 1.8
CAPSULE_RADIUS = 0.35

def add_capsule(at):
    """A grey preview capsule standing on `at` (not part of any model)."""
    r, h = CAPSULE_RADIUS, CAPSULE_HEIGHT
    prof = [(0.0, 0.0)] + [(r * math.sin(a * math.pi / 16), r - r * math.cos(a * math.pi / 16)) for a in range(1, 9)]
    prof += [(r * math.cos(a * math.pi / 16), h - r + r * math.sin(a * math.pi / 16)) for a in range(0, 8)] + [(0.0, h)]
    bm = lathe(prof, segs=24)
    xform(bm, at=at)
    me = bpy.data.meshes.new("preview_capsule")
    bm.to_mesh(me)
    bm.free()
    m = bpy.data.materials.new("preview_capsule")
    try:
        m.use_nodes = True
    except Exception:
        pass
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (0.55, 0.57, 0.62, 1.0)
    me.materials.append(m)
    o = bpy.data.objects.new("preview_capsule", me)
    bpy.context.scene.collection.objects.link(o)
    return o

def render_views(prefix, lo, hi):
    """prefix_front.png (from +X, the model's front), prefix_side.png (from -Y), prefix_top.png,
    prefix_capsule.png (3/4, the capsule 0.6 m off the model's -Y side)."""
    c = (lo + hi) / 2
    e = hi - lo
    d = max(e.length * 2.0, 10.0)
    clip = d * 3.0
    render(prefix + "_front.png", Vector((c.x + d, c.y, c.z)), c, ortho=max(e.y, e.z) * 1.15, clip_end=clip)
    render(prefix + "_side.png", Vector((c.x, c.y - d, c.z)), c, ortho=max(e.x, e.z) * 1.15, clip_end=clip)
    render(prefix + "_top.png", Vector((c.x, c.y, c.z + d)), c, ortho=max(e.x, e.y) * 1.15, clip_end=clip)
    cap = add_capsule((c.x, lo.y - 0.6 - CAPSULE_RADIUS, 0.0))
    blo = Vector((min(lo.x, c.x - CAPSULE_RADIUS), lo.y - 0.6 - 2 * CAPSULE_RADIUS, min(lo.z, 0.0)))
    bhi = Vector((max(hi.x, c.x + CAPSULE_RADIUS), hi.y, max(hi.z, CAPSULE_HEIGHT)))
    cam, tgt = three_quarter(blo, bhi)
    render(prefix + "_capsule.png", cam, tgt, clip_end=max(100.0, (bhi - blo).length * 6))
    bpy.data.objects.remove(cap)

def reset_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras, bpy.data.worlds):
        for d in list(coll):
            coll.remove(d)
    _mat_cache.clear()
