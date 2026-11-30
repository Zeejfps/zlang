# Friction: the terrain flickered at 1080p, and the start took 28 s (topic `flicker`)

## State (kept current)
- Done: the planned selection (`render/terrain_lod.ctx`: `plan_terrain_nodes`, `select_planned_nodes`), the view's flicker guard (`view/stream_update.ctx`: holds, slots, the near ring's centre, the start), `--view-guard on|off`, the error target at 720 lines, the view budget 384 MiB, `tests/world/flicker.sh` (windowed at 1920x1080 and 2560x1440).
- Numbers (RTX 4090, windowed, `flicker.sh`): before (`--view-guard off` at the old 288 MiB), at 1920x1080 on the flicker tour: 85 085 loads, 84 550 evictions, 5 757 over-budget reports, 63 752 flips, 10 563 evictions of a node the frame drew or split through; standing still alone 13 977 loads and 13 994 evictions; the start 4 000 frames and 29.6 s (the user's own run: 83 105 loads, 82 562 evictions, 6 880 reports, 27.8 s). After, at 1080 and 1440, the tour and the road: 0 flips, 0 such evictions, 0 over-budget reports; standing still and turning 0 level changes, 0 loads, 0 evictions; at most 5 cells and 1 node changed a frame; playable 1.8 s after the program's start.

## Entries

### 1. The view's terrain thrashed at 1920x1080: its held set grew with the output's height past a budget tuned at 1280x720
- **Area:** plan (Terrain LOD, Assets: residency).
- **What happened:** the user played at 1920x1080 and the terrain flickered between high and low resolution all the time; the run's line: 83 105 loads, 82 562 evictions, 6 880 over-budget reports, the start never whole (4 000 frames, 27.8 s). Reproduced headless and windowed. The cause, measured, in two parts:
  - The selection's screen-space error is in pixels of the output, so the nodes wanted grow with its height (about with its square): at 720 lines 145 nodes drawn and a held set of 245 MB, the 256 MiB budget full with nothing spare (it was tuned there); at 1080 the plan wanted more than the budget.
  - The selection splits a node only when its four children are ready, so every node it splits through must stay resident; the view held only what it drew (and, near the budget, not the drawn nodes' ancestors: `tight`), and never the level-1 node all of whose cells are near cells (it is neither drawn nor an ancestor of a drawn node). Over the budget those were evicted, the coarse parent drew again over the near cells (the near terrain's textures swapped for a level-2 node's far colour), its children were wanted again, loaded, split, and evicted again. 10 563 evictions of a node the frame drew or split through, 63 752 flips on the flicker tour.
- **Fix or workaround:** the planned selection (`render/terrain_lod.ctx`): a plan from the eye alone, within a count of node slots fitted to the budget (`find_plan_slots`: stated unit costs, so the plan is a function of the eye), hysteresis (a planned split merges below 0.75 of the threshold), the walk drawing it as far as it is ready (a merge keeps the children until the parent is back; at most 4 nodes switch a frame); the view holds the plan and everything the walk drew or split through; a node the manager evicted this frame isn't drawn (its state checked). The error target is 1 px at 720 lines at every output size (`ERROR_LINES`), and the view budget 384 MiB (terrain 352): the 720-line plan (164 slots, about 234 MiB) has a fifth of its slots spare. `--view-guard off` keeps the old selection and holds: the flicker check's control.
- **Suggested real fix:** none beyond this. Every streaming test ran at 1280x720; tests must run at the sizes people play at (`flicker.sh` runs 1080 and 1440).
- Source: this topic.

### 2. Back and forth over a cell border swapped three cells' detail each crossing
- **Area:** plan (Terrain LOD: the near terrain).
- **What happened:** with the guard, standing, turning and walking had 0 flips, but walking back and forth over the cell border x = 0 flipped 6 cells a crossing: the near ring (3 x 3 cells at full detail) followed the camera's cell exactly, so three cells swapped between the near terrain's textures and their far colour at each crossing.
- **Fix or workaround:** the near ring's centre follows the camera's cell only once the eye is 16 m past the centre cell's border (`update_near_centre`); at once after a cut and for a shot (the shot rule). The cells it keeps drawn are within the kept cells' 32 m margin, so their meshes exist; the scatter groups' detail follows the same centre.
- **Then the road:** at 30 m/s past a cell's corner, a cell entered the centre's ring and left it 1.3 s later (2 flips on the road at both sizes). A cell drawn by the near terrain now stays drawn while it is kept (within the 32 m margin: `is_near_held_on`), so it leaves by the margin, not by the ring it entered by; under budget pressure `free_kept_near_cells` may still free it (one step to its far node, never back). One flip was left on one of two runs: a cell the road passes by its corner at 30 m/s came to full detail and left it 239 frames and 50 m later, a transition and not a flicker; the metric's flip now needs the eye within 32 m of where it was at the first change too (`FLIP_REACH`), which standing, turning and back-and-forth all are.
- **Suggested real fix:** none.
- Source: this topic.

### 3. The start waited for the whole view, and windowed it counts frames at the display's rate
- **Area:** plan (Assets: streaming at start).
- **What happened:** the start drew frames until the whole view had streamed in (`settle_view_stream`, at most 4 000 frames). Windowed, each frame waits for a vblank; at 1080 the view never settled (entry 1), so the start ran its 4 000 frames: 27.8 s.
- **Fix or workaround:** the start waits for what the player stands in: the near cells drawn, the near ring's scatter and statics, nothing drawn missing (the kept levels at least) (`settle_view_start`); the far terrain refines during play. Playable after 1.0 s of view (1.8 s from the program's start) at 1080 and 1440; the view whole at about 1.8 s of view. Guard off keeps the old start (the control: 29.6 s).
- **Suggested real fix:** none.
- Source: this topic.

### 4. Backslashes in heredocs, again
- **Area:** toolchain.
- **What happened:** Python edits sent through the Bash tool's heredoc (`<<'PYEOF'`) turned `\\n` into a newline in two `@fmt` strings (FRICTION 18, 430 again).
- **Fix or workaround:** edit scripts written as files, then run; the two lines fixed by hand.
- **And:** editing `flicker.sh` while a run of it was going broke that run halfway (`syntax error near unexpected token`): bash reads a script as it runs it. Copy a test script before running it when you'll edit it meanwhile.
- **Suggested real fix:** none for the engine.
- Source: this topic.

### 5. A unit's GPU cost is two numbers: as built and after compaction
- **Area:** plan (Assets: budgets).
- **What happened:** a node's mesh is accounted at its BLAS's build size (1.04 MiB with the far colour) until the BLAS is compacted a few frames later (0.69 MiB). The plan's costs must be stated (a measured running cost would make the plan, and shots, depend on what loaded before), and the as-built cost would waste a third of the budget.
- **Fix or workaround:** `NODE_COST` is the compacted cost (0.75 MiB), `PLAN_HEADROOM` (32 MiB) covers nodes not compacted yet (the start's peak is 12 MB over its steady held set), and a unit over its as-built bound is counted (`cost_overruns`, 0 required).
- **Suggested real fix:** `render::find_mesh_bytes` could report the compacted size it will have (the build gives a bound), or the renderer could say whether a mesh's BLAS is compacted yet.
- Source: this topic.

### 6. A bigger budget broke two of view_stream.sh's checks that assumed the cache was full from the start
- **Area:** plan (Testing).
- **What happened:** with the terrain's budget at 352 MiB, `view_stream road`'s leak check (the GPU total back at the outpost within 2 % of the start's) saw 305 MB grow to 325 MB, and `view_stream road controls`' eviction-off run peaked at 336 MB, under the new budget. Neither was a leak or a working control: at 256 MiB the cache was full when the start was primed, so it couldn't grow; at 352 it fills during the road, by design, and the shots' sites want less than 352.
- **Fix or workaround:** the leak check compares the GPU total less the view's cache (its manager's resident bytes nobody holds: 305 MB at the start, 271 MB at the end); the eviction-off control runs at the old 288 MiB, under which the sites don't fit.
- **Also seen that day:** windowed frame-time lines at their 2x-the-median limit failed by a hair (worst 14.2 and 14.8 ms against 14.0): scattered frames of two vblanks with nothing slow in them. The road run back to back with the guard and with the old behaviour (`--view-guard off`, 288 MiB) measured the same (worst 13.8 against 14.0 ms, 16 against 21 frames over 1.5x): the machine's, not the change's.
- **Suggested real fix:** a leak check measures what is held, not what is resident; a control's input is chosen to fail by a margin that a budget change can't erase (state it beside the control).
- Source: this topic.
