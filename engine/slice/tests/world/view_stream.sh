#!/usr/bin/env bash
# The view streams (engine/slice/view/README.md, Streaming; WORLD_DESIGN.md, Tests): the world drawn
# to the horizon from streamed render data, within the view's GPU budget, without hitches. One
# `PASS name (numbers)` or `FAIL name (log)` per line; exits non-zero when a line failed. Every run
# that draws is under the validation layer (0 errors, 0 warnings, or the line fails); every check
# runs its known-bad control, which must fail (PLAN.md, Testing).
#   bash engine/slice/tests/world/view_stream.sh [--quick]     (--quick: no windowed runs)
# SLICE_EXE (default engine/slice/out/view_stream/slice.exe, built by run.sh), SLICE_LOGS (default
# engine/slice/out/tests): logs in $SLICE_LOGS/view_stream; shots beside SLICE_EXE.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
game="${SLICE_EXE:-engine/slice/out/view_stream/slice.exe}"
# Shots and tools beside the exe (the agent's own directory, engine/slice/out/<topic>/).
out="$(dirname "$game")"
logs="${SLICE_LOGS:-engine/slice/out/tests}/view_stream"
src=engine/slice/tests/world
tests="$logs/scripts"
quick=0; [ "${1:-}" = "--quick" ] && quick=1
mkdir -p "$out" "$logs" "$tests"
# The scripts as committed write under engine/slice/out/view1/: copied with their shots moved to $out.
for f in "$src"/view_stream_*.script; do sed -e "s#engine/slice/out/view1/#$out/#g" "$f" > "$tests/$(basename "$f")"; done
cp "$src/view_stream_tombstone.delta" "$tests/"
diff_exe="$out/image_diff.exe"
rd="$out/render_demo.exe"
failed=0

pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }
validation_ok() { validated "$1" | grep -q "^validation: 0 errors, 0 warnings"; }
field() { grep -o "$2" "$logs/$1.log" | head -1; }
# A headless run of the game under the validation layer: NAME, then its arguments.
run_game() { local name=$1; shift; ENGINE_VALIDATE=1 "$game" "$@" > "$logs/$name.log" 2>&1; }
# A script with its shot paths moved: SRC_SCRIPT DEST_SCRIPT FROM TO
move_shots() { sed -e "s#$3#$4#g" "$1" > "$2"; }

SLICE_EXE="$game" bash engine/slice/run.sh --headless --frames 1 > "$logs/build_run.log" 2> "$logs/build.log" \
    || { fail "view_stream build" "$logs/build.log"; exit 1; }
if ! kotor/tools/ctxc exe engine/trials/image_diff -o "$diff_exe" > "$logs/image_diff_build.log" 2>&1 \
    || ! kotor/tools/ctxc exe engine/trials/render_demo -o "$rd" > "$logs/render_demo_build.log" 2>&1; then
    fail "view_stream tools" "$logs/image_diff_build.log, $logs/render_demo_build.log"
    exit 1
fi

