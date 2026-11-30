# Living world: status

The overnight build on branch `living-world` (from `game_engine` at 97156a65). Contract: [WORLD_DESIGN.md](WORLD_DESIGN.md). Plan: [../PLAN.md](../PLAN.md). The slice it extends: [STATUS.md](STATUS.md).

## Stages
| # | Stage | State | Verified by |
|---|-------|-------|-------------|
| 0 | Baseline in the worktree | **done** | `bash engine/slice/tests/run_all.sh`: 61 PASS, 1 FAIL ("data tests": the unreferenced `content/models/cabin.glb`, from before this branch); fixed by removing the file: data tests 81 of 81 |
| 1 | A bigger world and streaming | **simulation side done** (terrain 312e4c6a, engine/stream a9ff9101, renderer primitives 3961927d, the game streamed 357b788f); **the view** draws terrain to the horizon through a GPU residency manager inside its budget (087564fc, d4510987, ee329972); in progress: three failing view lines (far colour, two renderer stalls, a pop), and models and textures through the manager | `tests/world/terrain.sh` 13 PASS, `stream.sh` 8, `streaming.sh` 7, `render_stream.sh` 6 of 7, `view_stream.sh` 5 of 8 |
| 2 | Simulation levels and activation | **done** (dc70633a) | `tests/world/levels.sh` 17 PASS: an NPC through data_low, data_high, coarse, full and back at its margins; pins; bodies follow levels; rate independence; visible means hittable; 7 wake kinds; determinism |
| 3 | Navigation | **package done** (d01beca9): navmesh tiles, cell graph, world graph, HPA* routes, snapping, scenario points; wired into the game by stage 4 | `tests/world/nav.sh` 18 PASS |
| 4 | The living world | **done** (8986e6d8): game time, navigation in the game, Redbrook, schedules, the caravan; people drawn with Mara's rigid model until skinning lands | `tests/world/living.sh` 11 PASS: the caravan on time over two game days; the player intercepts it on the road; residents at their places at three hours; Full equals Data low; the quest from 06:00 and 20:00; determinism |
| 5 | Animation runtime | **done** but vertex animation (excluded: below): engine/anim and skins in engine/gltf (07d790ef), compute skinning with RT and motion vectors (8758457e), the gameplay pose in the tick by level (165c3a75), people drawn skinned with foot IK and look-at (31d12d3a) | `tests/world/anim.sh`, `skin.sh` (7 of 8: its last line is the shot residual below), `anim_game.sh` 10, `anim_view.sh` 8 |
| 6 | Polish and playability | in progress: shot determinism (9023c635: the main race fixed, a residual open) | |

## Stage 0: baseline
- Built from scratch in the worktree: ctxc from the bootstrap, Box3D, meshoptimizer (`bash engine/meshopt/build_meshopt.sh`, which run.sh does not call), shaders, derived textures, the game.
- `run_all.sh`: 61 PASS, 1 FAIL. The failure is `game_tests::every_model_is_named_and_every_named_node_exists`: `cabin.glb` is in `content/models/` and no mesh record names it (the game draws `cabin_arcform.glb` since 42966794).
- **Fix:** `content/models/cabin.glb` removed; `assets_src/build_assets.sh` no longer builds it (`cabin.py` stays: the shape the Arcform cabin was fitted to). Data tests: 81 run, 81 passed.
- `tests/run_all.sh` now ends by calling `tests/run_world.sh`, which runs every `tests/world/<topic>.sh` (WORLD_DESIGN.md, Tests).

## Decisions
- **World terrain is derived data**, not committed PNGs. Why: 256 cells are 85 MB of PNG that nothing hand-edits; the terrain tool's command list and the road records are the source.
- **Entities are never streamed**; terrain, scatter, collision, nav tiles, models and textures are. Why: Data-level simulation needs every actor's row everywhere.
- **Async reads: a worker thread, not IoRing** (engine/stream/README.md). Why: with the file in the Windows cache IoRing's submit call blocks 9 to 11 ms, like a synchronous read; a worker's submit costs 4 to 8 us; std's tasks check the memory lending. IoRing would pay only for unbuffered reads of 4 KiB-aligned archives.
- **Far terrain: skirts and CPU quadtree selection**, not CDLOD morphing on a GPU quadtree. Why: plain geometry is replayable by the resolve, motion vectors and BLAS builds; selection costs 3 us.
- **Renderer table space is reused through free lists**, not compaction. Why: meshlets and RT indices hold global vertex indices; compaction would rewrite them and rebuild BLASes.
- **Navmesh generator: our own span-based one**, not a Recast port (engine/nav/README.md). Why: exact shape spans and clearance, heights from the ground itself, a tenth of Recast's size, multi-floor columns for the mine's roof and the cabin's door.
- **The collision ring is 3x3 cells around the physics origin cell.** Why: the origin is saved data, so the ring depends on simulation state alone and a load rebuilds the same ring; the origin shift's 16 m margin is its hysteresis.
- **LODs are derived by the simplifier, never modelled** (assets_src/PIPELINE.md). Why: one source to edit.
- **World tests are one file per topic** (`tests/world/*.sh`). Why: parallel agents each own a file; `run_all.sh` was one 1151-line file every agent edited (FRICTION 272).

