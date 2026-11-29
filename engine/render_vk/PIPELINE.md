# The render pipeline: design contract

What PLAN.md plans (Rendering, Render pipeline, Lighting, Visibility, Terrain), as this backend builds it. Every render agent reads this file, then the PLAN sections its brief names. Style: PLAN.md's. Status and timings: `engine/slice/RENDER_STATUS.md`.

## Two paths, one backend
- `render::Config.path`: **forward** (the old renderer, the reference) or **visibility** (the pipeline below). The game's `--renderer forward|vis` picks it.
- Why: device, swapchain, pacing, HUD and read-back are shared; before/after shots come from one executable; forward stays buildable until visibility covers everything.
- **Forward is frozen:** `render_vk/frame.ctx`, `shadow.ctx`, `pipelines.ctx`, `shaders/*.slang`. Fix them only to keep them valid (validation errors, seam changes).
- **Visibility lives in** `render_vk/vis/` and `shaders/vis/`. One subsystem = one file pair (`NAME.ctx` + `NAME.slang`) and one struct, held by `rvk::Vis` (`vis/vis.ctx`, which also owns the frame's pass order). `Backend.vis: Vis`.
- Shared helpers (buffers, images, compute pipelines, barriers, bindless tables, timing scopes) go in `render_vk/` beside `device.ctx`, never copied into a pass.

## Device
- Vulkan 1.3. Picks the NVIDIA discrete GPU (vendor 0x10DE) when present, else the first discrete GPU with ray queries, else an error naming what is missing.
- Enabled once in `create_device`, for both paths: `geometryShader` (slangc declares the Geometry capability for a fragment shader's `SV_PrimitiveID`, which the ID draw reads), sampled and storage image array dynamic indexing (the pyramid's levels, the textures), dynamic rendering, synchronization2, `shaderDrawParameters`, descriptor indexing (runtime arrays, partially bound, update after bind, non-uniform indexing), buffer device address, `drawIndirectCount`, `multiDrawIndirect`, scalar block layout, timeline semaphores, 8/16-bit storage and int types, `VK_EXT_mesh_shader` (task + mesh), `VK_KHR_acceleration_structure`, `VK_KHR_ray_query`, `VK_KHR_deferred_host_operations`, BC texture compression, host query reset, timestamps.
- Why once: a pass never edits `device.ctx`; three agents can work without colliding.
- Externs: `engine/vk/vk.ctx` holds the core; each extension family gets its own file (`vk_mesh.ctx`, `vk_rt.ctx`, `vk_debug.ctx`), namespace `vk`. Struct layouts are checked by `vk::check_layout` against the sizes in `G:\Dev\msys64\mingw64\include\vulkan` (reference only).

## Validation
- `ENGINE_VALIDATE=1` (or `Config.validation`): the backend enables `VK_LAYER_KHRONOS_validation` and a `VK_EXT_debug_utils` messenger that prints each error or warning once and counts them.
- `render::count_validation_errors{ r }`. The game exits 3 when the count is not 0 at the end.
- "Verified" means zero validation errors, in both paths.

## GPU timings
- A timestamp query pool per frame in flight; `rvk::begin_pass_time`/`end_pass_time` around every pass, by name.
- `render::read_pass_times{ &r }` → name + milliseconds per pass, of the newest finished frame.
- `--frames N` prints the per-pass averages; the frame trace gets a column per pass.

## Scene on the GPU
- **Static instances are retained:** `render::set_static_instances{ &r, instances }` once (terrain cells, scatter, fixed kit); `Frame.instances` holds what moves. Why: PLAN, Positions ("static instances are never rewritten"); the RT scene's static part is built once.
- **Position:** instance = cell index + cell-local f32; the CPU writes each cell's offset from the camera per frame (f64). Unchanged from forward.
- **Tables (storage buffers, one bindless set for every visibility pass):** globals, cell offsets, instances (transform, mesh, material, flags, previous transform), meshes, meshlets (bounds, cone, vertex and triangle ranges), meshlet vertex indices, meshlet triangles (u8), vertices, materials, lights and the light grid.
- **Textures:** one runtime array of sampled images + a few samplers; a material holds indices.
- **Meshlets:** built at `upload_mesh` by meshoptimizer (`engine/meshopt`), at most 64 vertices and 124 triangles, after its vertex cache then fetch order. Drawn by task + mesh shaders. Why mesh shaders: the minimum GPUs (RTX 2060 Super, RX 6600) and Metal 3 have them; no index-buffer rewriting.
- **As built** (`vis/scene.ctx`, `shaders/vis/scene.slang`): device-local tables of fixed capacity (2 M vertices, 256 K meshlets, 8 M meshlet vertex indices, 32 MB of triangle bytes, 8192 meshes, 65 536 instances); a mesh that doesn't fit fails `upload_mesh` with `vis_scene_full` naming the table.
  - **Vertex:** 32 bytes: position f32x3, normal f32x3, colour RGBA8 sRGB, uv f16x2 (0 until the material step). Why: the forward path's exact position and normal (the same pictures), and room for a UV without a second stream.
  - **Meshlet:** 64 bytes: bounding sphere, cone axis + cutoff, cone apex, vertex offset (into the meshlet vertex table, which holds global vertex indices), triangle byte offset (a multiple of 4: read as u32 words), counts. **Mesh:** 32 bytes: bounding sphere, meshlet range, triangle count.
  - **Instances:** the forward path's 64-byte row (rotation, cell-local position + emissive, scale + cell, tint) plus an info row (mesh, flags). Static rows 0..S are written once by `set_static_instances`; the frame's own rows follow, written to the frame slot and copied in by the `tables` pass. Material and previous-transform columns come with the steps that read them (material resolve; TAA's motion vectors): nothing reads them in step 2.
  - **Cells:** the statics' cells are the first slots of every frame's cell table (their rows keep their cell index); the frame's instances add theirs.
  - **Textures:** binding 25, a runtime array of 4096 sampled images (partially bound, update after bind), 0 a 1x1 white texture; binding 24, two samplers (linear repeat, nearest clamp). The material step owns the seam that fills it.
  - **One descriptor set layout** for every visibility pass (a set per frame in flight), listed in `vis/vis.ctx`. Bindings 0-5 are `common.slang`'s (Globals, instances, cells, shadow atlas and sampler), so the forward path's shading functions work unchanged in the resolve.

## Frame (visibility path)
```
tables ─► cull 1 ─► ID+depth ─► depth pyramid ─► cull 2 ─► ID+depth ─► pyramid
       ─► material resolve ─► G-buffer ─► lighting (clustered, RT shadows, GI) ─► transparents (forward+)
       ─► TAA ─► post (bloom, tonemap) ─► HUD ─► output
       RT: BLAS at upload under a budget, TLAS per frame; probes and radiance cache updated per frame
```
- **ID target:** R32_UINT = visible-meshlet index << 7 | triangle. The visible-meshlet list (instance, meshlet) is written by the cull passes. `0xFFFF_FFFF` = nothing.
- **Ties never depend on draw order:** the fragment shader writes the depth as its upper 22 bits (one step down) then a 10-bit per-meshlet key (`1023 - (meshlet index in its mesh + 61 * instance) mod 1024`), with `SV_DepthLessEqual`. Why: the visible list is filled by atomic appends (its order changes per frame and per phase), and coincident surfaces (merged multi-part meshes) made 0.2 % of the mine's pixels change between identical runs; a continuous nudge still collided with the depths' last-bit noise. Cost: 2^-13 relative depth (1.2 mm at 10 m), only ever farther (early rejection works, the pyramid stays conservative). Where surfaces coincide, the key picks the winner where the forward path's draw order did: the one visible difference between the paths (0.45 % of the mine chamber's pixels). Excluded: a 64-bit visibility buffer (depth << 32 | key, image atomics): exact, but gives up the hardware depth test; the slice has no case 22 bits can't separate.
- **Passes** (`vis/vis.ctx`, each timed): `tables` (reset the control words, copy the frame's instance rows in), `cull1`, `draw1`, `pyramid1`, `cull2`, `draw2`, `pyramid2`, `resolve`. Shadow, post, HUD and output are the forward path's.
- **Cull** (`vis/cull.ctx`, compute): a thread per instance (frustum, then the pyramid); the passing instances' meshlets as jobs of 64 (frustum, normal cone under a uniform positive scale, then the pyramid). Spheres are padded 1 % + 1 cm against rounding. The pyramid test projects the sphere's view-space box (8 corners) to a pixel rectangle, reads the level where it spans at most 4 x 4 texels, and calls it occluded when its nearest depth is behind the farthest there; a sphere crossing the near plane is never occluded.
- **Phase 1** tests against last frame's pyramid, the bounds moved into last frame's view (`relative_pos` of the two cameras, f64 on the CPU). Without history (first frame, resize) it takes the occluders untested and sends the rest to phase 2. Visible meshlets go to region 0 (occluders) or 1 of the list, drawn in that order; pyramid rejects go to the late lists. A sphere that was behind last frame's camera (or crosses its near plane) is drawn in phase 1; one off last frame's screen waits for phase 2. A camera cut needs no detection: phase 2 completes what phase 1 missed (`--debug-view phases` after a 100° turn: the newly seen side red).
- **Phase 2** tests the late instances and late meshlets against the pyramid of phase 1's depth and draws the visible ones (region 2). Why it is exact: a meshlet behind phase 1's depth everywhere can't win a pixel. Verified: playthrough and views shots pixel-identical with `--no-occlusion`; the first frame after a teleport equals the settled one.
- **Draw** (`vis/draw.ctx`): `vkCmdDrawMeshTasksIndirectEXT`, one draw per region, its count written by the cull shaders (`InterlockedMax` of the task count). A task workgroup launches the mesh workgroups of 32 visible meshlets (where LOD selection goes); a mesh workgroup (64 threads) transforms its vertices with the forward path's `instance_position` and `project` and writes each triangle's ID as its `SV_PrimitiveID`.
- **Lists** (`vis/cull.ctx`): visible (3 regions of 1 M), jobs (64 K per phase), late instances (65 536), late meshlets (1 M). An overflow sets a bit the frame's read-back carries; `draw_frame` then fails with `vis_list_full`, never a silent drop.
- **Depth pyramid** (`vis/pyramid.ctx`): R32_SFLOAT, mip 0 half the output rounded up, each level half the one below rounded up (a far-edge texel takes the odd row or column too), down to 1 x 1; the farthest depth (min, reversed). The image is a power of two a side (Vulkan halves levels rounding down); always in GENERAL. Built after each phase; the second is kept for the next frame and the GI passes.
- **Resolve** (`vis/resolve.ctx`, compute, 8 x 8): ID -> triangle -> barycentrics (`shaders/vis/visibility.slang`, the reusable part: 2D homogeneous edge functions, so triangles crossing the camera plane work; derivatives analytic) -> the forward path's vertex outputs interpolated -> its shading (sun with the shadow atlas, hemisphere ambient, 8 point lights, emissive, fog, interior), the sky where the ID is empty -> `hdr`. Step 3 replaces only `shade_surface`.
- **Debug views** (`render::DebugView`, `--debug-view`): meshlets, instances, triangles (hashed colours), depth, phases (phase 1 occluders blue, phase 1 others green, phase 2 red). `--no-occlusion` turns the pyramid tests off (phase 1 draws everything in the frustum and facing the camera).
- **Statistics** (`render::read_stats`): instances, meshlets, triangles: total, in instances that passed an instance test, drawn in phase 1, drawn in phase 2; counted by the cull shaders, read back with the frame.
- **Two-phase occlusion:** phase 1 draws what passes last frame's pyramid, terrain (instances flagged occluder) first; the pyramid is rebuilt; phase 2 tests what phase 1 rejected against it and draws the newly visible. Instance test, then meshlet test (frustum, cone, pyramid).
- **Material resolve (compute):** ID → triangle → barycentrics and their screen derivatives → the material library → G-buffer: albedo, normal (octahedral), roughness/metal, shading model + parameter, emissive, motion vectors.
- **One material library** (`shaders/vis/material.slang`): `evaluate_material(MaterialInputs) -> Surface`, with explicit texture gradients. Called from resolve, the forward transparents and RT hit shading (reduced detail: fixed mip). No other material code.
- **Materials are data:** `render::Material{ model, base colour, roughness, metallic, emissive, textures, alpha mode, parameters }`. Shading models: default, foliage, terrain, skin. Hair and eye are excluded: no asset in the slice has them.
- **Replayable deformation** (`shaders/vis/deform.slang`): `deform_vertex(position, vertex data, instance, time)`, a pure function. The mesh shader, the resolve and the previous-frame motion vector all call it. Foliage wind is the slice's deformation.
- **Viewmodel:** instances flagged viewmodel are warped in view space (own FOV, depth range kept in front) by one function every pass calls; their world body is in the RT scene and the shadows, hidden from the camera.
- **Lights:** one world-space clustered grid around the camera (cell-anchored, snapped), built per frame; read by lighting, forward+ and RT hit shading.
- **Sun shadows:** ray-queried in the visibility path (jittered in the sun's disc, resolved by TAA). PLAN's four cascades are excluded from the slice: the RT scene holds the whole 256 m world, so the cascades' reason (bounding cost in a large world) does not arise. Until RT is in, the visibility path samples the forward path's shadow atlas.
- **GI:** PLAN, Lighting: cascaded probe clipmaps fed by ray queries (irradiance + depth moments, probes pushed out of walls), a hashed world radiance cache (keys include cell coordinates), screen probes for the final gather, a probe volume per Interior volume.
- **Sky:** Hillaire atmosphere LUTs (transmittance, multiple scattering, sky view, aerial perspective); the sun's colour comes from the transmittance; GI miss rays read the sky view.
- **AA:** TAA only. Sub-pixel jitter in the projection; history clamped; transparents write a reactive mask.

## Seam rules
- `render::Config.path` (`forward`, the default until visibility covers everything), `debug_view`, `occlusion`; `render::set_static_instances`, `read_stats`, `set_debug_view`, `set_occlusion`; `Instance.occluder` (terrain).
- New seam fields get defaults; literals end with `..`; `render_vk/contract.ctx` gains a line per new function.
- `render` (the seam) imports neither `data`, `phys` nor `gltf`. `render_vk` may use `engine/meshopt`. `engine/gltf` never imports `render`. The slice's `view` joins them.
- Rendering never changes simulation: the headless dumps stay byte-identical.

## Rules for render agents
- `engine/slice/DESIGN.md`, "Rules for every agent", holds. No git commands that change anything. Work only in the files your brief names.
- Friction: append to `engine/slice/friction/<your topic>.md` as you hit it (Area: ctxlang, std, Vulkan, Slang, RT, assets, Blender, Codex, plan; What happened; Fix or workaround; Suggested real fix). Include where PLAN.md or this file was wrong or underspecified.
- Verified = `bash engine/slice/tests/run_all.sh` passes, zero validation errors, and the PNGs were looked at with the Read tool.
- Never "v1", "for now", "later": solve it, or name the exclusion with its reason in this file.
- Keep the forward path working: run `--renderer forward` after touching shared files.
