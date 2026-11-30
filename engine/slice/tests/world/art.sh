#!/usr/bin/env bash
# The art team's checks (engine/slice/assets_src/STYLE.md, REVIEWS.md): for every approved asset
# (a mesh record in content/defs/art_meshes.rec; the skinned NPCs in content/rigs/npc_*.glb take the
# rig check only, as nothing in the game draws them yet),
#   1. the technical check passes: engine/trials/asset_check on its model, every rule (PASS line);
#   2. a validated in-game shot is written: the review scene (tests/world/art_review.rec, cell
#      (-1,-1) south-west of the outpost; not in the game's content, so the valley in play has no
#      review props) added to a copy of the content with its own cell manifests, shot at each asset
#      under the validation layer (0 errors, 0 warnings), and the asset is visible in it: the shot
#      differs from the same camera in the game's own content on more than 1 % of its pixels (gameplay distance, 10 to 30 m: 0.1 %, a signpost is a thin stroke there; far, 100 m and more: 0.02 %). Why a copy, not a --state of tombstones: the
#      streamed world draws static placements from the cell manifests, which a delta's tombstones
#      don't reach (the shots stayed identical).
# Controls, every run: asset_check on an approved model with a 10x size record must fail `scale`;
# the visibility measure on a pair that shows no asset (the empty shot against itself) must fail.
# One `PASS name (numbers)` or `FAIL name (log)` per line; exits non-zero when a line failed.
#   SLICE_EXE=engine/slice/out/art/slice.exe SLICE_LOGS=engine/slice/out/art/tests bash engine/slice/tests/world/art.sh
# Shots: engine/slice/out/art/review/. ART_NO_GAME=1 skips part 2 (the game build broken by others).
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
logs="${SLICE_LOGS:-engine/slice/out/tests}/art"
shots=engine/slice/out/art/review
mkdir -p "$logs" "$shots"
check="$logs/asset_check.exe"
diff_exe="$logs/image_diff.exe"
meshes=engine/slice/content/defs/art_meshes.rec
review=engine/slice/tests/world/art_review.rec
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }

# Cameras per model: bearing from the asset (degrees, 0 = +X, 90 = +Y), then the distances (m) of
# its shots: near (2 m for props, the door for buildings), gameplay (10 to 30 m), far (100 m and
# more for buildings and landmarks; 0 = none), then the height aimed at (m over the asset's base).
# The eye is the player's (1.65 m over the ground); level ground assumed for the pitch.
camera() {
    case "$1" in
        wagon)            echo "-130 3.5 14 0 1.3" ;;
        mule)             echo "-60 2.5 10 0 1.1" ;;
        sack_a)           echo "-90 1.6 8 0 0.4" ;;
        sack_pile)        echo "120 2.2 9 0 0.4" ;;
        chest)            echo "-80 1.8 8 0 0.35" ;;
        crate_bundle)     echo "80 2.2 9 0 0.6" ;;
        redbrook_house)   echo "40 7 22 110 3.0" ;;
        redbrook_barn)    echo "50 9 26 120 3.5" ;;
        market_stall)     echo "10 3 12 0 1.3" ;;
        well)             echo "-150 2.5 12 0 1.2" ;;
        notice_board)     echo "0 2.2 10 0 1.4" ;;
        fence_a)          echo "-90 2.5 10 0 0.6" ;;
        waystone)         echo "180 3 15 100 1.3" ;;
        signpost)         echo "-120 3 15 0 1.6" ;;
        cairn)            echo "150 2.5 12 0 0.6" ;;
        watchtower_ruin)  echo "70 14 35 140 6.0" ;;
        *)                echo "-90 3 12 0 1.0" ;;
    esac
}

models=$(grep -oE '^mesh #[0-9a-f]+ mesh_[a-z0-9_]+' "$meshes" 2>/dev/null | sed 's/.* mesh_//')
count=$(echo "$models" | grep -c . || true)
if [ "$count" = 0 ]; then
    fail "art approved assets" "no mesh records in $meshes"
    exit 1
fi

# ---- 1. the technical check, per asset
# A build broken by another agent's half-written file falls back to the last exe built here.
if ! kotor/tools/ctxc exe engine/trials/asset_check -o "$check" > "$logs/asset_check_build.log" 2>&1; then
    if [ -f "$check" ]; then
        echo "art: asset_check's build failed ($logs/asset_check_build.log): using the existing $check"
    else
        fail "art asset_check builds" "$logs/asset_check_build.log"
        exit 1
    fi
