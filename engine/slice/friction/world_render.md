# Friction: world_render (engine/render, engine/render_vk, engine/shaders, render_demo's churn and far views, tests/world/render_stream.sh)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. A seam field broke the game: one of its literals had no `..`
- **Area:** plan (seam rules).
- **What happened:** render/README.md says seam literals end with `..` so fields can be added, and I added `far_color` and `extent` to `render::TerrainCell`. `engine/slice/view/assets.ctx:157` writes `render::TerrainCell{ index_map = map, cell_x, cell_y, spacing, apron }` with no `..`, so `ctxc check engine/slice` failed for the minutes until I noticed (other agents build the same checkout). Minutes later an unused `use std::slice` in the new `render/terrain_lod.ctx` did the same: an unused `use` is an error, and every program builds `engine/render`.
- **Fix or workaround:** the far colour is a new `Material.terrain_far: TerrainFar` (Material's literals all end with `..`); I now run `ctxc check engine/slice` after every edit of a shared file, not only when leaving it.
- **Suggested real fix:** a lint in `ctxc check` that flags a literal of a struct declared in another package without `..` (a seam struct can't grow under it); and assets.ctx's TerrainCell literal given its `..` (the view's owner).

## 2. Edit scripts in heredocs broke on `'''` and on long bodies
- **Area:** toolchain (the agent's shell).
- **What happened:** `python - <<'EOF' ... EOF` with a Python triple-quoted `'''` string, or a 100-line `cat > file <<'EOF'`, failed with "unexpected EOF while looking for matching `''" though the heredoc delimiter was quoted (FRICTION.md 18's family).
- **Fix or workaround:** edit scripts written to the scratchpad with the file-writing tool, then `python script.py`.
- **Suggested real fix:** the agent shell passes heredoc bodies through unchanged; or a documented "write a script file" rule for agents.

## 3. Descriptor writes into a set a submitted frame still reads
- **Area:** Vulkan.
- **What happened:** `upload_texture` wrote the new element into both frame slots' sets at once. Binding 25 is UPDATE_AFTER_BIND and PARTIALLY_BOUND, but writing a set a pending command buffer uses also needs UPDATE_UNUSED_WHILE_PENDING; the validation layer said nothing. At load time no frame is pending; with streaming every texture is written mid-flight.
- **Fix or workaround:** a desired view per element and a dirty list per frame slot; each slot's set is written after its fence (`apply_texture_views`, vis/material.ctx). A freed texture's element shows the white texture from then on, and its image is destroyed only once both sets have dropped it and no frame in flight reads it.
- **Suggested real fix:** none needed beyond this; worth a line in PIPELINE.md's rules (done: Streaming).

## 4. upload_material waited for the GPU
- **Area:** plan (render seam).
- **What happened:** every table write at load used `upload_bytes`: a one-time command buffer, submitted and waited on. A streamed cell's material (80 bytes) cost a GPU round trip in the frame; the churn's worst frame was 4.07 ms against a 0.79 ms median, 2.46 ms after the fix.
- **Fix or workaround:** material rows, mesh records and static rows are written inline in the next frame's `uploads` pass (vkCmdUpdateBuffer); `upload_bytes` stays for the sync uploads (upload_mesh, upload_texture, set_static_instances).
- **Suggested real fix:** none; the sync uploads are load-time by contract.

## 5. Meshlets held their material, so meshes couldn't be built without the renderer
- **Area:** plan (PIPELINE.md, Scene on the GPU).
- **What happened:** a meshlet's apex.w held its section's material index from the build, so a mesh could only be built once its materials were uploaded: no building ahead (on a worker, or as derived data, whose materials are named at load).
- **Fix or workaround:** apex.w holds the section's number until the mesh is placed; place_vis_mesh writes the section's material there (vis/scene.ctx). render::build_mesh needs no renderer; a BuiltMesh's sections' materials can be set after.
- **Suggested real fix:** none; the derived format is this (PIPELINE.md, Streaming).

## 6. The depth key holds the instance's row: a streamed load isn't pixel-identical to a fresh one
- **Area:** plan (PIPELINE.md, Frame: "ties never depend on draw order").
- **What happened:** the ID pass writes depth's low 10 bits from (meshlet + 61 x instance row). Rows are allocated as groups come and go, so the churn's final picture and the same cells loaded at once differ in depth's last bits; fog, TAA's reprojection and GI's screen traces read depth, and the shots differ by at most 4 levels on 0.6 % of pixels (GI and TAA off: 1 level on 0.05 %). The sun_shadow view is pixel-identical.
- **Fix or workaround:** the churn line's tolerance (8 levels, 1 % of pixels) and the sun_shadow view's exact equality; explained in render_stream.sh.
- **Suggested real fix:** a key from something stable across load orders (a hash of the mesh id and the instance's position), if pixel identity across streaming orders is wanted; it keeps ties deterministic either way.

## 7. Plan change proposed: far terrain with skirts and a CPU selection, not CDLOD and a GPU quadtree
- **Area:** plan (PLAN.md, Terrain: "LOD: GPU quadtree over the worldspace, CDLOD morphing").
- **What happened:** CDLOD's morph moves vertices by the camera's distance each frame; PLAN's "replayable vertices" rule then asks the resolve, last frame's motion vectors and the RT scene's BLAS (built once) to reproduce it, and CDLOD needs neighbours one level apart. Skirts are plain geometry: the visibility buffer, resolve, motion vectors and the BLAS see the very triangles drawn, and a skirt closes the gap to a neighbour of any level and to the near cells. The pop skirts leave is bounded by the error threshold: measured in motion, 0.004 % of pixels at worst (render_stream.sh, far pops). The RT scene must hold what the raster draws (shadows, GI, rt_depth_error), and its rows are written on the CPU, so the selection runs there: 3 µs a frame, at most 53 nodes visited.
- **Plan change proposed:** "LOD: a quadtree over the worldspace, selected on the CPU each frame by screen-space error (field of view in it); node meshes with skirts. The selected nodes are the RT scene's far terrain." Why: above.

## 8. The literal-order check, again
- **Area:** ctxlang (FRICTION.md 20).
- **What happened:** a `Lod{ ready = try alloc::make(..){ heap = &h }, near = try alloc::make(..){ heap = &h }, .. }` literal: "`ready` and `near` both change `h` in one literal".
- **Fix or workaround:** each allocation in its own `let` first.
- **Suggested real fix:** FRICTION.md 20's.

## 9. A crack metric that counted the horizon
- **Area:** plan (Testing: a metric proves it can fail, and that it measures what it says).
- **What happened:** the first crack count (background pixels with terrain within 3 pixels both above and below, or both left and right) found 1 "crack" at 2560 x 1440 with skirts on: a dip in the horizon's silhouette, 5 pixels wide, has terrain left and right. With exact colour matches it first counted 187 000, the tonemap's dither making sky pixels differ by a level.
- **Fix or workaround:** background within 4 levels; only terrain above and below counts (a heightfield seen without roll fills each column from the bottom up). The control (no skirts) still finds 30 and 8 (far.ctx's count_cracks).
- **Suggested real fix:** none; a reminder that a metric's false positives show up only at the second resolution.
