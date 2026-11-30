#!/usr/bin/env bash
# Models stream at a detail level (engine/slice/view/README.md, Streaming: models; view/model_stream.ctx;
# engine/trials/lod_tool). One `PASS name (numbers)` or `FAIL name (log)` per line; exits non-zero when a
# line failed. Every run that draws is under the validation layer (0 errors, 0 warnings, or the line
# fails); every check runs its known-bad control, which must fail (PLAN.md, Testing).
#   bash engine/slice/tests/world/view2.sh [--quick]     (--quick: no windowed runs)
# SLICE_EXE (default engine/slice/out/view2/slice.exe, built by run.sh), SLICE_LOGS (default
# engine/slice/out/tests): logs in $SLICE_LOGS/view2; shots beside SLICE_EXE.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
game="${SLICE_EXE:-engine/slice/out/view2/slice.exe}"
out="$(dirname "$game")"
logs="${SLICE_LOGS:-engine/slice/out/tests}/view2"
src=engine/slice/tests/world
quick=0; [ "${1:-}" = "--quick" ] && quick=1
mkdir -p "$out" "$logs/scripts"
diff_exe="$out/image_diff.exe"
failed=0

pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }
validation_ok() { validated "$1" | grep -q "^validation: 0 errors, 0 warnings"; }
run_game() { local name=$1; shift; ENGINE_VALIDATE=1 "$game" "$@" > "$logs/$name.log" 2>&1; }
# A script with SHOTS/ pointed at a directory: SRC DEST DIR
place_shots() { mkdir -p "$3"; sed -e "s#SHOTS/#$3/#g" "$1" > "$2"; }
# image_diff's share of pixels over 24 levels: A B
over24() { "$diff_exe" "$1" "$2" --threshold 24 --max-over 100 --max-diff 255 --max-mean 255 2>&1 | grep -o '[0-9.]*% of pixels over' | grep -o '^[0-9.]*'; }
le() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 <= b + 0) }'; }

SLICE_EXE="$game" bash engine/slice/run.sh --headless --frames 1 > "$logs/build_run.log" 2> "$logs/build.log" \
    || { fail "view2 build" "$logs/build.log"; exit 1; }
kotor/tools/ctxc exe engine/trials/image_diff -o "$diff_exe" > "$logs/image_diff_build.log" 2>&1 || { fail "view2 tools" "$logs/image_diff_build.log"; exit 1; }
index=engine/slice/out/derived/models/models.rec

# ---- LODs exist and reach their targets (assets_src/PIPELINE.md, LODs): every model of 256 triangles
# or more has LOD1 to LOD3, each within 1.5x its target (LOD1 half of LOD0, LOD2 a quarter, LOD3 a tenth;
# asset_check's own bound for LOD1 is 75 %). Control: LOD0 measured against LOD1's target fails.
lod_check() { # $1: 0 reads level k against its target; 1 (the control) reads level k - 1 against it
    awk -v shift_by="$1" '/^model_lods/ {
        n = 0; s = $0
        while (match(s, /triangles = [0-9]+/)) { t[n++] = substr(s, RSTART + 12, RLENGTH - 12) + 0; s = substr(s, RSTART + RLENGTH) }
        models++
        if (t[0] < 256) { if (n != 1) bad++; next }
        with++
        if (n != 4) { bad++; next }
        split("0.5 0.25 0.1", f, " ")
        for (k = 1; k <= 3; k++) { r = t[k - shift_by] / (f[k] * t[0]); if (r > most) most = r; if (r > 1.5) bad++ }
    } END { printf "%d %d %d %.2f\n", models, with, bad, most }' "$index"
}
read models with bad most <<< "$(lod_check 0)"
read c_models c_with c_bad c_most <<< "$(lod_check 1)"
if [ "${models:-0}" -gt 0 ] && [ "$bad" = 0 ] && [ "$c_bad" -gt 0 ]; then
    pass "view2 lods" "$models models, $with with LOD1 to LOD3 (lod_tool, $index), every level within 1.5x its triangle target (most ${most}x); control: LOD0 against LOD1's target fails $c_bad times (most ${c_most}x)"
else
    fail "view2 lods" "$index: $bad levels off target (most ${most}x); control $c_bad"
fi

