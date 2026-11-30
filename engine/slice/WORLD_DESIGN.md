# Living world: design contract

The "living world" build on branch `living-world` extends The Lost Lantern ([DESIGN.md](DESIGN.md), [GAME.md](GAME.md)) from a 2×2-cell valley to a streamed 16×16-cell world. Every agent reads DESIGN.md first, then this file, then the PLAN sections its brief names. Status and metrics: [WORLD_STATUS.md](WORLD_STATUS.md).
Doc style: PLAN.md's (bullets, one idea per line, decisions carry a `Why:`).

## The world
- Worldspace `valley` grows to **16×16 cells**: `cx, cy ∈ [−8, 7]`, 2048 m × 2048 m. The old valley stays at cells (−1..0, −1..0); every existing placement keeps its coordinates.
- **The valley opens:** a pass through its rim, where a **road** leaves toward a second settlement, **Redbrook**, at least 1 km from the outpost in a straight line.
- **World terrain is derived data.** The terrain tool's command list is the source (PLAN's edit layer, as code); its output lives in the derived cache `engine/slice/out/derived/terrain/` (git-ignored), rebuilt when the tool or its inputs change. Why: 256 cells of PNG are 85 MB; nothing hand-edits them.
- **Quadtree node tiles** (PLAN, Terrain): level 0 = one cell (0.5 m samples), each level up doubles the side; the top level is the whole world. Each node tile is one streamed asset. Coarse levels stay resident.
- **Game time:** 60 ticks a second; **1 game minute = 1 second** (a game day is 24 real minutes). `Clock.tick` stays the only clock.

## Streaming (PLAN: Assets, Physics and data)
- **Entities are never streamed.** Every authored record is loaded at start; the tables are the truth for the whole world at every simulation level. What streams: terrain tiles, scatter, collision, navmesh tiles, models, textures.
- **`engine/stream`** (namespace `stream`): the async read seam, the residency manager, cell manifests. Imports std only; knows nothing of physics, render or the game.
- **Two kinds of resident data, two rules:**
  - **Simulation data** (collision heights, statics, scatter, navmesh tiles): a ring of cells around the player, decided by simulation state alone. When a tick needs a cell that isn't in memory, the tick **waits** for the read (counted and logged as a `stream wait`). Never skipped, never run without.
  - **Render data** (meshes, textures, BLAS): arrives when it arrives; drawn at the best detail resident. Never read by simulation.
- **Determinism:** two runs of one script give identical dumps, whatever the I/O timing. Headless dumps are equal with and without a renderer. A test injects read delays and compares dumps.
- **Budget:** each residency manager has a byte budget; resident bytes over time are a measured curve (`--stream-trace FILE`).

## Simulation levels (PLAN: Simulation levels, Activation)
- A `Level` component per simulated actor: `full`, `coarse`, `data_high`, `data_low`. Changes are events in the log: `tick N: level #id name data_high -> coarse`.
- Relevance reads simulation state only (positions, the player's look in data, volumes). Never GPU results, never I/O state.

## Navigation (PLAN: Navigation)
- **`engine/nav`** (namespace `nav`): navmesh tiles from collision, the cell graph, the world graph, HPA*. Imports `world`, `math`, std. Navmesh tiles and the cell graph are derived data; roads and settlements are authored records.

## Animation (PLAN: Animation)
- **`engine/anim`** (namespace `anim`): skeletons, clips, state machines, the gameplay pose. Imports `math`, std. The visual pose and skinning sit on the render side.

## Tests
- World tests live in `engine/slice/tests/world/<topic>.sh`, one file per agent topic; `engine/slice/tests/run_world.sh` (the manager's) runs them all and `run_all.sh` calls it. Each prints `PASS name (numbers)` or `FAIL name (log)` per line and exits non-zero on a failure, honours `SLICE_EXE` and `SLICE_LOGS`, and writes its shots under `engine/slice/out/<topic>/`.
- Agents never edit `tests/run_all.sh`. Only the manager runs the whole suite: agents run their own topic file and the lines they may have changed.
- PLAN's Testing rules hold for every new line: validation on (0 errors, 0 warnings) where it draws; a control on a known-bad input that must fail, run every time; streaming and temporal behaviour measured in motion; rendering never changes a dump.

## Rules for every agent (additions to DESIGN.md's)
- **Worktree:** `G:\Dev\zlang-world` only. Never touch `G:\Dev\zlang`, another worktree or branch. No `git add`, `commit`, `stash`, `checkout`, `reset`: the manager commits.
- **Own exe and logs:** `SLICE_EXE=engine/slice/out/<topic>/slice.exe SLICE_LOGS=engine/slice/out/<topic>/tests` on every run (README.md, Build and run).
- **Keep the tree compiling.** Others build the same checkout: finish a file in a state that passes `kotor/tools/ctxc check engine/slice` before starting the next. If another agent's files break your build, wait a few minutes and retry; don't edit them.
- **No compiler or std changes** (`ctxlang/` is read-only on this branch). Work around the problem and log it. If truly blocking, stop that part and report exactly what the language needs, with a minimal repro.
- **Don't edit `engine/PLAN.md`.** A plan change goes to your friction file, marked **Plan change proposed**, with the reason.
- **Friction:** `engine/slice/friction/world_<topic>.md`, DESIGN.md's entry form.
- **Names:** functions are verbs. Never "v1", "for now", "later": solve it, or name the exclusion with its reason.
- **Docs you own:** a README beside new packages (API, decisions with `Why:`, measured numbers). Don't edit `WORLD_STATUS.md`, `README.md`, `CONFORMANCE.md`, `GAME.md`, `FRICTION.md`: report what should change.
- **Report:** under 300 words: what was built, the exact commands that prove the acceptance check, measured numbers, what is left out and why.
