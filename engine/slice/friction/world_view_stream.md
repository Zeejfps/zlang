# Friction: the view streams (topic `view_stream`)

## Hand-over status (successor's first look, 2026-11-30)
The first agent died of a full context without notes; this list is from its code and one run of
`tests/world/view_stream_shots.script` (validated: 0 errors, 0 warnings; 33 s with the build).

Works (looked at, `out/view_stream/shots/`):
- Terrain to the horizon: far quadtree nodes (levels 2 to 4 kept, 21 nodes), near 3x3 cells at full detail, skirts (75.9 m: twice the coarse levels' worst error + 1 m), the view's own `stream::Manager` (render class, 256 MiB budget) fed by `manifests.rec`; builder threads (two) for node meshes, far colours, near cells, scatter (`view/builder.ctx`).
- Scatter per cell as static groups with the cell's static entities: LOD0 within 1 cell, LOD1 at 2, LOD2 at 3, LOD3 at 4..5, half the instances at 5; model LODs by meshopt's simplifier at load (510 ms of the 622 ms load).
- Point lights within 400 m; FAR 4000 m; shots settle the stream first (`settle_view_stream`).
- Options: `--view-budget-mb --view-evict --view-inline --view-trace --upload-budget --view-near --view-skirts --view-node-stride --view-error`.

Missing against the brief:
- No `view_stream.sh`; none of the proof lines exist (shots' crack metric, budget curve and control, windowed hitches and control, pop-in in motion, camera cut, determinism, old tests).
- Over budget: peak 285.6 of 268.4 MB in the shots run (22 over-budget reports).
- "frames with a hole 107": counted during the start's priming, before the kept levels are in (the selection never draws an unready node; a hole is only possible before the roots are ready).
- Models and their textures are loaded once (not streamed, not in the view's budget); no pinning.
- Beyond 5 cells the forest is gone (half density at 5, then nothing): no impostors.
- RT scene / GI at Redbrook: shot 07 looks right; not yet checked for leaks or far shadows.
- Manager's items: render_stream.sh's last line, the budget-dependent `01_start.png`, windowed measurement, the terrain tool's 8 m seam (optional).

## Entries
