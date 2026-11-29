# Friction log

Every friction point of the slice build. Agents log into `friction/<topic>.md`; the manager merges here.

Entry form: **Area** · what happened · fix or workaround (where it lives) · suggested real fix · source.

## Top friction

Most important first.

1. **31**: seams between Box3D height fields: three tries failed; fixed only by patching Box3D.
2. **30**: Box3D height fields are Y up; the rotated field made rays miss 127 in 200 and the character flicker between grounded and airborne.
3. **8**: no reflection: every component is listed in six places; a missed line silently drops it from saves.
4. **38, 39, 82**: Vulkan typed by hand with no validation layers: wrong enum values, `s_type`s and hazards are silent.
5. **40, 89**: frame pacing slipped for whole runs (fence-braked CPU), and after a stall wall deltas read near zero; present-wait and `render::pace_delta` fix the first, render reporting vblanks per present would fix the second. Every frame loop needs both.
6. **88**: mouse look sampled on wall time while positions move on the game clock: 223 of 719 frames judder. DESIGN.md's Frame loop doesn't name the look's clock.
7. **9**: `try` with a local heap is rejected; two agents restructured `main` around it.
8. **10**: the literal-order check refuses two getters or two allocations in one literal; two agents hit it.
9. **27**: ctxc doesn't relink after a linked C archive changes: a fix looks like it did nothing.
10. **21**: std lists panic on a size-0 type, the natural form of a tag component.

## By area

| Area | Count | Entries |
|---|---|---|
| ctxlang | 19 | 4–20, 83, 84 |
| std | 7 | 21–26, 85 |
| toolchain | 6 | 1, 2, 3, 27–29 |
| Box3D | 10 | 30–37, 86, 90 |
| Vulkan | 6 | 38–40, 81, 82, 89 |
| Slang | 1 | 41 |
| plan | 42 | 42–80, 87, 88, 91 |

Entries naming two areas sit under the first. Entries 1–3 are the manager's and keep their numbers.

# ctxlang

## 4. No zero value of a generic T
- **Area:** ctxlang.
- **What happened:** `let mut z: T` in a generic fn is "`z` may be read before it is assigned", even where every instance has a zero value. A tag table can't make the T it returns.
- **Fix or workaround:** keep a copy of the last row put (see 21); `engine/data/table.ctx`.
- **Suggested real fix:** allow `let mut z: T` in generic code, checked per instance (an error at the use that gives T without a zero value).
- Source: data.md 2.

## 5. Error payloads that point into an arena outlive it
- **Area:** ctxlang.
- **What happened:** `main` returning `!i32` with an error whose `[]u8` payload points into a record arena prints empty fields: the `defer` releasing the arena runs before the runtime writes the error. The escape check covers locals, not allocator lifetimes (spec §14 says so).
- **Fix or workaround:** the demo's `main` keeps the arenas and calls `run_demo`, writing its error to stderr before the defers run (`engine/trials/data_demo/main.ctx`). `engine/data/README.md` says: report a data error before freeing its arena.
- **Suggested real fix:** none in the language short of region types; the runtime writes a `main` error before running main's defers, which makes the common case right.
- Source: data.md 4.

## 6. A codec's fn type needs `from rec`
- **Area:** ctxlang (escape check).
- **What happened:** `read: fn{ rec: Record } -> !T` rejects every codec: its errors (`missing_field{ name = rec.name, ... }`) point into the record. The message says exactly what to write.
- **Fix or workaround:** `read: fn{ rec: Record } -> !T from rec` (`engine/data`). Correct anyway: a row may hold a string of its record.
- **Suggested real fix:** none; the error was good.
- Source: data.md 5.