# ---- LOD pictures: Redbrook's house forced to each level (--model-force-model: only it), the albedo
# view without HUD or GI. At its switch distances (the cell rings: LOD1 from 128 m, LOD2 from 256 m,
# LOD3 from 384 m) level n against n+1: pixels over 24 levels under LOD_LIMIT %; control: LOD2 at 5 m
# from the house against LOD0 is over it. Side by side: the wagon and the house at every level.
LOD_LIMIT=0.05
for n in 0 1 2 3; do
    place_shots "$src/view2_lod.script" "$logs/scripts/lod_$n.script" "$out/lod/l$n"
    place_shots "$src/view2_side.script" "$logs/scripts/side_$n.script" "$out/side/l$n"
    run_game "lod_$n" --headless --size 1280x720 --no-hud --gi off --debug-view albedo --model-force-lod $n --model-force-model mesh_redbrook_house --script "$logs/scripts/lod_$n.script"
    run_game "side_$n" --headless --size 960x540 --no-hud --gi off --model-force-lod $n --script "$logs/scripts/side_$n.script"
done
d1=$(over24 "$out/lod/l0/d130.png" "$out/lod/l1/d130.png"); d2=$(over24 "$out/lod/l1/d260.png" "$out/lod/l2/d260.png")
d3=$(over24 "$out/lod/l2/d390.png" "$out/lod/l3/d390.png"); dc=$(over24 "$out/lod/l0/d010.png" "$out/lod/l2/d010.png")
lod_ok=1
for n in 0 1 2 3; do validation_ok "$logs/lod_$n.log" && validation_ok "$logs/side_$n.log" || lod_ok=0; done
if [ $lod_ok = 1 ] && [ -n "$d1" ] && le "$d1" $LOD_LIMIT && le "$d2" $LOD_LIMIT && le "$d3" $LOD_LIMIT && ! le "$dc" $LOD_LIMIT; then
    pass "view2 lod pictures" "the house at its switch distances, pixels over 24 levels: LOD0/1 at 130 m $d1 %, LOD1/2 at 260 m $d2 %, LOD2/3 at 390 m $d3 % (limit $LOD_LIMIT %); control LOD0/2 at 5 m $dc %; side by side: $out/side/l0..l3; $(validated "$logs/lod_0.log")"
else
    fail "view2 lod pictures" "$logs/lod_*.log: $d1 $d2 $d3 (limit $LOD_LIMIT), control $dc"
fi

# ---- far things load only low detail: at the outpost (the start) Redbrook's house is ready at LOD2 or
# coarser, never LOD0 or LOD1; at Redbrook, LOD0 (--model-levels: the manager's state at each shot).
place_shots "$src/view2_far.script" "$logs/scripts/far.script" "$out/far"
run_game far --headless --size 960x540 --model-levels --script "$logs/scripts/far.script"
at_outpost=$(grep "models: mesh_redbrook_house ready" "$logs/far.log" | head -1)
at_redbrook=$(grep "models: mesh_redbrook_house ready" "$logs/far.log" | sed -n 2p)
if validation_ok "$logs/far.log" && [ -n "$at_outpost" ] && ! echo "$at_outpost" | grep -q " L0\| L1" && echo "$at_redbrook" | grep -q "ready L0"; then
    pass "view2 far detail" "outpost: ${at_outpost#*models: }; Redbrook: ${at_redbrook#*models: }; $(validated "$logs/far.log")"
else
    fail "view2 far detail" "$logs/far.log: outpost '$at_outpost', Redbrook '$at_redbrook'"
fi

# ---- determinism: the far walk's dump without a renderer equals the one with shots and a small model
# budget (16 MiB: evicting).
grep -v "^shot " "$logs/scripts/far.script" > "$logs/scripts/far_noshots.script"
run_game dump_none --headless --script "$logs/scripts/far_noshots.script" --dump "$logs/dump_none.txt"; e1=$?
run_game dump_shots --headless --model-budget-mb 16 --script "$logs/scripts/far.script" --dump "$logs/dump_shots.txt"; e2=$?
if [ $e1 = 0 ] && [ $e2 = 0 ] && cmp -s "$logs/dump_none.txt" "$logs/dump_shots.txt" && validation_ok "$logs/dump_shots.log" && ! grep -q "renderer" "$logs/dump_none.log"; then
    pass "view2 determinism" "dumps identical without a renderer and with shots under a 16 MiB model budget ($(grep -o 'models: stream: .* evictions' "$logs/dump_shots.log" | grep -o '[0-9]* evictions')); $(wc -l < "$logs/dump_none.txt") lines"
