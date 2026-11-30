# Brief: the pack mule (`mule`)

Art director's brief for one modeller. Binding, in this order: this file, [../STYLE.md](../STYLE.md) (the look; its Do and Do-not lists are your checklist), [../PIPELINE.md](../PIPELINE.md) (export, pivots, budgets, geometry, collision, records), [../README.md](../README.md) (lib, materials). Imitate `../mara.py` (a character from lofted sections, smooth shading, `_loft`, `_ribbon`, cords) and `../lib.py`'s primitives (`lathe`, `tube`, `box`).

## Purpose and where it is seen
- The caravan's pack animal: stands beside the wagon or alone loaded with packs, at the outpost, the crossroads and in Redbrook. Seen from 2 to 30 m in daylight; the player walks round it and talks to its trader beside it.
- **A static pose**, not rigged: standing square, head a little low and turned 10 degrees to its left, one hind hoof cocked (resting). Why: RIG.md has only the humanoid skeleton; a quadruped skeleton and clips are outside this build (say so in the records' comment). The model is a plain mesh in `content/models/`.

## Shape and dimensions (metres; +X = where it faces, +Y its left, Z up)
- **Body:** withers at 1.40, back at 1.30, belly at 0.70; nose to rump 1.95 (tail beyond to about 2.15); barrel 0.55 m wide. A mule, not a horse: big head (0.55 m long), long ears (0.28 m, a little splayed), a short upright mane, a thin tail with a tuft, slim legs with knobbly knees and small boxy hooves (12 cm across).
- Built from lofted sections and tubes (smooth shaded, split above 60 degrees, as `mara.py`'s body), chunky and slightly toy-like (STYLE.md: chunky; the legs 10 to 15 % thicker than a real mule's).
- **Coat:** grey-brown `hair` (0.42, 0.35, 0.28) with a pale muzzle and belly (0.70, 0.62, 0.52) and a dark dorsal stripe and mane (0.22, 0.17, 0.13); eyes dark (0.10), small; hooves `leather` dark (0.20, 0.16, 0.12).
- **Pack saddle and load:** a wooden pack saddle (a sawbuck: two crossed `wood_dark` X frames) on a `cloth` blanket (STYLE.md's red accent, muted: (0.55, 0.20, 0.14), a darker stripe), a `leather` girth under the belly, breast strap and breeching; two `cloth` panniers (canvas bags, lumpy, filled) hanging on each side, a rolled `cloth` bundle lashed across the top with `rope`. A `leather` halter on the head with a `rope` lead hanging to the chest.
- Everything touches: straps lie on the body (1 cm off at most), panniers hang against the saddle and body. The four hooves (three standing, one tipped on its toe) reach z = 0.

## Budget, materials, nodes
- **Class `character`** (it is a creature; the class's height rule 1.5 to 2.1 m holds: ears to about 1.75), budget 12 000; aim for 5 000 to 8 000.
- Materials: `hair`, `leather`, `cloth`, `rope`, `wood_dark`, `iron` (buckles and rings only), `skin` is not used. Nothing else.
- **Nodes:** root `mule` at the origin: the centre between its four hooves on z = 0. A node `head` (pivot at the top of the neck where it meets the withers' front, about (0.55, 0, 1.35)) holding the neck's upper half, head, ears, halter: the game may turn it toward the viewer as it does Mara's (`face`). Nothing else named.

## Collision intent (static)
- A static obstacle: one box over the body (about 1.6 × 0.9 × 1.3 from the ground, centred under the barrel), and a smaller box for the neck and head (about 0.6 × 0.4 × 0.8). Fit inside the model's bounds with `m.bounds_vs`.

## Files you write (only these)
- `engine/slice/assets_src/mule/mule.py`: `MODELS = {"mule": mule}` with its `bounds_vs` checks and a side view (`m.view`).
- `engine/slice/assets_src/mule/records.rec`:
  - `mesh #9106 mesh_mule { model = "mule.glb" face = "head" face_limit = 40.0 parts = [ ...4 to 8 coarse shapes: body, neck, head, legs... ] }`
  - `collision #9206 col_mule { mesh = @mesh_mule body = "static" shapes = [ ... ] }`
  - `asset #a085 asset_mule { mesh = @mesh_mule class = "character" size = (X, Y, Z) }`: the measured bounds.
  - A comment: static pose, no quadruped skeleton in RIG.md.

## Build and self-check
- `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/mule` (Git Bash, from `G:/Dev/zlang-world`). It must end `CHECK OK mule`, with no FAIL line.
- Look at every preview in `engine/slice/out/assets/check/mule/` and fix what reads wrong.

## Acceptance (what the art director checks)
1. `CHECK OK mule`: every rule PASS; no KNOWN or EXCEPT lines.
2. Side view in flat silhouette: unmistakably a mule (long ears, big head, short mane, slim legs), not a horse, dog or cow.
3. Beside the capsule: withers at the capsule's shoulder height, ears above its head.
4. The pack reads at 10 m: saddle frame, two panniers, a bundle on top; the straps read at 3 m.
5. STYLE.md: chunky, smooth body with crisp tack, no baked shadow, palette colours.

## Rules of the house
- Write only inside `engine/slice/assets_src/mule/`. Never edit lib.py, build.py, other assets, anything under `content/`, `ctxlang/` or engine code. Never run git (no add, commit, stash, checkout, reset, restore).
- Blender 5.2 runs only through `build_assets.sh --check`.
- End with a short report: triangles, bytes, the CHECK line, the collision boxes, what you could not meet and why.
