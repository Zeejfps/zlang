#!/usr/bin/env bash
# The terrain's flicker and the start, windowed at 1920x1080 and 2560x1440 (view/stream.ctx and
# stream_update.ctx, the flicker guard; render/terrain_lod.ctx, the planned selection;
# friction/world_flicker.md). Every overnight test ran at 1280x720, where the view's budget held
# the terrain's held set; at 1080 lines the old selection wanted more than the budget, evicted
# what it drew, reloaded it and evicted it again: tiles swapped detail every few frames, and the
# start waited 28 s for a view that never settled. These lines run at the sizes people play at,
# so the gap can't hide again. One `PASS name (numbers)` or `FAIL name (log)` per line; exits
# non-zero when a line failed. Every run is under the validation layer (0 errors, 0 warnings).
#   bash engine/slice/tests/world/flicker.sh
# SLICE_EXE (default engine/slice/out/flicker/slice.exe, built by run.sh), SLICE_LOGS (default
# engine/slice/out/tests): logs in $SLICE_LOGS/flicker.
#
# The metric (the view's trace, --view-trace, one line a frame; print_view_stats's `view: flicker:`):
#   level changes  cells whose drawn level changed in a frame (the near terrain, a node's level, a hole)
#   flips          a cell back to the level it left under 240 frames before, the eye under 32 m
#                  from where it was then: detail swapped and swapped back while the view stayed,
#                  the flicker people see (at 30 m/s a cell passed by its corner comes to full
#                  detail and leaves it 1.7 s and 50 m later: a transition, not counted)
#   needed evicted a node the last frame drew or split through, evicted
#   switches       nodes split or merged in a frame (the guard's limit: 4)
# Limits, every segment and size: 0 flips; 0 needed evicted; 0 over-budget reports; no unit over
# its stated cost; at most 4 switches and at most CHANGES_MOST (64) cells changed a frame. Standing
# still and turning: 0 level changes, 0 loads, 0 evictions. The start: playable within
# START_MS of the program's start, no hole after it. Controls (must fail): the old behaviour
# (--view-guard off, the old 256 MiB terrain budget: 288 MiB with the models') flips and evicts
# what it draws standing still, and its start takes the whole view first; the guard at that budget
# and at 192 MiB passes (detail held coarser, steadily).
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
game="${SLICE_EXE:-engine/slice/out/flicker/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/tests}/flicker"
src=engine/slice/tests/world
mkdir -p "$logs"
failed=0
# Cells changed a frame: a node switch changes its cells (16 for a level-2 node), and at most 4
# switch a frame (SWITCHES_MOST); measured at most 20 (the guard at 288 MiB, walking).
CHANGES_MOST=64
START_MS=3000

pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }
validation_ok() { validated "$1" | grep -q "^validation: 0 errors, 0 warnings"; }
# A run of the game under the validation layer: NAME, then its arguments.
run_game() { local name=$1; shift; ENGINE_VALIDATE=1 "$game" "$@" > "$logs/$name.log" 2>&1; }
field() { grep -o "$2" "$logs/$1.log" | head -1; }
num() { echo "$1" | grep -o "[0-9.]*" | head -1; }

SLICE_EXE="$game" bash engine/slice/run.sh --headless --frames 1 > "$logs/build_run.log" 2> "$logs/build.log" \
    || { fail "flicker build" "$logs/build.log"; exit 1; }

