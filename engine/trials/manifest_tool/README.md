# manifest_tool

The cell manifests (PLAN.md, Assets: "each cell record lists the assets it references (derived data). The streamer prefetches ahead of the player"): per cell, every asset it references, at each detail level, with its byte range. Derived data in `engine/slice/out/derived/manifests/` (git-ignored); the game reads them into `engine/stream`'s manifest form (engine/slice/terrain/README.md, Streaming).

```
kotor/tools/ctxc run engine/trials/manifest_tool -- [--force] [--content DIR] [--terrain DIR] [--textures DIR] [--out DIR]
kotor/tools/ctxc run engine/trials/manifest_tool -- --check FILE [--content DIR] [--terrain DIR]
```
Defaults: `--content engine/slice/content`, `--terrain engine/slice/out/derived/terrain`, `--textures engine/slice/out/derived/textures`, `--out engine/slice/out/derived/manifests`. Run from the repository's root; `engine/slice/run.sh` runs it after the terrain tool.

## Output
- `manifests.rec`: one `cell_manifest` record a cell (#c000 up, south-west to north-east), `cell = (cx, cy)`, `assets = [ { kind, class, detail, id, file, offset, bytes }, ... ]`:
  - `terrain_heights`, `terrain_materials`, `terrain_blend`, `terrain_far`: the quadtree nodes over the cell, level 0 (the cell's own) up to the world's; `detail` = the node's level, `id` = its `terrain_node` record; `offset` and `bytes` the image's range (the index's `<kind>_offset`).
  - `model`: each mesh record with a GLB that a placement in the cell, or one of its scatter rules, draws; `id` = the mesh record.
  - `texture_color`, `texture_normal`, `texture_orm`: the detail sets of the material records the cell's models use (by the GLB's material names); `id` = the material record.
  - `class`: `simulation` for what the game's collision ring requires (level 0's heights and materials, the coarse heights of level 2 and up it keeps resident), `render` for the rest.
  - `file` from the repository's root.
- `manifests.stamp`: the inputs' key (XXH64 through `engine/stream`'s cache helpers): every content `.rec` (path and bytes), `world_terrain.rec`, every scatter file, every model's GLB bytes, the textures directory's names and sizes, and `VERSION`. A matching stamp writes nothing ("up to date"); anything changed rebuilds. Bump `VERSION` with any change to the output for the same inputs.

## Checks (PLAN.md, Content checks)
`--check FILE` (and every build, on its own output): each content error is printed naming the record, its file and line, and the run exits 1:
- an asset whose file is missing, or shorter than its range (`cell_manifest #ID NAME (FILE:LINE): asset "..." is missing`);
- a placement or scatter rule whose model isn't in its cell's manifest (`placement #ID NAME (...): its model mesh_x isn't in cell (cx, cy)'s manifest`), or whose cell has none.
The game itself refuses a manifest whose simulation tile can't be opened (`terrain::bad_manifest`, naming the record).

## Measured
256 cells, 7 205 assets (4 096 terrain tiles, 1 552 models, 1 557 textures), 1 564 placed models; a build about 1.5 s, up to date 0.9 s (most of it hashing the GLBs).

## Decisions
- **One file for all cells, a stamp for freshness.** Why: the game reads every cell's simulation entries at start (`stream::add_entry` needs them all before `finish_manifest`); 256 small files would cost 256 opens for nothing.
- **Coarse heights are simulation assets.** Why: the game pins levels 2 to 4 (sampling anywhere at the best detail); level 1 is the view's.
- **Textures through the GLBs' material names.** Why: that is how the view finds them (view/models.ctx, find_model_material); a mesh record doesn't list its materials.

## Out of scope
- Navmesh tiles: stage 3 adds them as one more kind.
- Model detail levels (LODs) and texture mips as separate entries: the view's streaming step; the models are one level today.
- Terrain layer textures (content/terrain/layers.rec): every terrain cell uses all of them; they are always-needed assets the view pins, not per-cell entries.