## Metrics
### Stage 1 parts (each measured by its own test file)
- **Terrain:** 256 cells, 341 quadtree node tiles, 1279 KTX2 files, 191.8 MB; full build 13 s, 37 ms up to date; heights 12.6 to 332.4 m stored over 0..384 m; the valley within 3.4 mm of the committed tiles away from the new road; roads 1504 m, steepest 11.5 degrees; Redbrook 1014 m from the outpost; 16 144 scatter instances.
- **engine/stream (synthetic 16x16 world):** resident peak 47 of 48 MiB walking and at 25 m/s; at most 6.25 MB handed over per update (bound 6.29 MB); manager update with 5 000 assets 6 us; warm reads: worker 6.7 GiB/s with a 4 us submit, IoRing's submit blocks 10 ms; cold reads on this disk (G: is a hard disk) 58 to 147 MiB/s.
- **Renderer primitives (render_demo):** uploads at most 2 MiB a frame; windowed churn median 6.86 ms, worst 9.87 ms (1.44x), none over 1.75x; GPU memory back to the baseline after frees; RT depth equals raster on 100 % of pixels after churn; a 257x257 cell's meshlets build in 52 ms of CPU (off the frame); far terrain: 28 to 31 nodes drawn of 341, selection 3 us, 0 cracks with skirts (30 and 8 without), pop worst 0.004 % of pixels.
- **The game streamed, headless (`streaming.sh`):** start-up 135 ms (records 32, terrain store 19, physics ring 83); ring 3x3 cells in physics, tiles held for 5x5; per cell 198 KB of tiles and a 337 KB Box3D field; resident peak 24.6 MB under a 24 MiB budget over a 15 473-tick walk (outpost, Redbrook, the corners, back; the quest completes after); a tick's own work at most 0.37 ms walking, 0.76 ms running, 0.68 ms at 30 m/s (limit 8); stream waits 0 at every speed, 4 for teleports to the corners; whole headless ticks block up to 51 ms on the builder thread (headless ticks outrun it: the windowed figure is measured with the view); dumps identical under sync, async and 3 scrambled read orders; heap after a load at the same place +1.1 %.
- **Navigation (`nav.sh`):** 223 ms a tile, 11.5 s for 256 tiles on 8 workers, 0.85 s up to date; 1712 rectangles and 94 KB a tile, 24 MB in all; the outpost to Redbrook 1063 m (road records 1045 m), coarse route 243 us; a path across the world in one A* 4 ms, near 0.09 ms; 2000 snapped points all on walkable ground, clearance at least 0.355 m; a ring of 25 tiles 3.1 MB.
- **Simulation levels (`levels.sh`):** thresholds up at 200, 80, 30 m and down at 40, 100, 240 m; changes within 0.23 m of them; pacing across a threshold 1 change (margin 0: 10); relevance over 5 041 actors 104 us a tick (1 280 us without the far-cell skip); 200 walkers a tick: full 0.215 ms, coarse 0.161, data_high 0.089, data_low 0.083; Data high and low 0.36 mm from Full after a minute; promoted actors 0.0000 m off the ground (0.07 m without the snap); the proxy of a Data-high actor hit at 139 m; 500 dormant actors 9 us a tick, rows unchanged over 10 000 ticks; volume query 0.65 us indexed, 84 us scanned (2 000 volumes); a Data-high mover drawn windowed steps 9.72 mm a frame, 0 of 719 frames uneven (718 when drawn at its raw Transforms).
- **The living world (`living.sh`):** the caravan's road legs 462.8 m and 583.5 m at 1.4 m/s; arrivals 0.2 to 0.5 game minutes off the timetable (tolerance 1); Data low for 86 % of the way; at the interception 0.000 m off its route, feet 0.0000 m off the ground, hit by the sight ray at 154 m before it has a body, and it arrives on the same tick as undisturbed; 22 arrivals in a day identical at Full and at Data low; a tick with the whole population at Data low 0.023 ms; 28 paths planned, a nav tile read in 0.16 ms. Timetable: outpost 06:00, crossroads 11:31 to 11:45, Redbrook 18:42; back next day 06:00, crossroads 12:57 to 13:40, outpost 19:11.
- **The view, windowed (`view_stream.sh`):** 1280x720 over 26 500 frames on the road run and the fast traversal: median frame 6.99 ms; worst frames 15 to 22 ms, one of 28 ms (a 14 MB near terrain mesh placed on the frame thread) and one of 53 ms (a draw_frame stall): being fixed; simulation ticks blocked on the builder thread: 0 of 11 047 (headless the same code blocks up to 51 ms because ticks outrun the worker); terrain GPU residency peak 268 434 979 of 268 435 456 bytes; a node not ready draws its coarser parent: 0 holes after start-up.
- **Skinning (`skin.sh`, render_demo):** 100 figures of 9 436 triangles: skin pass 0.056 ms of GPU, BLAS refits 0.14 ms (12 nearest every frame, 4 of the rest by turns), 58 MB of BLAS, a 64 MB skinned vertex buffer; skinned against a CPU-skinned copy 0.003 % of pixels; RT depth 99.997 %.
- **People in the game (`anim_game.sh`, `anim_view.sh`):** 20 skinned people; the view's animation work 130 us a frame; skin 0.018 to 0.034 ms and skin_blas 0.15 to 0.25 ms of GPU at Redbrook; phase x stride equals the distance walked within 0.03 %; ankles 0.0000 m off the sloped road; the planted foot slides 0.035 m/s; the gameplay pose of 200 walkers 124 us a tick at Full, 38 at Coarse, 10 at Data low; rig data 131 KB.
- **Shot determinism (`gi_det.sh`):** after the upload-race fix most runs are pixel-identical; residual up to 10 levels on at most 0.15 % of pixels (7 levels on 0.065 % with the GPU free); before the fix every pair of runs differed on 0.2 to 4 %.
- **Animation package (`anim.sh`):** gameplay pose (18 bones) 0.93 us an actor a tick, visual pose (27 bones, foot IK, look-at) 3.05 us a frame; clips 99 KB uncompressed, pose state 804 bytes an actor; inertialized transition jumps at most 5.65 cm a tick (a plain switch 35 cm); feet within 1 cm of sloped and stepped ground (3 to 12 cm without IK); planted-foot slide at most 0.021 m/s at 1.0 to 2.0 m/s (0.2 to 0.8 without rate matching); 10 000 ticks byte-identical with and without the visual pose.
- **Art (`art.sh`):** 16 models approved, 111 684 triangles, in 1 or 2 review rounds each; 4 skinned NPCs on the shared 27-bone skeleton; 36 validated in-game review shots.
- **Assets (`assets.sh`):** 19 models, 77 694 triangles, 3 rig files: 0 errors, 9 known defects listed, 4 named exceptions; 19 known-bad controls each fail with their own rule.
### Stage sites (for GAME.md)
- Outpost (0,0) (40,30) z 13.73; pass (1,0) (0,78); waystone (1,0) (102,78) z 42.98; crossroads (3,2) (36,2) z 37.95; watchtower (4,3) (76,108) z 67.70; Redbrook (5,5) (112,112) z 39.26, pad radius 34 m; quarry (4,-2) (91,98) z 78.68 by the branch road.

