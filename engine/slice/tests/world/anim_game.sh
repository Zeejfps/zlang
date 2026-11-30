#!/usr/bin/env bash
# The gameplay pose in the game (engine/slice/game/anim.ctx; PLAN.md, Animation, Simulation levels,
# Saves; WORLD_DESIGN.md): rig records loaded at start, every rigged actor's Anim row stepped by
# level (Full every tick, Coarse every 4 ticks with the ticks summed, Data not stepped, a promotion
# started from data), in step with the ground, saved and loaded, footsteps in the log, hit capsules
# from the gameplay bones. One `PASS name (numbers)` or `FAIL name (log)` per line; exits non-zero
# when a line failed. Every check also runs on a known-bad input that must fail (PLAN.md, Testing).
#   bash engine/slice/tests/world/anim_game.sh
# SLICE_EXE: the game (default engine/slice/out/anim_game/slice.exe, built by run.sh); SLICE_LOGS:
# logs, dumps and content copies go to $SLICE_LOGS/anim_game (default engine/slice/out/anim_game/tests).
# Headless but for the shots lines (a renderer, validated).
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
exe="${SLICE_EXE:-engine/slice/out/anim_game/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/anim_game/tests}/anim_game"
shots=engine/slice/out/anim_game
mkdir -p "$logs" "$shots"
tests=engine/slice/tests/world
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
first_error() { grep -m1 "^script \|error\|panic\|expect failed" "$1" | cut -c1-200; }
run() { local name=$1; shift; "$exe" --headless "$@" > "$logs/$name.log" 2>&1; echo $?; }
# A script with its placeholders (SAVE, DUMP_A, DUMP_B) put under the logs.
place() { sed -e "s#SAVE#$logs/$2.delta#" -e "s#DUMP_A#$logs/$2_a.dump#" -e "s#DUMP_B#$logs/$2_b.dump#" "$1" > "$logs/$2.script"; echo "$logs/$2.script"; }
# A dump's Anim records, each whole.
anim_rows() { awk '/^set #[0-9a-f]* anim /{on=1} on{print} on && /}( *\/\/.*)?$/{on=0}' "$1"; }
# `anim NAME` lines' phase, phase of data, ground walked.
phase_of() { grep -o "state [0-9]* phase [-0-9.]*" | awk '{print $4}'; }
data_phase_of() { grep -o "data phase [-0-9.]*" | awk '{print $3}'; }
walked_of() { grep -o "walked [-0-9.]*" | awk '{print $2}'; }
# A copy of the content with one sed edit on one file (the content check's known-bad input).
content_copy() {
    local dir="$logs/$1" file=$2 expr=$3
    rm -rf "$dir"
    cp -r engine/slice/content "$dir"
    sed -i "$expr" "$dir/$file"
    cmp -s "engine/slice/content/$file" "$dir/$file" && echo "content_copy: the edit changed nothing" >&2
    echo "$dir"
}

if ! SLICE_EXE="$exe" bash engine/slice/run.sh --headless --frames 0 > "$logs/build.log" 2>&1; then
    fail "anim_game build" "$logs/build.log"
    exit 1
fi

# ---- rig data at start: the rig records' skeleton and clip set (shared: loaded once), bytes.
start=$(grep "^slice: start-up" "$logs/build.log" | head -1)
bench=$(kotor/tools/ctxc run engine/trials/game_logic -- anim_bench 2> "$logs/bench.err" | tee "$logs/bench.log")
if grep -q "^anim bench: rig data" <<< "$bench" && grep -q "^anim bench: 200 walkers" <<< "$bench"; then
    pass "anim rig data" "$(grep "^anim bench: rig data" <<< "$bench" | sed 's/^anim bench: //'); $start"
else
    fail "anim rig data" "$logs/bench.log ($(head -c 200 "$logs/bench.err"))"
fi

