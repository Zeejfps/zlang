# engine/slice/view

Render prep for the slice: game data → `render::Frame`. Namespace `view`. Reads the World, never writes it (DESIGN.md, Frame loop).

Proof: `kotor/tools/ctxc run engine/trials/view_demo [-- --size WxH] [--only NAME]` plays the quest through game logic and a stand-in sync (no physics) and writes `engine/trials/view_demo/out/{start,outpost_wide,outpost,dialogue,quest,path,mine_mouth,corridor,chamber,inventory,return}.png`.

## Signatures (final; the shell codes against these)
```
struct Assets { meshes, glows, statics, baked }     // GPU meshes + the static instances (terrain cells, scatter), set_static_instances once
fn load_assets { mut r: render::Renderer, world: game::World, land: terrain::Loaded, heap: *mut heap::Heap } -> !Assets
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
- **Statics are the renderer's:** `load_assets` hands `Assets.statics` (terrain cells, flagged `occluder`, and scatter) to `render::set_static_instances` once; `build_frame`'s instances are only what can move or change (entities, glows, the carried light). Why: static instances are never rewritten (PLAN, Positions); the visibility path keeps them on the GPU. Static entities (collision `fixed`) stay in the frame: their mesh swaps with the baked one as the eye enters an Interior.
- Error `view::no_eye`: the World has no player transform or Player row.

## Files
- `view.ctx`: `Look`, `build_frame`, camera, entities, lights, flicker, the carried light.
- `assets.ctx`: `Assets`, `load_assets`/`free_assets`, mesh building from `game::MeshDef` parts, the sky-light bake, mottling.
- `interior.ctx`: the interior factor, sky light inside an Interior, mouth daylight.
- `hud.ctx`: the HUD layout.

## What a frame holds
- **Camera:** at the eye (feet + `eye_height`), feet blended last tick → this tick by `alpha`; yaw/pitch = the Player row's + `Look` (pitch clamped to `pitch_limit`). `fov_y` 1.1 rad (63°; ≈ 95° across at 16:9), near 0.08, far 1600.
- **Terrain:** one instance per cell mesh, an occluder. **Scatter:** one instance per `land.placements` entry (yaw, uniform scale, ±12 % shade from the yaw's bits). Both are retained by the renderer (above), not in the frame.
- **NPCs turn to the viewer:** an NPC with a dialogue is drawn turned toward the eye within 6 m, fully within 4 m (smoothstep of the horizontal distance, slerp from its Transform's rotation). Presentation only: the Transform stays as it is (PLAN, Animation: a visual pose never writes data).
- **Entities:** every `game::collect_drawables` row: a lit instance, plus one instance per distinct emissive level of its mesh record (`emissive` = part level × `Drawable.emissive` × flicker; glowing parts cast no shadow).
- **Lights:** `game::collect_lights`, blended, colour as written (linear), intensity × flicker; the Interior's mouth daylight; the carried light. The forward path keeps the 8 nearest; the visibility path all of them (its light grid).
- **Materials:** none of its own: every mesh (entities, terrain, scatter) has no sections, so it draws with `render::DEFAULT_MATERIAL` (vertex colour × tint, roughness 0.8, not metal: the forward path's look). The GLB step brings materials and textures.
- **Instance ids** (motion vectors): an entity's instances get `id = entity × 64 + 1` (its lit mesh) and `+ 2 + k` (its k-th glow mesh), the carried light's by its item's ID; the statics (terrain, scatter) none: they never move.
- **Sun, sky, fog, exposure:** `terrain::make_look{ shadow_distance = 160 }`; exposure blends to 3.2 by the interior factor.
- **Interior:** `Frame.interior` = smoothstep of the eye's depth inside the Interior's mouth over 2.5 m; `ambient` = the volume record's.
- **HUD:** from `game::describe_hud` (and the Toast row for its timing).
- `time` = (tick mod 36000 + alpha) × TICK.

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
- **A held item with a light is carried in the hand** (the lowest such ID): its handle 0.5 m right, 0.95 m ahead, 0.33 m below the eye, drawn at 0.55 scale (≈ 14 % of the screen's height, bottom-right), upright, turned with the yaw, glowing, no shadow, and its definition's `light` at its (scaled) `at`. Why: `collect_lights` has none for held items, and the mine must not go black on the way out. A rule on data: any item with `light` gets it, none is named.
- **The carried light sways while walking:** walk = horizontal `Mover.velocity` / `walk_speed` (0..1.6); phase = 1.9 steps/s of the clock (`tick + alpha`); the handle moves ±2.2 cm sideways and ±1.4 cm up at twice the rate, and the body swings ±0.16 rad × walk about the view's forward axis, pivoting on the handle. Why: a pure function of data, still when standing.
- **Interior mouth = the volume's local +X face.** The interior factor blends over 2.5 m inside it. Why: portals (PLAN's Portal) are excluded from the slice (one interior, one opening: ../README.md, Out of scope); blending over every face would dim the light whenever the player touches a wall that lies on the box's face (the mine's box hugs its walls). +X is the entity frame's forward and the mine kit's mouth.
- **Light values are linear:** the Interior's ambient and the lights' colours are taken as written. Why: they are light, not surface colours; sRGB-decoding the mine's ambient 0.07 gives 0.006 (black after the ACES toe), and decoding the campfire's (1, 0.62, 0.3) gives a near-pure red-orange.
- **Interior exposure 3.2** (blended by the interior factor). Why: eye adaptation; with the record's ambient the walls stay dark but readable, and the light pools don't blow out.
- **Mouth daylight:** a point light per Interior, 1.2 m inside its mouth, 1.8 m up, the sky's horizon colour, intensity 3, radius 11. Why: the frame has no sky light inside, so without it the first meters of the tunnel are as dark as the back.
- **Sky light inside Interiors, seen from outside:** static entities (collision `static`) inside an Interior get a second lit mesh at load with the sky light baked into vertex colours (1 at the mouth → 0.16 by 7 m in; boxes cut into 1 m cells); moving ones get it as a tint at their position. Used only while the eye is outside (interior factor < 0.98), and a baked mesh only while its entity stands where it was baked. Why: `Frame.interior` is per frame, so from outside the tunnel's walls got the full sky ambient and the mine read as a lit hallway.
- **Big parts are mottled:** a box part with an extent ≥ 2.5 m is cut into 1.25 m cells, its vertex colours ±16 % by a hash of the vertex's place. A sphere part that big is a boulder: 11 × 7 segments, its radius ±12 % per vertex by a hash of its place on the unit sphere, and mottled. Why: flat-coloured 10 m slabs read as concrete, smooth 8 m spheres as blobs; these read as rock and timber.
- **The look stays `terrain::make_look`'s afternoon.** A dusk look was tried in the view (sun normalize(−0.84, −0.42, 0.34), colour (1, 0.8, 0.58) × 2.7; sky zenith (44, 92, 184), horizon (232, 206, 176), ground (82, 74, 62); fog (200, 192, 184) at 0.0022; exposure 0.95) and rejected. Why: next to the afternoon shots the sky went lavender and the grass olive, and the fire, lamps and lantern gained little; not clearly better.
- **Mesh building in the view, not `terrain::build_def_mesh`.** Same shapes and conventions (and `terrain::make_cone`), from the typed `game::MeshDef`. Why: build_def_mesh merges all parts; the split and the bake need them apart.
- **NPCs face the viewer by distance, not by a turn rate.** Why: build_frame is a pure function of the data and the eye; a turn rate would need state across frames. Turning as the player walks up reads as attention, and a dialogue is never with her profile.
- **FOV 63° vertical, fixed.** Why: ≈ 95° across at 16:9 is the usual PC first-person width; a fixed vertical FOV keeps 16:9 and wider screens from zooming in.

## Out of scope
- Shadows from point lights: the renderer has none (sun only).
- A viewmodel for anything but a carried light: GAME.md has no held tools or weapons.
- Per-surface interior lighting and light leaks through walls: the renderer's interior factor is per frame and its point lights have no occlusion (see the friction log).
