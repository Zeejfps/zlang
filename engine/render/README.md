# render: the seam

The game describes a frame as data; a backend draws it. Only `engine/render_vk` (namespace `rvk`) and `engine/vk` know Vulkan.

## Files
- `render/render.ctx`: the seam's types (`Frame`, `Camera`, `Sun`, `Sky`, `Fog`, `Instance`, `PointLight`, `HudItem`, `Config`, `MeshData`, `Vertex`, `Color`, `Rgba8`, `MeshId`, `Pixels`, `Size`), helpers (`look_rotation`, `camera_forward/right/up`, `color_from_srgb`) and text metrics (`GLYPH_SIZE`, `text_scale`, `line_height`, `measure_text`, `measure_text_height`).
- `render/shapes.ctx`: `make_box`, `make_sphere`, `make_cylinder`, `make_capsule`, `make_plane_grid`, `make_heightfield` → `MeshBuffers` (owned; `view_mesh` gives the `MeshData`, `free_mesh_buffers` frees).
- `render/font8x8.ctx`: the HUD font (font8x8_basic, public domain; `engine/third_party/font8x8-8e279d2/`).
- `render_vk/seam.ctx`: the functions, declared by the backend in namespace `render`; `render_vk/contract.ctx` checks their signatures.
- `render_vk/`: `device.ctx` (device, buffers, images), `swapchain.ctx`, `pipelines.ctx`, `backend.ctx` (state, targets, uploads), `frame.ctx` (tables, scene/post/output passes, culling), `shadow.ctx` (cascades, shadow pass), `hud.ctx` (HUD pass).
- `platform/`: SDL2 (`sdl`) and `plat` (window, `Input` via `pump_events`, `is_key_down`, relative mouse, `Clock`; see Input below).

## API
- `main` takes `mut gpu: render::Gpu` (the backend's capability: Vulkan + SDL) and `mut sdl: sdl::Sdl` for input.
- `render::create{ gpu, &fs, &mem, config }` → `Renderer`. `Config{ width, height, headless, title, shader_dir = "engine/shaders/spv", vsync = true, fullscreen = false }`. Headless: no window, no SDL video, no surface.
- `render::upload_mesh{ &r, mesh }` → `MeshId` (meshes live until destroy; their bounding sphere is computed here, for culling).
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
- Limits: 8 point lights (nearest the camera), 65536 instances, 4096 cells per frame, 8192 meshes, 16384 HUD quads; more are dropped.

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
- Record it in `draw_frame` in order, with barriers: each target's transition from its last use in the previous pass (or the previous frame) to this one.
- Descriptor set 0 is shared by every pass (pipelines.ctx header lists the 7 bindings); a pass with other resources adds bindings there (`BINDINGS`, the pool sizes in `setup`, the writes in `create_targets`) or its own set layout.

## Shaders
- `bash engine/shaders/build.sh` compiles every `engine/shaders/*.slang` with an entry point to `engine/shaders/spv/NAME.vert.spv` / `.frag.spv` / `.comp.spv` (slangc, SPIR-V 1.6, entry names kept). `spv/` is git-ignored.
- The renderer loads them at start-up from `Config.shader_dir`, relative to the working directory.

## Trial
- `engine/trials/render_demo`: `--headless`, `--size WxH`, `--frames N`, `--shot FILE`, plus `--resize-to WxH` (resize halfway), `--interior`, `--empty` (no instances, lights or HUD) and `--view N` (0 overview, 1 close to the crates, 2 high above the terrain). Windowed: WASD, mouse look, Space/C up/down, Shift fast, F11 fullscreen, a click captures the mouse, Esc quits. Prints frame time (average, and min/max after 30 warm-up frames), the frames over 1.5x the average and under 2 ms, `frame_interval` and the paced deltas' range.
- Presentation tests (N counts loop iterations, skipped ones included; each flag may repeat): `--fullscreen`, `--fullscreen-at N` (toggle), `--minimize-at N`, `--restore-at N`, `--resize-burst N` (six sizes three iterations apart, ending at 1024x640). For example:
  ```
  kotor/tools/ctxc run engine/trials/render_demo -- --frames 400 --minimize-at 60 --restore-at 160 --resize-burst 200 --minimize-at 260 --restore-at 263 --resize-burst 300 --shot engine/trials/render_demo/out/after_resize.png
  kotor/tools/ctxc run engine/trials/render_demo -- --fullscreen --frames 180 --fullscreen-at 60 --fullscreen-at 120 --shot engine/trials/render_demo/out/fullscreen.png
  ```
