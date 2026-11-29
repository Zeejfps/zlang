# slice/terrain

The valley's terrain for the slice: the loader the game shell calls, sampling and scatter (in `engine/world/terrain.ctx`), and render prep (cell meshes, scatter meshes, the look). Namespace `terrain`; imports `world`, `data`, `render` (types and shapes only), `png`.

Proof: `kotor/tools/ctxc test engine/trials/terrain_view` (png, world sampling/scatter, and the generated content: seams, pads, rim, floor, start, scatter) and `kotor/tools/ctxc run engine/trials/terrain_view -- --headless --view overview|start|mine|rim --shot FILE`.

## Files
- `engine/world/terrain.ctx` (namespace `world`, pure data): `Heightfield`, `Terrain`, sampling, `ScatterRule`, `expand_scatter`, the PRNG. Tests: `terrain_test.ctx` beside it.
- `load.ctx`: `load_terrain`, `free_terrain`. `mesh.ctx`: `build_cell_mesh`. `index.ctx`: `build_index_map`, `build_cell_uvs` (the render's index map and the cell mesh's UVs). `parts.ctx`: `build_def_mesh` (mesh records' procedural parts). `look.ctx`: `make_look`. `terrain_test.ctx`: tests on the generated content.
- `engine/base/png.ctx`: the PNG reader (`decode`) and the gray writers (`encode_gray8/16`, `save_gray8/16`).
- `engine/trials/terrain_tool/`: the generator. `engine/trials/terrain_view/`: the viewer.
- `engine/slice/content/terrain/`: `cell_<cx>_<cy>.heights.png`, `cell_<cx>_<cy>.materials.png`, `cell_<cx>_<cy>.blend.png`, `terrain.rec` (generated), `scatter_defs.rec`, `layers.rec` (hand-written).

## File formats
- **terrain** record, one per cell: `cell = (cx, cy)`, `heights = "<file>"`, `min_z`, `max_z`, optional `materials = "<file>"` and `blend = "<file>"`. Paths are relative to the directory of the record's own file (`Record.file`).
- **Heights PNG:** 16-bit gray, 257 x 257. z = min_z + (max_z − min_z) · v / 65535. Every cell uses the same range (0..80 m), so neighbours quantize alike.
- **Row order:** PNG row 0 (top) is the cell's **north** edge (local y = 128), the last row its south edge (y = 0); column 0 its west edge (x = 0). A map viewer shows north up.
- **In memory** (`world::Heightfield.heights`, `.materials`): row-major from the **south-west** corner, sample (i, j) at local (i · 0.5, j · 0.5) in `[j * 257 + i]`. The loader flips the PNG rows. This is `phys::HeightField`'s layout: physics takes `heights`, `min_z`, `max_z` as they are.
- **Shared edges:** column 256 of cell (cx, cy) is column 0 of (cx + 1, cy); row 256 of (cx, cy) is row 0 of (cx, cy + 1). Identical values (one field cut into tiles; tested).
- **Materials PNG:** 8-bit gray, 257 x 257, same order: 0 grass, 1 rock, 2 path (dirt), 3 gravel (pads), 4 forest floor (`world::MATERIAL_*`). Per **sample**, the sample's dominant material; `phys::HeightField.materials` is per cell square (256 x 256): take sample (i, j) for square (i, j). 255 is never used (Box3D's hole).
- **Blend PNG:** 16-bit gray, 257 x 257, same order: the sample's second material << 8 | its share of the two (0..255). Read into `Loaded.blend` (field k's 257 x 257 at [k * 257 * 257]); only the render reads it. Without the file: 0 (no second material).
- **Index map** (PLAN.md, Terrain: "two IDs + blend weight per texel"; the render's, `build_index_map`): the materials and blend PNGs together, per cell one RGBA8 image of (first, second, share, 255) per sample, rows from the south, 261 x 261: the cell's 257 samples and an apron of 2 (`INDEX_APRON`) on each side holding the neighbouring cells' samples (the world's edge repeated), so the shader's warped bilinear lookups near a border read the same values from either cell. The view uploads it (`rgba8_linear`, one level, read unfiltered) and gives the cell's mesh a `terrain` material pointing at it; the mesh's UVs are cell-local meters (`build_cell_uvs`). engine/render_vk/PIPELINE.md, Terrain has the shading.
- **How the tool makes it** (`paint_materials`): each painting rule is also a soft field whose coverage crosses 0.5 exactly where the hard rule switches (forest: +-0.06 of the grove noise and +-1.5 m of the clearance; rock: 34 to 46 degrees; path +-1 m of its edge; pads +-1.5 m), painted over each other in the rules' order; the hard choice is the materials PNG (unchanged: physics, footsteps, scatter and the headless dumps are what they were), the strongest other material and its share of the pair the blend PNG. Bilinear interpolation of a share sampled from a smooth field gives smooth edges, never 0.5 m stairs.
- **No holes.** Terrain holes are excluded (reason: the mine is a kit standing in a cutting; no terrain passes over walkable interior; a hole map adds render and physics work with no gameplay gain in this slice). A `holes` field is a load error.
- **scatter** record (a rule): `def` (a `prop`), `cell = (cx, cy)`, `count`, `seed` (integer ≥ 0), optional `min_slope`/`max_slope` (degrees), `min_z`/`max_z`, `min_scale`/`max_scale`, `spacing`, `density_low`/`density_z0`/`density_z1` (density by height), `densities = [ { material, density } ]` + `other_density` (density by material), `exclude = [ { center = (cx, cy, x, y, z), radius } ]`, `avoid = [ { material, margin } ]`, `attempts` (default 64 per instance).
- **Scatter definitions** (`scatter_defs.rec`, IDs #7010–#7035): `prop` (`mesh`, `collision`) → `mesh` (GAME.md parts: pine = trunk cylinder + 3–4 cones; rock = squashed spheres or tilted boxes) and `collision` (`body = "static"`; pines a trunk capsule, rocks a box).
- IDs: everything terrain authors is in #7000–#7fff (cells #7001–#7004, defs #7010–#7035, rules #7100–#7117); names start `terrain_`, `pine_`, `rock_`, `scatter_`.

## API
```
// world (engine/world/terrain.ctx)
struct Heightfield { cx: i32, cy: i32, min_z: f32, max_z: f32, heights: []mut u16, materials: []mut u8 }
struct Terrain { fields: []Heightfield }
fn sample_height { terrain: Terrain, pos: Pos } -> f32          // bilinear; across borders; outside: nearest edge
fn sample_normal { terrain: Terrain, pos: Pos } -> math::Vec3   // central differences, ±0.5 m
fn sample_material { terrain: Terrain, pos: Pos } -> u8         // nearest sample
fn read_sample_height { terrain: Terrain, gi: i64, gj: i64 } -> f32     // global sample (cx*256+i, cy*256+j)
fn read_sample_material { terrain: Terrain, gi: i64, gj: i64 } -> u8
fn sample_grid_normal { terrain: Terrain, gi: i64, gj: i64 } -> math::Vec3
fn decode_height { field: Heightfield, k: usize } -> f32
fn encode_height { z: f32, min_z: f32, max_z: f32 } -> u16
fn find_field { terrain: Terrain, cx: i32, cy: i32 } -> ?usize
struct ScatterInstance { pos: Pos, yaw: f32, scale: f32 }      // pos.z = ground height
fn expand_scatter { rule: ScatterRule, terrain: Terrain, placed: []ScatterInstance, out: []mut ScatterInstance } -> []mut ScatterInstance

// terrain (engine/slice/terrain)
struct Placement { def: data::Id, rule: data::Id, instance: world::ScatterInstance }
struct Loaded { terrain: world::Terrain, fields: []mut world::Heightfield, placements: []mut Placement }
fn load_terrain(S) { mut fs: Fs, realloc: alloc::Fn(S), mut heap: S, set: data::RecordSet } -> !Loaded
fn free_terrain(S) { realloc: alloc::Fn(S), mut heap: S, loaded: Loaded }
fn build_cell_mesh(S) { realloc: alloc::Fn(S), mut heap: S, terrain: world::Terrain, field: usize } -> !render::MeshBuffers
fn build_def_mesh(S) { realloc: alloc::Fn(S), mut heap: S, set: data::RecordSet, def: data::Id } -> !render::MeshBuffers
fn make_look {} -> Look                                          // Look { sun, fog, exposure }
```
- Errors: `terrain::bad_record{ id, name, what }`, `terrain::bad_image{ id, file, what }`, data's accessor errors, `alloc::out_of_memory`. Payloads point into the records' arena: report before releasing it.
- A cell mesh is local to the cell's south-west corner: draw it as `Instance{ pos = (cx, cy, 0, 0, 0), rot = identity, scale = 1 }`. A scatter instance: `pos`, `rot` = yaw about Z, `scale` uniform.
- `placements` are in rule order (record file order); `expand_scatter` keeps `spacing` clear of every earlier rule's instances, so the order is part of the data.

## Regenerate
```
kotor/tools/ctxc run engine/trials/terrain_tool          # writes engine/slice/content/terrain/ (not scatter_defs.rec)
kotor/tools/ctxc test engine/trials/terrain_view         # the content still meets GAME.md
```
- Deterministic: fixed seeds, no clock, integer hashing for noise. Two runs give identical files.
- The layout is one function, `build_valley` (tool `main.ctx`): `add_base_noise`, `add_rim`, `add_spur` (the mine's hill), `smooth`, `carve_path`, `flatten_disc` (outpost), `flatten_rect` (mine cutting), `roughen` (rock faces only), `paint_materials`.

## Look-dev (terrain_view; `terrain::make_look`; the cells' vertex colours)
- Sun: direction (toward it) normalize(−0.55, −0.62, 0.65) (south-west, ~38° up), colour (1.0, 0.86, 0.68) linear, intensity 3.0; its shadows are rays over the whole view.
- Sky: the renderer's atmosphere (`render::Frame.atmosphere`, its defaults). The gradient sky tuned here (zenith sRGB (72, 118, 188), horizon (196, 204, 210), ground (86, 84, 70)) was the forward renderer's and went with it.
- Fog: sRGB (186, 196, 206), density 0.0025, height falloff 0.045, base height 10 m.
- Exposure 0.85. Camera fov_y 1.0, near 0.1, far 2000.
- Terrain colours (sRGB): grass (64, 92, 46) varied toward dry (96, 100, 58) and lush (48, 78, 40); forest floor (50, 64, 36); path (94, 80, 64); gravel (104, 98, 88); rock strata (92, 83, 72)/(76, 76, 74) from ~38° slope, full by 50°.

## Layout as generated
- Outpost pad z 13.73, level within 1 cm over r 18 m, blended over 6 m. Mine pad z 12.56, level over local x 34..80, y 36..52; the hill north, south and west of the chamber stands ≥ 12 m above it (tested); level apron to the east.
- Path: 79 m, 3 m wide, from 3 m inside the outpost pad to 3 m inside the mine pad, crossing x = 0 near local y 30–31.
- Floor z 12.5..16; rim crest 45..60 on the whole (max 62.6). Scatter: 92 pines, 48 rocks.

## Decisions
- **One 513 x 513 field cut into tiles.** Why: shared edges can't disagree; nothing to stitch.
- **Same min_z/max_z (0..80 m) for every cell.** Why: physics wants neighbours on the same quantization; 1.2 mm steps.
- **PNG rows north first.** Why: the files read as maps in any viewer; the flip is one line in the loader and the tool.
- **Materials per sample, not per square.** Why: the index map's texels are the samples; physics takes the square's south-west sample.
- **The dominant ID and the blend in two files.** Why: physics reads only the first, which stays byte-identical; PLAN's 16-bit PNGs can't hold two IDs and a weight, and the engine's PNG writer writes only gray (friction/pipeline_terrain_materials.md 1).
- **The slope rule (rock on cliffs) in the shader as well as the paint.** The paint keeps rock past 40 degrees (footsteps on cliffs are rock); the shader also covers ground past the rock layer's `steep` with rock per pixel. Why: a texel is 0.5 m seen from above, up to 1.4 m down a 70-degree face, so the paint's edge would stair and stretch down cliffs; the per-pixel slope is exact and continuous.
- **Scatter is expanded at load, not stored.** Why: PLAN (derived data); rules are 20 short records; the expansion is a few ms.
- **Scatter determinism without libm.** splitmix64 for numbers, a polynomial cosine for slope limits, only `+ - * / sqrt` in the tests. Why: same output on every machine; libm's `cosf` may differ in the last bit between C libraries.
- **Density by painted forest floor.** Why: pines in groves (thick on the rim's foothills and crest) read as a forest; a uniform sprinkle doesn't. The material is also a footstep surface.
- **Rim in three tiers** (wooded foothill, rock band, upper slope) **and a rim depth with noise.** Why: a ring of hills, not a quarry; only the band has to be over 50°. Proved by a flood fill: a walker that stands on up to 52° and steps 0.6 m never reaches the outer 8 m (holds up to 60°).
- **The mine's hill is a ridge with a saddle before the rim.** Why: a hill that merges into the rim at its full height would be a ramp onto the crest.
- **Pads flattened after the path.** Why: the path's ends then can't dent a pad.
- **Own cell mesh builder** (not `render::make_heightfield`). Why: normals and colours must read across cell borders (no seams), colours come from the material map, and each quad's diagonal follows the surface (shorter in 3D), which keeps ridges and cutting walls from zigzagging. Physics' triangulation may differ by the diagonal: a few cm at most at 0.5 m spacing.
- **Look values as code** (`make_look`). Why: the shell takes them as they are; the README repeats them for reading.

## Out of scope
- Holes (above). LOD/CDLOD, GPU grass: engine/render_vk/PIPELINE.md, Terrain, Excluded says why. A cell without its index map keeps the vertex colours below.
- Cell lookup index: a linear scan (reason: four cells).
