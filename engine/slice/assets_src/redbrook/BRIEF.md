# Brief: Redbrook's buildings (`redbrook`: `redbrook_house`, `redbrook_barn`)

Art director's brief for one modeller. Binding, in this order: this file, [../STYLE.md](../STYLE.md) (the look, Redbrook's colours; its Do and Do-not lists are your checklist), [../PIPELINE.md](../PIPELINE.md) (export, pivots, budgets, movement metrics, geometry, collision, records), [../README.md](../README.md) (lib, materials), [../arcform_cabin/WORKFLOW.md](../arcform_cabin/WORKFLOW.md) (blockout first, then primary, secondary, tertiary forms). Imitate `../cabin.py` (a building from lib: walls, roof, chimney, probes) and `../props.py` (planks, paint).

## Purpose and where it is seen
- Redbrook is the second settlement, a farming village on a level pad (radius 34 m) at the end of the road, 1 km from the outpost. These two buildings, repeated and turned, make its streets: 3 to 5 houses and one barn. Seen from 5 to 60 m while walking in, and from 200 m and more from the road above.
- **A kit look:** both buildings share one footing, one red board wall, one white trim, one window, one door; the house is thatched, the barn shingled. Write those parts as shared functions in the one script.
- **Closed buildings:** no walk-in interiors. Doors are modelled shut; windows are glass with a `cloth` curtain close behind (a pane you can see through to nothing reads as a hole). Why: PLAN requires every enclosed walkable space to be an Interior volume; a closed building with solid collision has none.

