# Slice design

The vertical slice of [../PLAN.md](../PLAN.md). Every agent reads this file first, then the PLAN sections its task names.
The living world (the streamed 16×16-cell world, simulation levels, navigation, schedules, animation) extends it: its contract is [WORLD_DESIGN.md](WORLD_DESIGN.md), its stages and numbers [WORLD_STATUS.md](WORLD_STATUS.md); an agent of that build reads WORLD_DESIGN.md after this file.
Doc style: PLAN.md's (bullets, one idea per line, decisions carry a `Why:`).

## Game: "The Lost Lantern"
- A small valley on heightfield terrain, 2×2 cells (256 m × 256 m), ringed by hills, in the south-west of a streamed world of 16×16 cells (2048 m × 2048 m): a pass, a road and its landmarks, a second settlement (Redbrook), people on schedules, a caravan (GAME.md).
- An outpost with an NPC, Warden Mara. She gives one quest through data records: fetch her lantern from the old mine.
- The mine is an Interior volume. A Trigger volume inside wakes a dormant sentinel (a glowing orb that then follows the player).
- Physics props (crates, barrels) to knock over. Pick-up items. Save and load.
- WASD + mouse look, Space jump, Shift run, E interact, 1–4 dialogue choices, Tab inventory, F5 save, F9 load, Esc quit.
- HUD: crosshair, interaction prompt, quest tracker, dialogue box, inventory.

## Layout and ownership
```
engine/
  base/          math (vectors, matrices, quaternions), png (read + write), ktx2 (read + write), small helpers
  platform/      SDL2 binding: window, input, time, Vulkan surface            (namespace sdl, plat)
  vk/            Vulkan externs and structs. Only render_vk uses it.           (namespace vk)
  render/        backend-neutral render interface: meshes, materials, textures, Frame, UI images (namespace render)
  render_vk/     the Vulkan backend: device, frame, post, the ui pass (ui/'s draw list), output, read-back (namespace rvk)
  render_vk/vis/ the renderer's pipeline: one file per subsystem; vis.ctx owns the pass order (namespace rvk)
  shaders/       Slang sources; compiled to SPIR-V by slangc into shaders/spv/ (ignored)
  shaders/vis/   the pipeline's Slang: the material library, lighting, RT, GI, sky, terrain
  meshopt/       meshoptimizer 0.24 binding: meshlets, vertex order, simplify  (namespace meshopt)
  stream/        async reads, the residency manager, cell manifests; std only   (namespace stream)
  nav/           navmesh tiles from collision, the cell and world graphs, HPA* routes (namespace nav)
  anim/          skeletons, clips, the graph, IK, the gameplay and visual poses   (namespace anim)
  gltf/          the GLB subset loader and a strict JSON reader                (namespace gltf, json)
  texture/       BC7/BC5/BC4 codecs, mip chains                                (namespace bcn, texture)
  phys/          Box3D binding (namespace b3) and the physics seam (namespace phys)
  data/          IDs, tables, text records, deltas                             (namespace data)
  world/         cell-local positions, terrain heightfields, volumes           (namespace world)
  trials/<name>/ small programs that prove one package (triangle, Box3D trial, texture_tool, ...)
  slice/         the game: build.ctx, main, game systems, content/ (records, PNGs), docs
  slice/assets_src/      Blender 5.2 scripts that write every model as GLB
  slice/content/models/  the GLBs, one per asset
  third_party/   downloads, one directory each, versions in VERSIONS.md
```
- A package never reaches into another package's internals. `render` does not import `data`, `phys` or `gltf`. `phys` does not import `data` or `render`. `data` imports neither. `gltf` never imports `render`; `render_vk` may use `meshopt` (PIPELINE.md, Seam rules). `stream` imports std only; `nav` imports `world`, `math` and std; `anim` imports `math` and std (WORLD_DESIGN.md).
- Only `slice/` joins them: it loads data, syncs physics, and builds the render frame. Its `view` turns GLB models and material records into render meshes and materials.
- The render pipeline's design contract: [../render_vk/PIPELINE.md](../render_vk/PIPELINE.md); its steps and measurements: [RENDER_STATUS.md](RENDER_STATUS.md).

