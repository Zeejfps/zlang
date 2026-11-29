# Builds the gltf_demo sample in Blender and exports it as GLB, with its textures as separate
# files beside it, plus the values the trial checks the loader against.
#
#   "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup \
#       --python engine/trials/gltf_demo/make_sample.py -- engine/trials/gltf_demo/out
#
# Writes OUTDIR/sample.glb, OUTDIR/textures/stone.png and OUTDIR/sample.expected.json.
#
# The scene: "Base" (a slab, rotated about Z, with vertex colours) parents "Arm" (a box rotated
# about two axes and scaled unevenly) and "Knob" (a cylinder turned on its side, scaled), and
# "Arm" parents the empty "socket_hand" with custom properties. Two materials: "Painted"
# (vertex colours into base colour) and "Stone" (an image texture). Blender is Z up like the
# engine, so the expected values are Blender's own world coordinates, unconverted.
import json
import math
import os
import sys
import types

import bmesh
import bpy
from mathutils import Matrix

out_dir = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
os.makedirs(os.path.join(out_dir, "textures"), exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)

# ---- the texture: an 8x8 PNG on disk, so the exporter can keep it as a file.
png_path = os.path.join(out_dir, "textures", "stone.png")
img = bpy.data.images.new("stone_gen", 8, 8, alpha=False)
pixels = []
for y in range(8):
    for x in range(8):
        v = 0.3 + 0.5 * ((x + y) % 2)
        pixels += [v, v * 0.9, v * 0.8, 1.0]
img.pixels = pixels
img.filepath_raw = png_path
img.file_format = "PNG"
img.save()
bpy.data.images.remove(img)
stone_image = bpy.data.images.load(png_path)

# ---- materials
painted = bpy.data.materials.new("Painted")
painted.use_nodes = True
bsdf = painted.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Metallic"].default_value = 0.0
bsdf.inputs["Roughness"].default_value = 0.6
attr = painted.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Col"
painted.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])

stone = bpy.data.materials.new("Stone")
stone.use_nodes = True
bsdf = stone.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Metallic"].default_value = 0.25
bsdf.inputs["Roughness"].default_value = 0.75
tex = stone.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = stone_image
stone.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

# ---- objects
def box(name, size, material):
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.name = name + "Mesh"
    obj.data.transform(Matrix.Diagonal((size[0], size[1], size[2], 1.0)))
    obj.data.materials.append(material)
    return obj

base = box("Base", (2.0, 1.5, 0.25), painted)
base.location = (1.0, 2.0, 0.5)
base.rotation_euler = (0.0, 0.0, math.radians(30.0))

# Vertex colours on every corner: red by x, green by y, blue by z (byte colours, as painted).
col = base.data.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
for loop in base.data.loops:
    co = base.data.vertices[loop.vertex_index].co
    col.data[loop.index].color = (1.0 if co.x > 0 else 0.0, 1.0 if co.y > 0 else 0.0, 1.0 if co.z > 0 else 0.0, 1.0)
base.data.color_attributes.active_color = col

arm = box("Arm", (1.0, 1.0, 1.0), stone)
arm.parent = base
arm.location = (0.8, 0.0, 0.6)
arm.rotation_euler = (0.0, math.radians(20.0), math.radians(45.0))
arm.scale = (0.5, 0.25, 1.0)

bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.5, depth=1.0)
knob = bpy.context.active_object
knob.name = "Knob"
knob.data.name = "KnobMesh"
knob.data.materials.append(painted)
knob.parent = base
knob.location = (-0.6, 0.3, 0.5)
knob.rotation_euler = (math.radians(90.0), 0.0, 0.0)
knob.scale = (0.3, 0.3, 0.3)
# The caps are 12-gons: triangulate so the exporter can compute tangents.
bm = bmesh.new()
bm.from_mesh(knob.data)
bmesh.ops.triangulate(bm, faces=bm.faces[:])
bm.to_mesh(knob.data)
bm.free()

socket = bpy.data.objects.new("socket_hand", None)
bpy.context.scene.collection.objects.link(socket)
socket.parent = arm
socket.location = (0.0, 0.0, 0.5)
socket["socket"] = "hand"
socket["slot_size"] = 2

bpy.context.view_layer.update()

# ---- export
# Blender's GLB exporter embeds every image. With export_keep_originals it also writes the
# original file's relative path as `uri`, so the image has both, which glTF forbids. This
# exporter hook drops the embedded copy where a `uri` exists, so the image is a reference alone
# (PLAN.md: textures are separate files, never embedded). The exporter calls hooks of enabled
# add-ons; registering this module as one is what enabling an add-on does.
class UriOnlyImages:
    def gather_image_hook(self, gltf2_image, blender_image, blender_shader_sockets, export_settings):
        if gltf2_image.uri is not None:
            gltf2_image.buffer_view = None
            gltf2_image.mime_type = None


hooks = types.ModuleType("engine_gltf_uri_only_images")
hooks.glTF2ExportUserExtension = UriOnlyImages
sys.modules[hooks.__name__] = hooks
if hooks.__name__ not in bpy.context.preferences.addons:
    bpy.context.preferences.addons.new().module = hooks.__name__

glb_path = os.path.join(out_dir, "sample.glb")
bpy.ops.export_scene.gltf(
    filepath=glb_path,
    export_format="GLB",
    export_keep_originals=True,
    export_image_format="AUTO",
    export_texcoords=True,
    export_normals=True,
    export_tangents=True,
    export_materials="EXPORT",
    export_vertex_color="ACTIVE",
    export_all_vertex_colors=False,
    export_attributes=False,
    export_extras=True,
    export_yup=True,
    export_apply=False,
    export_cameras=False,
    export_lights=False,
    export_animations=False,
    export_skins=False,
    export_morph=False,
    export_draco_mesh_compression_enable=False,
    export_meshopt_compression_enable=False,
    export_use_gltfpack=False,
    export_gpu_instances=False,
)

# ---- what the loader must reproduce, in Blender's (= the engine's) axes
def column_major(m):
    return [m[row][col] for col in range(4) for row in range(4)]

objects = []
for obj in (base, arm, knob, socket):
    entry = {
        "name": obj.name,
        "parent": obj.parent.name if obj.parent else "",
        "world": column_major(obj.matrix_world),
    }
    if obj.type == "MESH":
        world = [obj.matrix_world @ v.co for v in obj.data.vertices]
        entry["vertex0"] = list(world[0])
        entry["min"] = [min(p[i] for p in world) for i in range(3)]
        entry["max"] = [max(p[i] for p in world) for i in range(3)]
        entry["material"] = obj.data.materials[0].name
    objects.append(entry)

expected = {
    "objects": objects,
    "materials": [
        {"name": "Painted", "metallic": 0.0, "roughness": 0.6},
        {"name": "Stone", "metallic": 0.25, "roughness": 0.75},
    ],
    "texture": {"uri": "textures/stone.png", "width": 8, "height": 8},
    "socket": {"name": "socket_hand", "extras": {"socket": "hand", "slot_size": 2}},
}
with open(os.path.join(out_dir, "sample.expected.json"), "w") as f:
    json.dump(expected, f, indent=1)
print("wrote", glb_path)
