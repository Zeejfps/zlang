# render: the seam

The game describes a frame as data; a backend draws it. Only `engine/render_vk` (namespace `rvk`) and `engine/vk` know Vulkan.

## Files
- `render/render.ctx`: the seam's types (`Frame`, `Camera`, `Sun`, `Sky`, `Fog`, `Instance`, `PointLight`, `HudItem`, `Config`, `Path`, `DebugView`, `Stats`, `CullCounts`, `MeshData`, `Vertex`, `Color`, `Rgba8`, `MeshId`, `Pixels`, `Size`), helpers (`look_rotation`, `camera_forward/right/up`, `color_from_srgb`, `parse_debug_view`) and text metrics (`GLYPH_SIZE`, `text_scale`, `line_height`, `measure_text`, `measure_text_height`).
- `render/shapes.ctx`: `make_box`, `make_sphere`, `make_cylinder`, `make_capsule`, `make_plane_grid`, `make_heightfield` → `MeshBuffers` (owned; `view_mesh` gives the `MeshData`, `free_mesh_buffers` frees).
- `render/font8x8.ctx`: the HUD font (font8x8_basic, public domain; `engine/third_party/font8x8-8e279d2/`).
- `render_vk/seam.ctx`: the functions, declared by the backend in namespace `render`; `render_vk/contract.ctx` checks their signatures.
- `render_vk/`: `device.ctx` (instance, GPU choice, the device's features and extensions, buffers, images with mip levels), `validation.ctx` (the layer and its messenger), `timing.ctx` (GPU timestamps per pass), `barrier.ctx` (synchronization2 barriers), `compute.ctx` (compute pipelines), `swapchain.ctx`, `pipelines.ctx`, `backend.ctx` (state, targets, uploads), `frame.ctx` (tables, scene/post/output passes, culling), `shadow.ctx` (cascades, shadow pass), `hud.ctx` (HUD pass). `render_vk/vis/`: the visibility path (`vis.ctx` pass order and descriptor set, `scene.ctx` GPU tables, `cull.ctx`, `draw.ctx`, `pyramid.ctx`, `resolve.ctx`; shaders in `shaders/vis/`). `render_vk/PIPELINE.md`: the design contract of the pipeline replacing the forward path.
- `vk/`: Vulkan declared in ctxlang: `vk.ctx` (core 1.3), `vk_debug.ctx` (VK_EXT_debug_utils), `vk_mesh.ctx` (VK_EXT_mesh_shader), `vk_rt.ctx` (acceleration structures, ray queries). `vk::check_layout` checks every struct's size against the C headers' (`G:\Dev\msys64\mingw64\include\vulkan`, a reference only) at start-up.
- `platform/`: SDL2 (`sdl`) and `plat` (window, `Input` via `pump_events`, `is_key_down`, relative mouse, `Clock`; see Input below).

## API
- `main` takes `mut gpu: render::Gpu` (the backend's capability: Vulkan + SDL) and `mut sdl: sdl::Sdl` for input.
- `render::create{ gpu, &fs, &mem, config }` → `Renderer`. `Config{ width, height, headless, title, shader_dir = "engine/shaders/spv", vsync = true, fullscreen = false, validation = false, path = Path::forward, debug_view = DebugView::none, occlusion = true }`. Headless: no window, no SDL video, no surface.
- **Two paths** (`Config.path`, PIPELINE.md): `forward` (the default, the reference) or `visibility` (meshlets by task + mesh shaders into an ID + depth target, two-phase GPU occlusion culling, a compute resolve). Both draw the same `Frame`s and share shadows, post, HUD, output, pacing and read-back.
- `render::set_static_instances{ &r, instances }`: the retained statics (terrain cells, scatter), replacing the previous set; every frame draws them before `Frame.instances`, which then hold only what moves. Their meshes must be uploaded; errors `unknown_mesh`, `too_many_instances`, `too_many_cells`. The visibility path writes them to the GPU once, here. `Instance.occluder` (default false) marks big opaque ones (terrain): drawn first in phase 1, and the only ones phase 1 takes without history.
- `render::read_stats{ &r }` → `Stats{ frame, instances, meshlets, triangles }`, each `CullCounts{ total, after_instance_cull, phase1, phase2 }`, of the newest finished frame (frame 0: none, or the forward path). `render::set_debug_view{ &r, view }` (`DebugView::none`, `meshlets`, `instances`, `triangles`, `depth`, `phases`; `parse_debug_view{ name }`), `render::set_occlusion{ &r, on }` (off: the pyramid tests pass everything).
- `render::count_validation_errors{ r }` → `ValidationCount{ on, errors, warnings }` (Validation, below); final after `destroy`.
- `render::read_pass_times{ &r }` → `PassTimes{ frame, count, passes }`: each pass's GPU milliseconds in the newest frame the GPU finished (GPU timings, below). `render::add_pass_times{ &totals, times }` sums them into a `PassTotals` (each frame once), `render::find_pass_average{ totals, i }`.
- `render::upload_mesh{ &r, mesh }` → `MeshId` (meshes live until destroy; their bounding sphere is computed here, for culling; the visibility path also builds its meshlets here: `vis_scene_full` when a table is full).
- `render::draw_frame{ &r, frame }`; windowed it also presents. A frame with no instances, lights or HUD items is fine. Windowed it never fails for the window's state: minimized or 0 x 0 it skips the frame and sleeps 10 ms (the loop goes on, without spinning a core); a size the swapchain wasn't made for (a resize nobody passed on, a fullscreen toggle) or an out-of-date/suboptimal result remakes the swapchain and the targets.
- `render::read_pixels{ &r }` → `Pixels` (RGBA8 sRGB, top row first, HUD included; valid until the next renderer call). `render::save_screenshot{ &r, &fs, path }` writes a PNG.
- `render::resize{ &r, width, height }` on a window resize event (windowed, the drawable size wins). `render::set_window_size` asks for one. `render::output_size{ r }`: the size frames (and HUD coordinates) are in.
- `render::set_fullscreen{ &r, on }`: borderless desktop fullscreen (SDL `FULLSCREEN_DESKTOP`) on the window's display, or back; the targets follow at once. `render::is_fullscreen{ r }`. `Config.fullscreen` opens that way.
- `render::is_minimized{ r }`: the window has nothing to draw into now (draw_frame skips).
- `render::frame_interval{ r }` → f64 seconds: with vsync, the display's refresh interval (SDL's rate, refined by measuring the paced frames over 32-frame spans); without, an average frame time; 0 until known. `render::pace_delta{ interval, raw, &carry }` (pure) turns the raw wall-clock delta into the time to advance the game by (Pacing, below).
- `render::destroy{ &r }`: waits idle, frees everything, closes the window.
- Add fields to seam structs only with defaults, and write literals of them with a closing `..`, so additions don't break callers.

## Conventions
- Z up, meters, right-handed. Camera `rot` identity looks along +Y; `Sun.direction` points toward the sun.
- `Color` is linear; `Rgba8` vertex colours are sRGB bytes. HUD colours are linear too, encoded to sRGB on the CPU; HUD alpha blends over the sRGB output, as UI does.
- Positions are `world::Pos` everywhere. Per frame the backend computes each used cell's offset from the camera in f64 (`rvk::cell_offset`), writes it to a cell table, and the vertex shader adds instance local position + its cell's offset. Render space = world orientation with the camera at the origin.
- `interior` 0..1 fades out sun (and so its shadows), sky ambient and fog, and fades in `ambient`; at 1 the shadow pass is skipped.
- `Sun.casts_shadows` (default true) and `Sun.shadow_distance` (default 100 m); `Instance.casts_shadow` (default true). `Instance.emissive` adds tint × vertex colour × emissive before the tonemap; the tonemap's small bloom makes values above 1 glow.
- HUD: `HudItem::rect`, `::text`, `::text_shadow` (drop shadow of colour `shadow`, one font pixel down-right). Pixels from the output's top-left. Text is the 8x8 font at `size` px, rounded to a multiple of 8 (16, 24, 32 crisp); `'\n'` starts a line; non-ASCII shows as `?`. `measure_text{ text, size }` gives the widest line's width, `measure_text_height` the block's height.
- Limits: 8 point lights (nearest the camera), 65536 instances (statics included), 4096 cells per frame, 8192 meshes, 16384 HUD quads; more are dropped. The visibility path's lists fail a frame with `vis_list_full` instead (PIPELINE.md, Frame).

## Device (device.ctx)
- Vulkan 1.3. The GPU: the NVIDIA discrete one (vendor 0x10DE) when present, else the first discrete GPU with `VK_KHR_ray_query`, else `rvk::no_suitable_gpu`. On this machine: the RTX 4090 (an AMD GPU is present too).
- One device for both paths, everything enabled once in `create_device` (PIPELINE.md, Device): `FEATURES` (33 VkBool32s, by their spec names: geometryShader, shaderSampledImageArrayDynamicIndexing, shaderStorageImageArrayDynamicIndexing, multiDrawIndirect, textureCompressionBC, shaderInt16; 16-bit storage, shaderDrawParameters; drawIndirectCount, 8-bit storage, shaderInt8, descriptor indexing (non-uniform indexing, update after bind, partially bound, variable count, runtime arrays), scalarBlockLayout, hostQueryReset, timelineSemaphore, bufferDeviceAddress; synchronization2, dynamicRendering; taskShader, meshShader; accelerationStructure; rayQuery) and `DEVICE_EXTENSIONS` (`VK_EXT_mesh_shader`, `VK_KHR_acceleration_structure`, `VK_KHR_ray_query`, `VK_KHR_deferred_host_operations`), plus `VK_KHR_swapchain` windowed and the present pair when there.
- Support is read first (vkGetPhysicalDeviceFeatures2 through the same chain); a gap fails with `rvk::device_lacks{ what, more }`: the first missing name, and how many more. Timestamps on the graphics queue are required too.
- Why once: a pass never edits `device.ctx`, so passes can be written side by side.
- Helpers for passes, beside it: `create_image{ ..., usage, levels }` (a view of every level), `record_image_barrier{ cmd, barrier = ImageBarrier{ image, old_layout, new_layout, src_stage, src_access, dst_stage, dst_access, base_level, levels, .. } }` and `record_buffer_barrier` (synchronization2: `vk::PIPELINE_STAGE_2_*`, `vk::ACCESS_2_*`; the forward path's `transition` goes through it), `create_compute_pipeline{ dir, name, layout }` (a `.comp.spv`'s `cs_main`).

## Validation (validation.ctx)
- `ENGINE_VALIDATE=1` in the environment (or `Config.validation`): the instance enables `VK_LAYER_KHRONOS_validation` by name and a `VK_EXT_debug_utils` messenger (chained to the instance's create info too, so instance creation and destruction are covered).
- The layer is found through `VK_ADD_LAYER_PATH` (msys2's: `G:\Dev\msys64\mingw64\bin`; `engine/slice/run.sh` sets it when `ENGINE_VALIDATE=1`). Not found: `create` fails with `rvk::no_validation_layer`, never a silent pass.
- The callback (a `#c_callback` in ctxlang) counts every error and warning, and prints each distinct one (by message ID) once to standard error: `validation error: VUID-...: text`, the spec's quote and URL cut, 400 characters at most.
- Not counted: the loader's general-type warnings (with the layer found through `VK_ADD_LAYER_PATH` it always warns that the registry lists no layer manifests: about its search, not this program's Vulkan). Its errors count.
- The slice and render_demo print `validation: N errors, M warnings` after `destroy` (leak checks included) and exit 3 when N > 0.
- Fixed to reach zero: `shaderDrawParameters` was never enabled though `SV_VertexID` makes slangc declare `DrawParameters` (VUID-VkShaderModuleCreateInfo-pCode-08740); the shadow pipeline's vertex input declared normal and colour, which its vertex shader doesn't read (WARNING-Shader-OutputNotConsumed): depth-only pipelines take `VertexKind::position`.
- Verified at 0 errors, 0 warnings: the slice windowed (play, the playthrough script, 1280x720 and 2560x1440) and headless (shots, `--bench`); render_demo headless, windowed with `--resize-burst`, `--minimize-at`/`--restore-at`, `--fullscreen-at` toggles, `--resize-to`, `--interior`, `--empty`.
- Excluded: synchronization validation and best practices (layer settings beyond the default). Why: PIPELINE.md's "verified" is the default layer's zero.

## GPU timings (timing.ctx)
- A timestamp query pool per frame in flight (64 queries: 32 scopes), reset from the host (`hostQueryReset`) when its slot starts a frame, after its fence: the previous frame's results are read first.
- A pass: `let t = rvk::begin_pass_time{ &b, cmd, name = "scene" }` ... `rvk::end_pass_time{ &b, cmd, scope = t }`. Both timestamps at ALL_COMMANDS: a scope starts when the work before it is done, so passes add up to the frame. Scopes nest; draw_frame's `frame` holds the rest.
- Forward path scopes: `shadow` (skipped indoors), `scene`, `post`, `hud` (skipped without items), `output`, `frame`. Visibility path: `shadow`, `tables`, `cull1`, `draw1`, `pyramid1`, `cull2`, `draw2`, `pyramid2`, `resolve`, `post`, `hud`, `output`, `frame`.
- `read_pass_times` gives the newest finished frame's times without waiting (the newer slot if its results are in, else the older), ordered by end, `frame` last.
- The slice prints the averages after `--frames N` (windowed) and `--bench N` (headless); `--frame-trace` has a `gpu_NAME_ms` column per pass. Measured, RTX 4090, the slice at its start: 1280x720 shadow 0.079, scene 0.048, post 0.037, hud 0.004, output 0.005, frame 0.174 ms; 2560x1440 shadow 0.080, scene 0.120, post 0.141, hud 0.005, output 0.013, frame 0.358 ms.

## Pacing (windowed)
- FIFO (vsync, no tearing) is the default; `vsync = false` takes MAILBOX, else IMMEDIATE. FIFO_RELAXED isn't used: it tears whenever a frame is late, and paced frames aren't.
- With `VK_KHR_present_id` + `VK_KHR_present_wait` (enabled when the device has both features), each present carries an id and the next frame starts only once the previous present is on screen (`vkWaitForPresentKHR`, 50 ms timeout): one frame per vblank, one present queued (`QUEUED_PRESENTS`). Without them the frame-in-flight fence is the only brake, as before.
- Why: NVIDIA's acquire returns at once and the GPU waits on its semaphore, so the CPU blocked on the fence of the frame before last and ran up to two frames ahead; the queue sometimes slipped a frame (a 0.1 ms frame, then a 13.8 ms one), at times for a whole run. Measured on the RTX 4090 at 143.97 Hz, 600-frame runs after 30 warm-up frames: before, render_demo 1 run in 5 had 284 frames over 1.5x average and 285 under 2 ms (min 0.06, max 14.7 ms), the slice 2 in 5 hitched (max 15.2/16.4, min 0.1 ms); after, 15 render_demo and 5 slice runs had none (min 4.8, max 9.2 ms).
- The wait returns up to ~1 ms either side of the vblank, so raw loop times read 5 to 9 ms while frames are shown every 6.94 ms. A game advances its clock by `pace_delta` of `frame_interval`, not by the raw delta: whole intervals plus a tenth of the rest, the rest carried, so the game clock follows the wall clock without drifting (render_demo: paced deltas 6.82 to 7.10 ms). A missed vblank still advances two intervals.
- Game loop:
  ```
  let mut carry: f64 = 0.0                                  // before the loop
  ...
  let raw = now - last
  let dt = render::pace_delta{ interval = render::frame_interval{ r }, raw, &carry }
  acc = acc + dt                                            // instead of raw
  ```

## Input and focus (plat)
- `plat::pump_events{ &sdl, &input }` fills `Input` each frame: `quit`, `resized`/`width`/`height`, mouse motion summed, `wheel`, `pressed`, `buttons_pressed`/`released`, and `focus_lost`, `focus_gained`, `minimized`, `restored` (events this frame).
- `plat::capture_mouse{ &sdl, &input }` / `release_mouse`: relative mode on/off. Capture drops queued motion and the first motion event after it (entering relative mode warps the cursor, which can arrive as one big delta); so does regaining focus while captured. `input.mouse_captured` says which. `set_relative_mouse` still exists without that.
- Usual handling: on `focus_lost` and captured, `release_mouse`; on a click while not captured, `capture_mouse`.
- Window helpers: `plat::set_fullscreen`, `is_fullscreen`, `is_minimized`, `has_focus`, `minimize_window`, `restore_window`, `refresh_interval` (SDL's whole hertz, a first guess), `sleep`.

## The frame (render_vk/frame.ctx)
1. Windowed: check the window (minimized: skip; size changed: remake the swapchain), wait for the previous present to be on screen (Pacing). Wait for this frame-in-flight slot's fence (2 slots); acquire a swapchain image (out of date: remake and acquire once more; no image in 1 s: skip).
2. Fill the slot's mapped tables: `Globals` (uniform: camera basis + projection, sun and its screen position, sky, fog, ambient, lights, the shadow cascades' transforms), `GpuInstance[]`, cell offsets, HUD vertices; and the CPU's `DrawItem` list (each instance's render-space bounding sphere).
3. Record, in one command buffer:
   - **shadow** (shadow.ctx): two cascades in one 4096x2048 D32 atlas. Cascade 0 covers the camera's near slice (to 20% of the shadow distance, at least 12 m: ~2 cm texels), cascade 1 the rest. Each is the bounding sphere of its frustum slice (size independent of rotation) snapped to whole texels in world terms (the camera's world position in f64), so shadows don't swim. Casters are culled per cascade (sphere vs the cascade's box, reaching 200 m toward the sun), drawn with slope-scaled depth bias, both faces.
   - **scene**: sky (fullscreen; the sun's disc drawn round in screen space), then each instance whose sphere touches the view frustum into `hdr` RGBA16F + `depth` D32, reversed depth. The mesh shader picks the tightest cascade holding the point, offsets it along the normal by ~1.5 texels (more at grazing angles), and takes 9 bilinear compare taps (PCF); shadows fade out over the last 15% of the distance.
   - **post**: tonemap (exposure, small bloom, ACES fit, sRGB encode, dither) `hdr` → `ldr` RGBA8 UNORM.
   - **hud** (hud.ctx): every item as quads of the font atlas (rects use its solid cell), alpha-blended over `ldr` (load op LOAD). Skipped with no items.
   - **output**: windowed, blit `ldr` into the swapchain image (UNORM, so no second sRGB encode) and present; headless, `ldr` stays in TRANSFER_SRC for `read_pixels`.

## Adding a pass
- Write `engine/shaders/NAME.slang` with `vs_main`/`fs_main` (or `cs_main`), `#include "common.slang"` for the shared bindings.
- Load its modules and make its pipeline in `rvk::create_pipelines` (`PipelineDesc`: formats, depth, bias, vertex input, culling, blending; `fs = 0` for depth-only).
- Add its targets to `create_targets`/`destroy_targets` (they follow resizes), or create them once in `setup` as the shadow map and font are.
- Record it in `draw_frame` in order, with barriers: each target's transition from its last use in the previous pass (or the previous frame) to this one. Wrap it in `begin_pass_time`/`end_pass_time` with its name.
- Run it under `ENGINE_VALIDATE=1`: verified means 0 errors.
- Descriptor set 0 is shared by every pass (pipelines.ctx header lists the 7 bindings); a pass with other resources adds bindings there (`BINDINGS`, the pool sizes in `setup`, the writes in `create_targets`) or its own set layout.

## Shaders
- `bash engine/shaders/build.sh` compiles every `engine/shaders/*.slang` with an entry point to `engine/shaders/spv/NAME.STAGE.spv`, and every `engine/shaders/vis/*.slang` to `spv/vis/NAME.STAGE.spv` (slangc, SPIR-V 1.6, entry names kept, `-I engine/shaders`). Entry points: `vs_main` → `vert`, `fs_main` → `frag`, `cs_main` → `comp`, `ts_main` → `task` (amplification), `ms_main` → `mesh`. `spv/` is git-ignored.
- Incremental: a module is compiled only when missing or older than its source or anything it includes (`#include "..."` and `import NAME;`, followed through the included files; against the file's folder, then `engine/shaders`).
- The renderer loads them at start-up from `Config.shader_dir`, relative to the working directory.

## Trial
- `engine/trials/render_demo`: `--renderer forward|vis` (render::Path; it prints the culling counts on vis), `--headless`, `--size WxH`, `--frames N`, `--shot FILE`, plus `--resize-to WxH` (resize halfway), `--interior`, `--empty` (no instances, lights or HUD) and `--view N` (0 overview, 1 close to the crates, 2 high above the terrain). Windowed: WASD, mouse look, Space/C up/down, Shift fast, F11 fullscreen, a click captures the mouse, Esc quits. Prints frame time (average, and min/max after 30 warm-up frames), the frames over 1.5x the average and under 2 ms, `frame_interval`, the paced deltas' range and the GPU ms per pass; with `ENGINE_VALIDATE=1` (and `VK_ADD_LAYER_PATH`) the validation counts, exit 3 on errors.
- `kotor/tools/ctxc test engine/trials/render_demo render_vk_tests` (`compute_test.ctx`): a compute pipeline from `spv/vis/smoke.comp.spv` fills a buffer the host reads back; under validation it expects 0 errors and 0 warnings.
- Presentation tests (N counts loop iterations, skipped ones included; each flag may repeat): `--fullscreen`, `--fullscreen-at N` (toggle), `--minimize-at N`, `--restore-at N`, `--resize-burst N` (six sizes three iterations apart, ending at 1024x640). For example:
  ```
  kotor/tools/ctxc run engine/trials/render_demo -- --frames 400 --minimize-at 60 --restore-at 160 --resize-burst 200 --minimize-at 260 --restore-at 263 --resize-burst 300 --shot engine/trials/render_demo/out/after_resize.png
  kotor/tools/ctxc run engine/trials/render_demo -- --fullscreen --frames 180 --fullscreen-at 60 --fullscreen-at 120 --shot engine/trials/render_demo/out/fullscreen.png
  ```
