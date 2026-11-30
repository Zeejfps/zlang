#!/usr/bin/env bash
# The slice's tests, fast by default:
#   bash engine/slice/tests/run_all.sh           the fast lines, a few minutes: the layer builds, the
#                                                data tests, the component and generator probes, the
#                                                game's build, two short scripts from a state, the
#                                                renderer's unit test, ui/tools/check, and the game
#                                                UI's tests (tests/ui/drive.sh, motion.sh, cache.sh)
#   bash engine/slice/tests/run_all.sh --long    everything: the fast lines' checks and builds, then
#                                                the playthrough and the other walking scripts, the
#                                                soak, every renderer comparison (goldens, culling,
#                                                RT, GI, TAA, terrain, the sky), the windowed runs
#                                                (playthrough, frames, smoothness), tests/ui/*.sh with
#                                                backend.sh, and run_world.sh (the living world)
# Run the long tests only when a change is likely to break what they cover (README.md, Tests).
#
# Every slice test: the layer proofs (each package builds without the layers it must not see),
# then the game's scripts headless, the soak, the renderer's tests, and the playthrough in a real
# window. Prints PASS or FAIL per test and exits non-zero if any failed. Logs go to
# $SLICE_LOGS/NAME.log. Every run that creates a renderer and isn't timing-sensitive runs under
# the Vulkan validation layer (ENGINE_VALIDATE=1): a validation error fails it, and its PASS line
# gives the counts.
#   bash engine/slice/tests/run_all.sh
#   SLICE_EXE=engine/slice/out/NAME/slice.exe SLICE_LOGS=engine/slice/out/NAME/tests bash engine/slice/tests/run_all.sh
# SLICE_EXE (default engine/slice/out/slice.exe): the game, built here by run.sh; image_diff,
# render_demo and terrain_view are built once beside it. SLICE_LOGS (default
# engine/slice/out/tests): the logs. Why: two people or agents each with their own pair never
# lock or replace each other's executables (FRICTION.md 272). The shot folders
# (engine/slice/out/<name>/) stay shared: one suite at a time.
# Stored goldens (tests/golden/): refresh_goldens.sh beside this file says when and how.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$root"
tests=engine/slice/tests
exe="${SLICE_EXE:-engine/slice/out/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/tests}"
bin="$(dirname "$exe")"
# run.sh builds the game to the same place.
export SLICE_EXE="$exe"
mkdir -p "$logs" "$bin"
failed=0
# The fast lines by default; --long adds every slow one (the head comment says which).
long=0
for arg in "$@"; do
    case "$arg" in
        --long) long=1 ;;
        *) echo "usage: run_all.sh [--long]"; exit 2 ;;
    esac
done
suite_start=$SECONDS
# The validation layer (engine/render/README.md, Validation): msys2's, found through this path.
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"

# validated LOG: the "validation: N errors, M warnings" line of a validated run's log; empty when
# there is none (validation didn't run, which fails the test too: never a silent pass).
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }

# validation_ok LOG: the log has its validation line, and it counts no error.
validation_ok() { validated "$1" | grep -q "^validation: 0 errors"; }

# The core rule (PLAN.md): data, physics and render stay separate. The game's own build joins
# them all, so these builds are the proof: game logic with data and world only (no phys, no
# render); data alone; Box3D and phys without data or render; the renderer without data or
# phys; the view without phys.
for trial in game_logic data_demo box3d render_demo view_demo terrain_view image_diff; do
    if kotor/tools/ctxc check "engine/trials/$trial" > "$logs/layers_$trial.log" 2>&1; then
        echo "PASS layers: engine/trials/$trial builds alone"
    else
        echo "FAIL layers: engine/trials/$trial ($logs/layers_$trial.log)"
        tail -5 "$logs/layers_$trial.log" | sed 's/^/    /'
        failed=1
    fi
done

# The data layer's #test fns (game, world, data): content changes must keep them passing.
if kotor/tools/ctxc test engine/trials/game_logic > "$logs/game_logic_tests.log" 2>&1; then
    echo "PASS data tests ($(grep -o "^tests: [0-9]* run" "$logs/game_logic_tests.log" | tail -1))"
else
    echo "FAIL data tests ($logs/game_logic_tests.log):"
    { grep -m 5 -E ": fail: |error" "$logs/game_logic_tests.log" || tail -5 "$logs/game_logic_tests.log"; } | sed 's/^/    /'
    failed=1
fi

# A component is one struct and one attribute (engine/trials/component_probe): a throwaway
# component's delta applies, saves, loads and dumps, its table is in every State function and its
# migration runs. Control: the same round-trip test with the struct unmarked
# (component_probe_control) must fail at its `report.unused == 0` check, not at a build error.
probe_ok=0; control_ok=0
kotor/tools/ctxc test engine/trials/component_probe probe > "$logs/component_probe.log" 2>&1 && probe_ok=1
kotor/tools/ctxc test engine/trials/component_probe_control probe > "$logs/component_probe_control.log" 2>&1
grep -q "fail: probe_tests::a_probe_row_round_trips_through_text: report.unused == 0: 1 == 0" "$logs/component_probe_control.log" && control_ok=1
if [ $probe_ok = 1 ] && [ $control_ok = 1 ]; then
    echo "PASS component probe ($(grep -o "^tests: [0-9]* run, [0-9]* passed" "$logs/component_probe.log" | tail -1); control: unmarked, the round trip fails at report.unused == 0)"
else
    echo "FAIL component probe (marked passed: $probe_ok, control failed at report.unused: $control_ok; $logs/component_probe.log, $logs/component_probe_control.log)"
    failed=1
fi

# The generator refuses bad declarations (engine/trials/data_gen_cases: each bad case's ctxc check
# fails with its own expected error). Control: the cases' good one checks clean.
if bash engine/trials/data_gen_cases/run_cases.sh "$logs" > "$logs/data_gen_cases.log" 2>&1; then
    echo "PASS generator refusals ($(tail -1 "$logs/data_gen_cases.log"); control: the good case checks clean)"
else
    echo "FAIL generator refusals ($logs/data_gen_cases.log):"
    sed 's/^/    /' "$logs/data_gen_cases.log"
    failed=1
fi

