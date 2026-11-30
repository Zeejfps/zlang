# Living world: status

The overnight build on branch `living-world` (from `game_engine` at 97156a65). Contract: [WORLD_DESIGN.md](WORLD_DESIGN.md). Plan: [../PLAN.md](../PLAN.md). The slice it extends: [STATUS.md](STATUS.md).

## Stages
| # | Stage | State | Verified by |
|---|-------|-------|-------------|
| 0 | Baseline in the worktree | **done** | `bash engine/slice/tests/run_all.sh`: 61 PASS, 1 FAIL ("data tests": the unreferenced `content/models/cabin.glb`, from before this branch); fixed by removing the file: data tests 81 of 81 |
| 1 | A bigger world and streaming | in progress | |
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
- **World tests are one file per topic** (`tests/world/*.sh`). Why: parallel agents each own a file; `run_all.sh` was one 1151-line file every agent edited (FRICTION 272).

## Metrics
- Filled per stage.

## What's next
- Stage 1: the 16×16-cell terrain (derived), `engine/stream` (async reads, residency), renderer streaming primitives; then the game switched to the streamed world.

## Blockers
- None.

## Plan changes proposed
- None yet.
