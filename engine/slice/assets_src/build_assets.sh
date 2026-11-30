#!/usr/bin/env bash
# Rebuild every model: GLBs into engine/slice/content/models/, previews and the contact sheet into
# engine/slice/out/assets/ (git-ignored), a summary in out/assets/build_summary.txt.
#
#   engine/slice/assets_src/build_assets.sh [--no-render] [-j JOBS] [MODEL ...]
#
# Each model is one headless Blender run (build.py). Fails if any model's fit checks fail or its
# GLB leaves the loader's subset. BLENDER overrides the Blender path.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SLICE=$(dirname "$HERE")
OUT="$SLICE/out/assets"
BLENDER=${BLENDER:-"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe"}

# module:model, in the order of the README. The cabin is not here: the game's cabin is the
# Arcform one (arcform_cabin/, cabin_arcform.glb); cabin.py stays as the shape it was fitted to,
# and its GLB is not in content/models (a model no record names fails the data tests).
ALL="props:crate props:barrel props:coin props:apple props:pedestal lantern:lantern campfire:campfire
lamp_post:lamp_post mara:mara sentinel:sentinel mine_kit:mine_kit trees:pine_a trees:pine_b
trees:pine_c rocks:rock_a rocks:rock_b rocks:rock_c"

RENDER=1
JOBS=4
PICK=()
while [ $# -gt 0 ]; do
    case "$1" in
        --no-render) RENDER=0 ;;
        -j) JOBS="$2"; shift ;;
        *) PICK+=("$1") ;;
    esac
    shift
done
LIST=""
for e in $ALL; do
    name=${e#*:}
    if [ ${#PICK[@]} -eq 0 ] || printf '%s\n' "${PICK[@]}" | grep -qx "$name"; then LIST="$LIST $e"; fi
done

mkdir -p "$OUT/logs" "$SLICE/content/models"
build_one() {
    local mod=${1%%:*} name=${1#*:}
    local flag=""
    [ "$RENDER" = 1 ] || flag="--no-render"
    if "$BLENDER" --background --factory-startup --python "$HERE/build.py" -- "$mod" "$name" $flag > "$OUT/logs/$name.log" 2>&1 \
        && grep -q "^BUILD OK $name" "$OUT/logs/$name.log"; then
        echo "ok   $name"
    else
        echo "FAIL $name (see out/assets/logs/$name.log)"
        return 1
    fi
}
export -f build_one
export BLENDER HERE OUT RENDER

status=0
printf '%s\n' $LIST | xargs -P "$JOBS" -I{} bash -c 'build_one "$@"' _ {} || status=1

{
    for e in $LIST; do
        name=${e#*:}
        grep -h -E "^(MODEL|CHECK|BOUNDS|SUBSET)" "$OUT/logs/$name.log" || true
    done
} > "$OUT/build_summary.txt"
grep -h "^MODEL" "$OUT/build_summary.txt" | sed 's/, nodes.*//'

if [ "$RENDER" = 1 ] && [ ${#PICK[@]} -eq 0 ] && [ $status = 0 ]; then
    "$BLENDER" --background --factory-startup --python "$HERE/contact_sheet.py" > "$OUT/logs/contact_sheet.log" 2>&1 \
        && echo "ok   contact sheet: out/assets/contact_sheet.png" \
        || { echo "FAIL contact sheet (see out/assets/logs/contact_sheet.log)"; status=1; }
fi
exit $status
