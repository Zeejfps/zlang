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
- Enabled once in `create_device`, for both paths: dynamic rendering, synchronization2, `shaderDrawParameters`, descriptor indexing (runtime arrays, partially bound, update after bind, non-uniform indexing), buffer device address, `drawIndirectCount`, `multiDrawIndirect`, scalar block layout, timeline semaphores, 8/16-bit storage and int types, `VK_EXT_mesh_shader` (task + mesh), `VK_KHR_acceleration_structure`, `VK_KHR_ray_query`, `VK_KHR_deferred_host_operations`, BC texture compression, host query reset, timestamps.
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
- **Meshlets:** built at `upload_mesh` by meshoptimizer (`engine/meshopt`), at most 64 vertices and 124 triangles. Drawn by task + mesh shaders. Why mesh shaders: the minimum GPUs (RTX 2060 Super, RX 6600) and Metal 3 have them; no index-buffer rewriting.

## Frame (visibility path)
```
tables ─► cull 1 ─► ID+depth ─► depth pyramid ─► cull 2 ─► ID+depth ─► pyramid
       ─► material resolve ─► G-buffer ─► lighting (clustered, RT shadows, GI) ─► transparents (forward+)
       ─► TAA ─► post (bloom, tonemap) ─► HUD ─► output
       RT: BLAS at upload under a budget, TLAS per frame; probes and radiance cache updated per frame
```
- **ID target:** R32_UINT = visible-meshlet index << 7 | triangle. The visible-meshlet list (instance, meshlet) is written by the cull passes. `0xFFFF_FFFF` = nothing.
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
- New seam fields get defaults; literals end with `..`; `render_vk/contract.ctx` gains a line per new function.
- `render` (the seam) imports neither `data`, `phys` nor `gltf`. `render_vk` may use `engine/meshopt`. `engine/gltf` never imports `render`. The slice's `view` joins them.
- Rendering never changes simulation: the headless dumps stay byte-identical.

## Rules for render agents
- `engine/slice/DESIGN.md`, "Rules for every agent", holds. No git commands that change anything. Work only in the files your brief names.
- Friction: append to `engine/slice/friction/<your topic>.md` as you hit it (Area: ctxlang, std, Vulkan, Slang, RT, assets, Blender, Codex, plan; What happened; Fix or workaround; Suggested real fix). Include where PLAN.md or this file was wrong or underspecified.
- Verified = `bash engine/slice/tests/run_all.sh` passes, zero validation errors, and the PNGs were looked at with the Read tool.
- Never "v1", "for now", "later": solve it, or name the exclusion with its reason in this file.
- Keep the forward path working: run `--renderer forward` after touching shared files.