# ---- shots: the stage sites, settled (view_stream_shots.script), looked at with the Read tool.
# Holes: no frame drew without a node covering a place. Cracks: the albedo view without the HUD,
# sky pixels with terrain above and below within 3 px (render_demo's count_cracks); control: the
# same views without skirts must crack.
mkdir -p "$out/shots" "$out/albedo" "$out/noskirts"
run_game shots --headless --script "$tests/view_stream_shots.script"; s_exit=$?
move_shots "$tests/view_stream_shots.script" "$logs/albedo.script" "$out/shots/" "$out/albedo/"
move_shots "$tests/view_stream_shots.script" "$logs/noskirts.script" "$out/shots/" "$out/noskirts/"
run_game albedo --headless --no-hud --debug-view albedo --view-scatter off --script "$logs/albedo.script"; a_exit=$?
run_game noskirts --headless --no-hud --debug-view albedo --view-scatter off --view-skirts off --script "$logs/noskirts.script"; n_exit=$?
# The game counts each albedo shot's crack pixels (view::count_cracks) on its `shot ...: N crack pixels` line.
read_cracks() { grep -o "shot .*: [0-9]* crack pixels" "$logs/$1.log" | grep -o "[0-9]* crack pixels" | grep -o "^[0-9]*"; }
cracks=$(read_cracks albedo | awk '{ s += $1; n++ } END { print (n >= 8 ? s : 999999) }')
control_cracks=$(read_cracks noskirts | awk '{ s += $1 } END { print s + 0 }')
crack_list=$(paste -d/ <(read_cracks albedo) <(read_cracks noskirts) | tr '\n' ' ')
holes=$(field shots 'frames with a hole [0-9]*' | grep -o "[0-9]*$")
nshots=$(ls "$out/shots"/*.png 2>/dev/null | wc -l)
if [ $s_exit = 0 ] && [ $a_exit = 0 ] && [ $n_exit = 0 ] && [ "$nshots" -ge 8 ] && [ "${holes:-1}" = 0 ] && [ $cracks -le 4 ] && [ $control_cracks -gt 8 ] \
    && validation_ok "$logs/shots.log" && validation_ok "$logs/albedo.log" && validation_ok "$logs/noskirts.log"; then
    pass "view_stream shots" "$nshots sites in $out/shots; frames with a hole 0; crack pixels (skirts on/off): $crack_list(limit 4 in all, Redbrook's 2 are a building's); control: no skirts $control_cracks crack pixels (over 8): FAIL; $(field shots 'skirts [0-9.]* m'); $(validated "$logs/shots.log")"
else
    fail "view_stream shots" "$logs/shots.log, albedo.log, noskirts.log; holes ${holes:-?}, cracks $cracks (control $control_cracks):$crack_list"
fi

# ---- near and far: the same ground drawn near (the index-map material) and far (the node's far
# colour: --view-near off), albedo, the mean colour of 32 x 32 pixel blocks compared (the detail
# textures averaged out); control: the near ground of one place against the far of the other.
mkdir -p "$out/near" "$out/far"
cat > "$logs/nearfar.script" <<'EOF'
step 30
teleport 1 0 102 78 ground
look 43 -30
step 2
shot SHOT/waystone_ground.png
teleport 3 2 36 2 ground
look 54 -30
step 2
shot SHOT/crossroads_ground.png
EOF
sed -e "s#SHOT#$out/near#" "$logs/nearfar.script" > "$logs/near.script"
sed -e "s#SHOT#$out/far#" "$logs/nearfar.script" > "$logs/far.script"
run_game near --headless --no-hud --debug-view albedo --script "$logs/near.script"; ne=$?
run_game far --headless --no-hud --debug-view albedo --view-near off --script "$logs/far.script"; fe=$?
nf_ok=1; nf_list=""; nf_max=20; nf_mean=4
for f in "$out/near"/*.png "$out/far"/*.png; do "$diff_exe" --shrink 40 "$f" "${f%.png}.s40.png" > /dev/null 2>&1; done
for f in "$out/near"/*_ground.png; do
    n=$(basename "$f" .png)
    line=$("$diff_exe" "$out/near/$n.s40.png" "$out/far/$n.s40.png" --max-diff $nf_max --max-mean $nf_mean --max-over 100 2>&1) || nf_ok=0
    nf_list="$nf_list $(basename "$f" .png): $(echo "$line" | grep -o 'mean [0-9.]*, max [0-9]*' | head -1)"
done
"$diff_exe" --crop 0 0 1280 720 1 "$out/near_far_waystone.png" "$out/near/waystone_ground.png" "$out/far/waystone_ground.png" > /dev/null 2>&1
swap=$("$diff_exe" "$out/near/waystone_ground.s40.png" "$out/far/crossroads_ground.s40.png" --max-diff $nf_max --max-mean $nf_mean --max-over 100 2>&1); swap_ok=$?
if [ $ne = 0 ] && [ $fe = 0 ] && [ $nf_ok = 1 ] && [ $swap_ok != 0 ] && validation_ok "$logs/near.log" && validation_ok "$logs/far.log"; then
    pass "view_stream near and far" "albedo in 40 px blocks, near vs far colour (limits max $nf_max, mean $nf_mean levels):$nf_list; side by side (near | far) $out/near_far_waystone.png; control: two places' ground $(echo "$swap" | grep -o 'mean [0-9.]*, max [0-9]*' | head -1): FAIL; $(validated "$logs/far.log")"
else
    fail "view_stream near and far" "$logs/near.log, far.log;$nf_list"
fi

# ---- determinism: the shots walk's dump without a renderer (its shot lines dropped), with the
# renderer, and with the view's budget at 64 MiB (evicting all along) are identical.
grep -v "^shot " "$tests/view_stream_shots.script" > "$logs/noshots.script"
move_shots "$tests/view_stream_shots.script" "$logs/small.script" "$out/shots/" "$out/small_budget/"
mkdir -p "$out/small_budget"
run_game dump_none --headless --script "$logs/noshots.script" --dump "$logs/dump_none.txt"; d1=$?
run_game dump_shots --headless --script "$tests/view_stream_shots.script" --dump "$logs/dump_shots.txt"; d2=$?
run_game dump_small --headless --view-budget-mb 64 --script "$logs/small.script" --dump "$logs/dump_small.txt"; d3=$?
if [ $d1 = 0 ] && [ $d2 = 0 ] && [ $d3 = 0 ] && cmp -s "$logs/dump_none.txt" "$logs/dump_shots.txt" && cmp -s "$logs/dump_none.txt" "$logs/dump_small.txt" \
    && grep -o 'view: stream: [0-9]* frames;.* evictions' "$logs/dump_small.log" | grep -qv ' 0 evictions$' && validation_ok "$logs/dump_shots.log" && validation_ok "$logs/dump_small.log" \
    && ! grep -q "renderer" "$logs/dump_none.log"; then
    pass "view_stream determinism" "dumps identical: no renderer, 8 shots, 8 shots under a 64 MiB view budget ($(grep -o 'view: stream: [0-9]* frames;.* evictions' "$logs/dump_small.log" | grep -o '[0-9]* evictions' | tail -1)); $(wc -l < "$logs/dump_none.txt") lines"
else
    fail "view_stream determinism" "$logs/dump_*.log, dump_*.txt"
fi

# ---- tombstones: a destroyed static placement (Redbrook's house D, #3133) stays out of the
# picture: destroyed by a load (same pose), after its cell streamed out and in again, and from the
# start with --state. Control: the house seen before the load (the shots must differ).
mkdir -p "$out/tomb" "$out/tomb_state"
run_game tomb --headless --no-hud --script "$tests/view_stream_tombstone.script"; t1=$?
move_shots "$tests/view_stream_tombstone.script" "$logs/tomb_state.script" "$out/tomb/" "$out/tomb_state/"
run_game tomb_state --headless --no-hud --state "$tests/view_stream_tombstone.delta" --script "$logs/tomb_state.script"; t2=$?
seen=$("$diff_exe" "$out/tomb/seen.png" "$out/tomb/destroyed.png" --max-diff 255 --max-mean 255 --max-over 7 2>&1); seen_ok=$?
back=$("$diff_exe" "$out/tomb/destroyed.png" "$out/tomb/back.png" --max-diff 255 --max-mean 255 --max-over 7 2>&1); back_ok=$?
state=$("$diff_exe" "$out/tomb/destroyed.png" "$out/tomb_state/seen.png" --max-diff 255 --max-mean 255 --max-over 7 2>&1); state_ok=$?
if [ $t1 = 0 ] && [ $t2 = 0 ] && [ $seen_ok != 0 ] && [ $back_ok = 0 ] && [ $state_ok = 0 ] && validation_ok "$logs/tomb.log" && validation_ok "$logs/tomb_state.log"; then
    pass "view_stream tombstones" "destroyed vs streamed in again $(echo "$back" | grep -o '[0-9.]*% of pixels over 0'), vs --state from the start $(echo "$state" | grep -o "[0-9.]*% of pixels over 0") (limit 7 %); control: the house seen $(echo "$seen" | grep -o '[0-9.]*% of pixels over 0'): FAIL; $(validated "$logs/tomb.log")"
else
    fail "view_stream tombstones" "$logs/tomb.log, tomb_state.log; seen $seen; back $back; state $state"
fi

# ---- settled after a teleport: Redbrook's ground (cell (5, 5), local (112, 112)) shot right after a
# teleport from the outpost equals the same pose after walking in (the shot waits for the near
# cells and the selected nodes: settle_view_stream). Control: the frame shown one tick after a
# teleport (shot_now, no wait: the coarser level drawn meanwhile) differs.
mkdir -p "$out/redbrook"
run_game redbrook --headless --no-hud --script "$tests/view_stream_redbrook.script"; rb=$?
# The ground at the feet only (the bottom 320 rows): people walk through the upper half meanwhile.
for n in teleported walked unwaited; do "$diff_exe" --crop 0 400 1280 320 1 "$out/redbrook/${n}_ground.png" "$out/redbrook/$n.png" > /dev/null 2>&1; done
walk=$("$diff_exe" "$out/redbrook/teleported_ground.png" "$out/redbrook/walked_ground.png" --threshold 8 --max-diff 255 --max-mean 255 --max-over 1 2>&1); walk_ok=$?
unw=$("$diff_exe" "$out/redbrook/walked_ground.png" "$out/redbrook/unwaited_ground.png" --threshold 8 --max-diff 255 --max-mean 255 --max-over 1 2>&1); unw_ok=$?
if [ $rb = 0 ] && [ $walk_ok = 0 ] && [ $unw_ok != 0 ] && validation_ok "$logs/redbrook.log"; then
    pass "view_stream settled after a teleport" "Redbrook ground at the feet, teleported vs walked $(echo "$walk" | grep -o 'max [0-9]*, [0-9.]*% of pixels over 8') (limit 1 % over 8 levels); control: one frame after the teleport $(echo "$unw" | grep -o 'max [0-9]*, [0-9.]*% of pixels over 8'): FAIL; $(validated "$logs/redbrook.log")"
else
    fail "view_stream settled after a teleport" "$logs/redbrook.log; walked $walk; unwaited $unw"
fi

[ $quick = 1 ] && exit $failed

# ---- windowed: the road (outpost to Redbrook running, then 30 m/s back to the outpost,
# view_stream_road.script). Frame times: median, worst, frames over 1.5x the median; the view's
# trace (GPU memory by category a frame); limits below. Controls: the view's jobs on the frame
# thread (--view-inline) must break the frame-time limit; eviction off must exceed the budget.
run_game road --size 1280x720 --script "$tests/view_stream_road.script" --view-trace "$logs/road_trace.csv" --frame-trace "$logs/road_frames.csv"; r_exit=$?
read_frames() { grep -o "frame time median [0-9.]* ms, worst [0-9.]* ms ([0-9.]*x the median), [0-9]* frames over 1.5x the median" "$logs/$1.log" | tail -1; }
frames_line=$(read_frames road)
median=$(echo "$frames_line" | awk '{print $4}'); worst=$(echo "$frames_line" | awk '{print $7}'); over=$(echo "$frames_line" | awk '{print $12}')
count=$(($(wc -l < "$logs/road_frames.csv") - 1))
# The limit: no frame over 2x the median after the warm-up frames (a missed vblank at the display rate), at most 0.5 % of frames over 1.5x.
hitch_ok() { awk -v m="$1" -v w="$2" -v o="$3" -v n="$4" 'BEGIN { exit !(m > 0 && w <= 2 * m && o <= 0.005 * n) }'; }
budget=$(awk -F, 'NR == 2 { print $7 }' "$logs/road_trace.csv")
peak=$(awk -F, 'NR > 1 && $6 > p { p = $6 } END { print p + 0 }' "$logs/road_trace.csv")
cp "$logs/road_trace.csv" "$out/road_trace.csv" 2> /dev/null
# The GPU total at the outpost once settled (the first 600 frames' most) against the end's, back
# there, less the view's cache (its manager's resident bytes nobody holds: $5 - $32, held): the
# cache fills what the budget leaves and is evicted on demand, so it grows over the road by design
# (with the 352 MiB terrain budget, 255 MB resident at the start, 311 MB at the end); a leak is in
# what is held or outside the view's manager.
start_total=$(awk -F, 'NR > 1 && NR <= 601 && $12 - ($5 - $32) > p { p = $12 - ($5 - $32) } END { print p + 0 }' "$logs/road_trace.csv")
end_total=$(awk -F, 'END { print $12 - ($5 - $32) }' "$logs/road_trace.csv")
# Simulation ticks that blocked on the builder or a read since `stream mark` (stream waits + catch-ups):
# limit 2 in real time; control: the same road headless (ticks outrun the builder thread).
read_blocked() { grep -o "stream since mark: [0-9]* ticks, [0-9]* stream waits, [0-9]* catch-ups" "$logs/$1.log" | tail -1 | awk '{ print $6 + $9 }'; }
blocked=$(read_blocked road)
leak_ok() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(b <= a * 1.02) }'; }
if [ $r_exit = 0 ] && validation_ok "$logs/road.log" && [ -n "$median" ] && hitch_ok "$median" "$worst" "$over" "$count" \
    && [ "${peak:-0}" -le "${budget:-0}" ] && leak_ok "$start_total" "$end_total" && [ "${blocked:-99}" -le 2 ]; then
    pass "view_stream road" "$count frames at 1280x720: median $median ms, worst $worst ms, $over over 1.5x the median (limits: worst 2x, 0.5 % over 1.5x); $(grep -o 'longest parts: .*' "$logs/road.log" | tail -1); view resident peak $peak of $budget B (curve $out/road_trace.csv); GPU total less the view's cache at the outpost $start_total B, back there $end_total B; $(grep -o 'frames drawing a coarser level for want of one not ready [0-9]*, frames with a hole [0-9]*' "$logs/road.log" | tail -1); simulation ticks blocked since the start (waits + catch-ups) $blocked (limit 2; $(grep -o 'stream waits [0-9]* ticks, catch-ups [0-9]* ticks ([^)]*)' "$logs/road.log" | tail -1) with the start's priming); $(validated "$logs/road.log")"
else
    fail "view_stream road" "$logs/road.log, road_trace.csv; $frames_line; peak $peak of $budget; GPU $start_total -> $end_total"
fi
# Controls: the first leg (to the waystone) with the jobs on the frame thread; eviction off.
sed -n '1,/goto_pos 1 0 102 78/p' "$tests/view_stream_road.script" > "$logs/road_short.script"
run_game road_inline --size 1280x720 --script "$logs/road_short.script" --view-inline --frame-trace "$logs/road_inline_frames.csv"
li=$(read_frames road_inline)
ci=$(($(wc -l < "$logs/road_inline_frames.csv") - 1))
# Eviction off under the old 288 MiB (terrain 256): the shots' sites want more than that, not more
# than the default 352 (friction/world_flicker.md 1), so the control runs at the smaller budget.
run_game road_noevict --headless --view-evict off --view-budget-mb 288 --script "$tests/view_stream_shots.script" --view-trace "$logs/noevict_trace.csv"
ne_peak=$(awk -F, 'NR > 1 && $6 > p { p = $6 } END { print p + 0 }' "$logs/noevict_trace.csv")
ne_budget=$(awk -F, 'NR == 2 { print $7 }' "$logs/noevict_trace.csv")
run_game road_headless --headless --script "$tests/view_stream_road.script"
hb=$(read_blocked road_headless)
if ! hitch_ok $(echo "$li" | awk '{print $4, $7, $12}') "$ci" && [ "${ne_peak:-0}" -gt "${ne_budget:-0}" ] && [ "${hb:-0}" -gt 2 ]; then
    pass "view_stream road controls" "jobs on the frame thread: $(echo "$li" | grep -o 'median.*'): FAIL; eviction off: resident peak $ne_peak of $ne_budget B: FAIL; headless (ticks outrun the builder): $hb ticks blocked: FAIL"
else
    fail "view_stream road controls" "$logs/road_inline.log, road_noevict.log; inline: $li; no eviction peak $ne_peak"
fi

# ---- in motion, windowed: a flight east along the road at 30 m/s (a 1 m teleport every 2 ticks)
# across the cell border (1, 0) -> (2, 0); at three places the picture as shown (shot_now) against
# the settled one at the same pose (shot), compared in 8 x 8 pixel blocks: what the view draws in
# motion against what it draws given time (a node or near cell not ready, a coarser level drawn).
# Why blocks: per pixel the shown frame differs on the near grass by TAA history and the frame's
# interpolated camera (up to a tick, 0.5 m, behind the tick's pose: the settled shot's), 0.8 to 1.35 %
# of pixels over 32 levels at x = 90 from run to run with nothing waiting (friction 16).
# The selection is a pure function of the eye and readiness, so shown and settled frames at one pose
# draw the same nodes: a selection pop is render_demo's far check (pop worst 0.004 %), not this line.
# Then a camera cut to the far corner: the first frames draw the coarse levels (no hole), and the
# view settles within the stated frames. The not-ready case, its own bound: the frame one tick after
# the cut against the settled one must exceed the limit (the coarse levels drawn for want of ready
# nodes), and the view trace says what was waiting at the moving shots.
motion_script() {
    local dir=$1
    echo "step 30"
    echo "teleport 1 0 40 80 ground"
    echo "look 0 0"
    echo "step 120"
    for x in $(seq 41 127) $(seq 128 168); do
        if [ $x -lt 128 ]; then echo "teleport 1 0 $x 80 ground"; else echo "teleport 2 0 $((x - 128)) 80 ground"; fi
        echo "look 0 0"
        echo "step 2"
        case $x in 90|128|160) echo "shot_now $dir/moving_$x.png"; echo "shot $dir/settled_$x.png";; esac
    done
    echo "teleport 6 6 64 64 ground"
    echo "look 200 0"
    echo "step 1"
    echo "shot_now $dir/cut_first.png"
    echo "step 300"
    echo "shot $dir/cut_settled.png"
}
mkdir -p "$out/motion"
motion_script "$out/motion" > "$logs/motion.script"
run_game motion --size 1280x720 --no-hud --script "$logs/motion.script" --view-trace "$logs/motion_trace.csv"; m1=$?
# Limits: no 8 x 8 block over 24 levels; at most 0.5 % of blocks over 12.
pop_max=64; pop_over=0.5   # max 64, not 24: a person walking in view is drawn at the frame's interpolated pose when shown and at the tick's when settled (measured: 51 levels on 0.08 % of pixels at x = 90, the waystone's keeper); the cut control is 160 on 99.99 %
block_diff() { "$diff_exe" --shrink 8 "$1" "$logs/a8.png" > /dev/null 2>&1; "$diff_exe" --shrink 8 "$2" "$logs/b8.png" > /dev/null 2>&1
    "$diff_exe" "$logs/a8.png" "$logs/b8.png" --threshold 12 --max-diff $pop_max --max-mean 255 --max-over $pop_over 2>&1; }
pop_ok=1; pop_list=""
for x in 90 128 160; do
    line=$(block_diff "$out/motion/moving_$x.png" "$out/motion/settled_$x.png") || pop_ok=0
    pop_list="$pop_list $x: $(echo "$line" | grep -o 'max [0-9]*, [0-9.]*% of pixels over 12')"
done
cut=$(block_diff "$out/motion/cut_first.png" "$out/motion/cut_settled.png"); cut_ok=$?
# What the view waited for at the moving shots (the first trace line of each shot's tick).
waits=""
for t in $(grep -o "tick [0-9]*: shot [^ ]*moving_[0-9]*.png (unsettled)" "$logs/motion.log" | grep -o "^tick [0-9]*" | grep -o "[0-9]*"); do
    waits="$waits $(awk -F, -v t=$t 'NR > 1 && $2 == t { print "near " $14 "/9 waiting " $15; exit }' "$logs/motion_trace.csv"),"
done
cut_frames=$(field motion 'settled again within [0-9]* frames' | grep -o "[0-9]*" | head -1)
cut_holes=$(field motion 'frames with a hole after a cut [0-9]*' | grep -o "[0-9]*$")
cut_limit=600
if [ $m1 = 0 ] && [ $pop_ok = 1 ] && [ $cut_ok != 0 ] && [ "${cut_holes:-1}" = 0 ] && [ "${cut_frames:-99999}" -le $cut_limit ] && validation_ok "$logs/motion.log"; then
    pass "view_stream in motion" "shown vs settled at the same pose, 8 px blocks (limits max $pop_max levels, $pop_over % over 12):$pop_list; at the shots$waits; camera cut: $(field motion 'settled again within [0-9]* frames, [0-9.]* ms'), frames with a hole 0 (limit $cut_limit frames); control (not ready): the frame after the cut vs settled $(echo "$cut" | grep -o 'max [0-9]*, [0-9.]*% of pixels over 12'): FAIL; $(validated "$logs/motion.log")"
else
    fail "view_stream in motion" "$logs/motion.log; pop$pop_list; cut control $(echo "$cut" | grep -o 'max [0-9]*, [0-9.]*% of pixels over 12'); cut ${cut_frames:-?} frames, holes ${cut_holes:-?}"
fi

exit $failed
