# render: the seam

The game describes a frame as data; a backend draws it. Only `engine/render_vk` (namespace `rvk`) and `engine/vk` know Vulkan.

## Files
- `render/render.ctx`: the seam's types (`Frame`, `Camera`, `Sun`, `Sky`, `Fog`, `Instance`, `PointLight`, `HudItem`, `Config`, `MeshData`, `Vertex`, `Color`, `Rgba8`, `MeshId`, `Pixels`, `Size`), helpers (`look_rotation`, `camera_forward/right/up`, `color_from_srgb`) and text metrics (`GLYPH_SIZE`, `text_scale`, `line_height`, `measure_text`, `measure_text_height`).
- `render/shapes.ctx`: `make_box`, `make_sphere`, `make_cylinder`, `make_capsule`, `make_plane_grid`, `make_heightfield` → `MeshBuffers` (owned; `view_mesh` gives the `MeshData`, `free_mesh_buffers` frees).
- `render/font8x8.ctx`: the HUD font (font8x8_basic, public domain; `engine/third_party/font8x8-8e279d2/`).
- `render_vk/seam.ctx`: the functions, declared by the backend in namespace `render`; `render_vk/contract.ctx` checks their signatures.
- `render_vk/`: `device.ctx` (device, buffers, images), `swapchain.ctx`, `pipelines.ctx`, `backend.ctx` (state, targets, uploads), `frame.ctx` (tables, scene/post/output passes, culling), `shadow.ctx` (cascades, shadow pass), `hud.ctx` (HUD pass).
- `platform/`: SDL2 (`sdl`) and `plat` (window, `Input` via `pump_events`, `is_key_down`, relative mouse, `Clock`).

## API
- `main` takes `mut gpu: render::Gpu` (the backend's capability: Vulkan + SDL) and `mut sdl: sdl::Sdl` for input.
- `render::create{ gpu, &fs, &mem, config }` → `Renderer`. `Config{ width, height, headless, title, shader_dir = "engine/shaders/spv", vsync }`. Headless: no window, no SDL video, no surface.
- `render::upload_mesh{ &r, mesh }` → `MeshId` (meshes live until destroy; their bounding sphere is computed here, for culling).
- `render::draw_frame{ &r, frame }`; windowed it also presents. A frame with no instances, lights or HUD items is fine.
- `render::read_pixels{ &r }` → `Pixels` (RGBA8 sRGB, top row first, HUD included; valid until the next renderer call). `render::save_screenshot{ &r, &fs, path }` writes a PNG.
- `render::resize{ &r, width, height }` on a window resize event (windowed, the drawable size wins). `render::set_window_size` asks for one. `render::output_size{ r }`: the size frames (and HUD coordinates) are in.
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

## The frame (render_vk/frame.ctx)
1. Wait for this frame-in-flight slot's fence (2 slots); acquire a swapchain image (windowed).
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
- `engine/trials/render_demo`: `--headless`, `--size WxH`, `--frames N`, `--shot FILE`, plus `--resize-to WxH` (resize halfway), `--interior`, `--empty` (no instances, lights or HUD) and `--view N` (0 overview, 1 close to the crates, 2 high above the terrain). Windowed: WASD, mouse look, Space/C up/down, Shift fast, Esc quits. Prints frame time (average, and min/max after 30 warm-up frames).
