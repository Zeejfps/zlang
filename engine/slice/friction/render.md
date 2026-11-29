# Friction: render core (platform, vk, render, render_vk, shaders)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. Every Vulkan declaration by hand
- **Area:** Vulkan, toolchain.
- **What happened:** no headers (FRICTION.md, 3): ~45 structs, ~70 extern fns and ~200 constants typed from memory of the 1.3 spec into `engine/vk/vk.ctx`. Struct sizes and key offsets can be checked (`vk::check_layout`, `@size_of`/`@offset_of`, run at start-up), enum and flag values can't: a wrong one is a silent misbehaviour or a driver crash.
- **Fix:** `check_layout` against the C sizes computed by hand; each feature tested by rendering a PNG. All layouts were right first time, but only because the set is small.
- **Suggested real fix:** generate `engine/vk` from the registry's `vk.xml` (a ctxlang tool, not Python): structs with `s_type` defaults, enums, flags, commands, and the size checks.

## 2. No validation layers
- **Area:** Vulkan, toolchain.
- **What happened:** synchronization and usage mistakes are invisible: NVIDIA's driver tolerates most of them. One real write-after-write hazard (the depth target's barrier without `src_access_mask`) was found only by reading the barriers again.
- **Fix:** every barrier reviewed by hand; frame graph kept to four fixed passes with one transition each (render_vk/backend.ctx's header).
- **Suggested real fix:** install the Vulkan SDK's `VK_LAYER_KHRONOS_validation` on dev machines and enable it with a `--validate` flag (instance layer + debug messenger, printed through the renderer's log).

## 3. An extern union can't be a field default
- **Area:** ctxlang.
- **What happened:** `clear_value: ClearValue = ClearValue{ color = [...] }` in `vk::RenderingAttachmentInfo` is an error: a default is a const, and a const can't hold an extern union (spec §12, Untagged unions, rule 5). Every attachment literal must spell its clear value, even with DONT_CARE.
- **Fix:** no default on that field; each literal gives one.
- **Suggested real fix:** allow an extern union literal (one field set, the rest zero) as a const: its bytes are fully known.

## 4. No cast from a read-only pointer to a writable one
- **Area:** ctxlang.
- **What happened:** `render::MeshData` holds read-only views (`[]Vertex`, `[]u32`), the right type for `upload_mesh`. A generator that allocates the arrays can't free them through a MeshData: `@cast(*mut u8, p)` of a `*T` is refused (spec §13).
- **Fix:** the generators return `render::MeshBuffers` (owning `[]mut` arrays); `render::view_mesh` makes the MeshData. One more type and call at each use.
- **Suggested real fix:** none for the language (the rule is sound); noted so the seam's shape is understood.

## 5. Pointer arithmetic takes only usize, indexing any integer
- **Area:** ctxlang.
- **What happened:** `(keys + scancode).*` with an `i32` scancode is "expected usize, got i32", while `xs[scancode]` takes the i32 as it is (quickref, Types).
- **Fix:** `(keys + @as(usize, scancode)).*`.
- **Suggested real fix:** let `p + n` take any integer type, as an index does (panicking below 0 in checked builds is not possible for raw pointers, so at least a signed offset as C allows).

## 6. `fs::read_all` memory is byte-aligned; SPIR-V needs 4
- **Area:** std.
- **What happened:** `vkCreateShaderModule` reads `uint32_t` words; `read_all` asks its allocator for align 1, so nothing promises 4-byte alignment.
- **Fix:** copy the bytes into an `alloc::make(u32)` buffer before creating the module.
- **Suggested real fix:** `fs::read_all` takes an `align` (default 1), or std gains `read_all_words`.

## 7. Slang: entry point names
- **Area:** Slang.
- **What happened:** nothing broke; noted for the next agent. `slangc -fvk-use-entrypoint-name` keeps `vs_main`/`fs_main` in the SPIR-V, which the pipeline names (`build.sh` passes it). `#include`, `[[vk::location(n)]]`, `[[vk::binding(b, s)]]`, `[[vk::push_constant]]`, `StructuredBuffer` (std430) and `Texture2D.Load` (no sampler) all compile to SPIR-V 1.6 the NVIDIA driver takes; no GLSL fallback was needed.
- **Fix:** none needed.
- **Suggested real fix:** none.

## 8. math's projection is GL-style; render avoids matrices on the GPU
- **Area:** plan.
- **What happened:** `math::mat4::perspective` maps depth to -1..1 with Y up; Vulkan wants 0..1 and Y down, and reversed depth is better for a large world.
- **Fix:** the shaders take the camera basis and projection scales (`rvk::Globals`) and project by hand: reversed depth (1 at near, 0 at far, `COMPARE_OP_GREATER`, D32), Y flipped. No column/row-major question between ctxlang and Slang arises. The shadow pass (stage 2) will need a matrix: add `math::mat4::perspective_vk`/`ortho_vk` then, and pass matrices with an explicit `-matrix-layout-column-major` in build.sh.
- **Suggested real fix:** DESIGN.md, Render seam: "render space = world orientation, camera at the origin; clip space is the backend's".

## 9. Conventions PLAN.md and DESIGN.md left open
- **Area:** plan.
- **What happened:** the seam needed decisions the docs don't make.
- **Fix (decided here, documented in engine/render/README.md):**
  - Camera: `rot` = identity looks along +Y (north), +X right, +Z up; `render::look_rotation{ yaw, pitch }` builds one.
  - `Sun.direction` points from the scene toward the sun.
  - Colours: `render::Color` is linear; vertex colours (`Rgba8`) are sRGB bytes, decoded in the shader.
  - The renderer owns the window (Config has the title); input goes through `plat` directly, since SDL's events are global.
  - `render::Gpu` is a capability the backend declares in namespace `render` (`{ ..vk::Vk, ..sdl::Sdl }`), so `main` takes `mut gpu: render::Gpu` and the game never names Vulkan.
  - Instance tables are rebuilt each frame from `Frame.instances`: "static instances are never rewritten" (PLAN, Positions) is a property of the GPU-driven renderer, out of scope for the slice.
- **Suggested real fix:** copy these bullets into DESIGN.md's Render seam section.

## 10. Frame time on a 143 Hz monitor
- **Area:** plan.
- **What happened:** the brief's "vsync-limited" check: FIFO presents at the display's rate, here 143 Hz (6.99 ms), not 60. The first frames fill the swapchain's queue unthrottled, so a short run's average is below the refresh interval.
- **Fix:** the demo prints the average after 30 warm-up frames with min and max (steady runs: 6.86 to 7.05 ms; a single 14-20 ms hitch can appear around frame 11, while the window is first shown).
- **Suggested real fix:** none.
