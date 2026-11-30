# Brief: the road kit (`road_kit`: `waystone`, `signpost`, `cairn`)

Art director's brief for one modeller. Binding, in this order: this file, [../STYLE.md](../STYLE.md) (the look; its Do and Do-not lists are your checklist), [../PIPELINE.md](../PIPELINE.md) (export, pivots, budgets, geometry, collision, records), [../README.md](../README.md) (lib, materials). Imitate `../rocks.py` (`lib.faceted_rock`: noise-pushed icospheres cut by planes), `../lamp_post.py` (a post with stones at its foot) and `../props.py`.

## Purpose and where it is seen
- The pieces that mark the 1.5 km road from the valley's pass to Redbrook: the Waystone landmark (cell (1,0)), the Crossroads' signpost (cell (3,2)), cairns along the way. Seen from the road at 5 to 50 m; the waystone must read from 100 m as a deliberate standing stone, not a scatter rock.
- Kit pieces: a road has a dozen cairns; keep them cheap.

## The models (metres; origin at the base centre on z = 0, front +X)
1. **`waystone`**: a tall standing stone 2.6 m high, 0.9 m wide (y), 0.55 m deep (x), leaning 3 degrees, its faces broad and flat-ish (a `faceted_rock` squashed and cut by 6 to 8 planes so the front and back are two big facets), a carved band (a ring of slightly recessed facets 4 cm deep, 25 cm high) at 1.6 m, and on its front face a simple carved mark (a ring with a cross, made of recessed geometry 3 cm deep, about 40 cm across; no letters). `stone_plain` in `rock_warm` with `moss` on the up-facing top and the lowest 30 cm; a ring of 5 to 7 smaller packing stones (`stone_plain`, 20 to 35 cm) half-buried at its foot. Bases sink up to 5 cm. Class `kit`, budget 3 000. Static.
2. **`signpost`**: a `wood_dark` post (14 cm square, 2.6 m, slight lean) on a footing of stones (as the lamp post's), with three arms (`wood`, 0.85 to 1.1 m long, 18 cm tall, 4 cm thick, one end cut to a point) at different heights (2.25, 2.0, 1.75) pointing three ways (0, 120 and 215 degrees about Z), each arm with darker strokes as "writing" in vertex colour (no letters in geometry), iron nails as 2 cm bumps; a small cap board on the post. Class `kit`, budget 3 000. Static.
3. **`cairn`**: a heap of 7 to 10 stacked stones 1.1 m high, 0.9 m across at the base, tapering to a single upright top stone; each stone a `faceted_rock` (`stone_plain`), flat-ish so they stack believably, each resting on the ones below (touching: PIPELINE.md, no floating parts), tones from `rock` to `rock_warm`, `moss` on a few up-facing faces. Class `kit`, budget 3 000 (aim under 1 500: it repeats).

## Materials
- `stone_plain`, `wood`, `wood_dark`, `iron`. Nothing else (no `rock`: these are laid by people, STYLE.md's material table).

## Collision intent (all static)
- `waystone`: one box (or a rotated box following the lean) 0.8 × 0.5 × 2.5. `signpost`: one box over the post (0.2 × 0.2 × 2.6); the arms are above head height and have none. `cairn`: one box 0.8 × 0.8 × 1.0.
- Fit every box inside the model (`m.bounds_vs`).

## Files you write (only these)
- `engine/slice/assets_src/road_kit/road_kit.py`: `MODELS = {"waystone": ..., "signpost": ..., "cairn": ...}` with `bounds_vs` checks.
- `engine/slice/assets_src/road_kit/records.rec`:
  - `mesh #910d mesh_signpost`, `collision #920d col_signpost`, `asset #a08c asset_signpost` (class `kit`)
  - `mesh #910e mesh_waystone`, `collision #920e col_waystone`, `asset #a08d asset_waystone` (class `kit`)
  - `mesh #910f mesh_cairn`, `collision #920f col_cairn`, `asset #a08e asset_cairn` (class `kit`)
  - Each mesh record with 1 to 4 coarse `parts`; each asset record's `size` the measured bounds.

## Build and self-check
- `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/road_kit` (Git Bash, from `G:/Dev/zlang-world`). It must end `CHECK OK road_kit`, with no FAIL line.
- Look at every preview in `engine/slice/out/assets/check/road_kit/` and fix what reads wrong.

## Acceptance (what the art director checks)
1. `CHECK OK road_kit`: every rule PASS; no KNOWN or EXCEPT lines.
2. The waystone in flat silhouette reads as a raised stone (tall, broad, deliberate), clearly different from `rock_c` (the valley's tall scatter rock); its band and mark read at 10 m.
3. The signpost's arms point three different ways and read at 20 m.
4. The cairn reads as stones stacked by hand: flat stones, a taper, an upright top.
5. STYLE.md: chunky, irregular, no baked shadow, palette colours.

## Rules of the house
- Write only inside `engine/slice/assets_src/road_kit/`. Never edit lib.py, build.py, other assets, anything under `content/`, `ctxlang/` or engine code. Never run git (no add, commit, stash, checkout, reset, restore).
- Blender 5.2 runs only through `build_assets.sh --check`.
- End with a short report: each model's triangles and bytes, the CHECK line, the collision shapes, what you could not meet and why.
