# slice/terrain

The world's terrain for the game: the store of resident cells the game shell streams from (`store.ctx`), scatter rules (`rules.ctx`), sampling and scatter expansion (in `engine/world/terrain.ctx`), and render prep (cell meshes, scatter meshes, the look). Namespace `terrain`; imports `world`, `data`, `stream`, `render` (types and shapes only).

The terrain is the derived 16 x 16-cell world (WORLD_DESIGN.md, The world; `engine/trials/terrain_tool --world`): quadtree node tiles in `engine/slice/out/derived/terrain/`, indexed by `world_terrain.rec`, one scatter rule file a cell; the cell manifests (`engine/trials/manifest_tool`) give every tile's file, offset and length. The valley's four committed PNG sets went with this switch (their heights PNGs stay only for terrain_tool's valley check).

Proof: `kotor/tools/ctxc test engine/trials/terrain_view -- engine/slice/out/derived` (world sampling and scatter, and the valley's four cells of the derived world: seams, pads, rim and pass, floor, start, scatter in any order, the index map) and `kotor/tools/ctxc run engine/trials/terrain_view -- --headless --view overview|start|mine|rim --shot FILE`; the game's streaming: `bash engine/slice/tests/world/streaming.sh`.

## Files
- `engine/world/terrain.ctx` (namespace `world`, pure data): `Heightfield`, `Terrain`, sampling, `NodeHeights` and best-detail sampling, `ScatterRule`, `expand_scatter`, the PRNG. Tests: `terrain_test.ctx` beside it.
- `store.ctx`: the store (`Loaded`): records, manifests, holding tiles, sampling at the best detail, a cell's scatter, `on_ground` at load, the view's blend. `rules.ctx`: `Placement`, scatter rule records. `mesh.ctx`: `build_cell_mesh`. `index.ctx`: `build_index_map`, `build_cell_uvs` (the render's index map and the cell mesh's UVs). `parts.ctx`: `build_def_mesh` (mesh records' procedural parts). `look.ctx`: `make_look`. `terrain_test.ctx`: tests on the derived valley.
- `engine/trials/terrain_tool/`: the generator. `engine/trials/manifest_tool/`: the manifests. `engine/trials/terrain_view/`: the viewer.
- `engine/slice/content/terrain/`: `scatter_defs.rec`, `layers.rec` (hand-written); the valley's four `cell_*.heights.png` (terrain_tool's valley check reads them; nothing in the game does).

## File formats
- **Tiles** (terrain_tool's README, Output): KTX2, 257 x 257, one level, rows from the **south**; heights `R16_UNORM` over the world's range (0..384 m: z = min_z + (max_z − min_z) · v / 65535), materials `R8_UNORM` (`world::MATERIAL_*` per sample), blend `RG8_UNORM` (the second material, its share 0..255), far colour. The image at a fixed offset per kind (the index's `terrain_world`).
- **In memory** (`world::Heightfield.heights`, `.materials`): row-major from the **south-west** corner, sample (i, j) at local (i · 0.5, j · 0.5) in `[j * 257 + i]`: the tile's own layout, viewed in place (the store's views of the manager's bytes, little-endian u16). This is `phys::HeightField`'s layout.
- **Shared edges:** column 256 of cell (cx, cy) is column 0 of (cx + 1, cy); row 256 of (cx, cy) is row 0 of (cx, cy + 1). Identical values (one field cut into tiles; tested).
- **Materials per sample:** 0 grass, 1 rock, 2 path (dirt), 3 gravel (pads), 4 forest floor; `phys::HeightField.materials` is per cell square (256 x 256): sample (i, j) for square (i, j). 255 is never used (Box3D's hole).
- **Blend** (render only): read for the view at load into `Loaded.blend` (field k's 257 x 257 at [k * 257 * 257]) as second << 8 | share.
- **Index map** (PLAN.md, Terrain: "two IDs + blend weight per texel"; the render's, `build_index_map`): materials and blend together, per cell one RGBA8 image of (first, second, share, 255) per sample, rows from the south, 261 x 261: the cell's 257 samples and an apron of 2 (`INDEX_APRON`) on each side holding the neighbouring cells' samples, so the shader's warped bilinear lookups near a border read the same values from either cell. engine/render_vk/PIPELINE.md, Terrain has the shading.
- **No holes.** Terrain holes are excluded (reason: the mine is a kit standing in a cutting; no terrain passes over walkable interior; a hole map adds render and physics work with no gameplay gain in this slice).
- **scatter** record (a rule): `def` (a `prop`), `cell = (cx, cy)`, `count`, `seed` (integer ≥ 0), optional `min_slope`/`max_slope` (degrees), `min_z`/`max_z`, `min_scale`/`max_scale`, `spacing`, `density_low`/`density_z0`/`density_z1` (density by height), `densities = [ { material, density } ]` + `other_density` (density by material), `exclude = [ { center = (cx, cy, x, y, z), radius } ]`, `avoid = [ { material, margin } ]`, `attempts` (default 64 per instance). One file a cell (`cell_<cx>_<cy>.scatter.rec`): a cell's rules must be one run of records.
- **Scatter definitions** (`scatter_defs.rec`, IDs #7010–#7035): `prop` (`mesh`, `collision`) → `mesh` (a GLB model; parts as the fallback) and `collision` (`body = "static"`; pines a trunk capsule, rocks a box).

## API
```
// world (engine/world/terrain.ctx)
struct Heightfield { cx: i32, cy: i32, min_z: f32, max_z: f32, heights: []u16, materials: []u8 }   // read-only views
struct Terrain { fields: []Heightfield }
fn sample_height { terrain: Terrain, pos: Pos } -> f32          // bilinear; across borders; outside: nearest edge
fn sample_normal / sample_material / read_sample_height / read_sample_material / sample_grid_normal / find_field
struct NodeHeights { level: u8, cx: i32, cy: i32, min_z: f32, max_z: f32, heights: []u16 }      // a quadtree node's heights
struct GroundSample { z: f32, level: u8 }                        // level 0: the cell's own field; NO_DETAIL: nothing
fn sample_best_height { terrain: Terrain, nodes: []NodeHeights, pos: Pos } -> GroundSample
fn sample_best_normal { terrain: Terrain, nodes: []NodeHeights, pos: Pos } -> math::Vec3
fn sample_field_height { field: Heightfield, x: f32, y: f32 } -> f32   // inside one field: sample_height's bits
fn expand_scatter { rule: ScatterRule, terrain: Terrain, placed: []ScatterInstance, out: []mut ScatterInstance } -> []mut ScatterInstance

// terrain (engine/slice/terrain)
fn load_world_records { &fs, heap, content, derived } -> !data::RecordSet    // content + world_terrain.rec + scatter files
fn load_manifests { &fs, heap, path } -> !data::RecordSet                     // cell_manifest records
fn open_store { &fs, heap, set, manifests, reader: *mut stream::Reader, config = StoreConfig{ budget, trace } } -> !Loaded
fn close_store { &land } -> !                                     // a tile still held: stream::leaked_references
fn hold_tiles { &land, cx, cy } -> !    release_tiles { &land, cx, cy }   is_holding   find_held_field
fn acquire_tiles { &land, cx, cy } -> !world::Heightfield    drop_tiles { &land, cx, cy }   // a job's own references
fn are_tiles_in_memory / are_tiles_requested { land, cx, cy } -> bool      // scheduling only, never what the simulation sees
fn wish_tiles { &land, cx, cy, distance }    update_store { &land, others } -> !    count_tile_bytes { land } -> u64
fn sample_ground { land, pos } -> world::GroundSample     sample_ground_normal     sample_full_ground { &land, pos } -> !f32
fn find_cell_rules / count_cell_capacity / read_cell_rules / free_cell_rules
fn expand_cell { rules: CellRules, terrain, scratch, into } -> usize          // pure: any thread, any order of cells
fn expand_cell_now { &land, heap, cx, cy } -> ![]mut Placement                // tools and tests
fn hold_ground_cells { &land, set, &cells } -> !    measure_ground { land, pos } -> f32   // on_ground at load
fn read_view_blend { &fs, &land } -> !    is_view_cell { land, cx, cy } -> bool          // the view, at load
fn build_cell_mesh(S) { realloc, &heap, terrain, field } -> !render::MeshBuffers
fn build_def_mesh(S) { realloc, &heap, set, def } -> !render::MeshBuffers
fn make_look {} -> Look
```
- Errors: `terrain::bad_world{ what }` (the derived world or its manifests missing or stale: says which tool to run), `bad_manifest{ id, name, what }` (by record), `bad_record{ id, name, what }`, `no_cell{ cx, cy }`, the stream's read errors, data's accessor errors.
- A cell mesh is local to the cell's south-west corner: `Instance{ pos = (cx, cy, 0, 0, 0) }`. A scatter instance: `pos`, `rot` = yaw about Z, `scale` uniform.

## Streaming
The game streams the simulation's side of the world (WORLD_DESIGN.md, Streaming): tiles, scatter, collision. Code: `store.ctx` (the tiles), `engine/slice/app/stream.ctx` (the collision ring, the builder thread), `engine/slice/app/sync.ctx` (bodies held out).
- **The store** holds a cell's level-0 heights and materials as simulation assets of one `stream::Manager` (`sim`): `hold_tiles` is `stream::require` (blocks on a read not in memory: counted), `release_tiles` leaves them as cache. Coarse levels 2..4 (21 tiles, 2.8 MB) are pinned at open.
- **Best detail:** `sample_ground` answers anywhere in the world: a held cell's own field (level 0, the same bits as `sample_height`), else the finest coarse node over the place (level 2: 2 m; 4: 8 m), and says which (`GroundSample.level`). The fuzz's below-terrain invariant and `probe` use it; teleports to `ground` use `sample_full_ground` (the cell's tiles read now: full detail anywhere).
- **The collision ring:** the 3 x 3 cells around the physics origin cell (the session's Origin row; it follows the player 16 m past its cell). Height fields, the cells' fixed entities and their scatter's collision. Why: the origin is data, so which cells are in physics depends on simulation state only and a load rebuilds the same ring; its 16 m margin is the hysteresis; the player is always at least 112 m inside the ring.
- **Tiles held:** the 5 x 5 around the origin (a cell's scatter reads its neighbours' tiles near its edges). Wished ahead: the 5 x 5 around the player's cell and around its lead point (Mover velocity x 2 s).
- **Preparing a cell** (a job: its scatter expanded, its height field's Box3D data built: about 1 ms and 10.6 ms): ahead on the builder thread for the 3 x 3 around the player and the lead, at most 6 at once, once their tiles are in memory; a ring cell not prepared when the ring needs it is prepared in the tick (its job queued, the tick takes it or waits for it). Pure: the same tiles give the same instances and the same Box3D bytes on either thread, in any order of cells. Attaching (body, statics, scatter boxes) is in the tick, cells in (cy, cx) order.
- **The wait rule:** a tick that needs a tile or a cell that isn't ready blocks until it is, never runs without it. A **stream wait** is a tick that needed what nobody asked for (no read in flight, no job): logged `tick N: stream wait: ...`; a **catch-up** is a tick that blocked on work already in flight (headless ticks run about 1 000 times faster than real time, so prefetched work can still be running): counted apart. The invariant every tick: each cell within 4 m of the player's feet has its height field (an error otherwise; `--stream-nowait` turns it into a count, the determinism control).
- **Scatter per cell:** a cell's rules in file order, `spacing` kept within the cell only, over the cell's and its neighbours' tiles (terrain_tool's check expands the same way). Why: order-free; spacing across a border is not kept (at most a pine's spacing at the border: friction/world_terrain.md 6).
- **Held out of physics** (stage 2's levels replace it): a dynamic or kinematic entity whose Transform's cell isn't in the ring has no body; its rows stay as the last step wrote them; it comes back in reconcile's order on the first tick its cell is in the ring, and its first step's contact begins are dropped (pairs already touching).
- **on_ground at load:** the cells of every `on_ground` record are held while the World is built (`hold_ground_cells`), so placements resolve from full detail, then released. Why: the tiles are the truth, and an occupied cell costs one 198 KB read at load; a derived table of resolved heights would be another cache keyed on placements and tiles.
- **The budget** (`--stream-budget-mb`, default 24): tiles (held and cached) + scatter + Box3D's bytes. The manager's own budget each update is what the rest leaves, less a headroom for jobs in flight (400 KiB each) and a step (512 KiB), so the total stays under it every tick; held tiles past it are reported (`over_budget`), never refused.
- **The view** uploads once (view streaming is the view's next step): the ring's cells at load (`is_view_cell`), their scatter (`Loaded.placements`) and blend.
- Measured (`tests/world/streaming.sh`, this machine): start-up 132 ms (records 30, store 19, world 1, the ring 83: 9 cells prepared in the first tick, 71 reads; before streaming, the whole valley loaded in about 90 ms in all); a cell's tiles 198 KB, its Box3D height field 337 KB; peak 24.6 MB of 24 MiB over the walk; the longest tick's own work 0.4 ms walking, 0.7 ms running and at 30 m/s (whole ticks with their catch-up blocking up to 51 ms headless); stream waits 0 walking, running and at 30 m/s, 4 for the four corners' teleports.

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
- **Same min_z/max_z (0..384 m) for every tile.** Why: physics wants neighbours on the same quantization; 5.9 mm steps (terrain_tool README, Decisions).
- **Materials per sample, not per square.** Why: the index map's texels are the samples; physics takes the square's south-west sample.
- **The dominant ID and the blend in two tiles.** Why: physics reads only the first (the simulation never reads the blend).
- **The slope rule (rock on cliffs) in the shader as well as the paint.** The paint keeps rock past 40 degrees (footsteps on cliffs are rock); the shader also covers ground past the rock layer's `steep` with rock per pixel. Why: a texel is 0.5 m seen from above, up to 1.4 m down a 70-degree face, so the paint's edge would stair and stretch down cliffs; the per-pixel slope is exact and continuous.
- **Scatter is expanded when a cell is prepared, not stored.** Why: PLAN (derived data); 6 rules a cell; about 1 ms a cell.
- **Scatter determinism without libm.** splitmix64 for numbers, a polynomial cosine for slope limits, only `+ - * / sqrt` in the tests. Why: same output on every machine; libm's `cosf` may differ in the last bit between C libraries.
- **Density by painted forest floor.** Why: pines in groves (thick on the rim's foothills and crest) read as a forest; a uniform sprinkle doesn't. The material is also a footstep surface.
- **Rim in three tiers** (wooded foothill, rock band, upper slope) **and a rim depth with noise.** Why: a ring of hills, not a quarry; only the band has to be over 50°. Proved by a flood fill: a walker that stands on up to 52° and steps 0.6 m never reaches the outer 8 m (holds up to 60°).
- **The mine's hill is a ridge with a saddle before the rim.** Why: a hill that merges into the rim at its full height would be a ramp onto the crest.
- **Pads flattened after the path.** Why: the path's ends then can't dent a pad.
- **Own cell mesh builder** (not `render::make_heightfield`). Why: normals and colours must read across cell borders (no seams), colours come from the material map, and each quad's diagonal follows the surface (shorter in 3D), which keeps ridges and cutting walls from zigzagging. Physics' triangulation may differ by the diagonal: a few cm at most at 0.5 m spacing.
- **Look values as code** (`make_look`). Why: the shell takes them as they are; the README repeats them for reading.


## Out of scope
- Holes (above). CDLOD, GPU grass: engine/render_vk/PIPELINE.md, Terrain, Excluded says why.
- View streaming (meshes, textures, the far LOD drawn): the next step's (the view uploads the ring's cells at load).
- Brushes at run time: the world is derived data (terrain_tool); an edit command would edit its own copy of a tile (Heightfield's arrays are read-only views).
