# engine/slice/ui

The game's UI: the HUD of The Lost Lantern as `ui/` widgets with real text, drawn by the renderer's
UI pass as `render::Frame.ui` (engine/render/README.md, The UI). Namespace `gui`. It reads the
view model (`game::Hud`) and the pointer's events, and writes nothing: what its buttons did comes
back as `Actions`, which the shell puts into the next tick's `game::Input` where the keys go
(UI_STATUS.md, Decisions). `view` stays render prep for the 3D scene.

## Signatures
```
struct Screen { ui: ui::Ui, lib: ui_fonts::Library, staged: ui_stage::Staged, faces: Faces, art: Art, pages, time: f64, last: Sample, unclean: u32,
                place: [64]u8, place_len: usize, place_since: f64 }   // the location last shown and when it changed
struct Faces { body: ui::Font, bold: ui::Font, title: ui::Font, field: ui::Font,   // field: the title face as a distance field
               keys: ui::Font, figures: ui::Font }                                  // bold with lnum (key caps), body with lnum + tnum (the clock)
struct Art { pictures: [13]Picture, uploaded: u32 }                                  // art.ctx: frames.txt's pictures, by `Frame`
struct Picture { nine: ui::Nine, pad: ui::Insets, rgba: []u8, listed: bool }
struct View { hud: game::Hud, toast: ?game::Toast = null, tick: u64, alpha: f32, carrying: bool = false, notice: []u8 = "", width: u32, height: u32,
              events: []ui::Event = (none), motion: bool = true }
struct Actions { choice: i32 = 0, toggle_inventory: bool = false, back: bool = false }   // what the buttons did this frame
struct Drawn { staged: *ui_stage::Staged, actions: Actions }
struct Sample { build_ns: u64, stage_ns: u64, shapes: u32, glyphs: u32 }   // one frame's CPU cost
struct Cost { frames, build_ns, stage_ns, shapes, glyphs }                  // samples added up
fn make { mut fonts: ui_fonts::Fonts, mut fs: Fs, content: []u8, mut mem: Mem } -> !*mut Screen   // the faces, the art of content/ui; errors gui::no_room, bad_frames, missing_frame, bad_picture, ui_fonts's, fs's, png's
fn upload_art { mut screen: Screen, mut r: render::Renderer } -> !                 // the pictures as the renderer's UI images (once)
fn free { screen: *mut Screen, mut mem: Mem }
fn draw_screen { mut screen: Screen, mut clock: Clock, view: View } -> Drawn   // build + stage; the staged list valid until the next call
fn build_screen { mut screen: Screen, view: View } -> Actions                // build only (a script's frames): events, widgets, layout, emit
fn add_sample { mut cost: Cost, sample: Sample }
fn find_node { screen: Screen, path: []u8 } -> ?ui::Node                        // the last finished frame's node at a path
```
- **No renderer needed.** `make` reads the art (below) into memory with image id 0; a frame of UI
  is built headless, without a GPU, laid out exactly as with one, and read by path (`find_node`).
  With a renderer the shell calls `upload_art` once, right after `render::create`; the images are
  the renderer's and `render::destroy` frees them.
- **Memory:** `make` reserves 64 MiB of address space (`mem::reserve`) and commits what its
  arena reaches: the Ui's tables, the font library's, the Staged and a 1024 x 512 atlas that may
  grow to 2048 rows.
- **Time** is the game's, `(tick + alpha) x TICK`: `draw_screen` gives the Ui the difference from the
  last frame's (0 when the clock went back, a load). Never a wall clock.
- **`View`:** `hud` from `game::describe_hud`; `toast` the session's Toast row (its `since` and
  `until` time the fade); `carrying` whether a light is carried (`view::find_carried`: the hint goes
  compact); `notice` the line mid-screen, "" for none (the shell's "Click to play"); `width` and
  `height` the output in pixels; `events` the pointer's events since the last frame (`ui::Event`, device
  pixels, pushed before the frame); `motion` whether tweens run (`ui::set_motion`): off for a
  settled `shot` and every frame a script command builds headless, on in the window and for
  `shot_now`.
- `screen.unclean` counts frames the Ui, its draw list or staging dropped a shape from or reported a
  problem in; the shell prints `slice: UI: N frames dropped a shape or reported a problem` when it
  is not 0.

