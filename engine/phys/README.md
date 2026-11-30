# engine/phys

Box3D (namespace `b3`) and the physics seam the game calls (namespace `phys`). Trial findings:
[BOX3D_TRIAL.md](BOX3D_TRIAL.md).

## Files
- `phys.ctx`: the world, bodies, statics, height fields, sensors, stepping, events, origin shift, queries.
- `character.ctx`: the first-person character (`Character`, `move_character`).
- `seams.ctx`: seamless height fields between neighbouring cells (needs the Box3D patch).
- `b3.ctx`: Box3D's C API, one-to-one: C function names (`b3::b3World_Step`), struct names without `b3`, C field names (`type` is `kind`).
- `b3_layout.ctx`: generated layout check of every `b3` struct against C (`tools/gen_layout.sh` regenerates it from `tools/layout.c`).
- `phys_test.ctx`: `kotor/tools/ctxc test engine/trials/box3d phys_tests`.
- `build_box3d.sh`, `patches/`: the library (below).

## Building the library
- `bash engine/phys/build_box3d.sh` compiles `engine/third_party/box3d-042be58/src/*.c` with gcc into `.../build/libbox3d.a`. No CMake. Idempotent: does nothing if the archive is newer than every source.
- Flags: `-std=gnu17 -O2 -DNDEBUG -DB3_ENABLE_ASSERT -ffp-contract=off`. Asserts stay on (a bad def stops with a message); no FMA contraction (determinism). AVX2 is picked at run time; threads are Box3D's own (`workers` in `new_world`).
- `b3::Box3d` carries `#c_link{ lib = "box3d", archive = true, dirs = [...] }`: a program that calls phys links the archive.
- After rebuilding the archive, delete the program's exe under `ctxlang/build/run/<program>-*/`: ctxc doesn't relink for a changed archive alone.
- The sources carry one local patch (`patches/box3d-seamless-fields.patch`, recorded in `engine/third_party/VERSIONS.md`). Re-apply it when updating Box3D.

## Conventions
- Every position in and out is a `world::Pos`; every vector (velocity, impulse, normal) is ours: Z up, meters, seconds, kilograms, radians.
- Box3D runs in a **local frame**: origin at the south-west corner of the world's origin cell, and Box3D's own axes (Y up). `to_b3` / `from_b3` convert: ours (x, y, z) is Box3D's (x, z, −y), exact.
- Bodies are keyed by entity ID (`u64`, never 0). Statics without one (terrain, level geometry) are `NO_ID` in queries and events.
- One fixed tick per `step` (`TICK`, 60 Hz, 4 sub-steps). Teleports, velocities and kinematic targets are requests set between steps.
- `phys` imports neither data nor render. The game never calls `b3`.
- `main` receives `mut physics: phys::Physics` and passes it to `new_world`, which keeps it.

