#!/usr/bin/env bash
# Rebuild every model: GLBs into engine/slice/content/models/, previews and the contact sheet into
# engine/slice/out/assets/ (git-ignored), a summary in out/assets/build_summary.txt.
#
#   engine/slice/assets_src/build_assets.sh [--no-render] [-j JOBS] [MODEL ...]
#
# Each model is one headless Blender run (build.py). Fails if any model's fit checks fail or its
# GLB leaves the loader's subset. BLENDER overrides the Blender path.
#
#   engine/slice/assets_src/build_assets.sh --check ASSET
#
# The modeller's check (PIPELINE.md, Asset folders): ASSET is an asset folder
# (engine/slice/assets_src/<asset>/ with <asset>.py and records.rec) or MODULE:MODEL of the scripts
# here. Builds every model into out/assets/check/<asset>/models/ (never content/models), runs the
# Blender-side checks, writes the previews (3/4, front, side, top, beside the 1.8 m capsule) to
# out/assets/check/<asset>/, then runs engine/trials/asset_check on the GLBs with the folder's
# records. Exits non-zero if either fails.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SLICE=$(dirname "$HERE")
OUT="$SLICE/out/assets"
BLENDER=${BLENDER:-"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe"}

if [ "${1:-}" = "--check" ]; then
    [ $# -eq 2 ] || { echo "usage: build_assets.sh --check ASSET_DIR | MODULE:MODEL"; exit 2; }
    REPO=$(cd "$SLICE/../.." && pwd)
    target=$2
    records=""
    if [ -d "$target" ]; then
        dir=$(cd "$target" && pwd)
        asset=$(basename "$dir")
        module=$asset
        model=all
        moddir=(--module-dir "$dir")
        [ -f "$dir/records.rec" ] && records=$(cygpath -m "$dir/records.rec" 2>/dev/null || echo "$dir/records.rec")
    else
        module=${target%%:*}
        model=${target#*:}
        asset=$model
        moddir=()
    fi
    rel="engine/slice/out/assets/check/$asset"
    out="$REPO/$rel"
    rm -rf "$out"
    mkdir -p "$out/models"
    status=0
    "$BLENDER" --background --factory-startup --python "$HERE/build.py" -- "$module" "$model"         --out "$out/models" --previews "$out" --views "${moddir[@]}" > "$out/blender.log" 2>&1 || status=1
    grep -E "^(MODEL|CHECK|BOUNDS|SUBSET|BUILD)" "$out/blender.log" || { echo "FAIL blender (see $rel/blender.log)"; status=1; }
    add=()
    [ -n "$records" ] && add=(--add "$records")
    glbs=()
    for g in "$out"/models/*.glb; do [ -f "$g" ] && glbs+=("$rel/models/$(basename "$g")"); done
    if [ ${#glbs[@]} -gt 0 ]; then
        (cd "$REPO" && kotor/tools/ctxc run engine/trials/asset_check -- "${add[@]}" "${glbs[@]}") > "$out/asset_check.log" 2>&1 || status=1
        grep -vE "^(PASS rig|asset_check:)" "$out/asset_check.log" | grep -E "^(PASS|FAIL|KNOWN|EXCEPT)" || true
        grep -E "^asset_check:" "$out/asset_check.log" || { echo "FAIL asset_check (see $rel/asset_check.log)"; status=1; }
    fi
    echo "previews: $rel/*.png"
    [ $status -eq 0 ] && echo "CHECK OK $asset" || echo "CHECK FAIL $asset"
    exit $status
fi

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
