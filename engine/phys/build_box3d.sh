#!/usr/bin/env bash
# Builds Box3D's C sources into engine/third_party/box3d-042be58/build/libbox3d.a with gcc.
# No CMake: this script is the source list and flags of Box3D's src/CMakeLists.txt.
#
# Flags, as Box3D's CMake sets them for a gcc release build:
#   -std=gnu17           C17 with extensions (anonymous unions, _Static_assert)
#   -O2 -DNDEBUG         release
#   -DB3_ENABLE_ASSERT   asserts stay on in release (CMake's RelWithDebInfo does the same): a wrong
#                        binding (a def not from b3Default*Def, a bad id) stops with a message.
#   -ffp-contract=off    no FMA contraction: Box3D's cross-platform determinism needs it
#   -fvisibility=hidden  internal functions hidden (static archive: changes nothing on Windows)
# SIMD: SSE2 is the x86-64 baseline. wide8.c compiles its AVX2 path under `#pragma GCC target`,
# and simd.c picks 4- or 8-wide at run time (cpuid), so no -mavx2 is needed.
# Threads: Box3D has its own scheduler (Win32 threads in timer.c); b3WorldDef.workerCount picks
# the count at run time, so nothing here.
#
# Idempotent: does nothing if the archive is newer than every source and this script.
# Quiet unless a compile fails. Exits non-zero on failure.
set -euo pipefail

export PATH="/g/Dev/msys64/mingw64/bin:$PATH"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$here/../third_party/box3d-042be58"
out="$root/build"
obj="$out/obj"
lib="$out/libbox3d.a"

if [ ! -d "$root/src" ]; then
    echo "build_box3d: no Box3D sources at $root" >&2
    exit 1
fi

if [ -f "$lib" ]; then
    newer="$(find "$root/src" "$root/include" "${BASH_SOURCE[0]}" -newer "$lib" -type f | head -1)"
    if [ -z "$newer" ]; then
        exit 0
    fi
fi

mkdir -p "$obj"
rm -f "$obj"/*.o "$lib"

cflags=(-std=gnu17 -O2 -DNDEBUG -DB3_ENABLE_ASSERT -ffp-contract=off -fvisibility=hidden
        -Wall -Wno-unused-value -I"$root/include" -I"$root/src")

log="$out/build.log"
: > "$log"
status=0
# One gcc per source, 8 at a time.
ls "$root/src"/*.c | xargs -P 8 -I{} sh -c '
    src="$1"; shift; obj="$1"; shift; log="$1"; shift
    name="$(basename "$src" .c)"
    if ! gcc "$@" -c "$src" -o "$obj/$name.o" >>"$log.$name" 2>&1; then
        cat "$log.$name" >&2
        exit 1
    fi
' _ {} "$obj" "$log" "${cflags[@]}" || status=1
cat "$log".* >> "$log" 2>/dev/null || true
rm -f "$log".*

if [ $status -ne 0 ]; then
    echo "build_box3d: compile failed (see above)" >&2
    exit 1
fi

ar rcs "$lib" "$obj"/*.o
