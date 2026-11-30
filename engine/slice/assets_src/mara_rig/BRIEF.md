# Brief: Warden Mara on the shared skeleton (`mara_rig`: `npc_mara`)

Art director's brief for one modeller. Binding, in this order: this file, [../RIG.md](../RIG.md) (every rule), [../STYLE.md](../STYLE.md), [../PIPELINE.md](../PIPELINE.md). The look: `../mara.py` (the game's static Mara, `content/models/mara.glb`). The method: `../npcs/npcs.py` (three approved skinned NPCs on the `humanoid` skeleton: copy its armature, skinning, export and preview code; do not import it or rig_reference.py, whose `main()` runs on import).

## Purpose
- Mara as a skinned figure on the `humanoid` skeleton, so the animation runtime can play `idle` and `walk` on her (`content/rigs/humanoid_locomotion.glb`). The static `mara.glb` stays in the game until the runtime replaces it: this is a new file, `npc_mara.glb`, for `content/rigs/`.
- She must look like `mara.glb` side by side: the green coat flaring to the knee, the red scarf, the brown hat with its band, the satchel on its strap, the belt and buckle, boots, her face and hair.

## How
- Rebuild her body in the A-pose of RIG.md (arms 45 degrees down along the bones from (±0.18, 1.45) through the elbows (±0.378, 1.252) to the wrists (±0.562, 1.068); legs straight, feet 0.20 m apart) using `mara.py`'s shapes and colours: call `mara.py`'s helper functions where they fit (`_loft`, `_ribbon`; importing `mara` is safe: it only defines functions and `MODELS`), and re-lay the sleeves, hands and the satchel strap for the A-pose; the coat skirt must split at the back (and the front, if needed) so the legs walk through it.
- Fix the static model's known defects while you are at it (assets.rec, asset_mara: 16 zero-area triangles at the waist, 54 open borders): close every part.
- Crown (hat excluded) 1.80 m; hat top about 1.94 m as now.
- Skinning as npcs.py: at most 4 influences, smooth blends 5 to 8 cm at the joints, the coat skirt on `pelvis` and the thighs, hat and hair on `head`, the satchel on `pelvis` (its strap on `chest` and `spine_02`).
- Class `character`, under 12 000 triangles. Materials: `cloth`, `leather`, `skin`, `hair`, `iron`, `brass`.

## Files and check
- `engine/slice/assets_src/mara_rig/mara_rig.py`, a standalone Blender script: `"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup --python engine/slice/assets_src/mara_rig/mara_rig.py -- --out engine/slice/assets_src/mara_rig/out`. It writes `npc_mara.glb` and previews (rest beside the capsule and beside the static `mara.glb` imported for comparison; walk frames 0 and 9 side and 3/4; idle 15; head close-up) into `--out`, never into `content/`.
- Your Blender-side check as npcs.py's (27 joints, normalized weights, at most 4 influences, closed parts, no degenerate triangles). The art director runs asset_check (your sandbox can't).

## Acceptance
1. The Blender check passes; asset_check `PASS rig` (I run it).
2. Side by side with `mara.glb`, the same character: coat, scarf, hat, satchel, face.
3. Walk frames: knees and elbows bend cleanly, the coat parts for the legs without tearing, nothing passes through the body by more than 2 cm.

## Rules of the house
- Write only inside `engine/slice/assets_src/mara_rig/`. Never edit mara.py, npcs.py, rig_reference.py, lib.py, anything under `content/`, `ctxlang/` or engine code. Never run git.
- End with a short report: triangles, vertices, bytes, the check line, what you could not meet and why.