# A segment's numbers from a run's trace, by the ticks of its `log segment NAME` lines (to the next
# segment's, or the end): "changes C most M flips F switches S evicted E loads L evictions V over O
# held H frames N".
segment() {
    local name=$1 seg=$2
    local from to
    from=$(grep -o "tick [0-9]*: log segment $seg\$" "$logs/$name.log" | grep -o "^tick [0-9]*" | grep -o "[0-9]*")
    to=$(grep -A1000000 "log segment $seg\$" "$logs/$name.log" | grep -o "tick [0-9]*: log segment [a-z]*" | sed -n 2p | grep -o "^tick [0-9]*" | grep -o "[0-9]*")
    awk -F, -v from="${from:-0}" -v to="${to:-999999999}" '
        NR == 1 { for (i = 1; i <= NF; i++) c[$i] = i; next }
        $c["tick"] >= from && $c["tick"] < to {
            if (n == 0) { e0 = $c["needed_evicted"]; l0 = $c["loads"]; v0 = $c["evictions"]; o0 = $c["over_budget"] }
            n++; ch += $c["level_changes"]; if ($c["level_changes"] > m) m = $c["level_changes"]
            fl += $c["flips"]; if ($c["switches"] > sw) sw = $c["switches"]; if ($c["held"] > h) h = $c["held"]
            e1 = $c["needed_evicted"]; l1 = $c["loads"]; v1 = $c["evictions"]; o1 = $c["over_budget"]
        }
        END { printf "changes %d most %d flips %d switches %d evicted %d loads %d evictions %d over %d held %d frames %d", ch, m, fl, sw, e1 - e0, l1 - l0, v1 - v0, o1 - o0, h, n }' "$logs/$name.csv"
}
val() { echo "$1" | grep -o "$2 [0-9]*" | grep -o "[0-9]*$"; }
# The whole run's line: flips, needed evicted, over budget, units over their cost, the most switches.
run_ok() {
    local f="$logs/$1.log"
    grep -q "view: flicker: guard on; [0-9]* cell level changes, at most [0-9]* in a frame; 0 flips" "$f" \
        && grep -q "; 0 evictions of a node the last frame drew or split through" "$f" \
        && grep -q "B budget (0 over-budget reports)" "$f" && grep -q ", 0 over their cost" "$f" \
        && [ "$(field "$1" 'switches at most [0-9]*' | grep -o '[0-9]*$')" -le 4 ] \
        && [ "$(field "$1" 'at most [0-9]* in a frame' | grep -o '[0-9]*' | head -1)" -le $CHANGES_MOST ] \
        && grep -q "frames with a hole 0" "$f"
}

# ---- the tour (flicker_tour.script): standing still, turning (90, 360, then 45 degrees a second
# and down), walking the road out and back, and back and forth over the cell border x = 0.
for size in 1920x1080 2560x1440; do
    name="tour_$size"
    run_game "$name" --size "$size" --script "$src/flicker_tour.script" --view-trace "$logs/$name.csv"; e=$?
    still=$(segment "$name" still); turn=$(segment "$name" turn); walk=$(segment "$name" walk); border=$(segment "$name" border)
    ok=1
    for s in "$still" "$turn"; do
        [ "$(val "$s" changes)" = 0 ] && [ "$(val "$s" loads)" = 0 ] && [ "$(val "$s" evictions)" = 0 ] || ok=0
    done
    for s in "$still" "$turn" "$walk" "$border"; do
        [ "$(val "$s" flips)" = 0 ] && [ "$(val "$s" evicted)" = 0 ] && [ "$(val "$s" over)" = 0 ] && [ "${s:+x}" = x ] && [ "$(val "$s" frames)" -gt 0 ] || ok=0
    done
    if [ $e = 0 ] && [ $ok = 1 ] && run_ok "$name" && validation_ok "$logs/$name.log"; then
        pass "flicker tour $size" "still: $still; turn: $turn; walk: $walk; border: $border; $(field "$name" 'plan: [0-9]* slots, at most [0-9]* used'); $(field "$name" 'held peak [0-9]* of [0-9]* B'); limits: 0 flips, 0 drawn evicted, 0 over budget, still and turning 0 changes, loads, evictions, at most 4 switches and $CHANGES_MOST cells a frame; $(validated "$logs/$name.log")"
    else
        fail "flicker tour $size" "$logs/$name.log, $name.csv; still: $still; turn: $turn; walk: $walk; border: $border; $(field "$name" 'view: flicker: .*')"
    fi
done

# ---- the start, from the tours: playable (the near cells and the collision ring in, the far
# terrain at the kept levels at least, nothing drawn missing) within START_MS of the program's
# start; the rest streams in during play.
start_ok=1; start_list=""
for size in 1920x1080 2560x1440; do
    ms=$(num "$(field "tour_$size" 'playable [0-9.]* ms after the start')")
    awk -v m="${ms:-99999}" -v l=$START_MS 'BEGIN { exit !(m <= l) }' || start_ok=0
    start_list="$start_list $size: playable ${ms:-?} ms after the start ($(field "tour_$size" 'until the start was playable (guard on), [0-9.]* ms' | grep -o '[0-9.]* ms') of it the view's), $(field "tour_$size" 'whole after [0-9]* frames, [0-9.]* ms');"
done

