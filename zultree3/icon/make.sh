#!/usr/bin/env bash
# Makes the app's icon files again after a change to its drawings, zultree.svg and zultree-small.svg (the
# same with a larger tree, for 32 pixels and less), in Git Bash on Windows:
#
#   VECTORCRAFT=PATH/TO/vectorcraft-cli zultree3/icon/make.sh
#
# It needs VectorCraft, Python with Pillow, and MSYS2's windres. What it makes is committed, so a build
# needs none of them:
#
#   zultree.png             the window's icon where the executable has none in it (Linux, macOS)
#   mark.png                the one in the app's own title bar
#   windows/zultree.ico     every size Windows shows
#   windows/zultree.res.o   the same as a resource, linked into the executable (../app/build.ctx)
#
# The .vectorcraft files are the drawings with all VectorCraft knows of them; save the SVG from there.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
PYTHON="$(command -v python)"
CLI="${VECTORCRAFT:?the path of vectorcraft-cli}"
# MSYS2's own tools first: Git Bash's DLLs of the same names stop its gcc, which windres runs.
export PATH="${MSYS2:-/g/Dev/msys64}/mingw64/bin:$PATH"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
draw() { "$CLI" convert "$1" "$(cygpath -m "$3")" --width "$2" --background transparent > /dev/null; }
files=()
for n in 16 20 24 28 32 40 48 64 96 256; do
    from=zultree.svg
    if [ "$n" -le 32 ]; then from=zultree-small.svg; fi
    draw "$from" "$n" "$TEMP_DIR/$n.png"
    files+=("$(cygpath -m "$TEMP_DIR/$n.png")")
done
"$PYTHON" make_ico.py windows/zultree.ico "${files[@]}"
draw zultree.svg 256 zultree.png
draw zultree-small.svg 128 mark.png
cd windows
windres -i zultree.rc -O coff -o zultree.res.o
