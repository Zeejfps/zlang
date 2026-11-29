# Slice conformance

How the vertical slice (`engine/slice` and the packages it builds on) holds to [../PLAN.md](../PLAN.md).
Audited 2026-11-29 against 49ac9577; re-verified the same night against a7e50151 and ef283abb. Doc style: PLAN.md's.

- **Proof run at ef283abb:** all PASS, exit 0: 5 layer builds, 8 scripts, stale, determinism (186 lines), windowed playthrough (dump equals headless), smoothness (8 of 8 measures with no uneven frame). **At a7e50151:** `bash engine/slice/tests/run_all.sh`: 5 layer builds, 8 scripts (soak included), determinism (186 dump lines identical) and the windowed playthrough (its dump equals the headless one's), all PASS, exit 0.
- **Status:** **holds**, **partly**, **violated**, **excluded: reason** (a reason the slice's docs name).
- Line numbers are at a7e50151 in rows marked †, at 49ac9577 elsewhere (those files' lines moved little or not at all).

## Since the audit
a7e50151 (2026-11-29, 03:14) worked through the holes. Each was re-checked by reading the code and running the tests; holes 1 and 2 also by re-running the audit's two probes (below), which now pass.

| Hole | Now |
|---|---|
| 1. Contacts dropped 30 ticks after a load | **fixed:** only the first step after a build drops its begins (`Sync.fresh`, sync.ctx:64, 136, 402-404). `tests/bark_after_load.script`; the audit's probe: the tick-210 bark fires with and without the load, other tables equal |
| 2. Origin cell not in the data | **fixed:** `Origin { cx, cy }` on the session (schema.ctx:71), written at build and each shift (sync.ctx:123-127, called at 91, 112, 372), read on build (sync.ctx:116-121). `saveload.script` part 3 (`expect origin`, `matches_mark 0.001`); the audit's probe: the shift at tick 171 happens in both runs |
| 3. Layers not enforced by the build | **fixed:** run_all.sh:19-27 checks game_logic, data_demo, box3d, render_demo and view_demo first; 5/5 PASS |
| 4. `Talk.node` an index | **fixed:** FNV-1a key of the node's name (schema.ctx:44, 340-351), found by key (logic.ctx:196), two names with one key a load error (defs.ctx:493); schema 2. game/save_test.ctx:144. New hole 12 follows from the schema bump |
| 5. libm in the tick | **still open** in code; now named: README.md:164 (Out of scope, cross-platform determinism). The table row becomes **excluded: reason** |
| 6. Ground body not in the data | **fixed in code, untested:** `Mover.ground` (schema.ctx:18), written at sync.ctx:396, read at :265. No test saves while riding a moving body |
| 7. Dropped IDs not printed | **fixed:** `print_dropped` (script.ctx:564-570), called at run.ctx:34 and script.ctx:561. No test drops one; code read only |
| 8. Moving bodies keep one shape | **fixed:** `compound_body` load error for any shape count but 1 (sync.ctx:20, 230). No test; every moving record has one shape |
| 9. Third ID namespace | **still open:** `STATIC_ID_BASE` (sync.ctx:24) remains |
| 10. Unnamed exclusions, deferral wording | **partly:** README.md:147-165 names hot reload, streaming, portals, terrain editing, navigation, animation, simulation levels, tools, bindless, upscalers, sky, clouds, fog, cross-platform determinism, workers; "no portals yet" gone (interior.ctx:5-7, view/README.md:59). Left: DESIGN.md:57 "nobody has yet judged", friction/view.md:33 "later"; unnamed: 4 cascades (slice: 2), local-light shadows, the material library |
| 11. Docs that disagree | **partly:** world.rec:4 fixed; README.md:112 says "writes"; DESIGN.md:56-57 now interpolates. Left: game/README.md:88 still gives game content `#1`-`#9fff` (overlaps terrain's `#7000`-`#7fff`); DESIGN.md:57 ("whether that delay shows" is unjudged) contradicts view/README.md:40 ("the delay that shows" is removed); window title is code (run.ctx:11) |

New in a7e50151, judged:
- **No new hidden state in `app/`.** `Runner` (script.ctx:55-72), `Fuzz` (fuzz.ctx:17), `Walk` (steer.ctx:16) and the window's `carry`/`acc`/`presses`/`look` (run.ctx:217-221) are input drivers and frame timing: they decide the next tick's Input, never hold game state. `Sync.fresh` is derived (set by every build). The windowed playthrough's dump equals the headless one: the driver changes nothing in the data.
- **F9 writes data outside a tick** (new hole 13): `quick_load` replaces the loaded Toast with "Loaded." (run.ctx:175).
- **NPCs face the viewer in render prep** (view.ctx:33-35, 141-150): a visual pose, no data written; holds the core rule, but a behaviour no record turns on (Content row).
- **Fuzz goals are content coordinates in code** (fuzz.ctx:87-95): test driver only; content moves break them silently.

ef283abb (2026-11-29) closed most of what was left. Checked by reading the code and one `run_all.sh` (all PASS, exit 0: 5 layer builds, 8 scripts, stale, determinism (186 lines), windowed playthrough (dump equals headless), smoothness (8 of 8 measures with no uneven frame)).

| Hole | Now |
|---|---|
| 6. Ground body | **fixed, tested:** `saveload.script` part 4 (line 68): saved standing on `mine_crate_3`, the load stands on it again, `matches_mark 0.001 0.0001` |
| 7. Dropped IDs | **fixed, tested:** `tests/stale.script` + `stale.delta`; run_all.sh:60-62 requires "dropped changes of #2fff #2ffe" for both the `--state` load and the script's `load` |
| 9. Third ID namespace | **named, still in code:** README.md:146 and game/README.md:88 give the range and its reason (phys has no anonymous round statics); `STATIC_ID_BASE` (sync.ctx:24) remains |
| 11. Docs that disagree | **fixed:** game/README.md:88 gives game `#1`-`#6fff`, terrain `#7000`-`#7fff`; view/README.md:40 and DESIGN.md:56-57 now give one reason for the camera (time; the delay is unjudged). Window title still code (run.ctx:11) |
| 12. Schema 2 refuses schema-1 saves | **fixed:** `migrate_delta` / `migrate_1_to_2` (game/world.ctx:226-262), run after `resolve_delta` (:268-270): Talk's index → its node's key, an index past the list → an unused key (the talk ends). `save_test.ctx:172`. Docs updated (game/README.md:120, data/README.md:167) |
| 13. F9 writes data outside a tick | **fixed:** `quick_save`/`quick_load` return a message ID (run.ctx) that becomes the next tick's `Input.notice`; game logic shows it (logic.ctx:44). The World stays the save until that tick; "Loaded." then replaces a toast the save held, a stated decision (README.md:171) |

New in ef283abb, judged:
- **No hidden game state in the changed loop or `app/frames.ctx`.** frames.ctx reads the World and writes only the `--frame-trace` file and a script's `frames` measures. The loop's new locals (`resync`, `focused`, `carry`, run.ctx:219-238) and `Sync.builds` (sync.ctx:69) are frame timing; the mouse look advanced on the game clock reaches the data only as the next tick's `yaw_delta`/`pitch_delta`, clamped to what the tick would keep (`clamp_look_pitch`). The windowed playthrough's dump still equals the headless one.
- **Still open:** hole 5 (libm in the tick) and 9 (synthetic static IDs) in code, both named; unnamed: 4 sun cascades (slice: 2), local-light shadows, the material library, the terrain edit layer as records; "later" in friction/view.md:33.

## Rules

| Rule (PLAN section) | Proven by | Status |
|---|---|---|
| Render never writes data (Core rule) | `view::build_frame` and `load_assets` take `world: game::World` without `mut` (view/view.ctx:37, view/assets.ctx); no file in render/ or render_vk/ names `data::`, `phys::`, `game::`; `trials/render_demo/build.ctx` builds render with neither data nor phys | **holds** |
| Logic never calls physics or render (Core rule, Scripting) | `trials/game_logic/build.ctx` builds slice/game with data, base and world only; grep: 0 uses | **holds** |
| Physics imports neither data nor render | `trials/box3d/build.ctx` builds phys with base and world only; grep: 0 uses | **holds** |
| One place joins physics and data † | app/sync.ctx is the only writer across both. app/steer.ctx:46 (`phys::cast_ray` steering `goto`) and app/trace.ctx:101 (`sync.shifts`) read both | **holds** |
| The layering is enforced where the game is built † | slice/build.ctx joins every package; run_all.sh:19-27 checks the five trial builds that leave the forbidden ones out (5/5 PASS) | **holds** |
| One writer while in physics (Physics and data) † | Transform/Motion writers: `apply_teleports` (sync.ctx:332), `write_back` (:376), `write_character` (:390). Logic only removes rows on pickup (logic.ctx); `reconcile_bodies` (sync.ctx:308) drops the body before the step | **holds** |
| Requests applied before the next step | Teleport rows sync.ctx:313-341; Kinematic.target logic.ctx:256 → sync.ctx:266-273; Mover.wish/jump logic.ctx:58-61 → sync.ctx:261-265; script `teleport` runs one tick | **holds** |
| Fixed step, render interpolates | 60 Hz accumulator, ≤ 5 ticks a frame, alpha = leftover / tick (run.ctx, `run_window`); positions blended through `delta_pos`/`offset_pos` (view.ctx:77, 87-89, 122-123, 159), rotations `nlerp` | **holds** |
| Data keeps the previous state | `World.prev` (game/world.ctx:22), copied at tick start (logic.ctx:32), reset on load (world.ctx:236); transient, never saved | **holds** |
| Player camera extrapolates † | DESIGN.md:56-57 and view/README.md:40: excluded, reason time; whether the one-tick delay shows is unjudged | **excluded: reason** |
| No `f32` world coordinate (Positions) | `world::Pos` (world/pos.ctx:10) in every component, codec `pos = (cx, cy, x, y, z)`, `render::Camera/Instance/PointLight` (render.ctx:29, 56, 65), the phys API. `CELL_SIZE` arithmetic only at the seams (grep) | **holds** |
| Render: per-frame f64 cell offsets, GPU = local + cell | render_vk/frame.ctx:52-56, 230-233; shaders/common.slang:137. Shadow snapping uses an f64 world position on the CPU only (render_vk/shadow.ctx:70-72) | **holds** |
| Static instances never rewritten | Every static is pushed per frame (view.ctx:47) and every instance rewritten (frame.ctx:209-226). Reason: a property of the GPU-driven renderer (friction/render.md 9) | **excluded: reason** |
| Physics local frame; origin shift only between steps † | phys.ctx:215-219; `shift_origin` phys.ctx:696-714 called in `follow_player` (sync.ctx:364), before `phys::step` (sync.ctx:293); playthrough shifts both ways | **holds** |
| Three layers (Data model) | content/defs (definitions), content/cells (placements), the delta (state); `World.base` vs `World.now` | **holds** |
| 64-bit IDs, two namespaces, saved counter † | data/id.ctx:13, 28; delta header `runtime_ids`. Authored IDs are hand-assigned ranges, not tool-issued; ranges agree now (game `#1`-`#6fff`, terrain `#7000`-`#7fff`: world.rec:4, game/README.md:88); sync.ctx:24 still carves a third, physics-only range out of the authored space, named (README.md:146) | **partly** |
| References are IDs, never pointers † | Every reference is a `data::Id`; a dialogue node is a stable key of its name (schema.ctx:44, 340-351). IDs inside components aren't checked on load: excluded, reason (data/README.md:168) | **holds** |
| Records are text | data/read.ctx, write.ctx; grammar in data/README.md | **holds** |
| One schema, two encodings | Text only; `dump` writes text from tables. Reason: time (data/README.md:166) | **excluded: reason** |
| Save = delta: whole component, runtime in full, tombstones | `data::diff_table`, `diff_tombstones` (game/state.ctx); data/delta_test.ctx; saveload.script | **holds** |
| No hidden state (Saves) † | Origin (schema.ctx:71), `Mover.ground` (schema.ctx:18) are components; contact filtering is derived (sync.ctx:402-404). `bark_after_load.script`, `saveload.script` part 3. Outside the data by design: Box3D's contact cache, sleep state, timers (README.md, Save and load) | **holds** |
| Versioning: schema stored, migrations † | Header `schema`; SCHEMA = 2 (state.ctx:9); schema 1 migrated by `migrate_1_to_2` (game/world.ctx:226-270), tested by save_test.ctx:172 | **holds** |
| A removed record is dropped and its ID logged † | `print_dropped` names up to 8 IDs (script.ctx; run.ctx:34); `tests/stale.script` + `stale.delta` (run_all.sh:60-62) | **holds** |
| Save/load, playtest start state, agent scenario | Save/load: saveload.script, bark_after_load.script, playthrough.script. Start state and scenario: `--state tests/state_start.delta --script tests/state.script` | **holds** |
| Hot reload † | README.md:153: time; records load once at start | **excluded: reason** |
| Scripts hold no state between steps | `step_logic`/`react_to_physics` are functions of World + Input (logic.ctx:30, 67); quest rules state-based; a dialogue is a `Talk` row | **holds** |
| Volume = shape + typed properties | world/volume.ctx:14, 20; all seven kinds parse. Interior, Trigger, Territory have effects; Audio, Weather, Hazard, Water have no reader | **holds** |
| Overlap: per type, innermost wins | volume.ctx:66-79 (smallest box wins; no priority field) | **holds** |
| Point query, spatial index; shapes other than boxes | Linear scan. Reason: three volumes (game/README.md:120) | **excluded: reason** |
| Portals, connectivity, leak check † | README.md:155: one interior with one opening; its mouth is the box's +X face (interior.ctx:5-7) | **excluded: reason** |
| Activation: dormant → awake, one way, wake as data | `Dormant` tag; content/activation/wakes.rec; logic removes it only (logic.ctx, `update_occupancy`); dormant skips logic, light, interaction; playthrough logs `woke #2242` | **holds** |
| Other wake triggers (quest stage, date, events) | Reason: one wake record (game/README.md:119) | **excluded: reason** |
| Waking reads the world as it is now | The follower starts from current Transforms (logic.ctx, `drive_followers`); nothing to catch up. No test stresses it | **holds** |
| Worldspace and cells in the data | `worldspace #1 valley` with `cells` (content/world.rec); only its title is read (game/defs.ctx). `world::Pos` has no worldspace: a second one has nowhere to live | **partly** |
| Interiors seamless | The mine is in the valley's worldspace, marked by an Interior volume | **holds** |
| Box3D behind the seam; nothing else calls `b3` | grep `b3::` outside engine/phys and trials/box3d: 0 | **holds** |
| Trial answers with numbers | phys/BOX3D_TRIAL.md, Verdicts: height field 9 ms / 329 KiB / 0.26 ms a tick; character course; shift 0.26 µs a body; ragdoll limits; car 41.3 m; determinism 1/4/8 workers | **holds** |
| Events written to data † | Contact begins → `World.contacts`, a transient list consumed in the same tick; the first step after a build drops its begins, a genuinely new one in that step too (sync.ctx:402-404). No landing or hit events. Compound moving bodies are a load error (sync.ctx:230) | **partly** |
| Vulkan behind one seam | The slice names no `vk::`/`rvk::`; main takes `render::Gpu` | **holds** |
| Slang shaders | engine/shaders/*.slang, slangc to SPIR-V (shaders/build.sh) | **holds** |
| Render pipeline, Lighting, Metal † | Named, reason time: DESIGN.md:80, README.md:152 (bindless, upscalers, sky and cloud models, froxel fog added). Unnamed: 4 sun cascades (slice: 2), local-light shadows, one material library | **partly** |
| Terrain: 257² at 0.5 m, 16-bit PNG, material map | slice/terrain/README.md, File formats; trials/terrain_view tests | **holds** |
| Physics field per cell matches render | Same `heights` array (sync.ctx, `fill_physics`); triangle diagonals may differ by cm (terrain/README.md, Decisions) | **holds** |
| Terrain holes; LOD, GPU grass, splatting | Reasons in terrain/README.md, File formats and Out of scope | **excluded: reason** |
| Terrain edit layer as records; brushes as commands † | Brushes: excluded, no run-time editing (README.md:156). The edit layer: PLAN has roads and flatten stamps as text records; the slice has them as tool code (`build_valley`, trials/terrain_tool), and the reason given covers only run time | **partly** |
| Content is data (Scripting) † | No content name in game code; quest, dialogue, wake, bark, and now the shell's save/load toasts (world.rec, `session`) are records. In code: the window title (run.ctx:11); step height, slope, acceleration, terrain friction (sync.ctx:35-47); follower bob (logic.ctx); flicker inferred from a warm light colour (view.ctx); NPCs turning to the viewer (view.ctx:33-35, 141-150); fuzz goals (fuzz.ctx:87-95, test only) | **partly** |
| LLM access: headless, step, state, dump, PNG, structured output | `--headless --state --script --dump --shot`; script `step`, `load`, `dump`, `shot`, `expect`; trace lines name `#id name` (app/trace.ctx); run_all.sh runs them all | **holds** |
| No UI-only actions † | F5, F9, F12 are the script's `quick_save`, `quick_load`, `shot`; Esc is `press esc` | **holds** |
| Determinism: same run twice † | run_all.sh: playthrough twice, dumps byte-identical (186 lines); the windowed playthrough's dump equals the headless one | **holds** |
| Determinism: save → load → continue † | Player exact; barks and origin shifts as without the load (bark_after_load.script, saveload.script part 3); props within mm (Box3D's contact cache and sleep state aren't saved: README.md, Save and load) | **partly** |
| Determinism across machines and workers † | Not checked. Reason: one machine; libm in the tick and compiler guarantees are open (README.md:164-165) | **excluded: reason** |
| Out of scope named, with a reason (Doc style) † | README.md:147-165 names nearly all; unnamed: 4 cascades, local-light shadows, the material library, the terrain edit layer's record form | **partly** |
| No "v1", "for now", "later" (DESIGN.md:105) † | DESIGN.md:57 fixed; left: friction/view.md:33 "later PLAN's probe volumes" (a suggested fix in the friction log). "Time" is defined (README.md:148) | **partly** |

Count: 35 holds, 9 partly, 0 violated, 9 excluded: reason (at a7e50151: 34, 10, 0, 9; at the audit: 29, 12, 4, 7).

## Violations and holes
Most serious first. Status after a7e50151 on each.

### 1. A load drops contact events for 30 ticks: fixed
- **Was:** sync.ctx:117, 384 at 49ac9577 (`settle_until = tick + 30`): a hit in the first 0.5 s after a load gave no bark. Reproduced:
  ```
  step 30 / teleport 0 0 33.8 31 ground / look 90 -10 / step 30 / hold shift / hold w / step 90
  release w / release shift / step 40 / save S / step 80 / mark / load S / step 80
  expect matches_mark 0.05 0.0   -> failed at 49ac9577: Toast/Cooldown differ; the tick-210 bark never fires
  ```
- **Now:** `Sync.fresh` drops only the first step's begins (sync.ctx:402-404). The same probe: bark at tick 210 in both runs, other tables equal. `tests/bark_after_load.script`.
- **Left:** a contact that truly begins in that first step is dropped too (one tick, not 30). Approach speed with the begin removes the rule (friction/shell.md 3).

### 2. The physics origin cell is not in the data: fixed
- **Was:** sync.ctx:72, 103 at 49ac9577: a load put the origin at the player's cell. Reproduced:
  ```
  step 30 / teleport -1 0 120 30 ground / look 180 0 / step 30 / save S
  hold w / step 150 / release w / step 30 / mark / load S / hold w / step 150 / release w / step 30
  expect matches_mark 0.0 0.0   -> failed at 49ac9577: "origin (0, 0) -> (-1, 0)" logged only without the load
  ```
- **Now:** `Origin` on the session (schema.ctx:71; sync.ctx:116-127). The same probe: rebuilt at (0, 0), shift at tick 171 in both runs. A 0.17 mm prop difference remains (Box3D's cache, hole 1 of Save and load), hence `saveload.script` part 3 tests at 1 mm.

### 3. The game's build doesn't enforce the layers: fixed
- **Now:** run_all.sh:19-27 checks the five trials that build each layer without the forbidden ones.

### 4. `Talk.node` is an index into a record's list: fixed
- **Now:** a 64-bit FNV-1a key of the node's name (schema.ctx:340-351); unknown key ends the talk (logic.ctx:196); colliding names are a load error (defs.ctx:493).

### 5. Transcendental libm calls in the tick: still open (named)
- **Where:** logic.ctx:77, 90-91, 97-98, 130, 250; phys/character.ctx:85.
- **Now:** named in README.md:164 with its reason. The code is unchanged; terrain/README.md still avoids libm for the reason the tick ignores.
- **Smallest fix:** deterministic polynomial `sin/cos/acos/atan2/fmod` in engine/base/math.ctx, used by game/ and phys/character.ctx.

### 6. The character's ground body is not in the data: fixed, tested (ef283abb)
- **Now:** `Mover.ground` (schema.ctx:18), written at sync.ctx:396, read into the character at :265. `ground_normal` stays outside, but nothing reads it.
- **Left:** no test saves while riding a moving body. Smallest: a saveload part standing on a crate (or the sentinel), `expect matches_mark`.

### 7. Dropped IDs are counted, not named: fixed, tested (ef283abb)
- **Now:** script.ctx:564-570. No test drops one.

### 8. Moving bodies silently keep one shape: fixed
- **Now:** `compound_body` error (sync.ctx:230). The real fix stays offset shapes in `phys::BodyDef` (friction/shell.md 1).

### 9. A third ID namespace inside the authored one: still open (named in ef283abb)
- **Where:** sync.ctx:24 (`STATIC_ID_BASE = 0x4000_0000_0000_0000`).
- **Smallest fix:** `phys::add_static_shape` for any shape (friction/shell.md 2).

### 10. Unnamed exclusions and deferral wording: partly
- **Left:** DESIGN.md:57 ("nobody has yet judged in play whether that delay shows"); friction/view.md:33 ("later PLAN's probe volumes"); unnamed: 4 cascades, local-light shadows, the material library, the terrain edit layer as records.
- **Smallest fix:** add those four to README.md, Out of scope; state DESIGN.md:57 as a reason without "yet".

### 11. Docs that disagree with the code: fixed (ef283abb), but for the window title
- game/README.md:88: game content `#1`-`#9fff` overlaps terrain's `#7000`-`#7fff`; world.rec:4 says `#1`-`#6fff`.
- DESIGN.md:57 (the delay is unjudged) vs view/README.md:40 (the delay that shows is gone).
- STATUS.md still lists work in progress (line 14).
- Window title `"The Lost Lantern"` is code (run.ctx:11), not the worldspace's title.

### 12. Schema 2 refuses every schema-1 save (new): fixed (ef283abb)
- **Where:** state.ctx:9 (SCHEMA = 2), world.ctx:227; reason in game/README.md:124, data/README.md:167: "one schema version in the slice".
- **Why it matters:** the reason is no longer true. Talk's index → key and the added Origin are exactly what PLAN's migrations are for ("Migrations are ctxlang functions"), and a quick save from before a7e50151 now fails to load.
- **Smallest fix:** a `migrate_1_to_2` over the delta's records before applying: Talk's `node` index → that node's key (the dialogue record is at hand); no Origin row (the player's cell, as before). Or state the exclusion with a true reason.

### 13. F9 writes data outside a tick (new): fixed (ef283abb)
- **Where:** run.ctx:175 (`quick_load` shows "Loaded." through `game::show_toast` after the load); also run.ctx:157 ("Saved.").
- **Why it matters:** after F9 the World isn't the save: a Toast saved with it (a quest message) is replaced. The script's `load` doesn't do this, so tests don't see it. The shell is acting as game logic, between ticks.
- **Smallest fix:** keep the shell's notices out of the World (a view-only message with its own timer), or apply the toast only when the save had none.

## Where PLAN.md was wrong or underspecified
What the slice had to decide. Source in brackets.

- **Box3D is Y up.** Height fields have no axis option; a rotated field misses rays. phys permutes axes at the seam, exact. [friction/box3d.md 1]
- **Height-field maps are per grid cell.** Box3D takes one byte per square (256²), 0xFF is a hole, at most 255 materials; render wants per sample. The slice stores per sample, physics takes the square's south-west sample. [box3d.md 2, terrain.md 5]
- **One field per cell bumps at borders.** Needs a local Box3D patch (carried) or one field per resident block. PLAN has to pick. [box3d.md 3]
- **Box3D has no origin shift.** Shift = move every body (0.26 µs a body); it changes float rounding, so a shifted run is not the unshifted one. [BOX3D_TRIAL.md, Origin shift]
- **Where the origin lives.** PLAN says "shifts rarely (e.g. every 2 km)" but not that the origin is state. The slice shifts per cell with 16 m hysteresis; the origin is now a session component (hole 2). [shell.md 10; this audit]
- **Save/load exactness.** PLAN doesn't say whether load + continue must equal continue. Box3D's contact cache, sleep state and timers can't be saved; props come back within mm. [README.md, Save and load]
- **A rebuilt physics world begins every resting contact,** with the stack's weight as impulse. "Events are written to data" needs approach speed, or a rule for rebuilt worlds. [shell.md 3]
- **"Enters a trigger" is state.** Occupancy per property kind must be a component, or a load inside a trigger re-fires. [game.md 5]
- **Components hold IDs, numbers, enums.** `==` decides "changed" for saves, so no text in components; toasts name message records. [game.md 6, data/README.md]
- **Parts of a record have no IDs.** Dialogue nodes, quest stages and rules are list elements; "references are IDs" says nothing about referring to one. The slice used an index, then a hash of the node name (hole 4). [game.md 7; this audit]
- **IDs inside components.** "A save that references a removed record drops it" covers the entity of a change, not `owner = #2009`; `data` can't see which fields are references. [data.md 11]
- **Authored IDs "come from tools".** No tool issues them; ranges are a convention and already disagree in the docs. [game.md 10, terrain.md 1]
- **Record grammar.** Comments (`//`; `#` is an ID), tuples vs lists, the delta's record shape (`set #id kind {}`). [data.md 10]
- **f32 through an f64 value.** Text writes the f32's shortest form; the binary encoding should store f32 as f32. [data.md 12]
- **Worldspace has no place in a position.** `world::Pos` is cell + offset; PLAN has several worldspaces but doesn't say whether the worldspace is per position, per entity or per cell. [this audit]
- **A character controller is not a body kind.** `body = "character"` added. [game.md 2]
- **Shapes centred on bodies vs offset in records.** The sync converts entity base ↔ body centre: one extra f32 rounding per round trip. [shell.md 1]
- **Extrapolating the camera is the wrong fix.** The delay that shows is mouse latency; applying un-ticked mouse motion in render prep removes it and keeps interpolation. Render prep is then a function of data + alpha + look. [view/README.md:39, README.md, Decisions]
- **Interior lighting needs more than a per-frame factor.** Seen from outside, a tunnel lights like a hallway; the slice bakes sky visibility into vertex colours. And with no portals, nothing says which face is the mouth. [view.md 5, 6]
- **Light values are linear,** surface colours sRGB; PLAN and the record docs didn't say. [view.md 7]
- **Emissive per part vs per instance.** The seam has one emissive per instance; the view splits meshes per level. [view.md 4]
- **Render conventions:** camera basis, clip space, reversed depth, colour spaces, "static instances never rewritten" belongs to the GPU-driven renderer. [render.md 8, 9]
- **Determinism beyond FMA.** PLAN's open question names FMA contraction, not libm's transcendental functions, which the tick calls (hole 5). [terrain/README.md, Decisions; this audit]
- **Volume priority.** "Innermost or highest priority" with no priority field; the slice uses the smallest box. [volume.ctx:8-10]
- **A migration is due at the first schema change.** "Saves store the schema version" with one version proves nothing; the slice reached schema 2 within a night and chose to refuse old saves (hole 12). PLAN could say when a migration is required (any save a player could hold) and when refusing is allowed (development builds). [this audit]
- **The shell's numbers:** air control, contact threshold, origin-shift rule, what `--frames` means headless. [shell.md 10]

## Not touched by the slice
- **Simulation levels:** no Coarse or Data level, no relevance, pins, hit proxies.
- **Navigation:** no navmesh, graphs or scenario points; `goto` steers with physics rays (a test driver).
- **Animation:** no skeletons, clips, poses or ragdolls (the trial proves the joints, nothing uses them).
- **File formats:** no GLB, KTX2, Opus or zip; meshes are procedural parts (GAME.md:88).
- **Assets:** no derived data cache, archives, streaming, residency manager or async reads; every record and all four cells load at start.
- **Collision tool and stale check:** collision records are hand-written; no model to check against.
- **Tools:** only `trials/terrain_tool` (a separate executable, as PLAN says); no map editor, physics tool, dialogue editor; no commands but the game's script.
- **Playtesting:** no hot reload, no "play from here", no live link.
- **Visibility:** no LOD, no per-kind view distance, no occlusion culling (frustum only).
- **Audio, weather, factions, vehicles, third person, Metal, ray tracing, Linux, macOS.**
- **Replays:** no input log; a windowed session can't be re-run.