Why: the PLAN's core rule. Each layer builds and tests without the others.

## Conventions
- **Axes:** right-handed, **Z up**. +X east, +Y north. Cells tile the XY plane.
- **Units:** meters, seconds, radians, kilograms.
- **Cell size:** 128 m. Terrain: 257² samples per cell at 0.5 m, shared edges.
- **Position** (`world::Pos`): `cx: i32, cy: i32` plus local `x, y, z: f32` with `0 <= x, y < 128`. Always normalized after a change.
- **Helpers:** `world::normalize_pos`, `world::offset_pos{ p, d }`, `world::delta_pos{ a, b } -> Vec3` (a − b in meters, computed cell difference first).
- **No f32 world coordinates anywhere in data.** Physics and render each convert at their seam.
- **Fixed tick:** 60 Hz. All simulation (game logic, physics) advances only in ticks. Deterministic: no wall-clock reads inside a tick.
- **Names:** functions are verbs (`load_cell`, `write_record`), never nouns.
- **Memory:** std `heap` for long-lived data, arenas for per-frame scratch.
- **`math`** is `engine/base/math.ctx` (f32 vectors, matrices, quaternions). libm and the float-bits fns are std's, through `use std::math as libm` (`libm::sqrtf`).

## Frame loop (in slice/)
```
input ─► game logic (data only) ─► requests ─► physics step ─► write-back to data ─► events ─► game logic
                                                                                      │
                               render prep (reads data, blends prev/current) ─► render::Frame ─► backend
```
- Windowed: accumulate real time, run 0..n ticks, render once with `alpha` = leftover / tick.
- Headless: a script says how many ticks to run. Render only when a screenshot is asked for.
- Render prep is a pure function of data + alpha. It never writes data.
- Everything interpolates, the camera's position included. The camera's orientation is ahead of the data: mouse motion not yet consumed by a tick is added on top (`view::Look`), so looking is immediate at any frame rate.
- Extrapolating the camera's position (PLAN, Render smoothing) is excluded. Reason: time. Interpolation is always correct and one tick (16.7 ms) behind. Whether that delay shows in play is unjudged: the build ran unattended.

## Data (engine/data + slice schema)
- **ID:** `u64`. Authored IDs: top bit 0, written in records, never change. Runtime IDs: top bit 1, from a counter stored in the save.
- **Record (text):** `kind id name { field = value ... }`. Values: integer, float, string, bool, `#id` reference, `@name` reference (resolved to an ID at load), vectors, lists.
- **Layers:** Definition records (item, prop, npc, quest, dialogue, mesh, collision). Placement records (an instance of a definition at a `world::Pos`). State (the delta).
- **Tables:** one table per component, keyed by ID. Systems loop over rows. References are IDs.
- **Baseline:** tables as loaded from authored records. **Delta** = current tables vs baseline: changed components whole, runtime entities in full, tombstones for destroyed authored placements.
- **Save = delta as text.** The same file format starts a playtest (`--state`).
- **No hidden state:** quest stage, dialogue position, timers, activation are components.
- `engine/data` is generic machinery. The game's components and their record codecs live in `slice/`.

## Physics seam (engine/phys)
- `b3`: raw Box3D C API externs. `phys`: the seam the game uses. Nothing else calls `b3`.
- Physics runs in a **local frame**: origin at a cell corner (`phys` holds the origin cell). `phys` converts `world::Pos` ↔ local f32.
- Origin shift only between steps.
- The slice syncs: load builds bodies from data; after each step it writes positions and velocities back; events become data.
- One writer: while a body is in physics, only physics writes its transform. Teleports are requests applied before the next step.

