# anim: the animation runtime

Skeletons, clips, the pose jobs, IK, the graph and the two poses of PLAN.md's Animation, modeled on ozz-animation's split (sample, blend, local to model, IK). Namespace `anim`. Imports `math` (engine/base) and std only: no loader, no renderer, no game.
Doc style: PLAN.md's (bullets, one idea per line, decisions carry a `Why:`).

## API
```
make_skeleton(S){ realloc, &heap, names, parents: []?u32, rest: []Xform, inverse_bind, gameplay: "a,b,..." } -> !Skeleton
make_clip(S){ realloc, &heap, skeleton, name, duration, info: ClipInfo, tracks: []Track, events: []Event } -> !Clip
bind_mesh(S){ realloc, &heap, skeleton, joint_names, inverse_bind, asset } -> !Binding     // a skinned mesh's joints -> bones
make_rig{ skeleton, clips, desc: GraphDesc } -> !Rig                                         // binds the graph; finds the body bones
start_pose{ rig } -> PoseState;  step_gameplay_pose{ rig, &state, dt } -> Fired              // the fixed tick; events fired
evaluate_gameplay_bones{ rig, state, out: []Mat4 }                                           // Skeleton.gameplay's model matrices
evaluate_visual_pose{ rig, a, b, alpha, root, ground: &fn{ x, y } -> f32, look: ?Vec3, ik, out: []Mat4 } -> Placement
compute_skinning{ model: []Mat4, binding, out: []Mat4 }                                       // the palette: model x inverse bind
jobs: sample_clip, blend_poses(_masked), make_additive, add_additive, compute_model; ik: solve_two_bone, place_feet, look_at
```
- Every job takes a bone list (`Skeleton.all`, `gameplay_closure`) and writes only those bones of arrays indexed by bone. Bones are sorted parents first.
- Errors name what is missing: `unknown_bone{ name, asset }` (a clip's channel, a mesh's joint, the gameplay list or a body bone the skeleton lacks), `bad_clip`, `bad_graph{ why, name }`, `bad_skeleton`.

## Loading (engine/gltf gives the inputs)
- A skeleton is plain slices, which `gltf::Skin` and `gltf::Part.local` give directly: the skin's joints, their part names, parents (the parent part when it is a joint), rest TRS and the skin's inverse binds; the gameplay list is the armature part's extras `gameplay_bones` (RIG.md).
- A clip's tracks are `gltf::Channel`s renamed to their part's name; ClipInfo and events come from the animation's extras (`loop`, `speed`, `stride`, `root_motion`, `events`).
- The glue (40 lines) lives with its callers: `engine/trials/anim_demo/rig.ctx` (`rigload::make_skeleton`, `make_clips`, `bind_mesh`, `read_graph_desc`). Why: anim imports math and std only, and gltf must not import anim.

## Clips
- **Sampled on the 30 Hz grid**, frame-major, three arrays (translations, rotations, scales): sampling reads two contiguous rows and never searches. Tracks keyed elsewhere are resampled when the clip is made; STEP tracks keep their keys (a per-bone flag). Why: RIG.md keys every channel on every frame, so the grid is the file's own data.
- A looping clip wraps at its length, its last key equal to its first; a playing state holds a normalized phase.
- **Memory (uncompressed, 40 bytes a bone a frame):** idle 65 907 bytes (27 × 61), walk 33 507 (27 × 31), 99 414 for the slice's clips.
- **Compression excluded:** PLAN's ACL-style quantized clips. Reason: the slice has two clips in 99 KB; a quantized form saves at most about 60 KB and needs ACL's per-bone error budget to be safe, and PLAN puts release compression in the derived-data step (meshopt's quaternion filters), which does not exist yet for models either.
- CUBICSPLINE keys are refused by the loader (`outside_subset`). Why: RIG.md keys every frame, LINEAR; nothing exports tangents.

## Graph
- **Data:** `GraphDesc` (the fields of an `anim_graph` record): parameters, the ground-speed parameter, the start state, states (a clip, or a 1D blend space: `param` and points ascending in `at`), transitions (`from` or any, `to`, `param` above or below a value, `blend` seconds). `bind_graph` resolves the names into a fixed-size `Graph` (indices only; 16 states, 32 transitions, 4 points, 4 parameters).
- **Rate matching:** a clip with a `speed` plays at the ground-speed parameter over its speed (RIG.md: walk at speed / 1.2); a blend space's phase rate is its points' rates weighted. Why: the capsule moves (code-driven), the feet follow.
- **Inertialization:** at a switch the offset between the pose before and the new state's pose (translation, rotation as a rotation vector) is stored for every bone; it decays to 0 over the blend time by a quintic flat at both ends. The old state is never evaluated again. Why: one evaluation a tick during a transition, not two (no cross-fade).
- **The anim_graph record:** `engine/slice/content/rigs/anim_graphs.rec`, `graph_humanoid_locomotion` (#9600): `idle`, and `move` (idle at 0, walk from 0.6 m/s on), idle → move above 0.05 m/s (0.25 s), move → idle below 0.02 m/s (0.3 s). The reader is `rigload::read_graph_desc` (the game's codec repeats it).

## Two poses
- **Gameplay pose:** `PoseState` is plain data (804 bytes: state, phase, 4 params, blend, elapsed, switch count, 32 offsets), equal by `==`, a component as it is. `step_gameplay_pose` runs at the fixed tick: transitions, then the phase; it samples clips only at a switch (every bone, for the offsets). `evaluate_gameplay_bones` samples the 18 gameplay bones and their ancestors (22) and returns the 18 model matrices. No IK.
- **Visual pose:** a pure function of (state at tick n, state at tick n+1, alpha, ground, look target): one motion lerped (phase the short way round) when no switch lies between, else both poses blended; then foot placement and look-at; all 27 bones. It never writes a state.
- **Foot placement:** each ankle's target is the ground under it + the ankle height (0.08 m) + the clip's lift; the pelvis drops as far as the lower foot needs (at most 0.35 m); two-bone IK bends each knee forward; the foot keeps its model rotation. Toe alignment to the slope is excluded. Reason: the proof is the ankle within 1 cm; a toe pitch needs the ball's ground too and a limit, and nothing in the slice stands on steep ground yet.
- **Joint axes:** the knee's bend axis and the head's forward come from the rest pose (the figure faces +X), not from a named local axis. Why: converted to engine axes (C·M·C⁻¹), glTF's joint frames carry the bone along local +Z, not RIG.md's +Y (that holds in Blender's bone frame): measured, 20 of 21 joints.

## Measured (anim_demo, -O2, one thread, this machine)
- Gameplay pose: 0.94 µs an actor a tick (step + 18 bones). Visual pose: 3.1 µs an actor a frame (27 bones, foot IK on a slope, look-at).
- SoA: the clip rows are the SoA layout that pays (contiguous runs per frame). A 4-wide SoA math kernel is excluded. Reason: ctxlang has no SIMD types, and the measured cost (100 actors: 0.1 ms gameplay, 0.3 ms visual) is under PLAN's µs-per-actor budget.

## Proofs
- `bash engine/slice/tests/world/anim.sh`: unit tests here and in gltf_demo; every content model hashed equal by the old and new loader; the reference skeleton against RIG.md's table; clips and their extras; the reference figure and the four NPCs bound and checked; sampling at keys; skinning at rest and at a known pose (hand-computed); inertialization; foot IK on three grounds; foot slide at 1.0, 1.4 and 2.0 m/s; determinism over 10 000 ticks; timing; memory; `engine/slice/out/anim/anim_poses.png`. Each with its control.
