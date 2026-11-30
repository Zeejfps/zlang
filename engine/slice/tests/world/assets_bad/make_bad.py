# Known-bad assets for engine/slice/tests/world/assets.sh: one per rule family of asset_check
# (engine/slice/assets_src/PIPELINE.md, Checks). Each breaks one rule on purpose; records.rec beside
# this file gives their mesh, collision, material and asset records.
#
#   blender --background --factory-startup --python engine/slice/tests/world/assets_bad/make_bad.py
#
# Writes models/<name>.glb, rigs/bad_rig_names.glb and rigs/bad_clips_locomotion.glb (the
# reference rig's clip set with a joint, or the walk clip, renamed) and rigs/bad_rig_weights.glb (its skinned figure with weights not summing to
# 1): run engine/slice/assets_src/rig_reference/rig_reference.py first. Deterministic: no random
# numbers; rebuilding gives byte-identical files.
import sys
import os
import json
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(ENGINE, "slice", "assets_src"))
import bpy
import lib

# Two materials no shared-set model uses: `marble` has no material record (the unresolved
# material); `plaster` has one whose detail set the texture cache lacks.
lib.MATERIALS["marble"] = dict(rough=0.5, metal=0.0)
lib.MATERIALS["plaster"] = dict(rough=0.9, metal=0.0)


def box_on_ground(L, m, size, mat="wood", at=(0.0, 0.0)):
    bm = L.box(size, bevel=0.0)
    L.xform(bm, at=(at[0], at[1], size[2] / 2))
    m.add(m.root, bm, mat, L.flat("wood"))


def bad_budget(L):
    """A 0.8 m ball of 6000 triangles: over the prop budget (4000)."""
    m = L.Model("bad_budget")
    bm = L.uvsphere(radius=0.4, segs=64, rings=48)
    L.xform(bm, at=(0, 0, 0.4))
    m.add(m.root, bm, "rock", L.flat("rock"))   # flat: smooth shading exports in a varying order (friction)
    return m


def bad_scale(L):
    """A crate exported ten times too big: 8 m where its asset record says 0.8 m."""
    m = L.Model("bad_scale")
    box_on_ground(L, m, (8.0, 8.0, 8.0))
    return m


def bad_floating(L):
    """A block with a smaller block hovering 0.35 m above it."""
    m = L.Model("bad_floating")
    box_on_ground(L, m, (1.0, 1.0, 1.0))
    bm = L.box((0.3, 0.3, 0.3))
    L.xform(bm, at=(0.0, 0.0, 1.5))
    m.add(m.root, bm, "wood", L.flat("wood"))
    return m


def bad_material(L):
    """A block of `marble`, a material with no record."""
    m = L.Model("bad_material")
    box_on_ground(L, m, (0.5, 0.5, 0.5), mat="marble")
    return m


def bad_texture(L):
    """A block of `plaster`, whose record names a detail set the texture cache lacks."""
    m = L.Model("bad_texture")
    box_on_ground(L, m, (0.5, 0.5, 0.5), mat="plaster")
    return m


def bad_collision(L):
    """A solid block whose mesh no collision record names."""
    m = L.Model("bad_collision")
    box_on_ground(L, m, (0.5, 0.5, 0.5))
    return m


def bad_open(L):
    """A box on the ground with its top face missing: a hole's border at 0.6 m."""
    m = L.Model("bad_open")
    bm = L.box((0.6, 0.6, 0.6))
    L.xform(bm, at=(0, 0, 0.3))
    top = [f for f in bm.faces if f.normal.z > 0.9]
    import bmesh
    bmesh.ops.delete(bm, geom=top, context="FACES_ONLY")
    m.add(m.root, bm, "wood", L.flat("wood"))
    return m


MODELS = [bad_budget, bad_scale, bad_floating, bad_material, bad_texture, bad_collision, bad_open]

# ---- raw GLBs: the geometry rules Blender's tools won't break on request (a triangle with two
# corners at one vertex, a fin on an edge). Written directly: engine axes (Z up) turned to glTF's
# (Y up), one mesh, one `wood` material, POSITION and indices only.