## Render seam (engine/render)
- **One renderer behind the seam:** PLAN's pipeline (render_vk/PIPELINE.md): meshlets, two-phase GPU occlusion culling, a visibility buffer, the material library, a thin G-buffer, deferred lighting with a clustered light grid, RT shadows, GI, the Hillaire sky, forward+ glass, TAA; then post (tonemap), the HUD and output. Why: it covers everything the slice draws. The forward renderer the slice started with (sun, a 2-cascade shadow map, gradient sky, unshadowed point lights) stood beside it as the reference for the pipeline's steps and is removed; the tests' references are now the renderer's own: stored goldens, analytic pictures, a run with no renderer (README.md, Tests).
- **Once, at load** (view/README.md, Signatures): meshes (`MeshData`: vertices, UVs, `sections`, each a material); textures (`upload_texture`: RGBA8, R8, BC7, BC5, BC4 with mips, from KTX2 files); materials (`upload_material`: shading model, factors, texture indices, alpha mode; from `material` records); terrain layers (`set_terrain_layers`, from `terrain_layer` records) and a `terrain` material per cell (its index map); **static instances** (`set_static_instances`: terrain cells flagged `occluder`, scatter, and with models the static entities). Why: PLAN, Positions ("static instances are never rewritten"); the renderer keeps them on the GPU and builds the RT scene's static part once.
- **Per frame, a `Frame`:** camera (`world::Pos`, orientation, FOV, near, far), sun, fog, `atmosphere` (the sky; defaults), exposure (the view raises it inside an Interior: a look decision, view/README.md), time; the instances that move or change (`world::Pos`, rotation, scale, tint, emissive, `id` for motion vectors, `occluder`, `casts_shadow`, `viewmodel`, `hidden`); point lights (`casts_shadows`); `viewmodel` (its FOV and depth squeeze); `interiors` (each Interior volume's box, cuts and portals: GI's probe volumes); HUD items (rects, text).
- **Flags the view sets:** `Instance.viewmodel` (the carried lantern, drawn warped in view space) and `Instance.hidden` (its world body: shadows and bounce light, never drawn); `PointLight.casts_shadows` (default true).
- The backend computes each cell's offset from the camera cell in `f64`, then instance position = local offset + cell offset (PLAN, Positions). The RT scene and GI key by cell the same way (PIPELINE.md, RT space, GI).
- Always renders to an offscreen target. A window presents it; headless reads it back. Screenshot = read back + PNG; a shot first waits for the RT scene and settles GI (`is_scene_ready`, `settle`), so it doesn't depend on what was drawn before.
- The device requires ray queries, acceleration structures and mesh shaders (render/README.md, Device), so every run that draws, headless shots included, needs such a GPU; a headless run without a shot creates no renderer.
- Shaders are Slang (`engine/shaders/*.slang`, `engine/shaders/vis/*.slang`), compiled by `engine/third_party/slang-2026.23/bin/slangc.exe` to SPIR-V.
- **Out of scope for the slice**, each with its reason:
  - Metal backend (and macOS, Linux builds): time.
  - The upscaler (FSR through its C API, or our own temporal upscaling). Reason: the user stopped the render slice after TAA; RENDER_STATUS.md, Open issues.
  - CDLOD morphing on a GPU quadtree: far terrain is node tiles with skirts, selected on the CPU (PIPELINE.md, Far terrain; WORLD_STATUS.md, Decisions).
  - GPU grass, clouds, froxel fog, weather: not in the slice's render steps (PIPELINE.md, Terrain and Sky).
  - Four sun cascades and a local-light shadow atlas: the RT scene holds the terrain to the horizon (the near cells and the far nodes), so one ray per pixel toward the sun replaces the cascades, and a shadow ray for each pixel's 4 most important point lights the atlas (PIPELINE.md, RT scene).
  - Decals, particles, water, hair and eye models, skin's SSS pass: GAME.md has none of them, or one character in daylight (PIPELINE.md, Frame, Transparents).
  - Vertex animation textures and impostors for distant actors: far actors are skinned like near ones up to a cap of 64 (view/README.md, Skinned people). Skinning and skinned BLAS refits are in (PIPELINE.md, Skinning).
  - The leak check, and culling, sound and AI through portals: README.md, Out of scope.
  - Each further exclusion: PIPELINE.md's Excluded lists.

