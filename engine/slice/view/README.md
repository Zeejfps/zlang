# engine/slice/view

Render prep for the slice: game data → `render::Frame`. Namespace `view`. Reads the World, never writes it (DESIGN.md, Frame loop).

Proof: `kotor/tools/ctxc run engine/trials/view_demo [-- --size WxH] [--only NAME] [--renderer vis|forward]` plays the quest through game logic and a stand-in sync (no physics) and writes `engine/trials/view_demo/out/{start,outpost_wide,outpost,dialogue,quest,path,mine_mouth,corridor,chamber,inventory,return}.png`; `vis` (the default) with the GLB models, `forward` with the primitive parts. The models in the game: `engine/slice/tests/gallery.script` (Gallery, below).

## Signatures (final; the shell codes against these)
```
struct Assets { meshes, glows, statics, baked, static_entities, models, report }  // GPU meshes + the static instances, set_static_instances once
struct Sources { content_dir = "engine/slice/content", texture_dir = "engine/slice/out/derived/textures", models = true }
struct LoadReport { models, model_records, materials, missing_materials, textures, triangles, glb_ms, build_ms, texture_ms, total_ms }
fn load_assets { mut r: render::Renderer, mut fs: Fs, mut io: Io, mut clock: Clock, world: game::World, land: terrain::Loaded,
                 sources: Sources, heap: *mut heap::Heap } -> !Assets      // prints one load line (Models, below)
fn free_assets { mut assets: Assets }
struct Look { yaw: f32 = 0.0, pitch: f32 = 0.0 }   // radians not yet consumed by a tick, added to the player's
fn build_frame { world: game::World, assets: Assets, land: terrain::Loaded, alpha: f32, look: Look,
                 size: render::Size, scratch: *mut arena::Arena } -> !render::Frame
fn add_center_line { frame: render::Frame, world: game::World, message: data::Id, size: render::Size,
                     scratch: *mut arena::Arena } -> !render::Frame   // the frame plus a message record's line mid-screen
```
- `build_frame`'s slices (instances, lights, HUD items, wrapped text) live in `scratch`; text also points into the World's records. Draw the frame before resetting `scratch`.
- `heap` must outlive the Assets (their lists keep a pointer to it). Meshes live as long as the renderer.
- `load_assets` reads the World as loaded: call it once after `game::load_world`. `land` is unused by `build_frame` (kept in the contract: terrain data a frame may need).
- **Statics are the renderer's:** `load_assets` hands `Assets.statics` (terrain cells, flagged `occluder`, and scatter; with models also the static entities) to `render::set_static_instances` once; `build_frame`'s instances are only what can move or change (entities, glows, faces, the carried light). Why: static instances are never rewritten (PLAN, Positions); the visibility path keeps them on the GPU. With primitive parts, static entities (collision `fixed`) stay in the frame: their mesh swaps with the baked one as the eye enters an Interior.
- Errors: `view::no_eye` (the World has no player transform or Player row); `missing_texture{ path, build }` (a detail set's KTX2 file isn't there: `build` is the command that makes it); `bad_texture_file{ path, why }`; `missing_node{ model, node, field }` (a record's `glow`, `face` or `socket` names a node the GLB hasn't); `missing_mesh`; gltf's and render's own.

## Files
- `view.ctx`: `Look`, `build_frame`, camera, entities, lights, flicker, the carried light.
- `assets.ctx`: `Assets`, `load_assets`/`free_assets`, the statics, mesh building from `game::MeshDef` parts, the sky-light bake, mottling.
- `models.ctx`: `Sources`, `LoadReport`, GLB models into meshes (node roles, sections), material records into `render::Material`, detail sets (KTX2) uploaded once.
- `interior.ctx`: the interior factor, sky light inside an Interior, mouth daylight.
- `hud.ctx`: the HUD layout.

