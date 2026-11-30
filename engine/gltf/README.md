# gltf: the model loader

One GLB 2.0 file in, a `gltf::Model` of plain data out, in engine axes. No knowledge of the renderer: mapping a Model onto the render seam is a separate step. Imports `engine/base` (`math`, `png`, `ktx2`) and std alone. `json` (a strict JSON reader) lives here too: std has none.

## The subset
- **Container:** GLB 2.0, one JSON chunk and at most one BIN chunk. Anything after BIN is an error.
- **Scene:** the default scene (`scene`, else scene 0). Every node in it becomes a **part**, parents first, depth first in the file's child order. Nodes in other scenes are ignored.
- **Transforms:** TRS or `matrix` (not both). Part transforms are world (model space).
- **Meshes:** triangle lists (mode 4) only. Attributes: POSITION (required), NORMAL, TANGENT, TEXCOORD_0, COLOR_0. Indices u8/u16/u32 or none.
- **Component types:** core glTF's; with `KHR_mesh_quantization` in `extensionsRequired`, also its integer positions, normals, tangents and UVs (normalized or not).
- **No normals:** flat normals are generated (glTF's rule). The primitive is unwelded in index order and `flat_normals` is set; tangents are dropped (glTF's rule too).
- **Materials:** name, base colour factor and texture, metallic, roughness and their texture, normal texture (+scale), occlusion texture (+strength), emissive factor and texture, `KHR_materials_emissive_strength`, alpha mode (OPAQUE, MASK + cutoff, BLEND), double-sided. Every texture on TEXCOORD_0.
- **Textures:** an image by relative `uri` ending `.png` or `.ktx2` (any case), percent-decoded. `KHR_texture_basisu`'s `source` wins over `source` when present. Sampler: filters and wraps; an unset filter is linear with linear mips.
- **Lights:** `KHR_lights_punctual` (directional, point, spot) on parts. Cameras are ignored (the node stays a part).
- **Extras:** a node's `extras` is kept as raw JSON text on its part (sockets, part names: PLAN "Game data in a model"), and an animation's on its Animation (clip data: RIG.md). Other objects' extras are ignored.
- **Skins** (RIG.md's rig files): `skins` with `joints` (nodes of the default scene) and `inverseBindMatrices` (MAT4 floats; identity when absent), in engine axes (C·M·C⁻¹). A node's `skin` is kept on its part; its mesh's primitives must all carry JOINTS_0 and WEIGHTS_0, and a skinned primitive must sit on a node with a skin.
- **Skinned attributes:** JOINTS_0 (VEC4 of unsigned bytes or shorts, each below the skin's joint count) and WEIGHTS_0 (VEC4 of floats or normalized unsigned bytes or shorts; each vertex's sum 1 within 0.01), unwelded with the rest when flat normals are generated.
- **Animations:** channels on translation, rotation and scale of nodes in the default scene; LINEAR or STEP samplers; key times SCALAR floats, non-negative, increasing; rotations float or normalized integers. Values in engine axes (translation like a vector, rotation's axis likewise, scale's y and z swapped). Two channels on one target are an error.
- **Parts' local transforms:** every part keeps its transform relative to its parent as TRS in engine axes (`Part.local`; a `matrix` node's decomposed): a joint's rest pose, what a channel replaces.

Excluded, each an error naming what and where:
- Morph targets and their weights (on a mesh, a node or an animation channel): `no_animation_runtime` ("morph targets have no runtime").
- CUBICSPLINE samplers, JOINTS_1/WEIGHTS_1 and up (RIG.md: 4 influences), a channel without a target node, joints or channels on nodes outside the default scene: `outside_subset`.
- `EXT_meshopt_compression`, `KHR_meshopt_compression`, `MSFT_lod`: `release_only` ("release-only extension; the derived-data step that writes them does not exist").
- Draco: `draco`. Sparse accessors: `sparse_accessor`. Accessors without a bufferView (all zeros; glTF uses them under sparse data): `outside_subset`.
- Embedded images (bufferView or `data:` URI): `embedded_image`. PLAN: textures are separate files, never embedded.
- Other images (.jpg, .webp), absolute URIs, TEXCOORD_1+, COLOR_1+, other attributes, non-triangle modes, texture transforms: `outside_subset`.
- Any other extension, in `extensionsUsed`/`extensionsRequired` or on an object: `unsupported_extension`.
- Buffers other than the BIN chunk: `external_buffer`.

