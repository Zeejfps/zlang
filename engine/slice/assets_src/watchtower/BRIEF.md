# Brief: the ruined watchtower (`watchtower`: `watchtower_ruin`)

Art director's brief for one modeller. Binding, in this order: this file, [../STYLE.md](../STYLE.md) (the look, landmark detail density, wear; its Do and Do-not lists are your checklist), [../PIPELINE.md](../PIPELINE.md) (export, pivots, budgets, geometry, collision, records), [../README.md](../README.md) (lib, materials), [../arcform_cabin/WORKFLOW.md](../arcform_cabin/WORKFLOW.md) (blockout first). Imitate `../mine_kit.py` (a big static kit of rock and timber from lib, fitted to collision boxes) and `../rocks.py` (`faceted_rock`).

## Purpose and where it is seen
- "The Old Watchtower", a landmark on a knoll beside the road (cell (4,3), local (76,108), a level pad of radius 8 m). The player sees it **from 500 m** as a tall broken shape on the skyline and walks to its foot. Not enterable: its doorway is blocked by fallen stone. Seen at 500 m, 100 m, 20 m and at its foot.

## Shape and dimensions (metres; origin at the base centre on z = 0, front +X = the blocked doorway)
- **Blockout first:** a square tower 5.0 × 5.0 m at the base, battered (its walls taper to 4.4 × 4.4 m at the top), its intact height 13 m; walls 0.8 m thick (the tower is hollow: you see the inside through the breach).
- **The ruin:** the crown broken unevenly: the +X/+Y corner stands to 13 m with two crenellations (merlons 0.7 m), the −X side broken down to 9 to 10 m in a jagged, stepped line, a large breach in the −Y wall from 6 to 10 m (so the silhouette from the road has a gap of sky). Why: at 500 m only the outline reads; a broken, asymmetric top is what says "ruin" there.
- **Masonry:** walls of laid `stone` (fieldstone detail) with `stone_plain` quoins (big faceted corner stones every 0.5 to 0.7 m, alternating long and short), a projecting string course at 7 m (a ledge of `stone_plain` blocks), two arrow slits (0.15 × 0.9 m, dark inside: they look into the hollow) on each face at 4 m and 8 m. Wall faces not flat: courses bulge or recede 2 to 4 cm, the broken tops are rough stones stepping down.
- **Doorway (+X):** a round-arched opening 1.2 × 2.2 m, filled to 1.8 m by a heap of fallen `stone_plain` blocks and a rotted `wood_grey` door slab leaning in it.
- **Rubble:** a scree of fallen blocks (8 to 14 `stone_plain` blocks, 0.3 to 0.7 m) at the foot of the breach and the −X side, spreading up to 3 m out; a fallen beam (`wood_grey`) among them; two or three charred `wood_dark` joist stubs sticking out of the inside walls at 6 m.
- **Life:** `moss` (vertex colour on `stone`) on up-facing ledges and the broken tops; a little ivy or grass tufts are not wanted (thin detail shimmers at distance).

## Budget, materials, nodes
- **Class `building`**, budget 30 000; aim 10 000 to 20 000. Spend on the broken crown and the quoins; the hollow's inside faces can be plain.
- Materials: `stone`, `stone_plain`, `wood_grey` look on `wood`, `wood_dark`. Nothing else.
- Root `watchtower_ruin` at the base centre of the tower's footprint (not of the rubble). No other named nodes.

## Collision intent (static)
- Boxes: four wall boxes (one per side, to each wall's height where it is broken; the breach left out), the doorway's rubble one box, the big rubble blocks one or two boxes (or none: low rubble the player walks over, at most 0.30 m steps, PIPELINE.md). Nothing inside the hollow is reachable.
- Fit every box inside the model (`m.bounds_vs`).

## Files you write (only these)
- `engine/slice/assets_src/watchtower/watchtower.py`: `MODELS = {"watchtower_ruin": ...}` with `bounds_vs` checks, and views from far away: `m.view("far_500", ...)` from 500 m at 1.7 m eye height with a long lens is not needed; give one from 150 m (lens 50) and one from 40 m.
- `engine/slice/assets_src/watchtower/records.rec`:
  - `mesh #9110 mesh_watchtower_ruin`, `collision #9210 col_watchtower_ruin`, `asset #a08f asset_watchtower_ruin` (class `building`)
  - The mesh record with 3 to 8 coarse `parts`; the asset record's `size` the measured bounds; a comment on the collision: "closed ruin: the doorway is blocked, no Interior volume".

## Build and self-check
- `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/watchtower` (Git Bash, from `G:/Dev/zlang-world`). It must end `CHECK OK watchtower`, with no FAIL line.
- Look at every preview in `engine/slice/out/assets/check/watchtower/` and fix what reads wrong.

## Acceptance (what the art director checks)
1. `CHECK OK watchtower`: every rule PASS; no KNOWN or EXCEPT lines.
2. In flat silhouette from the side and the front: a tall tower with a broken, uneven top and a gap of sky through the breach.
3. At 40 m: quoins, string course, arrow slits and the blocked door read; masonry courses are not regular stripes.
4. Rubble lies on the ground, every block touching the ground or another block.
5. STYLE.md: chunky, irregular, no baked shadow, palette colours.

## Rules of the house
- Write only inside `engine/slice/assets_src/watchtower/`. Never edit lib.py, build.py, other assets, anything under `content/`, `ctxlang/` or engine code. Never run git (no add, commit, stash, checkout, reset, restore).
- Blender 5.2 runs only through `build_assets.sh --check`.
- End with a short report: triangles, bytes, the CHECK line, the collision shapes, what you could not meet and why.
