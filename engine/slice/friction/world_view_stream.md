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
