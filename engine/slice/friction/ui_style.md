# Friction: the HUD's restyle on ui/ (UI transition, step 7)

The art director's 9-slice frames, distance-field titles and tweens on the game's HUD
(`engine/slice/ui`, README.md, Look). What `ui/`'s 9-slice, tweens and SDF text lacked for a real
game screen comes first.

Entry form: **Area** · what happened · workaround · suggested real fix.

## 1. A framed button holds one label
- **Area:** ui library (9-slice widgets).
- **What happened:** a dialogue choice is a framed row with a key cap and a wrapped line beside it.
  `add_nine_button` takes a `label` and draws it itself (one line, dots), so it can't hold either;
  and the slice adds `ui/core` alone, not `ui/widgets`, so `NineLooks` and `pick_nine_look` aren't
  there to borrow.
- **Workaround:** the row is a `ui::press` and a `ui::begin_element` with `Box.nine`, the content
  recorded inside it; the state's frame picked by hand (hud.ctx, `add_choice`).
- **Suggested real fix:** a scope form, `begin_nine_button{ looks, opts } -> (Scope, Interaction)`,
  whose content the caller records, beside the label form.

## 2. A frame can't fade from one state's picture to the next
- **Area:** ui library (9-slice, tweens).
- **What happened:** the hover look wanted `choice_hovered` to fade in over `choice_normal`. A `Box`
  has one `nine`, and a kept tween can fade a tint but not change the picture, so a state change
  is a jump.
- **Workaround:** a placed child (`place`, `take{ 1.0 }` both ways: a placed child's part is its
  parent's whole size, padding included) carries the hovered or pressed nine at the tween's
  opacity, recorded before the row's content so it draws under it.
- **Suggested real fix:** `NineLooks` with a fade time, the core crossfading the two frames under
  the element's id (a kept tween it already has the table for).

## 3. Motion off puts a leaving tween at its end: gone
- **Area:** ui library (tweens, `set_motion`).
- **What happened:** the toast fades out before its row's `until`. Through `ui::sample_f32`, motion
  off answers the end, 0: every settled shot and every headless script frame would hide a toast the
  World still shows, and the node with it.
- **Workaround:** the entrance goes through the Ui (motion off: shown), the fade-out through the pure
  `ui::tween::sample_f32` (a function of tick + alpha in both modes, as the plain look's fade was).
- **Suggested real fix:** a tween says what motion off rests it at (`Tween.rest: ?f32`, default its
  end), or `set_motion`'s doc names the two kinds: entrances (rest at the end) and lifetimes
  (sampled always).

## 4. Text is centred by its line box, not its letters
- **Area:** ui library (layout, text).
- **What happened:** a key cap centres its letters on its face (STYLE.md). `align_y = center`
  centres the line box, and Alegreya's ascent is larger than its descent, so the capitals sat 1.5
  units high, nearly on the cap's top rim; once they moved, the hint's labels beside them sat high.
- **Workaround:** the cap's top pad grows by 3 units (`KEY_NUDGE`), and each hint label gets the same
  top padding, so the label sits on the cap's line.
- **Suggested real fix:** an alignment by the font's cap height or by baselines
  (`Align::baseline` for a row; `TextStyle.trim` to lay a line out by its ink, as CSS's
  `text-box-trim` does).

## 5. No line height
- **Area:** ui library (text).
- **What happened:** STYLE.md sets the body's line height to 1.4 x its size; `TextStyle` has none and
  the layout takes the font's own metrics. The banner's two lines (12 and 30 units) don't fit its
  80-unit plaque between the pads by their line boxes, though their letters do.
- **Workaround:** the font's line height for wrapped text (close to STYLE.md's at these sizes); on
  the banner the title flows from a top padding and the label is placed out of the flow, each by
  its line box, at positions looked at (hud.ctx, `show_banner`).
- **Suggested real fix:** `TextStyle.line_height` (a factor of the size), and with entry 4 a way to
  lay out by the ink.

## 6. Effects need a distance-field face
- **Area:** ui library (SDF text).
- **What happened:** the clock and the hint's labels are body text on the world and want STYLE.md's
  soft shadow; `TextEffect` is drawn by field glyphs only, and the body stays coverage (sharpest at
  13 to 14 units).
- **Workaround:** the old twice-drawn shadow (a dark copy a unit down and right) for coverage text;
  the field face's soft shadow for the location title, looked at both ways at 1080 lines.
- **Suggested real fix:** the stage draws a coverage glyph's shadow as an offset, tinted copy of the
  same atlas entry (no blur), from the same `TextEffect`: one call for every face.

## 7. No letter spacing
- **Area:** ui library (text).
- **What happened:** the art director's "W A S D" key cap is the four letters spaced out; `TextStyle`
  has no tracking.
- **Workaround:** the cap's text is "W A S D" with spaces (the node's text keeps "WASD").
- **Suggested real fix:** `TextStyle.tracking` (units added after each glyph).

## 8. A script can't read a frame in motion
- **Area:** slice (script commands) and tests.
- **What happened:** `ui list` and `expect ui*` build their frame with motion off (the rule that keeps
  them deterministic), so a mid-flight rectangle can't be read by path; `shot_now` is the only frame
  with motion.
- **Workaround:** `tests/ui/measure`, a small ctxlang tool over two PNGs: a panel's row and column
  luminance profiles, matched for shift and scale, and their spread for opacity (motion.sh).
