#!/usr/bin/env bash
# Skinning in the renderer (render_vk/PIPELINE.md, Skinning): render_demo's skin scenes
# (engine/trials/render_demo/skin.ctx), validated, each check with its control; the budget table;
# and the playthrough's shots independent of the BLAS budget (the game, $SLICE_EXE).
#   bash engine/slice/tests/world/skin.sh
# Prints PASS name (numbers) or FAIL name (log) per line; exits 1 when a line failed.
# render_demo and image_diff are built to engine/slice/out/skin/, the shots written there.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
out=engine/slice/out/skin
logs="${SLICE_LOGS:-engine/slice/out/tests}/skin"
game="${SLICE_EXE:-$out/slice.exe}"
mkdir -p "$out/shots" "$logs"
s="$out/shots"
rd="$out/render_demo.exe"
diff_exe="$out/image_diff.exe"
failed=0

pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }
validation_ok() { validated "$1" | grep -q "^validation: 0 errors, 0 warnings"; }
# A validated run of render_demo's skin scene; its log in $logs/NAME.log, its exit code kept.
run_rd() { local name=$1; shift; ENGINE_VALIDATE=1 "$rd" --headless --view skin "$@" > "$logs/$name.log" 2>&1; }
over() { "$diff_exe" "$1" "$2" --threshold "${3:-0}" 2>&1 | grep -o '[0-9.]*% of pixels over' | cut -d% -f1; }

bash engine/shaders/build.sh > "$logs/shaders.log" 2>&1 || { fail "skin shaders" "$logs/shaders.log"; exit 1; }
if ! kotor/tools/ctxc exe engine/trials/render_demo -o "$rd" > "$logs/render_demo_build.log" 2>&1 \
    || ! kotor/tools/ctxc exe engine/trials/image_diff -o "$diff_exe" > "$logs/image_diff_build.log" 2>&1; then
    fail "skin builds" "$logs/render_demo_build.log, $logs/image_diff_build.log"
    exit 1
fi
[ -f "$out/SDL2.dll" ] || cp /g/Dev/msys64/mingw64/bin/SDL2.dll "$out/"

# ---- skinning is right: the reference figure skinned at its rest pose against the same mesh
# uploaded rigid, and at the walk's 0.4 s against a copy skinned on the CPU (anim's
# compute_skinning and skin_point) uploaded rigid. Tolerance: at most 0.05 % of pixels over 8
# levels (the GPU's sums and the re-encoded normals differ from the CPU's in their last bits).
# Control: the palette shifted by one joint must fail.
ok=1
run_rd rest --skin-test rest --shot "$s/rest.png" && validation_ok "$logs/rest.log" || ok=0
run_rd pose --skin-test pose --shot "$s/pose.png" && validation_ok "$logs/pose.log" || ok=0
run_rd shift --skin-test pose --skin-control shift --shot "$s/shift.png" && validation_ok "$logs/shift.log" || ok=0
rest=$(over "$s/rest.png" "$s/rest_ref.png" 8); pose=$(over "$s/pose.png" "$s/pose_ref.png" 8); shift=$(over "$s/shift.png" "$s/shift_ref.png" 8)
awk -v a="$rest" -v b="$pose" -v c="$shift" 'BEGIN { exit !(a != "" && b != "" && a <= 0.05 && b <= 0.05 && c > 0.05) }' || ok=0
line="rest $rest %, pose $pose % of pixels over 8 (limit 0.05); control shifted palette $shift %; validated"
[ $ok = 1 ] && pass "skinning is right" "$line" || fail "skinning is right" "$line; $logs/rest.log pose.log shift.log"

# ---- RT follows: the rt_depth_error view on a figure walking across the view (no ground), 4
# phases, each at least 99.9 % of the figure's compared pixels; the sun_shadow view at two
# phases differs where the legs are (over 0.1 % of pixels). Control: no refits: the depth fails.
ok=1
run_rd rt --aa off --skin-test rt --shot "$s/rt.png" && validation_ok "$logs/rt.log" || ok=0
worst=$(grep -o "worst phase [0-9.]*" "$logs/rt.log" | cut -d' ' -f3)
sun=$(over "$s/rt_sun0.png" "$s/rt_sun1.png" 0)
run_rd rt_norefit --aa off --skin-test rt --fault skin_no_refit --shot "$s/rt_norefit.png"; c_exit=$?
c_worst=$(grep -o "worst phase [0-9.]*" "$logs/rt_norefit.log" | cut -d' ' -f3)
awk -v a="$sun" 'BEGIN { exit !(a != "" && a > 0.1) }' || ok=0
[ $c_exit != 0 ] || ok=0
line="rt depth worst phase $worst % (limit 99.9); sun_shadow at two phases differs on $sun % of pixels; control without refits $c_worst % (fails); validated"
[ $ok = 1 ] && pass "rt follows the skin" "$line" || fail "rt follows the skin" "$line; $logs/rt.log"

