#!/usr/bin/env bash
# Every slice test: the layer proofs (each package builds without the layers it must not see),
# then the game's scripts headless, the soak, and the playthrough in a real window. Prints PASS
# or FAIL per test and exits non-zero if any failed. Logs go to engine/slice/out/tests/NAME.log.
# Every run that creates a renderer and isn't timing-sensitive runs under the Vulkan validation
# layer (ENGINE_VALIDATE=1): a validation error fails it, and its PASS line gives the counts.
#   bash engine/slice/tests/run_all.sh
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$root"
tests=engine/slice/tests
logs=engine/slice/out/tests
exe=engine/slice/out/slice.exe
mkdir -p "$logs"
failed=0
# The validation layer (engine/render/README.md, Validation): msys2's, found through this path.
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"

# validated LOG: the "validation: N errors, M warnings" line of a validated run's log; empty when
# there is none (validation didn't run, which fails the test too: never a silent pass).
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }

# validation_ok LOG: the log has its validation line, and it counts no error.
validation_ok() { validated "$1" | grep -q "^validation: 0 errors"; }

# The core rule (PLAN.md): data, physics and render stay separate. The game's own build joins
# them all, so these builds are the proof: game logic with data and world only (no phys, no
# render); data alone; Box3D and phys without data or render; the renderer without data or
# phys; the view without phys.
for trial in game_logic data_demo box3d render_demo view_demo terrain_view image_diff; do
    if kotor/tools/ctxc check "engine/trials/$trial" > "$logs/layers_$trial.log" 2>&1; then
        echo "PASS layers: engine/trials/$trial builds alone"
    else
        echo "FAIL layers: engine/trials/$trial ($logs/layers_$trial.log)"
        tail -5 "$logs/layers_$trial.log" | sed 's/^/    /'
        failed=1
    fi
done

if ! bash engine/slice/run.sh --headless --frames 0 > "$logs/build.log" 2>&1; then
    echo "FAIL build (see $logs/build.log)"
    tail -20 "$logs/build.log"
    exit 1
fi

# The image comparison the visibility path's tests use (engine/trials/image_diff).
diff_exe=engine/slice/out/image_diff.exe
if ! kotor/tools/ctxc exe engine/trials/image_diff -o "$diff_exe" > "$logs/image_diff_build.log" 2>&1; then
    echo "FAIL build image_diff (see $logs/image_diff_build.log)"
    exit 1
fi

# run [--validate] NAME ARGS...: one headless run; PASS when it exits 0 and, validated, its log
# counts no validation error (the exe exits 3 when it does).
run() {
    local validate=0
    if [ "$1" = --validate ]; then validate=1; shift; fi
    local name="$1"
    shift
    local start=$SECONDS
    if ENGINE_VALIDATE=$validate "$exe" --headless "$@" > "$logs/$name.log" 2>&1 \
        && { [ $validate = 0 ] || validation_ok "$logs/$name.log"; }; then
        echo "PASS $name ($((SECONDS - start)) s$([ $validate = 1 ] && echo "; $(validated "$logs/$name.log")"))"
    else
        echo "FAIL $name (exit $?; $logs/$name.log):"
        grep -m3 "^script \|error\|panic\|^validation" "$logs/$name.log" | sed 's/^/    /'
        failed=1
    fi
}

# The headless playthrough takes shots, so it draws: validated.
run --validate playthrough --script "$tests/playthrough.script" --dump "$logs/determinism_1.dump"
run props --script "$tests/props.script"
run saveload --script "$tests/saveload.script"
run bark_after_load --script "$tests/bark_after_load.script"
run state --state "$tests/state_start.delta" --script "$tests/state.script"
run places --script "$tests/places.script"
run feel --script "$tests/feel.script"
run soak --script "$tests/soak.script"

# Stale changes (CONFORMANCE.md, hole 7): a state and a load that name removed entities drop
# those changes and print their IDs, once each.
if "$exe" --headless --state "$tests/stale.delta" --script "$tests/stale.script" > "$logs/stale.log" 2>&1 \
    && [ "$(grep -c 'dropped changes of #2fff #2ffe ' "$logs/stale.log")" = 2 ]; then
    echo "PASS stale (dropped IDs printed for --state and load)"
else
    echo "FAIL stale ($logs/stale.log)"
    failed=1
fi

# Determinism: the playthrough again; its final dump must be byte-identical to the first run's.
if "$exe" --headless --script "$tests/playthrough.script" --dump "$logs/determinism_2.dump" > "$logs/determinism.log" 2>&1 \
    && cmp -s "$logs/determinism_1.dump" "$logs/determinism_2.dump"; then
    echo "PASS determinism ($(wc -l < "$logs/determinism_1.dump") dump lines identical)"
else
    echo "FAIL determinism: $logs/determinism_1.dump and determinism_2.dump differ (or the run failed)"
    failed=1
fi

# ---- the visibility path (engine/render_vk/PIPELINE.md): --renderer vis
# vis_script SCRIPT DIR: SCRIPT with its shots and files moved from engine/slice/out/<its folder>/ to
# DIR, written to $logs (a text substitution of the shot paths).
vis_script() {
    local out="$logs/$(basename "$2").script"
    sed -e "s#engine/slice/out/playthrough/#$2/#" -e "s#engine/slice/out/views/#$2/#" "$1" > "$out"
    echo "$out"
}

# The playthrough on the visibility path, validated; rendering never changes simulation: its final
# dump equals the forward run's byte for byte.
pv=engine/slice/out/playthrough_vis
rm -rf "$pv"
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --script "$(vis_script "$tests/playthrough.script" "$pv")" --dump "$logs/vis.dump" > "$logs/playthrough_vis.log" 2>&1 \
    && validation_ok "$logs/playthrough_vis.log" && cmp -s "$logs/determinism_1.dump" "$logs/vis.dump"; then
    echo "PASS playthrough vis ($((SECONDS - start)) s; $(ls "$pv"/*.png | wc -l) shots; final dump equals the forward run's; $(validated "$logs/playthrough_vis.log"))"
else
    echo "FAIL playthrough vis ($logs/playthrough_vis.log):"
    grep -m3 "^script \|error\|panic\|^validation" "$logs/playthrough_vis.log" | sed 's/^/    /'
    cmp "$logs/determinism_1.dump" "$logs/vis.dump" | sed 's/^/    /'
    failed=1
fi

# Each vis shot against its forward twin: a sanity limit, not equality. Like with like: the vis
# playthrough again with --primitives (the records' primitive parts, as the forward path draws,
# not the GLB models). The visibility path lights through the material library and deferred
# lighting (Lambert + GGX, ambient specular, windowed point lights without the forward path's
# Blinn-Phong spot), so every lit pixel differs a little; its shadows are ray-traced (hard, over
# the whole view, point lights too), the forward path's a filtered atlas to 100 m. Measured over
# the 7 shots (RTX 4090): mean 6.5 to 13.6 a channel, 0.9 to 22.4 % of pixels over 24; the most
# in the chamber, where the sentinel's primitive "rings" are solid discs through its light and
# now shadow it (the GLB's rings are open), and the walls shadow the lantern's. Limits: mean 20,
# 30 % of pixels over 24: a black or blown-out frame, a missing sun or a lost light is mean 40
# and more.
# The atmosphere (render step 7) changes every outdoor pixel the forward path's gradient sky and
# flat-coloured fog drew: the sky is the sky-view LUT, the fog lit by the sun and the sky light,
# distant cliffs bluer through the aerial perspective, shadows lit by the SH sky light. Measured
# after it: mean 13.6 to 15.0, 13.4 to 24.3 % of pixels over 24 (the outdoor shots 21.3 to
# 24.3 %, the sky alone a fifth of their pixels). The share's limit is 40 %: the mean's 20 still
# catches a black or blown-out frame, a missing sun or a lost light.
# GI (render step 5) lights the mine by what reaches it: the forward path's mine is lit by its
# stand-ins (an Interior ambient, a fill light at the mouth, fog faded by the interior factor),
# the visibility path's by daylight through the mouth, the sentinel's and the lantern's light and
# their bounce, seen through eye adaptation. Measured on the mine's two shots: mouth mean 37.5,
# 70.9 % over 24; chamber mean 24.9, 84.5 %. Those two get limits of mean 45, 95 % over 24, and,
# since a black frame against forward's (mean 36 and 43 a channel) would pass that, their own mean
# luminance must lie between 0.003 and 0.5 (render_demo --measure: not black, not blown out).
# The terrain step (PIPELINE.md, Terrain) leaves --primitives on the cells' vertex colours: still
# like with like.
pvp=engine/slice/out/playthrough_vis_primitives
rm -rf "$pvp"
twins_ok=1
twins_worst=""
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --primitives --script "$(vis_script "$tests/playthrough.script" "$pvp")" > "$logs/playthrough_vis_primitives.log" 2>&1 \
    && validation_ok "$logs/playthrough_vis_primitives.log" || twins_ok=0
