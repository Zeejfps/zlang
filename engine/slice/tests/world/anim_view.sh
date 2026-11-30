#!/usr/bin/env bash
# Skinned people in the view (engine/slice/view/skin.ctx; view/README.md, Skinned people): NPCs walk
# and idle visibly, feet on the ground, no slide, look-at, far walkers, rendering never changes
# simulation, RT and motion, and the numbers. One `PASS name (numbers)` or `FAIL name (log)` per
# line; exits non-zero when a line failed. Every check runs its known-bad control every time.
#   bash engine/slice/tests/world/anim_view.sh
# SLICE_EXE: the game (default engine/slice/out/anim_view/slice.exe, built by run.sh); SLICE_LOGS:
# logs, dumps and the content copy go to $SLICE_LOGS/anim_view (default engine/slice/out/anim_view/tests).
# Shots in engine/slice/out/anim_view/<run>/. Every run that draws is validated (0 errors, 0 warnings).
# The measures come from the view's probe: each shot prints an `anim_view:` line per skinned actor
# (app/run.ctx, take_shot*: view::print_skin_probe), the caravan's trader is #3160.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
out=engine/slice/out/anim_view
exe="${SLICE_EXE:-$out/slice.exe}"
logs="${SLICE_LOGS:-$out/tests}/anim_view"
tests=engine/slice/tests/world
diff_exe="$out/image_diff.exe"
mkdir -p "$logs"
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -q "^validation: 0 errors, 0 warnings" "$1"; }
# A script with its OUT put in a folder of the shots (made empty).
place() { rm -rf "$out/$2"; mkdir -p "$out/$2"; sed "s#OUT#$out/$2#g" "$1" > "$logs/$2.script"; echo "$logs/$2.script"; }
# A drawn, validated run: NAME SCRIPT ARGS...; its log $logs/NAME.log; 0 when it ran clean.
run_drawn() { local name=$1 script=$2; shift 2; ENGINE_VALIDATE=1 "$exe" --headless --no-hud "$@" --script "$(place "$script" "$name")" > "$logs/$name.log" 2>&1 && validated "$logs/$name.log"; }
# The probe's lines of one actor as fields: tick gapL gapR offL offR head look_off footL(cx cy x y z)
# footR(cx cy x y z) anchorX anchorY box(x0 y0 x1 y1).
fields() {
    grep "^anim_view: tick [0-9]* $2 " "$1" | awk '{
        for (i = 1; i <= NF; i++) { if ($i == "gap") g = i; if ($i == "ik_off") o = i; if ($i == "head") h = i; if ($i == "look_off") lo = i; if ($i == "feet") f = i; if ($i == "anchor") a = i; if ($i == "box") b = i }
        print $3, $(g+1), $(g+2), $(o+1), $(o+2), $(h+1), $(lo+1), $(f+1), $(f+2), $(f+3), $(f+4), $(f+5), $(f+6), $(f+7), $(f+8), $(f+9), $(f+10), $(a+1), $(a+2), $(b+1), $(b+2), $(b+3), $(b+4) }'
}

if ! SLICE_EXE="$exe" bash engine/slice/run.sh --headless --frames 0 > "$logs/build.log" 2>&1 \
    || ! kotor/tools/ctxc exe engine/trials/image_diff -o "$diff_exe" > "$logs/image_diff_build.log" 2>&1; then
    fail "anim_view build" "$logs/build.log, $logs/image_diff_build.log"
    exit 1
fi
# The control's content: the trader's mesh record without its rig (drawn rigid: Mara's model).
norig="$logs/content_norig"
rm -rf "$norig"; cp -r engine/slice/content "$norig"
sed -i '/^mesh #9621 mesh_trader {/,/^}/{/^    rig = @rig_trader$/d}' "$norig/defs/rigs.rec"
cmp -s engine/slice/content/defs/rigs.rec "$norig/defs/rigs.rec" && echo "anim_view: the content copy's edit changed nothing" >&2