fi
tris_all=0
for m in $models; do
    "$check" --only "mesh_$m" > "$logs/check_$m.log" 2>&1
    st=$?
    line=$(grep -E "^PASS #[0-9a-f]+ mesh_$m " "$logs/check_$m.log" | head -1)
    if [ $st = 0 ] && [ -n "$line" ] && ! grep -qE "^(FAIL|KNOWN|EXCEPT)" "$logs/check_$m.log"; then
        t=$(grep -oE "[0-9]+ triangles" <<< "$line" | head -1 | grep -oE "[0-9]+")
        tris_all=$((tris_all + ${t:-0}))
        pass "art check $m" "$(sed -E "s/^PASS #[0-9a-f]+ mesh_$m //" <<< "$line" | cut -c1-140)"
    else
        fail "art check $m" "$logs/check_$m.log"
    fi
done
pass "art checks" "$count approved assets, $tris_all triangles"
# The approved skinned figures (content/rigs/npc_*.glb, RIG.md): the rig check, per file. Not drawn
# in the game until the animation runtime reads content/rigs/ (RIG.md, Files).
for g in engine/slice/content/rigs/npc_*.glb; do
    [ -f "$g" ] || continue
    n=$(basename "$g" .glb)
    "$check" "$g" > "$logs/rig_$n.log" 2>&1
    st=$?
    line=$(grep -E "^PASS rig " "$logs/rig_$n.log" | head -1)
    if [ $st = 0 ] && [ -n "$line" ] && ! grep -q "^FAIL" "$logs/rig_$n.log"; then
        pass "art rig $n" "$(sed -E 's/^PASS rig [^ ]+: //' <<< "$line")"
    else
        fail "art rig $n" "$logs/rig_$n.log"
    fi
done

# Control: the first approved model under a record 10 times its size fails `scale`, and only it.
first=$(echo "$models" | head -1)
model_file=$(grep -A2 -E "^mesh #[0-9a-f]+ mesh_$first " "$meshes" | grep -oE 'model = "[^"]+"' | head -1 | sed 's/model = //; s/"//g')
cat > "$logs/bad_scale.rec" <<EOF
mesh #a1f0 mesh_art_bad_scale { model = "$model_file" parts = [ { shape = "box", size = (1.0, 1.0, 1.0), at = (0.0, 0.0, 0.5) } ] }
asset #a1f1 asset_art_bad_scale { mesh = @mesh_art_bad_scale class = "building" size = (60.0, 60.0, 60.0) exceptions = [ { rule = "collision", why = "control: no collision record" } ] }
EOF
"$check" --add "$logs/bad_scale.rec" --only mesh_art_bad_scale > "$logs/bad_scale.log" 2>&1
st=$?
if [ $st = 1 ] && grep -qE "^FAIL #a1f0 mesh_art_bad_scale .* scale: " "$logs/bad_scale.log"; then
    pass "art control scale" "fails as it must: $(grep -m1 -oE 'scale: .*' "$logs/bad_scale.log" | cut -c1-100)"
else
    fail "art control scale" "$logs/bad_scale.log: exit $st, no scale FAIL"
fi

[ "${ART_NO_GAME:-0}" = 1 ] && { echo "art: game part skipped (ART_NO_GAME=1)"; exit $failed; }

# ---- 2. in the game: the review scene, with and without the review placements
exe="${SLICE_EXE:-engine/slice/out/art/slice.exe}"
if ! kotor/tools/ctxc exe engine/trials/image_diff -o "$diff_exe" > "$logs/image_diff_build.log" 2>&1; then
    fail "art image_diff builds" "$logs/image_diff_build.log"
    exit 1
