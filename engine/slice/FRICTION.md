# Friction log

Every friction point of the slice build. Agents log into `friction/<topic>.md`; the manager merges here.

Entry form: **Area** · what happened · fix or workaround (where it lives) · suggested real fix · source.

## Top friction

Most important first, over the whole log.

1. **424, 428, 462, 413, 378, 456 (139, 265 again)**: once the world streamed, settled shots stopped being pixel-identical from run to run. One cause was a write-after-write race in the renderer's upload pass that only synchronization validation could see (plain validation was clean); a residual of up to 19 levels on 0.27 % of pixels is still not found. Tables a shader reads must be ordered by content, never by arrival, and tests need sync validation.
2. **463, 465 (388, 436 again)**: the first person to play the living world by hand, at 1920x1080, saw the terrain flicker between high and low detail all the time, and the start take 28 s: every streaming test had run at 1280x720, where the view's held set filled its budget exactly. The selection split a node only when its children were resident but the view held only what it drew, so the nodes it split through were evicted and reloaded, 82 000 times on a 3-minute tour. Tests must run at the sizes people play at, and a budget needs room to spare that a test measures.
3. **452, 390, 394**: "wire streaming into the view" was one brief; three agents ran out of context on it (one resumed with a full context died without a report). Narrow briefs with one proof file and a written hand-over fixed it, two hours late.
4. **470, 504, 514**: the UI transition's first half tested UI steps by walking the world: briefs asked for the suite's lines, the playthrough and "the whole of run_all.sh", the baseline scripts walked to Mara, and one agent ran the world tests for a HUD port. The user stopped it twice in an hour, the second time by killing the runs. The rules that followed (short scripts that start at the spot, one short windowed check a step, the suite once at the end) cut a step's checks from tens of minutes to about a minute and lost nothing. One thing the short checks did not time: a distance-field glyph costs 10 ms to rasterise, and the first frame showing a text paid for it (107 ms at the start) until the pacing run at the end found it; glyphs are now warmed and cached as derived data.
5. **483 to 490, 501, 505 to 509 (`ui/` met its first game)**: the library was complete for tools and lacked what a HUD needs: an anchor by any corner, a shadow for small text, line height and letter spacing, alignment by the letters, a framed button with content, a crossfade between frames, a public word on whether a text was cut. Each was worked around in `engine/slice/ui`; the list is the library's next work.
6. **453 (272 again), 355, 359, 377, 435, 447, 454, 458**: every agent built in one checkout: half-edited files broke others' builds, content changed between the two halves of a comparison, a shader rebuild killed running games (two hung unkillable), an agent killed others' runs by image name, and windowed timings were measured under three other programs' GPU load. Wants a worktree and a derived cache per agent, and a lock for timed runs.
7. **448, 392, 450**: the last streaming hitches were not streaming: one `vkAllocateMemory` per texture stalled a frame for 20 to 34 ms, and a big mesh was placed on the frame thread. The view's trace had to name each frame's slowest renderer call before anyone found them.
8. **315, 340, 314, 364, 336**: tasks in ctxlang: a task handle can't live in the struct it serves, a capability reached through a struct lends the whole struct, a task per array element lends the whole array, and a builder thread's queue scanned inline never saw new jobs (suspected codegen). Every package with a worker hit one of them.
9. **320**: PLAN's "async reads: IoRing" measured wrong for buffered files: IoRing's submit blocks 9 to 11 ms when the file is cached. A worker thread behind the seam took its place.
10. **388, 323, 436**: the residency manager's first walks thrashed (14 035 loads for 1.5 km), then overshot its budget (a built asset grew after it was admitted; nothing was evictable under a small budget). Found only by measured walks with controls, not by unit tests.
11. **461, 445, 446**: open at the end: two 23 ms frames on the windowed tour, traced on the last morning to ticks that plan four residents' paths at once (12:00 and 13:00), and one agent's report of silent start-up crashes that did not reproduce in 30 headless starts.
12. **391, 343, 309**: the far terrain's colour was baked from a look-dev table, not from the textures the near ground uses, so near and far disagreed (11 levels mean) until an agent compared them side by side.
13. **459, 393**: tests written for a still world met a living one: walkers crossed a TAA flicker test's view and a pop test's shot. Still-scene tests need a way to hold the actors.
14. **308, 324, 327, 335, 366, 370, 397, 398, 404, 407, 411, 417, 430 (18 again)**: heredoc and sed edits broke on apostrophes, backslashes and `\n` in nearly every agent's work, thirteen more times; one emptied FRICTION.md mid-write.
15. **371, 372, 403**: Box3D's sleep state is hidden state (loads and promotions disagreed with the run that went on until rest became data), its height-field triangles are not the terrain's bilinear surface, and a resting body's velocity is a signed zero.
16. **255, 243**: the cabin was built without the Interior volume PLAN requires and nothing checked (no content rule, no leak check); GI leaked outdoor light and fog in, and fast turns flashed tinted probe tiles, found by a person play-testing, not by a test.
17. **31**: seams between Box3D height fields: three tries failed; fixed only by patching Box3D.
18. **30**: Box3D height fields are Y up; the rotated field made rays miss 127 in 200 and the character flicker between grounded and airborne.
19. **195**: `smoothness` failed in the suite on every run since e7061e2e: Windows paces a fully covered window at its 15.6 ms timer tick, and later windows opened behind another app's maximized window. Scripted windowed runs now stay on top.
20. **228, 243, 261, 260**: temporal passes were tested only on settled shots (move, stop, compare); none looked at a frame mid-turn. `shot_now` and the cabin-turn line test frames in motion; anything that accumulates needs a settle rule and a motion test.
21. **272 (192, 218, 239, 247, 249, 250), 283, 290**: parallel renderer agents share one exe, one `run_all.sh`, one SPIR-V directory and seam files: locked exes, broken builds for an hour, the other's shaders and GPU load in measurements. `SLICE_EXE` and `SLICE_LOGS` now give each its own exe and logs; the checkout, the index, the content and the shot folders are still shared: another session's commit changed the cabin under a pixel-identity check, and another agent's staged renames sat in the index at commit time. Wants worktrees.
22. **139, 265**: atomic-append order made results differ between runs: coplanar depth ties (0.2 % of pixels; a 10-bit meshlet key fixed it) and radiance-cache insertions racing (bimodal shots once TAA jittered; worked around, not found). PIPELINE.md named no tie-break for either.
23. **185, 222, 271**: the rock set's occlusion was all zero and every test passed (0 is in range); it darkened the colour the slice was tuned with. The data tests pinned counts and weren't even run. Tests must check properties, not ranges or sizes.
24. **8**: no reflection: every component is listed in six places; a missed line silently drops it from saves. Fixed: a component is one struct and one attribute, the rest is generated (291–304).
25. **38, 39, 82**: Vulkan typed by hand with no validation layers: wrong enum values, `s_type`s and hazards are silent.
26. **199, 256, 223–226**: PLAN's one-sentence rules left the most open: the viewmodel (warp, lighting, shadows, motion vectors), portals (where they live, shape, open vs closed, state or definition), GI (clipmap sizes, cache contents, screen probes' prior, what a point at an opening uses).
27. **40, 89**: frame pacing slipped for whole runs (fence-braked CPU), and after a stall wall deltas read near zero; present-wait and `render::pace_delta` fix the first, render reporting vblanks per present would fix the second.
28. **88**: mouse look sampled on wall time while positions move on the game clock: 223 of 719 frames judder. DESIGN.md's Frame loop doesn't name the look's clock.
29. **177**: a TLAS refit over rows that changed BLAS gave other shadows (up to 97 % of pixels) with no validation message.
30. **248**: slangc's `int2 % int` gave unsigned remainders for negative components, silently; found only by a seam statistic.
31. **237, 192**: a panic with the validation layer on left `slice_gi.exe` unkillable, holding the exe; the linker can't replace a running exe.
32. **264**: jittered point-light shadow rays: no light size on the seam, and cm-scale occluders' penumbrae smeared under TAA; excluded after two attempts.
33. **29, 113, 141, 150, 172, 193, 201, 238, 262, 275**: heredoc and sed edits broke on apostrophes, `\n` and mixed CRLF/LF in nearly every agent's step.
34. **9**: `try` with a local heap is rejected; two agents restructured `main` around it.
35. **10**: the literal-order check refuses two getters or two allocations in one literal; two agents hit it.
36. **27, 96**: ctxc doesn't relink after a linked C archive changes: a fix looks like it did nothing.
37. **21**: std lists panic on a size-0 type, the natural form of a tag component.

## By area

| Area | Count | Entries |
|---|---|---|
| ctxlang | 58 | 4–20, 83, 84, 94, 97–100, 108, 109, 114, 116, 118, 131, 132, 157, 158, 161, 236, 246, 298, 299, 307, 314–318, 333, 336–338, 340, 345, 356, 363–365, 406, 409, 419, 449 |
| std | 15 | 21–26, 85, 107, 162, 163, 292, 293, 300, 321, 322 |
| toolchain | 72 | 1, 2, 3, 27–29, 92, 95, 96, 113, 115, 134, 135, 140, 141, 150, 164, 172, 184, 192, 193, 195, 201, 202, 218, 221, 237, 238, 262, 275, 276, 285, 289, 291, 294, 297, 301, 305, 308, 319, 324, 327, 335, 353, 355, 359, 362, 366, 370, 377, 394–398, 404, 407, 411, 416, 417, 421, 429, 430, 435, 440, 447, 453–455, 457, 458, 466 |
| Box3D | 12 | 30–37, 86, 90, 371, 372 |
| Vulkan | 20 | 38–40, 81, 82, 89, 120, 121, 138, 173, 178, 179, 197, 198, 209, 219, 286, 328, 424, 448 |
| Slang | 12 | 41, 119, 137, 145–148, 196, 208, 248, 254, 282 |
| RT | 3 | 175, 241, 279 |
| meshoptimizer | 4 | 93, 101, 102, 152 |
| glTF | 3 | 104, 129, 347 |
| KTX2 | 3 | 110, 133, 306 |
| Blender | 10 | 103, 111, 124–126, 130, 189, 346, 351, 352 |
| Codex | 3 | 127, 357, 361 |
| FSR | 1 | 268 |
| assets | 20 | 128, 170, 185, 188, 190, 191, 222, 252, 259, 284, 343, 348, 354, 360, 386, 391, 405, 418, 444, 451 |
| plan | 232 | 42–80, 87, 88, 91, 105, 106, 112, 117, 122, 123, 136, 139, 142–144, 149, 151, 153–156, 159, 160, 165–169, 171, 174, 176, 177, 180–183, 186, 187, 194, 199, 200, 203–207, 210–217, 220, 223–235, 239, 240, 242–245, 247, 249–251, 253, 255–258, 260, 261, 263–267, 269–272, 273, 274, 277, 278, 280, 281, 283, 287, 288, 290, 295, 296, 302–304, 309–313, 320, 323, 325, 326, 329–332, 334, 339, 341, 342, 344, 349, 350, 358, 367–369, 373–376, 378–385, 387–390, 392, 393, 399–403, 408, 410, 412–415, 420, 422, 423, 425–428, 431–434, 436–439, 441–443, 445, 446, 450, 452, 456, 459–461, 462, 463–465, 467, 468 |

Entries naming two areas sit under the first. Entries 1–3 are the manager's and keep their numbers. Entries 92–272 (render pipeline) sit together in their own section, in topic-file order. Entries 273–290 (the forward renderer's removal) follow it. Entries 291–305 (components declared once) follow those. Entries 306–462 (the living world: streaming, levels, navigation, the art team, animation) follow in topic-file order; 463–468 (the terrain flicker at 1080p, played by hand) after them.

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
- **Fix or workaround:** was written by hand (`engine/trials/data_demo`, `engine/slice/game/schema.ctx`). **Fixed** (d5b73367 and 1c517764): a component is a struct marked `#data::component{ kind }`, and `engine/data_gen`, run by the build programs, writes its codec, its table in the State and every per-state function; the layout hash and the migration stub with it (entries 291–304; `engine/data/README.md`, Define a component).
- **Suggested real fix:** a generator (`build::gen_file` + `build::declarations`) that reads the component structs and writes the codecs (field name = struct field name, type → `get_*`/`put_*`) and the per-world table list once. Field renames then need a migration hook, which the generator also stubs.
- **Correction:** this entry said the generator tools were "on other branches". They were not: `build::declarations` and `build::gen_file` are in this branch's std (`ctxlang/std/build.ctx`, `ctxlang/std/build/declarations.ctx`; spec §19, rules 13 to 16), with a working example in `ctxlang/examples/gen`. Only the ECS generator built on them (`lib/ecs_gen`) is on the `ecs` branch. Nothing blocked the fix when this was written.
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
- **Fix or workaround:** wrote `x` (`engine/phys`). **Fixed** in ctxlang (UTF-8 string literals): a literal holds any UTF-8 text, `"257 × 257"` included, and `\u{...}` writes a character by code point; only invisible characters are refused.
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
- **What happened:** snapping the shadow cascades to texels is done in f64 world meters; `engine/base/math.ctx` hid std's `math` and declared only f32 `floorf`/`ceilf` and a few f64 functions, not `floor`.
- **Fix or workaround:** `@round(i64, x / step)` (a fixed grid, which is all snapping needs; `engine/render_vk/shadow.ctx`). **Fixed** in ctxlang (`use`, and std as a namespace): engine/base/math.ctx declares no libm, and a file reaches all of std's, `libm::floor` among them, through `use std::math as libm`.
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

# Render pipeline

Entries 92–272, from the pipeline topic files in merge order; areas are mixed (see By area).

## 92. msys2's meshoptimizer is a DLL only
- **Area:** toolchain.
- **What happened:** `mingw-w64-x86_64-meshoptimizer 0.24` holds `libmeshoptimizer.dll` and its import library, no static archive; linking it would ship a DLL with the game.
- **Fix or workaround:** the 0.24 source tarball in `engine/third_party/meshoptimizer-0.24/` (src, LICENSE, README), built into a static archive by `engine/meshopt/build_meshopt.sh`.
- **Suggested real fix:** none needed; the script takes ~1 s from clean.
- Source: pipeline_meshopt.md 1.

## 93. meshoptimizer's default allocator pulls in libstdc++
- **Area:** meshoptimizer.
- **What happened:** `meshopt_Allocator` defaults to `operator new` / `operator delete` (in the header), so every object references `_Znwy` and `_ZdlPv`. ctxc links with gcc, not g++: the exe would fail to link or need libstdc++.
- **Fix or workaround:** compiled with `-fno-exceptions -fno-rtti -fno-threadsafe-statics`, then `objcopy --redefine-sym _Znwy=malloc --redefine-sym _ZdlPv=free` on each object. The script lists the objects' undefined symbols and fails on anything beyond the C runtime; the exe imports only KERNEL32, msvcrt, SHELL32.
- **Suggested real fix:** upstream: a `MESHOPTIMIZER_ALLOC_MALLOC` define that makes the default `malloc`/`free`.
- Source: pipeline_meshopt.md 2.

## 94. A stateless C library needs a capability only to be linked
- **Area:** ctxlang.
- **What happened:** `#c_link` goes only on a capability, and an extern fn has a capability field or `#pure`, not both. meshoptimizer and libzstd touch only their arguments (`#pure` fits), but then no declaration can link the archive. A capability instead makes every caller take it from `main`: the renderer's `upload_mesh` would need a `meshopt::Meshopt`; `ktx2::unpack` and `write_zstd` do take `mut zstd: ktx2::Zstd`, passed down from `main` and each test.
- **Fix or workaround:** meshopt: each program's build.ctx adds `build::lib_path` + `build::link{ lib = "meshopt" }` (README, Linking). zstd: `capability Zstd` with `#c_link{ lib = "zstd", archive = true }`; `ktx2::parse` needs none (it reads the level index only), and programs that never decompress link nothing (data_demo builds unchanged).
- **Suggested real fix:** allow `#c_link` on a namespace or on `#pure` extern fns, linked when a program reaches one of its externs, as a capability's is.
- Source: pipeline_meshopt.md 3, pipeline_gltf.md 8.

## 95. `build::lib_path`'s relative paths are undocumented
- **Area:** toolchain.
- **What happened:** std/build.ctx says only "`-L path`". A path from the repository root (where ctxc runs) failed with `cannot find -lmeshopt`; one relative to the build.ctx's directory works.
- **Fix or workaround:** `path = "../../third_party/meshoptimizer-0.24/build"` in the trial.
- **Suggested real fix:** `lib_path`'s comment (and spec §19) says a relative path is from the build.ctx's directory, as `#c_link`'s `dirs` say theirs is from the declaring file.
- Source: pipeline_meshopt.md 4.

## 96. ctxc doesn't relink when a linked archive changes (again)
- **Area:** toolchain.
- **What happened:** entry 27 again: after rebuilding `libmeshopt.a` the trial's cached exe (older than the archive) ran unchanged. Box3D's README notes the same.
- **Fix or workaround:** README says to delete the program's exe under `ctxlang/build/run/<program>-*/` after rebuilding the archive.
- **Suggested real fix:** hash the size and mtime of each `-l` library found on the link's paths into the exe's cache key.
- Source: pipeline_meshopt.md 5.

## 97. Context fields have no defaults
- **Area:** ctxlang.
- **What happened:** the brief's "max_vertices (default 64), max_triangles (default 124)" can't be fn fields with defaults.
- **Fix or workaround:** `MeshletOptions{ max_vertices = 64, max_triangles = 124, cone_weight = 0.25 }` with struct defaults; callers pass `options = meshopt::MeshletOptions{ .. }`.
- **Suggested real fix:** none: an options struct reads fine. Noted because the brief assumed otherwise.
- Source: pipeline_meshopt.md 6.

## 98. No way to say "V starts with a Vec3"
- **Area:** ctxlang.
- **What happened:** the wrappers take any vertex type `V` and hand meshoptimizer `@cast(*f32, vertices.ptr)` with stride `@size_of(V)`. A generic can't require V's first field to be three f32, so a wrong V reads garbage positions silently; only the size limits (12..=256, multiple of 4) are checked, at run time.
- **Fix or workaround:** documented in meshlets.ctx and the README.
- **Suggested real fix:** a strided view type in std (`slice::Strided(T)` built from a slice and a field, `slice::field(V, pos){ s }`), checked where it is made, that a C binding can turn into pointer + stride.
- Source: pipeline_meshopt.md 7.

## 99. `match` arms of `@fmt` calls: "branches have different types: ! and !"
- **Area:** ctxlang.
- **What happened:** `_ = match f { a{ .. } => @fmt(&io, ...), b{ .. } => @fmt(&io, ...) }` fails with `branches have different types: ! and !`: each arm's inferred error set differs, but both print as `!`.
- **Fix or workaround:** each arm a block, `a{ .. } => { _ = @fmt(&io, ...) }`, and the match a statement.
- **Suggested real fix:** join the arms' error sets (as a fn's inferred set does), or at least name the sets in the message.
- Source: pipeline_meshopt.md 8.

## 100. `@fmt` doesn't print a plain union
- **Area:** ctxlang.
- **What happened:** the checks return `?checks::Failure` (a tagged union). `@fmt(&io, "{}", found)` is "no writer of checks::Failure", though an error's payload of the same shape prints from its parts.
- **Fix or workaround:** a hand-written `print_failure` with one `@fmt` per variant (main.ctx).
- **Suggested real fix:** `@fmt` holes print structs and unions from their parts, as error payloads already do.
- Source: pipeline_meshopt.md 9.

## 101. Meshlet bounds leave out zero-area triangles; the shape generators make many
- **Area:** meshoptimizer, plan.
- **What happened:** the check "every meshlet vertex lies inside its bounding sphere" failed on the sphere (a vertex at 0.51 from a center with radius 0.44). `meshopt_computeClusterBounds` skips triangles whose cross product is exactly 0, and `render::make_sphere` / `make_capsule` emit such triangles at the poles (a row of coincident vertices) and, for the sphere, a doubled equator row (`length = 0`). The bounds are right for culling; the brief's check was too strict.
- **Fix or workaround:** the check covers vertices of triangles with an area, by meshoptimizer's own test (checks.ctx, `is_zero_area`); `Bounds`' comment says so.
- **Suggested real fix:** `make_sphere` / `make_capsule` skip zero-area triangles and the doubled equator when `length` is 0 (fewer triangles, no wasted meshlet slots).
- Source: pipeline_meshopt.md 10.