# ---- the runs: the trader crossing the view on the sloped road (anim_view_road.script) as the game
# draws it; with --aa off --gi off (exact pictures: the silhouettes, the trail's reference); the
# same with the trader rigid; TAA with GI off (the trail); rate matching off (the slide's control,
# small); the rt_depth_error view; the four looks and the talk (anim_view_shots.script); the far
# walker (anim_view_far.script).
ok_runs=1
run_drawn road "$tests/anim_view_road.script" --size 1280x720 || ok_runs=0
run_drawn sil "$tests/anim_view_road.script" --size 1280x720 --aa off --gi off || ok_runs=0
run_drawn silr "$tests/anim_view_road.script" --size 1280x720 --aa off --gi off --content "$norig" || ok_runs=0
run_drawn taag "$tests/anim_view_road.script" --size 1280x720 --gi off || ok_runs=0
sed 's#^wait 13:19$#wait 13:19\nanim match off#' "$tests/anim_view_road.script" > "$logs/road_match_off.src"
run_drawn slip "$logs/road_match_off.src" --size 320x180 || ok_runs=0
run_drawn rt "$tests/anim_view_road.script" --size 1280x720 --debug-view rt_depth_error || ok_runs=0
run_drawn shots "$tests/anim_view_shots.script" --size 1280x720 || ok_runs=0
run_drawn far "$tests/anim_view_far.script" --size 1920x1080 --aa off --gi off || ok_runs=0
fields "$logs/road.log" "#3160" > "$logs/road.fields"
fields "$logs/sil.log" "#3160" > "$logs/sil.fields"
fields "$logs/slip.log" "#3160" > "$logs/slip.fields"
runs_note="runs validated: $ok_runs"

# ---- NPCs walk and idle visibly: the trader's silhouette (the frame less the plate, the same
# camera once the caravan has gone: image_diff --diff) cut at his feet (the probe's anchor, a
# 140 x 110 px box: the legs and the coat's hem) a quarter stride apart (13 ticks at 1.4 m/s, a
# 1.2 m stride); the share of pixels that differ over 128. Five pairs. Bound 12 %; control: the
# trader rigid (his mesh record without its rig: Mara's model) must stay under it in every pair.
# The shots looked at: shots/walker, idler, mara, talk; road/road_30.
silhouette() {   # DIR K J -> % of the box's pixels over 128
    local dir=$1 k=$2 j=$3 f
    for f in $k $j; do
        set -- $(awk -v n=$((f + 2)) 'NR == n { printf "%d %d", $18 - 70 + 0.5, $19 - 90 + 0.5 }' "$logs/sil.fields")
        "$diff_exe" "$out/$dir/road_$(printf %02d $f).png" "$out/$dir/road_plate.png" --threshold 16 --diff "$logs/sd_$f.png" > /dev/null 2>&1
        "$diff_exe" --crop "$1" "$2" 140 110 1 "$logs/sc_$f.png" "$logs/sd_$f.png" > /dev/null 2>&1
    done
    "$diff_exe" "$logs/sc_$k.png" "$logs/sc_$j.png" --threshold 128 2>&1 | grep -o '[0-9.]*% of pixels over' | cut -d% -f1
}
ok=$ok_runs; sk=""; rg=""
for k in 0 10 20 30 40; do
    a=$(silhouette sil $k $((k + 13))); b=$(silhouette silr $k $((k + 13)))
    awk -v a="$a" -v b="$b" 'BEGIN { exit !(a != "" && b != "" && a >= 12 && b < 12) }' || ok=0
    sk="$sk $a"; rg="$rg $b"
done
line="legs' box differs a quarter stride later:$sk % (bound 12); control rigid:$rg %; $runs_note"
[ $ok = 1 ] && pass "anim_view walk visibly" "$line" || fail "anim_view walk visibly" "$line; $logs/sil.log silr.log"

