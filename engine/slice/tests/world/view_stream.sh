#!/usr/bin/env bash
# The view streams (engine/slice/view/README.md, Streaming; WORLD_DESIGN.md, Tests): the world drawn
# to the horizon from streamed render data, within the view's GPU budget, without hitches. One
# `PASS name (numbers)` or `FAIL name (log)` per line; exits non-zero when a line failed. Every run
# that draws is under the validation layer (0 errors, 0 warnings, or the line fails); every check
# runs its known-bad control, which must fail (PLAN.md, Testing).
#   bash engine/slice/tests/world/view_stream.sh [--quick]     (--quick: no windowed runs)
# SLICE_EXE (default engine/slice/out/view_stream/slice.exe, built by run.sh), SLICE_LOGS (default
# engine/slice/out/tests): logs in $SLICE_LOGS/view_stream; shots in engine/slice/out/view_stream/.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
out=engine/slice/out/view_stream
logs="${SLICE_LOGS:-engine/slice/out/tests}/view_stream"
game="${SLICE_EXE:-$out/slice.exe}"
tests=engine/slice/tests/world
quick=0; [ "${1:-}" = "--quick" ] && quick=1
mkdir -p "$out" "$logs"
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
run_game albedo --headless --no-hud --debug-view albedo --script "$logs/albedo.script"; a_exit=$?
run_game noskirts --headless --no-hud --debug-view albedo --view-skirts off --script "$logs/noskirts.script"; n_exit=$?
cracks=0; crack_list=""; control_cracks=0
for f in "$out/albedo"/*.png; do
    c=$("$rd" --measure-cracks "$f" 2>&1 | grep -o "[0-9]* crack pixels" | grep -o "^[0-9]*")
    nc=$("$rd" --measure-cracks "$out/noskirts/$(basename "$f")" 2>&1 | grep -o "[0-9]* crack pixels" | grep -o "^[0-9]*")
    cracks=$((cracks + ${c:-999999})); control_cracks=$((control_cracks + ${nc:-0}))
    crack_list="$crack_list ${c:-?}/${nc:-?}"
done
holes=$(field shots 'frames with a hole [0-9]*' | grep -o "[0-9]*$")
nshots=$(ls "$out/shots"/*.png 2>/dev/null | wc -l)
if [ $s_exit = 0 ] && [ $a_exit = 0 ] && [ $n_exit = 0 ] && [ "$nshots" -ge 8 ] && [ "${holes:-1}" = 0 ] && [ $cracks = 0 ] && [ $control_cracks -gt 0 ] \
    && validation_ok "$logs/shots.log" && validation_ok "$logs/albedo.log" && validation_ok "$logs/noskirts.log"; then
    pass "view_stream shots" "$nshots sites in $out/shots; frames with a hole 0; crack pixels (skirts on/off):$crack_list; control: no skirts $control_cracks crack pixels: FAIL; $(field shots 'skirts [0-9.]* m'); $(validated "$logs/shots.log")"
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
nf_ok=1; nf_list=""
for f in "$out/near"/*.png "$out/far"/*.png; do "$diff_exe" --shrink 40 "$f" "${f%.png}.s40.png" > /dev/null 2>&1; done
for f in "$out/near"/*_ground.png; do
    n=$(basename "$f" .png)
    line=$("$diff_exe" "$out/near/$n.s40.png" "$out/far/$n.s40.png" --max-diff 24 --max-mean 8 2>&1) || nf_ok=0
    nf_list="$nf_list $(basename "$f" .png): $(echo "$line" | grep -o 'mean [0-9.]*, max [0-9]*')"
done
swap=$("$diff_exe" "$out/near/waystone_ground.s40.png" "$out/far/crossroads_ground.s40.png" --max-diff 24 --max-mean 8 2>&1); swap_ok=$?
if [ $ne = 0 ] && [ $fe = 0 ] && [ $nf_ok = 1 ] && [ $swap_ok != 0 ] && validation_ok "$logs/near.log" && validation_ok "$logs/far.log"; then
    pass "view_stream near and far" "albedo in 40 px blocks, near vs far colour (limit max 24, mean 8 levels):$nf_list; control: two places' ground $(echo "$swap" | grep -o 'mean [0-9.]*, max [0-9]*'): FAIL; $(validated "$logs/far.log")"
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
    && grep -q "evictions" "$logs/dump_small.log" && validation_ok "$logs/dump_shots.log" && validation_ok "$logs/dump_small.log" \
    && ! grep -q "renderer" "$logs/dump_none.log"; then
    pass "view_stream determinism" "dumps identical: no renderer, 8 shots, 8 shots under a 64 MiB view budget ($(field dump_small '[0-9]* evictions')); $(wc -l < "$logs/dump_none.txt") lines"
else
    fail "view_stream determinism" "$logs/dump_*.log, dump_*.txt"
fi

# ---- tombstones: a destroyed static placement (the art review's house, #9407) stays out of the
# picture: destroyed by a load (same pose), after its cell streamed out and in again, and from the
# start with --state. Control: the house seen before the load (the shots must differ).
mkdir -p "$out/tomb" "$out/tomb_state"
run_game tomb --headless --no-hud --script "$tests/view_stream_tombstone.script"; t1=$?
move_shots "$tests/view_stream_tombstone.script" "$logs/tomb_state.script" "$out/tomb/" "$out/tomb_state/"
run_game tomb_state --headless --no-hud --state "$tests/view_stream_tombstone.delta" --script "$logs/tomb_state.script"; t2=$?
seen=$("$diff_exe" "$out/tomb/seen.png" "$out/tomb/destroyed.png" --max-over 0.5 2>&1); seen_ok=$?
back=$("$diff_exe" "$out/tomb/destroyed.png" "$out/tomb/back.png" --max-diff 255 --max-over 0.05 2>&1); back_ok=$?
state=$("$diff_exe" "$out/tomb/destroyed.png" "$out/tomb_state/seen.png" --max-diff 255 --max-over 0.05 2>&1); state_ok=$?
if [ $t1 = 0 ] && [ $t2 = 0 ] && [ $seen_ok != 0 ] && [ $back_ok = 0 ] && [ $state_ok = 0 ] && validation_ok "$logs/tomb.log" && validation_ok "$logs/tomb_state.log"; then
    pass "view_stream tombstones" "destroyed vs streamed in again $(echo "$back" | grep -o '[0-9.]*% of pixels over 0'), vs --state from the start $(echo "$state" | grep -o '[0-9.]*% of pixels over 0'); control: the house seen $(echo "$seen" | grep -o '[0-9.]*% of pixels over 0'): FAIL; $(validated "$logs/tomb.log")"
else
    fail "view_stream tombstones" "$logs/tomb.log, tomb_state.log; seen $seen; back $back; state $state"
fi

[ $quick = 1 ] && exit $failed

# ---- windowed: the road (outpost to Redbrook running, then 30 m/s back to the outpost,
# view_stream_road.script). Frame times: median, worst, frames over 1.5x the median; the view's
# trace (GPU memory by category a frame); limits below. Controls: the view's jobs on the frame
# thread (--view-inline) must break the frame-time limit; eviction off must exceed the budget.
run_game road --script "$tests/view_stream_road.script" --view-trace "$logs/road_trace.csv" --frame-trace "$logs/road_frames.csv"; r_exit=$?
read_frames() { grep -o "frame time median [0-9.]* ms, worst [0-9.]* ms ([0-9.]*x the median), [0-9]* frames over 1.5x the median" "$logs/$1.log" | tail -1; }
frames_line=$(read_frames road)
median=$(echo "$frames_line" | awk '{print $4}'); worst=$(echo "$frames_line" | awk '{print $7}'); over=$(echo "$frames_line" | awk '{print $11}')
count=$(($(wc -l < "$logs/road_frames.csv") - 1))
# The limit: no frame over 3x the median (a missed frame at 60 Hz is 2x), at most 0.5 % of frames over 1.5x.
hitch_ok() { awk -v m="$1" -v w="$2" -v o="$3" -v n="$4" 'BEGIN { exit !(m > 0 && w <= 3 * m && o <= 0.005 * n) }'; }
budget=$(awk -F, 'NR == 2 { print $7 }' "$logs/road_trace.csv")
peak=$(awk -F, 'NR > 1 && $5 > p { p = $5 } END { print p + 0 }' "$logs/road_trace.csv")
start_total=$(awk -F, 'NR == 2 { print $12 }' "$logs/road_trace.csv")
end_total=$(awk -F, 'END { print $12 }' "$logs/road_trace.csv")
leak_ok() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(b <= a * 1.02) }'; }
if [ $r_exit = 0 ] && validation_ok "$logs/road.log" && [ -n "$median" ] && hitch_ok "$median" "$worst" "$over" "$count" \
    && [ "${peak:-0}" -le "${budget:-0}" ] && leak_ok "$start_total" "$end_total"; then
    pass "view_stream road" "$count frames: median $median ms, worst $worst ms, $over over 1.5x the median (limits: worst 3x, 0.5 % over 1.5x); view resident peak $peak of $budget B; GPU total at the outpost $start_total B, back there $end_total B; $(validated "$logs/road.log")"
else
    fail "view_stream road" "$logs/road.log, road_trace.csv; $frames_line; peak $peak of $budget; GPU $start_total -> $end_total"
fi
# Controls: the first leg (to the waystone) with the jobs on the frame thread; eviction off.
sed -n '1,/goto_pos 1 0 102 78/p' "$tests/view_stream_road.script" > "$logs/road_short.script"
run_game road_inline --script "$logs/road_short.script" --view-inline --frame-trace "$logs/road_inline_frames.csv"
li=$(read_frames road_inline)
ci=$(($(wc -l < "$logs/road_inline_frames.csv") - 1))
run_game road_noevict --headless --view-evict off --script "$tests/view_stream_shots.script" --view-trace "$logs/noevict_trace.csv"
ne_peak=$(awk -F, 'NR > 1 && $5 > p { p = $5 } END { print p + 0 }' "$logs/noevict_trace.csv")
if ! hitch_ok $(echo "$li" | awk '{print $4, $7, $11}') "$ci" && [ "${ne_peak:-0}" -gt "${budget:-0}" ]; then
    pass "view_stream road controls" "jobs on the frame thread: $(echo "$li" | grep -o 'median.*'): FAIL; eviction off: resident peak $ne_peak of $budget B: FAIL"
else
    fail "view_stream road controls" "$logs/road_inline.log, road_noevict.log; inline: $li; no eviction peak $ne_peak"
fi

# ---- in motion, windowed: a flight east along the road at 30 m/s (a 1 m teleport every 2 ticks)
# across the cell border (1, 0) -> (2, 0); at three places the picture as shown (shot_now) against
# the settled one at the same pose (shot): the pop. Then a camera cut to the far corner: the first
# frames draw the coarse levels (no hole), and the view settles within the stated frames.
# Control: node meshes 4x coarser than their errors say (--view-node-stride 16) pop past the limit.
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
mkdir -p "$out/motion" "$out/motion_coarse"
motion_script "$out/motion" > "$logs/motion.script"
motion_script "$out/motion_coarse" > "$logs/motion_coarse.script"
run_game motion --no-hud --script "$logs/motion.script"; m1=$?
run_game motion_coarse --no-hud --view-node-stride 16 --script "$logs/motion_coarse.script"; m2=$?
pop_limit=0.5
pop_ok=1; pop_list=""; coarse_bad=0; coarse_list=""
for x in 90 128 160; do
    line=$("$diff_exe" "$out/motion/moving_$x.png" "$out/motion/settled_$x.png" --max-diff 255 --max-over $pop_limit 2>&1) || pop_ok=0
    pop_list="$pop_list $x: $(echo "$line" | grep -o '[0-9.]*% of pixels over 0')"
    cl=$("$diff_exe" "$out/motion_coarse/moving_$x.png" "$out/motion_coarse/settled_$x.png" --max-diff 255 --max-over $pop_limit 2>&1) || coarse_bad=$((coarse_bad + 1))
    coarse_list="$coarse_list $x: $(echo "$cl" | grep -o '[0-9.]*% of pixels over 0')"
done
cut_frames=$(field motion 'settled again within [0-9]* frames' | grep -o "[0-9]*" | head -1)
cut_holes=$(field motion 'frames with a hole after a cut [0-9]*' | grep -o "[0-9]*$")
cut_limit=600
if [ $m1 = 0 ] && [ $m2 = 0 ] && [ $pop_ok = 1 ] && [ $coarse_bad -ge 1 ] && [ "${cut_holes:-1}" = 0 ] && [ "${cut_frames:-99999}" -le $cut_limit ] \
    && validation_ok "$logs/motion.log" && validation_ok "$logs/motion_coarse.log"; then
    pass "view_stream in motion" "pop, shown vs settled at the same pose (limit $pop_limit % of pixels):$pop_list; camera cut: $(field motion 'settled again within [0-9]* frames, [0-9.]* ms'), frames with a hole 0 (limit $cut_limit frames); control: stride 16$coarse_list: FAIL; $(validated "$logs/motion.log")"
else
    fail "view_stream in motion" "$logs/motion.log, motion_coarse.log; pop$pop_list; coarse$coarse_list; cut ${cut_frames:-?} frames, holes ${cut_holes:-?}"
fi

exit $failed
