# Asset pipeline standard

What every model of the living-world build must be, and how it is checked. Binds the art team: the art director (STYLE.md: the look), modellers (Blender 5.2 scripts), the pipeline (this file, RIG.md, `engine/trials/asset_check`). The existing pipeline (lib.py, build.py, build_assets.sh, the materials table): [README.md](README.md). Rigged characters: [RIG.md](RIG.md). PLAN.md sections: File formats, Collision, Assets, Content checks.
Doc style: PLAN.md's (bullets, one idea per line, decisions carry a `Why:`). Every rule here names the check that enforces it; a rule with no check says so.

## Export and the GLB subset
- **One GLB per asset**, written by a Blender 5.2 script through `lib.export` (`lib.EXPORT_OPTIONS`: engine/gltf/README.md's options word for word, plus `use_selection`). Never exported by hand from the UI. Why: a script rebuilds the asset byte for byte; a hand export drifts. Check: the build itself.
- **The loader's subset** (engine/gltf/README.md, The subset): triangles only; POSITION, NORMAL, TANGENT, TEXCOORD_0, COLOR_0; no images, textures, skins, animations or morph targets in `content/models/` (rigs live in `content/rigs/`, RIG.md). Check: `lib.inspect_glb` at build (`SUBSET FAIL`), `asset_check` (the GLB loads through engine/gltf).
- **COLOR_0 is the albedo** (linear, no baked light), every base colour factor white, alpha and double-sidedness as the material's (README.md, Style). Check: `lib.inspect_glb`.
- **Engine axes are Blender's:** Z up, +X forward, +Y left, metres. The exporter turns them to glTF's Y up; engine/gltf turns them back.
- **Game data in a model** (sockets, glow and face nodes) is node names and node `extras`, never collision (PLAN, Collision).

## Units, scale and metrics
- **Metres.** The scale reference is the player's capsule: 1.80 m tall, radius 0.35 m (`col_player`); eye height 1.65 m.
- **Movement metrics** (engine/phys/character.ctx: step 0.35 m, slope limit 50 degrees):
  - Doors and walk-through openings: at least 1.0 m wide and 2.1 m high, clear. Corridors and gaps between solid props a player must pass: at least 1.2 m.
  - Ceilings of walk-in interiors: at least 2.4 m; door lintels at least 2.1 m.
  - Steps: at most 0.30 m rise; ramps and walkable roofs at most 45 degrees. Why: below the controller's 0.35 m and 50 degrees, with margin for the capsule's rounding.
  - Walkable surfaces within 2 cm of the collision record's plane (`lib` probes, README.md, Fit checks).
- **Declared size:** each asset record states the size the asset was briefed at (`size`, metres). Check: `asset_check` scale (each axis within 5 cm or 10 %; a 10× export fails at 900 %). Characters also stand 1.5 to 2.1 m tall.
- The modeller's capsule preview (`--check`, below) puts the capsule beside every model.

## Pivots and orientation
| class | origin | front | notes |
|---|---|---|---|
| prop | base centre, on z = 0 | +X | handles and lids follow the prop's natural use |
| kit piece | base centre of the footprint; a fence or wall piece runs along +X, its ends at ± half its length | +X | pieces snap end to end at whole multiples of their length |
| building | base centre of its footprint (the floor's lowest outside point at z = 0) | +X (its main door) | Interior volumes need it (PLAN, Volumes) |
| vehicle | base centre between the axles, wheels on z = 0 | +X (the direction it rolls) | wheels and the hitch are separate nodes |
| character | between the feet, on z = 0 | +X | RIG.md, Skeleton |
| scatter | base centre of the trunk or the rock's footprint | any | bases sink up to 0.5 m below z = 0 (Ground) |
- **One root node, named as the file (without `.glb`), at the origin** (README.md, Node names). Check: `asset_check` root.
- **Ground:** the lowest point at z = 0, sinking at most 5 cm (props, kits, buildings, vehicles, characters: uneven ground shows no gap) or 0.5 m (scatter, set on slopes). Check: `asset_check` ground.
- **Origin at the base:** the footprint's centre within 25 % of its extent of x = y = 0. Check: `asset_check` origin. An asset whose placement records put it by another point (the mine kit, by its mouth) takes a named exception (Asset records).

## Naming
- **Files:** `<asset>.glb`, lower case, words joined by `_`, unique in `content/models/`; the mesh record's `model` names it. Variants number from `_a`: `fence_a.glb`, `fence_b.glb` (as `pine_a`, `rock_a`).
- **Asset folder and script:** `assets_src/<asset>/<asset>.py`, its `MODELS` keyed by file name without `.glb`.
- **Nodes:** the root is the model's name; parts the game addresses have role names: `glow`, `flame`, `head` (a face node), `wheel_fl` / `wheel_fr` / `wheel_rl` / `wheel_rr`, `door` (a hinged part, pivot on the hinge), `lid`. Others are unnamed or free.
- **Sockets:** empties named `socket_<what>` with extras `{"socket": "<what>"}` (lantern: `socket_handle`, `{"socket": "hand"}`). A character's sockets are joints (RIG.md, Sockets).
- **Materials: the shared names only** (README.md, Materials: `wood`, `rock`, `cloth`, ...). A model's material name must have a material record. Check: `lib.inspect_glb` (the shared set), `asset_check` material.
- **A new material name** is added, in this order: (1) a line in `lib.MATERIALS` (roughness, metallic, emission, alpha, double-sided), (2) a `material` record (content/defs/materials.rec: `name`, the look, `detail` and `detail_scale` if it takes a detail set), (3) if its detail set is new, a recipe in `engine/trials/texture_tool` (`NAME_color/normal/orm.ktx2`), (4) the materials table in README.md. The art director approves the name (STYLE.md). Check: `asset_check` material and texture (the set's three files in the derived cache).

## Classes and budgets
Triangles at LOD0, the GLB's whole triangle count (`asset_check` budget):

| class | budget | the existing content |
|---|---|---|
| prop | 4 000 | crate 1 584, barrel 2 336, campfire 2 468, lantern 1 532, sentinel 2 156 |
| kit piece | 3 000 | (new: road and landmark pieces, fences) |
| vehicle | 8 000 | mine cart 3 932 |
| building | 30 000 | cabin 25 892, mine kit 18 020 |
| character | 12 000 | Mara 9 784, the reference rig 1 772 |
| scatter | 2 500 | pines 1 134–1 934, rocks 320–480 |
- Why these: the largest existing asset of each class with headroom (about 1.3× to 1.6×); kit pieces repeat by the dozen along a road, so tighter than props; scatter repeats by the hundred.
- A landmark built as one piece (the ruined watchtower) is a building; a waystone or a signpost is a kit piece.

## LODs
- **LODs are derived data, never modelled:** meshoptimizer's simplifier (`meshopt::simplify`, engine/meshopt) makes them from LOD0 into the derived cache, keyed by the GLB's content hash (PLAN, Assets). Why: one source to edit; a modelled LOD goes stale the first time LOD0 changes.
- **Levels:** LOD1 half the triangles at 1 % of the model's extent; LOD2 a quarter at 3 %; LOD3 a tenth at 8 % (buildings, scatter and vehicles only). A model under 256 triangles has no LODs.
- **What a modeller must do so simplification works:**
  - Close every part: a hole's border locks its vertices (the simplifier keeps borders). Check: `asset_check` open.
  - No long slivers: at most 5 % of triangles with the longest edge over 100 times the height to it. Check: `asset_check` sliver.
  - No degenerate (zero-area) triangles, no edge shared by more than two triangles. Check: `asset_check` degenerate, non_manifold.
  - Weld a part's vertices; split only by material, UV and hard-edge seams (lib does this).
- **Check:** `asset_check` lod: LOD1 must reach 75 % of the triangles or fewer (measured: 50 to 57 % on every existing model over 256 triangles, the apple 72 %).
- **Excluded:** the LOD-building derived step and `MSFT_lod` release GLBs, and LOD switch distances. Reason: no step writes them yet (engine/gltf refuses `MSFT_lod`: `release_only`); the renderer's streaming owns distances. asset_check proves each model can be simplified, which is the modeller's part.

## Materials and detail textures
- **Albedo is COLOR_0;** the material record adds roughness, metallic, emission, alpha and a **detail set**: `detail = "NAME"` names `NAME_color.ktx2` (BC7 sRGB), `NAME_normal.ktx2` (BC5), `NAME_orm.ktx2` (BC7) written by `kotor/tools/ctxc run engine/trials/texture_tool -- build` into `engine/slice/out/derived/textures/` (texture_tool/README.md).
- **UVs:** box projection in model space, 1 UV unit = 1 m, per part (`lib.part_uv`); the record's `detail_scale` sets the tile in metres. No textures of an asset's own: a look that needs one is a new detail set for everyone.
- **Double-sided** only for `glass` (and a record that says `two_sided = true`): open borders are allowed there and nowhere else (Geometry).

## Geometry
Measured on the GLB, its points welded at 0.1 mm; a part is a set of triangles connected through shared points:
- **No degenerate triangles** (area under 1e-10 m² or two corners at one point). Check: degenerate.
- **No non-manifold edges** (one edge in three or more triangles). Check: non_manifold.
- **No open borders** except on a double-sided material, at or below the ground (z ≤ 1 cm), or lying on another part's surface (the border's midpoint within 1 cm of it: a hoop on a barrel, a plank end against a post). Check: open.
- **No floating parts:** every part reaches the ground through parts that touch. Two parts touch when a point of one is within 1 cm of the other's surface, an edge of one passes through the other's triangle, or one lies inside the other (closed) part. A part touches the ground when its lowest point is at most 1 cm high. A part all of whose materials glow (a flame, a lamp's core) is exempt: it hangs in the air by design and holds nothing up. Check: floating (the message gives the first group's place and its gap to the rest).

## Collision
- **Every solid definition has a collision record** naming its mesh (PLAN, Collision: its own record, never the model). Check: `asset_check` collision. A mesh nothing collides with (a decal-like prop, a wall hanging) takes a named exception.
- **Shapes** (GAME.md, Definition record shapes; PLAN, Collision): `box`, `sphere`, `capsule`, as compounds. Convex hulls and triangle meshes are in PLAN but excluded: neither the slice's records nor `phys` read them, and no asset of this build needs them (rocks and buildings are fitted with boxes, as the mine kit's 36 shapes are). Moving bodies (`dynamic`, `kinematic`) never use triangle meshes.
- **Written by hand** in the record, fitted to the model in Blender: the model script's `bounds_vs` prints the model's box against each record box, and `probe` / `probe_area` test walkable surfaces, walls and openings against it (README.md, Fit checks). The physics tool of PLAN (Tools) doesn't exist; excluded: the records are few and the probes are exact.
- **Fit:** the collision's box within the model's (no invisible walls), and for moving bodies the model's within the collision's (it sinks into nothing); each side within 5 cm or 10 %. Check: collision_fit. Static scenery may reach past its collision (tree crowns, a lamp's arm): the player walks under it.
- **Stale check** (PLAN: "the record stores the model's bounds or content hash"): asset_check's fit is that check, run every time; the record stores nothing.

## Asset folders
Each new asset lives in `engine/slice/assets_src/<asset>/`:
- `<asset>.py`: the generator (`MODELS = { "<model>": fn(lib) -> lib.Model }`, as `props.py`), with its fit checks (probes, `bounds_vs`) and preview views. Or a `.blend` plus the script that exports it through `lib.export` (the Arcform models' route: `arcform_cabin/`).
- `records.rec`: the records the asset needs (below), with IDs from the manager's ranges; the manager merges them into `content/defs/` and `engine/trials/asset_check/assets.rec`.
- `NOTES.md` only if the asset needs words beyond the script's comments (the art director's brief and review live in STYLE.md).
- **The build command, the modeller's check:** `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/<asset>` builds every model of the folder into `engine/slice/out/assets/check/<asset>/models/` (never `content/models/`), runs the Blender-side checks (fit probes, the subset), writes the previews (`<model>.png` 3/4, `_front`, `_side`, `_top` orthographic, `_capsule` beside the 1.8 m capsule) and runs `asset_check` on the GLBs with the folder's records. `CHECK OK <asset>` or `CHECK FAIL`. `--check MODULE:MODEL` does the same for a script of the flat set (`props:crate`).
- **Previews are looked at** with the Read tool before handing in (DESIGN.md: visual work is verified by looking).
- Into the game: the manager copies the GLB to `content/models/`, merges the records, and adds the model to `build_assets.sh`'s list (or the folder's own build line).

## Records an asset needs to appear in the game
- `mesh` (content/defs/meshes.rec or the area's file): `model = "<asset>.glb"`, `parts` (the primitive fallback and the shapes it was fitted to), and node roles (`glow`, `face`, `socket`).
- `collision` (collision.rec): `mesh = @<mesh>`, `body`, `shapes`, `mass`, `friction`, `restitution`.
- `material` records for any new material name (Naming).
- A definition that uses the mesh: `prop`, `item`, `npc` or `fixture` (entities.rec) with `mesh` and `collision`; or a `scatter` definition (terrain/scatter_defs.rec).
- **`asset`** (engine/trials/asset_check/assets.rec): `mesh = @<mesh>`, `class`, `size`; optional `exceptions = [ { rule, why } ]` (the rule isn't checked, with its reason) and `known = [ { rule, count, why } ]` (a measured defect: up to `count` failures pass as KNOWN lines). IDs #a000–#a0ff. **Plan change proposed** (friction/world_assets.md): `class` and `size` belong on the mesh record.
- Placements (`cells/*.rec`) put it in the world.

## Determinism
- **Byte-identical rebuilds:** fixed seeds, jitter hashed from positions, no wall clock. Verified: crate, lamp_post and barrel rebuild byte-identical to `content/models/` with this file's lib.py and build.py; the reference rig's three GLBs are byte-identical over two runs.
- **Geometry-identical where Blender isn't deterministic:** Blender 5.2's exporter writes the index buffer of some meshes in a run-dependent triangle order (mara.glb; a 6016-triangle sphere in `assets_bad/`), the vertex data identical. Such a model is accepted when its triangles, as a set, are equal; `asset_check`'s results don't depend on the order.

## Checks (`engine/trials/asset_check`)
- `kotor/tools/ctxc run engine/trials/asset_check` checks every model a mesh record names and every GLB in `content/rigs/`; `-- --verbose` adds the measures. One FAIL line per broken rule: the record's ID and name, its file and line, the GLB, what is wrong. KNOWN and EXCEPT lines for the waivers. Exit 1 on any FAIL.
- Rules (the names asset records use): `budget`, `scale`, `ground`, `origin`, `degenerate`, `non_manifold`, `open`, `floating`, `sliver`, `lod`, `material`, `texture`, `collision`, `collision_fit`, `root`, `record` (a mesh without an asset record, an asset record without a mesh, a GLB that doesn't load).
- Test: `bash engine/slice/tests/world/assets.sh`: the content passes; 18 known-bad assets (`tests/world/assets_bad/`, built by `make_bad.py`: 7 from lib in Blender, 8 written raw, 3 rig files edited from the reference rig), one per rule, and a known defect that grows (the cabin's degenerate count recorded one lower): each fails with its own rule's message and no other.
- **Existing defects** (KNOWN in assets.rec, real, to fix): the Arcform cabin (256 degenerate, 104 non-manifold edges, 496 unembedded open borders on wood_dark, 1 floating group, its root named `cabin`), Mara (16 degenerate, 54 open borders), the mine cart (6 floating groups, 42 parts 1.1–5 cm off), the lantern (its handle's 4 parts 1.3 cm off the cap). Exceptions: the sentinel floats by design; the mine kit sits in a cutting (ground, origin, its skirt's open borders).