# ---- motion vectors: the reproject view on the walking figure (1/15 s between the frames):
# reprojected against current, magenta left out, limits mean 0.2 and 1 % over 8 (main.ctx's
# check); control: last frame's skinned vertices not kept. Then TAA's ghost trail on a bright
# figure walking across a dark ground (image_diff --trail over 16 against --aa off; limit 0.5 %,
# run_all.sh's turn limit), reported with the same control.
ok=1
run_rd reproject --skin-test reproject --shot "$s/rp.png" && validation_ok "$logs/reproject.log" || ok=0
run_rd reproject_nohist --skin-test reproject --fault skin_no_history --shot "$s/rp_nohist.png" || ok=0
rp=$("$diff_exe" "$s/rp_reprojected.png" "$s/rp_current.png" --mask-magenta --threshold 8 --max-mean 0.2 --max-diff 255 --max-over 1 2>&1) || ok=0
rpc=$("$diff_exe" "$s/rp_nohist_reprojected.png" "$s/rp_nohist_current.png" --mask-magenta --threshold 8 --max-mean 0.2 --max-diff 255 --max-over 1 2>&1) && ok=0
run_rd ghost_taa --skin-test ghost --shot "$s/ghost_taa.png" && validation_ok "$logs/ghost_taa.log" || ok=0
run_rd ghost_off --aa off --skin-test ghost --shot "$s/ghost_off.png" || ok=0
run_rd ghost_nohist --skin-test ghost --fault skin_no_history --shot "$s/ghost_nohist.png" || ok=0
trail=$("$diff_exe" "$s/ghost_taa.png" "$s/ghost_off.png" --trail --threshold 16 --max-trail 0.5 --max-mean 255 --max-diff 255 --max-over 100 2>&1) || ok=0
trail_c=$("$diff_exe" "$s/ghost_nohist.png" "$s/ghost_off.png" --trail --threshold 16 --max-trail 0.5 --max-mean 255 --max-diff 255 --max-over 100 2>&1)
line="reproject $(echo "$rp" | grep -o 'mean [0-9.]*' | head -1), $(echo "$rp" | grep -o '[0-9.]*% of pixels over 8'); control without history $(echo "$rpc" | grep -o 'mean [0-9.]*' | head -1), $(echo "$rpc" | grep -o '[0-9.]*% of pixels over 8') (fails); ghost trail $(echo "$trail" | grep -o 'trail: [0-9.]*%' | cut -d' ' -f2) (limit 0.5 %), without history $(echo "$trail_c" | grep -o 'trail: [0-9.]*%' | cut -d' ' -f2); validated"
[ $ok = 1 ] && pass "skinned motion vectors" "$line" || fail "skinned motion vectors" "$line; $logs/reproject*.log ghost*.log"

# ---- culling is conservative: two figures, one walking out from behind a wall's edge, one out
# of the screen's left edge; 4 shots (--aa off --gi off: the raster alone) pixel-identical with
# the pyramid tests off and against bounds 10 times as wide. Control: the rest pose's meshlet
# bounds cut a limb.
ok=1
e=(--aa off --gi off --skin-test edge)
run_rd edge "${e[@]}" --shot "$s/edge.png" && validation_ok "$logs/edge.log" || ok=0
run_rd edge_nocc "${e[@]}" --no-occlusion --shot "$s/edge_nocc.png" || ok=0
run_rd edge_wide "${e[@]}" --fault skin_wide_bounds --shot "$s/edge_wide.png" || ok=0
run_rd edge_rest "${e[@]}" --fault skin_rest_bounds --shot "$s/edge_rest.png" || ok=0
worst_rest=0
for k in 1 2 3 4; do
    a=$(over "$s/edge_e$k.png" "$s/edge_wide_e$k.png"); b=$(over "$s/edge_nocc_e$k.png" "$s/edge_wide_e$k.png"); c=$(over "$s/edge_rest_e$k.png" "$s/edge_wide_e$k.png")
    [ "$a" = "0.000" ] && [ "$b" = "0.000" ] || ok=0
    worst_rest=$(awk -v x="$worst_rest" -v y="$c" 'BEGIN { print (y > x ? y : x) }')
