# The Lost Lantern (engine/slice)

The slice's game: [GAME.md](GAME.md) is the spec, [DESIGN.md](DESIGN.md) the design, [CONFORMANCE.md](CONFORMANCE.md) the audit against PLAN.md. This file covers the **shell**: the program that joins data, physics and render (`main.ctx`, `app/`), its command line, scripts and tests.

## Build and run
- `bash engine/slice/run.sh [ARGS]`: builds Box3D if needed, compiles the shaders, builds `engine/slice/out/slice.exe`, copies `SDL2.dll` beside it, runs it from the repository's root.
- `bash engine/slice/run.sh` plays in a window. `--size WxH` (default 1280x720), `--fullscreen` (borderless), `--frames N` quits after N frames and prints frame times.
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
| Esc | leaves a dialogue, else closes the inventory, else quits (no confirmation) |
| F5 / F9 | save / load `engine/slice/saves/quick.delta`; a toast says "Saved.", "Loaded.", "No save yet." or that the load failed |
| F11 | fullscreen on / off |
| F12 | screenshot to `engine/slice/out/shot_NNNN.png` |
| click | captures the mouse; losing focus frees it. Gameplay input counts only while it is captured |

## Playing the quest
- A toast at the start: someone is by the fire at the outpost. Walk north-east to it; talk to Warden Mara (E), accept (1). She turns to face you as you come near.
- Follow the path and the lamp posts west, across the cell border, about 100 m to the mine's mouth.
- In the corridor the sentinel wakes; it follows you, hovering above head height.
- The lantern sits on a crate in the chamber: E. Walk back to Mara, talk, hand it over: quest complete, 5 coins. Her small talk goes on afterwards.
- Knock the crate stack west of the cabin over: Mara complains. The cabin's door is open: walk in.

## Command line
```
slice [--headless] [--fullscreen] [--size WxH] [--state FILE] [--script FILE] [--frames N] [--shot FILE] [--dump FILE] [--content DIR]
```
- Order: load records (`--content`, default `engine/slice/content`) and terrain; apply `--state`; build physics (at the state's `Origin`, else the player's cell); run `--script`; then `--frames N` ticks (headless) or frames (windowed); then `--shot`, `--dump`.
- `--headless`: no window. The renderer is created only when the script has a `shot` or `--shot` is given.
- Windowed with `--script`: the script drives the window's fixed-tick loop (each tick's input from the script; frames paced, rendered and presented as in play; keys and mouse ignored but Esc, which quits) and the program ends with the script. Its dump equals the headless run's.
- Exit code: 0; 1 when a script line fails (`script FILE:LINE: ...`) or on an error; 2 for bad arguments.
- Output: one line per event, records by ID and name: `tick 1364: woke #2242 sentinel`. Events: quest stages, wakes, pickups and inventory changes, location, trigger entry, talk lines and choices, toasts, origin shifts, save, load (dropped changes by ID), shots.

## Script commands
One per line; `//` starts a comment. Every tick a command runs is a real tick (logic, physics, reactions). The runner (app/script.ctx) is a state machine that hands its driver one tick's input at a time, so the same script runs headless or in the window.

| Command | What |
|---|---|
| `step N` | N ticks with the held keys |
| `hold KEY`, `release KEY` | keys `w a s d space shift` stay down / go up |
| `press KEY` | one tick with KEY down: also `e tab esc 1 2 3 4` |
| `look YAW PITCH` | absolute, degrees; yaw 0 = east (+X), 90 = north (+Y); applied by the next tick |
| `turn DYAW DPITCH` | relative, degrees; next tick |
| `face NAME` | turn to the entity's focus point (next tick) |
| `goto NAME [DIST] [TIMEOUT]` | walk (W, Shift if held) until within DIST m (default 2.0) of the entity, horizontally; fails after TIMEOUT ticks (default 3600) naming where it got stuck |
| `goto_pos CX CY X Y [DIST] [TIMEOUT]` | the same to a position (DIST default 0.5) |
| `teleport CX CY X Y Z` | a Teleport request, applied by one tick; Z in meters or `ground` |
| `shot FILE`, `dump FILE`, `save FILE`, `load FILE` | screenshot PNG; every table as records; the delta; load a delta (physics rebuilt) |
| `quick_save FILE`, `quick_load FILE` | what F5 / F9 do, toasts included, to FILE |
| `log TEXT`, `origin`, `probe` | print text; the physics origin cell; the player's position, velocity, ground entity, look, ground height and slope |
| `measure N`, `trace N` | N ticks, then speed, apex, drift, steadiness, ground gap; `trace` prints every tick too |
| `mark` | keep a copy of the state, for `expect matches_mark` |
| `memory [mark]` | print the heap's live bytes (std), Box3D's bytes and the scratch arena; `mark` keeps them for `expect memory_growth` |
| `fuzz SEED TICKS` | TICKS ticks of seeded random input, the invariants checked after each (Fuzz below) |
| `idle N` | N ticks standing still, timed; heap growth and awake props reported |

