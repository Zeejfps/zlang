#!/bin/sh
# Writes testdata/*.ktx2 with Khronos' `ktx create` (msys2 mingw-w64-x86_64-ktx-software 4.4),
# for ktx2_test.ctx's files_from_ktx_create_parse. Each level's bytes are 0, 1, 2, ... 255, 0, ...
# Run from anywhere: sh engine/trials/gltf_demo/make_ktx_testdata.sh
set -e
export PATH=/g/Dev/msys64/mingw64/bin:$PATH
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
pattern() { i=0; while [ $i -lt 256 ]; do printf "\\$(printf %03o $i)"; i=$((i + 1)); done; }
pattern > "$tmp/p256"
cat "$tmp/p256" "$tmp/p256" "$tmp/p256" "$tmp/p256" > "$tmp/p1024"
raw() { head -c "$1" "$tmp/p1024" > "$tmp/$2"; }
raw 1024 rgba; raw 128 bc1; raw 256 bc256; raw 64 bc64; raw 16 bc16
ktx create --raw --format R8G8B8A8_SRGB --width 16 --height 16 "$tmp/rgba" "$here/testdata/rgba8_srgb.ktx2"
ktx create --raw --format BC1_RGBA_UNORM_BLOCK --width 16 --height 16 "$tmp/bc1" "$here/testdata/bc1_unorm.ktx2"
ktx create --raw --format BC7_SRGB_BLOCK --width 16 --height 16 --levels 5 "$tmp/bc256" "$tmp/bc64" "$tmp/bc16" "$tmp/bc16" "$tmp/bc16" "$here/testdata/bc7_srgb_mips.ktx2"
ktx create --raw --format BC5_UNORM_BLOCK --width 16 --height 16 --zstd 5 "$tmp/bc256" "$here/testdata/bc5_zstd.ktx2"
ktx create --raw --format R8_UNORM --width 16 --height 16 "$tmp/bc256" "$here/testdata/r8_unorm.ktx2"
rm -r "$tmp"
for f in "$here"/testdata/*.ktx2; do ktx validate "$f" > /dev/null && echo "valid: $(basename "$f")"; done
