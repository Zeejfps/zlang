#!/usr/bin/env bash
# The UI's motion (engine/slice/ui/README.md, Look): short headless runs at 1920x1080 from the spot
# (the start, `near mara 2`; tests/state_start.delta), validated, no walks. `shot_now` draws a frame
# now with motion on (ticks drive the UI's time, so it is deterministic); `shot` is settled, motion
# off. Each mid-flight frame is measured against the settled shot at the same tick by
# tests/ui/measure (a panel's row and column profiles: how far it is moved, how much it is
# scaled, how faint it is):
#   - the toast slides down and fades in (sampled from its row's ticks): moved up, fainter;
#   - the dialogue opens (a kept tween): moved down, fainter;
#   - the quest-complete banner grows in past its size (sampled, back_out): smaller early, larger
#     later;
#   - a settled shot after those frames is pixel-identical to the same shot in a run without them.
# One `PASS name (numbers)` or `FAIL name (log)` per line; every line runs its known-bad control:
# the same measure of a late `shot_now`, when nothing moves any more, must fail; and a `shot_now`
# in place of the settled shot must differ from it.
#   SLICE_EXE=engine/slice/out/NAME/slice.exe SLICE_LOGS=engine/slice/out/NAME/tests bash engine/slice/tests/ui/motion.sh
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
exe="${SLICE_EXE:-engine/slice/out/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/tests}/ui_motion"
src=engine/slice/tests/ui
start=engine/slice/tests/state_start.delta
mkdir -p "$logs"
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }
validation_ok() { validated "$1" | grep -q "^validation: 0 errors, 0 warnings"; }
why() { grep -m1 "^script " "$1" || echo "no script line"; }

if ! SLICE_EXE="$exe" SLICE_LOGS="${SLICE_LOGS:-engine/slice/out/tests}" bash engine/slice/run.sh --headless --frames 1 > "$logs/build_run.log" 2> "$logs/build.log"; then
    if [ -f "$exe" ]; then echo "motion: the build failed ($logs/build.log): using the existing $exe"
    else fail "ui motion builds" "$logs/build.log"; exit 1; fi
fi
measure="$logs/ui_measure.exe"
if ! kotor/tools/ctxc exe "$src/measure" -o "$measure" > "$logs/measure_build.log" 2>&1; then
    fail "ui motion measure builds" "$logs/measure_build.log"; exit 1
fi

# script NAME KIND ARGS...: the motion script KIND (start, end) with its shots in $logs/NAME, as
# it is (all), with every shot but the last left out (bare), or with the last shot a shot_now
# (now); the exe validated, its log $logs/NAME.log; its exit code.
script() {
    local name=$1 kind=$2 form=$3; shift 3
    local dir="$logs/$name"; rm -rf "$dir"; mkdir -p "$dir"
    sed "s|OUT|$dir|" "$src/motion_$kind.script" > "$logs/$name.script"
    case $form in
        bare) grep -v "^shot" "$logs/$name.script" > "$logs/$name.tmp"; grep "^shot .*/final.png" "$logs/$name.script" >> "$logs/$name.tmp"; mv "$logs/$name.tmp" "$logs/$name.script" ;;
        now) sed -i "s|^shot \(.*\)/final.png|shot_now \1/final_now.png|" "$logs/$name.script" ;;
    esac
    ENGINE_VALIDATE=1 "$exe" --headless --size 1920x1080 "$@" --script "$logs/$name.script" > "$logs/$name.log" 2>&1; echo $?
}
# measured A B X0 Y0 X1 Y1: the measure's line, or "none" when it failed.
measured() { "$measure" "$@" 2>/dev/null || echo "none"; }
num() { echo "$1" | sed -n "s/.*$2 \([-0-9.]*\).*/\1/p"; }
# lt A B / gt A B: numeric comparisons of two decimals.
lt() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 < b + 0) }'; }
gt() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 > b + 0) }'; }

