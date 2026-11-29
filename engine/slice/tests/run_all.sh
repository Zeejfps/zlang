#!/usr/bin/env bash
# Every slice test: the layer proofs (each package builds without the layers it must not see),
# then the game's scripts headless, the soak, and the playthrough in a real window. Prints PASS
# or FAIL per test and exits non-zero if any failed. Logs go to engine/slice/out/tests/NAME.log.
# Every run that creates a renderer and isn't timing-sensitive runs under the Vulkan validation
# layer (ENGINE_VALIDATE=1): a validation error fails it, and its PASS line gives the counts.
#   bash engine/slice/tests/run_all.sh
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$root"
tests=engine/slice/tests
logs=engine/slice/out/tests
exe=engine/slice/out/slice.exe
mkdir -p "$logs"
failed=0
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

if ! bash engine/slice/run.sh --headless --frames 0 > "$logs/build.log" 2>&1; then
    echo "FAIL build (see $logs/build.log)"
    tail -20 "$logs/build.log"
    exit 1
fi

# The image comparison the visibility path's tests use (engine/trials/image_diff).
diff_exe=engine/slice/out/image_diff.exe
if ! kotor/tools/ctxc exe engine/trials/image_diff -o "$diff_exe" > "$logs/image_diff_build.log" 2>&1; then
    echo "FAIL build image_diff (see $logs/image_diff_build.log)"
    exit 1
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

# The headless playthrough takes shots, so it draws: validated.
run --validate playthrough --script "$tests/playthrough.script" --dump "$logs/determinism_1.dump"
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

# Determinism: the playthrough again; its final dump must be byte-identical to the first run's.
if "$exe" --headless --script "$tests/playthrough.script" --dump "$logs/determinism_2.dump" > "$logs/determinism.log" 2>&1 \
    && cmp -s "$logs/determinism_1.dump" "$logs/determinism_2.dump"; then
    echo "PASS determinism ($(wc -l < "$logs/determinism_1.dump") dump lines identical)"
else
    echo "FAIL determinism: $logs/determinism_1.dump and determinism_2.dump differ (or the run failed)"
    failed=1
fi

# ---- the visibility path (engine/render_vk/PIPELINE.md): --renderer vis
# vis_script SCRIPT DIR: SCRIPT with its shots and files moved from engine/slice/out/<its folder>/ to
# DIR, written to $logs (a text substitution of the shot paths).
vis_script() {
    local out="$logs/$(basename "$2").script"
    sed -e "s#engine/slice/out/playthrough/#$2/#" -e "s#engine/slice/out/views/#$2/#" "$1" > "$out"
    echo "$out"
}

# The playthrough on the visibility path, validated; rendering never changes simulation: its final
# dump equals the forward run's byte for byte.
pv=engine/slice/out/playthrough_vis
rm -rf "$pv"
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --script "$(vis_script "$tests/playthrough.script" "$pv")" --dump "$logs/vis.dump" > "$logs/playthrough_vis.log" 2>&1 \
    && validation_ok "$logs/playthrough_vis.log" && cmp -s "$logs/determinism_1.dump" "$logs/vis.dump"; then
    echo "PASS playthrough vis ($((SECONDS - start)) s; $(ls "$pv"/*.png | wc -l) shots; final dump equals the forward run's; $(validated "$logs/playthrough_vis.log"))"
else
    echo "FAIL playthrough vis ($logs/playthrough_vis.log):"
    grep -m3 "^script \|error\|panic\|^validation" "$logs/playthrough_vis.log" | sed 's/^/    /'
    cmp "$logs/determinism_1.dump" "$logs/vis.dump" | sed 's/^/    /'
    failed=1
fi

