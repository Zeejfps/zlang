#!/usr/bin/env bash
# Every slice test, headless: builds the game (engine/slice/run.sh), runs each script, prints PASS
# or FAIL per test and exits non-zero if any failed. Logs go to engine/slice/out/tests/NAME.log.
#   bash engine/slice/tests/run_all.sh
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$root"
tests=engine/slice/tests
logs=engine/slice/out/tests
exe=engine/slice/out/slice.exe
mkdir -p "$logs"

if ! bash engine/slice/run.sh --headless --frames 0 > "$logs/build.log" 2>&1; then
    echo "FAIL build (see $logs/build.log)"
    tail -20 "$logs/build.log"
    exit 1
fi

failed=0
# run NAME ARGS...: one headless run; PASS when it exits 0.
run() {
    local name="$1"
    shift
    if "$exe" --headless "$@" > "$logs/$name.log" 2>&1; then
        echo "PASS $name"
    else
        echo "FAIL $name (exit $?; $logs/$name.log):"
        grep -m3 "^script \|error" "$logs/$name.log" | sed 's/^/    /'
        failed=1
    fi
}

run playthrough --script "$tests/playthrough.script" --dump "$logs/determinism_1.dump"
run props --script "$tests/props.script"
run saveload --script "$tests/saveload.script"
run state --state "$tests/state_start.delta" --script "$tests/state.script"
run feel --script "$tests/feel.script"

# Determinism: the playthrough again; its final dump must be byte-identical to the first run's.
if "$exe" --headless --script "$tests/playthrough.script" --dump "$logs/determinism_2.dump" > "$logs/determinism.log" 2>&1 \
    && cmp -s "$logs/determinism_1.dump" "$logs/determinism_2.dump"; then
    echo "PASS determinism ($(wc -l < "$logs/determinism_1.dump") dump lines identical)"
else
    echo "FAIL determinism: $logs/determinism_1.dump and determinism_2.dump differ (or the run failed)"
    failed=1
fi

exit $failed
