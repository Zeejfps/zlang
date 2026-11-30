# engine/slice/game

The game's logic at data level: components and codecs, world loading, the tick's systems, the HUD model, save/load/dump, and read-only queries for render prep and the physics sync. Namespace `game`. Never touches physics or rendering: builds and tests with no window, GPU or physics library. Volumes are in `engine/world/volume.ctx` (namespace `world`).

Proof:
- `kotor/tools/ctxc test engine/trials/game_logic`: the tests here (`*_test.ctx`), engine/world's and engine/data's.
- `kotor/tools/ctxc run engine/trials/game_logic`: both quest routes played through `game::Input` and a stand-in sync, with a save and reload midway; writes `out/playthrough.delta` and `out/dump.txt`.
- `bash engine/slice/tests/world/levels.sh` (levels, activation) and `living.sh` (game time, navigation in the game, schedules, the caravan).

## Tick order
```
game::step_logic{ &w, input }      clear contacts; PrevTransform = Transform; clock + 1; expire toast;
                                   look; inventory toggle; dialogue choice (talking) or movement wish
                                   + interaction (not talking); followers' Kinematic targets
shell: apply Teleport rows, the origin shift, the collision ring, the ring's navmesh tiles (app/sync.ctx,
       prepare_physics; app/navigation.ctx)
game::pick_levels{ &w, ground }    every actor's level by relevance and pins (levels.ctx); promotions snapped
game::step_actors{ &w, ground }    the schedules (every tick: entries, arrivals; schedules.ctx), then routes
                                   and escorts placed at each level's rate; Data-level Transforms (actors.ctx);
                                   then the gameplay poses by level, footsteps (anim.ctx, step_anims)
shell: bodies follow levels; Mover wish/jump, Kinematic targets -> physics step
shell: write back Transform, Motion, Mover.velocity/grounded/ground, the session's Origin; push contacts to w.contacts
game::react_to_physics{ &w }       volumes at the player (Occupant), Trigger-entry wakes, barks, quest
                                   rules, discovered locations, the other wakes
render prep: describe_hud, collect_drawables, collect_lights, find_interior, describe_eye (read only)
```
- Fixed tick 1/60 s (`game::TICK`). Every fn is a plain function of the World, the Input and `ground`: no wall clock, no hash-order iteration.
- `ground: &fn{ pos } -> world::GroundSample` answers from memory: the shell passes the held fields' collision surface, else the store's best detail (app/sync.ctx, sample_collision_ground). The set of held fields depends on the Origin row alone, so the answers are deterministic.

