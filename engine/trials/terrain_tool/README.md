# terrain_tool

The terrain generator. Two products from one program:
- **The valley** (`ctxc run engine/trials/terrain_tool [-- OUT_DIR]`): the 2 x 2-cell valley of GAME.md as committed PNGs in `engine/slice/content/terrain/` (engine/slice/terrain/README.md has its formats). Unchanged: the run writes the committed files byte for byte.
- **The world** (`-- --world`): the 16 x 16-cell world (cells −8..7, 2048 m square) as derived data in `engine/slice/out/derived/terrain/` (git-ignored), with the valley inside it.

```
kotor/tools/ctxc run engine/trials/terrain_tool -- --world [--force] [--out DIR] [--roads FILE]
kotor/tools/ctxc run engine/trials/terrain_tool -- --check [--out DIR] [--roads FILE] [--valley DIR]
kotor/tools/ctxc run engine/trials/terrain_tool -- --compare DIR_A DIR_B
bash engine/slice/tests/world/terrain.sh          # builds or refreshes the world, then every check
```
Defaults: `--out engine/slice/out/derived/terrain`, `--roads engine/slice/content/world/roads.rec`, `--valley engine/slice/content/terrain`. Run from the repository's root.

## Files
- `main.ctx`: arguments; `build_valley` (the valley's commands) and its tile writer. `field.ctx` (namespace `valley`): the valley's 513 x 513 field and commands. `records.ctx`: the valley's `terrain.rec`, and the scatter rules of both.
- `world.ctx` (`worldgen`): `build_world`, the cache stamp, the scatter rule files. `land.ctx` (`land`): the world's 4097 x 4097 field and its commands. `roads.ctx` (`roads`): roads.rec read into sites and roads. `tiles.ctx` (`tiles`): the KTX2 writer, node tiles, far colour, the index. `overview.ctx` (`overview`): the pictures.
- `check.ctx` (`wcheck`): the world's checks (`--check`, `--compare`). `check_test.ctx`: tests of the parts, and the checks as a `#test` when given the directory (`ctxc test engine/trials/terrain_tool -- engine/slice/out/derived/terrain`).

## How the world is made (`build_world`)
1. **The valley**: `build_valley` on its own 513 x 513 field, exactly as for the committed tiles.
2. **`compose_world`**: the country everywhere: base 52 m with gradient noise in six octaves (460 m down to 6 m), ridges (55 m, ridged noise 520 m across, in parts of the map), a lowland east of the valley (−26 m), meadows (ground under 18 m flattened to a third), the landmark peak (centre (−420, 480): 235 m x t^1.8 with ridged spurs, summit 300 m), the quarry's hill (+50 m) and the watchtower's rise (+18 m), and the ring of mountains: by depth from the world's edge (wobbled ±100 m by noise 600/180/55 m across), foothills 22 m from 220 m in, a cliff band 120 m high between 150 and 95 m in (far over 50 degrees), an upper slope 65 m to the crest. Inside the valley's square the valley's heights exactly; outside, its ground and rim carried on (`measure_valley_outline`: the valley's base noise and rim formula past the square, corrected to meet its edge within 16 m) and blended into the country over 120 m (±30), with buttresses.
3. **Passes** (`notch_pass`): where a road leaves the valley's square, a saddle in the rim: no ground within 85 m stays above a surface 22 m under the crest there (flat for 21 m, then rising 0.5 m a meter); inside the square only the rim itself (rim depth under 40 m) is cut. Low ground is never dug.
4. **Pads' levels**: each site's disc mean, measured now.
5. **Roads** (`shape_profile`, `carve_road`), in record order: the way points' Catmull-Rom curve resampled to even steps of at most 1 m; the ground under it smoothed over 15 m each way; held at a pad's level within the pad and its blend; the grade limited to 0.2 (11.3 degrees) by forward and backward passes; smoothed over 3 m and limited again. Carved: the bed (half width + 1.5 m shoulder) at the centreline's height, worn 6 cm; beyond, the ground clamped between a fill bank (0.5) and a cut bank (0.55) from the shoulder's edge, the banks wandering ±3 m. Ground inside a pad is left alone.
6. **Pads** (`flatten_site`): level discs blended over the site's `blend` (settlements 36 m, landmarks 14 m, or the record's). Not the outpost (`flatten = false`: the valley made it).
7. **`roughen_world`**: rock faces (slope 0.9..1.6) get ledges 1.6 m high, outside the valley.
8. **`paint_world`**: as the valley's paint (hard material + soft fields for the blend): the big woods (noise 520 m) with clearings, groves near the valley following the valley's own grove field (over 60 m), no forest above the treeline (115..165 m) or on steep ground or within 6 m of roads and pads; rock past 40 degrees (past 24 above 185 m); path on the roads, gravel on the pads. Inside the valley's square, where the ground is the valley's (within 2 cm) and away from the new road, the valley's own paint stays byte for byte.
9. Quantize, write tiles, index, scatter rules, pictures, the stamp.