## API
| Call | What |
|---|---|
| `new_world{ physics, heap, origin_cx, origin_cy, workers } -> World` | gravity −9.81 m/s² along Z; `workers` 1 steps on the caller's thread |
| `free_world{ &w }` | frees Box3D's world and what phys owns |
| `add_heightfield{ &w, field = HeightField{ cx, cy, heights, min_z, max_z, holes, materials, surfaces, seamless, .. } }` | 257² u16 heights, row-major from the south-west corner (sample (i, j) at x = i × 0.5, y = j × 0.5, index j × 257 + i); holes and materials per cell (256²); `seamless` (default on) for cells with neighbours; one field a cell |
| `remove_heightfield{ &w, cx, cy }`, `has_heightfield{ w, cx, cy }` | a cell streaming out; data it made goes with it, data `attach_heightfield` lent goes back |
| `build_heightfield{ physics, field, heights, cell_ids } -> BuiltField` | the slow part (about 10 ms at 257²) without a world, into the caller's scratch (`BUILD_HEIGHTS` f32, `BUILD_CELLS` u8): any thread may build while the world steps (Box3D's allocator counts atomically); the same field gives the same bytes anywhere. `free_heightfield{ physics, built }` |
| `attach_heightfield{ &w, cx, cy, built, surfaces }` | a built field into a world, lent until `remove_heightfield` or `free_world` (the game's streamed cells: engine/slice/app/stream.ctx) |
| `add_static_box_in{ &w, group, pos, rot, half, surface }`, `remove_static_group{ &w, group } -> usize`, `count_static_group{ w, group }` | anonymous static boxes of a group (a streamed cell's), removed together |
| `add_static_box{ &w, pos, rot, half, surface }` | anonymous level geometry |
| `add_static_mesh{ &w, pos, vertices, indices, surface }` | triangle soup, static only |
| `add_body{ &w, def = BodyDef{ id, shape, kind, pos, rot, linear_velocity, angular_velocity, density, mass, friction, restitution, bullet } }` | `Shape`: `box{ half }`, `sphere{ radius }`, `capsule{ radius, half_height }` (along local Z), `hull{ points }`; `BodyKind`: `dynamic`, `kinematic`, `fixed`; `mass` > 0 overrides the density |
| `remove_body{ &w, id }`, `has_body{ w, id }` | |
| `add_sensor_box{ &w, id, pos, rot, half }` | a static trigger volume with an entity ID |
| `set_kinematic_target{ &w, id, pos, rot }` | where a kinematic body is at the end of the next step |
| `teleport_body`, `set_velocity`, `apply_impulse{ ..., at: ?Pos }`, `wake_body` | requests between steps |
| `step{ &w }` | one tick |
| `read_moved{ w } -> []Moved` | bodies the last step moved, ascending by ID, with their `BodyState` |
| `read_body{ &w, id } -> ?BodyState` | `pos`, `rot`, `linear_velocity`, `angular_velocity`, `awake` |
| `drain_events{ &w } -> []Event` | `sensor_enter`, `sensor_leave`, `contact_begin{ a, b, impulse }`, `contact_end`; sorted; valid until the next step |
| `shift_origin{ &w, cx, cy }` | between steps; whole-cell move of every body, deterministic |
| `cast_ray{ &w, from, dir, max } -> ?RayHit` | `id`, `pos`, `normal`, `distance`, `material`; sensors are not hit |
| `overlap_sphere{ &w, center, radius, into } -> usize` | entity IDs, ascending, unique; anonymous statics and sensors left out |
| `move_character{ &w, &c, wish_velocity, jump, dt }` | `Character{ radius, height, step_height, slope_limit, jump_speed, ..., pos, velocity, grounded, ground_normal, ground_id }`; walks, slides along walls, steps up to `step_height`, keeps to slopes under `slope_limit`, jumps, stands on edges, rides moving bodies, pushes dynamic bodies |
| `count_awake`, `read_step_ms`, `count_bytes` | Box3D's own measures |

## Limits and exclusions
- **Joints and vehicles are not in `phys`.** The slice (DESIGN.md) has no ragdolls and no vehicles; the trial drives `b3` directly for both, and BOX3D_TRIAL.md records how.
- **Events carry what the slice reacts to:** contact begin (with impulse) and end, sensor enter and leave. Not the contact point, not Box3D's hit events: the slice's logic needs "touched", not where.
- **No crouch:** the slice's controls have none (DESIGN.md).
- **Seamless fields assume flat ground past a border.** On curved ground a body rolling across a seam gets about twice the vertical jolt of an interior grid line (0.16 vs 0.09 m/s a tick); unpatched it is 0.32 (BOX3D_TRIAL.md).
- **`shift_origin` changes float rounding,** so a shifted run differs slightly from an unshifted one (resting bodies by < 1 mm). It is deterministic itself: replays shift at the same tick.
- **A resting body reads about −0.12 m/s vertical velocity** (Box3D's soft contacts): don't take a small negative `vz` to mean falling; use contacts or `Character.grounded`.
- **Determinism is checked within one machine,** on Windows and on Linux (Linux's hash is in BOX3D_TRIAL.md). Box3D claims it across platforms; checking needs the Windows hash compared against Linux's, and an Apple Silicon run.