else
    fail "view2 determinism" "$logs/dump_*.log, dump_*.txt"
fi

[ $quick = 1 ] && exit $failed

# ---- windowed: the road (view_stream_road.script: running to Redbrook, 30 m/s back), the model
# budget at its default (32 MiB, below what the road wants: it must evict). Residency: loads and evictions, the model
# manager's peak under its budget, the terrain's under its own, their sum under --view-budget-mb; at
# the end (back at the outpost) the model resident bytes within 10 % of the settled start's; no
# referenced asset evicted. Holes: frames where a wanted model had no ready level: 0 on the run; on
# the fast traversal counted, at most HOLE_RUN frames in a row. Hitches: view_stream.sh's limits.
# Controls: eviction off passes the model budget; on the road's first half, no prefetch one ring out,
# no fallback held and a 4 MiB model budget (no cache) make holes on the run.
HOLE_RUN=30
road="$src/view_stream_road.script"
run_game road --size 1280x720 --script "$road" --model-trace "$logs/road_models.csv" --frame-trace "$logs/road_frames.csv"; r1=$?
run_game road_noevict --size 1280x720 --view-evict off --script "$road" --model-trace "$logs/road_noevict.csv"; r2=$?
sed -n '1,/goto_pos 2 1 46 22/p' "$road" > "$logs/scripts/road_short.script"
run_game road_nofallback --size 1280x720 --model-prefetch off --model-fallback off --model-budget-mb 4 --script "$logs/scripts/road_short.script" --model-trace "$logs/road_nofallback.csv"; r3=$?
cp "$logs/road_models.csv" "$out/road_models.csv" 2> /dev/null
col() { awk -F, -v c="$2" 'NR > 1 && $c > p { p = $c } END { print p + 0 }' "$1"; }
mbudget=$(awk -F, 'NR == 2 { print $7 }' "$logs/road_models.csv"); tbudget=$(awk -F, 'NR == 2 { print $9 }' "$logs/road_models.csv")
mpeak=$(col "$logs/road_models.csv" 6); tpeak=$(col "$logs/road_models.csv" 8); totpeak=$(col "$logs/road_models.csv" 10)
# The leak bound reads held bytes (column 23): resident sits at the budget once the cache fills it.
start_m=$(awk -F, 'NR > 1 && NR <= 601 && $23 > p { p = $23 } END { print p + 0 }' "$logs/road_models.csv"); end_m=$(awk -F, 'END { print $23 }' "$logs/road_models.csv")
stats=$(grep -o 'models: stream: .*' "$logs/road.log" | tail -1)
loads=$(echo "$stats" | grep -o '[0-9]* loads' | grep -o '[0-9]*'); evictions=$(echo "$stats" | grep -o '[0-9]* evictions' | grep -o '[0-9]*')
refev=$(echo "$stats" | grep -o 'referenced evicted [0-9]*' | grep -o '[0-9]*$')
ne_peak=$(col "$logs/road_noevict.csv" 6)
if [ $r1 = 0 ] && [ $r2 = 0 ] && validation_ok "$logs/road.log" && validation_ok "$logs/road_noevict.log" && [ "${loads:-0}" -gt 0 ] && [ "${evictions:-0}" -gt 0 ] \
    && [ "$mpeak" -le "$mbudget" ] && [ "$tpeak" -le "$tbudget" ] && [ "$totpeak" -le $((mbudget + tbudget)) ] && [ "${refev:-1}" = 0 ] \
    && awk -v a="$start_m" -v b="$end_m" 'BEGIN { exit !(b <= a * 1.1 && b >= a * 0.9) }' && [ "$ne_peak" -gt "$mbudget" ]; then
    pass "view2 residency" "road: $loads loads, $evictions evictions; models peak $mpeak of $mbudget B, terrain $tpeak of $tbudget B, together $totpeak of $((mbudget + tbudget)) B; models held at the outpost $start_m B, back there $end_m B; referenced evicted $refev; control eviction off: models peak $ne_peak B; curve $out/road_models.csv; $(validated "$logs/road.log")"
else
    fail "view2 residency" "$logs/road.log: loads $loads evictions $evictions, models $mpeak / $mbudget, terrain $tpeak / $tbudget, start $start_m end $end_m, referenced evicted $refev; control $ne_peak"
