# ui: an immediate-mode GUI framework in ctxlang

Guide for agents working in `ui/`. [PLAN.md](PLAN.md) is the design and the staged plan (read its
sections 1, 2 and 6, and your stage in section 7); this file is the rules, the commands and the
layout. The language is in [ctxlang/docs/quickref.md](../ctxlang/docs/quickref.md) (start there) and
`ctxlang/docs/spec.md`, the building and style rules in `kotor/AGENTS.md`; this file only adds what
is particular to `ui/`.

## What it is

The application describes its whole UI every frame and widgets return what happened. The core emits
a **draw list** (plain data: rect, image, text, line, host shapes with a clip table); a staged level
turns that into ZGF's instance kinds; a GPU backend draws them. The core needs std alone and calls no
backend, so the same code runs in a test with no window.

## Units: read this before writing any code here

The core works in **whole device pixels** (`i32`). This is the owner's decision (PLAN.md section 2.0,
"Units", has the reasons); it was made after the first stages were built in fractional logical units,
and the code was converted. There is one rule and it has two halves:

- **A declaration is logical units (`f32`).** `ui::Box`, `Size`, `Place`, `Insets`, `TextStyle`, the
  theme and every stock widget's options. The core converts them to pixels once, when the element is
  recorded, at the frame's one scale (`FrameInfo.scale`, device pixels a logical unit).
- **Drawing, and everything the core answers, is device pixels.** The `paint_*` calls, `ui::draw`,
  `get_rect`, `measure_text`, `measure_line`, `get_pointer`, `Interaction.drag_x`, a node's rectangle,
  hit regions, scroll offsets, `Requests.text_rect`. Rectangles, positions, border widths and a text's
  size are `i32`; a line's end points and width, corner radii, angles and uv are `f32`.

The conversions, which are the same ones the core uses, so a widget that converts a length itself gets
the pixels an element declared with that length gets:

| Call | For | Rule |
|---|---|---|
| `ui::to_pixels{ ui, length } -> i32` | a size, padding, gap, border width | the nearest pixel, a half away from zero; never 0 unless the length is 0 (1 unit is 1, 1, 2, 2, 2 pixels at scales 1, 1.25, 1.5, 1.75, 2) |
| `ui::to_pixel_position{ ui, position } -> i32` | an offset | the nearest pixel, a half up: `floor(v * scale + 0.5)` |
| `ui::to_font_size{ ui, size } -> i32` | a text size | a whole pixel size, the nearest, at least 1 (13 units is 13, 16, 20, 23, 26 pixels at scales 1, 1.25, 1.5, 1.75, 2); `ui::scale_font_size{ size, scale }` is the same rule where there is no `Ui` |
| `ui::to_pixels_f32{ ui, length } -> f32` | a radius, a line | scaled, not rounded |
| `ui::place_pixels{ rect }`, `ui::fix_pixels{ size }` | a placement or a size already in pixels | taken as given |

What follows from it, and what a reviewer checks:

- No snapping anywhere: nothing rounds at emit or at staging (but the edges of an element under a
  transform, which emit maps to whole pixels by one rule, below), and nothing converts pixels back to
  logical units. If you find yourself writing `/ scale`, stop: the one place a widget divides by the
  scale is to turn a pixel drag into a change of a logical value it stores.
- Ints and floats never mix implicitly, so most unit mistakes do not compile. The ones that do are
  the `f32` quantities (a radius, a line): record a golden or a screenshot at scale 1.5 as well as at
  1, where logical units and pixels are the same numbers and hide the mistake.
- Text has one rule and no flag: a text's size is whole pixels, an outline font is shaped at it, a
  glyph table is magnified by size / height with every glyph put on whole pixels (`ui::lay_glyphs`),
  and only the pen inside a run is fractional. KOTOR text drawn through the framework does not
  reproduce `lib/gui`'s fractional sizes (the owner's decision, PLAN.md section 2.7): do not add a
  path that keeps a text size or a glyph between pixels. The one quad that is not whole pixels is a
  distance-field glyph's: its field is scaled to the text's whole pixel size and put from the pixel
  its pen rounds to, as a coverage glyph is, but its width and bearings are the field's times
  size / field (PLAN.md section 2.7, "Distance fields").
