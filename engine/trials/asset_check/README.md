# asset_check: the asset pipeline's validation

Checks every model the mesh records name, and every rig GLB, against [PIPELINE.md](../../slice/assets_src/PIPELINE.md) and [RIG.md](../../slice/assets_src/RIG.md). No Blender: it reads the content with the game's own readers (engine/data records, `game::read_defs`, engine/gltf models).

## Commands (from the repository root)
```
kotor/tools/ctxc run engine/trials/asset_check [-- OPTIONS] [GLB ...]
bash engine/slice/tests/world/assets.sh          # the content, then the known-bad controls
```
- `--content DIR` (default `engine/slice/content`), `--assets FILE` (`assets.rec` here), `--add FILE` (more records: a new asset's), `--models DIR` (searched before the content's), `--textures DIR` (the derived cache), `--rigs DIR` or `none`, `--only NAME` (a mesh record), `--verbose` (scale and collision measures).
- A GLB argument is checked as the model of the mesh record naming its file name; a GLB no record names is a rig file if it has a skin or animations, else a `record` failure.
- Output: `FAIL #ID name (file:line, glb) rule: what`, `KNOWN ...` and `EXCEPT ...` (the asset record's waivers), one `PASS`/`FAIL` line per model and rig file, and `asset_check: N models (T triangles), R rig files; E errors, K known defects, X exceptions`. Exit 1 on any error.

## Files
- `main.ctx`: options, loading, one model's rules, reporting, LOD probes (meshoptimizer's simplifier).
- `mesh.ctx`: the welded triangle soup, edges, parts, a uniform grid, point-triangle distances, segment crossings, touching parts, gaps.
- `rules.ctx`: classes, budgets, the `asset` records (class, size, exceptions, known defects).
- `rig.ctx`: rig GLBs through gltf's JSON reader and accessors; the skeleton table (RIG.md's).
- `assets.rec`: the asset records of the content (IDs #a000–#a0ff).

## Decisions
- **Rig files are read through `json::parse` and `gltf::open_accessor`**, not `gltf::load_model`, which refuses skins and animations (`no_animation_runtime`). Why: engine/gltf belongs to the animation runtime's work; this program uses its internals as they are and changes nothing there.
- **Asset records live here, not on the mesh records.** Why: content/defs is not the pipeline's to edit; the class and size are proposed for the mesh record (friction/world_assets.md, Plan change proposed).
- **Known defects are counted, not hidden:** a KNOWN line prints each, and more failures than the recorded count fail. Why: PLAN, Content checks; a waiver that grows silently is a hidden defect.
- **Touching is geometric, not by bounding boxes:** a point within 1 cm of the other's surface, an edge through its triangle, or a part inside a closed one. Why: boxes overlap wherever a part hovers inside or beside a bigger part's box (a floating cap within a building's box would pass).

## Measured (dev machine, `-O2`)
- The whole content: 19 models (77 694 triangles) and 3 rig files in 2.6 s wall time, the build cached (`time kotor/tools/ctxc run engine/trials/asset_check`).
- `tests/world/assets.sh`: 2.8 s with the exe built.