`expect` (fails the script with the actual value):

| Expect | Holds when |
|---|---|
| `quest NAME STAGE` | the quest is at STAGE |
| `has NAME [COUNT]`, `lacks NAME` | the player holds the entity, or COUNT (default ≥ 1) of the item definition; none |
| `awake NAME`, `dormant NAME` | its Dormant row is gone / there |
| `location TEXT` | the HUD's location is TEXT |
| `near NAME DIST`, `moved NAME MIN` | the player's feet are within DIST m of it; it is MIN m or more from its authored place |
| `at CX CY X Y R` | the player's feet are within R m of the position, horizontally |
| `grounded`, `talking`, `not_talking`, `inventory`, `no_inventory` | the character stands; a Talk row is / isn't there; the inventory is open / closed |
| `origin CX CY`, `shifts N` | the physics origin cell; origin shifts so far |
| `toast [TEXT]` | the toast shows TEXT (none without TEXT) |
| `speed LO HI`, `apex LO HI`, `gap LO HI`, `drift MAX`, `steady MAX` | of the last `measure` |
| `matches_mark TOL PLAYER_TOL` | the state equals the mark: positions and velocities within TOL, the player's within PLAYER_TOL, every other table equal |
| `memory_growth PCT` | heap and Box3D bytes grew at most PCT % since `memory mark` |
| `idle_growth PCT`, `idle_stable FACTOR`, `asleep` | of the last `idle`: heap growth; the last tenth's tick time ≤ FACTOR × the first tenth's; no dynamic body awake |

## Tests
- `bash engine/slice/tests/run_all.sh` (about a minute): every line PASS, else a non-zero exit. Logs in `engine/slice/out/tests/`.
- **Layers:** `ctxc check` of `engine/trials/game_logic` (game logic with data and world: no phys, no render), `data_demo` (data alone), `box3d` (Box3D and phys: no data, no render), `render_demo` (the renderer: no data, no phys) and `view_demo` (the view: no phys). These builds are the proof of PLAN's core rule; the game's own build joins every layer and can't show it.
- `playthrough.script`: the whole quest with real physics, the origin shift both ways, save + load midway; 7 shots in `engine/slice/out/playthrough/`.
- `props.script`: runs into the crate stack; crates topple, the bark fires.
- `saveload.script`: save in mid-air while running; while the crate stack falls; where the physics origin isn't the player's cell. Load; compare with the run that went on (Save and load).
- `bark_after_load.script`: saved while the stack falls, the bark fires after a load at the same tick as without it.
- `state.script` with `state_start.delta`: a playtest start state; the quest finishes in a few lines.
- `places.script`: the ore cart is solid; the mine's mouth is clear; the sentinel follows out of the corridor and into the cabin; in and out through the cabin's door; Esc leaves a dialogue and closes the inventory; Mara's small talk again and again; F9 with no save, F5/F9 mid-dialogue and mid-air.
- `feel.script`: walk and run speed, jump apex, standing on a slope, the rim, the border crossing.
- `soak.script`: five fuzz seeds × 20 000 ticks, then 60 000 ticks idle: 157 620 ticks, 44 min of game time, in about 3 s.
- `determinism`: the playthrough twice; final dumps byte-identical.
- `windowed playthrough`: the playthrough script in a real window (about 51 s); its final dump equals the headless one.