# ---- feet on the ground: on the sloped road (8 degrees), each ankle's lowest height over the
# ground less the ankle height (0.08 m) over 60 ticks (a stride: 51), from the frames drawn: with
# foot IK under 2 cm; control: the same pose without IK (the probe evaluates both) is off by more.
gaps=$(awk '{ for (k = 0; k < 2; k++) { if (NR == 1 || $(2 + k) < a[k]) a[k] = $(2 + k); if (NR == 1 || $(4 + k) < b[k]) b[k] = $(4 + k) } }
    END { printf "%.4f %.4f %.4f %.4f %d", a[0], a[1], b[0], b[1], NR }' "$logs/road.fields")
set -- $gaps
line="lowest ankle gap over a stride left $1 m, right $2 m (bound 0.02, $5 frames); control IK off $3, $4 m"
awk -v a="$1" -v b="$2" -v c="$3" -v d="$4" -v n="$5" 'function abs(x) { return x < 0 ? -x : x }
    BEGIN { exit !(n >= 51 && abs(a) < 0.02 && abs(b) < 0.02 && abs(c) > abs(a) && abs(d) > abs(b)) }' && ok=$ok_runs || ok=0
[ $ok = 1 ] && pass "anim_view feet on the ground" "$line" || fail "anim_view feet on the ground" "$line; $logs/road.log"

# ---- no slide: a planted foot's ground speed (its drawn ankle, tick to tick, while its gap is under
# 1 cm) over the road frames: mean under 0.05 m/s; control: rate matching off (anim match off: the
# walk at its own 1.2 m/s on 1.4 m/s of ground) over it.
slide='{ t[NR] = $1; for (k = 0; k < 2; k++) { g[NR, k] = $(2 + k); x[NR, k] = $(8 + 5 * k) * 128 + $(10 + 5 * k); y[NR, k] = $(9 + 5 * k) * 128 + $(11 + 5 * k) } }
    END { n = 0; s = 0; m = 0
        for (i = 2; i <= NR; i++) { if (t[i] != t[i - 1] + 1) continue
            for (k = 0; k < 2; k++) { if (g[i, k] >= 0.01 || g[i - 1, k] >= 0.01) continue
                v = sqrt((x[i, k] - x[i - 1, k]) ^ 2 + (y[i, k] - y[i - 1, k]) ^ 2) * 60; n++; s += v; if (v > m) m = v } }
        if (n == 0) print "-1 -1 0"; else printf "%.4f %.4f %d", s / n, m, n }'
set -- $(awk "$slide" "$logs/road.fields") $(awk "$slide" "$logs/slip.fields")
line="planted foot mean $1 m/s, most $2 over $3 tick pairs (bound 0.05); control rate matching off mean $4, most $5"
awk -v a="$1" -v c="$4" -v n="$3" 'BEGIN { exit !(n >= 10 && a >= 0 && a < 0.05 && c > 0.05) }' && grep -q "anim match off" "$logs/slip.log" && ok=$ok_runs || ok=0
[ $ok = 1 ] && pass "anim_view no slide" "$line" || fail "anim_view no slide" "$line; $logs/road.log slip.log"

# ---- look-at: talking to the trader (anim_view_shots.script: `expect talking`), his head's forward
# against the way to the player's eye in the last frame: within 2 degrees; control: the same pose
# without look-at (the body alone turned, find_pose) is off by more.
set -- $(fields "$logs/shots.log" "#3160" | tail -1 | awk '{ print $6, $7 }')
line="head ${1:-?} degrees off the eye (bound 2); control look-at off ${2:--} degrees"
awk -v a="${1:--1}" -v b="${2:--1}" 'BEGIN { exit !(a >= 0 && a <= 2 && b > 2) }' && ! grep -q "expect failed" "$logs/shots.log" && ok=$ok_runs || ok=0
[ $ok = 1 ] && pass "anim_view look-at" "$line" || fail "anim_view look-at" "$line; $logs/shots.log"

# ---- far walkers: the trader at Data high 148 m off (anim_view_far.script), posed from data (its
# row isn't stepped): his ankles' spacing over a quarter stride ranges more than 0.2 m (legs
# moving); control: the idle Data-level people in the same frames range under 0.01 m. Pixels aren't
# the measure here: the game has no zoom, and from 148 m he is 10 px tall at 1080 (the shots
# far/far_*.png show him; the silhouette check is the near one above).
spacing() { fields "$logs/far.log" "$1" | awk 'NR > 1 { dx = ($8 - $13) * 128 + $10 - $15; dy = ($9 - $14) * 128 + $11 - $16; s = sqrt(dx * dx + dy * dy); if (NR == 2 || s < mn) mn = s; if (NR == 2 || s > mx) mx = s } END { printf "%.3f", mx - mn }'; }
lvl=$(grep -m1 "^anim_view: tick [0-9]* #3160 " "$logs/far.log" | awk '{ print $5 }' | tr -d :)
far=$(spacing "#3160"); idle=""; ok=$ok_runs
for id in "#3150" "#3155" "#3052"; do idle="$idle $(spacing "$id")"; done
awk -v a="$far" 'BEGIN { exit !(a > 0.2) }' || ok=0
for v in $idle; do awk -v a="$v" 'BEGIN { exit !(a < 0.01) }' || ok=0; done
case "$lvl" in data_*) ;; *) ok=0;; esac
line="trader $lvl at $(grep -m1 -o 'caravan_trader: data_[a-z]* at.*[0-9.]* m away' "$logs/far.log" | grep -o '[0-9.]* m away'): ankle spacing ranges $far m over a quarter stride (bound 0.2); control idle Data people$idle m"
[ $ok = 1 ] && pass "anim_view far walkers" "$line" || fail "anim_view far walkers" "$line; $logs/far.log"