## Shell-facing functions
```
fn load_world { mut fs: Fs, heap: *mut heap::Heap, recs: *mut arena::Arena, content_dir: []u8,
                ground: &fn{ pos: world::Pos } -> f32 } -> !World
fn free_world { mut world: World }
fn step_logic { mut world: World, input: Input } -> !
fn react_to_physics { mut world: World } -> !
fn save_state { world: World, mut fs: Fs, path: []u8, scratch: *mut arena::Arena } -> !usize   // line count
fn load_state { mut world: World, mut fs: Fs, path: []u8, scratch: *mut arena::Arena } -> !LoadReport
fn dump_world { world: World, mut fs: Fs, path: []u8, scratch: *mut arena::Arena } -> !usize   // line count
fn describe_hud { world: World, heap: *mut arena::Arena } -> !Hud
fn describe_eye { world: World } -> ?Eye
fn collect_drawables { world: World, heap: *mut arena::Arena } -> ![]Drawable
fn collect_lights { world: World, heap: *mut arena::Arena } -> ![]Light
fn find_interior { world: World, pos: world::Pos } -> ?Interior
fn find_target { world: World } -> ?data::Id                       // what the crosshair is on
fn find_tick { world: World } -> u64
fn pick_levels { mut world: World, ground } -> !                   // levels.ctx
fn step_actors { mut world: World, ground } -> !                   // actors.ctx
fn start_animation { mut fs: Fs, mut w: World, content_dir, recs } -> !   // anim.ctx: rigs, Anim rows (after build_world)
fn find_bone_capsules { world: World, id: data::Id } -> ?BoneCapsules    // anim.ctx: hit capsules by level
fn find_anim_rig { world: World, rig: data::Id } -> ?anim::Rig          // anim.ctx: what the view poses
fn find_drawn_pose { world: World, id: data::Id, ground } -> ?DrawnPose   // what render prep draws
fn cast_proxies { world: World, from: world::Pos, dir: math::Vec3, max: f32 } -> ?ProxyHit   // sight.ctx
fn find_actor_facing { world: World, id: data::Id } -> ?math::Quat // a route walker's heading (the sync turns its body)
fn is_due { id: data::Id, tick: u64, period: u64 } -> bool         // a level's update tick, staggered by ID
fn find_entity_def / find_mesh_def / find_collision_def { defs: Defs, id: data::Id } -> ?EntityDef / ?MeshDef / ?CollisionDef
fn find_material { defs: Defs, name: []u8 } -> ?MaterialDef        // by GLB material name
fn find_material_def { defs: Defs, id: data::Id } -> ?MaterialDef
fn find_terrain_layer { defs: Defs, material: u8 } -> ?TerrainLayerDef   // by terrain material ID
fn make_model_path { content_dir: []u8, model: []u8, heap: *mut arena::Arena } -> ![]u8   // content_dir/models/model
fn check_models { mut fs: Fs, defs: Defs, content_dir: []u8, heap: *mut arena::Arena } -> !
fn write_mesh_def { def: MeshDef, heap } / write_material_def / write_terrain_layer_def { def, name, heap } -> !data::Record
fn write_delta_text / write_dump_text { world: World, heap: *mut arena::Arena } -> ![]u8
fn apply_delta_text { mut world: World, file: []u8, text: []u8, heap: *mut arena::Arena } -> !LoadReport
```
- `load_world` fails with `missing_model{ id, name, model, path }` when a mesh record's model file isn't there (`check_models`).
- `load_world`: `heap` holds the tables (keep it in `main`, never moved); `recs` holds records and typed definitions for the World's life. `ground` gives the terrain height: `on_ground = true` placements and volumes get z = ground + their z. The trial passes flat 12 m.
- `save_state`, `dump_world`, `load_state` use `scratch` and give it back on success. On an error the payload may point into `scratch` or `recs`: report it before resetting them.
- `load_state`: parses the delta, copies the baseline, applies, and only then replaces `world.now`; on an error the world is as it was. `LoadReport { dropped, dropped_ids: [8]data::Id, unused }`: stale changes (authored entities gone) and changes of kinds this game lacks. Not fatal. Resets `prev` to the loaded transforms and clears contacts.
- `Input { move_forward, move_right: f32 (-1..1), yaw_delta, pitch_delta: f32 (radians), jump, run, interact: bool, choice: i32 (0 none, 1..4), toggle_inventory, back: bool, notice: data::Id }`, all fields defaulted: `game::Input{ interact = true, .. }`. `interact`, `toggle_inventory` and `back` are presses this tick; `notice` a message record to toast this tick (the shell's F5/F9 notices, Decisions). `back` (Esc) leaves a dialogue, else closes the inventory; the shell quits on Esc when neither is open.
- A script's `goto`/`teleport`: `data::put_row{ table = &w.now.teleports, id = w.player, row = game::Teleport{ to } }`.
- Contacts: `list::push{ list = &w.contacts, item = game::ContactEvent{ a, b, impulse } }` after the step (entity IDs, impulse in N s).

## World
- `now: State`, `base: State` (as loaded: what saves diff against), `prev` and `contacts` (transient), `defs: Defs`, `records: data::RecordSet`, `heap`, `player: data::Id`, `session: data::Id` (the record holding Clock and Toast).
- **Transient** (never saved, never in the baseline): `prev: data::Table(Transform)` (PrevTransform), `contacts: list::List(ContactEvent)`, `level_changes` (this tick's, for the log), `grid` (actors by cell, levels.ctx), `volume_index` (rebuilt at build and every load), `levels_full_pass`, `switches` (a script's test switches: `levels ...`).
- `State`: one `data::Table` per component, `tombstones`, `runtime_ids`. Generated, with new/free/copy/equal/diff/apply/dump/destroy over every table (Components are declared once, below). `state.ctx` keeps `SCHEMA`, `wrong_schema` and `copy_state`.

## Game time (time.ctx)
- Game time = the session record's `start = { day hour minute }` + `Clock.tick`, in ticks since day 0 at 00:00 (60 ticks a game minute; WORLD_DESIGN.md). `find_game_tick`, `split_game_tick` (day, hour, minute, second), `find_clock_tick`, `parse_time_of_day{ "HH:MM" }`, `describe_clock` ("Day 1, 06:00", the HUD's `clock`).
- The valley's session starts at 06:00. A start state at another hour sets the Clock past it (`tests/world/living_night.delta`: 20:00).
- `wake { at = { day hour minute } }` is game time (the night watch's: 06:02).

## Navigation in the game (paths.ctx; app/navigation.ctx)
- The shell attaches the resident graphs (cell graph, world graph), the **plan tiles** (the navmesh tiles of every schedule place's cell and its 8 neighbours: pinned, with their terrain fields) and streams the **ring tiles** (the collision ring's 3 x 3 cells, read whole in the tick when a cell enters: the wait rule). `World.nav: Navigation` (transient).
- **One mover.** A Route walks a route record's way points, or (`path` NONE) the path planned from its `from` to its `to`: `nav::find_route` over the graphs and the plan tiles only, every leg with both ends in plan cells refined to its navmesh path, each leg's meters times its road's `pace` (effort meters). The planned path is a function of the two ends and the derived data: rebuilt after a load (`rebuild_paths`), never saved.
- **The place is a function of the Route row and the clock** (`find_route_state`: the row is the state at its tick, advanced in one f64 step): every level and update rate gives the same spot for a tick (levels.sh's rate test: 0.00000 m).
- **Promotion snaps** to the ring's navmesh (`snap_to_navmesh`, within 8 m; counted).
- `check_places_on_navmesh`: every schedule place stands on the navmesh, else `off_navmesh{ id, name, place }` (the schedule record) at start.

## Schedules (schedules.ctx)
- `schedule { days entries = [ { day at do place due } ] }`: from `at` ("HH:MM") on day `day` of a `days`-day cycle, `do` (work, eat, sleep, travel, rest) at `place` (a scenario point, settlement or landmark); `due` ("HH:MM", optional): the timetable's arrival there (the log compares).
- A placement with `schedule = @name speed = M/S` gets a Schedule row and a planned Route; `escort = @leader gap = M` an Escort row (kinematic props: the caravan's mule and wagon).
- Every tick, for every awake scheduled person: the entry in force at game time; a new entry plans a Route from where the person is at the entry's start (its route's place then) to the place, starting at that tick; the arrival at its exact tick (state stay, the Route frozen at its end, facing the scenario point's way). An entry that began before the session did starts on the route from the previous entry's place, that far along.
- An escort is `gap` effort meters behind its leader on the leader's route (from where it parked over the route's first `gap` meters), pitched to the ground under its ends (`tilt_escort`).
- Events for the log: `World.schedule_events` (set off, arrived), printed by the shell with the timetable's minutes off.

## Animation (anim.ctx; PLAN.md, Animation)
- **Rigs are records** (content/defs/rigs.rec, `#9610`-`#961f`): `rig { skeleton clips graph mesh }`: the skeleton file, the clip set, an `anim_graph` record (content/rigs/anim_graphs.rec, `#9600`-`#960f`), the skinned mesh; files relative to the content directory. A mesh record names its rig (`rig = @rig_villager`); its `model` stays the fallback the view draws until it draws the rig. Villagers (Redbrook, the outpost's cook and scout, world_levels' people) `rig_villager`, the caravan's trader `rig_trader`, Redbrook's guard `rig_guard`, Mara `rig_mara`. The people's meshes (`mesh_villager`, `mesh_trader`, `mesh_guard`, `#9620`-`#962f`) are stand-ins drawing mara.glb.
- **Loaded at start** (`start_animation`: load_world, and app/run.ctx after build_world): each skeleton and clip set once through engine/gltf (131 312 bytes of files for the four rigs: one shared pair; clips 99 414 bytes in memory), each rig's graph bound by engine/anim. A graph naming a clip or state the files lack, a clip or the gameplay list naming a bone the skeleton lacks, a missing file: `bad_rig{ id, name, what, detail }`, naming the rig record. The skinned meshes are render data: `check_rig_meshes` binds them in the content check (game_logic's tests). Why: the gameplay pose runs headless; the meshes are 0.7 to 1 MB each and only the view needs them.
- **`Anim { rig, tick, pose: anim::PoseState }`** `anim`, on every placement whose mesh names a loaded rig: `start_anims`; **step_anims** (the end of step_actors). Hand-written codec (schema.ctx): `rig tick state phase params switches`, and while a transition runs `blend elapsed offsets = [(bone, tx, ty, tz, rx, ry, rz), ...]`. Why hand-written: the pose's 32 inertialization offsets are an array, which no generated codec takes, and a flattened form would be 192 fields written every save; a row without a transition stays one short line. Why the whole PoseState: no hidden state (PLAN.md, Saves): a save mid-transition loads to the same pose.
- **Stepped by level:** full every tick (params[speed] = the ground speed, step_gameplay_pose over the ticks since `tick`); coarse every COARSE_PERIOD (4) ticks, staggered by ID as the routes, dt = the ticks since `tick` (4; fewer or more across a level change), the speed over them; data not stepped: at the level's update ticks the row is the state for its speed (`settle_state`: the graph's transitions from its start) and the speed, phase, blend and offsets 0. Why `tick` in the row: a fixed dt lost the ticks between a coarse step and a promotion (friction 1).
- **Promotion** (data to coarse or full; and a stepped row more than 8 ticks behind, a wake): the state for the speed at the **phase of data** (`find_data_phase`): moving, frac(walked x rate / speed), walked = horizontal meters along its route from the route's start (`find_walked_distance`), rate the state's cycles a second at that speed: the walk's frac(walked / 1.2 m); standing, frac(game seconds x rate + a fraction from the ID). Why: a function of data alone (two runs agree, any level history gives it), and Full's stepping keeps phase = walked / stride, so a promoted walker's feet are where its distance walked puts them.
- **Ground speed** (`find_ground_speed`): a route walker's or escort's place at two ticks (find_actor_pose: data, the same at every level), else the Mover's or Motion's horizontal velocity; 0 while dormant. Dormant rows are not stepped.
- **Footsteps:** a `footstep` clip event (RIG.md) fired at Full within EARSHOT (20 m) of the player is a `World.animation.events` entry; the shell logs `tick N: footstep #id name left (12.3 m)`. The hook for sound (audio is out of scope).
- **Hit capsules** (`find_bone_capsules{ world, id }`, a data-side query like the proxies): full 11 from the gameplay pose (head along the head bone 0.22 m, chest, pelvis, upper and lower arms, thighs, calves; radii 0.045 to 0.16 m), coarse 3 (head, torso, both legs), Data or no rig the single proxy (sight.ctx). The script's sight ray (app/script.ctx, `cast_sight_bones`) refines a physics hit on a Full rigged actor by its capsules, and goes on past the body between them. Kinematic physics bodies per bone are excluded. Reason: nothing in this game collides with limbs; only rays ask, and a ray against 11 capsules is a few hundred ns.
- **For the view:** the rig record's fields (`find_rig_def`; `mesh` the skinned GLB), the mesh's `rig`, the `Anim` row now (`w.now.anims`) and last tick's (`w.animation.prev`, kept by step_logic and a load), `find_anim_rig{ world, rig }` (engine/anim's Rig: skeleton, clips, graph) for `anim::evaluate_visual_pose{ rig, a = prev.pose, b = now.pose, alpha, ... }`.
- **Measured** (`tests/world/anim_game.sh`; game_logic's `anim_bench`, built without -O2): step_anims a tick for 1, 50, 200 walkers: full 0.60, 30.4, 124 us; coarse 0.22, 9.4, 38 us; data_high 0.18, 7.3, 30 us; data_low 0.08, 2.3, 9.8 us. In step: a minute at 1.4 m/s then 30 s at 1.0 m/s, cycles x stride 0.015 % off the ground covered (rate matching off: -14.3 %); footsteps every 25.71 ticks at 1.4 m/s; rig loading adds about 1.5 ms to start-up.

## Components are declared once
A component is a struct in `schema.ctx` with `#data::component{ kind = "quest" }`. Nothing else names it: `engine/data_gen`, which the build programs run (`engine/slice/build.ctx`, `engine/trials/game_logic`, `view_demo`, `component_probe`), writes the rest into a generated `components.ctx`. Rules, attributes and errors: `engine/data/README.md`, Define a component.

- **Add a component:** the struct and the attribute. Proof: `engine/trials/component_probe` adds `Probe` to this game with one file; its control, the same struct unmarked, fails the round trip.
- **Generated:** each codec (`read_KIND`, `write_KIND`, `make_KIND_codec`), `State`, `new_state`, `free_state`, `copy_all_rows`, `equal_states`, `destroy_entity`, `diff_state`, `apply_state`, `dump_state`, `fill_record_rows` (Quest on each `quest` record, Clock on the `session`: `#data::row_for`), `LAYOUTS`, the migration stubs, `migrate_layouts`.
- **Read the generated code:** `kotor/tools/ctxc where engine/slice game::State` prints its path (ctxc's build directory, never the source tree).
- **A field with a default may be left out of a record**; one without is required. `Stack{ count: i32 = 1 }` is why a placement without `count` is one item.
- **Order in saves and dumps** is the declaration order in `schema.ctx`: `Instance` first.
- **Table names** are the kind and an `s`, but `bodies`, `contained`, `dormant` (`#data::table`).
- **A changed layout is refused by name.** A save carries `layout KIND { hash fields }` for each kind it sets. A load whose saved layout differs from the code's calls that kind's migration; the generated stub fails with `data::layout_changed{ component, field, saved, current }` and leaves the world as it was. To keep such saves loading, write a fn marked `#data::migration{ kind }`. State files without layout lines (hand-written deltas, dumps, saves from before layouts existed) read as the current layout.

Hand-written, and why:
- **The Volume codec** (`read_volume`, `write_volume`, `read_cuts`, `read_volume_properties`): cuts are a list, properties are blocks. `read_volume` carries the mark; the table and the State functions are generated. No layout: a change to it raises `SCHEMA`.
- **`fill_state`'s placements** (Instance, Transform on the ground and normalized, Body / Motion / Kinematic / Mover from the definition's collision, Stack's count check, Player and Occupant, Dormant from `dormant = true`), **volumes** (plain and attached) and **followers**: each depends on a definition, the ground or another record.
- **`make_node_key`**: game logic (a hash of a dialogue node's name).
- **`SCHEMA`, `wrong_schema`, `copy_state`, `migrate_delta`, `migrate_1_to_2`**, and save/load/dump (`world.ctx`).

## Components (kind in saves; who writes)
- `Transform { pos: world::Pos, rot: math::Quat }` `transform`: load; **sync** for entities with a Body (the player's `pos` is its feet); logic removes it on pickup.
- `Motion { linear, angular: Vec3 }` `motion`: load (zero, dynamic and kinematic bodies); **sync**.
- `Body { collision: data::Id }` `body`: load (from the definition's collision); logic removes it on pickup. The sync makes and removes physics bodies to match.
- `Mover { wish: Vec3, jump: bool, velocity: Vec3, grounded: bool, ground: data::Id }` `mover`: the player. Logic writes `wish` (horizontal m/s) and `jump` (held); **sync** writes `velocity`, `grounded` and `ground` (the entity stood on, NONE for terrain and level geometry: a load keeps riding a moving body). Air control (PlayerDef.air_control) and jump speed from `jump_height` are the sync's.
- `Kinematic { target: world::Pos }` `kinematic`: logic writes the next position each tick (already speed-limited); the sync moves the body there.
- `Teleport { to: world::Pos }` `teleport`: a request; the sync applies it before the next step, removes the row, and should set `prev` too (no smear).
- `Instance { def: data::Id }` `instance`: load; logic for runtime items.
- `Player { yaw, pitch: f32, inventory_open: bool }` `player`: logic. Yaw from +X towards +Y; pitch up, clamped to `pitch_limit`.
- `Contained { owner: data::Id }` `contained`: logic. A held item has no Transform, Body or Motion.
- `Stack { count: i32 }` `stack`: load (items, `count` default 1); logic.
- `Quest { stage: i32 }` `quest`, on the quest record's ID: load (0); logic.
- `Talk { npc, dialogue: data::Id, node: u64 }` `talk`, on the player while talking: logic. `node` is the node's key, `make_node_key{ name }` (FNV-1a 64 of its name, top bit clear); an unknown key ends the talk.
- `Dormant {}` `dormant` (tag): load (`dormant = true`); logic removes it, never adds it.
- `Follower { target: data::Id }` `follower`: load (definitions with `follow`; target = the player).
- `Occupant { interior, trigger, territory: data::Id }` `occupant`, on the player: logic (innermost volume per kind at the last react).
- `Clock { tick: u64 }` `clock`, on the session: load (0); logic (+1 per step_logic).
- `Toast { kind: ToastKind, subject: data::Id, count: i32, since, until: u64 }` `toast`, on the session: logic. `message` names a message record; `picked_up`, `received`, `handed_over` an item definition.
- `Cooldown { until: u64 }` `cooldown`, on a bark record: logic.
- `Origin { cx, cy: i32 }` `origin`, on the session: the **shell's sync** (the physics frame's origin cell, written at each build and origin shift; a load builds physics there).
- `Level { level: SimLevel }` `level` (`full`, `coarse`, `data_high`, `data_low`): load (an NPC, prop or item with collision; the World's first pick sets it); **pick_levels**. The sync makes a dynamic or kinematic body exactly while it is full or coarse.
- `Pin { min: SimLevel }` `pin`: load (`pin = "LEVEL"` on a placement, or a `level_pin` record); a script's `unpin`.
- `Route { path, leg, along, speed, tick, done, from, to }` `route`: load (`route = @route`; a scheduled person's, `path` NONE); **run_schedules** (a new entry: planned from `from` to `to`; the arrival), step_actors (a route record's end: `done`), a wake (its tick set to now). `leg`, `along` (effort meters) are the state at `tick`.
- `Schedule { schedule, entry, since, state }` `schedule`: load (`schedule = @name`); **run_schedules**. `since`: the entry's start in game ticks; `state`: travel or stay.
- `Escort { leader, gap, parked }` `escort`: load (`escort = @leader`); run_schedules (`parked` when the leader sets off).
- `Sight { fov, zoom }` `sight`, on the player: load (95 degrees, 1); a script's `zoom`.
- `Discovered { tick }` `discovered` (table `discovered`), on a settlement or landmark record: react_to_physics, once, when the player is within its radius.
- `Anim { rig, tick, pose }` `anim` (hand-written codec): start_animation; **step_anims**. Animation, above.
- `world::Volume { center, half, rot, properties: u32, cuts, cut_count }` `volume`: load. Properties as empty blocks in saves (`trigger = {}`); `cuts` only when it has some (the box's frame).

## Queries for render prep and the sync
- `Eye { pos (feet + eye height), yaw, pitch, forward }`.
- `Drawable { id, mesh, pos, rot, prev_pos, prev_rot, emissive }`: every entity with a Transform and a mesh. `emissive` is 0 while dormant (the sentinel glows only awake), 1 otherwise; multiply the parts' `emissive`. Held items have no Transform: not drawn. The player has no mesh. An awake Data-level actor on a route is drawn where its route puts it this tick and last (find_drawn_pose), z on `ground`: it moves every frame between its slower updates.
- `Light { id, pos, prev_pos, color, radius, intensity }`: definition `light` at the entity's transform; none while dormant (lantern, sentinel, campfire, lamp posts; a held lantern has none).
- `Interior { volume, title }`: the innermost Interior volume at a position; the view measures its interior factor from it, and the renderer lights its inside by GI through `Frame.interiors`.
- Physics: walk `w.now.bodies` (Transform + `find_collision_def{ defs = w.defs, id = body.collision }`). `BodyKind::fixed` (`"static"` in records), `dynamic`, `kinematic`, `character` (the player: a character controller fed by Mover, capsule from `col_player`, numbers in `w.defs.player`).
- `Hud { location, prompt, highlight, quest_title, objective, toast, talking, speaker, line, choices: [][]u8, inventory_open, inventory: [][]u8 }`. Strings in the per-frame arena or the records.

## Looks (looks.ctx; read by the view, never by game logic)
- `MeshDef { id, name, parts, model, glow: []GlowNode{ node, level }, face, face_limit (degrees), socket }`. `model` "" draws the parts.
- `MaterialDef { id, name, shading: Shading, color, opacity, roughness, metallic, emissive, emissive_strength, alpha: AlphaMode, cutoff, two_sided, detail, detail_scale, triplanar, wind, translucency }`.
- `TerrainLayerDef { id, material: u8, texture, scale, triplanar, sharpness }`. Typed here, not in `engine/slice/terrain` (that package types what its loader and scatter read; the view reads these).
- A GLB material with no record: the view writes a warning line naming the model and the material, and uses the GLB's own factors.
- The `write_*` fns give a definition back as its record (every field); tests round-trip all content through text (`looks_test.ctx`).

## Conventions
- Entity frame: origin at the entity's base, +X forward, Z up. `rot` (w, x, y, z).
- Mesh parts and collision shapes are centred on `at`; `size` is the full extent: box x, y, z; sphere, cylinder, capsule and cone diameters in x and y, height in z (a capsule's z is its whole height; a cone's apex is up). Colours sRGB 0..1; `emissive` scales the colour as emitted light.
- IDs: game content `#1`-`#6fff` (meshes `#11xx`, collision `#12xx`, definitions `#13xx`, messages `#14xx`, quests `#15xx`, dialogue `#16xx`, wakes `#17xx`, barks `#18xx`, volumes `#19xx`, materials `#1axx`, placements `#20xx` cell (0,0), `#22xx` cell (-1,0); anim graphs `#9600`-`#960f`, rigs `#9610`-`#961f`, the people's stand-in meshes `#9620`-`#962f`). `#7000`-`#7fff` is `content/terrain`'s (terrain/README.md): game content stays out of it. One record set: IDs and names unique across it. The shell's physics sync numbers round static shapes for Box3D alone from `0x4000_0000_0000_0000` up: inside the authored space (top bit 0), far above any record, never in data (../README.md, The sync).
- Text is ASCII (the HUD font).

## Record kinds (engine/slice/content)
- `worldspace { title cells }`; `session {}` (one; holds Clock and Toast).
- `mesh { parts = [ { shape size at rot color emissive } ] model glow = [ { node level } ] face face_limit socket rig }`. `rig`: a rig record (Animation, above). `shape` is a string: "box", "sphere", "cylinder", "capsule", "cone".
  - `model`: an asset name, a GLB file name in `<content>/models/` ("crate.glb"; no directories, ends `.glb`). Optional: without it the parts draw. A missing file is a load error naming the record.
  - `glow`: nodes whose emission follows the light state (Drawable.emissive: off while dormant); `level` (default 1) multiplies the material's emission. The node's own primitives, not its children.
  - `face`: a node that turns toward the viewer about its pivot, at most `face_limit` degrees (default 70) from +X. `socket`: the node a holder attaches the model by.
  - `glow`, `face`, `socket` without `model` are errors. The parts stay in every record: the fallback, and the shapes collision and the model were fitted to.
- `material { name shading color opacity roughness metallic emissive emissive_strength alpha cutoff two_sided detail detail_scale triplanar wind translucency }` (content/defs/materials.rec). `name`: the GLB material name (unique). Defaults: shading "default" ("foliage", "skin", "unlit"), color (1, 1, 1) multiplying the vertex colour, opacity 1, roughness 0.8, metallic 0, emissive (0, 0, 0) sRGB × emissive_strength 1, alpha "opaque" ("mask", "blend"), cutoff 0.5 (mask only), two_sided false, detail "" (a texture set: texture_tool's NAME_color/normal/orm.ktx2), detail_scale 1 m per tile, triplanar false (both need detail), wind 0 m and translucency 0 (foliage only).
- `terrain_layer { material texture scale triplanar sharpness color roughness steep }` (content/terrain/layers.rec, IDs #7040-#7044): one per terrain material ID 0-254, unique. `texture` a texture set; defaults scale 2 m per tile, triplanar false (on steep slopes), sharpness 4 (height blend: 1 a crossfade, up to 64), color (1, 1, 1) (sRGB tint of the texture), roughness 1 (a factor on the texture's), steep 0 (degrees from which the layer covers the ground whatever the paint says; 0 never).
- `collision { mesh body shapes = [ { shape size at rot } ] mass friction restitution }`. `body`: "static", "dynamic", "kinematic", "character". Shapes "box", "sphere", "capsule".
- Definitions `item`, `prop`, `npc`, `fixture`, `player`: `title mesh collision focus light = { color radius at intensity } stackable dialogue follow = { distance hover speed }`. `player` adds `walk_speed run_speed jump_height air_control eye_height radius height interact_range interact_cone pitch_limit` (degrees).
- `placement { def pos rot on_ground yaw (player, radians) count (items) dormant }`.
- `volume { pos half rot on_ground interior = { title margin } trigger = {} territory = { title } cuts portals }` (any of PLAN's kinds as blocks). Or attached: `attach = @placement` with `min max` (the box in the placement's frame) instead of `pos half rot on_ground`: resolved once at load from the placement's authored transform, after every placement (the cabin's room is written in the cabin's own coordinates). `cuts = [(nx, ny, nz, d), ...]`: at most 4 planes trimming the box, inside where n . p <= d, in the frame the box is written in. `portals = [{ min max open }, ...]` (VolumeDef.portals, `world::Portal`): flat rectangles on the box's faces in that frame, `open` default true; a portal off its face is a load error. `margin` (default 0.3): how far outside the shape a surface still counts as inside (GI). An Interior without `title` is legal: the HUD keeps the Territory's or the worldspace's name.
- `quest { title stages = [ { stage objective message done } ] rules = [ { when effects } ] }`.
- `dialogue { quest nodes = [ { name line greeting when choices = [ { text when effects next } ] } ] }`. `next` names a node; none ends. At most 4 choices.
- Condition block `when = { quest stage stage_min stage_below has lacks }`: all given tests hold. `quest` defaults to the quest record's / dialogue's. `has`/`lacks` name item definitions in the player's inventory.
- Effect blocks `{ set_stage = N }`, `{ give = @item count }`, `{ take = @item count }`, `{ toast = @message }`; `quest` as above.
- `wake { target ... }` with exactly one trigger: `enter = @volume who = @player` (a Trigger volume entered), `discover = @location` (a settlement or landmark discovered), `quest = @quest stage = N` (the stage reached or passed), `at = { day hour minute }` (the clock reaches it: 1 game minute = 60 ticks), `after = @entity event = "woken" | "picked_up" | "arrived"`. `bark { volume min_impulse message cooldown }`; `message { text }`.
- `placement` adds `pin = "LEVEL"`, `route = @route`, `speed` (m/s, default 1.4), `start` (meters along the route, default 0: the Transform starts there, on the ground).
- `route { points = [(cx, cy, x, y, z), ...] loop }`: at least 2 way points, z unused (the ground decides); `loop` closes the last to the first. `level_pin { target min }`: a Pin row on `target`.
- `session { start = { day hour minute } }` (time.ctx). `scenario { pos facing actions }` (content/world/scenario*.rec). `schedule` (above). `road` (content/world/roads.rec) adds `pace` (default 1: its travel time is its length / speed times this). `placement` adds `schedule`, `speed`, `escort`, `gap`.
- `settlement` and `landmark` (content/world/roads.rec): `center` and `radius` make them locations to discover.

## Simulation levels (levels.ctx, actors.ctx, sight.ctx)
| Kind | full | coarse | data_high, data_low |
|------|------|--------|---------------------|
| walker (kinematic NPC; a Route walks it) | kinematic capsule, moved to its route point every tick on the collision ground | the same capsule, put at its route point every 4 ticks (staggered), at rest between: Box3D neither integrates it nor moves its broadphase proxy; drawn along its route | no body; the route advanced every 6 / 60 ticks (staggered by ID) by the ticks elapsed; z the ground at the best resident detail; drawn along its route |
| prop, pick-up (dynamic) | dynamic body | the same body, put to sleep (Motion zeroed) once under 0.3 m/s; a touch wakes it | no body, its last pose (nothing moves a prop in data) |
| follower (the sentinel) | kinematic body (as before) | counts as full | no body; moves to its follow target every tick |
| fixed NPC (Mara) | her cell's static capsule, whatever her level | the same | the same while her cell is attached; the hit proxy when it isn't |
- **Relevance**, from data only: distance eye to actor, up at 30 / 80 / 200 m (full, coarse, data_high), down at 40 / 100 / 240 m; on screen within the sight range (120 m times the zoom; the cone the Sight's half field of view over the zoom; kept to 1.2 times the range and 5 degrees wider) at least data_high; the player's Interior volume (Occupant) shared: at least coarse. Pins and a running talk (full) set floors.
- **The ring rule:** full and coarse only in the 3 x 3 cells around the Origin row (PHYSICS_RING, the sync's ring). Coarse's down threshold (100 m) is inside the 112 m the player always has to the ring's edge, so only pins and Interiors meet the rule: they clip to data_high.
- **Promotion** (data to coarse or full): a walker's route caught up to now, its Transform put there on the collision surface (the shell's `ground`), PrevTransform and Kinematic target with it. A body made from data with zero Motion starts asleep.
- **Rates:** coarse every 4 ticks, data_high every 6, data_low every 60, each staggered by ID (`is_due`); a Route update computes the place from the row and the clock in one step, so every rate reaches the same place (levels.sh: 0.00000 m apart after a minute).
- **Visible means hittable:** cast_proxies tests a ray against each Data-level actor's capsule (its first collision shape's footprint and height), the cells along the ray and their neighbours; the shell's cast_sight joins it with the physics ray.
- **The grid:** actors by cell, rebuilt every 30 ticks or when the Level table's size changes; a far cell (past every rule's reach + 30 m) whose actors are all data_low is skipped whole.

## Activation (logic.ctx, run_wakes)
- A wake record's trigger is checked every react while its target sleeps (Trigger entry is an event of update_occupancy's); `wake_entity` removes Dormant once and starts the target's route clock now (no catch-up: no clock ran while dormant).
- Dormant actors run no clock: no route updates, no follower moves. Their level is still picked (they are drawn and hit), which never changes their other rows.

## Decisions
- **Pickup removes Transform, Body and Motion; Contained marks the holder.** Why: a held item has no place of its own; render and the sync need no "held" check, and no stale transform lingers in saves.
- **Coins merge into one held stack; the picked entity is destroyed** (tombstoned if authored). Why: one inventory line per item kind, and saves show a stack count, not N entities.
- **Taking an item destroys it.** Why: GAME.md's effects are give and take; Mara holding it adds nothing the slice shows.
- **Occupant on the player holds the last innermost volume per kind.** Why: "enter" needs the previous state, and a save must keep it (PLAN, No hidden state); a load inside a trigger is no entry.
- **Volume parameters are definitions; the box is a component.** Why: titles, margins and portals' shapes never change; the box is what a query and a save touch.
- **Toast is one slot; a quest message outranks item toasts of the same tick.** Why: the HUD shows one toast; "Quest complete" must win over the 5 coins.
- **The shell's notices are tick input** (`Input.notice`: F5 "Saved.", F9 "Loaded.", "No save yet.", a failure), shown by `step_logic` as a `message` toast at the start of the next tick. Why: the shell writes no data between ticks (CONFORMANCE.md, hole 13). After F9 the World is the save, its own toast included, until that tick; then "Loaded." replaces whatever toast the save held (the newest event wins the one slot, as any toast does), unless a quest message of the same tick outranks it. A script's `load` sends no notice, so it keeps the save's toast.
- **Toasts and talk refer to records, never strings.** Why: components compare with `==` and must not point into record memory.
- **Quest rules run every react_to_physics.** Why: state-based and deterministic; a rule's effects make its condition false.
- **Dialogue nodes are named in records, keyed in Talk by their name's hash.** Why: names for authors; a save that points at a node, not a place in the list, survives nodes being added or reordered (an index resumed on the wrong line). Two names of one dialogue whose keys collide are a load error.
- **The physics origin is data (`Origin`).** Why: with the shell's 16 m hysteresis the running origin can be the neighbour of the player's cell; a load that put it at the player's cell shifted at another tick and rounded differently.
- **The arrival toast is a quest (`quest_intro`, content/quests/intro.rec):** stage 0 → 1 (`done`) with `msg_intro`. Why: content, not code naming a message; stage 1 is in every save, so a load doesn't show it again; a `done` stage keeps the tracker empty.
- **Follower hovers 2.2 m above the target's feet, 3 m away on its own side, at most 6 m/s, through walls.** Why: above head height it never blocks the 3 m corridor or traps the player; faster than walking, slower than running.
- **The player's def kind is `player`, its body `character`.** Why: GAME.md's static/dynamic/kinematic has no character controller.
- **One record set for all content, terrain's included.** Why: `@name` resolves across files; ID ranges keep agents apart.
- **A field's default is its record default.** Why: one place says what a missing field means, for `Quest{ .. }` and for a record alike; the generator needs no second list.
- **Saves carry their schema; older ones are migrated** (`migrate_delta`, world.ctx): `SCHEMA` = 2. Schema 1 → 2: Talk's `node` was the node's index in its dialogue's list and becomes that node's key, looked up through the dialogue the row names (an index past the list: a key no node has, so the talk ends); schema 2's `Origin` needs nothing (a save without one builds physics at the player's cell, as schema 1 did). A schema below 1 or above `SCHEMA` is refused (`wrong_schema`). Why: PLAN.md, Saves (migrations are ctxlang functions over the delta's records, run after `resolve_delta`, before applying); a quick save from before a7e50151 still loads. `save_test.ctx`, `a_schema_1_talk_is_migrated_to_its_node_key`.

- **A mesh's `model` is an asset name, not a path.** Why: one GLB per asset in one flat directory (PLAN, File formats); a release archive maps the same name to an entry; records don't change when the content directory moves.
- **Material records match GLB materials by name and carry no textures of their own beyond a shared detail set.** Why: the models' albedo is vertex colour (assets_src); a shared set of names (assets_src/README.md, Materials) covers every model, so one record retunes every use.
- **Levels are picked mid-tick, after the sync's ring update and before the step.** Why: the ring rule reads this tick's Origin row, a promotion snaps to tiles the ring holds, and the reconcile that follows makes the bodies in the same tick (no tick with a level and no body).
- **Coarse walkers are put on their routes every 4 ticks, at rest between, and drawn along their routes.** Why: a kinematic body moving at a velocity costs Box3D as much at 4 ticks as at 1 (its proxy moves every step); one at rest between teleports costs a quarter of its broadphase work and none of the walker's per-tick logic (200 walkers: physics 0.130 to 0.095 ms a tick, levels.sh, tick cost). Its 23 cm steps don't show: render prep draws it along the route.
- **Coarse props sleep at 0.3 m/s, and "asleep" is zero Motion.** Why: a body asleep is free to Box3D; making rest data lets a load and a promotion make the same sleeping body (friction/world_levels.md 2).
- **Data-level walkers are drawn along their routes, not from their Transforms.** Why: the Transform moves every 6 or 60 ticks; the route is deterministic, so drawing it at the frame's time is exact and smooth (levels.sh, frames).
- **Routes are records or planned paths; the Route row is a place on one.** Why: components hold no lists; a place (leg, meters, tick) and the clock give the same spot at any rate, and a planned path is rebuilt from its two ends.
- **One planned path for every level**, not the world graph at Data low and the cell graph at Data high. Why: nav::find_route's route is both (road legs, cell-graph crossings); a level-dependent path would put a promoted traveller somewhere its schedule doesn't say (the intercept test: 0 m, the same arrival tick).
- **Planning sees the plan tiles only, never the ring's.** Why: the path must be a function of its ends and the data files, so a load, another run or another level plans the same one.
- **Schedules run every tick at every level; movers at their level's rate.** Why: an entry begins at its exact tick whatever the level, so a Full and a Data-low day give the same arrivals (living.sh); a dozen time compares a tick cost nothing.
- **Escorts follow the leader's route `gap` meters back** (a formation along the route, not a Follower). Why: on the road at every level with no steering, promoted and snapped like the leader, arriving with it; a Follower moves to its target through walls.
- **A person's "sleep" place is at its door.** Why: Redbrook's approved houses are closed (no walk-in interior: assets_src/REVIEWS.md).
- **Mara's pin is a `level_pin` record beside the valley's content.** Why: the valley's quest content stays untouched; `pin = ` on a placement does the same for new content.
- **Materials are definitions, not state.** Why: never change at run time; dumps and saves hold state tables only, so they are unchanged.

## Out of scope
- Dropping items: GAME.md's controls have no drop key. Reason: nothing calls it; adding the Body back on drop is the inverse of `pick_up`.
- Compound volume shapes. Reason: no volume needs two pieces (GAME.md, Volumes; world_levels.rec).
- Lazy refinement at Full outside the plan cells: a cross leg in open country stays the cell graph's line. Reason: a path refined by the ring would differ from the one a load rebuilds (the ring depends on where the player went), and the only walkers there are the caravan on its road legs (on the road).
- Dynamic props in the way: the navmesh doesn't carve them (engine/nav/README.md); Redbrook's sacks and crates stand off the people's ways.
- Sleeping and waiting in the game: no bed or wait key (GAME.md); a script's `wait HH:MM` steps the real ticks.
- Routes planned at run time: nothing plans at run time in this stage (the navigation stage's graphs make route records or way-point rows; friction/world_levels.md 4).
- Terrain beyond the physics ring doesn't block the sight ray: only the ring's height fields are in physics; a proxy far beyond a hill is hit. Reason: no data-side height-field ray yet; the view draws such an actor anyway.
- Portals opening or closing at run time (state rows, saved): no door in the slice opens or closes (GAME.md); `open` is authored.
