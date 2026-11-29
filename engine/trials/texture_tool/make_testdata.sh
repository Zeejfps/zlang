#!/bin/sh
# Writes testdata/ for cross_test.ctx: the tool's 64 x 64 test pattern, encoded by Khronos'
# encoder (msys2 mingw-w64-x86_64-ktx-software: `ktx create --encode uastc`) and transcoded by
# Basis Universal's transcoder (`ktx extract --transcode`) to BC7 and BC4 blocks, with the
# transcoder's own decode of the same texture as the reference (rgba8, r8). Raw bytes, no
# headers: blocks row by row, pixels row by row.
# Run from the repository root: sh engine/trials/texture_tool/make_testdata.sh
set -e
export PATH=/g/Dev/msys64/mingw64/bin:$PATH
here=engine/trials/texture_tool/testdata
mkdir -p "$here"
tmp=$(mktemp -d)
kotor/tools/ctxc run engine/trials/texture_tool -- pattern "$here/pattern.png"
ktx create --format R8G8B8A8_UNORM --assign-tf linear --encode uastc "$here/pattern.png" "$tmp/rgba.ktx2"
ktx create --format R8_UNORM --assign-tf linear --encode uastc "$here/pattern.png" "$tmp/r.ktx2"
ktx extract --transcode bc7 --raw "$tmp/rgba.ktx2" "$here/pattern_bc7.raw"
ktx extract --transcode rgba8 --raw "$tmp/rgba.ktx2" "$here/pattern_rgba8.raw"
ktx extract --transcode bc4 --raw "$tmp/r.ktx2" "$here/pattern_bc4.raw"
ktx extract --transcode r8 --raw "$tmp/r.ktx2" "$here/pattern_r8.raw"
rm -r "$tmp"
ls -l "$here"
