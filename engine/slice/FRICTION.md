# Friction log

Every friction point of the slice build. Agents log into `friction/<topic>.md`; the manager merges here.

Entry form: **Area** · what happened · fix or workaround (commit) · suggested real fix.

## 1. Slang is not installed
- **Area:** toolchain, Slang.
- **What happened:** PLAN says shaders are Slang; the machine has `glslc` only.
- **Fix:** downloaded the v2026.23 release into `engine/third_party/slang-2026.23/` (git-ignored, 64 MB zip). `slangc -target spirv` and `-target metal` both work on a test shader.
- **Suggested real fix:** a `tools/fetch` step that downloads pinned third-party binaries by hash, so a fresh checkout builds.

## 2. No cmake
- **Area:** toolchain.
- **What happened:** Box3D builds with CMake; the machine has none.
- **Fix:** compile its C sources directly with gcc into a static archive (see `engine/phys`).
- **Suggested real fix:** keep third-party C builds as explicit gcc command lists in a build script; no CMake dependency.

## 3. No Vulkan SDK headers or validation layers
- **Area:** toolchain, Vulkan.
- **What happened:** only `vulkan-1.dll` and its import library exist.
- **Fix:** ctxlang declares the Vulkan externs and structs it uses by hand (`engine/vk`).
- **Suggested real fix:** generate the binding from `vk.xml`; install the SDK's validation layers for development machines.
