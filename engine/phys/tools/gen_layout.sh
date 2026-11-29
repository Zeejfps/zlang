#!/usr/bin/env bash
# Regenerates engine/phys/b3_layout.ctx from Box3D's headers: compiles tools/layout.c with the same
# flags build_box3d.sh uses for the headers, runs it, and writes its output. Run it after changing a
# struct in b3.ctx or updating Box3D.
set -euo pipefail
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$here/../../third_party/box3d-042be58"
out="$root/build"
mkdir -p "$out"

gcc -std=gnu17 -O0 -DNDEBUG -I"$root/include" "$here/layout.c" -o "$out/layout.exe"
"$out/layout.exe" > "$here/../b3_layout.ctx"