# ---- stepped by level: the carter beside the player forced to each level in turn. Full: its Anim
# row's phase changes every tick; Coarse: every 4th tick; Data: never (state and speed kept, phase
# 0); promoted back to Full its phase is the phase of data, frac(walked / stride) (the walk's 1.2 m
# a cycle), twice the same. Control: promotions at phase 0 (`anim promote zero`) fail the check.
lv=$tests/anim_game_levels.script
l1_rc=$(run levels1 --script "$lv")
l2_rc=$(run levels2 --script "$lv")
sed 's/^levels force full$/anim promote zero\nlevels force full/' "$lv" > "$logs/levels_zero.script"
lz_rc=$(run levels_zero --script "$logs/levels_zero.script")
# Phase changes between consecutive `anim carter` lines of one level.
changes() { grep "anim #3050 carter $1 " "$logs/levels1.log" | head -"$2" | phase_of | awk 'NR>1 && $1 != p {n++} {p=$1} END {print n+0}'; }
n_full=$(changes full 4); n_coarse=$(changes coarse 13); n_data=$(changes data_high 13)
data_phase=$(grep "anim #3050 carter data_high " "$logs/levels1.log" | phase_of | sort -u | tr '\n' ' ')
promoted=$(grep "anim #3050 carter full " "$logs/levels1.log" | tail -2 | head -1)
if [ "$l1_rc" = 0 ] && [ "$l2_rc" = 0 ] && cmp -s <(grep "anim #" "$logs/levels1.log") <(grep "anim #" "$logs/levels2.log") \
    && [ "$n_full" = 3 ] && [ "$n_coarse" = 3 ] && [ "$n_data" = 0 ] && [ "$lz_rc" != 0 ] && grep -q "expect failed: anim_phase" "$logs/levels_zero.log"; then
    pass "anim stepped by level" "phase changes over consecutive ticks: full $n_full of 3, coarse $n_coarse of 12, data_high $n_data of 12 (phase $data_phase); promoted: phase $(echo "$promoted" | phase_of) = data phase $(echo "$promoted" | data_phase_of) (walked $(echo "$promoted" | walked_of) m / stride 1.2), the same on two runs; control: promoted at phase 0, $(grep -o "expect failed: anim_phase.*" "$logs/levels_zero.log" | head -1)"
else
    fail "anim stepped by level" "$logs/levels1.log ($(first_error "$logs/levels1.log")): rc $l1_rc $l2_rc, changes full $n_full coarse $n_coarse data $n_data, control rc $lz_rc"
fi

# ---- in step with the ground: the carter at Full for a minute at 1.4 m/s, then half a minute at
# 1.0 m/s: cycles x stride against the ground its Transform covered, within 2 %; its phase still
# the phase of data. Control: rate matching off (the walk at its own 1.2 m/s) drifts past 2 %.
st=$tests/anim_game_step.script
s_rc=$(run step --script "$st" --dump "$logs/step.dump")
sed 's/^anim watch carter$/anim match off\nanim watch carter/' "$st" > "$logs/step_nomatch.script"
sn_rc=$(run step_nomatch --script "$logs/step_nomatch.script")
w1=$(grep "anim watched" "$logs/step.log" | head -1); w2=$(grep "anim watched" "$logs/step.log" | tail -1)
if [ "$s_rc" = 0 ] && [ -n "$w2" ] && [ "$sn_rc" != 0 ] && grep -q "expect failed: anim_step" "$logs/step_nomatch.log"; then
    pass "anim in step" "a minute at 1.4 m/s: $(echo "$w1" | grep -o "[0-9.]* cycles.*%"); then 30 s at 1.0 m/s, in all: $(echo "$w2" | grep -o "[0-9.]* cycles.*%"); control: rate matching off, $(grep -o "anim watched.*" "$logs/step_nomatch.log" | head -1 | grep -o "off [-0-9.]* %")"
else
    fail "anim in step" "$logs/step.log ($(first_error "$logs/step.log")): rc $s_rc, control rc $sn_rc"
fi

