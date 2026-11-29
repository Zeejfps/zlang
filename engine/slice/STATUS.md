# Slice status

Design: [DESIGN.md](DESIGN.md). Friction: [FRICTION.md](FRICTION.md).

## Milestones
| # | Milestone | State | Verified by |
|---|-----------|-------|-------------|
| 1 | Toolchain: window, Vulkan, Slang shaders, screenshot PNG, headless | in progress | |
| 2 | Terrain and first-person camera, cell-local positions | not started | |
| 3 | Box3D bound: height field, character, props, fixed step + interpolation | in progress (trial) | |
| 4 | Data model, text records, world loading | in progress | |
| 5 | Gameplay: interaction, inventory, quest, volumes, dormant wake | not started | |
| 6 | Save/load as delta, headless scripted playthrough | not started | |
| 7 | Polish: lighting, fog, models, HUD, feel | not started | |

## Done and verified
- ctxc builds and runs from `kotor/tools/ctxc` (hello world).
- Slang v2026.23 downloaded; `slangc` compiles a test shader to SPIR-V and to Metal.

## Next
- Wave 1 (parallel): render core (Vulkan + screenshot), Box3D trial and binding, data model.

## Blockers
- None.