## What's next
- Stage 1: the 16×16-cell terrain (derived), `engine/stream` (async reads, residency), renderer streaming primitives; then the game switched to the streamed world.

## Exclusions (each with its reason)
- **Vertex animation and impostors for distant actors** (PLAN, Animation): not built. Reason: measured, the visual pose costs 3 to 8 us an actor and skinning 100 figures 0.056 ms of GPU, so far actors are skinned like near ones up to a cap of 64; the slice has 20 people.
- **IoRing, io_uring, dispatch_io:** not used. Reason: measured, IoRing's submit blocks on cached files; a worker thread behind the same seam serves every platform; this build runs on Windows.
- **CDLOD morphing on a GPU quadtree:** replaced by skirts and CPU selection (Decisions).
- **The sky following the game clock:** not built. Reason: every render test's reference assumes the fixed afternoon sun; a day and night look needs its own look-dev and tests.
- **Nav tiles through the stream manager:** they are read whole when a cell enters the ring. Reason: the stream reader keeps files open, which blocked the nav tool's rebuilds while a game ran.
- **Walkers avoiding dynamic props; pins reaching past the physics ring; in-game sleep or wait:** not built. Reason: none is needed by the slice's proofs; each is named in its topic's friction file.

## Blockers
- None.

## Plan changes proposed
- None yet.
