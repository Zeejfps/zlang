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
