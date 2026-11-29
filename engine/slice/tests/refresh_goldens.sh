#!/usr/bin/env bash
# Refreshes the stored goldens (engine/slice/tests/golden/) that run_all.sh's "playthrough against
# goldens" and "sun shadows against goldens" compare with: the playthrough's 7 shots, lit
# (golden/playthrough/) and in the sun_shadow view (golden/sun_shadow/), each shrunk by 8 to
# 160x90 (image_diff --shrink: each pixel the mean of an 8 x 8 block).
#   bash engine/slice/tests/refresh_goldens.sh
#   SLICE_EXE=engine/slice/out/NAME/slice.exe bash engine/slice/tests/refresh_goldens.sh
# When: after a deliberate change to what the playthrough shows (models, materials, the look, the
# lighting, content placed in view, the script's shots or route), once the new full-size shots it
# leaves in engine/slice/out/golden_refresh/ have been looked at and are right; commit the changed
# PNGs with that change. Never to make a failing line pass unlooked: a failing line is the net
# catching a black frame, a lost sun, lost lights or GI, or a missing model.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$root"
tests=engine/slice/tests
exe="${SLICE_EXE:-engine/slice/out/slice.exe}"
bin="$(dirname "$exe")"
export SLICE_EXE="$exe"
out=engine/slice/out/golden_refresh
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
mkdir -p "$out"
bash engine/slice/run.sh --headless --frames 0 > "$out/build.log" 2>&1 || { echo "build failed: $out/build.log"; exit 1; }
diff_exe=$bin/image_diff.exe
kotor/tools/ctxc exe engine/trials/image_diff -o "$diff_exe" > "$out/image_diff_build.log" 2>&1 || { echo "image_diff build failed: $out/image_diff_build.log"; exit 1; }
for kind in playthrough sun_shadow; do
    rm -rf "$out/$kind"
    sed "s#engine/slice/out/playthrough/#$out/$kind/#" "$tests/playthrough.script" > "$out/$kind.script"
    view=none
    [ $kind = sun_shadow ] && view=sun_shadow
    if ! ENGINE_VALIDATE=1 "$exe" --headless --debug-view $view --script "$out/$kind.script" > "$out/$kind.log" 2>&1 \
        || ! grep -q "^validation: 0 errors, 0 warnings$" "$out/$kind.log"; then
        echo "the $kind run failed or wasn't validation-clean: $out/$kind.log"
        exit 1
    fi
    mkdir -p "$tests/golden/$kind"
    rm -f "$tests/golden/$kind"/*.png
    for f in "$out/$kind"/*.png; do
        "$diff_exe" --shrink 8 "$f" "$tests/golden/$kind/$(basename "$f")" > /dev/null || { echo "shrinking $f failed"; exit 1; }
    done
    echo "$tests/golden/$kind/: $(ls "$tests/golden/$kind"/*.png | wc -l) goldens from $out/$kind/"
done
