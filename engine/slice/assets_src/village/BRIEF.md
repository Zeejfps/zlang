# Brief: Redbrook's yard pieces (`village`: `well`, `market_stall`, `notice_board`, `fence_a`)

Art director's brief for one modeller. Binding, in this order: this file, [../STYLE.md](../STYLE.md) (the look, Redbrook's colours; its Do and Do-not lists are your checklist), [../PIPELINE.md](../PIPELINE.md) (export, pivots, budgets, metrics, geometry, collision, records), [../README.md](../README.md) (lib, materials). Imitate `../props.py`, `../lamp_post.py` (a post, an arm, stones at the foot) and `../lib.py`'s primitives. Look at `../redbrook/redbrook.py` if it exists: these pieces share its red boards, white trim and stone footing (copy the functions you need into your script; do not import from or edit that folder).

## Purpose and where it is seen
- What fills Redbrook's square and lanes between its houses: a well at the centre, a market stall, a notice board, fences along the lanes and round the gardens. Seen from 2 to 30 m in daylight, walked round and past.

## The models (metres; origin at the base centre on z = 0, front +X)
1. **`well`**: a round well wall of laid `stone` (outer diameter 1.6 m, wall 0.3 m thick, 0.8 m high, a `stone_plain` coping ring of faceted stones), dark water surface inside 0.6 m down (a `stone_plain` disc coloured (0.10, 0.13, 0.14): the "water", closed, no glass); two `wood` posts (14 cm) rising to 2.1 m carrying a small gabled roof of `wood_dark` shingles (1.3 × 1.9 m, 35 degrees, ridge along Y), a windlass (a `wood` log 16 cm across between the posts, an `iron` crank on its +Y end), a `rope` from the windlass down to a `wood` bucket (iron hoops) hanging just above the wall's rim (the rope must touch the bucket and the windlass). Class `prop`, budget 4 000. Static.
2. **`market_stall`**: a trader's stall 2.6 m wide (y) × 1.6 m deep (x): a `wood` counter 0.95 m high across the front (+X) with a front of red boards (STYLE.md), four `wood_dark` posts to 2.3 m (front) and 2.6 m (back), a sloping `cloth` awning (striped: cream (0.80, 0.74, 0.60) and the muted red (0.55, 0.20, 0.14), stripes running front to back, 25 cm wide, the front edge cut in a scalloped valance) 4 to 6 cm thick with a 4 cm sag, and goods on the counter: two baskets (woven look: `wood_light` toned `wood` bands), a row of three small sacks, a few apples (red spheres, `fruit`, 8 cm, at most 9). Class `prop`, budget 4 000. Static. The space behind the counter is open (no walls): it is not an interior.
3. **`notice_board`**: two `wood_dark` posts (12 cm) 2.2 m high, a board 1.3 × 0.9 m (`wood`, boards with a white trim frame) between them at 1.0 to 1.9 m, a small two-board roof over it (`wood_dark`), five or six pinned notices (`cloth` sheets, cream (0.82, 0.78, 0.66), 18 to 25 cm, 1 cm thick, tilted a few degrees, each touching the board) with dark strokes for writing as darker vertex colour (never letters in geometry), stones at the posts' feet (`stone_plain`, as the lamp post's). Faces +X. Class `kit`, budget 3 000. Static.
4. **`fence_a`**: one section of a **post-and-rail** fence (no pickets), 2.5 m long along X: **one post only, at x = −1.25** (`wood`, 11 cm square, 1.15 m high, its top cut at an angle), and two rails (`wood`, 9 × 4 cm, the upper at 0.95, the lower at 0.45) on the post's +Y face running from it to x = +1.25 + 0.05, where the next section's post receives them. Why one post: sections snap end to end every 2.5 m, and two posts at a joint would overlap and z-fight; the last section of a run takes a lone post (the next section's, placed alone is fine: the rails then touch it). Weathered `wood_grey` with a little white paint left on the post's top; one rail sags 2 cm; rail ends uneven by 1 cm. Class `kit`, budget 3 000 (aim under 600: it repeats by the dozen). Static.

## Materials
- `stone`, `stone_plain`, `wood`, `wood_dark`, `iron`, `rope`, `cloth`, `fruit`. Nothing else.

## Collision intent (all static)
- `well`: one box 1.6 × 1.6 × 0.8 (the wall), two thin boxes for the posts. `market_stall`: the counter box and the four posts. `notice_board`: one box over posts and board (0.3 m deep). `fence_a`: one thin box over the rails (2.5 × 0.12 × 1.15), the post included.
- Fit every box inside the model's bounds (`m.bounds_vs`).

## Files you write (only these)
- `engine/slice/assets_src/village/village.py`: `MODELS = {"well": ..., "market_stall": ..., "notice_board": ..., "fence_a": ...}` with `bounds_vs` checks; for `fence_a` also a view of three sections in a row is welcome but not required.
- `engine/slice/assets_src/village/records.rec`:
  - `mesh #9109 mesh_market_stall`, `collision #9209 col_market_stall`, `asset #a088 asset_market_stall` (class `prop`)
  - `mesh #910a mesh_well`, `collision #920a col_well`, `asset #a089 asset_well` (class `prop`)
  - `mesh #910b mesh_fence_a`, `collision #920b col_fence_a`, `asset #a08a asset_fence_a` (class `kit`)
  - `mesh #910c mesh_notice_board`, `collision #920c col_notice_board`, `asset #a08b asset_notice_board` (class `kit`)
  - Each mesh record with 1 to 6 coarse `parts`; each asset record's `size` the measured bounds.
  - `fence_a`'s origin: PIPELINE.md's kit-piece rule puts it at the base centre of the 2.5 m span (x = 0), the post at x = −1.25; if `asset_check`'s origin rule objects, keep the span centred and say so.

## Build and self-check
- `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/village` (Git Bash, from `G:/Dev/zlang-world`). It must end `CHECK OK village`, with no FAIL line.
- Look at every preview in `engine/slice/out/assets/check/village/` and fix what reads wrong.

## Acceptance (what the art director checks)
1. `CHECK OK village`: every rule PASS for all four; no KNOWN or EXCEPT lines.
2. The well reads at 30 m (roof, posts, round wall); the bucket and crank at 3 m.
3. The stall reads as a market stall at 20 m (striped awning, counter, goods).
4. The notice board's notices read as paper at 3 m, no letters.
5. Three `fence_a` sections in a row join with no gap and no overlap.
6. STYLE.md: chunky, irregular, no baked shadow, palette colours.

## Rules of the house
- Write only inside `engine/slice/assets_src/village/`. Never edit lib.py, build.py, other assets' folders (read them only), anything under `content/`, `ctxlang/` or engine code. Never run git (no add, commit, stash, checkout, reset, restore).
- Blender 5.2 runs only through `build_assets.sh --check`.
- End with a short report: each model's triangles and bytes, the CHECK line, the collision shapes, what you could not meet and why.