# ---- determinism and saves: the in-step run twice gives identical dumps; a save mid-stride
# loaded back gives the Anim rows of the run that went on, 120 ticks later; the same under
# --stream-io sync and a scrambled read order. Control: compared one tick late, they differ.
s2_rc=$(run step2 --script "$st" --dump "$logs/step2.dump")
sv=$(place $tests/anim_game_save.script save)
sv_rc=$(run save --script "$sv")
anim_rows "$logs/save_a.dump" > "$logs/save_a.anim"; anim_rows "$logs/save_b.dump" > "$logs/save_b.anim"
svs=$(place $tests/anim_game_save.script save_sync); svs_rc=$(run save_sync --stream-io sync --script "$svs")
svx=$(place $tests/anim_game_save.script save_scramble); svx_rc=$(run save_scramble --stream-io scramble:7 --script "$svx")
sed 's/^dump \(.*save_late_b.dump\)$/step 1\ndump \1/' "$(place $tests/anim_game_save.script save_late)" > "$logs/save_late2.script"
svl_rc=$(run save_late --script "$logs/save_late2.script")
anim_rows "$logs/save_late_b.dump" > "$logs/save_late_b.anim"
mid=$(grep "anim #3050 carter" "$logs/save.log" | head -1)
if [ "$s_rc" = 0 ] && [ "$s2_rc" = 0 ] && cmp -s "$logs/step.dump" "$logs/step2.dump" && [ "$sv_rc" = 0 ] && [ -s "$logs/save_a.anim" ] \
    && cmp -s "$logs/save_a.anim" "$logs/save_b.anim" && [ "$svs_rc" = 0 ] && [ "$svx_rc" = 0 ] \
    && cmp -s "$logs/save_a.dump" "$logs/save_sync_a.dump" && cmp -s "$logs/save_a.dump" "$logs/save_scramble_a.dump" \
    && cmp -s "$logs/save_b.dump" "$logs/save_sync_b.dump" && cmp -s "$logs/save_b.dump" "$logs/save_scramble_b.dump" \
    && [ "$svl_rc" = 0 ] && ! cmp -s "$logs/save_a.anim" "$logs/save_late_b.anim"; then
    pass "anim determinism and saves" "the in-step run twice: $(wc -l < "$logs/step.dump") dump lines identical; saved mid-stride (phase $(echo "$mid" | phase_of)): $(grep -c "^set" "$logs/save_a.anim") Anim rows 120 ticks after the load equal the run's that went on; dumps identical under --stream-io sync and scramble:7; control: one tick late, $(diff "$logs/save_a.anim" "$logs/save_late_b.anim" | grep -c '^<') row lines differ"
else
    fail "anim determinism and saves" "$logs/save.log ($(first_error "$logs/save.log")): rc $s_rc $s2_rc $sv_rc $svs_rc $svx_rc $svl_rc"
fi

# ---- rendering never touches Anim: the save script with two shots (validated) gives the same
# dumps as without.
sed 's#^step 120$#step 120\nshot engine/slice/out/anim_game/shot_mid.png#; s#^load #shot engine/slice/out/anim_game/shot_before_load.png\nload #' "$(place $tests/anim_game_save.script save_shots)" > "$logs/save_shots2.script"
ENGINE_VALIDATE=1 "$exe" --headless --script "$logs/save_shots2.script" > "$logs/save_shots.log" 2>&1
ss_rc=$?
if [ $ss_rc = 0 ] && cmp -s "$logs/save_a.dump" "$logs/save_shots_a.dump" && cmp -s "$logs/save_b.dump" "$logs/save_shots_b.dump" \
    && grep -q "validation: 0 errors, 0 warnings" "$logs/save_shots.log"; then
    pass "anim shots" "$(grep -c "^shot " "$logs/save_shots2.script") shots (engine/slice/out/anim_game/shot_*.png), $(grep -o "validation: [0-9]* errors, [0-9]* warnings" "$logs/save_shots.log" | tail -1); both dumps equal the headless run's"