## What a frame holds
- **Camera:** at the eye (feet + `eye_height`), feet blended last tick → this tick by `alpha`; yaw/pitch = the Player row's + `Look` (pitch clamped to `pitch_limit`). `fov_y` 1.1 rad (63°; ≈ 95° across at 16:9), near 0.08, far 1600.
- **Terrain:** one instance per cell mesh, an occluder. **Scatter:** one instance per `land.placements` entry (yaw, uniform scale, ±12 % shade from the yaw's bits). Both are retained by the renderer (above), not in the frame.
- **NPCs turn to the viewer:** an NPC with a dialogue is drawn turned toward the eye within 6 m, fully within 4 m (t = smoothstep of the horizontal distance). Parts, or a model without a `face` node: the body slerps from its Transform's rotation by t. A `face` node: the head leads, the body follows (Models). Presentation only: the Transform stays as it is (PLAN, Animation: a visual pose never writes data).
- **Entities:** every `game::collect_drawables` row: a lit instance (none for a static entity with models: the renderer has it), a face instance (a model with a `face` node), and one instance per glow (`emissive` = level × `Drawable.emissive` × flicker; glowing instances cast no shadow).
- **Lights:** `game::collect_lights`, blended, colour as written (linear), intensity × flicker; the Interior's mouth daylight; the carried light. The forward path keeps the 8 nearest; the visibility path all of them (its light grid).
- **Materials:** models: a section per GLB material, its material record's (Materials, below); primitive parts and terrain: no sections, `render::DEFAULT_MATERIAL` (vertex colour × tint, roughness 0.8, not metal: the forward path's look).
- **Instance ids** (motion vectors): an entity's instances get `id = entity × 64 + 1` (its lit mesh), `+ 2 + k` (its k-th glow mesh) and `+ 40` (its face), the carried light's by its item's ID; the statics none: they never move.
- **Sun, sky, fog, exposure:** `terrain::make_look{ shadow_distance = 160 }`; exposure blends to 3.2 by the interior factor.
- **Interior:** `Frame.interior` = smoothstep of the eye's depth inside the Interior's mouth over 2.5 m; `ambient` = the volume record's.
- **HUD:** from `game::describe_hud` (and the Toast row for its timing).
- `time` = (tick mod 36000 + alpha) × TICK.

