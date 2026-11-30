# Friction: models and textures stream at a detail level (topic `view2`)

## State (kept current)
- Plan: `view/bake/` (model bake, LODs, the derived mesh format: shared by the view and `engine/trials/lod_tool`); `lod_tool` writes `out/derived/models/` (content-addressed `.vmod` files and `models.rec`); manifest_tool names each LOD; `view/model_stream.ctx`: a second render-class `stream::Manager` for models (its slice of `--view-budget-mb`), per-user reference counts (cells in the scatter ring, movers), pinned small models and the carried lantern.

- State at hand-over: items 1, 2, 4, 6 (one budget: 288 MiB = terrain 256 + models 32), 7 done with view2.sh lines lods, lod pictures, far detail, determinism, residency, holes, hitches, history. Excluded with reasons: item 3 textures (entry 5), item 5 forests at distance (entry 6). Seam requests: entries 1, 3, 5.

## Entries
- Done (2026-11-30, first pass): `view/bake/bake.ctx`, `engine/trials/lod_tool` (38 models, 35 files, 24.1 MB; 2.3 s cold, 0.5 s up to date), manifest_tool v2 (per-level `model` entries, model_lods records copied), run.sh line, `view/model_stream.ctx` (second manager, its slice of --view-budget-mb), hooks in stream_update.ctx (step_view_stream: update_model_stream; settle_view_stream: is_models_settled; update_cell_groups: models key and find_static_instance). Model load at start 1449 ms -> 107 ms. Probe at Redbrook validated, looked right.

### 1. The view's bake had to be shared with a tool: a subdirectory is the only way
- **Area:** toolchain.
- **What happened:** lod_tool must bake models exactly as the view does (roles, glows, face, LODs). `build::add_sources` takes directories only (recursively), so the bake moved to `engine/slice/view/bake/` (namespace `view`), which the slice compiles through `view/` and the tool through `../../slice/view/bake`. The tool then needs render, render_vk, vk and platform only for `render::build_mesh` (meshlets) and the BuiltMesh types.
- **Fix or workaround:** as described; the bake depends on gltf, math, render, meshopt only.
- **Suggested real fix:** `build::add_file`, or `build_mesh` in a package without the Vulkan backend (meshlets are CPU work: render_vk/vis/scene.ctx build_vis_mesh needs no device).

### 2. Backslashes in heredocs through the Bash tool
- **Area:** toolchain.
- **What happened:** Python edit scripts written with `<<'EOF'` lost a backslash (`\n` arrived as `\n`), so replacements of ctxlang `@fmt` strings failed or would have written newlines (FRICTION 18 again).
- **Fix or workaround:** edit scripts written as files (Write tool), then run.
- **Suggested real fix:** none for the engine.

### 3. A static group names a mesh: an evicted level can't be freed at once
- **Area:** plan (render seam: `free_mesh` fails `mesh_in_use` while a group's rows name it; a replaced group keeps its old rows until the new meshes are ready).
- **What happened:** the model manager evicts a level whose mesh a waiting group swap still names.
- **Fix or workaround:** two rules: the level a wanted-but-not-ready level falls back to is held (referenced) while it is drawn; an evicted mesh that is still named is freed when the group lets go (`deferred`, retried each frame; most 2 on the road).
- **Suggested real fix:** none; a seam call `free_mesh_when_unused` would move the retry into the renderer.

### 4. Movers' hysteresis made a settled shot depend on the path
- **Area:** plan (the shot rule vs LOD hysteresis).
- **What happened:** a mover's level keeps its previous level within a 1.25x band (no flicker while walking), so a settled shot of a mover in the band drew L1 or L2 by where the camera came from.
- **Fix or workaround:** the settle asks for one update without hysteresis (`is_models_settled` sets `memoryless`; settled only after such an update). Statics and scatter take their cell's ring (a pure function of the camera's cell: no memory to forget).
- **Suggested real fix:** PLAN's shot rule could name it: anything with memory (hysteresis, caches) is reset or bypassed by the settle.

### 5. Texture streaming excluded (item 3)
- **Area:** plan (render seam).
- **What happened:** a material names its textures at `upload_material`; streaming a set (low mips first, then the whole chain) means a new texture, a new material and every mesh section naming the old material re-placed. 24 KTX2 files (8 sets, about 32 MB); 4 sets are the terrain layers' (always needed), the others are shared by every LOD of every model using the material.
- **Fix or workaround:** whole sets loaded at start, as before.
- **Suggested real fix (seam change):** `render::set_material_textures{ &r, material, color, normal, orm }` (rewrites the material row; meshes untouched), and `queue_texture` of a partial chain (levels k..n) whose image is later replaced by the full one under the same TextureId (`replace_texture`): then mips stream low first through one more manager kind.

### 6. Forests at distance excluded (item 5)
- **Area:** plan.
- **What happened:** past SCATTER_RING (5 cells) there is no scatter. A far ring needs each far cell's expanded scatter; the expansion (terrain::expand_cell) reads the cell's 3 x 3 level-0 heights, which the far ring doesn't hold, and the groups and rings live in stream.ctx / stream_update.ctx (agent hitch's files tonight). Expanding on coarse heights would place trees elsewhere than the near expansion does: a pop at the ring.
- **Fix or workaround:** none tonight.
- **Suggested real fix:** terrain_tool writes each cell's expanded scatter (def, position, yaw, scale: 16 144 instances, about 400 KB) as derived data; the view draws rings 6 to 10 from it as one static group per cell at an LOD4 of a few dozen triangles (lod_tool: a fifth level at 2 % for scatter), thinned with the ring; the pop line of view_stream.sh measures it walking at a forest edge. Octahedral impostors excluded: an LOD mesh of 30 to 60 triangles is cheaper to build (no bake, no atlas) and needs no new shading model.

### 7. A run killed by another agent's shader rebuild hung, unkillable, holding the exe
- **Area:** toolchain (FRICTION 16, 290 again).
- **What happened:** the windowed `--model-fallback off` road run started while another agent's `engine/shaders/build.sh` was rewriting the shared SPIR-V directory: `rvk::shader_unreadable{ vis/gi_probe_select.comp.spv }`, then the process hung (not responding, `Stop-Process -Force` had no effect) holding `out/view2/slice.exe`; the test script waited on it.
- **Fix or workaround:** stopped the script, renamed the hung exe (Windows allows renaming a running image) so the next build could link; reran.
- **Suggested real fix:** per-agent SPIR-V output (`SLICE_SPV`), and a watchdog in the test helpers (`timeout` around windowed runs).

### 8. One budget, two managers: the terrain's slice can't shrink
- **Area:** plan.
- **What happened:** with the models' 32 MiB taken out of the 256 MiB view budget, the terrain manager (224 MiB) passed its own budget on the road (251.9 MB): its held set (nine near cells, about 150 MB, plus far nodes and the kept cells) was tuned to 256 MiB.
- **Fix or workaround:** `--view-budget-mb` defaults to 288 MiB: the terrain keeps 256, the models get `--model-budget-mb` (32, at most a quarter of the total). Both curves and their sum in `--model-trace`.
- **Suggested real fix (Plan change proposed):** one manager with per-kind floors (terrain held set, models held set) and one cache above them; the terrain's held set is the real cost (a near cell's 0.5 m mesh).
