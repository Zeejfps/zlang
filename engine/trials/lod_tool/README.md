# lod_tool

Every model's detail levels as derived data (PLAN.md, Assets: "the unit is an asset at a detail level. Mesh LODs and texture mips load separately"; assets_src/PIPELINE.md, LODs). `engine/slice/run.sh` runs it before manifest_tool.

```
kotor/tools/ctxc run engine/trials/lod_tool -- [--force] [--content DIR] [--out DIR]
```
Defaults: `--content engine/slice/content`, `--out engine/slice/out/derived/models`.

## Output
- `vmod/<key>.vmod`, one per distinct model bake: content-addressed (the key: the tool's name and `VERSION`, the GLB's bytes, the mesh record's glow, face and socket node names); an entry that exists is fresh. The format: `engine/slice/view/bake/bake.ctx` (header; the always part: glow and face meshes; the lit mesh at LOD0 to LOD3), every mesh in `render::build_mesh`'s form (meshlets made), so the game uploads without building.
- `models.rec`: one `model_lods` record per mesh record with a model: `mesh`, `file`, `always` (the always part's end), `levels = [ { offset, bytes, triangles }, ... ]`. manifest_tool turns it into each cell's per-level `model` entries and copies the records into `manifests.rec`.
- `models.stamp`: the index's key; with no file rebuilt and a fresh stamp, nothing is written.

## Decisions
- **The bake is the view's own code** (`engine/slice/view/bake/`, the only part of the view the tool builds with). Why: LOD0 in the cache must be the mesh the view drew when it baked at load; one function, not two copies.
- **Levels:** PIPELINE.md's: LOD1 half the triangles at 1 % of the extent, LOD2 a quarter at 3 %, LOD3 a tenth at 8 %; a model under 256 triangles has LOD0 only.
- **Built meshes in the cache, not MeshData.** Why: meshlet building was the load's cost (1 105 of 1 449 ms for 38 models with LODs at load); reading built arrays is a copy (the load is 107 ms).

## Measured
38 mesh records, 35 files (three records share mara.glb), 24.1 MB; LOD0 195 222 triangles, LOD1 98 834, LOD2 49 033, LOD3 19 211; 2.3 s from nothing, 0.5 s up to date.
