#!/usr/bin/env bash
# Compiles the shaders to SPIR-V in engine/shaders/spv (git-ignored):
#   engine/shaders/NAME.slang      -> spv/NAME.STAGE.spv       (the post and HUD passes)
#   engine/shaders/vis/NAME.slang  -> spv/vis/NAME.STAGE.spv   (the visibility pipeline's passes)
# by entry point: vs_main -> vert, fs_main -> frag, cs_main -> comp, ts_main -> task
# (amplification), ms_main -> mesh.
# Files without a [shader(...)] entry point (common.slang, the vis/ libraries) are only included
# by the others. The entry point keeps its name in the SPIR-V (-fvk-use-entrypoint-name), which
# the renderer passes to the pipeline. Includes resolve against the file's own folder, then
# engine/shaders. A module is compiled only when it is missing or older than its source or
# anything the source includes (`#include "..."` or `import NAME;`, followed through those files
# too). A module whose source is gone, or no longer defines that stage's entry point, is deleted:
# a removed shader can't keep loading from a stale .spv.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
slangc="$here/../third_party/slang-2026.23/bin/slangc.exe"
[ -x "$slangc" ] || slangc="$here/../third_party/slang-2026.23/bin/slangc"     # Linux's and macOS's release
out="$here/spv"
mkdir -p "$out" "$out/vis"

# deps FILE: FILE and every .slang it includes, transitively, one path a line (each once).
deps() {
    local -A seen=()
    local queue=("$1") file dir name dep
    while [ ${#queue[@]} -gt 0 ]; do
        file="${queue[0]}"
        queue=("${queue[@]:1}")
        [ -n "${seen[$file]:-}" ] && continue
        seen[$file]=1
        echo "$file"
        dir="$(dirname "$file")"
        while read -r name; do
            for dep in "$dir/$name" "$here/$name"; do
                if [ -f "$dep" ]; then queue+=("$(cd "$(dirname "$dep")" && pwd)/$(basename "$dep")"); break; fi
            done
        done < <(sed -n -e 's/^[[:space:]]*#include[[:space:]]*"\([^"]*\)".*/\1/p' \
                         -e 's/^[[:space:]]*import[[:space:]]\{1,\}\([A-Za-z0-9_.]*\)[[:space:]]*;.*/\1.slang/p' "$file")
    done
}

# stale OUT SRC: whether OUT is missing or older than SRC or anything SRC includes.
stale() {
    [ -f "$1" ] || return 0
    local dep
    while read -r dep; do
        [ "$dep" -nt "$1" ] && return 0
    done < <(deps "$2")
    return 1
}

status=0
built=0
for src in "$here"/*.slang "$here"/vis/*.slang; do
    [ -f "$src" ] || continue
    grep -q '\[shader(' "$src" || continue
    name="$(basename "$src" .slang)"
    dest="$out"
    [ "$(basename "$(dirname "$src")")" = vis ] && dest="$out/vis"
    for pair in "vs_main:vertex:vert" "fs_main:fragment:frag" "cs_main:compute:comp" "ts_main:amplification:task" "ms_main:mesh:mesh"; do
        IFS=: read -r entry stage ext <<< "$pair"
        # A definition (the name before its parameters), not a mention in a comment.
        grep -q "\b$entry[[:space:]]*(" "$src" || continue
        spv="$dest/$name.$ext.spv"
        stale "$spv" "$src" || continue
        if "$slangc" "$src" -target spirv -profile spirv_1_6 -entry "$entry" -stage "$stage" \
            -fvk-use-entrypoint-name -O2 -I "$here" -o "$spv"; then
            built=$((built + 1))
        else
            echo "build.sh: ${src#$here/} ($entry) failed" >&2
            rm -f "$spv"
            status=1
        fi
    done
done
removed=0
for spv in "$out"/*.spv "$out"/vis/*.spv; do
    [ -f "$spv" ] || continue
    base="$(basename "$spv" .spv)"
    src="$here/${base%.*}.slang"
    [ "$(dirname "$spv")" = "$out/vis" ] && src="$here/vis/${base%.*}.slang"
    case "${base##*.}" in
        vert) entry=vs_main ;; frag) entry=fs_main ;; comp) entry=cs_main ;; task) entry=ts_main ;; mesh) entry=ms_main ;; *) entry="" ;;
    esac
    if [ ! -f "$src" ] || [ -z "$entry" ] || ! grep -q "\b$entry[[:space:]]*(" "$src"; then
        rm -f "$spv"
        removed=$((removed + 1))
    fi
done
[ $removed -gt 0 ] && echo "shaders: $removed stale SPIR-V modules removed (their source or entry point is gone)"
[ $status -eq 0 ] && echo "shaders: $built compiled, $(find "$out" -name '*.spv' | wc -l) SPIR-V modules in $out"
exit $status