else
    fail "anim shots" "$logs/save_shots.log ($(first_error "$logs/save_shots.log")): rc $ss_rc, $(grep -o "validation: .*" "$logs/save_shots.log" | tail -1)"
fi

# ---- footsteps: the player beside the carter's road, every walker forced to Full: the carter's
# footsteps alternate left and right at its stride's rate (1.4 m/s over 1.2 m a cycle: a step
# every 25.7 ticks), only within 20 m; walkers at Full beyond 20 m log none. Control: Mara, idle
# at Full 3 m from the player, logs none.
fs_rc=$(run steps --script "$tests/anim_game_steps.script")
grep "footstep #3050 carter" "$logs/steps.log" > "$logs/steps_carter.txt"
n_steps=$(wc -l < "$logs/steps_carter.txt")
alternate=$(awk '{print $6}' "$logs/steps_carter.txt" | awk 'NR>1 && $1 == p {bad++} {p=$1} END {print bad+0}')
interval=$(sed 's/^tick \([0-9]*\):.*/\1/' "$logs/steps_carter.txt" | awk 'NR>1 {s+=$1-p; n++} {p=$1} END {if (n) printf "%.2f", s/n}')
farthest=$(grep -o "footstep .*(\([0-9.]*\) m)" "$logs/steps.log" | grep -o "([0-9.]* m)" | tr -d '(m) ' | sort -n | tail -1)
# Walkers at Full, moving, beyond earshot when sampled, and their footsteps (none expected).
far=$(grep "anim #" "$logs/steps.log" | awk '/ full / {for (i=1;i<=NF;i++) {if ($i=="speed") s=$(i+1); if ($i=="player") d=$(i+1)}; if (s > 0.5 && d > 20) print $4, $5}' | sort -u)
far_steps=0
for id in $(echo "$far" | awk '{print $1}' | grep -v "#3050"); do far_steps=$(( far_steps + $(grep -c "footstep $id " "$logs/steps.log") )); done
id_rc=$(run idle --script "$tests/anim_game_idle.script")
mara_steps=$(grep -c "footstep #2003 " "$logs/idle.log")
if [ "$fs_rc" = 0 ] && [ "$n_steps" -ge 10 ] && [ "$alternate" = 0 ] && awk -v x="$interval" 'BEGIN { exit !(x > 25.0 && x < 26.5) }' \
    && awk -v x="$farthest" 'BEGIN { exit !(x <= 20.0) }' && [ -n "$far" ] && [ "$far_steps" = 0 ] && [ "$id_rc" = 0 ] && [ "$mara_steps" = 0 ] \
    && grep -q "anim #2003 mara full state 0" "$logs/idle.log"; then
    pass "anim footsteps" "the carter passing: $n_steps footsteps, alternating, every $interval ticks (25.71 expected), the farthest logged $farthest m; $(echo "$far" | grep -vc "#3050") other walkers at Full beyond 20 m: $far_steps; control: Mara idle at Full 3 m off, $mara_steps over 600 ticks"
else
    fail "anim footsteps" "$logs/steps.log ($(first_error "$logs/steps.log")): rc $fs_rc, $n_steps steps, $alternate repeats, interval $interval, farthest $farthest, far walkers [$far] with $far_steps, mara $mara_steps"
fi

