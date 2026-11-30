# Friction: driving the slice's UI by widget path (UI_STATUS.md step 6)

Pointer input in the window, `gui::Actions` into the next tick's Input, the script's `ui` commands
and `expect ui*`, and `tests/ui/drive.sh`.
Entry form: **Area** · what happened · workaround · suggested real fix.

## 1. No public query for "inside its panel" or "was this text cut"
- **Area:** ui/ (nodes, layout).
- **What happened:** `expect ui_inside` needs a node's panel (the nearest decorated element around it) and `expect ui_fits` needs whether a text lost anything (dots, wrapped lines past its room, a line wider than its box). A `ui::Node` has its rectangle only: no parent, no clip, no word on its text's lines. The layout knows all of it (`Element.dots`, `line_count`, `ui.layout.lines`, `parent`).
- **Workaround:** app/ui_drive.ctx reads the last frame's element tree directly (`ui.tree.elements`, `ui::tree::Kind`, `ui.layout.lines`), valid from `end_frame` to the next `begin_frame`: the node's element by id, its parents for a panel (a fill or a 9-slice), its text elements for cuts. It ties the game to ui/'s internals.
- **Suggested real fix:** `ui::get_node_parent{ ui, node }` (the nearest described or decorated ancestor's rectangle) and a `Node.cut` flag (or `NODE_CUT`) set at `finish_frame` when a text element under the node's element has dots, lost lines or overflows its room; ui/test's `expect` could then check it too.

## 2. ui/test's click steps its own frames
- **Area:** ui/ (test driver).
- **What happened:** `ui_test::click` runs `begin_frame` / `show` / `end_frame` itself with the Driver's fixed `FrameInfo`, while the game builds its frames through `gui::build_screen` (its time from the game clock, motion set per frame, the HUD from the World). The driver's three-frame click could not be called as it is.
- **Workaround:** ui/test is added to the build (std alone) and its pieces are used: `find_center` (the node's centre, refused when covered), `move_pointer`, `push_button`; app/ui_drive.ctx's `press_ui` builds the frames between them with `gui::build_screen`, as `click` does with `step_frame`.
- **Suggested real fix:** `ui_test::click` over a frame hook (`step: &fn{}` instead of the Driver and a `show`), so a host with frames of its own drives the same steps.

## 3. A failed script line stops the script
- **Area:** the slice's script runner.
- **What happened:** every known-bad control is a run of its own (a missing path, a wrong text, a narrow screen, an over-long choice, an over-long name): the first failed line ends the run with exit code 1, so one script cannot hold a control beside the checks it guards.
- **Workaround:** drive.sh writes each control as a copy of the script with one line changed (`sed`) and greps the failure's message. A headless run from the spot takes about 0.3 s, so the controls cost little.
- **Suggested real fix:** none needed at this cost; an `expect_fail LINE` wrapper would keep a control inside its script if runs grew slow.

## 4. A choice too long for the dialogue needs a content copy
- **Area:** the slice's content and tests.
- **What happened:** the overflow control needs a choice far longer than any in the game. Choices are dialogue records; there is no state or script way to change a text.
- **Workaround:** drive.sh copies `engine/slice/content` (27 MB) into its log folder and edits `dialogue/mara.rec` and `defs/entities.rec` with `sed`, then runs with `--content`. 2640 bytes of choice still fit at 1280x720 (22 lines); 6600 push the panel over the top.
- **Suggested real fix:** none needed; a content overlay option (`--content-overlay FILE`, records that replace the content's by ID) would save the copy for every test that bends one record.