## Paths
Every piece is a node (`ui::describe_text`: role, label, the text it shows) with a stable path. Tests
and agents press and read these (`ui::find_node{ ui, path }`):

| Path | Role | Text | When |
|---|---|---|---|
| `hud/location` | label | the place's name | always (unless empty) |
| `hud/clock` | label | "Day 1, 06:00" | always |
| `hud/toast` | label | the toast, whole (a quest's completion is drawn on the banner); `value` its opacity, 0 to 1 | while a toast shows |
| `hud/quest/title` | label | the tracked quest's title | while a quest is under way |
| `hud/quest/objective` | label | its objective | with the title |
| `hud/crosshair` | image | "target" on a target, else ""; `value` 1 and flag `NODE_SELECTED` on one | while not talking |
| `hud/prompt` | label | "[E] Talk to Warden Mara" | while aiming at something |
| `hud/hint` | label | the controls line (the compact one while a light is carried) | while not talking |
| `hud/hint/inventory` | button | "Tab items": toggles the inventory as Tab does | with the hint |
| `dialogue/speaker` | label | the speaker's name | while talking |
| `dialogue/line` | label | what they say | while talking |
| `dialogue/choice_1` .. `choice_4` | button | the choice without its number; `value` its number; pressed, the number key's choice | while talking, one a choice |
| `inventory/title` | label | "Inventory" | Tab |
| `inventory/close` | button | "Tab" in the title row: closes the inventory as Tab does | Tab |
| `inventory/item_N` | label | "Old coin x5", N from 1 by entity ID | Tab, one a stack |
| `inventory/empty` | label | "Nothing yet" | Tab, nothing held |
| `notice/click_to_play` | label | the notice ("Click to play") | windowed, focused, the mouse not captured |

A button's flags: `NODE_SELECTED` while the pointer is over it, `NODE_PRESSED` while it is held
(`ui list` prints them as `selected` and `pressed`).

## Actions and events
- **In:** `View.events`, this frame's pointer events in device pixels (`ui::Event`: `pointer_move`,
  `pointer_button` 0 for the left button, `pointer_leave`). The window gives the real mouse's while a
  dialogue or the inventory has freed it (app/run.ctx, run_window); a script's `ui press` gives a
  pointer's steps (app/ui_drive.ctx: to the centre, down, up, a frame after each, as ui/test's
  `click`). Interaction is answered from the last frame's hit regions (`ui::press`), so a click
  takes the frames ui/core/interact.ctx says.
- **Out:** `Actions` from `draw_screen` (in `Drawn`) or `build_screen`: `choice` the number of the
  choice clicked this frame (0 none), `toggle_inventory` when `hud/hint/inventory` or
  `inventory/close` was clicked, `back` for a leave button. No widget sets `back`: the dialogue has
  no leave button in its look (Esc leaves), and adding one is the restyle's (UI_STATUS.md, step 7).
  The shell ORs them into `app::Presses` (`app::add_actions`) exactly where the keys go, so a
  clicked choice is the tick `press N` makes; the UI never writes the World.
- **Look:** a choice row under the pointer fades `choice_hovered` in over its frame and brightens
  its text (kept tweens, below); held, `choice_pressed` is over it at once; nothing else changes
  under the pointer.

## Look
The art director's style: `engine/slice/assets_src/ui/STYLE.md` (palette, type, spacing, each
picture). Every length is in logical units: one is 1/720 of the output's height
(`FrameInfo.scale = height / 720`: 1.5 at 1080 lines, 2 at 1440), so the layout is the same at every
size. Each piece is a region (an element out of the flow over the screen, or a band across it) that
aligns its content, so a panel is sized by its text and the layout places it; the screen margin is
20.

