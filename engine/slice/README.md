# The Lost Lantern (engine/slice)

The slice's game: [GAME.md](GAME.md) is the spec, [DESIGN.md](DESIGN.md) the design. This file covers the **shell**: the program that joins data, physics and render (`main.ctx`, `app/`), its command line, scripts and tests.

## Build and run
- `bash engine/slice/run.sh [ARGS]`: builds Box3D if needed, compiles the shaders, builds `engine/slice/out/slice.exe`, copies `SDL2.dll` beside it, runs it from the repository's root.
- `bash engine/slice/run.sh` plays in a window. `--size WxH` (default 1280x720), `--frames N` quits after N frames and prints frame times.
- `bash engine/slice/run.sh --state engine/slice/tests/state_start.delta` starts from a hand-written state (quest at stage 20, lantern held, by Mara).
- `kotor/tools/ctxc check engine/slice`: compile errors only.

## Controls
| Key | Action |
|-----|--------|
| W A S D, mouse | move, look (sensitivity 0.0022 rad per count) |
| Space / Shift | jump / run |
| E | talk, pick up (crosshair on it, within 2.6 m) |
| 1–4 | dialogue choice |
| Tab | inventory |
| F5 / F9 | save / load `engine/slice/saves/quick.delta` |
| F12 | screenshot to `engine/slice/out/shot_NNNN.png` |
| Esc | quit. Losing focus frees the mouse; a click captures it again |

## Playing the quest
- From the start, walk north-east to the outpost; talk to Warden Mara by the fire (E), accept (1).
- Follow the path and the lamp posts west, across the cell border, about 100 m to the mine's mouth.
- In the corridor the sentinel wakes; it follows you, hovering above head height.
- The lantern sits on a crate in the chamber: E. Walk back to Mara, talk, hand it over: quest complete, 5 coins.
- Knock the crate stack west of the cabin over: Mara complains.

## Headless
```
slice [--headless] [--size WxH] [--state FILE] [--script FILE] [--frames N] [--shot FILE] [--dump FILE] [--content DIR]
```
- `--headless`: no window. The renderer is created only when the script has a `shot` or `--shot` is given.
- Order: load records (`--content`, default `engine/slice/content`) and terrain; apply `--state`; build physics; run `--script`; then `--frames N` ticks (headless) or frames (windowed); then `--shot`, `--dump`.
- Windowed with `--script`: the script runs first, then the window.
- Exit code: 0; 1 when a script line fails (`script FILE:LINE: ...`) or on an error; 2 for bad arguments.
- Output: one line per event, records by ID and name: `tick 1364: woke #2242 sentinel`. Events: quest stages, wakes, pickups and inventory changes, location, trigger entry, talk lines and choices, toasts, origin shifts, save, load, shots.

## Script commands
One per line; `//` starts a comment. Every tick a command runs is a real tick (logic, physics, reactions).

| Command | What |
|---|---|
| `step N` | N ticks with the held keys |
| `hold KEY`, `release KEY` | keys `w a s d space shift` stay down / go up |
| `press KEY` | one tick with KEY down: also `e tab 1 2 3 4` |
| `look YAW PITCH` | absolute, degrees; yaw 0 = east (+X), 90 = north (+Y); applied by the next tick |
| `turn DYAW DPITCH` | relative, degrees; next tick |
| `face NAME` | turn to the entity's focus point (next tick) |
| `goto NAME [DIST] [TIMEOUT]` | walk (W, Shift if held) until within DIST m (default 2.0) of the entity, horizontally; fails after TIMEOUT ticks (default 3600) naming where it got stuck |
| `goto_pos CX CY X Y [DIST] [TIMEOUT]` | the same to a position (DIST default 0.5) |
| `teleport CX CY X Y Z` | a Teleport request, applied by one tick; Z in meters or `ground` |
| `shot FILE`, `dump FILE`, `save FILE`, `load FILE` | screenshot PNG; every table as records; the delta; load a delta (physics rebuilt) |
| `log TEXT`, `origin`, `probe` | print text; the physics origin cell; the player's position, velocity, look, ground height and slope |
| `measure N`, `trace N` | N ticks, then speed, apex, drift, steadiness, ground gap; `trace` prints every tick too |
| `mark` | keep a copy of the state, for `expect matches_mark` |