- Dots mean "may be cut". A single line marked `Overflow::ellipsis` with a FIT width is laid out as
  GROW capped at its own width: it gives room up when its row is short, shared alike with every
  other child that may (a stock label is one). Text that must never be cut (a status bar's counts)
  is left `Overflow::clip`, which keeps its width; the comment at `ui::Overflow` and the status-bar
  check in `ui/tests/layout/flow.ctx` show both.
- A size never depends on a position. Where pixels are divided, say who gets the remainder (the first
  children when sharing, rounded down when centring), as the comment at the top of
  `ui/core/layout.ctx` does for the layout.
- Integer `+`, `-`, `*` and an `@as` from a float panic on overflow. Sums of pixels a program could
  make large go through `ui::add_pixels`, `sub_pixels` or `hold_pixels` (an `i64` sum held to
  `ui::MAX_PIXELS`, a thousand million), and a float becomes a pixel only through `ui::floor_pixels`,
  `ceil_pixels`, `round_pixels` or the conversions above, which take NaN as 0 and hold what is out of
  range. Test the extremes: `i32` max, a negative size, a scale of 0 or NaN.
- A test compares rectangles with `==`, never with a tolerance.
- A 9-slice (`ui::Nine`, PLAN.md section 11.1) is image shapes only: no draw command, instance kind
  or shader of its own. Its corners and tiles are lengths by the length rule (`ui::scale_nine`),
  never a texel size rounded first; its pieces cover the rectangle exactly at any size and position;
  a last tile is cut by its rectangle and its uv, never by a clip entry; and a frame comes in through
  a call or a `Box`, never through the theme (a theme holds no images).
- Animations read the frame's time only: a kept tween (`animate_f32`, `animate_color`) runs by the
  sum of the frames' `dt` (`get_frame_time`), a sampled one (`ui::Tween`) by the time its caller
  gives, and nothing in `ui/` reads a clock. Motion off (`set_motion`) puts every tween asked
  through the Ui at its end, so a settled picture never depends on the frames before it.
- A transform (`Box.transform`, PLAN.md section 11.2) is applied at emit only, never in the layout:
  a rectangle's edges are mapped one by one to the nearest pixel (so what touched still touches),
  a text's size stays a whole pixel size, borders and a nine's corners go by the length rule, radii
  and lines scale exactly, and hit regions follow what is drawn. A transform of nothing emits the
  same bytes as none: a change to emit keeps every golden.
- A widget whose pixel sizes come from its own last width (a table's columns from last frame's
  `get_rect`) declares the part that holds them `take{ 1.0 }` of itself, not a fixed size: a part
  counts for nothing when its parent is fitted, so the widget follows its parent and is never held
  at its own last width.
- A splitter's sizes are the program's, kept in logical units (`SplitSize::keep`) or as a fraction
  (`share`), never as pixels; a bar's drag works as a window's (below).
- A list whose rows are many or tall is a row list (`begin_row_list`, PLAN.md section 12.11): the
  program owns the cache of heights (`RowCache`) and a long text's line breaks (`TextLines`), on its
  heap; a frame records only the rows and lines in view, so its buffers never grow with the
  content. Never record a long transcript or log into a plain `begin_scroll`. A test steps frames
  until one asks for no other (`Requests.animating`): a list measures what it drew in the next frame.
- What is selected in a list is the program's, by its rows' own keys (`RowSelection`, PLAN.md
  section 12.21), never by their places: it is told when the rows change (`sync_row_selection`) and
  a frame looks up only the rows it records. A column's width the user set is the program's too, in
  logical units, 0 for the column's own.
- Strokes that go on from one another (a graph's lanes from row to row) are `paint_curve`s with butt
  ends on whole pixels: each is one shape, cut square exactly at its ends, as a `paint_line` with
  `Cap::butt` is. A shape added to `Cmd` is matched in
  emit, the staged level and the dump, and its shader kind in every port of `canvas_shape`.
- Text on a grid of cells (a terminal's, PLAN.md section 2.7, "Cells") is one element however many
  cells it has: `measure_cells`, `fit_cells`, `paint_cell_grid`, then `paint_cells` a run of one
  style, never a paint a cell. Its boxes, blocks and Braille are shapes in the glyph atlas
  (ui/stage/cell_shapes.ctx): a new one is cut with `cut_at` and `get_band`, so that it joins, and
  ui/tests/cells checks its edges. Its buffers start small and grow on the heap a program gives the
  Ui (`ui::give_heap`) and the staged level (`ui_stage::give_heap`): a terminal gives both.
- Selectable text (PLAN.md section 12.12) keeps its ends as the program's places, a row's key, a
  text of the row (`part`) and a byte (`ui::TextSpot`), in a `TextSelection` the program owns, never
  as pixels or elements, so a selection lives through scrolling, rows added and rows never recorded.
  A copy asks the program for each text by key and part (`copy_selection`'s `text_of`): text that is
  not drawn this frame comes from the program's data, never from the frame. A scope's rows are all
  of its rows (a transcript's every entry, `SelectOpts.first` placing the list's loaded rows among
  them), and a selectable text is recorded inside its row's list item.
- The multi-line editor's text is the program's (PLAN.md section 12.13): a `ui::TextEdit` on its
  heap holds the bytes, their breaks, the undo history and the caret, and grows with no most but
  what the program sets. The program changes it only through `set_edit_text`, `insert_edit_text`
  and `select_edit_text`, never by writing its bytes, so the history and the breaks know. An edit
  tells the breaks what it changed (`text::Change`, `splice_text_lines`) and never breaks the text
  again whole; a step of the caret goes by the line it is on (`Field.lines`), never the whole text.
  Editing is the text field's (`field::Field`, `edit_field` with the editor's `KeyFn`): a behaviour
  the two share goes in field.ctx once.
- Markdown is `ui/markdown`'s (namespace `ui_md`, PLAN.md section 12.14) over `md/core` (namespace
  `md`, outside `ui/`, no UI): `ui/core` and `ui/widgets` name neither, and what the core gained for
  it is neutral (runs of styled text, `text::wrap_runs`; a tall element drawn a view at a time,
  `begin_long_view`; a selectable text its caller lays out, `begin_drawn_text`; the theme's other
  faces, `get_style_font`). The program owns a `ui_md::Doc` a text, with md's tree and its layout;
  a text that grew is read and laid out again from its last top-level block, never whole. A
  selectable markdown's bytes are its source, so a copy is the markdown selected. Bold, italic and
  monospace are faces the program registered (`Theme.styles`); ui never makes one.
- Code is coloured by `syntax/core` (namespace `syntax`, outside `ui/`, no UI: lexers a line at a
  time from a kept state, `syntax::Text` a whole text's spans) through `ui/code` (namespace
  `ui_code`, PLAN.md section 12.15), the one package that names both: `ui/core` and `ui/widgets`
  have only the theme's colours by role (`Theme.code`, `ui::CodeRole`, `get_code_color`). Spans
  are made when the text is laid out or changes, never when a frame draws: a frame reads the kept
  spans of the lines in view and takes their roles' colours from the theme as it is; a layout
  made again keeps the colourings of lines that come again as they were. A program sets a hook with
  `ui_md::set_colors`, never by writing `Doc.colors` (the layout's key counts it). Every code role
  has a text's contrast (4.5) on the field and on the selection in each palette, seen opaque
  (`list_contrast_pairs` lists them).
- Pictures (PLAN.md section 12.16) are decoded by `image/core` (namespace `image`, outside `ui/`,
  std and png only) and shown by `ui/picture` (namespace `ui_pic`), the one package that names
  both; `ui/core` and `ui/widgets` name neither. The core calls no backend for a texture: a widget
  asks for one by ticket (`ask_image`), the host makes it after the frame (`take_upload`,
  `finish_upload`), the widget takes it later (`take_image`) and gives it back (`release_image`).
  A picture is drawn from a texture of its pixels averaged down to exactly the device pixels it is
  drawn at (a rendition, made again only when that size changes), never shrunk by the GPU; its
  pixel is a logical unit. A program frees what it drops (`ui_pic::free_picture`), and a test
  counts the driver's `images_made` against `images_freed`. A decoder checks a size against its
  `Limits` before it allocates and fails on bad data, never panics.
- Files dropped and pictures pasted come as host events (`drop_begin`, `drop_file`, `drop_end`,
  `paste_image`), copied at the push onto the program's heap; a drop goes to the topmost target
  (`accept_file_drop`) of the last frame under its point. SDL2 sends a drop's events only when the
  files are let go, with no place: never write a widget that needs the place during the drag.
- Desktop notifications (PLAN.md section 12.17): the host shows what it is given and reports a
  click (`Event::notice_clicked{ tag }`, no window's); when to show one is ui/desk's rule
  (`ui_desk::notify`: none while any window of the program has the focus), never a program's own
  check. A program says what a tag names (zultree: a thread) and names itself once
  (`Options.notices`). An OS callback that runs on a thread of its own (Windows' Activated
  handler, macOS's delegate) only pushes the click event through `Waking`; the host's table it
  points into lives on the host's heap, or, for what the OS may call after the host closed, is an
  object that counts its references and frees itself (Windows' `ComBox`) or holds copies of what
  it calls (macOS's delegate). An offscreen host shows none (`kept`): a script or a test never
  puts a notification on the user's screen. A program's own times run on the loop's ticks
  (`ui_desk::ask_tick`, `ui_desk::get_time`), never on a window's frames: a minimised window
  draws none.
- The folder picker (PLAN.md section 12.20), and the file picker, `ui_sdl::ask_file`, which is the same
  for one file that is there: `ui_sdl::ask_folder` never blocks the frame loop, and
  its answer is an event to the window that asked (`Event::folder_answered{ ticket, path }`, null for
  Cancel), one ask a window. Never show a modal OS dialog on the window's thread: Windows' picker
  runs on a thread of its own, owned by the window (checked right before Show), and writes its
  answer into a box it shares with the host's record, counted atomically; macOS's is a sheet whose
  block the runtime copies (copy and dispose helpers hold the box); Linux's another process (the
  portal, never waited on: match rules sent with no error; zenity). Everything a picker owns is its
  record's, which outlives the window's slot and is ended with the window (`end_folder_asks`) and
  the host. The wake event carries nothing: a lost one loses no answer. What runs on a thread the
  host did not make takes no capability: it calls through pointers the window's thread loaded and
  points into nothing of the host's. An offscreen host, and a scripted
  run (`keep_folder_asks`), keeps the ask and shows nothing; a script answers it (`folder PATH`,
  `folder cancel`), a test with `answer_folder`.
- A Ui's per-frame buffers stay small and fixed; what may be large (a copy, a paste) starts at its
  `Capacity` and grows on the heap the program gives (`ui::give_heap`), never as a default the size
  of the largest use: a program makes ten Uis for its floating windows. Input is applied in the
  order it came: a widget whose stroke ends its part of the frame (Enter that submits, Tab that
  moves the focus) puts the rest off to the next frame (`carry_input`), never takes it.
- A floating dock window's place is a `ui::Placement` (its monitor's name, its position from that
  monitor's top left and its size, in that monitor's units), kept in the dock's layout; the host
  turns it into window coordinates by 12.5's placement rule and back, never the widget.
- A window's place and size are logical state. A drag adds the pointer's pixels to the pixel place
  it had at the press and stores the result over the scale, which converts back to the same pixel:
  that, not adding `drag_x / scale` to a logical value, is what keeps a dragged window from drifting.

## Rules

1. **`ui/` stands alone.** No `build.ctx` under `ui/` may name a `kotor` path, and nothing in `ui/`
   adds a directory under `kotor/`. A program composes the packages it needs. The kotor side
   (`kotor/lib/ui_kotor`, `kotor/lib/kui`, `kotor/tools/uicompat`) depends on `ui/`, never the other
   way.
2. **Function names are verbs** (`add_rect`, `write_list`, `format_fixed`, `from_literal`). Types,
   consts and namespaces follow the plan.
3. **Widget calls cannot fail**, so there is no `try` on one. Overflow drops the item and counts it
   (`DrawList.dropped`, `ui.stats.dropped`); misuse is recorded in `ui.problems`, never a panic. A
   test asserts after every frame that nothing was dropped and no problem was recorded.
4. **No parsing of ctxlang outside the compiler.** Tools and tests never lex or parse ctxlang and
   never mirror the compiler driver; if a tool needs to know something about a program it asks the
   native `ctxc`. The tests are `#test` fns, which the compiler finds; `ui/tools/check` is a plain
   bash script that runs `ctxc test` on each package and the programs. No Python in any test path:
   the driver, the script reader and the golden compare are ctxlang.
5. **No "for now", "later" or "v1" in code or docs.** Implement what the stage specifies or say why
   you could not.
6. **Do not touch `ctxlang/`** (compiler, std). A compiler or std problem: write a minimal
   reproduction outside the repository, work around it inside `ui/` if that is cheap, and report it.
7. **Do not commit unless the owner asks.** Leave work in the working tree. Build outputs never land in
   tracked paths: `git status` after a run lists only source files and goldens.
8. **Stage discipline.** A stage touches only the files its entry in PLAN.md section 7 lists. A file the
   stage does not list, or a change outside `ui/` and `kotor/tools/uicompat/`, is a reason to stop and
   report, not to do it.
9. **Language habits that matter here.**
    - One widget call per statement. An argument may not change a place another argument of the same
      call reads or changes, so compute a nested widget call in a `let` first.
    - A call's `..` forwards same-named fields; punning (`&ui`) works by name only, so the context
      parameter is named `ui` everywhere and the draw list `list`.
    - Escape checks do not catch a stack slice stored through a call: text that outlives the call is
      copied into the frame's text arena (`ui::draw::add_text` does).
    - Format numbers with a spec: `ui::write_fmt{ &ui, text = @fmt("{:.1} %", v) }`; every sink takes every spec.
      A golden writes a float with the recorder's `write_number` (trimmed: `10`, `0.5`) or a precision.
    - Files stay a few thousand lines at most (a file is the unit of recompiling).

## Commands

In **Git Bash** (PowerShell's `bash` is WSL's); the commands below are written from the repository
root, and every `ctxc test` of a package works from any working directory (give its path as `ctxc`
takes it from there). The wrapper builds the compiler on first use; a cached rerun of a small
program takes about 0.1 s.

```
kotor/tools/ctxc test ui/tests/draw                    # stage 0: draw list, recorder, formatting, the unit conversions
kotor/tools/ctxc test ui/tests/text                    # stage 1: fonts, measuring, wrapping, caret
kotor/tools/ctxc test ui/tests/stage                   # stage 2: instances, atlas, batching; writes ui/out/stage-atlas.png
kotor/tools/ctxc test ui/tests/fonts                   # stage 4: FreeType and HarfBuzz; UI_FONT, UI_CJK_FONT, UI_OLDSTYLE_FONT name the faces
kotor/tools/ctxc test ui/tests/layout                  # stages 5 and 6: the Ui, ids, the tree, layout, emit, the pixel properties
kotor/tools/ctxc test ui/tests/input                   # stage 7: input, interaction, focus, state, nodes, the driver
kotor/tools/ctxc test ui/tests/layers                  # stage 8: overlays, windows, modals, popups, tooltips, scroll regions
kotor/tools/ctxc test ui/tests/widgets                 # stages 9 to 12: the stock widgets (basic.ctx, windows.ctx, data.ctx, keys.ctx, split.ctx)
kotor/tools/ctxc test ui/tests/dock                    # stages 12.4 and 12.6: the dock's layout without a Ui (random moves, saving, floating roots) and the widget scripted, across two Uis too; a tab's most (long.ctx)
kotor/tools/ctxc test ui/tests/nine                    # 9-slice pictures (PLAN.md section 11.1): add_nine, Box.nine, the framed widgets
kotor/tools/ctxc test ui/tests/tween                   # tweens (PLAN.md section 11.2): curves, sampled and kept tweens, motion off, Box.transform
kotor/tools/ctxc test ui/tests/rows                    # 12.11: the row list (heights cached, the anchor, the pin, the bar, extremes), the long text, the cost as content grows; goldens rows-1x, rows-1.5x
kotor/tools/ctxc test ui/tests/select                  # 12.12: selectable text (bytes hit, drags across rows, autoscroll, words, keys, copy, goldens select-1x, -1.5x, -en-XA; UTF-8 and CJK in real fonts, skipped without them)
kotor/tools/ctxc test ui/tests/edit                    # 12.13: the multi-line editor (every key and pointer action, undo, growth and its view, the menu, a megabyte typed after, splices as a whole break; goldens edit-1x, -1.5x, -en-XA; UTF-8 and CJK in real fonts, skipped without them)
kotor/tools/ctxc test md/tests                         # 12.14: md (outside ui/): the CommonMark spec's examples (651 of 652; spec.ctx lists the one left out and why), GitHub's extensions, every node's source bytes, a text grown in random pieces read as whole
kotor/tools/ctxc run md/tools/punct -- UnicodeData.txt 16.0.0   # 12.14: md/core/punct.ctx, Unicode's punctuation, from the UCD's file of that version
kotor/tools/ctxc test ui/tests/markdown                # 12.14: markdown shown (ui/markdown): goldens markdown-1x, -1.5x, picks and copies across blocks, links, code blocks scrolled and copied, streaming laid out as whole, a megabyte's frames; 12.15: code coloured (goldens markdown-code-1x, -1.5x, no frame colours again, a growing block as whole)
kotor/tools/ctxc test syntax/tests                     # 12.15: syntax (outside ui/): each language's golden token dump, random edits and growth read as whole, states over lines, names, a megabyte of each
kotor/tools/ctxc test image/tests                      # 12.16: image (outside ui/): each format's samples (samples/, made for this repository) against reference PNGs and golden checksums, malformed and cut files, the limits, the writers, the scaler
kotor/tools/ctxc test ui/tests/picture                 # 12.16: pasted pictures (the editor, Ctrl+Shift+V), dropped files' targets, textures by ticket and their lifetime, thumbnails and the view at scales 1 and 1.5
kotor/tools/ctxc test ui/tests/desk                    # 12.10: ui/desk's loop on a headless desk, woken from another task (a wait with no end ended, many wakes one turn, ask_tick); 12.17: notifications by the focus rule, a click to the program; 12.20: the folder picker's asks kept and answered to their window, a picker's event, a script's folder lines; needs an OpenGL window, else skipped
kotor/tools/ctxc test ui/tests/sdl                     # the SDL host's conversions, from raw SDL_Event bytes to a Ui, the placement rule (12.5) with monitors as rectangles, the pointer's look (12.9: the drawn hands from Lucide through FreeType), notifications' bytes (12.17: a toast's XML, D-Bus messages against jeepney's, the tags, a click's event), and the folder picker's (12.20: IFileOpenDialog driven through its table against objects of the test's own, the portal's OpenFile and Response against jeepney's, zenity's words) (no window)
kotor/tools/ctxc test ui/tests/cells                   # 2.7, "Cells": the shapes' joins at every cell size, a grid recorded and staged (goldens cells-1x, -1.5x), real monospace faces kept in their cells (skipped without one)
kotor/tools/ctxc run ui/tools/cells_bench              # how long a grid of 200 by 60 cells takes to record and stage
kotor/tools/ctxc test ui/tests/shots                   # stages 3 and 4: pictures from the OpenGL backend in ui/out (UI_SHOTS_DIR); look at them
kotor/tools/ctxc test ui/tests/widgets slider          # only the tests whose names contain `slider` (any number of filters)
kotor/tools/ctxc test ui/tests/widgets --list          # the tests, FILE:LINE: NAME, without running them (also -v, --jobs N, --timeout S)
kotor/tools/ctxc test ui/tests/draw -- --update-goldens   # rewrite the goldens after an intended change (any package; everything after `--` is the tests')
kotor/tools/ctxc test ui/tests/widgets slider -- --update-goldens   # the goldens of the tests that match, only
kotor/tools/ctxc test ui/tests/fonts --no-skips        # exit 1 if a test was skipped (a machine that must lack nothing)
UI_FONT=C:/no/such.ttf UI_OLDSTYLE_FONT=C:/no/such.ttf kotor/tools/ctxc test ui/tests/fonts   # every test but the tags' skipped, each with its reason: `27 run, 1 passed, 0 failed, 26 skipped`
kotor/tools/ctxc check ui/tests/widgets                # the front end alone: every error of the package, nothing built (about 3 s)
kotor/tools/ctxc run ui/samples/demo_gl                # the gallery in a window
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Windows --theme light --scale 1.5 --shot ui/out/windows.png
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --script ui/samples/gallery/tour.txt --shot ui/out/tour.png
kotor/tools/ctxc run ui/samples/tasks                  # stage 13: the desktop application, in a window
kotor/tools/ctxc run ui/samples/tasks -- --headless --script ui/samples/tasks/tour.txt   # its walk-through; ui/out/tasks-*.png
kotor/tools/ctxc run ui/samples/tasks -- --headless --lang en-XA --shot ui/out/tasks-en-XA.png   # in the test language (PLAN.md section 12.2)
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --lang en-XA --page Data --shot ui/out/gallery-Data-en-XA.png
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Split --scale 1.5 --shot ui/out/gallery-Split-1.5x.png   # the splitter (PLAN.md section 12.3)
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Data --script ui/samples/gallery/data.txt   # columns resized, rows selected, a graph painted in a cell (PLAN.md section 12.21): ui/out/gallery-Data-history.png
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page List --script ui/samples/gallery/list.txt   # the row list (PLAN.md section 12.11): ui/out/gallery-List-*.png
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Editor --script ui/samples/gallery/editor.txt   # the multi-line editor (PLAN.md section 12.13): ui/out/gallery-Editor-*.png
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Markdown --script ui/samples/gallery/markdown.txt   # markdown and its code (PLAN.md sections 12.14, 12.15): ui/out/gallery-Markdown-*.png
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Images --script ui/samples/gallery/images.txt   # pictures dropped and shown (PLAN.md section 12.16): ui/out/gallery-Images-*.png
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Notices --script ui/samples/gallery/notices.txt   # desktop notifications (PLAN.md section 12.17): ui/out/gallery-Notices-*.png; in a window, press Notify and switch away
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Cells --size 1040x780 --script ui/samples/gallery/cells.txt   # a grid of cells (PLAN.md section 2.7, "Cells"): ui/out/gallery-Cells*.png
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Dock --shot ui/out/gallery-Dock.png   # docking (PLAN.md section 12.4); a --script of move, down, move, frames shows a drag's preview
kotor/tools/ctxc run ui/samples/windows                # several windows (PLAN.md section 12.5): drag a card between two, an owned window, a preview
kotor/tools/ctxc run ui/samples/windows -- --headless --script ui/samples/windows/tour.txt --shots ui/out   # its walk-through; ui/out/windows-*.png, one a window
kotor/tools/ctxc run ui/samples/windows -- --headless --script ui/samples/windows/over.txt --shots ui/out   # a card from the main window held over the second
kotor/tools/ctxc run ui/samples/windows -- --headless --scale 1.25 --second-zoom 1.5 --shots ui/out   # each window at its own scale
kotor/tools/ctxc run ui/samples/windows -- --dock --layout ui/out/windows-dock.json   # floating dock windows (PLAN.md section 12.6; dock.ctx says what to try)
kotor/tools/ctxc run ui/samples/windows -- --dock --headless --script ui/samples/windows/dock-out.txt --shots ui/out   # a tab held outside: the outline in windows-dock-preview.png
kotor/tools/ctxc run ui/samples/windows -- --dock --headless --script ui/samples/windows/dock.txt --layout ui/out/windows-dock.json --shots ui/out   # torn off, joined, split, written (needs room right of the main window)
kotor/tools/ctxc run ui/samples/windows -- --dock --headless --script ui/samples/windows/dock-over.txt --layout ui/out/windows-dock.json --shots ui/out   # read back: the window where it was, a tab over it
kotor/tools/ctxc run l10n/tools/strings -- ui/strings ui/core/strings.ctx ui::tr        # after editing ui/strings/*.ftl
kotor/tools/ctxc run l10n/tools/strings -- ui/samples/gallery/strings ui/samples/gallery/strings.ctx gallery::tr
kotor/tools/ctxc run ui/tools/lucide -- ui/icons/lucide ui/widgets/lucide.ctx   # after replacing the vendored Lucide font: ui::lucide's names
kotor/tools/ctxc run ui/tools/lucide -- ui/icons/lucide ui/widgets/lucide.ctx --check   # exit 1 if lucide.ctx is not what the map gives
kotor/tools/ctxc test l10n/tests                       # l10n itself: the generator's checks, CLDR's plural samples, the chain, numbers
kotor/tools/ctxc run kotor/tools/uicompat              # ui built beside kotor's libraries
kotor/tools/ctxc run kotor/tools/uispike -- --headless --out kotor/out/uispike.png     # the gallery through kotor's renderer
kotor/tools/ctxc run kotor/tools/uispike -- --headless --font C:/Windows/Fonts/segoeui.ttf --against ui/out/gallery-basic.png
                                                       # the same in an outline font, against demo_gl's picture: 0 pixels differ
ui/tools/check                                         # everything: the shader check, the icon names, `ctxc test` on every package, the three tours, uicompat
```

In a browser, by WebAssembly and WebGL 2 (Emscripten's SDK; a browser with 64-bit WebAssembly memory):

```
python ui/tools/build_web.py --out out/web                # ui/samples/demo_gl as a page; --quick builds it far sooner, --names keeps names in stack traces
python -m http.server -d out/web 8000                     # then http://localhost:8000/?arg=--page&arg=Text
node ui/tools/drive_web.mjs out/web click=66,174 shot=out/web.png     # in headless Chrome, with real input
python ui/tools/build_web.py ui/web/tests/threads --out out/threads && node ui/tools/drive_web.mjs out/threads end     # its last lines: 0 failed, ended with 0
python ui/tools/build_web.py ui/web/tests/ends --out out/ends     # then as ui/web/tests/ends/main.ctx says: how a program ends
```

`ui/sdl/web` is the page's layer of `ui_sdl`. `ui/web` is what SDL and the C library lack there: ctxlang
that C calls by name (`#c_export`), and `page.js`, what only the browser's JavaScript can do. `ui/gl_es` is
`ui/shaders` made GLSL ES 3.00 by `build_shaders`. A program's own shaders run in both as they are
when they begin with `"#version 410\n"` as a literal of its own and give what passes between their
stages no location (`ui_gl::compile_shader`). A script (`--headless --script`) uses none of the
browser's events: test a change to waiting or input with `drive_web.mjs`'s steps. Threads take turns on
the page's one (`ui/web/threads.ctx`): a task that computes for long holds the page up. A package with a
folder for each system may have a `web` one, else a page has its `linux` and `posix`. A page is one
window: `ui_sdl::HAS_MANY_WINDOWS` is false, and docks open none. Nor does its user see folders
(`HAS_FOLDERS`): `ask_file` gives a copy of what was picked, `give_file` downloads one, and a page asks
before it closes with work that isn't saved (`note_unsaved`). With `build_web.py --keep NAME` the files
of the program's home stay in the browser, for one page at a time.

demo_gl's options: `--font PATH` (default the platform's, `C:/Windows/Fonts/segoeui.ttf` on
Windows), `--icons PATH` (the icon font; default Lucide's, `ui/icons/lucide/lucide.ttf` from the
repository's root; without one the marks are lines), `--theme dark|light|system` (system: the OS's choice, followed as it changes; the title
bar follows the palette shown), `--page TITLE` (a listed gallery page: Basic, Text, Windows, Data, Frames, Titles, Motion, Split, Dock, List, Editor, Markdown, Images, Notices, Cells),
`--scale S` (device pixels a logical unit; in a window, the monitor's scale times S), `--size WxH`
(the surface in logical units, default 1040x720), `--lang TAG` (the language, a BCP 47 tag;
`en-XA` is the test language; default the OS's languages), `--script PATH` (drive the gallery with a
script, then stop), `--frames N` (headless without a script: 2), `--headless` (an offscreen target
of a hidden window), `--shot PATH` (the last frame as a PNG when it stops). It exits 1 when a
frame was not well formed, GL reported an error, the font library refused something or a script
line failed. A script (`ui/test/script.ctx` has the commands: frames, wait, move, down, up, click,
drag, key, type, wheel, slide, pinch, drop, shot, folder, expect, value, text, wake, resize, idle) is how a screenshot shows a menu
open, a combo open, a tooltip or a drag in progress. `resize` and `idle` are asked of the host, and
every program on ui/desk has both (`idle 2 0 0`: two seconds of its event loop draw no frame).

tasks takes the same options but `--page` (its `--size` default is 520x620), and `--fallback PATH`
(a face for the characters the font lacks, added before the platform's). Both add the font with
`ui_fonts::add_text_face{ &lib, path }` (the `--font` path, else the platform's), take `--lang`
through `l10n::pick_tag` and `--theme` through `ui::find_theme_choice`, and add the platform's
fallback faces after the font, `ui_fonts::add_fallback_files{ &lib, script }`: the CJK faces with
the language's first (`l10n::get_script_for`), then a face of symbols that has en-XA's `⟦ ⟧`.

The options but `--page` and `--fallback` are ui/desk's (`ui/desk/options.ctx`), which demo_gl,
tasks, the windows sample and zultree's desktop app share with its loop; the windows sample adds
`--second-zoom Z` (the second window's zoom on the main's) and `--shots DIR` (every window's last
frame as `DIR/windows-NAME.png`), and `--dock` (floating dock windows instead of the cards) with
`--layout PATH` (read at the start, written whenever it changes and at the end). A program on the desk writes only its own part: the options it
adds, its fonts, and a function (`ui_desk::Program`: the desk, SDL, the console and the file
system, so a turn may save what changed) the loop calls with a window's Ui for each `ui_desk::Turn`
(`ui/desk/loop.ctx` says what each is).

**Another thread wakes the loop; nothing polls** (PLAN.md section 12.10). An idle loop waits with no
end (`Desk.most` is `ui_sdl::FOREVER`) until an event, a wake, a window's `Requests.wake` or the
program's `ui_desk::ask_tick`. A task that leaves the program something (a connection's mailbox)
calls `ui_sdl::wake{ waking = &sdl, waker }` with a `ui_sdl::Waker` made on the window's thread
(`make_waker`), bound into the task's `&thread fn`; the program gets `event{ woken }` once a turn,
then its tick, where it takes what was left. Never set a short `Desk.most` to look for data.

**Words are messages.** Every word a sample or the library draws is a Fluent message
(PLAN.md section 12.2; l10n's story is the top of `l10n/build/generate.ctx`): ui's own in
`ui/strings/en.ftl`, through `tr::` in namespace `ui` (`ui/core/strings.ctx`, generated and
checked in: run the strings tool above after an edit, and `ui/tests/draw` fails until you do), the
gallery's in `ui/samples/gallery/strings/` the same way (`gallery::tr`), tasks' in
`ui/samples/tasks/strings/` (made by its build, `tr::`). A widget or a page reads the language
from `ui.lang` (take `let lang = ui.lang` before a call that passes `&ui`); a message with
variables is a writer, `ui::write_fmt{ &ui, text = tr::header_done{ lang, done, count, _ } }` and
then `ui::take_text`. Marks (`×`, `●`), code, file names and bare numbers stay plain. Look at a
change in en-XA: text cut short loses its `⟧`, and text that is not a message shows plain. A
program that adds `ui/core` adds `l10n/runtime` too. It draws only when an event came, its state changed, a frame asked to animate or the time a frame
asked to be woken at came (`Requests.wake`: a caret blinking draws two frames a second).

**Fonts in a program.** A font that is a file is added with `ui_fonts::add_face_file{ &lib, path,
index }`: HarfBuzz maps the file, so only the pages FreeType and HarfBuzz read are resident and the
program never reads the font (the tasks sample's 20 MB fallback font adds about 0.1 MB to its working
set, measured). Do not read a font file to hand its bytes to `add_face`, which copies them whole and
keeps the copy resident; that is for a font a program holds in memory anyway. While a face is alive
its file is mapped (on Windows it cannot be written over); `release_face` or `close` unmaps it. The
rules (path encoding, errors) are the comment at `add_face_file`.

A program's text has other styles: `ui_fonts::add_style_faces{ &lib }` adds the platform's bold,
italic, bold italic and monospace faces (`StyleFaces`; Segoe UI Semibold, Italic and Semibold
Italic with Cascadia Mono or Consolas on Windows), which `make_text_ui` gives the theme
(`Theme.styles`); a desk program takes them through `ui_desk::add_styles`, which says on the console
which the platform lacks. `ui::get_style_font{ theme, style }` is a style's face, the closest
registered or the regular one when it has none: nothing in ui makes a bold or an italic.

A face is coverage (hinted, rasterised at each size: small and ordinary text) or a distance field
(`ui_fonts::add_sdf_face_file{ &lib, path, index, sdf = ui_fonts::SdfOpts{ .. } }`: each glyph made
once, at `SdfOpts.pixels`, by FreeType's SDF render mode, and scaled to every size: titles, banners,
text whose size or look animates). A program that wants both adds the file twice; both are shaped and
measured alike, so the same text lays out the same in either. Only a field face's glyphs draw an
outline and a glow: `TextStyle.effect` (logical units), `ui::paint_text_effect` and
`ui::draw::add_text_effect` (pixels) take a `ui::TextEffect`, which may change every frame. The design
and its limits are PLAN.md section 2.7, "Distance fields"; the gallery's Titles page shows it.

A font may carry OpenType features: `ui_fonts::make_font_with{ &lib, &ui, face, features }` (or
`describe_face_with` for a draw list) with `ui_fonts::Feature{ tag = ui_fonts::make_tag{ name = "lnum" }, .. }`
(`value` 1 on, 0 off; at most `MAX_FEATURES`), for lining (`lnum`) or tabular (`tnum`) figures and
the like. It is a style of the face, a handle of its own: its runs are cached apart from the face's,
its sized variants and glyphs are the face's. A feature the face lacks changes nothing.

**Cursors** (PLAN.md section 12.9, which has the table of every widget's look). A widget asks for
the pointer's look with `ui::set_cursor` when the pointer is over it (`it.hovered`) and with
`ui::hold_cursor` while it holds the pointer (`it.held`: a drag, a selection, a bar), which wins
over every `set_cursor` of the frame, so a drag keeps its look over other widgets until the button
is up; never set a held look with `set_cursor`. A control (button, checkbox, tab, menu item, row)
keeps the arrow: the hand is a link's only, the desktop's rule. Something picked up and dragged is
`grab` hovered and `grabbing` held, `not_allowed` where letting go would do nothing; a program
that works on while it can be used says `ui::show_busy`. The host shows the OS's own cursors and
draws `grab` and `grabbing` from the icon font (ui/sdl/cursor.ctx); only the window holding or
under the pointer sets the look. A test reads the look from the driver's `requests.cursor`.

**Icons** (PLAN.md section 12.8). An icon is a `ui::Icon`, a character of the theme's icon font
(`ui.theme.icons`), named by `ui::lucide` (`ui/widgets/lucide.ctx`, generated from
`ui/icons/lucide/codepoints.json` by `ui/tools/lucide`: never edit it by hand). Draw one with
`ui::add_icon{ &ui, icon, size, color }` (an element `size` units square) or
`ui::paint_icon{ &ui, icon, size, rect, color }` (pixels), or give a button or a menu item
`opts.icon`; never put a symbol character (`×`, `▾`, `⋮`, `✓`, `+`) in a label for one. A program
adds the font with `ui_fonts::add_icon_face{ &lib, path }` (null: Lucide's, from the repository's
root; or a program on ui/desk has its bytes in itself, `build::embed_file` and `Options.icon_font`) and passes it to `make_text_ui`, as ui/desk's programs do through `ui_desk::add_icons`
(`--icons PATH`). Without an icon font the stock marks (check, x, chevrons, vertical ellipsis) are
lines and other icons nothing, which is no problem. The scripted tests' Ui has the tests' icon font
(`ui_test::make_test_icon_font`, a 16-pixel square for every character from U+E000 to U+E8FF), so a
mark in a golden is a `text` shape with its character's UTF-8 bytes (`"\xEE\x86\xB2"` is `x`,
U+E1B2): check it against `lucide.ctx` when a golden changes.

**Tests.** A test is a `#test` fn (ctxlang spec section 20) in a package under `ui/tests/<name>/`,
run by `ctxc test`, each in a process of its own. The runner prints one line a failure, at the
check, with both sides of a comparison (`ui/tests/draw/main.ctx:105: fail: counts_what_does_not_fit:
rect_x_of{ cmd = list.cmds[3] } == 3: 4 == 3`) after what the test printed, and last
`tests: N run, P passed, F failed, K skipped, S not selected, C checks`; it exits 1 if a test failed
or none ran, and 0 when tests were only skipped. A package runs from any working directory: its tests
find their goldens and scratch files from `test::dir`, the directory of their own file. Filters pick
the tests whose names contain one, and `--list` names them. What follows `--` goes to every test
(`test::args`): `-- --update-goldens` is the only argument the tests read. `ctxc check PACKAGE`
(front end alone, every error, nothing built) is the quick way to see what is wrong with a package
before running it. `ui/tools/check` exits non-zero if any package, tour or uicompat does, and each
package's summary line in its output is the record of how many checks it made: a change that keeps
every test keeps every count (a check removed shows as a smaller `C`).

Writing one:

- Put it in the package of what it tests (PLAN.md section 6.2 lists them), never beside the code: a
  program that adds `ui/core` would compile it. A new package is a directory with a `build.ctx` that
  adds what it tests, `../../test` and `../support`, and links what it needs; `ui/tools/check` finds
  it by its `build.ctx`. Name a file the test reads or writes from its own directory, never from the
  working directory: `ui_check::make_path{ &t, relative, out }` is a file beside the test's file and
  `ui_check::make_out_path{ &t, name, out }` one in `ui/out` (a package is `ui/tests/<name>/`, so
  that is `../../out`).
- One coherent case a test, named for what it checks with a verb (`clicks_on_the_frame_after_the_release`,
  `wraps_as_the_golden`); a case run at two scales or in both themes is a test for each, over a
  helper that takes the scale. A test takes the capabilities it uses, a `Test` among them:
  `#test fn ... { mut t: Test, mut io: Io, mut mem: Mem } -> ! { let mut heap = ui_check::make_heap{ &mem } ... }`.
- Check with `@expect(&t, condition)` where the condition is decided, so the failure points there;
  compare values with `==` and friends so both sides are printed. A comment above the check says what
  it means. What cannot fail in a passing run (an allocation, a write into a sink) is `try`, and the
  test returns its error; a check in a helper reports the helper's own line (the language has no way
  to attribute it to the caller: spec section 13, Checks, rule 2), so a helper that checks takes
  `mut t: Test` and prints what it looked at before its `@expect`, and a helper that only decides
  returns the `bool` for the test's own `@expect`, as `compare_golden` does. A check that the next
  lines need is `@require(&t, c)`, which ends the test.
- A test that needs what a machine may lack (a font, an OpenGL window) skips itself with
  `test::skip{ &t, why }` once it finds it missing, from whatever fn finds out: `ui_check::get_latin_font`
  and `get_cjk_font`, `get_oldstyle_font` (the fonts' paths, found by `UI_FONT`, `UI_CJK_FONT`,
  `UI_OLDSTYLE_FONT`, else the platform's) and
  `skip_without_gl_window` in `ui/tests/shots` do. The runner prints `FILE:LINE: skip: NAME: WHY` and
  counts it as skipped, and the test ends there, so a `return` follows `skip` where a path must end.
  A test that must not run at all is `#test{ skip = "why" }`. The font paths stay environment
  variables: they are what a machine has once for every run, where `--update-goldens` is what one
  run names.
- Helpers that take a `Test` or exist only for tests go in `ui/tests/support` (namespace `ui_check`),
  which no program adds. `ui/test` is for what the samples use too (the driver, the script reader,
  the test font), so nothing there takes a `Test`. Pictures are written with the repository's
  `png` package (`../../../png` from a test's `build.ctx`, `png::save`), which is not under `kotor/`.

**Golden files.** A test builds something, writes it as text with `ui_rec`, and checks it with
`@expect(&t, ui_check::compare_golden{ &io, &fs, &t, name, actual, scratch })`
against `golden/<name>.txt` in the directory of the test's own file (`test::dir`), so
`ui/tests/<name>/golden/<name>.txt` from any working directory. On a mismatch the compare prints the
first differing line both ways and writes `<name>.actual.txt` beside the golden (git ignores it).
It rewrites the golden instead when the run was given the argument `--update-goldens`, which it reads
with `test::args`: `ctxc test PACKAGE -- --update-goldens` after an intended change (add filters
before the `--` to rewrite the matching tests' goldens only). An argument and not the environment
variable this was: it is in the command, where a typing mistake is seen, and it names one run. A golden is written by hand from what the test
built, or reviewed line by line against it when an update produced it: a golden that merely records
what the code printed proves nothing. The reviewer reads the git diff of goldens. Carriage returns
are ignored in the compare, so a checkout with Windows line ends still matches.

## Layout

```
ui/
  AGENTS.md PLAN.md .gitignore     (.gitignore: /out/ and *.actual.txt)
  core/       namespace ui         values, draw list, numbers, fonts and text, the Ui, ids, tree, layout, emit
    types.ctx   Rect (i32 pixels), Placement (a window's saved place, 12.5's, kept by a dock's layout), Color, Icon, Uv,
                Sides (i32), RectStyle, TextEffect, Cmd, Clip, Region, FontDef, DrawList
    draw.ctx    ui::draw: make, reset, add, add_clip, add_rect, add_image, add_line, add_text, add_text_effect, add_host
    num.ctx     pick_min/max, clamp_f32, clamp_i32; the pixel helpers: MAX_PIXELS,
                hold_pixels, add_pixels, sub_pixels, floor_pixels, ceil_pixels, round_pixels, hold_scale,
                scale_length, scale_font_size, scale_position, take_fraction
    format.ctx  format_fixed (a runtime digit count, trimmed or not, over std's fmt), format_hex, format_color
    font.ctx    the provider hook types (GlyphBitmap: coverage or a distance field), decode_char, get_font_scale;
                to_pixel_effect, fade_effect, has_effect_ink; ui::draw: add_font, has_font, get_font, add_known_text
    text.ctx    lay_glyphs, LineBox; ui::text: Cache, measure_text (i32, rounded up), sum_text, get_line_metrics,
                wrap_text, fit_ellipsis, step_caret, locate_caret, pick_index, pick_unit (the unit under x), ceil_width,
                round_metrics; rich text (12.14): Run, RunLine, Spot, Breaker, feed_unit (the breaking machine
                wrap_paragraph runs over one run), wrap_runs (runs of many faces broken as one), UnitSpan and
                find_units_in (the units of a line in an x span: what a long line draws of itself); characters,
                words and paragraphs (what the text field, the editor and a selection
                share): step_char, step_back_char, snap_char, count_chars, classify, find_next_word, find_prev_word,
                find_word_at, find_word, find_paragraph, snap_caret, Word; find_line (a byte's line among breaks,
                log(n)); Change and note_change (what edits did to a text: what an editor tells its breaks)
    strings.ctx ui::tr: ui's words in every language, generated from ui/strings by l10n/tools/strings (do not edit)
    ui.ctx      Ui (`lang`: the l10n::Lang its words are in), Capacity (`copy`, `paste`: where those buffers start), give_heap and
                grow_bytes (the copy and paste buffers grown on demand on the program's heap: a desk program gives one), Theme (its derivable roles `?Color`; `icons`, the icon font;
                `styles`, FontStyles: the bold, italic, bold italic and monospace faces; `code`, CodeColors: code's colours by
                role, 12.15), FontStyle, get_style_font, CodeRole, CODE_ROLE_COUNT, CodeSpan, CodeState, Mark, MARK_COUNT, Config, Stats, Problem, FrameInfo; make, begin_frame, end_frame; report_problem,
                report_drop; add_font, set_provider, measure_text, measure_line; the conversions (to_pixels,
                to_pixel_position, to_pixels_f32, to_font_size, to_pixel_sides, to_pixel_corners, get_scale);
                the Ui as an @fmt sink (every spec), write_fixed (a runtime digit count), take_text
    id.ctx      Id, Scope, make_id, push_id, push_key, push_key_at (a key's scope from a given id: the same ids
                wherever it is recorded), end; ui::id: the scope stack, write_path
    tree.ctx    Box (its `nine` and `transform` too), Size, Place, Insets, TextStyle, Opts (logical units; `icon`); fix, fix_pixels, take, place, place_pixels, inset;
                begin_element, add_text, add_host_slot, paint_* (pixels, paint_text_effect among them); ui::tree:
                Element (pixels), Extent, open_element
    nine.ctx    9-slice pictures (PLAN.md section 11.1): Nine (logical), NineFill, NinePixels, scale_nine, to_nine_pixels,
                get_nine_insets, paint_nine; ui::draw::add_nine (image pieces: exact cover, cut last tiles, culled to
                the clip); ui::emit::put_nine (what Box.nine draws, faded by the opacity around it)
    layout.ctx  ui::layout: solve, position: the flow solver in integer pixels (fit, grow, fix, take, min and max,
                alignment, wrapped text and dots); its rounding rules are the comment at its top
    emit.ctx    Hit, get_rect; ui::emit: emit_frame (clips, opacity, transforms, hit regions; nothing is rounded here
                but a transformed element's mapped edges)
    ease.ctx    Ease, ease: the easing curves, total (exactly 0 and 1 at and past the ends, NaN the end)
    tween.ctx   Offset, Tween, ColorTween, OffsetTween; ui::tween::sample_* (pure); sample_* through the Ui,
                animate_f32, animate_color (kept under an id, dropped a frame after nobody asks), get_frame_time,
                set_motion, has_motion; the kept tweens' subsystem (`ui.tween`)
    transform.ctx Transform (logical), TransformPixels, tint_color, MAX_TRANSFORM_SCALE; ui::emit::Mapping and the
                map_* calls emit draws through (the rules, PLAN.md section 11.2)
    host.ctx    Event (the pointer in device pixels), Key (a desktop's keys; `alt`: Alt alone), Shortcut, Cursor (CURSOR_COUNT; 12.9), Requests
    input.ctx interact.ctx focus.ctx state.ctx nodes.ctx layers.ctx scroll.ctx tween.ctx select.ctx transfer.ctx
                one subsystem each: its state (a field of Ui) and make_state, reset_state, finish_frame
    input.ctx   push_event, get_pointer, get_time, is_released, is_pressed, get_press_point and get_release_point (where a
                button's last press and release came, each as its event did), take_first_shortcut, take_key, get_keys, take_key_at, take_typed,
                take_typed_before (typed text and strokes in the order they came), get_key_ups (the keys that came up), take_paste, count_typed, count_paste,
                get_typed, get_paste (what an editor makes room for first), carry_input (the rest of a frame's input put
                off to the next, in its order: after the editor's Enter or Tab), set_cursor,
                hold_cursor (what holds the pointer: wins while a button is down), show_busy (`progress` for the arrow),
                is_keyboard_held (a text field, a modal or a popup held the keys at the last frame's end),
                is_layer_up (a modal or a popup was up), take_shortcut_stroke (ShortcutStroke: a shortcut and whether it repeated),
                set_text_input, copy_text (into the copy buffer), copy_whole_text (all or none: a cut's), ask_paste, set_animating, ask_wake (a frame at a time: `Requests.wake`),
                take_requests; take_shortcut and has_shortcuts (the strokes the last frame left), get_key_name,
                write_shortcut (both in a language: the keys' and the shortcuts' words are messages)
    interact.ctx PressOpts, Interaction, press, press_over, get_hit_at (the topmost region at a point: a press or a release
                judged where it came) (a widget that says itself whether the pointer is over
                it: a selection over its texts, the editor over its parts), get_hover, get_hot, get_hover_time, take_wheel,
                take_wheel_x, take_slide and take_pinch (two fingers on a Mac's trackpad; to all else a slide is a wheel), is_pointer_over
    focus.ctx   Links, set_links, set_focus (waits up to two frames for a widget not recorded yet), get_focus, ask_first_focus
                (a dialog's first tab stop), claim_focus (a press's focus, for a widget's part), is_focused,
                is_focus_visible and set_focus_visible (the focus came by keys or by hover-focus: draw the ring;
                a pointer press hides it)
    layers.ctx  begin_overlay, begin_modal, begin_window_layer, raise_window, open_popup, open_popup_on (PopupSide: below, beside, above), begin_popup,
                close_popup, close_popups, is_popup_open, get_open_popup, make_popup_id, is_tip_due, begin_tooltip
    scroll.ctx  begin_scroll, begin_scroll_with, begin_scroll_look (ScrollLook: no bars, edge fades), get_scroll, get_scroll_now (this frame's offset
                as begun), set_scroll, find_rows (a virtual list's rows in view);
                scroll::open_region (what a region and a row list share), Region.moved_y (how far the content moves
                this frame, foreseen), RowRegion (a row list's anchor and pin, kept in settle_regions), the rows'
                marks (measured at finish_frame), is_covered (asks for a frame when what was recorded fell short),
                nudge_region (a region moved as by the wheel in the next frame: a selection's autoscroll)
    rows.ctx    the row list (PLAN.md section 12.11): RowCache (the program's: keys, heights, versions, Fenwick trees;
                make_row_cache, insert_rows, remove_rows, sync_rows, touch_row, forget_row_heights, pin_rows,
                scroll_to_row, reveal_row, hold_row, count_rows, get_row_height, find_row_top, free_row_cache),
                find_row_place (RowPlace: a row against the view, as the last frame left it), begin_row_list (RowList:
                first, last, pinned, near_top), begin_list_item (ListItem: top, foreseen)
    lines.ctx   the long text (12.11): TextLines (the program's line breaks; make_text_lines, count_text_lines,
                free_text_lines), add_long_text (only the lines in view drawn, as paints); text_lines::break_long
                and draw_long (what a selectable and an edited long text share, EditMarks painted on the lines);
                the edited text (12.13): splice_text_lines (an edit's lines broken again, the rest moved),
                break_long_text (broken before it is recorded), add_edited_text (EditMarks: selection, caret,
                hint), find_text_line, locate_text_caret (TextCaret), pick_text_line; a tall element its caller
                draws a view at a time (12.14, what the long text draws through): LongPlace, LongView,
                find_long_place, begin_long_view, end_long_view; a diff view unwrapped (DiffLook.wrap false:
                its lines scroll across, take_shift; only the columns in view drawn from a line's marks,
                LineColumn and mark_columns; its gutter painted over the code; its bar, add_across_bar);
                a diff view's gutter fill and the gap after it (DiffLook.gutter_fill, gap; fill_gutter, draw_numbers)
    cells.ctx   a grid of cells (2.7): CellFonts, Cells (measure_cells), CellPlace (fit_cells), CellSpot (find_cell),
                get_cell_rect, CellGrid (paint_cell_grid), paint_cells (CellStyle, CellShape, CellUnderline),
                paint_cell_selection, paint_cell_underline, paint_cell_cursor (CellCursor); CellRun, what the list holds
    select.ctx  selectable text (12.12): TextSpot (END_PART, END_AT), TextSelection (the program's: make_text_selection,
                has_selection, clear_selection, select_all), SelectOpts (focus, first), Selecting, begin_selection,
                end_selection (true: Ctrl+C asked for a copy),
                add_selectable_text, add_selectable_long_text, add_selectable_diff_text (a diff's lines on
                the diff fills), add_selectable_diff_view (a diff view's text: DiffLook's paragraphs, gutter,
                code spans), copy_selection (the program's text by key and
                part, into the Ui's copy buffer, Capacity.copy), get_row_keys; a selectable text its caller lays
                out (12.14): DrawnText, DrawnPoint, DrawnPick, begin_drawn_text, get_drawn_point, pick_drawn_text,
                take_drawn_range, add_drawn_part (an element of its own, pressed as the text), end_drawn_text;
                the subsystem `ui.select` (the frame's and the last frame's texts as laid out and their parts,
                the scope open now)
    transfer.ctx what comes in from outside (12.16): PastedImage, ask_paste_image, has_paste_image, take_paste_image;
                FileDrop, FileTarget, accept_file_drop (the topmost target of the last frame under the point),
                take_file_drop, is_dragging_files, get_drop_path, MAX_DROP_TARGETS; textures by ticket: Upload,
                ImageAnswer, ask_image, take_image, cancel_image, release_image, and the host's take_upload,
                finish_upload, take_release (MAX_UPLOADS, MAX_RELEASES); the subsystem `ui.transfer`
  widgets/    namespace ui         the stock widgets, over the core's public calls only (no ui::tree/layout/emit)
    opts.ctx    Range, get_widget_name, merge_box, make_press_opts, take_activation, finish_widget,
                get_widget_flags, add_focus_ring (drawn only while is_focus_visible), get_ring_width
    theme.ctx   make_dark_theme, make_light_theme, set_theme (the one place derive_theme runs), derive_theme,
                the derived roles' get_* (get_control_hovered, get_success_surface, get_danger_fill: a destructive
                button's, with get_danger_hovered and get_danger_pressed; get_primary_hovered and get_primary_pressed:
                a primary button's, the accent away from on_accent; get_diff_added, get_mark_fill,
                get_chrome: a strip's or a bar's fill, ...), ThemeChoice, is_choice_dark, find_theme_choice, mix_color, get_accent_pressed, get_border_strong,
                get_raised_color, get_rule_color; get_contrast, ContrastPair, list_contrast_pairs,
                find_low_contrast (PLAN.md section 12.1); code's colours (12.15): DARK_CODE, LIGHT_CODE, CODE_ROLES,
                get_code_color (a role's colour, worked out, opaque, and held to 4.5 on the field and the
                selection when unset), get_seen_color, find_code_role, put_code_role, hold_contrast
    icons.ctx   paint_icon (pixels: an icon at a text size, centred), add_icon (an element; null keeps the room),
                halve_down; the line marks drawn without an icon font (paint_icon_lines, get_mark_stroke)
    lucide.ctx  ui::lucide: a named Icon for each of Lucide's icons and COUNT (generated by ui/tools/lucide: do not edit)
    basic.ctx   add_label, add_button, add_primary_button (a view's main action, on the accent), add_segments (one choice of a few as
                joined buttons of one width: one tab stop, the arrows move the choice, Enter left for the main action),
                add_checkbox, add_radio, add_progress, add_image, add_separator,
                add_spacer, begin_row, begin_column, begin_panel, begin_group, add_tooltip (its card at most TIP_MOST
                wide and never wider than the window, get_surface_room, its text wrapped inside)
    slider.ctx  add_slider
    window.ctx  WindowOpts, begin_window (move, resize, fold, close, held reachable), begin_dialog,
                add_title_button (an icon in a square button: the title bar's, the dock strip's), get_title_button_side
    popup.ctx   add_combo; make_global_id, pack_id, unpack_id, write_popup_name (what popup widgets share)
    selection.ctx add_selection_menu: a selection scope's context menu (Copy, Select all; its popup named by the scope; 12.12)
    field.ctx   TextBuf, TextRules, add_text_field, add_number; ui::field: Field (the editing the field and the editor share:
                `lines` and `line_count`, `breaks`, `tab_width`, `read_only`, `up`, `stopped`, `change`), edit_field (with a KeyFn, which gives
                the field no memory of the program's), apply_key, take_pointer,
                insert_text, delete_range, the history's records (u64 offsets and the caret's side; push_edit, undo_edit,
                redo_edit, drop_oldest)
    editor.ctx  the multi-line editor (12.13): TextEdit (the program's; make_text_edit, free_text_edit, get_edit_text,
                set_edit_text, insert_edit_text, select_edit_text, clear_edit_history), EditorRules (EnterKey, TabKey),
                Editing, add_text_editor (its keys over the field's, its pointer, its view, its context menu;
                EditorRules.images: Ctrl+V takes the clipboard's picture, Editing.image says one came, 12.16)
    complete.ctx the completion list (12.18): take_completion_keys (CompletionKey), add_completion_list
                (Completion: the row picked, closed), COMPLETION_ROWS
    menu.ctx    begin_menu_bar, begin_menu (a bar's title or a submenu), add_menu_item, add_menu_check, add_menu_radio (one chosen of a set: a round mark),
                add_menu_dot_item (an item marked by a dot of a colour, 12.18), add_menu_icon_item (its icon in the mark column, its check mark at the end), add_menu_separator, begin_context_menu, begin_button_menu (below a button); an item's `opts.shortcut` is drawn in a shortcut column and
                works with its menu closed (a closed menu gives an open, silent scope on a frame with strokes left)
    drag.ctx    Payload, Drop, begin_drag (the ghost in the front overlay), follow_drag (a drag without its ghost),
                begin_drag_card and place_drag_card (the ghost where its source draws it), accept_drop, is_dragging,
                has_dragged (a release that ends a drag is no click), find_drag (the drag on wherever the pointer is)
    list.ctx    begin_list, begin_list_row; make_part_id; open_list_at (its keys taken elsewhere: ListKeys)
    row_selection.ctx  several rows selected in a list or a table (12.21): RowSelection (the program's, by its rows' keys;
                make_row_selection, sync_row_selection when the rows change, select_row, toggle_row, select_row_range,
                select_all_rows, set_row_selected, clear_row_selection, is_row_selected, count_selected_rows),
                begin_select_list, begin_select_list_row; take_select_keys and open_select_row, the table's too
    tree.ctx    begin_tree_node; TreeGuides, add_tree_guides (a tree drawn as rows: a guide line a level, an elbow at a last child,
                with `tick` a branch into each other row), add_tree_indent (beside a row's details: the lines that go on)
    tabs.ctx    begin_tabs, begin_tab
    table.ctx   begin_table, begin_table_row, next_cell, add_cell_text; columns the user resizes (12.21): begin_sized_table
                (the program's `widths`), begin_select_table and begin_select_table_row (over a RowSelection), TableLook
                (lines down the rows, the header's height, least widths); move_dividers, add_dividers
    plot.ctx    add_plot
    color.ctx   add_color_edit (its channel letters are messages, in a column as wide as the widest)
    nine.ctx    NineLooks, begin_nine_panel, add_nine_button: widgets framed by a 9-slice, a frame a state
    spinner.ctx add_spinner: something goes on
    split.ctx   SplitSize (keep units or share), SplitOpts (least in units, or least_pixels; `rule`: a bar's rule at rest; `share_least`: the room the
                shared parts keep at least, raise_share_least), MAX_SPLIT_SIZE, Split, begin_split, next_split_part (a loop over two to
                eight parts; the bars recorded after the parts, over their content); share_split, spread_pixels
                (the parts' pixels: kept sizes, shares by edges at the nearest pixel), put_split_pixels (a move
                written back into the program's sizes)
    dock_layout.ctx  DockLayout (64 nodes, 256 tabs, 8 roots: plain data, no Ui; `tab_last`, each tab's last place in
                root 0, kept naming a live group; `places`, the floating roots' windows), DockNode, DockPlace
                (in_group, beside, at_edge), DockFault; add_dock_tab, move_dock_tab, close_dock_tab, show_dock_tab,
                set_dock_size, set_keep_when_empty, keep_dock_tabs, and for floating windows (12.6) float_dock_tab,
                return_dock_tab, float_dock_group and return_dock_group (a group's every tab, back in their order), close_dock_root,
                a node's serial (never reused: find_dock_serial, get_dock_serial, is_same_dock_shape) and the program's
                mark (set_dock_mark, find_dock_mark), move_dock_root, hidden tabs (hide_dock_tab, reveal_dock_tab,
                is_dock_tab_hidden: a panel closed, kept with its place) (each keeps the layout well formed or refuses),
                find_dock_group, list_dock_tabs, find_dock_fault, find_dock_stand_in, get_dock_least, place_dock_nodes
                (a root in pixels, as the splitters lay it out: a drop's preview and its least-size check)
    dock.ctx    DockOpts (`tab_most`: the widest a tab is, DOCK_TAB_MOST 220 units, a longer label cut with dots and
                its tooltip the whole label, the strip measuring, the drag's ghost and the ▾ list, DOCK_LIST_MOST tabs
                wide (never wider than the window), by it; a tab never narrower than its controls need, whatever the most; `windows`: the DockWindows the docks of several windows share), DockStep, Dock, begin_dock,
                next_dock (a loop: `dock.step` is a tab's header, a panel or a kept group's empty content), set_dock_tab,
                begin_dock_tab_menu, focus_dock_tab, keep_dock_tab_hidden, set_dock_tab_tip (a tab's tooltip, when that is not its label), set_dock_tab_icon (an icon before its label), set_dock_strip_button (a program's button after
                a group's tabs, a tab stop: `strip_clicked` and `strip_key` after the loop), get_dock_strip_height; groups as framed cards (the focused
                one told by its tab's accent line, every frame the border), strips in the chrome (a row of every tab that scrolls, faded where tabs are
                past its ends; the shown tab's line along its foot; ▾ list of every tab, ⋮ menu), drags (drag.ctx), drops, keys; across
                windows (12.6): DockCarry (what is dragged), the drag published, another window's previewed, the tab
                menu's Open in a new window and Dock back (the group's menu's too, for the group as a whole), add_dock_outline (the preview window's picture);
                `changed` and `closed` after the loop
    dock_save.ctx write_dock, read_dock (JSON, version 3 with the floating roots' places, the last places and the hidden tabs;
                versions 1 and 2 read; every fault refuses: bad_dock{ fault })
  markdown/   namespace ui_md      markdown shown (12.14), over md/core (outside ui/: md reads markdown into a
                                   tree, no UI): doc.ctx (Doc, the program's: md's tree and its layout; Metrics
                                   from the theme; lay_out from a top-level block; blocks, lists, marks),
                                   runs.ctx (a leaf's inlines as runs, place_line, code blocks, HTML blocks,
                                   tables), show.ctx (add_markdown, add_selectable_markdown, Shown: what is in
                                   view drawn, picks, code blocks' and tables' regions, the copy button, links);
                                   code lines' colours kept with the layout (Doc.colorings, code_spans,
                                   12.15) by the program's hook (set_colors: Colors)
  picture/    namespace ui_pic     a program's pictures shown (12.16), over image/core (outside ui/: decoders,
                                   the scaler, no UI): picture.ctx (Picture, the program's: pixels and two
                                   Renditions, each a texture by ticket of the pixels averaged to the size
                                   drawn; read_picture, free_picture, fit_picture (a picture's pixel a
                                   logical unit), add_thumbnail, add_picture_view: a modal, the picture fitted)
  code/       namespace ui_code    code coloured (12.15), over syntax/core (outside ui/: lexers, no UI): code.ctx
                                   (color_code_line, ui_md's hook by a fence's info string; to_code_role and
                                   get_span_color, a syntax::Text's spans in the theme's colours;
                                   to_code_state and from_code_state)
  samples/gallery/  namespace gallery  every widget, no main: gallery.ctx (the page switcher, the theme
                                   switch: dark, light, system; the host keeps `system_dark`) and one
                                   page a file (page_basic.ctx shows the kinds, a diff and Lucide's icons), page_basic.ctx, page_text.ctx,
                                   page_windows.ctx, page_data.ctx, page_frames.ctx (9-slices; the
                                   program puts its frame picture in `frames.frame`), page_titles.ctx
                                   (distance-field text in the host's `title_font`), page_motion.ctx
                                   (tweens and transforms), page_dock.ctx (a dock of four groups, saved
                                   to JSON and loaded back), page_list.ctx (12.11: 100,000 rows of very
                                   different heights, one a megabyte; rows added at the end on a timer
                                   and above; its memory the host gives, give_list_memory; every row's
                                   number and text one selection (12.12); list.txt photographs it), page_editor.ctx (12.13:
                                   a hundred-kilobyte document, the composer's configuration, a read-only
                                   note; its memory the host gives, give_editor_memory; editor.txt
                                   photographs it), page_markdown.ctx (12.14: a sample of every
                                   block, a code block in every language (12.15), the two streaming
                                   in, a megabyte, a megabyte of code; selectable; its memory the
                                   host gives, give_markdown_memory; markdown.txt photographs it),
                                   page_images.ctx (12.16: pictures dropped on the page or pasted,
                                   thumbnails, the view, two made in code; its memory the host gives,
                                   give_images_memory, and the files dropped it reads, read_wanted_pictures;
                                   images.txt photographs it),
                                   page_notices.ctx (12.17: a notification asked for 3 s ahead, a new
                                   tag or the last one's, what the host answered, the clicks; the
                                   program shows it, take_due_notice, and hands it the clicks;
                                   notices.txt photographs it),
                                   page_split.ctx (a side panel that keeps its
                                   width beside two parts that share the height), each with its LISTED flag; tour.txt
                                   (the motion page's banner mid-flight and at rest, then a script
                                   through the basic page); strings/en.ftl and strings.ctx
                                   (gallery::tr, generated and checked in); fit.ctx (measured label
                                   columns and rows that wrap, so longer languages fit)
  samples/demo_gl/                 program: the gallery on OpenGL and SDL (options under Commands)
  samples/tasks/   namespace tasks program: a to-do list as ordinary desktop software (stage 13): app.ctx
                                   (the application, core and widgets only), main.ctx (its part of the
                                   desk: fonts, its turns of the loop), tour.txt,
                                   strings/en.ftl (its build makes tr:: of it)
  samples/windows/                 program: several windows (12.5) on the desk: two lists a card is dragged
                                   between, an owned tools window, a preview window that follows a drag
                                   outside both; tour.txt, over.txt, strings/en.ftl (its build makes tr::);
                                   with --dock (dock.ctx, 12.6) a dock whose tabs tear off into floating
                                   windows, --layout saved; dock.txt, dock-over.txt, dock-out.txt
  desk/       namespace ui_desk    the host the programs share, on sdl, gl, stage and fonts (12.5): options.ctx
                                   (Options, read_option, get_value, finish_options), desk.ctx (Desk, open,
                                   close, add_window, open_preview, remove_window, owe_frame, set_zoom, follow_theme, add_icons, add_styles,
                                   write_shot, say_failure, the monitor following), loop.ctx (run, Turn,
                                   Reply: the event-driven loop over a Ui a window, a wake a turn's event; Desk.ask_quit: the main
                                   window's close and the system's quit the program's to answer,
                                   ask_tick, get_time (the desk's time: SDL's clock, headless its steps'),
                                   scripts, idle; a script's folder lines answer the folder picker,
                                   answer_kept_folder, and a scripted desk keeps its asks), notify.ctx (12.17: notify, Notified,
                                   decide_notice, is_app_focused, take_back_notice, a click's main window brought forward;
                                   Options.notices names the program; Options.hold keeps the main window off the screen
                                   until its first frames are drawn, reveal_when_ready), live.ctx (run_live: run, and
                                   windows drawn while the system sizes them, by resize_windows.ctx and resize_macos.ctx), dock.ctx
                                   (12.6: Docks, open_docks, follow_docks, take_docks_event, find_window_root,
                                   is_docks_preview, write_dock_shots: floating dock windows matched to the layout's roots, the
                                   drags between windows and the title bar's, the outline preview)
  stage/      namespace ui_stage   the staged level: instances, clip slots, atlas and glyph cache, batching, passes;
                                   its canvas is the surface in device pixels
  fonts/      namespace ui_fonts   outline fonts: FreeType rasterises, HarfBuzz shapes; the TextProvider.
                                   A face comes from a file (add_face_file: HarfBuzz maps it, the program never
                                   holds its bytes) or from bytes a program holds (add_face: copied); a
                                   distance-field face from add_sdf_face_file or add_sdf_face (SdfOpts);
                                   a font with OpenType features from make_font_with, describe_face_with
                                   (Feature, make_tag: a style of the face, its runs cached apart);
                                   fallback.ctx: list_fallback_files, add_fallback_files (the platform's
                                   CJK faces, the language's first, a face of symbols, and on Windows emoji);
                                   mono_face.ctx: add_mono_faces (a monospace family's four faces, by its
                                   name), add_mono_files, list_mono_families, make_cell_fonts;
                                   add_slanted_face_file for an italic a family lacks;
                                   text_face.ctx: add_text_face (a `--font` path, else the platform's
                                   text font), add_icon_face (an `--icons` path, else Lucide's: ICON_FONT),
                                   StyleFaces and add_style_faces (the platform's bold, italic, bold italic
                                   and monospace faces), make_text_ui (a window's Ui in that face, its styles,
                                   its icons and a language)
  icons/lucide/                    Lucide's icon font, vendored (lucide-static's lucide.ttf and
                                   codepoints.json, unchanged), its LICENSE (ISC) and VERSION
  native/                          SDL, FreeType and HarfBuzz as static libraries: get_libraries.sh fetches, checks and
                                   builds them once into library/ (git-ignored), and a build program links them with
                                   `ui_native_build::link_static{ &b, &fs, exe, dir }` in place of the installed ones
                                   (`link_system{ &b, exe }`): the executable then needs neither them nor a DLL beside it
  shaders/    (GLSL)               ZGF's four shader pairs; canvas_glyph has a distance-field branch, each part
                                   of it marked `distance field (ui)`
  gl/         namespace ui_gl      the OpenGL 4.1 backend
    glsl/       shaders_glsl.ctx   the shaders' text (generated by tools/build_shaders), a directory of its own
                                   so kotor's renderer adds it without the backend (PLAN.md section 8.1)
  sdl/        namespace ui_sdl     the SDL2 host: windows, events routed to their window (`Routed`; pointer in device
                                   pixels), requests, sizes and scale a window; windows.ctx (several windows on one
                                   GL context, make_current, the pointer across windows, set_owner, bring_window_forward, preview
                                   windows, the monitors and their following, find_window_below; get_window_state, maximize_window), place.ctx
                                   (Monitor, Placement (ui::Placement), the pure placement rule), title.ctx
                                   (12.6: watch_title_bar, follow_title_drag: a title bar's drag in the
                                   program's loop; on Windows a comctl32 subclass that keeps the OS's modal
                                   move loop from starting), owner_windows.ctx, owner_macos.ctx, owner_x11.ctx
                                   (set_owner's calls, opened by SDL_LoadObject; only Windows' has run);
                                   the system's theme (host.ctx: SystemTheme, get_system_theme, Event::theme_changed,
                                   set_window_theme), one file a platform: theme_windows.ctx (registry, an event filter
                                   on SDL_SYSWMEVENT, DWM), theme_macos.ctx (effectiveAppearance, a distributed
                                   notification), theme_linux.ctx (the portal over libdbus); their libraries are
                                   opened by SDL_LoadObject, and only Windows' has run; get_preferred_languages
                                   (the OS's languages as an l10n::Lang) and set_window_title; cursor.ctx (12.9:
                                   Looks, show_cursor, the OS's cursors made once, the hands drawn from the icon font
                                   through the Ui's provider (find_cursor_font, draw_cursor_image, measure_cursor,
                                   get_cursor_scale), the one window that sets the look: decide_cursor_window, note_pointer);
                                   clipboard_windows.ctx, clipboard_macos.ctx, clipboard_x11.ctx (12.16: the
                                   clipboard's picture: "PNG", CF_DIBV5, CF_DIB; public.png or public.tiff made
                                   a PNG; X11 TARGETS through a connection of the host's own; read_clipboard_image,
                                   keep_image); the drop events routed with the pointer's place (place_drop);
                                   wake.ctx (12.10: Waking, Waker, make_waker, wake: another thread ends the wait,
                                   Event::woken; FOREVER, get_sooner, count_wait_ms are host.ctx's); open_url
                                   (host.ctx, 12.14: the OS opens a link, SDL_OpenURL); notify.ctx (12.17:
                                   NoticeApp, Notice, Shown, name_app, start_notifications, show_notification,
                                   take_back_notification, stop_notifications, Event::notice_clicked; the table of tags, Notices; the
                                   click as an SDL event any thread pushes; write_toast_xml, widen_utf8),
                                   notify_windows.ctx (toasts through WinRT over COM, the AppUserModelID and
                                   its HKCU key with the activator's CLSID; ComBox, our COM objects), notify_macos.ctx (UNUserNotificationCenter in a bundle,
                                   osascript without), notify_linux.ctx (org.freedesktop.Notifications over
                                   theme_linux.ctx's bus, its messages as bytes: write_notify_call,
                                   read_bus_message, write_bus_method); only Windows' has run; folder.ctx (12.20:
                                   FolderAsk, ask_folder, answer_folder, keep_folder_asks, find_folder_ask,
                                   count_folder_asks, stop_folder_asks, Event::folder_answered, get_folder_ticket, end_folder_asks; Picker, a record a
                                   picker that outlives its window's slot; the boxes read as the host polls, the
                                   wake event carrying nothing),
                                   folder_windows.ctx (IFileOpenDialog on a thread of its own, CreateThread; FolderBox,
                                   drive_folder_dialog), folder_macos.ctx (NSOpenPanel as a sheet, a stack block the runtime copies),
                                   folder_linux.ctx (the portal's FileChooser over theme_linux.ctx's bus, as bytes:
                                   write_open_file_call, read_portal_response; zenity without a portal); only Windows'
                                   has run; clock.ctx (12.19:
                                   read_utc_offset, the local time's offset from UTC, by the OS's calls
                                   opened by SDL_LoadObject; only Windows' has run)
  record/     namespace ui_rec     the recorder: Sink with its sink fn write_fmt, write_list, write_quoted
  record_stage/ namespace ui_rec   write_staged, the dump of a Staged: its own directory, because it names ui_stage
                                   and a program that records only draw lists should not have to add ui/stage
  test/       namespace ui_test    make_test_font, make_test_icon_font, Driver (the scripted host, which speaks device pixels:
                                   click, drag, tap_key, drop_files, set_clipboard_image, ...; stand-in textures
                                   counted, images_made and images_freed); the samples add it too, so nothing here
                                   takes a Test
    script.ctx  run_script: the text scripts demo_gl's --script runs (the commands are its top comment)
    frame.ctx   make_frame_texels, get_frame_color, make_frame_nine: a 12 by 12 9-slice picture made in code
                (the shots' and demo_gl's)
  tests/<name>/                    `#test` packages run by `ctxc test`: build.ctx, main.ctx, golden/*.txt
  strings/    en.ftl               ui's own words (Fluent); ui/core/strings.ctx is made of it
  tests/support/ namespace ui_check  what the tests share and no program adds: compare_golden, is_updating
                                   (`--update-goldens`), make_heap, has_wake (golden.ctx); make_path and
                                   make_out_path, the paths from a test's own directory (paths.ctx); the system
                                   fonts a test may need, found by path, not read, and the skip when one is missing
                                   (font.ctx); set_test_language, a Ui in en-XA (lang.ctx)
  tests/nine/                      9-slices: main.ctx (add_nine on a bare list: goldens, the pixel properties,
                                   the extremes) and ui.ctx (Box.nine, paint_nine, the framed widgets, opacity),
                                   goldens golden/nine-draw-*, nine-ui-*; tests/shots/nine.ctx draws them on OpenGL
                                   (nine-gl-1x.png, nine-gl-1.5x.png)
  tests/tween/                     tweens: main.ctx (make_ui, the curves), ease.ctx (curves, sampled tweens),
                                   kept.ctx (kept tweens and motion off on the driver's clock), transform.ctx
                                   (Box.transform: goldens golden/tween-*, identity bytes, touching edges,
                                   hits, tint, the extremes)
  tests/fonts/, tests/shots/       their tests skip themselves (`test::skip`) when the machine lacks a font or an OpenGL window;
                                   each has an sdf.ctx for distance-field faces (shots writes ui/out/sdf-gl.png);
                                   fonts/features.ctx: OpenType features (lnum, tnum, the cache kept apart);
                                   fonts/icons.ctx: the vendored Lucide font's em square (advance and ascent the size)
  tests/stage/sdf.ctx              distance-field staging through a fake provider: goldens field-1x, field-1.5x
  tests/sdl/                       the SDL host without a window: main.ctx (raw SDL_Event bytes, the conversions, a Ui
                                   through them, the windows' events, a waker's event and the waits), place.ctx (the placement rule: a property
                                   test over layouts, frames, scales and positions, saved places read back),
                                   cursor.ctx (12.9: which window sets the look, the OS's shapes, the drawn hands from
                                   the vendored Lucide font at scales 1, 1.5 and 2; the package adds ui/fonts);
                                   main.ctx has the drop events from raw bytes and the pasted picture too (12.16);
                                   notify.ctx (12.17: the toast's XML, UTF-16, the D-Bus messages byte for byte
                                   against jeepney's, the server's signals read, the table, a click's event);
                                   folder.ctx (12.20: the Windows dialog driven through its table against objects
                                   of the test's own, the portal's messages against jeepney's, file URIs, zenity's
                                   words, the tickets)
  tests/rows/                      the row list and the long text (12.11): main.ctx (the scene: a list of boxes of known
                                   heights; rows recorded, the cache, the anchor, the pin, keys, near_top, sync, the bar,
                                   extremes), long.ctx (a megabyte in a row and in a plain region, breaks made again only
                                   for what changed, taller than MAX_PIXELS), cost.ctx (a frame's elements and time with
                                   100,000 rows and a megabyte; goldens golden/rows-1x, rows-1.5x); adds tests/scene
  tests/select/                    selectable text (12.12): main.ctx (the scene: a row list of headings and bodies,
                                   one a long text; bytes hit, drags across rows, autoscroll, words and paragraphs,
                                   Shift, Ctrl+A, copying, the menu, the pointer's look, kept through scrolling,
                                   rows added and text changed), keys.ctx (a scope by keys, a copy cut at its buffer),
                                   golden.ctx (goldens golden/select-1x, select-1.5x, select-en-XA), diff.ctx
                                   (a diff's lines on their fills, add_selectable_diff_text; a diff view's
                                   lines, numbers, unwrapped scrolling, gutter fill and gap), review.ctx
                                   (a test a finding of the review), fonts.ctx
                                   (UTF-8 and CJK in real fonts, skipped without them; the package adds ui/fonts)
  tests/edit/                      the multi-line editor (12.13): main.ctx (the scene: an editor in a column, the
                                   program's side, the rig), keys.ctx (every key), undo.ctx, pointer.ctx (clicks,
                                   drags, the view held below, a break inside a word, the menu), view.ctx (growth,
                                   the view, the wheel, widths; goldens golden/edit-1x, edit-1.5x, edit-en-XA),
                                   long.ctx (a megabyte typed after, its time a frame; splices against a whole
                                   break), review.ctx (a test a finding of the review), fonts.ctx (UTF-8 and CJK
                                   in real fonts; the package adds ui/fonts); widgets/editor.ctx has the kerned pair
  tests/markdown/                  markdown shown (12.14) and its code coloured (color.ctx, 12.15: goldens
                                   golden/markdown-code-1x, -1.5x; no frame colours again; a growing block as
                                   whole, once a line; another hook; adds ui/code and syntax/core),
                                   fonts.ctx (a kerned pair across colours in a real font; adds ui/fonts): main.ctx (the scene: a selectable markdown in a region,
                                   each style a face of its own; faces, line feeds), golden.ctx (goldens
                                   golden/markdown-1x, markdown-1.5x: every kind of block), select.ctx (picks, a
                                   drag across blocks and its copy, Ctrl+A, words and paragraphs), links.ctx,
                                   code.ctx (scrolled by the thumb, a long line's pieces, the copy button, a wide
                                   table), stream.ctx (a growing text laid out as whole; pinned in a row list),
                                   cost.ctx (a megabyte's frames); adds tests/scene, ui/markdown and md/core
  tests/picture/                   12.16: main.ctx (the scene: two drop targets, an editor that takes pictures, a
                                   thumbnail), drop.ctx (targets, through what takes none, a modal, hovering,
                                   paths over frames), paste.ctx (the picture before the text, Ctrl+Shift+V, an
                                   editor that takes none, no heap), texture.ctx (tickets answered, failed,
                                   cancelled, the most; thumbnails at scales 1 and 1.5, made again at another,
                                   a small picture a unit a pixel, the view, every texture given back), review.ctx
                                   (a test a finding of the review: window keys, expiry, a held upload cancelled,
                                   releases past the most, the retry, two drops a frame, the view's keys); adds
                                   ui/picture, image/core and png
  tests/desk/                      ui/desk's loop on a headless desk (12.10): main.ctx (a task's wake ends a wait with
                                   no end; many wakes, two windows, one turn; ask_tick), pictures.ctx (12.16: a texture
                                   freed after the frame that last draws it, each window's paste to it), notify.ctx
                                   (12.17: the focus rule, kept and refused, a click through the loop), folder.ctx
                                   (12.20: asks kept, busy, answered to their window; a picker's event; a script's
                                   folder lines); skipped
                                   without an OpenGL window
  tests/scene/                     the scripted widget tests' harness (no build.ctx: tests/widgets and tests/dock add
                                   it): make_ui, make_ui_with (room by a Capacity), make_driver, make_dump, write_frame, write_nodes, count_text,
                                   find_rect, is_rect, hover_node, press_and_move, click_right, has_node_flag
  tests/dock/                      the dock (12.4, 12.6): main.ctx (the scene), layout.ctx (the calls without a Ui, the
                                   property test over random moves and the floating calls, pixels, saving), widget.ctx
                                   (every behaviour at scales 1 and 1.5, the strip button; goldens golden/dock-1x,
                                   dock-1.5x, dock-en-XA), strip.ctx (a strip that overflows: the wheel, resizing, the scale, the fades,
                                   the tab shown brought into view, autoscroll, the preview scrolled; goldens
                                   golden/dock-strip-1x, dock-strip-1.5x), float.ctx (floating roots, last places, saving version 2 without a
                                   Ui), hidden.ctx (hidden tabs: shown again where they were, saved, the widget hiding
                                   a marked tab), windows.ctx (two Uis sharing a DockWindows, the test playing the host),
                                   cursor.ctx (12.9: the look over a tab and while it drags, in one window and across two),
                                   middle.ctx (a tab's middle click closes it as its close button does, its × too,
                                   judged where its press and release came; a middle press never drags),
                                   long.ctx (a tab of a 300-character label: held to DockOpts.tab_most, cut with dots,
                                   its tooltip, the ghost, the row's measures, the ▾ list; a most under the controls'
                                   room; the tooltip and the list in a narrow window; goldens golden/dock-long-1x,
                                   dock-long-1.5x)
  tests/widgets/                   main.ctx (what each file has)
                                   and a file of tests a stage: basic.ctx (9), field.ctx (10), windows.ctx (11), data.ctx
                                   (12), with goldens golden/basic-*, field-*, windows-*, data-*; icons.ctx (12.8: ui::lucide's
                                   characters, an icon's size and place at scales 1 and 1.5, lines without an icon font); theme.ctx (12.1: derived
                                   roles, set_theme, the built-in palettes' contrast, a destructive and a primary button's
                                   hover and press, a control's label hovered and pressed, code's colours on the field, 12.15); split.ctx (12.3: the splitter's
                                   drags, resizes, scales, keys, double click, extremes; goldens golden/split-1x,
                                   split-1.5x); cursor.ctx (12.9: the look each widget asks for in each state, holds,
                                   busy); keys.ctx and data.ctx each draw a scene in en-XA (the menus' shortcuts,
                                   the colour edit)
  tests/draw/strings.ctx           the checked-in strings files are what the generator makes of their .ftl
  tests/cells/                     grids of cells (2.7): shapes.ctx (joins, parts of a cell), main.ctx (a Ui and the staged
                                   level, in the test font), fonts.ctx (real faces); tests/shots/cells.ctx has their pixels
  tools/cells_bench/               a grid's cost, recorded and staged
  tools/lucide/                    writes widgets/lucide.ctx from icons/lucide/codepoints.json (--check: only compares)
  tools/check                      the shader check, `ctxc test` on every package, the samples' tours, uicompat
  out/                             (ignored) screenshots
```

`vulkan` and `samples/demo_vulkan` are specified, not built here: the owner decided to build OpenGL only
(PLAN.md sections 1.2 and 4.4). A Vulkan backend does exist outside `ui/`: the game engine's renderer
draws a `Staged` in its own frame (`engine/render_vk/ui.ctx`, its shaders ported to Slang from
`ui/shaders`), checked against `ui/gl` picture for picture by `engine/slice/tests/ui/backend.sh`;
a change to `ui/shaders` or to the staged instances has to be made there too. Backends and hosts are siblings of `core`, never children, because
`add_sources` adds a
directory and everything below it; a program lists exactly the directories it needs. A sample
(anything with a `fn main`) or a test (a `#test` fn, which every build of its files checks) must not
live under a directory another program adds.

**The dump format** (`ui_rec::write_list`): one shape a line after a `frame WxH` line (the surface in
pixels) and the clip table. Radii run top-left, top-right, bottom-right, bottom-left; border widths and
colours run top, right, bottom, left; colours are `RRGGBBAA`. What the list holds as whole pixels
(rectangles, text positions and sizes, border widths, the frame's size) is written as an integer and
cannot print a fraction; what it holds as a float (radii, a line's end points and width, uv, angles,
a text effect's lengths) has up to four digits after the point with trailing zeros dropped. Entry 0
of the clip table (the whole surface) is not listed. A text's effect is written only where it is not
the default, before the quoted text: `outline=W RRGGBBAA`, `glow=R RRGGBBAA at=X,Y`. In the dump of a
Staged (`ui_rec::write_staged`) a distance-field glyph adds `field=F` and its outline and glow the
same way (ARGB, canvas space); a coverage glyph's line is as it was. A list that dropped shapes ends with a `dropped N` line. The exact
format is the comment at the top of `ui/record/dump.ctx`. A scene recorded at scale 1.5 is in pixels:
a box declared 100 units wide is `150` in its golden.

**Draw list conventions.** Coordinates are device pixels, y down, origin top left; the list carries
the surface's size and no scale. A full clip table
or a clip index that names no entry drops the shape and counts it in `list.dropped`; the shape is
never drawn unclipped. `ui::draw::add_clip` shares equal entries and counts the drop itself, so the
caller skips its shape without counting again.

**The Ui and its subsystems.** `ui/core/ui.ctx` holds `Ui`, `make`, `begin_frame` and `end_frame`, and
a core stage does not edit it: each subsystem has one field of `Ui` and its own file, with
`make_state` (called by `make`), `reset_state` (by `begin_frame`) and `finish_frame` (by `end_frame`).

- `begin_frame` resets ids, tree, layout, emit, then input, transfer, interact, focus, state, nodes, layers,
  scroll, tween, select. `end_frame` closes open scopes, calls `layout::solve`, `scroll::settle_regions` (which may ask
  for one more solve, or for `layout::position`), `layers::place_layers` (which may ask for
  `layout::position`), `emit::emit_frame`, and then `finish_frame` of nodes, interact, focus, state,
  tween, layers, scroll, select, input.
- What does not fit is `ui::report_drop{ &ui, kind }` (counted in `ui.stats.dropped`, its kind listed
  once a frame); misuse is `ui::report_problem{ &ui, kind, id }`. A test checks after every
  well-formed frame that `ui.stats.dropped` and `ui.stats.problems` are 0.
- The tree is `ui.tree.elements[..ui.tree.count]`, parents before children. `tree::get_open{ ui }` is
  the element being recorded into. An element holds pixels only (its sizes as `tree::Extent`, its
  padding and hit outset as `Sides`, its gap, offsets and scroll as `i32`): `tree::make_element`
  converted the box. The layout owns `x`, `y`, `w`, `h`, `content_w`, `content_h` (all `i32`) and a
  text element's `first_line`, `line_count`, `dots` (its lines are in `ui.layout.lines`); emit reads
  them and nothing else of a solve.
- What the layout leaves for the stages built on it: a box's `content_w` and `content_h` are what its
  flow children take once every size is final, without its padding (a scroll region's range); `solve`
  may run again on the same tree and `position` alone is enough after only offsets changed; a scroll
  region needs its size from outside (fitted, it is as large as its content); grow children share the
  spare room, so two with different content are not the same width; text is top-aligned in its
  element. `scroll_x` and `scroll_y` of an element are whole pixels.
- `ui.emit.hits[..ui.emit.hit_count]` is the last finished frame's identified elements in emission
  order, topmost last, from one `end_frame` to the next: `rect` is the element's rectangle, `area`
  where it takes the pointer (empty when it is out of sight or behind a modal tree), both in device
  pixels. A pixel is in a rectangle when it is on its left or top edge and not on its right or bottom.
- A layer is `tree::open_element` with `root` set; a scope that must record something when it closes
  (a scroll region's bars) passes `on_end`.
