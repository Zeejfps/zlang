# Friction: assets (living world, technical artist / pipeline)

Entry form: **Area** · what happened · fix or workaround · suggested real fix. Shared with the art director: append only.

## 1. Blender's exporter writes some index buffers in a run-dependent order
- **Area:** Blender.
- **What happened:** a 6016-triangle UV sphere (`tests/world/assets_bad/models/bad_budget.glb`) exported twice gives the same JSON and vertex data but a different index buffer: every triangle present, in another order. Flat or smooth shading alike; `PYTHONHASHSEED=0` doesn't change it. mara.glb has the same (README.md, "geometry-identical only").
- **Fix or workaround:** PIPELINE.md, Determinism accepts geometry-identical (the triangles as a set); asset_check's results don't depend on the order. README.md lists 17 byte-identical models; crate, lamp_post and barrel re-verified with this build's lib.py and build.py, and the reference rig's three GLBs over two runs.
- **Suggested real fix:** sort each primitive's triangles in `lib.export` after the exporter runs (a canonical order). It changes the committed GLBs' bytes once, so it waits for a rebuild of all models the manager commits.

## 2. engine/gltf has no reader for skins and animations
- **Area:** glTF.
- **What happened:** the rig checks need joints, inverse bind matrices, JOINTS_0/WEIGHTS_0 and animation samplers; `gltf::load_model` refuses them (`no_animation_runtime`), and engine/gltf isn't mine to change.
- **Fix or workaround:** `engine/trials/asset_check/rig.ctx` reads the JSON with `json::parse` and the accessors with `gltf::open_accessor` / `gltf::component`, building a `gltf::Reader` itself (engine/gltf has no api.ctx, so its internals are visible). `gltf::index_array` returns object nodes only, so a skin's `joints` (an array of numbers) needs its own loop.
- **Suggested real fix:** the animation runtime adds skins and animations to engine/gltf's subset (a `Skin` and `Animation` in `Model`), and asset_check's rig.ctx switches to it.

## 3. A mesh record's parts are no declared size
- **Area:** assets.
- **What happened:** the scale rule first compared each model's box with its mesh record's `parts` (the shapes it was fitted to): 9 of 19 failed for no defect. Rotated parts' boxes overstate (rock_a: 3.4 × 3.0 × 2.9 m of parts around a 2.6 × 1.9 × 1.2 m rock), fallbacks are coarse (Mara's parts 11 cm wider), and the mine kit's parts reach 5 m above it.
- **Fix or workaround:** the asset record states `size` (metres, the size it was briefed at); scale is each axis within 5 cm or 10 % of it. A 10× export fails at 900 %.
- **Suggested real fix:** **Plan change proposed:** the mesh record carries `class` and `size` (GAME.md, Definition record shapes), and asset_check's `assets.rec` keeps only waivers. Reason: they describe the asset, as `model` does; one record to write per asset, not two.

## 4. PLAN's stale check stores what a check can measure
- **Area:** plan.
- **What happened:** PLAN, Collision: "the record stores the model's bounds or content hash. Tool and loader warn on mismatch." A stored hash goes stale on every rebuild of a byte-identical-but-for-order model (1), and stored bounds duplicate the model.
- **Fix or workaround:** asset_check's `collision_fit` measures the collision's box against the model's on every run (no invisible walls; moving bodies' models inside their collision), each side within 5 cm or 10 %.
- **Suggested real fix:** **Plan change proposed:** "Stale check: a content check fits each collision record to its model's bounds every run (asset_check); the record stores nothing." Reason: a measured fit can't go stale.

## 5. glTF has no external skeleton
- **Area:** plan.
- **What happened:** PLAN, Animation: "Skeletons and clips are their own assets." A glTF skin's joints are nodes of the same file; a clip set or a skinned mesh can't point at `humanoid.glb`.
- **Fix or workaround:** every rig file repeats the skeleton's 27 joints (6.5 KB) under an armature node whose extras name it; asset_check requires names, parents and rest pose equal to `humanoid.glb`'s (RIG.md, Files). The runtime binds by joint name.
- **Suggested real fix:** none needed; PLAN could say "each rig file repeats its skeleton, checked equal to the skeleton asset".

## 6. The exporter writes an action's property as a JSON string
- **Area:** Blender.
- **What happened:** the clip extras were set as one JSON-string custom property on each action (`action["clip"]`); the exporter writes action properties as the animation's `extras`, so they went out as `{"clip": "<json text>"}`. Untried: a dict-valued ID property.
- **Fix or workaround:** `rig_reference.py`'s `fix_clip_extras` rewrites the GLB's JSON chunk with the parsed object (padded to 4 bytes); deterministic.
- **Suggested real fix:** keep the rewrite in lib (`lib.export_rig`) when the modellers build the real humanoid's clips.

## 7. NLA tracks play under preview renders
- **Area:** Blender.
- **What happened:** the clips are NLA tracks (so `export_animation_mode="ACTIONS"` exports each); the "rest pose beside the capsule" preview then rendered the walk.
- **Fix or workaround:** previews mute the tracks and set each shot's action.
- **Suggested real fix:** none; noted for whoever renders clips.

## 8. A native exe can't read a path across drives
- **Area:** toolchain.
- **What happened:** `build_assets.sh --check` on an asset folder outside the repository (scratch on C:, the checkout on G:) passed `--add` a path from `realpath --relative-to`, which can't cross drives; asset_check failed with `std::fs::not_found`.
- **Fix or workaround:** the folder's records path goes through `cygpath -m` (a `G:/...` path the native exe reads); GLB paths stay relative to the repository.
- **Suggested real fix:** none; Git Bash paths given to native programs need `cygpath -m` when absolute.

## 9. Real defects in the existing models
- **Area:** assets.
- **What happened:** the first asset_check run found: the Arcform cabin with 256 zero-area wood triangles (walls), 104 non-manifold edges, 496 open wood_dark borders in the roof on no other surface, 3 parts 1 cm off everything, and its root node named `cabin` in cabin_arcform.glb; Mara with 16 zero-area leather triangles at the waist and 54 open borders up to 3.6 cm from any surface; the mine cart with 42 parts in 6 groups 1.1 to 5 cm off its body; the lantern's handle (4 parts) 1.3 cm off the cap.
- **Fix or workaround:** each is a KNOWN line in `engine/trials/asset_check/assets.rec`, counted: more failures than recorded fail.
- **Suggested real fix:** fix the models (the lantern and Mara in their scripts; the cabin and the cart in Arcform) and remove the lines.

## 10. Another agent's half-done edits broke the game build during acceptance
- **Area:** toolchain.
- **What happened:** `bash engine/slice/run.sh --headless --frames 10` failed twice with errors in `engine/slice/app/*.ctx` (`app::Sync has no field ring`, `free_terrain` not found): another agent's work in progress in the shared checkout.
- **Fix or workaround:** waited and retried, as COMMON.md says.
- **Suggested real fix:** worktrees per agent (FRICTION.md, top 6).

## 11. `mut` on a slice field
- **Area:** ctxlang.
- **What happened:** union-find helpers written `fn find_root { mut up: []mut u32, ... }` wanted `&up` of a `let mut` slice; the slice's elements were already mutable through `[]mut`.
- **Fix or workaround:** `up: []mut u32`, passed as is. The compiler's error said both what and where.
- **Suggested real fix:** none; the quickref could say a `[]mut T` field needs no `mut` to write its elements.