for f in engine/slice/out/playthrough/*.png; do
    n=$(basename "$f")
    if [ "$n" = 04_mine_mouth.png ] || [ "$n" = 05_chamber_sentinel.png ]; then
        line=$("$diff_exe" "$pvp/$n" "$f" --threshold 24 --max-mean 45 --max-diff 255 --max-over 95 2>&1) || { twins_ok=0; echo "    $line"; }
        lum=$(kotor/tools/ctxc run engine/trials/render_demo -- --measure "$pvp/$n" 2>/dev/null | grep -o 'mean luminance [0-9.]*' | cut -d' ' -f3)
        awk "BEGIN { exit !(${lum:-0} > 0.003 && ${lum:-1} < 0.5) }" || { twins_ok=0; echo "    $n: mean luminance ${lum:-none} (limits 0.003 .. 0.5)"; }
    else
        line=$("$diff_exe" "$pvp/$n" "$f" --threshold 24 --max-mean 20 --max-diff 255 --max-over 40 2>&1) || { twins_ok=0; echo "    $line"; }
    fi
    twins_worst="$twins_worst $(echo "$line" | grep -o 'mean [0-9.]*' | head -1 | cut -d' ' -f2)"
done
if [ $twins_ok = 1 ]; then
    echo "PASS vis shots vs forward (--primitives, validated; mean per shot:$twins_worst; limits mean 20, 40 % over 24; the mine's two 45, 95 % and their own luminance)"
else
    echo "FAIL vis shots vs forward (image_diff lines above)"
    failed=1
fi

# Determinism: the vis playthrough again, in a second run; every shot pixel-identical.
pv2=engine/slice/out/playthrough_vis_2
rm -rf "$pv2"
det_ok=1
if ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --script "$(vis_script "$tests/playthrough.script" "$pv2")" > "$logs/playthrough_vis_2.log" 2>&1 \
    && validation_ok "$logs/playthrough_vis_2.log"; then
    det_n=0
    for f in "$pv"/*.png; do
        line=$("$diff_exe" "$f" "$pv2/$(basename "$f")" 2>&1) || { det_ok=0; echo "    $line"; }
        det_n=$((det_n + 1))
    done
else
    det_ok=0
fi
if [ $det_ok = 1 ] && [ "$det_n" -ge 7 ]; then
    echo "PASS vis determinism ($det_n shots of two runs pixel-identical; $(validated "$logs/playthrough_vis_2.log"))"
else
    echo "FAIL vis determinism ($logs/playthrough_vis_2.log; image_diff lines above)"
    failed=1
fi
# The step's comparison pairs (engine/slice/out/compare/step3a/).
cmp_dir=engine/slice/out/compare/step3a
mkdir -p "$cmp_dir"
for n in 02_outpost_mara 05_chamber_sentinel; do
    cp "engine/slice/out/playthrough/$n.png" "$cmp_dir/${n}_forward.png" 2>/dev/null
    cp "$pv/$n.png" "$cmp_dir/${n}_vis.png" 2>/dev/null
done

# Conservative culling: the same shots with the pyramid tests off (--no-occlusion) must be pixel-
# identical, and so must views.script's (a hill from close, the mine looking out, the cabin from
# inside). Its mine_cut.png, the first frame after a teleport across the map (phase 1 tests
# against the hill's pyramid), must equal mine_out.png, the same view a frame later.
pn=engine/slice/out/playthrough_vis_noocc
vo=engine/slice/out/views_vis
vn=engine/slice/out/views_vis_noocc
rm -rf "$pn" "$vo" "$vn"
cull_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --no-occlusion --script "$(vis_script "$tests/playthrough.script" "$pn")" > "$logs/playthrough_vis_noocc.log" 2>&1 && validation_ok "$logs/playthrough_vis_noocc.log" || cull_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --script "$(vis_script "$tests/views.script" "$vo")" > "$logs/views_vis.log" 2>&1 && validation_ok "$logs/views_vis.log" || cull_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --no-occlusion --script "$(vis_script "$tests/views.script" "$vn")" > "$logs/views_vis_noocc.log" 2>&1 && validation_ok "$logs/views_vis_noocc.log" || cull_ok=0
compared=0
for pair in "$pv:$pn" "$vo:$vn"; do
    for f in "${pair%%:*}"/*.png; do
        line=$("$diff_exe" "$f" "${pair##*:}/$(basename "$f")" 2>&1) || { cull_ok=0; echo "    $line"; }
        compared=$((compared + 1))
    done
done
if [ $cull_ok = 1 ] && [ $compared -ge 11 ]; then
    echo "PASS culling is conservative ($compared shots pixel-identical with and without --no-occlusion; validated)"
else
    echo "FAIL culling is conservative ($compared compared; logs $logs/playthrough_vis_noocc.log, views_vis*.log)"
    failed=1
fi
# The camera cut with GI off (--gi off) in the albedo view: a shot settles GI over
# Config.gi.settle_frames frames (render_vk/PIPELINE.md, GI: the shot rule), so with GI on
# mine_cut.png would show the 65th frame after the teleport, not the first; GI off draws no settle
# frames. The albedo view shows what was drawn and nothing lit: the lit picture now also carries
# the sky light's one frame of lag after the teleport (the sky-view LUT's ground takes the last
# frame's sky light; inside the mine the forward-era interior factor used to zero it): 0.18 % of
# the pixels one level off. What the cut tests is culling (the shot rule's settling is checked by
# "vis determinism" and "culling is conservative" above, which compare settled shots).
vc=engine/slice/out/views_vis_cut
rm -rf "$vc"
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --gi off --debug-view albedo --script "$(vis_script "$tests/views.script" "$vc")" > "$logs/views_vis_cut.log" 2>&1 && validation_ok "$logs/views_vis_cut.log" \
    && line=$("$diff_exe" "$vc/mine_cut.png" "$vc/mine_out.png" 2>&1)
if [ $? = 0 ]; then
    echo "PASS camera cut (the first frame after a teleport equals the settled one; --gi off, validated)"
else
    echo "FAIL camera cut: ${line:-$logs/views_vis_cut.log}"
    failed=1
fi

# ---- the GLB models (render step 3b-view: engine/slice/view/README.md, Models) ----
# The models load: the vis playthrough's load line names all 18 models and no material without a
# record. Then the gallery (tests/gallery.script): every model in place on the visibility path,
# validated (0 errors, 0 warnings), every shot written to engine/slice/out/gallery/; its PASS line
# counts the view's own warning lines (a broken texture set: view/README.md, Materials). Then the
# before/after pairs: the vis playthrough's 7 shots (models) in engine/slice/out/compare/step3b/,
# named as engine/slice/out/compare/before/'s.
models_line=$(grep -m1 "^view: models:" "$logs/playthrough_vis.log")
if echo "$models_line" | grep -q "^view: models: 18 of 18 loaded, .*(0 missing)"; then
    echo "PASS models load (${models_line#view: models: })"
else
    echo "FAIL models load ($logs/playthrough_vis.log: ${models_line:-no models line})"
    failed=1
fi
gal=engine/slice/out/gallery
rm -rf "$gal"
gal_expected=$(grep -c "^shot " "$tests/gallery.script")
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --script "$tests/gallery.script" > "$logs/gallery.log" 2>&1 \
    && validated "$logs/gallery.log" | grep -q "^validation: 0 errors, 0 warnings$" \
    && [ "$(ls "$gal"/*.png 2>/dev/null | wc -l)" = "$gal_expected" ]; then
    echo "PASS gallery ($((SECONDS - start)) s; $gal_expected shots in $gal; $(validated "$logs/gallery.log"); $(grep -c "^view: warning" "$logs/gallery.log") view warning lines)"
else
    echo "FAIL gallery ($logs/gallery.log; $(ls "$gal"/*.png 2>/dev/null | wc -l) of $gal_expected shots):"
    grep -m3 "^script \|error\|panic\|^validation" "$logs/gallery.log" | sed 's/^/    /'
    failed=1
fi
step3b=engine/slice/out/compare/step3b
rm -rf "$step3b"
mkdir -p "$step3b"
cp "$pv"/*.png "$step3b/" 2>/dev/null
# ---- end of the GLB models' tests ----

# The windowed path start to finish: the playthrough script drives the real window loop (pacing,
# view, HUD, save/load, physics rebuild); about 51 s. Its final dump must equal the headless one.
# Validated: its criterion is the dump, which the layer's slower calls don't change.
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --script "$tests/playthrough.script" --dump "$logs/windowed.dump" > "$logs/windowed.log" 2>&1 \
    && cmp -s "$logs/determinism_1.dump" "$logs/windowed.dump" && validation_ok "$logs/windowed.log"; then
    echo "PASS windowed playthrough ($((SECONDS - start)) s; final dump equals the headless run's; $(validated "$logs/windowed.log"))"
else
    echo "FAIL windowed playthrough ($logs/windowed.log):"
    grep -m3 "^script \|error\|panic\|^validation" "$logs/windowed.log" | sed 's/^/    /'
    cmp "$logs/determinism_1.dump" "$logs/windowed.dump" | sed 's/^/    /'
    failed=1
fi

# Play's own window loop (no script) for 200 frames, validated: its frame-time and per-pass GPU
# lines in the log.
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --frames 200 > "$logs/windowed_frames.log" 2>&1 && validation_ok "$logs/windowed_frames.log"; then
    echo "PASS windowed frames ($((SECONDS - start)) s; $(validated "$logs/windowed_frames.log"))"
else
    echo "FAIL windowed frames ($logs/windowed_frames.log):"
    grep -m3 "error\|panic\|^validation" "$logs/windowed_frames.log" | sed 's/^/    /'
    failed=1
fi

# Play's window loop on the visibility path, validated.
start=$SECONDS
if ENGINE_VALIDATE=1 "$exe" --renderer vis --frames 200 > "$logs/windowed_frames_vis.log" 2>&1 && validation_ok "$logs/windowed_frames_vis.log"; then
    echo "PASS windowed frames vis ($((SECONDS - start)) s; $(validated "$logs/windowed_frames_vis.log"))"
else
    echo "FAIL windowed frames vis ($logs/windowed_frames_vis.log):"
    grep -m3 "error\|panic\|^validation" "$logs/windowed_frames_vis.log" | sed 's/^/    /'
    failed=1
fi

# The renderer's trial headless, and the render_vk helpers' test (a compute pipeline on the
# GPU), validated; the test expects 0 errors and 0 warnings itself.
if ENGINE_VALIDATE=1 kotor/tools/ctxc run engine/trials/render_demo -- --headless --frames 30 --shot "$logs/render_demo.png" > "$logs/render_demo.log" 2>&1 \
    && validation_ok "$logs/render_demo.log"; then
    echo "PASS render_demo headless ($(validated "$logs/render_demo.log"))"
else
    echo "FAIL render_demo headless ($logs/render_demo.log):"
    grep -m3 "error\|panic\|^validation" "$logs/render_demo.log" | sed 's/^/    /'
    failed=1
fi
# render_demo on the visibility path: headless, then windowed through minimize, restore, a burst
# of resizes and two fullscreen toggles; validated.
if ENGINE_VALIDATE=1 kotor/tools/ctxc run engine/trials/render_demo -- --renderer vis --headless --frames 30 --shot "$logs/render_demo_vis.png" > "$logs/render_demo_vis.log" 2>&1 \
    && validation_ok "$logs/render_demo_vis.log" \
    && ENGINE_VALIDATE=1 kotor/tools/ctxc run engine/trials/render_demo -- --renderer vis --frames 400 --minimize-at 60 --restore-at 160 --resize-burst 200 --fullscreen-at 260 --fullscreen-at 320 --shot "$logs/render_demo_vis_windowed.png" > "$logs/render_demo_vis_windowed.log" 2>&1 \
    && validation_ok "$logs/render_demo_vis_windowed.log"; then
    echo "PASS render_demo vis (headless, and windowed through minimize, resizes, fullscreen; $(validated "$logs/render_demo_vis_windowed.log"))"
else
    echo "FAIL render_demo vis ($logs/render_demo_vis.log, render_demo_vis_windowed.log):"
    grep -h -m3 "error\|panic\|^validation" "$logs/render_demo_vis.log" "$logs/render_demo_vis_windowed.log" | sed 's/^/    /'
    failed=1
fi
# The materials view (engine/trials/render_demo/materials.ctx), validated, its shots in
# $cmp_dir: the scene, its G-buffer views, the tree at two times (they must differ: it sways), the
# mip check (the mip view's levels against the analytic ones: mean 0.06, 99 % within a quarter
# level), the 200 lights' timing line, and the same swaying frames with and without occlusion
# culling.
rd() { ENGINE_VALIDATE=1 kotor/tools/ctxc run engine/trials/render_demo -- --renderer vis --headless "$@"; }
mat_ok=1
: > "$logs/materials.log"
rd --frames 60 --view materials --shot "$cmp_dir/materials.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
for v in albedo normals roughness metallic emissive model light_count; do
    rd --frames 2 --view materials --debug-view $v --shot "$cmp_dir/materials_$v.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
done
rd --frames 10 --view materials --pan --debug-view motion --shot "$cmp_dir/materials_motion.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
rd --frames 1 --view tree --time 0 --shot "$cmp_dir/tree_t0.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
rd --frames 1 --view tree --time 1.3 --shot "$cmp_dir/tree_t1.3.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
rd --frames 1 --view tree --time 1.3 --debug-view triangles --shot "$cmp_dir/tree_t1.3_triangles.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
rd --frames 2 --view mip --debug-view mip --check-mip --shot "$cmp_dir/mip.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
"$diff_exe" "$cmp_dir/tree_t0.png" "$cmp_dir/tree_t1.3.png" > /dev/null 2>&1 && { mat_ok=0; echo "    the tree didn't move between t = 0 and 1.3"; }
# Culling stays conservative under deformation: 30 swaying frames, with and without the pyramid
# tests, pixel-identical (the tree from close, and the whole view).
for v in tree materials; do
    rd --frames 30 --view $v --shot "$cmp_dir/${v}_occlusion.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
    rd --frames 30 --view $v --no-occlusion --shot "$cmp_dir/${v}_no_occlusion.png" >> "$logs/materials.log" 2>&1 || mat_ok=0
    line=$("$diff_exe" "$cmp_dir/${v}_occlusion.png" "$cmp_dir/${v}_no_occlusion.png" 2>&1) || { mat_ok=0; echo "    $line"; }
done
[ "$(grep -c '^validation: 0 errors, 0 warnings' "$logs/materials.log")" = 17 ] || mat_ok=0
if [ $mat_ok = 1 ]; then
    echo "PASS materials view (17 runs validated, 0 warnings; swaying views identical without occlusion culling; $(grep -o 'mip check: .*within 0.25' "$logs/materials.log"); $(grep -m1 -o 'light grid: .*(CPU)' "$logs/materials.log"); lighting $(grep -m1 -o 'lighting [0-9.]*' "$logs/materials.log" | cut -d' ' -f2) ms)"
else
    echo "FAIL materials view ($logs/materials.log):"
    grep -m3 "FAIL\|error\|panic\|^validation: [1-9]" "$logs/materials.log" | sed 's/^/    /'
    failed=1
fi

# Motion vectors: the reproject view (last frame's picture moved by this frame's vectors) after
# the camera moved 0.3 m and turned 0.02 rad, against the moved camera's own picture, leaving out
# what it marks disoccluded. The demo's smooth scene (view 0): measured mean 0.04, 0.18 % of
# pixels over 8 (not reprojecting: mean 1.9, 3.2 %); limits mean 0.2, 1 %. The materials view's
# glyph texture blurs under bilinear resampling: measured mean 2.3 against 26.0 unmoved; limit:
# a fifth of the unmoved error.
mv_ok=1
for v in 0 materials; do
    rd --frames 10 --view $v --reproject-shots "$cmp_dir/reproject_$v" > "$logs/reproject_$v.log" 2>&1 && validation_ok "$logs/reproject_$v.log" || mv_ok=0
done
mv0=$("$diff_exe" "$cmp_dir/reproject_0_reprojected.png" "$cmp_dir/reproject_0_current.png" --mask-magenta --threshold 8 --max-mean 0.2 --max-diff 255 --max-over 1 2>&1) || mv_ok=0
base_m=$("$diff_exe" "$cmp_dir/reproject_materials_previous.png" "$cmp_dir/reproject_materials_current.png" --max-mean 255 --max-diff 255 --max-over 100 2>&1 | grep -o 'mean [0-9.]*' | head -1 | cut -d' ' -f2)
limit_m=$(awk "BEGIN { print $base_m / 5 }")
mvm=$("$diff_exe" "$cmp_dir/reproject_materials_reprojected.png" "$cmp_dir/reproject_materials_current.png" --mask-magenta --threshold 8 --max-mean "$limit_m" --max-diff 255 --max-over 100 2>&1) || mv_ok=0
if [ $mv_ok = 1 ]; then
    echo "PASS motion vectors (view 0 reprojected: $(echo "$mv0" | tail -1 | grep -o 'mean [0-9.]*, max [0-9]*, [0-9.]*% of pixels over 8'), $(echo "$mv0" | head -1 | grep -o '[0-9.]*% of pixels masked'); materials: $(echo "$mvm" | tail -1 | grep -o 'mean [0-9.]*' | head -1) against $base_m unmoved, limit $limit_m)"
else
    echo "FAIL motion vectors ($logs/reproject_*.log):"
    echo "$mv0" | sed 's/^/    /'
    echo "$mvm" | sed 's/^/    /'
    failed=1
fi

# ---- the RT scene (render step 4; engine/render_vk/PIPELINE.md, RT scene) ----
rtd=engine/slice/out/rt_tests
rm -rf "$rtd"
mkdir -p "$rtd"
step4=engine/slice/out/compare/step4
mkdir -p "$step4"

# The RT scene equals the raster scene: the rt_depth_error view (a primary ray per pixel against
# the raster depth: within 2 mm + 0.05 % of the distance; swaying foliage and silhouettes left
# out) on the playthrough's 7 places, and render_demo's materials view with its first sphere
# moving (a frame instance); each view's "rt depth" line at least 99.9 %. Measured: 99.9996 % and
# more (a handful of pixels a shot), 100 % in render_demo. The rt_primary view too, for its shots.
# By rule (render step 3c, PIPELINE.md, Viewmodel): a viewmodel's pixels are left out (drawn
# warped in view space, not in the RT scene), and hidden bodies are never hit (camera rays test
# RT_MASK_CAMERA, which a hidden body hasn't); transparent glass draws nothing in debug views.
depth_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --debug-view rt_depth_error --script "$(vis_script "$tests/playthrough.script" "$rtd/depth")" > "$logs/rt_depth.log" 2>&1 \
    && validation_ok "$logs/rt_depth.log" || depth_ok=0
rd --frames 10 --view materials --move --debug-view rt_depth_error --shot "$rtd/depth_materials.png" > "$logs/rt_depth_materials.log" 2>&1 \
    && validation_ok "$logs/rt_depth_materials.log" || depth_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --debug-view rt_primary --script "$(vis_script "$tests/playthrough.script" "$rtd/primary")" > "$logs/rt_primary.log" 2>&1 \
    && validation_ok "$logs/rt_primary.log" || depth_ok=0
depth_lines=$(grep -h "rt depth:" "$logs/rt_depth.log" "$logs/rt_depth_materials.log")
depth_n=$(echo "$depth_lines" | grep -c "rt depth:")
depth_worst=$(echo "$depth_lines" | grep -o "([0-9.]* %)" | tr -d '(%) ' | sort -g | head -1)
if [ $depth_ok = 1 ] && [ "$depth_n" = 8 ] && awk "BEGIN { exit !(${depth_worst:-0} >= 99.9) }"; then
    echo "PASS RT scene equals raster scene (8 views validated; worst $depth_worst % of compared pixels within the depth tolerance; limit 99.9 %)"
else
    echo "FAIL RT scene equals raster scene ($depth_n views; worst ${depth_worst:-none} %; logs $logs/rt_depth*.log, rt_primary.log)"
    echo "$depth_lines" | sed 's/^/    /'
    failed=1
fi

# Sun shadows by ray query against the forward path's atlas (Config.shadows atlas, a reference):
# the sun_shadow view on the playthrough, the atlas's run marking magenta where it can't tell
# (past the start of its fade at 85 m, or indoors where it is off); surfaces facing away from
# the sun show blue in both. Pixels within 2 of a shadow edge are left out (--mask-edges 2): the
# atlas's 3 x 3 filtered taps blur edges over a few pixels the ray draws hard. What is left
# lit in one and shadowed in the other: self-shadowing finer than the atlas's 2 cm texels (a hat
# brim on a face, an arm on a coat). Measured: 0 to 0.48 % of pixels (0 to 1.17 % with no edge
# left out). Limit: 1 % of pixels over 128.
sun_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --debug-view sun_shadow --script "$(vis_script "$tests/playthrough.script" "$rtd/sun_ray")" > "$logs/rt_sun_ray.log" 2>&1 \
    && validation_ok "$logs/rt_sun_ray.log" || sun_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --shadows atlas --debug-view sun_shadow --script "$(vis_script "$tests/playthrough.script" "$rtd/sun_atlas")" > "$logs/rt_sun_atlas.log" 2>&1 \
    && validation_ok "$logs/rt_sun_atlas.log" || sun_ok=0
sun_n=0
sun_worst=""
for f in "$rtd/sun_atlas"/*.png; do
    line=$("$diff_exe" "$f" "$rtd/sun_ray/$(basename "$f")" --mask-magenta --mask-edges 2 --threshold 128 --max-mean 255 --max-diff 255 --max-over 1 2>&1) || { sun_ok=0; echo "    $line"; }
    sun_worst="$sun_worst $(echo "$line" | tail -1 | grep -o '[0-9.]*% of pixels over' | cut -d% -f1)"
    sun_n=$((sun_n + 1))
done
if [ $sun_ok = 1 ] && [ $sun_n -ge 7 ]; then
    echo "PASS sun shadows agree with the atlas ($sun_n shots validated; % of pixels lit in one, shadowed in the other:$sun_worst; limit 1 %)"
else
    echo "FAIL sun shadows agree with the atlas ($sun_n compared; logs $logs/rt_sun_*.log; image_diff lines above)"
    failed=1
fi

# Budgeted BLAS builds: the playthrough with 2048 triangles a frame (a mesh at least a frame),
# validated: each shot drew frames while the queue drained (render::is_scene_ready), and is
# pixel-identical to the default budget's ($pv). Then a bench of the same budget for how many
# frames the queue took.
budget_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --blas-budget 2048 --script "$(vis_script "$tests/playthrough.script" "$rtd/budget")" > "$logs/rt_budget.log" 2>&1 \
    && validation_ok "$logs/rt_budget.log" || budget_ok=0
budget_n=0
for f in "$pv"/*.png; do
    line=$("$diff_exe" "$f" "$rtd/budget/$(basename "$f")" 2>&1) || { budget_ok=0; echo "    $line"; }
    budget_n=$((budget_n + 1))
done
"$exe" --headless --renderer vis --blas-budget 2048 --bench 60 > "$logs/rt_budget_bench.log" 2>&1 || budget_ok=0
budget_frames=$(grep -o "BLAS builds: [0-9]* triangles in [0-9]* frames" "$logs/rt_budget_bench.log")
if [ $budget_ok = 1 ] && [ $budget_n -ge 7 ]; then
    echo "PASS budgeted BLAS builds ($budget_n shots with --blas-budget 2048 pixel-identical to the default budget's; validated; bench: $budget_frames)"
else
    echo "FAIL budgeted BLAS builds ($logs/rt_budget.log, rt_budget_bench.log; image_diff lines above)"
    failed=1
fi

# The lighting pass with and without shadow rays (--shadows off), and the frame with the old
# atlas (--shadows atlas), headless at 1280x720: timings, reported (not validated: the layer's
# time would be measured too).
cost_ok=1
for sh in ray off atlas; do
    "$exe" --headless --renderer vis --shadows $sh --bench 120 > "$logs/rt_cost_$sh.log" 2>&1 || cost_ok=0
done
cost_line=""
for sh in ray off atlas; do
    cost_line="$cost_line $sh: $(grep -o 'shadow [0-9.]*\|tlas [0-9.]*\|lighting [0-9.]*\| frame [0-9.]*' "$logs/rt_cost_$sh.log" | tr '\n' ' ')"
done
if [ $cost_ok = 1 ]; then
    echo "PASS RT costs (GPU ms at 1280x720;$cost_line)"
else
    echo "FAIL RT costs ($logs/rt_cost_*.log)"
    failed=1
fi
# The step's comparison pairs and views (engine/slice/out/compare/step4/).
for n in 02_outpost_mara 05_chamber_sentinel 06_return; do
    cp "engine/slice/out/playthrough/$n.png" "$step4/${n}_forward.png" 2>/dev/null
    cp "$pv/$n.png" "$step4/${n}_vis.png" 2>/dev/null
    cp "$pvp/$n.png" "$step4/${n}_vis_primitives.png" 2>/dev/null
done
cp "$rtd/primary/02_outpost_mara.png" "$step4/02_outpost_mara_rt_primary.png" 2>/dev/null
cp "$rtd/sun_ray/02_outpost_mara.png" "$step4/02_outpost_mara_sun_shadow.png" 2>/dev/null
cp "$rtd/sun_atlas/02_outpost_mara.png" "$step4/02_outpost_mara_sun_shadow_atlas.png" 2>/dev/null
cp "$rtd/depth/02_outpost_mara.png" "$step4/02_outpost_mara_rt_depth_error.png" 2>/dev/null
# ---- end of the RT scene's tests ----

# ---- transparents and the viewmodel (render step 3c; engine/render_vk/PIPELINE.md, Transparents
# and Viewmodel) ----
step3c=engine/slice/out/compare/step3c
rm -rf "$step3c"
mkdir -p "$step3c"
# render_demo's materials view with its glass panes (roughness 0.05 to 0.6, opacity 0.05 to 0.5,
# clear, green, blue) before the spheres, lit objects and the lights' pools, and its viewmodel (a
# gold sphere at the camera's lower right); the reactive mask, the overdraw and the viewmodel
# views; validated, 0 warnings.
glass_ok=1
: > "$logs/transparents.log"
rd --frames 60 --view materials --shot "$step3c/materials_glass.png" >> "$logs/transparents.log" 2>&1 || glass_ok=0
for v in reactive transparent_overdraw viewmodel; do
    rd --frames 2 --view materials --debug-view $v --shot "$step3c/materials_$v.png" >> "$logs/transparents.log" 2>&1 || glass_ok=0
done
[ "$(grep -c '^validation: 0 errors, 0 warnings' "$logs/transparents.log")" = 4 ] || glass_ok=0
glass_drawn=$(grep -m1 -o 'transparent meshlets drawn [0-9]*' "$logs/transparents.log")
if [ $glass_ok = 1 ] && [ "${glass_drawn##* }" -gt 0 ]; then
    echo "PASS transparents in render_demo (4 runs validated, 0 warnings; ${glass_drawn}; shots in $step3c)"
else
    echo "FAIL transparents in render_demo ($logs/transparents.log)"
    grep -m3 "error\|panic\|^validation: [1-9]" "$logs/transparents.log" | sed 's/^/    /'
    failed=1
fi
# The viewmodel (tests/viewmodel.script, --no-hud): its pixels (the viewmodel view: white where
# drawn, glass included) the same in the open and pressed against a wall, in the mine and in the
# cabin (it is drawn in front of whatever the player touches, never clipped); none looking down
# at open ground, before and while carrying the lantern (the hidden body is never drawn); the
# sun_shadow view of that ground differs by the hidden body's shadow (more than 0.1 % of pixels
# over 64). Then the same script shaded, for looking at. Validated, 0 warnings.
vm_ok=1
vm_line=""
for v in viewmodel sun_shadow none; do
    rm -rf engine/slice/out/viewmodel
    ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --no-hud --debug-view $v --script "$tests/viewmodel.script" > "$logs/viewmodel_$v.log" 2>&1 \
        && validated "$logs/viewmodel_$v.log" | grep -q "^validation: 0 errors, 0 warnings$" || vm_ok=0
    rm -rf "$step3c/viewmodel_$v"
    mv engine/slice/out/viewmodel "$step3c/viewmodel_$v" 2>/dev/null || vm_ok=0
done
vmd="$step3c/viewmodel_viewmodel"
for pair in mine_open:mine_wall cabin_open:cabin_wall ground_bare:ground_lantern; do
    line=$("$diff_exe" "$vmd/${pair%%:*}.png" "$vmd/${pair##*:}.png" 2>&1) || { vm_ok=0; echo "    $line"; }
done
vm_pixels=$("$diff_exe" "$vmd/ground_bare.png" "$vmd/mine_open.png" --max-mean 255 --max-diff 255 --max-over 100 2>&1 | tail -1 | grep -o '[0-9.]*% of pixels over' | cut -d% -f1)
vm_shadow=$("$diff_exe" "$step3c/viewmodel_sun_shadow/ground_bare.png" "$step3c/viewmodel_sun_shadow/ground_lantern.png" --threshold 64 --max-mean 255 --max-diff 255 --max-over 100 2>&1 | tail -1 | grep -o '[0-9.]*% of pixels over' | cut -d% -f1)
awk "BEGIN { exit !(${vm_pixels:-0} > 0.1) }" || vm_ok=0
awk "BEGIN { exit !(${vm_shadow:-0} > 0.1) }" || vm_ok=0
if [ $vm_ok = 1 ]; then
    echo "PASS viewmodel (its ${vm_pixels} % of the screen identical against the mine's and the cabin's walls; never drawn looking down; the hidden body's shadow ${vm_shadow} % of the ground view; 3 runs validated, 0 warnings)"
else
    echo "FAIL viewmodel ($logs/viewmodel_*.log; viewmodel ${vm_pixels:-none} %, shadow ${vm_shadow:-none} %)"
    grep -h -m3 "^script \|error\|panic\|^validation: [1-9]" "$logs"/viewmodel_*.log | sed 's/^/    /'
    failed=1
fi
# The step's gallery shots (the gallery above: tests/gallery.script) beside them.
for n in cabin_window_in cabin_window_out lantern_close lantern_hand lantern_wall_mine lantern_wall_cabin lantern_shadow; do
    cp "$gal/$n.png" "$step3c/gallery_$n.png" 2>/dev/null
done
# The transparent pass's cost: the slice's bench at its start (the outpost from the road, its
# lamps' panes in view), headless at 1280x720 (not validated: the layer's time would be measured).
"$exe" --headless --renderer vis --bench 120 > "$logs/transparent_cost.log" 2>&1 \
    && echo "PASS transparent cost (GPU ms at 1280x720: $(grep "GPU ms per pass" "$logs/transparent_cost.log" | grep -o 'lighting [0-9.]*\|transparent [0-9.]*\| frame [0-9.]*' | tr '\n' ' ')$(grep -m1 -o 'transparent meshlets drawn [0-9]*' "$logs/transparent_cost.log"))" \
    || { echo "FAIL transparent cost ($logs/transparent_cost.log)"; failed=1; }
# ---- end of the transparents' and viewmodel's tests ----

# ---- the atmosphere (render step 7; engine/render_vk/PIPELINE.md, Sky) ----
step7=engine/slice/out/compare/step7_sky
mkdir -p "$step7"
# The numeric checks (render_demo --check-atmosphere, engine/trials/render_demo/sky.ctx), the sun
# at 60, 5, 70 and -4 degrees: the transmittance straight up from the ground against the
# closed-form optical depth (Rayleigh + Mie + ozone; within 1 %), monotone in the zenith angle
# (0 to 90 degrees), the multiple-scattering LUT's range (0 .. 0.5 per unit illuminance), the sky's
# zenith / horizon luminance with the sun 70 degrees up (0.15 .. 1: a clear sky's horizon is the
# brighter), the sun's red/blue at 5 degrees against 60 (4 .. 10; the air masses give 6.8), no
# NaN, infinite or negative texel in any LUT. Validated, 0 warnings; each check's line printed.
atm_ok=1
rd --frames 3 --view sky --check-atmosphere > "$logs/atmosphere_check.log" 2>&1 \
    && validated "$logs/atmosphere_check.log" | grep -q "^validation: 0 errors, 0 warnings$" || atm_ok=0
[ "$(grep -c '^atmosphere: .*: PASS$' "$logs/atmosphere_check.log")" = 6 ] || atm_ok=0
if [ $atm_ok = 1 ]; then
    echo "PASS atmosphere checks (6 of 6; $(validated "$logs/atmosphere_check.log"))"
else
    echo "FAIL atmosphere checks ($logs/atmosphere_check.log)"
    failed=1
fi
grep "^atmosphere: " "$logs/atmosphere_check.log" | sed 's/^atmosphere: /    /'
# The sky shots (render_demo --view sky: the game's look, facing the sun's azimuth): noon (70
# degrees), afternoon (the game's 38), sunset (2), twilight (-4 at exposure 12); each twice,
# pixel-identical (the LUT passes are deterministic). Then the LUT passes through window changes:
# the sky view windowed, minimized and restored, a burst of resizes, fullscreen and back. All
# validated, 0 warnings.
sky_ok=1
: > "$logs/atmosphere_sky.log"
for shot in noon:70:0.85 afternoon:38.09:0.85 sunset:2:0.85 twilight:-4:12; do
    IFS=: read -r n e x <<< "$shot"
    rd --frames 5 --view sky --sun-elevation "$e" --exposure "$x" --shot "$step7/sky_$n.png" >> "$logs/atmosphere_sky.log" 2>&1 || sky_ok=0
    rd --frames 5 --view sky --sun-elevation "$e" --exposure "$x" --shot "$logs/sky_${n}_again.png" >> "$logs/atmosphere_sky.log" 2>&1 || sky_ok=0
    line=$("$diff_exe" "$step7/sky_$n.png" "$logs/sky_${n}_again.png" 2>&1) || { sky_ok=0; echo "    $line"; }
done
ENGINE_VALIDATE=1 kotor/tools/ctxc run engine/trials/render_demo -- --renderer vis --view sky --frames 320 --minimize-at 40 --restore-at 100 \
    --resize-burst 130 --fullscreen-at 200 --fullscreen-at 260 --shot "$logs/sky_windowed.png" >> "$logs/atmosphere_sky.log" 2>&1 || sky_ok=0
[ "$(grep -c '^validation: 0 errors, 0 warnings' "$logs/atmosphere_sky.log")" = 9 ] || sky_ok=0
if [ $sky_ok = 1 ]; then
    echo "PASS atmosphere sky shots (4 elevations, each twice pixel-identical, in $step7; windowed through minimize, resizes, fullscreen; 9 runs validated, 0 warnings)"
else
    echo "FAIL atmosphere sky shots ($logs/atmosphere_sky.log)"
    grep -m3 "error\|panic\|^validation: [1-9]" "$logs/atmosphere_sky.log" | sed 's/^/    /'
    failed=1
fi
# Before and after: the vis playthrough's outdoor shots (and the mine's mouth) beside the step's
# start ($step7/*_before.png, kept from before the atmosphere).
for n in 01_start 02_outpost_mara 04_mine_mouth 07_quest_complete; do
    cp "$pv/$n.png" "$step7/${n}_after.png" 2>/dev/null
done
# The passes' cost: the slice's bench headless at 1280x720 (not validated: the layer's time
# would be measured); the transmittance and multiple-scattering LUTs' from the check's first frame.
"$exe" --headless --renderer vis --bench 120 > "$logs/atmosphere_cost.log" 2>&1 \
    && echo "PASS atmosphere cost (GPU ms at 1280x720: $(grep "GPU ms" "$logs/atmosphere_cost.log" | grep -o 'sky_view [0-9.]*\|aerial [0-9.]*\|sky_light [0-9.]*\|lighting [0-9.]*\| frame [0-9.]*' | tr '\n' ' '); $(grep -m1 -o 'atmosphere_luts [0-9.]* ms' "$logs/atmosphere_check.log") when the atmosphere changes)" \
    || { echo "FAIL atmosphere cost ($logs/atmosphere_cost.log)"; failed=1; }
# ---- end of the atmosphere's tests ----

# ---- the terrain (render step 7, terrain; engine/render_vk/PIPELINE.md, Terrain) ----
step7t=engine/slice/out/compare/step7_terrain
mkdir -p "$step7t"
# The content (terrain_view's tests: the generated valley, and the index map smooth away from
# rock and identical across cell borders, aprons included) and the picture checks' tool.
tv=engine/slice/out/terrain_view.exe
tcontent_ok=1
kotor/tools/ctxc test engine/trials/terrain_view > "$logs/terrain_tests.log" 2>&1 || tcontent_ok=0
kotor/tools/ctxc exe engine/trials/terrain_view -o "$tv" > "$logs/terrain_view_build.log" 2>&1 || tcontent_ok=0
if [ $tcontent_ok = 1 ]; then
    echo "PASS terrain content ($(tail -1 "$logs/terrain_tests.log"))"
else
    echo "FAIL terrain content ($logs/terrain_tests.log, terrain_view_build.log)"
    grep -m3 "fail\|error" "$logs/terrain_tests.log" "$logs/terrain_view_build.log" | sed 's/^/    /'
    failed=1
fi
# Straight down (tests/terrain.script, --no-hud, the albedo view: the material, no light),
# validated, 0 warnings: the cell border x = 0 down the image's middle must be no seam (the
# border's column step at most 1.25 times the median, measured 0.94 to 1.04; a 3-row seam drawn in
# measures 1.75 to 1.94 and fails), and the outpost pad's round edge no 0.5 m texel stairs (its edge
# directions no closer to the axes than midway between a smooth disc and one of 7.8-pixel
# texels; terrain_view's check.ctx says how). Then the same views lit, twice: pixel-identical.
tchk_ok=1
: > "$logs/terrain_checks.log"
for pass in albedo lit lit_again; do
    rm -rf engine/slice/out/terrain
    view=none
    [ $pass = albedo ] && view=albedo
    ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --no-hud --debug-view $view --script "$tests/terrain.script" > "$logs/terrain_$pass.log" 2>&1 \
        && validated "$logs/terrain_$pass.log" | grep -q "^validation: 0 errors, 0 warnings$" || tchk_ok=0
    rm -rf "$step7t/checks_$pass"
    mv engine/slice/out/terrain "$step7t/checks_$pass" 2>/dev/null || tchk_ok=0
done
"$tv" --check-seam "$step7t/checks_albedo/seam.png" >> "$logs/terrain_checks.log" 2>&1 || tchk_ok=0
"$tv" --check-stairs "$step7t/checks_albedo/pad.png" 639 420 240 320 7.8 >> "$logs/terrain_checks.log" 2>&1 || tchk_ok=0
for n in seam pad; do
    line=$("$diff_exe" "$step7t/checks_lit/$n.png" "$step7t/checks_lit_again/$n.png" 2>&1) || { tchk_ok=0; echo "    $line"; }
done
if [ $tchk_ok = 1 ]; then
    echo "PASS terrain seam and stairs (3 runs validated, 0 warnings; lit shots twice pixel-identical; shots in $step7t)"
else
    echo "FAIL terrain seam and stairs ($logs/terrain_*.log)"
    failed=1
fi
sed 's/^/    /' "$logs/terrain_checks.log"
# Sharp at the feet: the mip view of the gallery's ground shot (1.65 m eye, 45 degrees down):
# the colour texture's level along the image's bottom row (1.2 m ahead) under 1 (measured 0.3:
# texels a little finer than pixels at 1280 x 720), and nothing past level 3 below the middle.
rm -rf engine/slice/out/terrain_mip
sed -n '/^teleport 0 0 20.0 6.0 ground/,/terrain_feet.png/p' "$tests/gallery.script" | sed 's#out/gallery/#out/terrain_mip/#' > "$logs/terrain_mip.script"
mip_line=""
if ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --no-hud --debug-view mip --script "$logs/terrain_mip.script" > "$logs/terrain_mip.log" 2>&1 \
    && validation_ok "$logs/terrain_mip.log"; then
    mip_line=$("$tv" --report-mip engine/slice/out/terrain_mip/terrain_feet.png 2>&1)
fi
if echo "$mip_line" | grep -q "PASS$"; then
    echo "PASS terrain sharp at the feet ($mip_line)"
else
    echo "FAIL terrain sharp at the feet ($logs/terrain_mip.log: ${mip_line:-no shot})"
    failed=1
fi
# Before and after: the vis playthrough's outdoor shots beside the step's start ($step7t/*_before.png,
# the sky step's after shots), the gallery's terrain shots beside theirs (gallery_before/).
for n in 01_start 02_outpost_mara 04_mine_mouth 07_quest_complete; do
    cp "$pv/$n.png" "$step7t/${n}_after.png" 2>/dev/null
done
mkdir -p "$step7t/gallery_after"
cp "$gal"/terrain_*.png "$gal"/forest_edge.png "$gal"/mine_hill.png "$gal"/mine_cutting.png "$gal"/mine_mouth.png "$step7t/gallery_after/" 2>/dev/null
# The cost: the slice's bench headless at 1280x720 and 2560x1440 (not validated: the layer's time
# would be measured); the resolve pays for the terrain.
tcost=""
for size in 1280x720 2560x1440; do
    "$exe" --headless --renderer vis --bench 150 --size $size > "$logs/terrain_cost_$size.log" 2>&1 || tcost="failed"
    tcost="$tcost $size: $(grep "GPU ms" "$logs/terrain_cost_$size.log" | grep -o 'resolve [0-9.]*\| frame [0-9.]*' | tr '\n' ' ')"
done
if [ "$tcost" = "${tcost#failed}" ]; then
    echo "PASS terrain cost (GPU ms;$tcost)"
else
    echo "FAIL terrain cost ($logs/terrain_cost_*.log)"
    failed=1
fi
# ---- end of the terrain's tests ----

# ---- GI (render step 5; engine/render_vk/PIPELINE.md, GI) ----
step5=engine/slice/out/compare/step5
mkdir -p "$step5"
rdm() { kotor/tools/ctxc run engine/trials/render_demo -- --measure "$1" 2>/dev/null | grep -o 'mean luminance [0-9.]*' | cut -d' ' -f3; }
# render_demo's GI scenes (engine/trials/render_demo/gi.ctx), validated, 0 warnings. No leak: the
# sealed room in full sun, no light inside, its mean luminance at most 0.1 % of the same room seen
# from the sunlit ground outside (measured 0, every pixel black); the room with a door in its sunlit
# wall: its north wall falls off away from the door (and isn't black at the back); a 0.2 m wall
# between the sun and the camera: its shaded face within 10 % of a 2 m wall's (measured 0.4 %: no
# glow through it). Colour bleed: the white ground beside a sunlit red wall redder than 4 m away
# (red / green at least 1.08 times; measured 1.12). Energy: inside a sphere of albedo 0.5 whose top
# cap emits, the light arriving everywhere is Le x cap share / (1 - albedo); the gi view within 10 %
# after settling (measured 0.6 %), and after 600 frames run without settling (no drift or blow-up;
# measured 0.9 %).
gi_ok=1
: > "$logs/gi_scenes.log"
for v in gi_room gi_room_out gi_door gi_wall gi_wall_thick gi_bleed; do
    rd --frames 2 --view $v --check-gi --shot "$step5/rd_$v.png" >> "$logs/gi_scenes.log" 2>&1 || gi_ok=0
done
rd --frames 2 --view gi_furnace --debug-view gi --check-gi --shot "$step5/rd_gi_furnace.png" >> "$logs/gi_scenes.log" 2>&1 || gi_ok=0
rd --frames 600 --gi-settle 0 --view gi_furnace --debug-view gi --check-gi --shot "$step5/rd_gi_furnace_600.png" >> "$logs/gi_scenes.log" 2>&1 || gi_ok=0
[ "$(grep -c '^validation: 0 errors, 0 warnings' "$logs/gi_scenes.log")" = 8 ] || gi_ok=0
gi_in=$(grep -m1 -o 'gi_room: mean luminance [0-9.]*' "$logs/gi_scenes.log" | cut -d' ' -f4)
gi_out=$(grep -m1 -o 'gi_room_out: mean luminance [0-9.]*' "$logs/gi_scenes.log" | cut -d' ' -f4)
gi_thin=$(grep -m1 -o "gi_wall: the shaded face's luminance [0-9.]*" "$logs/gi_scenes.log" | cut -d' ' -f6)
gi_thick=$(grep -m1 -o "gi_wall_thick: the shaded face's luminance [0-9.]*" "$logs/gi_scenes.log" | cut -d' ' -f6)
awk "BEGIN { exit !(${gi_in:-1} <= 0.001 * ${gi_out:-0}) }" || gi_ok=0
awk "BEGIN { d = ${gi_thin:-0} - ${gi_thick:-1}; if (d < 0) d = -d; exit !(d <= 0.1 * ${gi_thick:-0}) }" || gi_ok=0
[ "$(grep -c '^gi check: .*: PASS$' "$logs/gi_scenes.log")" = 4 ] || gi_ok=0
if [ $gi_ok = 1 ]; then
    echo "PASS gi scenes (8 runs validated, 0 warnings; sealed room $gi_in against $gi_out outside; thin wall's shaded face $gi_thin, thick $gi_thick; door, bleed, furnace settled and run 600 frames: PASS)"
else
    echo "FAIL gi scenes ($logs/gi_scenes.log; sealed room ${gi_in:-?} against ${gi_out:-?}, thin wall ${gi_thin:-?} against ${gi_thick:-?})"
    grep "gi check:.*FAIL\|^error\|panic\|^validation: [1-9]" "$logs/gi_scenes.log" | head -5 | sed 's/^/    /'
    failed=1
fi
grep "^gi check: .*: \(PASS\|FAIL\)$" "$logs/gi_scenes.log" | sed 's/^gi check: /    /'
# Stability and response (render_demo's gi_door: the sun through the door lights the room by its
# bounce alone), validated: the settled shot against 400 frames run without settling (the running
# blends: no drift, no firefly; measured mean 1.6, max 15; limits 2.5, 32), two consecutive
# running frames (no flicker: measured mean 0.54, max 6; limits 1, 12), and 400 frames with the
# camera 1.5 m aside and turned 0.5 rad for frames 200-219 against the same 400 without (it
# converges back: measured mean 0.006; limits 1, 32). Then gi_light's light jumping across a
# closed white room (albedo 0.5: the worst case, half its indirect light from second and later
# bounces) at frame 150, the gi view (the indirect light alone, exposure-free): the frames it takes
# to come within 10 % and 1 % of where it settles (measured 48 and 110).
st_ok=1
: > "$logs/gi_stability.log"
rdd() { rd "$@" >> "$logs/gi_stability.log" 2>&1; }
rdd --frames 2 --view gi_door --shot "$logs/gi_settled.png" || st_ok=0
rdd --frames 400 --gi-settle 0 --view gi_door --shot "$logs/gi_run400.png" || st_ok=0
rdd --frames 401 --gi-settle 0 --view gi_door --shot "$logs/gi_run401.png" || st_ok=0
rdd --frames 400 --gi-settle 0 --view gi_door --detour-at 200 --shot "$logs/gi_detour.png" || st_ok=0
st1=$("$diff_exe" "$logs/gi_settled.png" "$logs/gi_run400.png" --threshold 8 --max-mean 2.5 --max-diff 32 --max-over 100 2>&1) || st_ok=0
st2=$("$diff_exe" "$logs/gi_run400.png" "$logs/gi_run401.png" --threshold 8 --max-mean 1 --max-diff 12 --max-over 100 2>&1) || st_ok=0
st3=$("$diff_exe" "$logs/gi_run400.png" "$logs/gi_detour.png" --threshold 8 --max-mean 1 --max-diff 32 --max-over 100 2>&1) || st_ok=0
rdd --frames 300 --gi-settle 0 --view gi_light --light-jump 150 --trace-luminance --debug-view gi || st_ok=0
[ "$(grep -c '^validation: 0 errors, 0 warnings' "$logs/gi_stability.log")" = 5 ] || st_ok=0
conv=$(grep -m1 -o 'within 10 % of the change after [0-9]* frames, 1 % after [0-9]*' "$logs/gi_stability.log")
if [ $st_ok = 1 ]; then
    echo "PASS gi stability (5 runs validated; settled against 400 running frames: $(echo "$st1" | grep -o 'mean [0-9.]*, max [0-9]*' | head -1); frame 400 against 401: $(echo "$st2" | grep -o 'mean [0-9.]*, max [0-9]*' | head -1); back from a detour: $(echo "$st3" | grep -o 'mean [0-9.]*, max [0-9]*' | head -1); a light moved: $conv)"
else
    echo "FAIL gi stability ($logs/gi_stability.log)"
    for l in "$st1" "$st2" "$st3"; do echo "    $l"; done
    failed=1
fi
# The game (tests/gi.script, --no-hud, validated): shots in engine/slice/out/gi/, and the same with
# --gi off (the sky light unoccluded: the visibility path before GI) for the outdoors. The mine deep
# in with the sentinel dormant and nothing carried: dark (mean luminance under 0.01; measured
# 0.005); the sentinel awake, and the lantern in the hand: readable (over 0.03 and 0.012; measured
# 0.074, 0.024); just inside the mouth looking in: dim, not black (0.002 to 0.03; measured 0.0048);
# looking out: daylight (over 0.2). Outdoors (crates, a forest edge, the cabin): within 15 % of
# their brightness without GI (measured 2 to 2.5 % darker: occlusion the sky light ignored).
game_ok=1
rm -rf engine/slice/out/gi engine/slice/out/gi_nogi
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --no-hud --gi off --script "$tests/gi.script" > "$logs/gi_game_off.log" 2>&1 && validation_ok "$logs/gi_game_off.log" || game_ok=0
mv engine/slice/out/gi engine/slice/out/gi_nogi 2>/dev/null || game_ok=0
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --no-hud --script "$tests/gi.script" > "$logs/gi_game.log" 2>&1 \
    && validated "$logs/gi_game.log" | grep -q "^validation: 0 errors, 0 warnings$" || game_ok=0
gm() { rdm "engine/slice/out/gi/$1.png"; }
deep=$(gm deep_dormant); awake=$(gm sentinel_awake); lantern=$(gm lantern_hand); mouth_in=$(gm mouth_in); mouth_out=$(gm mouth_out)
awk "BEGIN { exit !(${deep:-1} < 0.01 && ${awake:-0} > 0.03 && ${lantern:-0} > 0.012 && ${mouth_in:-0} > 0.002 && ${mouth_in:-1} < 0.03 && ${mouth_out:-0} > 0.2) }" || game_ok=0
outdoor=""
for n in crates forest_edge cabin; do
    a=$(gm $n); b=$(rdm "engine/slice/out/gi_nogi/$n.png")
    awk "BEGIN { r = ${a:-0} / ${b:-1}; exit !(r > 0.85 && r < 1.15) }" || game_ok=0
    outdoor="$outdoor $n $a/$b"
done
if [ $game_ok = 1 ]; then
    echo "PASS gi game (mean luminance: deep in, dormant $deep; sentinel awake $awake; lantern in hand $lantern; mouth looking in $mouth_in, out $mouth_out; outdoors with/without GI:$outdoor; $(validated "$logs/gi_game.log"))"
else
    echo "FAIL gi game ($logs/gi_game.log, gi_game_off.log; deep ${deep:-?}, awake ${awake:-?}, lantern ${lantern:-?}, mouth in ${mouth_in:-?}, out ${mouth_out:-?};$outdoor)"
    failed=1
fi

# A fast turn inside the cabin (tests/cabin_turn.script, headless at 1280x720: 3 degrees a frame
# for 40 frames, each drawn unsettled with shot_now), its last frame against the same pose
# settled: the indirect light may lag a little, but no tinted, blocky copies of the logs (screen
# probes revealed by the turn took the world probes' light, which leaks through the cabin's walls,
# as 3 frames of history: friction/pipeline_gi.md). Measured before the fix: 2.03 % of pixels
# over 24 apart, 1.90 % over 16 in chroma, mean 1.70; after: 0.17 %, 0.24 %, mean 0.81. Limits
# 0.6 %, 0.6 %, mean 1.2. And the motion vectors under a fast pure turn (render_demo's reproject
# view, 4 degrees between frames): measured mean 0.060, 0.23 % over 8 (unmoved: 7.4, 12.6 %);
# limits mean 0.2, 1 %.
turn_ok=1
ENGINE_VALIDATE=1 "$exe" --headless --renderer vis --no-hud --size 1280x720 --script "$tests/cabin_turn.script" > "$logs/cabin_turn.log" 2>&1 && validation_ok "$logs/cabin_turn.log" || turn_ok=0
ct=engine/slice/out/cabin_turn
turn_abs=$("$diff_exe" "$ct/turn_end.png" "$ct/turn_end_settled.png" --threshold 24 --max-mean 1.2 --max-diff 255 --max-over 0.6 2>&1) || turn_ok=0
turn_chroma=$("$diff_exe" "$ct/turn_end.png" "$ct/turn_end_settled.png" --chroma --threshold 16 --max-mean 255 --max-diff 255 --max-over 0.6 2>&1) || turn_ok=0
rd --frames 10 --view 0 --reproject-shots "$cmp_dir/reproject_turn" --reproject-turn 4 > "$logs/reproject_turn.log" 2>&1 && validation_ok "$logs/reproject_turn.log" || turn_ok=0
turn_mv=$("$diff_exe" "$cmp_dir/reproject_turn_reprojected.png" "$cmp_dir/reproject_turn_current.png" --mask-magenta --threshold 8 --max-mean 0.2 --max-diff 255 --max-over 1 2>&1) || turn_ok=0
if [ $turn_ok = 1 ]; then
    echo "PASS fast turn in the cabin (last frame against settled: $(echo "$turn_abs" | grep -o 'mean [0-9.]*, max [0-9]*, [0-9.]*% of pixels over 24'); chroma $(echo "$turn_chroma" | grep -o '[0-9.]*% of pixels over 16'); motion vectors at 4 degrees a frame: $(echo "$turn_mv" | tail -1 | grep -o 'mean [0-9.]*, max [0-9]*, [0-9.]*% of pixels over 8'); validated)"
else
    echo "FAIL fast turn in the cabin ($logs/cabin_turn.log, reproject_turn.log; $(echo "$turn_abs" | tail -1); $(echo "$turn_chroma" | tail -1); $(echo "$turn_mv" | tail -1))"
    failed=1
fi
cp engine/slice/out/gi/*.png "$step5/" 2>/dev/null
# GI's cost and rays: the slice's bench headless at 1280x720 and 2560x1440 (not validated: the
# layer's time would be measured): each GI pass, the frame, the rays of the frame.
cost_ok=1
for sz in 1280x720 2560x1440; do
    "$exe" --headless --renderer vis --size $sz --bench 120 > "$logs/gi_cost_$sz.log" 2>&1 || cost_ok=0
done
if [ $cost_ok = 1 ]; then
    for sz in 1280x720 2560x1440; do
        echo "PASS gi cost at $sz (GPU ms: $(grep "GPU ms" "$logs/gi_cost_$sz.log" | grep -o 'gi_[a-z_]* [0-9.]*\|exposure [0-9.]*\| frame [0-9.]*' | tr '\n' ' ')$(grep -m1 -o 'GI rays: .*(.* in all)' "$logs/gi_cost_$sz.log"))"
    done
else
    echo "FAIL gi cost ($logs/gi_cost_*.log)"
    failed=1
fi
# ---- end of GI's tests ----

if ENGINE_VALIDATE=1 kotor/tools/ctxc test engine/trials/render_demo render_vk_tests > "$logs/render_vk_tests.log" 2>&1; then
    echo "PASS render_vk tests ($(tail -1 "$logs/render_vk_tests.log"); validated: 0 errors, 0 warnings expected)"
else
    echo "FAIL render_vk tests ($logs/render_vk_tests.log):"
    grep -m3 "fail\|error\|panic" "$logs/render_vk_tests.log" | sed 's/^/    /'
    failed=1
fi

# Smoothness in a real window (about 20 s): walking, turning through the mouse path, both, and a
# look down from the pitch limit; each segment fails when more than its limit of frames step or
# turn more than 15 % off its mean (smoothness.script says why the limits). Not validated: it
# measures how even frames are, and the layer's time in each Vulkan call would be measured too.
start=$SECONDS
if "$exe" --script "$tests/smoothness.script" > "$logs/smoothness.log" 2>&1; then
    echo "PASS smoothness ($((SECONDS - start)) s; $(grep -c ' 0 of [0-9]* off' "$logs/smoothness.log") of $(grep -c ' off > 15 %' "$logs/smoothness.log") measures with no uneven frame)"
else
    echo "FAIL smoothness ($logs/smoothness.log):"
    grep "off > 15\|^script \|error\|panic" "$logs/smoothness.log" | grep -v " 0 of " | head -5 | sed 's/^/    /'
    failed=1
fi

exit $failed
