# Slice conformance

How the vertical slice (`engine/slice` and the packages it builds on) holds to [../PLAN.md](../PLAN.md).
Audited 2026-11-29 against 49ac9577; re-verified the same night against a7e50151 and ef283abb; the render sections (Platforms, Rendering, Render pipeline, Lighting, Visibility, Terrain, Animation, Assets, File formats) re-audited against c3843352 (render steps 0-8). Doc style: PLAN.md's.

- **Proof run at ef283abb:** all PASS, exit 0: 5 layer builds, 8 scripts, stale, determinism (186 lines), windowed playthrough (dump equals headless), smoothness (8 of 8 measures with no uneven frame). **At a7e50151:** `bash engine/slice/tests/run_all.sh`: 5 layer builds, 8 scripts (soak included), determinism (186 dump lines identical) and the windowed playthrough (its dump equals the headless one's), all PASS, exit 0.
- **Status:** **holds**, **partly**, **violated**, **excluded: reason** (a reason the slice's docs name).
- Line numbers are at c3843352 in rows marked ‡, at a7e50151 in rows marked †, at 49ac9577 elsewhere (those files' lines moved little or not at all).
- **One renderer:** the visibility buffer, the plan's pipeline (render_vk/PIPELINE.md). The forward renderer that stood beside it as the reference is removed (Since the audit, the forward renderer's removal); sections dated before that name the two paths as they were then.

## Since the audit
a7e50151 (2026-11-29, 03:14) worked through the holes. Each was re-checked by reading the code and running the tests; holes 1 and 2 also by re-running the audit's two probes (below), which now pass.

| Hole | Now |
|---|---|
| 1. Contacts dropped 30 ticks after a load | **fixed:** only the first step after a build drops its begins (`Sync.fresh`, sync.ctx:64, 136, 402-404). `tests/bark_after_load.script`; the audit's probe: the tick-210 bark fires with and without the load, other tables equal |
| 2. Origin cell not in the data | **fixed:** `Origin { cx, cy }` on the session (schema.ctx:109), written at build and each shift (sync.ctx:123-127, called at 91, 112, 372), read on build (sync.ctx:116-121). `saveload.script` part 3 (`expect origin`, `matches_mark 0.001`); the audit's probe: the shift at tick 171 happens in both runs |
| 3. Layers not enforced by the build | **fixed:** run_all.sh:19-27 checks game_logic, data_demo, box3d, render_demo and view_demo first; 5/5 PASS |
| 4. `Talk.node` an index | **fixed:** FNV-1a key of the node's name (schema.ctx:73, 115), found by key (logic.ctx:196), two names with one key a load error (defs.ctx:493); schema 2. game/save_test.ctx:144. New hole 12 follows from the schema bump |
| 5. libm in the tick | **still open** in code; now named: README.md:164 (Out of scope, cross-platform determinism). The table row becomes **excluded: reason** |
| 6. Ground body not in the data | **fixed in code, untested:** `Mover.ground` (schema.ctx:40), written at sync.ctx:396, read at :265. No test saves while riding a moving body |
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
| 12. Schema 2 refuses schema-1 saves | **fixed:** `migrate_delta` / `migrate_1_to_2` (game/world.ctx:259-285), run after `resolve_delta` (:301-302): Talk's index → its node's key, an index past the list → an unused key (the talk ends). `save_test.ctx:172`. Docs updated (game/README.md:120, data/README.md:167) |
| 13. F9 writes data outside a tick | **fixed:** `quick_save`/`quick_load` return a message ID (run.ctx) that becomes the next tick's `Input.notice`; game logic shows it (logic.ctx:44). The World stays the save until that tick; "Loaded." then replaces a toast the save held, a stated decision (README.md:171) |

New in ef283abb, judged:
- **No hidden game state in the changed loop or `app/frames.ctx`.** frames.ctx reads the World and writes only the `--frame-trace` file and a script's `frames` measures. The loop's new locals (`resync`, `focused`, `carry`, run.ctx:219-238) and `Sync.builds` (sync.ctx:69) are frame timing; the mouse look advanced on the game clock reaches the data only as the next tick's `yaw_delta`/`pitch_delta`, clamped to what the tick would keep (`clamp_look_pitch`). The windowed playthrough's dump still equals the headless one.
- **Still open:** hole 5 (libm in the tick) and 9 (synthetic static IDs) in code, both named; unnamed: 4 sun cascades (slice: 2), local-light shadows, the material library, the terrain edit layer as records; "later" in friction/view.md:33.

The render work (render steps 0-8, up to c3843352) built PLAN's pipeline behind the render seam as a second path. Re-audited by reading the code (`render_vk/vis/`, `shaders/vis/`, `slice/view/`) and the pipeline's docs; the tests were not re-run for this audit: every number below is RENDER_STATUS.md's or PIPELINE.md's.

| Was | Now |
|---|---|
| Static instances rewritten every frame (excluded) | **visibility path holds:** `set_static_instances` once (view/assets.ctx:155), GPU rows written once (render_vk/vis/scene.ctx:273-289); the forward path still rewrites them (frame.ctx:275-278) |
| Render pipeline, Lighting, Metal (one row, partly) | split into one row per PLAN rule (Rules, ‡): the visibility buffer, material library, deferred lighting, clustered lights, GI, RT shadows, Hillaire sky, forward+ glass and the viewmodel rule hold on the visibility path; TAA and the upscaler are in progress (render step 6); Metal stays excluded |
| Unnamed: 4 cascades, local-light shadows, the material library | **named:** cascades excluded on the visibility path (PIPELINE.md:89); point lights shadowed by budgeted rays (PIPELINE.md:138); the material library built (PIPELINE.md:79). The forward path keeps 2 cascades and unshadowed point lights (README.md, Out of scope) |
| Terrain splatting excluded | **holds on the visibility path** with the models: index map, height blending, triplanar, anti-tiling, macro UVs (PIPELINE.md, Terrain) |
| No GLB, KTX2, derived data (Not touched) | GLB subset loader (engine/gltf), 18 Blender models (assets_src), KTX2 BC7/BC5 written by texture_tool's cache (Rules, ‡) |
| Visibility: frustum only | **GPU two-phase occlusion culling** on the visibility path; the forward path stays frustum-only |

New, judged:
- **The core rule holds across the new packages:** no file in render/ or render_vk/ names `data::`, `phys::`, `game::` or `gltf::` (grep); `view` joins gltf and render (PIPELINE.md, Seam rules). RENDER_STATUS.md, steps 2, 3b, 7b: the visibility path's dumps equal the forward path's (rendering never changes simulation).
- **New unnamed exclusions** (hole 14): mesh LOD, impostors and per-kind view distance; contact shadows; impostor forests; release archives and the release GLB extensions' writer.
- **Render docs that disagree with the code** (hole 15).

f85ab895 and ea774bbc (2026-11-29) removed the forward renderer: the game and the trials draw with the visibility pipeline only (`--renderer`, `--primitives`, `--shadows atlas` and render_demo's `--interior` gone), then the forward backend, its shaders, the shadow atlas and the forward-only seam items (`render::Path`, `Config.path`, `Frame.sky`, `Frame.ambient`, `Frame.interior`, `PointLight.fill`, `Sun.shadow_distance`) were deleted. The tests that compared with forward have the renderer's own references, each with a control that must fail (README.md, Tests): the playthrough's dump against a run with no renderer, its shots and sun_shadow views against stored goldens, the sun shadows against an analytic picture. Suite at f85ab895: 59 PASS; the ten headless dumps byte-identical to before. Re-judged by reading the diffs and run_all.sh, not by re-auditing every row.

| Was | Now |
|---|---|
| Static instances: the visibility path holds, the forward path rewrites every row (partly) | **holds:** the one renderer writes them once |
| Rows naming a forward-path gap (CPU frustum culling, the 8 nearest unshadowed lights, 2 cascades, a gradient sky, vertex colours, the interior stand-ins) | the gap is gone with the path; each row states what the renderer does |
| Hole 15, view/README.md's forward-only Interior ambient lines | **fixed** by f85ab895: the view feeds no ambient, Interior volumes lose `ambient`, view/README.md states the interior exposure it keeps and why |
| Headless shots without ray tracing (the forward path drew them) | a headless shot needs the renderer's GPU (ray queries, acceleration structures, mesh shaders: render/README.md, Device); a headless run without a shot still creates no renderer (README.md, Command line) |

d5b73367 and 1c517764 (2026-11-29) declare components once (PLAN.md, Data model; FRICTION.md 8): a struct marked `#data::component{ kind }` is the whole declaration, and `engine/data_gen` generates its codec, its table and every per-state function at build time; saves carry a layout hash per component they set, and a changed layout calls a generated migration stub that refuses by name. `schema.ctx` 427 → 199 lines, `state.ctx` 263 → 26, `world.ctx` 320 → 319. The ten headless dumps are byte-identical to the previous exe's; the saveload script's saves equal its saves but for their `layout` lines; saves and deltas from before load to identical dumps in both exes; `SCHEMA` stays 2. Suite: `run_all.sh` 61 PASS and 1 FAIL, "data tests" (80 of 81 pass; the one failure is 42966794's unnamed `cabin.glb`, FRICTION.md 284, from before this change). Judged by running, not by re-auditing every row; the line references in the rows it touched are updated.

## Rules

| Rule (PLAN section) | Proven by | Status |
|---|---|---|
| Render never writes data (Core rule) | `view::build_frame` and `load_assets` take `world: game::World` without `mut` (view/view.ctx:37, view/assets.ctx); no file in render/ or render_vk/ (vis/ included, at c3843352) names `data::`, `phys::`, `game::` or `gltf::`; `trials/render_demo/build.ctx` builds render with neither data nor phys | **holds** |
| Logic never calls physics or render (Core rule, Scripting) | `trials/game_logic/build.ctx` builds slice/game with data, base and world only; grep: 0 uses | **holds** |
| Physics imports neither data nor render | `trials/box3d/build.ctx` builds phys with base and world only; grep: 0 uses | **holds** |
| One place joins physics and data † | app/sync.ctx is the only writer across both. app/steer.ctx:46 (`phys::cast_ray` steering `goto`) and app/trace.ctx:101 (`sync.shifts`) read both | **holds** |
| The layering is enforced where the game is built † | slice/build.ctx joins every package; run_all.sh:19-27 checks the five trial builds that leave the forbidden ones out (5/5 PASS) | **holds** |
| One writer while in physics (Physics and data) † | Transform/Motion writers: `apply_teleports` (sync.ctx:332), `write_back` (:376), `write_character` (:390). Logic only removes rows on pickup (logic.ctx); `reconcile_bodies` (sync.ctx:308) drops the body before the step | **holds** |
| Requests applied before the next step | Teleport rows sync.ctx:313-341; Kinematic.target logic.ctx:256 → sync.ctx:266-273; Mover.wish/jump logic.ctx:58-61 → sync.ctx:261-265; script `teleport` runs one tick | **holds** |
| Fixed step, render interpolates | 60 Hz accumulator, ≤ 5 ticks a frame, alpha = leftover / tick (run.ctx, `run_window`); positions blended through `delta_pos`/`offset_pos` (view.ctx:77, 87-89, 122-123, 159), rotations `nlerp` | **holds** |
| Data keeps the previous state | `World.prev` (game/world.ctx:22), copied at tick start (logic.ctx:32), reset on load (world.ctx:311); transient, never saved | **holds** |
| Player camera extrapolates † | DESIGN.md:56-57 and view/README.md:40: excluded, reason time; whether the one-tick delay shows is unjudged | **excluded: reason** |
| No `f32` world coordinate (Positions) | `world::Pos` (world/pos.ctx:10) in every component, codec `pos = (cx, cy, x, y, z)`, `render::Camera/Instance/PointLight` (render/render.ctx), the phys API. `CELL_SIZE` arithmetic only at the seams (grep) | **holds** |
| Render: per-frame f64 cell offsets, GPU = local + cell ‡ | `cell_offset` (render_vk/frame.ctx), shaders/common.slang. The RT scene's rows are (cell − anchor) × 128 m + local, in f64, rounded once (PIPELINE.md:133); GI keys a point by its 128 m cell and cell-local position, clipmap probes by global index computed in f64 (PIPELINE.md:213) | **holds** |
| Static instances never rewritten ‡ | The view hands the statics once (view/assets.ctx, `set_static_instances`), their GPU rows are written once (render_vk/vis/scene.ctx), the `tables` pass copies only the frame's rows (vis.ctx); the TLAS rewrites the statics' rows only when its anchor cell changes (PIPELINE.md, RT scene). The forward path, which rewrote every row per frame, is removed | **holds** |
| Physics local frame; origin shift only between steps † | phys.ctx:215-219; `shift_origin` phys.ctx:696-714 called in `follow_player` (sync.ctx:364), before `phys::step` (sync.ctx:293); playthrough shifts both ways | **holds** |
| Three layers (Data model) | content/defs (definitions), content/cells (placements), the delta (state); `World.base` vs `World.now` | **holds** |
| Components are declared once (Data model) | `#data::component` on each struct (game/schema.ctx); `engine/data_gen`, run by the build programs, writes each codec, the State's tables and new/free/copy/equal/destroy/diff/apply/dump/load-rows into a generated file (`ctxc where engine/slice game::State`); a layout hash per component in saves and a generated migration stub. run_all.sh, each with a control: `component probe` (a throwaway component is one struct and one attribute; unmarked, its round trip fails), `generator refusals` (7 bad declarations refused, the good one builds), `tables listed once` (20 marks, 20 diff/apply/dump lines each, none by hand; the old state.ctx has 20). By hand, with reasons (game/README.md): the Volume codec, `fill_state`'s placements, volumes and followers | **holds** |
| 64-bit IDs, two namespaces, saved counter † | data/id.ctx:13, 28; delta header `runtime_ids`. Authored IDs are hand-assigned ranges, not tool-issued; ranges agree now (game `#1`-`#6fff`, terrain `#7000`-`#7fff`: world.rec:4, game/README.md:88); sync.ctx:24 still carves a third, physics-only range out of the authored space, named (README.md:146) | **partly** |
| References are IDs, never pointers † | Every reference is a `data::Id`; a dialogue node is a stable key of its name (schema.ctx:73, 115). IDs inside components aren't checked on load: excluded, reason (data/README.md:168) | **holds** |
| Records are text ‡ | data/read.ctx, write.ctx; grammar in data/README.md. The render work added three kinds, all text: `mesh`'s `model`, `glow`, `face`, `socket`; `material` (content/defs/materials.rec); `terrain_layer` (content/terrain/layers.rec, #7040-#7044) (game/README.md:107-113); round-tripped through text by `looks_test.ctx`. Definitions only: dumps and saves are unchanged (game/README.md:144) | **holds** |
| One schema, two encodings | Text only; `dump` writes text from tables. Reason: time (data/README.md:166) | **excluded: reason** |
| Save = delta: whole component, runtime in full, tombstones | `data::diff_table`, `diff_tombstones`, called by the generated `diff_state` (game/README.md, Components are declared once); data/delta_test.ctx; saveload.script | **holds** |
| No hidden state (Saves) † | Origin (schema.ctx:109), `Mover.ground` (schema.ctx:40) are components; contact filtering is derived (sync.ctx:402-404). `bark_after_load.script`, `saveload.script` part 3. Outside the data by design: Box3D's contact cache, sleep state, timers (README.md, Save and load) | **holds** |
| Versioning: schema stored, migrations † | Header `schema`; SCHEMA = 2 (state.ctx:13); schema 1 migrated by `migrate_1_to_2` (game/world.ctx:259-303), tested by save_test.ctx:172. Per component: a save carries the layout (fields and hash) of each kind it sets; a load whose layout differs calls that kind's migration, by default a generated stub that refuses naming the component and the field (save_test.ctx:290; data/README.md, Layouts) | **holds** |
| A removed record is dropped and its ID logged † | `print_dropped` names up to 8 IDs (script.ctx; run.ctx:34); `tests/stale.script` + `stale.delta` (run_all.sh:60-62) | **holds** |
| Save/load, playtest start state, agent scenario | Save/load: saveload.script, bark_after_load.script, playthrough.script. Start state and scenario: `--state tests/state_start.delta --script tests/state.script` | **holds** |
| Hot reload † | README.md:153: time; records load once at start | **excluded: reason** |
| Scripts hold no state between steps | `step_logic`/`react_to_physics` are functions of World + Input (logic.ctx:30, 67); quest rules state-based; a dialogue is a `Talk` row | **holds** |
| Volume = shape + typed properties | world/volume.ctx:14, 20; all seven kinds parse. Interior, Trigger, Territory have effects; Audio, Weather, Hazard, Water have no reader | **holds** |
| Overlap: per type, innermost wins | volume.ctx:66-79 (smallest box wins; no priority field) | **holds** |
| Point query, spatial index; shapes other than boxes | Linear scan. Reason: four volumes (game/README.md, Excluded). Shapes: a box, or a box cut by up to 4 planes (convex: the cabin's roof; world/volume.ctx); compound excluded, no volume needs it | **holds** (shapes); **excluded: reason** (index, compound) |
| Portals, connectivity, leak check † | Portals are records on the volumes (`portals`: the mine's mouth, the cabin's door and windows; world::Portal); they drive GI's hand-over (PIPELINE.md, GI), the closed-portal ray block, and the view's interior exposure (view/README.md). Sound and AI connectivity: nothing in the slice uses them. The leak check: excluded, the render slice stopped before it (README.md, Out of scope) | **partly** |
| Activation: dormant → awake, one way, wake as data | `Dormant` tag; content/activation/wakes.rec; logic removes it only (logic.ctx, `update_occupancy`); dormant skips logic, light, interaction; playthrough logs `woke #2242` | **holds** |
| Other wake triggers (quest stage, date, events) | Reason: one wake record (game/README.md:119) | **excluded: reason** |
| Waking reads the world as it is now | The follower starts from current Transforms (logic.ctx, `drive_followers`); nothing to catch up. No test stresses it | **holds** |
| Worldspace and cells in the data | `worldspace #1 valley` with `cells` (content/world.rec); only its title is read (game/defs.ctx). `world::Pos` has no worldspace: a second one has nowhere to live | **partly** |
| Interiors seamless | The mine is in the valley's worldspace, marked by an Interior volume | **holds** |
| Box3D behind the seam; nothing else calls `b3` | grep `b3::` outside engine/phys and trials/box3d: 0 | **holds** |
| Trial answers with numbers | phys/BOX3D_TRIAL.md, Verdicts: height field 9 ms / 329 KiB / 0.26 ms a tick; character course; shift 0.26 µs a body; ragdoll limits; car 41.3 m; determinism 1/4/8 workers | **holds** |
| Events written to data † | Contact begins → `World.contacts`, a transient list consumed in the same tick; the first step after a build drops its begins, a genuinely new one in that step too (sync.ctx:402-404). No landing or hit events. Compound moving bodies are a load error (sync.ctx:230) | **partly** |
| Vulkan behind one seam | The slice names no `vk::`/`rvk::`; main takes `render::Gpu` | **holds** |
| Slang shaders ‡ | engine/shaders/*.slang (common.slang, the tonemap, the HUD) and shaders/vis/*.slang (the pipeline), slangc to SPIR-V (shaders/build.sh). Slang's MSL output is never exercised (no Metal backend, next row) | **holds** |
| Metal backend; Linux, macOS; one path for Vulkan and Metal (Platforms, Rendering) ‡ | No Metal backend, no Objective-C runtime calls; built and run on Windows only. Reason: time (DESIGN.md, Render seam) | **excluded: reason** |
| Ray tracing required (Platforms) ‡ | The device must have ray queries, acceleration structures and mesh shaders: no such GPU fails `create` with `no_suitable_gpu` or `device_lacks` (render_vk/device.ctx; render/README.md, Device); headless shots too. Used for sun and point-light shadows, GI, reflections (PIPELINE.md, RT scene, GI) | **holds** |
| GPU-driven: bindless, indirect draws, the GPU decides what is drawn (Rendering) ‡ | One bindless descriptor set for every pass, a runtime array of 4096 textures (PIPELINE.md:30-42); task + mesh shaders, `vkCmdDrawMeshTasksIndirectEXT` with counts written by the cull shaders (PIPELINE.md:58) | **holds** |
| Visibility buffer → thin G-buffer → deferred lighting; RT hit shading (Render pipeline table) ‡ | The renderer: meshlets into a 32-bit ID + depth target (static, foliage, terrain, viewmodel; actors are rigid models) (PIPELINE.md:51); compute material resolve into a 24-byte G-buffer with motion vectors and emissive (PIPELINE.md:63-75); compute deferred lighting with the clustered grid, RT shadows and the screen-probe GI (PIPELINE.md:75); RT hits through `evaluate_material_coarse` (PIPELINE.md:79, 245) | **holds** |
| Excluded parts of the pipeline table ‡ | Each with its reason: tiles sorted by shading model (measured: classification could save 0.01 ms, less than it costs: PIPELINE.md:77, 325); decals (GAME.md has none: PIPELINE.md:78); skin SSS post pass (one character, daylight, conversation distance: :79); hair and eye models (no asset: :88); particles and water (GAME.md has neither: :105); refraction, OIT (:105) | **excluded: reason** |
| One material library; materials are data; explicit gradients; replayable vertices ‡ | `shaders/vis/material.slang` called by the resolve, the transparent pass and RT hits (PIPELINE.md:79); `render::Material` rows from material records (view/README.md, Materials); five shading models (PIPELINE.md:87); `SampleGrad` with the resolve's analytic gradients, checked against the analytic mip: mean error 0.009 levels (RENDER_STATUS.md, 3a); `deform_vertex` pure, foliage wind replayed by the resolve (PIPELINE.md:80). Terrain morph and grass don't exist (Terrain rows) | **holds** |
| AA = TAA/upscalers only, no MSAA, transparents write a reactive mask ‡ | No MSAA; TAA: 8-phase jitter taken out of the motion vectors, history clipped in YCoCg, the reactive mask from the transparent pass, RCAS sharpen (PIPELINE.md, TAA): 0.38 to 0.85 % of pixels more than 8 off a 64-sample reference against 1.45 to 3.09 % without (RENDER_STATUS.md, 6). The sun disc is jittered under it; point-light and GI probe-placement jitter were tried and left out (PIPELINE.md, TAA). **The upscaler (FSR, or our own temporal upscaling) is not built: the user stopped the slice at this step** (README.md, Out of scope) | **partly:** TAA holds; no upscaler |
| Viewmodel: same visibility buffer, flagged, own FOV, one warp in every pass, hidden body in the RT scene ‡ | The renderer: `warp_view` in the cull, ID pass, resolve, motion vectors and transparents (PIPELINE.md:111-113); the hidden body is SHADOW \| BOUNCE in the TLAS (:116). RENDER_STATUS.md, 3c: 0.623 % of the screen in the open and against walls; the body's shadow on the ground | **holds** |
| Culling: the ID pass is phase two; its depth feeds the pyramid and GI ‡ | The renderer: phase 1 against last frame's pyramid, phase 2 against phase 1's (PIPELINE.md:56-58); the second pyramid is kept for the next frame and the GI passes (:63) | **holds** |
| Clustered light grid for screen shading and GI ray hits (Lighting) ‡ | The renderer: one world-space grid, `find_lights` for lighting, forward+ and RT hits (PIPELINE.md:81); built on the CPU, reason measured (0.028 ms for the slice's 7 lights; a compute build pays off at thousands: :82) | **holds** |
| GI: probe clipmaps, hashed radiance cache keyed by cell, screen probes, no bake ‡ | The renderer: 4 cascades of 32 × 32 × 16 probes (irradiance + depth moments, relocated out of walls), a 262 144-slot cache keyed by the 128 m cell, screen probes for the final gather; traced every frame (PIPELINE.md, GI). GI 0.52 / 0.58 ms at 1280x720 / 2560x1440 (PIPELINE.md:284), under PLAN's 2-3 ms. RENDER_STATUS.md, 5: furnace 0.6 % off, no drift over 600 frames | **holds** |
| Interiors: own probe volume, sun through openings, closed door in the RT scene ‡ | The renderer: each `Frame.interiors` box its own probe grid; a point inside takes its probes only (PIPELINE.md:250-254). RENDER_STATUS.md, 5: a sealed room in sun 0 inside against 0.82 outside. No door closes in GAME.md (the cabin's is an opening, GAME.md:26): toggling is never exercised. The view's interior factor only raises the exposure, a look decision (view/README.md) | **holds** |
| Specular: SSR, then a ray into the radiance cache ‡ | The renderer: one reflection ray below 0.4 roughness, its hit from the cache, a miss the sky (PIPELINE.md:259). SSR excluded: the ray is exact and has no screen edge; measured 0.11 ms for 282 000 rays (PIPELINE.md:259) | **holds** |
| Sun: 4 cascades, terrain heightfield shadows, contact shadows; local lights: budgeted shadow atlas ‡ | The renderer: one ray per pixel toward the sun to the far plane, terrain a mesh in the RT scene (PIPELINE.md:137); cascades excluded: the RT scene holds the whole 256 m world (:90); point lights: the 4 most important per pixel trace a ray (`RT_LIGHT_SHADOW_BUDGET`, vis.ctx:85; PIPELINE.md:138): the budget kept, the atlas replaced by rays. Contact shadows: none, unnamed (hole 14) | **partly** |
| Sky: Hillaire 2020; feeds GI miss rays ‡ | The renderer: four LUTs, aerial perspective, SH sky light, ported from the MIT reference (PIPELINE.md, Sky; third_party/VERSIONS.md); `sample_sky` for GI misses (:191). RENDER_STATUS.md, 7a: zenith transmittance within 0.04 % of the closed form | **holds** |
| Clouds, froxel fog, weather; terrain in GI beyond the probes ‡ | Clouds, cloud shadows, froxel fog lit by local lights, weather: "not in this slice's step list" (PIPELINE.md:199). Far rays on the heightmap's mips and terrain AO: the whole terrain is in the RT scene and cascade 3 covers the valley (:289). Near terrain is its full-resolution mesh in the RT scene, not a coarse BLAS | **excluded: reason** |
| RT scene: BLASes at stream-in under a frame budget; skinned refit; foliage proxies ‡ | The renderer: a BLAS per mesh queued at `upload_mesh`, built up to 131 072 triangles a frame, compacted (64 % given back); the TLAS per frame, refit when only transforms moved (PIPELINE.md:123-131). RENDER_STATUS.md, 4: RT depth equals raster depth on 100.000 % of compared pixels. Skinned refit excluded: no skinned actor (:144). Foliage: its rest pose, not swaying (:136; PLAN's proxies), as non-opaque geometry so the alpha test runs (:125) | **holds** |
| GPU occlusion culling (Visibility) ‡ | The renderer: two-phase, occluder depth first (terrain and big models flagged `occluder`: view/assets.ctx:134, 202), instances then meshlets tested against the depth pyramid (PIPELINE.md:54-58, 87). RENDER_STATUS.md, 2: views pixel-identical with and without `--no-occlusion`; inside the mine 318 meshlets drawn against 3366 | **holds** |
| LOD chain (full → simplified → impostor → not drawn); max view distance per kind ‡ | None: every mesh draws at full detail to one far plane (view/view.ctx:19, 1600 m). meshopt's `simplify` is bound and tested (meshopt/README.md, trials/meshlets) and unused; the task shader is "where LOD selection goes" (PIPELINE.md:58). Terrain's CDLOD is excluded with a reason (next rows); mesh LOD, impostors and per-kind distances have none (hole 14) | **partly** |
| Terrain: 257² at 0.5 m, 16-bit PNG, material map | slice/terrain/README.md, File formats; trials/terrain_view tests | **holds** |
| Physics field per cell matches render | Same `heights` array (sync.ctx, `fill_physics`); triangle diagonals may differ by cm (terrain/README.md, Decisions) | **holds** |
| Terrain materials: two IDs + weight, height blending, triplanar on steep slopes, anti-tiling, macro UVs ‡ | The renderer: a 261² index map per cell (materials + blend PNGs, terrain/README.md:21-23), the `terrain` model in the one library (PIPELINE.md, Terrain); layers as records (`terrain_layer`). RENDER_STATUS.md, 7b: no seam at a cell border, no texel stairs. Far colour and normal as derived data excluded: a 256 m world (PIPELINE.md:322) | **holds** |
| Terrain draws first into depth as the main occluder ‡ | The renderer: cell instances flagged `occluder` (view/assets.ctx:134), drawn first in phase 1 (PIPELINE.md:86) | **holds** |
| Terrain holes, CDLOD, far LOD levels, GPU grass, runtime virtual texturing ‡ | Holes: the mine is a kit in a cutting (terrain/README.md:24). CDLOD: four cells within 256 m, each one full mesh, meshlet-culled (PIPELINE.md:318). GPU grass: "not in this slice's step list" (:322). RVT: PLAN excludes it | **excluded: reason** |
| Vegetation: density rules per cell, overrides, physics sees them, impostors; foliage never an occluder ‡ | Rules per cell with `exclude` and `avoid` (terrain/README.md:25), expanded at load (:86); physics builds their collision. Scatter instances are not flagged `occluder` (view/assets.ctx:144-149), but phase 1's depth, pines included, builds the pyramid. No impostors or far forest cards, unnamed (hole 14) | **partly** |
| Skinning pass, vertex animation textures (Animation) ‡ | None: no skeleton or clip; engine/gltf refuses skins, morph targets and joints (`no_animation_runtime`, gltf/mesh.ctx:155-202). Reason: no animated characters (README.md, Out of scope, Animation); Mara is a rigid model with a turning head node (view/README.md, Models) | **excluded: reason** |
| GLB: one per asset, one loader, a strict subset, outside it a clear error; game data in `extras` (File formats) ‡ | engine/gltf: GLB 2.0 subset, every exclusion an error naming what and where (gltf/README.md, The subset); 18 models in content/models/, one stable name per record (`mesh.model`). Game data in the model: named nodes the record points at (`glow`, `face`, `socket`: game/README.md:107-111); the lantern's GLB also carries `extras {"socket": "hand"}`, which nothing in the slice reads. Exported by Blender 5.2 scripts (assets_src/README.md) | **holds** |
| Textures: separate KTX2, BCn, Zstd supercompression, no Basis; release GLB: quantized, meshopt-compressed, LODs ‡ | KTX2 files beside the models, never embedded (gltf refuses `embedded_image`); BC7 sRGB/linear and BC5 written by engine/texture, Basis refused (texture/README.md, gltf/README.md:69). Zstd: texture_tool writes it with `--zstd`, the view refuses it (view/models.ctx:108: no Zstd linked). Release GLBs: `EXT_meshopt_compression`, `MSFT_lod` refused as `release_only`; no tool writes them; unnamed (hole 14) | **partly** |
| Derived data cache: keyed by content hash, built incrementally, missing built on demand; release archives ‡ | texture_tool's cache (`out/derived/textures`, `manifest.txt`): key = FNV-1a of the recipe's description and tool version, not of code (trials/texture_tool/README.md, Cache); built before the game by run.sh, not in the background; a missing file is a load error naming the build command (view/README.md:25). Meshlets and BLASes are built at load, not cached (PIPELINE.md:126). No release build, no archives: unnamed (hole 14) | **partly** |
| Streaming per asset, residency, cell manifests, async reads (Assets) ‡ | None. Reason: four cells, all resident; nothing to stream (README.md, Out of scope) | **excluded: reason** |
| Terrain edit layer as records; brushes as commands † ‡ | Brushes: excluded, no run-time editing (README.md, Out of scope). The edit layer: PLAN has roads and flatten stamps as text records; the slice has them as tool code (`build_valley`, trials/terrain_tool), now named with its reason (time; README.md, Out of scope) | **excluded: reason** |
| Content is data (Scripting) † | No content name in game code; quest, dialogue, wake, bark, and now the shell's save/load toasts (world.rec, `session`) are records. In code: the window title (run.ctx:11); step height, slope, acceleration, terrain friction (sync.ctx:35-47); follower bob (logic.ctx); flicker inferred from a warm light colour (view.ctx); NPCs turning to the viewer (view.ctx:33-35, 141-150); fuzz goals (fuzz.ctx:87-95, test only). From the render work ‡: material looks are records (`material`, `terrain_layer`), but in the view's code are the occluder size (6 m, view/models.ctx:64), the foliage sway height (9 m, :58), the carried light's viewmodel and body offsets (view/README.md, Decisions) | **partly** |
| LLM access: headless, step, state, dump, PNG, structured output | `--headless --state --script --dump --shot`; script `step`, `load`, `dump`, `shot`, `expect`; trace lines name `#id name` (app/trace.ctx); run_all.sh runs them all | **holds** |
| No UI-only actions † | F5, F9, F12 are the script's `quick_save`, `quick_load`, `shot`; Esc is `press esc` | **holds** |
| Determinism: same run twice † | run_all.sh: playthrough twice, dumps byte-identical (186 lines); the windowed playthrough's dump equals the headless one | **holds** |
| Determinism: save → load → continue † | Player exact; barks and origin shifts as without the load (bark_after_load.script, saveload.script part 3); props within mm (Box3D's contact cache and sleep state aren't saved: README.md, Save and load) | **partly** |
| Determinism across machines and workers † | Not checked. Reason: one machine; libm in the tick and compiler guarantees are open (README.md:164-165) | **excluded: reason** |
| Out of scope named, with a reason (Doc style) † ‡ | README.md, Out of scope and PIPELINE.md's Excluded lists name nearly all; cascades, local-light shadows, the material library and the terrain edit layer's record form are now named or built. Unnamed, from the render work: mesh LOD, impostors, per-kind view distance, contact shadows, release archives and release GLBs (hole 14) | **partly** |
| No "v1", "for now", "later" (DESIGN.md:105) † | DESIGN.md:57 fixed; left: friction/view.md:33 "later PLAN's probe volumes" (a suggested fix in the friction log). "Time" is defined (README.md:148) | **partly** |

Count: 52 holds, 13 partly, 0 violated, 14 excluded: reason (the forward renderer's removal made static instances hold; before it: 51, 14, 0, 14; at ef283abb: 35, 9, 0, 9 over 53 rows; the render re-audit replaced its two render rows with 28 and re-judged two (static instances, the terrain edit layer); at a7e50151: 34, 10, 0, 9; at the audit: 29, 12, 4, 7).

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
- **Now:** `Origin` on the session (schema.ctx:109; sync.ctx:116-127). The same probe: rebuilt at (0, 0), shift at tick 171 in both runs. A 0.17 mm prop difference remains (Box3D's cache, hole 1 of Save and load), hence `saveload.script` part 3 tests at 1 mm.

### 3. The game's build doesn't enforce the layers: fixed
- **Now:** run_all.sh:19-27 checks the five trials that build each layer without the forbidden ones.

### 4. `Talk.node` is an index into a record's list: fixed
- **Now:** a 64-bit FNV-1a key of the node's name (schema.ctx:115); unknown key ends the talk (logic.ctx:196); colliding names are a load error (defs.ctx:493).

### 5. Transcendental libm calls in the tick: still open (named)
- **Where:** logic.ctx:77, 90-91, 97-98, 130, 250; phys/character.ctx:85.
- **Now:** named in README.md:164 with its reason. The code is unchanged; terrain/README.md still avoids libm for the reason the tick ignores.
- **Smallest fix:** deterministic polynomial `sin/cos/acos/atan2/fmod` in engine/base/math.ctx, used by game/ and phys/character.ctx.

### 6. The character's ground body is not in the data: fixed, tested (ef283abb)
- **Now:** `Mover.ground` (schema.ctx:40), written at sync.ctx:396, read into the character at :265. `ground_normal` stays outside, but nothing reads it.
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
- **Where:** state.ctx:13 (SCHEMA = 2), world.ctx:259; reason in game/README.md:124, data/README.md:167: "one schema version in the slice".
- **Why it matters:** the reason is no longer true. Talk's index → key and the added Origin are exactly what PLAN's migrations are for ("Migrations are ctxlang functions"), and a quick save from before a7e50151 now fails to load.
- **Smallest fix:** a `migrate_1_to_2` over the delta's records before applying: Talk's `node` index → that node's key (the dialogue record is at hand); no Origin row (the player's cell, as before). Or state the exclusion with a true reason.

### 13. F9 writes data outside a tick (new): fixed (ef283abb)
- **Where:** run.ctx:175 (`quick_load` shows "Loaded." through `game::show_toast` after the load); also run.ctx:157 ("Saved.").
- **Why it matters:** after F9 the World isn't the save: a Toast saved with it (a quest message) is replaced. The script's `load` doesn't do this, so tests don't see it. The shell is acting as game logic, between ticks.
- **Smallest fix:** keep the shell's notices out of the World (a view-only message with its own timer), or apply the toast only when the save had none.

### 14. Render exclusions without a reason (new, c3843352): open
- **Where:** PLAN, Visibility (LOD chain to impostors, max view distance per kind), Lighting (screen-space contact shadows), Terrain (far forests as impostor cards), Assets and File formats (release archives; release GLBs: quantized, `EXT_meshopt_compression`, `MSFT_lod`). Neither the visibility path nor its docs build or name them: PIPELINE.md's Excluded lists, README.md's Out of scope and gltf/README.md (`release_only`: "the derived-data step that writes them does not exist", a fact, not a reason) are silent.
- **Why it matters:** PLAN's Doc style: out of scope is named with a reason.
- **Smallest fix:** a line each in README.md, Out of scope (or PIPELINE.md's Excluded), with the reason the slice has; the terrain's CDLOD line (four cells within 256 m) is the model.

### 15. Render docs that disagree with the code (new, c3843352): partly fixed (f85ab895)
- **Now:** the view/README.md bullet (the last below) is fixed by f85ab895: the view no longer feeds an Interior ambient, Interior volumes lose `ambient`, and view/README.md states what the view still does inside an Interior (the interior exposure, a look decision) and drops the forward-only Out-of-scope lines. render/README.md and PIPELINE.md are rewritten by the commit that deletes the forward backend, and `render.ctx` loses `Frame.ambient`; their bullets below are as found at c3843352, to re-check against those files.
- render/README.md:10 lists `render_vk/vis/` without `gi.ctx` and `transparent.ctx` (both exist); :69 lists the visibility path's timing scopes without `atmosphere_luts`, `sky_view`, `aerial`, `sky_light`, the `gi_*` passes, `transparent`, `exposure` (vis.ctx:583-625, gi.ctx:502-557, atmosphere.ctx:240-259).
- render_vk/PIPELINE.md:179: "the far plane (2 km in the slice)"; the view's far plane is 1600 m (view/view.ctx:19; 2000 is `render::Camera`'s default, render.ctx:146).
- render_vk/PIPELINE.md:40: "bindings 0 to 61"; GI binds 70-82 (gi.ctx:173-182). PIPELINE.md:85: "TAA (step 4)"; TAA is step 6 (RENDER_STATUS.md:16).
- render/render.ctx:207-208 (`Instance.viewmodel`): "give it a `hidden` twin (same mesh, same transform)"; the body is linked by mesh and has its own transform (PIPELINE.md:114; view/README.md, Decisions: 0.9 m ahead against 0.1 m).
- slice/view/README.md:56: the visibility path's "Interior ambient" lights the mine; that path ignores `Frame.ambient` (render.ctx:302-304; PIPELINE.md:265). view/README.md:115 (Out of scope): "its point lights have no occlusion" and a per-frame interior factor: true of the forward path only; the visibility path traces point-light shadows and gives each Interior its own probes.
- **Smallest fix:** edit those lines; no code changes.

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
- **Visibility-buffer ties depend on draw order.** Visible meshlets are appended atomically, so coincident surfaces changed between identical runs; a per-meshlet key in the depth's low 10 bits fixes it. [PIPELINE.md:52]
- **Tiles sorted by shading model pay only with costly models.** At five models the classification would save at most 0.01 ms. [PIPELINE.md:77]
- **Sun cascades bound cost in a large world.** With the whole world in the RT scene, one ray per pixel replaces them. [PIPELINE.md:89]
- **"Bindless texture arrays"** is one runtime array of sampled images: per-channel `Texture2DArray`s would force one size and format. [PIPELINE.md:298]
- **"Opaque proxies" for foliage** can't be opaque when leaves are alpha-tested: the slice's rest-pose foliage stays non-opaque geometry. [PIPELINE.md:124, 136]
- **Eye adaptation is missing from PLAN.** With GI an interior gets a hundredth of the outdoors' light; the renderer adapts its exposure. [PIPELINE.md:262]

## Not touched by the slice
- **Simulation levels:** no Coarse or Data level, no relevance, pins, hit proxies.
- **Navigation:** no navmesh, graphs or scenario points; `goto` steers with physics rays (a test driver).
- **Animation:** no skeletons, clips, poses or ragdolls (the trial proves the joints, nothing uses them); engine/gltf refuses skins (Rules, ‡).
- **File formats:** no Opus or zip. GLB and KTX2 are in (Rules, ‡); a mesh record without a `model` still draws its procedural parts, the content author's placeholder (GAME.md:88; README.md, Tests, "primitive fallback").
- **Assets:** no archives, streaming, residency manager or async reads; every record, model, texture and all four cells load at start. The derived data cache is texture_tool's alone (Rules, ‡).
- **Collision tool and stale check:** collision records are hand-written. The models now exist, fitted to the records by the asset build's probes (assets_src/README.md, Fit checks); no record stores a model's bounds or hash, and no loader warns on a mismatch.
- **Tools:** only `trials/terrain_tool` (a separate executable, as PLAN says); no map editor, physics tool, dialogue editor; no commands but the game's script.
- **Playtesting:** no hot reload, no "play from here", no live link.
- **Visibility:** no LOD, no impostors, no per-kind view distance (hole 14). Two-phase GPU occlusion culling is in (Rules, ‡).
- **Audio, weather, factions, vehicles, third person, Metal, Linux, macOS.**
- **Replays:** no input log; a windowed session can't be re-run.