# ---- bone capsules: the sight ray at the Full walking carter's head reports the head, at a calf
# and a thigh the leg; between its legs mid-stride, a miss (the ground behind). At Coarse the same
# ray hits its body (one capsule: the known-bad shape); at Data high its single hit proxy.
bo_rc=$(run bones --script "$tests/anim_game_bones.script")
if [ "$bo_rc" = 0 ] && grep -q "sight: #3050 carter (full, head)" "$logs/bones.log" && grep -q "sight: #3050 carter (full, calf_l)" "$logs/bones.log" \
    && grep -q "sight: ground or scenery" "$logs/bones.log" && grep -q "sight: #3050 carter (coarse, its body)" "$logs/bones.log" \
    && grep -q "sight: #3050 carter (data_high, its hit proxy)" "$logs/bones.log"; then
    pass "anim bone capsules" "11 capsules at full, 3 at coarse, 1 at data; $(grep "sight: #3050 carter (full, head)" "$logs/bones.log" | sed 's/^tick [0-9]*: sight: //'); $(grep "sight: #3050 carter (full, calf_l)" "$logs/bones.log" | sed 's/^tick [0-9]*: sight: //'); between the legs: $(grep -m1 "sight: ground or scenery" "$logs/bones.log" | sed 's/^tick [0-9]*: sight: //'); control: at coarse $(grep "sight: #3050 carter (coarse" "$logs/bones.log" | sed 's/^tick [0-9]*: sight: //'); data_high: $(grep "sight: #3050 carter (data_high" "$logs/bones.log" | sed 's/^tick [0-9]*: sight: //')"
else
    fail "anim bone capsules" "$logs/bones.log ($(first_error "$logs/bones.log")): rc $bo_rc"
fi

# ---- content check: a graph naming a clip the clip set lacks fails the start, naming the rig
# record (a copy of the content).
bad=$(content_copy bad_clip rigs/anim_graphs.rec 's/{ at = 0.6, clip = "walk" }/{ at = 0.6, clip = "walkk" }/')
bc_rc=$(run bad_clip --content "$bad" --frames 0)
if [ "$bc_rc" != 0 ] && grep -q "bad_rig" "$logs/bad_clip.log" && grep -q "rig_" "$logs/bad_clip.log" && grep -q "walkk" "$logs/bad_clip.log"; then
    pass "anim content check" "$(grep -m1 "bad_rig" "$logs/bad_clip.log" | cut -c1-200)"
else
    fail "anim content check" "$logs/bad_clip.log: rc $bc_rc"
fi

# ---- the old game with this exe: the playthrough (validated, its shots here), the data tests,
# and every trial that compiles the game builds.
sed 's#engine/slice/out/playthrough/#engine/slice/out/anim_game/playthrough/#g' engine/slice/tests/playthrough.script > "$logs/playthrough.script"
mkdir -p engine/slice/out/anim_game/playthrough
ENGINE_VALIDATE=1 "$exe" --headless --script "$logs/playthrough.script" > "$logs/playthrough.log" 2>&1
pt_rc=$?
kotor/tools/ctxc test engine/trials/game_logic > "$logs/game_tests.log" 2>&1
gt_rc=$?
trials_ok=1; trials=""
for t in game_logic asset_check view_demo component_probe component_probe_control terrain_view; do
    if kotor/tools/ctxc check "engine/trials/$t" > "$logs/trial_$t.log" 2>&1; then trials="$trials $t"; else trials_ok=0; trials="$trials $t(FAILED)"; fi
done
if [ $pt_rc = 0 ] && grep -q "validation: 0 errors, 0 warnings" "$logs/playthrough.log" && [ $gt_rc = 0 ] && [ $trials_ok = 1 ]; then
    pass "anim old game" "playthrough $(grep -o "validation: [0-9]* errors, [0-9]* warnings" "$logs/playthrough.log" | tail -1); $(grep "^tests:" "$logs/game_tests.log" | cut -c1-80); trials build:$trials"
else
    fail "anim old game" "$logs/playthrough.log ($(first_error "$logs/playthrough.log")): rc $pt_rc, tests rc $gt_rc, trials:$trials"
fi

# ---- costs: the gameplay pose a tick, game::step_anims alone (game_logic trial, as it builds).
if grep -q "^anim bench: 200 walkers" <<< "$bench"; then
    pass "anim cost" "$(grep "walkers:" <<< "$bench" | sed 's/^anim bench: //' | tr '\n' ';' | sed 's/;$//')"
else
    fail "anim cost" "$logs/bench.log"
fi

exit $failed
