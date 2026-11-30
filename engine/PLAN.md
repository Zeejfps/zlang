# Game engine

## Doc style
- Bullets, not paragraphs. One idea per line.
- Short sections. Each fits on one screen.
- Same word for the same thing. Define a term once in **bold**.
- Decisions carry one `Why:` line.
- Present tense. "Render reads data", not "we will make it so".
- Open questions get their own section, as questions.
- Small text diagrams only when the flow matters.
- Out of scope is named, with a reason.

## Goal
- Large open-world RPG.
- First person first. Third person where it fits (vehicles, ...).
- Stories and factions that react to the player.
- References: Fallout 3/4, Skyrim (world), Fallout: New Vegas (stories, factions).

## Core rule: data, physics, render stay separate
- **Data**: the game's truth. World, actors, quests, factions.
- **Physics**: decides what happened. Hits, falls, collisions.
- **Render**: draws the result. It never changes data.

```
Data ──► Physics ──► Data (updated)
  │                    │
  └──────► Render ◄────┘   (read only)
```

Why: each layer can be tested, swapped or run without the others.

## Data model
Three layers:

| Layer          | Example                              | Authored | Changes at runtime |
|----------------|--------------------------------------|----------|--------------------|
| **Definition** | "Iron sword: damage 7, model X"      | yes      | never              |
| **Placement**  | that sword at a spot in cell (3, −2) | yes      | yes                |
| **State**      | changes to placements, runtime-created things | no | yes             |

- **Tables in memory (ECS).** Entity = ID, components = columns. Systems loop over rows. Starting point: the `ecs` branch (table library + generator).
- **IDs:** 64-bit, two namespaces. Authored IDs come from tools and never change. Runtime IDs come from a counter stored in the save.
- **References are IDs, never pointers.**
- **One schema, two encodings:** text (authored data, hand-written test states) and binary (saves, release archives). One reader for both. `dump` turns binary into text. The binary encoding is not built yet.
- **Components are declared once.** A `#component` attribute on the struct; a build program (`build::declarations` + `build::gen_file`) generates its codec, its table in the World, and every per-world operation (new, free, copy, equal, destroy, diff, apply, dump, load). A field rename changes the save format visibly and gets a generated migration stub.

