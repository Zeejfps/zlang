# Rig standard: the shared humanoid

The rules every rigged asset of the living-world build follows (PLAN.md, Animation). Checked by `engine/trials/asset_check` on every GLB in `content/rigs/` (Checks, below). The reference rig, built to this file: `rig_reference/rig_reference.py`.
Doc style: PLAN.md's (bullets, one idea per line, decisions carry a `Why:`).

## Skeleton `humanoid`
- **One skeleton for every humanoid:** the player's body, NPCs and their variants. 27 joints: 23 deforming, 4 sockets. Why: clips are shared assets (PLAN: "a few shared base skeletons"); one skeleton means any clip plays on any humanoid with no retargeting.
- **Names and hierarchy are the contract.** A joint is found by name, never by index. `asset_check` holds the same table (`rig.ctx`, `JOINTS`): the two change together, never one.
- **Rest pose: A-pose**, standing, feet 0.20 m apart, arms 45 degrees down from level, palms down, metres, engine axes (+X forward, +Y the figure's left, Z up). Why: the A-pose deforms the shoulders better both ways (arms up, arms down) than a T-pose, and needs no sideways reach in the bind.
- **Origin** (`root`) at the ground between the feet. The figure faces +X. Height 1.80 m to the crown (the player's capsule).
- **Joint axes:** each joint's local +Y points along its bone toward its child (Blender's bone convention, kept through glTF); local +Z points to the front (+X); `foot_*` and `toe_*`, which point forward, take +Z up. Sockets have their parent's axes. Why: one rule gives every limb the same bend axis (local X), which IK and the gameplay pose's hit capsules use.
- Rest positions below are each joint's head (engine axes, metres). The reference rig is built from exactly these.

| joint | parent | head (x, y, z) | role |
|---|---|---|---|
| `root` | — | (0, 0, 0) | origin, motion; gameplay |
| `pelvis` | `root` | (0, 0, 0.95) | hips; gameplay, hit |
| `spine_01` | `pelvis` | (0, 0, 1.05) | |
| `spine_02` | `spine_01` | (0, 0, 1.17) | gameplay, hit |
| `chest` | `spine_02` | (0, 0, 1.30) | gameplay, hit |
| `neck` | `chest` | (0, 0, 1.50) | |
| `head` | `neck` | (0, 0, 1.58) | look-at; gameplay, hit |
| `clavicle_l` / `_r` | `chest` | (0, ±0.03, 1.45) | |
| `upper_arm_l` / `_r` | `clavicle_*` | (0, ±0.18, 1.45) | gameplay, hit |
| `lower_arm_l` / `_r` | `upper_arm_*` | (0, ±0.378, 1.252) | gameplay, hit |
| `hand_l` / `_r` | `lower_arm_*` | (0, ±0.562, 1.068) | gameplay |
| `thigh_l` / `_r` | `pelvis` | (0, ±0.10, 0.92) | foot IK; gameplay, hit |
| `calf_l` / `_r` | `thigh_*` | (0, ±0.10, 0.50) | foot IK; gameplay, hit |
| `foot_l` / `_r` | `calf_*` | (0, ±0.10, 0.08) | foot IK (the ankle); gameplay |
| `toe_l` / `_r` | `foot_*` | (0.13, ±0.10, 0.02) | foot IK (the ball) |
| `socket_hand_r` | `hand_r` | 5 cm along the hand | weapon, tool; gameplay |
| `socket_hand_l` | `hand_l` | 5 cm along the hand | off hand: lantern, shield |
| `socket_head` | `head` | (0, 0, 1.80) | hat, helmet |
| `socket_back` | `chest` | (−0.13, 0, 1.38) | a slung bow, a sheathed blade |
- **No fingers, no face joints.** Why: the style's hands are mitts and faces are modelled, not animated (assets_src/README.md, Style); a joint nothing drives costs skinning time.
- **Gameplay pose: 18 joints** (PLAN: "~15–20 bones"): `root`, `pelvis`, `spine_02`, `chest`, `head`, `upper_arm_l/r`, `lower_arm_l/r`, `hand_l/r`, `thigh_l/r`, `calf_l/r`, `foot_l/r`, `socket_hand_r`. The armature node lists them in its extras (`gameplay_bones`). Hit capsules hang on the ones marked hit; the weapon is `socket_hand_r`. The visual pose is all 27.
- **Foot IK chain:** `thigh` → `calf` → `foot` (ankle) → `toe` (ball). Thigh and calf are 0.42 m each; the ankle stands 0.08 m above the sole and the ball 0.02 m. The knee bends about the thigh's local X toward +X.
- **Sockets** are joints with no weights; their node extras name them (`{"socket": "hand_r"}`, `"hand_l"`, `"head"`, `"back"`). A held item attaches to its socket's frame as the lantern does to `socket_handle` (view/README.md, Models).

## Skinning
- **At most 4 influences a vertex:** one `JOINTS_0` / `WEIGHTS_0` set, nothing in `JOINTS_1`. Why: PLAN's compute skinning reads one `uvec4` and one `vec4`; 4 covers shoulders and hips.
- **Weights sum to 1** (within 0.001) on every vertex; a vertex with no weight is an error.
- **No weight on a socket** or on `root`: `root` carries the whole figure's motion, and skinning to it hides a missing weight.
- **Every vertex of a rig file's mesh is skinned.** A rigid prop held by a character is its own model, attached at a socket.
- The skinned mesh obeys PIPELINE.md like any model: the character budget (12 000 triangles), shared materials and their records, vertex colour as albedo.

## Clips
- **Names** from this list only: `idle`, `walk`, `run`, `turn_left`, `turn_right`, `jump`, `fall`, `land`, `interact`, `talk`, `wave`, `sit_down`, `sit`, `stand_up`, `attack`, `hit`, `die`, `get_up`. A new action adds its name here and in `asset_check`'s `CLIP_NAMES` first.
- **30 keys a second, from 0:** every channel keyed on every frame (`export_force_sampling`, `export_optimize_animation_size=False`). Why: the runtime samples by index with no search, and quantization (PLAN, Compression) wants a fixed rate.
- **Loops close:** a looping clip's last key repeats its first (`idle`: 61 keys over 2.0 s; `walk`: 31 over 1.0 s); the clip's length is its last key's time. The runtime wraps at the length and never blends the last key into the first (they are equal).
- **In place.** `root` stays at its rest pose; the pelvis bobs and sways; the character controller moves the capsule (PLAN: movement is code-driven).
- **Speed and stride** in the clip's extras, so the runtime matches foot speed: it plays a locomotion clip at rate = the capsule's ground speed / `speed`, and picks the clip whose `speed` is nearest (walk, then run). `stride` is the distance one cycle covers (`speed` × length). A planted foot slides back at exactly `speed` (the reference walk: 1.200 m/s measured in Blender).
- **Root motion** only for authored actions (lunges, vaults, paired kills: PLAN). Such a clip moves `root` and says `"root_motion": true` in its extras; the runtime sends the motion as a move request. Nothing in the reference set has root motion.
- **Clip extras** (glTF `animations[i].extras`, written from the Blender action's `clip` property):
  - `loop` (bool), `speed` (m/s, 0 standing), `stride` (m per cycle, 0 standing), `events` (list), optional `root_motion` (bool).
  - **Events:** `{ "time": seconds, "name": "footstep", "foot": "l" | "r" }`; other names (`hit_start`, `hit_end`, `release`) take what they need. Footsteps fall on the heel strikes: the reference walk's left at 0.0 s, its right at 0.5 s.
- The reference clips (procedural, `rig_reference.py`): `idle` 2.0 s (breathing, a head turn, the arms lowered to the sides, feet planted by two-bone IK); `walk` 1.0 s, 1.2 m/s, stride 1.2 m, feet planted 60 % of the cycle (IK on a foot path that slides back at exactly the speed), arms swinging against the legs.

## Files (skeleton and clips as separate assets)
Each GLB is one asset (PLAN, File formats), in `content/rigs/`:
- **`humanoid.glb` — the skeleton:** the armature node (`humanoid`, extras `{"skeleton": "humanoid", "gameplay_bones": "..."}`), the 27 joints in their rest pose, and one skin over them (its inverse bind matrices). No mesh, no animation. This file is the rest pose's authority.
- **`<skeleton>_<set>.glb` — a clip set:** the same armature and joints, and the set's animations (`humanoid_locomotion.glb`: `idle`, `walk`). No mesh. A set named `_locomotion` must hold `idle` and `walk`.
- **`<model>.glb` — a skinned mesh:** the same armature and joints, one skin, the mesh (its node's extras `{"skeleton": "humanoid"}`). No animation. NPC variants are skinned meshes (below).
- **Every rig file repeats the skeleton exactly:** the same joint names, parents and rest transforms (within 0.0001). The runtime binds a clip's channels to a mesh's joints by name. Why: glTF has no external skeleton reference; repeating it costs 27 nodes (6.5 KB) and lets every file load alone, while the check keeps them equal.
- **`content/rigs/` is read by nothing in the game** (engine/gltf refuses skins: `no_animation_runtime`), and never `content/models/`, where a skinned GLB fails the load and the data tests.
- Export: `lib.EXPORT_OPTIONS` with `export_skins=True`, `export_influence_nb=4`, `export_all_influences=False`, `export_def_bones=False` (sockets are joints), `export_leaf_bone=False`, `export_rest_position_armature=True`, `export_reset_pose_bones=True`; clip sets also `export_animations=True`, `export_animation_mode="ACTIONS"` (each action on an NLA track), `export_force_sampling=True`, `export_frame_step=1`, `export_optimize_animation_size=False`, `export_anim_slide_to_zero=True`. Each channel then has rotation, translation and scale (81 channels a clip).
- The exporter writes an action's custom property `clip` (a JSON string) as the animation's extras; `rig_reference.py` rewrites it as the object it holds (`fix_clip_extras`).

## NPC variants
- **Same skeleton, same rest pose:** a variant is a new skinned mesh (body shape, clothes, hair, colours) bound to the unchanged `humanoid` joints. Joints never move or scale per variant. Why: every clip plays on every variant; proportions that need other joint positions would need retargeting (offline, PLAN), which is excluded: no asset needs it.
- **Size:** a variant may be placed at a uniform scale of 0.92 to 1.08 (the instance's scale, not the skeleton's); the runtime scales clip `speed` and `stride` by it.
- **Shared parts:** heads, hats and held items are separate models at sockets where they vary independently; the body mesh stays one skinned mesh per variant.

## Checks (`asset_check`, rig files)
- Skeleton: every RIG.md joint present with its parent; no other joint; the armature node's extras name `humanoid`; the rest pose equal to `humanoid.glb`'s.
- Skinning: one weight set, sums to 1 (0.001), none on `root` or a socket, the character budget.
- Clips: names from the list, keys on the 30 Hz grid from 0, loops closed (each channel's last key equals its first within 0.0001), extras present, `idle` and `walk` in a `_locomotion` set.
- Controls (`tests/world/assets.sh`): a renamed joint, a set without `walk`, weights summing to 0.5: each fails with its own message.

## What the animation runtime needs from this
- Read rig GLBs through gltf's JSON reader and accessors (`gltf::split_glb`, `json::parse`, `gltf::open_accessor`, `gltf::component`), as `asset_check`'s `rig.ctx` does, or extend `engine/gltf` (the runtime's call; asset_check did not touch it).
- Convert joint transforms like any node: glTF (x, y, z) → engine (x, −z, y), C·M·C⁻¹ (engine/gltf/README.md, Axes). The armature node has an identity transform; the root joint's rest rotation turns the glTF frame so that, in engine axes, each joint's local frame is as Joint axes says.
- Rotation channels are quaternions (x, y, z, w), translations metres, linear interpolation, keys at k / 30 s.
- Bind clips to a mesh by joint name; play `walk` at ground speed / 1.2; fire `footstep` events at their times; keep `root` still (in place).