fi
# The run and the fast traversal split where the script says `log segment fast` (its tick in the log).
fast_tick=$(grep -o "tick [0-9]*: log segment fast" "$logs/road.log" | head -1 | grep -o '[0-9]*' | head -1)
holes_run=$(awk -F, -v t="${fast_tick:-0}" 'NR > 601 && $2 < t && $16 > 0 { n++ } END { print n + 0 }' "$logs/road_models.csv")
holes_fast=$(awk -F, -v t="${fast_tick:-0}" 'NR > 601 && $2 >= t && $16 > 0 { n++ } END { print n + 0 }' "$logs/road_models.csv")
run_most=$(awk -F, -v t="${fast_tick:-0}" 'NR > 601 && $2 >= t { if ($16 > 0) { r++; if (r > m) m = r } else r = 0 } END { print m + 0 }' "$logs/road_models.csv")
nf_holes=$(awk -F, -v t="${fast_tick:-0}" 'NR > 601 && $2 < t && $16 > 0 { n++ } END { print n + 0 }' "$logs/road_nofallback.csv")
if [ -n "$fast_tick" ] && [ $r3 = 0 ] && [ "$holes_run" = 0 ] && [ "$run_most" -le $HOLE_RUN ] && [ "$nf_holes" -gt 0 ]; then
    pass "view2 holes" "frames with a wanted model not ready at any level: running 0, fast traversal $holes_fast (at most $run_most in a row, limit $HOLE_RUN); control (no prefetch, no fallback, 4 MiB): $nf_holes on the run"
else
    fail "view2 holes" "$logs/road_models.csv: run $holes_run, fast $holes_fast (most $run_most in a row), control $nf_holes (fast from tick $fast_tick)"
fi
frames_line=$(grep -o "frame time median [0-9.]* ms, worst [0-9.]* ms ([0-9.]*x the median), [0-9]* frames over 1.5x the median" "$logs/road.log" | tail -1)
median=$(echo "$frames_line" | awk '{print $4}'); worst=$(echo "$frames_line" | awk '{print $7}'); over=$(echo "$frames_line" | awk '{print $12}')
count=$(($(wc -l < "$logs/road_frames.csv") - 1))
if [ -n "$median" ] && awk -v m="$median" -v w="$worst" -v o="$over" -v n="$count" 'BEGIN { exit !(m > 0 && w <= 2 * m && o <= 0.005 * n) }'; then
    pass "view2 hitches" "$count frames at 1280x720 with models streaming: median $median ms, worst $worst ms, $over over 1.5x (view_stream.sh's limits: worst 2x, 0.5 % over 1.5x); model update longest $(echo "$stats" | grep -o 'update longest [0-9.]* ms' | grep -o '[0-9.]* ms')"
else
    fail "view2 hitches" "$logs/road.log: $frames_line"
fi

# ---- history: the crossroads shot after arriving at 30 m/s from the outpost (windowed) equals it
# after a teleport (headless), the lit view without GI (within HISTORY_LIMIT % of pixels over 24: the walk arrives later, the sun and the people moved a little;
# levels); control: the teleport's shot_now (not settled) differs by more.
HISTORY_LIMIT=0.1
place_shots "$src/view2_history_walk.script" "$logs/scripts/history_walk.script" "$out/history"
place_shots "$src/view2_history_teleport.script" "$logs/scripts/history_teleport.script" "$out/history"
run_game history_walk --size 960x540 --no-hud --gi off --script "$logs/scripts/history_walk.script"; h1=$?
run_game history_teleport --headless --size 960x540 --no-hud --gi off --script "$logs/scripts/history_teleport.script"; h2=$?
hd=$(over24 "$out/history/walked.png" "$out/history/teleported.png"); hc=$(over24 "$out/history/walked.png" "$out/history/teleported_now.png")
if [ $h1 = 0 ] && [ $h2 = 0 ] && validation_ok "$logs/history_walk.log" && validation_ok "$logs/history_teleport.log" && [ -n "$hd" ] && le "$hd" $HISTORY_LIMIT && ! le "$hc" $HISTORY_LIMIT; then
    pass "view2 history" "the crossroads walked vs teleported: $hd % of pixels over 24 (limit $HISTORY_LIMIT %); control unsettled: $hc %"
else
    fail "view2 history" "$logs/history_*.log: $hd %, control $hc %"
fi
exit $failed