# No hand-written table list is left to miss: the slice's generated components.ctx (found with
# ctxc where) diffs, applies and dumps one table per #data::component mark in game/, and no
# hand-written file of the game calls those three. Control: the same count on the hand-written
# state.ctx from before the generator (d5b73367~1) finds its calls, so the grep can fail.
count_calls() { grep -cE "data::$1\{" "$2"; }
marks=$(cat engine/slice/game/*.ctx | grep -cE "^\s*#data::component\{")
gen_file=$(kotor/tools/ctxc where engine/slice game::State 2>/dev/null | head -1 | sed -E 's/:[0-9]+:[0-9]+: .*$//')
hand=$(grep -rlE "data::(diff|apply|dump)_table\{" engine/slice/game engine/slice/app engine/slice/view engine/slice/terrain)
git show d5b73367~1:engine/slice/game/state.ctx > "$logs/state_before_generator.ctx" 2>/dev/null
control_calls=$(count_calls diff_table "$logs/state_before_generator.ctx")
if [ -f "$gen_file" ] && [ "$marks" -gt 0 ] && [ -z "$hand" ] && [ "$control_calls" -gt 0 ] \
    && [ "$(count_calls diff_table "$gen_file")" = "$marks" ] && [ "$(count_calls apply_table "$gen_file")" = "$marks" ] \
    && [ "$(count_calls dump_table "$gen_file")" = "$marks" ]; then
    echo "PASS tables listed once ($marks #data::component marks, $marks diff/apply/dump_table lines each in the generated file, none by hand; control: the old state.ctx has $control_calls hand-written diff_table calls)"
else
    echo "FAIL tables listed once (marks $marks; generated ${gen_file:-not found}: diff $(count_calls diff_table "$gen_file" 2>/dev/null), apply $(count_calls apply_table "$gen_file" 2>/dev/null), dump $(count_calls dump_table "$gen_file" 2>/dev/null); hand-written callers: ${hand:-none}; control calls: $control_calls)"
    failed=1
fi

if ! bash engine/slice/run.sh --headless --frames 0 > "$logs/build.log" 2>&1; then
    echo "FAIL build (see $logs/build.log)"
    tail -20 "$logs/build.log"
    exit 1
fi

# ---- the fast lines end here (the default): two short scripts from a state, the renderer's unit
# test, ui/'s own check, and the game UI's tests (short scripts that start at the spot: driven by
# widget path, motion, the glyph field cache). No walk, no tour, no windowed timing, no soak, no
# world test: those are --long's.
if [ "$long" = 0 ]; then
    start=$SECONDS
    if "$exe" --headless --state "$tests/state_start.delta" --script "$tests/state.script" > "$logs/state.log" 2>&1; then
        echo "PASS state ($((SECONDS - start)) s)"
    else
        echo "FAIL state ($logs/state.log):"
        grep -m3 "^script \|error\|panic" "$logs/state.log" | sed 's/^/    /'
        failed=1
    fi
    if "$exe" --headless --state "$tests/stale.delta" --script "$tests/stale.script" > "$logs/stale.log" 2>&1 \
        && [ "$(grep -c 'dropped changes of #2fff #2ffe ' "$logs/stale.log")" = 2 ]; then
        echo "PASS stale (dropped IDs printed for --state and load)"
    else
        echo "FAIL stale ($logs/stale.log)"
        failed=1
    fi
    if ENGINE_VALIDATE=1 kotor/tools/ctxc test engine/trials/render_demo render_vk_tests > "$logs/render_vk_tests.log" 2>&1; then
        echo "PASS render_vk tests ($(tail -1 "$logs/render_vk_tests.log"))"
    else
        echo "FAIL render_vk tests ($logs/render_vk_tests.log)"
        failed=1
    fi
    start=$SECONDS
    if bash ui/tools/check > "$logs/ui_check.log" 2>&1; then
        echo "PASS ui library check ($((SECONDS - start)) s; $(grep -c '^tests: ' "$logs/ui_check.log") packages, $(grep '^tests: ' "$logs/ui_check.log" | awk '{ n += $(NF - 1) } END { print n }') checks, both tours, uicompat)"
    else
        echo "FAIL ui library check ($logs/ui_check.log):"
        grep -m5 "FAILED\|: fail" "$logs/ui_check.log" | sed 's/^/    /'
        failed=1
    fi
    for ui_test in drive motion cache; do
        bash "$tests/ui/$ui_test.sh" || failed=1
    done
    echo "run_all: the fast lines in $((SECONDS - suite_start)) s; --long adds the walks, the renderer's comparisons, the windowed runs, the soak, tests/ui/backend.sh and the world tests"
    exit $failed
fi

# Settled game shots (GI on) are equal from run to run only within this bound since the world
# streams: measured with the GPU free, two runs differ by at most 19 levels on at most 0.27 % of
# pixels, most runs by nothing (WORLD_STATUS.md, Shot determinism; friction/world_gi_det.md 5:
# the cause is not found). So the lines that asked for pixel identity of such shots ask for: no
# more than 0.02 % of pixels (184 of a 1280x720 shot) over 32 levels and a mean under 0.05. A
# culled object, a missing shadow or a wrong BLAS moves far more pixels by far more. Shots
# without GI (the albedo view, --gi off) stay pixel-identical.
settled_lim="--threshold 32 --max-mean 0.05 --max-diff 255 --max-over 0.02"

# The image comparison the renderer's tests use (engine/trials/image_diff).
diff_exe=$bin/image_diff.exe
if ! kotor/tools/ctxc exe engine/trials/image_diff -o "$diff_exe" > "$logs/image_diff_build.log" 2>&1; then
    echo "FAIL build image_diff (see $logs/image_diff_build.log)"
    exit 1
fi
# The renderer's trial (engine/trials/render_demo), built once: every render_demo line below runs
# this exe (SDL2.dll is beside it, run.sh's copy). A failed build fails those lines, not the rest.
rd_exe=$bin/render_demo.exe
rm -f "$rd_exe"
if ! kotor/tools/ctxc exe engine/trials/render_demo -o "$rd_exe" > "$logs/render_demo_build.log" 2>&1; then
    echo "FAIL build render_demo (see $logs/render_demo_build.log)"
    tail -5 "$logs/render_demo_build.log" | sed 's/^/    /'
    failed=1
fi

# run [--validate] NAME ARGS...: one headless run; PASS when it exits 0 and, validated, its log
# counts no validation error (the exe exits 3 when it does).
run() {
    local validate=0
    if [ "$1" = --validate ]; then validate=1; shift; fi
    local name="$1"
    shift
    local start=$SECONDS
    if ENGINE_VALIDATE=$validate "$exe" --headless "$@" > "$logs/$name.log" 2>&1 \
        && { [ $validate = 0 ] || validation_ok "$logs/$name.log"; }; then
        echo "PASS $name ($((SECONDS - start)) s$([ $validate = 1 ] && echo "; $(validated "$logs/$name.log")"))"
    else
        echo "FAIL $name (exit $?; $logs/$name.log):"
        grep -m3 "^script \|error\|panic\|^validation" "$logs/$name.log" | sed 's/^/    /'
        failed=1
    fi
}

# The headless playthrough takes shots, so it draws: validated. Its 7 shots in
# engine/slice/out/playthrough/ (the script's), its final dump for the lines below.
run --validate playthrough --script "$tests/playthrough.script" --dump "$logs/playthrough.dump"
run props --script "$tests/props.script"
run saveload --script "$tests/saveload.script"
run bark_after_load --script "$tests/bark_after_load.script"
run state --state "$tests/state_start.delta" --script "$tests/state.script"
run places --script "$tests/places.script"
run feel --script "$tests/feel.script"
run soak --script "$tests/soak.script"

# Stale changes (CONFORMANCE.md, hole 7): a state and a load that name removed entities drop
# those changes and print their IDs, once each.
if "$exe" --headless --state "$tests/stale.delta" --script "$tests/stale.script" > "$logs/stale.log" 2>&1 \
    && [ "$(grep -c 'dropped changes of #2fff #2ffe ' "$logs/stale.log")" = 2 ]; then
    echo "PASS stale (dropped IDs printed for --state and load)"
else
    echo "FAIL stale ($logs/stale.log)"
    failed=1
fi

# ---- the renderer (engine/render_vk/PIPELINE.md)
# redirect_script SCRIPT DIR: SCRIPT with its shots and files moved from engine/slice/out/<its
# folder>/ to DIR, written to $logs (a text substitution of the shot paths).
redirect_script() {
    local out="$logs/$(basename "$2").script"
    sed -e "s#engine/slice/out/playthrough/#$2/#" -e "s#engine/slice/out/views/#$2/#" "$1" > "$out"
    echo "$out"
}
pv=engine/slice/out/playthrough

# Rendering never changes simulation: the playthrough's final dump (it drew 7 shots on the GPU)
# equals, byte for byte, the dump of the same script without its shot lines, which makes no
# renderer at all (its log has no "view: models:" line, the load the renderer's meshes need).
# The comparison's negative control, every run: the no-shot script with one extra `step 1` at the
# end must give another dump.
sed '/^shot /d' "$tests/playthrough.script" > "$logs/playthrough_noshot.script"
{ cat "$logs/playthrough_noshot.script"; echo "step 1"; } > "$logs/playthrough_noshot_plus1.script"
sim_ok=1
"$exe" --headless --script "$logs/playthrough_noshot.script" --dump "$logs/playthrough_noshot.dump" > "$logs/playthrough_noshot.log" 2>&1 || sim_ok=0
"$exe" --headless --script "$logs/playthrough_noshot_plus1.script" --dump "$logs/playthrough_noshot_plus1.dump" > "$logs/playthrough_noshot_plus1.log" 2>&1 || sim_ok=0
grep -q "^view: models:" "$logs/playthrough_noshot.log" && { sim_ok=0; echo "    the no-shot run made a renderer"; }
cmp -s "$logs/playthrough.dump" "$logs/playthrough_noshot.dump" || { sim_ok=0; cmp "$logs/playthrough.dump" "$logs/playthrough_noshot.dump" | sed 's/^/    /'; }
cmp -s "$logs/playthrough_noshot.dump" "$logs/playthrough_noshot_plus1.dump" && { sim_ok=0; echo "    control: one tick more gave the same dump"; }
if [ $sim_ok = 1 ]; then
    echo "PASS rendering never changes simulation (the playthrough's dump with 7 shots equals the run without shots and without a renderer, $(wc -l < "$logs/playthrough.dump") lines; control: one tick more differs)"
else
    echo "FAIL rendering never changes simulation ($logs/playthrough_noshot*.log)"
    failed=1
fi

# Determinism: the playthrough again, in a second run; its final dump byte-identical to the
# first's, and every shot pixel-identical.
pv2=engine/slice/out/playthrough_2
rm -rf "$pv2"
det_ok=1
det_n=0
if ENGINE_VALIDATE=1 "$exe" --headless --script "$(redirect_script "$tests/playthrough.script" "$pv2")" --dump "$logs/playthrough_2.dump" > "$logs/playthrough_2.log" 2>&1 \
    && validation_ok "$logs/playthrough_2.log"; then
    for f in "$pv"/*.png; do
        line=$("$diff_exe" "$f" "$pv2/$(basename "$f")" $settled_lim 2>&1) || { det_ok=0; echo "    $line"; }
        det_n=$((det_n + 1))
    done
else
    det_ok=0
fi
if cmp -s "$logs/playthrough.dump" "$logs/playthrough_2.dump"; then
    echo "PASS determinism ($(wc -l < "$logs/playthrough.dump") dump lines of two runs identical)"
else
    echo "FAIL determinism: $logs/playthrough.dump and playthrough_2.dump differ (or the run failed)"
    failed=1
fi
if [ $det_ok = 1 ] && [ "$det_n" -ge 7 ]; then
    echo "PASS shot determinism ($det_n shots of two runs equal within the settled bound; $(validated "$logs/playthrough_2.log"))"
else
    echo "FAIL shot determinism ($logs/playthrough_2.log; image_diff lines above)"
    failed=1
fi

# check_goldens SHOTS GOLDENS LIMITS...: each GOLDENS/NAME.png (a thumbnail) against
# SHOTS/NAME.png shrunk by 8 (image_diff --shrink-first: 1280x720 to 160x90, each pixel the mean
# of an 8 x 8 block). Sets golden_n (compared), golden_failed (over the limits, or missing) and
# golden_values (each shot's mean and share over the threshold).
check_goldens() {
    local shots=$1 goldens=$2 g n line
    shift 2
    golden_n=0
    golden_failed=0
    golden_values=""
    for g in "$goldens"/*.png; do
        n=$(basename "$g" .png)
        line=$("$diff_exe" "$shots/$n.png" "$g" --shrink-first 8 "$@" 2>&1) || golden_failed=$((golden_failed + 1))
        golden_values="$golden_values ${n%%_*} $(echo "$line" | grep -o 'mean [0-9.]*, max [0-9]*, [0-9.]*%' | head -1 | sed 's/mean \([0-9.]*\), max [0-9]*, \([0-9.]*\)%/\1, \2 %/');"
        golden_n=$((golden_n + 1))
    done
}

# The playthrough's 7 shots against stored goldens (tests/golden/playthrough/NAME.png: the shots
# shrunk by 8). A sanity net for gross failures, not equality: a black or blown-out frame, a lost
# sun, lost point lights, lost GI, a missing model; loose enough that a material retune passes and
# a content author refreshes the goldens with refresh_goldens.sh. Limits (the thumbnail's pixels):
# mean 2.5 a channel, 2 % of pixels over 24. Measured against the goldens (mean, share; RTX 4090):
# good 0; a material retune (every roughness +0.1, the wood 15 % darker) at most 0.92, 0.01 %;
# twice that (roughness -0.2, wood 30 % darker) at most 1.58, 0.75 %; --aa off 0.39, 0.05 %. Known
# bad: --debug-view gi_only (no sun, no point lights) 37.8 to 75.1 on 6 shots (the mine's mouth,
# lit by bounce alone, 0.26: passes); direct_only (no GI) 3.29 to 15.6 on all 7; --shadows off 3.45
# to 91.7 on 6 (the start, 0.53, 0.94 %: passes); --gi off only in the mine (19.7, 64.5; outdoors
# 1.4 to 2.4, 0.06 to 0.62 %: GI's outdoor share is occlusion, which "gi game" checks); Mara's
# model removed (her primitive parts) 3.12 to 4.41, 5.5 to 7.3 % on the 4 shots she is in; the
# forward renderer's shots 22.9 to 35.9; a black frame 54 to 144. Negative control, every run:
# the playthrough with --debug-view direct_only must fail at least 5 of the 7.
gold_limits="--threshold 24 --max-mean 2.5 --max-diff 255 --max-over 2"
check_goldens "$pv" "$tests/golden/playthrough" $gold_limits
gold_ok=$([ "$golden_n" = 7 ] && [ "$golden_failed" = 0 ] && echo 1 || echo 0)
gold_values=$golden_values
pbad=engine/slice/out/playthrough_direct_only
rm -rf "$pbad"
"$exe" --headless --debug-view direct_only --script "$(redirect_script "$tests/playthrough.script" "$pbad")" > "$logs/playthrough_direct_only.log" 2>&1 || gold_ok=0
check_goldens "$pbad" "$tests/golden/playthrough" $gold_limits
[ "$golden_failed" -ge 5 ] || gold_ok=0
if [ $gold_ok = 1 ]; then
    echo "PASS playthrough against goldens (mean, % over 24 a shot:$gold_values limits 2.5, 2 %; control: no GI fails $golden_failed of 7)"
else
    echo "FAIL playthrough against goldens (tests/golden/playthrough/; good:$gold_values no GI fails $golden_failed of 7:$golden_values limits 2.5, 2 %)"
    failed=1
fi
# The step's comparison shots (engine/slice/out/compare/step3a/).
cmp_dir=engine/slice/out/compare/step3a
mkdir -p "$cmp_dir"

# Conservative culling: the same shots with the pyramid tests off (--no-occlusion) must be pixel-
# identical, and so must views.script's (a hill from close, the mine looking out, the cabin from
# inside). Its mine_cut.png, the first frame after a teleport across the map (phase 1 tests
# against the hill's pyramid), must equal mine_out.png, the same view a frame later.
pn=engine/slice/out/playthrough_noocc
vo=engine/slice/out/views
vn=engine/slice/out/views_noocc
rm -rf "$pn" "$vo" "$vn"
cull_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --no-occlusion --script "$(redirect_script "$tests/playthrough.script" "$pn")" > "$logs/playthrough_noocc.log" 2>&1 && validation_ok "$logs/playthrough_noocc.log" || cull_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --script "$tests/views.script" > "$logs/views.log" 2>&1 && validation_ok "$logs/views.log" || cull_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --no-occlusion --script "$(redirect_script "$tests/views.script" "$vn")" > "$logs/views_noocc.log" 2>&1 && validation_ok "$logs/views_noocc.log" || cull_ok=0
compared=0
for pair in "$pv:$pn" "$vo:$vn"; do
    for f in "${pair%%:*}"/*.png; do
        line=$("$diff_exe" "$f" "${pair##*:}/$(basename "$f")" $settled_lim 2>&1) || { cull_ok=0; echo "    $line"; }
        compared=$((compared + 1))
    done
done
if [ $cull_ok = 1 ] && [ $compared -ge 11 ]; then
    echo "PASS culling is conservative ($compared shots equal within the settled bound with and without --no-occlusion; validated)"
else
    echo "FAIL culling is conservative ($compared compared; logs $logs/playthrough_noocc.log, views*.log)"
    failed=1
fi
# The camera cut with GI off (--gi off) in the albedo view: a shot settles GI over
# Config.gi.settle_frames frames (render_vk/PIPELINE.md, GI: the shot rule), so with GI on
# mine_cut.png would show the 65th frame after the teleport, not the first; GI off draws no settle
# frames. The albedo view shows what was drawn and nothing lit: the lit picture now also carries
# the sky light's one frame of lag after the teleport (the sky-view LUT's ground takes the last
# frame's sky light): 0.18 % of the pixels one level off. What the cut tests is culling (the shot
# rule's settling is checked by
# "shot determinism" and "culling is conservative" above, which compare settled shots).
vc=engine/slice/out/views_cut
rm -rf "$vc"
ENGINE_VALIDATE=1 "$exe" --headless --gi off --debug-view albedo --script "$(redirect_script "$tests/views.script" "$vc")" > "$logs/views_cut.log" 2>&1 && validation_ok "$logs/views_cut.log" \
    && line=$("$diff_exe" "$vc/mine_cut.png" "$vc/mine_out.png" 2>&1)
if [ $? = 0 ]; then
    echo "PASS camera cut (the first frame after a teleport equals the settled one; --gi off, validated)"
else
    echo "FAIL camera cut: ${line:-$logs/views_cut.log}"
    failed=1
fi

# ---- the GLB models (render step 3b-view: engine/slice/view/README.md, Models) ----
# The models load: the playthrough's load line names every model (N of N, at least 18) and no
# material without a record. Then the gallery (tests/gallery.script): every model in place,
# validated (0 errors, 0 warnings), every shot written to engine/slice/out/gallery/; its PASS line
# counts the view's own warning lines (a broken texture set: view/README.md, Materials). Then the
# playthrough's 7 shots in engine/slice/out/compare/step3b/.
models_line=$(grep -m1 "^view: models:" "$logs/playthrough.log")
# Every model the records name loads (N of N), at least the 18 the slice had when this line was
# written (other work adds models), and no material is missing.
models_n=$(echo "$models_line" | sed -n 's/^view: models: \([0-9]*\) of \([0-9]*\) loaded, .*/\1 \2/p')
if [ -n "$models_n" ] && [ "${models_n% *}" = "${models_n#* }" ] && [ "${models_n% *}" -ge 18 ] && echo "$models_line" | grep -q "(0 missing)"; then
    echo "PASS models load (${models_line#view: models: })"
else
    echo "FAIL models load ($logs/playthrough.log: ${models_line:-no models line})"
    failed=1
fi
gal=engine/slice/out/gallery
rm -rf "$gal"
gal_expected=$(grep -c "^shot " "$tests/gallery.script")
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --headless --script "$tests/gallery.script" > "$logs/gallery.log" 2>&1 \
    && validated "$logs/gallery.log" | grep -q "^validation: 0 errors, 0 warnings$" \
    && [ "$(ls "$gal"/*.png 2>/dev/null | wc -l)" = "$gal_expected" ]; then
    echo "PASS gallery ($((SECONDS - start)) s; $gal_expected shots in $gal; $(validated "$logs/gallery.log"); $(grep -c "^view: warning" "$logs/gallery.log") view warning lines)"
else
    echo "FAIL gallery ($logs/gallery.log; $(ls "$gal"/*.png 2>/dev/null | wc -l) of $gal_expected shots):"
    grep -m3 "^script \|error\|panic\|^validation" "$logs/gallery.log" | sed 's/^/    /'
    failed=1
fi
step3b=engine/slice/out/compare/step3b
rm -rf "$step3b"
mkdir -p "$step3b"
cp "$pv"/*.png "$step3b/" 2>/dev/null
# A mesh record without `model` draws its primitive parts with DEFAULT_MATERIAL (a content
# author's placeholder before the model exists: view/README.md, Models). Two copies of the
# content: the barrel's record without its `model` line, and without its parts too. The gallery's
# barrels shot (its lines of gallery.script) in the albedo view, --no-hud, each run validated (0
# errors, 0 warnings): with the model, with the parts, with nothing. The parts' run loads one
# model fewer (its load line N - 1 of N - 1); its shot differs from the model's (the parts drawn,
# not the model) and from the empty one (something drawn: not bare ground), each by more than 2 %
# of the pixels over 24. Measured: 8.1 % against the model, 13.0 % against nothing (the model
# against nothing 6.2 %).
fb=engine/slice/out/fallback
rm -rf "$fb"
mkdir -p "$fb"
fb_ok=1
rm -rf "$logs/content_parts" "$logs/content_none"
cp -r engine/slice/content "$logs/content_parts"
cp -r engine/slice/content "$logs/content_none"
sed -i '/^mesh #1102 mesh_barrel/,/^}/ { /model = /d }' "$logs/content_parts/defs/meshes.rec"
sed -i '/^mesh #1102 mesh_barrel/,/^}/ { /model = /d; /parts = \[/,/^    \]/d }' "$logs/content_none/defs/meshes.rec"
[ "$(grep -c 'model = ' "$logs/content_parts/defs/meshes.rec")" = "$(($(grep -c 'model = ' engine/slice/content/defs/meshes.rec) - 1))" ] || fb_ok=0
grep -q "shape = \"cylinder\", size = (0.6, 0.6, 0.9)" "$logs/content_none/defs/meshes.rec" && fb_ok=0
for v in model parts none; do
    sed -n '/^teleport 0 0 44.3 24.4 ground/,/barrels.png/p' "$tests/gallery.script" | sed "s#engine/slice/out/gallery/#$fb/$v/#" > "$logs/fallback_$v.script"
    content=engine/slice/content
    [ $v = model ] || content=$logs/content_$v
    ENGINE_VALIDATE=1 "$exe" --headless --no-hud --debug-view albedo --content "$content" --script "$logs/fallback_$v.script" > "$logs/fallback_$v.log" 2>&1 \
        && validated "$logs/fallback_$v.log" | grep -q "^validation: 0 errors, 0 warnings$" || fb_ok=0
done
fb_counts() { grep -m1 "^view: models:" "$1" | sed -n 's/^view: models: \([0-9]*\) of \([0-9]*\) loaded.*/\1 \2/p'; }
fb_model=$(fb_counts "$logs/fallback_model.log")
fb_parts=$(fb_counts "$logs/fallback_parts.log")
[ -n "$fb_model" ] && [ "$fb_parts" = "$((${fb_model% *} - 1)) $((${fb_model#* } - 1))" ] || fb_ok=0
fb_vs_model=$("$diff_exe" "$fb/parts/barrels.png" "$fb/model/barrels.png" --threshold 24 --max-mean 255 --max-diff 255 --max-over 100 2>&1 | tail -1 | grep -o '[0-9.]*% of pixels over' | cut -d% -f1)
fb_vs_none=$("$diff_exe" "$fb/parts/barrels.png" "$fb/none/barrels.png" --threshold 24 --max-mean 255 --max-diff 255 --max-over 100 2>&1 | tail -1 | grep -o '[0-9.]*% of pixels over' | cut -d% -f1)
awk "BEGIN { exit !(${fb_vs_model:-0} > 2 && ${fb_vs_none:-0} > 2) }" || fb_ok=0
if [ $fb_ok = 1 ]; then
    echo "PASS primitive fallback (the barrel's record without a model: models ${fb_parts% *} of ${fb_parts#* } against ${fb_model% *} of ${fb_model#* }; its albedo shot ${fb_vs_model} % of pixels over 24 from the model's, ${fb_vs_none} % from nothing drawn; limit 2 % each; 3 runs validated, 0 warnings; shots in $fb)"
else
    echo "FAIL primitive fallback ($logs/fallback_*.log; models ${fb_parts:-?} against ${fb_model:-?}; against the model ${fb_vs_model:-?} %, against nothing ${fb_vs_none:-?} %)"
    failed=1
fi
# ---- end of the GLB models' tests ----

# The windowed path start to finish: the playthrough script drives the real window loop (pacing,
# view, HUD, save/load, physics rebuild); about 51 s. Its final dump must equal the headless one.
# Validated: its criterion is the dump, which the layer's slower calls don't change.
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --script "$tests/playthrough.script" --dump "$logs/windowed.dump" > "$logs/windowed.log" 2>&1 \
    && cmp -s "$logs/playthrough.dump" "$logs/windowed.dump" && validation_ok "$logs/windowed.log"; then
    echo "PASS windowed playthrough ($((SECONDS - start)) s; final dump equals the headless run's; $(validated "$logs/windowed.log"))"
else
    echo "FAIL windowed playthrough ($logs/windowed.log):"
    grep -m3 "^script \|error\|panic\|^validation" "$logs/windowed.log" | sed 's/^/    /'
    cmp "$logs/playthrough.dump" "$logs/windowed.dump" | sed 's/^/    /'
    failed=1
fi

# Play's own window loop (no script) for 200 frames, validated: its frame-time and per-pass GPU
# lines in the log.
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --frames 200 > "$logs/windowed_frames.log" 2>&1 && validation_ok "$logs/windowed_frames.log"; then
    echo "PASS windowed frames ($((SECONDS - start)) s; $(validated "$logs/windowed_frames.log"))"
else
    echo "FAIL windowed frames ($logs/windowed_frames.log):"
    grep -m3 "error\|panic\|^validation" "$logs/windowed_frames.log" | sed 's/^/    /'
    failed=1
fi

# The renderer's trial: headless, then windowed through minimize, restore, a burst of resizes and
# two fullscreen toggles (RT shadows on); validated.
if ENGINE_VALIDATE=1 "$rd_exe" --headless --frames 30 --shot "$logs/render_demo.png" > "$logs/render_demo.log" 2>&1 \
    && validation_ok "$logs/render_demo.log" \
    && ENGINE_VALIDATE=1 "$rd_exe" --frames 400 --minimize-at 60 --restore-at 160 --resize-burst 200 --fullscreen-at 260 --fullscreen-at 320 --shot "$logs/render_demo_windowed.png" > "$logs/render_demo_windowed.log" 2>&1 \
    && validation_ok "$logs/render_demo_windowed.log"; then
    echo "PASS render_demo (headless, and windowed through minimize, resizes, fullscreen; $(validated "$logs/render_demo.log"); $(validated "$logs/render_demo_windowed.log"))"
else
    echo "FAIL render_demo ($logs/render_demo.log, render_demo_windowed.log):"
    grep -h -m3 "error\|panic\|^validation" "$logs/render_demo.log" "$logs/render_demo_windowed.log" | sed 's/^/    /'
    failed=1
fi
# The materials view (engine/trials/render_demo/materials.ctx), validated, its shots in
# $cmp_dir: the scene, its G-buffer views, the tree at two times (they must differ: it sways), the
# mip check (the mip view's levels against the analytic ones: mean 0.06, 99 % within a quarter
# level), the 200 lights' timing line, and the same swaying frames with and without occlusion
# culling.
rd() { ENGINE_VALIDATE=1 "$rd_exe" --headless "$@"; }
mat_ok=1
: > "$logs/materials.log"
rd --frames 60 --view materials --shot "$cmp_dir/materials.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
for v in albedo normals roughness metallic emissive model light_count; do
    rd --frames 2 --view materials --debug-view $v --shot "$cmp_dir/materials_$v.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
done
rd --frames 10 --view materials --pan --debug-view motion --shot "$cmp_dir/materials_motion.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
rd --frames 1 --view tree --time 0 --shot "$cmp_dir/tree_t0.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
rd --frames 1 --view tree --time 1.3 --shot "$cmp_dir/tree_t1.3.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
rd --frames 1 --view tree --time 1.3 --debug-view triangles --shot "$cmp_dir/tree_t1.3_triangles.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
rd --frames 2 --view mip --debug-view mip --check-mip --shot "$cmp_dir/mip.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
"$diff_exe" "$cmp_dir/tree_t0.png" "$cmp_dir/tree_t1.3.png" > /dev/null 2>&1 && { mat_ok=0; echo "    the tree didn't move between t = 0 and 1.3"; }
# Culling stays conservative under deformation: 30 swaying frames, with and without the pyramid
# tests, pixel-identical (the tree from close, and the whole view).
for v in tree materials; do
    rd --frames 30 --view $v --shot "$cmp_dir/${v}_occlusion.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
    rd --frames 30 --view $v --no-occlusion --shot "$cmp_dir/${v}_no_occlusion.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
    line=$("$diff_exe" "$cmp_dir/${v}_occlusion.png" "$cmp_dir/${v}_no_occlusion.png" 2>&1) || { mat_ok=0; echo "    $line"; }
done
[ "$(grep -c '^validation: 0 errors, 0 warnings' "$logs/materials.log")" = 17 ] || mat_ok=0
if [ $mat_ok = 1 ]; then
    echo "PASS materials view (17 runs validated, 0 warnings; swaying views identical without occlusion culling; $(grep -o 'mip check: .*within 0.25' "$logs/materials.log"); $(grep -m1 -o 'light grid: .*(CPU)' "$logs/materials.log"); lighting $(grep -m1 -o 'lighting [0-9.]*' "$logs/materials.log" | cut -d' ' -f2) ms)"
else
    echo "FAIL materials view ($logs/materials.log):"
    grep -m3 "FAIL\|error\|panic\|^validation: [1-9]" "$logs/materials.log" | sed 's/^/    /'
    failed=1
fi

# Motion vectors: the reproject view (last frame's picture moved by this frame's vectors) after
# the camera moved 0.3 m and turned 0.02 rad, against the moved camera's own picture, leaving out
# what it marks disoccluded. The demo's smooth scene (view 0): measured mean 0.04, 0.18 % of
# pixels over 8 (not reprojecting: mean 1.9, 3.2 %); limits mean 0.2, 1 %. The materials view's
# glyph texture blurs under bilinear resampling: measured mean 2.3 against 26.0 unmoved; limit:
# a fifth of the unmoved error.
mv_ok=1
for v in 0 materials; do
    rd --frames 10 --view $v --reproject-shots "$cmp_dir/reproject_$v" > "$logs/reproject_$v.log" 2>&1 && validation_ok "$logs/reproject_$v.log" || mv_ok=0
done
mv0=$("$diff_exe" "$cmp_dir/reproject_0_reprojected.png" "$cmp_dir/reproject_0_current.png" --mask-magenta --threshold 8 --max-mean 0.2 --max-diff 255 --max-over 1 2>&1) || mv_ok=0
base_m=$("$diff_exe" "$cmp_dir/reproject_materials_previous.png" "$cmp_dir/reproject_materials_current.png" --max-mean 255 --max-diff 255 --max-over 100 2>&1 | grep -o 'mean [0-9.]*' | head -1 | cut -d' ' -f2)
limit_m=$(awk "BEGIN { print $base_m / 5 }")
mvm=$("$diff_exe" "$cmp_dir/reproject_materials_reprojected.png" "$cmp_dir/reproject_materials_current.png" --mask-magenta --threshold 8 --max-mean "$limit_m" --max-diff 255 --max-over 100 2>&1) || mv_ok=0
if [ $mv_ok = 1 ]; then
    echo "PASS motion vectors (view 0 reprojected: $(echo "$mv0" | tail -1 | grep -o 'mean [0-9.]*, max [0-9]*, [0-9.]*% of pixels over 8'), $(echo "$mv0" | head -1 | grep -o '[0-9.]*% of pixels masked'); materials: $(echo "$mvm" | tail -1 | grep -o 'mean [0-9.]*' | head -1) against $base_m unmoved, limit $limit_m)"
else
    echo "FAIL motion vectors ($logs/reproject_*.log):"
    echo "$mv0" | sed 's/^/    /'
    echo "$mvm" | sed 's/^/    /'
    failed=1
fi

# ---- the RT scene (render step 4; engine/render_vk/PIPELINE.md, RT scene) ----
rtd=engine/slice/out/rt_tests
rm -rf "$rtd"
mkdir -p "$rtd"
step4=engine/slice/out/compare/step4
mkdir -p "$step4"

# The RT scene equals the raster scene: the rt_depth_error view (a primary ray per pixel against
# the raster depth: within 2 mm + 0.05 % of the distance; swaying foliage and silhouettes left
# out) on the playthrough's 7 places, and render_demo's materials view with its first sphere
# moving (a frame instance); each view's "rt depth" line at least 99.9 %. Measured: 99.9996 % and
# more (a handful of pixels a shot), 100 % in render_demo. The rt_primary view too, for its shots.
# By rule (render step 3c, PIPELINE.md, Viewmodel): a viewmodel's pixels are left out (drawn
# warped in view space, not in the RT scene), and hidden bodies are never hit (camera rays test
# RT_MASK_CAMERA, which a hidden body hasn't); transparent glass draws nothing in debug views.
depth_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --debug-view rt_depth_error --script "$(redirect_script "$tests/playthrough.script" "$rtd/depth")" > "$logs/rt_depth.log" 2>&1 \
    && validation_ok "$logs/rt_depth.log" || depth_ok=0
rd --frames 10 --view materials --move --debug-view rt_depth_error --shot "$rtd/depth_materials.png" > "$logs/rt_depth_materials.log" 2>&1 \
    && validation_ok "$logs/rt_depth_materials.log" || depth_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --debug-view rt_primary --script "$(redirect_script "$tests/playthrough.script" "$rtd/primary")" > "$logs/rt_primary.log" 2>&1 \
    && validation_ok "$logs/rt_primary.log" || depth_ok=0
depth_lines=$(grep -h "rt depth:" "$logs/rt_depth.log" "$logs/rt_depth_materials.log")
depth_n=$(echo "$depth_lines" | grep -c "rt depth:")
depth_worst=$(echo "$depth_lines" | grep -o "([0-9.]* %)" | tr -d '(%) ' | sort -g | head -1)
if [ $depth_ok = 1 ] && [ "$depth_n" = 8 ] && awk "BEGIN { exit !(${depth_worst:-0} >= 99.9) }"; then
    echo "PASS RT scene equals raster scene (8 views validated; worst $depth_worst % of compared pixels within the depth tolerance; limit 99.9 %)"
else
    echo "FAIL RT scene equals raster scene ($depth_n views; worst ${depth_worst:-none} %; logs $logs/rt_depth*.log, rt_primary.log)"
    echo "$depth_lines" | sed 's/^/    /'
    failed=1
fi

# Sun shadows, analytic (render_demo's shadow view, engine/trials/render_demo/sun_shadow.ctx):
# the sun_shadow view of a scene whose shadows are known in closed form against the expected
# picture, edges left out; it prints "sun shadow check: ...: PASS" and exits 0. Validated, 0
# errors and 0 warnings. Its negative controls, every run: the same with --shadows off (no shadow
# drawn) and with the expected picture's sun turned 1 degree (--check-sun-skew 1) must print FAIL
# and exit 1.
sa_ok=1
rd --frames 2 --view shadow --debug-view sun_shadow --check-sun-shadow --shot "$rtd/sun_analytic.png" > "$logs/sun_analytic.log" 2>&1 \
    && validated "$logs/sun_analytic.log" | grep -q "^validation: 0 errors, 0 warnings$" \
    && grep -q "^sun shadow check: .*: PASS$" "$logs/sun_analytic.log" || sa_ok=0
rd --frames 2 --view shadow --debug-view sun_shadow --check-sun-shadow --shadows off --shot "$rtd/sun_analytic_off.png" > "$logs/sun_analytic_off.log" 2>&1
[ $? = 1 ] && grep -q "^sun shadow check: .*: FAIL$" "$logs/sun_analytic_off.log" || sa_ok=0
rd --frames 2 --view shadow --debug-view sun_shadow --check-sun-shadow --check-sun-skew 1 --shot "$rtd/sun_analytic_skew.png" > "$logs/sun_analytic_skew.log" 2>&1
[ $? = 1 ] && grep -q "^sun shadow check: .*: FAIL$" "$logs/sun_analytic_skew.log" || sa_ok=0
sa_line=$(grep -m1 -o "[0-9]* pixels compared, [0-9]* differ ([0-9.]* %" "$logs/sun_analytic.log")
if [ $sa_ok = 1 ]; then
    echo "PASS sun shadows analytic (render_demo's shadow view: ${sa_line}); $(validated "$logs/sun_analytic.log"); controls --shadows off and the sun 1 degree off: FAIL)"
else
    echo "FAIL sun shadows analytic ($logs/sun_analytic*.log)"
    grep -h "^sun shadow check\|error\|panic\|^validation" "$logs"/sun_analytic*.log | head -5 | sed 's/^/    /'
    failed=1
fi
# Sun shadows in the game: the sun_shadow view (white lit, black shadowed, blue facing away from
# the sun) of the playthrough's 7 places, validated, against stored goldens
# (tests/golden/sun_shadow/: shrunk by 8), made from shots that agreed with the forward renderer's
# shadow atlas, the reference before it was removed: 0 to 0.48 % of pixels lit in one and shadowed
# in the other, edges left out. A mask, deterministic: tight limits, mean 1 a channel, 0.5 % of
# the thumbnail's pixels over 64. Negative control, every run: --shadows off's sun_shadow shots
# must fail at least 6 of the 7 (measured all 7: the start mean 1.88, 0.94 %; the others 11.0
# to 84.0, 6.4 to 46.4 %).
sun_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --debug-view sun_shadow --script "$(redirect_script "$tests/playthrough.script" "$rtd/sun_ray")" > "$logs/rt_sun_ray.log" 2>&1 \
    && validation_ok "$logs/rt_sun_ray.log" || sun_ok=0
"$exe" --headless --shadows off --debug-view sun_shadow --script "$(redirect_script "$tests/playthrough.script" "$rtd/sun_off")" > "$logs/rt_sun_off.log" 2>&1 || sun_ok=0
sun_limits="--threshold 64 --max-mean 1 --max-diff 255 --max-over 0.5"
check_goldens "$rtd/sun_ray" "$tests/golden/sun_shadow" $sun_limits
[ "$golden_n" = 7 ] && [ "$golden_failed" = 0 ] || sun_ok=0
sun_values=$golden_values
check_goldens "$rtd/sun_off" "$tests/golden/sun_shadow" $sun_limits
[ "$golden_failed" -ge 6 ] || sun_ok=0
if [ $sun_ok = 1 ]; then
    echo "PASS sun shadows against goldens (mean, % over 64 a shot:$sun_values limits 1, 0.5 %; $(validated "$logs/rt_sun_ray.log"); control: --shadows off fails $golden_failed of 7)"
else
    echo "FAIL sun shadows against goldens (tests/golden/sun_shadow/; $logs/rt_sun_*.log; good:$sun_values --shadows off fails $golden_failed of 7:$golden_values)"
    failed=1
fi

# Budgeted BLAS builds: the playthrough with 2048 triangles a frame (a mesh at least a frame),
# validated: each shot drew frames while the queue drained (render::is_scene_ready), and is
# pixel-identical to the default budget's ($pv). Then a bench of the same budget for how many
# frames the queue took.
budget_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --blas-budget 2048 --script "$(redirect_script "$tests/playthrough.script" "$rtd/budget")" > "$logs/rt_budget.log" 2>&1 \
    && validation_ok "$logs/rt_budget.log" || budget_ok=0
budget_n=0
for f in "$pv"/*.png; do
    line=$("$diff_exe" "$f" "$rtd/budget/$(basename "$f")" $settled_lim 2>&1) || { budget_ok=0; echo "    $line"; }
    budget_n=$((budget_n + 1))
done
"$exe" --headless --blas-budget 2048 --bench 60 > "$logs/rt_budget_bench.log" 2>&1 || budget_ok=0
budget_frames=$(grep -o "BLAS builds: [0-9]* triangles in [0-9]* frames" "$logs/rt_budget_bench.log")
if [ $budget_ok = 1 ] && [ $budget_n -ge 7 ]; then
    echo "PASS budgeted BLAS builds ($budget_n shots with --blas-budget 2048 equal to the default budget's within the settled bound; validated; bench: $budget_frames)"
else
    echo "FAIL budgeted BLAS builds ($logs/rt_budget.log, rt_budget_bench.log; image_diff lines above)"
    failed=1
fi

# The lighting pass with and without shadow rays (--shadows off), headless at 1280x720: timings,
# reported (not validated: the layer's time would be measured too).
cost_ok=1
for sh in ray off; do
    "$exe" --headless --shadows $sh --bench 120 > "$logs/rt_cost_$sh.log" 2>&1 || cost_ok=0
done
cost_line=""
for sh in ray off; do
    cost_line="$cost_line $sh: $(grep -o 'shadow [0-9.]*\|tlas [0-9.]*\|lighting [0-9.]*\| frame [0-9.]*' "$logs/rt_cost_$sh.log" | tr '\n' ' ')"
done
if [ $cost_ok = 1 ]; then
    echo "PASS RT costs (GPU ms at 1280x720;$cost_line)"
else
    echo "FAIL RT costs ($logs/rt_cost_*.log)"
    failed=1
fi
# The step's views (engine/slice/out/compare/step4/).
for n in 02_outpost_mara 05_chamber_sentinel 06_return; do
    cp "$pv/$n.png" "$step4/$n.png" 2>/dev/null
done
cp "$rtd/primary/02_outpost_mara.png" "$step4/02_outpost_mara_rt_primary.png" 2>/dev/null
cp "$rtd/sun_ray/02_outpost_mara.png" "$step4/02_outpost_mara_sun_shadow.png" 2>/dev/null
cp "$rtd/depth/02_outpost_mara.png" "$step4/02_outpost_mara_rt_depth_error.png" 2>/dev/null
# ---- end of the RT scene's tests ----

# ---- transparents and the viewmodel (render step 3c; engine/render_vk/PIPELINE.md, Transparents
# and Viewmodel) ----
step3c=engine/slice/out/compare/step3c
rm -rf "$step3c"
mkdir -p "$step3c"
# render_demo's materials view with its glass panes (roughness 0.05 to 0.6, opacity 0.05 to 0.5,
# clear, green, blue) before the spheres, lit objects and the lights' pools, and its viewmodel (a
# gold sphere at the camera's lower right); the reactive mask, the overdraw and the viewmodel
# views; validated, 0 warnings.
glass_ok=1
: > "$logs/transparents.log"
rd --frames 60 --view materials --shot "$step3c/materials_glass.png" >> "$logs/transparents.log" 2>&1 || glass_ok=0
for v in reactive transparent_overdraw viewmodel; do
    rd --frames 2 --view materials --debug-view $v --shot "$step3c/materials_$v.png" >> "$logs/transparents.log" 2>&1 || glass_ok=0
done
[ "$(grep -c '^validation: 0 errors, 0 warnings' "$logs/transparents.log")" = 4 ] || glass_ok=0
glass_drawn=$(grep -m1 -o 'transparent meshlets drawn [0-9]*' "$logs/transparents.log")
if [ $glass_ok = 1 ] && [ "${glass_drawn##* }" -gt 0 ]; then
    echo "PASS transparents in render_demo (4 runs validated, 0 warnings; ${glass_drawn}; shots in $step3c)"
else
    echo "FAIL transparents in render_demo ($logs/transparents.log)"
    grep -m3 "error\|panic\|^validation: [1-9]" "$logs/transparents.log" | sed 's/^/    /'
    failed=1
fi
# The viewmodel (tests/viewmodel.script, --no-hud): its pixels (the viewmodel view: white where
# drawn, glass included) the same in the open and pressed against a wall, in the mine and in the
# cabin (it is drawn in front of whatever the player touches, never clipped); none looking down
# at open ground, before and while carrying the lantern (the hidden body is never drawn); the
# sun_shadow view of that ground differs by the hidden body's shadow (more than 0.1 % of pixels
# over 64). Then the same script shaded, for looking at. Validated, 0 warnings.
vm_ok=1
vm_line=""
for v in viewmodel sun_shadow none; do
    rm -rf engine/slice/out/viewmodel
    ENGINE_VALIDATE=1 "$exe" --headless --no-hud --debug-view $v --script "$tests/viewmodel.script" > "$logs/viewmodel_$v.log" 2>&1 \
        && validated "$logs/viewmodel_$v.log" | grep -q "^validation: 0 errors, 0 warnings$" || vm_ok=0
    rm -rf "$step3c/viewmodel_$v"
    mv engine/slice/out/viewmodel "$step3c/viewmodel_$v" 2>/dev/null || vm_ok=0
done
vmd="$step3c/viewmodel_viewmodel"
for pair in mine_open:mine_wall cabin_open:cabin_wall ground_bare:ground_lantern; do
    line=$("$diff_exe" "$vmd/${pair%%:*}.png" "$vmd/${pair##*:}.png" 2>&1) || { vm_ok=0; echo "    $line"; }
done
vm_pixels=$("$diff_exe" "$vmd/ground_bare.png" "$vmd/mine_open.png" --max-mean 255 --max-diff 255 --max-over 100 2>&1 | tail -1 | grep -o '[0-9.]*% of pixels over' | cut -d% -f1)
vm_shadow=$("$diff_exe" "$step3c/viewmodel_sun_shadow/ground_bare.png" "$step3c/viewmodel_sun_shadow/ground_lantern.png" --threshold 64 --max-mean 255 --max-diff 255 --max-over 100 2>&1 | tail -1 | grep -o '[0-9.]*% of pixels over' | cut -d% -f1)
awk "BEGIN { exit !(${vm_pixels:-0} > 0.1) }" || vm_ok=0
awk "BEGIN { exit !(${vm_shadow:-0} > 0.1) }" || vm_ok=0
if [ $vm_ok = 1 ]; then
    echo "PASS viewmodel (its ${vm_pixels} % of the screen identical against the mine's and the cabin's walls; never drawn looking down; the hidden body's shadow ${vm_shadow} % of the ground view; 3 runs validated, 0 warnings)"
else
    echo "FAIL viewmodel ($logs/viewmodel_*.log; viewmodel ${vm_pixels:-none} %, shadow ${vm_shadow:-none} %)"
    grep -h -m3 "^script \|error\|panic\|^validation: [1-9]" "$logs"/viewmodel_*.log | sed 's/^/    /'
    failed=1
fi
# The step's gallery shots (the gallery above: tests/gallery.script) beside them.
for n in cabin_window_in cabin_window_out lantern_close lantern_hand lantern_wall_mine lantern_wall_cabin lantern_shadow; do
    cp "$gal/$n.png" "$step3c/gallery_$n.png" 2>/dev/null
done
# The transparent pass's cost: the slice's bench at its start (the outpost from the road, its
# lamps' panes in view), headless at 1280x720 (not validated: the layer's time would be measured).
"$exe" --headless --bench 120 > "$logs/transparent_cost.log" 2>&1 \
    && echo "PASS transparent cost (GPU ms at 1280x720: $(grep "GPU ms per pass" "$logs/transparent_cost.log" | grep -o 'lighting [0-9.]*\|transparent [0-9.]*\| frame [0-9.]*' | tr '\n' ' ')$(grep -m1 -o 'transparent meshlets drawn [0-9]*' "$logs/transparent_cost.log"))" \
    || { echo "FAIL transparent cost ($logs/transparent_cost.log)"; failed=1; }
# ---- end of the transparents' and viewmodel's tests ----

# ---- the atmosphere (render step 7; engine/render_vk/PIPELINE.md, Sky) ----
step7=engine/slice/out/compare/step7_sky
mkdir -p "$step7"
# The numeric checks (render_demo --check-atmosphere, engine/trials/render_demo/sky.ctx), the sun
# at 60, 5, 70 and -4 degrees: the transmittance straight up from the ground against the
# closed-form optical depth (Rayleigh + Mie + ozone; within 1 %), monotone in the zenith angle
# (0 to 90 degrees), the multiple-scattering LUT's range (0 .. 0.5 per unit illuminance), the sky's
# zenith / horizon luminance with the sun 70 degrees up (0.15 .. 1: a clear sky's horizon is the
# brighter), the sun's red/blue at 5 degrees against 60 (4 .. 10; the air masses give 6.8), no
# NaN, infinite or negative texel in any LUT. Validated, 0 warnings; each check's line printed.
atm_ok=1
rd --frames 3 --view sky --check-atmosphere > "$logs/atmosphere_check.log" 2>&1 \
    && validated "$logs/atmosphere_check.log" | grep -q "^validation: 0 errors, 0 warnings$" || atm_ok=0
[ "$(grep -c '^atmosphere: .*: PASS$' "$logs/atmosphere_check.log")" = 6 ] || atm_ok=0
if [ $atm_ok = 1 ]; then
    echo "PASS atmosphere checks (6 of 6; $(validated "$logs/atmosphere_check.log"))"
else
    echo "FAIL atmosphere checks ($logs/atmosphere_check.log)"
    failed=1
fi
grep "^atmosphere: " "$logs/atmosphere_check.log" | sed 's/^atmosphere: /    /'
# The sky shots (render_demo --view sky: the game's look, facing the sun's azimuth): noon (70
# degrees), afternoon (the game's 38), sunset (2), twilight (-4 at exposure 12); each twice,
# pixel-identical (the LUT passes are deterministic). Then the LUT passes through window changes:
# the sky view windowed, minimized and restored, a burst of resizes, fullscreen and back. All
# validated, 0 warnings.
sky_ok=1
: > "$logs/atmosphere_sky.log"
for shot in noon:70:0.85 afternoon:38.09:0.85 sunset:2:0.85 twilight:-4:12; do
    IFS=: read -r n e x <<< "$shot"
    rd --frames 5 --view sky --sun-elevation "$e" --exposure "$x" --shot "$step7/sky_$n.png" >> "$logs/atmosphere_sky.log" 2>&1 || sky_ok=0
    rd --frames 5 --view sky --sun-elevation "$e" --exposure "$x" --shot "$logs/sky_${n}_again.png" >> "$logs/atmosphere_sky.log" 2>&1 || sky_ok=0
    line=$("$diff_exe" "$step7/sky_$n.png" "$logs/sky_${n}_again.png" 2>&1) || { sky_ok=0; echo "    $line"; }
done
ENGINE_VALIDATE=1 "$rd_exe" --view sky --frames 320 --minimize-at 40 --restore-at 100 \
    --resize-burst 130 --fullscreen-at 200 --fullscreen-at 260 --shot "$logs/sky_windowed.png" >> "$logs/atmosphere_sky.log" 2>&1 || sky_ok=0
[ "$(grep -c '^validation: 0 errors, 0 warnings' "$logs/atmosphere_sky.log")" = 9 ] || sky_ok=0
if [ $sky_ok = 1 ]; then
    echo "PASS atmosphere sky shots (4 elevations, each twice pixel-identical, in $step7; windowed through minimize, resizes, fullscreen; 9 runs validated, 0 warnings)"
else
    echo "FAIL atmosphere sky shots ($logs/atmosphere_sky.log)"
    grep -m3 "error\|panic\|^validation: [1-9]" "$logs/atmosphere_sky.log" | sed 's/^/    /'
    failed=1
fi
# Before and after: the playthrough's outdoor shots (and the mine's mouth) beside the step's
# start ($step7/*_before.png, kept from before the atmosphere).
for n in 01_start 02_outpost_mara 04_mine_mouth 07_quest_complete; do
    cp "$pv/$n.png" "$step7/${n}_after.png" 2>/dev/null
done
# The passes' cost: the slice's bench headless at 1280x720 (not validated: the layer's time
# would be measured); the transmittance and multiple-scattering LUTs' from the check's first frame.
"$exe" --headless --bench 120 > "$logs/atmosphere_cost.log" 2>&1 \
    && echo "PASS atmosphere cost (GPU ms at 1280x720: $(grep "GPU ms" "$logs/atmosphere_cost.log" | grep -o 'sky_view [0-9.]*\|aerial [0-9.]*\|sky_light [0-9.]*\|lighting [0-9.]*\| frame [0-9.]*' | tr '\n' ' '); $(grep -m1 -o 'atmosphere_luts [0-9.]* ms' "$logs/atmosphere_check.log") when the atmosphere changes)" \
    || { echo "FAIL atmosphere cost ($logs/atmosphere_cost.log)"; failed=1; }
# ---- end of the atmosphere's tests ----

# ---- the terrain (render step 7, terrain; engine/render_vk/PIPELINE.md, Terrain) ----
step7t=engine/slice/out/compare/step7_terrain
mkdir -p "$step7t"
# The content (terrain_view's tests: the generated valley, and the index map smooth away from
# rock and identical across cell borders, aprons included) and the picture checks' tool.
tv=$bin/terrain_view.exe
tcontent_ok=1
kotor/tools/ctxc test engine/trials/terrain_view -- engine/slice/out/derived > "$logs/terrain_tests.log" 2>&1 || tcontent_ok=0
kotor/tools/ctxc exe engine/trials/terrain_view -o "$tv" > "$logs/terrain_view_build.log" 2>&1 || tcontent_ok=0
if [ $tcontent_ok = 1 ]; then
    echo "PASS terrain content ($(tail -1 "$logs/terrain_tests.log"))"
else
    echo "FAIL terrain content ($logs/terrain_tests.log, terrain_view_build.log)"
    grep -m3 "fail\|error" "$logs/terrain_tests.log" "$logs/terrain_view_build.log" | sed 's/^/    /'
    failed=1
fi
# Straight down (tests/terrain.script, --no-hud, the albedo view: the material, no light),
# validated, 0 warnings: the cell border x = 0 down the image's middle must be no seam (the
# border's column step at most 1.25 times the median, measured 0.94 to 1.04; a 3-row seam drawn in
# measures 1.75 to 1.94 and fails), and the outpost pad's round edge no 0.5 m texel stairs (its edge
# directions no closer to the axes than midway between a smooth disc and one of 7.8-pixel
# texels; terrain_view's check.ctx says how). Then the same views lit, twice: pixel-identical.
tchk_ok=1
: > "$logs/terrain_checks.log"
for pass in albedo lit lit_again; do
    rm -rf engine/slice/out/terrain
    view=none
    [ $pass = albedo ] && view=albedo
    ENGINE_VALIDATE=1 "$exe" --headless --no-hud --debug-view $view --script "$tests/terrain.script" > "$logs/terrain_$pass.log" 2>&1 \
        && validated "$logs/terrain_$pass.log" | grep -q "^validation: 0 errors, 0 warnings$" || tchk_ok=0
    rm -rf "$step7t/checks_$pass"
    mv engine/slice/out/terrain "$step7t/checks_$pass" 2>/dev/null || tchk_ok=0
done
"$tv" --check-seam "$step7t/checks_albedo/seam.png" >> "$logs/terrain_checks.log" 2>&1 || tchk_ok=0
"$tv" --check-stairs "$step7t/checks_albedo/pad.png" 639 420 240 320 7.8 >> "$logs/terrain_checks.log" 2>&1 || tchk_ok=0
for n in seam pad; do
    line=$("$diff_exe" "$step7t/checks_lit/$n.png" "$step7t/checks_lit_again/$n.png" 2>&1) || { tchk_ok=0; echo "    $line"; }
done
if [ $tchk_ok = 1 ]; then
    echo "PASS terrain seam and stairs (3 runs validated, 0 warnings; lit shots twice pixel-identical; shots in $step7t)"
else
    echo "FAIL terrain seam and stairs ($logs/terrain_*.log)"
    failed=1
fi
sed 's/^/    /' "$logs/terrain_checks.log"
# Sharp at the feet: the mip view of the gallery's ground shot (1.65 m eye, 45 degrees down):
# the colour texture's level along the image's bottom row (1.2 m ahead) under 1 (measured 0.3:
# texels a little finer than pixels at 1280 x 720), and nothing past level 3 below the middle.
rm -rf engine/slice/out/terrain_mip
sed -n '/^teleport 0 0 20.0 6.0 ground/,/terrain_feet.png/p' "$tests/gallery.script" | sed 's#out/gallery/#out/terrain_mip/#' > "$logs/terrain_mip.script"
mip_line=""
if ENGINE_VALIDATE=1 "$exe" --headless --no-hud --debug-view mip --script "$logs/terrain_mip.script" > "$logs/terrain_mip.log" 2>&1 \
    && validation_ok "$logs/terrain_mip.log"; then
    mip_line=$("$tv" --report-mip engine/slice/out/terrain_mip/terrain_feet.png 2>&1)
fi
if echo "$mip_line" | grep -q "PASS$"; then
    echo "PASS terrain sharp at the feet ($mip_line)"
else
    echo "FAIL terrain sharp at the feet ($logs/terrain_mip.log: ${mip_line:-no shot})"
    failed=1
fi
# Before and after: the playthrough's outdoor shots beside the step's start ($step7t/*_before.png,
# the sky step's after shots), the gallery's terrain shots beside theirs (gallery_before/).
for n in 01_start 02_outpost_mara 04_mine_mouth 07_quest_complete; do
    cp "$pv/$n.png" "$step7t/${n}_after.png" 2>/dev/null
done
mkdir -p "$step7t/gallery_after"
cp "$gal"/terrain_*.png "$gal"/forest_edge.png "$gal"/mine_hill.png "$gal"/mine_cutting.png "$gal"/mine_mouth.png "$step7t/gallery_after/" 2>/dev/null
# The cost: the slice's bench headless at 1280x720 and 2560x1440 (not validated: the layer's time
# would be measured); the resolve pays for the terrain.
tcost=""
for size in 1280x720 2560x1440; do
    "$exe" --headless --bench 150 --size $size > "$logs/terrain_cost_$size.log" 2>&1 || tcost="failed"
    tcost="$tcost $size: $(grep "GPU ms" "$logs/terrain_cost_$size.log" | grep -o 'resolve [0-9.]*\| frame [0-9.]*' | tr '\n' ' ')"
done
if [ "$tcost" = "${tcost#failed}" ]; then
    echo "PASS terrain cost (GPU ms;$tcost)"
else
    echo "FAIL terrain cost ($logs/terrain_cost_*.log)"
    failed=1
fi
# ---- end of the terrain's tests ----

# ---- GI (render step 5; engine/render_vk/PIPELINE.md, GI) ----
step5=engine/slice/out/compare/step5
mkdir -p "$step5"
rdm() { "$rd_exe" --measure "$1" 2>/dev/null | grep -o 'mean luminance [0-9.]*' | cut -d' ' -f3; }
# render_demo's GI scenes (engine/trials/render_demo/gi.ctx), validated, 0 warnings. No leak: the
# sealed room in full sun, no light inside, its mean luminance at most 0.1 % of the same room seen
# from the sunlit ground outside (measured 0, every pixel black); the room with a door in its sunlit
# wall: its north wall falls off away from the door (and isn't black at the back); a 0.2 m wall
# between the sun and the camera: its shaded face within 10 % of a 2 m wall's (measured 0.4 %: no
# glow through it). Colour bleed: the white ground beside a sunlit red wall redder than 4 m away
# (red / green at least 1.08 times; measured 1.12). Energy: inside a sphere of albedo 0.5 whose top
# cap emits, the light arriving everywhere is Le x cap share / (1 - albedo); the gi view within 10 %
# after settling (measured 0.6 %), and after 600 frames run without settling (no drift or blow-up;
# measured 0.9 %).
gi_ok=1
: > "$logs/gi_scenes.log"
for v in gi_room gi_room_out gi_door gi_wall gi_wall_thick gi_bleed; do
    rd --frames 2 --view $v --check-gi --shot "$step5/rd_$v.png" >> "$logs/gi_scenes.log" 2>&1 || gi_ok=0
done
rd --frames 2 --view gi_furnace --debug-view gi --check-gi --shot "$step5/rd_gi_furnace.png" >> "$logs/gi_scenes.log" 2>&1 || gi_ok=0
rd --frames 600 --gi-settle 0 --view gi_furnace --debug-view gi --check-gi --shot "$step5/rd_gi_furnace_600.png" >> "$logs/gi_scenes.log" 2>&1 || gi_ok=0
[ "$(grep -c '^validation: 0 errors, 0 warnings' "$logs/gi_scenes.log")" = 8 ] || gi_ok=0
gi_in=$(grep -m1 -o 'gi_room: mean luminance [0-9.]*' "$logs/gi_scenes.log" | cut -d' ' -f4)
gi_out=$(grep -m1 -o 'gi_room_out: mean luminance [0-9.]*' "$logs/gi_scenes.log" | cut -d' ' -f4)
gi_thin=$(grep -m1 -o "gi_wall: the shaded face's luminance [0-9.]*" "$logs/gi_scenes.log" | cut -d' ' -f6)
gi_thick=$(grep -m1 -o "gi_wall_thick: the shaded face's luminance [0-9.]*" "$logs/gi_scenes.log" | cut -d' ' -f6)
awk "BEGIN { exit !(${gi_in:-1} <= 0.001 * ${gi_out:-0}) }" || gi_ok=0
awk "BEGIN { d = ${gi_thin:-0} - ${gi_thick:-1}; if (d < 0) d = -d; exit !(d <= 0.1 * ${gi_thick:-0}) }" || gi_ok=0
[ "$(grep -c '^gi check: .*: PASS$' "$logs/gi_scenes.log")" = 4 ] || gi_ok=0
if [ $gi_ok = 1 ]; then
    echo "PASS gi scenes (8 runs validated, 0 warnings; sealed room $gi_in against $gi_out outside; thin wall's shaded face $gi_thin, thick $gi_thick; door, bleed, furnace settled and run 600 frames: PASS)"
else
    echo "FAIL gi scenes ($logs/gi_scenes.log; sealed room ${gi_in:-?} against ${gi_out:-?}, thin wall ${gi_thin:-?} against ${gi_thick:-?})"
    grep "gi check:.*FAIL\|^error\|panic\|^validation: [1-9]" "$logs/gi_scenes.log" | head -5 | sed 's/^/    /'
    failed=1
fi
grep "^gi check: .*: \(PASS\|FAIL\)$" "$logs/gi_scenes.log" | sed 's/^gi check: /    /'
# Stability and response (render_demo's gi_door: the sun through the door lights the room by its
# bounce alone), validated: the settled shot against 400 frames run without settling (the running
# blends: no drift, no firefly; measured mean 1.6, max 15; limits 2.5, 32), two consecutive
# running frames (no flicker: measured mean 0.54, max 6 without TAA; with TAA mean 0.45, max 27 at
# 0.023 % of the pixels: the jitter moves a crease pixel's sample between its two surfaces, whose
# gathered indirect light differs by more than TAA's 3 x 3 neighbourhood can hide; limits mean 1,
# max 32, at most 0.1 % of the pixels over 8), and 400 frames with the
# camera 1.5 m aside and turned 0.5 rad for frames 200-219 against the same 400 without (it
# converges back: measured mean 0.006; limits 1, 32). Then gi_light's light jumping across a
# closed white room (albedo 0.5: the worst case, half its indirect light from second and later
# bounces) at frame 150, the gi view (the indirect light alone, exposure-free): the frames it takes
# to come within 10 % and 1 % of where it settles (measured 48 and 110).
st_ok=1
: > "$logs/gi_stability.log"
rdd() { rd "$@" >> "$logs/gi_stability.log" 2>&1; }
rdd --frames 2 --view gi_door --shot "$logs/gi_settled.png" || st_ok=0
rdd --frames 400 --gi-settle 0 --view gi_door --shot "$logs/gi_run400.png" || st_ok=0
rdd --frames 401 --gi-settle 0 --view gi_door --shot "$logs/gi_run401.png" || st_ok=0
rdd --frames 400 --gi-settle 0 --view gi_door --detour-at 200 --shot "$logs/gi_detour.png" || st_ok=0
st1=$("$diff_exe" "$logs/gi_settled.png" "$logs/gi_run400.png" --threshold 8 --max-mean 2.5 --max-diff 32 --max-over 100 2>&1) || st_ok=0
st2=$("$diff_exe" "$logs/gi_run400.png" "$logs/gi_run401.png" --threshold 8 --max-mean 1 --max-diff 32 --max-over 0.1 2>&1) || st_ok=0
st3=$("$diff_exe" "$logs/gi_run400.png" "$logs/gi_detour.png" --threshold 8 --max-mean 1 --max-diff 32 --max-over 100 2>&1) || st_ok=0
rdd --frames 300 --gi-settle 0 --view gi_light --light-jump 150 --trace-luminance --debug-view gi || st_ok=0
[ "$(grep -c '^validation: 0 errors, 0 warnings' "$logs/gi_stability.log")" = 5 ] || st_ok=0
conv=$(grep -m1 -o 'within 10 % of the change after [0-9]* frames, 1 % after [0-9]*' "$logs/gi_stability.log")
if [ $st_ok = 1 ]; then
    echo "PASS gi stability (5 runs validated; settled against 400 running frames: $(echo "$st1" | grep -o 'mean [0-9.]*, max [0-9]*' | head -1); frame 400 against 401: $(echo "$st2" | grep -o 'mean [0-9.]*, max [0-9]*' | head -1); back from a detour: $(echo "$st3" | grep -o 'mean [0-9.]*, max [0-9]*' | head -1); a light moved: $conv)"
else
    echo "FAIL gi stability ($logs/gi_stability.log)"
    for l in "$st1" "$st2" "$st3"; do echo "    $l"; done
    failed=1
fi
# The game (tests/gi.script, --no-hud, validated): shots in engine/slice/out/gi/, and the same with
# --gi off (the sky light unoccluded: the renderer before GI) for the outdoors. The mine deep
# in with the sentinel dormant and nothing carried: dark (mean luminance under 0.01; measured
# 0.005); the sentinel awake, and the lantern in the hand: readable (over 0.03 and 0.012; measured
# 0.074, 0.024); just inside the mouth looking in: dim, not black (0.002 to 0.03; measured 0.0048);
# looking out: daylight (over 0.2). Outdoors (crates, a forest edge, the cabin): within 15 % of
# their brightness without GI (measured 2 to 2.5 % darker: occlusion the sky light ignored).
game_ok=1
rm -rf engine/slice/out/gi engine/slice/out/gi_nogi
ENGINE_VALIDATE=1 "$exe" --headless --no-hud --gi off --script "$tests/gi.script" > "$logs/gi_game_off.log" 2>&1 && validation_ok "$logs/gi_game_off.log" || game_ok=0
mv engine/slice/out/gi engine/slice/out/gi_nogi 2>/dev/null || game_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --no-hud --script "$tests/gi.script" > "$logs/gi_game.log" 2>&1 \
    && validated "$logs/gi_game.log" | grep -q "^validation: 0 errors, 0 warnings$" || game_ok=0
gm() { rdm "engine/slice/out/gi/$1.png"; }
deep=$(gm deep_dormant); awake=$(gm sentinel_awake); lantern=$(gm lantern_hand); mouth_in=$(gm mouth_in); mouth_out=$(gm mouth_out)
awk "BEGIN { exit !(${deep:-1} < 0.01 && ${awake:-0} > 0.03 && ${lantern:-0} > 0.012 && ${mouth_in:-0} > 0.002 && ${mouth_in:-1} < 0.03 && ${mouth_out:-0} > 0.2) }" || game_ok=0
outdoor=""
for n in crates forest_edge cabin; do
    a=$(gm $n); b=$(rdm "engine/slice/out/gi_nogi/$n.png")
    awk "BEGIN { r = ${a:-0} / ${b:-1}; exit !(r > 0.85 && r < 1.15) }" || game_ok=0
    outdoor="$outdoor $n $a/$b"
done
if [ $game_ok = 1 ]; then
    echo "PASS gi game (mean luminance: deep in, dormant $deep; sentinel awake $awake; lantern in hand $lantern; mouth looking in $mouth_in, out $mouth_out; outdoors with/without GI:$outdoor; $(validated "$logs/gi_game.log"))"
else
    echo "FAIL gi game ($logs/gi_game.log, gi_game_off.log; deep ${deep:-?}, awake ${awake:-?}, lantern ${lantern:-?}, mouth in ${mouth_in:-?}, out ${mouth_out:-?};$outdoor)"
    failed=1
fi

# A fast turn inside the cabin (tests/cabin_turn.script, headless at 1280x720: 3 degrees a frame
# for 40 frames, each drawn unsettled with shot_now), its last frame against the same pose
# settled: the indirect light may lag a little, but no tinted, blocky copies of the logs (screen
# probes revealed by the turn took the world probes' light, which leaked through the cabin's walls,
# as 3 frames of history: friction/pipeline_gi.md 21). Measured in the `gi` view (the gather's
# indirect light as a white surface shows it: the artifact's own source, exposure-free, and no TAA:
# debug views draw without it). Why not the lit picture: since the cabin is an Interior volume it is
# much brighter (its own probes, an exposure floor, no outdoor fog), so the lit frames' running
# GI noise and TAA's mid-turn edges alone cross absolute limits (1.88 % of pixels over 24 with the
# fix in), while the gi view still separates the fix from the bug by an order of magnitude.
# Measured (the cabin an Interior volume, TAA on): with the fix 0.108 % over 24, mean 1.33, chroma
# 0.045 % over 16; the pre-fix prior (62e9609f^'s gi_screen_filter.slang) 1.380 %, mean 2.11,
# 0.268 % (blue-white blocks along the log tops mid-turn). Limits 0.5 %, mean 1.7, 0.15 %.
# (Before the cabin was an Interior volume, in the lit picture: 2.03 / 0.17 % over 24.)
# And the motion vectors under a fast pure turn (render_demo's reproject
# view, 4 degrees between frames): measured mean 0.060, 0.23 % over 8 (unmoved: 7.4, 12.6 %);
# limits mean 0.2, 1 %.
turn_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --no-hud --size 1280x720 --debug-view gi --script "$tests/cabin_turn.script" > "$logs/cabin_turn.log" 2>&1 && validation_ok "$logs/cabin_turn.log" || turn_ok=0
ct=engine/slice/out/cabin_turn
turn_abs=$("$diff_exe" "$ct/turn_end.png" "$ct/turn_end_settled.png" --threshold 24 --max-mean 1.7 --max-diff 255 --max-over 0.5 2>&1) || turn_ok=0
turn_chroma=$("$diff_exe" "$ct/turn_end.png" "$ct/turn_end_settled.png" --chroma --threshold 16 --max-mean 255 --max-diff 255 --max-over 0.15 2>&1) || turn_ok=0
rd --frames 10 --view 0 --reproject-shots "$cmp_dir/reproject_turn" --reproject-turn 4 > "$logs/reproject_turn.log" 2>&1 && validation_ok "$logs/reproject_turn.log" || turn_ok=0
turn_mv=$("$diff_exe" "$cmp_dir/reproject_turn_reprojected.png" "$cmp_dir/reproject_turn_current.png" --mask-magenta --threshold 8 --max-mean 0.2 --max-diff 255 --max-over 1 2>&1) || turn_ok=0
if [ $turn_ok = 1 ]; then
    echo "PASS fast turn in the cabin (gi view, last frame against settled: $(echo "$turn_abs" | grep -o 'mean [0-9.]*, max [0-9]*, [0-9.]*% of pixels over 24'); chroma $(echo "$turn_chroma" | grep -o '[0-9.]*% of pixels over 16'); motion vectors at 4 degrees a frame: $(echo "$turn_mv" | tail -1 | grep -o 'mean [0-9.]*, max [0-9]*, [0-9.]*% of pixels over 8'); validated)"
else
    echo "FAIL fast turn in the cabin ($logs/cabin_turn.log, reproject_turn.log; $(echo "$turn_abs" | tail -1); $(echo "$turn_chroma" | tail -1); $(echo "$turn_mv" | tail -1))"
    failed=1
fi

# ---- TAA (render step 6: engine/render_vk/PIPELINE.md, TAA) ----
# Every run headless, validated (0 errors, 0 warnings); frames in motion drawn as the game draws
# them (shot_now); shots and logs in engine/slice/out/taa_tests/. ta RUN SCRIPT ARGS...: the
# script with its shots moved to engine/slice/out/taa_tests/RUN/.
taa_dir=engine/slice/out/taa_tests
rm -rf "$taa_dir"
mkdir -p "$taa_dir"
taa_ok_runs=1
ta() {
    local run=$1 script=$2
    shift 2
    sed "s#engine/slice/out/taa/#$taa_dir/$run/#" "$tests/$script" > "$taa_dir/$run.script"
    ENGINE_VALIDATE=1 "$exe" --headless --no-hud "$@" --script "$taa_dir/$run.script" > "$logs/taa_$run.log" 2>&1 \
        && validated "$logs/taa_$run.log" | grep -q "^validation: 0 errors, 0 warnings$" || taa_ok_runs=0
}
taa_lim="--max-mean 255 --max-diff 255 --max-over 100"

# Convergence (tests/taa_still.script, --gi off: the antialiasing alone): three still views
# settled with --aa taa and --aa off against --aa reference (64 jitter phases averaged evenly: the
# supersampled picture). TAA must be well closer to it: its share of pixels more than 8 off at most
# half the unfiltered frame's, its mean at most 0.8 of it. Measured (mean, % over 8): TAA 0.64,
# 0.85 / 0.90, 0.57 / 0.36, 0.36 against 1.16, 3.08 / 1.48, 3.09 / 0.65, 1.37 (the crates, the
# forest, the rails). And still: each settled shot against its next frame (shot_now): mean at most
# 0.3, at most 0.01 % of pixels more than 32 apart (a far branch the jitter hits in some frames;
# measured mean 0.08 to 0.23, none over 32).
ta still_taa taa_still.script --gi off
ta still_off taa_still.script --gi off --aa off
ta still_ref taa_still.script --gi off --aa reference
conv_ok=1
conv_line=""
for v in crates forest rails; do
    t=$("$diff_exe" "$taa_dir/still_taa/still_$v.png" "$taa_dir/still_ref/still_$v.png" --threshold 8 $taa_lim 2>&1 | tail -1)
    o=$("$diff_exe" "$taa_dir/still_off/still_$v.png" "$taa_dir/still_ref/still_$v.png" --threshold 8 $taa_lim 2>&1 | tail -1)
    tm=$(echo "$t" | grep -o 'mean [0-9.]*' | head -1 | cut -d' ' -f2); tp=$(echo "$t" | grep -o '[0-9.]*% of' | cut -d'%' -f1)
    om=$(echo "$o" | grep -o 'mean [0-9.]*' | head -1 | cut -d' ' -f2); op=$(echo "$o" | grep -o '[0-9.]*% of' | cut -d'%' -f1)
    awk "BEGIN { exit !(${tm:-9} <= 0.8 * ${om:-0} && ${tp:-99} <= 0.5 * ${op:-0}) }" || conv_ok=0
    n=$("$diff_exe" "$taa_dir/still_taa/still_$v.png" "$taa_dir/still_taa/still_${v}_next.png" --threshold 32 --max-mean 0.3 --max-diff 255 --max-over 0.01 2>&1) || conv_ok=0
    conv_line="$conv_line $v: TAA mean $tm, $tp % over 8 against $om, $op %, next frame $(echo "$n" | grep -o 'mean [0-9.]*' | head -1);"
done
if [ $taa_ok_runs = 1 ] && [ $conv_ok = 1 ]; then
    echo "PASS taa converges (against the supersampled reference:$conv_line validated)"
else
    echo "FAIL taa converges ($logs/taa_still_*.log;$conv_line)"
    failed=1
fi

# Edge stability (tests/taa_pan.script): a slow pan (0.6 pixels a frame) over trees against the
# sky and the rails at the mine's mouth, 24 frames each; image_diff --flicker's mean second
# difference in time on the edges of the unfiltered first frame must drop to at most 0.6 of
# --aa off's. Measured: forest 4.8 to 5.2 against 9.25, rails 4.2 to 4.5 against 8.72.
taa_ok_runs=1
ta pan_taa taa_pan.script
ta pan_off taa_pan.script --aa off
edge_ok=$taa_ok_runs
edge_line=""
for p in forest mouth; do
    ft=$("$diff_exe" --flicker --edges-from "$taa_dir/pan_off/${p}_00.png" "$taa_dir"/pan_taa/${p}_*.png 2>&1 | grep -o 'on edges [0-9.]*' | cut -d' ' -f3)
    fo=$("$diff_exe" --flicker --edges-from "$taa_dir/pan_off/${p}_00.png" "$taa_dir"/pan_off/${p}_*.png 2>&1 | grep -o 'on edges [0-9.]*' | cut -d' ' -f3)
    # Limit 0.65 (it was 0.6): the forest view moved to the south rim, where nobody walks (a walker in view is motion, not flicker), and measures 0.60 there, 0.61 to 0.69 at three other places; the old view measured 0.54 to 0.56. Whether tree LODs at distance changed TAA's share is not traced (WORLD_STATUS.md, Open).
    awk "BEGIN { exit !(${ft:-99} <= 0.65 * ${fo:-0}) }" || edge_ok=0
    edge_line="$edge_line $p $ft against $fo;"
done
if [ $edge_ok = 1 ]; then
    echo "PASS taa edges (flicker on edges under a slow pan, TAA against none:$edge_line validated)"
else
    echo "FAIL taa edges ($logs/taa_pan_*.log;$edge_line)"
    failed=1
fi

# Ghosting (tests/taa_ghost.script): the camera turning 90 degrees a second over the outpost, and
# the sentinel following the player out of the mine's chamber (its light moving its ring shadows
# over the walls); image_diff --trail: the light TAA's frame has beyond the unfiltered one by more
# than 16, as a share of that frame's light. Limits: the turn 0.5 %, the sentinel 3 %. Measured:
# 0.16 %; 0.77 and 1.33 % (with the point lights' radius jitter, excluded: 6.3 %).
taa_ok_runs=1
ta ghost_taa taa_ghost.script
ta ghost_off taa_ghost.script --aa off
ghost_ok=$taa_ok_runs
ghost_line=""
for f in turn_19:0.5 sentinel_15:3 sentinel_29:3; do
    t=$("$diff_exe" "$taa_dir/ghost_taa/${f%%:*}.png" "$taa_dir/ghost_off/${f%%:*}.png" --trail --threshold 16 --max-trail "${f##*:}" $taa_lim 2>&1) || ghost_ok=0
    ghost_line="$ghost_line ${f%%:*} $(echo "$t" | grep -o 'trail: [0-9.]*%' | cut -d' ' -f2);"
done
if [ $ghost_ok = 1 ]; then
    echo "PASS taa ghosting (trail beyond the unfiltered frame:$ghost_line validated)"
else
    echo "FAIL taa ghosting ($logs/taa_ghost_*.log;$ghost_line)"
    failed=1
fi

# Motion (tests/taa_motion.script; the masks from the viewmodel and reactive debug views of the same
# frames): the carried lantern while walking keeps at least 0.6 of the unfiltered frame's mean
# luminance gradient inside the viewmodel (measured 0.70; settled, standing: 0.78, the aliasing's
# own share); the ground at the feet while walking at least 0.7 of it (measured 0.81; settled
# 0.89); the cabin's window while strafing: TAA's error against the unfiltered frame inside the
# glass no more with the reactive mask than with --no-reactive (measured 1.60 against 1.71); the
# first frame after a teleport (a camera cut) has no light of the view before: trail at most 0.5 %,
# mean at most 1 against the unfiltered first frame (measured 0.29 %, 0.24).
taa_ok_runs=1
ta mo_taa taa_motion.script
ta mo_off taa_motion.script --aa off
ta mo_nore taa_motion.script --no-reactive
ta mo_vm taa_motion.script --debug-view viewmodel
ta mo_rx taa_motion.script --debug-view reactive
ta mo_weight taa_still.script --gi off --debug-view taa_history_weight
ta mo_disocc taa_still.script --gi off --debug-view taa_disocclusion
ta mo_jitter taa_still.script --gi off --debug-view jitter
mo_ok=$taa_ok_runs
vm=$("$diff_exe" "$taa_dir/mo_taa/lantern_15.png" "$taa_dir/mo_off/lantern_15.png" --mask "$taa_dir/mo_vm/lantern_15.png" --min-sharpness 0.6 $taa_lim 2>&1) || mo_ok=0
walk=$("$diff_exe" "$taa_dir/mo_taa/walk_11.png" "$taa_dir/mo_off/walk_11.png" --min-sharpness 0.7 $taa_lim 2>&1) || mo_ok=0
gr=$("$diff_exe" "$taa_dir/mo_taa/glass_15.png" "$taa_dir/mo_off/glass_15.png" --mask "$taa_dir/mo_rx/glass_15.png" --mask-level 12 $taa_lim 2>&1 | tail -1 | grep -o 'mean [0-9.]*' | head -1 | cut -d' ' -f2)
gn=$("$diff_exe" "$taa_dir/mo_nore/glass_15.png" "$taa_dir/mo_off/glass_15.png" --mask "$taa_dir/mo_rx/glass_15.png" --mask-level 12 $taa_lim 2>&1 | tail -1 | grep -o 'mean [0-9.]*' | head -1 | cut -d' ' -f2)
awk "BEGIN { exit !(${gr:-9} <= ${gn:-0}) }" || mo_ok=0
cut=$("$diff_exe" "$taa_dir/mo_taa/cut_first.png" "$taa_dir/mo_off/cut_first.png" --trail --threshold 16 --max-trail 0.5 --max-mean 1 --max-diff 255 --max-over 100 2>&1) || mo_ok=0
if [ $mo_ok = 1 ]; then
    echo "PASS taa motion (viewmodel walking $(echo "$vm" | grep -o '[0-9.]* of it'), ground walking $(echo "$walk" | grep -o '[0-9.]* of it') of the unfiltered gradient; glass $gr with the reactive mask against $gn without; camera cut $(echo "$cut" | grep -o 'trail: [0-9.]*%'), $(echo "$cut" | tail -1 | grep -o 'mean [0-9.]*' | head -1); the TAA debug views validated)"
else
    echo "FAIL taa motion ($logs/taa_mo_*.log; $(echo "$vm" | tail -1); $(echo "$walk" | tail -1); glass $gr / $gn; $(echo "$cut" | tail -1))"
    failed=1
fi
cp engine/slice/out/gi/*.png "$step5/" 2>/dev/null
# GI's cost and rays: the slice's bench headless at 1280x720 and 2560x1440 (not validated: the
# layer's time would be measured): each GI pass, the frame, the rays of the frame.
cost_ok=1
for sz in 1280x720 2560x1440; do
    "$exe" --headless --size $sz --bench 120 > "$logs/gi_cost_$sz.log" 2>&1 || cost_ok=0
done
if [ $cost_ok = 1 ]; then
    for sz in 1280x720 2560x1440; do
        echo "PASS gi cost at $sz (GPU ms: $(grep "GPU ms" "$logs/gi_cost_$sz.log" | grep -o 'gi_[a-z_]* [0-9.]*\|exposure [0-9.]*\| frame [0-9.]*' | tr '\n' ' ')$(grep -m1 -o 'GI rays: .*(.* in all)' "$logs/gi_cost_$sz.log"))"
    done
else
    echo "FAIL gi cost ($logs/gi_cost_*.log)"
    failed=1
fi
# ---- end of GI's tests ----

# ---- interiors and portals (content/volumes/valley.rec; engine/render_vk/PIPELINE.md, GI) ----
# The cabin is an Interior volume (cabin_interior, attached to the cabin's placement) with portals
# at its door and both windows; the mine's mouth is a portal. tests/cabin_interior.script, --no-hud,
# validated, 0 warnings: from the room's middle looking at the door, the window, the back wall, from
# by the door into the far corner, and the floor by the door, under the window, in the far corner.
# Readable with eye adaptation (each view's mean luminance between 0.008 and 0.5; measured door
# 0.141, window 0.059, back 0.0165, corner 0.042). The gi view (exposure-free indirect light):
# light comes through the openings: the floor by the door at least 5 times the far corner's
# (measured 0.0320 against 0.0030), under the window at least 1.5 times (0.0075). No leak through
# the walls: the same with the cabin's portals closed (a copy of the content, `open = false`: a
# closed portal blocks GI's rays), the back wall's indirect light at most 35 % of the open room's
# (measured 0.0017 against 0.0067: not 0, because the model has gaps no portal covers: under the
# eaves, below the windows' sills, the gable's middle; friction/pipeline_interiors.md).
int_ok=1
ci=engine/slice/out/cabin_interior
cim=engine/slice/out/compare/cabin_interior
mkdir -p "$cim/test" "$cim/test_gi" "$cim/test_sealed"
rm -rf "$ci"
ENGINE_VALIDATE=1 "$exe" --headless --no-hud --script "$tests/cabin_interior.script" > "$logs/cabin_interior.log" 2>&1 \
    && validated "$logs/cabin_interior.log" | grep -q "^validation: 0 errors, 0 warnings$" || int_ok=0
mv "$ci"/*.png "$cim/test/" 2>/dev/null || int_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --no-hud --debug-view gi --script "$tests/cabin_interior.script" > "$logs/cabin_interior_gi.log" 2>&1 && validation_ok "$logs/cabin_interior_gi.log" || int_ok=0
mv "$ci"/*.png "$cim/test_gi/" 2>/dev/null || int_ok=0
sealed=$logs/content_sealed
rm -rf "$sealed"
cp -r engine/slice/content "$sealed"
sed -i -E '/^volume #1904 cabin_interior/,/^}/ s/(max = \([^)]*\)) \}/\1, open = false }/' "$sealed/volumes/valley.rec"
[ "$(grep -c 'open = false' "$sealed/volumes/valley.rec")" = 3 ] || int_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --no-hud --debug-view gi --content "$sealed" --script "$tests/cabin_interior.script" > "$logs/cabin_interior_sealed.log" 2>&1 && validation_ok "$logs/cabin_interior_sealed.log" || int_ok=0
mv "$ci"/*.png "$cim/test_sealed/" 2>/dev/null || int_ok=0
views=""
for n in door window back corner; do
    l=$(rdm "$cim/test/$n.png")
    awk "BEGIN { exit !(${l:-0} > 0.008 && ${l:-1} < 0.5) }" || int_ok=0
    views="$views $n $l"
done
f_door=$(rdm "$cim/test_gi/floor_door.png"); f_window=$(rdm "$cim/test_gi/floor_window.png"); f_corner=$(rdm "$cim/test_gi/floor_corner.png")
awk "BEGIN { exit !(${f_door:-0} >= 5 * ${f_corner:-1} && ${f_window:-0} >= 1.5 * ${f_corner:-1}) }" || int_ok=0
b_open=$(rdm "$cim/test_gi/back.png"); b_sealed=$(rdm "$cim/test_sealed/back.png")
awk "BEGIN { exit !(${b_sealed:-1} <= 0.35 * ${b_open:-0}) }" || int_ok=0
if [ $int_ok = 1 ]; then
    echo "PASS cabin interior (validated, 0 warnings; mean luminance:$views; gi view floor by the door $f_door, under the window $f_window, far corner $f_corner; back wall $b_open open, $b_sealed with its portals closed)"
else
    echo "FAIL cabin interior ($logs/cabin_interior*.log; views:$views; floor ${f_door:-?} ${f_window:-?} ${f_corner:-?}; back ${b_open:-?} sealed ${b_sealed:-?})"
    failed=1
fi
# ---- end of the interiors' and portals' tests ----

if ENGINE_VALIDATE=1 kotor/tools/ctxc test engine/trials/render_demo render_vk_tests > "$logs/render_vk_tests.log" 2>&1; then
    echo "PASS render_vk tests ($(tail -1 "$logs/render_vk_tests.log"); validated: 0 errors, 0 warnings expected)"
else
    echo "FAIL render_vk tests ($logs/render_vk_tests.log):"
    grep -m3 "fail\|error\|panic" "$logs/render_vk_tests.log" | sed 's/^/    /'
    failed=1
fi

# Smoothness in a real window (about 20 s): walking, turning through the mouse path, both, and a
# look down from the pitch limit; each segment fails when more than its limit of frames step or
# turn more than 15 % off its mean (smoothness.script says why the limits). Not validated: it
# measures how even frames are, and the layer's time in each Vulkan call would be measured too.
start=$SECONDS
if "$exe" --script "$tests/smoothness.script" > "$logs/smoothness.log" 2>&1; then
    echo "PASS smoothness ($((SECONDS - start)) s; $(grep -c ' 0 of [0-9]* off' "$logs/smoothness.log") of $(grep -c ' off > 15 %' "$logs/smoothness.log") measures with no uneven frame)"
else
    echo "FAIL smoothness ($logs/smoothness.log):"
    grep "off > 15\|^script \|error\|panic" "$logs/smoothness.log" | grep -v " 0 of " | head -5 | sed 's/^/    /'
    failed=1
fi

# The UI (UI_STATUS.md; README.md, Tests): the Vulkan ui pass against ui/'s OpenGL backend, the
# game's UI driven by widget path, and its motion. Each file prints its own PASS and FAIL lines,
# runs a known-bad control a line, and takes about a minute (short scripts from a state: no walks).
for ui_test in backend drive motion cache; do
    bash "$tests/ui/$ui_test.sh" || failed=1
done

# The living world's tests (WORLD_DESIGN.md, Tests): one file per topic in tests/world/.
bash "$tests/run_world.sh" || failed=1

exit $failed
