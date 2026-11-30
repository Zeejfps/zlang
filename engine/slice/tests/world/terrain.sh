#!/usr/bin/env bash
# The world's terrain (WORLD_DESIGN.md, Tests; engine/trials/terrain_tool/README.md): builds or
# refreshes the derived world, then checks it. One `PASS name (numbers)` or `FAIL name (log)` per
# line; exits non-zero when a line failed. Each check also runs on a known-bad input, which must
# fail (PLAN.md, Testing).
#   bash engine/slice/tests/world/terrain.sh
# SLICE_LOGS: the tool's exe, the second run and the logs go to $SLICE_LOGS/terrain (default
# engine/slice/out/tests). SLICE_EXE isn't run: nothing here needs the game.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
logs="${SLICE_LOGS:-engine/slice/out/tests}/terrain"
mkdir -p "$logs"
derived=engine/slice/out/derived/terrain
roads=engine/slice/content/world/roads.rec
tool="$logs/terrain_tool.exe"
failed=0

ms_now() { date +%s%3N; }
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }

# The tool, built once to our own exe.
if ! kotor/tools/ctxc exe engine/trials/terrain_tool -o "$tool" > "$logs/build.log" 2>&1; then
    fail "world_terrain tool builds" "$logs/build.log"
    exit 1
fi

# Refresh (builds only if the stamp is stale), then a run that must find it up to date.
t0=$(ms_now)
"$tool" --world --out "$derived" --roads "$roads" > "$logs/refresh.log" 2>&1 || { fail "world_terrain refresh" "$logs/refresh.log"; exit 1; }
t1=$(ms_now)
"$tool" --world --out "$derived" --roads "$roads" > "$logs/again.log" 2>&1
t2=$(ms_now)
# A full build into a second directory (the determinism run), timed.
second="$logs/second"
mkdir -p "$second"
"$tool" --world --force --out "$second" --roads "$roads" > "$logs/second.log" 2>&1 || { fail "world_terrain second run" "$logs/second.log"; exit 1; }
t3=$(ms_now)
# The cache's control: the same stamp with the road records changed must rebuild.
changed="$logs/roads_changed.rec"
cp "$roads" "$changed"
echo "// a changed input" >> "$changed"
"$tool" --world --out "$second" --roads "$changed" > "$logs/changed.log" 2>&1
if grep -q "up to date" "$logs/again.log" && ! grep -q "up to date" "$logs/changed.log"; then
    pass "world_terrain cache" "refresh $((t1 - t0)) ms, up to date $((t2 - t1)) ms, full build $((t3 - t2)) ms; changed road records rebuild, as they must"
else
    fail "world_terrain cache" "$logs/again.log, $logs/changed.log: an unchanged input must be up to date, a changed one must rebuild"
fi
# The second directory is now built from the changed records: build it again from the real ones.
"$tool" --world --force --out "$second" --roads "$roads" > "$logs/second.log" 2>&1

# Two runs, byte for byte.
"$tool" --compare "$derived" "$second" > "$logs/compare.log" 2>&1
line=$(grep -E "^(PASS|FAIL) " "$logs/compare.log")
if [ -n "$line" ]; then echo "$line"; case "$line" in FAIL*) failed=1;; esac; else fail "world_terrain deterministic" "$logs/compare.log"; fi

# KTX-Software reads every kind of tile (the format is KTX2, nothing of our own).
bad=0
for f in node_0_0_0.heights node_0_0_0.materials node_0_0_0.blend node_0_0_0.far node_4_-8_-8.heights node_4_-8_-8.far; do
    ktx validate "$derived/$f.ktx2" >> "$logs/ktx_validate.log" 2>&1 || bad=$((bad + 1))
done
# Its control: a file cut short must not validate.
head -c 4000 "$derived/node_0_0_0.heights.ktx2" > "$logs/cut.ktx2"
if ktx validate "$logs/cut.ktx2" > /dev/null 2>&1; then control="PASSED: the check measures nothing"; bad=$((bad + 100)); else control="fails, as it must"; fi
if [ $bad = 0 ]; then pass "world_terrain ktx validate" "6 files of 4 kinds valid; control (a cut file) $control"; else fail "world_terrain ktx validate" "$logs/ktx_validate.log; control $control"; fi

# The world's checks (check.ctx), each with its control.
"$tool" --check --out "$derived" --roads "$roads" > "$logs/check.log" 2>&1
code=$?
grep -E "^(PASS|FAIL) " "$logs/check.log"
[ $code = 0 ] || failed=1
[ "$(grep -cE '^PASS ' "$logs/check.log")" -ge 9 ] || { fail "world_terrain checks ran" "$logs/check.log"; }

# The tool's tests, and the checks once more as a #test.
if kotor/tools/ctxc test engine/trials/terrain_tool -- "$derived" > "$logs/test.log" 2>&1; then
    pass "world_terrain tests" "$(tail -1 "$logs/test.log")"
else
    fail "world_terrain tests" "$logs/test.log"
fi
exit $failed
