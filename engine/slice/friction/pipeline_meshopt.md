# Friction: meshoptimizer binding (engine/meshopt, trials/meshlets)

## msys2's meshoptimizer is a DLL only
- **Area:** toolchain
- **What happened:** `mingw-w64-x86_64-meshoptimizer 0.24` holds `libmeshoptimizer.dll` and its import library, no static archive. Linking it would ship a DLL with the game.
- **Fix or workaround:** downloaded the 0.24 source tarball into `engine/third_party/meshoptimizer-0.24/` (src, LICENSE, README) and built a static archive with `engine/meshopt/build_meshopt.sh`.
- **Suggested real fix:** none needed; the script is ~1 s from clean.

## meshoptimizer's default allocator pulls in libstdc++
- **Area:** meshoptimizer
- **What happened:** `meshopt_Allocator`'s default is `operator new` / `operator delete` (in the header), so every object references `_Znwy` and `_ZdlPv`. ctxc links with gcc, not g++, so the exe would fail to link or need libstdc++.
- **Fix or workaround:** compiled with `-fno-exceptions -fno-rtti -fno-threadsafe-statics`, then `objcopy --redefine-sym _Znwy=malloc --redefine-sym _ZdlPv=free` on each object. The script lists the objects' undefined symbols and fails on anything beyond the C runtime. The exe imports only KERNEL32, msvcrt, SHELL32.
- **Suggested real fix:** upstream: a `MESHOPTIMIZER_ALLOC_MALLOC` define that makes the default `malloc`/`free`.

## A `#pure` extern can't name its library
- **Area:** ctxlang
- **What happened:** `#c_link` goes only on a capability, and an extern fn has a capability field or `#pure`, not both. meshoptimizer is pure computation, so its externs are `#pure`, and then no declaration can link the archive. A capability instead would make every caller (the renderer's `upload_mesh`) take a `meshopt::Meshopt` passed down from `main`, for a pure function.
- **Fix or workaround:** each program's build.ctx adds `build::lib_path` + `build::link{ lib = "meshopt" }` (README, Linking).
- **Suggested real fix:** allow `#c_link` on a namespace (or on a `#pure` extern fn), linked when a program calls any of its externs, as a capability's is.

## `build::lib_path`'s relative paths are undocumented
- **Area:** toolchain
- **What happened:** std/build.ctx says only "`-L path`". A path from the repository root (where ctxc runs) failed with `cannot find -lmeshopt`; one relative to the build.ctx's directory works.
- **Fix or workaround:** `path = "../../third_party/meshoptimizer-0.24/build"` in the trial.
- **Suggested real fix:** say in `lib_path`'s comment (and spec §19) that a relative path is from the build.ctx's directory, as `#c_link`'s `dirs` say theirs is from the declaring file.

## ctxc doesn't relink when a linked archive changes
- **Area:** toolchain
- **What happened:** after rebuilding `libmeshopt.a` the trial's cached exe (older than the archive) was run unchanged. Box3D's README notes the same.
- **Fix or workaround:** README says to delete the program's exe under `ctxlang/build/run/<program>-*/` after rebuilding the archive.
- **Suggested real fix:** hash the size and mtime of each `-l` library found on the link's paths into the exe's cache key.

## Context fields have no defaults
- **Area:** ctxlang
- **What happened:** the brief's "max_vertices (default 64), max_triangles (default 124)" can't be fn fields with defaults.
- **Fix or workaround:** `MeshletOptions{ max_vertices = 64, max_triangles = 124, cone_weight = 0.25 }` with struct defaults; callers pass `options = meshopt::MeshletOptions{ .. }`.
- **Suggested real fix:** none: an options struct reads fine. Noted because the brief assumed otherwise.

## No way to say "V starts with a Vec3"
- **Area:** ctxlang
- **What happened:** the wrappers take any vertex type `V` and hand meshoptimizer `@cast(*f32, vertices.ptr)` with stride `@size_of(V)`. A generic can't require that V's first field is three f32, so a wrong V reads garbage positions silently. The size limits (12..=256, multiple of 4) are checked at run time.
- **Fix or workaround:** documented in meshlets.ctx and the README.
- **Suggested real fix:** a strided view type in std (`slice::Strided(T)` built from a slice and a field, `slice::field(V, pos){ s }`), checked where it is made, that a C binding can turn into pointer + stride.

## `match` arms of `@fmt` calls: "branches have different types: ! and !"
- **Area:** ctxlang
- **What happened:** `_ = match f { a{ .. } => @fmt(&io, ...), b{ .. } => @fmt(&io, ...) }` fails with `branches have different types: ! and !`: each arm's inferred error set differs, but both print as `!`.
- **Fix or workaround:** each arm a block, `a{ .. } => { _ = @fmt(&io, ...) }`, and the match a statement.
- **Suggested real fix:** join the arms' error sets (as a fn's inferred set does), or at least name the sets in the message.

## `@fmt` doesn't print a plain union
- **Area:** ctxlang
- **What happened:** the checks return `?checks::Failure` (a tagged union of what went wrong). `@fmt(&io, "{}", found)` is an error ("no writer of checks::Failure"), though an error's payload of the same shape prints from its parts.
- **Fix or workaround:** a hand-written `print_failure` with one `@fmt` per variant (main.ctx).
- **Suggested real fix:** print structs and unions from their parts in `@fmt` holes, as error payloads already are.

## meshoptimizer's meshlet bounds leave out zero-area triangles; the shape generators make many
- **Area:** meshoptimizer, plan
- **What happened:** the check "every meshlet vertex lies inside its bounding sphere" failed on the sphere (a vertex at 0.51 from a center with radius 0.44). `meshopt_computeClusterBounds` skips triangles whose cross product is exactly 0 ("invisible anyway"), and `render::make_sphere` / `make_capsule` emit such triangles: at the poles (a row of coincident vertices) and, for the sphere, a doubled equator row (`length = 0`). The bounds are right for culling; the brief's check was too strict.
- **Fix or workaround:** the check covers the vertices of triangles with an area, with meshoptimizer's own test (checks.ctx, `is_zero_area`); `Bounds`' comment says so.
- **Suggested real fix:** `render`'s owners: `make_sphere` / `make_capsule` could skip zero-area triangles and the doubled equator when `length` is 0 (fewer triangles, no wasted meshlet slots).

## `simplify`'s error understates the surface deviation
- **Area:** meshoptimizer, plan
- **What happened:** halving a 4224-triangle sphere at target 0.01 reports error 0.0033, but the surface (triangle centroids' sag below the source) moved 0.0077 of the extent: the reported error is the kept vertices' distance to the source's planes, not the middle of the new, longer triangles.
- **Fix or workaround:** the trial checks the measured deviation against the target (passes) as well as the reported error; README records the 2.3× ratio.
- **Suggested real fix:** PLAN's LOD selection should project `error` × a margin (or measure deviation at build time) rather than take it as the true screen-space error.
