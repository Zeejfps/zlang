# Brief: trade goods (`goods`: `sack_a`, `sack_pile`, `chest`, `crate_bundle`)

Art director's brief for one modeller. Binding, in this order: this file, [../STYLE.md](../STYLE.md) (the look; its Do and Do-not lists are your checklist), [../PIPELINE.md](../PIPELINE.md) (export, pivots, budgets, geometry, collision, records), [../README.md](../README.md) (lib, materials). Imitate `../props.py` (crate, barrel: planks, bevels, paint, tones) and `../lib.py`'s primitives; the existing `crate.glb` is the look these must sit beside.

## Purpose and where it is seen
- The caravan's cargo and the settlements' clutter: unloaded beside the wagon, stacked by Redbrook's market stall and storehouse, by the outpost's cabin. Seen from 1 to 15 m, in daylight, next to `crate.glb` (0.8 m) and `barrel.glb` (0.9 m).
- Four models, one script; they share the sack and plank helpers.

## The models (metres; origin at the base centre on z = 0, front +X)
1. **`sack_a`**: one grain sack standing, 0.45 × 0.38 × 0.62 tall: a soft lumpy body (smooth shading, 12 to 16 sides, bulging low, slumping a little to one side), its neck gathered and tied with a `rope` cord 2.5 cm thick, the top tuft flaring above the tie. Linen `cloth` (STYLE.md canvas and sacking), one darker patch sewn on (a raised panel 1 cm proud, not paint). Budget: up to 1 200 triangles.
2. **`sack_pile`**: five sacks lying in a heap, 1.5 × 1.0 × 0.85: three on the ground side by side (lying, so their tied necks point out), two on top in the hollows. Each sack its own shape (vary length 0.55 to 0.7 m, tone ±8 %, slump); one of them a darker hessian brown (0.55, 0.42, 0.28). Reuse the sack function. Budget: up to 4 000.
3. **`chest`**: a strongbox 0.90 × 0.55 × 0.62 tall: `wood_dark` boards (3 cm, chamfered, tone per board), a slightly domed lid (3 to 4 boards), two `iron` bands over the lid and down the front and back, iron corner caps, two `leather` side handles, a `brass` lock plate (8 × 10 cm) on the front (+X). The lid is its own node **`lid`**, its origin on the hinge line (the back top edge, x = −0.275, z ≈ 0.45), so it can open about +Y. Budget: up to 3 000.
4. **`crate_bundle`**: two small crates (0.60 m cubes, built like `crate.glb`: boards, battens, corner posts) side by side with a third on top across them, lashed with two `rope` bands (2.5 to 3 cm thick, wrapping round the stack, with a knot). Total about 1.25 × 0.65 × 1.22. The top crate slightly rotated (5 to 8 degrees). Budget: up to 4 000.

## Materials
- `cloth`, `rope`, `wood`, `wood_dark`, `iron`, `brass`, `leather`. Nothing else.

## Nodes
- Each model's root named as the model. `chest` also `lid` (above). No other named nodes.

## Collision intent
- `sack_a`: **dynamic** (a physics prop to knock over): one box 0.42 × 0.36 × 0.62 at z 0.31, mass 35 kg, friction 0.8, restitution 0.0. The model must sit inside its collision within 5 cm or 10 % per side (PIPELINE, Collision: moving bodies).
- `sack_pile`, `chest`, `crate_bundle`: **static**: one or two boxes each fitted inside the model's bounds (`m.bounds_vs`).

## Files you write (only these)
- `engine/slice/assets_src/goods/goods.py`: `MODELS = {"sack_a": ..., "sack_pile": ..., "chest": ..., "crate_bundle": ...}`, each with its `bounds_vs` checks.
- `engine/slice/assets_src/goods/records.rec`, with these IDs and names (format of content/defs/meshes.rec and collision.rec; the asset record as engine/trials/asset_check/assets.rec):
  - `mesh #9102 mesh_sack_a`, `collision #9202 col_sack_a`, `asset #a081 asset_sack_a` (class `prop`)
  - `mesh #9103 mesh_sack_pile`, `collision #9203 col_sack_pile`, `asset #a082 asset_sack_pile` (class `prop`)
  - `mesh #9104 mesh_chest`, `collision #9204 col_chest`, `asset #a083 asset_chest` (class `prop`)
  - `mesh #9105 mesh_crate_bundle`, `collision #9205 col_crate_bundle`, `asset #a084 asset_crate_bundle` (class `prop`)
  - Each mesh record: `model = "<name>.glb"` and 1 to 4 coarse `parts` (the fallback); each asset record's `size` = the model's measured bounds.

## Build and self-check
- `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/goods` (Git Bash, from `G:/Dev/zlang-world`). It must end `CHECK OK goods`, with no FAIL line.
- Look at every preview in `engine/slice/out/assets/check/goods/` (each model's 3/4, front, side, top, capsule) and fix what reads wrong.

## Acceptance (what the art director checks)
1. `CHECK OK goods`: every rule PASS for all four; no KNOWN or EXCEPT lines.
2. Sacks read as soft filled cloth (lumpy, slumped, tied), not as capsules; the pile's sacks are visibly different from each other.
3. The chest reads as a heavy strongbox at 10 m (dark wood, iron bands), and its lock and handles at 1 m.
4. The crate bundle matches `crate.glb`'s construction and colour, smaller; the ropes are thick enough to read at 10 m and wrap the crates (touching them: no floating).
5. STYLE.md: chunky, chamfered, toned per part, no baked shadow, palette colours.

## Rules of the house
- Write only inside `engine/slice/assets_src/goods/`. Never edit lib.py, build.py, other assets, anything under `content/`, `ctxlang/` or engine code. Never run git (no add, commit, stash, checkout, reset, restore).
- Blender 5.2: `"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe"`, run only through `build_assets.sh --check`.
- End with a short report: each model's triangles and bytes, the CHECK line, the collision boxes, what you could not meet and why.
