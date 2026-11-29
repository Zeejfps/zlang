# Slice status

Design: [DESIGN.md](DESIGN.md). Game spec: [GAME.md](GAME.md). Friction: [FRICTION.md](FRICTION.md) and `friction/*.md`.

## Milestones
| # | Milestone | State | Verified by |
|---|-----------|-------|-------------|
| 1 | Toolchain: window, Vulkan, Slang shaders, screenshot PNG, headless | **done** (9f401c0f, 063b97e1) | `engine/trials/render_demo`: PNGs looked at; 120-frame window run exits 0 |
| 2 | Terrain and first-person camera, cell-local positions | terrain **done** (b8ad2c03); camera in the shell, in progress | `engine/trials/terrain_view`: 57 tests, overview/start/mine PNGs looked at |
| 3 | Box3D bound: height field, character, props, fixed step + interpolation | binding, trial and seam **done** (44d01f98); sync in the shell, in progress | `engine/trials/box3d`: 33/33 PASS |
| 4 | Data model, text records, world loading | **done** (9f401c0f, 6b6ef5e5) | `engine/trials/data_demo`: tests + save/load round trip |
| 5 | Gameplay: interaction, inventory, quest, volumes, dormant wake | data level **done** (6b6ef5e5); with real physics, in progress | `engine/trials/game_logic`: both quest routes, 60 tests |
| 6 | Save/load as delta, headless scripted playthrough | data level **done**; shell playthrough in progress | |
| 7 | Polish: lighting, fog, models, HUD, feel | in progress (view layer) | |

## Done and verified
- Render: Vulkan behind `render`; offscreen target, window present, readback PNG; sun shadows (2 cascades), fog, sky, point lights, emissive glow, HUD rects + bitmap text. Shaders in Slang.
- Data: 64-bit IDs (authored / runtime), text records, tables, deltas, tombstones, dump.
- Physics: Box3D 042be58 built with gcc, bound directly; `phys` seam with cell-local positions, origin shift, character controller. Trial: no dealbreaker (`engine/phys/BOX3D_TRIAL.md`).
- Terrain: four cells, 16-bit PNG heightmaps + material maps from a terrain tool; sampling; deterministic scatter.
- Game logic: components, content records, quest, dialogue, volumes (Interior, Trigger, Territory), one-way activation, HUD model, save = delta.

## Running now
- Shell (`engine/slice` main, `app/`): loop, physics sync, origin shift, script runner, playthrough tests, README.
- View (`engine/slice/view`): render prep from data, interpolation, lights, interior blend, HUD layout.

## Next
- Verify the playthrough headless and in a window; look at every shot.
- Polish pass from the screenshots; merge `friction/*.md` into FRICTION.md; final commit.

## Blockers
- None.