## Fuzz (app/fuzz.ctx)
- Input: keys held 10–90 ticks (forward 75 %, back 8 %, strafe 15 % each, run 40 %, jump 8 %), turning toward a wandering goal (the outpost, Mara, the cabin, the crate stack, the border, the mine's mouth and chamber, the rim, anywhere) with noise; looking at anything usable within 2.5 m and pressing E; dialogue choices, Esc, Tab; a teleport to some goals; a drop from up to 15 m onto a random place; a save, then a load 20–140 ticks later, every 25–50 s.
- Invariants after every tick: the player's position finite, inside the four cells, at most 0.5 m below the terrain's (bilinear) height and at most 68 m up (the crest + 5 m); every Transform finite and above z = −50. A breach fails the script naming seed, step, tick, entity and place.
- Found: no crash, panic, fall through the world or stuck state in 40 seeds × 30 000 ticks and 3 × 300 000 (4 h of game time, 400 save/load cycles). Every quest stage was reached by fuzz alone. The lowest feet were 0.34 m under the bilinear surface, in the air: the capsule floats 0.35 m above the feet and lands on a slope off-centre before the ground probe snaps the feet up.

## Measured
- feel.script: walk 4.500 m/s, run 7.500 m/s on the pad, steady to 0.0001 m/s a tick. Jump apex 1.062 m (1.1 m less the tick's discretisation). Standing on a 34° slope for 120 ticks: drift 0.0000 m. Running and jumping at the rim for 15 s gains at most 10 m (the foot of its 60° band; the crest is 20 m higher). Crossing x = 0 at a run, and the origin shift 16 m on: 7.500 m/s every tick, feet within 3.5 mm of the terrain.
- Windowed, 1280x720, RTX 4090 at 144 Hz, 600 frames after 30 warm-up frames: average 6.94 ms, max 8.5–8.7 ms (1.25× the average), no frame over 1.5×. The game advances by `render::pace_delta` (6.81–7.09 ms a frame). CPU per frame: ticks < 0.1 ms, building the frame < 0.06 ms.
- Idle (soak): a tick with everything asleep takes 0.004 ms; heap and Box3D bytes flat over 60 000 ticks; 100 loads leave Box3D's bytes flat.

## Architecture
```
main.ctx        capabilities, arenas, the heap; app::run_game
app/run.ctx     load; the headless loop; the windowed loop (pace_delta accumulator, input, F5/F9/F11/F12, render)
app/trace.ctx   run_tick: game::step_logic -> app::step_physics -> game::react_to_physics -> event log
app/sync.ctx    the physics sync: the only code that writes both phys and game tables
app/script.ctx  the script runner (next_action: one tick at a time); steer.ctx goto; check.ctx expect; fuzz.ctx fuzz, idle
app/input.ctx   keys -> game::Input; app/options.ctx the command line
```
- Data and logic: [game/README.md](game/README.md) (`game::World`, tick order, components, saves). Generic tables and records: [../data/README.md](../data/README.md).
- Physics: [../phys/README.md](../phys/README.md). Terrain and scatter: [terrain/README.md](terrain/README.md).
- Render prep: [view/README.md](view/README.md) (`view::build_frame`). Renderer, pacing, input: [../render/README.md](../render/README.md).
- The script runner and the trace also read physics (rays for `goto`, the origin, awake bodies): reads only.

## The sync (app/sync.ctx)
- Per tick: reconcile bodies (Body rows gone lose their body, new ones gain one); Teleport rows; origin shift; `Mover` → `phys::move_character`; `Kinematic.target` → `set_kinematic_target`; `phys::step`; `read_moved` → Transform + Motion; the character → Transform (feet), `Mover.velocity`, `Mover.grounded`, `Mover.ground`; contact begins → `World.contacts`.
- **Body pose:** a body sits at its collision shape's centre (phys shapes are centred); Transform is the entity's base. A dynamic or kinematic collision record with more than one shape is a load error (`app::compound_body`, naming the entity and the record). Why: phys has no offset shapes or compounds; one shape, converted in one place, and no shape silently dropped.
- **Statics:** fixed entities' shapes and scatter (yawed, scaled) are built once per physics world: boxes as `add_static_box`, capsules and spheres as fixed bodies with IDs from `0x4000_0000_0000_0000` (physics-only; never written to data). Why: phys has no anonymous round statics.
- **Character:** capsule and speeds from `def_player`; step height 0.35 m, slope limit 50°, jump speed √(2 g × 1.1 m) = 4.65 m/s, ground acceleration 60 m/s², in the air × `air_control` (18 m/s²). In the air a surface too steep to stand on is a wall for the velocity, and clipping never adds upward speed (phys/character.ctx).
- **Contacts:** begins of 1 N s or more; the begins of the first step after a build are dropped. Why: that step begins every pair already touching anew, with a stack's weight as impulse (6.5 N s under two crates, above the bark's 4); later begins are the same as without the build, so a load changes nothing the game reacts to.
- **Origin shift:** when the player is 16 m past the origin cell's border, between steps, to the player's cell; logged, counted and written to the session's `Origin` row. Why: hysteresis, so walking along a border never shifts back and forth; the row lets a load build physics where the uninterrupted run had it.
- **Load:** the physics world anew from the data (positions, rotations, velocities, the origin), the character from Transform and Mover (ground entity included).
- **Determinism:** 1 Box3D worker; bodies built in ascending ID order; no wall clock in a tick. Same machine, same inputs: the same dump, headless or windowed.

## Save and load
- Save = `game::save_state` (the delta). Load rebuilds physics from the data.
- What a load can't restore: Box3D's contact cache (warm starting), sleep state and timers. Bodies come back awake and re-settle.
- Measured (`saveload.script`): mid-air save, 90 ticks on: the player identical (0.000000 m); resting props within 0.17 mm. Saved while the crate stack falls, 120 ticks on: the player identical, the worst crate 7.4 mm apart. Saved where the origin is the neighbour cell: the shift happens at the same tick; props within 0.08 mm. `bark_after_load.script`: the bark at the same tick, crates within 3.7 cm after 80 ticks of tumbling. Every other table equal in each.

## Decisions
- **Headless `--frames N` runs N ticks; windowed it is N frames.** Why: headless has no frames unless a shot is asked for.
- **`teleport` and `press` run one tick.** Why: the request is the sync's; the next lines see the player there.
- **`goto` steers with physics rays** (knee height centre and shoulders, chest height; 1.6 m ahead) and strafes out after 75 ticks without progress. Why: real collisions, and trees and corners don't end a run.
- **A key pressed between two windowed ticks acts once on the next** (E, Tab, Esc, 1–4, Space). Why: at 144 Hz most frames run no tick; a press must not be lost.
- **Mouse motion not yet ticked is the view's `Look`.** Why: looking is smooth at the frame rate while the yaw in data moves per tick.
- **The game clock advances by `render::pace_delta`,** at most 0.25 s a frame and 5 ticks; a longer stall (minimized, a debugger) drops the time. Why: shown frames are whole vblanks apart while the loop wakes ±1 ms around them; a stall must not fast-forward.
- **Esc closes what is open before it quits.** Why: game logic has `Input.back` (leave the dialogue, close the inventory); quitting from a dialogue by reflex would lose the game.
- **F5/F9 toasts are message records the session names** (`saved`, `loaded`, `no_save`, `load_failed` in content/world.rec). Why: text is content. Scripts' `save`/`load` show none, so their comparisons stay clean; `quick_save`/`quick_load` test the keys' path.
- **The window title is code** (`app::TITLE`). Why: SDL takes a C string at window creation, before the records are read.

## Out of scope
Each named with its reason (PLAN.md, Doc style). "Time" means: the slice proves the layers join; this feature adds no proof of that.
- Audio: time; no sound assets, DESIGN.md names none.
- GLB models: time; GAME.md's meshes are procedural parts.
- Binary saves: time; text deltas serve saves, test states and dumps alike (PLAN.md's second encoding).
- Visibility buffer, meshlets, GPU culling, GI, ray tracing, clustered lights, TAA, CDLOD, bindless, upscalers, sky and cloud models, froxel fog: time (DESIGN.md, Render seam).
- Hot reload, play-from-here, a live link (PLAN.md, Playtesting): time; records load once at start.
- Streaming (cells in and out, async reads, residency): the slice is four cells, all resident; nothing to stream.
- Portals (PLAN.md, Volumes): one interior with one opening; its mouth is the volume's +X face (view/README.md).
- Terrain brushes and the terrain edit layer at run time: the valley is generated by `trials/terrain_tool`; no tool edits it while the game runs.
- Navigation (navmesh, graphs): no NPC walks; `goto` is a test driver steering by physics rays.
- Animation (skeletons, clips, ragdolls): no animated characters; Mara turning to the viewer is a view pose.
- Simulation levels below Full (Coarse, Data): every entity is near the player; nothing to demote.
- Tools (map editor, physics, dialogue editors): the slice's tools are its script commands and `trials/terrain_tool`.
- Terrain holes: the mine is a kit in a cutting (terrain/README.md).
- Joints and vehicles in the game: GAME.md has none; phys/README.md records the trial.
- Rebinding keys and mouse sensitivity in a settings file: GAME.md's controls are fixed for the slice.
- Cross-platform determinism: checked on one machine only. The tick calls libm's `sinf`, `cosf`, `acosf`, `atan2f`, `fmodf` (game/logic.ctx, phys/character.ctx), whose last bits may differ between C libraries, and PLAN lists compiler-guaranteed determinism (no FMA contraction, fixed operation order) as open language work. Same machine, same inputs give the same dump.
- Box3D workers > 1: not checked for identical dumps; the sync uses 1.
