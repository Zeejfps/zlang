# Living world: status

The overnight build on branch `living-world` (from `game_engine` at 97156a65). Contract: [WORLD_DESIGN.md](WORLD_DESIGN.md). Plan: [../PLAN.md](../PLAN.md). The slice it extends: [STATUS.md](STATUS.md).

## Stages
| # | Stage | State | Verified by |
|---|-------|-------|-------------|
| 0 | Baseline in the worktree | **done** | `bash engine/slice/tests/run_all.sh`: 61 PASS, 1 FAIL ("data tests": the unreferenced `content/models/cabin.glb`, from before this branch); fixed by removing the file: data tests 81 of 81 |
| 1 | A bigger world and streaming | in progress: terrain (312e4c6a), engine/stream (a9ff9101), renderer primitives (3961927d) verified; the game's switch to the streamed world running | `tests/world/terrain.sh` 13 PASS, `stream.sh` 8 PASS, `render_stream.sh` 6 PASS (its 7th, the game smoke, reruns once the game builds again) |
| 2 | Simulation levels and activation | not started | |
| 3 | Navigation | not started | |
| 4 | The living world | not started | |
| 5 | Animation runtime | not started | |
| 6 | Polish and playability | not started | |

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
- **World tests are one file per topic** (`tests/world/*.sh`). Why: parallel agents each own a file; `run_all.sh` was one 1151-line file every agent edited (FRICTION 272).

## Metrics
### Stage 1 parts (each measured by its own test file)
- **Terrain:** 256 cells, 341 quadtree node tiles, 1279 KTX2 files, 191.8 MB; full build 13 s, 37 ms up to date; heights 12.6 to 332.4 m stored over 0..384 m; the valley within 3.4 mm of the committed tiles away from the new road; roads 1504 m, steepest 11.5 degrees; Redbrook 1014 m from the outpost; 16 144 scatter instances.
- **engine/stream (synthetic 16x16 world):** resident peak 47 of 48 MiB walking and at 25 m/s; at most 6.25 MB handed over per update (bound 6.29 MB); manager update with 5 000 assets 6 us; warm reads: worker 6.7 GiB/s with a 4 us submit, IoRing's submit blocks 10 ms; cold reads on this disk (G: is a hard disk) 58 to 147 MiB/s.
- **Renderer primitives (render_demo):** uploads at most 2 MiB a frame; windowed churn median 6.86 ms, worst 9.87 ms (1.44x), none over 1.75x; GPU memory back to the baseline after frees; RT depth equals raster on 100 % of pixels after churn; a 257x257 cell's meshlets build in 52 ms of CPU (off the frame); far terrain: 28 to 31 nodes drawn of 341, selection 3 us, 0 cracks with skirts (30 and 8 without), pop worst 0.004 % of pixels.
### Stage sites (for GAME.md)
- Outpost (0,0) (40,30) z 13.73; pass (1,0) (0,78); waystone (1,0) (102,78) z 42.98; crossroads (3,2) (36,2) z 37.95; watchtower (4,3) (76,108) z 67.70; Redbrook (5,5) (112,112) z 39.26, pad radius 34 m; quarry (4,-2) (91,98) z 78.68 by the branch road.

## What's next
- Stage 1: the 16×16-cell terrain (derived), `engine/stream` (async reads, residency), renderer streaming primitives; then the game switched to the streamed world.

## Blockers
- None.

## Plan changes proposed
- None yet.