### The art
`content/ui/frames.txt` (written by `assets_src/ui/make_art.py`, never by hand) lists each picture:
its file, its 9-slice borders in texels, its texel size (0.5 units), how its edges and centre fill,
and its content padding (`pad_*`, units from the picture's outer edge). `art.ctx` reads it at
`make` (a picture it doesn't list, a malformed line or a file that isn't 8-bit RGBA is an error),
decodes the PNGs (the repository's `png`) and keeps each as a `ui::Nine` and its pad: no number of
it is in the code. `upload_art` makes each a UI image with `render::create_ui_image`, linear filter.
A picture's outer texels are its soft shadow: the visible band is inside the element's rectangle.

| Piece | Frame | Content |
|---|---|---|
| quest tracker (top right, 300 wide) | `panel` | "QUEST" (label), the title (field, 21, title colour, shadow 0.6), the objective (body 15, wrapped) |
| dialogue (bottom, 860 wide, 20 up) | `panel` | the speaker (field, 24, shadow 0.6), the line (body 17, wrapped), a `divider` 4 units past the text each side, the choices |
| a choice | `choice_normal`, `choice_hovered`, `choice_pressed` | 6 units past the text column each side, at least 30 tall, 3 apart; its number on a `keycap` at the row's pad, the text (body 17) beside it |
| inventory (left, centred, 300 wide) | `panel` | "Inventory" (field, 24, shadow 0.6), "Tab" on a `keycap` (`inventory/close`), a `divider`, a row a stack: an amber diamond, the name (body 16), the count (bold 16, accent) right |
| toast (centred 202 down) | `toast` | body 17, wrapped at 60 % of the width, centred |
| quest complete (centred 150 down) | `banner`, at its picture's own height (80) | "QUEST COMPLETE" (label) under the top rule, the quest's title (field, 30, outline 1 unit #0B0806 at 92 %, amber glow #F0B65C 0.15 x size at 20 %) |
| prompt (centred 54 under the centre) | `toast` | the key on a `keycap`, the action (body 17) |
| controls hint (bottom, 20 up) | none: on the world | each key on a `keycap` ("W A S D", "Shift", "Space", ...), its label (body 13, soft shadow) beside it, 18 between items |
| key caps | `keycap` | bold 13 with lining figures (`Faces.keys`), #2B1D12, centred on the face (not the lip) by the ink of capitals and figures, within a pixel at 1080 and 1440 lines; never taller than the picture, wider for a longer name |
| crosshair | `crosshair_dot`, and on a target the four `reticle_*` 11 units out | each at its own size, tinted white idle, accent on a target |
| location, clock (top left) | none: on the world | the location (field, 19, title colour, soft shadow), the clock (body 14 with lining figures of one width, `Faces.figures`, #DED4C2, soft shadow) |
| notice ("Click to play") | `toast` | field, 24 |

Colours are STYLE.md's palette (sRGB bytes, straight alpha): text #F2EADB, dim #B9AE9A, accent
#F0B65C, title #F6C878, a choice not under the pointer (226, 218, 203); the panels' fill is in
their pictures.

### Fonts and effects
In `engine/third_party/alegreya-5026800/` (SIL OFL 1.1; UI_STATUS.md, Decisions), added from their
files (`ui_fonts::add_face_file`, mapped, never read whole), paths from the repository's root:
`AlegreyaSans-Medium.ttf` (body: `Faces.body`, the theme's font; `Faces.figures`, the same face
with OpenType `lnum` and `tnum`, for the clock), `AlegreyaSans-Bold.ttf` (counts: `Faces.bold`; key
caps: `Faces.keys`, with `lnum`, since Alegreya's default figures are old-style and sit low on a cap:
`ui_fonts::make_font_with`), `AlegreyaSC-Bold.ttf` twice: as coverage (`Faces.title`: the 12-unit label
caps "QUEST" and "QUEST COMPLETE", sharpest that small) and as a distance field
(`Faces.field`, `ui_fonts::add_sdf_face_file`, 64-pixel fields: every title). Body text is coverage
(sharpest at small sizes). Effects (`TextStyle.effect`), only on field text: the soft shadow
(#0B0806, a glow of radius 0.9 units moved 1 unit down; strength 1 on the world, 0.6 for titles in a
panel) and the banner's outline and glow. The clock and the hint's labels, body text on the world,
stay coverage (sharpest at 13 to 14 units) and get the soft shadow from a distance-field copy of
the body face drawn under them (`Faces.shadow`, and `Faces.shadow_figures` with the clock's
features: `AlegreyaSans-Medium.ttf` added again by `add_sdf_face_file`), its fill clear, the shadow
its glow; shaped and measured as the coverage face is, it registers with the text: measured at
1080 lines, 0 px across and 0.3 to 0.5 px lower (the coverage glyphs are hinted onto the grid),
under a blur of 1.35 px. The field reaches 16 x size / 64 px (5 px at 13 units, 1080 lines), the
shadow's offset and blur need 2.9. Drawn all in the field face instead, the letters are softer;
the pair is kept.

The location title was looked at both ways at 1080 lines (twice-drawn coverage, and the field with
the soft shadow): both read over sky and cliff; the field's is kept, as STYLE.md asks.

**Warm glyphs.** No frame in play rasterises a glyph: `warm_glyphs` stages every ordered pair of
printable ASCII characters (the content's texts and the HUD's are ASCII; a pair makes the ligatures
and the contextual alternates, `f.t` in "Shift") in each font at each size hud.ctx draws it at, once
at start-up (app/run.ctx, after the renderer is made, at the output's size) and again at the first
frame of a new output height. That is 902 coverage glyphs (32 ms) and 226 distance fields. FreeType's
`sdf` renderer costs about 10 ms a field glyph for the title face (64 pixels, spread 16) and 5 ms for
the shadow's (32 pixels, spread 8: `SHADOW_FIELD`, its reach the default's at the sizes it draws):
1.86 s for the fields. The atlas starts at 1024 x 2048 (it never grows) and its cache has 8192 slots;
the warmed set takes 905 rows at 1080 lines, 1004 at 1440. The window's `slice: UI CPU ms per frame`
line ends with the atlas's size, its growths, the glyphs rasterised after the start and the glyphs
dropped: 0, 0 and 0 in play.

**The field cache.** The distance fields are derived data (fields.ctx): their bitmaps are kept in
`engine/slice/out/derived/ui/fields.bin`, keyed by a hash of the font file's bytes and their count,
the field's pixels and spread and the glyph id, in a file with a format version and a checksum.
The Screen stages through a provider of its own (`get_stage_provider`): ui_fonts' metrics and
shaping, and a rasterize that copies a field the cache has and rasterises and keeps one it lacks;
coverage glyphs are not cached. The file is rewritten (a temporary name, then renamed) only when a
field was added or one it held went unused, keeping the fields that run used. A file cut short, of
another version, failing its checksum or with an entry out of range is ignored and rebuilt.
Measured at 1080 and 1440 lines: the first run (no cache) warms in 1.88 s, every run after in
39 ms (226 fields from the cache, 7 ms; 902 coverage glyphs, 32 ms), and its pictures are
byte-identical to the first run's. The start-up line says it: `slice: UI glyphs warmed at WxH in X
ms: ... distance fields: F from the cache, R rasterised (Y ms); field cache read (N fields)`.
`tests/ui/cache.sh` checks it.

### Motion
UI_STATUS.md, Decisions, "Animations and shots": what the World timestamps is a pure function of
tick + alpha (sampled tweens), what only the view knows is a kept tween in the Ui; motion off
(`View.motion`: a settled `shot`, every frame a script command builds headless) puts each entrance
at its end, so a settled picture never depends on the frames before it (`tests/ui/motion.sh`).

| What | Kind | How |
|---|---|---|
| the toast | sampled from the Toast row's `since` | slides down 12 units and fades in over 0.25 s (cubic out, quad out) |
| the toast and the banner leaving | sampled from `until` | fade out over the last 0.75 s (quad in). Not motion: the toast's own lifetime, so it is sampled without the Ui (`ui::tween::sample_f32`) and a settled frame near the end shows it fading as the World says; `hud/toast`'s `value` is the opacity |
| the banner | sampled from `since` | grows from 0.6 of its size past it and settles over 0.5 s (back out), fades in over 0.2 s; its glow's alpha breathes between 16 % and 24 % (1.8 s a breath) while motion is on, 20 % off |
| the dialogue | kept, under `dialogue`'s `open` | slides up 16 units and fades in over 0.22 s (cubic out) each time it opens |
| the inventory | kept, under `inventory`'s `open` | the same from 16 units left |
| a choice | kept, under the choice's id | `choice_hovered` and the brighter text fade in over 0.12 s under the pointer and out after it |
| a new location | view state (the Screen notes when the name changed), motion on only | its name large (field, 38) at the top centre, 70 down: fades in and rises 6 units over 0.6 s, holds, fades out over the last 0.9 s of 3.5 s; absent with motion off, so no settled shot and no node has it |

Offsets and scales are `Box.transform` (applied at emit, never in the layout), fades `Box.opacity`;
a node's rectangle at rest is where it was without motion.

## Measured (RTX 4090)
- `tests/ui/pacing.script`, windowed at 1920x1080 (prompt, dialogue and inventory segments of 300 ticks): average 6.944 ms, max 8.956 ms, 0 frames over 1.5x the average (before: 6.945 and 10.26); `ui` pass 0.007 ms of GPU (the old `hud` pass: 0.007); `slice: UI CPU ms per frame: build 0.0429 (widgets, layout, emit), stage 0.0136; 41 shapes, 223 glyphs`.
- The restyle (frames, field titles, motion), `--bench 60` after `tests/ui/shots_end.script` (the inventory over the quest's end), headless: 1920x1080 build 0.0305, stage 0.0142 ms, `ui` pass 0.009 ms; 2560x1440 build 0.0351, stage 0.0154 ms, `ui` pass 0.012 ms; 75 shapes, 265 glyphs. The plain look the same way, back to back: 0.0268, 0.0100, 0.013 ms and 0.0272, 0.0101, 0.009 ms; 21 shapes, 203 glyphs (a first run of it measured 0.0796 and 0.0452 ms to build: the numbers move by more than the change between runs).
- `--bench 300` with the dialogue open (from `tests/state_start.delta`): 1920x1080 build 0.033, stage 0.016 ms, `ui` pass 0.018 ms; 2560x1440 build 0.021, stage 0.010 ms, `ui` pass 0.008 ms; 16 shapes, 197 glyphs at both.

## Files
- `screen.ctx`: `Screen`, `View`, `Actions`, `make`, `free`, `draw_screen`, `build_screen`, the cost.
- `hud.ctx`: the pieces, their frames, sizes, colours and motion, the buttons.
- `art.ctx`: `Art`, `read_art` (content/ui/frames.txt and its pictures), `upload_art`.

## Menus
The front end (`menu.ctx` here; `app/menu.ctx`, `app/front.ctx` in the shell): title, loading,
pause, load, save, settings and confirm pages, built from a `MenuView` and answering `MenuActions`
like the HUD. On by default in a window without `--script`, `--state`, `--frames`, `--shot` or
`--dump`; `--menu` forces it on, `--no-menu` off.

- **Fast start.** The renderer and the Screen come first and the title is drawn before anything of
  the World loads (`slice: title shown X ms after the start`). The records, the store, the World
  and physics load between title frames, the newest save applied as the World loads (Continue's);
  the models after them; then the view streams in behind the title (`run_front_frame`), so the
  preloaded pick plays at once (`slice: playable X ms after the start` when the view first is).
  Any other pick changes the World and shows the loading page until the view is playable again.
- **Saves:** `engine/slice/saves/` `auto`, `quick`, `slot_1` to `slot_3` (`.delta`), each with a
  `.meta` summary (saved, place, clock) so the load page lists them without the World. Quit to Title,
  Quit Game and closing the window write the autosave when ticks ran since the last save or load.
  F5 writes the quick slot.
- **Settings** (`saves/settings.txt`, `name value` lines): window mode and size (dropdowns), AA, GI,
  shadows (live: `render::set_aa`, `set_gi`, `set_shadows`), mouse sensitivity, invert look,
  interface motion, control hints. They set the window unless `--size` or `--fullscreen` did.
- **Keys:** Up/Down or W/S move, Enter/Space choose, Esc back (in play: the pause page), Left/Right
  change a setting, Tab the next settings tab; the pointer hovers and clicks.
- **Paths:** `menu/<page>/row_N`, `button_N`, `tab_N`, `title`, `option_N` (an open dropdown),
  `menu/loading/stage` (its `value` the bar), `menu/title/status`.
- **Art** (frames.txt): `backdrop_sky`, `backdrop_land`, `backdrop_near` (cover-fit; the last two
  drift after the pointer), `lantern_glow` at `# lantern_at X Y`, `vignette`, `emblem`, `title_rule`,
  `menu_*`, `slot_*`, `tab_*`, `arrow_*`, `slider_*`, `toggle_*`, `progress_*`, `dropdown_*`,
  `chevron_down`.
