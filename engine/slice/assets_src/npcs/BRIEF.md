# Brief: the humanoid NPCs on the shared skeleton (`npcs`: `npc_villager`, `npc_trader`, `npc_guard`)

Art director's brief for one modeller. Binding, in this order: this file, [../RIG.md](../RIG.md) (the skeleton, skinning, files: every rule), [../STYLE.md](../STYLE.md) (the look, people's proportions; its Do and Do-not lists are your checklist), [../PIPELINE.md](../PIPELINE.md), [../README.md](../README.md). Imitate `../mara.py` (Warden Mara: lofted body, coat, scarf, hat, face: **the look to match**) and `../rig_reference/rig_reference.py` (the armature, skinning by bone segments, export of rig files: **the method to follow**).

## Purpose and where it is seen
- The people of the living world: villagers of Redbrook, the caravan's trader, a guard on the road. They walk (the `walk` clip at 1.2 m/s) and stand (`idle`), seen from 1 to 30 m; at dialogue distance (1.5 to 2.5 m) the face matters as Mara's does.
- Three skinned meshes on the **unchanged `humanoid` skeleton** (RIG.md, NPC variants): different clothes, hats, colours and padding; joints never move. They play `content/rigs/humanoid_locomotion.glb`'s `idle` and `walk` as they are.

## The figures (metres, RIG.md's axes: +X forward, +Y the figure's left, Z up; A-pose rest)
- **Shared base** (one function, three outfits): Mara's construction (lofted sections, smooth shading split above 60 degrees, mitt hands, boots, a modelled face: eyes, brows, nose, mouth line, ears; hair as chunky masses). Crown at 1.76 to 1.84 m (hat excluded). The body must follow RIG.md's joints: shoulders at 1.45, elbows at (±0.378, 1.252), wrists at (±0.562, 1.068), hips at 0.92, knees at 0.50, ankles at 0.08; arms modelled hanging 45 degrees down along the bones (the A-pose), legs straight down.
- **`npc_villager`**: a farmer of Redbrook. Rolled-sleeve linen shirt (cream), a muted red waistcoat (STYLE.md's red ochre, as cloth), brown trousers tucked into boots, a straw hat (`thatch`, wide brim 0.46 m), short dark-blond hair, a neckerchief. Sturdy: padding on the belly and shoulders 2 to 3 cm.
- **`npc_trader`**: the caravan's trader. Long travelling coat (deep blue-grey (0.24, 0.28, 0.36)) to the knees, split at the back so the legs can walk, a broad leather belt with a purse and a brass buckle, a wide-brimmed felt hat with a feather-free band, a full beard (`hair`, grey-brown), a satchel strap across the chest. Older and rounder: padded belly 4 to 5 cm.
- **`npc_guard`**: a road guard. A padded gambeson (dull green (0.30, 0.36, 0.25) quilted in vertical bands), an `iron` kettle hat (brimmed helmet) or a steel cap, leather bracers, a belt with a sheathed short sword hanging on the left hip (scabbard `leather`, hilt `iron`, skinned to `pelvis` and `thigh_l` lightly so it swings), boots. Broad shouldered (shoulder padding 4 cm), clean-shaven, a scar line in vertex colour is welcome.
- Hands: mitts with a thumb (Mara's). No finger joints exist (RIG.md).
- Faces: each different (nose shape, brows, skin tone from (0.86, 0.66, 0.53) to (0.62, 0.45, 0.33)); never pure black eyes on white: Mara's eye colours.

## Skinning (RIG.md, Skinning: every rule binds)
- Every vertex skinned, at most 4 influences, weights sum to 1, none on `root` or a socket.
- Smooth blends at the shoulders, elbows, hips and knees over 5 to 8 cm (rig_reference's `weights_for` blends over 5 cm: extend it), so the `walk` and `idle` clips do not crease or tear the coat. The coat's skirt follows the thighs (blend `pelvis` and `thigh_*` by how far toward each leg a vertex is), the hat follows `head`, the beard `head`.
- Rigid parts (buckles, the sword's hilt) weighted to one bone.

## Budget, materials, files
- Class `character`, 12 000 triangles each; aim 6 000 to 10 000.
- Materials: `cloth`, `leather`, `skin`, `hair`, `iron`, `brass`, `thatch`, `rope`. Nothing else.
- **Script:** `engine/slice/assets_src/npcs/npcs.py`, a standalone Blender script run as `"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup --python engine/slice/assets_src/npcs/npcs.py -- --out engine/slice/out/art/npcs`. Copy what you need from `rig_reference.py` (do not import it: importing it runs its `main()` and rewrites `content/rigs/`). Build the armature exactly as rig_reference's `build_armature` (the same joints, rest pose, axes); export each figure as a skinned mesh rig file exactly as rig_reference exports `rig_reference.glb` (its `RIG_EXPORT`, armature plus mesh, no animations), the mesh object's custom property `skeleton = "humanoid"`.
- It writes `npc_villager.glb`, `npc_trader.glb`, `npc_guard.glb` and previews into `--out` (never into `content/`). Previews per figure: the rest pose beside the 1.8 m capsule; the `walk` clip at frames 0 and 9 from the side and 3/4; `idle` frame 15; a head close-up from the front at 0.8 m. To pose them, build the clips with rig_reference's pose functions (copied) or import `content/rigs/humanoid_locomotion.glb`'s actions.

## Self-check
- `"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup --python engine/slice/assets_src/npcs/npcs.py -- --out engine/slice/out/art/npcs`, then
- `kotor/tools/ctxc run engine/trials/asset_check -- engine/slice/out/art/npcs/npc_villager.glb engine/slice/out/art/npcs/npc_trader.glb engine/slice/out/art/npcs/npc_guard.glb` (from `G:/Dev/zlang-world` in Git Bash, `export PATH="/g/Dev/msys64/mingw64/bin:$PATH"` first): three `PASS rig` lines, `0 errors`.
- Look at every preview and fix what reads wrong: no creases, tears or limbs through the coat in the walk frames.

## Acceptance (what the art director checks)
1. asset_check: three `PASS rig` lines (27 joints, skinned vertices, at most 4 influences), 0 errors.
2. Rest pose beside the capsule: crown 1.76 to 1.84 m; joints inside the body where RIG.md puts them.
3. Walk frames: knees and elbows bend cleanly, the coat skirts follow the legs without tearing, nothing passes through the body by more than 2 cm.
4. Each figure reads as its role in flat silhouette at 20 m (straw hat and waistcoat; long coat, hat and beard; helmet, padded coat and sword) and matches Mara's style at 2 m (face, chunky clothes, mitt hands).
5. STYLE.md: palette colours, no baked shadow, nothing under 1 cm except on the face.

## Rules of the house
- Write only `engine/slice/assets_src/npcs/**` and `engine/slice/out/art/npcs/**`. Never edit rig_reference.py, lib.py, build.py, other assets, anything under `content/`, `ctxlang/` or engine code. Never run git (no add, commit, stash, checkout, reset, restore).
- End with a short report: each figure's triangles, vertices, bytes, the asset_check lines, what you could not meet and why.
