#!/usr/bin/env bash
# Settled shots are the same in every run (render_vk/PIPELINE.md, GI: the shot rule): the
# playthrough's seven shots on three runs, at --blas-budget 2048 and with --stream-io sync; two
# world shots far from the valley (Redbrook's square, the crossroads) on three runs; and the
# control: shots without the settle (--gi-settle 0) show what was drawn before them, so a sync
# and an async run must differ. Every run headless and validated.
#   bash engine/slice/tests/world/gi_det.sh
# Prints PASS name (numbers) or FAIL name (log) per line; exits 1 when a line failed. Uses the
# game at $SLICE_EXE (built by run.sh); image_diff and the shots go under $SLICE_LOGS/gi_det/.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
logs="${SLICE_LOGS:-engine/slice/out/tests}/gi_det"
out="$logs"
game="${SLICE_EXE:-engine/slice/out/slice.exe}"
diff_exe="$out/image_diff.exe"
mkdir -p "$out/shots" "$logs"
failed=0

pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }
validation_ok() { validated "$1" | grep -q "^validation: 0 errors, 0 warnings"; }

if ! kotor/tools/ctxc exe engine/trials/image_diff -o "$diff_exe" > "$logs/image_diff_build.log" 2>&1; then
    fail "gi_det build" "$logs/image_diff_build.log"
    exit 1
fi

# run NAME SCRIPT [ARGS]: the script with its shots under $out/shots/NAME/, validated.
run() {
    local name=$1 script=$2
    shift 2
    rm -rf "$out/shots/$name"
    sed -e "s#engine/slice/out/playthrough/#$out/shots/$name/#" -e "s#@SHOTS@#$out/shots/$name#" "$script" > "$logs/$name.script"
    ENGINE_VALIDATE=1 "$game" --headless --script "$logs/$name.script" "$@" > "$logs/$name.log" 2>&1 && validation_ok "$logs/$name.log"
}

# The bound settled game shots are held to (tests/run_all.sh has the same, with the reason): exact
# identity is the goal and is not reached: with the GPU free two runs differ by at most 19 levels
# on at most 0.27 % of pixels, most by nothing (friction/world_gi_det.md 5: the cause is open).
# Each line passes when no shot is over the bound, and prints how many differ at all.
settled_lim="--threshold 32 --max-mean 0.05 --max-diff 255 --max-over 0.02"

# same A B: every PNG of shots/A against shots/B. Sets same_n (compared), same_bad (differing at
# all), same_over (over the bound), same_worst ("max level / % of pixels" of the worst).
same() {
    same_n=0; same_bad=0; same_over=0; same_worst="0 / 0.000 %"
    local f line worst_pct=0
    for f in "$out/shots/$1"/*.png; do
        [ -f "$f" ] || continue
        same_n=$((same_n + 1))
        line=$("$diff_exe" "$f" "$out/shots/$2/$(basename "$f")" 2>&1 | tail -1)
        "$diff_exe" "$f" "$out/shots/$2/$(basename "$f")" $settled_lim > /dev/null 2>&1 || same_over=$((same_over + 1))
        if ! echo "$line" | grep -q ": PASS$"; then
            same_bad=$((same_bad + 1))
            local m p
            m=$(echo "${line%%(limits*}" | sed -nE 's/.*max ([0-9]+),.*/\1/p')
            p=$(echo "${line%%(limits*}" | sed -nE 's/.*, ([0-9.]+)% of pixels.*/\1/p')
            if awk -v a="${p:-100}" -v b="$worst_pct" 'BEGIN { exit !(a >= b) }'; then worst_pct=${p:-100}; same_worst="${m:-?} / ${p:-?} %"; fi
        fi
    done
}

# ---- the playthrough: three runs, the BLAS budget, synchronous reads
pt=engine/slice/tests/playthrough.script
ok=1
for k in 1 2 3; do run "play_$k" "$pt" || ok=0; done
run play_budget "$pt" --blas-budget 2048 || ok=0
run play_sync "$pt" --stream-io sync || ok=0
if [ $ok = 0 ]; then
    fail "playthrough runs" "$logs/play_*.log: a run failed or wasn't validated"
else
    for other in play_2 play_3 play_budget play_sync; do
        same play_1 "$other"
        name="shots within the bound: play_1 against $other"
        if [ "$same_n" -ge 7 ] && [ "$same_over" = 0 ]; then pass "$name" "$same_n shots, 0 over the bound (32 levels on 0.02 % of pixels); $same_bad differ at all, worst $same_worst; $(validated "$logs/$other.log")"
        else fail "$name" "$same_over of $same_n over the bound; $same_bad differ, worst $same_worst"; fi
    done
fi

# ---- far from the valley: Redbrook's square after a teleport, the crossroads
far="$logs/far.script"
cat > "$far" <<'EOF'
step 30
teleport 5 5 112 112 ground
look 225 -15
step 2
shot @SHOTS@/redbrook.png
teleport 3 2 36 2 ground
look 90 -10
step 2
shot @SHOTS@/crossroads.png
EOF
ok=1
for k in 1 2 3; do run "far_$k" "$far" || ok=0; done
if [ $ok = 0 ]; then
    fail "far shots runs" "$logs/far_*.log"
else
    bad=0; worst=""
    for k in 2 3; do same far_1 "far_$k"; [ "$same_over" = 0 ] && [ "$same_n" = 2 ] || bad=1; worst="$worst far_$k: $same_bad differ at all, worst $same_worst;"; done
    if [ $bad = 0 ]; then pass "far shots within the bound" "Redbrook and the crossroads, three runs, 0 over the bound;$worst"
    else fail "far shots within the bound" "$worst"; fi
fi

# ---- control: no settle (--gi-settle 0): a shot shows the running GI, which depends on the
# frames drawn before it; synchronous and asynchronous reads draw different numbers of them.
if run ctl_async "$pt" --gi-settle 0 && run ctl_sync "$pt" --gi-settle 0 --stream-io sync; then
    same ctl_async ctl_sync
    if [ "$same_over" -gt 0 ]; then pass "control: unsettled shots are over the bound" "$same_over of $same_n over it, worst $same_worst"
    else fail "control: unsettled shots are over the bound" "all $same_n within it: the bound can't see an unsettled shot"; fi
else
    fail "control runs" "$logs/ctl_*.log"
fi

exit $failed