## Headless and LLM access (slice executable)
```
slice [--headless] [--size WxH] [--state FILE] [--script FILE] [--frames N] [--shot FILE] [--dump FILE]
```
- `--state FILE`: apply a delta over authored data before the first tick.
- `--script FILE`: one command per line: `step N`, `hold KEY`, `release KEY`, `press KEY`, `look YAW PITCH`, `goto NAME`, `teleport ...`, `shot FILE`, `dump FILE`, `save FILE`, `load FILE`, `expect ...`. A failed `expect` exits 1.
- `--dump FILE`: write every table as text records.
- Output names records by ID and name.

## Toolchain
- Compiler: `kotor/tools/ctxc` from the repository root (Git Bash). `ctxc check DIR` first, then `ctxc run DIR -- ARGS` or `ctxc exe DIR -o OUT`.
- C compiler: msys64 mingw64 gcc 15 (`/g/Dev/msys64/mingw64/bin` first on PATH). No cmake.
- Vulkan: `vulkan-1.dll` + `libvulkan-1.dll.a` (link `vulkan-1`). Externs declared in ctxlang (`engine/vk`); msys2's headers (`G:\Dev\msys64\mingw64\include\vulkan`) are a reference only: `vk::check_layout` checks every struct's size against them at start-up.
- Validation: msys2's `VK_LAYER_KHRONOS_validation` (in `G:\Dev\msys64\mingw64\bin`). `ENGINE_VALIDATE=1` turns it on; run.sh points `VK_ADD_LAYER_PATH` at it. `tests/run_all.sh` runs every line that creates a renderer and isn't timing-sensitive under it: a validation error fails the line (the game exits 3). "Verified" means zero validation errors (engine/render/README.md, Validation).
- GPU on this machine: RTX 4090 (ray queries, mesh shaders: the device fails without them).
- SDL2: msys64 (`-lSDL2`, `SDL2.dll` in `/g/Dev/msys64/mingw64/bin`).
- meshoptimizer 0.24: sources in `engine/third_party/meshoptimizer-0.24/`; `bash engine/meshopt/build_meshopt.sh` builds `build/libmeshopt.a` once (g++, no libstdc++ left); the slice links it (`build.ctx`). run.sh does not build it.
- Textures: `kotor/tools/ctxc run engine/trials/texture_tool -- build` writes the KTX2 sets into the derived-data cache `engine/slice/out/derived/textures` (rebuilds only what changed); run.sh runs it before building the game. KTX-Software (msys2, tools only) validates the files; Zstandard (msys2, static) links only into programs that write or unpack Zstd.
- Blender 5.2 (`C:\Program Files\Blender Foundation\Blender 5.2\blender.exe`): `engine/slice/assets_src/build_assets.sh` writes every model to `content/models/`. Not part of the game's build: the GLBs are committed.
- Versions of every download: `engine/third_party/VERSIONS.md`.

## Rules for every agent
- Work only in the directories your brief gives you. Never edit `ctxlang/`, `kotor/`, `ui/` (read-only prior art; copy what you need into `engine/`).
- Never run `git add`, `commit`, `stash`, `checkout`, `reset` or any history command. Reading other branches with `git show branch:path` is fine. The manager commits.
- A compiler or std bug that blocks you: work around it in your code and log it. If no workaround exists, stop and report a minimal repro.
- Friction log: append every friction point to `engine/slice/friction/<your-topic>.md` as you hit it. Each entry: **Area** (ctxlang, std, toolchain, Box3D, Vulkan, Slang, plan), **What happened**, **Fix or workaround**, **Suggested real fix**. Include places where PLAN.md or this file was wrong or underspecified.
- Don't parse ctxlang in Python. Python only for throwaway checks.
- Never write "v1", "for now" or "later". Solve it, or name the exclusion with its reason.
- Don't report something as working that you haven't run. Visual work is verified by rendering a PNG and looking at it with the Read tool.
- Keep command output short (`| tail -20`). Final report: under 300 words, with exact commands that prove the acceptance check.
