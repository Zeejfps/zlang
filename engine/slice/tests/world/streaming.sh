#!/usr/bin/env bash
# The game on the streamed 16 x 16-cell world, simulation side (engine/slice/terrain/README.md,
# Streaming; WORLD_DESIGN.md, Streaming). One `PASS name (numbers)` or `FAIL name (log)` per line;
# exits non-zero when a line failed. Every check also runs on a known-bad input that must fail
# (PLAN.md, Testing).
#   bash engine/slice/tests/world/streaming.sh
# SLICE_EXE: the game (default engine/slice/out/streaming/slice.exe, built by run.sh with the
# derived world and its manifests); SLICE_LOGS: logs, traces and dumps go to $SLICE_LOGS/streaming
# (default engine/slice/out/streaming/tests). Headless: no GPU.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
exe="${SLICE_EXE:-engine/slice/out/streaming/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/streaming/tests}/streaming"
mkdir -p "$logs" engine/slice/out/streaming
tests=engine/slice/tests/world
walk=$tests/streaming_walk.script
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }

# The game, the derived world and its manifests (run.sh builds all three; --frames 0 runs nothing).
if ! SLICE_EXE="$exe" bash engine/slice/run.sh --headless --frames 0 > "$logs/build.log" 2>&1; then
    fail "streaming build" "$logs/build.log"
    exit 1
fi
startup=$(grep -o "start-up .*" "$logs/build.log" | head -1)

# ---- manifests: up to date, every asset there, every placed model in its cell's manifest.
# Controls: a manifest naming a missing tile, and one without a placement's model, each a content
# error naming the record; the game refuses a manifest whose simulation tile is missing.
mtool="$logs/manifest_tool.exe"
mf=engine/slice/out/derived/manifests/manifests.rec
kotor/tools/ctxc exe engine/trials/manifest_tool -o "$mtool" > "$logs/manifest_build.log" 2>&1
"$mtool" > "$logs/manifest.log" 2>&1
"$mtool" --check "$mf" > "$logs/manifest_check.log" 2>&1
check_ok=$?
sed '0,/node_0_3_2.heights.ktx2/s//node_0_3_2.heights.MISSING.ktx2/' "$mf" > "$logs/bad_missing.rec"
"$mtool" --check "$logs/bad_missing.rec" > "$logs/manifest_bad_missing.log" 2>&1
missing_rc=$?
# Cell (0, 0)'s crate model (mesh_crate #1101) taken out of its manifest.
awk 'BEGIN{c=0} /cell_manifest_/{c=0} /cell_manifest_0_0 /{c=1} c==1 && /kind = "model".*id = #1101,/ {next} {print}' "$mf" > "$logs/bad_model.rec"
"$mtool" --check "$logs/bad_model.rec" > "$logs/manifest_bad_model.log" 2>&1
model_rc=$?
"$exe" --headless --frames 0 --manifests "$logs/bad_missing.rec" > "$logs/game_bad_manifest.log" 2>&1
game_rc=$?
named_missing=$(grep -c "content error: cell_manifest #[0-9a-f]* cell_manifest_3_2 .*MISSING.* is missing" "$logs/manifest_bad_missing.log")
named_model=$(grep -c "content error: placement #.*its model mesh_crate isn't in cell (0, 0)'s manifest" "$logs/manifest_bad_model.log")
if [ $check_ok = 0 ] && [ $missing_rc != 0 ] && [ $model_rc != 0 ] && [ $game_rc != 0 ] && [ "$named_missing" -ge 1 ] && [ "$named_model" -ge 1 ] \
    && grep -q "bad_manifest" "$logs/game_bad_manifest.log"; then
    pass "streaming manifests" "$(grep -o "[0-9]* cells, [0-9]* assets, [0-9]* placed models; 0 content errors" "$logs/manifest_check.log"); controls: a missing tile named by its cell_manifest record, $named_model placements whose model left its cell's manifest named, the game refuses the bad manifest ($(grep -o "bad_manifest{[^}]*}" "$logs/game_bad_manifest.log" | head -1 | cut -c1-80))"
else
    fail "streaming manifests" "$logs/manifest_check.log, manifest_bad_*.log, game_bad_manifest.log: check $check_ok, controls $missing_rc $model_rc $game_rc, named $named_missing $named_model"
fi