a=$(script start_all start all)
b=$(script start_bare start bare)
c=$(script start_now start now)
e=$(script end_all end all --state "$start")
f=$(script end_bare end bare --state "$start")
g=$(script end_now end now --state "$start")
runs_ok=1
for n in start_all start_bare start_now end_all end_bare end_now; do validation_ok "$logs/$n.log" || runs_ok=0; done
if [ "$a$b$c$e$f$g" != 000000 ] || [ $runs_ok = 0 ]; then
    fail "ui motion runs" "exits $a $b $c $e $f $g; $(validated "$logs/start_all.log"); $(why "$logs/start_all.log"); $(why "$logs/end_all.log")"
    exit 1
fi
S="$logs/start_all"; E="$logs/end_all"
# The windows (1920x1080 pixels): the toast's band, the dialogue's, the banner's.
toast_w="660 200 1260 400"; dialogue_w="300 600 1620 1075"; banner_w="560 120 1360 330"

# ---- the toast: tick 3, moved up and fainter than the settled shot at tick 3. Control: the late
# shot_now (tick 32) against the settled final shot: neither.
m=$(measured "$S/toast_rest.png" "$S/toast_mid.png" $toast_w)
k=$(measured "$logs/start_bare/final.png" "$logs/start_now/final_now.png" $toast_w)
if lt "$(num "$m" shift_y)" -3 && lt "$(num "$m" contrast)" 0.9 && ! { lt "$(num "$k" shift_y)" -3 && lt "$(num "$k" contrast)" 0.9; }; then
    pass "ui motion toast slide-in" "mid-flight against settled: $m; control, a late shot_now: $k: FAIL"
else
    fail "ui motion toast slide-in" "mid-flight: $m; control: $k"
fi

# ---- the dialogue: 5 ticks after its first frame, moved down and fainter. Control: the late
# shot_now.
m=$(measured "$S/dialogue_rest.png" "$S/dialogue_mid.png" $dialogue_w)
k=$(measured "$logs/start_bare/final.png" "$logs/start_now/final_now.png" $dialogue_w)
if gt "$(num "$m" shift_y)" 2 && lt "$(num "$m" contrast)" 0.95 && ! { gt "$(num "$k" shift_y)" 2 && lt "$(num "$k" contrast)" 0.95; }; then
    pass "ui motion dialogue opening" "mid-flight against settled: $m; control, a late shot_now: $k: FAIL"
else
    fail "ui motion dialogue opening" "mid-flight: $m; control: $k"
fi

# ---- the banner: early smaller, later past its size. Control: the late shot_now, its size.
m1=$(measured "$E/banner_early_rest.png" "$E/banner_early.png" $banner_w)
m2=$(measured "$E/banner_over_rest.png" "$E/banner_over.png" $banner_w)
k=$(measured "$logs/end_bare/final.png" "$logs/end_now/final_now.png" $banner_w)
if lt "$(num "$m1" scale_x)" 0.9 && gt "$(num "$m2" scale_x)" 1.01 && ! { lt "$(num "$k" scale_x)" 0.9 || gt "$(num "$k" scale_x)" 1.01; }; then
    pass "ui motion banner scale-in" "early: $m1; past its size: $m2; control, a late shot_now: $k: FAIL"
else
    fail "ui motion banner scale-in" "early: $m1; past its size: $m2; control: $k"
fi

# ---- a settled shot never depends on the frames before it: final.png after the mid-flight
# frames and settled shots, against the run without them, byte-identical PNGs, both scripts.
# Control: a shot_now in place of the settled final shot differs.
if cmp -s "$S/final.png" "$logs/start_bare/final.png" && cmp -s "$E/final.png" "$logs/end_bare/final.png" \
    && ! cmp -s "$logs/start_now/final_now.png" "$logs/start_bare/final.png" && ! cmp -s "$logs/end_now/final_now.png" "$logs/end_bare/final.png"; then
    pass "ui motion settled shots" "start and end: final.png after $(grep -c '^shot' "$logs/start_all.script") and $(grep -c '^shot' "$logs/end_all.script") shots byte-identical to the runs with the final shot alone; 6 runs $(validated "$logs/start_all.log"); control: a shot_now in its place differs: FAIL"
else
    fail "ui motion settled shots" "start equal $(cmp -s "$S/final.png" "$logs/start_bare/final.png" && echo yes || echo no), end equal $(cmp -s "$E/final.png" "$logs/end_bare/final.png" && echo yes || echo no)"
fi

exit $failed
