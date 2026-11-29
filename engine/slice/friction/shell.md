# Friction: the game shell (engine/slice main, app/, tests/)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. phys shapes are centred on the body; collision records offset them
- **Area:** plan / phys.
- **What happened:** collision records place each shape at `at` in the entity's frame (origin at its base), but `phys::BodyDef` takes one shape centred on the body. The entity's Transform is not the body's pose.
- **Fix:** the sync puts the body at the first shape's centre and converts both ways (`find_body_pose`, `find_entity_pose`). A save/load round trip of a body therefore passes through one extra f32 rounding (~1e-5 m at 100 m).
- **Suggested real fix:** `phys::BodyDef.shapes: []ShapeAt` (shape + local offset and rotation: `b3MakeOffsetBoxHull`, sphere `center`, capsule centres all exist in Box3D), so the body origin can be the entity's origin and Transform maps 1:1.

## 2. No anonymous round statics in phys
- **Area:** phys.
- **What happened:** `add_static_box` exists, but pine trunks (capsules) and Mara (a capsule) have no anonymous form; `add_body` needs a unique non-zero ID.
- **Fix:** fixed bodies with IDs from `STATIC_ID_BASE` (0x4000_0000_0000_0000, between authored and runtime IDs); the sync maps them to NONE in contacts.
- **Suggested real fix:** `phys::add_static_shape{ pos, rot, shape, surface }` for any shape.

## 3. Contact-begin impulses include resting weight
- **Area:** plan / Box3D.
- **What happened:** a contact's begin event carries the step's total normal impulse. A freshly built world begins every resting contact in its first step: the bottom crate of a stack reports ~6.5 N s (two crates' weight × 1/60 s), above the bark's 4 N s, so the bark would fire on load.
- **Fix:** contacts are reported from 30 ticks after a physics world is built (start, and every load), at ≥ 1 N s.
- **Suggested real fix:** report the approach speed (relative normal velocity before the solve) with the begin event; barks compare speeds, not impulses that mix in gravity.

## 4. plat::Input has no focus events
- **Area:** platform.
- **What happened:** "losing focus releases the mouse" needs `sdl::Event::focus`, which `plat::pump_events` drops.
- **Fix:** the shell pumps `sdl::poll` itself (`app::pump_window`).
- **Suggested real fix:** `plat::Input.focus_lost` / `focus_gained`.

## 5. No binding by reference in `is some{ value = ... }`
- **Area:** ctxlang.
- **What happened:** the renderer exists only when needed (headless with shots, or windowed). An optional `?render::Renderer` can't be drawn through: `is some{ value = r }` copies, and there is no `value = &r`.
- **Fix:** `Gfx { r: *mut render::Renderer, assets: *mut view::Assets }` over locals in `run_game`, passed as `?Gfx`.
- **Suggested real fix:** a place binding in `is`/`match` (`some{ value = &r }`) for `let mut` optionals.

## 6. A parallel agent's half-saved package breaks this build
- **Area:** toolchain / process.
- **What happened:** `engine/slice/view` is written by another agent while the shell builds against it; mid-edit states (a declaration moved between files) fail the shell's build with duplicate declarations.
- **Fix:** retry later.
- **Suggested real fix:** agents publish a package by copying a checked snapshot (or the manager pins one) rather than building against a working tree.

## 7. Running jumps launched the character up slopes and the rim (phys)
- **Area:** phys (character controller).
- **What happened:** airborne, `b3ClipVector` turns horizontal speed into upward speed against a slope (vz 6.3 m/s after a 4.65 m/s jump), and holding W against the rim's 60° band, the plane solve lifted the character as fast as gravity pulled it: running and jumping at the rim reached 10 m up its band (it still couldn't leave).
- **Fix (phys/character.ctx, two small blocks):** in the air, a surface too steep to stand on is a wall for the velocity (no pushing into it; gravity still slides the character down), and clipping never adds upward speed. The Box3D trial still passes every item (34 PASS); the slice's rim test gains at most the band's foot.
- **Suggested real fix:** the character's README names its air behaviour; a trial item "jump at a 60° slope" in engine/trials/box3d.