# ---- the walk: the outpost through the pass to Redbrook (walk, run), 30 m/s down the quarry road,
# the four corners by teleport, 30 m/s back through the pass, the quest finished. The script checks
# each segment's stream waits and longest tick, the ground's collision every tick, the budget and
# the leak bound; here the numbers.
"$exe" --headless --script "$walk" --stream-trace "$logs/walk.trace" --dump "$logs/walk.dump" > "$logs/walk.log" 2>&1
walk_rc=$?
seg() {   # seg NAME: the `stream since mark` line after the segment named NAME
    awk -v n="log segment $1" 'index($0, n) {f=1} f && /stream since mark/ {print; exit}' "$logs/walk.log"
}
num() { echo "$1" | grep -o "$2 [0-9.]*" | head -1 | awk '{print $NF}'; }
w_seg=$(seg walk); r_seg=$(seg run); f_seg=$(seg fast); c_seg=$(seg corners); b_seg=$(seg fast_back)
if [ $walk_rc = 0 ] && grep -q "quest #1501 lost_lantern stage 20 -> 30" "$logs/walk.log"; then
    pass "streaming walk" "$(grep -c "origin (" "$logs/walk.log") ring moves over $(tail -1 "$logs/walk.trace" | awk '{print $2}') ticks; Redbrook reached; the quest completed after; 0 ticks without collision under the player"
else
    fail "streaming walk" "$logs/walk.log: $(grep -m1 "^script \|error" "$logs/walk.log")"
fi

# ---- memory under budget, as a curve (the trace's total each tick), and the heap's live bytes.
# Control: a budget below the held ring (8 MiB: 25 cells' tiles and the coarse levels are 7.7 MB,
# Box3D's ring 3.6 MB more) reports over-budget ticks and fails `expect under_budget`.
budget=$(awk 'NR==1 {for (i=1;i<NF;i++) if ($i=="budget") print $(i+1)}' "$logs/walk.trace")
peak=$(awk '{for (i=1;i<NF;i++) if ($i=="total" && $(i+1)+0 > m) m = $(i+1)+0} END {print m}' "$logs/walk.trace")
over=$(awk '{t=0;b=0; for (i=1;i<NF;i++) {if ($i=="total") t=$(i+1)+0; if ($i=="budget") b=$(i+1)+0} if (t > b) n++} END {print n+0}' "$logs/walk.trace")
heap_start=$(grep -m1 "memory: heap" "$logs/walk.log" | grep -o "heap [0-9]*" | head -1 | awk '{print $2}')
heap_end=$(grep "memory: heap" "$logs/walk.log" | tail -1 | grep -o "heap [0-9]*" | head -1 | awk '{print $2}')
heap_peak=$(grep "memory: heap" "$logs/walk.log" | tail -1 | grep -o "peak [0-9]*" | awk '{print $2}')
growth=$(grep "heap .* -> .* bytes (" "$logs/walk.log" | tail -1 | sed 's/^tick [0-9]*: //')
# (The walk without its stream-waits checks: a budget that small also leaves no room to prefetch.)
sed '/^expect stream_waits/d' "$walk" > "$logs/walk_nowaitcheck.script"
"$exe" --headless --script "$logs/walk_nowaitcheck.script" --stream-budget-mb 8 --stream-trace "$logs/walk_8mb.trace" > "$logs/walk_8mb.log" 2>&1
small_rc=$?
small_over=$(awk '{t=0;b=0; for (i=1;i<NF;i++) {if ($i=="total") t=$(i+1)+0; if ($i=="budget") b=$(i+1)+0} if (t > b) n++} END {print n+0}' "$logs/walk_8mb.trace")
if [ $walk_rc = 0 ] && [ "$over" = 0 ] && [ -n "$peak" ] && [ "$peak" -le "$budget" ] && [ $small_rc != 0 ] && [ "$small_over" -gt 0 ] \
    && grep -q "expect failed: under_budget" "$logs/walk_8mb.log"; then
    pass "streaming memory" "peak $peak of $budget bytes over $(wc -l < "$logs/walk.trace") ticks, 0 over; heap live $heap_start at start, peak $heap_peak, $heap_end at the end; less the stream's caches at Mara after a load: $growth; control: an 8 MiB budget is over on $small_over ticks and fails"
else
    fail "streaming memory" "$logs/walk.trace: peak $peak budget $budget over $over; control rc $small_rc over $small_over ($logs/walk_8mb.log)"
fi

# ---- tick time while crossing cells (each segment's longest tick, less what it blocked on work
# already in flight: headless ticks outrun the I/O and builder threads), and stream waits (a tile
# or a cell nobody asked for before the tick needed it). Limit 8 ms of work in a tick. Control:
# --no-prefetch makes waits appear: the walk fails at `expect stream_waits 0`, and the walk
# without its waits checks finishes with the same dump as with prefetch (the wait path works).
longest() { awk -v a="$1" -v b="$2" '$2+0 > a+0 && $2+0 <= b+0 {for (i=1;i<NF;i++) if ($i=="ms" && $(i+1)+0 > m) m = $(i+1)+0} END {printf "%.2f", m}' "$logs/walk.trace"; }
mark_tick() { grep "log segment $1\$" "$logs/walk.log" | head -1 | sed 's/^tick \([0-9]*\):.*/\1/'; }
t_walk=$(mark_tick walk); t_run=$(mark_tick run); t_fast=$(mark_tick fast); t_corners=$(mark_tick corners); t_back=$(mark_tick fast_back)
"$exe" --headless --script "$walk" --no-prefetch > "$logs/walk_noprefetch.log" 2>&1
np_rc=$?
"$exe" --headless --script "$logs/walk_nowaitcheck.script" --no-prefetch --dump "$logs/walk_noprefetch.dump" > "$logs/walk_noprefetch2.log" 2>&1
np2_rc=$?
np_waits=$(grep -c "stream wait:" "$logs/walk_noprefetch2.log")
if [ $walk_rc = 0 ] && [ $np_rc != 0 ] && grep -q "expect failed: stream_waits" "$logs/walk_noprefetch.log" && [ $np2_rc = 0 ] \
    && cmp -s "$logs/walk.dump" "$logs/walk_noprefetch.dump"; then
    pass "streaming tick spikes" "work in a tick at most: walk $(num "$w_seg" "a tick") ms, run $(num "$r_seg" "a tick") ms, 30 m/s $(num "$f_seg" "a tick") ms and $(num "$b_seg" "a tick") ms back (limit 8); whole ticks with their blocking at most $(longest "$t_walk" "$t_run") / $(longest "$t_run" "$t_fast") / $(longest "$t_fast" "$t_corners") ms; stream waits $(echo "$w_seg" | grep -o "[0-9]* stream waits" | awk '{print $1}') / $(echo "$r_seg" | grep -o "[0-9]* stream waits" | awk '{print $1}') / $(echo "$f_seg" | grep -o "[0-9]* stream waits" | awk '{print $1}'), corners by teleport $(echo "$c_seg" | grep -o "[0-9]* stream waits" | awk '{print $1}'); catch-ups $(echo "$w_seg" | grep -o "[0-9]* catch-ups" | awk '{print $1}') / $(echo "$r_seg" | grep -o "[0-9]* catch-ups" | awk '{print $1}') / $(echo "$f_seg" | grep -o "[0-9]* catch-ups" | awk '{print $1}'); control: --no-prefetch waits $np_waits times and fails the check, its dump equal"
else
    fail "streaming tick spikes" "$logs/walk.log, walk_noprefetch*.log: rc $walk_rc $np_rc $np2_rc"
fi

# ---- determinism under streaming: the walk twice, and with sync, async and three scrambled
# reads: byte-identical dumps and the same ring moves at the same ticks. Control: --stream-nowait
# (ticks go on without a cell that isn't ready) under scrambled, slow reads gives another dump or
# falls through the ground, and the test sees it.
det_ok=1
"$exe" --headless --script "$walk" --dump "$logs/walk_2.dump" > "$logs/walk_2.log" 2>&1 || det_ok=0
cmp -s "$logs/walk.dump" "$logs/walk_2.dump" || det_ok=0
grep "origin (.*) -> " "$logs/walk.log" > "$logs/ring_async.txt"
for io in sync scramble:11 scramble:22 scramble:33; do
    n=$(echo "$io" | tr ':' '_')
    "$exe" --headless --script "$walk" --stream-io "$io" --stream-delay 40 --dump "$logs/walk_$n.dump" > "$logs/walk_$n.log" 2>&1 || { det_ok=0; echo "    $io failed"; }
    cmp -s "$logs/walk.dump" "$logs/walk_$n.dump" || { det_ok=0; echo "    $io: another dump"; }
    grep "origin (.*) -> " "$logs/walk_$n.log" | cmp -s - "$logs/ring_async.txt" || { det_ok=0; echo "    $io: other ring moves"; }
done
"$exe" --headless --script "$logs/walk_nowaitcheck.script" --stream-nowait --stream-io scramble:5 --stream-delay 400 --dump "$logs/walk_nowait.dump" > "$logs/walk_nowait.log" 2>&1
nw_rc=$?
nw_seen=0
if [ $nw_rc != 0 ] || ! cmp -s "$logs/walk.dump" "$logs/walk_nowait.dump"; then nw_seen=1; fi
if [ $det_ok = 1 ] && [ $nw_seen = 1 ]; then
    pass "streaming determinism" "$(wc -l < "$logs/walk.dump") dump lines identical over 2 async runs, sync and 3 scrambled seeds; $(wc -l < "$logs/ring_async.txt") ring moves at the same ticks; control: --stream-nowait $( [ $nw_rc != 0 ] && echo "failed ($(grep -m1 "^script \|error" "$logs/walk_nowait.log" | cut -c1-90))" || echo "gave another dump"), $(grep -c "no collision under the player" "$logs/walk_nowait.log") ticks without ground collision"
else
    fail "streaming determinism" "$logs/walk_*.log: identical $det_ok, control seen $nw_seen"
fi

# ---- scatter order: the region around cell (3, 2) streamed in from the west and from the east:
# each of its 3 x 3 cells' scatter and statics identical. Control: the slice's loader before
# streaming (spacing kept across cells, in the order they were prepared) differs between the two.
"$exe" --headless --script "$tests/streaming_order_west.script" > "$logs/order_west.log" 2>&1; ow=$?
"$exe" --headless --script "$tests/streaming_order_east.script" > "$logs/order_east.log" 2>&1; oe=$?
grep "stream cell ([0-9-]*, [0-9-]*): " "$logs/order_west.log" | sed 's/^tick [0-9]*: //' > "$logs/order_west.txt"
grep "stream cell ([0-9-]*, [0-9-]*): " "$logs/order_east.log" | sed 's/^tick [0-9]*: //' > "$logs/order_east.txt"
grep "chained" "$logs/order_west.log" | sed 's/^tick [0-9]*: //; s/after [0-9]* cells: //' > "$logs/chained_west.txt"
grep "chained" "$logs/order_east.log" | sed 's/^tick [0-9]*: //; s/after [0-9]* cells: //' > "$logs/chained_east.txt"
cells=$(wc -l < "$logs/order_west.txt")
inst=$(grep -o "[0-9]* placements" "$logs/order_west.txt" | awk '{s+=$1} END {print s}')
if [ $ow = 0 ] && [ $oe = 0 ] && [ "$cells" = 9 ] && cmp -s "$logs/order_west.txt" "$logs/order_east.txt" && ! cmp -s "$logs/chained_west.txt" "$logs/chained_east.txt"; then
    pass "streaming scatter order" "$cells cells, $inst placements and their statics identical from the west and from the east; control: the cross-cell loader gives $(diff "$logs/chained_west.txt" "$logs/chained_east.txt" | grep -c '^<') of 3 cells otherwise"
else
    fail "streaming scatter order" "$logs/order_*.log"
fi

# ---- save and load far from the valley: saved in mid-air at Redbrook, loaded from the outpost,
# the ring rebuilt there, 90 ticks on the state matches the uninterrupted run. Control: the same
# comparison 30 ticks late (the mark from another moment) must fail.
"$exe" --headless --script "$tests/streaming_saveload.script" > "$logs/saveload.log" 2>&1
sl=$?
sed 's/^expect matches_mark 0.001 0.0$/step 30\nexpect matches_mark 0.001 0.0/' "$tests/streaming_saveload.script" > "$logs/saveload_bad.script"
"$exe" --headless --script "$logs/saveload_bad.script" > "$logs/saveload_bad.log" 2>&1
slb=$?
if [ $sl = 0 ] && [ $slb != 0 ] && grep -q "expect failed: matches_mark" "$logs/saveload_bad.log"; then
    pass "streaming save and load far" "$(grep "loaded" "$logs/saveload.log" | sed 's/^tick [0-9]*: //' | cut -c1-120); matches the run that went on (the player exactly, the rest within 1 mm); control: 30 ticks late fails"
else
    fail "streaming save and load far" "$logs/saveload.log, saveload_bad.log: rc $sl $slb"
fi

echo "streaming numbers: $startup"
exit $failed
