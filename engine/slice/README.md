# The Lost Lantern (engine/slice)

The slice's game: [GAME.md](GAME.md) is the spec, [DESIGN.md](DESIGN.md) the design, [CONFORMANCE.md](CONFORMANCE.md) the audit against PLAN.md. The living world (a streamed 16×16-cell world, simulation levels, navigation, schedules, animation): [WORLD_DESIGN.md](WORLD_DESIGN.md) the contract, [WORLD_STATUS.md](WORLD_STATUS.md) the stages and numbers. This file covers the **shell**: the program that joins data, physics and render (`main.ctx`, `app/`), its command line, scripts and tests.

## Build and run
- `bash engine/slice/run.sh [ARGS]`: builds Box3D if needed, compiles the shaders, then the derived data the game reads, then `engine/slice/out/slice.exe` (copies `SDL2.dll` beside it) and runs it from the repository's root. The derived data, in order:
  - the textures (`engine/trials/texture_tool -- build`: about 0.3 s when up to date);
  - the world's terrain (`engine/trials/terrain_tool -- --world`: node tiles, the index, scatter rules; full build 13 s, up to date about 40 ms);
  - the cell manifests (`engine/trials/manifest_tool`: about 1 s when up to date, most of it hashing the models);
  - the navigation cache (`engine/trials/nav_tool -- build`: navmesh tiles, the cell graph, the world graph; 11.5 s for 256 tiles on 8 workers, 0.85 s up to date, a tile rebuilt where collision changed).
