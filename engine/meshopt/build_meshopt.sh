#!/usr/bin/env bash
# Builds meshoptimizer 0.24's C++ sources into engine/third_party/meshoptimizer-0.24/build/libmeshopt.a
# with g++. No CMake: the source list is src/*.cpp, as meshoptimizer's CMakeLists.txt has it.
#
# Flags:
#   -std=c++11 -O2 -DNDEBUG   release; the library's asserts are off, the ctxlang wrappers check
#                             the limits the asserts guarded (max_vertices, max_triangles, counts)
#   -fno-exceptions -fno-rtti no C++ runtime features: the objects then need nothing of libstdc++
#   -fno-threadsafe-statics   but operator new and delete (no __cxa_guard_*)
# The library's default allocator is `operator new` / `operator delete` (meshoptimizer.h,
# meshopt_Allocator). objcopy renames those two references to `malloc` and `free` in every object
# (same C ABI: size_t -> void*, void* -> void; `new` is _Znwy where size_t is unsigned long long,
# Windows, and _Znwm where it is unsigned long, Linux and macOS), so a ctxc-built exe (linked by gcc, not g++) links
# the archive without libstdc++, statically, and no DLL ships with the game. Out of memory then
# crashes inside meshoptimizer instead of throwing: it never checked either way (-fno-exceptions).
# What remains undefined is the C runtime only: memcpy, memset, memmove, memcmp, sqrtf,
# ___chkstk_ms (libgcc). The script fails if anything else is left.
#
# Idempotent: does nothing if the archive is newer than every source and this script.
# Quiet unless a compile fails. Exits non-zero on failure.
set -euo pipefail

export PATH="/g/Dev/msys64/mingw64/bin:$PATH"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$here/../third_party/meshoptimizer-0.24"
out="$root/build"
obj="$out/obj"
lib="$out/libmeshopt.a"

if [ ! -f "$root/src/meshoptimizer.h" ]; then
    echo "build_meshopt: no meshoptimizer sources at $root" >&2
    exit 1
fi

if [ -f "$lib" ]; then
    newer="$(find "$root/src" "${BASH_SOURCE[0]}" -newer "$lib" -type f | head -1)"
    if [ -z "$newer" ]; then
        exit 0
    fi
fi

mkdir -p "$obj"
rm -f "$obj"/*.o "$lib"

cxxflags=(-std=c++11 -O2 -DNDEBUG -fno-exceptions -fno-rtti -fno-threadsafe-statics -Wall)

log="$out/build.log"
: > "$log"
status=0
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) new=_Znwy ;; *) new=_Znwm ;; esac
# One g++ and one objcopy per source, 8 at a time.
ls "$root/src"/*.cpp | xargs -P 8 -I{} sh -c '
    src="$1"; shift; obj="$1"; shift; log="$1"; shift; new="$1"; shift
    name="$(basename "$src" .cpp)"
    if ! g++ "$@" -c "$src" -o "$obj/$name.o" >>"$log.$name" 2>&1; then
        cat "$log.$name" >&2
        exit 1
    fi
    objcopy --redefine-sym "$new"=malloc --redefine-sym _ZdlPv=free "$obj/$name.o"
' _ {} "$obj" "$log" "$new" "${cxxflags[@]}" || status=1
cat "$log".* >> "$log" 2>/dev/null || true
rm -f "$log".*

if [ $status -ne 0 ]; then
    echo "build_meshopt: compile failed (see above)" >&2
    exit 1
fi

extra="$(nm -u "$obj"/*.o | awk 'NF == 2 { print $2 }' | sort -u \
    | grep -vx -e malloc -e free -e memcpy -e memset -e memmove -e memcmp -e sqrtf -e ___chkstk_ms || true)"
if [ -n "$extra" ]; then
    echo "build_meshopt: objects need symbols beyond the C runtime:" >&2
    echo "$extra" >&2
    rm -f "$obj"/*.o
    exit 1
fi

ar rcs "$lib" "$obj"/*.o
