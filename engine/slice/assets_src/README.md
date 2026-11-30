# The Lost Lantern: model sources

Blender 5.2 scripts that generate every model as GLB into `content/models/`. Collision stays in the records (`content/defs/collision.rec`, `content/terrain/scatter_defs.rec`); these meshes only have to fit it.
The standard every model meets, and its checks: [PIPELINE.md](PIPELINE.md); rigs: [RIG.md](RIG.md).

## Rebuild
- `engine/slice/assets_src/build_assets.sh` (Git Bash): all models, previews, contact sheet. `--no-render`, `-j JOBS`, or model names to build some. `BLENDER=` overrides the path.
- One model: `blender --background --factory-startup --python build.py -- <module> <model> [--no-render] [--out DIR]`.
- Output: `content/models/<model>.glb`; previews `out/assets/<model>.png` (3/4 view) and `<model>_<view>.png`; `out/assets/contact_sheet.png` (true relative scale) and `contact_sheet_props.png` (the front row); logs and `build_summary.txt` (every check line) in `out/assets/`.
- A build fails on any failed fit check, or on a GLB outside the loader's subset (`lib.inspect_glb`: images, skins, animations, morph targets, attributes beyond POSITION/NORMAL/TANGENT/TEXCOORD_0/COLOR_0, a missing or all-white COLOR_0, a material outside the shared set, a non-white base colour, wrong alpha mode or double-sidedness).
- Deterministic (fixed seeds; jitter is hashed from positions). Two runs give byte-identical GLBs for 17 models. `mara.glb` is geometry-identical only: the same triangles, with their order in some index buffers changing (friction file).
- Exporter options: `engine/gltf/README.md`'s, word for word (`lib.EXPORT_OPTIONS`), plus a run-time patch for a Blender 5.2 exporter bug that whitens COLOR_0 on every material after a mesh's first (`lib._patch_exporter_vertex_colors`).
- The modeller's check: `build_assets.sh --check engine/slice/assets_src/<asset>` (an asset folder) or `--check MODULE:MODEL`: builds into `out/assets/check/<asset>/`, the Blender-side checks, previews with front, side, top and capsule views (`build.py --views`, `lib.render_views`), then `engine/trials/asset_check` on the GLBs (PIPELINE.md, Asset folders). `build.py` also takes `all` for every model of a module, `--module-dir DIR` and `--previews DIR`.
- The reference rig: `blender --background --factory-startup --python rig_reference/rig_reference.py` writes `content/rigs/humanoid.glb`, `humanoid_locomotion.glb`, `rig_reference.glb` (RIG.md).
- All 18 load in `kotor/tools/ctxc run engine/trials/gltf_demo -- <glb>`: parts, meshes, materials and COLOR_0 on every primitive. The demo then stops with `no_expected_values`, since it compares only its own sample.

## Files
- `lib.py`: palette, materials, painters, primitives (box, plank, lathe, tube, faceted rock, flame, prism, grid), `Model`/nodes, fit checks, export and inspection, previews.
- `build.py`: one model (or `all` of a module) per Blender run. `contact_sheet.py`: re-imports every GLB (a round trip) and lays them out.
- Models: `props.py` (crate, barrel, coin, apple, pedestal), `lantern.py`, `campfire.py`, `lamp_post.py` (reuses `lantern.cage`), `cabin.py`, `mara.py`, `sentinel.py`, `mine_kit.py`, `trees.py` (pine_a/b/c), `rocks.py` (rock_a/b/c).
- `mara.py` was written by Codex (`codex exec`, one run); it beat my own version (friction file, "Codex trial").

## Style
- Stylised low-to-mid poly; chunky; nothing perfectly regular: corners jittered, plank ends uneven, trunks taper and lean, rocks are noise-pushed icospheres cut by random planes.
- Carpentry: flat facets and 1-segment chamfers (worn lighter in vertex colour). Organic parts: smooth up to 50–75°, split above it.
- Colour = COLOR_0 (linear, albedo only: no baked shadow or AO) × base colour factor (always white). Tone variation per plank, stave, log or shingle, darker bases, lighter worn bevels, moss on up-facing rock, 2–3 greens per tree.
- UVs: box projection in model space, 1 UV unit = 1 m, per part (`lib.part_uv`): u runs level, except on the side faces of an upright part (taller than wide: posts, staves, trunks), where u runs up Z, so a detail texture's grain runs along it (level grain on posts read as stacked bricks in the game).
- Triangles only (lib triangulates). Origin at the base, +X forward, Z up, metres. Engine axes are Blender's.

