# engine/nav

Navigation (PLAN.md, Navigation; WORLD_DESIGN.md, Navigation): navmesh tiles generated from collision, the cell graph, the world graph, top-down HPA*, snap on promotion, scenario points. Namespace `nav`. Imports `world`, `math` and std only: no physics, render, data or game. Records reach it through plain structs (the tool's adapter, `engine/trials/nav_tool/inputs.ctx`).
Proof: `bash engine/slice/tests/world/nav.sh` (the tool `engine/trials/nav_tool`; its `#test`s and this package's `nav_test.ctx`).

## Files
- `shape.ctx`: the input (`Agent`, `Obstacle`, `TileInput`) and the shared geometry: a vertical line through a box, capsule or sphere; footprints; square-to-footprint distances.
- `generate.ctx`: the generator (`build_tile`) and the input's canonical bytes (`write_input_bytes`, what a tile is keyed by).
- `tile.ctx`: `Tile` and its file. `set.ctx`: loaded tiles linked across edges (`TileSet`). `query.ctx`: heights, nearest point, A* + funnel + straightening, segment walks.
- `cellgraph.ctx`: entrances, in-cell costs, the cell graph's search and file. `worldgraph.ctx`: sites, roads, derived links, file. `route.ctx`: `find_route`, `refine_leg`, `locate_on_route`, `snap_on_promotion`. `scenario.ctx`: scenario points.

## Decision: our own span generator, not a Recast port
- **Decided:** our own generator (PLAN's open question, Navmesh generation). **Plan change proposed** (friction world_nav.md): the open question closes with this.
- Why:
  - The world is a heightfield plus boxes, capsules and spheres. A column's spans are exact from shapes (a line through a box is a slab test); Recast rasterizes triangles into voxels and loses up to a voxel to conservative rasterization, then erodes.
  - Clearance is exact instead of eroded: a column is walkable only if no shape reaching into the agent's body lies within the agent's radius of the column's **whole square** (exact distance, square to footprint). Every point of every polygon is a place the agent's centre can stand (the snap test measures it: clearance >= 0.350 m). Recast's erosion is a distance field on voxel centres; its contours are then simplified, which moves edges toward walls.
  - Polygons are rectangles of whole columns: convex, exact, no contour tracing, simplification, triangulation or detail mesh. Heights come from the ground itself (the terrain's bilinear, a box face's plane), not from a detail mesh: a snapped point is within float error of the floor under it (measured |dz| = 0).
  - Size: the generator and its shapes are 960 lines, the whole package (queries, graphs, routes, files) about 3,300 with comments; PLAN counts Recast at about 10,000 lines of C++ before Detour's queries and a port's tests.
  - What Recast gives that we don't need: triangle soups (PLAN, Collision allows triangle meshes for static architecture; the slice has none, and a triangle would be one more shape: a line through it is a test like a box face's), watershed regions, detail meshes, off-mesh links, the tile cache's obstacle carving, crowds. Excluded below where it matters.
  - The cost: more polygons than Recast's simplified ones (1,712 rects a tile on average, 293 to 4,980), and staircase edges on diagonal walls (the funnel and straightening make paths straight anyway).
- **Overhangs and roofs:** a column holds several floors (every merged span's top). The mine's corridor floor under its roof is one floor and the mound over it another; each has its own head room, so the corridor and chamber are walkable under the roof and the mound top is a separate surface. The cabin's doorway (1.2 m, diagonal on the grid) is walkable through its 0.5 m of slack: columns of 0.125 m keep a 4-connected strip inside a diagonal band of 0.32 m (0.25 m columns would not).

## The generator (`build_tile`)
1. Columns: the cell in 1024 x 1024 columns of 0.125 m and a ring of one column around it (the neighbours' edge columns).
2. Spans: the terrain from below; each shape's crossing of the column's centre line; overlapping ranges merge. A span's top is a floor: the terrain, a box face, or a round top (never walkable).
3. Walkable: head room of the agent's 1.8 m; slope under 50 degrees (terrain tested 0.5 degree under it at the centre and four corners; a box face by its normal); no shape within 0.35 m of the whole square whose height range reaches into the body (over the step less 0.12 m, under the head plus 0.1 m: the floor under a square varies by 0.105 m on a 50-degree slope).
4. Links: to each 4-neighbour's floor within the 0.35 m step whose head room overlaps by 1.8 m, kept where both sides name each other.
5. Islands under 12 m² that don't reach the cell's edge are dropped (rock tops).
6. Rects: each row's runs (one surface, inside 128-column blocks), merged north while the run above spans the same columns and links to them; at most 16 m a side.
7. Links between rects; portals on the cell's edges where edge columns link to the ring.
- **Exact on the grid:** column centres and corners are binary fractions, the local terrain is world::sample_height's arithmetic, so two tiles compute the same floors at their shared edge, and a tile built alone (its cell, its neighbours' shapes within 1 m, the terrain around) is the world's tile byte for byte (tested).
- Agent: radius 0.35 m, height 1.8 m, step 0.35 m, slope 50 degrees (GAME.md, Player numbers; engine/slice/app/sync.ctx). Fixed in a tile's head; another agent is another set of tiles (excluded: the slice has one walker size).

## Input (what the tool reads, as the game does)
- Statics: `placement` records whose collision record is `static`, each shape at the placement's pose (sync.ctx's `add_statics`, `make_shape`: a short capsule becomes a sphere).
- Scatter: each cell's rules expanded as `engine/slice/terrain/store.ctx`'s **`expand_cell`** does (its rules in file order, each clear of the same cell's earlier instances only, over the cell and its neighbours' terrain), the rules read as `rules.ctx`'s `read_rule`; the instances' collision yawed and scaled as sync.ctx's `fill_physics`. Mirrored, not called: that directory isn't a library a tool can build alone (its render-side files).
- Left out: dynamic, kinematic and character bodies (crates, barrels, the sentinel): they move. Why: a static navmesh carves static collision; a moved crate would leave a hole. Steering around them is the walker's (excluded: no Full-level walker yet).

## Tiles and the derived cache (`engine/slice/out/derived/nav/`)
- `tile_<cx>_<cy>.navt`: a **cache entry, not an asset format**: magic, `TILE_VERSION`, the input's key, the agent, counts, the arrays little-endian, FNV-1a 64 of all before it at the end; `decode_tile` checks sizes, hash and every index.
- `cellgraph.navg`, `worldgraph.navw`: the same shape. `nav.rec`: the index (a `nav_tile` record per cell: file, key, bytes, rects).
- Keys: engine/stream's XXH64 (`start_key`, `add_bytes`) over `write_input_bytes`: the tile version, the agent, the cell, its 264 x 264 local terrain samples, every obstacle that reaches it. A tile is rebuilt only when its file's key differs: a changed collision record or terrain tile rebuilds exactly the tiles it reaches (tested: the campfire's box changed rebuilds 1 of 256). Code isn't hashed: bump `TILE_VERSION`, `GRAPH_VERSION` or `WORLD_VERSION` with any change to what they make.
- The cell graph is keyed by every tile's key, the world graph by the road records' bytes, the cell graph's key and the tiles' keys (its heights are the terrain's).

## Queries (`TileSet`)
```
new_set{ heap }  add_tile{ &set, tile }  add_tiles{ &set, tiles }  remove_tile{ &set, cx, cy }  free_set
find_nearest{ set, terrain, pos, radius } -> ?NavPoint          (3D: the floor's height counts)
sample_height{ set, terrain, pos } -> ?f32                       (the floor under pos on the navmesh)
find_path{ &set, terrain, from, to, snap, &out } -> !PathResult  (A* over rects, funnel, straightened)
is_walkable_segment{ set, terrain, from, to } -> !bool           (walks the segment rect to rect)
```
- Heights from the ground: a terrain rect's floor is world::sample_height there, a box rect's its face; within a step over that, a shape's top (a floor's edge). `terrain` is the caller's (the game's held cells).
- A*: cost through each portal at its point nearest the last one (tighter than midpoints on large rects); funnel; then corners dropped while the straight walk stays on the navmesh.

## Cell graph, world graph, routes
- **Cell graph:** an entrance is a run of crossable columns on a shared edge (at most 16 m; its middle column the crossing point); an edge joins two entrances of one cell with the navmesh path length between them (Dijkstra over the tile, funnel, straightened). 3,914 entrances, 109,026 edges.
- **World graph:** sites (settlements, landmarks) and roads: each road the Catmull-Rom curve through its way points that terrain_tool carves (`field.ctx`, `trace_path`), from its `from` site's centre to its `to` site's, every point on the ground; time = length / 4.5 m/s. Derived links: each site's centre snapped to the navmesh (its anchor) and the anchor's path lengths to its cell's entrances.
- **HPA\*:** `find_route` plans both ways at once and keeps the faster: by road (onto the nearest road point through the cell graph, Dijkstra along the roads, off at the one nearest the goal) or across country (the cell graph; 3 m/s). Why the speeds differ: a traveller keeps to roads unless a shortcut saves a third. Ends attach exactly through a loaded tile, else by straight lines x 1.25. `find_route_across`: the cell graph only.
- **Legs:** road pieces of at most 32 m and one leg per cell crossed: `refine_leg` replaces one leg's line with its navmesh path, lazily, near the actor, keeping the leg's times.
- **`locate_on_route{ route, time, ground }`:** on the leg's line at constant speed, z from `ground` (the caller's: never off the line, never off the ground).
- **`snap_on_promotion{ set, terrain, route, time, ground, radius }`:** that point, then the nearest navmesh point (PLAN: "Nothing floats").

## Scenario points
- Records `scenario` (`engine/slice/content/world/scenario.rec`, #8100-#81ff): `pos`, `facing` (radians from east), `actions` (`lean`, `sit`, `warm_hands`, `sell`). Six at the outpost: three by the fire, the cabin's wall and hearth, a lamp post.
- `check_scenario` (on the navmesh: a floor within 5 cm horizontally), `find_free_scenarios{ points, busy, pos, radius, actions, into }` (nearest first).
- An authored point stands 0.53 m from what it touches (radius + half a column's diagonal), so its column is walkable whole.

## What the game calls
- **Full-level walking:** keep a ring of tiles in a `TileSet` (simulation data: stream them as the terrain's tiles, `add_tile` / `remove_tile`); `find_path` (or `refine_leg` of the actor's route) for the corners; walk them with the character controller; `is_walkable_segment` to skip ahead; `find_free_scenarios` and walk to the point, face `facing`.
- **Data-level movement:** `find_route` once (no tiles needed: µs); each tick `locate_on_route{ route, time, ground = terrain::sample_ground }`; never refine.
- **Promotion:** `snap_on_promotion` with the ring loaded; place the body there; `refine_leg` the current leg and walk on.
- Load the graphs at start (`decode_cell_graph`, `decode_world_graph`: 1.4 MB and 40 KB); tiles stream.

## Measured (`nav.sh`, this machine)
- World build: 256 tiles, 57 s of work in 7.4 s on 8 workers (223 ms a tile, 139..274); cell graph 3.2 s; world graph 6 ms; up to date in 0.8 s. A tile alone: 220 ms.
- Tiles: 293..4,980 rects (1,712 mean), 18..242 KB (94 KB mean), 24.1 MB in all.
- Queries: `find_path` 39 m near the outpost 0.09 ms; 121 m across a cell edge into the mine 0.07 ms; 1,027 m outpost to Redbrook in one A* over the world 4-5 ms. Coarse routes: by road 0.25 ms, 1.5 km across country 0.3 ms.
- Outpost to Redbrook by road: coarse 1,063 m against 1,045 m of road records (+1.7 %: the outpost centre to its road's start), refined 1,063 m.
- A ring of 25 tiles: 3.1 MB of tiles, buckets, links and A* scratch.

## Excluded
- Dynamic obstacles in the navmesh (above). Off-mesh links (jumps, ladders): the slice has none to jump. Several agent sizes: one walker size.
- A tilted box blocks its whole height range (conservative; the slice's tilted boxes are roofs and the mine's mound, all overhead).
- The vehicles' lane graph (PLAN): the slice has no vehicles.
- The cell graph's costs per cell are not cached apart: a changed tile rebuilds the whole graph (3.2 s). Why: cheaper than its bookkeeping at this size.

## Tests
- `kotor/tools/ctxc test engine/trials/nav_tool nav_tests` (`nav_test.ctx`, synthetic cells): flat ground is 64 rects of 16 m; a turned pillar and a trunk are cut out by the radius exactly (every rect >= 0.35 m from them); a sealed room has no path and one with a door has; a plateau behind cliffs has no path; two tiles agree on their edge and a path crosses it around a wall; a tile survives its file and a flipped byte is caught; the input's bytes see one height and one millimetre.
- `bash engine/slice/tests/world/nav.sh`: unit; build (numbers); deterministic (a second full build byte-identical); cache (up to date; one collision record changed rebuilds one tile); tiles; borders; alone; road; cross; checker; sealed; island; portal; snap; interiors; scenarios; numbers; picture. Each with its control (engine/trials/nav_tool/proofs.ctx's head).
- Pictures (`engine/slice/out/nav/`): `cell_0_0.png` and `crop_outpost.png` (the cabin's floor walkable through its door, the fire and Mara cut out, crates outlined, not carved), `cell_-1_0.png` and `crop_mine.png` (the corridor and chamber walkable under the roof), a forest cell, `world.png` (cell graph entrances, roads, sites, the road route and a route across country).
