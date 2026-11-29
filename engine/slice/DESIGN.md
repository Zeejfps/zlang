# Slice design

The vertical slice of [../PLAN.md](../PLAN.md). Every agent reads this file first, then the PLAN sections its task names.
Doc style: PLAN.md's (bullets, one idea per line, decisions carry a `Why:`).

## Game: "The Lost Lantern"
- A small valley on heightfield terrain, 2×2 cells (256 m × 256 m), ringed by hills.
- An outpost with an NPC, Warden Mara. She gives one quest through data records: fetch her lantern from the old mine.
- The mine is an Interior volume. A Trigger volume inside wakes a dormant sentinel (a glowing orb that then follows the player).
- Physics props (crates, barrels) to knock over. Pick-up items. Save and load.
- WASD + mouse look, Space jump, Shift run, E interact, 1–4 dialogue choices, Tab inventory, F5 save, F9 load, Esc quit.
- HUD: crosshair, interaction prompt, quest tracker, dialogue box, inventory.

## Layout and ownership
```
engine/
  base/          math (vectors, matrices, quaternions), png (read + write), small helpers
  platform/      SDL2 binding: window, input, time, Vulkan surface            (namespace sdl, plat)
  vk/            Vulkan externs and structs. Only render_vk uses it.           (namespace vk)
  render/        backend-neutral render interface: meshes, Frame, HUD          (namespace render)
  render_vk/     the Vulkan backend                                            (namespace rvk)
  shaders/       Slang sources; compiled to SPIR-V by slangc into shaders/spv/ (ignored)
  phys/          Box3D binding (namespace b3) and the physics seam (namespace phys)
  data/          IDs, tables, text records, deltas                             (namespace data)
  world/         cell-local positions, terrain heightfields, volumes           (namespace world)
  trials/<name>/ small programs that prove one package (triangle, Box3D trial, ...)
  slice/         the game: build.ctx, main, game systems, content/ (records, PNGs), docs
  third_party/   downloads, one directory each, versions in VERSIONS.md
```
- A package never reaches into another package's internals. `render` does not import `data` or `phys`. `phys` does not import `data` or `render`. `data` imports neither.
- Only `slice/` joins them: it loads data, syncs physics, and builds the render frame.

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
- **`math`** is `engine/base/math.ctx` (f32 vectors, matrices, quaternions). It hides std's `math`.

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
- The game hands `render` a `Frame`: camera (`world::Pos`, orientation, FOV), sun, fog, sky, mesh instances (`world::Pos`, rotation, scale, tint), point lights, HUD items (rects, text).
- The backend computes each cell's offset from the camera cell in `f64`, then instance position = local offset + cell offset (PLAN, Positions).
- Always renders to an offscreen target. A window presents it; headless reads it back. Screenshot = read back + PNG.
- Shaders are Slang (`engine/shaders/*.slang`), compiled by `engine/third_party/slang-2026.23/bin/slangc.exe` to SPIR-V.
- **Out of scope for the slice (reason: time):** visibility buffer, meshlets, GPU culling, RT GI, clustered lights, TAA, CDLOD, Metal backend. The slice draws forward: sun + shadow map + fog + sky + point lights.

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
- Vulkan: `vulkan-1.dll` + `libvulkan-1.dll.a` (link `vulkan-1`). No SDK headers, no validation layers: declare externs in ctxlang.
- GPU on this machine: RTX 4090.
- SDL2: msys64 (`-lSDL2`, `SDL2.dll` in `/g/Dev/msys64/mingw64/bin`).

## Rules for every agent
- Work only in the directories your brief gives you. Never edit `ctxlang/`, `kotor/`, `ui/` (read-only prior art; copy what you need into `engine/`).
- Never run `git add`, `commit`, `stash`, `checkout`, `reset` or any history command. Reading other branches with `git show branch:path` is fine. The manager commits.
- A compiler or std bug that blocks you: work around it in your code and log it. If no workaround exists, stop and report a minimal repro.
- Friction log: append every friction point to `engine/slice/friction/<your-topic>.md` as you hit it. Each entry: **Area** (ctxlang, std, toolchain, Box3D, Vulkan, Slang, plan), **What happened**, **Fix or workaround**, **Suggested real fix**. Include places where PLAN.md or this file was wrong or underspecified.
- Don't parse ctxlang in Python. Python only for throwaway checks.
- Never write "v1", "for now" or "later". Solve it, or name the exclusion with its reason.
- Don't report something as working that you haven't run. Visual work is verified by rendering a PNG and looking at it with the Read tool.
- Keep command output short (`| tail -20`). Final report: under 300 words, with exact commands that prove the acceptance check.