## Materials (names are the contract)
| name | roughness | metallic | other |
|---|---|---|---|
| wood | 0.80 | 0 | |
| wood_dark | 0.85 | 0 | |
| bark | 0.92 | 0 | |
| leaves | 0.80 | 0 | also moss caps, the apple leaf |
| rock | 0.90 | 0 | also ash, ore heap |
| grass | 0.95 | 0 | the mine kit's hill: every face whose normal z > 0.72 (added for the game: on `rock` the grass took the rock detail's strata) |
| gravel | 0.95 | 0 | the mine's floors (added for the game: rock strata on floors read as planks) |
| stone | 0.90 | 0 | laid fieldstone masonry: the cabin's fireplace and chimney (added for the game: its detail set, `fieldstone`, carries the stones; `rock` is for natural rock) |
| stone_plain | 0.88 | 0 | single modelled stones set into `stone` masonry (edge and corner stones, hearth flags): no detail texture, so the texture's mortar never crosses a modelled stone |
| iron | 0.60 | 0.70 | |
| brass | 0.35 | 1.0 | |
| cloth | 0.95 | 0 | coat, scarf, trousers, hat felt |
| leather | 0.65 | 0 | |
| skin | 0.55 | 0 | also the eyes |
| hair | 0.60 | 0 | also brows, lids |
| fruit | 0.45 | 0 | the apple (added: no other name fits) |
| glass | 0.05 | 0 | alpha 0.30, BLEND, double-sided |
| flame | 1.0 | 0 | emissive sRGB (1.0, 0.42, 0.08) × 3.0 |
| glow_warm | 1.0 | 0 | emissive sRGB (1.0, 0.82, 0.52) × 4.0 |
| glow_cool | 1.0 | 0 | emissive sRGB (0.50, 0.78, 1.0) × 3.0 |
- `rope`, `thatch` are defined but unused. Emission > 1 goes out as `KHR_materials_emissive_strength`. Everything else is single-sided.

## Models
| model | triangles | bytes | nodes (root first) | fit |
|---|---|---|---|---|
| crate | 1 584 | 288 540 | crate | top 0.80, base 0 exact; ±1 cm of col_crate |
| barrel | 2 336 | 159 772 | barrel | rim 0.897, lid 0.885 (1.5 cm recess); staves 2 cm wider than the 0.56 box (record's 0.6) |
| coin | 1 440 | 82 872 | coin | a stack of three, within col_coin |
| apple | 440 | 43 628 | apple | stem and leaf 2.4 cm over the 8 cm box |
| pedestal | 368 | 41 896 | pedestal | top 1.00 exact; plinth 0.80 as the record |
| lantern | 1 532 | 140 896 | lantern › flame, handle › socket_handle | within col_lantern ±3 mm |
| campfire | 2 468 | 303 088 | campfire › flame, glow | stones and logs within col_campfire ±0.6 cm |
| lamp_post | 1 660 | 182 264 | lamp_post › glow | post in col_lamp_post; arm, lamp and foot stones outside (as the record) |
| cabin | 11 836 | 1 732 244 | cabin | floor 0.100, inner walls ±1 mm, door gap clear, roof underside exact |
| mara | 9 784 | 656 460 | mara › head | in the 0.3 m capsule ±6 cm (sleeves); hat top 1.94 |
| sentinel | 2 156 | 161 268 | sentinel (empty) › core, shell | core in the 0.5 m sphere; rings 0.6 m (record's 0.62) |
| mine_kit | 18 904 | 3 189 324 | mine_kit | floors 0.030 exact; walls and ceilings: mean −0.6..−1.7 cm, at most +2.1 cm proud; way in clear to the chamber's west wall |
| mine_cart | 3 932 | 447 268 | mine_cart | modelled in Arcform (`arcform_v3/`: `rebuild.py`, then `fbx_to_glb.py`), not by `build_assets.sh`; vs col_mine_cart: ends 1.9 cm and sides 0.3 cm outside its box, load top 1.093 vs 1.05, wheels 1.6 cm below the rails |
| pine_a | 1 814 | 144 408 | pine_a | trunk r 0.18 in the r 0.2 capsule; root flare 10 cm out at ground |
| pine_b | 1 934 | 156 888 | pine_b | trunk r 0.22 in r 0.25; flare as above |
| pine_c | 1 134 | 86 860 | pine_c | trunk r 0.11 in r 0.15 |
| rock_a | 400 | 55 180 | rock_a | top 0.69 vs the box's 0.75 |
| rock_b | 480 | 75 468 | rock_b | top 0.70 vs 0.70 |
| rock_c | 320 | 60 940 | rock_c | top 1.73 vs 1.75 (crown 2.0) |
- Exact numbers per check: `out/assets/build_summary.txt`.

## Node names the game can rely on
- Every model: the root node is the model's name, at the origin.
- `flame`: emissive flame (lantern: origin at the burner (0, 0, 0.056); campfire: three layers, `flame` outer and middle, a `glow_warm` core).
- `glow`: emissive lamp core (lamp_post: origin at the light (0.42, 0, 2.2)); campfire embers.
- `lantern › handle` (bail, pivot (0, 0, 0.27)); `handle › socket_handle`: an empty at (0, 0, 0.315), extras `{"socket": "hand"}`.
- `sentinel › core` (glow_cool orb; its albedo is the dull look) and `sentinel › shell` (cage and rings), both pivoting at the orb's centre (0, 0, 0.25).
- `mara › head`: pivot at the neck (0, 0, 1.5): face, hair, ears, hat; turn it alone.

## Fit checks (lib)
- `probe`: one ray; walkable surfaces fail beyond 2 cm.
- `probe_area`: a grid of rays at a wall or ceiling. The mean plane must be within 2 cm of the record's and no point more than 5 cm into the open space (rock relief).
- `probe(..., None)`: an opening must be clear (cabin door).
- `bounds_vs`: prints the mesh's bounds against a record box (optionally per node or material).

## Excluded, with reasons
- Broadleaf tree: no record names one (scatter_defs.rec has pines and rocks only).
- The crate under the lantern in the mine: it's a prop entity (crate.glb), not part of mesh_mine_kit.
- The cliff face around the mine mouth has no fit probe: the record's boulders (and their collision boxes) stand in front of all of it.
