# Every GLB in content/models re-imported (the import is a round-trip check) and laid out at true
# relative scale: small props and the characters in front, rocks and trees behind, the cabin and
# the mine at the back. Renders out/assets/contact_sheet.png (and a close row of the small
# props, contact_sheet_props.png, at the same scale among themselves).
#   blender --background --factory-startup --python contact_sheet.py
import os
import sys
import math

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector
import lib

ROWS = [
    # (row, [names]) left to right; rows stack back (-X) by their own depth
    (0, ["coin", "apple", "lantern", "crate", "barrel", "pedestal", "sentinel", "campfire", "mara", "lamp_post"]),
    (1, ["rock_a", "rock_b", "rock_c", "pine_c", "pine_a", "pine_b"]),
    (2, ["cabin", "mine_kit"]),
]


def import_glb(name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(lib.MODELS_DIR, name + ".glb"))
    objs = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in objs if o.parent is None]
    # COLOR_0 times the base colour factor (white): every material reads the mesh's render colour
    # attribute (an empty layer name), whatever the importer wired.
    for o in objs:
        if o.type != "MESH" or not o.data.color_attributes:
            continue
        for slot in o.material_slots:
            m = slot.material
            if m is None or m.get("_wired"):
                continue
            nt = m.node_tree
            bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf is None:
                continue
            for l in list(bsdf.inputs["Base Color"].links):
                nt.links.remove(l)
            a = nt.nodes.new("ShaderNodeVertexColor")
            a.layer_name = ""
            nt.links.new(a.outputs["Color"], bsdf.inputs["Base Color"])
            m["_wired"] = True
    return objs, roots


def bounds(objs):
    return lib.model_bounds(objs)


def label(text, at, size):
    cu = bpy.data.curves.new("label_" + text, "FONT")
    cu.body = text
    cu.size = size
    cu.align_x = "CENTER"
    ob = bpy.data.objects.new("label_" + text, cu)
    ob.location = at
    ob.rotation_euler = (math.radians(60), 0, math.radians(90))
    mat = bpy.data.materials.new("label")
    mat.diffuse_color = (0.05, 0.05, 0.05, 1)
    try:
        mat.use_nodes = True
        b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (0.04, 0.04, 0.04, 1)
    except Exception:
        pass
    cu.materials.append(mat)
    bpy.context.scene.collection.objects.link(ob)


def main():
    lib.reset_scene()
    placed = {}
    front = 0.0                     # x of the current row's front edge
    for row_y, names in ROWS:
        # lay out along -Y (left to right as seen from +X), gap 1.2 m or 20 % of the width
        cursor = 0.0
        items = []
        for name in names:
            objs, roots = import_glb(name)
            lo, hi = bounds(objs)
            items.append((name, objs, roots, lo, hi))
        total = sum((hi.y - lo.y) for _, _, _, lo, hi in items) + 1.2 * (len(items) - 1)
        cursor = total / 2
        for name, objs, roots, lo, hi in items:
            w = hi.y - lo.y
            target_y = cursor - w / 2
            off = Vector((front - hi.x, target_y - (lo.y + hi.y) / 2, 0.0))
            for r in roots:
                r.location += off
            placed[name] = (lo + off, hi + off)
            label(name, (front + 0.7, target_y, 0.02), [0.3, 0.45, 0.9][row_y])
            cursor -= w + 1.2
        front -= max(hi.x - lo.x for _, _, _, lo, hi in items) + 4.0
    bpy.context.view_layer.update()
    lib.setup_preview_scene(ground=True, ground_z=-0.01, ground_size=400.0)
    allobjs = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("preview_")]
    lo, hi = lib.model_bounds(allobjs)
    c = (lo + hi) / 2
    # the whole set: orthographic, from the front-right and above
    sc = bpy.context.scene
    cd = bpy.data.cameras.new("sheet")
    cd.type = "ORTHO"
    cd.ortho_scale = max(hi.y - lo.y, (hi.x - lo.x) * 1.4) * 1.05
    cd.clip_end = 1000
    cam = bpy.data.objects.new("sheet", cd)
    sc.collection.objects.link(cam)
    d = Vector((1.0, -0.25, 0.75)).normalized()
    cam.location = c + d * 150
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = 3000, 1500
    sc.render.filepath = os.path.join(lib.PREVIEW_DIR, "contact_sheet.png")
    bpy.ops.render.render(write_still=True)
    # the front row alone (same true scale among themselves)
    plo, phi = Vector((1e9, 1e9, 1e9)), Vector((-1e9, -1e9, -1e9))
    for name in ROWS[0][1]:
        a, b = placed[name]
        plo = Vector((min(plo.x, a.x), min(plo.y, a.y), min(plo.z, a.z)))
        phi = Vector((max(phi.x, b.x), max(phi.y, b.y), max(phi.z, b.z)))
    pc = (plo + phi) / 2
    cd.ortho_scale = (phi.y - plo.y) * 1.08
    d = Vector((1.0, -0.15, 0.35)).normalized()
    cam.location = pc + d * 60
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.render.resolution_x, sc.render.resolution_y = 3000, 900
    sc.render.filepath = os.path.join(lib.PREVIEW_DIR, "contact_sheet_props.png")
    bpy.ops.render.render(write_still=True)
    print("CONTACT SHEET OK")


main()