Why: definitions are shared, so a fix reaches every use. Tables fit data-first and serialize per table. IDs make saving trivial; 64 bits never runs out (Bethesda's runtime FormIDs do). Hand-listing a component in ~12 places silently dropped it from saves when one line was missed (slice FRICTION 8).

Records (`.rec`, text): `kind #id name { field = value ... }`.
- **IDs** `#hex`; **references** `@name`, resolved across every file at load.
- **Values:** integers, floats, strings, booleans, IDs, lists `[...]`, nested blocks `{...}`.
- **Tuples** `(...)`: fixed-size numbers, checked at read: `pos = (cx, cy, x, y, z)`, `quat = (w, x, y, z)`.
- **Comments** `//` (`#` is taken by IDs).
- **Errors** name file, line and column, or the record's ID and name. Never a panic.
- **Saves are the same syntax:** `header`, `set #id component { ... }`, `remove #id component {}`.
- Grammar and API: `engine/data/README.md`.

Why our own format: comments, typed references and typed tuples catch mistakes at load; one syntax covers records and deltas. JSON/TOML would carry IDs and positions as strings and arrays, checked late. The File formats rule ("no formats of our own") is for assets.

Rejected: one layer (copies every definition), object graph (pointers don't serialize), in-memory relational database (too slow per step).

## Saves
**Save = delta over authored data.**

- Per component: if any field changed, the whole component is saved.
- Runtime-created entities are saved in full.
- Destroyed authored placements are saved as **tombstones**.
- **No hidden state.** Scripts run one step and return. Quest stage, timers, variables are components. A multi-step scene is a state record the script advances.
- **Versioning:** saves store the schema version. Migrations are ctxlang functions. A save that references a removed record drops it and logs its ID.

Same mechanism, four uses:
- **Save/load:** authored data + delta.
- **Playtest start state:** a hand-written text delta.
- **Agent scenario:** the same.
- **Hot reload:** reload definitions and placements, reapply the delta. A code reload that changes a component's layout does the same (see Scripting).

Why: small saves; authored fixes reach existing saves for anything untouched. No saved script stacks (Skyrim's Papyrus bloat).

Rejected: full snapshot (grows forever, fixes never reach saves), event log as the save (load time grows, code changes break it). The event log stays a debug and test tool.

## Platforms
- Desktop only: Windows, Linux, macOS (Apple Silicon only).
- **Ray tracing required.** PC: GPUs with hardware RT (minimum class RTX 2060 Super / RX 6600). Mac: all Apple Silicon via Metal's RT API (M1/M2 without RT hardware, at a reduced ray budget).
- **Mesh shaders required** (task + mesh): the meshlet path draws with them. Every GPU at the RT minimum has them; Metal has them on all Apple Silicon (Metal 3).

## Rendering
- Two backends: **Vulkan** (Windows, Linux), **Metal** (macOS).
- One seam: the render layer above it never knows which backend runs.
- **GPU-driven:** bindless resources and indirect draws. The GPU decides what is drawn (see Visibility).
- **One renderer:** the visibility-buffer path (see Render pipeline). The slice's first forward renderer is removed, not kept as a reference: tests use goldens, analytic values or self-checks instead.
- **Validation layers run in development and in every test.** A validation error fails the build.
- Shaders are written once in **Slang**. The Slang compiler emits SPIR-V (Vulkan) and MSL (Metal).

Why: Vulkan matches D3D12 on Windows, so one backend covers two platforms. Two backends, not three, for every render feature. One shader source keeps them in step.

Metal from ctxlang:
- **No C or Objective-C code.** ctxlang calls the Objective-C runtime directly (`objc_msgSend`, `sel_registerName`, `objc_getClass`), like Apple's `metal-cpp`.
- Each call casts `objc_msgSend` to its exact type (`@cast(extern fn{C} -> R, ...)`). Never called as variadic.
- Selectors looked up once at startup.
- Manual retain/release, plus an autorelease pool per frame.
- Avoid block-taking APIs: wait on fences/events instead of completion handlers.
- Apple Silicon only: one calling convention, no `objc_msgSend_stret`.

Why: a shim costs the same `objc_msgSend` plus one call. No speed gain, and it would add a second language.

## Physics
- **Box3D** (Erin Catto, MIT). Fallback: **Jolt**.
- Behind the physics seam, so the choice can be reversed.

Why Box3D:
- C API. ctxlang calls it directly, no C++ shim.
- Deterministic across thread counts: tests, repros, agent playtests (see Determinism).
- Has our shapes: sphere, capsule, convex hull, triangle mesh, height field.
- Continuous collision and contact events. Events fit "physics decides what happened".

Risk: alpha (0.1). Thin docs and tests.

**Settled by the slice's trial: Box3D stays.**
- **Height fields:** 257² builds in 9 ms (329 KiB); 200 bodies cost 0.26 ms a tick. Holes and materials work. Seams between cells bump: we carry a 20-line local patch to Box3D.
- **Character controller:** good enough for first person.
- **Ragdoll joints:** spherical joint with cone and twist limits; stable.
- **Vehicles:** tire joint built in; ground casts and drive are ours.
- **Origin shift:** no API; moving every body costs 0.26 µs each and is deterministic.
- **Axes:** Box3D is Y-up only. The physics seam swaps axes; nothing above it sees Y-up.
- **Determinism:** bit-identical across runs and 1/4/8 threads on one machine. That is the scope we need (see Determinism).

Jolt stays the fallback behind the seam.

## Physics and data
Physics **owns** positions while simulating. Data stays the truth.

```
Data ──load──► Physics ──step──► Data (positions, velocities, events)
                                   │
                                Render (interpolates)
```

- **Load:** physics builds bodies from data.
- **Step:** fixed rate (e.g. 60 Hz). Writes positions and velocities back to data.
- **One writer:** while a body is in physics, only physics writes its position and velocity. Others (teleport, script, quest) send a request, applied next step.
- **Kinematic bodies:** doors, elevators, animated NPCs. Logic or animation drives them; physics follows and still reports hits.
- **Events:** hits, landings, contacts are written to data. Game logic reacts to them.
- **Level changes:** Data → Coarse creates bodies from data. Coarse → Data writes final state back and destroys the bodies. Below Coarse, data simulation owns positions.
- **Determinism:** level changes depend on simulation state only, never on I/O timing. Collision for a wide ring around the player is always resident (it is small). If collision isn't loaded yet, the simulation waits for it rather than running without it.
- **GPU results are not deterministic** (atomic append order, depth ties). They never feed simulation. Anything a test compares from the GPU sorts or fixes its order first.

Render smoothing:
- **Interpolate** by default: blend previous and current state. Always correct, one step behind. Data keeps the previous state.
- **Extrapolate** (current + velocity × time) only where the delay shows, e.g. the player camera.

Why: data stays the single source of truth for saves, tools and agents. Physics only decides motion while it runs.

## Views
- **First person**: primary camera, primary controls.
- **Third person**: for specific pieces (driving, ...), not a second full mode.

## World
- **Worldspace**: one continuous map. Main region, DLC island, underground realm.
- **Cell**: a fixed grid square in a worldspace. Cells near the player stream in and out, no loading screen.
- Moving between worldspaces is an explicit load (door, transition).
- Interiors are seamless by default (Stalker 2). A separate worldspace is allowed for huge or dense ones (Skyrim).
- Interiors are marked by a volume with the Interior property (see Volumes).

Why: Skyrim/Fallout load doors come from old memory limits, not design. Stalker 2 shows seamless feels better. Worldspace and volumes in the data model now is cheap; adding them later touches every system.

## Positions
**Cell-local**: position = cell (integer x, y) + local offset (`f32` x, y, z).

- Cell size e.g. 128 m: local offset precise to ~8 µm everywhere in the world.
- **Normalize:** an offset leaving its cell carries into the cell coordinates.
- **Physics** runs in a local frame: origin at a cell corner near the player. It shifts rarely (e.g. every 2 km), only at a step boundary, so determinism holds.
- **Render:** CPU computes each cell's offset from the camera in `f64`, per frame. GPU instance position = local offset + its cell's offset. Static instances are never rewritten.
- **Data-level simulation** uses helpers: distance = (cellA − cellB) × size + (localA − localB).

| Rejected               | Why                                                              |
|------------------------|------------------------------------------------------------------|
| `f32` world            | caps world size; ~1 mm steps at 8 km, physics jitters first      |
| `f64` everywhere       | Metal shaders have no doubles; consumer GPUs run them slowly     |
| `f64` + camera-relative| GPU still needs a cell/tile form: converting twice               |
| Floating origin        | shifts rewrite every position; data positions change meaning     |
| `i64` fixed point      | converted to float for physics and render anyway                 |

Why: GPU-driven rendering needs a per-cell form anyway. Matches the cell grid, per-cell placement records and streaming.

Cost: conversion helpers wherever positions cross cells.

## Volumes
- **Volume**: a shape in a worldspace (box, convex, compound) plus a list of typed **properties**.
- Shapes are the collision shape types, edited the same way.

| Property  | Effect inside                                         |
|-----------|-------------------------------------------------------|
| Interior  | occludes outside, no sun or weather, own lighting     |
| Audio     | reverb, ambience, music                               |
| Weather   | local weather or fog                                  |
| Trigger   | wakes dormant things, advances a quest                |
| Territory | a faction's ground: patrols, hostility, ownership     |
| Hazard    | radiation, fire, anomalies                            |
| Water     | swimming, buoyancy                                    |

- **One volume, many properties.** A bunker can be Interior + Audio + Hazard.
- **Overlap:** each property type resolves on its own; innermost or highest priority wins per type. Different types stack.
- **Point queries** ("which volumes contain this point?") use a spatial index per worldspace.
- **Portal**: an opening on a volume's boundary (door, window, cave mouth). Open or closed.
- **Portals are records** that belong to their Interior volume: a shape on its boundary plus an open/closed state. A door entity toggles its portal.
- Portals carry **connectivity**: sound through open doors (muffled when closed), sunlight and weather through windows, AI perception through openings.
- **Leak check (required):** derived data finds openings in an Interior volume with no portal. A leak is a content error (see Content checks).

Why: one concept for every "the rules change in here" case. Streaming priority, simulation level, audio, weather and activation all read it.

## Simulation levels
The world keeps going away from the player, at less detail.

| Level        | Physics      | Data              |
|--------------|--------------|-------------------|
| **Full**     | full         | full              |
| **Coarse**   | simplified   | full              |
| **Data**     | none         | high or low rate  |

- **Full**: what the player experiences.
- **Coarse**: cheaper physics. Things still move, fall and collide.
- **Data**: pure data simulation. Two rates: **high** (nearby, important) and **low** (far, background).
- **Picked by relevance**, not distance alone: distance, on screen, within weapon or scope range, same Interior volume. A margin stops flip-flopping (e.g. up at 100 m, down at 120 m).
- **Pins** set a minimum level: companions and quest-critical NPCs stay at least Data high; a running scripted sequence stays Full until it ends.
- **Visible means hittable.** A visible actor at Data level still has cheap hit proxies that raycasts and projectiles can hit.
- **Data-level movement** follows a navigation graph with terrain height. Never free positions: nothing floats or clips when it comes back into view.

Why: factions and stories need a living world. Only the player's surroundings need physics. Scopes and long sightlines make distance alone wrong (Stalker 2's pop-in).

## Activation
Separate from level: is it running at all?

- **Dormant**: not started. No clock runs.
- **Wake trigger** (a data record): player enters a Trigger volume, discovers a location, quest stage, game date, another entity's event.
- **One way.** Once awake, never dormant again. It only drops in level.
- **No trigger = awake from the start.** Faction wars, caravans, trade.
- **Waking reads the world as it is now.** A story whose faction was wiped out sees that.

Why: a story or scripted sequence doesn't start before the player gets there. No catch-up needed: dormant things haven't started, awake things never stop.

## Navigation
Hierarchical pathfinding (HPA*): three graphs, matching the simulation levels.

| Graph          | What                                               | Used at    | Built from                          |
|----------------|----------------------------------------------------|------------|-------------------------------------|
| **Navmesh**    | walkable polygons per cell tile                    | Full, Coarse | collision (derived data)          |
| **Cell graph** | cell-to-cell connections with costs                | Data high  | the navmeshes (derived data)        |
| **World graph**| settlements, roads, landmarks; edges hold travel time | Data low | authored roads + derived links     |

- **Top-down paths.** Plan on the world graph, refine through the cell graph, navmesh only near the actor. Fine paths are computed lazily.
- **Snap on promotion.** Actor's point on its edge at the current time → nearest navmesh point. Nothing floats.
- **Vehicles** use their own lane graph.
- **Scenario points:** authored spots saying "a person can do X here" (lean, smoke, fish). Used at Full.
- **Decisions are data, behavior is Full.** Schedules and goals run at every level. Combat, cover, reactions only at Full.
- The world graph's roads are authored in the map editor.

Why: every reference game uses at least two levels. Stalker's A-Life (persistent people on a coarse graph) is closest to our goal. Rockstar's scenario points make places feel alive cheaply.

## Animation
Our own runtime in ctxlang, modeled on ozz-animation's design (jobs: sample, blend, local-to-model, IK; SoA math).

- **Graph is data:** state machines, 1D/2D blend spaces, additive and masked layers. **Inertialization** for transitions.
- Motion matching for player and companion locomotion: optional later layer.
- **Two poses per actor:**
  - **Gameplay pose:** ~15–20 bones (hit bones, weapon, head). Simulation step, fixed tick, deterministic, no IK. Headless runs only this.
  - **Visual pose:** full skeleton + foot IK + look-at. Render prep, interpolated, budgeted. Never writes data.
- **Movement is code-driven.** The character controller moves the capsule; animation follows (stride and orientation warping, foot locking).
- **Root motion** only for authored actions (lunges, vaults, paired kills), sent as a move request (one writer).
- **Events:** clip annotations (hit window, footstep) in glTF `extras` or a sidecar record. Melee hit = swept shape between two gameplay poses of the weapon bone.
- **Death:** dynamic ragdoll seeded with velocities from the last two poses. Get-up blends to a get-up clip.

| Level   | Animation                                     | Hit shapes                  |
|---------|-----------------------------------------------|-----------------------------|
| Full    | full graph at 60 Hz, visual pose by budget    | per-bone kinematic capsules |
| Coarse  | state + phase, one clip, low rate             | 2–3 capsules                |
| Data    | none; animation state is a component          | one capsule if visible      |

- **Skinning:** once per frame in a compute pass. Depth, shadows, main pass and RT read the result.
- **Visible at Data level:** vertex animation textures, impostors at the far end.
- **Bone LOD** per mesh LOD. Actors evaluated in parallel jobs.
- **Skeletons and clips are their own assets.** A few shared base skeletons; retargeting offline.
- **Compression:** ACL-style quantized clips (port the idea; ACL is C++). Release uses meshopt's quaternion filters.
- Rough budget (estimate): 50–100 full actors, hundreds reduced, thousands as vertex animation.

Why: two poses keep "render never changes data" while animation still feeds hits and melee timing. State machines are cheap (µs per actor) and deterministic.

## Visibility
Separate from level: render draws what the player can see.

- Anything visible is drawn, at a LOD for its distance: full mesh → simplified → impostor → not drawn.
- **Max view distance per kind**: terrain and landmarks far, buildings mid, actors and props near.
- Beyond physics range, render draws from data positions.

Culling:
- **GPU occlusion culling** is the general mechanism: occluder depth, then bounding boxes tested on the GPU. Indoors and outdoors, no authoring, handles dynamic objects.
- **Portals accelerate it.** No portal of an interior on screen → the whole interior is skipped in one test.
- **Fails safe.** A missing portal costs speed and sound/light leaks, never a hole in the world.

Why: open-world outdoors rules out pure portals. "No blocking bake" rules out baked visibility (Fallout 4 previs). GPU culling alone doesn't know connectivity, so portals add it.

## Terrain
- **Heightfield per cell:** 0.5 m spacing (257² samples, shared edge), 16-bit heights over the worldspace's range, a material index map, a 1-bit hole map.
- **LOD:** GPU quadtree over the worldspace, CDLOD morphing. Leaves are cells. Each node tile is one streamed asset. LOD error uses field of view, so a scope raises detail.
- **Main occluder:** terrain draws first into depth for GPU occlusion culling.
- **Caves and overhangs:** holes plus mesh kits as placements. A cave mouth is a portal on an Interior volume. No voxels.
- **Materials:** index map (two IDs + blend weight per texel) into bindless texture arrays. Height blending, triplanar on steep slopes, anti-tiling rotation, distance macro UVs. Far color and normal are derived data.
- **No runtime virtual texturing:** a scope zoom asks for pages faster than feedback can stream them.
- **Vegetation:**
  - Trees and rocks: deterministic density rules per cell (Horizon style), as derived data, with paint and exclusion overrides. Physics and nav see them. Mesh → octahedral impostor.
  - Grass and clutter: generated on the GPU each frame from the material map (Ghost of Tsushima style). No collision, no data.
  - Foliage is never an occluder.
- **Far LOD:** coarse quadtree levels of the whole worldspace stay resident (32 km world ≈ 2 MB of heights). Far forests are impostor cards.
- **Physics:** a Box3D height field per cell at full resolution: collision matches render near the player. Holes use the hole material. Foot IK raycasts against it. Material IDs drive footsteps and friction.
- **Storage:** the cell's terrain record is text and references 16-bit PNGs (heights, materials, holes).
- **Edit layer:** roads, rivers, flatten stamps, seeded erosion, material rules: text records applied by derived data.
- **Brushes are commands** (`terrain.raise`, `terrain.paint`, `terrain.query`): usable by agents.

Why: one heightfield serves render, physics, navmesh, foot IK, far GI and far shadows. Per-cell tiles match cells, streaming and positions. Precedent: Call of Duty (material index, holes), Frostbite (quadtree), Horizon (placement).

## Render pipeline
Visibility buffer → thin G-buffer → deferred lighting. Forward for transparents.

| Pass             | Technique                                                                 |
|------------------|---------------------------------------------------------------------------|
| Opaque           | meshlet raster into 32-bit ID + depth (static, foliage, grass, terrain, actors, viewmodel) |
| Material resolve | compute, tiles sorted by shading model; writes thin G-buffer (albedo, normal, roughness/metal, model + param), motion vectors, emissive; applies decals |
| Lighting         | compute deferred: clustered lights, shadows, screen-probe GI; skin SSS as a post pass |
| Transparents     | forward+: glass, water, particles; same light grid and probes             |
| RT hit shading   | same material library, reduced detail                                     |

- **One material library**, called from three places: resolve, forward, RT hits. No other material paths.
- **Materials are data:** a few shading models (default, skin, foliage, hair, eye, terrain) plus parameters. No per-asset shader graphs.
- **Explicit texture gradients** in every material from day one (visibility buffer and RT hits both need them).
- **Replayable vertices:** every deformation (wind, terrain morph, grass) is written to a buffer or is a deterministic Slang function of time and IDs. The resolve pass must reproduce it.
- **Decals** live in the clustered list and are read in the material pass.
- **AA = TAA/upscalers only** (DLSS, FSR, XeSS, MetalFX). No MSAA. Transparents write a reactive mask.
- **Viewmodel:** in the same visibility buffer, flagged, warped in view space (own FOV). The same warp in every pass (raster, resolve, motion vectors, RT). A hidden world body casts shadows and is in the RT scene. Its screen coverage doesn't change against walls: it never clips into them.
- **TAA** with a sharpen pass (RCAS). Every temporal pass (TAA, GI history, exposure) is tested in motion (see Testing).
- The pass-by-pass contract (buffers, order, formats): `engine/render_vk/PIPELINE.md`.
- **Culling:** the ID pass is phase two of two-phase occlusion culling; its depth feeds the depth pyramid and GI.
- **One path for Vulkan and Metal.** Screen probes, denoisers and MetalFX read the G-buffer from memory, so on-chip G-buffers save nothing. Metal only tunes: alpha-tested after opaque, memoryless transient targets, lower internal resolution + MetalFX on M1/M2.

Why: material cost once per pixel, best with dense foliage and small triangles. GI and upscalers need the G-buffer anyway. Precedent: idTech 8, Unreal 5, Horizon Forbidden West (foliage).

Rejected: forward+ for opaque (material cost × overdraw in foliage), classic deferred (writes the G-buffer per overdrawn fragment), MSAA (upscalers want jittered input).

## Lighting
- **Lights:** one world-space clustered light grid, used by screen shading and GI ray hits.
- **GI (idTech 8 / Frostbite model):**
  - Ray queries from cascaded probe clipmaps (irradiance + depth moments, probes pushed out of walls).
  - A hashed world radiance cache (keys include cell coordinates).
  - Screen probes for the final gather.
  - ~2–3 ms in two shipped engines. No bake. Time of day only changes radiance; the caches converge.
  - **History seeding:** a screen probe with no history (a fast turn just brought it on screen) trusts the world probes only as far as they agree with the frame's own light (fully within half a stop per channel, not at all past one). Without this, a building that isn't an Interior volume flashes outdoor light through its walls on every turn.
- **Interiors:** each Interior volume gets its own probe volume: no leaks through walls. Sun enters through real openings (portals). A closed door is toggled in the RT scene.
- **Eye adaptation:** a histogram of the picture's log luminance; the mean of its 50th–95th percentiles is driven toward a target. The factor on the game's exposure stays between 1× (never darker than outdoors) and 8× (a lightless room stays dark), moving at a set rate over game time. Required with GI: interiors get a hundredth of the outdoor light.
- **Specular:** screen-space reflections, then a ray into the radiance cache.
- **Shadows:** ray-traced for the sun and point lights (the slice replaced cascades and the shadow atlas: RT is required anyway, and RT depth matched raster on every compared pixel). Terrain heightfield shadows for distance; screen-space contact shadows. Point-light shadows are hard-edged: soft shadows are open.
- **Sky:** Hillaire 2020 atmosphere (MIT reference to port). It also feeds GI miss rays.
- **Clouds:** raymarched, driven by a weather map (Nubis style), with a cloud shadow map. **Fog:** froxel volumetric.
- **Weather drives:** cloud cover, fog density (Weather volumes), wetness (albedo, roughness), lightning.
- **Terrain in GI:** near as coarse BLASes; far rays march the heightmap mips. Beyond probe range: sky irradiance + terrain AO (derived data).
- **RT scene:** BLASes are built at stream-in under a per-frame budget (not cacheable on disk). Near skinned actors refit per frame; far actors and foliage use opaque proxies.

Why: no bake, native time of day, proven cost. Visibility buffer fits GPU-driven culling.

Rejected: lightmaps (bake), virtual shadow maps (a moving sun invalidates every page), software Lumen-style SDF GI (Stalker 2's cost), a software-trace fallback (RT is required).

## Assets
- **Development** loads loose source files plus the derived data cache. Hot reload works on them.
- **Release** reads optimized assets from a few large **archives**.
- Same loader seam for both. The game doesn't know which it reads.

Derived data cache:
- Everything computed from source (LODs, impostors, mips, BCn textures, cell manifests, nav data) lives in one cache, keyed by content hash.
- Built incrementally in the background. Missing entries are built on demand.
- **Development and release use the same cache.** Release only packs it into archives.

Why: playtests run the same streaming, LOD and memory path that ships. A large world can't be shown in development without LODs and manifests.

Streaming is per asset, not per cell:
- **Archives are storage, not the load unit.** The game reads single entries by the archive's table of contents.
- **The unit is an asset at a detail level.** Mesh LODs and texture mips load separately. Far things load only low detail.
- **Residency manager:** counts users per asset, keeps memory in budget, evicts unused, prioritizes by distance and visibility.
- **Cell manifests:** each cell record lists the assets it references (derived data). The streamer prefetches ahead of the player.
- **Disk order follows the world.** Assets used near each other sit next to each other: mostly sequential reads.
- **Async reads** behind one seam: IoRing (Windows), io_uring (Linux), dispatch_io (macOS).
- Always-needed assets (player, UI, common props) stay loaded.

Why: no duplicated shared assets, no shared-bundle graph, and distant cells never load full detail. Precedent: Bethesda archives, Unreal IoStore.

Cost: the residency manager is real work, but a memory budget needs it anyway.

## File formats
No formats of our own. We pick a strict subset of existing ones and write the conversion to release form.

| Kind     | Format | Development           | Release                                   |
|----------|--------|-----------------------|-------------------------------------------|
| Models   | GLB    | as exported (Blender) | quantized, meshopt-compressed, LODs       |
| Textures | KTX2   | any                   | BCn (BC7, ...), Zstd supercompression     |
| Audio    | Opus   | Ogg Opus              | Ogg Opus                                  |
| Archives | zip    | none (loose files)    | stored (uncompressed), aligned entries    |

- **One GLB per asset.** One stable ID, one file to edit and reload.
- **Textures are separate KTX2 files**, referenced by models. Never embedded: shared textures would be copied.
- **Release GLB extensions:** `KHR_mesh_quantization`, `EXT_meshopt_compression`, `MSFT_lod`.
- **One loader, one subset.** Anything outside the subset is a clear error.
- **Game data in a model** (sockets, ...) uses glTF extensions or `extras`. Collision does not live here (see Collision).
- **No Basis Universal.** Desktop reads BC7 directly; transcoding costs load time and quality.
- **Archives are zip.** Entries are already compressed; aligned entries map straight into memory. Any tool or LLM can list one.

Why: no format to invent, document or write tools for. glTF and KTX2 are built to be close to GPU-ready.

## Collision
- **Collision is its own record**, not part of the model. `chair.collision` references the chair model by ID.
- Authored in the **physics tool**, not Blender.
- Holds shapes plus physics properties: mass, center of mass, surface material, joints.

| Shape         | Use                               | Cost      |
|---------------|-----------------------------------|-----------|
| Sphere        | small props, projectiles          | cheapest  |
| Box           | crates, walls, buildings          | cheap     |
| Capsule       | characters, limbs                 | cheap     |
| Convex hull   | irregular props (rocks, furniture)| moderate  |
| Triangle mesh | terrain, static architecture only | expensive |

- **Compound:** a collision record can combine several shapes.
- **Moving bodies never use triangle meshes.**
- **Collision is never the render mesh.** A triangle-mesh collider is a simplified copy.
- **Stale check:** the record stores the model's bounds or content hash. Tool and loader warn on mismatch.
- **Release:** collision records are their own archive entries. Physics loads them without the model.

Why: collision is physics data, the mesh is render data. Coarse simulation needs collision without meshes. A re-export from Blender can't wipe it.

## Scripting
- No embedded scripting language. **All logic is ctxlang.**
- **Records hold content, code holds logic.** Records: text, numbers, placements, quest stages and objectives, dialogue lines. Conditions and effects are ctxlang functions that records name (`when = @mara_trusts_player`). No condition vocabulary or expressions in records.
- Logic reads and changes data only, never physics or render.
- Scripts hold no state between steps (see Saves).

Hot reload of code:
- **Host and module.** The engine (render, physics, platform, data machinery) is the host. Game logic is a **reloadable module** (a shared library). The host owns the World's memory and calls the module's exported functions.
- **On a change:** rebuild the module, copy it under a new name (Windows locks loaded DLLs), load it, look up its exports, unload the old one, rebuild anything that held the old module's fn values (codecs).
- **Layout change** (a component's schema hash differs): save a delta, reload, load the delta. Saves are the migration path.
- **Module rules:** no globals, no statics, no pointers into the module's memory kept in the World. This is "no hidden state", made enforceable.
- **Target:** edit → running game in about a second. Compile speed of the module decides it.
- **Fallback until built:** hot restart (save a delta, restart, load it). Works today; 1–2 s and the window reopens.
- **Release** links the same module statically.

Needs from ctxlang (queued as a language task): build programs that produce shared libraries (`.dll`/`.so`/`.dylib`), and std functions to load one, find a symbol and unload it, behind a capability.

Why: one language, typed, debuggable, no binding layer. With fast reload a tweak costs the same as editing data. "No hidden state" makes reload a swap of functions; saves already migrate layouts.

Rejected: a condition vocabulary in records (grows into a bad scripting language: Bethesda's hundreds of condition functions still needed Papyrus), an expression language in records (that is a scripting language), an embedded interpreter for development (two execution engines that can disagree; slower).

## Tools
Built as we go. Modular, not one editor that does everything (Unity).

- **Tools are separate executables.** Asset manager, map editor, physics tool, dialogue editor, ...
- **Physics tool:** pick a model, place shapes on it, or import a mesh as collision. Auto-generate (fit primitives, convex decomposition via V-HACD/CoACD). Drop-test in a preview.
- **Shared code is packages.** Data model, render, UI. Each tool is a thin program on top. The map editor's 3D view is the engine's render layer.
- **Data on disk is the only connection.** Tools never call each other.
- **Stable IDs, not paths.** Renaming or moving a file breaks no references.

Why: each tool stays small and focused. Precedent: Source engine (Hammer, Model Viewer, Faceposer).

## UI
**One UI system for the game and the tools: the repo's `ui/` framework.**

- `ui/` core: immediate mode, layout, widgets, focus, input, scrolling. Needs std alone; runs headless.
- Output is a **draw list** (plain data). A **Vulkan backend** in `render_vk` draws it, replacing the HUD pass.
- Stable widget paths: tests, scripts and agents drive the UI by command (LLM access).
- Text is shaped by **HarfBuzz**. Rasterizing sits behind `ui/`'s `TextProvider` seam (metrics, shape, rasterize):

| Provider              | For                                              |
|-----------------------|--------------------------------------------------|
| **FreeType coverage** | small flat text: HUD body, menus, all tool UI (hinted, sharpest below ~16 px) |
| **SDF**               | large, animated, outlined, glowing or in-world text (one atlas for every size) |

- SDF glyphs start with FreeType's own SDF render mode (2.11+): no new library. MSDF (sharp corners) only if needed; msdfgen is C++, so it would run offline as derived data.
- **Localization:** not built now. HarfBuzz shaping and text as records keep it a content task, not an engine change.

Game UI additions (to `ui/` itself, so tools get them too; built on its image kind, no new GPU path):

| Addition                          | Why                                                     |
|-----------------------------------|---------------------------------------------------------|
| **9-slice** (fixed corners; edges/center stretched or tiled) | ornate panels and buttons at any size |
| **Tweens** (position, scale, opacity, color; easing)         | menus that slide, pulse, bounce        |
| **Gradients and masks**                                      | health bars, fades, vignettes          |
| **Render-to-texture views**                                  | 3D item previews, portraits, map       |
| **Per-widget effect shaders** (glow, dissolve, scanlines)    | UI that feels part of the game         |
| **UI sounds** on a widget's style (hover, click, open)       | responsive feel                        |
| **Controller navigation** (directional focus)                | pad play; `ui/` has focus already      |
| **Themes as data records**                                   | restyle without code; agents edit them |

- Render-to-texture needs the renderer; effect shaders need the Slang material path. The rest is `ui/` alone.
- Precedent: `ui/` already draws KOTOR's segmented borders as runs of image pieces; 9-slice generalizes that.

Why: the framework is the expensive part, and it exists and is tested. Coverage and SDF glyphs each win at different jobs; the seam lets both live side by side.

Rejected: the 8×8 bitmap font (ASCII only, fixed width), a separate game UI with SDF fonts (duplicates `ui/`'s layout, widgets and input for no gain).

## Playtesting
- **Hot reload.** The game watches data files and reloads what changed.
- **No blocking bake.** Derived data builds in the background, incrementally (see Assets).
- **Play from here.** The map editor starts the game at its camera, in its worldspace.
- **Start from a state.** A playtest can begin at any quest stage or faction standing.

Why: Source's weak spot was a slow compile before every playtest. Data-first design makes reload cheap: the game is engine plus data.

Risk: tools drift apart in look and duplicate code. Shared packages are the fix, designed deliberately.

## Content checks
Content can break the plan silently: the slice's cabin was built without the Interior volume PLAN requires, and only play-testing found it.

- **Checks run as derived data** and as tests: every content error names the record by ID, file and line.
- **Required checks:** portal leaks (an Interior opening with no portal), every enclosed walkable space is an Interior volume, references resolve, collision records match their model (stale check), placements sit on the ground or are marked otherwise.
- A failing check blocks a release build; in development the editor and agents are told.

Why: rules that live only in PLAN.md are broken by content without anyone noticing.

## Testing
- **Iteration speed first.** The default suite is fast (minutes): build checks, unit tests, short scripts that start at the spot that matters. Test what you changed.
- **Long tests are opt-in** (world walks, tours, windowed pacing, soak, fuzz): run them only when a change is likely to break what they cover. Never as a routine final step.
- **Visual checks are the user's:** hand over a build and screenshots rather than proving looks with long automated runs.
- **Validation layers on** in every test that renders; any error fails it.
- **Every metric proves it can fail:** each test also runs on a known-bad input and must fail there (precedent: the terrain seam test scores a drawn-in seam 1.94 against a limit of 1.25). The slice had tests that passed while measuring nothing.
- **Temporal passes are tested in motion:** shots mid-turn and mid-walk compared with settled shots at the same pose, not only settled frames.
- **Headless dumps are the determinism oracle:** rendering changes never change them.

## Determinism
**Required: same machine, same build.** Same starting state plus same inputs gives byte-identical results.

- **What it buys:**
  - the test oracle for unattended work: an identical dump proves a change kept behaviour
  - reproducible bugs: a script that triggers one triggers it every time
  - save/load proof: save, load and continue equals running straight through
  - layer proofs: rendering and streaming timing never change simulation
- **What it costs:** fixed tick; no wall clock or hash-order iteration in simulation; I/O timing never decides anything (the simulation waits for collision); GPU results never feed simulation.
- **Not required: cross-platform determinism** (same results on Windows, Linux and macOS). See Out of scope.

Why: single-player needs determinism only as a testing tool, and one machine gives all of it. Skyrim and Fallout aren't deterministic at all.
- **Isolated builds:** each parallel worker (person or agent) builds to its own output, so no one locks another's files.
- **Windowed timing tests keep their window on top** (a covered window is paced at 64 Hz by Windows).

Why: each rule comes from a real miss in the slice (`engine/slice/FRICTION.md`).

## LLM access
Every tool and every part of the engine is usable by an LLM.

- **No UI-only actions.** Every tool action is also a command. The UI is one front end over the commands.
- **Records are text.** Quests, cells, placements, factions: readable and diffable. Binary forms are derived from them. Textures, meshes and sounds stay in their own formats.
- **The game runs headless.** Start from a state, step time, query data, take a screenshot.
- **Output is structured.** Logs and errors name records by stable ID.

Why: an agent can build content, playtest and debug the same way a person does.

## Out of scope
- **Mod support.** Not a goal. Scripts need no sandbox.
- **Direct3D 12.** Vulkan covers Windows at the same performance. Can return behind the seam if a concrete need appears.
- **Intel Macs.** Apple has ended Intel support, and their GPUs are too weak for this class of game.
- **PC GPUs without hardware ray tracing** (GTX 10/16, RX 5000). GI is ray-traced; a second software-trace path would double the GI work.
- **Cross-platform determinism.** Single-player doesn't need it: same-machine determinism gives every testing benefit. It would cost compiler guarantees (no FMA contraction, fixed operation order) and our own math instead of libm. Revisit only if lockstep multiplayer or replays shared between machines become goals.

## Open questions
- **Navmesh generation:** port Recast (C++, ~10k lines) to ctxlang, or write a simpler voxel-based generator of our own?
- **Slang → Metal ray tracing** (biggest risk to one shader source): Slang lists RT acceleration structures as unsupported on Metal. Trial early. Fallback: hand-written MSL for the trace shaders?
- **Virtual texturing:** revisit if terrain decals (roads) make per-pixel material cost too high.
- **Grass in the visibility buffer:** vertex re-fetch for pixel-sized grass misses cache (measured 1.56× at medium density). Profile early; fallback is a forward grass pass.
- Which third-person pieces besides vehicles?
- **Upscaler:** FSR, DLSS, both, or none? The full pipeline costs ~2 ms at 1440p on an RTX 4090; measure the minimum-spec GPU first.
- **Soft shadows** for point lights: more rays, or a denoiser?
- Live link: do tools talk to a running game over a local socket, so edits show without a restart?