# ---- the road (view_stream_road.script): the outpost to Redbrook running, then 30 m/s back.
for size in 1920x1080 2560x1440; do
    name="road_$size"
    run_game "$name" --size "$size" --script "$src/view_stream_road.script" --view-trace "$logs/$name.csv" --dump "$logs/$name.dump"; e=$?
    if [ $e = 0 ] && run_ok "$name" && validation_ok "$logs/$name.log"; then
        pass "flicker road $size" "$(field "$name" 'view: flicker: guard on; [0-9]* cell level changes, at most [0-9]* in a frame; 0 flips'); $(field "$name" 'peak [0-9]* of [0-9]* B budget (0 over-budget reports); [0-9]* loads, [0-9]* evictions'); $(field "$name" 'switches at most [0-9]* a frame'); $(field "$name" 'frames with a hole 0'); $(validated "$logs/$name.log")"
    else
        fail "flicker road $size" "$logs/$name.log; $(field "$name" 'view: flicker: .*'); $(field "$name" '[0-9]* over-budget reports')"
    fi
done

# ---- controls: the old behaviour at 1920x1080 (guard off, the old budget) must flip and evict
# what it draws standing still, and start late; the guard at that budget, and at 192 MiB, holds.
run_game ctl_off --size 1920x1080 --view-guard off --view-budget-mb 288 --script "$src/flicker_tour.script" --view-trace "$logs/ctl_off.csv"
off_still=$(segment ctl_off still)
off_ms=$(num "$(field ctl_off 'playable [0-9.]* ms after the start')")
for b in 288 192; do
    run_game "ctl_on_$b" --size 1920x1080 --view-budget-mb $b --script "$src/flicker_tour.script" --view-trace "$logs/ctl_on_$b.csv"
done
on288=$(segment ctl_on_288 still); on192=$(segment ctl_on_192 still)
guard_ok=1
for b in 288 192; do
    for seg in still turn walk border; do [ "$(val "$(segment ctl_on_$b $seg)" flips)" = 0 ] || guard_ok=0; done
    run_ok "ctl_on_$b" && validation_ok "$logs/ctl_on_$b.log" || guard_ok=0
done
if [ $start_ok = 1 ] && awk -v m="${off_ms:-0}" -v l=$START_MS 'BEGIN { exit !(m > l) }'; then
    pass "flicker start" "limit $START_MS ms:$start_list control (the old start: the whole view first, guard off, 288 MiB) ${off_ms:-?} ms: FAIL"
else
    fail "flicker start" "$start_list control ${off_ms:-?} ms"
fi
if [ "$(val "$off_still" flips)" -gt 0 ] && [ "$(val "$off_still" evictions)" -gt 0 ] && [ $guard_ok = 1 ]; then
    pass "flicker controls" "the old behaviour (guard off, 288 MiB) standing still: $off_still; $(field ctl_off '[0-9]* over-budget reports'), $(field ctl_off '[0-9]* flips'), $(field ctl_off '[0-9]* evictions of a node the last frame drew or split through') over the tour: FAIL; the guard at 288 MiB: $on288, $(field ctl_on_288 'plan: [0-9]* slots, at most [0-9]* used, splits refused in [0-9]* frames'); at 192 MiB: $on192, $(field ctl_on_192 'plan: [0-9]* slots, at most [0-9]* used, splits refused in [0-9]* frames'); every segment 0 flips"
else
    fail "flicker controls" "$logs/ctl_*.log; off still: $off_still; on 288: $on288; on 192: $on192"
fi

# ---- determinism: the road's dump windowed at both sizes (streaming as it came) equals two
# headless runs' (no renderer): streaming never changes the simulation.
run_game road_headless_1 --headless --script "$src/view_stream_road.script" --dump "$logs/road_headless_1.dump"
run_game road_headless_2 --headless --script "$src/view_stream_road.script" --dump "$logs/road_headless_2.dump"
if [ -s "$logs/road_headless_1.dump" ] && cmp -s "$logs/road_headless_1.dump" "$logs/road_headless_2.dump" \
    && cmp -s "$logs/road_headless_1.dump" "$logs/road_1920x1080.dump" && cmp -s "$logs/road_headless_1.dump" "$logs/road_2560x1440.dump"; then
    pass "flicker determinism" "the road's dump: two headless runs and windowed at 1920x1080 and 2560x1440 identical ($(wc -l < "$logs/road_headless_1.dump") lines)"
else
    fail "flicker determinism" "$logs/road_*.dump differ or are missing"
fi

exit $failed
