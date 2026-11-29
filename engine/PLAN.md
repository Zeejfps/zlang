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
- **One schema, two encodings:** text (authored data, hand-written test states) and binary (saves, release archives). One reader for both. `dump` turns binary into text.

Why: definitions are shared, so a fix reaches every use. Tables fit data-first and serialize per table. IDs make saving trivial; 64 bits never runs out (Bethesda's runtime FormIDs do).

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
- **Hot reload:** reload definitions and placements, reapply the delta.

Why: small saves; authored fixes reach existing saves for anything untouched. No saved script stacks (Skyrim's Papyrus bloat).

Rejected: full snapshot (grows forever, fixes never reach saves), event log as the save (load time grows, code changes break it). The event log stays a debug and test tool.

## Platforms
- Desktop only: Windows, Linux, macOS (Apple Silicon only).

## Rendering
- Two backends: **Vulkan** (Windows, Linux), **Metal** (macOS).
- One seam: the render layer above it never knows which backend runs.
- **GPU-driven:** bindless resources and indirect draws. The GPU decides what is drawn (see Visibility).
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
- Deterministic across thread counts and platforms: replays, tests, agent playtests.
- Has our shapes: sphere, capsule, convex hull, triangle mesh, height field.
- Continuous collision and contact events. Events fit "physics decides what happened".

Risk: alpha (0.1). Thin docs and tests.

Trial before committing (bind to ctxlang, then check):
- **Vehicles:** built in, or built on raycasts?
- **Character controller:** good enough for first person?
- **Large worlds:** can its local frame's origin shift cheaply (see Positions)?

Any dealbreaker → Jolt (mature, has all three, but C++ with third-party C wrappers).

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
- Portals carry **connectivity**: sound through open doors (muffled when closed), sunlight and weather through windows, AI perception through openings.
- **Leak check:** derived data finds openings in an Interior volume with no portal. The editor (and agents) are told.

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
- No embedded scripting language. Everything is ctxlang.
- **Content is data first.** Quests, dialogue conditions, faction relations are records, not code.
- Logic that remains is ctxlang. It reads and changes data only, never physics or render.
- Scripts hold no state between steps (see Saves).
- May be revisited.

Why: one language, one memory model, types end to end. Avoids a binding layer and cross-language debugging.

## Tools
Built as we go. Modular, not one editor that does everything (Unity).

- **Tools are separate executables.** Asset manager, map editor, physics tool, dialogue editor, ...
- **Physics tool:** pick a model, place shapes on it, or import a mesh as collision. Auto-generate (fit primitives, convex decomposition via V-HACD/CoACD). Drop-test in a preview.
- **Shared code is packages.** Data model, render, UI. Each tool is a thin program on top. The map editor's 3D view is the engine's render layer.
- **Data on disk is the only connection.** Tools never call each other.
- **Stable IDs, not paths.** Renaming or moving a file breaks no references.

Why: each tool stays small and focused. Precedent: Source engine (Hammer, Model Viewer, Faceposer).

## Playtesting
- **Hot reload.** The game watches data files and reloads what changed.
- **No blocking bake.** Derived data builds in the background, incrementally (see Assets).
- **Play from here.** The map editor starts the game at its camera, in its worldspace.
- **Start from a state.** A playtest can begin at any quest stage or faction standing.

Why: Source's weak spot was a slow compile before every playtest. Data-first design makes reload cheap: the game is engine plus data.

Risk: tools drift apart in look and duplicate code. Shared packages are the fix, designed deliberately.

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

## Open questions
- **Actors:** animation (feeds physics and logic, so not render), shared skeletons and clips as their own assets, AI, world-wide navigation graph.
- **Lighting and time of day:** fully dynamic implies dynamic GI or a flat-ambient look. Biggest renderer cost.
- **Terrain:** format, LOD, editing.
- Which third-person pieces besides vehicles?
- Fast script iteration: run ctxlang in the engine (interpreter), or reload compiled modules while the game runs?
- Live link: do tools talk to a running game over a local socket, so edits show without a restart?
