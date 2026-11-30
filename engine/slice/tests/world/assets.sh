#!/usr/bin/env bash
# The asset pipeline's checks (engine/slice/assets_src/PIPELINE.md, Checks; RIG.md): asset_check
# over the content (every model a mesh record names, every rig GLB), then over the known-bad assets
# in assets_bad/ (make_bad.py builds them; records.rec holds their records), one per rule family,
# each of which must fail with its own rule's message and no other (PLAN.md, Testing). One
# `PASS name (numbers)` or `FAIL name (log)` per line; exits non-zero when a line failed.
#   bash engine/slice/tests/world/assets.sh
# SLICE_LOGS: asset_check's exe and the logs go to $SLICE_LOGS/assets (default
# engine/slice/out/tests). SLICE_EXE isn't run: nothing here needs the game. No Blender.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
logs="${SLICE_LOGS:-engine/slice/out/tests}/assets"
mkdir -p "$logs"
check="$logs/asset_check.exe"
bad=engine/slice/tests/world/assets_bad
failed=0

pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }

if ! kotor/tools/ctxc exe engine/trials/asset_check -o "$check" > "$logs/build.log" 2>&1; then
    fail "assets asset_check builds" "$logs/build.log"
    exit 1
fi

# The content: every line PASS, KNOWN or EXCEPT; the summary's counts.
"$check" > "$logs/content.log" 2>&1
status=$?
summary=$(grep "^asset_check:" "$logs/content.log" | sed 's/^asset_check: //')
if [ $status -eq 0 ] && ! grep -q "^FAIL" "$logs/content.log" && grep -q " 0 errors" <<< "$summary"; then
    pass "assets content" "$summary; $(grep -c '^PASS rig' "$logs/content.log") rig files pass"
else
    fail "assets content" "$logs/content.log: $(grep -c '^FAIL' "$logs/content.log") FAIL lines"
fi

# A control: asset_check must exit 1 and every FAIL line naming a rule must name `rule`, with the
# message `want` among them.
control() {
    local name=$1 rule=$2 want=$3
    shift 3
    "$check" "$@" > "$logs/bad_$name.log" 2>&1
    local status=$?
    local rules others
    rules=$(grep -E "^FAIL (#[0-9a-f]+ [a-z_]+ \([^)]*\)|rig [^ ]+) [a-z_]+: " "$logs/bad_$name.log" \
        | sed -E 's/^FAIL (#[0-9a-f]+ [a-z_]+ \([^)]*\)|rig [^ ]+) ([a-z_]+): .*/\2/' | sort -u)
    others=$(grep -vx "$rule" <<< "$rules" | tr '\n' ' ')
    if [ $status -eq 1 ] && grep -q -- "$want" "$logs/bad_$name.log" && [ -z "${others// /}" ]; then
        pass "assets control $name" "fails as it must: $rule: $(grep -m1 -o -- "$want.*" "$logs/bad_$name.log" | cut -c1-110)"
    else
        fail "assets control $name" "$logs/bad_$name.log: exit $status, rules failed: $(tr '\n' ' ' <<< "$rules"), wanted only $rule with \"$want\""
    fi
}

mesh_control() {
    local name=$1 rule=$2 want=$3
    control "$name" "$rule" "$want" --add "$bad/records.rec" --models "$bad/models" --only "mesh_bad_$name"
}

mesh_control budget budget "6016 triangles, over the prop budget of 4000"
mesh_control scale scale "the model is 8.000 x 8.000 x 8.000 m, its asset record #a122 says 0.800 x 0.800 x 0.800 m"
mesh_control floating floating "touch nothing that reaches the ground"
mesh_control material material "material \"marble\" has no material record"
mesh_control texture texture "names the detail set \"plaster_missing\""
mesh_control collision collision "no collision record names this mesh"
mesh_control open open "4 open edges (a hole's border)"
mesh_control degenerate degenerate "1 triangles with no area"
mesh_control non_manifold non_manifold "1 edges shared by more than two triangles"
mesh_control ground ground "the lowest point is 0.300 m below z = 0"
mesh_control origin origin "the footprint's centre is at (1.000, 0.000) m"
mesh_control sliver sliver "8 of 12 triangles are slivers"
mesh_control lod lod "stops at 100 % of the triangles"
mesh_control fit collision_fit "reaches 1.500 m past the model"
mesh_control root root "the first \`crate\`: one root, named \`bad_root\`"
# A known defect that grows fails: the cabin's 256 degenerate triangles against a record of 255.
sed 's/rule = "degenerate", count = 256,/rule = "degenerate", count = 255,/' engine/trials/asset_check/assets.rec > "$logs/assets_known_255.rec"
control known_grows degenerate "more than the 255 known" --assets "$logs/assets_known_255.rec" --only mesh_cabin
control rig_names skeleton "joint \`thigh_l\` is missing" --rigs engine/slice/content/rigs "$bad/rigs/bad_rig_names.glb"
control rig_clips clips "a locomotion clip set without both \`idle\` and \`walk\`" --rigs engine/slice/content/rigs "$bad/rigs/bad_clips_locomotion.glb"
control rig_weights weights "vertices of mesh 0 have weights not summing to 1" --rigs engine/slice/content/rigs "$bad/rigs/bad_rig_weights.glb"

exit $failed