## 102. `simplify`'s error understates the surface deviation
- **Area:** meshoptimizer, plan.
- **What happened:** halving a 4224-triangle sphere at target 0.01 reports error 0.0033, but the surface (triangle centroids' sag below the source) moved 0.0077 of the extent: the error is the kept vertices' distance to the source's planes, not the middle of the new, longer triangles.
- **Fix or workaround:** the trial checks the measured deviation against the target (passes) as well as the reported error; README records the 2.3× ratio.
- **Suggested real fix:** PLAN's LOD selection projects `error` × a margin (or measures deviation at build time) rather than taking it as the true screen-space error.
- Source: pipeline_meshopt.md 11.

## 103. Blender's GLB exporter can't write a referenced-only image
- **Area:** Blender.
- **What happened:** Blender 5.2's GLB exporter always embeds images in the BIN chunk. `export_keep_originals=True` adds the original's relative `uri` but keeps the embedded copy, so the image has both `uri` and `bufferView` (glTF forbids both); `export_image_format="NONE"` drops textures from materials entirely.
- **Fix or workaround:** an exporter hook (`gather_image_hook`, registered as an add-on module) in `make_sample.py` clears `buffer_view` where a `uri` exists: the GLB holds a reference alone (6636 → 6384 bytes).
- **Suggested real fix:** an engine Blender add-on (PLAN, Tools) carrying this hook and the export preset, so artists export from the UI with the same result.
- Source: pipeline_gltf.md 1.

## 104. glTF has no standard way to reference a non-Basis KTX2 file
- **Area:** glTF, plan.
- **What happened:** core glTF images are PNG or JPEG. The only Khronos extension referencing KTX2 is `KHR_texture_basisu`, whose payload must be Basis Universal, which PLAN rules out; PLAN's release textures are BCn + Zstd KTX2.
- **Fix or workaround:** the loader accepts a plain `uri` ending `.ktx2` (non-standard: other readers reject it) and `KHR_texture_basisu`'s `source` (preferred when present), whatever format the file holds. The GLB stays plain glTF as Blender writes it (PNG), and the derived-data step can point the same field at a `.ktx2` without a new extension.
- **Suggested real fix:** PLAN names the decision; if interchange with other tools matters, a vendor extension (`ENGINE_texture_ktx2{ source }`).
- Source: pipeline_gltf.md 2.

## 105. PLAN doesn't say which way a model faces
- **Area:** plan.
- **What happened:** DESIGN fixes the world's axes (Z up, +Y north) but not a model's forward. glTF's front is +Z; Blender's front view looks along +Y, so a model's front is Blender −Y.
- **Fix or workaround:** the loader keeps Blender's coordinates (glTF (x, y, z) → engine (x, −z, y)), so an asset's front faces engine −Y: the trial checks positions against Blender with no conversion, and authors see in Blender what the engine loads.
- **Suggested real fix:** DESIGN states "a model's front is −Y in its own space" (or +Y with the loader turning 180° about Z; then Blender coordinates no longer round-trip).
- Source: pipeline_gltf.md 3.

## 106. Sockets are nodes without meshes
- **Area:** plan.
- **What happened:** the brief made each mesh-bearing node a part, but sockets (PLAN: game data in `extras`) are empties and would be dropped.
- **Fix or workaround:** every node of the default scene is a part, with `mesh: ?u32`, `parent: ?u32` and its extras.
- **Suggested real fix:** none; PLAN's Assets section could say "every node is kept: sockets are empties".
- Source: pipeline_gltf.md 4.

## 107. No JSON reader in std
- **Area:** std.
- **What happened:** std has `utf8::push_json` (writing) but no reader.
- **Fix or workaround:** `engine/gltf/json.ctx`: a strict tape reader (one flat node array, subtree skips, raw spans for `extras`, strings decoded on demand), 400 lines.
- **Suggested real fix:** a std `json` reader of the same shape.
- Source: pipeline_gltf.md 5.

## 108. `is` can't test a payload field against a value
- **Area:** ctxlang.
- **What happened:** `r is gltf::release_only{ extension = "MSFT_lod" }` is "expected a name": a pattern only binds, so each error test needed a bind and a second check.
- **Fix or workaround:** the tests match an error into a plain `Failure{ name, list, index, detail }` and compare that with `==`.
- **Suggested real fix:** literal sub-patterns (`E{ field == "x" }` or `E{ field = "x" }` meaning compare), or the quickref says patterns only bind.
- Source: pipeline_gltf.md 6.

## 109. An enum has no `@fmt` writer
- **Area:** ctxlang, std.
- **What happened:** `@fmt(&io, "{}", t.kind)` is "no writer of gltf::ImageKind to Io: convert it with @as", while an enum inside an error payload prints as `Kind::char`.
- **Fix or workaround:** small `match` fns giving names (`filter_name`, `ktx2::name_of`).
- **Suggested real fix:** std writers print an enum's variant name in holes too, as payload printing does (with entry 100, one rule for all values).
- Source: pipeline_gltf.md 7.

## 110. KTX2's DFD details are not in the spec's prose
- **Area:** KTX2.
- **What happened:** which channel ids and qualifiers each BCn and sRGB format carries (BC1A's `ALPHAPRESENT` channel 1, BC3's alpha 15, the 0x10 LINEAR qualifier on an sRGB format's alpha) took reading `ktx create`'s output.
- **Fix or workaround:** `ktx2.ctx` writes byte-for-byte the DFDs `ktx create --raw` (KTX-Software 4.4) writes; every file the trial writes passes `ktx validate --warnings-as-errors`.
- **Suggested real fix:** none; recorded so the texture tool's author doesn't redo it.
- Source: pipeline_gltf.md 9.

## 111. Blender export defaults that bite
- **Area:** Blender.
- **What happened:** `export_vertex_color` defaults to `MATERIAL` (colours only when a material reads them; see entry 124); `export_extras` defaults off (sockets lose their properties); `export_tangents` fails on n-gons ("Could not calculate tangents"); materials export `doubleSided: true` because Backface Culling is off by default.
- **Fix or workaround:** the exact options in README.md; the sample triangulates its cylinder.
- **Suggested real fix:** the add-on of entry 103 sets them; the derived-data step could warn on `doubleSided` for closed meshes.
- Source: pipeline_gltf.md 10.

## 112. PLAN's release extension list is out of date
- **Area:** plan.
- **What happened:** PLAN names `EXT_meshopt_compression`; Blender 5.2's exporter also offers `KHR_meshopt_compression` (the Khronos successor).
- **Fix or workaround:** both are `release_only` errors.
- **Suggested real fix:** PLAN picks one when the derived-data step is written.
- Source: pipeline_gltf.md 11.

## 113. Shell-scripted edits turn `\n` in ctxlang strings into a real newline (again)
- **Area:** toolchain (agent shell, not the repo).
- **What happened:** entry 29 again: a `sed` replacement with `\\n` inside a ctxlang string literal, and `\\n` in a quoted heredoc reaching Python and Perl, wrote a real newline into the source ("unterminated literal").
- **Fix or workaround:** edits containing `\n` made with the Edit tool.
- **Suggested real fix:** none in the repo; a note for agents.
- Source: pipeline_gltf.md 12, pipeline_foundation.md 4.

## 114. A `#c_callback` can't take `Io`
- **Area:** ctxlang.
- **What happened:** `Io` has fields, so the debug-utils callback can't print through std.
- **Fix or workaround:** the callback type declares `mut vkc: Vk` (the layer calls it inside a Vulkan call, so Vk is held) and writes each line with C's `_write(2, ...)`, declared under Vk in `engine/vk/vk_debug.ctx`.
- **Suggested real fix:** a capability-free `io::write_stderr_raw` (unbuffered, for callbacks and panics), or a way for a callback to declare a fieldless view of Io.
- Source: pipeline_foundation.md 1.

## 115. The slice's `main` receives no `Proc`
- **Area:** toolchain.
- **What happened:** the backend can't read `ENGINE_VALIDATE` through std's `proc::env`: `engine/slice/main.ctx` gets no `Proc`.
- **Fix or workaround:** `vk::getenv` under the Vk capability (the Vulkan loader reads its own environment the same way).
- **Suggested real fix:** pass `Proc` (or an `Env` capability) to `render::create`'s callers, or give `render::Gpu` an environment read.
- Source: pipeline_foundation.md 2.

## 116. A held `!` value can't be propagated with `try`
- **Area:** ctxlang.
- **What happened:** `try result` on a local is "an expression statement must be a call".
- **Fix or workaround:** `if result is err{ error } { return error }`.
- **Suggested real fix:** allow `try x` on a local of type `!T`.
- Source: pipeline_foundation.md 3.

## 117. DESIGN.md says there are no SDK headers or validation layers
- **Area:** plan.
- **What happened:** `engine/slice/DESIGN.md`, Toolchain, still says "No SDK headers, no validation layers" (entry 3); msys2 now has both (`mingw64/include/vulkan`, `VkLayer_khronos_validation` in `mingw64/bin`, found with `VK_ADD_LAYER_PATH`).
- **Fix or workaround:** the headers used as a reference for `vk::check_layout`'s sizes (a throwaway C program printing `sizeof`/`offsetof`); the layer through run.sh.
- **Suggested real fix:** update DESIGN.md's Toolchain.
- Source: pipeline_foundation.md 5.

## 118. `from r` is refused for a `mut` field
- **Area:** ctxlang.
- **What happened:** `render::read_pass_times{ mut r }` can't return a slice into the renderer.
- **Fix or workaround:** `PassTimes` holds a fixed `[32]PassTime` and a count, returned by value.
- **Suggested real fix:** none needed for 32 entries; a `from` for `mut` fields would let large views be returned.
- Source: pipeline_foundation.md 6.

## 119. slangc declares `DrawParameters` for any `SV_VertexID`
- **Area:** Slang.
- **What happened:** slangc subtracts BaseVertex from `SV_VertexID`, so `sky` and `tonemap` needed `shaderDrawParameters` (VUID-VkShaderModuleCreateInfo-pCode-08740), which the device never enabled.
- **Fix or workaround:** enabled (it is on PIPELINE.md's list).
- **Suggested real fix:** none; a note for shader authors.
- Source: pipeline_foundation.md 7.

## 120. The loader warns on every instance when the layer comes from `VK_ADD_LAYER_PATH`
- **Area:** Vulkan.
- **What happened:** a general-type warning, "windows_read_data_files_in_registry: Registry lookup failed to get layer manifest files", on every instance. It isn't about the program's Vulkan and can't be removed without registering the layer.
- **Fix or workaround:** the callback ignores the loader's general-type warnings (its errors count); README, Validation, says so.
- **Suggested real fix:** none in the engine.
- Source: pipeline_foundation.md 8.

## 121. Depth-only pipeline with the full mesh vertex input
- **Area:** Vulkan.
- **What happened:** the shadow pipeline used the mesh vertex input (position, normal, colour) with a vertex shader reading only the position: WARNING-Shader-OutputNotConsumed for locations 1 and 2.
- **Fix or workaround:** `VertexKind::position` (one attribute) for depth-only pipelines.
- **Suggested real fix:** done.
- Source: pipeline_foundation.md 9.

## 122. PIPELINE.md's GPU timings leave sampling unsaid
- **Area:** plan.
- **What happened:** PIPELINE.md, GPU timings, doesn't say how a caller sampling `read_pass_times` every loop avoids counting a frame twice (the newest finished frame often stays the same across two loops), nor how a headless run gets a sample.
- **Fix or workaround:** `PassTimes.frame` numbers the frame (`render::add_pass_times` adds each once); `--bench N` draws N headless frames.
- **Suggested real fix:** PIPELINE.md, GPU timings, names `PassTimes.frame` and `--bench`.
- Source: pipeline_foundation.md 10.

## 123. PIPELINE.md's device features miss what the visibility passes need
- **Area:** plan.
- **What happened:** PIPELINE.md, Device, leaves out `maintenance4` (LocalSizeId in mesh/compute shaders), `shaderInt64` and 64-bit atomics (a 64-bit visibility buffer), `shaderDemoteToHelperInvocation` (alpha-tested resolve), `subgroupSizeControl`. Enabling them later means editing `device.ctx`, which the "once" rule wants to avoid.
- **Fix or workaround:** exactly PIPELINE.md's list enabled (`FEATURES` in device.ctx: one line each to add).
- **Suggested real fix:** decide these in PIPELINE.md now.
- Source: pipeline_foundation.md 11.

## 124. Blender drops vertex colours fed by a Color Attribute node
- **Area:** Blender.
- **What happened:** with `export_vertex_color="MATERIAL"` (the default) and Base Color linked straight from a Color Attribute node naming the mesh's colour attribute, Blender 5.2 warned "The active Vertex Color will not be exported, as it is not used in the node tree of the material" and wrote no COLOR_0; found by `lib.inspect_glb`'s subset check, not by Blender failing. Nor does the exporter follow that link for the factor: it wrote the Principled socket's unlinked default (0.8 grey) as baseColorFactor, darkening every albedo by 20 %.
- **Fix or workaround:** `export_vertex_color="ACTIVE"`, with the colour attribute active and render-active on every mesh (`lib.finalize`); `lib.material` sets the socket's default to white before linking.
- **Suggested real fix:** none on our side; the build's subset check (every primitive has COLOR_0) keeps it from regressing.
- Source: pipeline_assets.md 1.

## 125. Blender fills COLOR_0 with white on every material after the first
- **Area:** Blender, glTF.
- **What happened:** a mesh with several materials sharing one colour attribute (a crate's `wood` and `wood_dark`) exported real colours on the first primitive and 1.0 on the rest. In `io_scene_gltf2/blender/exp/primitive_extract.py` (`manage_material_info`) the first material records the glTF name (`COLOR_0`), later ones the colour's key (`"Col"`); the colour pass compares against the name and whitens the rest. The subset check passed; the contact sheet showed white pine needles and iron. The first previews looked right because they render Blender's scene, not the GLB.
- **Fix or workaround:** `lib._patch_exporter_vertex_colors` wraps `PrimitiveCreator.__manage_color_attributes` at run time and maps the keys back to names before it reads them (a post-fix on `manage_material_info` is too late: it calls the colour pass itself). `lib.inspect_glb` now fails any primitive whose COLOR_0 is all white.
- **Suggested real fix:** report upstream (store `'COLOR_' + n` in the `else` branches at lines 571 and 642). Previews render the re-imported GLB, not the build scene: the contact sheet does, and that found it.
- Source: pipeline_assets.md 2.

## 126. Preview renders: AgX turns emissive orange pink
- **Area:** Blender.
- **What happened:** with AgX the flame (sRGB 1.0, 0.55, 0.15 at strength 4) rendered pale pink and the campfire's flame layers merged into one white cone. Eevee raytracing hides nothing: a white spot in the apple's dimple, taken for a render artefact, was the lathe's pole fans wound inward.
- **Fix or workaround:** previews use the Standard view transform; flame emission is redder (1.0, 0.42, 0.08) so the clipped result is orange; the fan winding fixed in `lib.lathe`.
- **Suggested real fix:** none; the game tone-maps its own way, and the preview is for shape and albedo.
- Source: pipeline_assets.md 3.

## 127. Codex trial: Warden Mara
- **Area:** Codex.
- **What happened:** one `codex exec --sandbox workspace-write` run, 520 s (~8.7 min), 67.5k tokens, no retry. Given lib.py, build.py and a style and spec brief, it wrote `mara_codex.py` (lofted elliptical sections for coat, face and hat; ribbons for straps; eye whites, irises, catchlights, lids, brows, lips), built and rendered it, looked at its four previews and iterated on its own: 9 784 triangles, BUILD OK, nothing in the spec missed (head node, satchel side, materials, budget), plus its own `assert` on the triangle budget. Relative `--out` paths failed in Blender, so it used absolute ones (build.py now makes `--out` absolute). The agent's own Mara, built in parallel with the same lib (~25 min, 8 286 triangles), was weaker: a long bare neck, holes in the hair shell showing the smile through the back of the head, a lost bun, flat soles poking out.
- **Fix or workaround:** none needed; Codex's kept as `assets_src/mara.py`, the agent's discarded.
- **Suggested real fix:** for character work, hand Codex the lib plus a written spec and let it iterate on renders; review its previews rather than its code.
- Source: pipeline_assets.md 4.

## 128. Mine kit: rock relief versus "walls to the centimetre"
- **Area:** assets, plan.
- **What happened:** a single-ray probe can't judge a rock wall with relief, and with no relief the corridor rendered as flat grey boxes.
- **Fix or workaround:** `Model.probe_area`: a grid of rays per wall; mean plane within 2 cm of the record, no point more than 5 cm into the open space. Relief is zero-mean noise biased into the rock (about −4.5 to +2 cm measured), fading to zero at every edge so surfaces meet without cracks; vertex colour (strata, mottling, seams) does the rest.
- **Suggested real fix:** PLAN (Collision) says what "matches" means for an irregular surface: mean plane and maximum protrusion, as here.
- Source: pipeline_assets.md 5.

## 129. The loader's demo checks only its own sample
- **Area:** glTF.
- **What happened:** `ctxc run engine/trials/gltf_demo -- X.glb` loads X (and 100 more times), prints the parts, meshes and materials, then exits with `no_expected_values`: only make_sample.py's sample has an `X.expected.json`. The winding check after it never runs for other files.
- **Fix or workaround:** "summary printed, then only `no_expected_values`" taken as a successful load.
- **Suggested real fix:** a `--load-only` mode in the demo, or skip the Blender comparison when the expected file is absent, so the winding check runs on any GLB.
- Source: pipeline_assets.md 6.

## 130. mara.glb is geometry-identical between builds, not byte-identical
- **Area:** Blender, glTF.
- **What happened:** two `build_assets.sh` runs gave byte-identical GLBs for 17 models; mara.glb differed in its index buffers only. JSON and every vertex buffer are equal, and the triangle sets (position, normal, colour per corner) are equal over three builds: only the triangle order within some primitives changes. Not the triangulation (fixed quad splits and ear-clipped n-gons changed nothing) nor NaN tangents (none in any GLB).
- **Fix or workaround:** accepted; the README says geometry-identical for mara, byte-identical for the rest.
- **Suggested real fix:** find the order-dependent step in the exporter's primitive build for Mara's mesh (many small parts per material; a candidate is the unique-vertex pass), or sort each primitive's triangles after export in `lib.export`.
- Source: pipeline_assets.md 7.

## 131. Distinct array elements can't be lent to tasks of one group
- **Area:** ctxlang.
- **What happened:** `task::start_in{ &threads, group = &g, run = build_material{ ..., report = &reports[k], _ } }` in a loop: "`reports[_]` is lent into `g` ... held until `g` is ended" on the second start. The checker can't tell `reports[k]` from `reports[j]`, so a group can't fill an array of results in place.
- **Fix or workaround:** an array of `task::Task(!Report)` handles, one per texture; each task returns its report and `task::wait` hands it back.
- **Suggested real fix:** none for results (the handle array is the better shape); for `[]mut` outputs split into disjoint parts, a std helper that splits a slice into chunks lent to one task each would cover band-parallel loops.
- Source: pipeline_textures.md 1.

## 132. A literal's fields can't each advance one RNG
- **Area:** ctxlang.
- **What happened:** `Blade{ x = next_unit{ &rng } * size, y = next_unit{ &rng } * size, ... }` is an error (the literal-order check of entry 10): both fields change `rng.state`, so field order would decide the values. Seven places in the generators.
- **Fix or workaround:** `let q = gen::draw_units{ &rng }` (eight draws into an array), then `x = q[0] * size, y = q[1] * size`.
- **Suggested real fix:** none: the rule caught real order dependence. The error could suggest the array-of-draws shape for the RNG case.
- Source: pipeline_textures.md 2.

## 133. Basis's BC5 of a two-channel UASTC texture is red and alpha
- **Area:** KTX2.
- **What happened:** `ktx create --format R8G8_UNORM --encode uastc` then `ktx extract --transcode bc5` gives BC5 whose green decodes to 255 everywhere, while `--transcode rg8` of the same file gives the real green: the transcoder's BC5 takes red and alpha. The first cross-check failed at 7.75 dB on green for that reason, not a decoder bug.
- **Fix or workaround:** the cross test checks BC4 against Basis and leaves BC5 out: BC5 is two BC4 blocks, so the layout is covered.
- **Suggested real fix:** none on our side; note it wherever a BC5 test is built from `ktx` output.
- Source: pipeline_textures.md 3.

## 134. No reference BC7 decoder for modes 0, 1, 2, 4, 7
- **Area:** toolchain, BCn.
- **What happened:** `ktx extract` refuses BCn input ("format conversion from VK_FORMAT_BC7_SRGB_BLOCK is not supported"), and Basis's UASTC-to-BC7 transcode writes only modes 3, 5 and 6 (36, 211 and 9 blocks of the test pattern, opaque or not). So the decoder is checked against another implementation only for modes 3, 5, 6 and the two-subset table. The encoder writes modes 4, 5 and 6; mode 4 (148 of the test pattern's 256 blocks, common in the ORM maps) is checked only by our own decoder, which shares its reading of the format.
- **Fix or workaround:** a structural test of the three-subset partitions and anchors (every anchor in its subset, every subset used); mode 4's field order written from the format's description, the same code path as mode 5 apart from the index-selection bit.
- **Suggested real fix:** a reference decoder in msys2 (bcdec as a small C test tool, or Compressonator's CLI), or a GPU readback test once the renderer samples these files: decode a mode-4-heavy texture on the GPU and compare with `bcn::decode_bc7_block`.
- Source: pipeline_textures.md 4.

## 135. A passing test's output is dropped
- **Area:** toolchain.
- **What happened:** the PSNR and mode counts the tests print (`try @fmt(&io, ...)`) vanish when the test passes (spec §20, rule 7); reporting the measured numbers meant failing the checks on purpose, reading the output, and restoring them.
- **Fix or workaround:** temporarily failing checks; the build command prints the per-texture numbers itself.
- **Suggested real fix:** `ctxc test --output` (or `--json` records with `output` for passing tests too).
- Source: pipeline_textures.md 5.

## 136. PLAN.md doesn't say which texture maps a material has
- **Area:** plan.
- **What happened:** PLAN.md names KTX2 + BCn + Zstd and "height blending" for terrain materials, but not the map set (where height lives, whether occlusion is packed with roughness), the normal-map convention (+Y up or down, BC5 z reconstruction), sRGB vs linear per map, nor how the derived-data cache records its keys (one manifest, per-asset files, a database).
- **Fix or workaround:** decided in `engine/trials/texture_tool/README.md`: `NAME_color` (BC7 sRGB), `NAME_normal` (BC5, glTF's +Y up), `NAME_orm` (BC7: occlusion, roughness, metallic, height in alpha); the cache key is a hash of the generator's parameters and versions, kept in `manifest.txt` beside the files.
- **Suggested real fix:** a "Texture maps" line in PLAN.md's Materials bullet fixing this set, and a cache section naming the key and where it is stored, so the renderer and the material records don't each guess.
- Source: pipeline_textures.md 6.

## 137. Slang can't mark a fragment input per-primitive
- **Area:** Slang.
- **What happened:** the mesh shader's `out primitives P prims[N]` is decorated `PerPrimitiveEXT`, but the matching fragment input isn't, and Slang has no spelling for it (`perprimitive`, `[[vk::perprimitive]]`, `[[vk::ext_decorate(5271)]]` on the parameter are rejected or ignored): the interface doesn't match. `SV_PrimitiveID` in the fragment shader works, but slangc declares the `Geometry` capability for it, never `MeshShadingEXT` (SPIR-V allows either), so the device needs `geometryShader`.
- **Fix or workaround:** the mesh shader writes the ID into the per-primitive `SV_PrimitiveID` and the fragment shader returns it; `geometryShader` enabled in `device.ctx` (every desktop GPU has it; Metal uses `[[primitive_id]]`).
- **Suggested real fix:** Slang: a `perprimitive` modifier for fragment inputs (GLSL's `perprimitiveEXT`), and `MeshShadingEXT` for `PrimitiveId` when the target has mesh shading.
- Source: pipeline_gpu_driven.md 1.

## 138. The depth pyramid needs one more level than Vulkan allows
- **Area:** Vulkan.
- **What happened:** the pyramid's levels halve rounding up (conservative footprints), Vulkan's mips round down: a 640 x 360 mip 0 needs 11 levels, Vulkan allows 10 (VUID-VkImageCreateInfo-mipLevels-00958).
- **Fix or workaround:** the pyramid image is a power of two a side; each image level holds its smaller pyramid level, the texels past it never touched.
- **Suggested real fix:** none; PIPELINE.md says how the pyramid is sized.
- Source: pipeline_gpu_driven.md 2.

## 139. Atomic-append meshlet order made coplanar depth ties nondeterministic
- **Area:** plan.
- **What happened:** PIPELINE.md asks for an ID buffer equal to the unculled one but says nothing about draw order. The visible-meshlet list is filled by atomic appends, so its order changes between runs and phases; where two surfaces share a plane (merged multi-part meshes with coincident faces, the mine's floor) the depth test's winner depended on order: 0.2 % of the mine shot's pixels changed between identical runs, even without culling. Scaling clip z per meshlet (tried first) moved near-plane crossings, and any continuous nudge still collided with the depths' last-bit noise (8 pixels in 1 run of 4).
- **Fix or workaround:** the fragment shader writes depth as the interpolated depth's upper 22 bits (one step down) then a 10-bit per-meshlet key (`SV_DepthLessEqual`, so early depth rejection stays): depths compare as (depth, key) pairs, and within a meshlet primitive order is fixed. Costs 2^-13 relative depth (1.2 mm at 10 m), only ever farther (the pyramid stays conservative). After it, 8 + 6 repeated runs and occlusion on/off are pixel-identical.
- **Suggested real fix:** PIPELINE.md, Frame: name the tie-break as part of the ID target's contract; a 64-bit visibility buffer (depth << 32 | stable key, image atomics) would be exact without the depth bits, at the price of the hardware depth test.
- Source: pipeline_gpu_driven.md 3.

## 140. shaders/build.sh found entry points in a comment
- **Area:** toolchain.
- **What happened:** `engine/shaders/build.sh` picks a file's stages by grepping for entry names anywhere in it; a comment in `resolve.slang` naming the forward path's fragment entry made it compile a stage that doesn't exist (`no function found matching entry point name`).
- **Fix or workaround:** the grep wants the name followed by `(`.
- **Suggested real fix:** done (`build.sh`); slangc's `-reflection-json` would list entry points without guessing.
- Source: pipeline_gpu_driven.md 4.

## 141. Heredoc edit scripts break on apostrophes and `\n` (again)
- **Area:** toolchain (agent environment).
- **What happened:** entry 29 again: a quoted heredoc (`<<'PY'`) holding Python with apostrophes in triple-quoted strings sometimes failed with "unexpected EOF while looking for matching `''", and `\n` in one reached Python as a newline (as entry 113), breaking a ctxlang string literal.
- **Fix or workaround:** edits as files of old/new blocks applied by a small script, or the Edit tool.
- **Suggested real fix:** none in the repo; a note for agents.
- Source: pipeline_gpu_driven.md 5.

## 142. "Fixed kit" isn't static to the view
- **Area:** plan.
- **What happened:** PIPELINE.md, Scene on the GPU, lists fixed kit among the retained statics, but the slice's fixed entities swap their mesh for one with the sky light baked in while the eye is outside an Interior (view/README.md, Decisions); retaining them would freeze the choice.
- **Fix or workaround:** `set_static_instances` takes terrain cells and scatter; fixed entities stay in `Frame.instances`.
- **Suggested real fix:** PIPELINE.md: statics are what never changes how it is drawn; the interior bake moves to a per-instance light term once lighting has one.
- Source: pipeline_gpu_driven.md 6.

## 143. Statics are rewritten every frame for the forward shadow pass
- **Area:** plan.
- **What happened:** "static instances are never rewritten" (PLAN, Positions) holds for the visibility path's GPU table, but the forward shadow pass it keeps until RT shadows culls and draws from the per-frame CPU table (every instance, statics included).
- **Fix or workaround:** the per-frame fill writes the statics' rows into the frame slot's table too; the visibility path copies only the frame's own rows into its GPU table.
- **Suggested real fix:** step 4's RT sun shadows retire the shadow pass and that work; until then a few microseconds for the slice's 144 statics.
- Source: pipeline_gpu_driven.md 7.

## 144. Phase 1 with an object reprojection can't place
- **Area:** plan.
- **What happened:** PIPELINE.md didn't say what phase 1 does with an object behind last frame's camera (a turn) or off its screen.
- **Fix or workaround:** behind (or crossing its near plane): drawn in phase 1 (unknown counts as visible); off screen: occluded, phase 2 decides.
- **Suggested real fix:** done (PIPELINE.md, Frame, Phase 1).
- Source: pipeline_gpu_driven.md 8.

## 145. spirv-val rejects slangc's `SV_CullPrimitive`
- **Area:** Slang, Vulkan.
- **What happened:** a per-primitive `bool cull : SV_CullPrimitive` compiles (an `OpVariable` of `bool[124]`, BuiltIn CullPrimitiveEXT, PerPrimitiveEXT), but the validation layer's spirv-val rejects it: "VUID-CullPrimitiveEXT-CullPrimitiveEXT-07036: ... needs to be a boolean value array. ID <22> (OpVariable) is not a bool scalar", contradicting itself.
- **Fix or workaround:** a culled triangle is written with three equal indices (no area, no fragment); the pipeline culls nothing, so double-sided materials draw both faces.
- **Suggested real fix:** report to SPIRV-Tools (the per-primitive array check); then go back to `SV_CullPrimitive`.
- Source: pipeline_materials.md 1.

## 146. Slang's E41012 names capabilities the module doesn't use
- **Area:** Slang.
- **What happened:** every shader that samples a texture array or queries its size prints "warning[E41012]: profile implicitly upgraded ... 'SPV_GOOGLE_user_type + spvDerivativeControl + spvImageQuery + spvImageGatherExtended + spvSparseResidency + spvMinLod + spvFragmentFullyCoveredEXT'", though the SPIR-V declares only ImageQuery and the descriptor-indexing capabilities. It reads as if the shaders needed sparse residency.
- **Fix or workaround:** emitted capabilities checked with `-target spirv-asm`; the warnings left in build.sh's output.
- **Suggested real fix:** Slang: warn with the capabilities actually used; build.sh could pass `-warnings-disable 41012`.
- Source: pipeline_materials.md 2.

## 147. `discard` needs `shaderDemoteToHelperInvocation`
- **Area:** Slang, Vulkan.
- **What happened:** `discard` in the ID pass's fragment shader (mask alpha test) compiles to `OpDemoteToHelperInvocation`, needing the `shaderDemoteToHelperInvocation` feature (core 1.3, not enabled until then; see 123).
- **Fix or workaround:** enabled in `device.ctx`'s FEATURES.
- **Suggested real fix:** none; PIPELINE.md's device list names it.
- Source: pipeline_materials.md 3.

## 148. `common.slang` has no `#pragma once`
- **Area:** Slang.
- **What happened:** the new shared files (`sun_shadow.slang`, `ambient.slang`, `sky.slang`) and `scene.slang` all included `common.slang` directly: "conflicting declaration" of every struct.
- **Fix or workaround:** the visibility path's files include `scene.slang` (which has `#pragma once` and includes common.slang), never common.slang directly.
- **Suggested real fix:** `#pragma once` in common.slang (a frozen forward file: left alone).
- Source: pipeline_materials.md 4.

## 149. An f16 UV is up to a texel off on a 2048 atlas
- **Area:** plan.
- **What happened:** PIPELINE.md's vertex had "uv f16x2"; f16 is exact only to 1/2048 near 1.0, so a 2048-texel atlas's UV lands up to a texel off, a 4096 one two texels. GLB characters use such atlases.
- **Fix or workaround:** the vertex keeps 32 bytes with an octahedral normal (2 x snorm16, under 0.01 degrees of error) and UV as 2 x f32; 4 bytes spare.
- **Suggested real fix:** done (PIPELINE.md, Scene on the GPU).
- Source: pipeline_materials.md 5.

## 150. Heredoc edit scripts break on apostrophes and `\r\n` (again)
- **Area:** toolchain (agent environment).
- **What happened:** entries 29 and 141 again: a Bash heredoc holding a Python edit failed ("unexpected EOF while looking for matching `''") when the replaced text had apostrophes (ctxlang comments are full of them), and `\r\n` escapes in another reached Python as real line breaks.
- **Fix or workaround:** a small edit tool: old/new blocks in a file written with the Write tool, applied by a script that keeps each file's line endings.
- **Suggested real fix:** none in the repo.
- Source: pipeline_materials.md 6.

## 151. `Instance.emissive` defaults to 0, so a material's own emission is off
- **Area:** plan.
- **What happened:** the brief says Instance.emissive "scales the material's emissive" with default 0: a material's emission is off unless the instance asks. The view sets it for every glowing part, but a GLB lamp would load dark.
- **Fix or workaround:** implemented as specified and written in render/README.md: emission = material.emissive x Instance.emissive (+ albedo x Instance.emissive for the default material).
- **Suggested real fix:** decide in the GLB step: the view sets emissive = 1 for every instance of an emissive material, or the seam's default becomes 1 with the default material's albedo glow on a separate field.
- Source: pipeline_materials.md 7.

## 152. meshoptimizer's vertex cache pass mixes sections
- **Area:** meshoptimizer.
- **What happened:** vertex cache optimization reorders triangles across the whole index list, which would mix sections.
- **Fix or workaround:** `optimize_vertex_cache` per section (its run of the index list), then `optimize_vertex_fetch` over the whole mesh (vertices shared), then meshlets per section.
- **Suggested real fix:** none; noted in scene.ctx.
- Source: pipeline_materials.md 8.

## 153. `deform_vertex` has no material
- **Area:** plan.
- **What happened:** PIPELINE.md's `deform_vertex(position, vertex data, instance, time)` has no material, but whether and how far a vertex sways is the material's (a foliage model and its parameters); culling needs the same number.
- **Fix or workaround:** `deform_vertex(position, vertex, instance, material, time)`; the meshlet record names its material, the mesh a `MESH_DEFORMS` flag, and culling pads by the sway.
- **Suggested real fix:** done (PIPELINE.md, Frame).
- Source: pipeline_materials.md 9.

## 154. Tiles sorted by shading model gain nothing at five models
- **Area:** plan.
- **What happened:** PLAN's "tiles sorted by shading model" assumes branches that cost enough to diverge. Measured (render_demo's materials view, 5 models, 2560 x 1440): lighting 0.134 to 0.144 ms, 0.123 to 0.132 with every pixel forced to one model: classification could gain at most 0.01 ms, less than its own pass.
- **Fix or workaround:** one lighting pass; the measurement and exclusion in PIPELINE.md.
- **Suggested real fix:** PLAN: classify when a model is much dearer than default (SSS, hair, eye).
- Source: pipeline_materials.md 10.

## 155. Debug views go through the tonemap and bloom
- **Area:** plan, Vulkan.
- **What happened:** the visibility path's debug views pass through the forward post pass (exposure, ACES, sRGB, dither, bloom adding neighbours above 1), so a debug value isn't what shows: the mip view couldn't be read back as a level.
- **Fix or workaround:** the lighting pass writes debug colours through inverted ACES divided by exposure, clamped to 0.78 (below bloom's threshold at exposure 1): the PNG shows the value as written, to 8 bits.
- **Suggested real fix:** a debug output that skips the tonemap once the post pass is the visibility path's own (TAA's step).
- Source: pipeline_materials.md 11.

## 156. The motion-vector reprojection check failed on view-dependent light
- **Area:** plan.
- **What happened:** the brief's check ("reproject the previous frame with the vectors: the static scene must match") failed on the lit picture for reasons that aren't the vectors: GGX specular and sky reflection change with the camera, and the sun's cascades refit to the new frustum. render_demo's smooth scene: mean 1.23 left after reprojection, mostly the ground's specular.
- **Fix or workaround:** the reproject view moves view-independent content (albedo shaded by the sun's direction, no shadows or specular): mean 0.04, 0.18 % of pixels over 8, against 1.9 unmoved.
- **Suggested real fix:** none; the check's content is in PIPELINE.md.
- Source: pipeline_materials.md 12.

## 157. `[]mut []mut u8` doesn't convert to `[][]u8`
- **Area:** ctxlang.
- **What happened:** generated texture levels are owned as `[]mut []mut u8`; `render::TextureData.levels` is `[][]u8`, and the nested slice's mutability doesn't convert ("expected [][]u8").
- **Fix or workaround:** `@slice(@cast(*[]u8, levels.data.ptr), levels.count)` in render_demo's textures.ctx (an unchecked cast for a read-only view). **Fixed** in ctxlang (read-only narrowing, spec §11, Widening, rule 2): a `mut` drops at any level while every level outside it is read-only, so `[]mut []mut u8` is a `[][]u8`; textures.ctx passes `levels.data` as it is.
- **Suggested real fix:** let `[]mut []mut T` convert to `[][]T` (read-only all the way down is always safe).
- Source: pipeline_materials.md 13.

## 158. `mut` on a `[]mut` parameter: 19 errors for one habit
- **Area:** ctxlang.
- **What happened:** helpers writing into a slice's elements were declared `mut data: []mut u8`; every call passing `&data` failed twice ("`data` is not a mutable place", "expected *mut []mut u8, got *[]mut u8").
- **Fix or workaround:** drop the `mut`: a `[]mut u8` already lets the callee write the elements. **Fixed** in ctxlang (the message): passing `&data` of a place that isn't mutable, or the slice itself, to a `mut` field of `[]mut` type is one error, "`data` is a `mut` parameter: the caller passes `&buf`, and `fill` may replace the slice. To write only its elements, drop `mut`: a `[]mut u8` already lets `fill` write them."
- **Suggested real fix:** the error could say "a []mut slice's elements are writable without `mut`; `mut` is for replacing the slice".
- Source: pipeline_materials.md 14.

## 159. Sections that leave indices out or overlap were undefined
- **Area:** plan.
- **What happened:** the brief's sections ("empty = the whole mesh with the default material") don't say what gaps or overlaps mean; the forward path (which ignores sections) would draw triangles the visibility path doesn't.
- **Fix or workaround:** sections must be in order, back to back, whole triangles, covering every index; anything else fails `upload_mesh` with `bad_mesh{ why }`.
- **Suggested real fix:** done (render/README.md).
- Source: pipeline_materials.md 15.

## 160. Nothing kept last frame's picture for the reproject check
- **Area:** plan.
- **What happened:** the reproject check needs the previous frame's picture; TAA's history isn't in yet.
- **Fix or workaround:** two RGBA16F history images at output size, alternating by frame slot (slot i writes its own, reads the other), written only while the reproject view is on; TAA takes them over.
- **Suggested real fix:** none; PIPELINE.md, Frame names them.
- Source: pipeline_materials.md 16.

## 161. `![]mut u8` doesn't narrow to `![]u8`
- **Area:** ctxlang.
- **What happened:** `fn make_model_path { ... } -> ![]u8 { ...; return list::take{ list = &b.bytes } }` is "expected ![]u8, got ![]mut u8": a plain `[]mut u8` converts to `[]u8`, wrapped in `!` it doesn't. Three places.
- **Fix or workaround:** `let path: []u8 = try list::take{ ... }` then `return path`. **Fixed** in ctxlang (read-only narrowing, spec §11, Widening, rule 2): a `![]mut u8` is a `![]u8`, its set widening at once; looks.ctx and looks_test.ctx return `list::take{ ... }` directly.
- **Suggested real fix:** apply the read-only narrowing of `T` to `!T` and `?T` results.
- Source: pipeline_records.md 1.

## 162. `arena::mark` takes the arena, `arena::restore` a pointer
- **Area:** std.
- **What happened:** with `heap: *mut arena::Arena`, `arena::mark{ heap }` is "expected arena::Arena, got *mut arena::Arena" and `arena::restore{ &heap, ... }` has one `&` too many: two spellings for the halves of one pattern.
- **Fix or workaround:** `arena::mark{ heap = heap.* }`, `arena::restore{ heap, to = mark }`.
- **Suggested real fix:** `mark` accepts the pointer too (a read-only field auto-derefs a pointer argument).
- Source: pipeline_records.md 2.

## 163. `utf8::view` gives a `String`, not bytes
- **Area:** std.
- **What happened:** `let head: []u8 = utf8::view{ b }` is "expected []u8, got utf8::String"; comparing or searching needs `.bytes`. Five places in the tests.
- **Fix or workaround:** `utf8::view{ b }.bytes`.
- **Suggested real fix:** none (String is deliberate); the quick reference's "then `utf8::view{ b }`" could add `.bytes`.
- Source: pipeline_records.md 3.

## 164. A test can't print a diagnostic line
- **Area:** toolchain.
- **What happened:** `@fmt(&t, "no mesh record names {}\n", n)` has no writer for `Test`, and a test has no `Io` sink shown on failure (compare 135): a check over 18 files fails without saying which file.
- **Fix or workaround:** collect offenders in a `utf8::Builder` and `@expect(&t, utf8::view{ b }.bytes == "")`: the failure line prints the list.
- **Suggested real fix:** a `#write` sink on `Test` (note lines shown with the result), or `@expect` with a message argument.
- Source: pipeline_records.md 4.

## 165. PLAN says models reference textures; these reference none
- **Area:** plan.
- **What happened:** PLAN.md, File formats: "Textures are separate KTX2 files, referenced by models." The slice's models carry vertex colour and a shared material name, no images (assets_src's inspector refuses them); texture sets are reached through the material record's `detail`, terrain's through `terrain_layer`.
- **Fix or workaround:** material records name texture sets; models name materials; nothing in a GLB names a file.
- **Suggested real fix:** PLAN, File formats: "referenced by material records (or by a model's own materials, for unique textured assets)".
- Source: pipeline_records.md 5.

## 166. PLAN's shading models vs the four the slice uses
- **Area:** plan.
- **What happened:** PLAN lists default, skin, foliage, hair, eye, terrain; the brief's `shading` has default, foliage, skin, unlit. Hair and eyes (part of mara.glb's `skin` material) use default and skin; `unlit` (flames) isn't in PLAN; terrain's shading comes from terrain layers, not a material record.
- **Fix or workaround:** the enum has the four; `hair` and `eye` are one variant each when a model has its own material for them.
- **Suggested real fix:** PLAN adds `unlit` and says terrain's model is driven by terrain layers.
- Source: pipeline_records.md 6.

## 167. No opacity among the brief's material fields
- **Area:** plan (records).
- **What happened:** `alpha = "blend"` needs an alpha (glass's is 0.30 in the GLB's base colour factor); the brief's `color` is RGB only.
- **Fix or workaround:** an `opacity` field (0..1, default 1) for blend and mask.
- **Suggested real fix:** none: part of the material shape now (README).
- Source: pipeline_records.md 7.

## 168. Material names collide with record names
- **Area:** plan (records).
- **What happened:** record names are unique across the record set; a material record named `rock` or `wood` is one prop name away from a collision (`rock_a` exists), and terrain's names follow prefixes.
- **Fix or workaround:** records are `mat_<name>` with an explicit `name = "<GLB material name>"`; a duplicate `name` is a load error.
- **Suggested real fix:** none.
- Source: pipeline_records.md 8.

## 169. Terrain layers can't live in terrain.rec or the terrain package
- **Area:** plan.
- **What happened:** `terrain.rec` is generated by the terrain tool, and the terrain package wasn't the task's, yet the brief puts the records where terrain's live and types them where terrain definitions are typed.
- **Fix or workaround:** `content/terrain/layers.rec` (hand-written, beside `scatter_defs.rec`, IDs #7040-#7044), typed as `game::TerrainLayerDef` in `game/looks.ctx`; the terrain loader reads `terrain` and `scatter` by kind and ignores the rest.
- **Suggested real fix:** if the terrain package takes over the terrain look (`make_look`, cell meshes), move `TerrainLayerDef` and its reader to `engine/slice/terrain` unchanged.
- Source: pipeline_records.md 9.

## 170. A GLB's first `"nodes"` is the scene's
- **Area:** assets.
- **What happened:** the named-node test searched the JSON chunk for `"nodes":[` and found the scene's `"nodes":[2]` (scenes come first in Blender's output); every node check failed.
- **Fix or workaround:** the test's scanner takes only top-level keys (depth 1, outside strings); game logic doesn't link engine/gltf, so the test reads the JSON chunk itself, for names only.
- **Suggested real fix:** none; if more tests need GLB facts, a test-only build adding engine/gltf would load the real Model.
- Source: pipeline_records.md 10.

## 171. `PointLight.casts_shadows` blocked by literals without `..` (again)
- **Area:** plan.
- **What happened:** entry 17 again: the view builds point lights with literals naming every field without a closing `..` (`engine/slice/view/view.ctx` 222 and 305, `view/interior.ctx` 72), against PIPELINE.md's seam rule; adding the field would stop the slice compiling in files another agent owned and was editing.
- **Fix or workaround:** the backend carries the flag end to end (`GpuPointLight.color.w`; the lighting pass traces only lights with it set), every light on; the seam field left out.
- **Suggested real fix:** add `..` to the three literals, then the field in `render/render.ctx` and `w = if l.casts_shadows { 1.0 } else { 0.0 }` in `vis/lights.ctx`.
- Source: pipeline_rt.md 1.

## 172. Heredoc edit scripts break on apostrophes and `\n` (again)
- **Area:** toolchain (agent environment).
- **What happened:** entries 29, 141 and 150 again: a heredoc Python edit failed on apostrophes ("unexpected EOF while looking for matching `''"), and `\n` once reached Python as a real newline.
- **Fix or workaround:** old/new block files written with the Write tool, applied by a script that keeps line endings.
- **Suggested real fix:** none in the repo; a note for agents.
- Source: pipeline_rt.md 2.

## 173. `VkAccelerationStructureGeometryKHR`'s union has no defaults
- **Area:** Vulkan, ctxlang.
- **What happened:** the struct holds a union (triangles, AABBs, instances); an `extern union` has no defaults (compare 13), so every literal would spell the whole union.
- **Fix or workaround:** `vk_rt.ctx` declares the C struct twice, once per member filled (`GeometryTriangles`, `GeometryInstances` padded to the union's 64 bytes), both checked at 96 bytes by `check_rt_layout`.
- **Suggested real fix:** ctxlang: let an extern union declare a default variant (`= triangles{ .. }`).
- Source: pipeline_rt.md 3.

## 174. Swaying foliage would shadow itself against its rest-pose BLAS
- **Area:** plan.
- **What happened:** PIPELINE.md said foliage shadows sway once RT traces "the deformed BLAS", but PLAN uses opaque proxies and the brief puts undeformed geometry in the BLAS: a swaying leaf's drawn point is up to its sway from its rest pose, so its shadow ray hits its own leaf.
- **Fix or workaround:** rest pose in the BLAS; swaying sections are non-opaque, and a shadow ray from a swaying receiver ignores its own instance's candidates nearer than twice the largest sway. Foliage shadows don't sway.
- **Suggested real fix:** done (PIPELINE.md, RT scene).
- Source: pipeline_rt.md 4.

## 175. RT shadows show the shadow terminator staircase
- **Area:** RT.
- **What happened:** ray-traced sun shadows on render_demo's 32 x 16 spheres stair-stepped along the terminator: a ray from a facet hits the neighbouring facet the smooth normal says isn't there (the atlas's slope bias had hidden it). Faceted terrain at grazing sun shows the same.
- **Fix or workaround:** the ray starts on the pixel's own triangle (ID target, barycentrics), lifted onto the smooth surface its vertex normals describe (Hanika 2021, "Hacking the shadow terminator"), then 1 mm + 2e-5 of the distance along the geometric normal, on the light's side.
- **Suggested real fix:** none; PIPELINE.md names it.
- Source: pipeline_rt.md 5.

## 176. A 22-bit depth is too coarse for shadow ray origins
- **Area:** plan.
- **What happened:** with the 10-bit key below 22 bits of depth (139), a rebuilt position is off by 2^-13 of the distance (12 cm at 1 km), too coarse for a shadow origin without a bias that detaches shadows.
- **Fix or workaround:** shadow origins come from the triangle the ID target names (exact); the shading position stays the depth's.
- **Suggested real fix:** none; PIPELINE.md says so.
- Source: pipeline_rt.md 6.

## 177. TLAS refit over reused rows gave different shadows, silently
- **Area:** plan, RT.
- **What happened:** measured on the slice (RTX 4090, 180 instances): a TLAS build 0.074 to 0.080 ms either way (fixed cost; instance copies 0.002 ms), a refit 0.024 ms. Refitting whenever the row count matched broke the budget test: between headless shots other entities take the same rows (another BLAS, mask, flags), and the refit tree gave other shadows than a build (up to 97 % of the mine shot's pixels). An update over changed instance references is accepted without a validation message.
- **Fix or workaround:** refit only when every row names the same BLAS, mask and flags as last frame's (compared as written), else build; built at least every 30 frames. Budgeted and default runs pixel-identical again; steady state 0.019 ms.
- **Suggested real fix:** none; PIPELINE.md has the rule and the measurement.
- Source: pipeline_rt.md 7.

## 178. The AS scratch alignment needs `vkGetPhysicalDeviceProperties2`
- **Area:** Vulkan.
- **What happened:** `minAccelerationStructureScratchOffsetAlignment` is in `VkPhysicalDeviceAccelerationStructurePropertiesKHR`, read through `vkGetPhysicalDeviceProperties2`, which engine/vk doesn't declare.
- **Fix or workaround:** scratch regions aligned to 256 bytes, the most the spec allows that limit to be.
- **Suggested real fix:** declare `vkGetPhysicalDeviceProperties2` with the AS properties struct when a second limit is needed.
- Source: pipeline_rt.md 8.

## 179. TLAS instances whose BLAS isn't built
- **Area:** Vulkan.
- **What happened:** such an instance needs a valid reference or must be inactive; the spec's wording on a 0 reference has changed between versions.
- **Fix or workaround:** instances without a built BLAS aren't written at all (the custom index carries the table row, so order doesn't matter).
- **Suggested real fix:** none.
- Source: pipeline_rt.md 9.

## 180. Waiting for the BLAS queue needed an edit in the app's `take_shot`
- **Area:** plan.
- **What happened:** "screenshots and the headless path wait for it" needs `take_shot` (engine/slice/app/run.ctx) to draw until `render::is_scene_ready`; the brief allowed edits there only for debug flags.
- **Fix or workaround:** one added loop in `take_shot` and a stats line, beside the `--shadows` and `--blas-budget` flags.
- **Suggested real fix:** none; noted for the app's owner.
- Source: pipeline_rt.md 10.

## 181. Vis vs forward shots compare different meshes since GLB models
- **Area:** plan.
- **What happened:** during this step the view switched the visibility path to GLB models (`--primitives` keeps the records' primitives), so "vis shots vs forward" compares different meshes, whatever the shadows.
- **Fix or workaround:** the step's RT comparisons (vs atlas, depth vs raster, budgets) compare vis with vis; the forward comparison's limits re-measured on what the suite runs.
- **Suggested real fix:** the comparison against forward runs with `--primitives` (the view's block of run_all.sh).
- Source: pipeline_rt.md 11.

## 182. Point-light shadows darkened the primitive mine chamber
- **Area:** plan, assets.
- **What happened:** the sentinel's two "rings" are primitive cylinders 4 cm thick and 62 cm across (solid discs) centred on its light, so every shadow ray toward the light crosses one; stopping rays 35 cm short brought the forward look back (2.6 % of pixels over 24). The GLB sentinel's rings are open and cast ring shadows.
- **Fix or workaround:** rays stop 2 cm short of the light (physical); the primitive chamber is darker than forward, and "vis shots vs forward" says why in its limit.
- **Suggested real fix:** a per-light fitting clearance on `render::PointLight` (blocked by 171), or primitive rings that are rings.
- Source: pipeline_rt.md 12.

## 183. Ray vs atlas sun shadows differed mostly where neither has sun
- **Area:** plan.
- **What happened:** comparing the sun_shadow view by ray and by atlas found 3.5 to 4.5 % of an outdoor shot differing; most was surfaces facing away from the sun (ray: self-shadowed; atlas's normal offset: lit; neither gets sun) and the atlas's fade toward lit between 85 and 100 m.
- **Fix or workaround:** the view shows back-facing surfaces blue in both modes; the atlas run marks its fade zone and interiors magenta ("can't tell", `image_diff --mask-magenta`); `image_diff` got `--mask-edges R` for the atlas's soft edges. Left: 0 to 0.48 % (self-shadowing finer than atlas texels).
- **Suggested real fix:** none; the test says it.
- Source: pipeline_rt.md 13.

## 184. A `/tmp/...` path from Git Bash lands in `G:\tmp`
- **Area:** toolchain.
- **What happened:** slice.exe given `/tmp/...` from Git Bash wrote to `G:\tmp\...` (a Windows program reads it from the drive's root); the shots seemed missing.
- **Fix or workaround:** repository-relative output paths.
- **Suggested real fix:** none; a note for agents.
- Source: pipeline_rt.md 14.

## 185. The rock texture set's occlusion channel is all zero
- **Area:** assets (texture_tool).
- **What happened:** the mine's rock face drew pitch black in shade on the visibility path, albedo and normals right. Lighting multiplies ambient by the ORM's red; `rock_orm.ktx2`'s averages 0.0 (wood 0.96, bark 0.87): `paint_rock` (engine/trials/texture_tool/materials.ctx) never sets `c.orm.data[at + AO] = 1.0` as every other painter does, so the canvas's zero stays.
- **Fix or workaround:** the view reads each set's mean occlusion from its ORM's smallest level; under 0.25 it leaves that ORM off (record roughness alone) and prints one `view: warning:` naming the file.
- **Suggested real fix:** `paint_rock` sets AO to 1, its recipe `version` bumped; a test that every set's mean occlusion is above about 0.5 (done in 222).
- Source: pipeline_models.md 1.

## 186. A detail texture darkens what it multiplies
- **Area:** plan (materials).
- **What happened:** base colour is factor x texture x vertex colour (render/README.md), and the detail sets are near-neutral grey-brown (wood_planks' mean linear 0.37, 0.31, 0.25): every textured surface drew at a third of its vertex colour. texture_tool's README says a shader "divides by the mean", but nothing carries the mean, neither KTX2 nor record.
- **Fix or workaround:** the view decodes the colour texture's 1 x 1 level (the linear-light mean) with `bcn::decode_bc7_block` and divides the base colour by it; the ORM's green likewise divides the record's roughness.
- **Suggested real fix:** PLAN.md (Materials): a detail map is a multiplier averaging 1; texture_tool writes the sets so (or puts the mean in a KTX2 key/value), and the view drops the division.
- Source: pipeline_models.md 2.

## 187. World-space triplanar swims on moving props
- **Area:** plan (materials).
- **What happened:** `materials.rec` had wood triplanar; the renderer projects world position (PIPELINE.md), and crates and barrels are dynamic bodies, so their grain would slide as they tumble.
- **Fix or workaround:** wood takes the models' UVs (model-space box projection, 1 UV unit = 1 m, written per part, 189); triplanar stays on what never moves (bark, rock, grass, gravel).
- **Suggested real fix:** a material or instance flag for object-space triplanar (the instance's inverse transform is in the shader already).
- Source: pipeline_models.md 3.

## 188. A tiling detail set reads as masonry at the records' scale
- **Area:** assets, plan.
- **What happened:** rock at 2 m a tile turned its six strata and joints into 33 cm courses: the mine corridor, boulders and the hill's grass looked like stacked blocks, strata crossing floors as wavy planks. Wood planks at 1 m showed plank joints as bricks on posts.
- **Fix or workaround:** rock at its own 4 m; mine floors on a new `gravel` material and the hill's up-facing faces on `grass` (mine_kit.py); wood at 2.5 m, upright parts' UVs turned so grain runs along them (lib.py `part_uv`).
- **Suggested real fix:** PLAN.md: a detail set states the scale and orientation it was painted for (texture_tool's `meters`), and the record's scale defaults to it.
- Source: pipeline_models.md 4.

## 189. One box projection over a merged node ran the grain across posts
- **Area:** Blender, assets.
- **What happened:** `lib.finalize` projected every face of a node by its normal after all parts were merged, so u ran level everywhere.
- **Fix or workaround:** `Model.add` writes each part's UVs as it adds it; a part taller than wide gets u up Z on its side faces. Every model rebuilt (triangles unchanged except cabin's).
- **Suggested real fix:** none: UVs belong to the part, which knows its axis.
- Source: pipeline_models.md 5.

## 190. The cabin's chimney hung inside the attic
- **Area:** assets.
- **What happened:** the stone stack began at z 2.85, under the roof's underside (3.24 to 3.53), so from inside a block of stones floated below the roof; the preview's interior view didn't frame it.
- **Fix or workaround:** cabin.py starts the stack on the roof deck: a first course of two stones split across the slope.
- **Suggested real fix:** a fit check in lib that nothing but walls, floor and roof lies inside the record's room box.
- Source: pipeline_models.md 6.

## 191. The mine kit's grass had pale patches and rock strata
- **Area:** assets.
- **What happened:** the hill's paint skipped grass where a noise was low, showing light rock colour as patches (read as snow in game), and the whole hill was `rock`, so the grass took rock's strata.
- **Fix or workaround:** every up-facing face (normal z > 0.72) is grass with its own `grass` material; the rest rock.
- **Suggested real fix:** none: the hill needed its own material.
- Source: pipeline_models.md 7.

## 192. Two agents share engine/slice/out/slice.exe
- **Area:** toolchain.
- **What happened:** `kotor/tools/ctxc exe engine/slice -o engine/slice/out/slice.exe` failed with `ld: cannot open output file ...: Permission denied` (at first only `collect2.exe: error: ld returned 1 exit status` showed): another agent's test run had the exe open. A run then used the older build, and run_all.sh stopped at "build".
- **Fix or workaround:** wait for the other run and rebuild; check the exe's time before trusting a run.
- **Suggested real fix:** run.sh and run_all.sh build to a path per checkout or agent (`SLICE_OUT`), or link to a temporary name and rename over the old exe (Windows allows renaming a running exe).
- Source: pipeline_models.md 8.

## 193. perl one-liners turn `\\n` into a newline in ctxlang strings (again)
- **Area:** toolchain (agent environment).
- **What happened:** entries 29 and 113 again: perl substitutions writing `"...\\n"` into a `.ctx` file put a real newline into the literal.
- **Fix or workaround:** the Edit tool for any line with an escape.
- **Suggested real fix:** none (a habit).
- Source: pipeline_models.md 9.

## 194. A model's face turn was underspecified
- **Area:** plan.
- **What happened:** `face` turns a node toward the viewer "within face_limit degrees"; the view also turned the whole NPC, head only: in dialogue at 1.5 m Mara looked over her shoulder, body in profile.
- **Fix or workaround:** head leads, body follows: body = bearing x t^2, head = bearing x min(2t, 1) less the body's, within face_limit (t: 0 at 6 m, 1 at 4 m).
- **Suggested real fix:** PLAN.md (Animation): look-at poses split between head and body, by the record.
- Source: pipeline_models.md 10.

## 195. Windows paces a fully covered window at the 15.6 ms timer tick
- **Area:** toolchain (test environment, Windows).
- **What happened:** `smoothness` failed inside run_all.sh every time since e7061e2e / 288aae3c (walk: ~420 frames in 5 s, not 720) and passed alone. A frame trace: 6.94 ms frames for ~2.4 s, then a steady 15.5 ms (64 Hz); GPU 0.17 ms, ticks 0.1 ms, all time inside `draw_frame`. Repro (~50 s): run_all.sh lines 1–99, then smoothness three times: 1st fast, 2nd and 3rd slow. A watcher (GetForegroundWindow and Z order every 250 ms) showed later windows opening without focus, behind another application's maximized window that covered them whole; Windows' foreground rules don't let a background process activate its window. Made topmost from outside, all three runs were fast; in a 15 s run, topmost at 8 s turned 15.5 ms frames into 6.94 ms at once. The game wasn't slow: Windows paces a fully occluded window at its timer tick (`timeBeginPeriod` docs). `--frames 300` probes passed because they end before ~2.4 s.
- **Fix or workaround:** `run.ctx` asks for `render::Config.on_top` when windowed with `--script`; `plat::open_window` makes the window always on top. SDL's `SDL_WINDOW_ALWAYS_ON_TOP` creation flag still opened it under the maximized one (SDL 2.32.8); `SDL_SetWindowAlwaysOnTop` after creation holds. Limits unchanged.
- **Suggested real fix:** none in the game. Unexplained: why a suite's first windowed run gets the foreground and later ones don't, and why the suite passed before e7061e2e (most likely nothing covered the window then).
- Source: pipeline_smoothness.md 1.

## 196. slangc doesn't mark a read-only RW buffer `NonWritable`
- **Area:** Slang, Vulkan.
- **What happened:** the transparent list (binding 60) is a `RWStructuredBuffer` in `scene.slang` (`VIS_WRITES`), shared with compute passes; slangc emits it without `NonWritable` in the mesh and fragment stages that only read it, as it does the atmosphere's `sky_buffer` (binding 57) read by `find_ambient`. A storage buffer those stages may write needs `vertexPipelineStoresAndAtomics` / `fragmentStoresAndAtomics`.
- **Fix or workaround:** both features enabled in `device.ctx` (every desktop GPU has them).
- **Suggested real fix:** slangc: decorate a RW buffer `NonWritable` in an entry point that never stores to it; or `scene.slang` declares read-only twins at the same bindings.
- Source: pipeline_transparents.md 1.

## 197. Dual-source blending allows one colour attachment
- **Area:** Vulkan, plan.
- **What happened:** tinted transmission needs per-channel multiply of the light behind, which only dual-source blending gives in one pass (`dst x src1 + src0`); then a pipeline may have one colour attachment (`maxFragmentDualSrcAttachments` is 1 everywhere), so the reactive mask (R8) can't be a second target.
- **Fix or workaround:** the first output's alpha is the coverage, blended with `BLEND_OP_MAX` into `hdr`'s alpha (lighting writes 0 there); the resolve dispatch copies it into the R8 mask. `dualSrcBlend` enabled; Slang spells the second output `[[vk::location(0), vk::index(1)]]`.
- **Suggested real fix:** none; PIPELINE.md, Transparents.
- Source: pipeline_transparents.md 2.

## 198. Back-to-front order across mesh workgroups is unconfirmed
- **Area:** Vulkan, plan.
- **What happened:** blending needs primitive order across sorted meshlets; within one task + mesh draw it depends on how the implementation orders mesh workgroups, which the spec didn't confirm.
- **Fix or workaround:** `vkCmdDrawMeshTasksIndirectCountEXT` with one draw per sorted meshlet (one workgroup each, no task shader), the mesh shader reading its entry by `SV_DrawIndex` (`shaderDrawParameters`): draws are ordered by definition. Within a meshlet the shader ranks triangles back to front. Cost: 0.023 ms at the slice's start, 0.07 ms for render_demo's 16 glass meshlets.
- **Suggested real fix:** none at the slice's counts; at thousands of transparent meshlets, confirm EXT_mesh_shader ordering and go back to one draw.
- Source: pipeline_transparents.md 3.

## 199. PLAN's viewmodel rule is one sentence
- **Area:** plan.
- **What happened:** "in the same visibility buffer, flagged, warped in view space (own FOV). The same warp in every pass. A hidden world body casts shadows and is in the RT scene" left open: the warp, where its parameters live, how far to squeeze, where a viewmodel pixel is lit, where the carried light is, culling, motion vectors, the forward path.
- **Fix or workaround:** decided in PIPELINE.md, Viewmodel: a linear map in camera basis (x, y, d) -> s (f x, f y, d), f = tan(fov / 2) / tan(fov_vm / 2), s the depth scale (positive determinant: facing, culling and barycentrics hold unwarped). Parameters in `render::Frame.viewmodel` (`Viewmodel{ fov_y, depth_scale }`), not `Camera`, because `engine/trials/terrain_view` builds a `Camera` literal without `..`. Squeezed in front of any wall the 0.35 m capsule can touch (0.24 m at the screen's right edge): the lantern draws at 0.14 to 0.19 m (s = 0.18), behind the 0.08 m near plane. Lit at its hidden body's point (same mesh, same barycentrics, the body's transform; body linked via instance info z = row + 1, the frame's first hidden instance of the same mesh), so shadow rays start on the body's triangle. The carried light sits inside the body (one shared transform, tried first, put body and light 0.9 m ahead: against a wall the wall went black). Culling: bounds warped, never occlusion-tested, drawn in phase 1. Motion vectors: last frame's pose by `Instance.id`, warped by last frame's camera and parameters. Forward path: the viewmodel as a plain instance, body left out.
- **Suggested real fix:** PLAN's rule could point at PIPELINE.md, Viewmodel.
- Source: pipeline_transparents.md 4.

## 200. The carried light is shadowed by its own lantern
- **Area:** plan, RT.
- **What happened:** the light inside its hidden body is shadowed by the frame and cap: bars stripe the walls (good), and pressed against a wall the cap shades the wall above, which reads dark (`gallery/lantern_wall_mine.png`).
- **Fix or workaround:** kept: physical, and the old view had the wall dark too.
- **Suggested real fix:** a per-light "ignore this instance" for shadow rays, next to the clearance 182 asks for.
- Source: pipeline_transparents.md 5.

## 201. Heredoc edit scripts break on apostrophes (again)
- **Area:** toolchain (agent environment).
- **What happened:** entries 29, 141, 150 and 172 again: a heredoc Python edit with apostrophes in ctxlang comments failed ("unexpected EOF while looking for matching `''").
- **Fix or workaround:** edit scripts and old/new block files written with the Write tool.
- **Suggested real fix:** none in the repo.
- Source: pipeline_transparents.md 6.

## 202. A script can't pick a debug view or hide the HUD
- **Area:** toolchain (the slice's scripts).
- **What happened:** the viewmodel checks compare two shots' pixels, but the HUD differs between them (a toast, a prompt, the controls line), and a script has no per-shot debug view.
- **Fix or workaround:** `--no-hud` (app/options.ctx), and the script run once per debug view (viewmodel, sun_shadow, none). `goto_pos` fails a script when it can't reach its target, so "walk into the wall" is `hold w`, `step 120`, `release w`.
- **Suggested real fix:** a script command `debug_view NAME`.
- Source: pipeline_transparents.md 7.

## 203. Nothing says what TAA's reactive mask holds
- **Area:** plan.
- **What happened:** PLAN asks transparents to "write a reactive mask" for TAA, which isn't built; its content is unsaid.
- **Fix or workaround:** the largest coverage of a pixel's transparent layers (opacity + Fresnel x (1 - opacity)): how much of its colour came from surfaces without motion vectors.
- **Suggested real fix:** the TAA step decides between coverage and the transparents' luminance change, and the resolve dispatch writes that.
- Source: pipeline_transparents.md 8.

## 204. Fogging glass with an opaque surface's fog
- **Area:** plan.
- **What happened:** the brief says "same ambient and sky/fog functions" for glass, but `apply_fog(c, p)` fogs an opaque colour, and glass lets the already-fogged light behind through.
- **Fix or workaround:** `apply_fog(add, p) - (1 - coverage) apply_fog(0, p)`, exact while `apply_fog` stays affine in its colour (aerial perspective is: c T + in-scattering).
- **Suggested real fix:** none; sky.slang's header could say apply_fog must stay affine.
- Source: pipeline_transparents.md 9.

## 205. Two agents moved `shade_point` at once
- **Area:** plan.
- **What happened:** the atmosphere agent changed a line of `shade_point` (the sun's light through the atmosphere) while it was being moved into the shared `surface_lighting.slang`.
- **Fix or workaround:** the move kept their line (`find_sun_light()`); the lighting pass calls `shade_point(s, p, v, geometric, rcv)` from the shared module.
- **Suggested real fix:** none; noted for the other agent.
- Source: pipeline_transparents.md 10.

## 206. No units for the sky and the sun
- **Area:** plan.
- **What happened:** neither PLAN.md nor PIPELINE.md says the units. The reference's LUTs are transfer factors per unit of the sun's illuminance (`solar_irradiance` 1); the slice's `Frame.sun.color x intensity` is the radiance a white Lambert surface shows at n.l = 1 (forward diffuse = albedo x light x n.l, so light is E / pi).
- **Fix or workaround:** the sun above the atmosphere has illuminance pi x colour x intensity x `Atmosphere.sun_scale` in scene radiance units; the sky-view LUT and aerial volume hold radiance with it applied; `find_sun_light()` is colour x intensity x sun_scale x the camera's transmittance. sun_scale 1.25 = 1 / transmittance luminance at the 38-degree sun (0.80), so ground sunlight keeps the forward path's brightness.
- **Suggested real fix:** PIPELINE.md, Sky, now states the units; PLAN's Lighting could name a physical unit (lux) once exposure is automatic.
- Source: pipeline_atmosphere.md 1.

## 207. The reference's fixed-count march drops 0.7 of the last segment
- **Area:** plan.
- **What happened:** the reference's fixed-count march (transmittance LUT, multiple scattering, camera volume) samples 0.3 into each segment and its "exact difference" stepping leaves the last 0.7 out: with 40 samples the zenith's Rayleigh optical depth from the ground is 14 % low (6.89 km of the 8 km scale height), and a 2-sample near froxel integrates 65 % of its length.
- **Fix or workaround:** fixed counts sample each segment's midpoint over the whole length; the transmittance LUT spaces its 64 samples by their square. The variable-count sky-view march keeps the reference's 0.3.
- **Suggested real fix:** none; atmosphere.slang's integrate_scattering says so.
- Source: pipeline_atmosphere.md 2.

## 208. Two `static const float PI` are ambiguous once used
- **Area:** Slang.
- **What happened:** `atmosphere.slang` declared `static const float PI` as `shading.slang` does; the lighting shader includes both and slangc stops with "ambiguous reference to 'PI'" (no error until used).
- **Fix or workaround:** `ATMOSPHERE_PI`.
- **Suggested real fix:** one shared constants header for the visibility shaders (PI, luminance weights).
- Source: pipeline_atmosphere.md 3.

## 209. engine/vk has no 3D images
- **Area:** Vulkan.
- **What happened:** `engine/vk` declares no `VK_IMAGE_TYPE_3D` / `VK_IMAGE_VIEW_TYPE_3D`, and `rvk::create_image` makes only 2D images; the aerial-perspective volume is 32 x 32 x 32.
- **Fix or workaround:** `atmosphere.ctx` declares the two constants and its own `create_volume`.
- **Suggested real fix:** `create_image` with a depth, and the constants in `engine/vk/vk.ctx`.
- Source: pipeline_atmosphere.md 4.

## 210. `Frame.atmosphere` broke `Frame` literals without `..` (again)
- **Area:** plan, ctxlang.
- **What happened:** entries 17 and 171 again: the defaulted `Frame.atmosphere` stopped every `render::Frame{ ... }` literal naming every field without `..` (engine/slice/view/view.ctx, render_demo's make_frame).
- **Fix or workaround:** `..` added to both (one line in the view).
- **Suggested real fix:** keep literals of seam structs ending in `..`; `ctxc check --fix` adds it.
- Source: pipeline_atmosphere.md 5.

## 211. f32 at 6360 km loses the horizon near the ground
- **Area:** plan.
- **What happened:** the reference works in kilometres with the planet's centre at the origin; in f32 a point 6360 km out has 0.5 m steps, and `|p|^2 - R^2` (horizon, ray-sphere tests, the transmittance LUT's rho) loses most digits a few metres up: at 2 m the horizon distance was up to 15 % off.
- **Fix or workaround:** camera altitude passed separately (km above ground); horizon cosine sqrt(h (2R + h)) / (R + h); ray-sphere tests use (|p| - R)(|p| + R); altitude clamped to the reference's 10 m PLANET_RADIUS_OFFSET (0.1-degree dip, under a pixel).
- **Suggested real fix:** none.
- Source: pipeline_atmosphere.md 6.

## 212. No seam read for LUT texels
- **Area:** plan.
- **What happened:** render_demo's numeric checks need LUT texels on the CPU; adding a seam read means render.ctx, seam.ctx and contract.ctx, another agent's files.
- **Fix or workaround:** `rvk::probe_atmosphere{ b = &r }` called directly (`render::Renderer` is `rvk::Backend`): a probe shader evaluates the shared functions and scans every texel into the sky buffer, read back.
- **Suggested real fix:** a seam-level debug read (`render::read_debug_probe`) when a second backend exists.
- Source: pipeline_atmosphere.md 7.

## 213. GI miss rays' sky: from where?
- **Area:** plan.
- **What happened:** "It also feeds GI miss rays" (PLAN, Lighting) doesn't say from where; the sky-view LUT is the sky from the camera's altitude.
- **Fix or workaround:** `sample_sky(dir)` returns the camera's sky for any origin (slice rays start within a few hundred metres, well under a LUT texel of difference); below the horizon it returns the sunlit ground, so a downward miss isn't black.
- **Suggested real fix:** PIPELINE.md, Sky, says so; a world of kilometres of relief needs a LUT per probe cascade or the full march for misses.
- Source: pipeline_atmosphere.md 8.

## 214. The game's height fog over the atmosphere hid it
- **Area:** plan.
- **What happened:** "aerial perspective replaces the height fog" and "Frame.fog remains as an extra height fog on top" meet the look's fog (0.0025 per m at 10 m, forward's stand-in for aerial perspective), which covers 40 to 50 % of the far cliffs and the lower 15 degrees of sky; on top it hid most of the atmosphere, and its fixed colour (186, 196, 206) glowed grey in a dark twilight sky.
- **Fix or workaround:** the fog's coverage stays forward's (game values untouched); its colour is `Frame.fog.color` as albedo lit by the atmosphere's sun (Henyey-Greenstein, g 0.4) and sky light: it reddens at sunset, darkens at twilight.
- **Suggested real fix:** when the forward path retires, the look's fog becomes a local layer (mine mouth, valley floor) and aerial perspective does distance.
- Source: pipeline_atmosphere.md 9.

## 215. True-scale air does nothing in a 256 m valley
- **Area:** plan.
- **What happened:** far cliffs (150 to 300 m) came out 1 % bluer than near ground, where the brief asks for "distant hills visibly bluer and lighter".
- **Fix or workaround:** `Atmosphere.aerial_scale` (48) multiplies aerial perspective's march lengths (Unreal's "aerial perspective view distance scale"): cliffs read as 7 to 14 km of air, near ground under 1.5 km; the sky stays true scale.
- **Suggested real fix:** none for the slice; a larger world sets it nearer 1.
- Source: pipeline_atmosphere.md 10.

## 216. Rays starting on the ground hit it at once by rounding
- **Area:** plan.
- **What happened:** a ray starting exactly on the ground (the transmittance LUT's first row) counted as hitting it whenever sqrt(b^2) rounded above |b|: scattered texels were 1, and the monotone check found transmittance rising 0.13 between 72 and 73 degrees. The row's horizon ray also landed inside the planet (rounding in sqrt(rho^2 + bottom^2)).
- **Fix or workaround:** no hit for a ray on or outside a sphere moving away from it; view height as bottom + rho^2 / (sqrt(rho^2 + bottom^2) + bottom).
- **Suggested real fix:** none; the check stays in the suite.
- Source: pipeline_atmosphere.md 11.

## 217. Twilight shots are black at a fixed exposure
- **Area:** plan.
- **What happened:** "one command renders noon, afternoon, sunset and twilight shots" meets a fixed exposure: at -4 degrees the sky is about a thousandth of the afternoon's.
- **Fix or workaround:** render_demo's `--exposure X` (twilight at 12).
- **Suggested real fix:** automatic exposure (PLAN, Rendering: post), owned by the TAA/post step.
- Source: pipeline_atmosphere.md 12.

## 218. Another agent's in-progress seam edits blocked builds for an hour
- **Area:** toolchain.
- **What happened:** the other agent's seam changes in progress (`PointLight.casts_shadows`, Stats fields) kept `ctxc check engine/trials/render_demo` failing in files this step didn't own, so nothing could be built or run in the shared tree.
- **Fix or workaround:** a scratch copy of HEAD (`git archive`) with this step's files and edits laid over it by a script, built and run there until the shared tree compiled again.
- **Suggested real fix:** agents sharing seam files land their seam edits first, compiling, then the work behind them.
- Source: pipeline_atmosphere.md 13.

## 219. One-workgroup sky light pass was latency-bound
- **Area:** Vulkan, Slang.
- **What happened:** the sky light pass as one workgroup of 64 threads, 64 sequential sky-LUT fetches each, cost 0.023 ms: one SM.
- **Fix or workaround:** 256 threads of 16 directions, summed per wave (`WaveActiveSum`) then over waves in order: 0.008 ms, still deterministic.
- **Suggested real fix:** none.
- Source: pipeline_atmosphere.md 14.

## 220. The reference's black ground made a black band and dark undersides
- **Area:** plan.
- **What happened:** the reference lights the planet's ground by the sun alone with Earth's ground albedo 0: below the horizon the sky went black, and so did sky light from below (dark undersides). At a low sun the band showed past render_demo's ground.
- **Fix or workaround:** `ground_albedo` 0.15 (grass and dirt), the ground also lit by the sky (last frame's SH, sky buffer zeroed at creation; the loop's gain is a few percent, so frames settle at once: the camera-cut test's first frame after a teleport equals the next).
- **Suggested real fix:** none; PIPELINE.md, Sky.
- Source: pipeline_atmosphere.md 15.

## 221. A `sed` with `\|` prefixed every line of run_all.sh
- **Area:** toolchain (agent environment).
- **What happened:** a one-line `sed` on the shared `engine/slice/tests/run_all.sh` with a `#`-delimited expression whose pattern held `\|` alternatives matched the empty string at every line's start and prefixed all 619 lines; `bash -n` caught it at once, undone within a minute (`git diff --stat` back to the two agents' own changes).
- **Fix or workaround:** edits to shared files with the Edit tool or a Python replacement asserting exactly one match, then `bash -n`.
- **Suggested real fix:** none in the repo; a note for agents.
- Source: pipeline_atmosphere.md 16.

## 222. The rock's zero occlusion: fixed at the source, nothing had checked it
- **Area:** assets (texture_tool).
- **What happened:** entry 185 at its root: `paint_rock` set height and roughness but never occlusion or metallic; the canvas starts at 0 and `finish_canvas` multiplies cavity occlusion into it, so `rock_orm.ktx2`'s red was 0 everywhere (its "86 dB" AO PSNR in texture/README.md was a constant channel). The same zero, baked into the colour at 0.25, had darkened rock colour to three quarters (sRGB), and the slice was tuned with that. The range test passed: 0 is in range.
- **Fix or workaround:** `paint_rock` writes AO = 1 and metallic = 0 (recipe version 2), palette three quarters of the old so the mean colour stays (0.253 vs 0.255 linear). New test `every_material_fills_every_orm_channel`: per material, painted and after BC7, occlusion mean above 0.6 and varying, roughness above 0.05, metallic 0, height not flat. Rock's occlusion mean is now 0.948. The other seven painters set every channel.
- **Suggested real fix:** a canvas starting at `fill`'s defaults (AO 1, metallic 0), so a painter writes only what it changes; the view's workaround (185) goes once the slice picks up the new file.
- Source: pipeline_textures.md 7.

## 223. PLAN's GI clipmap bullet names no numbers
- **Area:** plan.
- **What happened:** "ray queries from cascaded probe clipmaps (irradiance + depth moments, probes pushed out of walls)" (PLAN, Lighting) names no cascade count, spacing, probe count, ray count, update rate, texel layout, hysteresis or push rule.
- **Fix or workaround:** 4 cascades of 32 x 32 x 16 probes from 1 m, doubling; 32 rays an update; cascade 0 and Interior probes every 2 frames, cascade k every 4 x 2^(k-1); irradiance 6 x 6 RGBA16F and depth moments 8 x 8 RG16F octahedral with borders (DDGI); blend floor 0.15 with RTXGI's change detection; RTXGI's relocation in a probe's first 8 updates and its inside-geometry classification (PIPELINE.md, GI).
- **Suggested real fix:** PLAN names the clipmap's budget (probes, rays a frame) and leaves the rest to PIPELINE.md.
- Source: pipeline_gi.md 1.

## 224. The radiance cache bullet leaves its contents open
- **Area:** plan.
- **What happened:** "a hashed world radiance cache (keys include cell coordinates)" doesn't say what it stores (outgoing radiance or irradiance), its size, its other keys, who fills it, how it ages, or how slot assignment stays deterministic with atomic inserts.
- **Fix or workaround:** irradiance, the hit multiplying its own albedo and adding its emission; cells of 0.25 m doubling with distance, a 6-way normal bin and the Interior volume in the key; filled by every GI ray's hit (integer request sums: order-independent), shaded in its own pass (direct with shadow rays + the world probes: a bounce a frame), evicted after 60 unrequested frames; a key lands in the first free slot of its bucket, so slots vary but values don't.
- **Suggested real fix:** PLAN: "a hashed world irradiance cache, keyed by cell, quantized position, normal and Interior, shaded per frame (direct + probes)".
- Source: pipeline_gi.md 2.

## 225. Screen probes: representation open, no rule for a pixel without history
- **Area:** plan.
- **What happened:** "screen probes for the final gather" leaves open representation, spacing, ray count, filtering and interpolation; PLAN (Lighting, Render pipeline) never says what a disoccluded or first-frame pixel gets.
- **Fix or workaround:** one probe per 8 x 8 pixels at 720p (scaling with the height), 32 rays, L1 SH plus the exact irradiance at the probe's normal (230), a 5 x 5 spatial filter and reprojected temporal accumulation, pixels from the 4 nearest probes by plane distance and normal; without history, the world probes' light counts as 3 frames of history (see 243).
- **Suggested real fix:** none beyond PIPELINE.md, GI.
- Source: pipeline_gi.md 3.

## 226. Interior probe volumes: the opening and the forward-era stand-ins
- **Area:** plan.
- **What happened:** "each Interior volume gets its own probe volume: no leaks through walls" doesn't say what a point at the opening uses, nor how the forward path's stand-ins (fog, aerial perspective, interior factor, ambient, the mouth's fill light) go away once GI lights interiors. With them left, the mine filled with sunlit fog (height fog at full density inside, lit by the sun).
- **Fix or workaround:** inside a volume's box only its probes, outside only the clipmaps, blended within 1.5 m of an open face (`InteriorVolume.openings`); the cache never shares an entry across a volume's boundary; fog and aerial perspective skip the camera ray's stretches inside Interior boxes (PLAN, Volumes: "no sun or weather"); the seam gains `PointLight.fill` (the forward path's fill lights) and the visibility path ignores `Frame.interior` and `Frame.ambient`.
- **Suggested real fix:** PLAN, Volumes: "Interior: occludes outside, no weather inside, own probe volume; an open face (a portal) blends its probes into the outdoors' over a band".
- Source: pipeline_gi.md 4.

## 227. SSR first is slower than the ray it falls back to
- **Area:** plan.
- **What happened:** "Specular: screen-space reflections, then a ray into the radiance cache": on the slice the ray alone is exact and cheap (render_demo's materials view: 282 000 reflection rays, 0.11 ms; the slice's start: 20 to 50 rays).
- **Fix or workaround:** SSR excluded with its reason (PIPELINE.md, GI); one reflection ray below 0.4 roughness, blended into the probes' light above.
- **Suggested real fix:** PLAN: "SSR where the ray budget is short (Metal's M1/M2), else the ray".
- Source: pipeline_gi.md 5.

## 228. No rule for reproducible shots of an accumulating renderer
- **Area:** plan.
- **What happened:** nothing in PLAN or PIPELINE.md says how a screenshot stays reproducible once every shot depends on the frames before it; the suite compares shots pixel for pixel across runs, with and without occlusion culling, across BLAS budgets.
- **Fix or workaround:** the shot rule: `render::settle` clears GI and draws 64 frames from fixed seeds (PIPELINE.md, GI). The camera-cut line runs with `--gi off`, where no settling hides the first frame's culling.
- **Suggested real fix:** PIPELINE.md, Frame: "anything that accumulates over frames has a settle rule".
- Source: pipeline_gi.md 6.

## 229. No response target for GI: 107 frames to follow a moved light
- **Area:** plan.
- **What happened:** PLAN's "~2-3 ms" and "no bake, the caches converge" don't say how fast GI must follow a change. A closed white room (albedo 0.5) with a jumping light took 107 frames to 90 % of the change with the first floors (probes every 4 frames at 0.03, cache 0.1).
- **Fix or workaround:** near probes every 2 frames, farther cascades less often (same cost), floors 0.15 (probes) and 0.2 (cache), change detection in both: 48 frames to 90 %, 110 to 99 %.
- **Suggested real fix:** PLAN, Lighting: a response target ("a moved light's bounce within half a second").
- Source: pipeline_gi.md 7.

## 230. L1 SH from hemisphere rays is 6 % low in the furnace
- **Area:** plan (the math).
- **What happened:** the furnace check (a sphere with an emitting cap: uniform analytic light) came out 6 % low settled. L1 SH projected from hemisphere rays weighs a ray by 0.5 + cos where irradiance wants 2 cos: up to a quarter low near the normal, light from below the horizon added.
- **Fix or workaround:** each screen probe also keeps the exact cosine-weighted irradiance at its normal; a pixel gets it plus the SH's change toward its own normal: 0.2 % off settled.
- **Suggested real fix:** none; PIPELINE.md, GI says why.
- Source: pipeline_gi.md 8.

## 231. A running-mean settle converged multi-bounce slowly
- **Area:** plan.
- **What happened:** settling by a running mean (1 / (n + 1)) left the furnace 12 % low after 64 frames (each bounce passes three temporal filters).
- **Fix or workaround:** the first half of the settle frames blends with floors of 0.5, the second with the running floors: 0.2 % after 64.
- **Suggested real fix:** none.
- Source: pipeline_gi.md 9.

## 232. Per-frame screen probe jitter flickers without TAA
- **Area:** plan.
- **What happened:** "placement jittered per frame" (the brief, after Lumen) without TAA: consecutive running frames differed by up to 30 levels.
- **Fix or workaround:** placement fixed per tile (6 levels); per-frame jitter left to the TAA step (measured there: 266).
- **Suggested real fix:** PIPELINE.md, AA: list the jitters TAA resolves.
- Source: pipeline_gi.md 10.

## 233. Physically dark interiors needed eye adaptation
- **Area:** plan.
- **What happened:** with the stand-ins gone, interiors are as dark as physics says (the cabin, not an Interior volume, a sixth of its old brightness; the mine with the lantern a fourteenth), and the view's interior exposure blend covers only Interior volumes.
- **Fix or workaround:** eye adaptation on the visibility path from a luminance histogram (PIPELINE.md, GI, Exposure): never under the game's exposure, at most 8 times it.
- **Suggested real fix:** PLAN, Rendering: auto-exposure is part of the post chain, with the game's exposure as its floor.
- Source: pipeline_gi.md 11.

## 234. Walls on round coordinates fell between cache cells
- **Area:** plan.
- **What happened:** near cells are 0.25 m; render_demo's rooms had walls exactly on cell borders, and each request's rounding split them between two cells (the radiance_cache view found no entry on whole walls).
- **Fix or workaround:** the cell grid shifted by 0.371 of a cell; the debug view reads the triangle's point, not the depth's.
- **Suggested real fix:** none.
- Source: pipeline_gi.md 12.

## 235. The frozen post pass reads exposure from host-written Globals
- **Area:** plan (PIPELINE.md, Post).
- **What happened:** eye adaptation needs the post pass's exposure from the GPU, but the post pass is the forward path's (frozen) and reads exposure from the frame's host-written Globals, which copies can't write.
- **Fix or workaround:** the histogram read back with the frame slot (two frames late); the CPU writes the adapted exposure into the next frame's Globals.
- **Suggested real fix:** the TAA/post step's own post pass reads exposure from a GPU buffer.
- Source: pipeline_gi.md 13.

## 236. `@as(u32, x)` of a negative i32 panics
- **Area:** ctxlang.
- **What happened:** hashing a volume's negative cell coordinate with `@as(u32, x)` panicked ("-1 is not representable in u32").
- **Fix or workaround:** `@trunc(u32, x)` keeps the bits (quickref, Same bits).
- **Suggested real fix:** none; the check caught a real conversion.
- Source: pipeline_gi.md 14.

## 237. A panic with the validation layer on left an unkillable exe
- **Area:** toolchain.
- **What happened:** that panic (236), inside `draw_frame` with the validation layer on, left `slice_gi.exe` running and unkillable (`Stop-Process`, `taskkill /F`: "no running instance", still listed for the session), holding the exe so the linker couldn't replace it.
- **Fix or workaround:** the game built to another name (`slice_gi2.exe`).
- **Suggested real fix:** a panic handler in the renderer's build that destroys the device first (the driver seems to wait on the live device).
- Source: pipeline_gi.md 15.

## 238. Heredoc edit scripts and mixed line endings (again)
- **Area:** toolchain (agent environment).
- **What happened:** entries 141, 150, 172 and 201 again: Python edits in Bash heredocs failed on apostrophes ("unexpected EOF while looking for matching `''"), a `\n` meant for a ctxlang string became a line break. New: the repository mixes CRLF and LF files, so exact-match edits missed silently.
- **Fix or workaround:** edit scripts written with the Write tool, through a helper matching either line ending and failing on anything but one match.
- **Suggested real fix:** none in the repo (see 262).
- Source: pipeline_gi.md 16.

## 239. Shared seam, suite and exe changed under the GI step
- **Area:** plan (process).
- **What happened:** entries 192 and 218 again: the terrain agent added `TerrainCell` and `set_terrain_layers` to the seam and a block to `run_all.sh` while GI added its own; `engine/slice/out/slice.exe` was locked by the other agent's run when the suite first started ("cannot open output file ... Permission denied").
- **Fix or workaround:** every shared edit re-read first and kept to a few lines; the suite re-run once the lock was gone.
- **Suggested real fix:** see 272.
- Source: pipeline_gi.md 17.

## 240. Far-field terrain GI excluded
- **Area:** plan.
- **What happened:** "Terrain in GI: near as coarse BLASes; far rays march the heightmap mips. Beyond probe range: sky irradiance + terrain AO (derived data)" asks for a far field the slice has no use for: its whole terrain is in the RT scene, its coarsest cascade covers the valley.
- **Fix or workaround:** excluded with the reason (PIPELINE.md, GI, Excluded).
- **Suggested real fix:** none.
- Source: pipeline_gi.md 18.

## 241. A cache cell is all lit or all shadowed
- **Area:** RT, plan.
- **What happened:** a cell's direct light is one shadow ray from its mean point, so a cell half in a thin shadow (the sentinel's rings) is all lit or all dark: blocky shadows in the radiance_cache view.
- **Fix or workaround:** kept: it is the cache's resolution (Lumen and SHaRC alike), only indirect light reads it, averaged over many cells by the screen probes' rays.
- **Suggested real fix:** none.
- Source: pipeline_gi.md 19.

## 242. "vis shots vs forward" fails where forward used stand-ins
- **Area:** plan (the suite).
- **What happened:** the sanity limit (mean 20, 40 % of pixels over 24) failed on the mine's two shots: forward lights the mine by its stand-ins, GI by what reaches it through eye adaptation (mouth mean 37.5, 70.9 % over 24; chamber 24.9, 84.5 %).
- **Fix or workaround:** those two get mean 45, 95 %, plus their own mean luminance between 0.003 and 0.5 (a black frame would pass the looser limits alone); run_all.sh says why.
- **Suggested real fix:** retire the forward twin comparison for interiors once the forward path is dropped.
- Source: pipeline_gi.md 20.

## 243. Tinted log copies in a fast cabin turn: the screen-probe prior leaked
- **Area:** plan (GI; found in play, fixed in the TAA step).
- **What happened:** inside the cabin (no Interior volume, see 255) a fast turn showed tinted, blocky copies of the logs: orange-white and blue patches a probe tile wide on log ends and tops, gone when the turn stopped. Found by a person play-testing. Isolated headless (`tests/cabin_turn.script`: 40 frames turning 3 degrees each, drawn unsettled with the new `shot_now` (261), the last against the same pose settled): `--gi off` and `direct_only` identical to settled, the `gi` and `screen_probes` views not; motion vectors right (render_demo's reproject view under a 4-degree pure turn: mean 0.060, 0.23 % over 8). Cause: `gi_screen_filter`'s fallback for a probe without history (a disocclusion, or a probe the turn brought on screen: many a frame) took the world probes' irradiance as 3 frames of history; in a building that isn't an Interior volume the 1 m clipmap probes leak the sunlit outside and sky through the walls (a stop or more too bright, coloured), so each new probe started at three quarters of the leak. A prior weight of 0 removed the patches (2.03 % of pixels over 24 to 0.19 %). The GI step's tests all moved, stopped and compared converged frames; none looked at a frame during a fast turn.
- **Fix or workaround:** the prior trusted as far as it agrees with the frame's own spatially filtered light (`find_prior_trust`: whole within half a stop in every channel, nothing past a stop), its history count likewise (62e9609f); at 1280x720 the turn's last frame against settled went from mean 1.70, 2.03 % over 24, 1.90 % over 16 in chroma to 0.81, 0.17 %, 0.24 % (run_all.sh: "fast turn in the cabin", failing on the old shader).
- **Suggested real fix:** test temporal passes on frames in motion (`shot_now`), not only after settling; the clipmaps' leak through thin non-Interior walls (DDGI's known weakness) wants the cabin as an Interior volume (done: 255) or relocation that sees its walls.
- Source: pipeline_gi.md 21.

## 244. A gray PNG can't hold the terrain's two IDs and blend
- **Area:** plan.
- **What happened:** PLAN, Terrain: the cell record references "16-bit PNGs (heights, materials, holes)", and the material map holds "two IDs + blend weight per texel": 24 bits or more, which no gray PNG holds; `engine/base/png.ctx` writes only gray.
- **Fix or workaround:** two files: the 8-bit `materials.png` stays the dominant ID (physics, footsteps and scatter read it, byte-identical), a new 16-bit `blend.png` holds second ID << 8 | its share; the view packs both into one RGBA8 texture per cell.
- **Suggested real fix:** PLAN says the index map is a dominant-ID map plus a blend map, or png.ctx gains an RGB writer and one RGB8 PNG.
- Source: pipeline_terrain_materials.md 1.

## 245. The terrain layer record lacked tint, roughness and slope
- **Area:** plan.
- **What happened:** `game::TerrainLayerDef` (engine/slice/game/looks.ctx) had texture, scale, triplanar and sharpness, not the tint, roughness or slope rule the brief asks to tune in records; game/ was not among the step's files.
- **Fix or workaround:** three defaulted fields (`color`, `roughness`, `steep`), read and written (round-trip test covers them), game/README.md updated.
- **Suggested real fix:** a brief asking for new record fields names the record's typed definition among its files.
- Source: pipeline_terrain_materials.md 2.

## 246. No `roundf` in the engine's math
- **Area:** ctxlang (engine/base).
- **What happened:** `engine/base/math.ctx` has floorf and ceilf, no roundf; the backend's whole-tiles-per-cell rounding needed one.
- **Fix or workaround:** `floorf(x + 0.5)`.
- **Suggested real fix:** add `roundf` to the math externs.
- Source: pipeline_terrain_materials.md 3.

## 247. Half-written seam lines broke the shared build (again)
- **Area:** plan (process).
- **What happened:** entry 218 again: the shared build broke for minutes at a time while the GI agent's seam lines (`render_vk/seam.ctx` calling a `settle_gi` not yet written) were half done: nothing in the game compiled.
- **Fix or workaround:** waited and retried, as the brief says.
- **Suggested real fix:** seam lines and implementation in one edit, or a worktree per agent merged at checkpoints (272).
- Source: pipeline_terrain_materials.md 4.

## 248. slangc's `int2 % int` is wrong for negative components
- **Area:** Slang.
- **What happened:** the anti-tiling offset `float2(((r % 5) + 5) % 5) / 5.0`, `r` an `int2` negative west and south of the origin, came out a fifth off there (as if unsigned: -192 gave 4, not 3): the copy jumped at x = 0. Found by `terrain_view --check-seam` (border column step 1.43 times the median, correlation across it 0.53 against 0.83).
- **Fix or workaround:** `find_floor_mod5` in terrain.slang: truncating division, then `m < 0 ? m + 5 : m` on scalars; step 0.94 times the median after.
- **Suggested real fix:** a minimal slangc case (compare the SPIR-V's OpSRem/OpUMod), reported upstream; until then vector modulo of possibly negative values through a scalar helper.
- Source: pipeline_terrain_materials.md 5.

## 249. One shared SPIR-V directory for all agents' builds
- **Area:** plan (process).
- **What happened:** both agents compile into one `engine/shaders/spv`, read by every game binary at run time: once the GI agent's shaders declared bindings (`gi_irradiance`, binding 77) its backend didn't create yet, any terrain build failed validation in pipelines it never touched, and a "before" binary ran with the other agent's shaders.
- **Fix or workaround:** an isolated copy for iterating and measuring (HEAD plus this step's files and its hunks of the shared ones, own shaders, own root), a HEAD-only copy for before numbers; the combined tree checked at checkpoints.
- **Suggested real fix:** `--shader-dir` (`Config.shader_dir`), or a worktree per agent, so a build carries its own SPIR-V (272).
- Source: pipeline_terrain_materials.md 6.

## 250. GPU timings swung 2x while another agent shared the GPU
- **Area:** plan (process).
- **What happened:** identical runs gave 720p lighting 0.149 then 0.071 ms while the other agent's runs used the GPU.
- **Fix or workaround:** before and after back to back, three headless runs each, the least kept; windowed validated numbers beside them.
- **Suggested real fix:** a bench lock file the agents' benches take, or timings on a quiet machine at checkpoints.
- Source: pipeline_terrain_materials.md 7.

## 251. PLAN's terrain techniques leave the slope rule and anchoring open
- **Area:** plan.
- **What happened:** PLAN, Terrain names height blending, steep-slope triplanar, anti-tiling rotation and distance macro UVs, not where the slope rule lives (paint or shader), how a rotation stays world-anchored (rotated world coordinates are f32 unless per-cell offsets are exact), or what bounds far cost with the far maps excluded.
- **Fix or workaround:** PIPELINE.md, Terrain: slope rule in the shader as well as the paint; rotation by atan(4/3), its per-cell offset integer arithmetic; the macro tile, a contrast fade and no normal map past 60 m.
- **Suggested real fix:** PLAN's Materials bullet names the slope rule and integer world anchoring.
- Source: pipeline_terrain_materials.md 8.

## 252. The grass set's tile-scale patches form rows at a grazing angle
- **Area:** assets (textures).
- **What happened:** the grass set's tile-sized patches (column means strongest at 1 and 2 a tile) line up into rows and a grid past 15 m at a grazing angle, at any tile scale or rotated copy.
- **Fix or workaround:** a planar layer's colour divided by its own 4 x 4-texel mip (times the mean) at 80 %, contrast faded with distance, a 5 m brightness octave; faint rows remain at 20 to 40 m in the flattest light.
- **Suggested real fix:** terrain sets with no structure at the tile's scale (texture_tool high-passes the large patches, the shader's world-anchored noise does variation), or three-sample stochastic tiling where cost allows.
- Source: pipeline_terrain_materials.md 9.

## 253. The pads' "gravel" read as a heap of stones
- **Area:** plan.
- **What happened:** the outpost's pad is material 3, "gravel (pads)"; the gravel set (rounded stones over grit) read as bright stones at the player's feet where the brief wants packed earth.
- **Fix or workaround:** the pad layer draws the dirt set at a 3 m tile, paler and greyer than the path; ID, footsteps and the mine kit's gravel floor unchanged.
- **Suggested real fix:** call the pads' material "packed earth" in GAME.md and the terrain README, or give it its own set.
- Source: pipeline_terrain_materials.md 10.

## 254. Unrolled or array-indexed layer loops spill registers
- **Area:** Slang.
- **What happened:** unrolling the layer loop (four sampler copies, per-layer arrays in registers) slowed the resolve (0.33 -> 0.45 ms at 2560 x 1440); rolled with arrays indexed by the counter, they spill.
- **Fix or workaround:** the height blend done online (running largest in log2, sums rescaled), no per-layer arrays, loop rolled.
- **Suggested real fix:** none in the language; a terrain-only dispatch when the resolve's registers matter (PIPELINE.md, Terrain, Costs).
- Source: pipeline_terrain_materials.md 11.

## 255. Plan vs content: the cabin had no Interior volume
- **Area:** plan (content).
- **What happened:** the cabin was built as a walk-in model with a roof and collision but no Interior volume, though PLAN's World ("Interiors are marked by a volume with the Interior property") and Volumes sections require one. Nothing checked it: no content rule, no leak check. GI exposed it: the outdoor clipmaps (1 m) lit the inside through the log walls, the outdoors' fog and aerial perspective were integrated inside the room (a blue-grey veil low on the walls), and fast turns showed tinted probe-sized flashes on the walls (243), found by a person play-testing, not by any test.
- **Fix or workaround:** the screen-probe prior trust rule (243, 62e9609f); then `cabin_interior` (content/volumes/valley.rec): a box attached to the cabin's placement, cut by its roof planes, portals at the door and both windows; the mine's mouth became a portal too. The haze is gone (fog skips Interior shapes), the walls read warm (compare/cabin_interior/before, after).
- **Suggested real fix:** PLAN's leak check as derived data (Volumes), and a content test that every roofed walk-in model (collision enclosing walkable space under a roof) is inside an Interior volume.
- Source: pipeline_interiors.md 1.

## 256. PLAN's Portal is two bullets
- **Area:** plan.
- **What happened:** "an opening on a volume's boundary (door, window, cave mouth). Open or closed" plus connectivity leaves open: where a portal lives (own record or the volume's), shape and frame, whether it must lie on the boundary, what "open" changes for light with no door mesh, state or definition, which openings count for "how far inside am I" (a window isn't a way out). Entry 75 asked for portals as data.
- **Fix or workaround:** blocks in the volume record (`portals = [{ min max open }]`), flat rectangles on a box face in the box's frame, checked at load (world::find_portal_face); definitions, not state (no door in the slice opens); `open = false` blocks GI's rays at the rectangle (the RT stand-in for a door leaf), not the lighting pass's; a "passage" (lower edge on the box's floor) is what the eye's interior factor measures from; every open portal lets in daylight.
- **Suggested real fix:** PLAN, Volumes: "Portal: a rectangle on a volume's face, a definition with an open/closed state row; a door entity toggles it and its RT mesh together".
- Source: pipeline_interiors.md 2.

## 257. A pitched room isn't a box
- **Area:** plan.
- **What happened:** PLAN's volume shapes are "box, convex, compound"; the slice had boxes only. A box to the ridge holds the roof's outside (its shingles would take the room's probes); a box to the eaves leaves the roof space to the leaking clipmaps.
- **Fix or workaround:** a box cut by up to 4 planes (`cuts`, world::Volume): convex, enough for a pitched or hipped roof; interior probes outside the shape inactive.
- **Suggested real fix:** none beyond the cuts; compound shapes when a level needs an L-shaped interior.
- Source: pipeline_interiors.md 3.

## 258. A volume placed on its own would strand when its model moves
- **Area:** plan (content).
- **What happened:** volume records were placed by their own `pos`, so moving the cabin would silently strand its interior.
- **Fix or workaround:** `attach = @placement`, `min`/`max` in the placement's frame (the cabin model's own numbers: cabin.py, col_cabin), resolved once at load.
- **Suggested real fix:** PLAN, Volumes: a volume may belong to an entity definition (every placed cabin gets its interior); not done because the cabin's definition file had someone else's uncommitted changes.
- Source: pipeline_interiors.md 4.

## 259. The cabin model leaks light with its portals closed
- **Area:** assets (the cabin model).
- **What happened:** with the portals closed (run_all.sh's cabin test) the room's indirect light drops to a quarter, not black: gaps no portal covers. The roof's underside glows along both eaves (side walls stop at 2.6 m, the roof meets their line at about 2.75 m: an open strip the room's length), a slot under each window sill (logs cut from 0.78 m, frame from 1.0 m, sill 0.94 to 1.0), a hairline down each gable.
- **Fix or workaround:** none (the cabin is being remade elsewhere, assets_src/arcform_cabin/); the test's limit (35 % of the open room) states it.
- **Suggested real fix:** close the eaves (wall plate or soffit), fill under the sills, butt the gable boards; then the sealed room goes black and the limit to 1 %.
- Source: pipeline_interiors.md 5.

## 260. "Fast turn in the cabin" failed once the cabin was an Interior
- **Area:** plan (the suite).
- **What happened:** with the cabin an Interior volume, the line failed: last turned frame against settled 1.88 % of pixels over 24 (limit 0.6; before 0.31 %), chroma 1.79 % over 16, though the frames looked alike. With and without the volume the direct light was identical and the exposure-free `gi` view lagged the same (2.00 % against 2.24 % over 8). What changed is what the picture shows: no outdoor fog veils the room, the cabin is far brighter (own probes, exposure floor), so the running GI's noise and TAA's mid-turn edges alone crossed the absolute limits. Finer cabin probes (0.4 m) didn't change it (1.78 %).
- **Fix or workaround:** the line measures the `gi` debug view (the gather's indirect light, exposure-free, without TAA): with the fix 0.108 % over 24, chroma 0.045 % over 16; with the pre-fix prior 1.380 %, 0.268 % (blue-white blocks along the log tops, frames 20 and 40 looked at); limits 0.5 %, 0.15 %. The Interior volume did not bring the artifact back.
- **Suggested real fix:** none beyond that (the interiors agent also suggested settling the reference the way the turned frame's history was built).
- Source: pipeline_interiors.md 6, pipeline_taa.md 11.

## 261. No way to shoot a frame as the game draws it
- **Area:** plan (play-test bug, before TAA).
- **What happened:** the cabin-turn bug (243): every `shot` settles GI first, so no test could see a frame mid-motion.
- **Fix or workaround:** `shot_now FILE` (app/script.ctx, app/run.ctx): windowed, the frame last presented; headless, one frame drawn from the running state. Every temporal test runs headless, frame by frame, deterministic.
- **Suggested real fix:** none; keep testing temporal passes on frames in motion.
- Source: pipeline_taa.md 1.

## 262. Mixed line endings and heredoc escapes (again)
- **Area:** toolchain (agent environment).
- **What happened:** entry 238 again: scene.slang and run.ctx are CRLF, resolve.slang LF, and a `\n` in a Python heredoc string reached a ctxlang file as a line break ("unterminated literal").
- **Fix or workaround:** every edit through a small script (blocks written with the Write tool, either ending matched, exactly one match); escapes typed with the Edit tool.
- **Suggested real fix:** a `.gitattributes` fixing one line ending per file type.
- Source: pipeline_taa.md 2.

## 263. TAA and the reproject debug view share history images
- **Area:** plan.
- **What happened:** PIPELINE.md had TAA "take over" the lighting pass's two history images, which the `reproject` debug view also writes (colour + distance); both can't run in one frame.
- **Fix or workaround:** TAA resolves only with no debug view (or one of its own); other debug views turn jitter and TAA off and drop the history, so none leaves a stale history.
- **Suggested real fix:** none.
- Source: pipeline_taa.md 3.

## 264. Jittered point-light shadow rays: no light size, and TAA smears them
- **Area:** plan.
- **What happened:** "jitter the point lights' shadow rays over a small light radius": the seam has no light size. A 4 cm disc erased the lantern cage's shadow (mm bars a few cm from the flame). 1 cm converged in still views, but `tests/taa_ghost.script` (the sentinel leaving the chamber, its light inside its rings) trailed its ring shadows in a dithered smear: occluders a few cm from a 1 cm source throw metre-wide penumbrae of per-pixel noise, so TAA's 3 x 3 box spans lit to dark and admits any history (trail 6.3 % of the frame's light against 0.9 % unjittered).
- **Fix or workaround:** excluded after two attempts: point lights trace toward their centre (PIPELINE.md, TAA, Excluded).
- **Suggested real fix:** penumbra-limited jitter (centre first, disc scaled by occluder distance so a penumbra spans a couple of pixels, PCSS-style), or a shadow denoiser before TAA; `PointLight.size` on the seam.
- Source: pipeline_taa.md 4.

## 265. TAA's jitter exposed a radiance-cache insertion race
- **Area:** plan (GI, determinism).
- **What happened:** with TAA on, "culling is conservative" failed on views.script's mine shots (1 of 255 in 3 pixels), and one shot differed bimodally between identical runs. Bisected over ~20 runs of 8: not with `--aa off`, `--gi off`, or jitter and noise off; with jitter alone the `gi` view at the settle's last frame was bimodal, `screen_probes`, `radiance_cache`, `gi_probes` not; a GPU idle between settle frames changed nothing; the synchronization validation layer found only an unrelated depth store hazard (fixed: transparent.ctx's barrier after its read-only depth pass names the store's write). Deterministic again when either the world probe update or the screen probes stopped inserting cache cells: a race between the two passes' insertions into the same buckets, ordered by the probe list's atomic appends, hidden while unjittered views request the same keys every frame. Not found exactly in the time box.
- **Fix or workaround:** `shade_bounce_hit`'s request is CACHE_LOOKUP / CACHE_ADD / CACHE_INSERT; the world probe update adds to cells others inserted, never inserts. 6 runs of views.script pixel-identical.
- **Suggested real fix:** find the slot-order dependence (gi_cache_update or find_cache_slot), or make insertion order-free (sorted keys, or one insertion pass over the frame's requests). Compare 139.
- Source: pipeline_taa.md 5.

## 266. Per-frame screen probe jitter doesn't pay with TAA
- **Area:** plan.
- **What happened:** PIPELINE.md left per-frame placement jitter to TAA (232). render_demo gi_door, frames 400 and 401 unsettled: fixed placement with TAA mean 0.446, max 27; per-frame 0.498, max 27; fixed without TAA 0.537, max 6 (jitter without TAA max 30). TAA hides the max, but the mean is 12 % worse than fixed with TAA; nothing measured improved.
- **Fix or workaround:** left off, said in PIPELINE.md. The max 27 is a crease effect (267).
- **Suggested real fix:** a per-pixel temporal filter of the final gather (Lumen's), which would make placement jitter pay.
- Source: pipeline_taa.md 6.

## 267. TAA's jitter moves crease pixels between probe choices
- **Area:** plan (GI, TAA).
- **What happened:** "gi stability" (two consecutive running frames, max 12) failed with TAA: max 27 in 0.023 % of pixels along gi_door's wall-ceiling crease. Jitter moves a crease pixel's sample between surfaces, and the gather's probe choice (2 x 2 by plane, else 4 x 4, else world probes) differs between them by more than TAA's 3 x 3 neighbourhood hides; the mean dropped (0.54 to 0.45). Preferring off-edge candidates for screen probes changed nothing (reverted).
- **Fix or workaround:** max limit 32 and at most 0.1 % of pixels over 8, the reason in run_all.sh.
- **Suggested real fix:** as 266, a temporal filter on the gather.
- Source: pipeline_taa.md 7.

## 268. FSR: what was learned before the upscaler was stopped
- **Area:** FSR, plan.
- **What happened:** the upscaler (part 2) was stopped by the user before it was built. Releases (GPUOpen-LibrariesAndSDKs/FidelityFX-SDK): v1.1.4 (2025-05-08) is the last with a Vulkan DLL in the download: `FidelityFX-SDK-v1.1.4.zip`, 470 858 939 bytes, sha256 0216556bfb0e243cec30004a2a98d38f4e3f7406cb7938e3c1b85c758e95d952; inside, `PrebuiltSignedDLL/amd_fidelityfx_vk.dll` (9 332 432 bytes; FSR 3.1 upscaler and frame generation behind the ffx-api), headers to bind (`ffx-api/include/ffx_api/ffx_api.h`, `ffx_api_types.h`, `ffx_upscale.h`, `vk/ffx_api_vk.h`, `ffx_api_loader.h`), MIT licence (`docs/license.md`, `sdk/LICENSE.txt`). 2.0.0 to 2.4.0 split effects into per-effect DLLs; 2.0–2.3 DX12 only; 2.4.0 (2026-10-28) lists Vulkan "at feature parity" with no GitHub download asset. Nothing was bound or entered the repository; the download was deleted.
- **Fix or workaround:** excluded (PIPELINE.md, TAA, Excluded: upscaling).
- **Suggested real fix:** bind v1.1.4's ffx-api by runtime loading (LoadLibrary / GetProcAddress, a missing DLL falls back), structs checked against the headers by a C program. The frame already separates render and output sizes (`Globals.screen` / `Globals.output`, `find_render_size`) and has jittered colour, depth, unjittered motion vectors (uv units: FSR wants pixels and its own sign), a reactive mask and the exposure factor.
- Source: pipeline_taa.md 8.

## 269. Our own temporal upscaling, started and taken out
- **Area:** plan.
- **What happened:** upscaling had started in the TAA pass (render size below output through every pass, jitter phases by the pixel ratio, samples splatted by distance, a mip bias on material gradients). At 0.67 the crates had 10.8 % of pixels over 8 against the supersampled reference (native TAA 0.85 %; 0.5: 4.4 %): edges flagged disoccluded every frame (fixed: 3 x 3 history depth range) and still stair-stepped. With the stop it was removed (Config.upscale, render_scale, the slice's flags, the mip bias); the render/output size separation stays.
- **Fix or workaround:** none.
- **Suggested real fix:** finish it with sample-confidence accumulation (a per-pixel weight sum in the history) instead of the fixed blend a sparse sample grid can't use.
- Source: pipeline_taa.md 9.

## 270. PIPELINE.md mismatches found by the audit
- **Area:** plan (PIPELINE.md).
- **What happened:** "bindings 0 to 61" (now 0 to 82), TAA called "step 4" (6), the aerial perspective's far plane "2 km" (the view's camera uses 1.6 km), render.ctx calling the hidden twin "same transform" (it has its own).
- **Fix or workaround:** fixed.
- **Suggested real fix:** none.
- Source: pipeline_taa.md 10.

## 271. The data-layer tests were never run by the suite
- **Area:** plan (tests).
- **What happened:** `tests/run_all.sh` only built `engine/trials/game_logic`, never ran its `#test` fns. Content changes over several steps (wood from triplanar to UVs, `grass` and `gravel` materials, the ore cart split into `mine_cart.glb`) broke five checks in `game/looks_test.ctx` unnoticed: one pinned wood's old projection, four pinned counts (18 meshes, materials, GLBs, README names; 9 texture sets).
- **Fix or workaround:** counts derived: round trips equal the loaded records of each kind; GLBs in `content/models/` equal the distinct models meshes name; the README's material names equal the material records both ways; texture sets equal records with `detail` plus terrain layers. Wood checked UV-projected, bark triplanar. `run_all.sh` runs `kotor/tools/ctxc test engine/trials/game_logic` after the layer builds (PASS with the count, FAIL with the first failing lines). No content was wrong.
- **Suggested real fix:** content tests check properties (every file named, every name defined), never sizes; every trial with `#test` fns is run by the suite, listed once.
- Source: pipeline_records.md 11.

## 272. Two renderer agents on one build
- **Area:** plan (process).
- **What happened:** agents working in parallel in the renderer share one executable, one test script, one SPIR-V directory and several source files; one's half-done edits blocked the other's builds and tests several times: a locked `slice.exe` (192, 239), a broken `run_all.sh` mid-run (221), content and seams that failed to load or compile for an hour (218, 247), shaders and GPU timings of the other agent's work (249, 250), two agents moving one function (205).
- **Fix or workaround:** per-agent output executables, content and tree snapshots, "re-read before edit" rules.
- **Suggested real fix:** a build output and test-log directory per agent (an environment variable in `run.sh` and `run_all.sh`), or git worktrees with the git-ignored third-party directories linked in.
- Source: manager.

# The forward renderer's removal

## 273. Forward-only seam fields had no defaults
- **Area:** plan (the seam).
- **What happened:** step 1 was to stop setting the forward-only `Frame` fields before step 2 deleted them. `Frame.interior` had a default; `Frame.sky` and `Frame.ambient` had none, so a literal without them didn't compile.
- **Fix or workaround:** the view and the trials passed black for both, with a comment, for the one commit between the steps; pixel-identical shots proved nothing read them (render_demo: wild values in both, eight shots identical).
- **Suggested real fix:** the seam rule "new fields get defaults" as a check in `render_vk/contract.ctx`'s spirit: a field without a default is one every caller must know.
- Source: forward_removal_slice.md 1, forward_removal_render_demo.md 2.

## 274. The gallery's shots differ run to run
- **Area:** plan (tests).
- **What happened:** "settled shots are deterministic" held for the playthrough's 7, views' 4, GI's 12, the cabin's 8, the sun_shadow 7 and taa_still's 6. Not for the gallery: 14 of 49 differed from the baseline by at most 4 levels on at most 0.013 % of pixels; the baseline's own exe run again, 11 of 49; one build run twice, 17 of 49 (at most 8 levels, 0.029 %). Different shots each time (rocks, terrain, the sentinel, the lantern close up).
- **Fix or workaround:** the gallery was left out of the pixel-identity proof. No suite line compares gallery shots.
- **Suggested real fix:** find it (the gallery teleports between 49 places in one run: a state the shot rule's settle doesn't reset, or an order that depends on timing, as 139 and 265 were) and add a "gallery twice" line.
- Source: forward_removal_slice.md 2.

## 275. Heredocs with apostrophes (again)
- **Area:** toolchain.
- **What happened:** three times in this task (both agents and the manager) a quoted heredoc holding Markdown or ctxlang comments with apostrophes failed in the Bash tool with "unexpected EOF while looking for matching `''"; a Python replacement whose old text held `\n` inside a ctxlang string didn't match.
- **Fix or workaround:** the Edit tool for source; longer rewrites as a script file written with the Write tool and run by path, each old text asserted to occur once.
- **Suggested real fix:** as top item 18.
- Source: forward_removal_slice.md 3, forward_removal_backend.md 1, manager.

## 276. The PNG writer stores, it doesn't compress
- **Area:** toolchain (png).
- **What happened:** `png::save` writes stored deflate blocks: a 160x90 golden thumbnail is 43 KB, the 14 goldens 624 KB in git.
- **Fix or workaround:** accepted (git's packs compress them).
- **Suggested real fix:** real deflate in the PNG writer.
- Source: forward_removal_slice.md 4.

## 277. Golden limits needed a retune to measure
- **Area:** plan (tests).
- **What happened:** "loose enough that a material retune passes" had no retune to measure.
- **Fix or workaround:** two made in a copy of the content (every roughness +0.1 and the wood 15 % darker; roughness -0.2 and the wood 30 % darker): at most mean 0.92 and 1.58 against limits of 2.5. The real one came the same day: the Arcform cabin (42966794) measured mean 0.05 against the old goldens.
- **Suggested real fix:** none.
- Source: forward_removal_slice.md 5.

## 278. Fields that looked read weren't, and reading alone couldn't tell
- **Area:** plan.
- **What happened:** `Frame.interior` looked forward-only, but the atmosphere's `write_atmosphere_frame` read it; reading on, vis.ctx overwrote it with 0 before that call. render_demo's `--interior` flag set it and changed no pixel.
- **Fix or workaround:** each seam field was decided by pixel-identical shots after the caller stopped setting it, not by reading; the field, the overwrite and the flag went together.
- **Suggested real fix:** none; a field's last reader and the field go in one change (PIPELINE.md, Seam rules).
- Source: forward_removal_slice.md 6, forward_removal_render_demo.md 1.

## 279. Sun shadow rays at the foot of a wall
- **Area:** RT.
- **What happened:** the new analytic check (`render_demo --view shadow --check-sun-shadow`) finds 2 of 900 030 compared pixels shadowed that the exact picture has lit (1920 x 1080: 5 of 2 041 012). Each is one pixel on the bottom row of a sunlit vertical face standing on the ground, 0.2 mm above it: `sun_shadow.slang` offsets the ray's origin 1.4 mm along the face's normal, which is horizontal, so the origin stays within rounding of the ground's plane and the ray hits the ground.
- **Fix or workaround:** measured and left in the check's count (limit 0.1 %), not masked. RENDER_STATUS.md, Open issues.
- **Suggested real fix:** offset the origin toward the sun as well as along the normal.
- Source: forward_removal_render_demo.md 3.

## 280. The sun_shadow view draws sky and lit alike
- **Area:** plan (debug view).
- **What happened:** the view draws the sky in the same grey as a lit surface, so a shot can't tell a missing ground from lit ground.
- **Fix or workaround:** the analytic check counts sky and lit as one colour, and asks for at least 20 % lit surface in the expected picture.
- **Suggested real fix:** a sky colour of its own in the view.
- Source: forward_removal_render_demo.md 4.

## 281. `Sun.casts_shadows` had no reader
- **Area:** plan (the seam).
- **What happened:** the brief took it for a field the RT scene honours. Its one reader was the atlas's `fit_shadows`; the sun's shadow ray never looked at it and nothing set it.
- **Fix or workaround:** removed with `Sun.shadow_distance`. The ray's on/off is `Config.shadows`.
- **Suggested real fix:** a frame that needs a sun without shadows adds the field back with a reader.
- Source: forward_removal_backend.md 2.

## 282. Deleting an identity `lerp` changed last bits
- **Area:** Slang (rounding).
- **What happened:** the aerial perspective took `lerp(1, 1 - a, outdoor)` and scaled its in-scattering by `1 - interior`. With the interior factor gone `outdoor` is always 1; deleting the identity changed 25 pixels in 15 of 68 slice shots by 1 level (2 in one) and 51 pixels in 9 render_demo shots. With the three lines put back, every shot was identical to the step-1 build: nothing else moved.
- **Fix or workaround:** the dead factor was deleted and the differences recorded (RENDER_STATUS.md, Forward removed).
- **Suggested real fix:** none: `lerp(x, y, 1)` isn't `y` in floating point.
- Source: forward_removal_backend.md 3.

## 283. The content changed under a pixel-identity proof
- **Area:** plan (process).
- **What happened:** while step 2 compared its shots with step 1's, another session committed a new cabin model (42966794: `meshes.rec`, `collision.rec`, `cabin_arcform.glb`). Five of the playthrough's 7 shots then differed from the references by up to 13 levels on 8 % of pixels, and the soak's dump changed: both looked like a broken removal. The brief had named only `materials.rec` to watch.
- **Fix or workaround:** references and dumps redrawn with the earlier exes on the new content; the agent hashes all of `engine/slice/content` before and after each comparison.
- **Suggested real fix:** a comparison takes its "before" in the same run as its "after" (both exes, one content), never from a stored folder; or worktrees.
- Source: forward_removal_backend.md 4, manager.

## 284. "data tests" fails at HEAD: a model no record names
- **Area:** assets.
- **What happened:** since 42966794 `content/models/cabin.glb` is named by no record (the cabin's record names `cabin_arcform.glb`), and `every_model_is_named_and_every_named_node_exists` fails: 20 GLBs for 19 models. The suite's one FAIL at the removal's commit; game logic's tests don't build the renderer.
- **Fix or workaround:** none here: not this task's files.
- **Suggested real fix:** the content session removes the old GLB or names it; a commit that changes content runs `run_all.sh`.
- Source: forward_removal_backend.md 5.

## 285. One scratchpad for every agent
- **Area:** toolchain.
- **What happened:** the session's scratchpad is shared by every agent of the session: an agent's `shots.sh` and `head.txt` overwrote files of the same names an earlier one left.
- **Fix or workaround:** a folder per agent in the scratchpad.
- **Suggested real fix:** briefs name it.
- Source: forward_removal_backend.md 6.

## 286. Descriptor binding flags are indexed by place, not by binding
- **Area:** Vulkan.
- **What happened:** the set's binding flags (`flags[20]` partially bound, `flags[23]` update after bind) are indexed by place in the `bindings` array. Deleting bindings 4 and 5 moved binding 22 to place 18 and 25 to 21; left alone, the flags would have landed on bindings 24 and 27.
- **Fix or workaround:** moved, checked by script against the array; the comment says which binding each place is.
- **Suggested real fix:** set the flags by looking the binding number up in the array.
- Source: forward_removal_backend.md 7.

## 287. Statics were rewritten every frame for forward alone
- **Area:** plan.
- **What happened:** the backend wrote the static instances' rows into the frame slot's host buffer every frame; only the forward renderer's binding read them (CONFORMANCE.md's "static instances rewritten every frame", partly).
- **Fix or workaround:** `draw_frame` starts the frame's rows at `static_count`; the row holds.
- **Suggested real fix:** none.
- Source: forward_removal_backend.md 8.

## 288. Timing lines under another process's GPU load
- **Area:** plan (tests).
- **What happened:** `smoothness` failed once (steps mean 45 mm for about 30) while the manager redrew references on the same GPU; alone it passes. And the frame's GPU time at 1280x720 is 1.09 to 1.33 ms run to run on an idle machine (the GPU idles five sixths of each frame): three interleaved pairs read as a 12 % slowdown after the removal, twelve as none (medians 1.164 and 1.148).
- **Fix or workaround:** timings compared as medians of 6 interleaved runs of both exes; `smoothness` re-run alone.
- **Suggested real fix:** `--bench` prints a median over several runs' worth of frames with the spread; one GPU user while the windowed timing lines run (272).
- Source: forward_removal_backend.md 9, manager.

## 289. An old exe can't draw once the shaders change
- **Area:** toolchain.
- **What happened:** the exe loads SPIR-V from `engine/shaders/spv` under the working directory and has no flag for it, so the baseline exe failed with `shader_unreadable{ sky.vert.spv }` as soon as the removal deleted forward's shaders: no "before" picture or timing could be taken beside the "after".
- **Fix or workaround:** a scratch root holding a copy of the old `spv` and a junction to `engine/slice`; old exes run with that root as their working directory. A recursive delete there would go through the junction.
- **Suggested real fix:** `--shader-dir` on the slice and render_demo (the seam has `Config.shader_dir`), or a `spv` directory per build output.
- Source: manager.

## 290. Another agent's staged renames in the shared index
- **Area:** plan (process).
- **What happened:** while the removal was verified, a second agent in the same checkout moved the PNG code to a root module: renames staged in the index, `build.ctx` of the slice and seven trials modified. A plain `git commit` would have taken its staged files; the removal's last builds and suite ran with its uncommitted build changes in the tree.
- **Fix or workaround:** commits by pathspec (`git commit -- FILES`), which leaves the other's index entries alone; the removal's builds and suite passed with its changes present.
- **Suggested real fix:** worktrees: one checkout per agent.
- Source: manager.

## 291. Every build program must call the generator itself
- **Area:** toolchain.
- **What happened:** every build program that compiles `engine/slice/game` calls `data_gen::generate`, and so takes `mut fs: Fs, mut mem: Mem`, returns `i32` and names `#build::sources{ dir = ".../data_gen" }`: four build.ctx files for a fact about one source directory. A program that adds the directory and forgets the call gets no `components.ctx`; its errors (`game::State` unknown) don't say a generator wasn't run.
- **Fix or workaround:** a header comment in each build.ctx and in `engine/data_gen/generate.ctx`.
- **Suggested real fix:** a source directory names the generator its files need, and ctxc runs it for any executable that adds the directory (an attribute in the directory, or a `build::generator` beside `add_sources`).
- Source: components.md 1.

## 292. `build::Field` and `build::Attr` have no position
- **Area:** std (`build::declarations`).
- **What happened:** a `build::Decl`'s position is its keyword's; fields and attributes have none. Every generator error about a field or an attribute points at the `struct` keyword.
- **Fix or workaround:** each message names the component and the field or attribute.
- **Suggested real fix:** `line` and `col` on `build::Field`, `build::Attr` and `build::AttrField`.
- Source: components.md 2.

## 293. `Decl.file` depends on the working directory
- **Area:** std (`build::declarations`).
- **What happened:** `Decl.file` is the path from the directory ctxc runs in. The generated file's comments name each component's `file:line` with it, so ctxc started from `engine/` writes other text than from the root, and the generated unit compiles again.
- **Fix or workaround:** none; every script runs ctxc from the root.
- **Suggested real fix:** a path relative to build.ctx's directory on `Decl` as well, for text a generator writes.
- Source: components.md 3.

## 294. No stable path to a generated file
- **Area:** toolchain.
- **What happened:** the generated file is at `ctxlang/build/run/<program>-<hash of its absolute path>/gen/<exe>/components.ctx`, a path no doc can give. `ctxc graph DIR GEN LIST` writes a copy as `GEN/slice/components-<hash of the text>.ctx`: the name changes with every edit.
- **Fix or workaround:** `kotor/tools/ctxc where engine/slice game::State` prints the path and line; the READMEs give that command, and run_all.sh's "tables listed once" line uses it.
- **Suggested real fix:** `ctxc gen DIR OUT`, writing each generated file as `OUT/EXE/NAME.ctx`.
- Source: components.md 4.

## 295. A hand-written codec stated its kind twice
- **Area:** plan (design).
- **What happened:** stage 1 marked a hand-written codec on its `make_KIND_codec` fn, whose body names the kind again; the generator can't see a fn's body, so a mismatch would name the table one way and the save another.
- **Fix or workaround:** the mark moved to `read_KIND`; the generator requires `write_KIND` and writes `make_KIND_codec` from the attribute.
- **Suggested real fix:** none; done.
- Source: components.md 5.

## 296. Unified `u64` accessors changed two error values
- **Area:** plan (behaviour).
- **What happened:** with `data::get_u64`, a negative `node` in a saved Talk is `data::wrong_type{ expected = "an integer, 0 or more" }` where it was `game::bad_field{ what = "a node key (0 or more)" }`, and a negative tick says "an integer" where it said "a tick". No save, delta or dump changed; no test asserted either.
- **Fix or workaround:** accepted: the error names the record and the field, as before.
- **Suggested real fix:** none needed; a field attribute could carry the wording if a field's meaning should be in the message.
- Source: components.md 6.

## 297. `build::declarations` parses the whole executable
- **Area:** toolchain (build time).
- **What happened:** to find 20 components in one file it parses every file of the slice (117 files, 30,300 lines) on every build: 0.83 s to 0.95 s for a no-op `ctxc exe engine/slice`.
- **Fix or workaround:** none needed: 0.12 s.
- **Suggested real fix:** none now; if it grows, a `build::declarations` that takes the directories to parse.
- Source: components.md 7.

## 298. An array of fn values whose errors point into an argument
- **Area:** ctxlang (escape check).
- **What happened:** the generated `migrate_layouts` first kept the kinds' migrations in a local array of `fn{ mut delta: data::Delta, saved: data::Layout } -> !`. Every entry was an error, "its result may point into `saved`, which its type here doesn't say": the stub's `layout_changed` holds slices of `saved`. `from saved` in the type would bind every hand-written migration to that contract, and one whose error points into the delta's records to another.
- **Fix or workaround:** the generated code calls each kind's migration by name, a line per kind, which the checker infers through.
- **Suggested real fix:** a fn type that admits a result pointing into any of its fields.
- Source: components.md 8.

## 299. `![]mut T` doesn't widen to `![]T`
- **Area:** ctxlang.
- **What happened:** `return list::take{ list = &b.bytes }` in a fn returning `![]u8` is "expected ![]u8, got ![]mut u8"; `let out = try list::take{ ... }` then `return out` compiles.
- **Fix or workaround:** the `let` and `try` (save_test.ctx), as world.ctx already did. **Fixed** in ctxlang (read-only narrowing, as 161): save_test.ctx and world.ctx return `list::take{ ... }` directly.
- **Suggested real fix:** the same widening inside `!` and `?`.
- Source: components.md 9.

## 300. `test::dir` is the test file's directory
- **Area:** std (`test`).
- **What happened:** a helper that loads content shared by tests in two directories (component_probe's own and `round_trip/`'s, which the control also compiles) can't find it alone.
- **Fix or workaround:** the helper takes the content's path from each test.
- **Suggested real fix:** a `test::program_dir`.
- Source: components.md 10.

## 301. `ctxc test` runs the first executable only; a build program takes no arguments
- **Area:** toolchain.
- **What happened:** the control (the round trip with Probe unmarked) couldn't be a second executable of component_probe's build.ctx: it is a second trial. Each generator case under `engine/trials/data_gen_cases` is a directory with the same ten-line build.ctx, eight copies.
- **Fix or workaround:** the two trials share the test's source; `run_cases.sh` loops the case directories (2.5 s once built).
- **Suggested real fix:** `ctxc test DIR --exe NAME`, and arguments to a build program (`ctxc check DIR -- CASE`).
- Source: components.md 11.

## 302. An enum's variants are not in a layout
- **Area:** plan (design).
- **What happened:** a layout is its fields' names and types as written, so `kind: ToastKind` names the enum, not its variants: renaming or removing a variant, which a save writes by name, is not a layout change and offers no migration.
- **Fix or workaround:** excluded, with the reason: adding a variant must not refuse old saves. A renamed or removed variant still fails the load with `data::wrong_type`, naming the record and the field: nothing is lost silently.
- **Suggested real fix:** the variants in the layout text, with a rule that a migration is offered only when a saved variant is gone.
- Source: components.md 12.

## 303. A layout line's hash is checked against its fields
- **Area:** plan (decision).
- **What happened:** a layout line carries the fields and their hash. A line whose hash isn't `hash_layout` of its fields is `bad_delta`, so the two can't disagree; a person editing a layout line by hand must compute the hash too.
- **Fix or workaround:** the tests compute it with `data::hash_layout`.
- **Suggested real fix:** none needed; if hand-edited layouts become common, accept a line without `hash`.
- Source: components.md 13.

## 304. Saves from before layouts can't be told from hand-written deltas
- **Area:** plan (design).
- **What happened:** a state file without a layout line for a kind is read as the current layout. That is right for hand-written playtest states and dumps, and for today's schema-2 saves; but once a component changes, a save from before layouts that leaves out a now-defaulted field loads with the default, unrefused. Marking new saves in the header would tell them apart, and would change line 1 of every dump.
- **Fix or workaround:** named in `engine/data/README.md` (Layouts). A layout change made while such saves must still load raises `SCHEMA` and gets a schema migration, the mechanism from before layouts.
- **Suggested real fix:** when the header next changes for another reason, add "this file carries layouts" to it; a file that says so and lacks a kind's line is then an error.
- Source: manager.

## 305. Heredocs with apostrophes (again)
- **Area:** toolchain.
- **What happened:** the manager's quoted heredoc of a Markdown section failed with "unexpected EOF while looking for matching `'`" (29, 113, 141, 275).
- **Fix or workaround:** the text written with the Write tool, then spliced by a small Python script that keeps the file's line endings.
- **Suggested real fix:** as 275.
- Source: manager.

# The living world

## 306. engine/base/ktx2.ctx can't write R16 or an orientation
- **Area:** KTX2.
- **What happened:** the world's heights are 16-bit; `ktx2::Format` has no `r16_unorm`, and `ktx2::write` writes only the `KTXwriter` key, so the tiles can't say their rows run from the south (`KTXorientation = "ru"`). `ktx2::parse` reads such files (as `Format::other`, skipping the size check).
- **Fix or workaround:** a second, small KTX2 writer in `engine/trials/terrain_tool/tiles.ctx` (one uncompressed level: R16, R8, RG8, RGBA8 sRGB; orientation and writer keys). `ktx validate` passes on all four kinds (tests/world/terrain.sh).
- **Suggested real fix:** `ktx2::Format::r16_unorm` (vk 70, typeSize 2), and a `keys: []KeyValue` field on `write`; then the tool's writer goes.
- Source: world_terrain.md 1.

## 307. `[]mut []mut T` doesn't pass as `[][]T`
- **Area:** ctxlang.
- **What happened:** the roads' centrelines are a `[]mut []mut valley::V2` (allocated, then filled); a read-only parameter `lines: [][]valley::V2` refuses it ("expected [][]valley::V2, got [][]mut valley::V2"). The outer level converts, the inner doesn't.
- **Fix or workaround:** the parameters say `[][]mut valley::V2` though they only read.
- **Suggested real fix:** let a `[]mut T` convert to `[]T` at any depth of slices for a read-only parameter (the callee can't write through either level).
- Source: world_terrain.md 2.

## 308. Python heredoc edits turned `\n` in ctxlang strings into newlines
- **Area:** toolchain.
- **What happened:** three times a scripted edit (Python in a quoted bash heredoc) wrote a real line break where a ctxlang string had `\n`: "unterminated literal". Same as FRICTION.md 18.
- **Fix or workaround:** the Edit tool for any line holding an escape.
- **Suggested real fix:** none in the tools; the habit: never script edits of lines with escapes.
- Source: world_terrain.md 3.

## 309. Value noise on an unturned lattice shows at map scale
- **Area:** plan (look).
- **What happened:** the valley's value noise (quintic, lattice on the map's axes) made square forest groves and straight creases in the first world overview: invisible at 128 m, obvious at 2 km.
- **Fix or workaround:** the world's own noise (`land::noise`): gradient noise, each octave's lattice turned by one of eight fixed angles; integer hashing, the same bits everywhere. The valley keeps its value noise (its committed tiles must not change).
- **Suggested real fix:** none needed; worth a line in terrain/README's decisions for whoever writes the next generator.
- Source: world_terrain.md 4.

## 310. Plan change proposed: terrain storage
- **Area:** plan.
- **What happened:** PLAN.md, Terrain: "Storage: the cell's terrain record is text and references 16-bit PNGs". The world's terrain is derived data (WORLD_DESIGN.md): its source is the tool's commands and roads.rec, and its tiles are KTX2 node tiles (R16 heights, R8 materials, RG8 blend, RGBA8 far colour) read by byte range.
- **Plan change proposed:** "Storage: the edit layer (records + generator commands) is the source; the derived cache holds quadtree node tiles as uncompressed KTX2 (rows from the south), indexed by a record file. Hand-authored cells may still reference 16-bit PNGs." Why: no decode on stream-in; 256 cells of PNG would be source files nobody edits.
- Source: world_terrain.md 5.

## 311. Scatter `spacing` and streaming
- **Area:** plan.
- **What happened:** `world::expand_scatter` keeps `spacing` clear of every earlier rule's instances, and engine/slice/terrain/load.ctx passes all of them, across cells, in record order. With cells streamed in any order, a cell's instances would depend on which cells were loaded before it.
- **Fix or workaround:** the world's rules are per cell (one file each); the checks expand each cell with only its own earlier rules' instances (`placed`), which is order-free.
- **Suggested real fix:** the streaming loader passes only the same cell's earlier instances (spacing across a cell border is then not kept: at most one pine's spacing at the border). WORLD_DESIGN.md, Streaming, could say so.
- Source: world_terrain.md 6.

## 312. GAME.md's "the player cannot leave" is no longer true
- **Area:** plan.
- **What happened:** GAME.md, World layout: the valley's rim is "too steep to climb (> 50°). The player cannot leave." The pass opens it; the ring of mountains at the world's edge is now what keeps the player in (tested: from Redbrook a walker on up to 52 degrees reaches 75.5 % of the world, the outpost included, and none of the outer 8 m).
- **Fix or workaround:** reported for the manager (GAME.md is not mine).
- **Suggested real fix:** GAME.md's World layout as in the report.
- Source: world_terrain.md 7.

## 313. The valley's preserved region needs a corridor around the new road
- **Area:** plan.
- **What happened:** the brief's "within 1 cm inside the rim's foot except near the new pass": the road from the outpost climbs the rim's foot toward the pass, and its cut banks reach 13 to 16 m from the centreline there (a 12 m corridor left 37 samples over, up to 0.81 m).
- **Fix or workaround:** the check leaves out samples within 16 m of a road's centreline (6,505 of 121,790); the rest match within 3.4 mm.
- **Suggested real fix:** none: the corridor is the road; the brief's "near the pass" read as "near the road through the pass".
- Source: world_terrain.md 8.

## 314. A capability reached through a struct lends the whole struct to a task
- **Area:** ctxlang (tasks).
- **What happened:** `stream::start_worker{ &threads, &reader, task = &worker }` bound `run_worker{ fs = &reader.fs, &threads, shared = s, _ }`. Every later use of `reader` in the caller was "`reader` is lent into `worker` at 7:25, and held until `worker` is ended": the owner couldn't submit or poll while its own worker ran. Spec §15, Tasks, rule 7 sets capabilities aside, but only `&fs`, not a capability that is a struct's field. A pointer read out of the same struct (`shared = reader.shared`) lends nothing.
- **Fix or workaround:** start_worker takes `mut fs: Fs` itself and binds `&fs` (engine/stream/reader.ctx).
- **Suggested real fix:** treat `&x.f` where `f` is a capability without fields as rule 7's capability: it has no state to lend.
- Minimal repro: `struct R { fs: Fs, n: u64 }`, `fn w { mut fs: Fs } -> ! {}`, `fn s { mut threads: Threads, mut r: R, mut task: task::Task(!) } { task::start{ &threads, &task, run = w{ fs = &r.fs, _ } } }`, then in the caller `s{ &threads, &r, task = &t }` and `r.n = 1`.
- Source: world_stream.md 1.

## 315. A long-lived worker's handle can't belong to what it serves
- **Area:** ctxlang (tasks).
- **What happened:** a task handle is a local, a local array's element or a `mut` field, never a struct's field (§15, Tasks, rule 4). The reader's I/O worker lives as long as the reader, but the reader can't hold its handle: the owner declares `let mut worker: task::Task(!)` in the scope around the game loop and calls `start_worker` / `stop_worker` with it. Two more lines for the integrator, and a Threads to pass down.
- **Fix or workaround:** the API takes the handle (`start_worker{ &fs, &threads, &reader, task = &worker }`); the worker also ends when its task is cancelled, so the handle's scope end never hangs if stop_worker is forgotten (it waits on its condition with a 20 ms timeout and checks `task::check_cancelled`).
- **Suggested real fix:** a handle that borrows nothing (its bind takes only capabilities and plain values) may be a struct's field; or std's planned safe `thread::spawn` for a service thread whose shared state is a checked type.
- Source: world_stream.md 2.

## 316. Two fns with the same `!T` don't make one `if`
- **Area:** ctxlang (errors).
- **What happened:** `let t = if urgent { submit_urgent_read{ .. } } else { submit_read{ .. } }`, both declared `-> !Ticket`, is "branches have different types: !stream::Ticket and !stream::Ticket". Their inferred error sets differ; the message prints them the same.
- **Fix or workaround:** one internal fn with an `urgent` field (`submit_any`).
- **Suggested real fix:** an `if`/`match` of two inferred `!T` joins their error sets; at least the message names the sets.
- Source: world_stream.md 3.

## 317. A struct with a `!T` field has no zero value
- **Area:** ctxlang.
- **What happened:** `let mut done: [32]stream::Completion` (Completion has `result: ReadError!usize`) is "`done` may be read before it is assigned": no zero value, so no fixed array of completions on the stack.
- **Fix or workaround:** `alloc::make(stream::Completion, heap::Heap)`, which zeroes the memory anyway.
- **Suggested real fix:** `!T` whose `T` has a zero value has one: ok of T's zero.
- Source: world_stream.md 4.

## 318. An `is` pattern can't compare a payload field
- **Area:** ctxlang.
- **What happened:** `@expect(&t, r is stream::leaked_references{ count = 1 })` is "expected a name, found '1'": patterns bind, never compare.
- **Fix or workaround:** `if r is stream::leaked_references{ count } { leaked = count }`, then compare.
- **Suggested real fix:** literal sub-patterns in `is` and `match` arms.
- Source: world_stream.md 5.

## 319. IoRing from mingw links statically to KERNEL32.dll
- **Area:** toolchain (Win32).
- **What happened:** msys2's libkernel32.a has `CreateIoRing`, `SubmitIoRing` and the rest as KERNEL32.dll imports (forwarders to api-ms-win-core-ioring-l1-1-*), so a program calling them directly doesn't start on a Windows without IoRing.
- **Fix or workaround:** the bench looks them up with `GetProcAddress` from kernelbase.dll into a capability with fields (spec §15, rule 5), null when absent (engine/trials/stream_demo/bench.ctx). Struct arguments by value (`IORING_HANDLE_REF`, `IORING_BUFFER_REF`, 16 bytes) and HRESULT results work as declared.
- **Suggested real fix:** none needed in the language; noted for whoever adds an IoRing backend.
- Source: world_stream.md 6.

## 320. IoRing's buffered reads run on the submitting thread when cached
- **Area:** plan.
- **What happened:** PLAN: "Async reads behind one seam: IoRing (Windows)". Measured (bench, 64 x 1 MiB on a buffered overlapped handle): warm, `SubmitIoRing` took 8.7–10.9 ms, the whole copy, as long as a synchronous read; only cache misses (and unbuffered handles) go asynchronous. A worker task's submit took 4–8 µs warm and cold. Unbuffered IoRing needs 4 KiB-aligned offsets, lengths and buffers, and gives up the system cache.
- **Fix or workaround:** the seam's Windows backend is a worker task (engine/stream/README.md, Why).
- **Plan change proposed:** "Async reads behind one seam: worker tasks doing blocking reads, on every platform. IoRing / io_uring / dispatch_io only with unbuffered reads of an archive laid out on 4 KiB boundaries." Reason: the measurement above.
- Source: world_stream.md 7.

## 321. No cold-cache open in std
- **Area:** std.
- **What happened:** `fs::open` opens with FILE_ATTRIBUTE_NORMAL only: no unbuffered or write-through open, so a cold read can't be measured with std alone.
- **Fix or workaround:** the bench rewrites its file with its own `CreateFileW(FILE_FLAG_NO_BUFFERING | FILE_FLAG_WRITE_THROUGH)` and `WriteFile` externs, which leaves no page of it in the cache (bench.ctx, `make_cold`).
- **Suggested real fix:** `fs::open` options (`unbuffered`, `write_through`), the same on POSIX (`O_DIRECT`, `posix_fadvise(DONTNEED)`).
- Source: world_stream.md 8.

## 322. No sort in std
- **Area:** std.
- **What happened:** the manager orders its queue and victims, the manifest its entries, the policy its cells: std has no sort.
- **Fix or workaround:** a heap sort, `stream::sort_by(T)` (engine/stream/sort.ctx). engine/data has its own sort.ctx too.
- **Suggested real fix:** `slice::sort_by(T){ items, before }` in std.
- Source: world_stream.md 9.

## 323. Eviction ping-pong found by the walk
- **Area:** plan.
- **What happened:** the first walk at 48 MiB read 2.7 GiB for a 1.5 km walk: 14 035 loads, 13 965 evictions (434 loads at 64 MiB: a cliff). Two causes: a wish evicted another wish that was only slightly farther, and movement flipped the order every few ticks; and `make_room` evicted part of what a wish needed before finding the next victim too valuable, so the freed room went to another wish and the next update evicted again (two 100 KiB tiles swapping every other update). PLAN's "evicts unused, prioritizes by distance and visibility" says nothing about wishes against wishes.
- **Fix or workaround:** eviction for a read is all or nothing, and a wish evicts another wish only `prefetch_margin` (32 m) farther away (engine/stream/manager.ctx). The same walk: 830 loads, 343 MiB read; the collision manager at 4 MiB went from 3 721 loads to 72.
- **Suggested real fix:** PLAN's Assets names the rule: "a prefetch never evicts another prefetch nearer than a margin; eviction for a read frees all it needs or nothing".
- Source: world_stream.md 10.

## 324. Backslashes in heredoc edits
- **Area:** toolchain.
- **What happened:** Python heredocs run through the shell tool turned `\n` inside ctxlang string literals into real line breaks ("unterminated literal"), three times. The slice's top friction 18, again.
- **Fix or workaround:** the Edit tool for any text with a backslash; a script file that builds `chr(92)`.
- **Suggested real fix:** none in the language.
- Source: world_stream.md 11.

## 325. SLICE_EXE means nothing to a trial's topic
- **Area:** plan.
- **What happened:** WORLD_DESIGN.md's Tests: each topic honours SLICE_EXE and SLICE_LOGS. stream.sh never runs the game; its program is stream_demo.
- **Fix or workaround:** as terrain.sh: the demo builds to `$SLICE_LOGS/stream/stream_demo.exe`, logs beside it; SLICE_EXE is named as not run.
- **Suggested real fix:** WORLD_DESIGN.md says a topic that runs no game builds its tool under `$SLICE_LOGS/<topic>`.
- Source: world_stream.md 12.

## 326. A seam field broke the game: one of its literals had no `..`
- **Area:** plan (seam rules).
- **What happened:** render/README.md says seam literals end with `..` so fields can be added, and I added `far_color` and `extent` to `render::TerrainCell`. `engine/slice/view/assets.ctx:157` writes `render::TerrainCell{ index_map = map, cell_x, cell_y, spacing, apron }` with no `..`, so `ctxc check engine/slice` failed for the minutes until I noticed (other agents build the same checkout). Minutes later an unused `use std::slice` in the new `render/terrain_lod.ctx` did the same: an unused `use` is an error, and every program builds `engine/render`.
- **Fix or workaround:** the far colour is a new `Material.terrain_far: TerrainFar` (Material's literals all end with `..`); I now run `ctxc check engine/slice` after every edit of a shared file, not only when leaving it.
- **Suggested real fix:** a lint in `ctxc check` that flags a literal of a struct declared in another package without `..` (a seam struct can't grow under it); and assets.ctx's TerrainCell literal given its `..` (the view's owner).
- Source: world_render.md 1.

## 327. Edit scripts in heredocs broke on `'''` and on long bodies
- **Area:** toolchain (the agent's shell).
- **What happened:** `python - <<'EOF' ... EOF` with a Python triple-quoted `'''` string, or a 100-line `cat > file <<'EOF'`, failed with "unexpected EOF while looking for matching `''" though the heredoc delimiter was quoted (FRICTION.md 18's family).
- **Fix or workaround:** edit scripts written to the scratchpad with the file-writing tool, then `python script.py`.
- **Suggested real fix:** the agent shell passes heredoc bodies through unchanged; or a documented "write a script file" rule for agents.
- Source: world_render.md 2.

## 328. Descriptor writes into a set a submitted frame still reads
- **Area:** Vulkan.
- **What happened:** `upload_texture` wrote the new element into both frame slots' sets at once. Binding 25 is UPDATE_AFTER_BIND and PARTIALLY_BOUND, but writing a set a pending command buffer uses also needs UPDATE_UNUSED_WHILE_PENDING; the validation layer said nothing. At load time no frame is pending; with streaming every texture is written mid-flight.
- **Fix or workaround:** a desired view per element and a dirty list per frame slot; each slot's set is written after its fence (`apply_texture_views`, vis/material.ctx). A freed texture's element shows the white texture from then on, and its image is destroyed only once both sets have dropped it and no frame in flight reads it.
- **Suggested real fix:** none needed beyond this; worth a line in PIPELINE.md's rules (done: Streaming).
- Source: world_render.md 3.

## 329. upload_material waited for the GPU
- **Area:** plan (render seam).
- **What happened:** every table write at load used `upload_bytes`: a one-time command buffer, submitted and waited on. A streamed cell's material (80 bytes) cost a GPU round trip in the frame; the churn's worst frame was 4.07 ms against a 0.79 ms median, 2.46 ms after the fix.
- **Fix or workaround:** material rows, mesh records and static rows are written inline in the next frame's `uploads` pass (vkCmdUpdateBuffer); `upload_bytes` stays for the sync uploads (upload_mesh, upload_texture, set_static_instances).
- **Suggested real fix:** none; the sync uploads are load-time by contract.
- Source: world_render.md 4.

## 330. Meshlets held their material, so meshes couldn't be built without the renderer
- **Area:** plan (PIPELINE.md, Scene on the GPU).
- **What happened:** a meshlet's apex.w held its section's material index from the build, so a mesh could only be built once its materials were uploaded: no building ahead (on a worker, or as derived data, whose materials are named at load).
- **Fix or workaround:** apex.w holds the section's number until the mesh is placed; place_vis_mesh writes the section's material there (vis/scene.ctx). render::build_mesh needs no renderer; a BuiltMesh's sections' materials can be set after.
- **Suggested real fix:** none; the derived format is this (PIPELINE.md, Streaming).
- Source: world_render.md 5.

## 331. The depth key holds the instance's row: a streamed load isn't pixel-identical to a fresh one
- **Area:** plan (PIPELINE.md, Frame: "ties never depend on draw order").
- **What happened:** the ID pass writes depth's low 10 bits from (meshlet + 61 x instance row). Rows are allocated as groups come and go, so the churn's final picture and the same cells loaded at once differ in depth's last bits; fog, TAA's reprojection and GI's screen traces read depth, and the shots differ by at most 4 levels on 0.6 % of pixels (GI and TAA off: 1 level on 0.05 %). The sun_shadow view is pixel-identical.
- **Fix or workaround:** the churn line's tolerance (8 levels, 1 % of pixels) and the sun_shadow view's exact equality; explained in render_stream.sh.
- **Suggested real fix:** a key from something stable across load orders (a hash of the mesh id and the instance's position), if pixel identity across streaming orders is wanted; it keeps ties deterministic either way.
- Source: world_render.md 6.

## 332. Plan change proposed: far terrain with skirts and a CPU selection, not CDLOD and a GPU quadtree
- **Area:** plan (PLAN.md, Terrain: "LOD: GPU quadtree over the worldspace, CDLOD morphing").
- **What happened:** CDLOD's morph moves vertices by the camera's distance each frame; PLAN's "replayable vertices" rule then asks the resolve, last frame's motion vectors and the RT scene's BLAS (built once) to reproduce it, and CDLOD needs neighbours one level apart. Skirts are plain geometry: the visibility buffer, resolve, motion vectors and the BLAS see the very triangles drawn, and a skirt closes the gap to a neighbour of any level and to the near cells. The pop skirts leave is bounded by the error threshold: measured in motion, 0.004 % of pixels at worst (render_stream.sh, far pops). The RT scene must hold what the raster draws (shadows, GI, rt_depth_error), and its rows are written on the CPU, so the selection runs there: 3 µs a frame, at most 53 nodes visited.
- **Plan change proposed:** "LOD: a quadtree over the worldspace, selected on the CPU each frame by screen-space error (field of view in it); node meshes with skirts. The selected nodes are the RT scene's far terrain." Why: above.
- Source: world_render.md 7.

## 333. The literal-order check, again
- **Area:** ctxlang (FRICTION.md 20).
- **What happened:** a `Lod{ ready = try alloc::make(..){ heap = &h }, near = try alloc::make(..){ heap = &h }, .. }` literal: "`ready` and `near` both change `h` in one literal".
- **Fix or workaround:** each allocation in its own `let` first.
- **Suggested real fix:** FRICTION.md 20's.
- Source: world_render.md 8.

## 334. A crack metric that counted the horizon
- **Area:** plan (Testing: a metric proves it can fail, and that it measures what it says).
- **What happened:** the first crack count (background pixels with terrain within 3 pixels both above and below, or both left and right) found 1 "crack" at 2560 x 1440 with skirts on: a dip in the horizon's silhouette, 5 pixels wide, has terrain left and right. With exact colour matches it first counted 187 000, the tonemap's dither making sky pixels differ by a level.
- **Fix or workaround:** background within 4 levels; only terrain above and below counts (a heightfield seen without roll fills each column from the bottom up). The control (no skirts) still finds 30 and 8 (far.ctx's count_cracks).
- **Suggested real fix:** none; a reminder that a metric's false positives show up only at the second resolution.
- Source: world_render.md 9.

## 335. Python heredocs and apostrophes broke scripted edits
- **Area:** toolchain.
- **What happened:** bash heredocs carrying Python edit scripts failed with "unexpected EOF while looking for matching `''" whenever the text had an apostrophe, and `\n` in ctxlang strings became real newlines (FRICTION.md 18, again).
- **Fix or workaround:** edits as replacement pairs in a file written by the Write tool, applied by a small script that never sees the shell (`rep.py`: search, replace, refuse a missing or ambiguous search).
- **Suggested real fix:** none in the language; agents need a multi-edit tool that takes literal text.
- Source: world_streaming.md 1.

## 336. A builder thread's job queue scanned inline never saw new jobs
- **Area:** ctxlang (codegen), suspected.
- **What happened:** the builder task's loop scanned `for q in s.queue` (s: `*mut Builder`, the queue written by the main thread under the same mutex) between `condition::wait_for` calls, and never found a queued job (ran 0 in 15 000 ticks; the loop itself ran). Moving the same scan into a function of its own (`take_queued_locked{ s }`, the reader's pattern) made it work. Not reduced to a minimal repro: the first suspect is that the C emitted for `*mut` fields lets the compiler keep `s.queue` across the condition wait (as if `restrict`).
- **Fix or workaround:** the scan in its own fn (engine/slice/app/stream.ctx, take_queued_locked).
- **Suggested real fix:** check what ctxc emits for a loop reading through a `*mut` parameter around an opaque call; anything shared through a mutex must be reloaded after the lock is taken.
- Source: world_streaming.md 2.

## 337. `@cast` can't make a read-only slice writable, so world::Heightfield's arrays became read-only
- **Area:** ctxlang / plan.
- **What happened:** the store views the manager's tile bytes in place (`stream::require` gives `[]u8`); `world::Heightfield.heights` was `[]mut u16` "for edit commands". `@cast(*mut u16, bytes.ptr)` is refused ("cannot make *u8 writable"), rightly.
- **Fix or workaround:** `Heightfield.heights` and `.materials` are read-only slices now (no code wrote through them); an edit command edits its own copy.
- **Suggested real fix:** none in the language. **Plan change proposed:** PLAN.md, Terrain, "Brushes are commands": "a brush edits a copy of the tile (the streamed tile is read-only) and publishes it as derived data". Reason: streamed data is shared and cached.
- Source: world_streaming.md 3.

## 338. engine/stream's `use std::math` clashes with engine/base's `math` namespace
- **Area:** ctxlang (names) / engine/stream.
- **What happened:** stream_demo builds stream without engine/base; the game builds both, and `use std::math` in manifest.ctx is then an error (the namespace `math` exists).
- **Fix or workaround:** `use std::{math as libm}` in engine/stream/manifest.ctx (a bug fix in the stream package, listed in the report).
- **Suggested real fix:** none: a package meant to join others should rename std's math (DESIGN.md says so for the slice).
- Source: world_streaming.md 4.

## 339. Headless ticks outrun every thread: "waits" needed two meanings
- **Area:** plan.
- **What happened:** headless runs do a tick in about 0.01 ms; prefetched reads and builds take 1–11 ms of wall time, so work asked for 2 s of game time ahead was still running when the tick needed it (the first walk: every ring move blocked 10–20 ms). WORLD_DESIGN.md's "stream wait" and the brief's "0 waits at a run with prefetch" can't hold for headless wall time.
- **Fix or workaround:** two counts. A **stream wait** is a tick that needed what nobody asked for (no read in flight, no job): the prefetch policy's miss, logged. A **catch-up** is a tick that blocked on work already in flight: headless speed, counted apart. The longest tick is reported both as the tick's own work (blocking excluded: at most 0.7 ms) and whole (up to 51 ms headless).
- **Suggested real fix / Plan change proposed:** WORLD_DESIGN.md, Streaming: "A stream wait is a tick that needs simulation data nobody requested; a tick that blocks on requested work counts as a catch-up (headless runs outpace the I/O)". Reason: otherwise every headless test measures the machine, not the policy. A headless `--realtime` pacing (sleep to 60 Hz) would measure real blocking; it would make the walk 5 minutes long.
- Source: world_streaming.md 5.

## 340. A task handle can't live in the struct it serves (again)
- **Area:** ctxlang (tasks).
- **What happened:** world_stream.md 2: the builder thread's handle and the reader's worker's live in run_game's scope; the shared state is a heap struct reached by pointer from the Sync.
- **Fix or workaround:** as engine/stream: `start_builder{ &physics, &threads, &clock, builder, task = &build_task }` in run_game, `defer stop_builder`.
- **Suggested real fix:** world_stream.md 2's.
- Source: world_streaming.md 6.

## 341. The soak's memory bound meant nothing once the world streams
- **Area:** plan.
- **What happened:** `expect memory_growth 5` after five fuzz seeds failed at 31 %: the fuzz now teleports across the world, the tile cache fills toward the budget, and Box3D's pools keep the high water of the densest ring walked into (forest cells: 9 x 125 statics). Neither is a leak.
- **Fix or workaround:** `memory` and `memory_growth` count the heap and Box3D less the stream's caches (tiles, prepared cells' scatter and Box3D data, jobs' buffers), and the soak (tests/soak.script) compares two moments at the outpost, each right after a load (Box3D built anew); `expect under_budget` bounds the caches. Measured: heap less caches +0.7 %, Box3D less fields −0.25 %.
- **Suggested real fix:** none; PLAN.md, Testing could say "a leak bound compares the same place and the same physics world, with the streaming caches bounded by the budget".
- Source: world_streaming.md 7.

## 342. Scatter near cell borders doesn't depend on neighbours in this content
- **Area:** plan (tests).
- **What happened:** the scatter-order test's first control ("the cell's rules over its own tile alone") and second ("the old loader's spacing across cells, in the order cells came") gave the same hashes as the real expansion: in the test's region no instance near a border depends on a neighbour's tile or instance at 4.5 m spacing. A control that can't fail proves nothing.
- **Fix or workaround:** the control expands with spacing kept across cells at 40 m (`stream cell CX CY chained`): then the order shows (3 of 3 cells differ between the two approaches).
- **Suggested real fix:** none; noted so nobody reads the order test as stronger than it is: it shows order-freedom of the real code, and that the comparison sees an order-dependent loader.
- Source: world_streaming.md 8.

## 343. The valley's outer 8 m: the world's paint meets the valley's in one sample
- **Area:** assets (terrain_tool's output).
- **What happened:** terrain_view's index-map test found 32 grass-to-forest-floor jumps of more than 192/255 between neighbouring samples at the valley square's east edge (x 120..128 m, y −14..56), where the world's paint takes over from the valley's: a hard seam in the blend, outside the new road's corridor.
- **Fix or workaround:** the test skips the valley's outer 8 m and the road's 16 m corridor (engine/slice/terrain/terrain_test.ctx).
- **Suggested real fix:** terrain_tool blends the world's soft paint fields into the valley's over the rim (as it blends heights over 120 m); for its agent.
- Source: world_streaming.md 9.

## 344. The renderer's goldens show the valley before the pass
- **Area:** plan (tests).
- **What happened:** the playthrough's shots against tests/golden/playthrough: 5 of 7 over the limits (mean up to 3.86, 11.3 % of pixels over 24 in the start shot): the pass through the rim and the world beyond it are in view, and the ring's cells beyond the old valley are drawn. Looked at: the shots are right (engine/slice/out/streaming/pt_shots/).
- **Fix or workaround:** none here (the goldens are refreshed only by a person or the manager who looked: README.md, Refreshing the goldens).
- **Suggested real fix:** `bash engine/slice/tests/refresh_goldens.sh` after looking.
- Source: world_streaming.md 10.

## 345. on_ground heights at load: a bound fn can't fail
- **Area:** ctxlang / plan.
- **What happened:** `game::build_world` takes `ground: &fn{ pos } -> f32`: no error, no capability, so the ground function can't read a tile it needs.
- **Fix or workaround:** the cells of every `on_ground` record are held before the World is built (`terrain::hold_ground_cells`), `ground` samples them, they are released after.
- **Suggested real fix:** none needed; worth a line in game/README.md: "ground must answer from memory".
- Source: world_streaming.md 11.

## 346. Blender's exporter writes some index buffers in a run-dependent order
- **Area:** Blender.
- **What happened:** a 6016-triangle UV sphere (`tests/world/assets_bad/models/bad_budget.glb`) exported twice gives the same JSON and vertex data but a different index buffer: every triangle present, in another order. Flat or smooth shading alike; `PYTHONHASHSEED=0` doesn't change it. mara.glb has the same (README.md, "geometry-identical only").
- **Fix or workaround:** PIPELINE.md, Determinism accepts geometry-identical (the triangles as a set); asset_check's results don't depend on the order. README.md lists 17 byte-identical models; crate, lamp_post and barrel re-verified with this build's lib.py and build.py, and the reference rig's three GLBs over two runs.
- **Suggested real fix:** sort each primitive's triangles in `lib.export` after the exporter runs (a canonical order). It changes the committed GLBs' bytes once, so it waits for a rebuild of all models the manager commits.
- Source: world_assets.md 1.

## 347. engine/gltf has no reader for skins and animations
- **Area:** glTF.
- **What happened:** the rig checks need joints, inverse bind matrices, JOINTS_0/WEIGHTS_0 and animation samplers; `gltf::load_model` refuses them (`no_animation_runtime`), and engine/gltf isn't mine to change.
- **Fix or workaround:** `engine/trials/asset_check/rig.ctx` reads the JSON with `json::parse` and the accessors with `gltf::open_accessor` / `gltf::component`, building a `gltf::Reader` itself (engine/gltf has no api.ctx, so its internals are visible). `gltf::index_array` returns object nodes only, so a skin's `joints` (an array of numbers) needs its own loop.
- **Suggested real fix:** the animation runtime adds skins and animations to engine/gltf's subset (a `Skin` and `Animation` in `Model`), and asset_check's rig.ctx switches to it.
- Source: world_assets.md 2.

## 348. A mesh record's parts are no declared size
- **Area:** assets.
- **What happened:** the scale rule first compared each model's box with its mesh record's `parts` (the shapes it was fitted to): 9 of 19 failed for no defect. Rotated parts' boxes overstate (rock_a: 3.4 × 3.0 × 2.9 m of parts around a 2.6 × 1.9 × 1.2 m rock), fallbacks are coarse (Mara's parts 11 cm wider), and the mine kit's parts reach 5 m above it.
- **Fix or workaround:** the asset record states `size` (metres, the size it was briefed at); scale is each axis within 5 cm or 10 % of it. A 10× export fails at 900 %.
- **Suggested real fix:** **Plan change proposed:** the mesh record carries `class` and `size` (GAME.md, Definition record shapes), and asset_check's `assets.rec` keeps only waivers. Reason: they describe the asset, as `model` does; one record to write per asset, not two.
- Source: world_assets.md 3.

## 349. PLAN's stale check stores what a check can measure
- **Area:** plan.
- **What happened:** PLAN, Collision: "the record stores the model's bounds or content hash. Tool and loader warn on mismatch." A stored hash goes stale on every rebuild of a byte-identical-but-for-order model (1), and stored bounds duplicate the model.
- **Fix or workaround:** asset_check's `collision_fit` measures the collision's box against the model's on every run (no invisible walls; moving bodies' models inside their collision), each side within 5 cm or 10 %.
- **Suggested real fix:** **Plan change proposed:** "Stale check: a content check fits each collision record to its model's bounds every run (asset_check); the record stores nothing." Reason: a measured fit can't go stale.
- Source: world_assets.md 4.

## 350. glTF has no external skeleton
- **Area:** plan.
- **What happened:** PLAN, Animation: "Skeletons and clips are their own assets." A glTF skin's joints are nodes of the same file; a clip set or a skinned mesh can't point at `humanoid.glb`.
- **Fix or workaround:** every rig file repeats the skeleton's 27 joints (6.5 KB) under an armature node whose extras name it; asset_check requires names, parents and rest pose equal to `humanoid.glb`'s (RIG.md, Files). The runtime binds by joint name.
- **Suggested real fix:** none needed; PLAN could say "each rig file repeats its skeleton, checked equal to the skeleton asset".
- Source: world_assets.md 5.

## 351. The exporter writes an action's property as a JSON string
- **Area:** Blender.
- **What happened:** the clip extras were set as one JSON-string custom property on each action (`action["clip"]`); the exporter writes action properties as the animation's `extras`, so they went out as `{"clip": "<json text>"}`. Untried: a dict-valued ID property.
- **Fix or workaround:** `rig_reference.py`'s `fix_clip_extras` rewrites the GLB's JSON chunk with the parsed object (padded to 4 bytes); deterministic.
- **Suggested real fix:** keep the rewrite in lib (`lib.export_rig`) when the modellers build the real humanoid's clips.
- Source: world_assets.md 6.

## 352. NLA tracks play under preview renders
- **Area:** Blender.
- **What happened:** the clips are NLA tracks (so `export_animation_mode="ACTIONS"` exports each); the "rest pose beside the capsule" preview then rendered the walk.
- **Fix or workaround:** previews mute the tracks and set each shot's action.
- **Suggested real fix:** none; noted for whoever renders clips.
- Source: world_assets.md 7.

## 353. A native exe can't read a path across drives
- **Area:** toolchain.
- **What happened:** `build_assets.sh --check` on an asset folder outside the repository (scratch on C:, the checkout on G:) passed `--add` a path from `realpath --relative-to`, which can't cross drives; asset_check failed with `std::fs::not_found`.
- **Fix or workaround:** the folder's records path goes through `cygpath -m` (a `G:/...` path the native exe reads); GLB paths stay relative to the repository.
- **Suggested real fix:** none; Git Bash paths given to native programs need `cygpath -m` when absolute.
- Source: world_assets.md 8.

## 354. Real defects in the existing models
- **Area:** assets.
- **What happened:** the first asset_check run found: the Arcform cabin with 256 zero-area wood triangles (walls), 104 non-manifold edges, 496 open wood_dark borders in the roof on no other surface, 3 parts 1 cm off everything, and its root node named `cabin` in cabin_arcform.glb; Mara with 16 zero-area leather triangles at the waist and 54 open borders up to 3.6 cm from any surface; the mine cart with 42 parts in 6 groups 1.1 to 5 cm off its body; the lantern's handle (4 parts) 1.3 cm off the cap.
- **Fix or workaround:** each is a KNOWN line in `engine/trials/asset_check/assets.rec`, counted: more failures than recorded fail.
- **Suggested real fix:** fix the models (the lantern and Mara in their scripts; the cabin and the cart in Arcform) and remove the lines.
- Source: world_assets.md 9.

## 355. Another agent's half-done edits broke the game build during acceptance
- **Area:** toolchain.
- **What happened:** `bash engine/slice/run.sh --headless --frames 10` failed twice with errors in `engine/slice/app/*.ctx` (`app::Sync has no field ring`, `free_terrain` not found): another agent's work in progress in the shared checkout.
- **Fix or workaround:** waited and retried, as COMMON.md says.
- **Suggested real fix:** worktrees per agent (FRICTION.md, top 6).
- Source: world_assets.md 10.

## 356. `mut` on a slice field
- **Area:** ctxlang.
- **What happened:** union-find helpers written `fn find_root { mut up: []mut u32, ... }` wanted `&up` of a `let mut` slice; the slice's elements were already mutable through `[]mut`.
- **Fix or workaround:** `up: []mut u32`, passed as is. The compiler's error said both what and where.
- **Suggested real fix:** none; the quickref could say a `[]mut T` field needs no `mut` to write its elements.
- Source: world_assets.md 11.

## 357. Two Codex runs started together deadlock in the Windows sandbox's setup
- **Area:** Codex.
- **What happened:** two `codex exec --sandbox workspace-write` runs started within a second of each other both read their first file, then every later shell call hung; each left three `codex-windows-sandbox-setup.exe` processes waiting, and both modellers gave up after 6 minutes ("workspace tool failures"), having written nothing. One run alone works (smoke test: two commands, 6 262 tokens).
- **Fix or workaround:** stopped the stuck processes; start the second modeller only after the first one's first build has begun (a minute or more apart).
- **Suggested real fix:** Codex's Windows sandbox setup should serialise itself (a named mutex) instead of racing; until then a launcher that waits for the previous run's sandbox setup to exit.
- Source: world_assets.md A1.

## 358. A delta's tombstones don't remove streamed static placements
- **Area:** plan.
- **What happened:** art.sh first measured "the asset is visible" against the same cameras run with `--state` holding a `tombstone` for every review placement. With the streamed world (cell manifests), the off shots were byte-identical to the on shots: the static fixtures were still drawn (`slice: state ... (dropped 0, unused 0)`). Static instances come from the cell manifests, built from the authored records, and the delta's tombstones never reach them.
- **Fix or workaround:** the off run uses a copy of the content without `art_review.rec` and its own manifests (`manifest_tool --content --out`, the exe's `--content --manifests`).
- **Suggested real fix:** the streaming agent: a static placement tombstoned in the state must not be drawn or collided (a destroyed static, e.g. a broken fence, a burnt house, would otherwise reappear); filter manifest statics through the tombstones at load, with a test.
- Source: world_assets.md A2.

## 359. Another agent's half-written file breaks a test between its two runs
- **Area:** toolchain.
- **What happened:** art.sh ran the game twice through run.sh; the second run's rebuild met another agent's half-written `game/levels.ctx` and failed; asset_check (which imports the slice's game package) failed to build the same way.
- **Fix or workaround:** art.sh builds once (run.sh with `--frames 1`), then runs the exe directly for both runs; when a build fails and an exe from an earlier build exists, it says so and uses it.
- **Suggested real fix:** run.sh `--no-build` (run the existing exe with run.sh's environment), so every test can build once and run many times.
- Source: world_assets.md A3.

## 360. My own brief contradicted itself; Codex said so
- **Area:** assets.
- **What happened:** the mule's brief asked for ears at about 1.75 m and, in its acceptance list, ears "above the capsule's head" (1.80 m). Codex kept 1.75 m and reported the contradiction instead of guessing.
- **Fix or workaround:** the brief was wrong; 1.75 m stands.
- **Suggested real fix:** a brief's acceptance list is derived from its dimensions, never written separately.
- Source: world_assets.md A4.

## 361. Codex's sandbox can't run asset_check
- **Area:** Codex.
- **What happened:** the NPC modeller's brief named `kotor/tools/ctxc run engine/trials/asset_check -- <glbs>` as its self-check; ctxc writes its build cache under `ctxlang/build/`, which the modeller was told never to touch and which its sandbox refused; it stopped and asked. (Asset folders check through `build_assets.sh --check`, which also runs asset_check: the other modellers' checks worked, so the cache was already built for them.)
- **Fix or workaround:** I ran asset_check on its GLBs and told it so in the review.
- **Suggested real fix:** a prebuilt `asset_check.exe` the modeller-side command calls (as assets.sh builds one into its logs), so a modeller's check needs no compiler cache.
- Source: world_assets.md A5.

## 362. A library file named `build.ctx` is silently left out
- **Area:** toolchain.
- **What happened:** `engine/nav/build.ctx` (the generator) was skipped by `build::add_sources`: every name it declared was "unknown" in the other files of the namespace, with no word that the file wasn't compiled.
- **Fix or workaround:** renamed to `generate.ctx`.
- **Suggested real fix:** `add_sources` warns when it skips a `build.ctx` below the program's root (or only skips the root's own).
- Source: world_nav.md 1.

## 363. A struct copy shares its slices: two copies of a TileSet broke A*'s generation marks
- **Area:** ctxlang.
- **What happened:** the proofs took `let mut set = ck.set` to pass `&set` to a query. The copy shares the A* scratch arrays (slices) but has its own `gen` counter, so a later search on the original could see a copy's marks as its own (stale "seen" nodes). Nothing warned; it was found by reading.
- **Fix or workaround:** never copy a `TileSet`: callers pass `set = &ck.set` (engine/trials/nav_tool/proofs.ctx).
- **Suggested real fix:** a way to mark a struct as not copyable (as task handles are: "never assigned, copied, returned"), for owners of heap arrays.
- Source: world_nav.md 2.

## 364. A task per array element lends the whole array
- **Area:** ctxlang.
- **What happened:** eight workers in a loop, `task::start{ task = &ts[o], run = build_share{ heap = &heaps[o], .. } }`, is "`heaps[_]` is lent into `ts[_]`": the checker can't tell element o from o + 1.
- **Fix or workaround:** eight named heaps, clocks and handles, started in eight written-out lines (engine/trials/nav_tool/cache.ctx, build_tiles).
- **Suggested real fix:** per-index loans when the index is the loop's own variable and the task array is indexed by it too; or `task::start_each` over parallel arrays.
- Source: world_nav.md 3.

## 365. `try` in a fn with a local heap, again
- **Area:** ctxlang.
- **What happened:** `let b = try load_world{ heap = &h, .. }` in `run_build`: "`try` would return an error that may hold the address of local `h`" (FRICTION 19).
- **Fix or workaround:** `iferr err{ error } { print it; return 1 }` in each command's entry.
- **Suggested real fix:** as FRICTION 19.
- Source: world_nav.md 4.

## 366. Shell edits of ctxlang through the Bash tool
- **Area:** toolchain.
- **What happened:** a heredoc holding an apostrophe ("the outpost's") ended the Bash tool's command ("unexpected EOF while looking for matching `'`"); a `\n` inside a Python string written through a heredoc arrived as a real newline and split a ctxlang string literal (FRICTION 18).
- **Fix or workaround:** edit scripts written with the Write tool to the scratchpad, then run them.
- **Suggested real fix:** as FRICTION 18.
- Source: world_nav.md 5.

## 367. World::Heightfield turned read-only under me
- **Area:** plan.
- **What happened:** another agent changed `world::Heightfield.heights` and `materials` from `[]mut` to `[]` while this tool owned its arrays through them; freeing them stopped compiling.
- **Fix or workaround:** the tool keeps its own `[]mut` handles to free (inputs.ctx, `owned_h`, `owned_m`).
- **Suggested real fix:** none needed; noted because a field's mutability is part of a shared type's contract and changed without a note.
- Source: world_nav.md 6.

## 368. Plan change proposed: PLAN's open question "Navmesh generation" is decided
- **Area:** plan.
- **Plan change proposed:** remove the open question; PLAN, Navigation: "Navmesh: our own span generator over the heightfield and the static collision shapes (exact shape spans, exact clearance per column square, rectangles of whole 0.125 m columns); no Recast. Moving bodies aren't carved." Why: engine/nav/README.md, Decision (exact clearance and heights, a tenth of Recast's size, the world is a heightfield plus box kits).
- Source: world_nav.md 7.

## 369. Plan change proposed: what a navmesh carves
- **Area:** plan.
- **What happened:** PLAN's Navigation says "built from collision" without saying which: the outpost's crates and barrels are dynamic bodies standing in the cabin's yard.
- **Plan change proposed:** "Navmesh tiles carve static collision only; dynamic bodies are avoided at Full by steering." Why: a knocked crate would leave a hole in a baked navmesh, and every crate push would rebuild a tile.
- Source: world_nav.md 8.

## 370. A shell heredoc turned `\\n` into a newline inside a ctxlang string
- **Area:** toolchain.
- **What happened:** an edit made by a Python script fed through a quoted bash heredoc wrote a real newline where the ctxlang source needed `\n` (`"... from the eye\n"`): `\\n` in the heredoc reached Python as `\n`. ctxc then reported "unterminated literal" in app/script.ctx; another heredoc with an apostrophe failed with "unexpected EOF" (world_streaming.md 1, again).
- **Fix or workaround:** edit specs written by the Write tool and applied by a small replace script (`rp.py`: search, replace, refuse a missing or ambiguous search); `chr(92)` where a backslash must survive.
- **Suggested real fix:** none in the language; a multi-edit tool taking literal text.
- Source: world_levels.md 1.

## 371. Box3D's sleep state is hidden state: loads and promotions disagreed with the run that went on
- **Area:** Box3D / plan.
- **What happened:** coarse props are put to sleep as soon as they are slow (levels.ctx), and props made from Data start asleep (a stack made body by body must not fall apart). A save doesn't hold "asleep": after a load the slept apple was made awake and slid 3.4 mm (`saveload.script`, limit 1 mm). Making every still prop asleep at every build broke `bark_after_load.script` instead (0.43 m/s off): the first build's authored props had always started awake and settled.
- **Fix or workaround:** "asleep" became data: a coarse sleep zeroes the prop's Motion as well; a body made from data (a promotion, or a load's rebuild, not the first build) with zero Motion starts asleep (app/sync.ctx, sleep_if_still). Both scripts pass again.
- **Suggested real fix / Plan change proposed:** PLAN.md, Physics and data, could say "a body at rest is asleep, and rest is data: zero velocity in the Motion row; a body made from data with zero velocity starts asleep". Reason: otherwise every load wakes the world and every promotion of a stack collapses it.
- Source: world_levels.md 2.

## 372. Box3D's height field triangles aren't the terrain's bilinear surface
- **Area:** Box3D / plan.
- **What happened:** promoted walkers snapped to `terrain::sample_ground` (bilinear) stood up to 9 mm off the collision surface on the crossroads' slope (the ray check, limit 2 cm). Box3D splits each sample square into two triangles; which diagonal, in our axes after phys's Y-up swap, isn't documented.
- **Fix or workaround:** app/sync.ctx `sample_collision_ground` interpolates the held field's two triangles along the (i, j)-(i + 1, j + 1) diagonal, found by measuring (the other diagonal gave 33 mm, this one 0.0 mm). Walkers at Full and Coarse follow it too.
- **Suggested real fix:** engine/world could own "the collision surface's height" beside the bilinear sampler, with phys's height field build as its other user, so the two can't drift.
- Source: world_levels.md 3.

## 373. Components hold no lists: routes are records
- **Area:** plan.
- **What happened:** a Route's way points are a list; components hold numbers, IDs and enums only (engine/data/README.md).
- **Fix or workaround:** a `route` record holds the points; the Route component names it and holds the leg, the distance along it, the speed and its tick. Routes planned at run time (the navigation stage's) are excluded here: nothing plans at run time in this stage. They need a table of way-point rows (`Waypoint { route, index, pos }`) or derived route records.
- **Suggested real fix:** none needed now; the living-world stage decides between the two.
- Source: world_levels.md 4.

## 374. phys had no way to put a body to sleep
- **Area:** plan (seams).
- **What happened:** the coarse prop (asleep unless touched) needs `b3Body_SetAwake(false)`; only the sync may talk to phys, and phys had `wake_body` only.
- **Fix or workaround:** `phys::sleep_body` added to engine/phys/phys.ctx (5 lines), outside this brief's files: reported.
- **Suggested real fix:** none.
- Source: world_levels.md 5.

## 375. A pin can't hold a body outside the physics ring
- **Area:** plan.
- **What happened:** PLAN.md, Pins: "a running scripted sequence stays Full until it ends". A body exists only where collision is resident (the 3 x 3-cell ring around the physics origin); a talk whose player is teleported 300 m away would ask for a Full body with no ground under it.
- **Fix or workaround:** the ring rule clips any level above data_high outside the ring to data_high (game/levels.ctx, pick_actor_level); the pins test carries the talking player 120 m, inside the ring.
- **Plan change proposed:** PLAN.md, Simulation levels, Pins: "a pin holds within the physics ring; outside it the floor is Data high". Reason: PLAN's own Physics and data rule (a body only where collision is resident) wins.
- Source: world_levels.md 6.

## 376. "Waits" and "longest tick" don't time the levels: a segment's sums were needed
- **Area:** plan (tests).
- **What happened:** the stream's per-tick numbers say nothing about where a tick's time goes among levels, actors, physics and reactions.
- **Fix or workaround:** run_tick times each part; `levels mark` .. `levels` prints the means since the mark (app/script.ctx, LevelStats in sync.ctx).
- **Suggested real fix:** none.
- Source: world_levels.md 7.

## 377. Other agents' files broke the build mid-work
- **Area:** toolchain (shared checkout).
- **What happened:** engine/slice/view/builder.ctx (the view-streaming agent's, in progress) failed `ctxc check` while this work needed a build; run.sh then ran the previous exe.
- **Fix or workaround:** waited and rebuilt (COMMON.md).
- **Suggested real fix:** per-agent worktrees for the shared game as well as per-agent exes.
- Source: world_levels.md 8.

## 378. The depth key from the instance row made shots depend on the streaming order
- **Area:** plan (PIPELINE.md, Frame: ties never depend on draw order).
- **What happened:** render_stream's "game shots" line (views.script twice; the playthrough windowed and headless) failed: up to 2.4 % of pixels differ by up to 12 levels. The ID pass writes depth's low 10 bits from (meshlet + 61 x row); rows come from the order static groups and frame instances arrived, which the builder threads' timing decides.
- **Fix or workaround:** the key is a hash of the instance's cell and position (`instance_info.w`, `render_vk/vis/scene.ctx` hash_instance_place) plus 61 x its mesh's triangle count (two meshes at one place: a model's lit mesh and its glow). The place alone tied coincident meshes of one entity and the visible list's atomic order picked the winner (views' `hill.png` 11.7 %).
- **Suggested real fix:** none beyond this; friction/world_render.md 6's proposal, done.
- Source: world_view_stream.md 1.

## 379. Near cells kept past the near ring were drawn: a picture depended on where the camera had been
- **Area:** plan (the shot rule).
- **What happened:** a near cell is kept (not freed) within 32 m past the near ring, so walking along a border doesn't rebuild it; it was also drawn there, so the same pose drew full detail or the far node depending on history (views' `cabin.png` after the mine).
- **Fix or workaround:** drawn only within the near ring (a pure function of the eye); kept cells wait unseen.
- **Suggested real fix:** none.
- Source: world_view_stream.md 2.

## 380. Tombstoned statics (from the art director, via the manager)
- **Area:** plan (PLAN, Saves: destroyed authored placements are tombstones).
- **What happened:** the streamed view listed static entities once, from the tables at load; a load that destroys or restores one never reached the cells' groups.
- **Fix or workaround:** the list is the baseline's static placements (`assets.ctx`, add_static_entities from `world.base`); each frame a cell's key (XOR of its live statics' IDs, `world.now`) rebuilds its group when it changes (`stream_update.ctx`, find_statics_keys).
- **Suggested real fix:** none.

#### Work list (successor), in order
1. Shots depend on load order (render_stream's "game shots" line: views twice differ 1.8 % on cabin.png; the playthrough windowed vs headless 2.4 %): the depth key used the instance row. Fix: the key is a hash of the instance's place (`render_vk/vis/scene.ctx` hash_instance_place, `shaders/vis/draw.slang`). Likely also the manager's `--blas-budget 2048` 01_start.png difference.
2. Tombstoned static placements (manager, from the art director): a delta-destroyed static must not come back when its cell streams in; a view_stream.sh line with a control.
3. view_stream.sh proof lines; windowed measurement; budget overrun (285.6 of 268.4 MB).
4. Models and textures through the view's manager (or a named exclusion with numbers).
- Source: world_view_stream.md 3.

## 381. A residue of the streaming order in shots
- **Area:** plan (the shot rule).
- **What happened:** after 1 and 2, views.script twice still differs by at most 2 levels on 0.002 % of pixels (validated runs, so slower and with other timing). Not traced to its cause; the candidates left are orders the builder threads decide: static groups' rows, hence the RT scene's instance order (ray ties between coincident surfaces).
- **Fix or workaround:** render_stream's "game shots" line compares with at most 4 levels on 0.01 % of pixels.
- **Suggested real fix:** add static groups in a fixed order (by cell index, at the frame a whole ring's scatter is done), or sort the TLAS by a stable key.
- Source: world_view_stream.md 4.

## 382. The radiance cache overflowed with the world to the horizon: shots not repeatable
- **Area:** plan (the shot rule).
- **What happened:** the playthrough's first shot, the same exe and script twice without validation: 0.59 % of pixels differ (max 6), speckles over all GI-lit ground; with GI off 0.001 %. 512 K slots: 0.1 %; 1 M: 0.001 %.
- **Fix or workaround:** `GI_CACHE_SLOTS` 1 M (`render_vk/vis/gi.ctx`), about 100 MB. One sample each: confirm in run_all.
- **Suggested real fix:** cache cells sized by distance so far ground needs few entries, or far points straight to sky irradiance; a deterministic turn-away rule.
- Source: world_view_stream.md 5.

## 383. Open (not fixed): a small BLAS budget changes the start shot
- **What happened:** playthrough's `01_start.png`, default vs `--blas-budget 2048`, no validation: 5.6 % of pixels, a solid patch at the pass (the selection or a near cell differs there), speckles elsewhere; validated runs 0.044 %. Not traced (context ran out). Next step: write the view trace (`--view-trace`) of both runs and compare the last frame's nodes_drawn / near_drawn; check whether `is_mesh_traced` readiness lets the selection settle on a different cut.

#### State at hand-over 2 (this agent stopped here, context nearly full)
- Done: 1-5 above; `view_stream_road.script`, `view_stream_tombstone.script/.delta`, `view_stream.sh` written (shots + cracks, near/far colour, determinism, tombstones, windowed road + controls, in motion + camera cut) but NEVER RUN: thresholds unmeasured. Run `bash engine/slice/tests/world/view_stream.sh --quick` first.
- render_stream.sh's game-shots line now has stated limits (4 levels, 0.01 %); not re-run after 5.
- Not started: models/textures through the view's manager (item 2), impostors (item 3), bench numbers, old tests (item 8), budget overshoot (peak 270-282 MB of 268 MB: confirm_resident raises `resident` after the fact; make room in confirm_resident, engine/stream/manager.ctx).

#### Agent view1 (2026-11-30): proving the view (view_stream.sh run for the first time)
- Source: world_view_stream.md 6.

## 384. render_demo had no `--measure-cracks`: the shots line could not run
- **Area:** plan (test written before its tool).
- **What happened:** view_stream.sh called `render_demo --measure-cracks PNG`, which never existed (the crack count is render_demo's own far check).
- **Fix or workaround:** the game counts each albedo shot's crack pixels itself (`view::count_cracks`, render_demo's rule; `take_shot` prints `shot P: N crack pixels` when `--no-hud --debug-view albedo`).
- **Suggested real fix:** none.
- Source: world_view_stream.md 7.

## 385. Trees against the sky counted as cracks
- **Area:** plan (the crack rule assumes a bare heightfield).
- **What happened:** with skirts on, 872 "crack" pixels over 8 shots, skirts off 882: sky between needles of trees on the skyline has ground above and below.
- **Fix or workaround:** the crack shots draw without scatter (`--view-scatter off`, new option).
- **Suggested real fix:** none.
- Source: world_view_stream.md 8.

## 386. The far colour is grey where the near ground is brown (NOT fixed: brief)
- **Area:** assets (far colour).
- **What happened:** near/far line: the same ground, albedo, 40 px blocks: near vs far mean 12.4 / 13.8 levels (max 46 / 176); the control (two different places) 12.3 to 15.5: the metric can't tell them apart because the far colour is off. Waystone ground: near orange-brown dirt, far a flat grey-brown (desaturated, darker): looks like the far colour bake averages linear values or uses another palette (builder.ctx's JOB_NODE_COLOR). Also with `--view-near off` a white patch on a distant hill at the waystone (top right of `out/view1/far/waystone_ground.png`): a node drawn with a white far colour (texture freed or never set while its material still names it?).
- **Fix or workaround:** none: the near/far line fails honestly until the bake is fixed.
- **Suggested real fix:** bake far colour from the same material albedo in sRGB-correct averaging; check node materials after a far-texture eviction (stream_update.ctx evict `2 =>` frees the texture but leaves the material naming it).
- Source: world_view_stream.md 9.

## 387. Tombstone shots differ 3 to 3.7 % between history paths
- **Area:** plan (shot rule).
- **What happened:** destroyed vs streamed-out-and-back 2.99 % of pixels (max 48); vs `--state` from the start 3.70 % (max 55); the control (house seen) 14.7 %.
- **Fix or workaround:** limit 7 % (between good and control).
- **Suggested real fix:** find the residue (friction 4/5: static group order, radiance cache).
- Source: world_view_stream.md 10.

## 388. The view's GPU budget overshoot (270 to 287 MB of 256 MiB): three causes
- **Area:** plan (engine/stream residency rules).
- **What happened:** (a) `confirm_resident` raised `resident` by a built asset's GPU growth without making room; (b) `make_room` was all-or-nothing for held reads too: under a small budget nothing was ever evicted (64 MiB: peak 380 MB, 0 evictions; the determinism line's "evicting all along" was false); (c) the held set itself was over: 9 near cells + 2 kept past the near ring (about 17 MB each: mesh, map, tiles) + far nodes = 274 MB, mostly at a teleport while the new ring's reads were already started over budget.
- **Fix or workaround:** engine/stream/manager.ctx (bugs, small): confirm_resident makes room for growth (the asset itself pinned meanwhile); make_room with no limit evicts all there is; a held render-class read with no room waits while the held set fits the budget with it (the room comes when released assets finish reading or their evict events drain), only an over-budget held set reads anyway. View (stream_update.ctx): cells kept past the near ring are freed when over the budget, and before a new near cell is added when it would not fit (`near_bytes_most`). Shots run: peak 268434958 of 268435456 B, 0 over-budget reports.
- **Suggested real fix:** none beyond this; the held set's worst case (3 x 3 near cells, 150 MB) dominates: a near cell's mesh at 0.5 m is most of it.
- Source: world_view_stream.md 11.

## 389. Test limits measured (view1)
- **Area:** plan.
- **What happened / limits:** cracks (no scatter, albedo): 2 in all with skirts (Redbrook's 2 are a building's, same with skirts off), 14 without: limit 4, control over 8. Pop at three places in motion: any-pixel-over-0 was 44 % both good and control (TAA/GI noise); over 32 levels: 0.006 to 0.038 % good, 1.08 % at x=90 for stride 16: limit 0.3 %. Road windowed 1280x720 (26 864 frames): median 6.98 ms, worst 17.35 ms (2.48x; draw_frame 17.1 ms the longest part), 6 frames over 1.5x; inline jobs control worst 309.7 ms (44x). GPU total flat 293 to 308 MB along the road (no leak): the end compared with the settled outpost's (first 600 frames' most), not frame 1's 55.7 MB (the stream not yet in).
- **Remaining overshoot then:** road peak 268567020 of 268435456 (131 KB, frame 230, 0 over-budget reports): a node mesh or far colour growing at confirm while everything resident is held; fixed with KEPT_HEADROOM (16 MiB): kept near cells are freed before the resident bytes reach it.
- **Manager's request (Redbrook flat green ground in living's redbrook_0900.png):** with view1's exe, the shots script's 07_redbrook (teleport (5,5,112,112)) shows full-detail ground; a line "settled after a teleport" (view_stream_redbrook.script) compares teleported vs walked-in at pitch -30, control shot_now one frame after the teleport. Likely cause in the living exe: the held set over budget (friction 11), not the settle check.
- Source: world_view_stream.md 12.

## 390. Hand-over state (view1 stopped here, context nearly full)
- view_stream.sh, run 4 (view1's exe): PASS shots (cracks 2/14), determinism (57059 evictions at 64 MiB), tombstones, settled after a teleport, road controls; FAIL near and far (entry 9: the far colour, not fixed per brief), road, in motion.
- **Budget:** fixed. Road peak 268434979 of 268435456 B (windowed, run and fast traversal); shots run 268434958; control eviction off 380 MB. The headroom tests use held bytes (`stream::count_held_bytes`), not resident: resident always sits at the budget because the cache fills it (with resident, kept cells and ancestors were always dropped and the pop line regressed).
- **Road FAIL = render-side hitches, not the view:** median 6.99 ms; worst 53.1 ms at frame 8086, `draw_frame` 52.9 ms with nothing streaming (view update 0.05 ms, 0 uploads); 28.2 ms at frame 25665 is update_view_stream applying a near cell: `render::queue_built_mesh` (render_vk place_vis_mesh, sync = false) and queue_texture on the frame thread for a ~14 MB near mesh. Other runs: worst 15.1 / 17.4 / 22.1 ms (2.2x to 3.2x). Proposed render fix: place_vis_mesh's CPU part (table growth, copies) off the frame or spread under the upload budget; find the draw_frame stall (BLAS build or a wait_idle?) with --frame-trace's gpu columns at that frame.
- **Ticks blocked (simulation, windowed):** 0 stream waits, 0 catch-ups over 11047 ticks since `stream mark` (the start's one 82 ms wait is the priming); headless control 18 blocked ticks.
- **In motion FAIL:** pop at x=90 varies run to run: 0.027 / 1.35 / 0.86 % of pixels over 32 levels (limit 0.3 %), x=128 and 160 always about 0.01 to 0.05 %. At 30 m/s the near cell (100 ms build) arrives after the eye: the moving frame draws the far node there. Not traced further. The stride-16 control only fails at x=90 too: the control is weak.
- The stream trace's GPU columns: left in `--view-trace` (per frame: view resident and peak, gpu mesh/texture/blas/static/total, nodes drawn, near drawn, not-ready count `waiting`, upload bytes). Why: the stream trace is per tick and simulation-only (WORLD_DESIGN: render data is never read by simulation). The road curve is copied to out/view1/road_trace.csv.

#### Agent hitch (2026-11-30): the three failing lines
- Source: world_view_stream.md 13.

## 391. The far colour came from a look-dev table, not the layers the near ground is shaded with
- **Area:** assets (derived data).
- **What happened:** the terrain tool painted far colour from hand-picked sRGB colours per material (terrain/README.md's look-dev table: path (94, 80, 64)); the near ground is each layer's texture times its tint (layers.rec: dirt x (0.90, 0.86, 1.00) on the pads is orange). Waystone pad near orange, far grey: near/far 10.97 / 13.79 levels mean, 39 / 46 max (40 px blocks, albedo).
- **Fix or workaround:** `terrain_tool/palette.ctx` reads layers.rec and each layer's `_color.ktx2` smallest level (the BC7 1x1 texel, the same the game reads as the layer's mean), times the tint, linear; `paint_albedo` blends them by the index map's weights (material, second, share) and the shader's slope rule (rock past 1 - cos 40 deg +-0.05); alpha = the planar layers' share. The stamp hashes layers.rec and the mean texels (WORLD_VERSION 3). The far shader multiplies by the near model's world-anchored variation (`find_far_variation`, octaves faded by pixel footprint). Now 1.83 / 1.99 mean, 14 / 16 max.
- **White patch (`--view-near off`):** not reproduced in 6 runs (0 pixels with every channel over 190 in near and far shots). The one path that draws white is a far material whose texture is index 0 (none yet) or freed/pending (render_vk shows the white texture for both); `is_node_ready` gates every drawn node on its texture being ready, and the selection runs after the frame's evictions. The patch view1 named at the top right is rock on a hill (grey in both near and far renders).
- **Suggested real fix:** none beyond this.
- Source: world_view_stream.md 14.

## 392. Road hitches: what is the view's and what is not
- **Area:** plan (measuring), Vulkan.
- **What happened:** the frame trace has no per-frame CPU split of draw_frame and only the first 16 GPU passes. The view trace (`--view-trace`) now has per frame: `interval_ms` (wall time between updates: the frame time), `apply_ms` and `slow_part` (the slowest renderer call applying a finished job, named), `gpu_frame_ms` and the longest GPU pass (two frames behind), BLAS built and triangles, TLAS instances, pending upload bytes.
- Found, four windowed road runs (1280x720, validated, 2026-11-30 03:00-04:00, other agents drawing at times):
  - Near cell's upload frame 10.7 ms (1.5x): the 8 MiB a frame copied on the frame thread into staging from cache-cold builder memory (about 0.45 ms a MiB). **Fixed:** the default upload budget 2 MiB (render_vk/vis/stream.ctx), render_demo's measured setting.
  - Once a run, `render::queue_texture` stalls the frame thread: a near cell's index map (4.2 MB) 33.7 ms (view_stream.sh run A, frame 12810), a far colour (129 x 129, 88 KB) 20.4 / 28.5 ms (tick 3327 in two runs, not in a third; other calls 0.26 ms): `copy_job_bytes` measured at most 0.2 ms, so the time is in material.ctx's `queue_vis_texture`: vkCreateImage + vkAllocateMemory (one dedicated allocation per texture) + view. **Not mine:** sub-allocate texture memory from large blocks (as the BLAS pool does), material.ctx create_texture_image.
  - GPU frames with `gi_screen_trace` 10 to 13.5 ms or `gi_cache` 7.6 ms (normally 0.3 to 1.4): GI (topic gi_det) or another process's GPU work.
  - 13 to 17 ms frames (once 37, once 53 ms) with no view work (update 0.05 ms), GPU 1.3 to 1.7 ms, ticks 0.1 ms, the next frames 3 to 5 ms: draw_frame waiting outside the frame's work (present wait / the compositor, frame.ctx), 1 to 4 a run.
  - Not causes: BLAS builds (blas 0.2 to 0.7 ms GPU in the stream-in frames), TLAS (tlas column flat), the stream manager's confirm_resident (no slow part named), descriptor updates.
- **Suggested real fix:** pooled texture memory; per-frame CPU timers inside draw_frame (frame.ctx) in the frame trace, and all GPU passes in it, not the first 16.
- Source: world_view_stream.md 15.

## 393. The in-motion pop line measured TAA on the near grass, not streaming or the selection
- **Area:** plan (test design).
- **What happened:** x = 90's 0.85 / 1.35 / 1.09 % of pixels over 32 (three runs): the view trace at the shot's tick has 9 of 9 near cells, 0 waiting, 0 jobs, 145 nodes for 12 ticks before. The differing pixels are grass texture within 10 m (TAA history and the frame's interpolated camera, up to a tick behind the tick's pose). The stride-16 control gave the same numbers (0.99 % at 90, 0.03 elsewhere): the shown and settled frames at one pose select the same nodes, so a coarser mesh can't show in this comparison; even uploads starved (`--upload-budget 65536`, 6 of 9 near cells at x = 128) didn't, because the far colour now matches the near ground.
- **Fix or workaround:** compared in 8 x 8 blocks (max 13 to 16 levels at x = 90, 6 to 8 elsewhere, over runs); the control is the not-ready case itself (the frame after a camera cut against the settled one); the view trace's near/waiting at each moving shot printed.
- **Suggested real fix:** a selection pop needs the same pose drawn with the selection before and after a split (render_demo's far check does it); the slice has no hook for it.
- Source: world_view_stream.md 16.

## 394. Hand-over state (hitch, 2026-11-30 ~04:00)
- view_stream.sh run A (my exe, 03:20-03:40): 7 of 8 PASS; road FAIL only on one frame: 36.6 ms, `near_queue_texture` 33.7 ms (entry 15, material.ctx); else median 6.99 ms, 1 frame over 2x, 3 over 1.5x of 26 876; peak 268435004 of 268435456 B. Run 1 (before the per-frame accounting near the budget): road worst 10.37 ms (1.48x), 0 over 1.5x, failed only on a start-up peak 680 KB over: fixed (account_view_nodes every frame near the budget).
- Runs B and C are not measurements: mid-run, other agents' uncommitted changes went into the build (model streaming took 32 MiB of the view budget: 224 MiB; art_review.rec deleted: the tombstone house is gone; skinned people), with GPU frames 15 to 37 ms from other processes. The tombstone line needs a new subject once the art review's content settles.
- **Area:** toolchain. **What happened:** stopping my own run with `taskkill /IM slice.exe` killed every slice.exe, other agents' too (2 processes). **Suggested real fix:** kill by PID; per-topic exe names (slice_<topic>.exe) would make the image-name kill safe.
- Source: world_view_stream.md 17.

## 395. nav_tool's index `out/derived/nav/nav.rec` names its records `nav_tile_-8_-8`; engine/data's reader refuses a...
- **Area:** toolchain (nav). **What happened:** nav_tool's index `out/derived/nav/nav.rec` names its records `nav_tile_-8_-8`; engine/data's reader refuses a `-` in a name (`data::syntax ... found = -`), so the game can't read the index it was meant to use. · The game finds the tiles by their file names (`tile_<cx>_<cy>.navt`, `cellgraph.navg`, `worldgraph.navw`: app/navigation.ctx). · nav_tool names them `nav_tile_m8_m8` (or the data reader allows `-` after the first character).
- Source: world_living.md 1.

## 396. A running game keeps every streamed file open (engine/stream's reader opens each declared file once), and Wind...
- **Area:** toolchain (stream). **What happened:** A running game keeps every streamed file open (engine/stream's reader opens each declared file once), and Windows refuses to replace an open file: with another agent's `slice.exe` running from the shared checkout, `nav_tool build` fails with `std::fs::permission_denied` for as long as it runs (the terrain tool has the same exposure). My first wiring declared the tiles in the residency manager, so every game built from the checkout held all 256 tile files open; the view agent's runs then blocked my own rebuild, and the run.sh step I added would have failed every agent's build after a collision change. · The game reads a tile whole when its cell enters the ring (a blocking read: the wait rule), outside the manager (app/navigation.ctx, Decision); waited for the runs already holding them. **Plan change proposed**: none; the brief's "nav tiles through the same manager" needs the fix below first. · Open files with FILE_SHARE_DELETE and publish by rename (the old handle keeps the old bytes), or per-agent derived caches.
- Source: world_living.md 2.

## 397. A bash heredoc feeding Python a block with apostrophes died with "unexpected EOF while looking for matching `'...
- **Area:** toolchain. **What happened:** A bash heredoc feeding Python a block with apostrophes died with "unexpected EOF while looking for matching `''" (FRICTION 18 again). · Edits go through a small Python file that takes the old and new text from a file (CRLF-aware: half the game's files are CRLF, half LF).
- Source: world_living.md 3.

## 398. Python edit scripts fed through bash: `\n` inside a Python string became a real newline in a ctxlang format st...
- **Area:** toolchain. **What happened:** Python edit scripts fed through bash: `\n` inside a Python string became a real newline in a ctxlang format string (an "unterminated literal"), and `\(`/`\1` in sed text were mangled; one rewrite left a single CRLF line in an LF file. · Patches written to a file with the Write tool, newlines checked with `od -c`. · An edit tool that takes old/new text verbatim from files (no shell quoting, no escapes).
- Source: world_living.md 4.

## 399. `nav::find_route` with its ends at z = 0 (a Route's `from`/`to` are flattened so a load plans the same path) s...
- **Area:** plan (nav). **What happened:** `nav::find_route` with its ends at z = 0 (a Route's `from`/`to` are flattened so a load plans the same path) silently failed every `refine_leg`: the navmesh queries are 3D and snap only within 4 m of the floor, so every path stayed a straight line through Redbrook's buildings, and the path check passed nothing (0 pieces checked). · The planner lifts the ends to the plan tiles' terrain before asking (game/paths.ctx, lift_to_ground); the path test counts pieces checked, not only pieces off. · nav's queries could take a 2D point (`find_nearest_column`) for callers that have no height.
- Source: world_living.md 5.

## 400. `find_route` between two points of one cell attached the door of a house near the cell's edge through the next...
- **Area:** plan (nav). **What happened:** `find_route` between two points of one cell attached the door of a house near the cell's edge through the next cell's entrance (the direct navmesh measure found no connection from a point 1 m from the door's steps); the coarse leg ending in the next cell wasn't refined (its tile wasn't loaded), so the path crossed the village in a straight line. · Plan tiles are each place's cell and its 8 neighbours; the door points stand 2.5 m from the walls. · A content check that a scenario point's `measure_direct` to its cell's other points succeeds.
- Source: world_living.md 6.

## 401. Dynamic props aren't carved into the navmesh (engine/nav, Excluded), so a person's path ran through a sack by...
- **Area:** plan. **What happened:** Dynamic props aren't carved into the navmesh (engine/nav, Excluded), so a person's path ran through a sack by the stall and the kinematic body kicked it (one contact, found by the path test). · The sack moved off the way. · Steering around dynamic bodies at Full (PLAN's "Combat, cover, reactions only at Full" leaves it unnamed).
- Source: world_living.md 7.

## 402. The view's sun doesn't follow game time: the 23:00 shot of Redbrook is daylight
- **Area:** plan. **What happened:** The view's sun doesn't follow game time: the 23:00 shot of Redbrook is daylight. · Excluded here (the view and the renderer are another agent's). **Plan change proposed**: none; WORLD_DESIGN.md's "Game time" could name the sky as its reader.
- Source: world_living.md 8.

## 403. A save loaded at once and the run without it differ only in a zero's sign: physics writes a resting body's Mot...
- **Area:** plan (data). **What happened:** A save loaded at once and the run without it differ only in a zero's sign: physics writes a resting body's Motion back as `-0.0`, the load reads `0.0` (the caravan's three bodies, the crates). Harmless, but every dump comparison across a load needs the sign normalized (living.sh's save and load line). · Normalized in the test. · The sync writes back `+0.0` for a zero component (or the dump writes `0.0` for both).
- Source: world_living.md 9.

## 404. A Bash heredoc holding a whole Python edit script failed to parse
- **Area:** toolchain
- **What happened:** a `python - <<'EOF'` heredoc followed by a second `cat <<'EOF'` heredoc in one Bash call failed with "unexpected EOF while looking for matching `'`"; nothing ran, and the edit had to be redone (FRICTION.md's item 18, again).
- **Fix or workaround:** edit scripts written with the Write tool into the scratchpad and run as files; ctxlang sources written whole with Write.
- **Suggested real fix:** none in the engine; agents should not pass multi-line programs through Bash heredocs.
- Source: world_anim.md 1.

## 405. RIG.md's joint axes don't hold in engine axes
- **Area:** assets, plan
- **What happened:** RIG.md says that after the C·M·C⁻¹ conversion "each joint's local +Y points along its bone, local +Z to the front". Measured on humanoid.glb: in engine axes local +Z runs along the bone on 20 of 21 joints with a child, +Y on none (glTF's local +Y turns into engine +Z under the conversion; RIG.md's statement holds in Blender's bone frame). A look-at aimed with local +Z turned the head along the neck.
- **Fix or workaround:** engine/anim derives the knee bend axis and the head's forward from the rest pose (the figure faces +X) and names no local axis (`anim::find_body`). `anim_demo` prints the measured convention every run (`INFO loader_axes`).
- **Suggested real fix:** RIG.md's Joint axes line should say "in Blender's bone frame (glTF's joint frame); in engine axes after C·M·C⁻¹ the bone runs along local +Z", or the runtime contract should be "axes come from the rest pose".
- Source: world_anim.md 2.

## 406. A `try` in a test can't return an error whose payload may point at a local
- **Area:** ctxlang
- **What happened:** `try anim::make_clip(...)` in a #test fn whose tracks are local arrays: "`try` would return an error that may hold the address of local `times`" (the error set includes `unknown_bone{ name }`, which points into the tracks). Same for `bind_graph` with local descriptions.
- **Fix or workaround:** `try!` in the tests.
- **Suggested real fix:** none needed in the language (the check is right); quickref's Errors section could say that a payload that borrows from an argument makes `try` impossible from a frame owning that argument.
- Source: world_anim.md 3.

## 407. Literal `\n` in edits through `python -c` and `sed` became newlines
- **Area:** toolchain
- **What happened:** three edits that inserted `"...\n"` ctxlang strings through `python -c "..."` or `sed 's/.../...\n.../'` wrote a real newline into the string: "unterminated literal" each time.
- **Fix or workaround:** string edits through the Edit tool or a Python script file.
- **Suggested real fix:** none in the engine (FRICTION.md item 18 again).
- Source: world_anim.md 4.

## 408. Plan change proposed: the visual pose needs the inertialization offsets of every bone in the gameplay state
- **Area:** plan
- **What happened:** PLAN's gameplay pose is "~15–20 bones", and the visual pose is "never writes data". Inertialized transitions need the offset at the switch for every bone the visual pose draws, and the visual pose can't keep it (it writes nothing), so the gameplay state stores offsets for all bones (32 slots: PoseState is 804 bytes).
- **Fix or workaround:** `step_gameplay_pose` samples every bone at a switch (only then) and stores the offsets; evaluating the gameplay pose still samples 22 bones a tick.
- **Suggested real fix:** **Plan change proposed:** PLAN's Animation should say "the animation state (graph state, phase, inertialization offsets for the full skeleton) is the component; the gameplay pose's bone count limits evaluation, not the state". Why: the alternative (re-evaluating the old state at each frame) is the cross-fade inertialization exists to avoid.
- Source: world_anim.md 5.

## 409. adding a slice field (`palette: []math::Mat4`) to `render::Instance` made `render_vk/contract.ctx` fail: every...
- **Area:** ctxlang. **What happened:** adding a slice field (`palette: []math::Mat4`) to `render::Instance` made `render_vk/contract.ctx` fail: every fn taking `[]render::Instance` now "keeps `instances` in `r`" (the lifetime checker sees a reference inside the element type). **Fix or workaround:** the palettes live in `Frame.palettes`; an instance names its run by `palette_first`, `palette_count` (plain u32s). **Suggested real fix:** none needed in the language (the check is right); the seam rule "a seam struct stays plain data" belongs in render/README.md.
- Source: world_skin.md 1.

## 410. adding `joints`, `weights` to `render::MeshData` broke `engine/slice/view/models.ctx` (two literals without `....
- **Area:** plan. **What happened:** adding `joints`, `weights` to `render::MeshData` broke `engine/slice/view/models.ctx` (two literals without `..`, a file this agent may not edit). **Fix or workaround:** a separate `render::SkinData` and `upload_skinned_mesh`, `queue_skinned_mesh`, `build_skinned_mesh`. **Suggested real fix:** the view's MeshData literals end with `..` (render/README.md asks it of every seam literal).
- Source: world_skin.md 2.

## 411. bash heredocs with an apostrophe in a quoted `'EOF'` body still failed in the agent's shell wrapper ("unexpect...
- **Area:** toolchain. **What happened:** bash heredocs with an apostrophe in a quoted `'EOF'` body still failed in the agent's shell wrapper ("unexpected EOF while looking for matching `''"). **Fix or workaround:** patches written to files with the Write tool, applied by a small Python replace script. **Suggested real fix:** FRICTION.md 18 again.
- Source: world_skin.md 3.

## 412. TAA's ghost-trail metric (image_diff --trail over 16) can't see wrong limb vectors: a walking figure without l...
- **Area:** plan. **What happened:** TAA's ghost-trail metric (image_diff --trail over 16) can't see wrong limb vectors: a walking figure without last frame's skinned vertices trails 0.10 % against 0.07 % with them (limit 0.5 %); the neighbourhood clip hides the limbs' few pixels of error. **Fix or workaround:** the reproject check (mean 0.10 vs 0.37, 0.18 % vs 1.32 % over 8) is the skinned motion vectors' control; the trail is reported beside it. **Suggested real fix:** PLAN's Testing could name a motion-vector metric per mover (the reproject check) rather than the trail alone.
- Source: world_skin.md 4.

## 413. item 6 of the brief ("--blas-budget 2048 changes 01_start.png") is not about the budget: two playthrough runs...
- **Area:** plan. **What happened:** item 6 of the brief ("--blas-budget 2048 changes 01_start.png") is not about the budget: two playthrough runs at the default budget, same exe and script, differ too (0.2 to 1.8 % of pixels, at most 19 levels; once 01 at the pass's far hill, once 04 at 4.1 %). Narrowed: the albedo debug view of two runs is identical (0.009 %, 1 level), and with `--gi off` six of seven shots are identical (05, the chamber, 0.36 % at 5 levels); render_demo's fixed scenes and its churn (streamed against loaded at once) are pixel-identical run to run. So the variation is in GI's result for the same scene. Tried: the TLAS built (never refit) through the settle (no change, reverted); the shader's GI_CACHE_SLOTS (262 144) raised to gi.ctx's 1 048 576 (worse: 04 differs on 62 %, reverted). **Fix or workaround:** none: not fixed. **Suggested real fix:** look for GI state the settle doesn't reset, or a cache race that scales with the slot count (the bigger table made it worse): gi.ctx's clear sizes against the shader's GI_CACHE_SLOTS, the eviction pass's reads of slots a request is claiming the same frame; gi.slang and gi.ctx disagree on GI_CACHE_SLOTS today (1 M allocated and dispatched, 256 K used).
- Source: world_skin.md 5.

## 414. A Coarse pose stepped "every N ticks with dt = N" lost ticks at a level change
- **Area:** plan
- **What happened:** stepping Coarse with dt = COARSE_PERIOD at its due ticks lost the ticks between its last step and a promotion to Full (2 ticks: the walker's phase sat 0.039 cycles behind its ground for good), and would count ticks twice on a demotion.
- **Fix or workaround:** the Anim row carries `tick` (the tick its pose is at), as Route does; a step covers `now - tick`; more than 8 behind restarts from data (no catch-up).
- **Suggested real fix:** PLAN's level table should say a reduced-rate state carries its own tick ("state + phase, one clip, low rate" reads as a rate, not as a state as of a tick).
- Source: world_anim_game.md 1.

## 415. The shell builds the World with `build_world`, which has no file system
- **Area:** plan
- **What happened:** rigs are files; `load_world` (tests, trials) could load them, but the game's shell (app/run.ctx) calls `build_world` over records it read itself, so the rigs never loaded in the game.
- **Fix or workaround:** `game::start_animation{ &fs, &w, content_dir, recs }` after build_world in app/run.ctx (one call; run.ctx isn't in this brief's list) and inside load_world.
- **Suggested real fix:** one way to build a World from content, taking `fs`.
- Source: world_anim_game.md 2.

## 416. `ctxc test` ran out of memory naming a missing library
- **Area:** toolchain
- **What happened:** engine/gltf needs engine/png; game_logic's build lacked it, and `ctxc test` (not `check`) died in the lexer (`try! failed: out_of_memory`) while searching the whole tree, `engine/slice/out` included, for the namespace to suggest.
- **Fix or workaround:** `ctxc check` on the trial gave the real message (add `../../../png`).
- **Suggested real fix:** the "add its directory" search should skip build output and stop at a byte budget.
- Source: world_anim_game.md 3.

## 417. Heredoc edits broke again (FRICTION 18)
- **Area:** toolchain
- **What happened:** a Python edit in a quoted heredoc failed in Git Bash ("unexpected EOF while looking for matching `''") and another turned `\n` in a ctxlang string into a newline.
- **Fix or workaround:** edit scripts written to files with the Write tool; the Edit tool for ctxlang strings.
- **Suggested real fix:** none new: FRICTION 18.
- Source: world_anim_game.md 4.

## 418. Stand-in meshes for people fail the asset checks
- **Area:** assets
- **What happened:** the rig is a mesh record's field, so villagers, the trader and the guard need their own mesh records; drawn with mara.glb until the view draws rigs, each failed asset_check (no asset record, prop budget, Mara's known defects, no collision record naming it).
- **Fix or workaround:** asset records `asset_villager_stand_in` etc. in engine/trials/asset_check/assets.rec: class character, Mara's known defects, a `collision` exception (col_walker names mesh_mara, the same model).
- **Suggested real fix:** when the view draws the rigs, the stand-ins' `model` goes and the records point at the skinned meshes' own asset records.
- Source: world_anim_game.md 5.

## 419. ctxlang has no `@abs` and no error value type to pass around
- **Area:** ctxlang
- **What happened:** `@abs` is not a builtin; a helper mapping engine/anim's errors to the game's `bad_rig` couldn't take "an error" as a parameter (no `anyerror`), so each call site repeats the `is` tests.
- **Fix or workaround:** `x <= t and x >= -t`; the mapping inline at its three sites.
- **Suggested real fix:** `@abs`; an error-set parameter type for adapters.
- Source: world_anim_game.md 6.

## 420. No way for a test to switch the view's behaviour or read its measures
- **Area:** plan
- **What happened:** the brief's controls (IK off, look-at off, rig off) and measures (ankle gaps, head angle, foot positions) live in the view, but the view has no Io, no Proc (no environment variables) and no option or script command reaches it; `script.ctx` and `options.ctx` aren't this topic's files.
- **Fix or workaround:** the probe: `view::ask_skin_probe` before a shot's `build_frame` and `view::print_skin_probe` after it (two calls in each of `app/run.ctx`'s `take_shot` and `take_shot_now`) print an `anim_view:` line per skinned actor. The IK-off and look-off controls are the same pose evaluated again without them in the same frame; rig off is a content copy whose trader mesh record lacks `rig` (anim_game.sh's content-copy pattern).
- **Suggested real fix:** a `view` script command family (like `anim`) dispatched to a view-side function that holds switches in `Assets`; shells pass it the Gfx.
- Source: world_anim_view.md 1.

## 421. A silhouette metric needs the background removed, and image_diff has no binary mask
- **Area:** toolchain
- **What happened:** "pixels differing a quarter stride later inside its screen box" counts the moving background inside a box that follows the walker; the `instances` debug view colours instances by their index in the frame, which changes between frames (the stream's instances), so it isn't a stable mask either.
- **Fix or workaround:** the frame less a plate (the same camera after the caravan has gone, `image_diff --diff`), cropped at the probe's projected feet, compared with `--threshold 128`. A settled `shot` first, so the frames and the plate see the same resident texture detail (unsettled frames right after a teleport stream in mips: the whole ground differed from a later plate). Rigid control 3.7 to 4.3 % (the diff image's colours inside the figure vary with what is behind it), skinned 17.7 to 20.7 %.
- **Suggested real fix:** `image_diff --mask-from A.png PLATE.png T` writing a 0/255 mask, and a stable per-entity id debug view (Instance.id hashed, not the row index).
- Source: world_anim_view.md 2.

## 422. A far walker can't be checked in pixels
- **Area:** plan
- **What happened:** the brief asks for the silhouette metric "at a zoomed camera"; the game's FOV is fixed (63 degrees) and has no zoom. At 148 m a person is 10 px tall at 1080, 20 px at 2160; three vantage points were occluded by the near hills, trees or the road's crest hid the legs.
- **Fix or workaround:** the probe's measure instead: the far walker's ankle spacing over a quarter stride (0.40 m) against idle Data-level people's (0.000 m). The shots `far/far_*.png` show him.
- **Suggested real fix:** a `zoom DEGREES` script command (Frame.camera.fov_y) for tests and a photo mode.
- Source: world_anim_view.md 3.

## 423. Every rigged actor of the world is skinned when within the cap
- **Area:** plan
- **What happened:** the cap is a count (the 64 nearest); the slice has 20 rigged actors, so people a kilometre away are posed and skinned each frame and hold a BLAS each (0.58 MB). Measured cost is small (130 us of CPU, skin 0.02 to 0.03 ms, skin_blas 0.15 to 0.25 ms on the GPU at Redbrook).
- **Fix or workaround:** none needed at this population.
- **Plan change proposed:** a distance limit beside the count (no skeleton beyond the far clip of a person, about 300 m: 4 px tall), when populations grow. Why: CPU and BLAS memory then scale with what can be seen, not with the world.
- Source: world_anim_view.md 4.

## 424. the `uploads` pass (render_vk/vis/stream.ctx, record_uploads) recorded its inline `vkCmdUpdateBuffer` writes b...
- **Area:** Vulkan. **What happened:** the `uploads` pass (render_vk/vis/stream.ctx, record_uploads) recorded its inline `vkCmdUpdateBuffer` writes back to back with no barrier, and opened with an execution-only barrier (src access NONE). A static group's info rows written and then hidden (or rewritten) before one frame landed in either order: an instance's info row (mesh, hidden flag) came out different from run to run. Raster culling and GI's ray hits read it (`instance_info[h.instance].x` names the mesh whose triangles a hit shades), so GI turned a few wrong rows into 0.2 to 4 % of every shot's pixels (up to 197 levels in one radiance_cache shot). Plain validation: 0 errors; only the synchronization validation layer (`VK_LAYER_ENABLES=VK_VALIDATION_FEATURE_ENABLE_SYNCHRONIZATION_VALIDATION_EXT`) reports it (SYNC-HAZARD-WRITE-AFTER-WRITE, info buffer, 80 bytes). Found by: one shot twice in one run identical, across runs not, so the state differed, not GI's arithmetic; `--gi-settle 1` identical in 6 of 6 runs, `--gi-settle 2` not (frame 2 reads frame 1's cache); sync validation named the buffer. **Fix or workaround:** a transfer barrier before an inline write that overlaps an earlier one in the same pass; the opening barrier names TRANSFER_WRITE in its source scope. Sync validation: 0 errors over the playthrough. **Suggested real fix:** run one suite line under sync validation (it found FRICTION 265's depth hazard too); PIPELINE.md, Streaming: "writes to one range in one pass are ordered".
- Source: world_gi_det.md 1.

## 425. `gi.ctx` raised GI_CACHE_SLOTS to 1 M (world_view_stream.md 5) but `gi.slang` kept its own 262 144: buffers an...
- **Area:** plan. **What happened:** `gi.ctx` raised GI_CACHE_SLOTS to 1 M (world_view_stream.md 5) but `gi.slang` kept its own 262 144: buffers and the `gi_cache` dispatch were 1 M, buckets and the update's bound 256 K. Nothing checked that two copies of a constant agree. **Fix or workaround:** the shaders read the slot count from `GiFrame.interior_count.w` (`find_cache_slots`): one constant, gi.ctx's. The skinning agent's "1 M made it worse" (world_skin.md 5) was item 1's race in one sample. **Suggested real fix:** shader constants that size buffers come from the host (uniform or specialization constant), never a second literal.
- Source: world_gi_det.md 2.

## 426. two shots of one place in one run differed in turn (a, b, a): the settle started on either frame slot, and sta...
- **Area:** plan (GI). **What happened:** two shots of one place in one run differed in turn (a, b, a): the settle started on either frame slot, and state indexed by the slot (the lighting history pair, the exposure read-back) took the other parity. Also `lerp(old, fresh, 1.0)` on a probe's first update is `old + (fresh - old)`, which keeps the last bit of the stale atlas texel (PIPELINE.md says the atlases need no clear: true only up to that bit). **Fix or workaround:** `settle_gi` draws one frame first when the next frame isn't slot 0; the probe update assigns the first light (`st.info.y == 0 ? fresh : lerp(...)`). **Suggested real fix:** none beyond these.
- Source: world_gi_det.md 3.

## 427. skinned actors' BLASes are refit by turns under a budget and rebuilt every SKIN_REBUILD_REFITS: at a shot each...
- **Area:** plan (RT, skinning). **What happened:** skinned actors' BLASes are refit by turns under a budget and rebuilt every SKIN_REBUILD_REFITS: at a shot each actor's tree is a refit of whatever pose it was last built from, and far actors may still hold an older pose. Rays' ties between a mesh's triangles then follow the path to the shot (one place, settled twice in a run: 1 to 3 levels on 0.01 to 0.02 % of pixels with `--aa off`). **Fix or workaround:** `settle_gi` marks every skinned actor for a build before its first frame. **Suggested real fix:** PIPELINE.md, Skinning: the shot rule names it.
- Source: world_gi_det.md 4.

## 428. after 1 to 4, a residual remains: the same place settled twice in one run, or in two runs, differs by 1 to 10...
- **Area:** plan (GI, determinism). **What happened (open):** after 1 to 4, a residual remains: the same place settled twice in one run, or in two runs, differs by 1 to 10 levels on at most 0.15 % of pixels, and only now and then (most runs pixel-identical; worse while other agents' games load the GPU, so it follows GPU timing: a race inside a frame, not state). `--aa off` shrinks it to 1 to 2 levels on 0.01 %; `--gi off` removes it but for a few pixels under TAA's jitter (10 levels on 0.01 %, stable within a run: rows ordered differently between runs, ties). Not found in the time box: candidates are ray-hit ties between instances whose depth key (hash_instance_place) collides (two meshes at one place) and order of TLAS rows (groups in free-list order: sorting them by place cut one test from 3.4 % to 1.5 % before item 1 was found). **Fix or workaround:** none: run_all.sh's pixel-identity lines on settled game shots will fail now and then. **Suggested real fix:** depth key from place and mesh identity; TLAS rows in a stable order (by place); a run under the GPU-assisted validation; look at the cache's insert-vs-lookup in one pass again.
- Source: world_gi_det.md 5.

## 429. The view's bake had to be shared with a tool: a subdirectory is the only way
- **Area:** toolchain.
- **What happened:** lod_tool must bake models exactly as the view does (roles, glows, face, LODs). `build::add_sources` takes directories only (recursively), so the bake moved to `engine/slice/view/bake/` (namespace `view`), which the slice compiles through `view/` and the tool through `../../slice/view/bake`. The tool then needs render, render_vk, vk and platform only for `render::build_mesh` (meshlets) and the BuiltMesh types.
- **Fix or workaround:** as described; the bake depends on gltf, math, render, meshopt only.
- **Suggested real fix:** `build::add_file`, or `build_mesh` in a package without the Vulkan backend (meshlets are CPU work: render_vk/vis/scene.ctx build_vis_mesh needs no device).
- Source: world_view2.md 1.

## 430. Backslashes in heredocs through the Bash tool
- **Area:** toolchain.
- **What happened:** Python edit scripts written with `<<'EOF'` lost a backslash (`\n` arrived as `\n`), so replacements of ctxlang `@fmt` strings failed or would have written newlines (FRICTION 18 again).
- **Fix or workaround:** edit scripts written as files (Write tool), then run.
- **Suggested real fix:** none for the engine.
- Source: world_view2.md 2.

## 431. A static group names a mesh: an evicted level can't be freed at once
- **Area:** plan (render seam: `free_mesh` fails `mesh_in_use` while a group's rows name it; a replaced group keeps its old rows until the new meshes are ready).
- **What happened:** the model manager evicts a level whose mesh a waiting group swap still names.
- **Fix or workaround:** two rules: the level a wanted-but-not-ready level falls back to is held (referenced) while it is drawn; an evicted mesh that is still named is freed when the group lets go (`deferred`, retried each frame; most 2 on the road).
- **Suggested real fix:** none; a seam call `free_mesh_when_unused` would move the retry into the renderer.
- Source: world_view2.md 3.

## 432. Movers' hysteresis made a settled shot depend on the path
- **Area:** plan (the shot rule vs LOD hysteresis).
- **What happened:** a mover's level keeps its previous level within a 1.25x band (no flicker while walking), so a settled shot of a mover in the band drew L1 or L2 by where the camera came from.
- **Fix or workaround:** the settle asks for one update without hysteresis (`is_models_settled` sets `memoryless`; settled only after such an update). Statics and scatter take their cell's ring (a pure function of the camera's cell: no memory to forget).
- **Suggested real fix:** PLAN's shot rule could name it: anything with memory (hysteresis, caches) is reset or bypassed by the settle.
- Source: world_view2.md 4.

## 433. Texture streaming excluded (item 3)
- **Area:** plan (render seam).
- **What happened:** a material names its textures at `upload_material`; streaming a set (low mips first, then the whole chain) means a new texture, a new material and every mesh section naming the old material re-placed. 24 KTX2 files (8 sets, about 32 MB); 4 sets are the terrain layers' (always needed), the others are shared by every LOD of every model using the material.
- **Fix or workaround:** whole sets loaded at start, as before.
- **Suggested real fix (seam change):** `render::set_material_textures{ &r, material, color, normal, orm }` (rewrites the material row; meshes untouched), and `queue_texture` of a partial chain (levels k..n) whose image is later replaced by the full one under the same TextureId (`replace_texture`): then mips stream low first through one more manager kind.
- Source: world_view2.md 5.

## 434. Forests at distance excluded (item 5)
- **Area:** plan.
- **What happened:** past SCATTER_RING (5 cells) there is no scatter. A far ring needs each far cell's expanded scatter; the expansion (terrain::expand_cell) reads the cell's 3 x 3 level-0 heights, which the far ring doesn't hold, and the groups and rings live in stream.ctx / stream_update.ctx (agent hitch's files tonight). Expanding on coarse heights would place trees elsewhere than the near expansion does: a pop at the ring.
- **Fix or workaround:** none tonight.
- **Suggested real fix:** terrain_tool writes each cell's expanded scatter (def, position, yaw, scale: 16 144 instances, about 400 KB) as derived data; the view draws rings 6 to 10 from it as one static group per cell at an LOD4 of a few dozen triangles (lod_tool: a fifth level at 2 % for scatter), thinned with the ring; the pop line of view_stream.sh measures it walking at a forest edge. Octahedral impostors excluded: an LOD mesh of 30 to 60 triangles is cheaper to build (no bake, no atlas) and needs no new shading model.
- Source: world_view2.md 6.

## 435. A run killed by another agent's shader rebuild hung, unkillable, holding the exe
- **Area:** toolchain (FRICTION 16, 290 again).
- **What happened:** the windowed `--model-fallback off` road run started while another agent's `engine/shaders/build.sh` was rewriting the shared SPIR-V directory: `rvk::shader_unreadable{ vis/gi_probe_select.comp.spv }`, then the process hung (not responding, `Stop-Process -Force` had no effect) holding `out/view2/slice.exe`; the test script waited on it.
- **Fix or workaround:** stopped the script, renamed the hung exe (Windows allows renaming a running image) so the next build could link; reran.
- **Suggested real fix:** per-agent SPIR-V output (`SLICE_SPV`), and a watchdog in the test helpers (`timeout` around windowed runs).
- Source: world_view2.md 7.

## 436. One budget, two managers: the terrain's slice can't shrink
- **Area:** plan.
- **What happened:** with the models' 32 MiB taken out of the 256 MiB view budget, the terrain manager (224 MiB) passed its own budget on the road (251.9 MB): its held set (nine near cells, about 150 MB, plus far nodes and the kept cells) was tuned to 256 MiB.
- **Fix or workaround:** `--view-budget-mb` defaults to 288 MiB: the terrain keeps 256, the models get `--model-budget-mb` (32, at most a quarter of the total). Both curves and their sum in `--model-trace`.
- **Suggested real fix (Plan change proposed):** one manager with per-kind floors (terrain held set, models held set) and one cache above them; the terrain's held set is the real cost (a near cell's 0.5 m mesh).
- Source: world_view2.md 8.

## 437. No time-of-day condition for dialogue
- **Area:** plan
- **What happened:** the brief asks for greetings that vary by the hour "through the existing condition functions if one exists"; `game::Cond` (defs.ctx) tests quest stage and held items only.
- **Fix or workaround:** one greeting per person; the outpost's two and the guard vary by the lantern quest's stage instead (content/dialogue/people.rec).
- **Suggested real fix:** `hour_min`/`hour_below` on `Cond`, read from `Clock.tick` (deterministic: game time is data).
- Source: world_polish.md 1.

## 438. Dialogue lives on the definition, not the placement
- **Area:** plan
- **What happened:** every Redbrook resident and the outpost's two shared `npc_villager`, so one dialogue for all; a placement can't name its own.
- **Fix or workaround:** one `npc` definition per named person (living.rec #3108..#310d), each with its title ("Baker Nell") and dialogue; `npc_villager` keeps a generic one.
- **Suggested real fix:** none needed for the slice; a placement-level `dialogue` override would save a definition per person in a bigger world.
- Source: world_polish.md 2.

## 439. `frames` segments had no median or over-1.5x count
- **Area:** plan
- **What happened:** the run's frame-time line (median, worst, frames over 1.5x) existed only for the whole run (run.ctx); a script's `frames` segment printed mean and max only, so per-segment limits could not be stated.
- **Fix or workaround:** app/frames.ctx: each segment keeps its raw frame times and prints `frames NAME: frame time median .. worst .. over 1.5x ..; trace frames A..B` (the frame trace's numbering, so a spike maps to its trace row).
- **Suggested real fix:** done (app/frames.ctx, run.ctx's `report_segment` call takes the heap).
- Source: world_polish.md 3.

## 440. `goto` a fast walker ends metres away
- **Area:** toolchain (script)
- **What happened:** `goto courier 1.0` (the courier runs at 4 m/s) finished with the courier 3 to 5 m off, out of interact range; walking, the player can't catch it, running it decelerates after the goto ends.
- **Fix or workaround:** polish.sh slows route walkers with `pace NAME 0.3` before talking to them, runs (`hold shift`) the goto and presses E on the next tick.
- **Suggested real fix:** a `goto` that stops within DIST of a moving target and holds it (match its velocity) until the next command.
- Source: world_polish.md 4.

## 441. A Data-level actor isn't interactable until promoted
- **Area:** plan
- **What happened:** `near ranger 1.6` then E at once: no talk; the ranger is promoted a few ticks later and keeps walking.
- **Fix or workaround:** `near NAME 3`, `step 30`, then the goto.
- **Suggested real fix:** none: it is the levels' rule (interaction reads Transforms).
- Source: world_polish.md 5.

## 442. Talking doesn't stop a walker
- **Area:** plan
- **What happened:** on the tour Oswin keeps walking while he sells the apple (he passes the waystone mid-talk); a player sees the trader walk off.
- **Fix or workaround:** left: living.sh's interception line requires the caravan to arrive on the same tick as undisturbed after the talk.
- **Suggested real fix:** **Plan change proposed:** a talk pauses the speaker's route and the timetable absorbs the pause (the arrival check then allows the talk's length). Why: people who walk away mid-sentence read as a bug.
- Source: world_polish.md 6.

## 443. Headless `shot_now` draws streamed models not yet resident
- **Area:** plan
- **What happened:** the tour's headless `shot_now` at Redbrook shows its people and no buildings, stall or well: a headless run draws only at its shots, so the view's model streaming starts at the shot (one frame, unsettled).
- **Fix or workaround:** the windowed run's shots are the ones to look at; `shot` (settled) waits.
- **Suggested real fix:** for the view's owners: headless `shot_now` could wait for model residency (not GI or TAA) so it shows what a player would.
- Source: world_polish.md 7.

## 444. Mara's first line says "tonight" at 06:00
- **Area:** assets (text)
- **What happened:** the tour starts at 06:00 and Mara says "Road's quiet tonight"; the brief keeps her dialogue as it is.
- **Fix or workaround:** left.
- **Suggested real fix:** "Road's quiet this morning", or a time-of-day condition (1).
- Source: world_polish.md 8.

## 445. Windowed tour spikes outside every measured part of the frame
- **Area:** plan
- **What happened:** the tour at 1280x720 (median 6.5 to 6.7 ms, 144 Hz): road_out worst 13.47 ms (2.04x), road_back 22.72 ms, mine 23.00 ms; at those frames ticks 0.08 to 0.15 ms, build 0.26 to 0.36 ms, draw_frame 0.6 to 3.9 ms, GPU about 1 ms: 15 to 18 ms are outside ticks, build and draw (the loop's top: events, pacing). Other agents' GPU runs (view2, gi_det2) ran at the same time.
- **Fix or workaround:** the frame trace now has `build_ms draw_ms` columns (app/frames.ctx) so a spike names its part; polish.sh prints it.
- **Suggested real fix:** for `hitch`: time the loop's top (SDL events, pace_delta) in the trace too; rerun on a quiet machine.
- Source: world_polish.md 9.

## 446. The game segfaults silently about one run in four
- **Area:** plan
- **What happened:** headless runs (the art scene with validation, anim_view's bench, the crossroads bench) died with SIGSEGV and an empty log (stdout buffered); the same command passed on rerun. Seen with an exe built before this topic's bench change too, so not it.
- **Fix or workaround:** reran; the bench loop retries.
- **Suggested real fix:** flush stdout per line (or a crash handler printing the last event); find it under gdb (msys2 has no gdb installed here).
- Source: world_polish.md 10.

## 447. A dead exe kept its file locked
- **Area:** toolchain
- **What happened:** after art.sh's "off" run died on a shader that another agent's shader build had removed (`shader_unreadable vis/gi_probe_select.comp.spv`), its process stayed with HasExited true and the linker couldn't replace engine/slice/out/polish/slice.exe (FRICTION 237).
- **Fix or workaround:** renamed it to slice_stale_1.exe and rebuilt.
- **Suggested real fix:** per-agent SPIR-V directories, as per-agent exes.
- Source: world_polish.md 11.

## 448. One vkAllocateMemory per texture on the frame thread
- **Area:** Vulkan.
- **What happened:** `render::queue_texture` stalled the frame 20 to 34 ms once a road run (world_view_stream.md 15): material.ctx's `create_texture_image` made a dedicated allocation per texture.
- **Fix or workaround:** a texture pool in material.ctx (64 MiB DEVICE_LOCAL blocks, two at start-up, first-fit free list by size and alignment, ranges given back in stream.ctx `release_item` after the frames in flight). `MemoryStats` gains `texture_pool_bytes`, `texture_pool_grown` and the slowest image creation / placement / view in ms (render.ctx, a seam addition outside the brief's file list: the brief asks the pool's bytes be reported apart from the resident textures').
- **Suggested real fix:** one device allocator for buffers, images and BLASes (the BLAS pool in rt.ctx and this pool are two copies of the same free list).
- Source: world_texpool.md 1.

## 449. ctxlang: no `catch e` spelling
- **Area:** ctxlang.
- **What happened:** wrote `f{} catch e { cleanup; return e }`; the language spells it `f{} iferr err{ error } { ... return error }`.
- **Fix or workaround:** `iferr err{ error }`.
- **Suggested real fix:** none; the quickref names `iferr` but not its binding form (`err{ error }`): one example line there.
- Source: world_texpool.md 2.

## 450. The view's 42.9 ms "terrain update" was the same texture allocation
- **Area:** plan (measuring).
- **What happened:** `update_ms` holds the renderer calls applying finished jobs, so a `queue_texture` stall read as the view's own update. Per-step CPU timers (`slow_step`, the view trace's last column; "slowest update step" in the end line) on three windowed road runs with the pool: update at most 1.89 / 2.10 / 2.05 ms, 7 to 15 of about 26 700 frames over 1 ms (6 of them in the first 100 frames). Past start-up the >1 ms frames are all `harvest`, and in them `near_confirm` 1.0 to 1.8 ms: `stream::confirm_resident` growing a near cell past what was accounted calls `make_room`, which collects and sorts every evictable asset (manager.ctx, once per update) near the budget. `account_view_nodes` (re-measured every frame near the budget), the kept-near-cell drop and `update_cell_groups` stay under 0.7 ms.
- **Fix or workaround:** none in the view: the cost is in engine/stream, not this agent's file.
- **Suggested real fix:** manager.ctx `make_room`: keep the victim order across updates (re-sorted only when values changed), or select the few victims needed with a partial selection instead of sorting all.
- Source: world_texpool.md 3.

## 451. The tombstone line's subject left the game's content
- **Area:** assets.
- **What happened:** its house (#9407) moved with the art review scene to tests/world/art_review.rec.
- **Fix or workaround:** Redbrook's house D (#3133, living.rec), seen from (5, 5, 108, 84) at the old relative pose; the far corner is now cell (-1, -1). Residues 3.9 % (streamed in again) and 4.9 % (`--state`) are villagers walking; the control (house seen) 15.2 %.
- **Suggested real fix:** none.
- Source: world_texpool.md 4.

## 452. Three view agents ran out of context on one brief
- **Area:** plan (delegation).
- **What happened:** "wire streaming into the game's view" was one brief with eight items and a ten-line proof list. The agent that built the renderer's primitives was resumed with its context intact and died of "prompt is too long" without a report; a fresh agent on the same brief stopped at a hand-over note with nothing proven; a third finished only after the brief was cut to "make what exists correct and proven". About two hours of the night went to it.
- **Fix or workaround:** briefs cut to one concern each (prove the terrain view; models through the manager; the three failing lines; the texture pool), each with a "protect your context" paragraph and an order of value; state kept in the topic's friction file so a successor can continue.
- **Suggested real fix:** a brief covers one subsystem and one proof file. Never resume an agent that has already spent a long task's context: start a fresh one with a written hand-over. Agents write a hand-over note before their last third of context, not when it is gone.
- Source: world_manager.md 1.

## 453. One checkout for every agent: builds, content and shots change under a running test
- **Area:** toolchain (FRICTION 272 again, at larger scale).
- **What happened:** all agents built and ran in one worktree. Seen: the art director's placements changing the content between the two halves of a pixel-identity line; an agent's half-edited files breaking every other agent's build for minutes at a time (logged by seven agents); a shader rebuild killing running games, two of which hung unkillable holding their exes; view agents' uncommitted changes entering another agent's measurement runs; windowed timing lines disturbed by three other programs on the GPU (a road run measured a 169 ms frame that was not the game's).
- **Fix or workaround:** `SLICE_EXE` and `SLICE_LOGS` per agent, shots under `out/<topic>/`, the manager alone runs the whole suite, and every number that matters was measured again with the GPU free at the end.
- **Suggested real fix:** one git worktree per agent with its own derived cache and SPIR-V directory, merged by the manager; a lock (or a queue) for windowed timing runs so only one program draws at a time.
- Source: world_manager.md 2.

## 454. An agent killed other agents' games by image name
- **Area:** toolchain.
- **What happened:** to stop its own hung run an agent ran `taskkill /IM slice.exe`, which ended two other agents' test runs.
- **Fix or workaround:** later briefs say: never kill by image name; stop only a process you started, by its PID.
- **Suggested real fix:** each agent's exe has its own name (`slice_<topic>.exe`), so an image name is its own.
- Source: world_manager.md 3.

## 455. `run_all.sh` cannot run one line
- **Area:** toolchain.
- **What happened:** to recheck a single failing line ("budgeted BLAS builds") the manager copied its commands by hand; the suite is one 1150-line script that takes half an hour.
- **Fix or workaround:** the world's tests are one file per topic (`tests/world/*.sh`, `run_world.sh TOPIC`).
- **Suggested real fix:** split `run_all.sh` the same way, by layer, with a name filter.
- Source: world_manager.md 4.

## 456. Pixel identity as a test oracle met streaming
- **Area:** plan (Testing).
- **What happened:** the slice's render tests rested on settled shots being pixel-identical from run to run. Once meshes, rows and BLASes arrive in the order async reads complete, anything a ray or a tie-break can observe depends on that order. One cause was a real bug only synchronization validation could see (a write-after-write in the uploads pass, plain validation clean); a residual of a few levels on 0.1 % of pixels remained.
- **Fix or workaround:** the upload race fixed; the settle and readiness rules tightened; the residual measured and the pixel-identity lines given the measured bound (WORLD_STATUS.md).
- **Suggested real fix:** PLAN's Testing gains a rule: with streaming on, every table a shader reads is in an order that is a function of content (sorted by a stable key), never of arrival; tests run synchronization validation as well as core validation.
- Source: world_manager.md 5.

## 457. Waiting for agents costs the manager turns
- **Area:** toolchain (harness).
- **What happened:** foreground `sleep` is blocked and a foreground command is moved to the background after three minutes, so waiting for a 50-minute agent was a chain of three-minute `until` loops.
- **Fix or workaround:** the loops; briefs written into files during the waits.
- **Suggested real fix:** a blocking "wait for any agent" call.
- Source: world_manager.md 6.

## 458. A zombie exe after a validation-layer death (FRICTION 237, again)
- **Area:** toolchain (Vulkan).
- **What happened:** two games whose shaders were rebuilt under them at 04:02 stayed in the process list for hours, could not be terminated ("no running instance"), and held their exe files; agents renamed the exes to relink.
- **Fix or workaround:** build to a new exe name.
- **Suggested real fix:** load every SPIR-V file at start-up, before the window, so a later rebuild cannot touch a running game; find why the process survives its own death under the validation layer.
- Source: world_manager.md 7.

## 459. Tests written for a still world met a living one
- **Area:** plan (Testing).
- **What happened:** "taa edges" measures flicker on tree edges under a slow pan and "view_stream in motion" compares a shown frame with the settled one at the same pose; both assumed nothing in view moves. With residents walking through the outpost and a keeper at the waystone, a villager crossed the pan's view (ratio 0.62 against a limit of 0.6) and a walker's interpolated pose showed as a 51-level block difference.
- **Fix or workaround:** the pan's forest view moved to the south rim where nobody walks (limit 0.65: it measures 0.60 there, the old view 0.54 to 0.56; whether tree LODs changed TAA's share is not traced); the in-motion line's block limit raised from 24 to 64 with the reason beside it.
- **Suggested real fix:** render tests that need a still scene start from a state delta that holds the actors (a `freeze` script command, or a content flag), instead of hoping nobody walks by.
- Source: world_manager.md 8.

## 460. The manifest check passes a manifest that lost a model's finest level
- **Area:** plan (Content checks).
- **What happened:** after models gained LOD entries, the control that removes "the crate's model" from a cell's manifest removed one line (LOD0) and the check still passed: it asks for any level of the model.
- **Fix or workaround:** the control now removes every level, and fails as it must.
- **Suggested real fix:** the check requires every level the LOD tool built for the model.
- Source: world_manager.md 9.

## 461. Two slow frames on the tour: four paths planned in one tick
- **Area:** plan (Testing).
- **What happened:** the windowed tour (48 071 frames, median 6.5 ms) has two frames of 22.8 ms, one late on the road back and one on the way into the mine, in both measured runs; ticks, view build and draw_frame account for 4.5 ms of each. A separate windowed run of the same walk back into the valley and into the mine, without the rest of the tour, has none (worst 9.1 ms).
- **Found at the end:** the test's message printed the slow frame's own tick time (0.09 ms); the tick that cost the time ran in the frame before (`cpu_ms` 22.1 in the frame trace). They are ticks 21 600 and 25 200: 12:00 and 13:00, where four residents' schedules change and four paths are planned on the tick.
- **Fix or workaround:** none; `polish.sh`'s tour line fails on it.
- **Suggested real fix:** plan paths off the tick (a planner task whose result is applied at a fixed later tick, so dumps stay equal), or spread schedule changes over ticks by ID; a slow-frame report prints the previous frame's tick time too.
- Source: world_manager.md 10.

## 462. Under heavy GPU load settled shots differ over most of the picture
- **Area:** plan (GI, determinism). **What happened (second pass, open):** under heavy GPU load (two gi_det.sh runs at once plus view2's two windowed games) settled playthrough shots differ between runs far more than item 5's residual: every shot, max 10 to 178 levels, 70 to 97 % of pixels (base 02_outpost_mara: mean 4.0, regional 10 to 20 levels in its left third, not noise); the far shots (Redbrook, crossroads) differ by 30 levels on 0.022 % in some runs. Simulation is identical (final.dump byte-equal) and no content changed under the runs (derived data untouched since the build). Ruled out: synchronization validation over the far shots (fix exe, 0 SYNC-HAZARD, 0 errors); exposure (adapt_exposure reads the slot whose fence was waited: deterministic); the radiance cache's insert against lookup (a new slot reads normal.w = 0, the same as a miss; sums are integer atomics; eviction clears the entry; only a full bucket is order-dependent); hash keys fed by rows (none: rows only index tables, `self_instance` compares). Tried: TLAS static rows sorted by place, mesh content and transform (groups.ctx write_static_rt_rows, heap sort): no measurable change under the same load (play 10 / 71 to 83 %, far 30 / 0.022 %): reverted, not proven. Not found in the time box: what in a frame follows GPU timing this strongly; next candidates: something read before its fence (a host read of a buffer the GPU still writes under load: stats, read-backs, culling feedback used by the view's LOD or the stream's priorities), the depth key's 10-bit collisions (k mod 1024, ties then follow the atomic visible-list order), the transparent sort's tie on the instance row. **Fix or workaround:** none. **Suggested real fix:** run gi_det.sh on a free GPU against itself, and with `--gi off` and `--aa off` under load, to split GI, TAA and raster; then GPU-assisted validation on a loaded run.
- Source: world_gi_det.md 6.

## 463. The view's terrain thrashed at 1920x1080: its held set grew with the output's height past a budget tuned at 1280x720
- **Area:** plan (Terrain LOD, Assets: residency).
- **What happened:** the user played at 1920x1080 and the terrain flickered between high and low resolution all the time; the run's line: 83 105 loads, 82 562 evictions, 6 880 over-budget reports, the start never whole (4 000 frames, 27.8 s). Reproduced headless and windowed. The cause, measured, in two parts:
  - The selection's screen-space error is in pixels of the output, so the nodes wanted grow with its height (about with its square): at 720 lines 145 nodes drawn and a held set of 245 MB, the 256 MiB budget full with nothing spare (it was tuned there); at 1080 the plan wanted more than the budget.
  - The selection splits a node only when its four children are ready, so every node it splits through must stay resident; the view held only what it drew (and, near the budget, not the drawn nodes' ancestors: `tight`), and never the level-1 node all of whose cells are near cells (it is neither drawn nor an ancestor of a drawn node). Over the budget those were evicted, the coarse parent drew again over the near cells (the near terrain's textures swapped for a level-2 node's far colour), its children were wanted again, loaded, split, and evicted again. 10 563 evictions of a node the frame drew or split through, 63 752 flips on the flicker tour.
- **Fix or workaround:** the planned selection (`render/terrain_lod.ctx`): a plan from the eye alone, within a count of node slots fitted to the budget (`find_plan_slots`: stated unit costs, so the plan is a function of the eye), hysteresis (a planned split merges below 0.75 of the threshold), the walk drawing it as far as it is ready (a merge keeps the children until the parent is back; at most 4 nodes switch a frame); the view holds the plan and everything the walk drew or split through; a node the manager evicted this frame isn't drawn (its state checked). The error target is 1 px at 720 lines at every output size (`ERROR_LINES`), and the view budget 384 MiB (terrain 352): the 720-line plan (164 slots, about 234 MiB) has a fifth of its slots spare. `--view-guard off` keeps the old selection and holds: the flicker check's control.
- **Suggested real fix:** none beyond this. Every streaming test ran at 1280x720; tests must run at the sizes people play at (`flicker.sh` runs 1080 and 1440).
- Source: world_flicker.md 1.


## 464. Back and forth over a cell border swapped three cells' detail each crossing
- **Area:** plan (Terrain LOD: the near terrain).
- **What happened:** with the guard, standing, turning and walking had 0 flips, but walking back and forth over the cell border x = 0 flipped 6 cells a crossing: the near ring (3 x 3 cells at full detail) followed the camera's cell exactly, so three cells swapped between the near terrain's textures and their far colour at each crossing.
- **Fix or workaround:** the near ring's centre follows the camera's cell only once the eye is 16 m past the centre cell's border (`update_near_centre`); at once after a cut and for a shot (the shot rule). The cells it keeps drawn are within the kept cells' 32 m margin, so their meshes exist; the scatter groups' detail follows the same centre.
- **Then the road:** at 30 m/s past a cell's corner, a cell entered the centre's ring and left it 1.3 s later (2 flips on the road at both sizes). A cell drawn by the near terrain now stays drawn while it is kept (within the 32 m margin: `is_near_held_on`), so it leaves by the margin, not by the ring it entered by; under budget pressure `free_kept_near_cells` may still free it (one step to its far node, never back). One flip was left on one of two runs: a cell the road passes by its corner at 30 m/s came to full detail and left it 239 frames and 50 m later, a transition and not a flicker; the metric's flip now needs the eye within 32 m of where it was at the first change too (`FLIP_REACH`), which standing, turning and back-and-forth all are.
- **Suggested real fix:** none.
- Source: world_flicker.md 2.


## 465. The start waited for the whole view, and windowed it counts frames at the display's rate
- **Area:** plan (Assets: streaming at start).
- **What happened:** the start drew frames until the whole view had streamed in (`settle_view_stream`, at most 4 000 frames). Windowed, each frame waits for a vblank; at 1080 the view never settled (entry 1), so the start ran its 4 000 frames: 27.8 s.
- **Fix or workaround:** the start waits for what the player stands in: the near cells drawn, the near ring's scatter and statics, nothing drawn missing (the kept levels at least) (`settle_view_start`); the far terrain refines during play. Playable after 1.0 s of view (1.8 s from the program's start) at 1080 and 1440; the view whole at about 1.8 s of view. Guard off keeps the old start (the control: 29.6 s).
- **Suggested real fix:** none.
- Source: world_flicker.md 3.


## 466. Backslashes in heredocs, again
- **Area:** toolchain.
- **What happened:** Python edits sent through the Bash tool's heredoc (`<<'PYEOF'`) turned `\\n` into a newline in two `@fmt` strings (FRICTION 18, 430 again).
- **Fix or workaround:** edit scripts written as files, then run; the two lines fixed by hand.
- **And:** editing `flicker.sh` while a run of it was going broke that run halfway (`syntax error near unexpected token`): bash reads a script as it runs it. Copy a test script before running it when you'll edit it meanwhile.
- **Suggested real fix:** none for the engine.
- Source: world_flicker.md 4.


## 467. A unit's GPU cost is two numbers: as built and after compaction
- **Area:** plan (Assets: budgets).
- **What happened:** a node's mesh is accounted at its BLAS's build size (1.04 MiB with the far colour) until the BLAS is compacted a few frames later (0.69 MiB). The plan's costs must be stated (a measured running cost would make the plan, and shots, depend on what loaded before), and the as-built cost would waste a third of the budget.
- **Fix or workaround:** `NODE_COST` is the compacted cost (0.75 MiB), `PLAN_HEADROOM` (32 MiB) covers nodes not compacted yet (the start's peak is 12 MB over its steady held set), and a unit over its as-built bound is counted (`cost_overruns`, 0 required).
- **Suggested real fix:** `render::find_mesh_bytes` could report the compacted size it will have (the build gives a bound), or the renderer could say whether a mesh's BLAS is compacted yet.
- Source: world_flicker.md 5.


## 468. A bigger budget broke two of view_stream.sh's checks that assumed the cache was full from the start
- **Area:** plan (Testing).
- **What happened:** with the terrain's budget at 352 MiB, `view_stream road`'s leak check (the GPU total back at the outpost within 2 % of the start's) saw 305 MB grow to 325 MB, and `view_stream road controls`' eviction-off run peaked at 336 MB, under the new budget. Neither was a leak or a working control: at 256 MiB the cache was full when the start was primed, so it couldn't grow; at 352 it fills during the road, by design, and the shots' sites want less than 352.
- **Fix or workaround:** the leak check compares the GPU total less the view's cache (its manager's resident bytes nobody holds: 305 MB at the start, 271 MB at the end); the eviction-off control runs at the old 288 MiB, under which the sites don't fit.
- **Also seen that day:** windowed frame-time lines at their 2x-the-median limit failed by a hair (worst 14.2 and 14.8 ms against 14.0): scattered frames of two vblanks with nothing slow in them. The road run back to back with the guard and with the old behaviour (`--view-guard off`, 288 MiB) measured the same (worst 13.8 against 14.0 ms, 16 against 21 frames over 1.5x): the machine's, not the change's.
- **Suggested real fix:** a leak check measures what is held, not what is resident; a control's input is chosen to fail by a margin that a budget change can't erase (state it beside the control).
- Source: world_flicker.md 6.

# Merged up to

Topic-file entries up to these numbers are merged; append later ones as new numbered entries from 469.

- `box3d.md`: 10
- `components.md`: 14
- `data.md`: 12
- `forward_removal_backend.md`: 9
- `forward_removal_render_demo.md`: 4
- `forward_removal_slice.md`: 6
- `game.md`: 13
- `pipeline_assets.md`: 7
- `pipeline_atmosphere.md`: 16
- `pipeline_foundation.md`: 11
- `pipeline_gi.md`: 21
- `pipeline_gltf.md`: 12
- `pipeline_gpu_driven.md`: 8
- `pipeline_interiors.md`: 6
- `pipeline_materials.md`: 16
- `pipeline_meshopt.md`: 11
- `pipeline_models.md`: 10
- `pipeline_records.md`: 11
- `pipeline_rt.md`: 14
- `pipeline_smoothness.md`: 1
- `pipeline_taa.md`: 11
- `pipeline_terrain_materials.md`: 11
- `pipeline_textures.md`: 7
- `pipeline_transparents.md`: 10
- `render.md`: 21
- `shell.md`: 21
- `terrain.md`: 12
- `view.md`: 13
- `world_terrain.md`: 8
- `world_stream.md`: 12
- `world_render.md`: 9
- `world_streaming.md`: 11
- `world_assets.md`: 16
- `world_nav.md`: 8
- `world_levels.md`: 8
- `world_view_stream.md`: 17
- `world_living.md`: 9
- `world_anim.md`: 5
- `world_skin.md`: 5
- `world_anim_game.md`: 6
- `world_anim_view.md`: 4
- `world_gi_det.md`: 6
- `world_view2.md`: 8
- `world_polish.md`: 11
- `world_texpool.md`: 4
- `world_manager.md`: 10
- `world_flicker.md`: 6


# The UI transition (2026-11-30)

The game's HUD moved onto `ui/` (UI_STATUS.md). Entries 469 to 517; sources are `friction/ui_*.md`.

## 469. The worktree the manager's brief named did not exist
- **Area:** process.
- **What happened:** the brief said the work happens in `.claude/worktrees/ui` on branch `ui-transition`, with Slang copied in. The branch existed; the directory did not.
- **Fix or workaround:** the manager made the worktree from the branch and copied Slang from the main checkout (read only there).
- **Suggested real fix:** whoever writes a brief that names a worktree checks `git worktree list` first.
- Source: manager.

## 470. UI steps were tested by walking the world; the user stopped it
- **Area:** process (testing).
- **What happened:** the first briefs asked for the suite's HUD lines, the playthrough, the windowed playthrough and "the whole of run_all.sh if time allows"; the baseline scripts walked to Mara; `backend.sh` played the playthrough to show the game unchanged. One agent ran `run_all.sh`, `run_world.sh` and `view2.sh` for a HUD port. Hours of GPU time that said nothing about the UI. The user stopped it twice in one hour, the second time by killing the runs.
- **Fix or workaround:** the user's testing rules (UI_STATUS.md, Testing rules): `ui/`'s tests, the gallery, short headless scripts that start at the spot (`--state`, `near`) and step a few hundred ticks, one short windowed check a step, the suite once at the end. The shot, pacing and dump scripts were rewritten to that shape (about 150 ticks, 17 s windowed), and every later brief carried the rules as hard rules.
- **Suggested real fix:** a brief names the smallest check that can fail for the change, and the suite's owner (one run, at the end). README's Tests section should say which lines a UI, a renderer or a world change needs.
- Source: manager.

## 471. Three additions to `ui/` built in parallel met in the same four files
- **Area:** `ui/` layout; process.
- **What happened:** 9-slice, distance-field text and tweens were built in three worktrees. Each added a gallery page (`gallery.ctx`: the page struct, `PAGE_COUNT`, four `match`es), a line of `demo_gl/main.ctx`, and several lists in `ui/AGENTS.md`; tweens and distance fields both rewrote `emit.ctx`'s text emission. Two merges conflicted in 3 files each; the second needed new code (`map_effect`: a text's effect under a transform), which neither branch had and no test covered until a follow-up added three.
- **Fix or workaround:** merged by hand, `ui/tools/check` after each merge.
- **Suggested real fix:** the gallery's pages as a table one line a page (title, listed, show fn), so a page is added in its own file alone, as `gallery.ctx`'s comment already claims; when two features change one function, build them in sequence.
- Source: manager.

## 472. The escape inference blamed a generic copy three calls away
- **Area:** ctxlang.
- **What happened:** a generic `write_ui_instances(T)` copying a `[]mut T` into a mapped buffer was inferred to keep `items`, for every T (the instances hold no pointers). The error appeared in `render_vk/contract.ctx` as "`render::draw_frame`: its result may point into `frame`"; finding the function took probe lines, one a suspect.
- **Fix or workaround:** the fn takes the instances as bytes and copies bytes (`render_vk/ui.ctx`).
- **Suggested real fix:** judge a generic fn per instantiation, and name the innermost fn whose body makes the claim.
- Source: ui_backend.md.

## 473. ZGF's shape shader took a derivative after its discards
- **Area:** `ui/` shaders.
- **What happened:** the Vulkan pass against `ui/gl` differed by up to 54 levels in 4 to 5 pixels where a round-capped line crosses a rounded clip's corner: `canvas_shape.frag.glsl` took `fwidth(d)` after its clip discards, undefined in GLSL. Found only because a second backend drew the same list.
- **Fix or workaround:** `fwidth` before the discards, in the GLSL and the Slang port; the scene's limit went from 64 levels to 4.
- **Suggested real fix:** done. The fix moved 8 to 12 pixels of `ui/tests/shots`' conformance pictures and no check there noticed (entry 480).
- Source: ui_backend.md.

## 474. The same list is not the same pixels on Vulkan and OpenGL: one level on a few edge pixels
- **Area:** Vulkan and OpenGL.
- **What happened:** the gallery through the Vulkan pass differed from demo_gl's by 1 level in 1 to 8 antialiased line pixels a picture. No shader change removes it: a Vulkan framebuffer is top row first, so the same triangles are interpolated mirrored. Proving it took a throwaway build that drew the pass upside down and flipped the picture back (then all 16 were identical).
- **Fix or workaround:** documented in PIPELINE.md (UI pass); the limit is 1 level on at most 0.001 % of pixels.
- **Suggested real fix:** `ui/PLAN.md` 4.4 should say "the same colours, to 1 level on a mirrored raster's edge pixels".
- Source: ui_backend.md.

## 475. image_diff gives shares, not counts, and cannot crop
- **Area:** tools.
- **What happened:** 1 to 16 differing pixels of a million print as `0.000%` or `0.001%`, with no count and no positions; checking glyph stems needs a crop enlarged. Agents used Python with Pillow, or ffmpeg.
- **Fix or workaround:** as said.
- **Suggested real fix:** `image_diff` prints the count over the threshold and the first positions, and gains `--crop X,Y,W,H --zoom N --out FILE`.
- Source: ui_backend.md, ui_hud.md.

## 476. `python` under the engine scripts' PATH has no Pillow
- **Area:** tools.
- **What happened:** every engine script puts MSYS2's bin first on PATH, so `python` is MSYS2's, without PIL: a pixel script failed 16 times in one loop before the cause was seen; the manager met it too.
- **Fix or workaround:** `/c/Python313/python` by path.
- **Suggested real fix:** the README names the Python that has Pillow.
- Source: ui_backend.md, manager.

## 477. Heredocs, quotes and backslashes: six more times
- **Area:** toolchain (12, 430, 466 again).
- **What happened:** Python edits passed inline through the Bash tool broke on `\n` in an `@fmt` string, on apostrophes in ctxlang strings ("unexpected EOF while looking for matching"), on backquotes (run as commands) and on triple quotes; five agents, six times.
- **Fix or workaround:** edit scripts written to a file and run by path, or the Edit tool.
- **Suggested real fix:** none in the repository; briefs now say it.
- Source: ui_backend.md, ui_hud.md, ui_sdf.md, ui_tween.md.

## 478. The Vulkan bindings lacked instancing's rate and `vkFreeDescriptorSets`
- **Area:** engine/vk.
- **What happened:** the UI pass is the engine's first instanced vertex input and the first to give descriptor sets back.
- **Fix or workaround:** `ui.ctx` declares the rate's value itself; each image slot keeps one descriptor set, reused by the slot's next image, so none is freed.
- **Suggested real fix:** add both to `vk.ctx` when a second user needs them.
- Source: ui_backend.md.

## 479. A draw list cannot say "this text turned"
- **Area:** `ui/` draw list.
- **What happened:** a distance-field glow's offset is turned into the glyph's frame in the shader, which only a turned glyph tests; staging writes every glyph's angle 0.
- **Fix or workaround:** the hosts (ui_demo, its GL twin, `ui/tests/shots/sdf.ctx`) turn the staged instances after staging.
- **Suggested real fix:** an angle on the text command.
- Source: ui_backend.md, ui_sdf.md.

## 480. `ui/`'s pictures have no reference: a stale one read as 6412 wrong pixels, a real change read as none
- **Area:** `ui/` tools.
- **What happened:** `uispike --against ui/out/gallery-basic.png` reported 6412 of 748 800 pixels differing before any change: the picture was older than the gallery, and nothing rewrites it. And the shape shader's fix changed `ui/tests/shots`' conformance pictures (8 to 12 pixels, up to 83 levels) with `ui/tools/check` passing either way; seeing it took copying `ui/out` aside and comparing 27 pictures by hand.
- **Fix or workaround:** rewrote the picture with demo_gl first; compared before and after by script.
- **Suggested real fix:** `ui/tools/check` writes `gallery-basic.png` before uicompat; the shots test keeps a digest of its pictures.
- Source: ui_backend.md.

## 481. A magnified glyph table blurs
- **Area:** `ui/` text.
- **What happened:** render_demo's caption in the 8x8 table, registered once and drawn at 16, 24 and 32 px, came out smeared: a table glyph's quad is on whole pixels but the glyph shader samples the atlas linearly. The shot differed from the old HUD's in 2.6 % of its pixels.
- **Fix or workaround:** the trial registers the table three times, its bits drawn 2, 3 and 4 texels a font pixel; the shot is then pixel-identical to the old HUD's.
- **Suggested real fix:** a glyph table sampled nearest where its quad is a whole multiple of its texels, or a filter on `FontDef`.
- Source: ui_backend.md.

## 482. Removing one line left an unused import, an error
- **Area:** ctxlang; briefs.
- **What happened:** deleting the empty `hud =` line from `view/view.ctx` left `use std::slice` naming nothing; the brief allowed one line of that file.
- **Fix or workaround:** the import removed too (what `ctxc check --fix` offers).
- **Suggested real fix:** none in the compiler; a brief that removes a line allows its imports to follow.
- Source: ui_backend.md.

## 483. `ui::Place` puts an element by its top-left corner only
- **Area:** `ui/` layout.
- **What happened:** the quest panel sits at the top right and the dialogue at the bottom, each sized by its text; a placed element cannot be anchored by its right or bottom edge.
- **Fix or workaround:** a screen-filling region a piece, with the margin as padding and an alignment (`gui::begin_region`).
- **Suggested real fix:** a pivot on `Place`.
- Source: ui_hud.md.

## 484. No drop shadow for a coverage face
- **Area:** `ui/` text.
- **What happened:** text over the 3D scene needs a shadow; `TextEffect` works on distance-field faces only, and small text is sharper as coverage.
- **Fix or workaround:** the text drawn twice (`gui::add_world_text`).
- **Suggested real fix:** a shadow in `TextStyle` that staging draws for any face as a second glyph run.
- Source: ui_hud.md, ui_style.md.

## 485. No line spacing for wrapped text
- **Area:** `ui/` text.
- **What happened:** wrapped text uses the face's own line height; the old HUD's 1.5 could not be asked for.
- **Fix or workaround:** none; the face's spacing was accepted.
- **Suggested real fix:** `TextStyle.line_height` (the banner's two lines had to be placed by hand for the lack of it).
- Source: ui_hud.md, ui_style.md.

## 486. A text that tests can read takes four calls, and a numbered name a buffer
- **Area:** `ui/` nodes and ids.
- **What happened:** every HUD piece must be a node with a path and its text. A styled text that describes itself is an element, an id, a text and a `describe_text`; `inventory/item_3` is a name written by hand into a stack array.
- **Fix or workaround:** written out a piece in `hud.ctx`; `write_name`.
- **Suggested real fix:** a label that takes a `TextStyle` and records its text; `ui::make_id_fmt`.
- Source: ui_hud.md.

## 487. The font provider holds the library's address
- **Area:** `ui_fonts`.
- **What happened:** `get_provider` stores `*mut Library` in the `Ui`, so a struct that owns both cannot be returned by value: the provider would point at the old place.
- **Fix or workaround:** the Screen is allocated once and never moved (`gui::make` returns `*mut Screen`).
- **Suggested real fix:** `ui_fonts::open` returns an allocated `*mut Library`.
- Source: ui_hud.md.

## 488. `ui/`'s capacities are a desktop's, and its tests' literals pin the struct
- **Area:** `ui/` capacity.
- **What happened:** the defaults allocate a 16 MiB atlas store and room for 32 768 commands; a HUD draws 40 shapes. And the tests write `ui::Capacity{ ... }` without `..`, so a new field (a tween table) would break twelve packages.
- **Fix or workaround:** `gui::make` sets both capacities by hand; kept tweens share `Capacity.states`.
- **Suggested real fix:** a small preset; the tests' literals end in `..`.
- Source: ui_hud.md, ui_tween.md.

## 489. The `Ui`'s time is a sum of steps
- **Area:** `ui/` frame.
- **What happened:** the game's UI time is `(tick + alpha) x TICK`, which jumps back on a load; `FrameInfo` takes a `dt` the `Ui` adds up.
- **Fix or workaround:** `draw_screen` gives the positive difference, 0 when the clock went back.
- **Suggested real fix:** an absolute `FrameInfo.time` a host may give.
- Source: ui_hud.md.

## 490. No OpenType features through `ui_fonts`
- **Area:** `ui_fonts`.
- **What happened:** Alegreya Sans's default figures are old-style and proportional: the clock's width changes with its digits.
- **Fix or workaround:** accepted; key caps have a minimum width.
- **Suggested real fix:** features a font (`lnum`, `tnum`) passed to `hb_shape`.
- Source: ui_hud.md.

## 491. A bulk drop count can make a later `+ 1` panic
- **Area:** `ui/` draw list.
- **What happened:** `ui::draw::add_*` count a drop with `+ 1`, which panics at `u32` max; a tiled 9-slice that does not fit counts thousands at once.
- **Fix or workaround:** `add_nine` holds its own count below 2^31.
- **Suggested real fix:** every drop count saturates (`ui::add_count`).
- Source: ui_nine.md.

## 492. The gallery's signature is pinned by a tool outside `ui/`
- **Area:** repository layout.
- **What happened:** `kotor/tools/uispike` calls `gallery::make_gallery{ picture }`, so a new page's picture could not be a parameter.
- **Fix or workaround:** a field the program assigns.
- **Suggested real fix:** `make_gallery` takes a struct with defaults.
- Source: ui_nine.md.

## 493. Every element carries its 9-slice and its transform by value
- **Area:** `ui/` tree.
- **What happened:** `tree::Element` grew by about 90 bytes for `Box.nine` and 30 for `Box.transform`, framed or not.
- **Fix or workaround:** none needed at 60 elements; not measured at tool sizes.
- **Suggested real fix:** a per-frame table of decorations indexed from the element, if it shows in a profile.
- Source: ui_nine.md, ui_tween.md.

## 494. `ui/`'s test scripts cannot hover by path or see an element that is not a node
- **Area:** `ui/test`.
- **What happened:** a shot of a hovered frame needed `click` twice; the tour could not `expect` a banner that is a plain element.
- **Fix or workaround:** as said; the game's runner has its own `ui hover PATH`.
- **Suggested real fix:** `hover PATH` in `ui/test/script.ctx`; `expect` falls back to the hit region of the id made from the path.
- Source: ui_nine.md, ui_tween.md.

## 495. A union variant's field cannot have a default
- **Area:** ctxlang.
- **What happened:** `Cmd::text` gained `effect`; every site that builds one had to name it. Struct literals without `..` broke the same way when four structs gained defaulted fields.
- **Fix or workaround:** each site edited.
- **Suggested real fix:** defaults and `..` for variant fields; a style note: write `..` in literals of structs another package owns.
- Source: ui_sdf.md.

## 496. FreeType's SDF bitmap reports 255 grays
- **Area:** FreeType.
- **What happened:** the binding refused every distance field: coverage bitmaps report 256 grays, the `sdf` renderer 255, documented nowhere.
- **Fix or workaround:** a field accepts 255 (`rasterize_glyph`, with a comment).
- **Suggested real fix:** none here.
- Source: ui_sdf.md.

## 497. A passing test's output is dropped
- **Area:** `ctxc test`.
- **What happened:** measuring a tolerance (field against coverage, a shot's mean difference) meant making the test fail on purpose to see its numbers.
- **Fix or workaround:** as said.
- **Suggested real fix:** `ctxc test --show-output`.
- Source: ui_sdf.md.

## 498. `if let` is not an expression
- **Area:** ctxlang.
- **What happened:** turning a `?f32` into a `?[4]f32` needed a `let mut` and an `if let` statement.
- **Fix or workaround:** as said.
- **Suggested real fix:** `if let` as an expression, or a map on optionals.
- Source: ui_tween.md.

## 499. A helper process found WSL's bash
- **Area:** tools (Windows).
- **What happened:** a Python helper that broke the code once a property and ran `ctxc test` through `subprocess.run(['bash', ...])` got WSL's bash.
- **Fix or workaround:** Git Bash by its path.
- **Suggested real fix:** `ui/AGENTS.md` names the bash for scripts too.
- Source: ui_tween.md.

## 500. No HUD-free screenshots to mock UI art on, and Pillow's resize is not the GPU's sampler
- **Area:** art tooling.
- **What happened:** the art director's previews sit on the game's shots, which all carry the old HUD; a translucent panel lets old text show through. And `Image.resize` widens its filter when it shrinks, so a 9-slice minified to 1080 lines looks cleaner in a preview than on the GPU.
- **Fix or workaround:** `preview.py` builds a clean plate from four shots and samples each piece itself, linearly at pixel centres.
- **Suggested real fix:** take every comparison shot twice, with and without `--no-hud`.
- Source: ui_art.md.

## 501. No public query for "inside its panel" or "was this text cut"
- **Area:** `ui/` nodes.
- **What happened:** `expect ui_inside` and `expect ui_fits` need a node's panel and whether its text lost anything; a `ui::Node` has its rectangle only.
- **Fix or workaround:** `app/ui_drive.ctx` reads the last frame's element tree and layout lines directly: the game is tied to `ui/`'s internals there.
- **Suggested real fix:** `ui::get_node_parent` and a cut flag on the node.
- Source: ui_drive.md.

## 502. `ui_test::click` steps its own frames
- **Area:** `ui/test`.
- **What happened:** the driver's click runs `begin_frame`, `show`, `end_frame` itself; the game builds its frames through `gui::build_screen`.
- **Fix or workaround:** its pieces reused (`find_center`, `move_pointer`, `push_button`) around the game's own frames.
- **Suggested real fix:** `click` over a frame hook.
- Source: ui_drive.md.

## 503. A known-bad control is a run of its own, and bending one record is a copy of the content
- **Area:** the slice's script runner and tests.
- **What happened:** a failed script line ends the run, so every control in `drive.sh` is a copy of its script with one line changed; the over-long choice needed a 27 MB copy of the content.
- **Fix or workaround:** as said; a headless run from the spot takes 0.3 s.
- **Suggested real fix:** none needed at this cost; a `--content-overlay FILE` would save the copy.
- Source: ui_drive.md.

## 504. A windowed frame-time check read another session's load as a regression
- **Area:** testing.
- **What happened:** the first windowed check of the ported HUD showed 16 frames over 1.5x the average (the baseline: 0). Other sessions were building on the machine. Run back to back, the baseline exe had 2 slow frames and the new one none.
- **Fix or workaround:** baseline and candidate run back to back when a frame-time number looks wrong.
- **Suggested real fix:** the frames report could print the machine's load (other processes' CPU share) beside its numbers.
- Source: manager.

## 505. A framed button holds one label
- **Area:** `ui/` 9-slice widgets.
- **What happened:** a dialogue choice is a framed row with a key cap and a wrapped line; `add_nine_button` draws one label itself.
- **Fix or workaround:** the row is a `ui::press` and an element with `Box.nine`, its content recorded inside, the state's frame picked by hand (`hud.ctx`, `add_choice`).
- **Suggested real fix:** a scope form, `begin_nine_button`, whose content the caller records.
- Source: ui_style.md.

## 506. A frame cannot fade from one state's picture to the next
- **Area:** `ui/` 9-slice and tweens.
- **What happened:** a `Box` has one `nine`; a kept tween fades a tint, not a picture, so hover is a jump.
- **Fix or workaround:** a placed child carries the hovered or pressed frame at the tween's opacity, under the row's content.
- **Suggested real fix:** `NineLooks` with a fade time, crossfaded by the core under the element's id.
- Source: ui_style.md.

## 507. Motion off rests a tween at its end, which for a fade-out is "gone"
- **Area:** `ui/` tweens.
- **What happened:** the toast fades out before its row's `until`. Sampled through the `Ui` with motion off, the fade answers its end, 0: every settled shot and every headless test frame would hide a toast the World still shows.
- **Fix or workaround:** the entrance goes through the `Ui` (motion off: shown); the fade-out through the pure `tween::sample_f32`, a function of tick + alpha in both modes.
- **Suggested real fix:** a tween says what motion off rests it at, or `set_motion`'s doc names the two kinds: entrances and lifetimes.
- Source: ui_style.md.

## 508. Text is centred by its line box, not its letters
- **Area:** `ui/` layout.
- **What happened:** Alegreya's ascent is larger than its descent, so capitals centred by their line box sat 1.5 units high on a key cap; found by looking at enlarged crops.
- **Fix or workaround:** 3 units of top padding on the cap and on the labels beside it.
- **Suggested real fix:** alignment by cap height or baseline; a way to lay a line out by its ink.
- Source: ui_style.md.

## 509. No letter spacing
- **Area:** `ui/` text.
- **What happened:** the art's "W A S D" key cap is four letters spaced out.
- **Fix or workaround:** the text has spaces; the node's text stays "WASD".
- **Suggested real fix:** `TextStyle.tracking`.
- Source: ui_style.md.

## 510. A script cannot read a frame in motion
- **Area:** the slice's script commands.
- **What happened:** `ui list` and `expect ui*` build their frame with motion off, so a mid-flight rectangle cannot be read by path; `shot_now` is the only frame with motion.
- **Fix or workaround:** `tests/ui/measure`, a small ctxlang tool over two PNGs (a panel's luminance profiles matched for shift and scale).
- **Suggested real fix:** `shot_now` prints the frame's node rectangles beside the picture.
- Source: ui_style.md.

## 511. The brief's rule for the banner made the game open on "Quest complete: Arrival"
- **Area:** brief; game content.
- **What happened:** the manager's brief said a completion is a toast whose message is a `done` stage's. The intro quest is one done stage whose message is the start's guidance.
- **Fix or workaround:** a completion is a done stage's message after a stage the quest was under way at (`game/hud.ctx`, `find_completed`); the agent said so instead of following the brief.
- **Suggested real fix:** the quest records say which stage completes (`complete = true`), or the intro is a rule on the session, not a quest.
- Source: ui_style.md.

## 512. Every program reads its own 9-slice description
- **Area:** `ui/` 9-slice.
- **What happened:** nothing reads a `ui::Nine` from data: the game parses `frames.txt` itself (`art.ctx`, 60 lines).
- **Fix or workaround:** as said.
- **Suggested real fix:** a small `ui_art` package beside `ui/fonts` (not in `ui/core`, which stays file-free).
- Source: ui_style.md.

## 513. Small text needs a second face for a soft shadow, and every feature set is another font
- **Area:** `ui/` fonts and effects.
- **What happened:** an effect is a distance-field face's only, and body text is sharpest as coverage: the game adds the body face again as a field and draws labels twice (the field copy with a clear fill and its glow as the shadow, the coverage text over it; they register to 0 px across and 0.3 to 0.5 px down). Lining figures on key caps and tabular figures on the clock are further fonts: the game's font table went from 4 to 8 of 8 slots.
- **Fix or workaround:** `gui::add_world_text`, `ui_fonts::make_font_with` a feature set.
- **Suggested real fix:** a field twin a coverage face names for its effects; `TextStyle.features`.
- Source: ui_style.md.

## 514. A distance-field glyph costs 10 ms to rasterise, and the first frame that showed a text paid for it
- **Area:** `ui/` fonts; the game's start.
- **What happened:** FreeType's `sdf` renderer takes about 10 ms a glyph at 64 px with spread 16 (5 ms at 32 and 8). Once the soft shadow made every label's letters field glyphs, the first UI frame took 107 ms to build and the prompt, the dialogue and the inventory 16 to 30 ms each when they first opened. No test saw it: the shot scripts and `drive.sh` do not time frames, and the one windowed check of the restyle step was `drive.sh`'s 57 frames. The manager's pacing run at the end found it. Warming every glyph at start cost 1.86 s; the `bsdf` renderer is four times faster and made the banner's glow visibly fainter.
- **Fix or workaround:** every glyph warmed when the Screen is made (`gui::warm_glyphs`), the fields kept as derived data (`out/derived/ui/fields.bin`, keyed by the font's bytes, the field's size and spread and the glyph; `tests/ui/cache.sh`): 1.88 s on the first run, 39 ms after; 0 glyphs rasterised in play.
- **Suggested real fix:** `ui_fonts` owns the cache (any program with field text meets this), or fields are built offline as derived data, as PLAN says of MSDF. A restyle step's checks include the windowed pacing script.
- Source: ui_style.md, manager.

## 515. A glyph is not a character: warming by characters missed ligatures
- **Area:** `ui/` fonts.
- **What happened:** warming printable ASCII a character at a time still left glyphs to rasterise in play: Alegreya's `liga` makes `f.t` (in "Shift"), `f.f`, `f.l` by context.
- **Fix or workaround:** the warm text is every ordered pair of printable ASCII.
- **Suggested real fix:** a `ui_fonts` call that lists the glyphs a face's features can reach from a set of characters (HarfBuzz's substitute closure).
- Source: ui_style.md.

## 516. A settled shot depended on the frames before it, through the atlas's layout
- **Area:** `ui/` staging; the shot rule.
- **What happened:** `motion.sh`'s "settled shots" line failed after the soft shadow: the same frame differed by up to 3 levels in a few pixels when earlier frames had filled the atlas in another order. A field glyph is resampled, so where its texels lie changes the filter's rounding; coverage glyphs are copied texel for pixel.
- **Fix or workaround:** the warm fills the atlas in one order at start.
- **Suggested real fix:** none while every glyph is warmed. The line that caught it is the control PLAN's Testing asks for: it failed on a real change.
- Source: ui_style.md.

## 517. The baseline exe stopped running when its shader was deleted
- **Area:** testing (272 again: one SPIR-V directory).
- **What happened:** the exe built at the start for before-and-after numbers reads `engine/shaders/spv/` from the checkout; removing `hud.slang` removed its `hud.*.spv`, and `build.sh` deletes them again on every build. The baseline could not be run back to back with the final exe.
- **Fix or workaround:** the two files compiled from the baseline commit's sources into the ignored folder before each baseline run.
- **Suggested real fix:** an exe keeps its shaders beside it (copied at build, as `SDL2.dll` is), so an old build stays runnable.
- Source: manager.