- **The derived cache:** `engine/slice/out/derived/` (git-ignored): `textures/`, `terrain/`, `manifests/manifests.rec`, `nav/`. The world's terrain is derived, never committed (WORLD_STATUS.md, Decisions). A first run in a fresh checkout builds the terrain and the nav tiles from scratch (about 13 s and 11.5 s on this machine, on top of the textures and the game).
- meshoptimizer is not built by run.sh: `bash engine/meshopt/build_meshopt.sh` once in a fresh checkout.
- `SLICE_EXE=engine/slice/out/NAME/slice.exe bash engine/slice/run.sh ...`: builds and runs that exe instead. Why: one exe per person or agent, so nobody replaces an exe another is running (FRICTION.md 272).
- `bash engine/slice/run.sh` plays in a window. `--size WxH` (default 1280x720), `--fullscreen` (borderless), `--frames N` quits after N frames and prints frame times and each pass's GPU time.
- `ENGINE_VALIDATE=1 bash engine/slice/run.sh ...`: under the Vulkan validation layer (run.sh points `VK_ADD_LAYER_PATH` at msys2's). Each distinct error or warning is printed once (standard error); at exit `validation: N errors, M warnings`, exit code 3 when N > 0 (engine/render/README.md, Validation).
- `bash engine/slice/run.sh --headless --bench 300 --size 2560x1440`: GPU time per pass without a window (`--bench`, below).
- **The renderer** is the visibility buffer, the only one (engine/render_vk/PIPELINE.md: meshlets, two-phase GPU occlusion culling, the material library, a thin G-buffer, deferred lighting with a clustered light grid, RT shadows, GI, the Hillaire sky, forward+ glass, TAA). It draws the records' GLB models with their material records and detail textures (view/README.md, Models); a mesh record without a `model` draws its primitive parts (a content author's placeholder; Tests, "primitive fallback").
- It needs a GPU with ray queries, acceleration structures and mesh shaders: without them `create` fails (engine/render/README.md, Device). Headless runs that draw nothing (no shot, `--shot` or `--bench`) create no renderer and need no GPU.
- The renderer's own references and views: `--debug-view NAME` (render::DebugView: meshlets, instances, triangles, depth, phases, albedo, normals, roughness, metallic, emissive, motion, model, light_count, mip, reproject; sun_shadow, rt_primary, rt_depth_error; reactive, viewmodel, transparent_overdraw; gi, gi_probes, radiance_cache, screen_probes, gi_only, direct_only; taa_history_weight, taa_disocclusion, jitter) shows what it draws instead of the picture; `--no-hud` takes shots without the HUD (for comparing two shots); `--no-occlusion` turns the depth-pyramid tests off; `--gi on|off` and its knobs (`--gi-probe-rays`, `--gi-probe-period`, `--gi-screen-spacing`, `--gi-screen-rays`, `--gi-settle`); `--aa off|taa|reference` and `--no-reactive` (TAA, Tests).
- Shadows are ray-traced (engine/render_vk/PIPELINE.md, RT scene): `--shadows ray|off` (the default; none: the lighting's cost without shadow rays), `--blas-budget N` (BLAS triangles built per frame). With the `rt_depth_error` view, after each shot: `slice: rt depth: M of C pixels compared match the raster depth (P %), E left out`. A shot first draws frames until the RT scene has every mesh (`render::is_scene_ready`), so shots don't depend on the budget.
- `--frames N` and `--bench N` print, after the per-pass GPU times, `slice: culling (total, after instance culling, drawn in phase 1, phase 2): instances ...; meshlets ...; triangles ...`, `slice: transparent meshlets drawn N; light grid: N lights, N cell entries, built in X ms (CPU)`, `slice: BLAS builds: T triangles in F frames, X ms of GPU time, the slowest frame Y ms`, `slice: RT scene: N BLAS built, Q queued, X MB of BLAS in a P MB pool (C MB given back by compaction), TLAS X MB, N instances; rays: sun N, lights N, camera N` and a `slice: GI rays: ...` line.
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
| click | captures the mouse; losing focus frees it. Gameplay input counts only while it is captured; until then "Click to play" shows mid-screen |

## Playing the quest
- A toast at the start: someone is by the fire at the outpost. Walk north-east to it; talk to Warden Mara (E), accept (1). She turns to face you as you come near.
- Follow the path and the lamp posts west, across the cell border, about 100 m to the mine's mouth.
- In the corridor the sentinel wakes; it follows you, hovering above head height.
- The lantern sits on a crate in the chamber: E. Walk back to Mara, talk, hand it over: quest complete, 5 coins. Her small talk goes on afterwards.
- Knock the crate stack west of the cabin over: Mara complains. The cabin's door is open: walk in.

## How to play the bigger world
The valley is in the middle of a 16×16-cell world (cells −8 to 7), 2048 m a side, ringed by mountains (GAME.md, World layout). The HUD's top-left shows the place and, under it, the game time ("Day 1, 06:00"; 1 game minute = 1 real second, a day 24 real minutes; the session starts at 06:00).
- **Out of the valley:** from the outpost pad's east edge the road climbs north-east through the pass in the east rim (cell (1, 0) local (0, 78)), past two cairns, to the Waystone (1, 0) (102, 78): 187 m.
- **The road:** Waystone → the Crossroads (3, 2) (36, 2) with its signpost: 262 m; Crossroads → the Old Watchtower (4, 3) (76, 108), a ruin on a rise: 288 m; Watchtower → Redbrook (5, 5) (112, 112): 308 m. A branch runs south from the Crossroads to the Old Quarry (4, −2) (91, 98), cut into a hill's flank: 459 m. Roads are 4 m wide and no steeper than 11.5 degrees.
- **Redbrook:** 1014 m from the outpost in a straight line; a village on a 34 m pad: four houses, a barn, a well, a market stall, a fire, three lamp posts, a notice board. Its four residents work, eat at the fire at noon and supper, and sleep at their doors (GAME.md, People).
- **The outpost's day:** a cook at the fire and a scout at the lamp post by day, both by the cabin at night.
- **The caravan:** Trader Oswin with a pack mule and a covered wagon, a two-day round: leaves the outpost 06:00, rests at the Crossroads 11:31 to 11:45, reaches Redbrook 18:42; next day leaves 06:00, Crossroads 12:57 to 13:40, back at the outpost 19:11. Walk up the road to meet him; talk (E): an apple for a coin.
- **What to look for:** people at their places by the hour (Redbrook at noon is at the fire); walking people step in time with the ground they cover, feet on the slope; a traveller far off is still on the road where its schedule puts it when you reach it (it comes up from Data low to Full as you approach: 200, 80 and 30 m; WORLD_STATUS.md, Simulation levels); the terrain drawn to the horizon.
- **Places have names:** the HUD shows The Valley, Warden's Outpost, The Hill Country (between places), The Waystone, The Crossroads, The Old Watchtower, Redbrook, The Old Mine as you cross their Territory volumes (`content/volumes/valley.rec`, `road.rec`).
- **Everyone answers:** E on any of the 19 people opens a short dialogue (`content/dialogue/people.rec`).
- **Watch it played:** `bash engine/slice/run.sh --script engine/slice/tests/world/polish_tour.script` plays the whole game in a window in about eight minutes: Mara, the pass, the waystone, Oswin's apple on the road, Redbrook and its baker, the mine, back to Mara. Esc quits.
- **The light does not follow the clock** (WORLD_STATUS.md, Exclusions): it is always the same afternoon sun; the clock, the schedules and the caravan run.
- There is no sleep or wait key (Out of scope): a script's `wait HH:MM` skips ahead by running the ticks.

## Command line
```
slice [--headless] [--fullscreen] [--size WxH] [--state FILE] [--script FILE] [--frames N] [--shot FILE]
      [--dump FILE] [--content DIR] [--frame-trace FILE] [--bench N] [--debug-view NAME]
      [--aa off|taa|reference] [--no-reactive] [--no-occlusion] [--shadows ray|off] [--blas-budget N]
      [--no-hud] [--gi on|off] [--gi-probe-rays N] [--gi-probe-period N] [--gi-screen-spacing N]
      [--gi-screen-rays N] [--gi-settle N]
      [--terrain DIR] [--manifests FILE] [--stream-io sync|async|scramble:SEED] [--stream-delay N]
      [--stream-budget-mb N] [--stream-trace FILE] [--no-prefetch] [--stream-nowait]
      [--view-budget-mb N] [--view-evict on|off] [--view-inline] [--view-trace FILE] [--upload-budget N]
      [--view-near on|off] [--view-skirts on|off] [--view-scatter on|off] [--view-node-stride N] [--view-error PX]
```
- Order: load records (`--content`, default `engine/slice/content`), the terrain store (`--terrain`) and the navigation graphs and plan tiles; apply `--state`; build physics (at the state's `Origin`, else the player's cell) with its collision ring; run `--script`; then `--frames N` ticks (headless) or frames (windowed); then `--shot`, `--dump`.
- **The simulation's streaming** (terrain/README.md, Streaming):
  - `--terrain DIR`: the derived world (default `engine/slice/out/derived/terrain`).
  - `--manifests FILE`: the cell manifests (default `engine/slice/out/derived/manifests/manifests.rec`).
  - `--stream-io sync|async|scramble:SEED`: the read seam's backend: synchronous reads, a worker thread (the default), or completions held and shuffled by a seeded order (the determinism tests).
  - `--stream-delay N`: scramble's most pumps a read is held (default 6).
  - `--stream-budget-mb N`: the simulation side's budget: tiles, scatter and Box3D's bytes (default 24).
  - `--stream-trace FILE`: one line a tick: resident bytes and the ring (the budget's curve).
  - `--no-prefetch`: nothing read ahead: every cell is waited for (a control).
  - `--stream-nowait`: a tick goes on without a cell that isn't ready, counted instead of an error (the determinism tests' control).
- **The view's streaming** (view/stream.ctx; render_vk/PIPELINE.md, Streaming and Far terrain):
  - `--view-budget-mb N`: the view's residency manager's GPU byte budget (default 256).
  - `--view-evict on|off`: eviction (off: the budget check's control).
  - `--view-inline`: the view's jobs on the frame thread, not the builder thread (the hitch checks' control).
  - `--view-trace FILE`: one line a frame: GPU memory by category.
  - `--upload-budget N`: the renderer's upload bytes a frame (`render::Config.upload_budget`, default 8 MiB).
  - `--view-near on|off`: the near cells drawn at full detail (off: far nodes everywhere: the near/far colour check).
  - `--view-skirts on|off`: far terrain's skirts (off: the crack check's control).
  - `--view-scatter on|off`: scatter drawn (off: the crack check, where trees against the sky are not cracks).
  - `--view-node-stride N`: far node meshes every N-th sample (default 4; a power of two up to 256; the pop check's control: errors stay measured at 4).
  - `--view-error PX`: the far terrain selection's screen-space error threshold, whole pixels (default 1).
- `--headless`: no window. The renderer is created only when the script has a `shot`, or `--shot` or `--bench` is given; without one, no GPU is needed. With one, the GPU must have ray tracing and mesh shaders (Build and run): a headless shot draws the same picture as the window.
- `--frame-trace FILE` (windowed): one line per presented frame: raw and paced dt, ticks run, alpha, the camera (f64 meters from the player's feet when the trace began), its yaw and pitch, the step and turn since the last frame, the ticks' CPU time, and the script's `track`ed entities on screen (pixels) and in the camera's frame (app/frames.ctx), and a `gpu_NAME_ms` column per pass (the newest frame the GPU had finished; `-` when none or the pass didn't run).
- `--frames N` windowed: after the frame-time lines, `slice: GPU ms per pass at WxH over F frames: tables ... frame ...` (each pass's name and average, the frames after the 30 warm-up ones).
- `--bench N` (headless): after the script and `--frames`, draws the final state N times at `--size` and prints the same line (the first 10 frames not counted); a renderer is made for it. Why: a headless run otherwise draws only its shots, single frames.
- Windowed with `--script`: the script drives the window's fixed-tick loop (each tick's input from the script; frames paced, rendered and presented as in play; keys and mouse ignored but Esc, which quits) and the program ends with the script. Its window stays on top of the others, with the focus or without (`render::Config.on_top`): a test measures its frames, and Windows slows a window that others cover whole to 64 Hz (engine/render/README.md, Pacing). Its dump equals the headless run's.
- Exit code: 0; 1 when a script line fails (`script FILE:LINE: ...`) or on an error; 2 for bad arguments; 3 when the validation layer (`ENGINE_VALIDATE=1`) counted errors.
- Output: one line per event, records by ID and name: `tick 1364: woke #2242 sentinel`. Events: quest stages, wakes, pickups and inventory changes, location, trigger entry, talk lines and choices, toasts, origin shifts, save, load (dropped changes by ID), shots; and from the living world: level changes (`tick N: level #id name data_high -> coarse`), stream waits, schedule events (set off, arrived, minutes off the timetable), travellers passing a settlement or landmark, footsteps within 20 m (`tick N: footstep #id name left (12.3 m)`).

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
| `shot_now FILE` | a screenshot as the game shows it, unsettled (GI and TAA as they run, mid-turn or mid-walk): windowed the frame last presented, headless one frame drawn now; `shot` settles first (engine/render_vk/PIPELINE.md, the shot rule) |
| `quick_save FILE`, `quick_load FILE` | what F5 / F9 do, to FILE; their notice ("Saved.", "Loaded." ...) comes with the next tick's Input |
| `log TEXT`, `origin`, `probe` | print text; the physics origin cell; the player's position, velocity, ground entity, look, ground height and slope |
| `measure N`, `trace N` | N ticks, then speed, apex, drift, steadiness, ground gap; `trace` prints every tick too |
| `mark` | keep a copy of the state, for `expect matches_mark` |
| `memory [mark]` | print the heap's live bytes (std), Box3D's bytes and the scratch arena; `mark` keeps them for `expect memory_growth` |
| `fuzz SEED TICKS` | TICKS ticks of seeded random input, the invariants checked after each (Fuzz below) |
| `idle N` | N ticks standing still, timed; heap growth and awake props reported |
| `mouse_rate YAW PITCH [paced]` | windowed: degrees a second fed each frame through the window's mouse path (counts over the frame's wall time, as a mouse's come; `paced`: over its game time); `0 0` stops |
| `track FIXED [MOVING]` | windowed: entities the frame trace and `frames` follow on screen (`-` for none) |
| `frames NAME`, `frames end [MAX_STEP] [MAX_TURN]` | windowed: a segment of presented frames; at its end the camera's per-frame step and turn (mean, sd, min, max, frames > 15 % off the mean), frame times, ticks per frame, the tracked mover's step; fails when more frames than MAX are off (`-`: no limit). Headless: nothing |
| `near NAME DIST` | teleports the player DIST m south of the entity, on the full-detail ground, looking at it (one tick: a test's way to an actor wherever its route took it) |
| `speed K` | the player's movement wish times K (0 < K ≤ 20): a test's fast traversal |
| `zoom K` | the player's Sight zoom (1 to 20; 1 none): relevance's sight range and cone |
| `stream`, `stream mark`, `stream cell CX CY [chained]` | the streaming stats since the start and since the mark (waits, catch-ups, longest tick, missing collision count from the mark); a cell's scatter as the ring prepared it (count and hash of every placement) and its statics in physics; `chained`: the order test's control (the loader before streaming) |
| `levels` | actors per level, moving bodies, and since `levels mark`: mean tick, pick, actors, physics and react times, promotions and the worst promoted feet off the ground, level changes |
| `levels mark`, `levels margin K`, `levels force LEVEL\|auto` | start those sums anew; every level margin times K (0 to 4; 0: the flip-flop control); every actor at LEVEL (the cost measurements; the ring rule still holds) |
| `levels snap\|proxies\|smooth\|ring\|straight on\|off` | test switches: promoted walkers snapped to the ground; Data-level hit proxies; Data-level movers drawn along their routes; the ring rule; `straight on`: planned paths keep their coarse legs unrefined (the path control). Off (on for `straight`) is each check's control |
| `unpin NAME`, `watch NAME`, `actor NAME` | removes its Pin row (the pin control); follows its level every tick (for `expect lowest`, `expect changes`); prints its level, Transform, route (caught up to now) and whether it has a body |
| `sight [MAX]` | what the player's sight ray meets within MAX m (default 600): ground or scenery, or an entity with its level and the part hit (body, hit proxy, or a Full actor's bone capsule) |
| `time`, `wait HH:MM` | prints the game time; runs the real ticks up to that time of day (the next one; a whole day if it is that time now) |
| `schedule NAME`, `path NAME`, `navigation` | a scheduled person's entry, state, place, where its route puts it, level, feet over the ground (an escort: its leader and gap); its planned path, each piece checked walkable on the plan tiles' navmesh; paths planned, promotions snapped (farthest), ring tiles read and their mean time |
| `anim NAME`, `anim on\|off` | its Anim row (level, state, phase, speed, blend), the phase of data, the ground walked, the stride; stepping the poses at all (off: the cost baseline) |
| `anim match on\|off`, `anim promote data\|zero` | rate matching in every rig (off: the in-step control); promotions at the phase of data or at 0 (the control) |
| `anim watch NAME`, `anim watched`, `anim bones NAME` | counts its pose cycles and the ground it covers from now; prints cycles × stride against the ground; its hit capsules now |
| `aim NAME PART` | the player looks at the middle of NAME's capsule PART (a bone capsule, `proxy`, or `gap`: between the calves), at once |
| `pace NAME M/S` | a route walker's speed from now (its Route restarted here) |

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
| `on NAME`, `on ground` | the player stands on that entity (`Mover.ground`); on terrain or level geometry |
| `origin CX CY`, `shifts N` | the physics origin cell; origin shifts so far |
| `toast [TEXT]` | the toast shows TEXT (none without TEXT) |
| `speed LO HI`, `apex LO HI`, `gap LO HI`, `drift MAX`, `steady MAX` | of the last `measure` |
| `matches_mark TOL PLAYER_TOL` | the state equals the mark: positions and velocities within TOL, the player's within PLAYER_TOL, every other table equal |
| `memory_growth PCT` | heap and Box3D bytes grew at most PCT % since `memory mark` |
| `idle_growth PCT`, `idle_stable FACTOR`, `asleep` | of the last `idle`: heap growth; the last tenth's tick time ≤ FACTOR × the first tenth's; no dynamic body awake |
| `resident CX CY`, `not_resident CX CY` | the cell is / isn't in the collision ring with its height field in physics |
| `stream_waits MAX`, `catch_ups MAX`, `no_collision MAX`, `longest_tick MS` | since `stream mark`: ticks that waited for what nobody asked for; ticks that blocked on work in flight; ticks a cell near the feet lacked its field (with `--stream-nowait`); the longest tick's own work |
| `under_budget` | no tick's resident bytes over the stream budget so far |
| `level NAME LEVEL` | the actor is at LEVEL (`full`, `coarse`, `data_high`, `data_low`) |
| `lowest LEVEL`, `changes MAX` | of the `watch`ed actor since the watch: it never went below LEVEL; at most MAX level changes |
| `bodies_match` | the moving bodies are exactly the Full and Coarse dynamic and kinematic entities |
| `promoted_ground MAX` | the worst promoted walker's feet within MAX m of the ground since `levels mark` (at least one promoted) |
| `sight NAME\|none [MAX]` | the sight ray (physics and hit proxies) meets NAME, or no entity, within MAX m (default 600) |
| `sight_bone NAME PART [MAX]`, `sight_bone none [MAX]` | the sight ray, refined by bone capsules, meets NAME's PART (a bone capsule, `proxy` or `body`); or no entity |
| `anim_phase NAME TOL`, `anim_step PCT` | its pose phase within TOL cycles of the phase of data; the `anim watch`'s cycles × stride within PCT % of the ground covered |
| `time HH:MM` | the game time's hour and minute |
| `at_place NAME [M]` | the scheduled person stays at its entry's place, within M m (default 0.3) horizontally |

## Tests
- `bash engine/slice/tests/run_all.sh` (about 6 minutes before the living world's tests, most of it the renderer's lines and the windowed runs): every line PASS, else a non-zero exit. Logs in `engine/slice/out/tests/`. It ends by calling `tests/run_world.sh` (World tests, below).
- `SLICE_EXE=engine/slice/out/NAME/slice.exe SLICE_LOGS=engine/slice/out/NAME/tests bash engine/slice/tests/run_all.sh`: an exe and a log folder of one's own; render_demo, image_diff and terrain_view are built once beside the exe. Why: two people or agents never lock or replace each other's executables (FRICTION.md 272). The shot folders (`engine/slice/out/<name>/`) stay shared: one suite at a time.
- Every line that compares against a reference runs a control that must fail, every run (below, "control").
- **Layers:** `ctxc check` of `engine/trials/game_logic` (game logic with data and world: no phys, no render), `data_demo` (data alone), `box3d` (Box3D and phys: no data, no render), `render_demo` (the renderer: no data, no phys), `view_demo` (the view: no phys), `terrain_view` and `image_diff`. These builds are the proof of PLAN's core rule; the game's own build joins every layer and can't show it. `data tests`: game_logic's `#test` fns.
- **Components declared once** (game/README.md): `component probe`: `engine/trials/component_probe` adds a throwaway component to the game with one struct and one attribute; it applies, saves, loads, dumps and migrates; control: unmarked (`component_probe_control`), the round trip fails at `report.unused == 0`. `generator refusals`: `engine/trials/data_gen_cases`, 7 bad declarations each refused with its own error; control: the good case checks clean. `tables listed once`: as many diff, apply and dump lines in the generated file as `#data::component` marks, none by hand; control: the hand-written `state.ctx` from before has 20.
- `playthrough.script`: the whole quest with real physics, the origin shift both ways, save + load midway; 7 shots in `engine/slice/out/playthrough/` (so it needs the GPU), validated.
- `props.script`: runs into the crate stack; crates topple, the bark fires.
- `saveload.script`: save in mid-air while running; while the crate stack falls; where the physics origin isn't the player's cell; standing on a crate (`Mover.ground` restored). Load; compare with the run that went on (Save and load).
- `bark_after_load.script`: saved while the stack falls, the bark fires after a load at the same tick as without it.
- `state.script` with `state_start.delta`: a playtest start state; the quest finishes in a few lines.
- `places.script`: the ore cart is solid; the mine's mouth is clear; the sentinel follows out of the corridor and into the cabin; in and out through the cabin's door; Esc leaves a dialogue and closes the inventory; Mara's small talk again and again; F9 with no save, F5/F9 mid-dialogue and mid-air; F9 shows the save's own toast until its first tick shows "Loaded."
- `feel.script`: walk and run speed, jump apex, standing on a slope, the rim, the border crossing.
- `soak.script`: five fuzz seeds × 20 000 ticks, then 60 000 ticks idle: 157 620 ticks, 44 min of game time, in about 3 s.
- `stale`: `--state tests/stale.delta` and a `load` of it, naming two entities the records don't have: both print `dropped changes of #2fff #2ffe`, the rest applies.
- `smoothness` (windowed, about 20 s): `smoothness.script` walks, turns through the mouse path, does both, and looks down from the pitch limit; each segment fails with more than 7 of its ~719 frames stepping or turning more than 15 % off its mean (Measured). `smooth_all.script` has every scenario, without limits. Its window is on top (Command line): under another window it would run at 64 Hz after 2.4 s and fail, though nothing in the game changed.
- `rendering never changes simulation`: the playthrough's final dump (7 shots drawn on the GPU) equals byte for byte the dump of the same script without its shot lines, which creates no renderer (its log must have no `view: models:` line). Control: the no-shot script with one more `step 1` gives another dump.
- `determinism`: the playthrough in a second run; final dumps byte-identical. `shot determinism`: that run's 7 shots pixel-identical with the first's, validated.
- `playthrough against goldens`: the 7 shots shrunk by 8 (1280x720 to 160x90 thumbnails, `image_diff --shrink-first 8`) against `tests/golden/playthrough/`; limits mean 2.5 a channel, 2 % of pixels over 24. A sanity net for gross failures, not equality: a black or blown-out frame, a lost sun, lost point lights, lost GI, a missing model. Measured: a good run 0; a material retune (every roughness +0.1, the wood 15 % darker) at most mean 0.92; a black frame 54 to 144. Control: the playthrough with `--debug-view direct_only` (no GI) must fail at least 5 of the 7; it fails all 7 (mean 3.29 to 15.6). What it doesn't catch is listed in run_all.sh's comment (`--shadows off` in the start shot, no direct light at the mine's mouth, `--gi off` outdoors).
- **Refreshing the goldens:** `bash engine/slice/tests/refresh_goldens.sh` after a deliberate change to what the playthrough shows (models, materials, the look, content in view, the script's shots or route). It leaves the full-size shots in `engine/slice/out/golden_refresh/`: look at them, then commit the changed PNGs with the change. Never to make a failing line pass unlooked.
- `culling is conservative`: the 7 playthrough shots and `views.script`'s (a hill from close, the mine looking out, the cabin from inside) pixel-identical with and without `--no-occlusion`, all validated. `camera cut`: views.script's first frame after a teleport across the map equals the same view a frame later (`--gi off`, the albedo view: a shot with GI settles over many frames, and the cut tests culling).
- The GLB models (view/README.md, Models): `models load` (the playthrough's `view: models:` line names N of N, at least 18, and 0 missing materials), `gallery` (`gallery.script`, validated: 0 errors and 0 warnings, every shot written to `engine/slice/out/gallery/`; the PASS line counts the view's warning lines). The playthrough's 7 shots go to `engine/slice/out/compare/step3b/`.
- `primitive fallback`: the barrel's record without its `model` (a copy of the content) draws its primitive parts: its load line one model fewer, its albedo shot more than 2 % of pixels over 24 from the model's and from a copy without the parts too (measured 8.1 % and 13.0 %); 3 runs validated, 0 warnings.
- `materials view`: render_demo's materials scene (`--view materials|mip|tree`, engine/render/README.md, Trial) and its G-buffer views into `engine/slice/out/compare/step3a/`, all validated; the tree at two times must differ (it sways); `--check-mip` (the mip view's levels against the analytic ones: mean 0.06, 99 % within a quarter level; measured mean 0.009, worst 0.09). `motion vectors`: the reproject view after a camera move against the moved camera's own picture (`image_diff --mask-magenta`): render_demo's smooth scene mean 0.2, 1 % of pixels over 8 (measured 0.04 and 0.18 %, 1.9 unmoved); the materials scene a fifth of its unmoved error (measured 2.3 against 26.0: bilinear resampling of its glyph texture).
- `fast turn in the cabin` (`cabin_turn.script`): 40 frames turning 3 degrees each, drawn with `shot_now` in the `gi` view, the last against the same pose settled (no tinted copies of the logs: friction/pipeline_gi.md 21), and render_demo's motion vectors under a 4-degree turn.
- TAA (`--aa taa`, the default; `--aa off` one hard sample a pixel; `--aa reference` the settle's frames averaged over 64 jitter phases, the supersampled picture; `--no-reactive` TAA ignores the glass's reactive mask; debug views `taa_history_weight`, `taa_disocclusion`, `jitter`; engine/render_vk/PIPELINE.md, TAA): `taa converges` (`taa_still.script`, `--gi off`: three still views against the reference, TAA well closer than none; each settled shot against its next frame), `taa edges` (`taa_pan.script`: flicker on edges under a slow pan halved), `taa ghosting` (`taa_ghost.script`: a 90-degree-a-second turn and the sentinel following out of the mine, the trail bounded), `taa motion` (`taa_motion.script`: the carried lantern and the ground while walking stay sharp, glass with the reactive mask, the first frame after a teleport; the TAA debug views validated). Shots and logs in `engine/slice/out/taa_tests/`; before/after crops in `engine/slice/out/compare/step6/`.
- `windowed playthrough`: the playthrough script in a real window (about 51 s); its final dump equals the headless one.
- `windowed frames`: play's loop, `--frames 200`. `render_demo`: headless, then windowed through minimize, restore, a burst of resizes and two fullscreen toggles (RT shadows on).
- The RT scene (render step 4, engine/render_vk/PIPELINE.md, RT scene; shots in `engine/slice/out/rt_tests/`, pairs in `engine/slice/out/compare/step4/`): `RT scene equals raster scene` (the `rt_depth_error` view on the playthrough's 7 places and render_demo's materials view with a moving sphere, validated: at least 99.9 % of compared pixels within the depth tolerance; measured 99.9996 % and more), `budgeted BLAS builds` (`--blas-budget 2048`: every shot pixel-identical to the default budget's, validated; a bench line says how many frames the queue took), `RT costs` (the bench's tlas, lighting and frame GPU ms at 1280x720 with `--shadows ray` and `off`).
- `sun shadows analytic`: render_demo's `--view shadow --debug-view sun_shadow --check-sun-shadow`: boxes whose shadows the CPU computes exactly; each pixel's class (lit, shadowed, facing away, sky) against the picture, pixels within 2 of a class boundary left out; at most 0.1 % may differ (measured 2 of 900 030). Controls: `--shadows off` (12.39 % differ) and the expected sun turned 1 degree (`--check-sun-skew 1`: 5.68 %) both fail.
- `sun shadows against goldens`: the game's `sun_shadow` view at the playthrough's 7 places against `tests/golden/sun_shadow/` (shrunk by 8; made from shots that agreed with the removed forward renderer's shadow atlas to within 0.48 % of pixels); a mask, deterministic: limits mean 1, 0.5 % of pixels over 64. Control: `--shadows off` must fail at least 6 of the 7; it fails all 7.
- Transparents and the viewmodel (render step 3c; shots in `engine/slice/out/compare/step3c/`): `transparents in render_demo` (the glass panes and the reactive, overdraw and viewmodel views, 4 runs validated; transparent meshlets drawn), `viewmodel` (`viewmodel.script`: its pixels the same in the open and pressed against the mine's and the cabin's walls; none looking down; the hidden body's shadow on the ground over 0.1 % of the view), `transparent cost` (bench).
- The atmosphere (render step 7; `engine/slice/out/compare/step7_sky/`): `atmosphere checks` (render_demo `--check-atmosphere`: transmittance against the closed form within 1 %, monotone in the zenith angle, the multiple-scattering LUT's range, zenith against horizon, the sun's red/blue at 5 against 60 degrees, no NaN or negative texel; 6 of 6), `atmosphere sky shots` (4 sun elevations, each twice pixel-identical; windowed through minimize, resizes, fullscreen), `atmosphere cost`.
- The terrain (render step 7; `engine/slice/out/compare/step7_terrain/`): `terrain content` (terrain_view's tests), `terrain seam and stairs` (`terrain.script` straight down in the albedo view: no seam at x = 0, the border's column step at most 1.25 times the median, measured 0.94 to 1.04; the pad's round edge without texel stairs; lit shots twice pixel-identical), `terrain sharp at the feet` (the mip view's level along the bottom row under 1, measured 0.3), `terrain cost` (1280x720 and 2560x1440).
- GI (render step 5; `engine/slice/out/compare/step5/`): `gi scenes` (render_demo: a sealed room in sun at most 0.1 % of the room outside, measured 0; a 0.2 m wall's shaded face within 10 % of a 2 m wall's, measured 0.4 %; colour bleed; the furnace within 10 %, measured 0.6 %, 0.9 % after 600 frames), `gi stability` (settled against 400 running frames, consecutive frames, back from a detour; a moved light within 10 % in 48 frames, 1 % in 110), `gi game` (`gi.script`: the mine dark deep in, readable with the sentinel awake or the lantern in the hand; outdoors within 15 % of `--gi off`), `gi cost at 1280x720`, `gi cost at 2560x1440`.
- `cabin interior` (`cabin_interior.script`; the cabin an Interior volume with portals at its door and windows): each view readable (mean luminance 0.008 to 0.5); in the gi view the floor by the door at least 5 times the far corner, under the window 1.5 times; with the portals closed the back wall at most 35 % of the open room's (not 0: the model's gaps no portal covers).
- `render_vk tests`: a compute pipeline on the GPU.
- Validated (`ENGINE_VALIDATE=1`, any validation error fails, the PASS line gives the counts): every line that draws, except the timings: the cost lines (`RT costs`, `transparent cost`, `atmosphere cost`, `terrain cost`, `gi cost`) and `smoothness`, which the layer's time per call would disturb.

### World tests (the living world)
- `bash engine/slice/tests/run_world.sh [TOPIC ...]`: every `tests/world/<topic>.sh` in name order (or only the topics named), honouring `SLICE_EXE` and `SLICE_LOGS`; `FAIL world topic NAME` for a file that exited non-zero; `world: N topics run`. Why one file per topic: parallel agents each own a file (WORLD_STATUS.md, Decisions).
- Each file prints `PASS name (numbers)` or `FAIL name (log)` per line and exits non-zero when a line failed; every check runs its known-bad control every run; every run that draws is validated (0 errors, 0 warnings). Each file's head comment says how to run it alone and where its exe, logs and shots go (`engine/slice/out/<topic>/`).
- **State at the end of the build** (WORLD_STATUS.md): every file passes every line but one: `polish.sh`'s windowed tour has two frames of 23 ms in 48 071, after ticks that plan four residents' paths at once (WORLD_STATUS.md, Open). Settled game shots are held to a measured bound, not pixel identity (`run_all.sh`, `settled_lim`; `gi_det.sh` prints the residual: at most 19 levels on 0.27 % of pixels). `view2.sh` (not listed above when this section was written): models at a detail level through the view's second GPU residency manager: LOD0 to LOD3 from `engine/trials/lod_tool`, far things resident at low detail only, loads and evictions inside the budget, no frame with a wanted model missing, a shot the same after walking or teleporting; texture mips and far forests are excluded (WORLD_STATUS.md, Exclusions).
- Durations per file are not recorded.
- `terrain.sh` (headless, no game): builds or refreshes the derived world; the tool's unit tests; the world's checks (the tool's `--check`: at least 9 PASS lines), each with a known-bad input; a second run is up to date; changed road records rebuild (the cache's control); two builds identical; every KTX2 validates (control: a file cut short).
- `stream.sh` (no game): engine/stream's unit tests, then `stream_demo` on a synthetic 16×16-cell world: the derived cache (a stale stamp rewrites it), the budget walking and at 25 m/s (resident peak 47 of 48 MiB), bounded hand-overs (at most 6.25 MB an update), refcounts, async reads equal sync, determinism, the numbers (the worker's submit in microseconds; control: IoRing's buffered submit, measured the same way, fails it).
- `streaming.sh` (headless, no GPU): the game on the streamed world: manifests (controls: a missing tile, a placement without its model), a 15 473-tick walk (outpost, Redbrook, the corners, back; the quest completes after), memory under the 24 MiB budget (control: 8 MiB, below the held ring), tick spikes (limit 8 ms of a tick's own work), determinism under sync, async and 3 scrambled read orders (control: `--stream-nowait`), scatter independent of cell order (control: the chained loader), save and load far from the valley.
- `render_stream.sh` (render_demo and the game, validated): budgeted uploads (at most 2 MiB a frame), churn (cells in and out: the final picture against the same cells loaded at once, memory back to the baseline; controls: a mesh never freed, a group never removed, a freed mesh drawn), the RT scene follows (control: `--fault stale_tlas`), far terrain (0 cracks; control: no skirts), far pops in a flight (control: meshes coarser than their errors say), render_demo unchanged, the game's shots independent of what was drawn before them.
- `view_stream.sh [--quick]` (the game, validated; `--quick` skips the windowed runs): the world drawn to the horizon from streamed render data inside the view's GPU budget: near and far terrain agree in colour (control: one place's near ground against another's far), the road run and the fast traversal windowed (frame times, ticks never blocked on the builder thread; controls: the jobs on the frame thread, eviction off, the same road headless), in motion, settled after a teleport (control: the frame one tick after), tombstoned statics stay gone after a load (control: the house seen before the load), determinism, shots.
- `nav.sh` (no game): the nav tool builds; unit tests; the derived terrain it reads; a full build of 256 tiles; the cache (control: the campfire's collision box changed rebuilds only its tiles); refresh; two builds identical; the proofs (snapped points on walkable ground with clearance, routes, scenario points on the navmesh); a picture.
- `levels.sh` (headless but the frames line, windowed, and the shots line, validated): an NPC through every level and back at its margins (control: margin 0 flip-flops), pins (control: unpinned), bodies follow levels, the ring rule (control: rule off fails the sync), rate independence (control: the Data-low run one tick longer, 2.3 cm off), visible means hittable (control: proxies off), promotion snapped to the ground (control: snap off), the 7 wake kinds (control: a stage that never comes), dormant actors at scale (control: the same 500 awake), relevance at scale, tick cost, save and load (control: compared 30 ticks late), determinism (control: `--stream-nowait` under slow scrambled reads), a Data-high mover drawn windowed (control: `levels smooth off`), shots, the old game unchanged, a bench.
- `living.sh` (headless but the shots line): the clock (control: 06:11 expected at 06:10), the caravan on time over two game days (control: a road with `pace 2`), the player intercepts it on the road (it arrives on the undisturbed tick), residents at their places at three hours, Full equals Data low (Redbrook's arrivals identical), planned paths walkable (control: `levels straight on` crosses the stall), the quest from 06:00 and 20:00, save and load, determinism (control: one tick off), the numbers, shots.
- `anim.sh` (no game): engine/gltf's and engine/anim's unit tests; every content model loads identically through the new loader (control: the rig files, which the old one refused, differ); anim_demo's checks (skeleton, clips, skinning, inertialization, foot IK, slide, cost, memory, the picture), each with its control; the gameplay pose deterministic whatever the visual pose does (control: feeding it the visual pose's time).
- `skin.sh` (render_demo, validated): skinning against a CPU-skinned copy (control: the palette shifted one joint), the RT scene follows the skin (control: no refits), skinned motion vectors and TAA's trail (control: last frame's skinned vertices not kept), skinned culling conservative (control: the rest pose's meshlet bounds), skinned churn, the budget table, and the playthrough's shots independent of the BLAS budget.
- `anim_game.sh` (headless but the shots line): rig data loaded, poses stepped by level, promotion at the phase of data (control: `anim promote zero`), in step with the ground (control: `anim match off` drifts past 2 %), determinism and saves (control: compared one tick late), footsteps at the stride's rate within 20 m only (control: Mara, idle at Full beside the player, logs none), bone capsules, the cost, the old game unchanged, shots.
- `anim_view.sh` (the game, validated): people walk visibly, feet on the ground (control: no IK), no slide (control: rate matching off), look-at (control: the same pose without it), far walkers move (control: idle Data-level people), rendering never changes simulation (control: one tick more), RT and motion (RT depth with the trader mid-stride, its control skin.sh's; TAA's trail behind a walker, control: a lagging frame), the numbers.
- `gi_det.sh` (headless, validated): the playthrough's 7 shots on three runs at `--blas-budget 2048` and `--stream-io sync`, two world shots (Redbrook's square, the Crossroads) on three runs, all pixel-identical; control: without the settle (`--gi-settle 0`) a sync and an async run differ.
- `art.sh`: every approved model passes `asset_check` (control: a 10x size record fails `scale`); the skinned NPCs' rigs pass the rig check; a validated in-game shot of each asset in which it is visible (control: a pair that shows no asset fails the measure). `ART_NO_GAME=1` skips the shots.
- `assets.sh` (no game, no Blender): `asset_check` over the content (19 models, 3 rig files: 0 errors, 9 known defects listed, 4 named exceptions), then over 19 known-bad assets in `assets_bad/`, each of which must fail with its own rule and no other.

## Fuzz (app/fuzz.ctx)
- Input: keys held 10–90 ticks (forward 75 %, back 8 %, strafe 15 % each, run 40 %, jump 8 %), turning toward a wandering goal (the outpost, Mara, the cabin, the crate stack, the border, the mine's mouth and chamber, the rim, anywhere in the valley; or far: the pass, the road's landmarks, Redbrook, anywhere in the world 2 cells in from its edge, mostly reached by a teleport, so the fuzz streams the world) with noise; looking at anything usable within 2.5 m and pressing E; dialogue choices, Esc, Tab; a teleport to some goals; a drop from up to 15 m onto a random place; a save, then a load 20–140 ticks later, every 25–50 s.
- Invariants after every tick: the player's position finite, inside the world's cells, at most 0.5 m below the terrain at the finest detail resident and at most 8 m above the world's highest summit; every Transform finite and above z = −50. A breach fails the script naming seed, step, tick, entity and place.
- Found (before the living world, on the four-cell valley): no crash, panic, fall through the world or stuck state in 40 seeds × 30 000 ticks and 3 × 300 000 (4 h of game time, 400 save/load cycles). Every quest stage was reached by fuzz alone. The lowest feet were 0.34 m under the bilinear surface, in the air: the capsule floats 0.35 m above the feet and lands on a slope off-centre before the ground probe snaps the feet up.

## Measured
- feel.script: walk 4.500 m/s, run 7.500 m/s on the pad, steady to 0.0001 m/s a tick. Jump apex 1.062 m (1.1 m less the tick's discretisation). Standing on a 34° slope for 120 ticks: drift 0.0000 m. Running and jumping at the rim for 15 s gains at most 10 m (the foot of its 60° band; the crest is 20 m higher). Crossing x = 0 at a run, and the origin shift 16 m on: 7.500 m/s every tick, feet within 3.5 mm of the terrain.
- The windowed numbers below (frame times, smoothness) were measured while the forward renderer, since removed, drew the window; on the one renderer the `smoothness` line passes with the same limits.
- Windowed, 1280x720, RTX 4090 at 144 Hz, 600 frames after 30 warm-up frames: average 6.94 ms, max 8.5–8.7 ms (1.25× the average), no frame over 1.5×; the same after the smoothness fixes (three runs: average 6.94 ms, max 8.55–8.66 ms, none over 1.5×). The game advances by `render::pace_delta` (6.81–7.09 ms a frame). CPU per frame: ticks < 0.1 ms, building the frame < 0.06 ms.
- Smoothness, windowed, 1280x720 at 143.9 Hz (`smooth_all.script`, `frames` segments of 720 frames, 5 s each; per-frame camera step and view turn; "off" = frames more than 15 % from the segment's mean). Before the fixes / after:

  | Scenario | Step (mm): mean, sd, min–max, off | Turn (deg): mean, sd, min–max, off |
  |---|---|---|
  | a. walk 4.5 m/s on the pad | 31.25, 0.27, 30.66–31.86, 0 / 31.25, 0.27, 30.70–31.81, 0 | — |
  | b. run 7.5 m/s over x = 0 and the origin shift | 52.18, 0.52, 51.19–54.39, 0 / 52.18, 0.52, 51.11–54.48, 0 (the spread is the slope; the shift's frame 52.8) | — |
  | c. turn 90°/s, mouse path, counts over wall time | — | 0.625, 0.087, 0.477–0.772, **223** / 0.625, 0.0054, 0.614–0.639, 0 |
  | c2. the same, counts over game time (reference) | — | 0.625, 0.0055, 0.613–0.639, 0 / unchanged |
  | d. walk + turn 30°/s | 31.25, 0.27, 0 / 31.25, 0.28, 0 | 0.208, 0.029, 0.149–0.272, **210** / 0.208, 0.0018, 0.205–0.213, 0 |
  | e. stand by the campfire | 0 / 0 | 0 / 0 |
  | f. walk out of the mine, sentinel following | 31.26, 0.28, 0; sentinel 31.29, 0.31, 30.15–32.03, 0 / the same | — |
  | h. look down at 60°/s from the pitch limit | — | 0.417, 0.004, 0.410–0.448, 0 / 0.417, 0.004, 0.410–0.437, 0 (a script's reversal falls on a tick, which consumes the pending pitch: the clamp is for a mouse reversing between ticks) |
  | g. F5, then F9 walking | F9's frame 36 ms, then a **157 mm** step (2 ticks caught up), then a 1.5 mm one / 36 ms, then 30.3–31.6 mm | — |
- What remains is the game clock's own spread: `pace_delta` passes a tenth of each wall delta's wander (the loop wakes ±1 ms around the vblank), so paced frames are 6.81–7.10 ms against a 6.944 ms display and steps vary ±2 %. For the camera's position, interpolation was already right: alpha from the leftover, the right pair of states, no 0- or 2-tick unevenness, no glitch at the origin shift or after a teleport. The judder was the look: counts sampled at the pump, over a wall delta that wanders though frames are shown evenly (Decisions). Flicker, the toast's fade and the carried light's sway use `tick + alpha`; the sway's size follows `Mover.velocity`, which steps per tick only while speeding up (about 5 ticks). A script's `look`/`turn`/`face` change the yaw per tick, so they show at 60 Hz: a test driver's; play's looking goes through `Look`.
- Idle (soak): a tick with everything asleep takes 0.004 ms; heap and Box3D bytes flat over 60 000 ticks; 100 loads leave Box3D's bytes flat.

### The living world (WORLD_STATUS.md, Metrics; this machine, RTX 4090)
- **The world:** 256 cells, 341 quadtree node tiles, 1279 KTX2 files, 191.8 MB derived; heights 12.6 to 332.4 m; roads 1504 m, steepest 11.5 degrees; 16 144 scatter instances.
- **Streamed, headless (`streaming.sh`):** start-up 135 ms (records 32, terrain store 19, physics ring 83); per cell 198 KB of tiles and a 337 KB Box3D field; resident peak 24.6 MB under a 24 MiB budget over a 15 473-tick walk; a tick's own work at most 0.37 ms walking, 0.76 ms running, 0.68 ms at 30 m/s; stream waits 0 at every speed (4 for teleports to the corners); dumps identical under sync, async and 3 scrambled read orders; heap after a load at the same place +1.1 %.
- **Navigation (`nav.sh`):** 223 ms a tile, 11.5 s for 256 tiles on 8 workers, 0.85 s up to date; 94 KB a tile, 24 MB in all; the outpost to Redbrook 1063 m, coarse route 243 us; a path across the world in one A* 4 ms.
- **Simulation levels (`levels.sh`):** thresholds up at 200, 80, 30 m and down at 40, 100, 240 m, changes within 0.23 m of them; relevance over 5 041 actors 104 us a tick; 200 walkers a tick: full 0.215 ms, coarse 0.161, data_high 0.089, data_low 0.083; Data high and low 0.36 mm from Full after a minute; a Data-high actor's proxy hit at 139 m; 500 dormant actors 9 us a tick.
- **The living world (`living.sh`):** caravan arrivals 0.2 to 0.5 game minutes off the timetable; Data low for 86 % of the way; at the interception 0.000 m off its route, hit by the sight ray at 154 m before it has a body, arriving on the same tick as undisturbed; 22 arrivals a day identical at Full and Data low; a tick with the whole population at Data low 0.023 ms.
- **Animation:** gameplay pose (18 bones) 0.93 us an actor a tick, visual pose (27 bones, foot IK, look-at) 3.05 us a frame; 20 skinned people at Redbrook: the view's animation work 130 us a frame, skin 0.018 to 0.034 ms and skin_blas 0.15 to 0.25 ms of GPU; ankles 0.0000 m off the sloped road, the planted foot slides 0.035 m/s; the gameplay pose of 200 walkers 124 us a tick at Full, 38 at Coarse, 10 at Data low.
- **The view, windowed (`view_stream.sh`):** 1280x720 over 26 500 frames on the road run and the fast traversal: median frame 6.99 ms; worst frames 15 to 22 ms, one of 28 ms and one of 53 ms (Tests, World tests: open); simulation ticks blocked on the builder thread: 0 of 11 047; terrain GPU residency peak 268 434 979 of 268 435 456 bytes; 0 holes after start-up.

## Architecture
```
main.ctx        capabilities, arenas, the heap; app::run_game
app/run.ctx     load; the headless loop; the windowed loop (pace_delta accumulator, input, F5/F9/F11/F12, render)
app/trace.ctx   run_tick (below) and the event log
app/frames.ctx  --frame-trace and a script's `frames` segments: what each presented frame shows
app/sync.ctx    the physics sync: the only code that writes both phys and game tables
app/script.ctx  the script runner (next_action: one tick at a time); steer.ctx goto; check.ctx expect; fuzz.ctx fuzz, idle
app/input.ctx   keys -> game::Input; app/options.ctx the command line
app/stream.ctx  the collision ring: tiles held, cells prepared on the builder thread, the wait rule; `stream`, stream expects
app/navigation.ctx  navigation's data for the game: the graphs and plan tiles at start, the ring's navmesh tiles
app/living.ctx  the living world's log (schedule events, travellers passing sites) and script lines (time, wait, schedule, path)
terrain/store.ctx   the terrain store: the derived world's cells through engine/stream; ground at the best resident detail
view/stream.ctx, stream_update.ctx  the view's streaming: near cells, far node tiles, scatter, its GPU budget, the builder thread
view/skin.ctx   skinned people: each rig's mesh loaded once; per frame the visual pose, foot IK, look-at, the palettes
game/time.ctx   game time from the Clock and the session's start; the HUD's clock
game/levels.ctx simulation levels: relevance, margins, pins, the ring rule
game/actors.ctx actors on the move at every level: routes, escorts, Data-level Transforms, promotion
game/sight.ctx  visible means hittable: Data-level actors' hit proxies
game/paths.ctx  planned paths (nav::find_route over the graphs and plan tiles), snapping on promotion
game/schedules.ctx  schedules: the entry in force, routes planned to its place, arrivals
game/anim.ctx   rigs, the gameplay pose as the Anim row stepped by level, footsteps, bone capsules
```
- **Tick order** (app/trace.ctx `run_tick`; game/README.md, Tick order): `game::step_logic` (input, look, dialogue, wishes) → the shell: Teleport rows, the origin shift, the collision ring and its navmesh tiles → `game::pick_levels` (relevance, pins; promotions snapped) → `game::step_actors` (schedules every tick, then routes and escorts at each level's rate, Data-level Transforms, the gameplay poses by level, footsteps) → the shell: bodies follow levels, requests, `phys::step`, write-back, contacts → `game::react_to_physics` (volumes, wakes, barks, quest rules, discovered locations) → the trace. The levels' parts are timed (`levels`).
- Data and logic: [game/README.md](game/README.md) (`game::World`, tick order, components, saves). Generic tables and records: [../data/README.md](../data/README.md).
- Physics: [../phys/README.md](../phys/README.md). Terrain and scatter: [terrain/README.md](terrain/README.md).
- Render prep: [view/README.md](view/README.md) (`view::build_frame`; GLB models and material records: Models, Materials). The render seam, pacing, input, the device: [../render/README.md](../render/README.md). The renderer's pipeline: [../render_vk/PIPELINE.md](../render_vk/PIPELINE.md); its steps and measurements: [RENDER_STATUS.md](RENDER_STATUS.md). Models: [../gltf/README.md](../gltf/README.md), [assets_src/README.md](assets_src/README.md); textures: [../trials/texture_tool/README.md](../trials/texture_tool/README.md).
- The script runner and the trace also read physics (rays for `goto`, the origin, awake bodies): reads only.

## The sync (app/sync.ctx)
- Per tick: reconcile bodies (Body rows gone lose their body, new ones gain one); Teleport rows; origin shift; `Mover` → `phys::move_character`; `Kinematic.target` → `set_kinematic_target`; `phys::step`; `read_moved` → Transform + Motion; the character → Transform (feet), `Mover.velocity`, `Mover.grounded`, `Mover.ground`; contact begins → `World.contacts`.
- **Body pose:** a body sits at its collision shape's centre (phys shapes are centred); Transform is the entity's base. A dynamic or kinematic collision record with more than one shape is a load error (`app::compound_body`, naming the entity and the record). Why: phys has no offset shapes or compounds; one shape, converted in one place, and no shape silently dropped.
- **Statics:** fixed entities' shapes and scatter (yawed, scaled) are built once per physics world: boxes as `add_static_box`, capsules and spheres as fixed bodies with IDs from `0x4000_0000_0000_0000` (physics-only; never written to data). Why: phys has no anonymous round statics, only `add_static_box`. These IDs are a third range inside the authored space (top bit 0, far above any record: CONFORMANCE.md hole 9); the real fix is a `phys::add_static_shape` for any shape (friction/shell.md 2), outside the slice's directories.
- **Character:** capsule and speeds from `def_player`; step height 0.35 m, slope limit 50°, jump speed √(2 g × 1.1 m) = 4.65 m/s, ground acceleration 60 m/s², in the air × `air_control` (18 m/s²). In the air a surface too steep to stand on is a wall for the velocity, and clipping never adds upward speed (phys/character.ctx).
- **Contacts:** begins of 1 N s or more; the begins of the first step after a build are dropped. Why: that step begins every pair already touching anew, with a stack's weight as impulse (6.5 N s under two crates, above the bark's 4); later begins are the same as without the build, so a load changes nothing the game reacts to.
- **Origin shift:** when the player is 16 m past the origin cell's border, between steps, to the player's cell; logged, counted and written to the session's `Origin` row. Why: hysteresis, so walking along a border never shifts back and forth; the row lets a load build physics where the uninterrupted run had it.
- **Load:** the physics world anew from the data (positions, rotations, velocities, the origin), the character from Transform and Mover (ground entity included).
- **Determinism:** 1 Box3D worker; bodies built in ascending ID order; no wall clock in a tick. Same machine, same inputs: the same dump, headless or windowed.

## Save and load
- Save = `game::save_state` (the delta). Load rebuilds physics from the data.
- What a load can't restore: Box3D's contact cache (warm starting), sleep state and timers. Bodies come back awake and re-settle.
- Measured (`saveload.script`): mid-air save, 90 ticks on: the player identical (0.000000 m); resting props within 0.17 mm. Saved while the crate stack falls, 120 ticks on: the player identical, the worst crate 7.4 mm apart. Saved where the origin is the neighbour cell: the shift happens at the same tick; props within 0.08 mm. `bark_after_load.script`: the bark at the same tick, crates within 3.7 cm after 80 ticks of tumbling. Saved standing on a crate (part 4): the load stands on it again (`expect on`), the player within 0.001 mm 60 ticks on. Every other table equal in each.
- Hitch, windowed (`smooth_all.script` g): F5 takes 1.8 ms (`save_state`); F9 36 ms, of which the physics rebuild is 35.6 ms (Box3D's four 257² height fields, about 9 ms each: ../phys/BOX3D_TRIAL.md) and reading and applying the delta 0.26 ms. That frame is shown late (one stall of 36 ms); the frames after it step evenly (Decisions, three frames). Not reduced: under 50 ms, and the cheap way, keeping the static world (terrain, statics) across a load, gives up "the physics world anew from the data" that the load's comparisons rest on.

## Decisions
- **Headless `--frames N` runs N ticks; windowed it is N frames.** Why: headless has no frames unless a shot is asked for.
- **`teleport` and `press` run one tick.** Why: the request is the sync's; the next lines see the player there.
- **`goto` steers with physics rays** (knee height centre and shoulders, chest height; 1.6 m ahead) and strafes out after 75 ticks without progress. Why: real collisions, and trees and corners don't end a run.
- **A key pressed between two windowed ticks acts once on the next** (E, Tab, Esc, 1–4, Space). Why: at 144 Hz most frames run no tick; a press must not be lost.
- **Mouse motion not yet ticked is the view's `Look`.** Why: looking is smooth at the frame rate while the yaw in data moves per tick.
- **The look a frame shows is on the game clock** (run.ctx, `behind`). A frame's mouse motion covers the wall time since the last pump, which wanders about 1 ms around the display's interval (render/README.md, Pacing); positions move by the game clock, `pace_delta`'s `carry` behind the wall clock. The frame shows the pending look less this frame's motion × carry / its wall delta (at most the frame's motion); the next tick still gets every count, so nothing drifts and the data is as before. Why: turning at 90°/s through the mouse path, per-frame turns were 0.48–0.77° (sd 14 %, 223 of 719 frames more than 15 % off) while frames were shown 6.94 ms apart; on the game clock 0.614–0.636° (sd 0.9 %, none). At the pitch limit only the motion the clamp kept counts, so pushing into the limit doesn't jitter.
- **The wall delta runs from pump to pump.** Why: that is the span a mouse's counts cover; F9, F12 and the like, between the pump and the ticks, count in the next frame's.
- **The pending pitch is kept where the next tick's clamp puts it** (input.ctx, `clamp_look_pitch`). Why: motion past the limit held between ticks would have to be undone before a turn back shows.
- **After a load or a screenshot, three frames advance one display interval each** (`RESYNC_FRAMES`, `Sync.builds`). Why: the stop's wall time (a load is 36 ms) was caught up as one 157 mm step, and the frames right after it start at once (the present queue is empty: wall deltas 36, 2.6, 2.0, then 8 ms), which `pace_delta` turned into a 0.3 ms frame, a visible freeze. FIFO shows every presented frame for at least one vblank, so one interval a frame is right.
- **The game clock advances by `render::pace_delta`,** at most 0.25 s a frame and 5 ticks; a longer stall (minimized, a debugger) drops the time. Why: shown frames are whole vblanks apart while the loop wakes ±1 ms around them; a stall must not fast-forward.
- **Esc closes what is open before it quits.** Why: game logic has `Input.back` (leave the dialogue, close the inventory); quitting from a dialogue by reflex would lose the game.
- **F5/F9 notices are message records the session names** (`saved`, `loaded`, `no_save`, `load_failed` in content/world.rec), and reach the World as the next tick's `Input.notice`, which game logic shows as a toast (game/README.md, Decisions: "Loaded." replaces a toast the save held, on that tick). Why: text is content, and the shell writes no data between ticks. Scripts' `save`/`load` show none, so their comparisons stay clean; `quick_save`/`quick_load` test the keys' path.
- **"Click to play" while the window has the focus but not the mouse** (`view::add_center_line`, the session's `click_to_play` message, content/world.rec). Why: the first click only captures the mouse, and gameplay input counts only while it is captured; the view draws a record's text over the frame on a flag the shell has (focus events, capture), and `build_frame` keeps its signature.
- **The window title is code** (`app::TITLE`). Why: SDL takes a C string at window creation, before the records are read.

## Out of scope
Each named with its reason (PLAN.md, Doc style). "Time" means: the slice proves the layers join; this feature adds no proof of that.
- Audio: time; no sound assets, DESIGN.md names none.
- Binary saves: time; text deltas serve saves, test states and dumps alike (PLAN.md's second encoding).
- PLAN's render pipeline is in, as the only renderer (engine/render_vk/PIPELINE.md): meshlets, GPU occlusion culling, bindless tables, the material library, deferred lighting, a clustered light grid, motion vectors, RT shadows, GI, the Hillaire sky, forward+ glass, the viewmodel rule. The forward renderer the slice started with is removed: it was a reference for the pipeline's first steps, and the suite's references are now its own (Tests).
- TAA is in (engine/render_vk/PIPELINE.md, TAA). The upscaler (FSR through its C API, or our own temporal upscaling: `--upscale`, `--render-scale`) is not built: the user stopped the slice at this point (PIPELINE.md, TAA, Excluded; what was learned about FSR's C API: friction/pipeline_taa.md 8).
- Metal backend: time (DESIGN.md, Render seam).
- CDLOD morphing on a GPU quadtree: far terrain is node tiles with skirts, selected on the CPU (render_vk/PIPELINE.md, Far terrain). Why: plain geometry is replayable by the resolve, motion vectors and BLAS builds; selection costs 3 us. GPU grass, clouds, froxel fog, weather: not in the slice's render steps (engine/render_vk/PIPELINE.md, Terrain and Sky, Excluded).
- Far normal maps, impostor cards for far forests, holes in node tiles: render_vk/PIPELINE.md, Far terrain, Excluded.
- Hot reload, play-from-here, a live link (PLAN.md, Playtesting): time; records load once at start.
- IoRing, io_uring, dispatch_io as read backends: a worker thread behind the same seam serves every platform. Reason: measured, IoRing's submit blocks 9 to 11 ms on files in the Windows cache, like a synchronous read; the worker's costs 4 to 8 us (engine/stream/README.md). Linux and macOS backends: this build runs on Windows only.
- Nav tiles through the stream manager: a cell's tiles are read whole when it enters the ring. Reason: the stream reader keeps files open, which blocked the nav tool's rebuilds while a game ran.
- Entities are never streamed: every record loads at start. Why: Data-level simulation needs every actor's row everywhere (WORLD_STATUS.md, Decisions).
- The leak check (PLAN.md, Volumes: derived data finding openings in an Interior with no portal): the render slice stopped before it. A test closes the cabin's portals instead and shows the light its model's gaps let in (tests/run_all.sh, "cabin interior"; friction/pipeline_interiors.md). Portals are in as records on the volumes (content/volumes/valley.rec): they drive GI's hand-over between an Interior's probes and the outdoor ones, and a closed portal blocks GI's rays; culling, sound and AI perception through portals are out: nothing in the slice culls by interior, plays sound or perceives.
- Four shadow cascades, cached far cascades, terrain heightfield shadows and a local-light shadow atlas (PLAN.md, Lighting): the RT scene holds the whole 256 m world, so one ray per pixel toward the sun replaces the cascades, and the 4 most important point lights per pixel trace a shadow ray in place of the atlas (engine/render_vk/PIPELINE.md, RT scene).
- The terrain edit layer: roads, settlements and landmarks (with their pads) are text records (content/world/roads.rec) the terrain tool applies as derived data; the rest of the world (the country, the mountain ring, the peak, passes, paint) is a list of calls in `trials/terrain_tool`. Erosion and rivers: the world has neither (trials/terrain_tool/README.md).
- Terrain brushes and the terrain edit layer at run time: the valley is generated by `trials/terrain_tool`; no tool edits it while the game runs.
- Walkers avoiding dynamic props: the navmesh doesn't carve them; Redbrook's sacks and crates stand off the people's ways. Off-mesh links, several agent sizes, a vehicles' lane graph: the slice has no jumps, one walker size, no vehicles (engine/nav/README.md, Excluded). `goto` stays a test driver steering by physics rays.
- Vertex animation and impostors for distant actors: far actors are skinned like near ones up to a cap of 64. Reason: measured, the visual pose costs 3 to 8 us an actor and skinning 100 figures 0.056 ms of GPU; the slice has 20 people (view/README.md, Skinned people).
- Ragdolls, root motion, motion matching: GAME.md has no deaths, no authored actions and no animated player. Kinematic bodies per bone: nothing collides with limbs; sight rays use bone capsules (game/README.md, Animation). Clip compression: the slice's two clips are 99 KB (engine/anim/README.md, Clips).
- Pins reaching past the physics ring: a pinned actor outside the ring clips to Data high (the ring rule). Terrain beyond the ring doesn't block the sight ray: only the ring's height fields are in physics (game/README.md, Out of scope).
- The sky following the game clock: the sun stays the fixed afternoon one at every hour. Reason: every render test's reference assumes it; a day and night look needs its own look-dev and tests.
- Sleeping or waiting in the game: no bed or wait key; a script's `wait HH:MM` runs the real ticks.
- Tools (map editor, physics, dialogue editors): the slice's tools are its script commands and `trials/terrain_tool`.
- Terrain holes: the mine is a kit in a cutting (terrain/README.md).
- Joints and vehicles in the game: GAME.md has none; phys/README.md records the trial.
- Rebinding keys and mouse sensitivity in a settings file: GAME.md's controls are fixed for the slice.
- Cross-platform determinism: checked on one machine only (the living world's tests included). The tick calls libm's `sinf`, `cosf`, `acosf`, `atan2f`, `fmodf` (game/logic.ctx, phys/character.ctx), whose last bits may differ between C libraries, and PLAN lists compiler-guaranteed determinism (no FMA contraction, fixed operation order) as open language work. Same machine, same inputs give the same dump.
- Box3D workers > 1: not checked for identical dumps; the sync uses 1.
