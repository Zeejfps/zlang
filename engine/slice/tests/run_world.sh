#!/usr/bin/env bash
# The living world's tests (WORLD_DESIGN.md, Tests): every engine/slice/tests/world/*.sh, in name
# order. Each prints PASS or FAIL per line and exits non-zero when a line failed.
#   bash engine/slice/tests/run_world.sh [TOPIC ...]      only those topics (file names without .sh)
#   SLICE_EXE=... SLICE_LOGS=... bash engine/slice/tests/run_world.sh
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$root"
export SLICE_EXE="${SLICE_EXE:-engine/slice/out/slice.exe}"
export SLICE_LOGS="${SLICE_LOGS:-engine/slice/out/tests}"
mkdir -p "$SLICE_LOGS"
failed=0
ran=0
for f in engine/slice/tests/world/*.sh; do
    [ -f "$f" ] || continue
    name="$(basename "$f" .sh)"
    if [ $# -gt 0 ]; then
        want=0
        for t in "$@"; do [ "$t" = "$name" ] && want=1; done
        [ $want = 1 ] || continue
    fi
    ran=$((ran + 1))
    bash "$f" || { echo "FAIL world topic $name (exit $?)"; failed=1; }
done
echo "world: $ran topics run"
exit $failed
