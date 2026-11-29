# engine/meshopt

meshoptimizer 0.24 (namespace `meshopt`) for the GPU-driven renderer ([../render_vk/PIPELINE.md](../render_vk/PIPELINE.md), Scene on the GPU): meshlets with culling bounds at `upload_mesh`, vertex order, dedupe, and simplification for LODs.
Self-contained: imports no other engine package. Trial: [../trials/meshlets](../trials/meshlets).

## Files
- `c.ctx`: the C API, one-to-one with `meshoptimizer.h` (C names: `meshopt::meshopt_buildMeshlets`). Every extern is `#pure`: the library has no global state, so any thread may call it.
- `meshlets.ctx`: the wrappers (below).
- `meshopt_test.ctx`: struct layouts against C, bad input, dedupe, vertex order.
- `build_meshopt.sh`: builds the static archive.

## Inputs
- Vertices: any type `V` whose first 12 bytes are its position as three `f32` (`render::Vertex`, `math::Vec3`, `[3]f32`). `@size_of(V)` must be 12..=256 and a multiple of 4. Nothing can check where the position is: a `V` that doesn't start with it gives wrong results, not an error.
- Indices: `[]u32`, a triangle list. Every wrapper checks length (multiple of 3) and range (each < vertex count): the library's asserts are compiled out.
- Allocations come from the caller's allocator (`realloc`, `heap`); free each result with its `free_*`. meshoptimizer's own scratch memory is malloc'd and freed inside each call.

## API
| Call | What |
|---|---|
| `build_meshlets(V, S){ realloc, &heap, vertices, indices, options = MeshletOptions{ .. } } -> !Meshlets` | `MeshletOptions{ max_vertices = 64, max_triangles = 124, cone_weight = 0.25 }`. `Meshlets{ meshlets: []Meshlet{ vertex_offset, triangle_offset, vertex_count, triangle_count }, vertices: []u32 (mesh vertex indices), triangles: []u8 (3 per triangle, meshlet-local), bounds: []Bounds }`. Each meshlet `optimizeMeshlet`'d; arrays trimmed; triangle offsets and `triangles.len` are multiples of 4 (read as u32 words) |
| `free_meshlets(S){ realloc, &heap, meshlets }` | |
| `Bounds{ center: [3]f32, radius, cone_axis: [3]f32, cone_cutoff, cone_apex: [3]f32 }` | back-facing from camera `c` when `dot(normalize(cone_apex - c), cone_axis) >= cone_cutoff`; `cone_cutoff` 1 = never cone-culled. Zero-area triangles are left out of sphere and cone (they draw nothing); a meshlet of only those has all-zero bounds |
| `compute_cluster_bounds(V){ vertices, indices } -> !Bounds` | the same for ≤ 512 triangles given as mesh indices |
| `optimize_vertex_cache{ indices, vertex_count } -> !` | in place; do it before `build_meshlets` |
| `optimize_vertex_fetch(V){ vertices, indices } -> !usize` | reorders vertices in place by first use, rewrites indices; returns the used count (the rest is unused) |
| `generate_vertex_remap(V, S){ realloc, &heap, vertices, indices } -> !Remap{ remap, unique }` | byte-equal vertices (padding included: zero it); unused vertices map to `UNUSED` |
| `remap_vertices(V){ vertices, remap } -> !`, `remap_indices{ indices, remap } -> !` | in place; then `vertices[..unique]` is the deduplicated mesh |
| `free_remap(S){ realloc, &heap, remap }` | |
| `simplify(V, S){ realloc, &heap, vertices, indices, options = SimplifyOptions{ target_index_count, target_error, lock_border = false, absolute_error = false } } -> !Simplified{ indices, error }` | indices into the same vertices; `error` relative to the mesh's extent unless `absolute_error` |
| `free_simplified(S){ realloc, &heap, simplified }`, `measure_scale(V){ vertices } -> !f32` | absolute error = relative × scale |
| errors | `bad_vertex`, `not_triangles`, `index_out_of_range`, `bad_limits`, `bad_cone_weight`, `too_many_triangles`, `bad_target`, `remap_mismatch`, `alloc::out_of_memory` |

## Linking
- Build the archive once (and after updating the sources): `bash engine/meshopt/build_meshopt.sh` → `engine/third_party/meshoptimizer-0.24/build/libmeshopt.a`. Idempotent; ~1 s from clean.
- A program that calls `meshopt` adds to its `build.ctx` (the path is relative to that `build.ctx`; this is the trial's, two levels under `engine/`):
  ```
  build::add_sources{ &b, exe, dir = "../../meshopt" }
  build::lib_path{ &b, exe, path = "../../third_party/meshoptimizer-0.24/build" }
  build::link{ &b, exe, lib = "meshopt" }
  ```
  From `engine/slice/build.ctx` it is `"../meshopt"` and `"../third_party/meshoptimizer-0.24/build"`.
- Why `build::link` and not `#c_link`: `#c_link` goes on a capability, and these externs are `#pure` (they take none), so every caller would need a capability passed from `main` for a pure computation.
- Static: the exe imports only KERNEL32, msvcrt and SHELL32 (checked with `objdump -p`). No libstdc++: the script renames the objects' `operator new`/`delete` to `malloc`/`free` and fails if any symbol beyond the C runtime is left.
- Without the archive the link fails with `cannot find -lmeshopt`. After rebuilding it, delete the program's exe under `ctxlang/build/run/<program>-*/`: ctxc doesn't relink for a changed archive alone.

## Measured (the trial on the dev machine, `-O2`, one thread)
```
box               12 triangles     1 meshlets  fill 9.7% triangles 37.5% vertices  0.02 ms  pass
sphere          4224 triangles    46 meshlets  fill 74.1% triangles 99.2% vertices  1.30 ms  pass
heightfield   131072 triangles  1364 meshlets  fill 77.5% triangles 100.0% vertices  40.77 ms  pass
capsule         1088 triangles    12 meshlets  fill 73.1% triangles 98.2% vertices  0.40 ms  pass
simplify        4224 -> 2112 triangles, error 0.0033, measured 0.0077 (target 0.01)  0.41 ms  pass
ALL PASS
```
- Meshlets fill on vertices (64), not triangles: ~96 of 124 triangles each on grid-like meshes.
- A 257² terrain cell takes ~40 ms: build its meshlets at load, off the frame.
- `simplify`'s reported error is a vertex-to-plane metric: the measured surface deviation of the halved sphere is 2.3× it (0.0077 vs 0.0033), still under the 0.01 asked. LOD selection that turns `error` into screen pixels should allow for that.
