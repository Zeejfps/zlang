#!/usr/bin/env bash
# Compiles every shader in engine/shaders to SPIR-V in engine/shaders/spv (git-ignored):
#   NAME.slang with `vs_main` -> spv/NAME.vert.spv, with `fs_main` -> spv/NAME.frag.spv,
#   with `cs_main` -> spv/NAME.comp.spv.
# Files without a [shader(...)] entry point (common.slang) are only included by the others.
# The entry point keeps its name in the SPIR-V (-fvk-use-entrypoint-name), which the renderer
# passes to the pipeline.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
slangc="$here/../third_party/slang-2026.23/bin/slangc.exe"
out="$here/spv"
mkdir -p "$out"
status=0
for src in "$here"/*.slang; do
    name="$(basename "$src" .slang)"
    grep -q '\[shader(' "$src" || continue
    for pair in "vs_main:vertex:vert" "fs_main:fragment:frag" "cs_main:compute:comp"; do
        IFS=: read -r entry stage ext <<< "$pair"
        grep -q "\b$entry\b" "$src" || continue
        if ! "$slangc" "$src" -target spirv -profile spirv_1_6 -entry "$entry" -stage "$stage" \
            -fvk-use-entrypoint-name -O2 -o "$out/$name.$ext.spv"; then
            echo "build.sh: $name.slang ($entry) failed" >&2
            status=1
        fi
    done
done
[ $status -eq 0 ] && echo "shaders: $(ls "$out"/*.spv | wc -l) SPIR-V modules in $out"
exit $status
