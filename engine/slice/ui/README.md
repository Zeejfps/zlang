# engine/slice/ui

The game's UI: the HUD of The Lost Lantern as `ui/` widgets with real text, drawn by the renderer's
UI pass as `render::Frame.ui` (engine/render/README.md, The UI). Namespace `gui`. It reads the
view model (`game::Hud`) and the pointer's events, and writes nothing: what its buttons did comes
back as `Actions`, which the shell puts into the next tick's `game::Input` where the keys go
(UI_STATUS.md, Decisions). `view` stays render prep for the 3D scene.

## Signatures
```
struct Screen { ui: ui::Ui, lib: ui_fonts::Library, staged: ui_stage::Staged, faces: Faces, pages, time: f64, last: Sample, unclean: u32 }
struct Faces { body: ui::Font, bold: ui::Font, title: ui::Font }
struct View { hud: game::Hud, toast: ?game::Toast = null, tick: u64, alpha: f32, carrying: bool = false, notice: []u8 = "", width: u32, height: u32,
              events: []ui::Event = (none), motion: bool = true }
struct Actions { choice: i32 = 0, toggle_inventory: bool = false, back: bool = false }   // what the buttons did this frame
struct Drawn { staged: *ui_stage::Staged, actions: Actions }
struct Sample { build_ns: u64, stage_ns: u64, shapes: u32, glyphs: u32 }   // one frame's CPU cost
struct Cost { frames, build_ns, stage_ns, shapes, glyphs }                  // samples added up
fn make { mut fonts: ui_fonts::Fonts, mut mem: Mem } -> !*mut Screen            // the faces from their files; error gui::no_room, ui_fonts's
fn free { screen: *mut Screen, mut mem: Mem }
fn draw_screen { mut screen: Screen, mut clock: Clock, view: View } -> Drawn   // build + stage; the staged list valid until the next call
fn build_screen { mut screen: Screen, view: View } -> Actions                // build only (a script's frames): events, widgets, layout, emit
fn add_sample { mut cost: Cost, sample: Sample }
fn find_node { screen: Screen, path: []u8 } -> ?ui::Node                        // the last finished frame's node at a path
```
- **No renderer needed.** The Screen draws no image of its own; its glyphs reach the renderer
  through the Staged's atlas. So a frame of UI can be built headless, without a GPU, and read by
  path (`find_node`).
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
| `hud/toast` | label | the toast; `value` its fade, 0 to 1 | while a toast shows |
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
- **Look:** a choice row under the pointer gets an accent fill at 12 % (22 % while held); nothing
  else changes under the pointer.

## Layout
Units: a logical unit is 1/720 of the output's height (`FrameInfo.scale = height / 720`: 1.5 at
1080 lines, 2 at 1440). Everything is declared in units through `ui::Box` and `ui::TextStyle`; the
crosshair's marks are the one piece worked out in pixels. Text sizes are even numbers of units, so
whole pixels at 720, 1080 and 1440 lines:

| Size | Units | Pixels at 1080 / 1440 | For |
|---|---|---|---|
| body | 18 | 27 / 36 | the toast, the prompt, the dialogue's line and choices, the inventory, key caps |
| small | 14 | 21 / 28 | location, clock, the hint, the objective, "Tab" |
| title | 24 | 36 / 48 | the speaker, "Inventory", the notice |
| label | 12 | 18 / 24 | "Quest" over the quest's title (title face at body size) |

Each piece is a region: an element out of the flow that fills the screen and aligns its content to a
side, 20 units in (the margin), so a panel is sized by its text and the layout places it.

- **Top-left:** a 3-unit accent bar beside the location, the clock under it (9 units in).
- **Top-right:** the quest panel: "Quest" (label), the title (title face, body size, accent), the
  objective wrapped at 340 units.
- **Top-centre, at 25 % of the height:** the toast on a panel, wrapped at 60 % of the width, its lines
  centred. It fades in over its first 12 ticks and out over its last 45 (`Box.opacity`) and slides
  down 12 units as it appears: a pure function of the Toast row's ticks and the frame's alpha.
- **Centre:** the crosshair: a dot `p` pixels square (`to_pixels(2)`, at least 2) in a 3p dark rim;
  on a target the dot turns accent and four accent corner brackets (3p arms) appear 6p out.
  54 units under the centre: the prompt panel, the key as a cap, then the action.
- **Bottom, while talking:** the dialogue panel, 880 units wide (less on a narrow screen), 30 units
  up: the speaker (title), the line wrapped, a divider, the choices with their numbers as key caps,
  each wrapped beside its cap.
- **Bottom, otherwise:** the controls hint centred, keys (bold) in the accent, labels dim; while a
  light is carried (it hangs bottom-right) the first five only, from the left margin.
- **Left, centred (Tab):** the inventory panel, 320 units wide: "Inventory" (title) with "Tab" at the
  right, a divider, a line a stack with an accent bullet and the count right-aligned (bold, accent).
- **Centre, over everything:** the notice on a panel, title size.
- **Panels:** fill (14, 13, 12) at 72 %, a 2-unit accent top line at 90 %, a 1-unit accent border at
  35 %. Text (240, 234, 222), dim (178, 172, 160), accent (240, 182, 92), key caps' letters
  (24, 18, 10) on accent at 92 %. sRGB bytes, straight alpha, as the old HUD's.
- **Drop shadow:** text straight over the world (location, clock, hint) is drawn twice, a copy in
  black at 85 % one unit down and right (2 pixels at 1080 and 1440) under it. Why twice: the
  `TextEffect` shadow is drawn by a distance-field face only, and the Vulkan glyph shader has no
  distance-field branch; a backing panel would cover more of the scene than the old HUD did.

## Fonts
In `engine/third_party/alegreya-5026800/` (SIL OFL 1.1; UI_STATUS.md, Decisions), added from their
files (`ui_fonts::add_face_file`, mapped, never read whole), paths from the repository's root:
`AlegreyaSans-Medium.ttf` (body: `Faces.body`, the theme's font), `AlegreyaSans-Bold.ttf` (key caps,
hint keys, counts: `Faces.bold`), `AlegreyaSC-Bold.ttf` (titles: the speaker, the quest's title and
"Quest", "Inventory", the notice: `Faces.title`). Coverage faces only: the Vulkan glyph shader has no
distance-field branch yet (UI_STATUS.md, step 4), so neither `add_sdf_face_file` nor
`TextStyle.effect`.

## Measured (RTX 4090)
- `tests/ui/pacing.script`, windowed at 1920x1080 (prompt, dialogue and inventory segments of 300 ticks): average 6.944 ms, max 8.956 ms, 0 frames over 1.5x the average (before: 6.945 and 10.26); `ui` pass 0.007 ms of GPU (the old `hud` pass: 0.007); `slice: UI CPU ms per frame: build 0.0429 (widgets, layout, emit), stage 0.0136; 41 shapes, 223 glyphs`.
- `--bench 300` with the dialogue open (from `tests/state_start.delta`): 1920x1080 build 0.033, stage 0.016 ms, `ui` pass 0.018 ms; 2560x1440 build 0.021, stage 0.010 ms, `ui` pass 0.008 ms; 16 shapes, 197 glyphs at both.

## Files
- `screen.ctx`: `Screen`, `View`, `Actions`, `make`, `free`, `draw_screen`, `build_screen`, the cost.
- `hud.ctx`: the pieces, their sizes and colours, the buttons.
