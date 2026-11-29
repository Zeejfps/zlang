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

## Platforms
- Desktop only: Windows, macOS (Apple Silicon and Intel), Linux.

## Rendering
- Native API per platform: **Direct3D 12** (Windows), **Vulkan** (Linux), **Metal** (macOS).
- One seam: the render layer above it never knows which backend runs.
- Shaders are written once in **Slang**. The Slang compiler emits DXIL (D3D12), SPIR-V (Vulkan) and MSL (Metal).

Why: each platform's own API gets the best performance and tooling. One shader source keeps three backends in step.

Metal from ctxlang:
- **No C or Objective-C code.** ctxlang calls the Objective-C runtime directly (`objc_msgSend`, `sel_registerName`, `objc_getClass`), like Apple's `metal-cpp`.
- Each call casts `objc_msgSend` to its exact type (`@cast(extern fn{C} -> R, ...)`). Never called as variadic.
- Selectors looked up once at startup.
- Manual retain/release, plus an autorelease pool per frame.
- Avoid block-taking APIs: wait on fences/events instead of completion handlers.
- **Both Apple Silicon and Intel Macs.** On Intel, large struct returns use `objc_msgSend_stret`.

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
- **Large worlds:** precision far from the origin?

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

Why: Skyrim/Fallout load doors come from old memory limits, not design. Stalker 2 shows seamless feels better. Worldspace in the data model now is cheap; adding it later touches every system.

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
- **Picked by distance**, with a margin against flip-flopping (e.g. up at 100 m, down at 120 m).
- **Pins** set a minimum level: companions and quest-critical NPCs stay at least Data high; a running scripted sequence stays Full until it ends.

Why: factions and stories need a living world. Only the player's surroundings need physics.

## Activation
Separate from level: is it running at all?

- **Dormant**: not started. No clock runs.
- **Wake trigger** (a data record): player enters an area, discovers a location, quest stage, game date, another entity's event.
- **One way.** Once awake, never dormant again. It only drops in level.
- **No trigger = awake from the start.** Faction wars, caravans, trade.
- **Waking reads the world as it is now.** A story whose faction was wiped out sees that.

Why: a story or scripted sequence doesn't start before the player gets there. No catch-up needed: dormant things haven't started, awake things never stop.

## Visibility
Separate from level: render draws what the player can see.

- Anything visible is drawn, at a LOD for its distance: full mesh → simplified → impostor → not drawn.
- **Max view distance per kind**: terrain and landmarks far, buildings mid, actors and props near.
- Beyond physics range, render draws from data positions.

## Assets
- **Development** loads loose files. Hot reload works on them.
- **Release** reads optimized assets from a few large **archives**.
- Same loader seam for both. The game doesn't know which it reads.

Streaming is per asset, not per cell:
- **Archives are storage, not the load unit.** The game reads single entries by the archive's table of contents.
- **The unit is an asset at a detail level.** Mesh LODs and texture mips load separately. Far things load only low detail.
- **Residency manager:** counts users per asset, keeps memory in budget, evicts unused, prioritizes by distance and visibility.
- **Cell manifests:** each cell record lists the assets it references (computed at build). The streamer prefetches ahead of the player.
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
- **No required bake step.** Slow steps (lighting, navmesh) are optional or incremental.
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

## Open questions
- Which third-person pieces besides vehicles?
- Large-world precision: per-cell local coordinates, or move the origin with the player?
- Fast script iteration: run ctxlang in the engine (interpreter), or reload compiled modules while the game runs?
- Live link: do tools talk to a running game over a local socket, so edits show without a restart?
