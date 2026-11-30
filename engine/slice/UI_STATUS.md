# UI transition: status

The game and the engine stop using their own 8×8-font HUD and use the repository's UI library, `ui/` (engine/PLAN.md, UI). Branch `ui-transition`, from `main` at `81f42cfd`. This file: the steps, what is verified, the numbers, the decisions, what is open.

## Steps
| # | Step | Status |
|---|------|--------|
| 0 | Baseline: before shots, frame pacing, `ui/tools/check` | done (Baseline, below) |
| 1 | Vulkan backend for `ui/`'s staged draw list in `engine/render_vk` (Slang shaders, the `ui` pass after post, headless) | not started |
| 2 | 9-slice in `ui/` | not started |
| 3 | Tweens in `ui/` | not started |
| 4 | The SDF text provider in `ui/` (FreeType's SDF render mode), in the OpenGL and Vulkan backends | not started |
| 5 | The slice's whole UI on `ui/` widgets with real text; the old HUD pass, the HUD items and `font8x8.ctx` removed | not started |
| 6 | Script commands that drive the UI by widget path and assert on it; tests with known-bad controls | not started |
| 7 | Restyle: 9-slice frames, tweens on toasts, dialogue and the quest banner, SDF titles | not started |
| 8 | Measure (UI cost, pacing, both sizes), the suite under validation, docs, friction | not started |

## Decisions
- **Where the code lives:** the backend in `engine/render_vk/ui.ctx` with its shaders in `engine/shaders/ui_*.slang`; the render seam (`engine/render`) carries a `ui_stage::Staged` in the frame and makes UI images; the game's UI in `engine/slice/ui/` (namespace `gui`), built from `game::Hud` (the view model, unchanged) into a `ui::Ui` the shell owns. The engine's seam packages depend on `ui/core` and `ui/stage` (std alone); `ui/` depends on nothing of the engine.
- **Fonts:** Alegreya Sans Medium (body), Alegreya Sans Bold (key caps), Alegreya SC Bold (titles, through the SDF provider): SIL OFL 1.1, from google/fonts at `5026800`, in `engine/third_party/alegreya-5026800/` (VERSIONS.md). Why: a humanist, calligraphic family that reads at 16 px over a 3D scene and whose small caps give titles a printed, frontier-notice look; static TTF files (the plain Alegreya serif ships only as a variable font, which `ui/fonts` doesn't instance).
- **Isolation:** every agent that builds has a worktree and branch of its own under `.claude/worktrees/` (FRICTION.md top 4: one checkout broke builds and runs); the manager merges into `ui-transition`.
- **render_demo's glyph texture:** `engine/render/font8x8.ctx` leaves the engine; the trial keeps the table as its own test pattern (its motion-vector limits were measured on it).

## Baseline (before, `main` at `81f42cfd`, RTX 4090, 144 Hz)
- Shots: `engine/slice/out/compare/ui/before_1080/` and `before_1440/` (8 shots each: `tests/ui/shots.script`, `tests/ui/shots_end.script`), validated: 0 errors, 0 warnings.
- Frame pacing, windowed, `tests/ui/pacing.script` (stand, walk to Mara, dialogue open, inventory open; 5445 frames):

| Size | Average | Max | Over 1.5× | Longest tick | Longest frame build | `hud` pass (GPU) | `frame` (GPU) |
|------|---------|-----|-----------|--------------|---------------------|------------------|---------------|
| 1920×1080 | 6.945 ms | 9.021 ms | 0 | 3.094 ms | 0.666 ms | 0.007 ms | 2.324 ms |
| 2560×1440 | 6.944 ms | 8.972 ms | 0 | 3.074 ms | 1.041 ms | 0.007 ms | 2.456 ms |

- The known regression (10.2 ms average at 1080p, 22 ms ticks at schedule changes) did not show in this script's 38 s at the outpost: its ticks peak at 3.1 ms. It is measured again at the end on the same script.

## Metrics
(filled as steps land)

## Blockers
None.

## Plan changes proposed (engine/PLAN.md is not edited here)
(none yet)