- **Suggested real fix:** `shot_now` prints the frame's node rectangles beside the picture (or `ui list
  now`), so a test reads a transformed node's rectangle (`get_rect` already answers where it is
  drawn).

## 9. A quest's "done" stage isn't always a completion
- **Area:** game content (quests) and the brief.
- **What happened:** the banner is for a toast whose message is a done stage's. The intro quest
  ("Arrival") is one done stage whose message is the start's guidance ("Someone is by the fire at
  the outpost."): by that rule the game opened on "QUEST COMPLETE: Arrival".
- **Workaround:** a completion is a done stage's message after a stage the quest was under way at
  (one not done); the intro's lone done stage is a trigger (game/hud.ctx, `find_completed`).
- **Suggested real fix:** the quest records say it: `complete = true` on the stage that is one, or the
  intro made a rule on the session instead of a quest.

## 10. Every program reads its own 9-slice description
- **Area:** ui library (9-slice).
- **What happened:** `ui::Nine` is complete, but nothing reads one from data: the game parses
  frames.txt's thirteen fields itself (art.ctx), as any game with art will.
- **Workaround:** art.ctx (60 lines of parsing).
- **Suggested real fix:** none in `ui/core` (it stays std-only and file-free); a small `ui_art` package
  beside `ui/fonts` that reads a frames.txt-like line into a `Nine` and its pad would be shared by
  the game, the gallery and tools.

## 11. Body text needs a second face for its soft shadow
- **Area:** ui library (effects) and the game.
- **What happened:** a soft shadow is an effect, and an effect is a distance-field face's only, but
  small body text is sharpest as coverage. The game adds the body face again as a field (and a
  second style of it with the clock's `lnum` and `tnum`, which must match or the layers don't
  register) and draws the text twice: the field copy with a clear fill and the shadow as its glow,
  then the coverage text over it. They register to 0 px across and 0.3 to 0.5 px down (hinting).
- **Workaround:** `add_world_text` (hud.ctx) with `Faces.shadow` and `Faces.shadow_figures`.
- **Suggested real fix:** a `TextStyle.shadow_font` (or the provider naming a field twin of a
  coverage face, features included) so the core draws the effect pass from the field and the fill
  from the coverage face in one text command.

## 12. Features are per font, so every feature set is another font
- **Area:** ui library (fonts).
- **What happened:** lining figures on key caps and tabular lining figures on the clock are two
  more `ui::Font`s (and two more for their shadow copies); the game's font table went from 4 to 8
  of its 8 slots.
- **Workaround:** `ui_fonts::make_font_with` per feature set; the Ui's `fonts` capacity raised by
  whoever adds one.
- **Suggested real fix:** none needed at this scale; if a program wants features per run of text,
  `TextStyle.features` keyed into the run cache as the style is now.

## 13. A distance-field glyph costs about 10 ms to rasterise
- **Area:** ui library (fonts) and the game.
- **What happened:** FreeType's `sdf` renderer (from the outline) took about 10 ms a glyph at 64
  pixels and spread 16, and 5 ms at 32 and 8; the first UI frame took 107 ms and the prompt, the
  dialogue and the inventory 16 to 30 ms when each first appeared. Warming every glyph at start-up
  cost 1.86 s. The `bsdf` renderer (from a coverage bitmap) is 4 times faster but its far field is
  weaker: the banner's glow came out visibly fainter.
- **Workaround:** warm every glyph at start-up (`gui::warm_glyphs`) and keep the fields as derived
  data (`engine/slice/out/derived/ui/fields.bin`, `gui`'s fields.ctx, through a wrapped
  `rasterize`): 1.88 s on the first run, 39 ms after.
- **Suggested real fix:** a field cache in `ui_fonts` (or `ui_stage`) any program can point at a
  directory, keyed as fields.ctx keys it; or a faster exact field (an outline SDF on worker threads,
  or on the GPU).

## 14. A glyph is not a character: warming by characters misses contextual alternates
- **Area:** ui library (fonts).
- **What happened:** warming printable ASCII one character at a time still left a glyph to
  rasterise in play: Alegreya's `liga` makes `f.t` (in "Shift"), `f.f`, `f.l`, fi, fj and fl by
  context.
- **Workaround:** the warm text is every ordered pair of printable ASCII characters.
- **Suggested real fix:** a `ui_fonts` call that lists the glyphs a face's default features can
  reach from a set of characters (HarfBuzz's `hb_ot_layout_lookups_substitute_closure`), so a warm
  needs no guessed text.

## 15. A settled shot depended on the frames before it, by the atlas's layout
- **Area:** ui library (staging) and the shot rule.
- **What happened:** after the soft shadow put body text in a field face, motion.sh's "settled
  shots" failed: the same frame differed by up to 3 levels in a few pixels when earlier `shot_now`
  frames had filled the atlas in another order. A field glyph is resampled, and where its texels lie
  in the atlas changes the filtering's rounding; coverage glyphs are copied texel for pixel and
  never showed it.
- **Workaround:** the warm fills the atlas in one order at start-up, whatever is drawn after.
- **Suggested real fix:** none needed while every glyph is warmed; a program that rasterises in play
  and wants byte-identical shots needs the field glyphs placed on a fixed grid of the atlas.