`expect` (fails the script with the actual value):

| Expect | Holds when |
|---|---|
| `quest NAME STAGE` | the quest is at STAGE |
| `has NAME [COUNT]`, `lacks NAME` | the player holds the entity, or COUNT (default ≥ 1) of the item definition; none |
| `awake NAME`, `dormant NAME` | its Dormant row is gone / there |
| `location TEXT` | the HUD's location is TEXT |
| `near NAME DIST`, `moved NAME MIN` | the player's feet are within DIST m of it; it is MIN m or more from its authored place |
| `grounded`, `talking`, `not_talking` | the character stands; a Talk row is / isn't there |
| `origin CX CY`, `shifts N` | the physics origin cell; origin shifts so far |
| `toast [TEXT]` | the toast shows TEXT (none without TEXT) |
| `speed LO HI`, `apex LO HI`, `gap LO HI`, `drift MAX`, `steady MAX` | of the last `measure` |
| `matches_mark TOL PLAYER_TOL` | the state equals the mark: positions and velocities within TOL, the player's within PLAYER_TOL, every other table equal |

## Tests
- `bash engine/slice/tests/run_all.sh`: builds, runs each, PASS/FAIL per test, non-zero exit on a failure. Logs in `engine/slice/out/tests/`.
- `playthrough.script`: the whole quest with real physics, the origin shift both ways, save + load midway; shots in `engine/slice/out/playthrough/`.
- `props.script`: runs into the crate stack; crates topple, the bark fires.
- `saveload.script`: save in mid-air while running, and while the crate stack falls; load; compare with the run that went on (see Save and load).
- `state.script` with `state_start.delta`: a playtest start state; the quest finishes in a few lines.
- `feel.script`: walk and run speed, jump apex, standing on a slope, the rim, the border crossing.
- `determinism`: the playthrough twice; final dumps byte-identical.