## Models (models.ctx)
- **Two routes** (`Sources.models`): the visibility path draws every mesh record's `model` (a GLB in `<content>/models/`, engine/gltf); the forward path (the frozen reference, which ignores materials) and the visibility path with `--primitives` draw the records' primitive parts. The shell picks: `models = --renderer vis and not --primitives`. A record without `model` draws its parts on both.
- **Nodes:** every node's transform is baked into its vertices (normals by the inverse transpose; a mirroring transform's triangles rewound). The record's nodes are kept apart:
  - `glow` nodes: each its own mesh (the node's own primitives, not its children), at `level`; the instance's `emissive` = level × `Drawable.emissive` × flicker scales its material's emission, so a dormant sentinel's core draws dull (tint 0.45, emissive 0, as with parts).
  - the `face` node and everything under it: one mesh, its vertices about the node's pivot (its translation); drawn at entity + body rotation × pivot, turned by the head's yaw. The body keeps its Transform's rotation until the viewer pulls: body yaw = bearing × t², head yaw = bearing × min(2t, 1) less the body's, clamped to `face_limit` (t: the NPCs' 6 m → 4 m smoothstep). Far off she glances at you; within 4 m she faces you, head straight.
  - `socket`: the node's place; a carried item hangs from it (the lantern's `socket_handle`, 0.315 m up), scaled with the item. Parts: `CARRY_HEIGHT` up the item's axis.
- **Sections:** one per GLB material, in the material's order, back to back; UVs as the GLB has them (box projection in model space, 1 UV unit = 1 m: assets_src/README.md). A primitive without a material: `DEFAULT_MATERIAL`.
- **Statics:** with models, every static entity (collision `static`) that never changes its picture is a static instance: the mine kit, the cabin, the campfire's stones and logs, the lamp posts, the pedestal; their glows stay in the frame (flicker, light state). Not NPCs with a dialogue, nor meshes with a face. A model whose lit parts span 6 m or more (the mine kit, the cabin) is an `occluder`. Scatter: the scatter definitions' models (pines, rocks), as before.
- **The forward-era interior bake** (sky light baked into static meshes' vertex colours, a tint on movers inside an Interior) is the primitive route's only. Why: the visibility path's ray-traced sun shadows and its Interior ambient light the mine from outside; the bake would darken the models twice.
- **Load line** (stdout, once): `view: models: 18 of 18 loaded, 60590 triangles; 18 materials (0 missing), 15 textures; load 465 ms (GLB 11.4, meshes 67, textures 33)`; the primitive route `view: primitive parts (no models); load N ms`.
- **Load time** (RTX 4090, `-O2`, headless, the whole `load_assets`): forward with parts 148 ms; visibility with parts 400 ms (the terrain cells' meshlets); visibility with models 462–468 ms: +11 ms reading and parsing 18 GLBs (6.4 MB), +60 ms baking nodes and building their meshlets, +30 ms reading and uploading 15 KTX2 files (21 MB). No step near a second: nothing to optimise.

## Materials (models.ctx)
- **By name:** a GLB material → `game::find_material` → its record → `render::Material`, uploaded once per record and shared by every model. Shading model, `color` (sRGB, decoded) × `opacity`, roughness, metallic, `emissive` (sRGB, decoded) × `emissive_strength`, alpha mode and `cutoff`, `two_sided`; foliage: `params = (wind, translucency, 9 m, 0)` (the sway reaches `wind` at 9 m: the pines are 7 to 12 m).
- **No record:** one line `view: warning: MODEL: material "NAME" has no material record (content/defs/materials.rec): drawn with the GLB's own factors`, counted in the load line's `missing`, and the GLB's factors.
- **Detail sets:** `detail = "NAME"` → `NAME_color.ktx2` (BC7 sRGB), `NAME_normal.ktx2` (BC5), `NAME_orm.ktx2` (BC7) in `Sources.texture_dir`, uploaded once per set and shared; `uv_scale` = 1 / `detail_scale` (UVs or `triplanar`). A missing file is an error naming it and `kotor/tools/ctxc run engine/trials/texture_tool -- build` (run.sh runs it before the game). Zstd-supercompressed files are refused (`bad_texture_file`): the view links no Zstd.
- **A detail multiplies by 1 on average:** the material's base colour is divided by the colour texture's mean (its 1 × 1 level, decoded with `bcn::decode_bc7_block`, linear), and the record's roughness by the ORM's mean green. Why: the sets are grey-brown (wood 0.37, 0.31, 0.25 linear); multiplied as they are, every textured surface drew at a third of its vertex colour.
- **A broken ORM is left off:** a set whose ORM's mean occlusion (red) is under 0.25 is used without its ORM texture, with one `view: warning:` naming the file. Why: `rock_orm.ktx2`'s occlusion is 0 everywhere (texture_tool's `paint_rock` never sets it: friction/pipeline_models.md 1), which blacked out every ambient-lit rock.
- **Blend materials** (glass) are uploaded as blend: the visibility path skips them and counts them (`slice: blend meshlets skipped N`) until the forward+ pass. Panes are absent; nothing fakes them opaque.
- **The tuning** is in `content/defs/materials.rec` (its header says why): wood on the models' UVs at 2.5 m a tile (crates and barrels move: world triplanar would swim), its colour 0.86 (light vertex colours read cream in the sun); rock at its set's own 4 m; `grass` (the mine kit's hill) and `gravel` (the mine's floors) added.

## Gallery
- `engine/slice/tests/gallery.script` (headless, `--renderer vis`): shots in `engine/slice/out/gallery/` of Mara at 1.5 m, her face, turning at 5 m, from the side; the crate stack, the barrels, the campfire, a coin, the apple; a lamp post under its arm and from the path; the cabin's door side, its back, inside looking out and at the back wall; pine_a/b/c and rock_a/b/c near, a forest edge from 20 m; the mine kit in its cutting, its hill from above and the side, the mouth, the corridor both ways, the chamber with the pedestal and the dormant sentinel, the sentinel awake, the lantern on its crate, in the hand in the chamber and outside. run_all.sh runs it validated.
- Found and fixed by looking (each with its shot): the rock face black in shade (`mine_mouth`: rock's ORM, Materials); textured wood a third too dark (`crates`: detail means); the cabin's chimney hanging inside the attic (`cabin_inside`: cabin.py); posts and staves with the grain across them, reading as stacked bricks (`lamp_post_path`, `corridor_out`, `barrels`: assets_src lib's per-part UVs); rock strata as masonry and as planks on floors and ceilings (`corridor`, `chamber`: 4 m, a `gravel` floor); the mine kit's grass with pale patches and strata (`mine_hill_top`: mine_kit.py, `grass`); Mara in profile at dialogue distance (`mara`: the head leads, the body follows); sunlit wood reading cream (`cabin`, `barrels`: colour 0.86).
- Looked at and right: the models' scale, orientation and footing (no model floats or sinks; the mine kit meets its cutting, the gravel floor covers the terrain's pad); the doorway and the mine's way in clear (places.script passes); foliage sway (a few cm at the tips, no cracks: the trunks are bark); the lantern's flame and the lamps' and campfire's glow flickering; the sentinel's core dull while dormant.
- Not fixed: glass panes absent (the forward+ pass, render step 3b); sunlight through the cabin's two aligned windows lights a patch of logs under the far one (no glass in the shadow rays: correct for a hole).

## Interpolation
- Positions: `prev + (now − prev) × alpha` through `world::delta_pos`/`offset_pos` (cells first, no f32 world coordinates). Rotations: `math::quat::nlerp` (shorter way).
- The camera's position interpolates like everything else (DESIGN.md, Frame loop), one tick (16.7 ms) behind. Its orientation is the Player row's yaw and pitch plus `Look`, the mouse motion no tick has consumed yet, so looking is immediate at any frame rate (the shell keeps `Look` on the game clock: ../README.md, Decisions). Extrapolating the camera's position (PLAN, Render smoothing) is excluded. Reason: time (DESIGN.md); interpolation is always correct.
- Flicker and the toast's fade use `tick + alpha`: pure functions of the clock.

## HUD layout
- Sizes by output height in whole font scales: body `8·max(2, round(h/360))` px (16 at 720, 24 at 1080), small `8·max(2, s−1)`, titles one scale up. Margin `20·h/720`. Wrapped text: `wrap_text` (greedy, spaces → line breaks, by `measure_text`'s fixed advance), drawn a line at a time at 1.5 × the font size.
- Colours: text (240, 234, 222), dim (178, 172, 160), accent (240, 182, 92), panels (14, 13, 12) at 72 % with a 2-unit accent top line and a thin 35 % accent border; text over the world has a drop shadow.
- Top-left: accent bar + location (small). Top-right: quest panel, "QUEST" label, title (accent), objective wrapped to 340 units (small).
- Top-centre at 25 % height: toast panel, fades in over 12 ticks and out over its last 45 (slides down 6 font px as it appears).
- Centre: crosshair, a dot in a dark rim; on a target the dot turns accent and four accent corner brackets appear. Under it (+54 units): the prompt panel, `[E]` drawn as an accent key cap.
- Bottom while talking: dialogue panel (≤ 880 units wide): speaker (title size, accent), the line wrapped, a divider, the choices with their numbers as key caps.
- Bottom otherwise: controls hint `WASD move  Shift run  Space jump  E use  Tab items  F5 save  F9 load`, keys accent, labels dim, centred. While a light is carried (it hangs bottom-right): the first five only, from the left margin.
- Centre, over everything, when the shell asks (`add_center_line`: the window has the focus but not the mouse): the message's text at title size in a panel, centred on the screen ("Click to play").
- Left, centred (Tab): inventory panel 320 units wide, "Inventory" title, an accent bullet per line, counts (`x5`) right-aligned in accent; "Nothing yet" when empty.

## Decisions
- **Emissive split per level.** A mesh record becomes one lit mesh (parts with `emissive` 0) and one mesh per distinct emissive level. Why: `Instance.emissive` is per instance; one mesh per level keeps every part's authored glow exact (the campfire has three).
- **Dormant glow parts draw as dull glass:** emissive 0, tint 0.45. Why: lit at full albedo they read as paint, not as an orb that is off.
- **Flames flicker:** an entity whose light is flame-coloured (red ≥ 1.5 × blue) scales its light and its glow by `1 + 0.07 sin + 0.05 sin + 0.03 sin` of the clock (whole cycles in 36000 ticks), phased by its ID. Why: the data has no flicker field; every warm light in the slice is a flame (campfire, lamps, lantern); the sentinel's cool light stays steady.
- **A held item with a light is carried in the hand** (the lowest such ID): its handle (the mesh record's socket, Models) 0.5 m right, 0.95 m ahead, 0.33 m below the eye, drawn at 0.55 scale (≈ 14 % of the screen's height, bottom-right), upright, turned with the yaw, glowing, no shadow, and its definition's `light` at its (scaled) `at`. Why: `collect_lights` has none for held items, and the mine must not go black on the way out. A rule on data: any item with `light` gets it, none is named.
- **The carried light sways while walking:** walk = horizontal `Mover.velocity` / `walk_speed` (0..1.6); phase = 1.9 steps/s of the clock (`tick + alpha`); the handle moves ±2.2 cm sideways and ±1.4 cm up at twice the rate, and the body swings ±0.16 rad × walk about the view's forward axis, pivoting on the handle. Why: a pure function of data, still when standing.
- **Interior mouth = the volume's local +X face.** The interior factor blends over 2.5 m inside it. Why: portals (PLAN's Portal) are excluded from the slice (one interior, one opening: ../README.md, Out of scope); blending over every face would dim the light whenever the player touches a wall that lies on the box's face (the mine's box hugs its walls). +X is the entity frame's forward and the mine kit's mouth.
- **Light values are linear:** the Interior's ambient and the lights' colours are taken as written. Why: they are light, not surface colours; sRGB-decoding the mine's ambient 0.07 gives 0.006 (black after the ACES toe), and decoding the campfire's (1, 0.62, 0.3) gives a near-pure red-orange.
- **Interior exposure 3.2** (blended by the interior factor). Why: eye adaptation; with the record's ambient the walls stay dark but readable, and the light pools don't blow out.
- **Mouth daylight:** a point light per Interior, 1.2 m inside its mouth, 1.8 m up, the sky's horizon colour, intensity 3, radius 11. Why: the frame has no sky light inside, so without it the first meters of the tunnel are as dark as the back.
- **Sky light inside Interiors, seen from outside** (primitive parts only: Models): static entities (collision `static`) inside an Interior get a second lit mesh at load with the sky light baked into vertex colours (1 at the mouth → 0.16 by 7 m in; boxes cut into 1 m cells); moving ones get it as a tint at their position. Used only while the eye is outside (interior factor < 0.98), and a baked mesh only while its entity stands where it was baked. Why: `Frame.interior` is per frame, so from outside the tunnel's walls got the full sky ambient and the mine read as a lit hallway.
- **Big parts are mottled:** a box part with an extent ≥ 2.5 m is cut into 1.25 m cells, its vertex colours ±16 % by a hash of the vertex's place. A sphere part that big is a boulder: 11 × 7 segments, its radius ±12 % per vertex by a hash of its place on the unit sphere, and mottled. Why: flat-coloured 10 m slabs read as concrete, smooth 8 m spheres as blobs; these read as rock and timber.
- **The look stays `terrain::make_look`'s afternoon.** A dusk look was tried in the view (sun normalize(−0.84, −0.42, 0.34), colour (1, 0.8, 0.58) × 2.7; sky zenith (44, 92, 184), horizon (232, 206, 176), ground (82, 74, 62); fog (200, 192, 184) at 0.0022; exposure 0.95) and rejected. Why: next to the afternoon shots the sky went lavender and the grass olive, and the fire, lamps and lantern gained little; not clearly better.
- **Mesh building in the view, not `terrain::build_def_mesh`.** Same shapes and conventions (and `terrain::make_cone`), from the typed `game::MeshDef`. Why: build_def_mesh merges all parts; the split and the bake need them apart.
- **NPCs face the viewer by distance, not by a turn rate.** Why: build_frame is a pure function of the data and the eye; a turn rate would need state across frames. Turning as the player walks up reads as attention, and a dialogue is never with her profile.
- **FOV 63° vertical, fixed.** Why: ≈ 95° across at 16:9 is the usual PC first-person width; a fixed vertical FOV keeps 16:9 and wider screens from zooming in.

## Out of scope
- Shadows from point lights: the renderer has none (sun only).
- A viewmodel for anything but a carried light: GAME.md has no held tools or weapons.
- Per-surface interior lighting and light leaks through walls: the renderer's interior factor is per frame and its point lights have no occlusion (see the friction log).
