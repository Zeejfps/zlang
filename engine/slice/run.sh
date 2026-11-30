#!/usr/bin/env bash
# Builds The Lost Lantern and runs it from the repository's root with the given arguments:
#   bash engine/slice/run.sh                                   play (a window)
#   bash engine/slice/run.sh --headless --script FILE          a scripted run, no window
#   ENGINE_VALIDATE=1 bash engine/slice/run.sh ...             with the Vulkan validation layer
#   SLICE_EXE=engine/slice/out/NAME/slice.exe bash engine/slice/run.sh ...   builds and runs that exe
# Builds Box3D if needed, compiles the shaders, builds the derived textures (texture_tool's cache),
# the derived world and its manifests (terrain_tool, manifest_tool), the navigation cache (nav_tool),
# builds the game to $SLICE_EXE (default engine/slice/out/slice.exe: one per person or agent, so
# nobody replaces an exe another is running: FRICTION.md 272) and puts the MSYS2 DLLs it loads
# (SDL2, FreeType, HarfBuzz and theirs) beside it. Build
# output goes to stderr; the game's own output to stdout.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"

lib=engine/third_party/box3d-042be58/build/libbox3d.a
exe="${SLICE_EXE:-engine/slice/out/slice.exe}"
out="$(dirname "$exe")"
mkdir -p "$out" engine/slice/saves

bash engine/phys/build_box3d.sh >&2
# ctxc doesn't relink for a changed archive alone: drop its cached exe when the archive is newer.
if [ -f "$exe" ] && [ "$lib" -nt "$exe" ]; then
    rm -f "$exe" ctxlang/build/run/slice-*/slice.exe
fi
# Validation mode (engine/render/README.md, Validation): the renderer enables
# VK_LAYER_KHRONOS_validation by name; the loader finds msys2's through VK_ADD_LAYER_PATH.
if [ "${ENGINE_VALIDATE:-0}" != 0 ]; then
    export VK_ADD_LAYER_PATH="${VK_ADD_LAYER_PATH:-$(cygpath -w /g/Dev/msys64/mingw64/bin)}"
fi
bash engine/shaders/build.sh >&2
# The derived textures the models' materials use (engine/trials/texture_tool): its cache rebuilds
# only what changed (about 0.3 s when everything is up to date).
kotor/tools/ctxc run engine/trials/texture_tool -- build >&2
# The derived world (engine/trials/terrain_tool --world: node tiles, the index, scatter rules; up
# to date in about 40 ms) and its cell manifests (engine/trials/manifest_tool: about 1 s when up
# to date, most of it hashing the models): the game streams from both.
kotor/tools/ctxc run engine/trials/terrain_tool -- --world >&2
kotor/tools/ctxc run engine/trials/lod_tool >&2
kotor/tools/ctxc run engine/trials/manifest_tool >&2
# The navigation cache (engine/trials/nav_tool: navmesh tiles, the cell graph, the world graph;
# about 1 s when up to date, a tile rebuilt where collision changed): the game streams its tiles.
kotor/tools/ctxc run engine/trials/nav_tool -- build >&2
kotor/tools/ctxc exe engine/slice -o "$exe" >&2
# The DLLs the exe loads from MSYS2 (SDL2, FreeType and HarfBuzz for the UI, and theirs: zlib,
# libpng, brotli, bzip2, graphite2, glib, ...), beside it, so it starts from a plain shell.
mingw="/g/Dev/msys64/mingw64/bin"
for dll in $(ldd "$exe" | awk '$3 ~ /^\/g\/Dev\/msys64\/mingw64\/bin\// { print $1 }'); do
    [ "$out/$dll" -nt "$mingw/$dll" ] || cp "$mingw/$dll" "$out/"
done
exec "$exe" "$@"
