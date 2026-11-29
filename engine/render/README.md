# render: the seam

The game describes a frame as data; a backend draws it. Only `engine/render_vk` (namespace `rvk`) and `engine/vk` know Vulkan.

## Files
- `render/render.ctx`: the seam's types (`Frame`, `Camera`, `Sun`, `Sky`, `Fog`, `Instance`, `PointLight`, `HudItem`, `Config`, `MeshData`, `Vertex`, `Color`, `Rgba8`, `MeshId`, `Pixels`, `Size`) and helpers (`look_rotation`, `camera_forward/right/up`, `color_from_srgb`).
- `render/shapes.ctx`: `make_box`, `make_sphere`, `make_cylinder`, `make_capsule`, `make_plane_grid` → `MeshBuffers` (owned; `view_mesh` gives the `MeshData`, `free_mesh_buffers` frees).
- `render_vk/seam.ctx`: the functions, declared by the backend in namespace `render`; `render_vk/contract.ctx` checks their signatures.
- `platform/`: SDL2 (`sdl`) and `plat` (window, `Input` via `pump_events`, `is_key_down`, relative mouse, `Clock`).

## API
- `main` takes `mut gpu: render::Gpu` (the backend's capability: Vulkan + SDL) and `mut sdl: sdl::Sdl` for input.
- `render::create{ gpu, &fs, &mem, config }` → `Renderer`. `Config{ width, height, headless, title, shader_dir = "engine/shaders/spv", vsync }`. Headless: no window, no SDL video, no surface.
- `render::upload_mesh{ &r, mesh }` → `MeshId` (meshes live until destroy).
- `render::draw_frame{ &r, frame }`; windowed it also presents.
- `render::read_pixels{ &r }` → `Pixels` (RGBA8 sRGB, top row first; valid until the next renderer call). `render::save_screenshot{ &r, &fs, path }` writes a PNG.
- `render::resize{ &r, width, height }` on a window resize event (windowed, the drawable size wins). `render::set_window_size` asks for one.
- `render::destroy{ &r }`: waits idle, frees everything, closes the window.

## Conventions
- Z up, meters, right-handed. Camera `rot` identity looks along +Y; `Sun.direction` points toward the sun.
- `Color` is linear; `Rgba8` vertex colours are sRGB bytes.
- Positions are `world::Pos` everywhere. Per frame the backend computes each used cell's offset from the camera in f64 (`rvk::cell_offset`), writes it to a cell table, and the vertex shader adds instance local position + its cell's offset. Render space = world orientation with the camera at the origin.
- `interior` 0..1 fades out sun, sky ambient and fog, and fades in `ambient`.
- Up to 8 point lights (nearest to the camera), 65536 instances, 4096 cells per frame, 8192 meshes; more are dropped.

## The frame (render_vk/frame.ctx)
1. Wait for this frame-in-flight slot's fence (2 slots); acquire a swapchain image (windowed).
2. Fill the slot's mapped tables: `Globals` (uniform: camera basis + projection, sun, sky, fog, ambient, lights), `GpuInstance[]`, cell offsets.
3. Record, in one command buffer:
   - `[shadow]` stage 2 slot.
   - **scene**: sky (fullscreen triangle), then each instance (push constant = its index) into `hdr` RGBA16F + `depth` D32, reversed depth.
   - **post**: tonemap (exposure, ACES fit, sRGB encode, dither) `hdr` → `ldr` RGBA8 UNORM.
   - `[hud]` stage 2 slot: draws `Frame.hud` over `ldr` with load op LOAD.
   - **output**: windowed, blit `ldr` into the swapchain image (UNORM, so no second sRGB encode) and present; headless, `ldr` stays in TRANSFER_SRC for `read_pixels`.

## Adding a pass
- Write `engine/shaders/NAME.slang` with `vs_main`/`fs_main` (or `cs_main`), `#include "common.slang"` for the shared bindings.
- Load its modules and make its pipeline in `rvk::create_pipelines` (`PipelineDesc`: formats, depth, vertex input, culling).
- Add its targets to `create_targets`/`destroy_targets` (they follow resizes).
- Record it in `draw_frame` at its slot, with barriers: each target's transition from its last use in the previous pass (or the previous frame) to this one. The comments `[shadow]` and `[hud]` mark where those go.
- Descriptor set 0 is shared by every pass (pipelines.ctx header); a pass with other resources adds bindings there or its own set layout.

## Shaders
- `bash engine/shaders/build.sh` compiles every `engine/shaders/*.slang` with an entry point to `engine/shaders/spv/NAME.vert.spv` / `.frag.spv` / `.comp.spv` (slangc, SPIR-V 1.6, entry names kept). `spv/` is git-ignored.
- The renderer loads them at start-up from `Config.shader_dir`, relative to the working directory.

## Trial
- `engine/trials/render_demo`: `--headless`, `--size WxH`, `--frames N`, `--shot FILE`, plus `--resize-to WxH` (resize halfway) and `--interior`. Windowed: WASD, mouse look, Space/C up/down, Shift fast, Esc quits.
