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
for trial in game_logic data_demo box3d render_demo view_demo; do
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
