#!/usr/bin/env bash
# The UI's distance-field cache (engine/slice/ui/fields.ctx; ui/README.md, Fonts and effects):
# short headless runs at 1920x1080 of tests/ui/cache.script (the start, one settled shot), validated,
# no walks. Each run's `slice: UI glyphs warmed` line says how many fields came from the cache and
# how many were rasterised.
#   - cold: the cache deleted: every field rasterised and the file written;
#   - cached: the next run: every field from the cache, none rasterised, warming under 60 ms, the
#     shot byte-identical to the cold run's (a cached field is the same bytes);
#   - known-bad caches, each rebuilt (fields rasterised), its shot still identical: the file cut
#     to half; a byte of its version flipped; a byte of an entry's key flipped; every entry keyed
#     to another field size with the checksum made right (tests/ui/recache): none of it used.
# One `PASS name (numbers)` or `FAIL name (log)` per line.
#   SLICE_EXE=engine/slice/out/NAME/slice.exe SLICE_LOGS=engine/slice/out/NAME/tests bash engine/slice/tests/ui/cache.sh
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
exe="${SLICE_EXE:-engine/slice/out/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/tests}/ui_cache"
src=engine/slice/tests/ui
cache=engine/slice/out/derived/ui/fields.bin
mkdir -p "$logs"
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }

if ! SLICE_EXE="$exe" SLICE_LOGS="${SLICE_LOGS:-engine/slice/out/tests}" bash engine/slice/run.sh --headless --frames 1 > "$logs/build_run.log" 2> "$logs/build.log"; then
    if [ -f "$exe" ]; then echo "cache: the build failed ($logs/build.log): using the existing $exe"
    else fail "ui cache builds" "$logs/build.log"; exit 1; fi
fi
recache="$logs/ui_recache.exe"
if ! kotor/tools/ctxc exe "$src/recache" -o "$recache" > "$logs/recache_build.log" 2>&1; then
    fail "ui cache recache builds" "$logs/recache_build.log"; exit 1
fi

# run NAME: the script with its shot at $logs/NAME.png, validated; the log $logs/NAME.log.
run() {
    sed "s|OUT|$logs/$1.png|" "$src/cache.script" > "$logs/$1.script"
    rm -f "$logs/$1.png"
    ENGINE_VALIDATE=1 "$exe" --headless --size 1920x1080 --script "$logs/$1.script" > "$logs/$1.log" 2>&1
}
warm_line() { grep -m1 "^slice: UI glyphs warmed" "$logs/$1.log"; }
cached() { warm_line "$1" | sed -n 's/.*distance fields: \([0-9]*\) from the cache.*/\1/p'; }
made() { warm_line "$1" | sed -n 's/.*from the cache, \([0-9]*\) rasterised.*/\1/p'; }
warm_ms() { warm_line "$1" | sed -n 's/.* in \([0-9.]*\) ms: .*/\1/p'; }
valid() { validated "$logs/$1.log" | grep -q "^validation: 0 errors, 0 warnings"; }
same() { cmp -s "$logs/cold.png" "$logs/$1.png"; }
lt() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 < b + 0) }'; }

# ---- cold, then cached
rm -f "$cache"
run cold
run cached
if valid cold && valid cached && [ -f "$cache" ] && [ "$(made cold)" -gt 0 ] 2>/dev/null && [ "$(cached cold)" = 0 ] \
    && [ "$(made cached)" = 0 ] && [ "$(cached cached)" = "$(made cold)" ] && lt "$(warm_ms cached)" 60 && same cached; then
    pass "ui cache cold and cached" "cold: $(made cold) fields rasterised, warmed in $(warm_ms cold) ms; cached: $(cached cached) from the cache, 0 rasterised, warmed in $(warm_ms cached) ms; shots byte-identical; $(validated "$logs/cached.log")"
else
    fail "ui cache cold and cached" "cold: $(warm_line cold); cached: $(warm_line cached); shots same: $(same cached && echo yes || echo no)"
fi
whole=$(made cold)

# ---- known-bad caches: each rebuilt, its shot the cold one. A control that is not rebuilt fails.
# bad NAME: run NAME on the cache as the caller left it; PASS when every field was rasterised again.
bad() {
    run "$1"
    if valid "$1" && [ "$(made "$1")" = "$whole" ] && [ "$(cached "$1")" = 0 ] && same "$1"; then
        pass "ui cache $2" "$(warm_line "$1" | sed 's/^slice: UI glyphs warmed at [0-9x]* //'); shot byte-identical"
    else
        fail "ui cache $2" "$(warm_line "$1"); shot same: $(same "$1" && echo yes || echo no)"
    fi
}
size=$(stat -c %s "$cache")
head -c $((size / 2)) "$cache" > "$logs/half.bin" && cp "$logs/half.bin" "$cache"
bad half "cut to half is rebuilt"
printf '\x02' | dd of="$cache" bs=1 seek=4 count=1 conv=notrunc 2>/dev/null
bad version "a flipped version byte is rebuilt"
printf '\x5a' | dd of="$cache" bs=1 seek=17 count=1 conv=notrunc 2>/dev/null
bad key "a flipped key byte is rebuilt"
"$recache" "$cache" "$logs/other.bin" > "$logs/recache.log" 2>&1 && cp "$logs/other.bin" "$cache"
bad other "another field size's cache is not used"

# ---- the cache the controls left is whole again: the next run takes every field from it.
run after
if [ "$(made after)" = 0 ] && [ "$(cached after)" = "$whole" ] && same after; then
    pass "ui cache rebuilt whole" "after the controls: $(cached after) from the cache, 0 rasterised, $(stat -c %s "$cache") bytes"
else
    fail "ui cache rebuilt whole" "$(warm_line after)"
fi
exit $failed
