# Slice conformance

How the vertical slice (`engine/slice` and the packages it builds on) holds to [../PLAN.md](../PLAN.md).
Audited 2026-11-29 against commit 49ac9577. Doc style: PLAN.md's.

- **Proof run tonight:** `bash engine/slice/tests/run_all.sh` (6 PASS, determinism 178 dump lines identical); `kotor/tools/ctxc check engine/slice` (no errors).
- **Status:** **holds**, **partly**, **violated**, **excluded: reason** (a reason the slice's docs name).
- Line numbers are at 49ac9577.

## Rules

| Rule (PLAN section) | Proven by | Status |
|---|---|---|
| Render never writes data (Core rule) | `view::build_frame` and `load_assets` take `world: game::World` without `mut` (view/view.ctx:37, view/assets.ctx); no file in render/ or render_vk/ names `data::`, `phys::`, `game::`; `trials/render_demo/build.ctx` builds render with neither data nor phys | **holds** |
| Logic never calls physics or render (Core rule, Scripting) | `trials/game_logic/build.ctx` builds slice/game with data, base and world only; grep: 0 uses | **holds** |
| Physics imports neither data nor render | `trials/box3d/build.ctx` builds phys with base and world only; grep: 0 uses | **holds** |
| One place joins physics and data | app/sync.ctx is the only writer across both. app/script.ctx:218 (`phys::cast_ray` steering `goto`) and app/trace.ctx:101 (`sync.shifts`) read both | **holds** |
| The layering is enforced where the game is built | slice/build.ctx:5-17 compiles every package into one program: a `phys::` call in game/ or a table write in view/ still builds. Only the trial builds catch it, and run_all.sh doesn't run them | **partly** |
| One writer while in physics (Physics and data) | Transform/Motion writers: sync.ctx:318 (teleport), :362-365 (write_back), :372-375 (character). Logic only removes rows on pickup (logic.ctx:152-157); reconcile drops the body before the step (sync.ctx:289-300) | **holds** |
| Requests applied before the next step | Teleport rows sync.ctx:313-341; Kinematic.target logic.ctx:256 → sync.ctx:266-273; Mover.wish/jump logic.ctx:58-61 → sync.ctx:261-265; script `teleport` runs one tick (script.ctx:478-480) | **holds** |
| Fixed step, render interpolates | 60 Hz accumulator, ≤ 5 ticks a frame (run.ctx:254), alpha = leftover / tick (run.ctx:264); positions blended through `delta_pos`/`offset_pos` (view.ctx:77, 87-89, 122-123, 159), rotations `nlerp` | **holds** |
| Data keeps the previous state | `World.prev` (game/world.ctx:22), copied at tick start (logic.ctx:32), reset on load (world.ctx:236); transient, never saved | **holds** |
| Player camera extrapolates | view/README.md:39: interpolated; the un-ticked mouse `Look` removes the latency that shows. DESIGN.md:56 still says it extrapolates | **excluded: reason** |
| No `f32` world coordinate (Positions) | `world::Pos` (world/pos.ctx:10) in every component, codec `pos = (cx, cy, x, y, z)`, `render::Camera/Instance/PointLight` (render.ctx:29, 56, 65), the phys API. `CELL_SIZE` arithmetic only at the seams (grep) | **holds** |
| Render: per-frame f64 cell offsets, GPU = local + cell | render_vk/frame.ctx:52-56, 230-233; shaders/common.slang:137. Shadow snapping uses an f64 world position on the CPU only (render_vk/shadow.ctx:70-72) | **holds** |
| Static instances never rewritten | Every static is pushed per frame (view.ctx:47) and every instance rewritten (frame.ctx:209-226). Reason: a property of the GPU-driven renderer (friction/render.md 9) | **excluded: reason** |
| Physics local frame; origin shift only between steps | phys.ctx:215-219; `shift_origin` phys.ctx:696-714 called at sync.ctx:351, before `phys::step` (sync.ctx:274); playthrough shifts both ways (ticks 889, 2635) | **holds** |
| Three layers (Data model) | content/defs (definitions), content/cells (placements), the delta (state); `World.base` vs `World.now` | **holds** |
| 64-bit IDs, two namespaces, saved counter | data/id.ctx:13, 28; delta header `runtime_ids` (state.ctx:179, 227). Authored IDs are hand-assigned ranges, not tool-issued; the docs disagree on terrain's range (content/world.rec:4, game/README.md:87 say `#a000`+; the records use `#7001`-`#7117`); sync.ctx:21 carves a third, physics-only range out of the authored space | **partly** |
| References are IDs, never pointers | Every reference is a `data::Id`, except `Talk.node`: an index into the dialogue's `nodes` (game/schema.ctx:42), saved as `node = N` (schema.ctx:210). IDs inside components aren't checked on load (data/README.md:168) | **partly** |
| Records are text | data/read.ctx, write.ctx; grammar in data/README.md | **holds** |
| One schema, two encodings | Text only; `dump` writes text from tables. Reason: time (data/README.md:166) | **excluded: reason** |
| Save = delta: whole component, runtime in full, tombstones | `data::diff_table`, `diff_tombstones` (game/state.ctx:178-203); data/delta_test.ctx; saveload.script | **holds** |
| No hidden state (Saves) | Physics origin cell, contact settle window, character's ground body live only in `app::Sync`. Two reproduced tonight (below) | **violated** |
| Versioning: schema stored, migrations | Header `schema`; another schema is refused (world.ctx:227). Reason: one schema version (game/README.md:121) | **excluded: reason** |
| A removed record is dropped and its ID logged | Dropped and counted (data `resolve_delta`); the shell prints the count, never the IDs (run.ctx:28, script.ctx:556-557) though `LoadReport.dropped_ids` has them | **partly** |
| Four uses of the delta | Save/load: saveload.script, playthrough.script:69-71. Playtest start and agent scenario: `--state tests/state_start.delta --script tests/state.script`. Hot reload: absent, unnamed | **partly** |
| Scripts hold no state between steps | `step_logic`/`react_to_physics` are functions of World + Input (logic.ctx:30, 67); quest rules state-based (logic.ctx:319-325); a dialogue is a `Talk` row | **holds** |
| Volume = shape + typed properties | world/volume.ctx:14, 20; all seven kinds parse. Interior, Trigger, Territory have effects; Audio, Weather, Hazard, Water have no reader | **holds** |
| Overlap: per type, innermost wins | volume.ctx:66-79 (smallest box wins; no priority field) | **holds** |
| Point query, spatial index; shapes other than boxes | Linear scan. Reason: three volumes (game/README.md:120) | **excluded: reason** |
| Portals, connectivity, leak check | Absent. Only "no portals yet" (view/interior.ctx:5, view/README.md:58): a deferral, no reason | **violated** |
| Activation: dormant → awake, one way, wake as data | `Dormant` tag; content/activation/wakes.rec; logic removes it only (logic.ctx:275-281); dormant skips logic, light, interaction (logic.ctx:106, 239); playthrough logs `woke #2242` | **holds** |
| Other wake triggers (quest stage, date, events) | Reason: one wake record (game/README.md:119) | **excluded: reason** |
| Waking reads the world as it is now | The follower starts from current Transforms (logic.ctx:241-256); nothing to catch up. No test stresses it | **holds** |
| Worldspace and cells in the data | `worldspace #1 valley` with `cells` (content/world.rec:6-9); only its title is read (game/defs.ctx:253). `world::Pos` has no worldspace: a second one has nowhere to live | **partly** |
| Interiors seamless | The mine is in the valley's worldspace, marked by an Interior volume | **holds** |
| Box3D behind the seam; nothing else calls `b3` | grep `b3::` outside engine/phys and trials/box3d: 0 | **holds** |
| Trial answers with numbers | phys/BOX3D_TRIAL.md, Verdicts: height field 9 ms / 329 KiB / 0.26 ms a tick; character course; shift 0.26 µs a body; ragdoll limits; car 41.3 m; determinism 1/4/8 workers | **holds** |
| Events written to data | Contact begins → `World.contacts` (sync.ctx:381-390), a transient list consumed in the same tick. No landing or hit events; moving bodies keep only their first shape (sync.ctx:211-212) | **partly** |
| Vulkan behind one seam | The slice names no `vk::`/`rvk::`; main takes `render::Gpu` (main.ctx:10) | **holds** |
| Slang shaders | engine/shaders/*.slang, slangc to SPIR-V (shaders/build.sh) | **holds** |
| Render pipeline, Lighting, Metal | Visibility buffer, meshlets, GPU culling, RT GI, clustered lights, TAA, CDLOD, Metal: reason time (DESIGN.md:80). Bindless, upscalers, Hillaire sky, clouds, froxel fog, 4 cascades (slice: 2), local-light shadows, the material library: unnamed | **partly** |
| Terrain: 257² at 0.5 m, 16-bit PNG, material map | slice/terrain/README.md, File formats; trials/terrain_view tests | **holds** |
| Physics field per cell matches render | Same `heights` array (sync.ctx:131-134); triangle diagonals may differ by cm (terrain/README.md, Decisions) | **holds** |
| Terrain holes; LOD, GPU grass, splatting | Reasons in terrain/README.md, File formats and Out of scope | **excluded: reason** |
| Terrain edit layer as records; brushes as commands | The valley is code (`build_valley`, trials/terrain_tool); no `terrain.raise/paint/query`; unnamed | **violated** |
| Content is data (Scripting) | No content name in code (grep `lantern`, `mara`, `sentinel`, `coin`, ...) except the window title (run.ctx:45). Quest (content/quests), dialogue, wake, bark are records. Tuning in code: step height, slope, acceleration (sync.ctx:33-35), terrain friction (sync.ctx:41-47), follower bob (logic.ctx:249-250), flicker inferred from a warm light colour (view.ctx:173), Interior mouth = local +X (interior.ctx:5) | **partly** |
| LLM access: headless, step, state, dump, PNG, structured output | `--headless --state --script --dump --shot`; script `step`, `load`, `dump`, `shot`, `expect`; trace lines name `#id name` (app/trace.ctx); run_all.sh runs them all headless, playthrough takes 7 shots | **holds** |
| No UI-only actions | F5, F9, F12 are the script's `save`, `load`, `shot` | **holds** |
| Determinism: same run twice | run_all.sh `determinism`: playthrough twice, dumps byte-identical | **holds** |
| Determinism: save → load → continue | Player exact; props within 0.17 mm / 7.4 mm (README, Save and load); bark lost after a load (below) | **partly** |
| Determinism across machines and workers | Not checked: 1 Box3D worker (sync.ctx:37); libm `sinf/cosf/acosf/fmodf` in the tick (logic.ctx:77, 90-91, 130, 250; phys/character.ctx:85); ctxlang FMA contraction (PLAN open question) | **partly** |
| Out of scope named, with a reason (Doc style) | Unnamed: hot reload, streaming, portals, leak check, terrain brushes and edit layer, bindless, upscalers, sky/clouds/fog models | **violated** |
| No "v1", "for now", "later" (DESIGN.md:104) | "yet" as deferral: view/interior.ctx:5, view/README.md:58; "later": friction/view.md:33. "Reason: time" 7 times (DESIGN.md:80, GAME.md:88, README.md:127-130, data/README.md:166) | **partly** |

Count: 29 holds, 12 partly, 4 violated, 7 excluded: reason.

## Violations and holes
Most serious first.

### 1. A load drops contact events for 30 ticks
- **Where:** sync.ctx:117 (`settle_until = tick + 30` on every build), :384 (begins dropped before it).
- **Why it matters:** hidden state that changes the game. A hit in the first 0.5 s after a load gives no bark, no Toast, no Cooldown; the run that didn't load does. Reproduced:
  ```
  step 30 / teleport 0 0 33.8 31 ground / look 90 -10 / step 30 / hold shift / hold w / step 90
  release w / release shift / step 40 / save S / step 80 / mark / load S / step 80
  expect matches_mark 0.05 0.0   -> fails: Toast/Cooldown differ; the tick-210 bark never fires
  ```
- **Smallest fix:** drop only the begins of the first step after a build (the pairs already touching), not every begin for 30 ticks. Better: report approach speed with the begin (friction/shell.md 3).

### 2. The physics origin cell is not in the data
- **Where:** sync.ctx:72, :103 (`find_player_cell`: a load puts the origin at the player's cell); the running origin lives only in `sync.pw.origin_cx/cy` (phys.ctx:148).
- **Why it matters:** with 16 m hysteresis the running origin can be the neighbour cell. A load then moves it: float rounding differs, and the shift (an event in the trace) happens at a different tick or not at all. The tests never hit it: every save in them is taken where origin = player's cell. Reproduced:
  ```
  step 30 / teleport -1 0 120 30 ground / look 180 0 / step 30 / save S
  hold w / step 150 / release w / step 30 / mark / load S / hold w / step 150 / release w / step 30
  expect matches_mark 0.0 0.0   -> fails: coin_3 0.165 mm; "origin (0, 0) -> (-1, 0)" logged only without the load
  ```
- **Smallest fix:** an `Origin { cx, cy }` component on the session, written by the sync beside `shift_origin` (sync.ctx:351), read by `new_sync`/`rebuild_sync` instead of `find_player_cell`.

### 3. The game's build doesn't enforce the layers
- **Where:** slice/build.ctx:5-17; tests/run_all.sh.
- **Why it matters:** the core rule holds today only because nobody broke it. The proofs are the trial builds (game_logic without phys/render, box3d without data, render_demo without data/phys, view_demo without phys), and nothing runs them.
- **Smallest fix:** run_all.sh runs `ctxc check` on engine/trials/game_logic, box3d, render_demo and view_demo first.

### 4. `Talk.node` is an index into a record's list
- **Where:** game/schema.ctx:42, :210; game/README.md, Decisions ("indexed in Talk").
- **Why it matters:** a save taken mid-dialogue points at a position, not a node. Insert a node in `dialogue/mara.rec` and the save resumes on the wrong line: the exact case "authored fixes reach existing saves" is for.
- **Smallest fix:** store a stable key (the node name's 64-bit hash, or an ID per node) and resolve it at load; an unknown key ends the talk.

### 5. Transcendental libm calls in the tick
- **Where:** logic.ctx:77, 90-91, 97-98, 130, 250; phys/character.ctx:85 (`engine/base/math.ctx` binds libm).
- **Why it matters:** PLAN wants the same result on every platform. terrain/README.md avoids libm for exactly this reason; the tick doesn't. Unchecked on any other machine.
- **Smallest fix:** deterministic polynomial `sin/cos/acos/atan2/fmod` in engine/base/math.ctx (terrain already has a polynomial cosine), used by game/ and phys/character.ctx.

### 6. The character's ground body is not in the data
- **Where:** phys/character.ctx:29-31 (`ground_id`, `ground_normal`); `reset_character` leaves them default (sync.ctx:240-247).
- **Why it matters:** saved while standing on a moving body (a crate, the sentinel), a load loses one tick of carry (character.ctx:121-127).
- **Smallest fix:** `Mover.ground: data::Id`, written by `write_character`, read by `reset_character`.

### 7. Dropped IDs are counted, not named
- **Where:** run.ctx:28, script.ctx:556-557.
- **Why it matters:** PLAN (Versioning) and LLM access want the ID in the log; `LoadReport.dropped_ids` (game/world.ctx) holds the first 8 and nobody prints them.
- **Smallest fix:** print `report.dropped_ids[..min(dropped, 8)]` in both lines.

### 8. Moving bodies silently keep one shape
- **Where:** sync.ctx:211-212, :284.
- **Why it matters:** a compound dynamic collision record (PLAN, Collision) loses its other shapes with no error. Latent: every moving record has one shape today.
- **Smallest fix:** `add_moving` returns an error when `col.shapes.len > 1`; the real fix is offset shapes in `phys::BodyDef` (friction/shell.md 1).

### 9. A third ID namespace inside the authored one
- **Where:** sync.ctx:21 (`STATIC_ID_BASE = 0x4000_0000_0000_0000`).
- **Why it matters:** physics-only IDs for round statics sit in the authored range; `data` doesn't reserve it. Never reaches data (filtered at sync.ctx:358, 385-386), but PLAN has two namespaces.
- **Smallest fix:** `phys::add_static_shape` for any shape (friction/shell.md 2); the fake IDs go.

### 10. Unnamed exclusions and deferral wording
- **Where:** see the last two table rows.
- **Why it matters:** the docs say what the slice proves; an unnamed gap reads as done or as forgotten.
- **Smallest fix:** one list in README.md, Out of scope, each with its reason; "no portals yet" becomes "Portals: excluded. Reason: ...".

### 11. Docs that disagree with the code
- DESIGN.md:56 says the camera extrapolates; view.ctx:73-84 interpolates (view/README.md:39 is right).
- content/world.rec:4 and game/README.md:87 give terrain `#a000`+; terrain uses `#7001`-`#7117`.
- STATUS.md:9-14, 23-25 still list the shell and view as in progress.
- README.md, Architecture: "sync.ctx: the only code that touches both phys and game tables": true for writes; script.ctx and trace.ctx read both.
- Window title `"The Lost Lantern"` is code (run.ctx:45), not the worldspace or a record.

## Where PLAN.md was wrong or underspecified
What the slice had to decide. Source in brackets.

- **Box3D is Y up.** Height fields have no axis option; a rotated field misses rays. phys permutes axes at the seam, exact. [friction/box3d.md 1]
- **Height-field maps are per grid cell.** Box3D takes one byte per square (256²), 0xFF is a hole, at most 255 materials; render wants per sample. The slice stores per sample, physics takes the square's south-west sample. [box3d.md 2, terrain.md 5]
- **One field per cell bumps at borders.** Needs a local Box3D patch (carried) or one field per resident block. PLAN has to pick. [box3d.md 3]
- **Box3D has no origin shift.** Shift = move every body (0.26 µs a body); it changes float rounding, so a shifted run is not the unshifted one. [BOX3D_TRIAL.md, Origin shift]
- **Where the origin lives.** PLAN says "shifts rarely (e.g. every 2 km)" but not that the origin is state. The slice shifts per cell with 16 m hysteresis and keeps the origin outside the data (hole 2). [shell.md 10; this audit]
- **Save/load exactness.** PLAN doesn't say whether load + continue must equal continue. Box3D's contact cache, sleep state and timers can't be saved; props come back within mm. [README.md, Save and load]
- **A rebuilt physics world begins every resting contact,** with the stack's weight as impulse. "Events are written to data" needs approach speed, or a rule for rebuilt worlds. [shell.md 3]
- **"Enters a trigger" is state.** Occupancy per property kind must be a component, or a load inside a trigger re-fires. [game.md 5]
- **Components hold IDs, numbers, enums.** `==` decides "changed" for saves, so no text in components; toasts name message records. [game.md 6, data/README.md]
- **Parts of a record have no IDs.** Dialogue nodes, quest stages and rules are list elements; "references are IDs" says nothing about referring to one. The slice used an index (hole 4). [game.md 7; this audit]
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