def box_points(lo, hi):
    x0, y0, z0 = lo
    x1, y1, z1 = hi
    return [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]


BOX_TRIS = [(0, 2, 1), (0, 3, 2), (4, 5, 6), (4, 6, 7), (0, 1, 5), (0, 5, 4), (1, 2, 6), (1, 6, 5), (2, 3, 7), (2, 7, 6), (3, 0, 4), (3, 4, 7)]


def boxes(*spans):
    pts, tris = [], []
    for lo, hi in spans:
        base = len(pts)
        pts += box_points(lo, hi)
        tris += [(a + base, b + base, c + base) for a, b, c in BOX_TRIS]
    return pts, tris


def write_glb(path, pts, tris, name):
    gl = [(x, z, -y) for x, y, z in pts]                    # engine (x, y, z) -> glTF (x, z, -y)
    pos = b"".join(struct.pack("<3f", *p) for p in gl)
    idx = b"".join(struct.pack("<3I", *t) for t in tris)
    lo = [min(p[k] for p in gl) for k in range(3)]
    hi = [max(p[k] for p in gl) for k in range(3)]
    j = {
        "asset": {"version": "2.0", "generator": "make_bad.py"},
        "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"name": name, "mesh": 0}],
        "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0}, "indices": 1, "material": 0}]}],
        "materials": [{"name": "wood", "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 0.8}}],
        "buffers": [{"byteLength": len(pos) + len(idx)}],
        "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": len(pos)},
                        {"buffer": 0, "byteOffset": len(pos), "byteLength": len(idx)}],
        "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(gl), "type": "VEC3", "min": lo, "max": hi},
                      {"bufferView": 1, "componentType": 5125, "count": len(tris) * 3, "type": "SCALAR"}],
    }
    text = json.dumps(j, separators=(",", ":"), sort_keys=True).encode("utf-8")
    text += b" " * ((4 - len(text) % 4) % 4)
    binary = pos + idx
    binary += b"\x00" * ((4 - len(binary) % 4) % 4)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(text) + 8 + len(binary))
    out += struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(binary), 0x004E4942) + binary
    with open(path, "wb") as f:
        f.write(out)


def raw_degenerate():
    """A closed 0.5 m block and one more triangle with two corners at one vertex."""
    pts, tris = boxes(((-0.25, -0.25, 0.0), (0.25, 0.25, 0.5)))
    return pts, tris + [(4, 4, 5)]


def raw_non_manifold():
    """A closed block with a fin on its top front edge: two triangles back to back, so that
    edge is in four triangles and the fin itself is closed."""
    pts, tris = boxes(((-0.25, -0.25, 0.0), (0.25, 0.25, 0.5)))
    pts.append((0.0, 0.0, 0.8))
    tip = len(pts) - 1
    return pts, tris + [(4, 5, tip), (5, 4, tip)]


def raw_ground():
    """A block sunk 0.3 m below z = 0 (a prop may sink 5 cm)."""
    return boxes(((-0.25, -0.25, -0.3), (0.25, 0.25, 0.2)))


def raw_origin():
    """A block on the ground 1 m east of its origin."""
    return boxes(((0.75, -0.25, 0.0), (1.25, 0.25, 0.5)))


def raw_sliver():
    """A 2 m rod 1 cm thick: its long faces are slivers (2 m over 1 cm)."""
    return boxes(((-1.0, -0.005, 0.0), (1.0, 0.005, 0.01)))


def raw_lod():
    """6 x 6 small separate blocks standing on the ground (432 triangles): the simplifier can't
    merge separate closed parts, so LOD1 keeps all of them."""
    spans = []
    for i in range(6):
        for k in range(6):
            x, y = -0.3 + i * 0.1, -0.3 + k * 0.1
            spans.append(((x, y, 0.0), (x + 0.04, y + 0.04, 0.04)))
    return boxes(*spans)


def raw_collision_fit():
    """A 0.5 m block whose collision record is a 2 m box: an invisible wall."""
    return boxes(((-0.25, -0.25, 0.0), (0.25, 0.25, 0.5)))