fi
script="$logs/review.script"
script_off="$logs/review_off.script"
echo "step 600" > "$script"; echo "step 600" > "$script_off"   # the start toast fades
shotlist=()
for m in $models; do
    pl=$(grep -E "^placement #[0-9a-f]+ art_$m \{" "$review" | head -1)
    [ -n "$pl" ] || { fail "art placed $m" "no placement art_$m in $review"; continue; }
    read -r cx cy x y <<< "$(sed -E 's/.*pos = \(([-0-9]+), ([-0-9]+), ([-0-9.]+), ([-0-9.]+),.*/\1 \2 \3 \4/' <<< "$pl")"
    read -r bearing dn dg df aim <<< "$(camera "$m")"
    for kind in near mid far; do
        case $kind in near) d=$dn ;; mid) d=$dg ;; far) d=$df ;; esac
        [ "$d" = 0 ] && continue
        read -r px py yaw pitch <<< "$(awk -v x="$x" -v y="$y" -v b="$bearing" -v d="$d" -v a="$aim" 'BEGIN { r = b * 3.14159265 / 180; printf "%.2f %.2f %.1f %.2f", x + d * cos(r), y + d * sin(r), b + 180, atan2(a - 1.65, d) * 180 / 3.14159265 }')"
        for pair in "$script:$shots/${m}_$kind.png" "$script_off:$shots/off_${m}_$kind.png"; do
            f=${pair%%:*}; s=${pair#*:}
            printf 'teleport %s %s %s %s ground\nstep 20\nlook %s %s\nstep 2\nshot %s\n' "$cx" "$cy" "$px" "$py" "$yaw" "$pitch" "$s" >> "$f"
        done
        shotlist+=("${m}_$kind")
    done
done
# Build once through run.sh (shaders, textures, terrain, the exe), then run the exe directly for both
# runs, so another agent's half-written file between the two runs can't break the second build.
if ! SLICE_EXE="$exe" SLICE_LOGS="${SLICE_LOGS:-engine/slice/out/tests}" bash engine/slice/run.sh --headless --frames 1 > "$logs/game_build.log" 2>&1; then
    if [ -f "$exe" ]; then
        echo "art: the game build failed ($logs/game_build.log): using the existing $exe"
    else
        fail "art game builds" "$logs/game_build.log"
        exit 1
    fi
fi
run_game() { ENGINE_VALIDATE=1 VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)" "$exe" --headless "$@"; }
# The on run's content: a copy of the game's with the review placements, and its own cell manifests.
on_content="$logs/content_on"
rm -rf "$on_content" "$logs/manifests_on" "$logs/content_off" "$logs/manifests_off"
cp -r engine/slice/content "$on_content"
cp "$review" "$on_content/cells/art_review.rec"
kotor/tools/ctxc run engine/trials/manifest_tool -- --content "$on_content" --out "$logs/manifests_on" > "$logs/manifests_on.log" 2>&1     || fail "art manifests with the review scene" "$logs/manifests_on.log"
run_game --script "$script" --content "$on_content" --manifests "$logs/manifests_on/manifests.rec" > "$logs/review.log" 2>&1
on_exit=$?
validated() { grep -o "validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }
loadline=$(grep -m1 -oE "view: models: [0-9]+ of [0-9]+ loaded, [0-9]+ triangles.*materials \([0-9]+ missing\)" "$logs/review.log" | sed -E 's/ \(LODs of [^)]*\)//')
if [ $on_exit = 0 ] && [ "$(validated "$logs/review.log")" = "validation: 0 errors, 0 warnings" ] && grep -q "(0 missing)" <<< "$loadline"; then
    pass "art review scene" "${#shotlist[@]} shots under validation, 0 errors, 0 warnings; $loadline"
else
    fail "art review scene" "$logs/review.log: exit $on_exit, $(validated "$logs/review.log"), $loadline"
fi
run_game --script "$script_off" > "$logs/review_off.log" 2>&1
off_exit=$?
if [ $off_exit = 0 ] && [ "$(validated "$logs/review_off.log")" = "validation: 0 errors, 0 warnings" ]; then
    pass "art review scene removed" "the same cameras, the game's content without the $(grep -c "^placement" "$review") review placements, 0 errors, 0 warnings"
else
    fail "art review scene removed" "$logs/review_off.log: exit $off_exit, $(validated "$logs/review_off.log")"
fi

# Visible: each shot differs from its empty twin on more than 1 % of pixels (a channel off by 24+).
over() { "$diff_exe" "$1" "$2" --threshold 24 --max-over 100 --max-mean 255 --max-diff 255 2>&1 | grep -oE "[0-9.]+% of pixels over" | grep -oE "^[0-9.]+" | head -1; }
for s in "${shotlist[@]}"; do
    a="$shots/$s.png"; b="$shots/off_$s.png"
    if [ ! -f "$a" ] || [ ! -f "$b" ]; then fail "art shot $s" "missing $a or $b"; continue; fi
    o=$(over "$a" "$b")
    lim=1.0; case $s in *_mid) lim=0.1 ;; *_far) lim=0.02 ;; esac
    if [ -n "$o" ] && awk -v o="$o" -v l="$lim" 'BEGIN { exit !(o > l) }'; then
        pass "art shot $s" "$a: $o % of pixels show the asset"
    else
        fail "art shot $s" "$a vs $b: ${o:-?} % of pixels differ (want over $lim %)"
    fi
done
# Control: an empty shot against itself shows no asset: the measure must fail it.
s=${shotlist[0]}
o=$(over "$shots/off_$s.png" "$shots/off_$s.png")
if [ -n "$o" ] && awk -v o="$o" 'BEGIN { exit !(o <= 1.0) }'; then
    pass "art control visible" "fails as it must: an empty shot against itself, $o % differ"
else
    fail "art control visible" "the measure gave ${o:-nothing} on identical pictures"
fi
exit $failed
