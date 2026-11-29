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

## What exists
- `engine/base`, `world`, `data`, `phys`, `platform`, `vk`, `render`, `render_vk`, `shaders`: the engine packages.
- `engine/slice`: the game (`game/` logic, `terrain/`, `view/`, `app/` shell, `content/` records, `tests/`).
- `engine/trials/*`: one small program per package, each a proof.
- `engine/third_party`: Box3D 042be58 (committed, one local patch), font8x8 (committed), Slang v2026.23 (ignored). Versions in `third_party/VERSIONS.md`.

## Open
- Nobody has played it by hand: mouse feel, pacing of the walk to the mine, readability of the HUD in motion are unjudged.
- Cross-platform determinism is unverified (one machine; libm in the tick).
- Box3D carries one local patch (seamless height fields between cells); re-apply on update.
- The renderer is forward-shaded. The plan's visibility buffer, GI and ray tracing are excluded (reason: time).
- Remaining holes against PLAN.md: CONFORMANCE.md.

## Blockers
- None.