Deterministic: fixed seeds, integer hashing for noise (gradient noise on lattices turned by one of eight fixed angles, so nothing lines up with the map's axes), no clock in the output. Two runs give byte-identical files (tested).

## Output (`engine/slice/out/derived/terrain/`)
- **Node tiles**, `node_<level>_<cx>_<cy>.<kind>.ktx2` (`cx, cy`: the node's south-west cell). Level L covers 2^L x 2^L cells with 257 x 257 samples at 0.5 x 2^L m: level 0 is a cell (256 nodes), level 4 the world (1 node), 341 in all. Every level's samples are the finest grid's at a stride of 2^L (one quantized field), so a coarser node's sample is exactly the finer nodes' at the same place.
  - KTX 2.0, one level, uncompressed (no decode: a streamer reads the byte range), rows from the **south** (row 0 = the node's south edge, as `world::Heightfield` and `phys::HeightField` hold them; `KTXorientation = "ru"`), `KTXwriter = engine/trials/terrain_tool`. The image starts at a fixed offset per kind (the index's `terrain_world` record: heights 216, materials 216, blend 232, far 264); `ktx validate` passes.
  - `heights`: `R16_UNORM`, little-endian; z = min_z + (max_z − min_z) · v / 65535 with the world's range **0..384 m** (5.9 mm steps) in every tile. 132,314 bytes.
  - `materials`: `R8_UNORM`, `world::MATERIAL_*` per sample (each sample's dominant). 66,265 bytes.
  - `blend` (level 0 only): `RG8_UNORM`, R the second material, G its share of the pair 0..255 (the valley's blend PNG in two channels). 132,330 bytes. Coarser levels have none: their far colour has the blend in it.
  - `far`: `R8G8B8A8_SRGB` albedo: each finest sample's colour as the near shading averages it (`palette.ctx`): each terrain layer's colour texture mean (its KTX2's 1 x 1 BC7 texel, the value the game reads as the layer's mean) times its tint (`content/terrain/layers.rec`), linear, weighted by the index map (first material, second by its share) and the slope rule (the steep layer over 1 - cos(steep) +-0.05, from the samples' gradient, as terrain.slang's apply_slope_rule); alpha (linear) the planar layers' share, which the far shader's dry / lush hue scales. Box-filtered in linear light over the sample's footprint (2^L + 1 samples a side). 264,460 bytes. Why from the layers' textures, not a look-dev table: the far colour must be what the near ground averages to where the near ring hands over (measured: 1.8 to 2.0 levels mean, 14 to 16 max in 40 px albedo blocks, view_stream.sh's near and far line; the table gave 11 to 14 and 39 to 46).
- **`world_terrain.rec`**, the index: `terrain_world #7180` (`cells`, `min_z`, `max_z`, `levels`, `samples`, the four `<kind>_offset`s, `roads_hash`), then one `terrain_node` per node (#7200 up, level by level, south-west to north-east): `level`, `node` (from the world's south-west corner in nodes of its level), `cell` (its south-west cell), `cells`, `spacing`, `min_z`/`max_z` (its true range over the finest samples it covers), each file's name and `<kind>_bytes`, and at level 0 its `scatter` file.
- **Scatter**, `cell_<cx>_<cy>.scatter.rec`: the cell's rules in GAME.md's `scatter` record shape (the definitions are `content/terrain/scatter_defs.rec`'s), placed at load by `world::expand_scatter` in file order. The valley's four cells: build_valley's rules as they are (#7100–#7117, the same records as content/terrain/terrain.rec's: load one or the other). The rest (#7400 up, six a cell: pine_a/b/c, rock_a/b/c): pines on forest floor (density 1, elsewhere 0.04, pine_c 0.1) up to 170 m and 33 degrees, 9 + 110 x the cell's forest share in all; rocks everywhere up to 45 degrees, thicker with height (0.35 at 40 m to 1 at 140 m), 6 + 23 x its rock share + 13 x its share above 120 m; off the roads (path material, 3 m) and pads (gravel, 4 m), and out of every site's pad + 4 m that reaches the cell.
- **Pictures**: `world_overview.png` (1024², 2 m a pixel, north up: relief shaded from the north-west with slopes doubled, the albedo, 20 m contours, the cell grid, roads red, sites as rings) and 512² crops at 0.5 m a pixel without marks: `crop_pass.png`, `crop_redbrook.png`, `crop_crossroads.png`, `crop_quarry.png`.
- **`stamp.txt`**: `terrain_tool world <WORLD_VERSION>`, the road records' FNV-1a hash, and one over layers.rec and every layer's mean texel (`--layers FILE`, `--textures DIR`: defaults content/terrain/layers.rec and out/derived/textures, so the texture tool runs first, as run.sh does). A run whose stamp matches and whose index is there writes nothing ("up to date"); `--force` rebuilds. A rebuild first removes the files this tool names in the directory (nothing else). Bump `WORLD_VERSION` (world.ctx) with every change to the output.

## The roads (`engine/slice/content/world/roads.rec`, #8000–#80ff)
Authored records (PLAN, Navigation and Terrain's edit layer); the tool carves them and the world graph will read them. `settlement` and `landmark`: `title`, `center` (a position), `radius`, optional `blend`, `flatten`. `road`: `from`, `to` (sites), `width`, `points` (positions). The file's head comment has the details.

| Site | cell, local | z | radius |
|---|---|---|---|
| settlement_outpost (the valley's pad) | (0, 0) (40, 30) | 13.73 | 18 |
| landmark_waystone | (1, 0) (102, 78) | 42.98 | 8 |
| landmark_crossroads | (3, 2) (36, 2) | 37.95 | 10 |
| landmark_watchtower | (4, 3) (76, 108) | 67.70 | 8 |
| settlement_redbrook | (5, 5) (112, 112) | 39.26 | 34 |
| landmark_quarry | (4, −2) (91, 98) | 78.68 | 12 |

Roads (4 m wide): outpost → waystone 187 m (through the pass at world (128, 78), cell (1, 0) local (0, 78)), waystone → crossroads 262 m, crossroads → watchtower 288 m, watchtower → Redbrook 308 m, crossroads → quarry 459 m (the branch); 1,504 m in all. Redbrook is 1,014 m from the outpost in a straight line. Grade on the stored terrain at most 0.203 over 2 m (11.5 degrees), across at most 0.005.

## Measured (this machine, `-O2`)
- Full build 13.1 s (valley + country 5.1 s, roads, pads, roughen, paint 2.7 s, tiles 4.6 s, scatter rules 0.05 s, pictures 0.45 s); up to date 36 ms. Checks 1.0 s.
- 1,279 tile files, 191,772,779 bytes (level 0: 152.4 MB, 1: 29.6, 2: 7.4, 3: 1.9, 4: 0.46); 1,542 files with the index, scatter files and pictures. A cell's four tiles: 595,369 bytes.
- Heights 12.56..332.44 m. Scatter: 16,144 instances, 15 to 125 a cell, the 96 mostly-forest cells 70 or more each; nearest 2.8 m past a road's edge.
- The valley: 115,285 samples inside its rim's foot match the committed tiles within 3.4 mm (6,505 within 16 m of the new road left out).

## Decisions
- **One 4097 x 4097 field, cut into tiles.** Why: shared edges and LOD subsamples can't disagree; nothing to stitch. Memory: about 320 MB while building.
- **The valley pasted, not regenerated.** Why: its heights must stay within 1 cm of the committed tiles; running its own commands on its own field gives the same floats, and the world only touches its rim near the pass and the road.
- **KTX2, uncompressed, rows from the south.** Why: PLAN's no-decode streaming; the layout is the in-memory one; KTX2 is a standard with a reader and a validator here. PNG would cost a decode and can't hold two IDs and a weight in one file.
- **The tool's own KTX2 writer** (tiles.ctx). Why: engine/base/ktx2.ctx has no R16 format and writes no orientation; its `parse` reads these files. Friction: world_terrain.md 1.
- **Far colour at every level, level 0 included.** Why: the brief's "each node"; it is 67 MB of the 192. A renderer that never draws level 0 far could skip those files.
- **Heights stored 0..384 m.** Why: the summit and the ring's crests reach 332 m; 5.9 mm steps keep the valley within 1 cm of its 1.2 mm-step committed tiles.
- **Roads by a grade limit, not by following the ground.** Why: the 15-degree limit is a hard rule; banks absorb the difference, and a pass is a cut through the rim.
- **Scatter rules per cell, the valley's unchanged.** Why: streaming loads a cell's rules with its tiles; the valley's rules are the game's today.

## Out of scope
- Holes: as the valley's (engine/slice/terrain/README.md).
- Erosion and rivers: the brief's world has neither; the PLAN's edit layer names them, and they would be commands here.
- The game reading the world: a later agent switches the loader (engine/slice/terrain/load.ctx reads the valley's PNGs today).
- The valley's square outline still shows from above (its rim was made for a world edge); only its rim near the pass is changed, to keep the valley's committed heights.
