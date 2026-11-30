# UI transition: status

The game and the engine stop using their own 8×8-font HUD and use the repository's UI library, `ui/` (engine/PLAN.md, UI). Branch `ui-transition`, from `main` at `81f42cfd`. This file: the steps, what is verified, the numbers, the decisions, what is open.

## Steps
| # | Step | Status |
|---|------|--------|
| 0 | Baseline: before shots, frame pacing, `ui/tools/check` | done (Baseline, below) |
| 1 | Vulkan backend for `ui/`'s staged draw list in `engine/render_vk` (Slang shaders, the `ui` pass after post, headless) | **done, verified** (merge `61134598`): `render::Frame.ui`, `create_ui_image`, `free_ui_image`, `read_ui_stats`; `render_vk/ui.ctx`, `shaders/ui_*.slang`; trial `engine/trials/ui_demo`; `tests/ui/backend.sh` 7 of 7 PASS on the merged tree, every control failing (below). The old `hud` pass still draws until step 5 |
| 2 | 9-slice in `ui/` | **done, verified** (merge `d81ece7b`): `ui::Nine`, `draw::add_nine`, `paint_nine`, `Box.nine`, `begin_nine_panel`, `add_nine_button`; `ui/tests/nine` 15 tests, 82 checks; `ui/tools/check` passes with every earlier count kept and no earlier golden changed; gallery page Frames looked at (`ui/out/gallery-frames-1.5.png`) |
| 3 | Tweens in `ui/` | **done, verified** (merged): `ui::ease`, sampled tweens (`tween::sample_f32/color/offset`), kept tweens (`animate_f32`, `animate_color`), `set_motion` (off: every tween at its end), `Box.transform` (offset, scale about a pivot, tint) over a whole subtree; `ui/tests/tween` 27 tests, 91 checks; `ui/tools/check` passes on the three-way merge, earlier counts kept; gallery page Motion looked at mid-flight and at rest (`ui/out/motion-mid.png`, `motion-rest.png`). `map_effect` (a text effect under a transform, written in the merge) has its three tests (tween checks 91 to 106) |
| 4 | The SDF text provider in `ui/` (FreeType's SDF render mode), in the OpenGL and Vulkan backends | **`ui/` and OpenGL done, verified** (merged): `ui_fonts::add_sdf_face_file`, `TextStyle.effect` (`ui::TextEffect`: outline, glow, shadow offset), one 64 px field a glyph for every size; `ui/tools/check` passes (fonts 88 to 106 checks, stage 123 to 141, shots 157), no earlier golden or shot changed; gallery page Titles looked at (`ui/out/titles-1.5x.png`). **The Vulkan pass draws them too, verified** (merge `286663f7`): the field branch in `shaders/ui_glyph.slang`, coverage glyphs byte-identical to before; `tests/ui/backend.sh` 7 of 7 PASS on the merged tree (28 gallery pictures against OpenGL, Titles among them; 38 validated runs, 0 errors, 0 warnings); the Vulkan Titles picture looked at |
| 5 | The slice's whole UI on `ui/` widgets with real text; the old HUD pass, the HUD items and `font8x8.ctx` removed | **the UI on widgets: done, verified** (merge `1c32505d`): package `engine/slice/ui` (namespace `gui`: `make`, `draw_screen`, `find_node`; the path list in its README), `view/hud.ctx` deleted, Alegreya text, the DLLs beside the exe; manager's checks: 16 shots at both sizes validated 0 errors 0 warnings and looked at beside the before shots (`out/compare/ui/port_1080/`, `port_1440/`), text sharp in enlarged crops at both sizes, `tests/ui/dump.script` twice byte-identical, equal without a renderer and equal to the baseline exe's dump; one windowed check (Metrics). **The engine's old HUD path: removed, verified** (merge `7062a124`): `render::HudItem`, `Frame.hud`, the seam's text metrics, `render_vk/hud.ctx`, `shaders/hud.slang`, the font atlas and binding 6 (left free) are gone; `engine/render/font8x8.ctx` is now render_demo's own test table (`engine/trials/render_demo/font8x8.ctx`), its caption panel drawn through `ui::draw` into `Frame.ui`; manager's checks: the slice and four trials compile, the game's short shots validated 0 errors 0 warnings with the quest-complete shot pixel-identical to the one before the removal, the pass table has `ui` and no `hud`, render_demo's default scene validated and looked at |
| 6 | Script commands that drive the UI by widget path and assert on it; tests with known-bad controls | not started |
| 7 | Restyle: 9-slice frames, tweens on toasts, dialogue and the quest banner, SDF titles | not started |
| 7a | UI art and style (an Opus art director; Python scripts, no Codex run needed) | **art done, reviewed out of the game** (merge `d55c29fa`): `assets_src/ui/STYLE.md`, `make_art.py` (deterministic), 13 pictures and `content/ui/frames.txt` (26 KB): panel, toast, banner, choice in three states, keycap, divider, crosshair set; previews composited on the before shots looked at by the manager. In-game review: after step 7 |
| 8 | Measure (UI cost, pacing, both sizes), the suite under validation, docs, friction | not started |

## Decisions
- **Where the code lives:** the backend in `engine/render_vk/ui.ctx` with its shaders in `engine/shaders/ui_*.slang`; the render seam (`engine/render`) carries a `ui_stage::Staged` in the frame and makes UI images; the game's UI in `engine/slice/ui/` (namespace `gui`), built from `game::Hud` (the view model, unchanged) into a `ui::Ui` the shell owns. The engine's seam packages depend on `ui/core` and `ui/stage` (std alone); `ui/` depends on nothing of the engine.
- **Fonts:** Alegreya Sans Medium (body), Alegreya Sans Bold (key caps), Alegreya SC Bold (titles, through the SDF provider): SIL OFL 1.1, from google/fonts at `5026800`, in `engine/third_party/alegreya-5026800/` (VERSIONS.md). Why: a humanist, calligraphic family that reads at 16 px over a 3D scene and whose small caps give titles a printed, frontier-notice look; static TTF files (the plain Alegreya serif ships only as a variable font, which `ui/fonts` doesn't instance).
- **Units in the game:** one logical unit is 1/720 of the output's height (`FrameInfo.scale = height / 720`: 1.5 at 1080 lines, 2 at 1440), so the layout is the same at every size and every text size is a whole number of pixels (`ui/AGENTS.md`, Units).
- **The UI is view state, never simulation:** the `ui::Ui`, its fonts and its tweens belong to the shell. The UI's only way into the game is the `game::Input` of the next tick (a pressed choice is `choice = N`, the inventory button is `toggle_inventory`), the fields the keys already fill.
- **Animations and shots:** what the World timestamps (a toast's `since` and `until`) is animated as a pure function of tick + alpha; what only the view knows (a panel first seen this frame) is a tween in the `Ui`'s state. A settled `shot`, and every UI frame built for a script command headless, is built with motion off (every tween at its end), so a shot never depends on the frames drawn before it; `shot_now` shows tweens as they run.
- **The pointer:** while a dialogue or the inventory is open the window frees the mouse and shows the cursor: choices highlight under it and a click picks one; the number keys still work. Scripts press widgets by path through the same pointer events.
- **Isolation:** every agent that builds has a worktree and branch of its own under `.claude/worktrees/` (FRICTION.md top 4: one checkout broke builds and runs); the manager merges into `ui-transition`.
- **render_demo's glyph texture:** `engine/render/font8x8.ctx` leaves the engine; the trial keeps the table as its own test pattern (its motion-vector limits were measured on it).

## Testing rules (the user's, from the fifth hour on; they bind every step and every brief)
1. **Test what changed.** A UI step uses `ui/`'s own tests and `ui/tools/check`, the gallery pages, and short headless scripts that start at the spot that matters (`--state` with a hand-written delta, `near`, `teleport`) and step a few hundred ticks, with shots at 1080 and 1440 lines. No `goto` walks, no tours, no streaming or world test lines.
2. **The full suite runs once,** at the very end, before the final report. No world, streaming, living or polish line during the steps.
3. **Windowed:** at most one short check a step at 1920×1080; 2560×1440 at the end. No full playthroughs.
4. **Determinism:** two runs of one short UI script, compared.
5. A step that genuinely needs a long run says why here first.

Long runs made before these rules: the first baseline (a 38 s windowed pacing script with a walk, at both sizes) and the Vulkan pass's `backend.sh` (its "game unchanged" line plays the playthrough once; run twice by the manager, at the two merges).

## Baseline (before, `main` at `81f42cfd`, RTX 4090, 144 Hz)
- Shots: `engine/slice/out/compare/ui/before_1080/` and `before_1440/` (8 shots each: `tests/ui/shots.script`, which stands at the start and then beside Mara by `near`, about 150 ticks, and `tests/ui/shots_end.script` from `tests/state_start.delta`), validated: 0 errors, 0 warnings.
- Frame pacing, windowed, `tests/ui/pacing.script` (17 s: beside Mara with the prompt, the dialogue open, the inventory open; 300 ticks each):

| Size | Average | Max | Over 1.5× | Longest tick | Longest frame build | `hud` pass (GPU) | `frame` (GPU) |
|------|---------|-----|-----------|--------------|---------------------|------------------|---------------|
| 1920×1080 | 6.945 ms | 10.264 ms (one frame, in the segment after the `near` teleport; the dialogue and inventory segments peak at 8.95 and 8.75) | 0 | 0.309 ms | 0.844 ms | 0.007 ms | 2.269 ms |
| 2560×1440 | measured at the end, beside the after run (rule 3) | | | | | | |

- The first baseline, a 38 s script with a walk to Mara (5445 frames): 6.945 ms average, 9.02 max at 1080; 6.944 and 8.97 at 1440; `hud` 0.007 ms at both.
- The known regression (10.2 ms average at 1080p, 22 ms ticks at schedule changes) did not show in either script at the outpost: their ticks peak at 3.1 ms. It is not measured further here: a session long enough to cross schedule changes is a world run (rule 1).

## Metrics
- **The UI pass against `ui/`'s OpenGL backend** (`tests/ui/backend.sh`, manager's run on the merged tree): 16 gallery pictures (4 pages, dark and light, scale 1 and 1.5): 6 identical, 10 differ by 1 level on 1 to 8 antialiased line pixels (the same triangles rasterised mirrored: Vulkan's framebuffer is top row first; drawn upside down and flipped back, all 16 were identical). The extra scene (rounded and rotated images, additive blend, a rounded clip, lines with each cap): 11 pixels differ at scale 1, 4 of them by up to 54 levels where a round-capped line crosses a rounded clip's corner (`ui/shaders/canvas_shape.frag.glsl` takes `fwidth` after its clip discards, undefined in GLSL; the Slang port is the defined one). Validation: 25 runs, 0 errors, 0 warnings.
- **After the shape shader's fix** (`fwidth` before the clip discards, in `ui/shaders/canvas_shape.frag.glsl` and the Slang port): the extra scene against OpenGL differs by at most 1 level at scale 1 and 4 at 1.5 (it was 54); the limit went from 64 levels to 4.
- **The game's UI, plain look, after the port** (`tests/ui/pacing.script` windowed at 1920×1080, the prompt, dialogue and inventory states; 41 shapes, 223 glyphs): CPU 0.06 ms a frame to build (widgets, layout, emit) and 0.02 ms to stage; GPU `ui` pass 0.007 ms (the old `hud` pass: 0.007 ms). Frame pacing 6.944 ms average, 9.71 ms max, 0 frames over 1.5× (the baseline exe run back to back: 6.948, 10.84, 2 over; an earlier run of the new exe alone had 16 frames over 1.5× while other sessions loaded the machine, and did not repeat).
- **The `ui` pass's GPU time, the gallery** (a tool-sized UI, about 450 shapes): 0.024 ms at 1920×1080, 0.031 ms at 2560×1440. An unchanged list uploads 0 bytes.

## Blockers
None.

## Plan changes proposed (engine/PLAN.md is not edited here)
(none yet)