## The kit (both buildings)
- **Footing:** laid `stone` (fieldstone masonry) 0.45 m high, 0.08 m proud of the walls, with `stone_plain` corner stones (quoins, faceted, no two alike).
- **Walls:** board and batten, vertical boards (`wood`, 20 to 28 cm wide, 3 cm proud battens over the joints) painted **red ochre** (STYLE.md: (0.55, 0.20, 0.14), weathered to (0.62, 0.30, 0.22) on some boards and toward the top; darker 15 % near the footing). The boards' bottoms are uneven by 1 to 2 cm.
- **Trim:** lime-white (0.82, 0.79, 0.72) `wood` corner boards (12 cm), window and door frames (10 cm), the eaves' fascia and barge boards.
- **Window:** 0.7 × 0.9 m, sill at 1.0 m above the footing's top, a white frame with a cross mullion, `glass` panes, a `cloth` curtain (muted cream or green) 5 cm behind, a pair of `wood_dark` shutters open against the wall.
- **Door:** 1.2 × 2.15 m clear opening framed white; a plank door (`wood_dark`, its own node **`door`**, origin on its hinge line at the opening's −Y side, at the sill), iron strap hinges and a ring pull, a stone step (`stone_plain`, 0.18 m rise) before it.

## `redbrook_house` (a dwelling)
- Footprint (walls) 5.0 m deep (x) × 7.0 m wide (y); wall height 2.7 m above the footing; the main door centred in the **+X long wall** (the front), a window each side of it; one window in each gable.
- **Roof:** `thatch`, 45 degrees, ridge along Y, thick (0.28 to 0.32 m at the eaves, rounded), overhang 0.5 m at the eaves and 0.35 m at the gables, a ridge cap (a rolled thatch band, darker), the eaves' bottom edge wavy by 3 to 5 cm; thatch colour per STYLE.md (0.68, 0.58, 0.36), darker toward the eaves.
- **Chimney:** `stone` on the −Y gable, 0.8 × 0.8 m, rising 0.9 m above the ridge, a `stone_plain` cap course.
- Extras (two or three, no more): a bench (`wood`) by the door, a firewood stack against the +Y gable, a small lean-to box of a woodshed; a hanging sign bracket is not wanted.
- Budget: class `building`, 30 000; aim 12 000 to 20 000.

## `redbrook_barn` (a barn and storehouse)
- Footprint (walls) 10.0 m long (x) × 7.0 m wide (y); wall height 3.6 m; ridge along X; roof 40 degrees, `wood_dark` shingles in visible rows (12 to 16 rows a slope, each row's bottom edge jagged by 2 to 3 cm, tone per row), overhang 0.45 m, white barge boards.
- **Front (+X gable):** a pair of big doors (each 1.6 × 3.2 m, `wood` red with white Z-braces), nodes **`door_l`** (hinge at +Y) and **`door_r`** (hinge at −Y), shut; above them a hayloft door (1.2 × 1.2 m, shut, red with white frame) and a hoist beam (`wood_dark`) projecting 0.8 m from the ridge with a pulley (`iron`) and a hanging `rope`.
- **Sides:** two windows each long side (smaller: 0.6 × 0.6 m, high at 2.0 m), a small door (the kit door) on the +Y side.
- Extras (two, no more): hay spilling from the loft door (`thatch`, a few chunky tufts), a cart wheel leaning against the wall.
- Budget: class `building`, 30 000; aim 15 000 to 24 000.

## Materials
- `stone`, `stone_plain`, `wood`, `wood_dark`, `thatch`, `iron`, `glass`, `cloth`, `rope`. Nothing else.

## Pivots and nodes
- Each root named as the model, origin at the base centre of the footprint (the footing's lowest outside point on z = 0), front (+X) the main door's side (PIPELINE.md, Pivots). Nodes as above (`door`, `door_l`, `door_r`); nothing else named.

## Collision intent (static, closed)
- Boxes, never the mesh: the walls with the footing as one box; the roof as two rotated boxes along the slopes (shapes take `rot = (w, x, y, z)` like mesh parts) or as stacked boxes stepping up under it; the chimney one box. The step before the door walkable (a box of its height). Fit every box inside the model with `m.bounds_vs`; probe the step's top (`m.probe`).

## Files you write (only these)
- `engine/slice/assets_src/redbrook/redbrook.py`: `MODELS = {"redbrook_house": ..., "redbrook_barn": ...}`, the shared kit functions, `bounds_vs` checks and probes, a far view of each (`m.view` from 60 m) besides the standard previews.
- `engine/slice/assets_src/redbrook/records.rec`:
  - `mesh #9107 mesh_redbrook_house`, `collision #9207 col_redbrook_house`, `asset #a086 asset_redbrook_house` (class `building`)
  - `mesh #9108 mesh_redbrook_barn`, `collision #9208 col_redbrook_barn`, `asset #a087 asset_redbrook_barn` (class `building`)
  - Each mesh record with 3 to 8 coarse `parts`; each asset record's `size` the measured bounds; a comment on each collision record: "closed building: solid collision, no Interior volume".

## Build and self-check
- `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/redbrook` (Git Bash, from `G:/Dev/zlang-world`). It must end `CHECK OK redbrook`, with no FAIL line.
- Look at every preview in `engine/slice/out/assets/check/redbrook/` and fix what reads wrong.

## Acceptance (what the art director checks)
1. `CHECK OK redbrook`: every rule PASS for both; no KNOWN or EXCEPT lines.
2. At 60 m and in flat silhouette: the house is a steep thatched roof over a low box with a chimney; the barn is longer and taller with a big door in its gable. Side by side they read as one village.
3. At 10 m: red boards, white trim, stone footing, the thatch's thickness and the shingle rows all read; no surface is one flat colour.
4. Door 1.2 × 2.15 m clear at least (PIPELINE.md, metrics) even though shut; the step at most 0.30 m.
5. STYLE.md: chunky, irregular (eaves, ridges, boards), no baked shadow, palette colours.

## Rules of the house
- Write only inside `engine/slice/assets_src/redbrook/`. Never edit lib.py, build.py, cabin.py, other assets, anything under `content/`, `ctxlang/` or engine code. Never run git (no add, commit, stash, checkout, reset, restore).
- Blender 5.2 runs only through `build_assets.sh --check`.
- End with a short report: each model's triangles and bytes, the CHECK line, the collision shapes, what you could not meet and why.