## Measured (feel.script, headless)
- Walk 4.500 m/s, run 7.500 m/s on the pad, steady to 0.0001 m/s a tick. Jump apex 1.062 m (1.1 m less the tick's discretisation).
- Standing on a 34° slope for 120 ticks: drift 0.0000 m.
- The rim: running and jumping at it for 15 s gains at most 10 m (to the foot of its 60° band); the crest is 20 m higher.
- Crossing x = 0 at a run and the origin shift 16 m on: speed 7.500 m/s every tick, feet within 3.5 mm of the terrain.
- Windowed, 1280x720, RTX 4090, vsync 144 Hz: 6.945 ms average, max 7.1�8.7 ms after 30 warm-up frames; per frame the ticks take < 0.1 ms, building the frame < 0.06 ms, the GPU 0.18 ms.
- In about 3 of 10 runs one frame's `draw_frame` returns at once and a later one waits two vblanks (13.9 ms): render_vk's present queue slipping a frame under FIFO, also seen in render_demo (friction/shell.md, 9).

## Architecture
```
main.ctx        capabilities, arenas, the heap; app::run_game
app/run.ctx     load; headless driver (script, shots, dump); windowed loop (60 Hz accumulator, render)
app/trace.ctx   run_tick: game::step_logic -> app::step_physics -> game::react_to_physics -> event log
app/sync.ctx    the physics sync: the only code that touches both phys and game tables
app/script.ctx  the script runner; app/input.ctx keys -> game::Input; app/options.ctx the command line
```
- Data and logic: [game/README.md](game/README.md) (`game::World`, tick order, components, saves). Generic tables and records: [../data/README.md](../data/README.md).
- Physics: [../phys/README.md](../phys/README.md). Terrain and scatter: [terrain/README.md](terrain/README.md).
- Render prep: [view/README.md](view/README.md) (`view::build_frame`). Renderer: [../render/README.md](../render/README.md).

## The sync (app/sync.ctx)
- Per tick: reconcile bodies (Body rows gone lose their body, new ones gain one); Teleport rows; origin shift; `Mover` → `phys::move_character`; `Kinematic.target` → `set_kinematic_target`; `phys::step`; `read_moved` → Transform + Motion; the character → Transform (feet), `Mover.velocity`, `Mover.grounded`; contact begins → `World.contacts`.
- **Body pose:** a body sits at its first collision shape's centre (phys shapes are centred); Transform is the entity's base. Why: phys has no offset shapes; the conversion is one place.
- **Statics:** fixed entities' shapes and scatter (yawed, scaled) are built once per physics world: boxes as `add_static_box`, capsules and spheres as fixed bodies with IDs from `0x4000_0000_0000_0000`. Why: phys has no anonymous round statics.
- **Character:** capsule and speeds from `def_player`; step height 0.35 m, slope limit 50°, jump speed √(2 g × 1.1 m) = 4.65 m/s, ground acceleration 60 m/s², in the air × `air_control` (18 m/s²).
- **Contacts:** begins of 1 N s or more, from 30 ticks after a physics world is built. Why: a new world begins every resting contact in its first step, with the stack's weight as impulse (6.5 N s under two crates, above the bark's 4).
- **Origin shift:** when the player is 16 m past the origin cell's border, between steps, to the player's cell; logged and counted. Why: hysteresis, so walking along a border never shifts back and forth. The playthrough shifts once each way.
- **Load:** the physics world is built anew from the data (positions, rotations, velocities), origin at the player's cell, the character from Transform and Mover.
- **Determinism:** 1 Box3D worker; bodies built in ascending ID order; no wall clock in a tick. N workers isn't checked for identical dumps.

## Save and load
- Save = `game::save_state` (the delta). Load rebuilds physics from the data.
- What a load can't restore: Box3D's contact cache (warm starting), sleep state and timers. Bodies come back awake and re-settle.
- Measured (`saveload.script`): mid-air save, 90 ticks on: the player identical (0.000000 m); resting props within 0.17 mm. Saved while the crate stack falls, 120 ticks on: the player identical, the worst crate 7.4 mm apart. Every other table equal.

## Decisions
- **Headless `--frames N` runs N ticks; windowed it is N frames.** Why: headless has no frames unless a shot is asked for.
- **`teleport` runs one tick.** Why: the request is the sync's; the next lines see the player there.
- **`goto` steers with physics rays** (knee height centre and shoulders, chest height; 1.6 m ahead) and strafes out after 75 ticks without progress. Why: real collisions, and trees and corners don't end a run.
- **A key pressed between two windowed ticks acts once on the next** (E, Tab, 1–4, Space). Why: at 144 Hz most frames run no tick; a press must not be lost.
- **Mouse motion not yet ticked is the view's `Look`.** Why: looking is smooth at the frame rate while the yaw in data moves per tick.
- **At most 5 ticks per frame;** a longer stall drops the time. Why: a hitch doesn't turn into a fast-forward.

## Out of scope
- Audio: time; the slice has no sound assets and DESIGN.md names none.
- GLB models: time; GAME.md's meshes are procedural parts.
- Binary saves: time; text deltas serve saves, test states and dumps alike (PLAN.md's second encoding).
- Visibility buffer, GI, ray tracing and the rest of PLAN's render pipeline: time (DESIGN.md, Render seam).
- Terrain holes: the mine is a kit in a cutting (terrain/README.md).
- Joints and vehicles in the game: GAME.md has none; phys/README.md records the trial.
- Rebinding keys and mouse sensitivity in a settings file: GAME.md's controls are fixed for the slice.