# ---- rendering never changes simulation: the road script's dump after its 62 shots (TAA and GI,
# GI off, --aa off, the rigid-free content aside) equals the dump of the script without its shot
# lines, which makes no renderer; two headless runs give the same dump; control: one tick more differs.
sed '/^shot/d' "$logs/road.script" > "$logs/road_noshot.script"
{ cat "$logs/road_noshot.script"; echo "step 1"; } > "$logs/road_plus1.script"
sed -i "s#$out/road/road.dump#$logs/noshot.dump#" "$logs/road_noshot.script"
sed -i "s#$out/road/road.dump#$logs/plus1.dump#" "$logs/road_plus1.script"
sed -i '/^dump /d' "$logs/road_plus1.script"; echo "dump $logs/plus1.dump" >> "$logs/road_plus1.script"
ok=$ok_runs
"$exe" --headless --script "$logs/road_noshot.script" > "$logs/noshot.log" 2>&1 || ok=0
cp "$logs/noshot.dump" "$logs/noshot_1.dump" 2> /dev/null
"$exe" --headless --script "$logs/road_noshot.script" > "$logs/noshot2.log" 2>&1 || ok=0
"$exe" --headless --script "$logs/road_plus1.script" > "$logs/plus1.log" 2>&1 || ok=0
grep -q "^view: models:" "$logs/noshot.log" && ok=0
for d in road sil taag rt; do cmp -s "$out/$d/road.dump" "$logs/noshot.dump" || ok=0; done
cmp -s "$logs/noshot_1.dump" "$logs/noshot.dump" || ok=0
cmp -s "$logs/noshot.dump" "$logs/plus1.dump" && ok=0
line="the road's dump after 62 shots (4 render settings) equals the run without shots or renderer, $(wc -l < "$logs/noshot.dump" 2> /dev/null) lines; two runs identical; control one tick more differs"
[ $ok = 1 ] && pass "anim_view rendering never changes simulation" "$line" || fail "anim_view rendering never changes simulation" "$line; $logs/noshot.log"

# ---- RT and motion: the rt_depth_error view with the trader mid-stride (the road's settled shot):
# at least 99.9 % of the pixels compared match the raster depth (its control, a skinned BLAS never
# refit: 1.8 %, is skin.sh's: the game has no fault switch). TAA's trail behind the walker crossing
# the view (image_diff --trail, the frame with TAA against the one without, GI off in both: the
# taa ghosting metric) at most 0.5 % at frames 30 and 59; control: the TAA frame against the
# unfiltered one two ticks earlier (a picture that lags) over it.
rt=$(grep -o 'match the raster depth ([0-9.]*' "$logs/rt.log" | head -1 | grep -o '[0-9.]*$')
trail() { "$diff_exe" "$out/taag/road_$1.png" "$out/sil/road_$2.png" --trail --threshold 16 --max-trail 0.5 --max-mean 255 --max-diff 255 --max-over 100 2>&1 | grep -o 'trail: [0-9.]*%' | grep -o '[0-9.]*'; }
t30=$(trail 30 30); t59=$(trail 59 59); tc=$(trail 59 57)
line="rt depth ${rt:-?} % (bound 99.9); trail ${t30:-?}, ${t59:-?} % (bound 0.5); control two ticks behind ${tc:-?} %"
awk -v r="${rt:-0}" -v a="${t30:-9}" -v b="${t59:-9}" -v c="${tc:-0}" 'BEGIN { exit !(r >= 99.9 && a <= 0.5 && b <= 0.5 && c > 0.5) }' && ok=$ok_runs || ok=0
[ $ok = 1 ] && pass "anim_view rt and motion" "$line" || fail "anim_view rt and motion" "$line; $logs/rt.log taag.log"

# ---- numbers: at Redbrook at noon (20 people skinned: every rigged actor of the world is within
# the 64-actor cap), the GPU's skin and skin_blas passes (--bench 200, 1920x1080) and the view's
# animation work on the CPU (the probe: choose, visual poses, palettes; timed over 50 runs).
printf "wait 12:04\nteleport 5 5 112.5 97.0 ground\nstep 60\nface rb_farmer\nstep 1\nshot_now %s\n" "$out/bench.png" > "$logs/bench.script"
"$exe" --headless --no-hud --size 1920x1080 --script "$logs/bench.script" --bench 200 > "$logs/bench.log" 2>&1
skin=$(grep -o ' skin [0-9.]*' "$logs/bench.log" | head -1 | awk '{ print $2 }')
blas=$(grep -o ' skin_blas [0-9.]*' "$logs/bench.log" | head -1 | awk '{ print $2 }')
cpu=$(grep -o '[0-9]* skinned, [0-9]* capped (rigid), [0-9]* palette matrices; animation work [0-9.]* us' "$logs/bench.log" | head -1)
line="GPU skin ${skin:-?} ms, skin_blas ${blas:-?} ms; $cpu a frame"
[ -n "$skin" ] && [ -n "$blas" ] && [ -n "$cpu" ] && pass "anim_view numbers" "$line" || fail "anim_view numbers" "$line; $logs/bench.log"

exit $failed