## 7. A `#write` fn per sink
- **Area:** ctxlang.
- **What happened:** for IDs to print as `#1001` everywhere (stdout, stderr, builders, error payloads) `data` needs three `#write` fns, one per sink type (`utf8::Builder(S)`, `Io`, `io::Stderr`). A writer for a type isn't shared across sinks.
- **Fix or workaround:** the three fns, each one line over `format_id` (`engine/data/id.ctx`).
- **Suggested real fix:** a writer form that writes to any sink through one generic text-sink interface (a `#write` fn over a `fmt::Sink` capability std's sinks all accept).
- Source: data.md 6.

## 8. Every component is listed in six places (no reflection)
- **Area:** ctxlang (no reflection), plan.
- **What happened:** each component needs a codec (read fn, write fn, codec fn: 10–15 lines) and a line in the world's `new`, `free`, `destroy_entity`, `diff_world`, `apply_world`, `dump_world`, `equal_worlds`. A missing line in `diff_world` silently drops that component from saves; in `destroy_entity` it leaves orphan rows. Consts can't hold fn values, so a codec is a fn returning a `Codec` struct, not a const.
- **Fix or workaround:** written by hand (`engine/trials/data_demo`, `engine/slice/game/schema.ctx`).
- **Suggested real fix:** a generator (`build::gen_file` + `build::declarations`, on other branches) that reads the component structs and writes the codecs (field name = struct field name, type → `get_*`/`put_*`) and the per-world table list once. Field renames then need a migration hook, which the generator also stubs.
- Source: data.md 7.

## 9. `try` with a local heap: "an error that may hold the address of local `h`"
- **Area:** ctxlang (escape check).
- **What happened:** with `let mut h = heap::new{ &mem }`, `try load_test_world{ heap = &h, ... }` in a `#test` fn, and `try game::load_world{ heap = &h, ... }` in a stub `main`, are rejected: the inferred error set of `load_world` may point into its arguments (data's errors point into the records arena), and the check can't tell `recs` from `heap`.
- **Fix or workaround:** the test fixture returns `game::World` with `try!` (a load failure panics, failing the test; `engine/slice/game/fixture_test.ctx`). Each `main` reserves the arenas and the heap, then calls `run{ &h, ... } iferr`, passing `h` down as a `mut` field (data_demo, game_logic and view_demo trials).
- **Suggested real fix:** track `from` per argument for errors as for results (`-> !T from recs`), so an error pointing into `recs` doesn't count against `heap`.
- Source: game.md 4, view.md 1.

## 10. The literal-order check: two changes of one capability in a literal
- **Area:** ctxlang.
- **What happened:**
  - Every Box3D extern fn takes `mut box3d: Box3d`, so two getters in one literal (`linear_velocity = b3Body_GetLinearVelocity{ &w.physics, ... }, angular_velocity = ...`) are "both change `w.physics` in one literal". Getters change nothing.
  - `Field{ heights = try alloc::make(...){ &heap }, materials = try alloc::make(...){ &heap } }` is an error (both change `heap`; the order of fields would decide). The message says exactly what to do.
- **Fix or workaround:** a `let` per call before the literal (`engine/phys/phys.ctx` read_state and collect_moved; `engine/slice/terrain/load.ctx`).
- **Suggested real fix:** a read-only capability field (`box3d: Box3d` without `mut`) for extern fns that only read, or exempt fieldless capabilities from the check; for real changes, evaluate literal fields in written order and allow it.
- Source: box3d.md 7, terrain.md 7.

## 11. A void* context needs a cast at both ends
- **Area:** ctxlang.
- **What happened:** Box3D's callbacks hand back a `void *context`. The callback type is shared by every caller, so it can't name one caller's struct: b3 types it `?*mut u8`, the caller passes `@cast(*mut u8, &gather)` and the callback casts back. Works, unchecked both ways.
- **Fix or workaround:** as described (`engine/phys/character.ctx`, `engine/phys/phys.ctx` overlap).
- **Suggested real fix:** a generic callback type (`extern fn(T){ ..., context: *mut T }`) checked at the registration call, or a documented idiom in spec §18.
- Source: box3d.md 8.

## 12. No non-ASCII in string literals
- **Area:** ctxlang.
- **What happened:** `"heights must be 257 × 257"` is a compile error ("non-ASCII character '×' in literal; use a \x escape"), while comments take UTF-8.
- **Fix or workaround:** wrote `x` (`engine/phys`).
- **Suggested real fix:** allow UTF-8 in literals of type `[]u8`/`strlit` (they are bytes either way), or say so in quickref's Printing and text.
- Source: box3d.md 10.

## 13. An extern union can't be a field default
- **Area:** ctxlang.
- **What happened:** `clear_value: ClearValue = ClearValue{ color = [...] }` in `vk::RenderingAttachmentInfo` is an error: a default is a const, and a const can't hold an extern union (spec §12, Untagged unions, rule 5). Every attachment literal spells its clear value, even with DONT_CARE.
- **Fix or workaround:** no default on that field; each literal gives one (`engine/vk/vk.ctx`, `engine/render_vk`).
- **Suggested real fix:** allow an extern union literal (one field set, the rest zero) as a const: its bytes are fully known.
- Source: render.md 3.

## 14. A read-only view can't free what it points to
- **Area:** ctxlang, std.
- **What happened:**
  - `render::MeshData` holds read-only views (`[]Vertex`, `[]u32`), the right type for `upload_mesh`. A generator that allocates the arrays can't free them through a MeshData: `@cast(*mut u8, p)` of a `*T` is refused (spec §13).
  - `world::Heightfield.heights` started as `[]u16`; the loader that allocated it can't hand it to `alloc::resize` (it takes `[]mut T`) without `@cast`. Same for a `ScatterRule`'s lists.
- **Fix or workaround:** generators return `render::MeshBuffers` (owning `[]mut` arrays) and `render::view_mesh` makes the MeshData (`engine/render/shapes.ctx`); Heightfield's arrays are `[]mut`; the terrain loader keeps the rule lists' `[]mut` slices in an `OwnedRule` beside the rule (`engine/slice/terrain/load.ctx`).
- **Suggested real fix:** none for the language (the rule is sound); a note in quickref's Memory section: "keep the `[]mut` you allocated; a read-only view can't free".
- Source: render.md 4, terrain.md 6.

## 15. Pointer arithmetic takes only usize, indexing any integer
- **Area:** ctxlang.
- **What happened:** `(keys + scancode).*` with an `i32` scancode is "expected usize, got i32", while `xs[scancode]` takes the i32 as it is (quickref, Types).
- **Fix or workaround:** `(keys + @as(usize, scancode)).*` (`engine/platform/plat.ctx`).
- **Suggested real fix:** let `p + n` take any integer type, as an index does; raw pointers can't panic below 0, so at least a signed offset as C allows.
- Source: render.md 5.

## 16. A union variant's fields can't have defaults
- **Area:** ctxlang.
- **What happened:** an optional drop shadow on `render::HudItem::text` as `text{ ..., shadow: bool = false }` is "a union variant's field can't have a default: only a struct's can", and `..` in a variant literal is refused. Adding a field breaks every caller's `HudItem::text{ ... }`.
- **Fix or workaround:** a new variant, `HudItem::text_shadow{ x, y, size, color, shadow, text }` (`engine/render/render.ctx`). Constructing literals keep compiling; a caller's exhaustive `match` on HudItem would not (none exists).
- **Suggested real fix:** allow defaults (and `..`) on variant payload fields, as on struct fields: a payload is a struct in all but name.
- Source: render.md 11.

## 17. Adding only defaulted fields still breaks literals without `..`
- **Area:** ctxlang, plan.
- **What happened:** adding `Sun.casts_shadows`, `Sun.shadow_distance` and `Instance.casts_shadow` (all defaulted) broke the demo's `Sun{ ... }` and `Instance{ ... }` literals, which named every field without a closing `..` ("struct `Instance` is missing `casts_shadow`").
- **Fix or workaround:** the demo's literals end in `..` (`engine/trials/render_demo`); `engine/render/README.md` asks callers of the seam to do the same.
- **Suggested real fix:** DESIGN.md, Conventions: "literals of another package's structs end in `..`". The language's rule is deliberate: without `..` a literal promises to name every field.
- Source: render.md 12.

## 18. Puns need the field's name: locals named `w` everywhere
- **Area:** ctxlang.
- **What happened:** `walk_to{ &w, ... }` for a field `world` is an error (`write world = &w`): 28 errors in main, 79 in the tests on the first check. All fixable by `ctxc check --fix`.
- **Fix or workaround:** every World local renamed `world` (a sed; `engine/slice/game`); the calls then pun.
- **Suggested real fix:** none in the language; the habit is "name locals after the fields they feed", worth a line in quickref's Common mistakes (it has the rule, not the habit).
- Source: game.md 3.

## 19. `@trunc` on a `data::Id`
- **Area:** ctxlang.
- **What happened:** `@trunc(u32, id *% K >> 40)` is "@trunc converts integers only": `Id` is `distinct u64`.
- **Fix or workaround:** `@trunc(u32, (@as(u64, id) *% K) >> 40)` (`engine/slice/view`).
- **Suggested real fix:** none; the error adds "a distinct type: `@as(u64, x)` first".
- Source: view.md 2.

## 20. No binding by reference in `is some{ value = ... }`
- **Area:** ctxlang.
- **What happened:** the renderer exists only when needed (headless with shots, or windowed). An optional `?render::Renderer` can't be drawn through: `is some{ value = r }` copies, and there is no `value = &r`.
- **Fix or workaround:** `Gfx { r: *mut render::Renderer, assets: *mut view::Assets }` over locals in `run_game`, passed as `?Gfx` (`engine/slice/app/run.ctx`).
- **Suggested real fix:** a place binding in `is`/`match` (`some{ value = &r }`) for `let mut` optionals.
- Source: shell.md 5.

## 83. A function's fields can't have defaults
- **Area:** ctxlang.
- **What happened:**
  - `plat::open_window` couldn't gain `fullscreen: bool = false` without breaking its callers; only struct fields take defaults.
  - "Click to play" needs one flag in `view::build_frame`; a new field breaks every call (`trials/view_demo`, outside the shell's brief), since calls name every field.
- **Fix or workaround:** `plat::set_fullscreen` called right after `open_window` when `Config.fullscreen` (`engine/platform/plat.ctx`; the window shows windowed for a moment first); a separate `view::add_center_line{ frame, world, message, size, scratch }` that adds the line to a built frame (`engine/slice/view`).
- **Suggested real fix:** defaults on fn context fields, as struct fields have (§7, rule 4), so a seam's function can grow as its structs do; or a `plat::WindowConfig` struct argument from the start.
- Source: render.md 18, shell.md 19.

## 84. A script that the window loop drives needs a hand-written state machine
- **Area:** ctxlang.
- **What happened:** the first runner ran ticks inside each command (`step`, `goto` loops). Driving it from the window's accumulator, one tick per call, means the runner must stop mid-command and resume: no coroutines or generators, and a bound fn can't be stored to resume later.
- **Fix or workaround:** `app::Active`, a union of the command in progress (ticks left, the walk, the measure, the fuzz, the idle), and `next_action` / `follow_tick` around each tick (`engine/slice/app/script.ctx`). Each call copies the payload out of the union (`match run.active { walk{ w } => ... }`) and writes it back (`run.active = Active::walk{ w = state }`): no place binding in a match (entry 20).
- **Suggested real fix:** place bindings in `match`/`is` (`walk{ &w }`); a generator form for long-running commands makes the runner a plain loop again.
- Source: shell.md 13.

# std

## 21. std lists can't hold a size-0 type (tags)
- **Area:** std.
- **What happened:** `list::push` of a `struct Tag {}` panics with "division by zero" in `slice::cast` (via `alloc::resize`); `list::free` of an empty one panics the same way. A tag component is the natural form of Dormant, Tombstone, Player. Same as the ecs branch's FRICTION 27.
- **Fix or workaround:** `data::Table` checks `@size_of(T) == 0`: a tag table keeps IDs and the index only, never touches its row list, and keeps the last row put in a `tag: ?T` field to return from `get_row`. `find_row` panics for a tag table (`engine/data/table.ctx`).
- **Suggested real fix:** std `alloc::resize`/`list` treat a size-0 element as "no memory, any length" (no `@slice` trick needed in user code).
- Source: data.md 1.

## 22. `utf8::push_bytes` replaces part of a UTF-8 sequence
- **Area:** std.
- **What happened:** the string unescaper copied plain bytes one at a time with `push_bytes`; each byte of `é` alone is an invalid sequence, so it became two U+FFFD. The round-trip test caught it.
- **Fix or workaround:** `utf8::push{ &b, s = utf8::String{ bytes = ... } }`, which copies as is (`engine/data/read.ctx`).
- **Suggested real fix:** document on `push_bytes` that it validates per call, or add a `utf8::push_raw` named for copying.
- Source: data.md 3.

## 23. No "is this a directory" in std fs
- **Area:** std.
- **What happened:** walking a tree for `*.rec` files needs to tell a directory from a file; std `fs` has `list`, `size`, `open`, nothing that says which.
- **Fix or workaround:** any name not ending in `.rec` is listed with `fs::list`; `fs::not_directory` means "a file of another kind, skip" (`engine/data/store.ctx`).
- **Suggested real fix:** `fs::kind{ &fs, path } -> !Kind { file, directory, other }`, or `fs::list` returning entries with their kind.
- Source: data.md 8.

## 24. `fs::read_all` memory is byte-aligned; SPIR-V needs 4
- **Area:** std.
- **What happened:** `vkCreateShaderModule` reads `uint32_t` words; `read_all` asks its allocator for align 1, so nothing promises 4-byte alignment.
- **Fix or workaround:** copy the bytes into an `alloc::make(u32)` buffer before creating the module (`engine/render_vk/pipelines.ctx`).
- **Suggested real fix:** `fs::read_all` takes an `align` (default 1), or std gains `read_all_words`.
- Source: render.md 6.

## 25. `utf8::view` gives a `utf8::String`, not `[]u8`
- **Area:** std.
- **What happened:** building a PNG path with `@fmt` into a builder, `utf8::view{ b }` doesn't fit `save_screenshot`'s `path: []u8`.
- **Fix or workaround:** `try list::take{ list = &b.bytes }` (the game package's idiom; `engine/trials/view_demo`).
- **Suggested real fix:** a `utf8::view_bytes`, or quickref naming the idiom for "builder → []u8".
- Source: view.md 3.

## 26. No f64 floor or round in engine math
- **Area:** std, plan.
- **What happened:** snapping the shadow cascades to texels is done in f64 world meters; `engine/base/math.ctx` hides std's `math` and declares only f32 `floorf`/`ceilf` and a few f64 functions, not `floor`.
- **Fix or workaround:** `@round(i64, x / step)` (a fixed grid, which is all snapping needs; `engine/render_vk/shadow.ctx`).
- **Suggested real fix:** add `floor`, `ceil` and `round` (f64) to `engine/base/math.ctx` beside the others.
- Source: render.md 13.

## 85. `heap::count_live` doesn't see a C library's memory
- **Area:** std, Box3D.
- **What happened:** the soak's memory check read only std's heap; Box3D allocates through its own `malloc` (2 MB of the program's 2.9 MB). The first soak "grew 14 %": Box3D's arrays reaching their working size after the first steps, not a leak (100 loads in a row leave it flat).
- **Fix or workaround:** `memory` reads `phys::count_bytes` (Box3D's own counter) too; the soak marks after the first fuzz seed (`engine/slice/app`).
- **Suggested real fix:** route Box3D's allocator (`b3SetAllocator`) through a std heap, so one count covers the process.
- Source: shell.md 14.

# toolchain

## 1. Slang is not installed
- **Area:** toolchain, Slang.
- **What happened:** PLAN says shaders are Slang; the machine has `glslc` only.
- **Fix or workaround:** downloaded the v2026.23 release into `engine/third_party/slang-2026.23/` (git-ignored, 64 MB zip). `slangc -target spirv` and `-target metal` both work on a test shader.
- **Suggested real fix:** a `tools/fetch` step that downloads pinned third-party binaries by hash, so a fresh checkout builds.
- Source: manager.

## 2. No cmake
- **Area:** toolchain.
- **What happened:** Box3D builds with CMake; the machine has none.
- **Fix or workaround:** compile its C sources directly with gcc into a static archive (`engine/phys/build_box3d.sh`).
- **Suggested real fix:** keep third-party C builds as explicit gcc command lists in a build script; no CMake dependency.
- Source: manager.

## 3. No Vulkan SDK headers or validation layers
- **Area:** toolchain, Vulkan.
- **What happened:** only `vulkan-1.dll` and its import library exist.
- **Fix or workaround:** ctxlang declares the Vulkan externs and structs it uses by hand (`engine/vk`). Costs: entries 38 and 39.
- **Suggested real fix:** generate the binding from `vk.xml`; install the SDK's validation layers for development machines.
- Source: manager.

## 27. ctxc doesn't relink when only a linked archive changed
- **Area:** toolchain.
- **What happened:** after `build_box3d.sh` rebuilt `libbox3d.a`, `ctxc run` reused the cached exe (older than the archive) because no ctxlang source changed; a fix to the C library looked like it did nothing. Caught by comparing timestamps.
- **Fix or workaround:** delete the program's exe under `ctxlang/build/run/<program>-*/` (or touch a source) after rebuilding the archive.
- **Suggested real fix:** ctxc's build cache keys the link step on the size and mtime (or hash) of every `#c_link` archive it links.
- Source: box3d.md 4.

## 28. A parallel agent's half-saved package breaks this build
- **Area:** toolchain (process).
- **What happened:** `engine/slice/view` is written by another agent while the shell builds against it; mid-edit states (a declaration moved between files) fail the shell's build with duplicate declarations.
- **Fix or workaround:** retry later.
- **Suggested real fix:** agents publish a package by copying a checked snapshot (or the manager pins one) rather than building against a working tree.
- Source: shell.md 6.

## 29. Bash heredocs in the agent's shell collapse `\\`
- **Area:** toolchain (agent environment, not the repo).
- **What happened:** Python (and perl) edit scripts in a quoted heredoc lose one level of backslashes, so `"\\n"` in a ctxlang string becomes a real newline in the file ("unterminated literal"), or a replacement doesn't match. `cat <<'EOF'` bodies with backticks or `\\x` sometimes fail ("unexpected EOF while looking for matching `''"). Python's default encoding on Windows (cp1252) wrote an en dash into a README.md as a byte that isn't UTF-8.
- **Fix or workaround:** write such scripts or files with the file tool and run them from a file, or edit format strings with the Edit tool only; `encoding='utf-8'` always; an `iconv` pass over every touched file.
- **Suggested real fix:** none in the repo; a note in the agents' docs.
- Source: data.md 9, terrain.md 12, view.md 11, shell.md 11, render.md 20, shell.md 16.

# Box3D

## 30. Box3D's height field is Y up, our world is Z up
- **Area:** Box3D, plan.
- **What happened:** `b3HeightFieldDef` is a grid in local x/z with heights along local y; there is no axis option. Box3D has no up vector (gravity is a free vector), so only the height field cares. First try: turn the field's static body +90° about X. A float quaternion can't hold that exactly (sqrt(0.5)), and the error made vertical rays lying exactly on a grid row line miss the field 127 times in 200 (rays on column lines, and every ray in Box3D's unrotated frame, never missed). The character's ground probe stood on such lines all the time and flickered between grounded and airborne every tick.
- **Fix or workaround:** phys runs Box3D in its own Y-up frame and converts at the seam with an exact axis permutation: ours (x, y, z) is Box3D's (x, z, −y), quaternion vectors the same. No field rotation, no rounding (`engine/phys/phys.ctx`).
- **Suggested real fix:** PLAN.md (Physics): "phys runs Box3D Y up; the seam permutes axes". Upstream: an up-axis option on height fields removes the permutation, and rays on edges of a rotated field should not miss (the triangle test isn't watertight).
- Source: box3d.md 1.

## 31. Bodies bump where two height fields meet
- **Area:** Box3D, plan.
- **What happened:** PLAN.md (Terrain) puts one Box3D height field per cell. Box3D's ghost-collision handling takes an edge's neighbour from the field's own heights; a border edge has none and is a cliff, and a border vertex's fan holds only the triangles inside the field. A 0.3 m sphere rolling at 6 m/s across the shared edge of two flat fields jumps 6.7 cm (a sliding box doesn't). Tried and failed, each measured: overlapping the fields by one or two sample columns (the second field's border still kicks); marking border edges flat in the blob's per-triangle flags (the contact code no longer reads them); dropping border contacts in a pre-solve callback (never called for terrain, entry 32).
- **Fix or workaround:** a 20-line opt-in patch to Box3D (`engine/phys/patches/box3d-seamless-fields.patch`): a field flagged in `b3HeightFieldData.padding[0]` reports a missing border neighbour as its border triangle's own plane, and mirrors a border vertex's fan. phys sets the flag and clears the border vertices' convex bits (`engine/phys/seams.ctx`). Flat seams: 0.1 mm. Hills: worst one-tick vertical-speed change at the seam 0.16 m/s (unpatched 0.32; an interior grid line 0.09), since the patch assumes the ground goes on flat past the border.
- **Suggested real fix:** upstream: let a height field take its neighbours' border rows (exact neighbour normals) or a "continues" flag. PLAN.md: decide per-cell fields (needs this) or per-resident-block fields (rebuilt on origin shift, about 9 ms a cell).
- Source: box3d.md 3.

## 32. Box3D's pre-solve callback skips mesh and height-field contacts
- **Area:** Box3D.
- **What happened:** `b3World_SetPreSolveCallback` and `enablePreSolveEvents` are documented generally, but `b3UpdateContact` calls the callback only on the convex-vs-convex path; terrain contacts never reach it. Not documented.
- **Fix or workaround:** none needed after entry 31's patch.
- **Suggested real fix:** upstream: call pre-solve for mesh/height-field manifolds too, or document the limit on `b3PreSolveFcn`.
- Source: box3d.md 5.

## 33. Box3D truncates when it quantizes height-field heights
- **Area:** Box3D.
- **What happened:** `b3CreateHeightField` turns float heights back into `uint16_t` with a cast (truncation). Our heights are already 16-bit over the same range, and the float round trip lands a hair under the value about half the time: one step (7.6 mm over 500 m) low.
- **Fix or workaround:** phys passes each height at `value + 0.5` steps (`engine/phys/phys.ctx`); rays land on the sample within 0.02 mm.
- **Suggested real fix:** upstream: round instead of truncate (`+ 0.5f`), or take 16-bit heights directly.
- Source: box3d.md 6.

## 34. A resting body reports −0.12 m/s vertical velocity
- **Area:** Box3D.
- **What happened:** a sphere resting on flat ground keeps a constant `vz` of about −0.12 m/s (gravity's step minus the soft contact's push, as the solver leaves it), with z exactly constant. A seam test looking at `vz` saw no difference between resting and bumping.
- **Fix or workaround:** the trial measures height, not vertical speed (`engine/trials/box3d`). The game doesn't treat a small negative `vz` as falling; it uses `Character.grounded` or contacts.
- **Suggested real fix:** none (it is the solver's state); a line in `engine/phys/README.md`.
- Source: box3d.md 9.

## 35. Box3D's triangulation vs the render mesh
- **Area:** Box3D, plan.
- **What happened:** the render mesh splits each square along the diagonal that follows the surface (keeps ridges and cutting walls from zigzagging); Box3D's height field always splits one way.
- **Fix or workaround:** none; at 0.5 m spacing the difference is a few cm, worst on the cutting walls nobody stands on (`engine/slice/terrain/mesh.ctx`).
- **Suggested real fix:** if feet visibly float, the render mesh uses Box3D's diagonal everywhere.
- Source: terrain.md 11.

## 36. Contact-begin impulses include resting weight
- **Area:** Box3D, plan.
- **What happened:** a contact's begin event carries the step's total normal impulse. A freshly built world begins every resting contact in its first step: the bottom crate of a stack reports ~6.5 N s (two crates' weight × 1/60 s), above the bark's 4 N s, so the bark would fire on load.
- **Fix or workaround:** contacts are reported from 30 ticks after a physics world is built (start, and every load), at ≥ 1 N s (`engine/slice/app/sync.ctx`).
- **Suggested real fix:** report the approach speed (relative normal velocity before the solve) with the begin event; barks compare speeds, not impulses that mix in gravity.
- Source: shell.md 3.

## 37. Running jumps launched the character up slopes and the rim
- **Area:** Box3D (`b3ClipVector`), plan (phys character controller).
- **What happened:** airborne, `b3ClipVector` turns horizontal speed into upward speed against a slope (vz 6.3 m/s after a 4.65 m/s jump); holding W against the rim's 60° band, the plane solve lifted the character as fast as gravity pulled it: running and jumping at the rim reached 10 m up its band (it still couldn't leave).
- **Fix or workaround:** two small blocks in `engine/phys/character.ctx`: in the air, a surface too steep to stand on is a wall for the velocity (no pushing into it; gravity still slides the character down), and clipping never adds upward speed. The Box3D trial still passes every item (34 PASS); the slice's rim test gains at most the band's foot.
- **Suggested real fix:** the character's README names its air behaviour; a trial item "jump at a 60° slope" in `engine/trials/box3d`.
- Source: shell.md 7.

## 86. Tumbling bodies don't survive a load to the millimetre
- **Area:** Box3D, plan.
- **What happened:** saved while a stack falls, the loaded run's crates end up to 3.7 cm (bark test) or 7.4 mm (saveload) from the uninterrupted run's; running into an already toppled heap after a load diverged by 1.4 m. Box3D's contact cache (warm starting) and island sleep state aren't in the data, and stacked contacts are chaotic.
- **Fix or workaround:** tests compare tumbling scenes with a tolerance and assert the events (the bark's tick) exactly (`engine/slice/tests`); `engine/slice/README.md` states the numbers.
- **Suggested real fix:** none at the data level short of saving solver state; PLAN says a load reproduces events and the player exactly, props approximately.
- Source: shell.md 15.

## 90. A load's 36 ms is Box3D rebuilding the height fields
- **Area:** Box3D, plan (engine/phys).
- **What happened:** F9 stalls 36 ms: reading and applying the delta 0.26 ms, the physics rebuild 35.6 ms, nearly all of it the four 257² height fields (`engine/phys/BOX3D_TRIAL.md`: 9 ms each). The data that drives them never changes in play.
- **Fix or workaround:** none (under the brief's 50 ms); documented in `engine/slice/README.md`, Save and load.
- **Suggested real fix:** `phys` keeps its static world (terrain, statics) across a rebuild and replaces only the moving bodies and the character, with a test that the result equals a fresh build's; or caches a cell's height field shape.
- Source: shell.md 20.

# Vulkan

## 38. Every Vulkan declaration by hand
- **Area:** Vulkan, toolchain.
- **What happened:** no headers (entry 3): ~45 structs, ~70 extern fns and ~200 constants typed from memory of the 1.3 spec into `engine/vk/vk.ctx`. Struct sizes and key offsets can be checked (`vk::check_layout`, `@size_of`/`@offset_of`, run at start-up); enum and flag values can't: a wrong one is a silent misbehaviour or a driver crash.
- **Fix or workaround:** `check_layout` against C sizes computed by hand; each feature tested by rendering a PNG. All layouts were right first time, but only because the set is small.
- **Suggested real fix:** generate `engine/vk` from the registry's `vk.xml` (a ctxlang tool, not Python): structs with `s_type` defaults, enums, flags, commands, and the size checks.
- Source: render.md 1.

## 39. No validation layers
- **Area:** Vulkan, toolchain.
- **What happened:** synchronization and usage mistakes are invisible: NVIDIA's driver tolerates most of them. One real write-after-write hazard (the depth target's barrier without `src_access_mask`) was found only by reading the barriers again.
- **Fix or workaround:** every barrier reviewed by hand; the frame graph kept to four fixed passes with one transition each (`engine/render_vk/backend.ctx`'s header).
- **Suggested real fix:** install the Vulkan SDK's `VK_LAYER_KHRONOS_validation` on dev machines and enable it with a `--validate` flag (instance layer + debug messenger, printed through the renderer's log).
- Source: render.md 2.

## 40. Windowed frame pacing: the CPU was braked by a fence, not by the display
- **Area:** Vulkan (render_vk).
- **What happened:**
  - In about 3 of 10 300-frame windowed slice runs (144 Hz, FIFO), one frame's `render::draw_frame` returns at once (0.1 ms) and a later one blocks two vblanks (13.9 ms): the present queue slips by one frame, putting the max frame at 2.0× the average. CPU per frame is < 0.2 ms (ticks 0.06, frame build 0.04), GPU 0.18 ms (measured with vsync off).
  - Worse than entry 67's "single hitch": in about 1 of 5 600-frame runs render_demo alternated 0.1 ms / 13.8 ms frames for the whole run (284 frames over 1.5× average); the slice hitched in 2 of 5.
  - Cause: timing each call showed the CPU blocked in `vkWaitForFences` (6.8 ms), never in `vkAcquireNextImageKHR`. NVIDIA's acquire returns at once and the GPU waits on its semaphore, so the CPU's only brake was the fence of the frame before last, up to two frames ahead of the display, and the queue's depth could slip by one frame and stay there.
- **Fix or workaround:** `VK_KHR_present_id` + `VK_KHR_present_wait` (enabled when the device reports both features): each present is numbered and a frame starts only after the previous present is on screen (`QUEUED_PRESENTS = 1`; `engine/render_vk`). 15 render_demo and 5 slice runs of 600 frames: no frame over 1.5× average, none under 2 ms (min 4.8, max 9.2 ms, average 6.944). FIFO stays; MAILBOX/FIFO_RELAXED weren't needed. The wait returns ~1 ms either side of the vblank, so `render::frame_interval` + `render::pace_delta` give the game an even delta (6.82 to 7.10 ms). The slice's window loop feeds its accumulator `pace_delta` and clamps a frame to 0.25 s (5 ticks) (`engine/slice/app/run.ctx`): 5 × 600-frame runs have max 8.5–8.7 ms (1.25× the 6.94 ms average), no frame over 1.5×.
- **Suggested real fix:** DESIGN.md, Frame loop: "accumulate `render::pace_delta` of the frame time, not the raw delta". A machine without present wait keeps the old fence-only pacing; `VK_EXT_present_timing` (listed by this driver) could replace both.
- Source: shell.md 9, render.md 15, shell.md 12.

## 81. An extension's device function isn't exported by vulkan-1.dll
- **Area:** Vulkan, ctxlang.
- **What happened:** `vkWaitForPresentKHR` must come from `vkGetDeviceProcAddr`.
- **Fix or workaround:** `vkGetDeviceProcAddr -> ?extern fn{}`, then `@cast(vk::WaitForPresentFn, f)` with `type WaitForPresentFn = extern fn{ mut vk: Vk, ... } -> i32` (spec §12, C function pointers; `engine/vk/vk.ctx`): worked first time, and the `mut vk: Vk` field keeps the call under the capability.
- **Suggested real fix:** none for the language; the generated `engine/vk` of entry 38 emits the loader for extension functions.
- Source: render.md 16.

## 82. Checking hand-typed structure types without validation layers
- **Area:** Vulkan.
- **What happened:** a wrong `s_type` in a `next` chain is silently ignored by the driver.
- **Fix or workaround:** the present id/wait feature structs are first queried through `vkGetPhysicalDeviceFeatures2`; a driver only fills a struct whose `s_type` it knows, so `present_id = 1` and `present_wait = 1` coming back proves both constants. The feature is used only then (`engine/render_vk/device.ctx`).
- **Suggested real fix:** as entry 39 (validation layers on dev machines).
- Source: render.md 17.

## 89. After a stall the loop's wall deltas read near zero
- **Area:** Vulkan (render_vk pacing), plan.
- **What happened:** a 36 ms F9 load was followed by wall deltas of 36, 2.6, 2.0, then 8 ms: the present queue is empty after the stall, so the next waits return at once. `pace_delta` turned that into a 157 mm catch-up step, then 0.3 ms and 0.08 ms frames (visible freezes), though FIFO shows each of those frames for a vblank.
- **Fix or workaround:** the shell knows when it stopped the world itself (a load: `Sync.builds`; F12): the next three frames advance one display interval each (`RESYNC_FRAMES`, `engine/slice/app/run.ctx`). A stall the shell doesn't cause (the OS, a debugger) still goes through `pace_delta`.
- **Suggested real fix:** render reports how many vblanks each present actually took (present ids with `VK_KHR_present_wait`, or `VK_GOOGLE_display_timing`), and `pace_delta` advances by that instead of reading the wall clock.
- Source: shell.md 18.

# Slang

## 41. Slang entry point names
- **Area:** Slang.
- **What happened:** nothing broke; noted for the next agent. `slangc -fvk-use-entrypoint-name` keeps `vs_main`/`fs_main` in the SPIR-V, which the pipeline names. `#include`, `[[vk::location(n)]]`, `[[vk::binding(b, s)]]`, `[[vk::push_constant]]`, `StructuredBuffer` (std430) and `Texture2D.Load` (no sampler) all compile to SPIR-V 1.6 the NVIDIA driver takes; no GLSL fallback was needed.
- **Fix or workaround:** `build.sh` passes the flag.
- **Suggested real fix:** none.
- Source: render.md 7.

# plan

## 42. PLAN/DESIGN underspecify the record grammar
- **Area:** plan.
- **What happened:** DESIGN gives `kind id name { field = value }` but not: whether ID and name are optional, the comment syntax (the obvious `#` collides with `#id`), separators, string escapes, how a tuple differs from a list, nor the delta's record shapes. The brief suggested `set <kind> #id`, which breaks `kind id name`.
- **Fix or workaround:** decided and documented in `engine/data/README.md`: `//` comments; ID and name optional in the grammar, ID required in a record set; deltas are `set #id kind {}` / `remove #id kind {}` / `tombstone #id {}` under a `header { schema runtime_ids }`, so one grammar reads everything.
- **Suggested real fix:** fold the README's grammar into PLAN.md's Data model section.
- Source: data.md 10.

## 43. PLAN's "drops a removed record" covers entities, not references
- **Area:** plan.
- **What happened:** PLAN (Versioning) says a save that references a removed record drops it and logs its ID. A delta change's own entity is checked (`resolve_delta` drops it and lists the ID). An ID *inside* a component (`owner = #2009`) that authored data lost isn't something `data` can see: it doesn't know which fields are references.
- **Fix or workaround:** none in `data`; a codec can check its references against the record set.
- **Suggested real fix:** mark reference fields in the schema (with the generator of entry 8) so the loader checks them generically.
- Source: data.md 11.

## 44. Floats: f32 components through an f64 value
- **Area:** plan.
- **What happened:** records hold one float type (f64), components are f32. Writing `@as(f64, 0.8f32)` gives `0.800000011920929` in saves.
- **Fix or workaround:** `put_f32` stores the f64 of the f32's shortest text (`0.8`), checked to read back to the same f32; widened exactly otherwise (`engine/data/record.ctx`). Saves read `0.8`, and round trips are exact.
- **Suggested real fix:** none needed; the binary encoding stores f32 as f32.
- Source: data.md 12.

## 45. A load reports dropped IDs from memory it gives back
- **Area:** plan (engine/data).
- **What happened:** `load_state` resets its scratch arena on success, which holds `delta.dropped`; the report would point into freed memory.
- **Fix or workaround:** `LoadReport` copies the count and the first 8 IDs (`engine/slice/game/world.ctx`).
- **Suggested real fix:** none needed; a caller wanting all of them uses `apply_delta_text` with its own arena.
- Source: game.md 13.

## 46. A 2-integer tuple has no typed accessor
- **Area:** plan (engine/data).
- **What happened:** `cell = (cx, cy)` (GAME.md's terrain record) has no `get_*`: there are `get_pos` (5), `get_vec3` (3), `get_quat` (4).
- **Fix or workaround:** `get_value` + `unpack_tuple{ count = 2 }` + `unpack_int`, with a `bad_record` error (`engine/slice/terrain/load.ctx`).
- **Suggested real fix:** `data::get_cell` (two i32s) if more records name cells (the worldspace's `cells` list does).
- Source: terrain.md 10.

## 47. GAME.md's record shapes use bare words the grammar can't read
- **Area:** plan.
- **What happened:** GAME.md writes `shape = box|sphere|...` and `body = static|dynamic|kinematic`; engine/data's grammar has no bare identifiers (a value is a number, string, bool, `#id`, `@name`, tuple, list or block).
- **Fix or workaround:** strings: `shape = "box"`, `body = "static"`; `engine/slice/game/README.md` documents it.
- **Suggested real fix:** GAME.md writes strings; or the grammar gains bare words as enum values (`Value::word`), which codecs check against a list.
- Source: game.md 1.

## 48. A character controller isn't a body kind in GAME.md
- **Area:** plan.
- **What happened:** collision `body = static|dynamic|kinematic` leaves the player's capsule without a kind; the sync must know which body is the character.
- **Fix or workaround:** `body = "character"` (`game::BodyKind::character`, `engine/slice/game/defs.ctx`); the player has a Mover row.
- **Suggested real fix:** GAME.md lists `character` with the others.
- Source: game.md 2.

## 49. "Enters a trigger" needs remembered occupancy, which PLAN doesn't name
- **Area:** plan.
- **What happened:** PLAN's Activation says "player enters a Trigger volume", and Saves says no hidden state; together they need the last occupancy as a component. Without it a load inside a trigger re-fires the wake, or a wake fires every tick inside.
- **Fix or workaround:** `Occupant { interior, trigger, territory }` on the player: the innermost volume per kind at the last react; entry = `trigger` changes to a volume (`engine/slice/game/logic.ctx`). Tested (`standing_in_the_trigger_since_before_is_no_entry`).
- **Suggested real fix:** PLAN's Volumes or Activation: "occupancy per property kind is state; enter/leave events are its changes".
- Source: game.md 5.

## 50. Toast text can't live in a component
- **Area:** plan.
- **What happened:** components compare with `==` for saves and must not point into record memory (data README), so "Picked up: Old coin x3" can't be a `[]u8` field.
- **Fix or workaround:** `Toast { kind, subject, count, since, until }` refers to a message record or an item definition; `describe_hud` formats the text (`engine/slice/game/hud.ctx`). One toast slot, ranked (quest messages over item toasts of the same tick).
- **Suggested real fix:** PLAN says "components hold IDs, numbers and enums; text is in records".
- Source: game.md 6.

## 51. GAME.md leaves dialogue identity and node selection open
- **Area:** plan.
- **What happened:** "Node: speaker line, optional condition, choices" doesn't say how a node is named (for `next`), how the greeting is chosen, nor what a node's condition means after a `next`.
- **Fix or workaround:** nodes have `name`; `next = "name"` (resolved to an index at load, an unknown name is an error); talking starts at the first `greeting = true` node whose `when` holds; `next` jumps without checking the node's `when`. Talk stores the index (`engine/slice/game`).
- **Suggested real fix:** GAME.md states these three rules.
- Source: game.md 7.

## 52. A follower slower than the player can't "follow at about 3 m"
- **Area:** plan.
- **What happened:** with the sentinel at 4 m/s it fell 10 m behind on the 100 m walk back (walk is 4.5 m/s).
- **Fix or workaround:** `follow.speed = 6.0` (between walk and run); hover 2.2 m above the player's feet, so it passes over the player's head in the 3 m corridor and never traps them (`engine/slice/content`).
- **Suggested real fix:** GAME.md gives the sentinel's speed and hover height.
- Source: game.md 8.

## 53. The outpost volume and the player's start touch
- **Area:** plan.
- **What happened:** "box over the pad" (disc radius 18 at (40, 30)) as an 18 m half-extent box reaches y = 12, the player's start row: the game would begin "in" the outpost on its edge.
- **Fix or workaround:** half extents 16 m (`engine/slice/content/volumes`); the start is outside, and the HUD says "The Valley" until the pad.
- **Suggested real fix:** GAME.md gives volume extents in numbers.
- Source: game.md 9.

## 54. GAME.md's path length doesn't fit its coordinates
- **Area:** plan.
- **What happened:** "Path: outpost → mine mouth, about 100 m". From the outpost pad's west edge (cell (0,0) local (22, 30)) to the mine pad's east edge (cell (-1,0) local (80, 44)) is 71 m straight.
- **Fix or workaround:** a gently winding path, 79 m (`engine/slice/content/terrain`).
- **Suggested real fix:** GAME.md says "about 80 m", or moves a pad.
- Source: terrain.md 2.

## 55. The brief's pedestal vs GAME.md's "lantern on a crate"
- **Area:** plan.
- **What happened:** the brief lists a pedestal among the meshes; GAME.md puts the lantern on a crate.
- **Fix or workaround:** the lantern sits on a chamber crate (GAME.md); the pedestal holds the dormant sentinel (`engine/slice/content`).
- **Suggested real fix:** none.
- Source: game.md 12.

## 56. ID ranges: one record set, no agreed table
- **Area:** plan.
- **What happened:** `load_records` reads every `.rec` under `content/`, `content/terrain` included: one record set, so IDs and names must be unique across agents' files, and the game's tests load whatever terrain records exist. `content/world.rec` says "game content uses #1-#9fff; content/terrain uses #a000 and up"; the terrain brief says #7000–#7fff (inside the game's range).
- **Fix or workaround:** game ID ranges in `engine/slice/game/README.md`; `read_defs` ignores kinds it doesn't know (`terrain`, `scatter`). Terrain followed its brief (#7001–#7117); loaded with the current game content there are no clashes (`terrain_view --content engine/slice/content`).
- **Suggested real fix:** one table of ID ranges per author (per content directory) in DESIGN.md, world.rec's comment pointing at it, and a check tool that names collisions before a load does.
- Source: game.md 10, terrain.md 1.

## 57. GAME.md's scatter record is underspecified
- **Area:** plan.
- **What happened:** `scatter`: "def, cell, count, seed, min_slope/max_slope, exclusion discs". Keeping trees 3 m off a winding path and 4 m off a rectangular pad with discs needs dozens of discs per rule; "denser toward the rim" has no field; two rules can drop trees on the same spot.
- **Fix or workaround:** added `avoid = [ { material, margin } ]` (keep off painted path and gravel), `densities = [ { material, density } ]` + `other_density` (groves on a painted forest floor, material 4), `density_low/z0/z1` (by height), `spacing` (also against earlier rules' instances, so rule order is data), `min_z/max_z`, `min_scale/max_scale`, `attempts`. `engine/slice/terrain/README.md` lists them.
- **Suggested real fix:** GAME.md links to `engine/slice/terrain/README.md` for the record shape.
- Source: terrain.md 3.

## 58. "Steeper than 50°" is easy to test wrongly
- **Area:** plan.
- **What happened:** the first can't-climb-out test let a walker take any step between neighbours whose rise was under tan 50°. It escaped: walking along a steep face (across the slope) where the face's position wobbles climbs it gently. A character controller limits the surface's slope (its normal), not the step's direction.
- **Fix or workaround:** the test's walker stands only on samples whose normal is within 52° of up and steps at most 0.6 m (`engine/slice/terrain/terrain_test.ctx`). It never reaches the outer 8 m; it still can't at 60°.
- **Suggested real fix:** none; the character controller tests the contact normal, and GAME.md says "a surface over 50° can't be stood on".
- Source: terrain.md 4.

## 59. Material and hole maps: per sample or per cell?
- **Area:** plan, Box3D.
- **What happened:** PLAN.md (Terrain) has a material index map and a 1-bit hole map, not saying per sample or per cell. Box3D takes one `uint8_t` per grid cell (256² for a 257² field) and reserves 0xFF for a hole; there is no separate hole map and only 255 materials. The render wants per-vertex.
- **Fix or workaround:** `phys::HeightField` takes `materials` and `holes` per cell (256²) and merges them into Box3D's one array (`engine/phys`). The PNG and `world::Heightfield.materials` are per sample (257 x 257); `engine/slice/terrain/README.md` says physics takes square (i, j) from sample (i, j).
- **Suggested real fix:** PLAN.md names the resolution: "material and hole maps are per grid cell (256² per cell); at most 255 physics materials per field", or per sample with the square-from-sample rule.
- Source: box3d.md 2, terrain.md 5.

## 60. phys shapes are centred on the body; collision records offset them
- **Area:** plan (engine/phys).
- **What happened:** collision records place each shape at `at` in the entity's frame (origin at its base), but `phys::BodyDef` takes one shape centred on the body. The entity's Transform is not the body's pose.
- **Fix or workaround:** the sync puts the body at the first shape's centre and converts both ways (`find_body_pose`, `find_entity_pose` in `engine/slice/app/sync.ctx`). A save/load round trip of a body therefore passes through one extra f32 rounding (~1e-5 m at 100 m).
- **Suggested real fix:** `phys::BodyDef.shapes: []ShapeAt` (shape + local offset and rotation: `b3MakeOffsetBoxHull`, sphere `center`, capsule centres all exist in Box3D), so the body origin is the entity's origin and Transform maps 1:1.
- Source: shell.md 1.

## 61. No anonymous round statics in phys
- **Area:** plan (engine/phys).
- **What happened:** `add_static_box` exists, but pine trunks (capsules) and Mara (a capsule) have no anonymous form; `add_body` needs a unique non-zero ID.
- **Fix or workaround:** fixed bodies with IDs from `STATIC_ID_BASE` (0x4000_0000_0000_0000, between authored and runtime IDs); the sync maps them to NONE in contacts (`engine/slice/app/sync.ctx`).
- **Suggested real fix:** `phys::add_static_shape{ pos, rot, shape, surface }` for any shape.
- Source: shell.md 2.

## 62. A sphere prop rolls away from where it is placed
- **Area:** plan (engine/phys, content).
- **What happened:** `apple_2` (a 9 cm sphere on the path's gentle slope) rolled 40 m north in the first minutes. Box3D has rolling resistance (`SurfaceMaterial.rollingResistance`); phys doesn't expose it.
- **Fix or workaround:** `col_apple` is a small box (`engine/slice/content/defs/collision.rec`).
- **Suggested real fix:** `phys::BodyDef.rolling_resistance` and a collision record field for it.
- Source: shell.md 8.

## 63. plat::Input has no focus events
- **Area:** plan (engine/platform).
- **What happened:** "losing focus releases the mouse" needs `sdl::Event::focus`, which `plat::pump_events` drops.
- **Fix or workaround:** the shell pumps `sdl::poll` itself (`app::pump_window`, `engine/slice/app/run.ctx`). plat now has `plat::Input.focus_lost/focus_gained/minimized/restored`, `plat::capture_mouse/release_mouse` (first motion after capture dropped) and `render::set_fullscreen`; the lines the shell should change are in `engine/render/README.md` (Pacing; Input and focus).
- **Suggested real fix:** the shell's owner switches `run.ctx` to the plat events.
- Source: shell.md 4, render.md 21.

## 64. GAME.md/DESIGN.md leave the shell's numbers open
- **Area:** plan.
- **What happened:** "air control 30 %" has no definition (of what?); the contact threshold, the origin-shift rule beyond "rarely", what `--frames` means headless, and whether `teleport`/`press` run ticks were all unspecified.
- **Fix or workaround:** chosen and written in `engine/slice/README.md`: air acceleration = 60 m/s² × air_control; 1 N s after 30 settle ticks; 16 m past the border; `--frames` = ticks headless; `press` and `teleport` run one tick.
- **Suggested real fix:** GAME.md's Player numbers say "air acceleration 30 % of ground".
- Source: shell.md 10.

## 65. math's projection is GL-style; render avoids matrices on the GPU
- **Area:** plan.
- **What happened:** `math::mat4::perspective` maps depth to -1..1 with Y up; Vulkan wants 0..1 and Y down, and reversed depth is better for a large world.
- **Fix or workaround:** the shaders take the camera basis and projection scales (`rvk::Globals`) and project by hand: reversed depth (1 at near, 0 at far, `COMPARE_OP_GREATER`, D32), Y flipped (`engine/render_vk`). No column/row-major question between ctxlang and Slang arises. The shadow cascades keep that: each passes three float4 rows that the shaders `dot` with (p, 1).
- **Suggested real fix:** DESIGN.md, Render seam: "render space = world orientation, camera at the origin; clip space is the backend's".
- Source: render.md 8.

## 66. Render conventions PLAN.md and DESIGN.md leave open
- **Area:** plan.
- **What happened:** the seam needed decisions the docs don't make.
- **Fix or workaround:** decided and documented in `engine/render/README.md`:
  - Camera: `rot` = identity looks along +Y (north), +X right, +Z up; `render::look_rotation{ yaw, pitch }` builds one.
  - `Sun.direction` points from the scene toward the sun.
  - Colours: `render::Color` is linear; vertex colours (`Rgba8`) are sRGB bytes, decoded in the shader.
  - The renderer owns the window (Config has the title); input goes through `plat` directly, since SDL's events are global.
  - `render::Gpu` is a capability the backend declares in namespace `render` (`{ ..vk::Vk, ..sdl::Sdl }`), so `main` takes `mut gpu: render::Gpu` and the game never names Vulkan.
  - Instance tables are rebuilt each frame from `Frame.instances`: "static instances are never rewritten" (PLAN, Positions) is a property of the GPU-driven renderer, out of scope for the slice.
- **Suggested real fix:** copy these bullets into DESIGN.md's Render seam section.
- Source: render.md 9.

## 67. Frame time on a 143 Hz monitor
- **Area:** plan, Vulkan.
- **What happened:** the brief's "vsync-limited" check: FIFO presents at the display's rate, here 143 Hz (6.99 ms), not 60. The first frames fill the swapchain's queue unthrottled, so a short run's average is below the refresh interval.
- **Fix or workaround:** the demo prints the average after 30 warm-up frames with min and max (`engine/trials/render_demo`; steady runs 6.86 to 7.05 ms; a single 14-20 ms hitch can appear around frame 11, while the window is first shown). Longer runs showed worse slips: entry 40.
- **Suggested real fix:** none.
- Source: render.md 10.

## 68. The sun's disc: an angular disc is an ellipse on screen
- **Area:** plan.
- **What happened:** the sun drawn as a cone of directions comes out, under a rectilinear projection, as an ellipse away from the screen's centre (correct perspective, but reads as a bug).
- **Fix or workaround:** the CPU projects the sun's direction to pixels; the sky shader draws a circle of fixed pixel radius there (0.02 rad at the screen centre's scale); the glow around it stays angular (`engine/render_vk`).
- **Suggested real fix:** none.
- Source: render.md 14.

## 69. No character set for the HUD's text
- **Area:** plan.
- **What happened:** dialogue wants em dashes and curly quotes; nothing says what the HUD font draws.
- **Fix or workaround:** all content text is ASCII (`engine/slice/game/README.md`, Conventions).
- **Suggested real fix:** DESIGN.md's render seam states the HUD text's character set (ASCII, or Latin-1).
- Source: game.md 11.

## 70. HUD text has a fixed 1.25 line height
- **Area:** plan (render seam).
- **What happened:** wrapped dialogue lines at the 8x8 font's 2 px gap per scale read cramped.
- **Fix or workaround:** `put_lines` draws each line as its own item at 1.5 × the size (`engine/slice/view/hud.ctx`).
- **Suggested real fix:** a `leading` field (default the current) on `HudItem::text`/`text_shadow`.
- Source: view.md 8.

## 71. No cone in render's shapes; no shared part-mesh builder
- **Area:** plan (engine/render).
- **What happened:** GAME.md mesh parts include `cone`; `engine/render/shapes.ctx` has box, sphere, capsule, cylinder, grids. Building a definition's mesh from its parts (size convention, rotation, sRGB colour) is something the shell needs for every entity, but nobody owns it.
- **Fix or workaround:** `terrain::make_cone` and `terrain::build_def_mesh` in `engine/slice/terrain/parts.ctx` (all five shapes).
- **Suggested real fix:** move `make_cone` to `engine/render/shapes.ctx` and the part builder to a shared slice package the shell and terrain both use.
- Source: terrain.md 8.

## 72. render::make_heightfield seams at cell borders
- **Area:** plan (engine/render).
- **What happened:** its normals use one-sided differences at the grid's edges and its colours span each cell's own min..max height, so two neighbouring cells shade and colour differently along their border.
- **Fix or workaround:** own builder (`terrain::build_cell_mesh`, `engine/slice/terrain/mesh.ctx`): normals and colours read the global sample grid across borders; tested equal on the shared edge.
- **Suggested real fix:** make_heightfield takes the one-sample border ring (259 x 259 heights) or a normals array.
- Source: terrain.md 9.

## 73. `Instance.emissive` is per instance, mesh parts' emissive per part
- **Area:** plan (render seam vs content).
- **What happened:** GAME.md's mesh parts each have an `emissive`; the seam has one per instance, and `terrain::build_def_mesh` merges all parts into one mesh.
- **Fix or workaround:** the view builds its own meshes from `game::MeshDef`: one lit mesh and one per distinct emissive level (7 glow meshes for the slice; `engine/slice/view/assets.ctx`).
- **Suggested real fix:** emissive as a vertex attribute (the vertex colour's alpha is unused by the shaders), so one mesh per definition carries it.
- Source: view.md 4.

## 74. The interior factor is per frame: a tunnel seen from outside is lit like a hallway
- **Area:** plan (engine/render).
- **What happened:** `Frame.interior` fades sky light by the eye's position only. From the mine's mouth, the corridor's walls got the full hemisphere sky ambient (the sun was shadowed by the roof), so the mine read as a lit grey hallway.
- **Fix or workaround:** the view bakes a sky-light factor into the vertex colours of static meshes inside an Interior (a second mesh, used while the eye is outside) and tints moving ones by it; boxes are cut into 1 m cells for the bake (`engine/slice/view/interior.ctx`).
- **Suggested real fix:** a per-vertex sky-visibility (AO) channel the shader applies to ambient only (vertex alpha is free), filled at load by the same rule or by derived data; then PLAN's probe volumes per Interior.
- Source: view.md 5.

## 75. Volumes have no portals: which face is a mine's mouth?
- **Area:** plan.
- **What happened:** the brief asks for the interior factor to blend "across the last ~2.5 m before the mouth", but a `world::Volume` is a box with no opening; the mine's box hugs its walls, so blending over every face dims the light at every wall.
- **Fix or workaround:** convention: an Interior opens on its local +X face (the entity frame's forward; the mine kit's mouth); `engine/slice/view/interior.ctx`.
- **Suggested real fix:** PLAN's Portal as data (a rectangle on a volume face, open/closed), which the view and audio read.
- Source: view.md 6.

## 76. Interior ambient: sRGB or linear?
- **Area:** plan (content, render).
- **What happened:** `engine/slice/game/README.md` says an Interior's `ambient` is sRGB 0..1; the mine's 0.07 decodes to 0.006 linear, which the tonemap's ACES toe (≈ 0.21·x for small x) turns black even at exposure 10.
- **Fix or workaround:** the view takes it as linear light and raises exposure to 3.2 inside; the mouth gets a daylight point light (`engine/slice/view`).
- **Suggested real fix:** document light values (ambient, light colours × intensity) as linear in the record docs; or the renderer gains eye adaptation (average luminance → exposure).
- Source: view.md 7.

## 77. Point lights pass through walls
- **Area:** plan (engine/render).
- **What happened:** the lantern and sentinel lights reach through the chamber's 1 m walls (no light occlusion); the renderer keeps the 8 nearest lights with no visibility test.
- **Fix or workaround:** none needed in the slice's shots (radii 6–7 m, walls in rock).
- **Suggested real fix:** PLAN's clustered lights + per-Interior light lists, or a cheap "same Interior as the camera" filter in the seam.
- Source: view.md 9.

## 78. The tonemap's bloom bleeds bright-surface colour into dark details
- **Area:** plan (engine/render_vk).
- **What happened:** Mara's eyes rendered bright red (178, 16, 9) whatever their colour, with no lights at all. The bloom adds every neighbour's `c − 1` within 21 px; sunlit skin is over 1 in red (albedo × sun 3 × exposure), so any small dark detail on a bright surface turns red.
- **Fix or workaround:** content: the eyes a mid blue-grey (the added red makes them read dark neutral), no brows (`engine/slice/content`). Light colours are now linear (that changed nothing here; it was the bloom).
- **Suggested real fix:** bloom from a threshold well above sunlit albedo (or energy-conserving bloom on a downsampled chain), so only emitters and the sun glow.
- Source: view.md 12.

## 79. Content z-fighting and hidden parts found by looking
- **Area:** plan (content).
- **What happened:** the mine kit's floors had their tops exactly on the terrain pad (z-fighting patches all over the chamber floor); the campfire's inner flame cone was entirely inside the outer one; the lantern's handle floated 1 cm above its cap.
- **Fix or workaround:** `meshes.rec` (`engine/slice/content/defs`): floors 3 cm proud, the inner flame taller and thinner, the handle lowered.
- **Suggested real fix:** a mesh-record check in the game tests (parts fully inside another part; parts touching nothing; parts coplanar with z = 0 on a static placed on the ground).
- Source: view.md 10.

## 80. Visual parts with no collision on the walkable pad
- **Area:** plan (content).
- **What happened:** dressing the mine (ore cart, flank rocks out to x = 1.3 m in front of the face, rail ties) adds mesh parts that `col_mine_kit` doesn't have: the player could walk through the cart.
- **Fix or workaround:** kept clear of the way in (|y| ≥ 2 beside the mouth); ties and rails 4–8 cm high, walked over. Collision records are another agent's and in use.
- **Suggested real fix:** a mesh-vs-collision check that lists parts taller than a step with no collision shape near them.
- Source: view.md 13.

## 87. SDL_Delay(10) sleeps ~16 ms
- **Area:** plan (engine/platform).
- **What happened:** a frame skipped while minimized sleeps `SDL_Delay(10)`, which Windows' default 15.6 ms timer rounds up: ~60 loop iterations a second.
- **Fix or workaround:** none needed (the point is not spinning a core).
- **Suggested real fix:** none.
- Source: render.md 19.

## 88. Mouse look follows the wall clock, positions the game clock
- **Area:** plan (frame loop, render pacing, platform input).
- **What happened:** turning at a constant rate through the window's mouse path judders: 223 of 719 frames turned more than 15 % off the mean (0.48–0.77° against 0.625°), though frames were shown exactly 6.94 ms apart and walking was even (0 of 719). With present-wait the loop wakes ±1 ms around the vblank, so the counts gathered between two pumps vary with the wall delta (5–9 ms), while positions move by `pace_delta`'s game clock. DESIGN.md's "orientation is ahead of the data" is right but says nothing about which clock the look is sampled on.
- **Fix or workaround:** the shell shows the look on the game clock: the pending look less this frame's motion × `carry` / its wall delta (`behind` in `engine/slice/app/run.ctx`); ticks still get every count. After: 0 of 719, sd 0.9 %.
- **Suggested real fix:** input timestamps finer than SDL2's milliseconds (SDL3's nanosecond event timestamps), or render handing the shell each frame's expected display time, so input is resampled to it; DESIGN.md's Frame loop names the clock the look is on.
- Source: shell.md 17.

## 91. Scripts can't reverse the mouse between two ticks
- **Area:** plan (test drivers).
- **What happened:** the pending pitch could overshoot the limit between ticks and had to be undone before a turn back showed; but a script's commands run at ticks, so `mouse_rate` changes on a tick, which has just consumed the pending look: the scripted reversal measures the same before and after the fix (0 of 143 off).
- **Fix or workaround:** the clamp (`clamp_look_pitch` in `engine/slice/app/input.ctx`), by reasoning; `engine/slice/tests/smoothness.script` keeps the reversal to guard the clamp's interplay with the game-clock look (pushing into the limit holds still at 85.0000°).
- **Suggested real fix:** a script command that acts after N frames rather than at a tick, for window-only behaviour.
- Source: shell.md 21.

# Merged up to

Topic-file entries up to these numbers are merged; append later ones as new numbered entries from 92.

- `box3d.md`: 10
- `data.md`: 12
- `game.md`: 13
- `render.md`: 21
- `shell.md`: 21
- `terrain.md`: 12
- `view.md`: 13