RAW = {"bad_degenerate": raw_degenerate, "bad_non_manifold": raw_non_manifold, "bad_ground": raw_ground,
       "bad_origin": raw_origin, "bad_sliver": raw_sliver, "bad_lod": raw_lod, "bad_fit": raw_collision_fit}


def rewrite_glb(src, dst, edit):
    with open(src, "rb") as f:
        data = f.read()
    jlen = struct.unpack_from("<I", data, 12)[0]
    j = json.loads(data[20:20 + jlen].decode("utf-8"))
    edit(j)
    text = json.dumps(j, separators=(",", ":")).encode("utf-8")
    text += b" " * ((4 - len(text) % 4) % 4)
    rest = data[20 + jlen:]
    out = struct.pack("<III", 0x46546C67, 2, 20 + len(text) + len(rest)) + struct.pack("<II", len(text), 0x4E4F534A) + text + rest
    with open(dst, "wb") as f:
        f.write(out)


def rename_joint(j):
    """The left thigh renamed: the skeleton's names are the contract."""
    for n in j["nodes"]:
        if n.get("name") == "thigh_l":
            n["name"] = "leg_l"


def rename_clip(j):
    """`walk` renamed: a locomotion set without its walk, and a name no clip may have."""
    for a in j.get("animations", []):
        if a.get("name") == "walk":
            a["name"] = "stroll"


def halve_weights(path):
    """rig_reference.glb with every tenth vertex's weights halved: they sum to 0.5."""
    with open(path, "rb") as f:
        data = bytearray(f.read())
    jlen = struct.unpack_from("<I", data, 12)[0]
    j = json.loads(data[20:20 + jlen].decode("utf-8"))
    bin_at = 20 + jlen + 8
    for mesh in j["meshes"]:
        for prim in mesh["primitives"]:
            a = j["accessors"][prim["attributes"]["WEIGHTS_0"]]
            assert a["componentType"] == 5126 and a["type"] == "VEC4"
            bv = j["bufferViews"][a["bufferView"]]
            stride = bv.get("byteStride", 16)
            base = bin_at + bv.get("byteOffset", 0) + a.get("byteOffset", 0)
            for v in range(0, a["count"], 10):
                for k in range(4):
                    at = base + v * stride + k * 4
                    w = struct.unpack_from("<f", data, at)[0]
                    struct.pack_into("<f", data, at, w * 0.5)
    return bytes(data)


def main():
    out = os.path.join(HERE, "models")
    os.makedirs(out, exist_ok=True)
    for fn in MODELS:
        lib.reset_scene()
        model = fn(lib)
        lib.finalize(model)
        info = lib.export(model, os.path.join(out, model.name + ".glb"))
        print(f"BAD {model.name}: {info['tris']} triangles, materials {info['materials']}")
    for name, fn in RAW.items():
        pts, tris = fn()
        write_glb(os.path.join(out, name + ".glb"), pts, tris, name)
        print(f"BAD {name}: {len(tris)} triangles (raw)")
    # A block whose root node is named for another file.
    pts, tris = boxes(((-0.25, -0.25, 0.0), (0.25, 0.25, 0.5)))
    write_glb(os.path.join(out, "bad_root.glb"), pts, tris, "crate")
    print("BAD bad_root: root node `crate` (raw)")
    rigs = os.path.join(HERE, "rigs")
    os.makedirs(rigs, exist_ok=True)
    src = os.path.join(ENGINE, "slice", "content", "rigs", "humanoid_locomotion.glb")
    rewrite_glb(src, os.path.join(rigs, "bad_rig_names.glb"), rename_joint)
    print("BAD bad_rig_names: thigh_l renamed leg_l")
    rewrite_glb(src, os.path.join(rigs, "bad_clips_locomotion.glb"), rename_clip)
    print("BAD bad_clips_locomotion: walk renamed stroll")
    with open(os.path.join(rigs, "bad_rig_weights.glb"), "wb") as f:
        f.write(halve_weights(os.path.join(ENGINE, "slice", "content", "rigs", "rig_reference.glb")))
    print("BAD bad_rig_weights: every tenth vertex's weights halved")


main()