## 8. A sphere prop rolls away from where it is placed
- **Area:** content / phys.
- **What happened:** `apple_2` (a 9 cm sphere on the path's gentle slope) rolled 40 m north in the first minutes. Box3D has rolling resistance (`SurfaceMaterial.rollingResistance`), phys doesn't expose it.
- **Fix:** `col_apple` is a small box (content/defs/collision.rec).
- **Suggested real fix:** `phys::BodyDef.rolling_resistance` and a collision record field for it.

## 9. Windowed frame pacing: one 13.9 ms frame paired with a 0.1 ms one
- **Area:** render_vk (not the shell's to change).
- **What happened:** in about 3 of 10 300-frame windowed runs (144 Hz, FIFO), one frame's `render::draw_frame` returns at once (0.1 ms) and a later one blocks two vblanks (13.9 ms): the present queue slips by one frame. CPU per frame is < 0.2 ms (ticks 0.06, frame build 0.04), GPU 0.18 ms (measured with vsync off). render_demo shows the same slip at smaller size (min 4.05 / max 9.56 ms in 1 of 10 runs). It puts the max frame at 2.0× the average in those runs.
- **Fix:** none in the shell; the stats print the longest parts and the min/max frames to show it.
- **Suggested real fix:** pace presents in render_vk (VK_KHR_present_wait, or wait on the frame's fence before acquiring the next image), or give the shell the display's frame interval so it advances time by whole vblanks.

## 10. GAME.md/DESIGN.md leave the shell's numbers open
- **Area:** plan.
- **What happened:** "air control 30 %" has no definition (of what?); the contact threshold, the origin-shift rule beyond "rarely", what `--frames` means headless, and whether `teleport`/`press` run ticks were all unspecified.
- **Fix:** chosen and written in README.md (air acceleration = 60 m/s² × air_control; 1 N s after 30 settle ticks; 16 m past the border; `--frames` = ticks headless; `press` and `teleport` run one tick).
- **Suggested real fix:** GAME.md's Player numbers say "air acceleration 30 % of ground".

## 11. Escapes in `\n` broke two scripted edits
- **Area:** toolchain (my own process).
- **What happened:** editing ctxlang through Python heredocs, `"...\n"` in a replacement became a real newline in one edit and didn't match in another; ctxc reported `unterminated literal`.
- **Fix:** edits of format strings with the Edit tool only.
- **Suggested real fix:** none in ctxlang; a habit.

## 12. Entry 9 resolved by the renderer's pacing
- **Area:** render_vk.
- **What happened:** with `VK_KHR_present_wait` pacing and the game clock on `render::pace_delta`, 5 × 600-frame runs have max 8.5–8.7 ms (1.25× the 6.94 ms average) and no frame over 1.5×.
- **Fix:** the window loop feeds its accumulator `pace_delta` (and clamps a frame to 0.25 s, 5 ticks).
- **Suggested real fix:** none; done.

## 13. A script that the window loop drives needs a state machine
- **Area:** ctxlang.
- **What happened:** the first runner ran ticks inside each command (`step`, `goto` loops). Driving it from the window's accumulator, one tick per call, means the runner must stop mid-command and resume: no coroutines or generators, and a bound fn can't be stored to resume later.
- **Fix:** `app::Active`, a union of the command in progress (ticks left, the walk, the measure, the fuzz, the idle), and `next_action` / `follow_tick` around each tick. Each call copies the payload out of the union (`match run.active { walk{ w } => ... }`) and writes it back (`run.active = Active::walk{ w = state }`): no place binding in a match (entry 5).
- **Suggested real fix:** place bindings in `match`/`is` (`walk{ &w }`); a generator form for long-running commands would make the runner a plain loop again.

## 14. `heap::count_live` doesn't see a C library's memory
- **Area:** std / Box3D.
- **What happened:** the soak's memory check read only std's heap; Box3D allocates through its own `malloc` (2 MB of the program's 2.9 MB). The first soak "grew 14 %": Box3D's arrays reaching their working size after the first steps, not a leak (100 loads in a row leave it flat).
- **Fix:** `memory` reads `phys::count_bytes` (Box3D's own counter) too; the soak marks after the first fuzz seed.
- **Suggested real fix:** route Box3D's allocator (`b3SetAllocator`) through a std heap, so one count covers the process.

## 15. Tumbling bodies don't survive a load to the millimetre
- **Area:** Box3D / plan.
- **What happened:** saved while a stack falls, the loaded run's crates end up to 3.7 cm (bark test) or 7.4 mm (saveload) from the uninterrupted run's; running into an already toppled heap after a load diverged by 1.4 m. Box3D's contact cache (warm starting) and island sleep state aren't in the data, and stacked contacts are chaotic.
- **Fix:** tests compare tumbling scenes with a tolerance and assert the events (the bark's tick) exactly; the README states the numbers.
- **Suggested real fix:** none at the data level short of saving solver state; PLAN should say a load reproduces events and the player exactly, props approximately.

## 16. Python and Bash mangle escapes and encodings
- **Area:** toolchain (my process).
- **What happened:** a `\` in a heredoc reached Python as `\`, so `"\n"` became a real newline in ctxlang strings (three times: `unterminated literal`); Python's default encoding on Windows (cp1252) wrote an en dash into README.md as a byte that isn't UTF-8.
- **Fix:** edit scripts written with the Write tool and run from a file, `encoding='utf-8'` always; an `iconv` pass over every touched file.
- **Suggested real fix:** none in the engine; a note in the agents' docs.

## 17. Mouse counts follow the wall clock, the game clock doesn't
- **Area:** plan / render (pacing) / platform (input).
- **What happened:** turning at a constant rate through the window's mouse path judders: 223 of 719 frames turned more than 15 % off the mean (0.48–0.77° against 0.625°), though frames were shown exactly 6.94 ms apart and walking was even (0 of 719). With present-wait the loop wakes ±1 ms around the vblank, so the counts gathered between two pumps vary with the wall delta (5–9 ms), while positions move by `pace_delta`'s game clock. DESIGN.md's "orientation is ahead of the data" is right but says nothing about which clock the look is sampled on.
- **Fix:** the shell shows the look on the game clock: the pending look less this frame's motion × `carry` / its wall delta (run.ctx, `behind`); ticks still get every count. After: 0 of 719, sd 0.9 %.
- **Suggested real fix:** input timestamps finer than SDL2's milliseconds (SDL3's nanosecond event timestamps), or render handing the shell each frame's expected display time, so input can be resampled to it; DESIGN.md's Frame loop should name the clock the look is on.

## 18. After a stall the loop's wall deltas read near zero
- **Area:** render (pacing).
- **What happened:** a 36 ms F9 load was followed by wall deltas of 36, 2.6, 2.0, then 8 ms: the present queue is empty after the stall, so the next waits return at once. `pace_delta` turned that into a 157 mm catch-up step, then 0.3 ms and 0.08 ms frames (visible freezes), though FIFO shows each of those frames for a vblank.
- **Fix:** the shell knows when it stopped the world itself (a load: `Sync.builds`; F12): the next three frames advance one display interval each (`RESYNC_FRAMES`). A stall the shell doesn't cause (the OS, a debugger) still goes through `pace_delta`.
- **Suggested real fix:** render reporting how many vblanks each present actually took (present ids with `VK_KHR_present_wait`, or `VK_GOOGLE_display_timing`), and `pace_delta` advancing by that instead of reading the wall clock.

## 19. A function's context fields have no defaults
- **Area:** ctxlang.
- **What happened:** "Click to play" needs one flag in `view::build_frame`; a new field breaks every call (`trials/view_demo`, outside this brief), since calls name every field and only struct fields may default.
- **Fix:** a separate `view::add_center_line{ frame, world, message, size, scratch }` that adds the line to a built frame.
- **Suggested real fix:** defaults on fn context fields, as struct fields have (§7, rule 4), so a seam's function can grow as its structs do.

## 20. A load's 36 ms is Box3D rebuilding the height fields
- **Area:** Box3D / phys.
- **What happened:** F9 stalls 36 ms: reading and applying the delta 0.26 ms, the physics rebuild 35.6 ms, nearly all of it the four 257² height fields (BOX3D_TRIAL.md: 9 ms each). The data that drives them never changes in play.
- **Fix:** none (under the brief's 50 ms); documented in README.md, Save and load.
- **Suggested real fix:** `phys` keeping its static world (terrain, statics) across a rebuild and replacing only the moving bodies and the character, with a test that the result equals a fresh build's; or caching a cell's height field shape.

## 21. Scripts can't reverse the mouse between two ticks
- **Area:** plan (test drivers).
- **What happened:** the pending pitch could overshoot the limit between ticks and had to be undone before a turn back showed; but a script's commands run at ticks, so `mouse_rate` changes on a tick, which has just consumed the pending look: the scripted reversal measures the same before and after the fix (0 of 143 off).
- **Fix:** the clamp (input.ctx, `clamp_look_pitch`) by reasoning; `smoothness.script` keeps the reversal to guard the clamp's interplay with the game-clock look (pushing into the limit holds still at 85.0000°).
- **Suggested real fix:** a script command that acts after N frames rather than at a tick, for window-only behaviour.
