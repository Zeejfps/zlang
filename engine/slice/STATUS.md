# Slice status

Design: [DESIGN.md](DESIGN.md). Game spec: [GAME.md](GAME.md). How to run: [README.md](README.md). Audit against the plan: [CONFORMANCE.md](CONFORMANCE.md). Friction: [FRICTION.md](FRICTION.md).

## State
- **Done.** The game runs in a window and headless; the quest completes start to finish; every test passes.
- **Not done by anyone:** playing it by hand. The build ran unattended. Feel is measured, not judged (README, Measured).

## Milestones
| # | Milestone | State | Verified by |
|---|-----------|-------|-------------|
| 1 | Toolchain: window, Vulkan, Slang shaders, screenshot PNG, headless | **done** (9f401c0f, 063b97e1, e8d89a34) | `engine/trials/render_demo`: PNGs looked at; windowed, minimize, fullscreen runs exit 0 |
| 2 | Terrain and first-person camera, cell-local positions | **done** (b8ad2c03, 6b65b513) | `engine/trials/terrain_view`: 57 tests, PNGs; the playthrough crosses a cell border |
| 3 | Box3D bound: height field, character, props, fixed step + interpolation | **done** (44d01f98, 6b65b513) | `engine/trials/box3d`: ALL PASS; `tests/run_all.sh`: props, feel |
| 4 | Data model, text records, world loading | **done** (9f401c0f, 6b6ef5e5) | `engine/trials/data_demo`; `engine/trials/game_logic`: 70 tests |
| 5 | Gameplay: interaction, inventory, quest, volumes, dormant wake | **done** (6b6ef5e5, 6b65b513) | `tests/playthrough.script` with real physics; `places.script` |
| 6 | Save/load as delta, headless scripted playthrough | **done** (6b65b513, a7e50151, ef283abb) | `tests/run_all.sh`: playthrough, saveload, bark_after_load, state, stale, determinism |
| 7 | Polish: lighting, fog, models, HUD, feel | **done** (937e60e7, 49ac9577, a7e50151, ef283abb) | `engine/trials/view_demo`: 11 PNGs looked at; `run_all.sh`: soak, windowed playthrough, smoothness |

