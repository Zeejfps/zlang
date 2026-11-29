# Slice status

Design: [DESIGN.md](DESIGN.md). Game spec: [GAME.md](GAME.md). Friction: [FRICTION.md](FRICTION.md) and `friction/*.md`.

## Milestones
| # | Milestone | State | Verified by |
|---|-----------|-------|-------------|
| 1 | Toolchain: window, Vulkan, Slang shaders, screenshot PNG, headless | **done** (9f401c0f, 063b97e1, e8d89a34) | `engine/trials/render_demo`: PNGs looked at; windowed, minimize, fullscreen runs exit 0 |
| 2 | Terrain and first-person camera, cell-local positions | **done** (b8ad2c03, 6b65b513) | `engine/trials/terrain_view`: 57 tests, PNGs; playthrough crosses a cell border |
| 3 | Box3D bound: height field, character, props, fixed step + interpolation | **done** (44d01f98, 6b65b513) | `engine/trials/box3d`: ALL PASS; `tests/run_all.sh`: props, feel |
| 4 | Data model, text records, world loading | **done** (9f401c0f, 6b6ef5e5) | `engine/trials/data_demo`; `engine/trials/game_logic` |
| 5 | Gameplay: interaction, inventory, quest, volumes, dormant wake | **done** (6b6ef5e5, 6b65b513) | `tests/playthrough.script` with real physics, exit 0 |
| 6 | Save/load as delta, headless scripted playthrough | **done** (6b65b513) | `tests/run_all.sh`: playthrough, saveload, state, determinism PASS |
| 7 | Polish: lighting, fog, models, HUD, feel | view polish **done** (937e60e7, 49ac9577); robustness pass in progress | `engine/trials/view_demo`: 11 PNGs looked at |

## Done and verified
- Render: Vulkan behind `render`; offscreen target, window present, readback PNG; sun shadows (2 cascades), fog, sky, point lights, emissive glow, HUD rects + bitmap text. Shaders in Slang.
- Data: 64-bit IDs (authored / runtime), text records, tables, deltas, tombstones, dump.
- Physics: Box3D 042be58 built with gcc, bound directly; `phys` seam with cell-local positions, origin shift, character controller. Trial: no dealbreaker (`engine/phys/BOX3D_TRIAL.md`).
- Terrain: four cells, 16-bit PNG heightmaps + material maps from a terrain tool; sampling; deterministic scatter.
- Game logic: components, content records, quest, dialogue, volumes (Interior, Trigger, Territory), one-way activation, HUD model, save = delta.

## Running now
- Shell final pass: renderer pacing/fullscreen/focus wiring, the audit's fixes (CONFORMANCE.md), mine dressing collision, Mara facing the player, soak and fuzz tests, a windowed scripted playthrough.

## Next
- Verify the final pass; top up FRICTION.md (render 15-21, shell); final commit.

## Blockers
- None.
