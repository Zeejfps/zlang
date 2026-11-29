# Slice status

Design: [DESIGN.md](DESIGN.md). Friction: [FRICTION.md](FRICTION.md).

## Milestones
| # | Milestone | State | Verified by |
|---|-----------|-------|-------------|
| 1 | Toolchain: window, Vulkan, Slang shaders, screenshot PNG, headless | **done** (9f401c0f) | `engine/trials/render_demo`: headless PNG looked at; 120-frame window run exits 0 |
| 2 | Terrain and first-person camera, cell-local positions | not started | |
| 3 | Box3D bound: height field, character, props, fixed step + interpolation | in progress (trial) | |
| 4 | Data model, text records, world loading | package done (9f401c0f); game schema in progress | `engine/trials/data_demo`: 31 tests, save/load round trip |
| 5 | Gameplay: interaction, inventory, quest, volumes, dormant wake | not started | |
| 6 | Save/load as delta, headless scripted playthrough | not started | |
| 7 | Polish: lighting, fog, models, HUD, feel | not started | |

## Done and verified
- ctxc builds and runs from `kotor/tools/ctxc` (hello world).
- Slang v2026.23 downloaded; `slangc` compiles a test shader to SPIR-V and to Metal.

- Render core: Vulkan backend behind `render`, offscreen target, window present, readback PNG, Slang shaders.
- Data package: IDs, text records, tables, deltas, dump.

## Running now
- Render stage 2: sun shadows, HUD rects + text, culling.
- Box3D: build, binding, PLAN trial, `phys` seam.
- Game logic at data level: schema, content records, quest, dialogue, volumes, activation (`engine/slice/game`, `engine/trials/game_logic`).

## Next
- Shell (`engine/slice`): terrain tool + heightmaps, main loop, physics sync, render prep, headless script runner. Needs `phys`.
- Then: integration playthrough, save/load in the shell, polish.

## Blockers
- None.
