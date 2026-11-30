# Friction: the view streams (topic `view_stream`)

## Hand-over status (successor's first look, 2026-11-30)
The first agent died of a full context without notes; this list is from its code and one run of
`tests/world/view_stream_shots.script` (validated: 0 errors, 0 warnings; 33 s with the build).

Works (looked at, `out/view_stream/shots/`):
- Terrain to the horizon: far quadtree nodes (levels 2 to 4 kept, 21 nodes), near 3x3 cells at full detail, skirts (75.9 m: twice the coarse levels' worst error + 1 m), the view's own `stream::Manager` (render class, 256 MiB budget) fed by `manifests.rec`; builder threads (two) for node meshes, far colours, near cells, scatter (`view/builder.ctx`).
- Scatter per cell as static groups with the cell's static entities: LOD0 within 1 cell, LOD1 at 2, LOD2 at 3, LOD3 at 4..5, half the instances at 5; model LODs by meshopt's simplifier at load (510 ms of the 622 ms load).
- Point lights within 400 m; FAR 4000 m; shots settle the stream first (`settle_view_stream`).
- Options: `--view-budget-mb --view-evict --view-inline --view-trace --upload-budget --view-near --view-skirts --view-node-stride --view-error`.

Missing against the brief:
- No `view_stream.sh`; none of the proof lines exist (shots' crack metric, budget curve and control, windowed hitches and control, pop-in in motion, camera cut, determinism, old tests).
- Over budget: peak 285.6 of 268.4 MB in the shots run (22 over-budget reports).
- "frames with a hole 107": counted during the start's priming, before the kept levels are in (the selection never draws an unready node; a hole is only possible before the roots are ready).
- Models and their textures are loaded once (not streamed, not in the view's budget); no pinning.
- Beyond 5 cells the forest is gone (half density at 5, then nothing): no impostors.
- RT scene / GI at Redbrook: shot 07 looks right; not yet checked for leaks or far shadows.
- Manager's items: render_stream.sh's last line, the budget-dependent `01_start.png`, windowed measurement, the terrain tool's 8 m seam (optional).

## Entries

### 1. The depth key from the instance row made shots depend on the streaming order
- **Area:** plan (PIPELINE.md, Frame: ties never depend on draw order).
- **What happened:** render_stream's "game shots" line (views.script twice; the playthrough windowed and headless) failed: up to 2.4 % of pixels differ by up to 12 levels. The ID pass writes depth's low 10 bits from (meshlet + 61 x row); rows come from the order static groups and frame instances arrived, which the builder threads' timing decides.
- **Fix or workaround:** the key is a hash of the instance's cell and position (`instance_info.w`, `render_vk/vis/scene.ctx` hash_instance_place) plus 61 x its mesh's triangle count (two meshes at one place: a model's lit mesh and its glow). The place alone tied coincident meshes of one entity and the visible list's atomic order picked the winner (views' `hill.png` 11.7 %).
- **Suggested real fix:** none beyond this; friction/world_render.md 6's proposal, done.

### 2. Near cells kept past the near ring were drawn: a picture depended on where the camera had been
- **Area:** plan (the shot rule).
- **What happened:** a near cell is kept (not freed) within 32 m past the near ring, so walking along a border doesn't rebuild it; it was also drawn there, so the same pose drew full detail or the far node depending on history (views' `cabin.png` after the mine).
- **Fix or workaround:** drawn only within the near ring (a pure function of the eye); kept cells wait unseen.
- **Suggested real fix:** none.

### 3. Tombstoned statics (from the art director, via the manager)
- **Area:** plan (PLAN, Saves: destroyed authored placements are tombstones).
- **What happened:** the streamed view listed static entities once, from the tables at load; a load that destroys or restores one never reached the cells' groups.
- **Fix or workaround:** the list is the baseline's static placements (`assets.ctx`, add_static_entities from `world.base`); each frame a cell's key (XOR of its live statics' IDs, `world.now`) rebuilds its group when it changes (`stream_update.ctx`, find_statics_keys).
- **Suggested real fix:** none.

## Work list (successor), in order
1. Shots depend on load order (render_stream's "game shots" line: views twice differ 1.8 % on cabin.png; the playthrough windowed vs headless 2.4 %): the depth key used the instance row. Fix: the key is a hash of the instance's place (`render_vk/vis/scene.ctx` hash_instance_place, `shaders/vis/draw.slang`). Likely also the manager's `--blas-budget 2048` 01_start.png difference.
2. Tombstoned static placements (manager, from the art director): a delta-destroyed static must not come back when its cell streams in; a view_stream.sh line with a control.
3. view_stream.sh proof lines; windowed measurement; budget overrun (285.6 of 268.4 MB).
4. Models and textures through the view's manager (or a named exclusion with numbers).

### 4. A residue of the streaming order in shots
- **Area:** plan (the shot rule).
- **What happened:** after 1 and 2, views.script twice still differs by at most 2 levels on 0.002 % of pixels (validated runs, so slower and with other timing). Not traced to its cause; the candidates left are orders the builder threads decide: static groups' rows, hence the RT scene's instance order (ray ties between coincident surfaces).
- **Fix or workaround:** render_stream's "game shots" line compares with at most 4 levels on 0.01 % of pixels.
- **Suggested real fix:** add static groups in a fixed order (by cell index, at the frame a whole ring's scatter is done), or sort the TLAS by a stable key.

### 5. The radiance cache overflowed with the world to the horizon: shots not repeatable
- **Area:** plan (the shot rule).
- **What happened:** the playthrough's first shot, the same exe and script twice without validation: 0.59 % of pixels differ (max 6), speckles over all GI-lit ground; with GI off 0.001 %. 512 K slots: 0.1 %; 1 M: 0.001 %.
- **Fix or workaround:** `GI_CACHE_SLOTS` 1 M (`render_vk/vis/gi.ctx`), about 100 MB. One sample each: confirm in run_all.
- **Suggested real fix:** cache cells sized by distance so far ground needs few entries, or far points straight to sky irradiance; a deterministic turn-away rule.

### 6. Open (not fixed): a small BLAS budget changes the start shot
- **What happened:** playthrough's `01_start.png`, default vs `--blas-budget 2048`, no validation: 5.6 % of pixels, a solid patch at the pass (the selection or a near cell differs there), speckles elsewhere; validated runs 0.044 %. Not traced (context ran out). Next step: write the view trace (`--view-trace`) of both runs and compare the last frame's nodes_drawn / near_drawn; check whether `is_mesh_traced` readiness lets the selection settle on a different cut.

## State at hand-over 2 (this agent stopped here, context nearly full)
- Done: 1-5 above; `view_stream_road.script`, `view_stream_tombstone.script/.delta`, `view_stream.sh` written (shots + cracks, near/far colour, determinism, tombstones, windowed road + controls, in motion + camera cut) but NEVER RUN: thresholds unmeasured. Run `bash engine/slice/tests/world/view_stream.sh --quick` first.
- render_stream.sh's game-shots line now has stated limits (4 levels, 0.01 %); not re-run after 5.
- Not started: models/textures through the view's manager (item 2), impostors (item 3), bench numbers, old tests (item 8), budget overshoot (peak 270-282 MB of 268 MB: confirm_resident raises `resident` after the fact; make room in confirm_resident, engine/stream/manager.ctx).

## Agent view1 (2026-11-30): proving the view (view_stream.sh run for the first time)

### 7. render_demo had no `--measure-cracks`: the shots line could not run
- **Area:** plan (test written before its tool).
- **What happened:** view_stream.sh called `render_demo --measure-cracks PNG`, which never existed (the crack count is render_demo's own far check).
- **Fix or workaround:** the game counts each albedo shot's crack pixels itself (`view::count_cracks`, render_demo's rule; `take_shot` prints `shot P: N crack pixels` when `--no-hud --debug-view albedo`).
- **Suggested real fix:** none.

### 8. Trees against the sky counted as cracks
- **Area:** plan (the crack rule assumes a bare heightfield).
- **What happened:** with skirts on, 872 "crack" pixels over 8 shots, skirts off 882: sky between needles of trees on the skyline has ground above and below.
- **Fix or workaround:** the crack shots draw without scatter (`--view-scatter off`, new option).
- **Suggested real fix:** none.

### 9. The far colour is grey where the near ground is brown (NOT fixed: brief)
- **Area:** assets (far colour).
- **What happened:** near/far line: the same ground, albedo, 40 px blocks: near vs far mean 12.4 / 13.8 levels (max 46 / 176); the control (two different places) 12.3 to 15.5: the metric can't tell them apart because the far colour is off. Waystone ground: near orange-brown dirt, far a flat grey-brown (desaturated, darker): looks like the far colour bake averages linear values or uses another palette (builder.ctx's JOB_NODE_COLOR). Also with `--view-near off` a white patch on a distant hill at the waystone (top right of `out/view1/far/waystone_ground.png`): a node drawn with a white far colour (texture freed or never set while its material still names it?).
- **Fix or workaround:** none: the near/far line fails honestly until the bake is fixed.
- **Suggested real fix:** bake far colour from the same material albedo in sRGB-correct averaging; check node materials after a far-texture eviction (stream_update.ctx evict `2 =>` frees the texture but leaves the material naming it).

### 10. Tombstone shots differ 3 to 3.7 % between history paths
- **Area:** plan (shot rule).
- **What happened:** destroyed vs streamed-out-and-back 2.99 % of pixels (max 48); vs `--state` from the start 3.70 % (max 55); the control (house seen) 14.7 %.
- **Fix or workaround:** limit 7 % (between good and control).
- **Suggested real fix:** find the residue (friction 4/5: static group order, radiance cache).

### 11. The view's GPU budget overshoot (270 to 287 MB of 256 MiB): three causes
- **Area:** plan (engine/stream residency rules).
- **What happened:** (a) `confirm_resident` raised `resident` by a built asset's GPU growth without making room; (b) `make_room` was all-or-nothing for held reads too: under a small budget nothing was ever evicted (64 MiB: peak 380 MB, 0 evictions; the determinism line's "evicting all along" was false); (c) the held set itself was over: 9 near cells + 2 kept past the near ring (about 17 MB each: mesh, map, tiles) + far nodes = 274 MB, mostly at a teleport while the new ring's reads were already started over budget.
- **Fix or workaround:** engine/stream/manager.ctx (bugs, small): confirm_resident makes room for growth (the asset itself pinned meanwhile); make_room with no limit evicts all there is; a held render-class read with no room waits while the held set fits the budget with it (the room comes when released assets finish reading or their evict events drain), only an over-budget held set reads anyway. View (stream_update.ctx): cells kept past the near ring are freed when over the budget, and before a new near cell is added when it would not fit (`near_bytes_most`). Shots run: peak 268434958 of 268435456 B, 0 over-budget reports.
- **Suggested real fix:** none beyond this; the held set's worst case (3 x 3 near cells, 150 MB) dominates: a near cell's mesh at 0.5 m is most of it.

### 12. Test limits measured (view1)
- **Area:** plan.
- **What happened / limits:** cracks (no scatter, albedo): 2 in all with skirts (Redbrook's 2 are a building's, same with skirts off), 14 without: limit 4, control over 8. Pop at three places in motion: any-pixel-over-0 was 44 % both good and control (TAA/GI noise); over 32 levels: 0.006 to 0.038 % good, 1.08 % at x=90 for stride 16: limit 0.3 %. Road windowed 1280x720 (26 864 frames): median 6.98 ms, worst 17.35 ms (2.48x; draw_frame 17.1 ms the longest part), 6 frames over 1.5x; inline jobs control worst 309.7 ms (44x). GPU total flat 293 to 308 MB along the road (no leak): the end compared with the settled outpost's (first 600 frames' most), not frame 1's 55.7 MB (the stream not yet in).
- **Remaining overshoot then:** road peak 268567020 of 268435456 (131 KB, frame 230, 0 over-budget reports): a node mesh or far colour growing at confirm while everything resident is held; fixed with KEPT_HEADROOM (16 MiB): kept near cells are freed before the resident bytes reach it.
- **Manager's request (Redbrook flat green ground in living's redbrook_0900.png):** with view1's exe, the shots script's 07_redbrook (teleport (5,5,112,112)) shows full-detail ground; a line "settled after a teleport" (view_stream_redbrook.script) compares teleported vs walked-in at pitch -30, control shot_now one frame after the teleport. Likely cause in the living exe: the held set over budget (friction 11), not the settle check.

### 13. Hand-over state (view1 stopped here, context nearly full)
- view_stream.sh, run 4 (view1's exe): PASS shots (cracks 2/14), determinism (57059 evictions at 64 MiB), tombstones, settled after a teleport, road controls; FAIL near and far (entry 9: the far colour, not fixed per brief), road, in motion.
- **Budget:** fixed. Road peak 268434979 of 268435456 B (windowed, run and fast traversal); shots run 268434958; control eviction off 380 MB. The headroom tests use held bytes (`stream::count_held_bytes`), not resident: resident always sits at the budget because the cache fills it (with resident, kept cells and ancestors were always dropped and the pop line regressed).
- **Road FAIL = render-side hitches, not the view:** median 6.99 ms; worst 53.1 ms at frame 8086, `draw_frame` 52.9 ms with nothing streaming (view update 0.05 ms, 0 uploads); 28.2 ms at frame 25665 is update_view_stream applying a near cell: `render::queue_built_mesh` (render_vk place_vis_mesh, sync = false) and queue_texture on the frame thread for a ~14 MB near mesh. Other runs: worst 15.1 / 17.4 / 22.1 ms (2.2x to 3.2x). Proposed render fix: place_vis_mesh's CPU part (table growth, copies) off the frame or spread under the upload budget; find the draw_frame stall (BLAS build or a wait_idle?) with --frame-trace's gpu columns at that frame.
- **Ticks blocked (simulation, windowed):** 0 stream waits, 0 catch-ups over 11047 ticks since `stream mark` (the start's one 82 ms wait is the priming); headless control 18 blocked ticks.
- **In motion FAIL:** pop at x=90 varies run to run: 0.027 / 1.35 / 0.86 % of pixels over 32 levels (limit 0.3 %), x=128 and 160 always about 0.01 to 0.05 %. At 30 m/s the near cell (100 ms build) arrives after the eye: the moving frame draws the far node there. Not traced further. The stride-16 control only fails at x=90 too: the control is weak.
- The stream trace's GPU columns: left in `--view-trace` (per frame: view resident and peak, gpu mesh/texture/blas/static/total, nodes drawn, near drawn, not-ready count `waiting`, upload bytes). Why: the stream trace is per tick and simulation-only (WORLD_DESIGN: render data is never read by simulation). The road curve is copied to out/view1/road_trace.csv.
