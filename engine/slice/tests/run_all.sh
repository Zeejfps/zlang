#!/usr/bin/env bash
# Every slice test: the layer proofs (each package builds without the layers it must not see),
# then the game's scripts headless, the soak, and the playthrough in a real window. Prints PASS
# or FAIL per test and exits non-zero if any failed. Logs go to engine/slice/out/tests/NAME.log.
#   bash engine/slice/tests/run_all.sh
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$root"
tests=engine/slice/tests
logs=engine/slice/out/tests
exe=engine/slice/out/slice.exe
mkdir -p "$logs"
failed=0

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

# run NAME ARGS...: one headless run; PASS when it exits 0.
run() {
    local name="$1"
    shift
    local start=$SECONDS
    if "$exe" --headless "$@" > "$logs/$name.log" 2>&1; then
        echo "PASS $name ($((SECONDS - start)) s)"
    else
        echo "FAIL $name (exit $?; $logs/$name.log):"
        grep -m3 "^script \|error\|panic" "$logs/$name.log" | sed 's/^/    /'
        failed=1
    fi
}

run playthrough --script "$tests/playthrough.script" --dump "$logs/determinism_1.dump"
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
start=$SECONDS
if "$exe" --script "$tests/playthrough.script" --dump "$logs/windowed.dump" > "$logs/windowed.log" 2>&1 \
    && cmp -s "$logs/determinism_1.dump" "$logs/windowed.dump"; then
    echo "PASS windowed playthrough ($((SECONDS - start)) s; final dump equals the headless run's)"
else
    echo "FAIL windowed playthrough ($logs/windowed.log):"
    grep -m3 "^script \|error\|panic" "$logs/windowed.log" | sed 's/^/    /'
    cmp "$logs/determinism_1.dump" "$logs/windowed.dump" | sed 's/^/    /'
    failed=1
fi

# Smoothness in a real window (about 20 s): walking, turning through the mouse path, both, and a
# look down from the pitch limit; each segment fails when more than its limit of frames step or
# turn more than 15 % off its mean (smoothness.script says why the limits).
start=$SECONDS
if "$exe" --script "$tests/smoothness.script" > "$logs/smoothness.log" 2>&1; then
    echo "PASS smoothness ($((SECONDS - start)) s; $(grep -c ' 0 of [0-9]* off' "$logs/smoothness.log") of $(grep -c ' off > 15 %' "$logs/smoothness.log") measures with no uneven frame)"
else
    echo "FAIL smoothness ($logs/smoothness.log):"
    grep "off > 15\|^script \|error\|panic" "$logs/smoothness.log" | grep -v " 0 of " | head -5 | sed 's/^/    /'
    failed=1
fi

exit $failed
