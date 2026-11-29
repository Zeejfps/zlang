# Friction: Blender assets (engine/slice/assets_src, content/models)

## Blender's glTF exporter drops vertex colours fed by a Color Attribute node
- **Area:** Blender
- **What happened:** with `export_vertex_color="MATERIAL"` (the default) and the material's Base Color linked straight from a Color Attribute node naming the mesh's colour attribute, Blender 5.2 warned "The active Vertex Color will not be exported, as it is not used in the node tree of the material" and wrote no COLOR_0. Found by lib.inspect_glb's subset check, not by Blender failing.
- **Fix or workaround:** `export_vertex_color="ACTIVE"`, with the colour attribute set active and render-active on every mesh (lib.finalize).
- **Suggested real fix:** none on our side; the build's subset check (every primitive has COLOR_0) keeps it from regressing.
- **Also:** the exporter doesn't follow that link for the factor either: it wrote the Principled socket's unlinked default (0.8 grey) as baseColorFactor, darkening every albedo by 20 %. lib.material sets the socket's default to white before linking.

## Blender's exporter fills COLOR_0 with white on every material after the first
- **Area:** Blender, glTF
- **What happened:** a mesh with several materials sharing one colour attribute (a crate's `wood` and `wood_dark`) exported real colours on the first primitive and 1.0 on the rest. In `io_scene_gltf2/blender/exp/primitive_extract.py` (`manage_material_info`) the first material records the glTF name (`COLOR_0`), the later ones the colour's key (`"Col"`); the colour pass compares against the name and whitens the rest. The subset check (COLOR_0 present) passed; the contact sheet showed white pine needles and iron. The first previews looked right because they render Blender's own scene, not the GLB.
- **Fix or workaround:** `lib._patch_exporter_vertex_colors` wraps `PrimitiveCreator.__manage_color_attributes` at run time and maps the keys back to names before it reads them (a post-fix on `manage_material_info` was too late: it calls the colour pass itself). `lib.inspect_glb` now fails any primitive whose COLOR_0 is all white.
- **Suggested real fix:** report upstream (store `'COLOR_' + n` in the `else` branches at lines 571 and 642). Previews should render the re-imported GLB, not the build scene: the contact sheet does, and that is what found it.

## Preview renders: AgX turns emissive orange into pink, and Eevee raytracing hides nothing
- **Area:** Blender
- **What happened:** with AgX the flame (sRGB 1.0, 0.55, 0.15 at strength 4) rendered pale pink; the campfire's flame layers merged into one white cone. A white spot in the apple's dimple looked like a render artefact but was the lathe's pole fans wound inward.
- **Fix or workaround:** previews use the Standard view transform; flame emission is redder (1.0, 0.42, 0.08) so the clipped result is orange. Fixed the fan winding in `lib.lathe`.
- **Suggested real fix:** none; the game tone-maps its own way. The preview is for shape and albedo.

## Codex trial: Warden Mara
- **Area:** Codex
- **What happened:** one `codex exec --sandbox workspace-write` run, 520 s (about 8.7 min), 67.5k tokens, no retry. Given lib.py, build.py and a style and spec brief, it wrote `mara_codex.py` (lofted elliptical sections for coat, face and hat; ribbons for straps; eye whites, irises, catchlights, lids, brows, lips), built and rendered it, looked at its four previews and iterated on its own: 9 784 triangles, BUILD OK. Nothing in the spec was missed; head node, satchel side, materials and budget all right. It added an `assert` on the triangle budget itself. One wrinkle: relative `--out` paths failed in Blender, so it used absolute ones (build.py now makes `--out` absolute).
- **Fix or workaround:** none needed. I built my own Mara in parallel (same lib, about 25 min): 8 286 triangles, weaker (a long bare neck, holes in the hair shell with the smile showing through the back of the head, a lost bun, flat soles poking out). Kept Codex's as `assets_src/mara.py`; mine discarded.
- **Suggested real fix:** for character work, hand Codex the lib plus a written spec and let it iterate on renders; review its previews rather than its code.

## Mine kit: rock relief versus "walls to the centimetre"
- **Area:** assets, plan
- **What happened:** a single-ray probe can't judge a rock wall with relief, and with no relief the corridor rendered as flat grey boxes.
- **Fix or workaround:** `Model.probe_area`: a grid of rays per wall. Mean plane within 2 cm of the record, no point more than 5 cm into the open space. Relief is zero-mean noise biased into the rock (about -4.5 to +2 cm measured), fading to zero at every edge so surfaces meet without cracks. The rest of the rock look comes from vertex colour (strata, mottling, seams).
- **Suggested real fix:** say in PLAN (Collision) what "matches" means for an irregular surface: mean plane and maximum protrusion, as here.

## The loader's demo checks only its own sample
- **Area:** glTF
- **What happened:** `ctxc run engine/trials/gltf_demo -- X.glb` loads X (and 100 more times), prints the parts, meshes and materials, then exits with `no_expected_values` because X has no `X.expected.json` (make_sample.py writes one for its sample only). The winding check after it never runs for other files.
- **Fix or workaround:** treated "summary printed, then only no_expected_values" as a successful load.
- **Suggested real fix:** a `--load-only` mode in the demo, or skip the Blender comparison when the expected file is absent, so the winding check runs on any GLB.

## mara.glb is geometry-identical between builds, not byte-identical
- **Area:** Blender, glTF
- **What happened:** two `build_assets.sh` runs gave byte-identical GLBs for 17 models; mara.glb differed in its index buffers only. JSON and every vertex buffer are equal, and the triangle sets (position, normal, colour per corner) are equal over three builds, so only the triangle order within some primitives changes. It isn't the triangulation (fixed quad splits and ear-clipped n-gons changed nothing) or NaN tangents (none in any GLB).
- **Fix or workaround:** accepted and stated in the README: geometry-identical for mara, byte-identical for the rest.
- **Suggested real fix:** find the order-dependent step in the exporter's primitive build for Mara's mesh (many small parts per material; a candidate is the unique-vertex pass). Or sort each primitive's triangles after export in lib.export.