## API
```
gltf::load_model(S){ &fs, realloc, &heap, path } -> !Model
gltf::parse_model(S){ realloc, &heap, bytes } -> !Model          // bytes: a whole GLB
gltf::free_model(S){ realloc, &heap, model }                       // frees every slice
gltf::load_image(S){ &fs, realloc, &heap, model_path, texture } -> !Image   // png::Decoded or KTX2 bytes + ktx2::Texture
gltf::free_image(S){ realloc, &heap, image }
```
- `Model{ parts, meshes, materials, textures, lights, skins, animations }`, every slice owned by the Model.
- `Part{ name, parent: ?u32, transform: Mat4, mirrored, mesh: ?u32, light: ?u32, extras, local: Trs, skin: ?u32 }`. `mirrored`: negative determinant, flip the front face.
- `Mesh{ name, primitives }`; `Primitive{ positions, normals, flat_normals, uvs, colors (linear RGBA, A=1 for RGB), tangents (xyz + sign), indices: []u32, material: ?u32, bounds, joints: [][4]u16, weights: []Vec4 }`. Empty slices for what the file lacks.
- `Skin{ name, joints: []u32 (parts), inverse_bind: []Mat4 }`; `Animation{ name, channels, duration, extras }`; `Channel{ part, path: translation|rotation|scale, interpolation: linear|step, times: []f32, values: []Vec4 }` (rotation as x, y, z, w).
- The skins and animations become engine/anim's skeleton, clips and mesh bindings by name (engine/anim/README.md, Loading).
- `Material{ ..., *_texture: ?TextureRef{ texture, scale } }`; `Texture{ uri, kind: png|ktx2, sampler }`; `Light{ kind, color, intensity, range, inner_cone, outer_cone }`.
- A failed load frees what it built (tested with `heap::count_live`).

## Axes
- glTF is +Y up, +Z the asset's front, right-handed. The engine is +Z up, right-handed.
- Mapping: glTF (x, y, z) → engine (x, −z, y), a +90° turn about X. Transforms: C·M·C⁻¹.
- Blender's exporter applies the inverse turn, so **engine coordinates are Blender's**: the trial checks every part's matrix and vertex against Blender's own `matrix_world` to 1e-4.
- A turn keeps handedness: counter-clockwise triangles stay counter-clockwise seen from the front (the trial checks every triangle against its normals).
- An asset's front (Blender −Y, glTF +Z) faces engine −Y. A light shines along its part's local +Y (glTF's −Z).
- UVs are as glTF has them: (0, 0) is the image's top-left.

## Exporting from Blender (5.2)
`bpy.ops.export_scene.gltf` with:
```
export_format="GLB", export_keep_originals=True, export_image_format="AUTO",
export_texcoords=True, export_normals=True, export_tangents=True, export_materials="EXPORT",
export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_attributes=False,
export_extras=True, export_yup=True, export_apply=False, export_cameras=False, export_lights=False,
export_animations=False, export_skins=False, export_morph=False,
export_draco_mesh_compression_enable=False, export_meshopt_compression_enable=False,
export_use_gltfpack=False, export_gpu_instances=False
```
- Plus the `UriOnlyImages` exporter hook in `engine/trials/gltf_demo/make_sample.py`. Blender's GLB exporter always embeds images; `export_keep_originals` adds the original file's relative `uri` beside the embedded copy. The hook drops the copy, leaving the reference. Without it the load fails with `embedded_image`.
- Image files must be saved on disk, relative to the GLB (the uri is the relative path).
- `export_tangents` needs triangles or quads: triangulate n-gons first.
- `export_vertex_color="ACTIVE"`: the default (`MATERIAL`) exports colours only when a material reads them.
- Blender writes `doubleSided: true` unless a material has Backface Culling on.

## Measured
- The sample (4 parts, 3 meshes, 120 vertices, 10 KB): 101 µs per load (file read, parse, convert, free; mean of 100, `ctxc run` default build, RTX 4090 machine).

## KTX2 (`engine/base/ktx2.ctx`)
- `ktx2::parse{ bytes } -> !Texture`: header, level index (largest first), DFD checks. 2D only; cubemaps, arrays, 3D, Basis (BasisLZ, UASTC) are errors.
- `ktx2::unpack(S){ &zstd, ... }`: a Zstd file's levels decompressed. `ktx2::write(S)` and `ktx2::write_zstd(S){ &zstd, ..., level }` write files `ktx validate --warnings-as-errors` accepts (all 24 the trial writes).
- Zstd is msys2's static `libzstd.a`, linked by `#c_link{ lib = "zstd", archive = true }` on `ktx2::Zstd`; only programs that call `unpack` or `write_zstd` link it. No `build::link` line.

## Trial
- `kotor/tools/ctxc test engine/trials/gltf_demo`: hand-made JSON, GLB and KTX2 bytes.
- `engine/trials/gltf_demo/hash`: hashes every field a Model had before skins; `tests/world/anim.sh` builds it against today's loader and against 7d2aa194's (the loader before skins) and finds every content model and the sample equal.
- `"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python engine/trials/gltf_demo/make_sample.py -- engine/trials/gltf_demo/out`, then `kotor/tools/ctxc run engine/trials/gltf_demo -- engine/trials/gltf_demo/out/sample.glb`.
