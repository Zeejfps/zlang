#!/usr/bin/env bash
# Animation runtime, part 1 (WORLD_DESIGN.md, Animation; engine/anim/README.md): engine/gltf's
# skins and animations, engine/anim's skeleton, clips, jobs, IK, graph and the two poses, proved
# on the rig files of content/rigs. One `PASS name (numbers)` or `FAIL name (log)` per line;
# exits non-zero when a line failed. Every check runs its control (a known-bad input that must
# fail) each time (PLAN.md, Testing).
#   bash engine/slice/tests/world/anim.sh
# SLICE_LOGS: the exes and logs go to $SLICE_LOGS/anim (default engine/slice/out/tests).
# SLICE_EXE isn't run: nothing here needs the game. Pictures go to engine/slice/out/anim/.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
logs="${SLICE_LOGS:-engine/slice/out/tests}/anim"
shots=engine/slice/out/anim
rigs=engine/slice/content/rigs
mkdir -p "$logs" "$shots"
demo="$logs/anim_demo.exe"
failed=0

pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }

if ! kotor/tools/ctxc exe engine/trials/anim_demo -o "$demo" > "$logs/build.log" 2>&1; then
    fail "anim_demo builds" "$logs/build.log"
    exit 1
fi

# engine/anim's tests on a hand-made leg: order and names, unknown bones named, additive and
# masked layers, two-bone IK, a switch inertialized against a plain one, the state's ==.
if kotor/tools/ctxc test engine/trials/anim_demo anim_tests > "$logs/unit.log" 2>&1; then
    pass "anim unit" "$(tail -1 "$logs/unit.log")"
else
    fail "anim unit" "$logs/unit.log"
fi

# The loader's own tests: hand-made skins and animations, each refusal named (CUBICSPLINE,
# morph weights, a joint set without weights, JOINTS_1, ...), and everything before.
if kotor/tools/ctxc test engine/trials/gltf_demo > "$logs/gltf_unit.log" 2>&1; then
    pass "gltf unit" "$(tail -1 "$logs/gltf_unit.log")"
else
    fail "gltf unit" "$logs/gltf_unit.log"
fi

# Every existing model loads identically: each GLB of content/models and the Blender sample
# hashed field by field by today's loader and by the loader before skins (7d2aa194, rebuilt
# from git into $logs/baseline). Control: the rig files, which the old loader refused, differ.
sample=engine/trials/gltf_demo/out/sample.glb
if [ ! -f "$sample" ]; then
    "/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup \
        --python engine/trials/gltf_demo/make_sample.py -- engine/trials/gltf_demo/out > "$logs/blender.log" 2>&1
fi
base="$logs/baseline"
rm -rf "$base"
mkdir -p "$base/engine/gltf" "$base/engine/trials/gltf_demo/hash"
cp -r engine/base "$base/engine/" && cp -r png "$base/" && cp engine/trials/gltf_demo/hash/*.ctx "$base/engine/trials/gltf_demo/hash/"
for f in $(git ls-tree --name-only 7d2aa194 engine/gltf/ | grep '\.ctx$'); do git show "7d2aa194:$f" > "$base/$f"; done
if kotor/tools/ctxc exe "$base/engine/trials/gltf_demo/hash" -o "$logs/gltf_hash_base.exe" > "$logs/hash_build.log" 2>&1 \
    && kotor/tools/ctxc exe engine/trials/gltf_demo/hash -o "$logs/gltf_hash.exe" >> "$logs/hash_build.log" 2>&1; then
    models="$(ls engine/slice/content/models/*.glb) $sample"
    "$logs/gltf_hash_base.exe" $models > "$logs/hash_base.txt"
    "$logs/gltf_hash.exe" $models > "$logs/hash_new.txt"
    n=$(wc -l < "$logs/hash_new.txt")
    errors=$(grep -c " error " "$logs/hash_new.txt")
    "$logs/gltf_hash_base.exe" $rigs/*.glb > "$logs/hash_rigs_base.txt"
    "$logs/gltf_hash.exe" $rigs/*.glb > "$logs/hash_rigs_new.txt"
    refused=$(grep -c "no_animation_runtime" "$logs/hash_rigs_base.txt")
    if cmp -s "$logs/hash_base.txt" "$logs/hash_new.txt" && [ "$errors" -eq 0 ] && [ "$n" -gt 30 ] \
        && ! cmp -s "$logs/hash_rigs_base.txt" "$logs/hash_rigs_new.txt" && [ "$refused" -gt 0 ]; then
        pass "gltf models load identically" "$n models hashed equal by the old and new loader; control: $refused rig files refused by the old loader, loaded by the new"
    else
        fail "gltf models load identically" "$logs/hash_base.txt vs $logs/hash_new.txt"
    fi
else
    fail "gltf models load identically" "$logs/hash_build.log"
fi
if kotor/tools/ctxc run engine/trials/gltf_demo -- "$sample" > "$logs/gltf_demo.log" 2>&1; then
    pass "gltf_demo sample" "$(tail -2 "$logs/gltf_demo.log" | head -1), checked against Blender's values"
else
    fail "gltf_demo sample" "$logs/gltf_demo.log"
fi

# The proofs: loader (skeleton vs RIG.md, clips, the reference figure and the four NPCs),
# sampling at keys, skinning (rest and a known pose), inertialization, foot IK, foot slide,
# timing, memory, and the picture. Each prints its own PASS or FAIL line with its control.
"$demo" checks "$rigs" "$shots" > "$logs/checks.log" 2>&1
code=$?
grep -a "^PASS\|^FAIL" "$logs/checks.log"
grep -aq "^FAIL" "$logs/checks.log" && failed=1
if [ $code -ne 0 ] && ! grep -aq "^FAIL" "$logs/checks.log"; then fail "anim_demo checks" "$logs/checks.log"; fi
grep -a "^INFO" "$logs/checks.log" | sed 's/^INFO /INFO /'

# Determinism: 10 000 gameplay ticks through a speed script, dumped; two runs byte-identical, and
# identical with the visual pose evaluated between ticks. Control: feeding the visual pose's time
# back into the state changes the dump.
for m in a b visual feedback; do
    mode=$m; [ "$m" = a ] || [ "$m" = b ] && mode=""
    "$demo" determinism "$rigs" "$logs/det_$m.txt" $mode > "$logs/det_$m.log" 2>&1
done
if [ -s "$logs/det_a.txt" ] && cmp -s "$logs/det_a.txt" "$logs/det_b.txt" && cmp -s "$logs/det_a.txt" "$logs/det_visual.txt" \
    && [ -s "$logs/det_feedback.txt" ] && ! cmp -s "$logs/det_a.txt" "$logs/det_feedback.txt"; then
    pass "gameplay pose determinism" "$(tail -1 "$logs/det_a.log" | sed 's/^INFO determinism plain //'): two runs and a run with the visual pose byte-identical; control with the visual time fed back differs"
else
    fail "gameplay pose determinism" "$logs/det_a.txt $logs/det_b.txt $logs/det_visual.txt $logs/det_feedback.txt"
fi

exit $failed
