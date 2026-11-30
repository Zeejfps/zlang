# Friction: the slice's HUD on ui/ (engine/slice/ui, UI_STATUS.md step 5)

The first real game client of `ui/`: the HUD rebuilt as widgets, staged for the Vulkan UI pass.
Entry form: **Area** · what happened · workaround · suggested real fix.

## 1. A placed element is put by its top-left corner only
- **Area:** ui/ (layout, `ui::Place`).
- **What happened:** the quest panel sits at the top-right and the dialogue at the bottom, each sized by its text. `Place` puts an element's top-left corner at `parent + floor(size * anchor) + offset`; a fitted element whose right or bottom edge must sit at the margin can't be placed without knowing its size, which isn't known while recording.
- **Workaround:** a region per piece: a placed GROW box that fills the screen (a placed GROW fills its parent on both axes) with the margin as its padding and `align_x`/`align_y` putting its one child at a side (`gui::begin_region`). Costs an element a piece; reads well.
- **Suggested real fix:** a pivot on `Place` (`pivot_x`, `pivot_y`: which point of the element goes to the anchor, as in most UI toolkits), applied in `layout::position` once sizes are final.

## 2. No drop shadow for a coverage face
- **Area:** ui/ (text effects) and the Vulkan backend.
- **What happened:** text drawn straight over the 3D scene (location, clock, the controls hint) needs a shadow to read on sky and sand. `TextEffect` (outline, glow, shadow offset) is drawn by a distance-field face only, and the Vulkan glyph shader has no distance-field branch yet, so the effect can't be used here at all.
- **Workaround:** the text twice: a placed copy in black at 85 %, one unit down and right, recorded before the text (`gui::add_world_text`): three elements and twice the glyphs per line.
- **Suggested real fix:** a shadow (offset, colour) in `TextStyle` that staging draws for any face as a second glyph run, before the text; the SDF branch in `ui_glyph.slang` for outlines and glows.

## 3. No line spacing for wrapped text
- **Area:** ui/ (`ui::TextStyle`).
- **What happened:** the old HUD drew wrapped lines 1.5 x the font size apart; a wrapped `add_text` uses the face's own line height (Alegreya Sans: 1.2 em). There is no way to set it.
- **Workaround:** none: the face's spacing reads well in the dialogue and the objective, so the look changed slightly.
- **Suggested real fix:** `TextStyle.line_height` (a factor of the size, or a length in units), honoured by the layout's wrap and by emit.

## 4. A node with its text needs four calls a piece
- **Area:** ui/ (nodes, widgets).
- **What happened:** every HUD piece must be a node with a readable path and its text (tests press and read them). `add_label` with `opts.id` makes a label node, but without the text value (`describe`, not `describe_text`) and always in the theme's colour with ellipsis; so each piece is `make_id`, `begin_element`, `add_text`, `end`, `describe_text` by hand.
- **Workaround:** written out per piece in `hud.ctx`.
- **Suggested real fix:** `add_label` (or an `add_text_node`) that takes a `TextStyle` and describes itself with `describe_text`, its text as the node's value.

## 5. A numbered name needs a buffer
- **Area:** ui/ (ids and paths).
- **What happened:** inventory lines are `inventory/item_1`, `item_2`, ...: `make_id` and `describe` take a `[]u8` name, so the name is written by hand into a stack buffer (`gui::write_name`). `push_key` gives an id from a number but its path part is `#N`, not a readable name.
- **Workaround:** `write_name` into a 24-byte array.
- **Suggested real fix:** `ui::make_id_fmt{ ui, name = @fmt("item_{}", n) }` (the Ui is already an @fmt sink: write into its frame text and make the id from it), and the same for `describe`'s label.

## 6. The font provider points at the library, so the library may not move
- **Area:** ui/ (`ui_fonts::get_provider`).
- **What happened:** the Screen owns the `ui::Ui` and the `ui_fonts::Library` together. `get_provider{ lib: *mut Library }` stores the library's address in the Ui, so the provider must be set after the Library is where it stays: building the Screen as a value and returning it would leave the Ui pointing at a dead local.
- **Workaround:** the Screen is allocated in its own arena (`alloc::new`) and the provider set afterwards from `&screen.lib`; `make` returns `*mut Screen`.
- **Suggested real fix:** `ui_fonts::open` returns a `*mut Library` allocated from the caller's allocator, so it can't be copied by accident; or the provider carries an opaque handle the library owns.

## 7. The default capacities are a desktop's
- **Area:** ui/ (`ui::Capacity`, `ui_stage::Capacity`).
- **What happened:** the defaults allocate a 2048 x 8192 atlas store up front (16 MiB) and room for 32 768 commands and 16 384 glyph instances twice over; the HUD draws 16 to 41 shapes and 146 to 223 glyphs a frame (measured: pacing.script and a bench with the dialogue open).
- **Workaround:** both capacities set by hand in `gui::make` (atlas 1024 x 512, growing to 2048 rows; 4096 glyph instances) over a reserved arena that commits what it reaches.
- **Suggested real fix:** document a "small" preset beside the defaults (`ui::Capacity` for a HUD), and let the atlas store grow instead of being allocated at its largest.

## 8. The Ui's time is a sum of steps
- **Area:** ui/ (`FrameInfo.dt`).
- **What happened:** the UI's time must be game time, `(tick + alpha) x TICK`, and game time jumps back on a load. `FrameInfo` takes a `dt` that the Ui adds up (and ignores outside 0..3600 s), so the shell keeps the last game time and passes the difference, losing the jump back.
- **Workaround:** `draw_screen` gives the positive difference and 0 when the clock went back.
- **Suggested real fix:** `FrameInfo.time: ?f64`, an absolute time a host may give instead of `dt` (a game's clock, a test's).

## 9. No OpenType features through ui_fonts
- **Area:** ui/ (`ui_fonts`).
- **What happened:** Alegreya Sans's default figures are old-style (the 5 of "x5" and the clock's digits descend), and its digits are proportional, so the clock's width changes with the time. HarfBuzz could switch to lining, tabular figures (`lnum`, `tnum`), but `ui_fonts` shapes with no features.
- **Workaround:** accepted the old-style figures (they suit the face); key caps have a minimum width so the dialogue's choices line up whatever the digit.
- **Suggested real fix:** features per font (`ui_fonts::make_font{ ..., features = "lnum,tnum" }`), passed to `hb_shape` and made part of the run cache's key.

## 10. Bash heredocs with quotes in them
- **Area:** tools (the agent's shell).
- **What happened:** a Python edit script fed to `python - <<'EOF'` with ctxlang strings containing `'` failed with "unexpected EOF while looking for matching `''" in Git Bash, though the heredoc was quoted; nothing was applied.
- **Workaround:** the script written to a file and run with `python -I FILE`.
- **Suggested real fix:** none in the repository; noted so the next agent writes edit scripts to a file.

## 11. No image crop at hand
- **Area:** tools.
- **What happened:** checking that glyph stems are whole pixels means cropping and enlarging a line of a shot; this machine's Python has no PIL or numpy, and `image_diff` compares but doesn't crop.
- **Workaround:** `ffmpeg -vf "crop=W:H:X:Y,scale=iw*4:ih*4:flags=neighbor"` (MSYS2 has ffmpeg).
- **Suggested real fix:** `image_diff --crop X,Y,W,H --zoom N --out FILE`, so the check is one repository tool.
