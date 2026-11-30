#!/usr/bin/env bash
# Navigation (WORLD_DESIGN.md, Navigation; engine/nav/README.md): the navmesh tiles, the cell graph
# and the world graph in the derived cache, and their proofs. One `PASS name (numbers)` or
# `FAIL name (log)` per line; exits non-zero when a line failed. Every check runs its control (a
# known-bad input that must fail) each time (PLAN.md, Testing).
#   bash engine/slice/tests/world/nav.sh
# SLICE_LOGS: the tool's exe, the second build and the logs go to $SLICE_LOGS/nav (default
# engine/slice/out/tests). SLICE_EXE isn't run: nothing here needs the game. Pictures go to
# engine/slice/out/nav/.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
logs="${SLICE_LOGS:-engine/slice/out/tests}/nav"
mkdir -p "$logs"
derived=engine/slice/out/derived/nav
shots=engine/slice/out/nav
tool="$logs/nav_tool.exe"
failed=0

ms_now() { date +%s%3N; }
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }

# The tool, built once to our own exe; the derived terrain it reads (up to date in milliseconds).
if ! kotor/tools/ctxc exe engine/trials/nav_tool -o "$tool" > "$logs/build.log" 2>&1; then
    fail "nav tool builds" "$logs/build.log"
    exit 1
fi
if ! kotor/tools/ctxc run engine/trials/terrain_tool -- --world > "$logs/terrain.log" 2>&1; then
    fail "nav terrain" "$logs/terrain.log"
    exit 1
fi

# The package's tests on synthetic cells (flat ground, a pillar, a sealed room and a door, a
# plateau, two tiles, a file's round trip, the input's bytes).
if kotor/tools/ctxc test engine/trials/nav_tool nav_tests > "$logs/unit.log" 2>&1; then
    pass "nav unit" "$(tail -1 "$logs/unit.log")"
else
    fail "nav unit" "$logs/unit.log"
fi

# The cache: refresh (builds what is stale), then a run that must find everything up to date.
t0=$(ms_now)
"$tool" build > "$logs/refresh.log" 2>&1 || { fail "nav refresh" "$logs/refresh.log"; exit 1; }
t1=$(ms_now)
"$tool" build > "$logs/again.log" 2>&1
t2=$(ms_now)
# A full build into a second directory: the build's numbers, and the determinism run.
second="$logs/second"
mkdir -p "$second"
"$tool" build --force --out "$second" > "$logs/second.log" 2>&1 || { fail "nav full build" "$logs/second.log"; exit 1; }
t3=$(ms_now)
pass "nav build" "full world $((t3 - t2)) ms: $(head -1 "$logs/second.log" | sed 's/^nav: //'); $(tail -1 "$logs/second.log" | sed 's/^nav: //')"
"$tool" compare "$derived" "$second" > "$logs/compare.log" 2>&1
line=$(grep -E "^(PASS|FAIL) " "$logs/compare.log")
if [ -n "$line" ]; then echo "$line"; case "$line" in FAIL*) failed=1;; esac; else fail "nav deterministic" "$logs/compare.log"; fi

# The cache's control: one collision record changed (the campfire's box) rebuilds only the tiles
# it reaches (the outpost's cell), then the graphs; nothing changed rebuilds nothing.
changed="$logs/changed"
content="$logs/content_changed"
rm -rf "$changed" "$content"
mkdir -p "$changed" "$content"
cp -r "$derived/." "$changed/"
(cd engine/slice/content && find . -name '*.rec' -print0 | xargs -0 cp --parents -t "$root/$content")
sed -i 's/size = (1.3, 1.3, 0.6), at = (0.0, 0.0, 0.3)/size = (1.6, 1.6, 0.6), at = (0.0, 0.0, 0.3)/' "$content/defs/collision.rec"
"$tool" build --content "$content" --out "$changed" > "$logs/changed.log" 2>&1
if grep -q "up to date" "$logs/again.log" && grep -q "built 1 of 256 tiles" "$logs/changed.log" && grep -q "cell graph built" "$logs/changed.log"; then
    pass "nav cache" "refresh $((t1 - t0)) ms, up to date $((t2 - t1)) ms; the campfire's collision changed: $(head -1 "$logs/changed.log" | sed 's/^nav: //' | cut -d';' -f1-2)"
else
    fail "nav cache" "$logs/again.log, $logs/changed.log: unchanged inputs must be up to date, a changed collision record must rebuild its one tile"
fi

# The proofs.
"$tool" check > "$logs/check.log" 2>&1
code=$?
grep -E "^(PASS|FAIL) " "$logs/check.log"
if [ $code -ne 0 ] || grep -q "^FAIL " "$logs/check.log" || ! grep -q "^PASS nav numbers" "$logs/check.log"; then
    failed=1
    grep -qE "^(PASS|FAIL) " "$logs/check.log" || fail "nav check" "$logs/check.log"
fi

# The pictures (looked at by eye: the outpost and its cabin, the mine, a forest cell, the world).
mkdir -p "$shots"
if "$tool" picture --shots "$shots" > "$logs/picture.log" 2>&1 && [ -f "$shots/world.png" ] && [ -f "$shots/crop_outpost.png" ] && [ -f "$shots/crop_mine.png" ]; then
    pass "nav picture" "$shots: $(ls "$shots"/*.png | wc -l) pictures; $(tr '\n' ';' < "$logs/picture.log")"
else
    fail "nav picture" "$logs/picture.log"
fi

exit $failed