done
awk -v a="$worst_rest" 'BEGIN { exit !(a > 0) }' || ok=0
line="4 shots identical to bounds 10x as wide, with and without occlusion; control rest-pose bounds: up to $worst_rest % of pixels lost; validated"
[ $ok = 1 ] && pass "skinned culling is conservative" "$line" || fail "skinned culling is conservative" "$line; $logs/edge*.log"

# ---- churn: skinned figures queued, drawn and freed (12 over 240 frames, at most 4 at once),
# then all freed: the memory back to its baseline (mesh bytes, BLAS, actors, nothing retiring).
run_rd churn --skin-test churn; c_exit=$?
line=$(grep -o "skin churn: .*" "$logs/churn.log")
[ $c_exit = 0 ] && validation_ok "$logs/churn.log" && pass "skinned churn" "$line; validated" || fail "skinned churn" "$logs/churn.log"

# ---- the budget table (not validated: the layer's time would be measured): 1, 10, 50, 100
# figures of 9 436 triangles walking in view, the default refit budget (16); 100 all refit.
ok=1
table=""
for n in 1 10 50 100; do
    "$rd" --headless --view skin --skin-test crowd --skin-count $n > "$logs/crowd_$n.log" 2>&1 || ok=0
    table="$table $n: $(grep -o 'skin [0-9.]* skin_blas [0-9.]* tlas [0-9.]*' "$logs/crowd_$n.log"), $(grep -o 'skin BLAS [0-9.]* MB' "$logs/crowd_$n.log");"
done
"$rd" --headless --view skin --skin-test crowd --skin-count 100 --skin-refits 100 > "$logs/crowd_all.log" 2>&1 || ok=0
table="$table 100 all refit: $(grep -o 'skin [0-9.]* skin_blas [0-9.]* tlas [0-9.]*' "$logs/crowd_all.log"); $(grep -o 'skinned buffers reserved [0-9.]* MB' "$logs/crowd_100.log")"
[ $ok = 1 ] && pass "skinning budgets" "GPU ms:$table" || fail "skinning budgets" "$logs/crowd_*.log"

# ---- the LOOK shot: the four NPCs mid-stride, settled, and its sun_shadow view.
run_rd row --skin-test row --shot "$s/row.png" && validation_ok "$logs/row.log" \
    && pass "skinned row" "$s/row.png, $s/row_sun.png; validated" || fail "skinned row" "$logs/row.log"

# ---- the playthrough's 7 shots pixel-identical at the default BLAS budget and 2048 a frame
# (validated; the shot rule: render::is_scene_ready, then the settle).
if [ "${SKIN_SKIP_GAME:-0}" = 0 ]; then
    ok=1
    for k in default budget; do
        mkdir -p "$s/pt_$k"
        sed -e "s#engine/slice/out/playthrough/#$s/pt_$k/#" -e "s#engine/slice/out/views/#$s/pt_$k/#" engine/slice/tests/playthrough.script > "$logs/pt_$k.script"
    done
    SLICE_EXE="$game" ENGINE_VALIDATE=1 bash engine/slice/run.sh --headless --script "$logs/pt_default.script" > "$logs/pt_default.log" 2>&1 && validation_ok "$logs/pt_default.log" || ok=0
    ENGINE_VALIDATE=1 "$game" --headless --blas-budget 2048 --script "$logs/pt_budget.script" > "$logs/pt_budget.log" 2>&1 && validation_ok "$logs/pt_budget.log" || ok=0
    n=0; differ=""
    for f in "$s"/pt_default/*.png; do
        o=$(over "$f" "$s/pt_budget/$(basename "$f")")
        [ "$o" = "0.000" ] || differ="$differ $(basename "$f") $o %;"
        # The bound settled game shots are held to (tests/run_all.sh, settled_lim, has the reason:
        # a run-to-run residual of at most 19 levels on 0.27 % of pixels, at any budget).
        "$diff_exe" "$f" "$s/pt_budget/$(basename "$f")" --threshold 32 --max-mean 0.05 --max-diff 255 --max-over 0.02 > /dev/null 2>&1 || ok=0
        n=$((n + 1))
    done
    [ $n -ge 7 ] || ok=0
    [ $ok = 1 ] && pass "playthrough shots independent of the BLAS budget" "$n shots within the settled bound (32 levels on 0.02 % of pixels) with --blas-budget 2048; differing at all:${differ:- none}; validated" \
        || fail "playthrough shots independent of the BLAS budget" "$logs/pt_*.log;$differ"
fi

exit $failed