# Each vis shot against its forward twin. Same shading maths; what differs (measured over the 7
# shots, RTX 4090): a few pixels where the mesh and vertex shaders' rounding meet differently
# (mean <= 0.005, max up to 230 on single pixels), and the mine chamber's coincident wall faces,
# whose depth tie the forward path settles by draw order and the visibility path by its meshlet
# key (render_vk/PIPELINE.md, Frame): mean 0.21, 0.45 % of pixels over 8. Limits: mean 0.5, 1 %
# of pixels over 8 (about twice the worst measured); a missing object or a wrong light is far
# more.
twins_ok=1
twins_worst=""
for f in engine/slice/out/playthrough/*.png; do
    n=$(basename "$f")
    line=$("$diff_exe" "$pv/$n" "$f" --threshold 8 --max-mean 0.5 --max-diff 255 --max-over 1.0 2>&1) || { twins_ok=0; echo "    $line"; }
    twins_worst="$twins_worst $(echo "$line" | grep -o '[0-9.]*% of pixels' | cut -d% -f1)"
done
if [ $twins_ok = 1 ]; then
    echo "PASS vis shots vs forward (% of pixels over 8 per shot:$twins_worst; limit 1)"
else
    echo "FAIL vis shots vs forward (image_diff lines above)"
    failed=1
fi

# Conservative culling: the same shots with the pyramid tests off (--no-occlusion) must be pixel-
# identical, and so must views.script's (a hill from close, the mine looking out, the cabin from
# inside). Its mine_cut.png, the first frame after a teleport across the map (phase 1 tests
# against the hill's pyramid), must equal mine_out.png, the same view a frame later.
pn=engine/slice/out/playthrough_vis_noocc
vo=engine/slice/out/views_vis
vn=engine/slice/out/views_vis_noocc
rm -rf "$pn" "$vo" "$vn"
cull_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --no-occlusion --script "$(vis_script "$tests/playthrough.script" "$pn")" > "$logs/playthrough_vis_noocc.log" 2>&1 && validation_ok "$logs/playthrough_vis_noocc.log" || cull_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --script "$(vis_script "$tests/views.script" "$vo")" > "$logs/views_vis.log" 2>&1 && validation_ok "$logs/views_vis.log" || cull_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --no-occlusion --script "$(vis_script "$tests/views.script" "$vn")" > "$logs/views_vis_noocc.log" 2>&1 && validation_ok "$logs/views_vis_noocc.log" || cull_ok=0
compared=0
for pair in "$pv:$pn" "$vo:$vn"; do
    for f in "${pair%%:*}"/*.png; do
        line=$("$diff_exe" "$f" "${pair##*:}/$(basename "$f")" 2>&1) || { cull_ok=0; echo "    $line"; }
        compared=$((compared + 1))
    done
done
if [ $cull_ok = 1 ] && [ $compared -ge 11 ]; then
    echo "PASS culling is conservative ($compared shots pixel-identical with and without --no-occlusion; validated)"
else
    echo "FAIL culling is conservative ($compared compared; logs $logs/playthrough_vis_noocc.log, views_vis*.log)"
    failed=1
fi
if line=$("$diff_exe" "$vo/mine_cut.png" "$vo/mine_out.png" 2>&1); then
    echo "PASS camera cut (the first frame after a teleport equals the settled one)"
else
    echo "FAIL camera cut: $line"
    failed=1
fi

# The windowed path start to finish: the playthrough script drives the real window loop (pacing,
# view, HUD, save/load, physics rebuild); about 51 s. Its final dump must equal the headless one.
# Validated: its criterion is the dump, which the layer's slower calls don't change.
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --script "$tests/playthrough.script" --dump "$logs/windowed.dump" > "$logs/windowed.log" 2>&1 \
    && cmp -s "$logs/determinism_1.dump" "$logs/windowed.dump" && validation_ok "$logs/windowed.log"; then
    echo "PASS windowed playthrough ($((SECONDS - start)) s; final dump equals the headless run's; $(validated "$logs/windowed.log"))"
else
    echo "FAIL windowed playthrough ($logs/windowed.log):"
    grep -m3 "^script \|error\|panic\|^validation" "$logs/windowed.log" | sed 's/^/    /'
    cmp "$logs/determinism_1.dump" "$logs/windowed.dump" | sed 's/^/    /'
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

# Play's window loop on the visibility path, validated.
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --renderer vis --frames 200 > "$logs/windowed_frames_vis.log" 2>&1 && validation_ok "$logs/windowed_frames_vis.log"; then
    echo "PASS windowed frames vis ($((SECONDS - start)) s; $(validated "$logs/windowed_frames_vis.log"))"
else
    echo "FAIL windowed frames vis ($logs/windowed_frames_vis.log):"
    grep -m3 "error\|panic\|^validation" "$logs/windowed_frames_vis.log" | sed 's/^/    /'
    failed=1
fi

# The renderer's trial headless, and the render_vk helpers' test (a compute pipeline on the
# GPU), validated; the test expects 0 errors and 0 warnings itself.
if ENGINE_VALIDATE=1 kotor/tools/ctxc run engine/trials/render_demo -- --headless --frames 30 --shot "$logs/render_demo.png" > "$logs/render_demo.log" 2>&1 \
    && validation_ok "$logs/render_demo.log"; then
    echo "PASS render_demo headless ($(validated "$logs/render_demo.log"))"
else
    echo "FAIL render_demo headless ($logs/render_demo.log):"
    grep -m3 "error\|panic\|^validation" "$logs/render_demo.log" | sed 's/^/    /'
    failed=1
fi
# render_demo on the visibility path: headless, then windowed through minimize, restore, a burst
# of resizes and two fullscreen toggles; validated.
if ENGINE_VALIDATE=1 kotor/tools/ctxc run engine/trials/render_demo -- --renderer vis --headless --frames 30 --shot "$logs/render_demo_vis.png" > "$logs/render_demo_vis.log" 2>&1 \
    && validation_ok "$logs/render_demo_vis.log" \
    && ENGINE_VALIDATE=1 kotor/tools/ctxc run engine/trials/render_demo -- --renderer vis --frames 400 --minimize-at 60 --restore-at 160 --resize-burst 200 --fullscreen-at 260 --fullscreen-at 320 --shot "$logs/render_demo_vis_windowed.png" > "$logs/render_demo_vis_windowed.log" 2>&1 \
    && validation_ok "$logs/render_demo_vis_windowed.log"; then
    echo "PASS render_demo vis (headless, and windowed through minimize, resizes, fullscreen; $(validated "$logs/render_demo_vis_windowed.log"))"
else
    echo "FAIL render_demo vis ($logs/render_demo_vis.log, render_demo_vis_windowed.log):"
    grep -h -m3 "error\|panic\|^validation" "$logs/render_demo_vis.log" "$logs/render_demo_vis_windowed.log" | sed 's/^/    /'
    failed=1
fi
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

exit $failed