## Verified at the last commit
- `bash engine/slice/tests/run_all.sh`: 17 lines, all PASS.
  - 5 layer builds (each package's trial builds without the others).
  - playthrough, props, saveload, bark_after_load, state, places, feel, soak (157 620 ticks), stale.
  - determinism: two playthroughs, 186 dump lines identical.
  - windowed playthrough: the quest in a real window; final dump equals the headless run's.
  - smoothness: walk, turn, walk + turn in a real window; no uneven frame.
- `bash engine/slice/run.sh --frames 600`: average 6.94 ms (the display's 144 Hz), max 8.6 ms, no frame over 1.5× the average.
- Trials: `render_demo`, `data_demo`, `box3d` (ALL PASS), `terrain_view`, `game_logic` (both quest routes), `view_demo`.
- The 17 lines above are the forward-era suite (RENDER_STATUS.md, step 0). The render steps added lines to the same `run_all.sh`: 20 PASS at step 1, 28 at step 2, 31 under validation at step 3a; later totals are not recorded there.
- The render pipeline, per step: [RENDER_STATUS.md](RENDER_STATUS.md), Steps. Among its checks: models load 18 of 18 with 0 missing materials (3b); RT depth equals raster depth on 100.000 % of compared pixels (4); a sealed room in sun 0 inside against 0.82 outside, furnace 0.6 % off (5); no seam at a cell border (7b). Its playthrough's dumps equalled the forward renderer's while that existed (3b, 7b).
- The forward renderer's removal, step 1 (f85ab895): the game and the trials draw with the pipeline only; `run_all.sh` 59 PASS; the ten headless dumps byte-identical to before. The tests that compared with forward have the renderer's own references (README.md, Tests). Step 2 (ea774bbc): the forward backend, its shaders, the shadow atlas and the forward-only seam items are deleted; 58 PASS and 1 FAIL, "data tests", which 42966794's unnamed `cabin.glb` fails (RENDER_STATUS.md, Forward removed).
- Components declared once (d5b73367 and 1c517764): a component is a struct with `#data::component`; `engine/data_gen` generates its codec, its table and every per-state function (game/README.md, Components are declared once). The ten headless dumps byte-identical to before; saves from before load identically; saves now carry a layout line per kind they set. `run_all.sh` 61 PASS and 1 FAIL, "data tests" (80 of 81 pass; the one failure is 42966794's unnamed `cabin.glb`, FRICTION.md 284, from before this change).
- `gltf_demo` (26 tests, ALL PASS on a Blender export), `meshlets` (ALL PASS): RENDER_STATUS.md, step 8.

## What exists
- `engine/base`, `world`, `data`, `phys`, `platform`, `vk`, `render`, `render_vk`, `shaders`: the engine packages.
- `engine/data_gen`: the components generator, a library for build programs (engine/data/README.md, Define a component); `engine/trials/component_probe`, `component_probe_control`, `data_gen_cases`: its proofs.
- `engine/render_vk/vis`, `engine/shaders/vis`: the renderer, the only one (engine/render_vk/PIPELINE.md): meshlets, two-phase GPU occlusion culling, the material library, a thin G-buffer, deferred lighting with a clustered light grid, RT sun and point-light shadows, GI (radiance cache, probe clipmaps, a probe volume per Interior, screen probes), eye adaptation, the Hillaire atmosphere, the terrain shading model, forward+ glass, the viewmodel, TAA. The forward renderer it was built beside is removed (DESIGN.md, Render seam).
- `engine/meshopt` (meshoptimizer binding), `engine/gltf` (GLB subset loader), `engine/texture` (BCn codecs, mips); `engine/base/ktx2.ctx` (KTX2 read and write).
- `engine/slice`: the game (`game/` logic, `terrain/`, `view/`, `app/` shell, `content/` records, PNGs and `models/` (18 GLBs), `assets_src/` (the Blender scripts that make them), `tests/`).
- `engine/trials/*`: one small program per package, each a proof; `texture_tool` also builds the derived textures (`engine/slice/out/derived/textures`).
- `engine/third_party`: Box3D 042be58 (committed, one local patch), font8x8 (committed), meshoptimizer 0.24 (committed sources), UnrealEngineSkyAtmosphere 183ead5 (committed, read only: the atmosphere's reference), Slang v2026.23 (ignored); KTX-Software and Zstandard from msys2. Versions in `third_party/VERSIONS.md`.

## Open
- Nobody has played it by hand: mouse feel, pacing of the walk to the mine, readability of the HUD in motion are unjudged.
- Cross-platform determinism is unverified (one machine; libm in the tick).
- Box3D carries one local patch (seamless height fields between cells); re-apply on update.
- One renderer, PLAN's pipeline (render steps 0-8 done but the upscaler: RENDER_STATUS.md, with its open issues). The upscaler is not built: the user stopped the render slice after TAA. Metal is excluded (reason: time).
- Headless shots need a GPU with ray tracing and mesh shaders (README.md, Build and run); headless runs without a shot need no GPU.
- Remaining holes against PLAN.md: CONFORMANCE.md (the living world's: its section "The living world").
- The "data tests" failure on the unnamed `content/models/cabin.glb` (42966794) is closed: the living world's stage 0 removed the file (data tests 81 of 81; WORLD_STATUS.md, Stage 0).

## Blockers
- None.

## The living world
- The build on branch `living-world` (from 97156a65) grows the valley into a streamed 16×16-cell world: derived terrain, engine/stream, the renderer's streaming and far terrain, simulation levels and activation, engine/nav, schedules and a caravan, engine/anim and skinned people. Stages, verified numbers, decisions and exclusions: [WORLD_STATUS.md](WORLD_STATUS.md); the contract: [WORLD_DESIGN.md](WORLD_DESIGN.md); how to play it and its tests: [README.md](README.md), How to play the bigger world, World tests; the audit: [CONFORMANCE.md](CONFORMANCE.md), The living world.
